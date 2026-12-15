extends RefCounted

const Art = preload("res://prototype_art.gd")
const ModelAlignment = preload("res://scenes/models/model_alignment.gd")
var game

func _init(owner):
	game = owner

func validate_layout(layout: Node) -> PackedStringArray:
	var issues := PackedStringArray()
	var ids := {}
	var reachable_friends := {}
	var expected_story_flags := {}
	for story_entry in game._narrative_system.story_config.get("entries", []):
		if story_entry is Dictionary:
			expected_story_flags[str(story_entry.get("dialogue", ""))] = str(story_entry.get("flag", ""))
	if str(layout.world_id).strip_edges().is_empty():
		issues.append("у локации нет постоянного world_id для сохранений")
	if layout.use_collision_landing or layout.use_collision_boat:
		var has_solid := false
		for body in layout.find_children("*", "StaticBody3D", true, false):
			if body.collision_layer & 1 and _has_collision_shape(body):
				has_solid = true
				break
		if not has_solid:
			issues.append("включены коллизии берега/лодки, но в локации нет StaticBody3D со слоем 1 и CollisionShape3D")
	if layout.water_bounds.size.x <= 0.0 or layout.water_bounds.size.y <= 0.0:
		issues.append("границы воды должны иметь положительный размер")
	if layout.water_size.x <= 0.0 or layout.water_size.y <= 0.0 or layout.map_extent <= 0.0:
		issues.append("размеры воды и карты должны быть положительными")
	if not layout.water_bounds.has_point(Vector2(layout.boat_spawn.x, layout.boat_spawn.z)):
		issues.append("точка лодки находится за границами воды")
	if not layout.water_bounds.has_point(layout.rescue_location):
		issues.append("место спасения находится за границами воды")
	for zone in layout.fishing_zones:
		if not zone is Dictionary:
			issues.append("участок должен быть словарём с ID и координатами")
			continue
		var id = str(zone.get("id", ""))
		if id.is_empty():
			issues.append("у участка нет ID")
		elif ids.has(id):
			issues.append("повторяется ID участка: " + id)
		else:
			ids[id] = zone
		if not zone.get("center") is Vector2:
			issues.append("у участка %s нет координат Vector2" % id)
		elif not layout.water_bounds.has_point(zone.center):
			issues.append("участок %s находится за границами воды" % id)
		if float(zone.get("radius", 9.0)) <= 0.0:
			issues.append("у участка %s радиус должен быть положительным" % id)
		var dialogue_ids: Array = []
		for key in ["friend_dialogue", "boss_dialogue"]:
			if zone.has(key): dialogue_ids.append(zone[key])
		if zone.has("friend_dialogue"):
			reachable_friends[str(zone.friend_dialogue)] = true
		var friend_pool: Variant = zone.get("friend_pool", [])
		if not friend_pool is Array:
			issues.append("участок %s: friend_pool должен быть списком" % id)
			friend_pool = []
		for fish in friend_pool:
			if fish is Dictionary:
				if fish.has("dialogue"):
					dialogue_ids.append(fish.dialogue)
					reachable_friends[str(fish.dialogue)] = true
					var expected_flag := str(expected_story_flags.get(str(fish.dialogue), ""))
					if not expected_flag.is_empty() and str(fish.get("story_flag", "")) != expected_flag:
						issues.append("участок %s: рыба %s должна иметь story_flag %s" % [id, fish.get("name", ""), expected_flag])
				if fish.get("dialogues", []) is Array:
					dialogue_ids.append_array(fish.get("dialogues", []))
					for variant in fish.get("dialogues", []): reachable_friends[str(variant)] = true
		for dialogue_id in dialogue_ids:
			if not game._narrative_system.dialogues.has(str(dialogue_id)):
				issues.append("участок %s ссылается на отсутствующий диалог: %s" % [id, dialogue_id])
	for id in layout.rescue_required_bosses:
		if not ids.has(id) or str(ids[id].get("boss", "")).is_empty():
			issues.append("условие финала ссылается на отсутствующего главаря: " + id)
	for story_entry in game._narrative_system.story_config.get("entries", []):
		if story_entry is Dictionary and not reachable_friends.has(str(story_entry.get("dialogue", ""))):
			issues.append("основная история %s недоступна на карте: добавьте рыбу в friend_pool" % story_entry.get("dialogue", ""))
	var return_encounter := str(game._narrative_system.story_config.get("return_encounter", ""))
	if not return_encounter.is_empty() and not reachable_friends.has(return_encounter):
		issues.append("повторная встреча %s недоступна на карте" % return_encounter)
	return issues

