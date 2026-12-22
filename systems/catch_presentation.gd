extends RefCounted

const APPROACH_TIME := 1.05
const RETURN_TIME := 0.9
const FISH_TIME := 0.85
const LID_ANGLE := -1.35

var game
var phase := ""
var elapsed := 0.0
var rig: Node3D
var home_pose := Transform3D.IDENTITY
var head_offset := Transform3D.IDENTITY
var box_pose := Transform3D.IDENTITY
var fish_view: Node3D
var fish_start := Transform3D.IDENTITY
var fish_box := Transform3D.IDENTITY
var fish_end := Transform3D.IDENTITY
var box_center := Vector3.ZERO
var lid_start := 0.0
var storing := false

func _init(owner):
	game = owner

func active() -> bool:
	return not phase.is_empty()

func show_choices() -> bool:
	return phase == "choice"

func hide_source_fish() -> bool:
	return active()

func begin() -> void:
	if active() or not game.riding or not is_instance_valid(game.box_lid): return
	rig = game.xr_origin if game.vr_active else game.camera
	home_pose = rig.transform
	head_offset = Transform3D.IDENTITY
	lid_start = game.box_lid.rotation.x
	if is_instance_valid(game.box_tween): game.box_tween.kill()
	box_center = game.box_lid.to_global(Vector3(0, 0, 0.17))
	var boat_basis: Basis = game.boat_hull.global_basis.orthonormalized()
	var eye_pos := box_center + Vector3.UP * 0.78 + boat_basis.z.slide(Vector3.UP).normalized() * 0.85
	var eye_pose := Transform3D(Basis.looking_at(box_center + Vector3.UP * 0.16 - eye_pos, Vector3.UP), eye_pos)
	var target_global: Transform3D
	if game.vr_active:
		# Keep the tracked head pose intact inside the moving XR origin.
		head_offset = rig.global_transform.affine_inverse() * game.camera.global_transform
		target_global = eye_pose * head_offset.affine_inverse()
	else:
		target_global = eye_pose
	var parent := rig.get_parent() as Node3D
	box_pose = parent.global_transform.affine_inverse() * target_global if parent else target_global
	game._world_system.display_species()
	game.fish_model.visible = game.current_type not in ["boss", "rescue"] or (game.current_type == "rescue" and game.story_flags.get("rescue_freed", false))
	game.boss_model.visible = game.current_type == "boss"
	game.rescue_cage.visible = game.current_type == "rescue" and not game.story_flags.get("rescue_freed", false)
	fish_view = game.fish_display.duplicate() as Node3D
	game.add_child(fish_view)
	fish_view.global_transform = game.fish_display.global_transform
	fish_view.visible = true
	fish_start = fish_view.global_transform
	fish_box = Transform3D(eye_pose.basis.scaled(Vector3.ONE * 0.58), box_center + Vector3.UP * 0.34)
	phase = "approach"
	elapsed = 0.0
	game.fish_display.hide()

func handle_choice(index: int) -> bool:
	if not active(): return false
	if phase != "choice": return true
	var choices: Array = game._narrative_system.choices()
	if index < 0 or index >= choices.size(): return true
	# Only the initial keep/release decision moves the camera.
	var choice: Dictionary = choices[index]
	if game._narrative_system.deciding or choice.get("outcome", "") in ["keep", "release"]:
		storing = index == 1 if game._narrative_system.deciding else choice.get("outcome") == "keep"
		fish_start = fish_view.global_transform
		if storing:
			fish_end = Transform3D(fish_start.basis.scaled(Vector3.ONE * 0.12), box_center - Vector3.UP * 0.12)
		else:
			var side: Vector3 = game.boat_hull.global_basis.x.normalized()
			var water_point: Vector3 = box_center + side * 1.7
			water_point.y = game._water_height(water_point.x, water_point.z) + 0.05
			fish_end = Transform3D(fish_start.basis, water_point)
		phase = "resolve"
		elapsed = 0.0
		# Apply the authored choice immediately so progress is saved even if the
		# application closes during the animation.
		game._narrative_system.choose(index)
		return true
	# Story navigation can continue while looking into the open box.
	game._narrative_system.choose(index)
	return true

func move_view(t: float) -> void:
	# Interpolate at eye level so the tracked headset offset never swings
	# around the origin. Keep subsequent physical head movement live.
	var start := home_pose * head_offset
	var end := box_pose * head_offset
	var a := start.basis.get_euler()
	var b := end.basis.get_euler()
	var angles := Vector3(lerp_angle(a.x,b.x,t), lerp_angle(a.y,b.y,t), lerp_angle(a.z,b.z,t))
	var eye := Transform3D(Basis.from_euler(angles), start.origin.lerp(end.origin,t))
	rig.transform = eye * head_offset.affine_inverse()

func update(delta: float) -> void:
	if not active(): return
	elapsed += delta
	match phase:
		"approach":
			var t := smoothstep(0.0, APPROACH_TIME, elapsed)
			move_view(t)
			fish_view.global_transform = fish_start.interpolate_with(fish_box, t)
			game.box_lid.rotation.x = lerpf(lid_start, LID_ANGLE, smoothstep(0.15, 0.85, elapsed))
			if elapsed >= APPROACH_TIME:
				phase = "choice"
				elapsed = 0.0
				place_choices()
		"choice":
			pass
		"resolve":
			var t := smoothstep(0.0, RETURN_TIME, elapsed)
			move_view(1.0 - t)
			var flight := smoothstep(0.0, FISH_TIME, elapsed)
			fish_view.global_transform = fish_start.interpolate_with(fish_end, flight)
			if not storing:
				fish_view.position.y += sin(flight * PI) * 0.28
			game.box_lid.rotation.x = lerpf(LID_ANGLE, lid_start, smoothstep(0.55, RETURN_TIME, elapsed))
			if elapsed >= RETURN_TIME: finish()

func place_choices() -> void:
	if not is_instance_valid(game.vr_ui_screen): return
	var screen: MeshInstance3D = game.vr_ui_screen
	# The panel is fixed above the box while the player makes the choice.
	var eye: Transform3D = game.camera.global_transform.orthonormalized()
	screen.global_transform = eye * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.62), Vector3(0, -0.035, -0.95))
	screen.material_override.no_depth_test = true

func finish() -> void:
	if is_instance_valid(rig): rig.transform = home_pose
	if is_instance_valid(game.box_lid): game.box_lid.rotation.x = lid_start
	if is_instance_valid(fish_view): fish_view.queue_free()
	fish_view = null
	rig = null
	phase = ""
	elapsed = 0.0
	if is_instance_valid(game.vr_ui_screen): game.vr_ui_screen.material_override.no_depth_test = false
	game._interaction_ui.last_context = ""
	game._position_vr_ui()
