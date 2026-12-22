extends RefCounted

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


var tinted_meshes := {}

func tint_surface(root: Node3D, material_name: String, tint: Color) -> void:
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var source: Material = mesh.get_active_material(index)
			if not source is StandardMaterial3D or source.resource_name != material_name: continue
			var key := str(mesh.mesh.get_instance_id()) + material_name + tint.to_html()
			if tinted_meshes.has(key):
				mesh.mesh = tinted_meshes[key]
				continue
			var copy := source.duplicate() as StandardMaterial3D
			copy.albedo_color = tint
			if material_name == "Material.005":
				copy.metallic = 0.0
				copy.roughness = 0.86
			mesh.mesh = mesh.mesh.duplicate()
			mesh.mesh.surface_set_material(index, copy)
			tinted_meshes[key] = mesh.mesh

var authored_rod := Transform3D.IDENTITY
var catch_height := 0.45
var default_lake := false
var fish_models := {}

func _build_world() -> void:
	default_lake = game.world_layout.resource_path == "res://scenes/world/prototype_world.tscn"
	game.world_definition = game.get_node("LakeSettings")
	game.player = game.get_node("Player")
	game.boat = game.get_node("Boat")
	game.boat_hull = game.boat.get_node("Hull")
	game.home_light = game.get_node("CabinLight")
	game.sunlight = game.get_node("Sun")
	if default_lake:
		game.sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		game.sunlight.directional_shadow_max_distance = 32.0
		game.sunlight.directional_shadow_fade_start = 0.72
	game.scene_environment = game.get_node("Environment").environment
	game.scene_sky = game.scene_environment.sky
	game.day_sky_material = game.scene_sky.sky_material
	game.night_sky_material = ShaderMaterial.new()
	game.night_sky_material.shader = preload("res://SkyStar.gdshader")
	var water = game.get_node("Water")
	game.water_material = water.material_override
	game.collection_root = game.get_node("FishCollection")
	if default_lake:
		_bind_lake(water)
		tint_surface(game.get_node("Designer_house"), "Material.005", Color("966444"))
		game.home_light.omni_range = 4.7
		game.home_light.omni_attenuation = 0.65
		game.home_light.position = game.get_node("Designer_house").position + Vector3(-0.45,2.1,0)
		game.home_light.light_color = Color("ffe1bb")
	else:
		game.world_definition.queue_free()
		game.world_definition = game.world_layout.instantiate()
		game.add_child(game.world_definition)
		for key in ["HomeIsland","Pier","Foundation","Designer_house","Table","Designer_bed","Designer_chair","Designer_chuchelnizy","Campfire","Habitats","Shoreline"]:
			game.get_node(key).free()
		game.player.position = game.world_definition.player_spawn
		game.boat.position = game.world_definition.boat_spawn
		game.boat_hull.rotation_degrees.y = game.world_definition.boat_spawn_yaw_degrees
		water.position = game.world_definition.water_origin
		water.mesh = water.mesh.duplicate()
		water.mesh.size = game.world_definition.water_size
		game.home_light.position = game.world_definition.home_light_position
	for issue in validate_layout(game.world_definition): push_warning("Локация: " + issue)
	game.ZONES = game.world_definition.fishing_zones.duplicate(true)
	game.BOAT_MOORING = game.world_definition.boat_spawn
	game.catch_box = game.boat_hull.get_node("CatchBox")
	game.box_lid = game.catch_box.find_child("Lid*",true,false)
	game.boat_blocker = game.boat.get_node("HullCollision")
	game.boat_wake = game.get_node("Wake")
	game.rod = game.boat_hull.get_node("Rod")
	game.rod_tip = game.rod.get_node("Tip")
	game.reel_crank = game.rod.get_node("ReelCrank")
	var alignment = game.world_definition.model_alignment
	game.boat_hull.get_node("DesignerBoat").position.y += alignment.boat_visual_height + 0.18
	authored_rod = game.rod.transform
	authored_rod.origin += alignment.rod_vr_stow_position - Vector3(-0.5,0.5,-0.72)
	for i in 2: game.oar_water_fx.append(game.get_node("Splash"+str(i)))
	_bind_player()
	var fx = game.get_node("FishingEffects")
	game.bobber = fx.get_node("Bobber")
	game.holding_zone = fx.get_node("Target")
	game.zone_material = game.holding_zone.get_child(0).material_override
	game.zone_ring_material = game.holding_zone.get_child(1).material_override
	for i in 32: game.vr_progress_segments.append(game.holding_zone.get_node("Progress"+str(i)))
	game.fish_wake = fx.get_node("FishWake")
	game.swimming_fish = game.fish_wake.get_node("Swimming")
	for i in 12: game.line_segments.append(fx.get_node("Line"+str(i)))
	game.fishing_line = game.line_segments[0]