func _has_collision_shape(node: Node) -> bool:
	for child in node.get_children():
		if child is CollisionShape3D and not child.disabled and child.shape != null:
			return true
		if _has_collision_shape(child): return true
	return false

func _build_world() -> void:
	game.world_definition = game.world_layout.instantiate()
	game.add_child(game.world_definition)
	for issue in validate_layout(game.world_definition):
		push_warning("Локация: " + issue)
	game.ZONES = game.world_definition.fishing_zones.duplicate(true)
	game.BOAT_MOORING = game.world_definition.boat_spawn
	var alignment: ModelAlignment = game.world_definition.model_alignment
	var environment = WorldEnvironment.new()
	var env = Environment.new()
	game.scene_environment = env
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	game.scene_sky = sky
	game.day_sky_material = load("res://Materials/EA_Sky_Meadow.tres") as Material
	var stars = ShaderMaterial.new()
	stars.shader = load("res://SkyStar.gdshader")
	game.night_sky_material = stars
	sky.sky_material = game.day_sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.86, 0.89)
	env.ambient_light_energy = 0.8
	environment.environment = env
	game.add_child(environment)
	game.sunlight = DirectionalLight3D.new()
	game.sunlight.rotation_degrees = Vector3(-55, -35, 0)
	game.sunlight.light_energy = 1.2
	game.sunlight.shadow_enabled = true
	game.add_child(game.sunlight)
	game.home_light = OmniLight3D.new()
	game.home_light.position = game.world_definition.home_light_position
	game.home_light.light_color = Color(1.0, 0.66, 0.36)
	game.home_light.omni_range = 10.0
	game.add_child(game.home_light)
	_create_water()
	if game.world_definition.use_prototype_environment:
		_build_prototype_environment()
	game.boat = Node3D.new()
	game.boat.position = game.world_definition.boat_spawn
	game.add_child(game.boat)
	game.boat_hull = Node3D.new()
	game.boat_hull.rotation.y = deg_to_rad(game.world_definition.boat_spawn_yaw_degrees)
	game.boat.add_child(game.boat_hull)
	var boat_asset = (load("res://GLB/Models/boat.glb") as PackedScene).instantiate() as Node3D
	boat_asset.name = "DesignerBoat"
	# Model's pointed bow is +X; the boat's forward axis is +Z.
	boat_asset.rotation_degrees.y = alignment.boat_visual_yaw_degrees
	boat_asset.position.y = alignment.boat_visual_height
	game.boat_hull.add_child(boat_asset)
	for side in [-1.0, 1.0]:
		var pivot = Node3D.new()
		pivot.name = "LeftOar" if side < 0 else "RightOar"
		pivot.position = Vector3(side * 0.682, 0.566 + alignment.boat_visual_height, -0.36)
		pivot.rotation.z = side * 0.85
		game.boat_hull.add_child(pivot)
		var paddle = Node3D.new()
		paddle.name = "PaddleVisual"
		pivot.add_child(paddle)
		var paddle_mesh = _mesh_from_asset("res://GLB/Models/veslo.glb")
		# The model's blade is +X. Rotate it down from the fixed oarlock.
		paddle_mesh.rotation_degrees = alignment.oar_visual_rotation_degrees
		paddle_mesh.scale = Vector3.ONE * alignment.oar_visual_scale
		paddle_mesh.position.y = 0.69
		paddle.add_child(paddle_mesh)
		var blade_tip = Marker3D.new()
		blade_tip.name = "BladeTip"
		blade_tip.position.y = 0.69 - alignment.oar_native_length * alignment.oar_visual_scale
		pivot.add_child(blade_tip)
		var grip_point = Marker3D.new()
		grip_point.name = "GripPoint"
		grip_point.position.y = 0.70
		pivot.add_child(grip_point)
		var highlight := OmniLight3D.new()
		highlight.name = "Highlight"
		highlight.light_color = Color(1, 0.8, 0.35)
		highlight.omni_range = 0.22
		highlight.visible = false
		grip_point.add_child(highlight)
		var water_fx = Node3D.new()
		water_fx.name = "OarWaterEffect"
		game.add_child(water_fx)
		_add_ring(water_fx, 0.22, 0.025, Color(0.68, 0.9, 0.87))
		water_fx.visible = false
		game.oar_water_fx.append(water_fx)
	game.catch_box = (load("res://GLB/Models/box.glb") as PackedScene).instantiate() as Node3D
	game.catch_box.name = "CatchBox"
	# Model geometry is offset in its source file; bring the box centre to the hull.
	game.catch_box.position = alignment.catch_box_position
	game.boat_hull.add_child(game.catch_box)
	game.box_lid = game.catch_box.find_child("Lid*", true, false) as Node3D
	game.boat_blocker = _add_solid_box(game.boat, Vector3(0, 0.45, -0.12), Vector3(1.5, 0.9, 4.0))
	game.boat_wake = Node3D.new()
	game.add_child(game.boat_wake)
	_add_ring(game.boat_wake, 1.15, 0.035, Color(0.52, 0.73, 0.70))
	_add_ring(game.boat_wake, 1.48, 0.025, Color(0.42, 0.64, 0.63))
	game.boat_wake.visible = false
	game.player = CharacterBody3D.new()
	game.player.position = game.world_definition.player_spawn
	game.add_child(game.player)
	var player_shape = CollisionShape3D.new()
	var capsule = CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.45
	player_shape.shape = capsule
	player_shape.position.y = 1.025
	game.player.add_child(player_shape)
	if game.vr_active:
		game.xr_origin = XROrigin3D.new()
		game.player.add_child(game.xr_origin)
		game.camera = XRCamera3D.new()
		game.xr_origin.add_child(game.camera)
		if game.vr_simulator:
			game.camera.position.y = 1.65
		game.left_controller = game._make_controller("left_hand")
		game.right_controller = game._make_controller("right_hand")
		game.left_controller.button_pressed.connect(game._on_vr_left_button)
		game.right_controller.button_pressed.connect(game._on_vr_right_button)
		game.left_controller.button_released.connect(game._on_vr_hand_released.bind(0))
		game.right_controller.button_released.connect(game._on_vr_hand_released.bind(1))
	else:
		game.camera = Camera3D.new()
		game.camera.position.y = 1.65
		game.player.add_child(game.camera)
	game.camera.current = true
	game.rescue_blessing_light = OmniLight3D.new()
	game.rescue_blessing_light.name = "RescueBlessingLight"
	game.rescue_blessing_light.position = Vector3(0, 0.3, -1.5)
	game.rescue_blessing_light.light_color = Color(1.0, 0.88, 0.60)
	game.rescue_blessing_light.light_energy = 0.0
	game.rescue_blessing_light.omni_range = 6.0
	game.camera.add_child(game.rescue_blessing_light)
	# A simple rod stays visible at the bottom right of the view.
	game.rod = Node3D.new()
	if game.vr_active:
		game.rod.position = alignment.rod_vr_stow_position
		game.rod.rotation_degrees = alignment.rod_vr_stow_rotation_degrees
		game.boat_hull.add_child(game.rod)
	else:
		game.rod.position = alignment.rod_desktop_position
		game.camera.add_child(game.rod)
	var rod_asset = _mesh_from_asset("res://GLB/Models/udochka.glb")
	if game.vr_active:
		# The designer rod extends along +X; align its handle to the grip.
		rod_asset.rotation_degrees = alignment.rod_vr_rotation_degrees
		rod_asset.position = alignment.rod_vr_model_offset
	else:
		rod_asset.rotation_degrees = alignment.rod_desktop_rotation_degrees
	game.rod.add_child(rod_asset)
	game.rod_tip = Node3D.new()
	game.rod_tip.position = alignment.rod_vr_tip if game.vr_active else alignment.rod_desktop_tip
	game.rod.add_child(game.rod_tip)
	game.reel_crank = Node3D.new()
	game.reel_crank.name = "ReelCrank"
	var handle := Marker3D.new()
	handle.name = "Handle"
	handle.position = Vector3(0,0.09,0)
	game.reel_crank.add_child(handle)
	game.reel_crank.position = alignment.rod_vr_reel if game.vr_active else alignment.rod_desktop_reel
	game.rod.add_child(game.reel_crank)
	# The spool axle runs across the rod. Offset the crank beyond the flange.
	var metal := Color(0.18, 0.20, 0.19)
	var spindle := Art.cylinder(game.reel_crank, 0.007, 0.007, 0.024, Vector3(-0.012,0,0), metal)
	spindle.rotation.z = PI/2
	Art.cylinder(game.reel_crank, 0.006, 0.006, 0.065, Vector3(-0.024,0.0325,0), metal)
	handle.position = Vector3(-0.048,0.065,0)
	var knob := Art.cylinder(game.reel_crank, 0.012, 0.012, 0.048, handle.position, Color(0.35,0.23,0.12))
	knob.rotation.z = PI/2
	if game.vr_active:
		var bail := Node3D.new()
		bail.name = "Bail"
		game.rod.add_child(bail)
		bail.position = Vector3(0, alignment.rod_vr_reel.y, alignment.rod_vr_reel.z)
		var prev := Vector3(-0.031,0,0)
		for j in range(1,11):
			var t := PI * j / 10.0
			var point := Vector3(-0.031*cos(t),0,-0.06*sin(t))
			var wire := Art.cylinder(bail,0.0016,0.0016,prev.distance_to(point)+0.0006,(prev+point)/2,Color("d9b670"))
			wire.quaternion = Quaternion(Vector3.UP,(point-prev).normalized())
			prev = point
	game.fish_display = Node3D.new()
	game.fish_display.position = Vector3(0, 0.45, -2.0)
	game.camera.add_child(game.fish_display)
	game.fish_model = _make_downloaded_fish(game.fish_display)
	game.boss_model = Art.make_fish(game.fish_display, Color(0.42, 0.43, 0.26), true)
	game.boss_model.visible = false
	game.rescue_cage = Node3D.new()
	game.rescue_cage.name = "RescueCage"
	game.fish_display.add_child(game.rescue_cage)
	for x in [-0.5, 0.5]:
		for z in [-0.3, 0.3]:
			Art.cylinder(game.rescue_cage, 0.025, 0.025, 0.8, Vector3(x, 0, z), Color(0.35, 0.29, 0.20))
	for y in [-0.4, 0.4]:
		for z in [-0.3, 0.3]:
			_box(game.rescue_cage, Vector3(0, y, z), Vector3(1.05, 0.04, 0.04), Color(0.35, 0.29, 0.20))
		for x in [-0.5, 0.5]:
			_box(game.rescue_cage, Vector3(x, y, 0), Vector3(0.04, 0.04, 0.65), Color(0.35, 0.29, 0.20))
	var prisoner = Art.make_fish(game.rescue_cage, Color(0.85, 0.72, 0.32))
	prisoner.scale = Vector3.ONE * 0.5
	var rescue_light := OmniLight3D.new()
	rescue_light.light_color = Color(1.0, 0.8, 0.45)
	rescue_light.light_energy = 1.5
	rescue_light.omni_range = 3.0
	game.rescue_cage.add_child(rescue_light)
	game.rescue_cage.visible = false
	game.fish_display.visible = false
	game.bobber = Node3D.new()
	game.add_child(game.bobber)
	Art.ellipsoid(game.bobber, Vector3(0.11, 0.15, 0.11), Vector3.ZERO, Color(0.8, 0.78, 0.66))
	Art.ellipsoid(game.bobber, Vector3(0.105, 0.07, 0.105), Vector3(0, 0.10, 0), Color(0.78, 0.12, 0.08))
	Art.cylinder(game.bobber, 0.014, 0.014, 0.25, Vector3(0, 0.25, 0), Color(0.16, 0.12, 0.08))
	game.bobber.visible = false
	_create_fishing_visuals()
	if game.world_definition.use_prototype_environment: _build_campfire()
	game.collection_root = Node3D.new()
	game.collection_root.name = "FishCollection"
	game.add_child(game.collection_root)

