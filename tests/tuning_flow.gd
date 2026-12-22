extends SceneTree
var failures := 0
func _initialize():
	call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://tuning_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.tuning = game.tuning_defaults.duplicate()
	check(game.tuning.stroke_direction == -1.0 and is_equal_approx(game.tuning.acceleration, 10.7) and is_equal_approx(game.tuning.oar_height, 0.41), "factory settings match the selected rowing profile")
	game._apply_tuning_geometry()
	game._tuning_toggle()
	check(game.tuning_open, "open developer panel")
	game.tuning_index = game.tuning.size() - 1
	game._update_tuning_panel()
	await process_frame
	game._update_tuning_panel()
	check(game._tuning_system._scroll.scroll_vertical > 0, "selected VR tuning parameter scrolls into view")
	game.tuning_index = 0
	game._update_tuning_panel()
	var oar = game.boat_hull.get_node("RightOar")
	check(oar.get_node("DebugPivot").visible and oar.get_node("GripPoint/DebugGrip").visible and oar.get_node("BladeTip/DebugBlade").visible, "diagnostic markers are visible while tuning")
	var before: float = game.tuning.acceleration
	game._tuning_adjust(1)
	check(game.tuning.acceleration > before, "adjust acceleration")
	var angle_before: float = oar.rotation.z
	game.tuning_index = game.tuning.keys().find("oar_rest_angle")
	game._tuning_adjust(-1)
	check(oar.rotation.z < angle_before, "initial oar angle is adjustable")
	game.vr_holding_oar = [true, false]
	var width_before: float = oar.position.x
	game.tuning_index = game.tuning.keys().find("oar_width")
	game._tuning_adjust(1)
	check(game.tuning_geometry_pending and is_equal_approx(oar.position.x, width_before), "oar geometry waits while held")
	game.tuning_index = game.tuning.keys().find("acceleration")
	game._tuning_adjust(1)
	check(is_equal_approx(oar.position.x, width_before), "changing force does not apply pending geometry")
	game._tuning_toggle()
	check(game.tuning_open and is_equal_approx(oar.position.x, width_before), "cannot close tuning with pending geometry while held")
	game.vr_holding_oar = [false, false]
	game._tuning_toggle()
	check(not game.tuning_geometry_pending and oar.position.x > width_before, "geometry applies after release")
	game._tuning_system.exchange_path = "user://tuning_exchange_test_%d.json" % Time.get_ticks_usec()
	var saved_acceleration: float = game.tuning.acceleration
	game._tuning_system.export_profile()
	game.tuning.acceleration = 0.1
	game._tuning_system.import_profile()
	check(is_equal_approx(game.tuning.acceleration, saved_acceleration), "export and import restore tuning values")
	var invalid = FileAccess.open(game._tuning_system.exchange_path, FileAccess.WRITE)
	invalid.store_string('{"version":1,"values":{"acceleration":3}}')
	invalid.close()
	game._tuning_system.import_profile()
	check(is_equal_approx(game.tuning.acceleration, saved_acceleration), "incomplete import leaves all settings unchanged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game._tuning_system.exchange_path))
	check(not oar.get_node("DebugPivot").visible and not oar.get_node("BladeTip/DebugBlade").visible, "diagnostic markers hide after closing")
	game.boat.position = Vector3(20,0,-30)
	game.boat_velocity = Vector3.ZERO
	var obstacles: Array[Rect2] = game.world_definition.boat_obstacles.duplicate()
	game.world_definition.boat_obstacles.append(Rect2(21.0, -31.0, 0.4, 2.0))
	game.boat_velocity = Vector3(4, 0, 0)
	game._boat_system._move_boat_position(1.0)
	check(game.boat.position.x < 21.0 and is_zero_approx(game.boat_velocity.x), "delayed frame cannot skip over a narrow dock")
	game.world_definition.boat_obstacles = obstacles
	game.boat.position = Vector3(20,0,-30)
	game.boat_velocity = Vector3.ZERO
	game._advance_rowing_boat(0.1, 1.0, 1.0)
	var normal_speed: float = game.boat_velocity.length()
	game.boat_velocity = Vector3.ZERO
	game._update_boat_pose(5.0)
	var normal_height: float = game.boat_hull.position.y
	game.tuning.player_mass = 180.0
	game._update_boat_pose(5.0)
	check(game.boat_hull.position.y < normal_height, "heavier player increases the boat draft")
	game._advance_rowing_boat(0.1, 1.0, 1.0)
	check(game.boat_velocity.length() < normal_speed, "heavier player reduces acceleration")
	game.riding = true
	check(game._shore_system.is_fishable_water(Vector3(22, 0, 20)), "open water beside the home island is fishable")
	check(game._shore_system.is_inside_water(Vector2(0, 30)), "water behind the island remains navigable")
	check(game._boat_blocked(Vector2(0, 20)) and not game._boat_blocked(Vector2(22, 20)), "boat cannot cross home island but can go around it")
	game.boat.position = Vector3(45, 0, -25)
	game.player.rotation = Vector3.ZERO
	game._fishing_action()
	check(game.state == "casting" and game.current_zone == -1 and game.current_type == "other", "fish in open water outside story zones")
	game._end_attempt("")
	game.boat.position = Vector3(98, 0, 15)
	game.player.rotation = Vector3.ZERO
	game._fishing_action()
	check(game.state == "casting", "fish close to shore without using boat collision margin")
	game._end_attempt("")
	game.boat.position = Vector3(98, 0, 12)
	game.player.rotation = Vector3.ZERO
	var energy: float = game.energy
	game._fishing_action()
	check(game.state == "idle" and game.energy == energy, "reject a cast onto shore without energy cost")
	var original_zones = game.ZONES.duplicate(true)
	game.ZONES.clear()
	game.ZONES.append({"id":"low", "center":Vector2.ZERO, "radius":10.0, "priority":0})
	game.ZONES.append({"id":"high", "center":Vector2.ZERO, "radius":5.0, "priority":2})
	check(game._fishing_system._zone_at(Vector3.ZERO) == 1, "overlapping fishing zones respect priority")
	game.ZONES.assign(original_zones)
	game._save_system.reset()
	game.queue_free()
	print("PASS: tuning and open water" if failures == 0 else "FAIL: tuning and open water")
	quit(1 if failures else 0)