func _bind_lake(water: MeshInstance3D):
	var layout = game.world_definition
	# Player coordinates use the terrain datum 0.3 m below the cabin floor.
	var spawn: Marker3D = game.get_node("Designer_house/PlayerSpawn")
	layout.player_spawn = spawn.global_position - Vector3.UP * 0.3
	game.player.position = layout.player_spawn
	layout.home_exit_spawn = game.get_node("Pier/HomeExit").global_position
	layout.walkable_areas.clear()
	layout.boat_obstacles.clear()
	for marker in game.get_tree().get_nodes_in_group("landing"):
		if not game.is_ancestor_of(marker): continue
		var point: Vector3 = marker.global_position
		var size: Vector2 = marker.get_meta("size")
		var axes: Basis = marker.global_basis
		var bounds := axes.x.abs() * size.x + axes.z.abs() * size.y
		var footprint := Vector2(bounds.x,bounds.z)
		var land := Rect2(Vector2(point.x,point.z)-footprint/2,footprint)
		layout.walkable_areas.append(land)
		layout.boat_obstacles.append(land.grow(float(marker.get_meta("clearance"))))
	for solid in game.get_tree().get_nodes_in_group("lake_solids"):
		if not game.is_ancestor_of(solid): continue
		var p: Vector3 = solid.global_position
		var radius: float = solid.global_basis.x.length()*0.7
		layout.boat_obstacles.append(Rect2(Vector2(p.x,p.z)-Vector2.ONE*radius,Vector2.ONE*radius*2).grow(0.9))
	layout.boat_spawn = game.boat.position
	layout.boat_spawn_yaw_degrees = game.boat_hull.rotation_degrees.y
	layout.bed_position = game.get_node("Designer_bed").position
	layout.book_position = game.get_node("Table/Book").global_position
	layout.collection_anchor = game.get_node("Designer_chuchelnizy").position + Vector3(0,0.23,-0.12)
	layout.water_origin = water.position
	layout.water_size = water.mesh.size
	layout.world_id = "lake_v3"
	layout.map_center = Vector2(water.position.x, water.position.z)
	layout.map_extent = maxf(layout.water_size.x, layout.water_size.y)
	game._shore_system.banks.clear()
	game._shore_system.islands.clear()
	game._shore_system.landing_candidates.clear()
	for bank in game.get_tree().get_nodes_in_group("lake_banks"):
		if not game.is_ancestor_of(bank): continue
		var outline := PackedVector2Array()
		for vertex in bank.polygon:
			var world: Vector3 = bank.to_global(Vector3(vertex.x, vertex.y, 0))
			outline.append(Vector2(world.x, world.z))
		game._shore_system.banks.append(outline)
		if bank.is_in_group("landing_banks"):
			game._shore_system.add_island(outline)
	layout.water_bounds = Rect2(Vector2(water.position.x,water.position.z) - layout.water_size/2,layout.water_size)
	game.campfire = game.get_node("Campfire")
	var habitats = game.get_node("Habitats")
	layout.fishing_zones = layout.fishing_zones.duplicate(true)
	for zone in layout.fishing_zones:
		var site = habitats.get_node(zone.id)
		var center: Vector3 = site.get_node("FishingCenter").global_position
		zone.center = Vector2(center.x,center.z)
		zone.radius = site.radius
		zone.name = site.title
		zone.friend = site.friend_name
		zone.boss = site.boss_name
		zone.boss_dialogue = site.boss_dialogue
		zone.friend_pool = [site.friend_data()]
		fish_models[site.friend_name] = site.friend_model
		fish_models[site.boss_name] = site.boss_model
		if site.has_node("Beacon"): game.beacon_lights.append(site.get_node("Beacon"))
	game.dobriki_beacon = habitats.get_node("moon/MoonLamp")
	game.dobriki_light = habitats.get_node("moon/Beacon")
	game.rescue_signal = habitats.get_node("Rescue/Signal")
	var rescue: Vector3 = habitats.get_node("Rescue").global_position
	layout.rescue_location = Vector2(rescue.x,rescue.z)
	fish_models["Рогатый Кузовок"] = "кузовок"