func _asset_bounds(node: Node, parent_transform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var transform: Transform3D = parent_transform * node.transform if node is Node3D else parent_transform
	var bounds: AABB = transform * node.get_aabb() if node is MeshInstance3D else AABB()
	for child in node.get_children():
		var child_bounds = _asset_bounds(child, transform)
		if child_bounds.size.length() > 0.0:
			bounds = child_bounds if bounds.size.length() == 0.0 else bounds.merge(child_bounds)
	return bounds

func _place_fbx(name: String, position: Vector3, yaw: float) -> Node3D:
	var asset = (load("res://GLB/Models/%s.fbx" % name) as PackedScene).instantiate() as Node3D
	var bounds = _asset_bounds(asset)
	var holder = Node3D.new()
	holder.name = "Designer_" + name
	holder.position = position
	holder.rotation.y = yaw
	asset.position = -bounds.get_center() + Vector3(0, bounds.size.y * 0.5, 0)
	holder.add_child(asset)
	game.add_child(holder)
	return holder

func _build_prototype_environment() -> void:
	_box(game, Vector3(0, -0.05, 17), Vector3(32, 0.5, 14), Color(0.34, 0.46, 0.26))
	_box(game, Vector3(0, 0.14, 9), Vector3(3.0, 0.3, 10), Color(0.52, 0.33, 0.19))
	_box(game, Vector3(0, 0.15, 20), Vector3(9, 0.3, 7), Color(0.52, 0.33, 0.20))
	var house = _place_fbx("house", Vector3(0, 0.3, 20), PI)
	house.scale = Vector3.ONE
	Art.decorate_land(game)
	# Book and clock stand on separate furniture, close enough to interact.
	_box(game, Vector3(-2.15, 0.5, 21), Vector3(1.4, 0.9, 1.0), Color(0.37, 0.23, 0.14))
	_box(game, Vector3(-2.15, 1.0, 21), Vector3(0.7, 0.12, 0.5), Color(0.84, 0.77, 0.57))
	_place_fbx("bed", Vector3(2.15, 0.36, 21.0), 0.0)
	var chair = _place_fbx("chair", Vector3(-1.3, 0.3, 21.2), PI / 2.0)
	_place_fbx("chuchelnizy", Vector3(0, 1.3, 22.26), PI / 2.0)
	_box(game, Vector3(0, 2.1, 22.36), Vector3(3.5, 0.9, 0.1), Color(0.26, 0.20, 0.13))
	# Match the visible walls, doorway, and furniture with solid shapes.
	_add_solid_box(game, Vector3(-2.97, 1.7, 20), Vector3(0.18, 3.4, 5.2))
	_add_solid_box(game, Vector3(2.97, 1.7, 20), Vector3(0.18, 3.4, 5.2))
	_add_solid_box(game, Vector3(0, 1.7, 22.55), Vector3(6, 3.4, 0.18))
	_add_solid_box(game, Vector3(-1.95, 1.7, 17.62), Vector3(2.1, 3.4, 0.18))
	_add_solid_box(game, Vector3(1.95, 1.7, 17.62), Vector3(2.1, 3.4, 0.18))
	_add_solid_box(game, Vector3(-2.15, 0.5, 21), Vector3(1.4, 0.9, 1.0))
	_add_solid_box(game, Vector3(2.15, 0.71, 21), Vector3(1.1, 0.7, 2.2))
	var chair_bounds = _asset_bounds(chair)
	var chair_collision = _add_solid_box(game, chair_bounds.get_center(), chair_bounds.size)
	chair_collision.name = "ChairCollider"
	# Water either side of the narrow pier is outside the walking area.
	_add_solid_box(game, Vector3(-8.75, 0.9, 7), Vector3(14.5, 2, 6))
	_add_solid_box(game, Vector3(8.75, 0.9, 7), Vector3(14.5, 2, 6))
	# Reeds mark the first fishing spot. Their silhouettes are visible from the dock.
	Art.make_bank(game)
	_build_extra_areas()
	for beacon_pos in [Vector3(0, 0.25, -15), Vector3(-33, 0.25, -13), Vector3(33, 0.25, -13)]:
		_build_beacon(beacon_pos)
	for i in range(15):
		var x = float(i - 7) * 1.3
		var reed = Node3D.new()
		reed.position = Vector3(x, 0, -16.7 + float(i % 3) * 0.35)
		reed.name = "Reed%d" % i
		game.add_child(reed)
		Art.cylinder(reed, 0.045, 0.025, 2.2, Vector3(0, 1.1, 0), Color(0.35, 0.43, 0.18))
		Art.ellipsoid(reed, Vector3(0.105, 0.34, 0.105), Vector3(0, 2.0, 0), Color(0.27, 0.18, 0.10))
		game.reeds.append(reed)

func _mesh_from_asset(path: String) -> Node3D:
	var source = (load(path) as PackedScene).instantiate() as Node3D
	var imported = _find_mesh(source)
	# Preserve the entire imported scene, including additional designer meshes.
	# Existing calibration uses the first mesh's local coordinates, so cancel
	# its accumulated import transform without flattening the remaining parts.
	var first_mesh_transform := Transform3D.IDENTITY
	var current: Node = imported
	while current != null:
		if current is Node3D: first_mesh_transform = current.transform * first_mesh_transform
		if current == source: break
		current = current.get_parent()
	var visual := Node3D.new()
	var normalization := Node3D.new()
	normalization.transform = first_mesh_transform.affine_inverse()
	visual.add_child(normalization)
	normalization.add_child(source)
	return visual

func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D: return node
	for child in node.get_children():
		var found = _find_mesh(child)
		if found: return found
	return null

func play_rescue_blessing() -> void:
	if is_instance_valid(game.rescue_blessing_tween): game.rescue_blessing_tween.kill()
	game.rescue_blessing_light.light_energy = 0.0
	game.rescue_blessing_tween = game.create_tween()
	game.rescue_blessing_tween.tween_property(game.rescue_blessing_light, "light_energy", 1.8, 0.7)
	game.rescue_blessing_tween.tween_interval(0.7)
	game.rescue_blessing_tween.tween_property(game.rescue_blessing_light, "light_energy", 0.0, 1.6)

func _make_downloaded_fish(parent: Node3D) -> Node3D:
	var fish = Node3D.new()
	fish.name = "Fish1"
	parent.add_child(fish)
	var model = (load("res://GLB/fish1.glb") as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * game.world_definition.model_alignment.fish_model_scale
	model.rotation_degrees.y = game.world_definition.model_alignment.fish_model_yaw_degrees
	fish.add_child(model)
	# Keep the existing animation interface; this model has no separate tail.
	var tail = Node3D.new()
	tail.name = "Tail"
	fish.add_child(tail)
	return fish

func _apply_vr_texture_filter(node: Node) -> void:
	# Keep texture edges sharp without sampling the XR screen buffer.
	if node is MeshInstance3D:
		var mesh_node = node as MeshInstance3D
		if mesh_node.mesh:
			for surface in range(mesh_node.mesh.get_surface_count()):
				var material = mesh_node.get_active_material(surface) as BaseMaterial3D
				if material and material.albedo_texture:
					material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	for child in node.get_children():
		_apply_vr_texture_filter(child)

func _setup_pixel_renderer() -> void:
	# Keep the existing world and input in the main viewport; the addon renders
	# the same 3D world through its own low-resolution camera. UI stays legible.
	var layer = CanvasLayer.new()
	layer.layer = 1
	game.add_child(layer)
	game.pixel_renderer = load("res://addons/pixel_art_renderer/scripts/pixel_art_renderer.gd").new()
	game.pixel_renderer.name = "PixelArtRenderer"
	layer.add_child(game.pixel_renderer)
	game.pixel_renderer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	game.pixel_renderer.position = Vector2.ZERO
	game.pixel_renderer.size = game.get_viewport().get_visible_rect().size
	game.pixel_renderer.virtual_width = 480
	game.pixel_renderer.virtual_height = 270
	game.pixel_renderer.target_fps = 60.0
	game.pixel_renderer.color_levels = 18.0
	game.pixel_renderer.dither_mode = 0
	game.pixel_renderer.outline_enabled = false
	var pixel_viewport = game.pixel_renderer.get_node("PixelSubViewport") as SubViewport
	pixel_viewport.world_3d = game.get_viewport().world_3d
	game.pixel_camera = Camera3D.new()
	pixel_viewport.add_child(game.pixel_camera)
	game.pixel_camera.current = true
	game.pixel_camera.global_transform = game.camera.global_transform
	game.pixel_camera.fov = game.camera.fov

func _build_extra_areas() -> void:
	for side in [-1.0, 1.0]:
		var x: float = side * 37.0
		_box(game, Vector3(x, -0.05, -18), Vector3(17, 0.5, 9), Color(0.28, 0.38, 0.22))
		for i in range(4):
			var tree_pos = Vector3(x - 6.0 + i * 4.0, 0.2, -20.0 + float(i % 2) * 1.3)
			var model = "Trees/EM_Tree1a_PRE" if i % 2 == 0 else "Trees/EM_Tree3a_PRE"
			Art.nature_asset(game, model, tree_pos, 0.55 + 0.05 * i, i * 1.4)
		for i in range(4):
			Art.nature_asset(game, "Rock/EA_Env_Rock_01b_PRE", Vector3(x - 6 + i * 4, 0.2, -14.4), 0.5, i)
		if side < 0:
			# A broken jetty is the landmark for the second fishing spot.
			_box(game, Vector3(x, 0.36, -13.8), Vector3(2.5, 0.24, 4.5), Color(0.40, 0.26, 0.15))
			for i in range(3):
				Art.cylinder(game, 0.13, 0.12, 1.7, Vector3(x + (i - 1) * 1.1, 0.5, -11.6), Color(0.32, 0.24, 0.17))
		else:
			# A fallen trunk distinguishes the third spot from the reed bed.
			var trunk = Art.cylinder(game, 0.40, 0.22, 6.5, Vector3(x, 0.45, -15.2), Color(0.29, 0.22, 0.13))
			trunk.rotation.z = PI / 2.0

func _build_campfire() -> void:
	var camp_scene = load("res://addons/pyrolux_fx/presets/3d/fire_campfire.tscn") as PackedScene
	game.campfire = camp_scene.instantiate() as Node3D
	game.campfire.position = Vector3(-3.8, 0.25, 13.2)
	game.campfire.scale = Vector3.ONE * 0.55
	game.add_child(game.campfire)
	for i in range(6):
		var angle = float(i) * TAU / 6.0
		var stone = Art.ellipsoid(game, Vector3(0.22, 0.13, 0.18), game.campfire.position + Vector3(cos(angle) * 0.5, 0, sin(angle) * 0.5), Color(0.32, 0.33, 0.28))
		stone.rotation.y = angle

func _build_beacon(pos: Vector3) -> void:
	Art.cylinder(game, 0.08, 0.06, 1.6, pos + Vector3(0, 0.8, 0), Color(0.31, 0.23, 0.14))
	var bulb = Art.ellipsoid(game, Vector3(0.16, 0.20, 0.16), pos + Vector3(0, 1.65, 0), Color(0.95, 0.65, 0.28))
	var glow = StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.75, 0.38)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.54, 0.16)
	glow.emission_energy_multiplier = 1.5
	bulb.material_override = glow
	var light = OmniLight3D.new()
	light.position = pos + Vector3(0, 1.65, 0)
	light.light_color = Color(1.0, 0.65, 0.32)
	light.omni_range = 7.0
	game.add_child(light)
	game.beacon_lights.append(light)
	if pos.x < -30.0:
		game.dobriki_beacon = bulb
		game.dobriki_light = light
		light.light_color = Color(0.55, 0.85, 1.0)
		glow.albedo_color = Color(0.55, 0.85, 1.0)
		glow.emission = Color(0.3, 0.7, 1.0)
		bulb.visible = false
		light.visible = false

