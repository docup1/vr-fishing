extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://world_test_%d.json" % Time.get_ticks_usec()
	game.world_layout = load("res://tests/fixtures/minimal_world.tscn")
	root.add_child(game)
	await process_frame
	check(game._world_system.validate_layout(game.world_definition).is_empty(), "default world data passes validation")
	var previous_zones: Array = game.world_definition.fishing_zones.duplicate(true)
	game.world_definition.fishing_zones[1].id = game.world_definition.fishing_zones[0].id
	var issues = game._world_system.validate_layout(game.world_definition)
	check(issues.size() >= 2, "duplicate IDs and missing required boss are reported")
	game.world_definition.fishing_zones.assign(previous_zones)
	game.world_definition.fishing_zones[0].boss_dialogue = "missing_dialogue"
	check(not game._world_system.validate_layout(game.world_definition).is_empty(), "missing dialogue is reported")
	game.world_definition.fishing_zones.assign(previous_zones.duplicate(true))
	game.world_definition.fishing_zones[0].friend_pool.remove_at(0)
	var missing_story_issues = game._world_system.validate_layout(game.world_definition)
	check("основная история normisy недоступна на карте: добавьте рыбу в friend_pool" in missing_story_issues, "story missing from fishing zones is reported")
	game.world_definition.fishing_zones.assign(previous_zones.duplicate(true))
	game.world_definition.fishing_zones[0].friend_pool[0].story_flag = "typo"
	check("участок reeds: рыба Нормис должна иметь story_flag story_normisy" in game._world_system.validate_layout(game.world_definition), "story flag mismatch between map and narrative is reported")
	game.world_definition.fishing_zones.assign(previous_zones.duplicate(true))
	check(game.player.position == Vector3(3,0,3) and game.boat.position == Vector3(4,0,5), "custom spawn points")
	check(game.get_node_or_null("Designer_house") == null, "prototype scenery omitted")
	check(game.map_camera.position.x == 4 and game.map_camera.position.z == 5 and game.map_camera.size == 64, "custom map camera")
	check(game.map_marker.world_to_map(Vector2(4,5)).distance_to(game.map_marker.size * 0.5) < 0.01, "map markers respect camera center")
	game.water_time = 0
	check(is_equal_approx(game._water_height(3,4), -0.5), "custom water height")
	game.boat.position.y = 2.0
	game._update_boat_pose(5.0)
	check(absf(game.boat_hull.global_position.y - (game._water_height(4,5) + 0.1)) < 0.1, "boat follows water regardless of boat root height")
	game.boat.position.y = 0.0
	game.world_definition.use_collision_landing = true
	var island := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2, 1, 2)
	collider.shape = shape
	island.position = Vector3(6, -0.3, 5)
	island.add_child(collider)
	game.add_child(island)
	await physics_frame
	check(game._shore_system.landing_point() != null, "collision-based island landing")
	game.world_definition.use_collision_boat = true
	check(game._boat_blocked(Vector2(6,5)), "boat collides with island geometry")
	check(not game._shore_system.is_fishable_water(Vector3(6, 0, 5)), "cannot cast onto island")
	check(game._shore_system.is_fishable_water(Vector3(0, 0, 0)), "can cast onto open water")
	game.world_definition.water_polygons.append(PackedVector2Array([Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]))
	check(game._shore_system.is_inside_water(Vector2.ZERO), "irregular water region accepts its interior")
	check(not game._shore_system.is_inside_water(Vector2(4,5)), "irregular water region excludes outside")
	game._save_system.reset()
	game.queue_free()
	var template = load("res://scenes/world/imported_world_template.tscn").instantiate()
	template.get_node("Markers/BoatSpawn").position = Vector3(7, 0, -6)
	template.get_node("Markers/Zone_reeds").position = Vector3(8, 0, -9)
	template.get_node("Markers/Rescue").position = Vector3(-4, 0, -5)
	root.add_child(template)
	check(template.boat_spawn == Vector3(7, 0, -6), "imported world boat marker overrides spawn")
	check(template.fishing_zones[0].center == Vector2(8, -9), "imported world zone marker overrides coordinates")
	check(template.rescue_location == Vector2(-4, -5), "imported world rescue marker overrides finale")
	var template_issues = game._world_system.validate_layout(template)
	check("включены коллизии берега/лодки, но в локации нет StaticBody3D со слоем 1 и CollisionShape3D" in template_issues, "missing imported collision is reported")
	var solid := StaticBody3D.new()
	var solid_shape := CollisionShape3D.new()
	solid_shape.shape = BoxShape3D.new()
	solid.add_child(solid_shape)
	template.get_node("DesignerLocation").add_child(solid)
	check(game._world_system.validate_layout(template).is_empty(), "imported world accepts collision geometry")
	template.queue_free()
	print("PASS: replaceable world scene" if failures == 0 else "FAIL: replaceable world scene")
	quit(1 if failures else 0)