func _bind_player():
	var origin = game.player.get_node("Origin")
	var eyes = origin.get_node("Eyes")
	game.rescue_blessing_light = eyes.get_node("RescueBlessingLight")
	game.fish_display = eyes.get_node("Catch")
	catch_height = game.fish_display.position.y
	game.fish_model = game.fish_display.get_node("Fish1")
	game.boss_model = game.fish_display.get_node("Boss")
	game.rescue_cage = game.fish_display.get_node("RescueCage")
	var captive := game.rescue_cage.get_node("кузовок") as Node3D
	_align_fish_model(captive, "кузовок")
	_face_caught_fish(captive, "кузовок")
	if game.vr_active:
		game.xr_origin = origin
		game.camera = eyes
		if game.vr_simulator: game.camera.position.y = 1.65
		game.left_controller = origin.get_node("Left")
		game.right_controller = origin.get_node("Right")
		for i in 2:
			var controller = game.left_controller if i == 0 else game.right_controller
			game.hand_visuals.append(controller.get_node("Glove"))
			var anchor = game.get_node("HandAnchor"+str(i))
			anchor.controller = controller
			game.vr_hand_anchors.append(anchor)
			controller.button_released.connect(game._on_vr_hand_released.bind(i))
		game.left_controller.button_pressed.connect(game._on_vr_left_button)
		game.right_controller.button_pressed.connect(game._on_vr_right_button)
		var wrist = game.left_controller.get_node("Wrist")
		wrist.reparent(game.hand_visuals[0].find_child("Skeleton3D",true,false),false)
		game.watch_label = wrist.get_node("WristWatch/Time")
	else:
		game.camera = game.player.get_node("DesktopCamera")
		game.rescue_blessing_light.reparent(game.camera,false)
		game.fish_display.reparent(game.camera,false)
		origin.free()
		for i in 2: game.get_node("HandAnchor"+str(i)).free()
		game.rod.reparent(game.camera,false)
		game.rod.position = game.world_definition.model_alignment.rod_desktop_position
		game.rod.rotation = Vector3.ZERO
	game.camera.current = true

func fish_copy(fish_name: String, parent: Node3D) -> Node3D:
	var model_id := str(fish_models.get(fish_name, "Missing"))
	var template = game.get_node("FishModels").get_node_or_null(model_id)
	if not template: return _make_downloaded_fish(parent)
	var model = template.duplicate()
	model.position = Vector3.ZERO
	_align_fish_model(model, model_id)
	parent.add_child(model)
	return model

func _align_fish_model(model: Node3D, model_id: String) -> void:
	var alignment = game.world_definition.model_alignment
	var yaw := deg_to_rad(float(alignment.fish_yaw_overrides.get(model_id, alignment.fish_model_yaw_degrees)))
	var pitch := deg_to_rad(float(alignment.fish_pitch_overrides.get(model_id, 0.0)))
	# Preserve the imported scene and its proportions. Turn the whole instance
	# so its head points along +X, which is also the swimming direction.
	model.basis = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, yaw) * model.basis

func _face_caught_fish(model: Node3D, model_id: String) -> void:
	var alignment = game.world_definition.model_alignment
	var yaw := float(alignment.catch_yaw_overrides.get(model_id, alignment.catch_yaw_degrees))
	model.rotate_y(deg_to_rad(yaw))