func _refresh_collection() -> void:
	for child in game.collection_root.get_children():
		game.collection_root.remove_child(child)
		child.queue_free()
	# A wall display replaces the old tanks, following the cabin's style.
	for index in range(game.stored_fish.size()):
		var entry = game.stored_fish[index]
		if not entry is Dictionary: continue
		var plaque = Node3D.new()
		plaque.position = game.world_definition.collection_anchor + Vector3(-2.8 + float(index % 6) * 1.05, -float(index / 6) * 0.5, 0)
		game.collection_root.add_child(plaque)
		_box(plaque, Vector3.ZERO, Vector3(0.85, 0.32, 0.07), Color(0.42, 0.26, 0.14))
		var fish = Art.make_fish(plaque, Color(0.50, 0.56, 0.34), entry.get("type", "") == "boss")
		fish.position = Vector3(0, 0, -0.10)
		fish.scale = Vector3.ONE * 0.32
		fish.add_to_group("collection_fish")

func _create_water() -> void:
	var water = MeshInstance3D.new()
	water.name = "Water"
	var plane = PlaneMesh.new()
	plane.size = game.world_definition.water_size
	plane.subdivide_width = game.world_definition.water_subdivisions
	plane.subdivide_depth = game.world_definition.water_subdivisions
	water.mesh = plane
	water.position = game.world_definition.water_origin
	game.water_material = ShaderMaterial.new()
	game.water_material.shader = load("res://water.gdshader")
	water.material_override = game.water_material
	game.add_child(water)

