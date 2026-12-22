extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run_test")

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error("FAILED: " + what)
		failures += 1

func run_test() -> void:
	var action_map := load("res://openxr_action_map.tres") as OpenXRActionMap
	var touch: OpenXRInteractionProfile
	for profile in action_map.interaction_profiles:
		if profile.interaction_profile_path == "/interaction_profiles/oculus/touch_controller":
			touch = profile
			break
	check(touch != null, "Quest Touch fallback interaction profile is present")
	if touch != null:
		var bindings := {}
		for binding in touch.bindings:
			var action_name: String = binding.action.resource_name
			if not bindings.has(action_name): bindings[action_name] = []
			bindings[action_name].append(binding.binding_path)
		for key in ["ax_button", "by_button"]:
			var left := "x" if key == "ax_button" else "y"
			var right := "a" if key == "ax_button" else "b"
			check(bindings.get(key, []).has("/user/hand/left/input/" + left + "/click") and bindings.get(key, []).has("/user/hand/right/input/" + right + "/click"), "Quest button sides " + key)
		check(bindings.get("primary_click", []).has("/user/hand/left/input/thumbstick/click") and bindings.get("primary_click", []).has("/user/hand/right/input/thumbstick/click"), "L3/R3 are mapped to both thumbstick clicks")
		check(bindings.get("grip_click", []).has("/user/hand/left/input/squeeze/value") and bindings.get("grip_click", []).has("/user/hand/right/input/squeeze/value"), "both grips emit clicks")
		check(bindings.get("grip", []).has("/user/hand/left/input/squeeze/value") and bindings.get("grip", []).has("/user/hand/right/input/squeeze/value"), "both grips mapped")
		check(bindings.get("trigger", []).has("/user/hand/left/input/trigger/value") and bindings.get("trigger", []).has("/user/hand/right/input/trigger/value"), "L2/R2 are mapped to both rod-hand triggers")
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://test_vr_%s.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	check(is_equal_approx(game.camera.global_position.y, 2.0), "initial head above cabin floor before headset tracking")
	game._menu_system.show_main()
	check(game.player.position.is_equal_approx(game.world_definition.player_spawn), "main menu starts at the cabin spawn")
	check(not game._save_system._inside_cabin_object(), "cabin spawn is clear of furniture")
	var menu_offset: Vector3 = game.vr_ui_screen.global_position - game.camera.global_position
	check(menu_offset.dot(-game.camera.global_basis.z) > 0.5, "main menu is in front of the player")
	game.camera.rotation.y += PI
	game._session_system.update(0.016)
	check(game.camera.global_position.direction_to(game.vr_ui_screen.global_position).dot(-game.camera.global_basis.z) > 0.99, "late headset rotation recenters menu")
	game.camera.rotation.y -= PI
	game._menu_system.navigate_stick(-1)
	game._menu_system.navigate_stick(-1)
	check(game._menu_system.selection == 2, "held stick advances once from new game to controls")
	game.right_controller.button_pressed.emit("ax_button")
	check(game._menu_system.mode == "controls", "A confirms stick selection")
	game._menu_system.perform("controls_back")
	game.camera.position = Vector3(-2.0, 1.15, 1.1)
	game._session_system.update(0.016)
	check(game.camera.global_position.distance_to(game.world_definition.player_spawn + Vector3.UP * 2.0) < 0.001, "late XR offset is cancelled while startup menu is still open")
	var menu_pose: Transform3D = game.vr_ui_screen.global_transform
	game.camera.position = Vector3(0.35, 1.15, -0.5)
	game._session_system.update(0.016)
	check(game.camera.global_position.distance_to(game.world_definition.player_spawn + Vector3.UP * 2.0) < 0.001 and game.vr_ui_screen.global_transform.is_equal_approx(menu_pose), "startup remains centered without moving the menu")
	game._menu_system.close()
	check(game.camera.global_position.distance_to(game.player.global_position + Vector3.UP * 2.0) < 0.001, "late seated tracking cannot put camera below cabin")
	check(game.camera is XRCamera3D, "tracked stereo camera")
	check(not game.bar.visible, "energy bar is hidden")
	var spawn: Marker3D = game.get_node("Designer_house/PlayerSpawn")
	check((game.world_definition.player_spawn + Vector3.UP * 0.3).is_equal_approx(spawn.global_position), "spawn uses the cabin floor marker")
	var probe := PhysicsShapeQueryParameters3D.new()
	var probe_shape := SphereShape3D.new()
	probe_shape.radius = 0.13
	probe.shape = probe_shape
	probe.collision_mask = 1
	probe.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	probe.transform = Transform3D(Basis.IDENTITY, Vector3(8, 1.9, 7))
	check(game.get_world_3d().direct_space_state.intersect_shape(probe).is_empty(), "water beside the pier has no invisible head-blocking collider")
	check(game.left_controller.tracker == "left_hand" and game.right_controller.tracker == "right_hand", "controller trackers")
	check(game.vr_hand_anchors.size() == 2 and game.vr_hand_anchors[0].collision_mask == 1, "physical hand anchors collide with world")
	await physics_frame
	await physics_frame
	for i in 2:
		var controller: Node3D = game.left_controller if i == 0 else game.right_controller
		check(game.hand_visuals[i].global_position.distance_to(controller.global_position) < 0.1, "glove follows its controller")

	check(game.rod.get_parent() == game.boat_hull and game.rod.visible, "rod starts on the boat within reach of either hand")
	check(game.fish_model.name == "Fish1" and game.fish_model.get_child_count() >= 2, "downloaded fish is used in catch dialogue")
	var rod_model := game.rod.get_child(0) as Node3D
	check(rod_model.basis.x.normalized().dot(Vector3.FORWARD) > 0.99 and game.rod_tip.position.z < -1.5, "VR rod points forward and line starts at its tip")
	for oar_name in ["LeftOar", "RightOar"]:
		var paddle := game.boat_hull.get_node(oar_name).get_child(0) as Node3D
		var imported_mesh := paddle.get_child(0) as Node3D
		var blade_axis: Vector3 = (paddle.basis * imported_mesh.basis * Vector3.RIGHT).normalized()
		check(blade_axis.dot(Vector3.DOWN) > 0.99, "%s imported blade points vertically down" % oar_name)
	check(game.vr_ui_viewport != null and game.find_child("PixelArtRenderer", true, false) == null, "stereo UI without pixel viewport")
	game._position_vr_ui()
	var to_head: Vector3 = (game.camera.global_position - game.vr_ui_screen.global_position).normalized()
	var old_pose: Transform3D = game.camera.transform
	var panel_pose: Transform3D = game.vr_ui_screen.global_transform
	var catch_pose: Transform3D = game.fish_display.global_transform
	game.camera.rotate_y(0.7)
	game.camera.position.x += 0.18
	game._interaction_ui.sync_anchor()
	check(game.vr_ui_screen.global_transform.is_equal_approx(panel_pose), "panel stays in space on head movement")
	check(game.fish_display.global_transform.is_equal_approx(catch_pose), "catch stays in space on head movement")
	game.camera.transform = old_pose
	check(game.vr_ui_screen.global_basis.z.dot(to_head) > 0.99, "VR menu front faces the headset")
	game._show_sleep()
	check(game.vr_ui_screen.get_parent() == game.watch_label, "alarm belongs to the wrist")
	check(not game.hud.visible and not game.prompt.visible and not game.info.visible, "alarm is exclusive")
	game._on_vr_right_button("by_button")
	check(not game.sleep_open and game.vr_ui_screen.get_parent() == game._interaction_ui.anchor, "closing alarm releases the interface")
	game.map_open = true
	game._update_ui()
	check(game.vr_ui_screen.position.z > -1.0, "paper is at reading distance")
	game.map_open = false
	game._update_ui()
	check(is_equal_approx(game.vr_ui_screen.position.z, -game.ui_distance), "restore normal distance after paper")
	var watch = game.hand_visuals[0].find_child("WristWatch", true, false) as Node3D
	check(watch != null and watch.get_parent() is BoneAttachment3D and watch.get_parent().bone_name == "Wrist_L", "watch follows the animated wrist")
	var face: Vector3 = game.watch_label.global_position - watch.global_position
	check(watch.position.length() < 0.02 and face.dot(watch.global_basis.y) > 0.039, "watch sits at the glove wrist instead of beyond it")
	check(game.camera.get_node_or_null("VRPixelEffect") == null, "VR view is not covered by a screen-reading effect")
	game.camera.position = Vector3(0.3, 1.65, 0.2)
	var head_before: Vector3 = game.camera.global_position
	game._turn_vr(1.0, 0.25)
	check(absf(game.xr_origin.rotation.y + game.VR_TURN_SPEED * 0.25) < 0.001, "held stick turns smoothly at configured speed")
	check(game.camera.global_position.distance_to(head_before) < 0.001, "turn keeps head position fixed")
	check(game.left_controller.tracker == &"left_hand" and game.right_controller.tracker == &"right_hand", "controller trackers match hands")
	game.left_controller.button_pressed.emit("by_button")
	check(game.map_open, "Y opens map")
	game.map_hints = ["Первая заметка", "Вторая заметка", "Третья заметка"]
	game.left_controller.button_pressed.emit("ax_button")
	check(game.map_page == 1, "X opens map notes in VR")
	game._on_vr_left_button("ax_button")
	check(game.map_page == 2, "X advances to the next map notes")
	game._on_vr_left_button("by_button")
	game.right_controller.button_pressed.emit("ax_button")
	check(game.book_open, "A opens book")
	game._on_vr_right_button("ax_button")
	game.player.position = Vector3(0, 0, 5)
	game.boat_hull.rotation.y = 0.37
	var boat_yaw_before_boarding: float = game.boat_hull.rotation.y
	game._on_vr_left_button("ax_button")
	check(game.riding, "X boards boat")
	check(is_equal_approx(game.boat_hull.rotation.y, boat_yaw_before_boarding), "boarding does not turn the boat toward the player's gaze")
	var seat: Vector3 = game.boat.global_position + Basis(Vector3.UP, game.boat_hull.rotation.y) * Vector3(0, 0, -0.75)
	check(Vector2(game.camera.global_position.x - seat.x, game.camera.global_position.z - seat.z).length() < 0.001, "boarding places the tracked head at the rowing seat")
	check(absf(angle_difference(game.player.rotation.y, game.boat_hull.rotation.y + PI)) < 0.001, "boarding faces the bow")
	check(absf(game.camera.global_position.y - game._boat_system._seated_eye_height()) < 0.001, "VR eye height is calibrated to a seated position")
	game.camera.position += Vector3(0.35, 0.12, -0.22)
	game._update_boat_pose(0.016)
	check(is_equal_approx(Vector2(game.camera.global_position.x - seat.x, game.camera.global_position.z - seat.z).length(), 0.30), "lean limited to seat")
	check(is_equal_approx(game.camera.global_position.y - game._boat_system._seated_eye_height(), 0.10), "standing cannot raise seated head beyond limit")
	game.camera.position -= Vector3(0.35, 0.12, -0.22)
	var player_yaw_before: float = game.player.rotation.y
	game.boat_hull.rotation.y += 0.4
	game._update_boat_pose(0.016)
	check(absf(angle_difference(player_yaw_before, game.player.rotation.y) - 0.4) < 0.001, "boat rotation carries player orientation")
	seat = game.boat.global_position + Basis(Vector3.UP, game.boat_hull.rotation.y) * Vector3(0, 0, -0.75)
	check(Vector2(game.camera.global_position.x - seat.x, game.camera.global_position.z - seat.z).length() < 0.001, "boat rotation keeps the head over the seat")
	var oar := game.boat_hull.get_node("RightOar") as Node3D
	game.right_controller.global_position = oar.get_node("GripPoint").global_position
	game.right_controller.button_pressed.emit("primary_click")
	check(not game.vr_holding_oar[1], "stick does not grab an oar")
	game.right_controller.button_pressed.emit("trigger_click")
	check(not game.vr_holding_oar[1], "cast trigger cannot grab oar")
	game.right_controller.button_pressed.emit("grip_click")
	check(game.vr_holding_oar[1] and game._vr_system.sides[1] == 0, "Right grip takes left oar")
	game.left_controller.global_position = game.right_controller.global_position
	game.left_controller.button_pressed.emit("grip_click")
	check(not game.vr_holding_oar[0], "occupied handle cannot be stolen")
	game.right_controller.button_pressed.emit("grip_click")
	var blocker := StaticBody3D.new()
	var solid := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.12
	solid.shape = shape
	blocker.add_child(solid)
	game.add_child(blocker)
	blocker.global_position = oar.global_position.lerp(oar.get_node("BladeTip").global_position, 0.6)
	game.set_process(false)
	await physics_frame
	await physics_frame
	check(game._vr_system.shaft_blocked(oar), "shaft stops at solid scenery")
	blocker.free()
	var pivot_before: Vector3 = oar.position
	var grip_point := oar.get_node("GripPoint") as Node3D
	game.left_controller.global_position = grip_point.global_position
	game._on_vr_left_button("grip_click")
	check(game.vr_holding_oar[0] and game.hand_visuals[0].get_parent() == grip_point, "left grip locks the hand to the boat oar")
	game._on_vr_left_button("grip_click")
	check(not game.vr_holding_oar[0] and game.hand_visuals[0].get_parent() == game.left_controller, "second left grip releases the oar")
	check(not game._update_oar_grab(0, grip_point.global_position + Vector3(3, 0, 0), true, true), "cannot grab an oar from far away")
	check(game._update_oar_grab(0, grip_point.global_position, true, true), "hand can grab an oar near its handle")
	check(game._update_oar_grab(0, grip_point.global_position + Vector3(0, 0, 0.4), true, true), "moving hand keeps hold of the oar")
	check(oar.get_parent() == game.boat_hull and oar.position.is_equal_approx(pivot_before), "oar pivot remains attached to the boat")
	check(absf(oar.basis.x.y) < 0.001, "blade normal stays horizontal during sweep")
	var paddle := oar.get_child(0) as Node3D
	var hand_below: Vector3 = oar.global_position + game.boat_hull.global_basis * Vector3(0.6, -0.6, 0)
	game._update_oar_grab(0, hand_below, true, true)
	var blade_above: Vector3 = (oar.get_node("BladeTip") as Marker3D).global_position
	check(blade_above.y > game._water_height(blade_above.x, blade_above.z), "lowering handle lifts blade out of water without releasing")
	check(game.vr_holding_oar[0], "oar stays held while lifting blade")
	var hand_above: Vector3 = oar.global_position + game.boat_hull.global_basis * Vector3(-0.2, 1.0, 0)
	game._update_oar_grab(0, hand_above, true, true)
	var blade_below: Vector3 = (oar.get_node("BladeTip") as Marker3D).global_position
	check(blade_below.y < blade_above.y and blade_below.y < game._water_height(blade_below.x, blade_below.z), "raising handle lowers blade into water")
	check(not game._update_oar_grab(0, grip_point.global_position, false, true), "releasing grip releases the oar")
	check(oar.get_parent() == game.boat_hull and oar.position.is_equal_approx(pivot_before), "released oar stays attached to the boat")
	var backward_local: Vector3 = game.xr_origin.global_basis.inverse() * -game.boat_hull.global_basis.z.normalized()
	game.tuning.stroke_direction = 1.0
	check(game._row_hand_strength(0, Vector3.ZERO, true, 0.05) == 0.0, "grabbing an oar does not create a stroke")
	var stroke: float = game._row_hand_strength(0, backward_local * 0.08, true, 0.05)
	check(stroke > 0.5, "pulling the tracked hand backward creates a stroke")
	check(game._row_hand_strength(0, Vector3.ZERO, true, 0.05) < -0.5, "opposite stroke creates reverse force")
	check(game._row_hand_strength(0, Vector3.ZERO, false, 0.05) == 0.0, "released hand does not propel the boat")
	check(game._row_hand_strength(0, Vector3.ZERO, true, 0.05) == 0.0, "regrabbing resets the hand sample")
	check(game._row_hand_strength(0, backward_local * 2.0, true, 0.2) == 0.0, "tracking gap does not create rowing force")
	check(game._row_hand_strength(0, backward_local * 2.0, true, 0.05) == 0.0, "stationary hand after a tracking gap does not create a stroke")
	game._row_hand_strength(0, Vector3.ZERO, false, 0.05)
	game._row_hand_strength(0, Vector3.ZERO, true, 0.05)
	game.tuning.stroke_direction = -1.0
	check(game._row_hand_strength(0, backward_local * 0.08, true, 0.05) < -0.5, "stroke direction can be inverted while VR is running")
	game.tuning.stroke_direction = 1.0
	check(game._oar_water_force(1.0, -0.1, true) == 0.0, "raised blade creates no thrust")
	check(game._oar_water_force(-1.0, 0.3, true) < 0.0, "submerged reverse stroke creates reverse thrust")
	var rowing = game._vr_system.rowing
	game.boat_velocity = game.boat_hull.global_basis.z * 2.0
	game.boat_yaw_velocity = 0.0
	rowing.wet = [1.0, 0.0]
	check(rowing.braking(game, 0) < 0 and rowing.braking(game, 1) == 0, "only immersed blade brakes forward travel")
	rowing.wet = [0.0, 0.0]
	check(rowing.sample(game, oar, 0, 1.0, -0.5, true, true, 0.016) == 0, "dry blade produces no drive")
	game.boat.position = Vector3(0, 0, -5)
	game.boat_hull.rotation = Vector3.ZERO
	game.boat_velocity = Vector3.ZERO
	game.boat_yaw_velocity = 0.0
	game._advance_rowing_boat(0.1, 1.0, 1.0)
	check(game.boat_velocity.z > 0 and absf(game.boat_yaw_velocity) < 0.001, "equal strokes push forward without turning")
	game.boat_velocity = Vector3.ZERO
	game._advance_rowing_boat(0.1, -1.0, -1.0)
	check(game.boat_velocity.z < 0, "opposite strokes move the boat backward")
	game.boat_yaw_velocity = 0.0
	game._advance_rowing_boat(0.1, 1.0, 0.0)
	check(game.boat_yaw_velocity < 0, "left stroke turns bow toward player right")
	game.boat_yaw_velocity = 0.0
	game._advance_rowing_boat(0.1, 0.0, 1.0)
	check(game.boat_yaw_velocity > 0, "right stroke turns bow toward player left")
	game.boat_velocity = Vector3.ZERO
	game.boat_yaw_velocity = 0.0
	game.vr_oar_force = [stroke, stroke]
	game._move_boat(0.1)
	check(game.boat_velocity.length() > 0.0, "rowing propels the boat")
	game.boat_velocity = Vector3.ZERO
	game._advance_boat(1.0, Vector2(0, -1))
	game._update_boat_pose(1.0)
	seat = game.boat.global_position + Basis(Vector3.UP, game.boat_hull.rotation.y) * Vector3(0, 0, -0.75)
	check(Vector2(game.camera.global_position.x - seat.x, game.camera.global_position.z - seat.z).length() < 0.001, "tracked head stays over the moving boat seat")
	var bow_direction: Vector3 = game.boat_hull.global_basis.z
	bow_direction.y = 0
	check(bow_direction.normalized().dot(game.boat_velocity.normalized()) > 0.8, "boat bow faces its direction of travel")
	game.boat.position = Vector3(98, 0, 15)
	game._on_vr_left_button("ax_button")
	check(not game.rod_mode, "X never picks up the rod")
	game.right_controller.global_position = game.rod.global_position
	game._on_vr_right_button("primary_click")
	check(not game.rod_mode, "stick cannot pick up rod")
	game._on_vr_right_button("trigger_click")
	check(not game.rod_mode, "casting trigger cannot pick up rod")
	game._on_vr_right_button("grip_click")
	check(game.rod_mode and game.vr_rod_hand == 1 and game.state == "idle", "pickup cannot cast")
	game._on_vr_right_button("primary_click")
	check(game.rod_mode, "stick cannot stow rod")
	game._update_vr_trigger(0.8)
	check(game.vr_trigger_pressed and game.state == "idle", "squeeze opens bail without casting")
	game._update_vr_trigger(0.0)
	check(game.state == "idle", "stationary release cancels")
	game._update_vr_trigger(0.8)
	game._vr_fishing_system.swing = Vector3(1,2,-4)
	game._update_vr_trigger(0.5)
	check(game.state == "idle", "partial release keeps bail open")
	game._update_vr_trigger(0.1)
	check(game.state == "casting" and game.vr_cast_velocity == Vector3(1,2,-4), "release transfers swing velocity")
	game._update_vr_trigger(0.8)
	check(game.state == "idle" and game.rod_mode and not game.bobber.visible, "squeeze again recalls bobber")
	game._update_vr_trigger(0.1)
	game._fishing_action()
	game.state = "bite"
	game._update_vr_trigger(0.2)
	game._update_vr_trigger(0.8)
	check(game.state == "bite", "trigger does not hook a biting fish")
	game._update_vr_trigger(0.2)
	game.left_controller.global_position = game.reel_crank.get_node("Handle").global_position
	game._on_vr_left_button("primary_click")
	check(game.state == "bite", "stick cannot hook fish")
	game._on_vr_left_button("grip_click")
	game._on_vr_hand_released("grip_click", 1)
	check(game.state == "reeling" and game.vr_reel_grip, "reel grip enables water target")
	game.progress = 0.5
	game._fishing_system._update_fishing_visuals()
	game._update_ui()
	check(not game.holding_zone.visible and not game.bar.visible and game.fish_wake.visible, "fish wake replaces radial progress")
	game._menu_system.open("pause")
	game._on_vr_hand_released("grip_click", 0)
	game._menu_system.close()
	check(game.state == "reeling" and game.vr_reel_grip, "menu release does not lose fish")
	var reel = game._vr_fishing_system
	reel._update_reel_position(game.reel_crank.position + Vector3.UP*0.1, 0.016)
	reel._update_reel_position(Vector3.ZERO, 1.0)
	reel._update_reel_position(game.reel_crank.position + Vector3.BACK*0.1, 0.016)
	check(not game.vr_reel_active and game.vr_reel_rate == 0, "tracking gap starts with a fresh reel sample")
	game._on_vr_hand_released("grip_click", 0)
	check(game.state == "idle" and not game.vr_reel_grip, "releasing reel loses fish")
	game.state = "dialogue"
	game.current_type = "other"
	game.current_dialogue_id = "other"
	game._narrative_system.start("other")
	game.current_fish = "Test"
	game._update_ui()
	var speech_pose: Transform3D = game.vr_ui_screen.global_transform
	var fish_pose: Transform3D = game.fish_display.global_transform
	var head_pose: Transform3D = game.camera.transform
	game.camera.rotate_y(-0.45)
	game.camera.position.z += 0.1
	game._update_ui()
	check(game.vr_ui_screen.global_transform.is_equal_approx(speech_pose), "dialogue stays in space")
	check(game.fish_display.global_transform.is_equal_approx(fish_pose), "speaking fish stays in space")
	game.camera.transform = head_pose
	game._on_vr_right_button("by_button")
	check(game.state == "idle" and game.pending_fish.size() == 1, "B keeps fish")
	for i in range(6): game.pending_fish.append({"name": "Вид %d" % i, "type": "other"})
	game.left_controller.global_position = game.box_lid.to_global(Vector3(0,0.1,0.17))
	game._on_vr_left_button("trigger_click")
	check(not game.box_open, "casting trigger cannot open box")
	game._on_vr_left_button("grip_click")
	check(game.box_open, "grip opens box")
	game._on_vr_left_button("menu_button")
	check(game._menu_system.root.visible and not game.box_open, "pause opens and closes catch box in VR")
	await process_frame
	await process_frame
	game._menu_system.update_vr_input()
	check(game.hand_visuals.size() == 2, "both tracked glove nodes exist")
	var screen: MeshInstance3D = game.vr_ui_screen
	var button: Button = game._menu_system.buttons[1]
	var uv: Vector2 = button.get_global_rect().get_center() / Vector2(game.vr_ui_viewport.size)
	var quad: QuadMesh = screen.mesh
	var target: Vector3 = screen.to_global(Vector3((uv.x-0.5)*quad.size.x, (0.5-uv.y)*quad.size.y, 0))
	var controller_pose: Transform3D = game.left_controller.global_transform
	game.vr_simulator = true
	game._menu_system.update_vr_input()
	check(game.hand_visuals[0].visible and game.hand_visuals[1].visible, "hands remain visible in paused VR menus")
	game.left_controller.global_position = target + screen.global_basis.z.normalized() * 0.4
	game.left_controller.global_basis = Basis.looking_at(target-game.left_controller.global_position, Vector3.UP)
	game._menu_system.update_vr_input()
	check(game._menu_system.hovered == 1, "controller ray highlights the pointed button")
	game._menu_system.update_trigger(0, 0.0)
	check(game._menu_system.update_trigger(0, 1.0), "index trigger confirms the pointed menu item")
	check(not game._menu_system.update_trigger(0, 1.0), "held trigger cannot confirm twice")
	game.left_controller.global_transform = controller_pose
	game.vr_simulator = false
	var pause_pose: Transform3D = game.camera.global_transform
	var menu_anchor: Transform3D = game.vr_ui_screen.global_transform
	var paused_clock: float = game.clock_minutes
	game.camera.position += Vector3(0.15, 0.05, 0.2)
	game.camera.rotation.y += 0.2
	game._session_system.update(0.016)
	check(not game.camera.global_transform.is_equal_approx(pause_pose), "natural head tracking remains active")
	check(game.vr_ui_screen.global_transform.is_equal_approx(menu_anchor), "menu stays stationary")
	check(paused and game.clock_minutes == paused_clock, "simulation is paused")
	game._on_vr_left_button("menu_button")
	game.left_controller.global_position = game.box_lid.to_global(Vector3(0,0.1,0.17))
	game._on_vr_left_button("grip_click")
	game._on_vr_left_button("by_button")
	check(game.box_open and game.box_page == 1 and game._interaction_ui.lid_label.text.contains("Вид 5"), "Y opens next catch box page")
	game.left_controller.global_position = game.box_lid.to_global(Vector3(0,0.1,0.17))
	game._on_vr_left_button("grip_click")
	check(not game.box_open, "grip closes catch box")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	# The dummy mixer drains stopped WAV voices on its own thread.
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in game.find_children("*", kind, true, false): player.stop()
	await create_timer(0.15, true, false, true).timeout
	game.queue_free()
	await process_frame
	await process_frame
	print("PASS: VR rig, menus, boat, casting, hooking and fish choice" if failures == 0 else "VR failures: %d" % failures)
	quit(1 if failures else 0)