var shown_fish := ""
func display_species() -> void:
	if shown_fish == game.current_fish: return
	shown_fish = game.current_fish
	for slot in [game.fish_model,game.boss_model,game.swimming_fish]:
		for child in slot.get_children():
			if child.has_meta("species"): child.free()
			elif child is Node3D: child.visible = false
		if not shown_fish.is_empty():
			var model := fish_copy(shown_fish,slot)
			if slot != game.swimming_fish:
				_face_caught_fish(model, str(fish_models.get(shown_fish, "fish1")))
			model.set_meta("species",true)

func _asset_bounds(node: Node, parent_transform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var transform: Transform3D = parent_transform * node.transform if node is Node3D else parent_transform
	var bounds: AABB = transform * node.get_aabb() if node is MeshInstance3D else AABB()
	for child in node.get_children():
		var child_bounds = _asset_bounds(child, transform)
		if child_bounds.size.length() > 0.0:
			bounds = child_bounds if bounds.size.length() == 0.0 else bounds.merge(child_bounds)
	return bounds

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
	var model = (load("res://GLB/fish/fish1.glb") as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * game.world_definition.model_alignment.fish_model_scale
	_align_fish_model(model, "fish1")
	tint_surface(model, "Material.002", Color("388f92"))
	fish.add_child(model)
	# Keep the existing animation interface; this model has no separate tail.
	var tail = Node3D.new()
	tail.name = "Tail"
	fish.add_child(tail)
	return fish

func _refresh_collection() -> void:
	for child in game.collection_root.get_children():
		game.collection_root.remove_child(child)
		child.queue_free()
	# A wall display replaces the old tanks, following the cabin's style.
	# Centers of the six carved mounts, relative to the board center.
	var mounts := [Vector2(-0.67,0), Vector2(-0.29,0.12), Vector2(0.29,0.12), Vector2(0.67,0), Vector2(-0.29,-0.12), Vector2(0.29,-0.12)]
	var columns := maxi(3, ceili(sqrt(game.stored_fish.size() * 1.4)))
	var rows := maxi(1, ceili(float(game.stored_fish.size()) / columns))
	var spacing := minf(1.70 / columns, 1.28 / rows)
	if game.stored_fish.size() > mounts.size():
		_box(game.collection_root, game.world_definition.collection_anchor + Vector3.BACK * 0.045, Vector3(1.76, rows * spacing + 0.04, 0.07), Color("67412c"))
	for index in range(game.stored_fish.size()):
		var entry = game.stored_fish[index]
		if not entry is Dictionary: continue
		var plaque = Node3D.new()
		var offset: Vector2
		if game.stored_fish.size() <= mounts.size():
			offset = mounts[index]
			spacing = 0.26
		else:
			offset = Vector2(index % columns - (columns - 1) * 0.5, ((rows - 1) * 0.5 - floorf(float(index) / columns))) * spacing
		plaque.position = game.world_definition.collection_anchor + Vector3(offset.x, offset.y, 0)
		plaque.scale = Vector3.ONE * spacing
		game.collection_root.add_child(plaque)
		var fish = fish_copy(entry.get("name",""),plaque)
		var bounds := _asset_bounds(fish)
		var factor := 0.86 / maxf(bounds.size[bounds.get_longest_axis_index()], 0.001)
		fish.scale *= factor
		fish.position = (fish.position - bounds.get_center()) * factor
		fish.position.z -= bounds.size.z * factor * 0.5
		for mesh in fish.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fish.add_to_group("collection_fish")

func _water_height(x: float, z: float) -> float:
	var local_x: float = x - game.world_definition.water_origin.x
	var local_z: float = z - game.world_definition.water_origin.z
	return game.world_definition.water_origin.y + 0.035 * sin(local_x * 0.65 + local_z * 0.35 + game.water_time * 0.9) + 0.022 * sin(-local_x * 0.35 + local_z * 0.75 + game.water_time * 0.65)

func _set_line_visible(value: bool) -> void:
	for segment in game.line_segments:
		segment.visible = value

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