func _water_height(x: float, z: float) -> float:
	var local_x: float = x - game.world_definition.water_origin.x
	var local_z: float = z - game.world_definition.water_origin.z
	return game.world_definition.water_origin.y + 0.035 * sin(local_x * 0.65 + local_z * 0.35 + game.water_time * 0.9) + 0.022 * sin(-local_x * 0.35 + local_z * 0.75 + game.water_time * 0.65)

func _create_fishing_visuals() -> void:
	# The marker and wake live in world space, just above the pond surface.
	game.holding_zone = Node3D.new()
	game.add_child(game.holding_zone)
	var disc = MeshInstance3D.new()
	var disc_mesh = CylinderMesh.new()
	disc_mesh.top_radius = game.ZONE_RADIUS
	disc_mesh.bottom_radius = game.ZONE_RADIUS
	disc_mesh.height = 0.015
	disc.mesh = disc_mesh
	game.zone_material = StandardMaterial3D.new()
	game.zone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	game.zone_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	game.zone_material.albedo_color = Color(0.22, 0.9, 0.59, 0.28)
	disc.material_override = game.zone_material
	game.holding_zone.add_child(disc)
	game.zone_ring_material = _add_ring(game.holding_zone, game.ZONE_RADIUS, 0.055, Color(0.55, 1.0, 0.68))
	for index in range(32):
		var segment := MeshInstance3D.new()
		var mark := BoxMesh.new()
		mark.size = Vector3(0.12, 0.018, 0.055)
		segment.mesh = mark
		var angle := TAU * float(index) / 32.0
		segment.position = Vector3(cos(angle) * (game.ZONE_RADIUS + 0.14), 0.04, sin(angle) * (game.ZONE_RADIUS + 0.14))
		segment.rotation.y = -angle
		segment.visible = false
		game.holding_zone.add_child(segment)
		game.vr_progress_segments.append(segment)
	game.holding_zone.visible = false
	game.fish_wake = Node3D.new()
	game.add_child(game.fish_wake)
	_add_ring(game.fish_wake, 0.34, 0.045, Color(0.94, 0.95, 0.78))
	_add_ring(game.fish_wake, 0.57, 0.025, Color(0.66, 0.88, 0.87))
	var marker = MeshInstance3D.new()
	var marker_mesh = SphereMesh.new()
	marker_mesh.radius = 0.17
	marker_mesh.height = 0.22
	marker.mesh = marker_mesh
	var marker_material = StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.albedo_color = Color(1.0, 0.79, 0.28)
	marker.material_override = marker_material
	marker.position.y = 0.06
	game.fish_wake.add_child(marker)
	game.swimming_fish = Art.make_fish(game.fish_wake, Color(0.50, 0.56, 0.32))
	game.swimming_fish.scale = Vector3.ONE * 0.55
	game.swimming_fish.position = Vector3(-0.32, 0.04, 0)
	game.fish_wake.visible = false
	var line_mesh = CylinderMesh.new()
	line_mesh.top_radius = 0.006
	line_mesh.bottom_radius = 0.006
	line_mesh.height = 1.0
	line_mesh.radial_segments = 6
	var line_material = StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.albedo_color = Color(0.94, 0.91, 0.72)
	for i in range(12):
		var segment = MeshInstance3D.new()
		segment.mesh = line_mesh
		segment.material_override = line_material
		segment.visible = false
		game.add_child(segment)
		game.line_segments.append(segment)
	game.fishing_line = game.line_segments[0]

func _set_line_visible(value: bool) -> void:
	for segment in game.line_segments:
		segment.visible = value

func _add_ring(parent: Node3D, radius: float, thickness: float, color: Color) -> StandardMaterial3D:
	var instance = MeshInstance3D.new()
	var ring = TorusMesh.new()
	ring.inner_radius = radius - thickness
	ring.outer_radius = radius
	instance.mesh = ring
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	instance.material_override = material
	instance.position.y = 0.025
	parent.add_child(instance)
	return material

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	mesh_instance.material_override = material
	mesh_instance.position = pos
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_solid_box(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.position = pos
	var collider = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	return body
