extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://save_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.energy = 42
	game.clock_minutes = 711
	game.player.position = Vector3(-2.2,0,20)
	check(game._save_system._save_game() and game._save_system._load_game(), "load old desk position")
	check(game.player.position == game.world_definition.player_spawn and game.energy == 42, "recover from desk without losing progress")
	game.player.position = Vector3(0,0,18)
	check(not game._save_system._inside_cabin_object(), "doorway stays usable")
	game.riding = true
	game.boat.position = Vector3(20,0,-30)
	game.player.rotation.y = 0.8
	game.camera.rotation.x = -0.3
	game.pending_fish = [{"name":"Тест","type":"other","zone":-1}]
	check(game._save_system._save_game(), "save succeeds")
	game.energy = 77
	game.boat.position = Vector3.ZERO
	game.player.rotation.y = 0.0
	game.camera.rotation.x = 0.0
	game.pending_fish.clear()
	check(game._save_system._load_game(), "load succeeds")
	check(game.energy == 42 and game.clock_minutes == 711 and game.boat.position == Vector3(20,0,-30) and game.riding and game.pending_fish.size() == 1, "session state restored")
	check(is_equal_approx(game.player.rotation.y, 0.8) and is_equal_approx(game.camera.rotation.x, -0.3), "desktop view direction restored")
	var original_world = game.world_definition.world_id
	game.world_definition.world_id = "new_designer_world"
	check(game._save_system._load_game(), "old progress loads into a replacement world")
	check(game.boat.position == game.world_definition.boat_spawn and game.player.position == game.world_definition.player_spawn and not game.riding, "replacement world uses safe spawn positions")
	check(game.pending_fish.size() == 1 and game.energy == 42 and game.message.contains("Локация обновилась"), "replacement world retains progress and reports relocation")
	game.world_definition.world_id = original_world
	check(game._save_system._load_game() and game.boat.position == Vector3(20,0,-30), "original layout still restores saved position")
	game.vr_active = true
	game.player.rotation.y = 0.2
	game.camera.rotation.x = 0.1
	check(game._save_system._load_game() and absf(angle_difference(game.player.rotation.y, game.boat_hull.rotation.y + PI)) < 0.001 and is_equal_approx(game.camera.rotation.x, 0.1), "loaded VR rider faces the bow while tracked head orientation remains free")
	game.vr_active = false
	var save_absolute = ProjectSettings.globalize_path(game.save_path)
	check(DirAccess.rename_absolute(save_absolute, save_absolute + ".bak") == OK, "simulate interruption during save replacement")
	game._menu_system.open("main")
	check(not game._menu_system.buttons[0].disabled, "continue remains available when only backup exists")
	game._menu_system.perform("new")
	check(game._menu_system.confirmation == "new", "new game asks before deleting backup-only progress")
	game._menu_system.perform("cancel")
	game.energy = 1
	check(game._save_system._load_game() and game.energy == 42, "interrupted replacement recovers backup")
	check(game.message.contains("резервное"), "backup recovery is reported")
	check(game._save_system._save_game() and FileAccess.file_exists(game.save_path + ".bak"), "new save keeps recovered backup")
	game._menu_system.close()
	game.state = "casting"
	check(not game._save_system._save_game(), "active fishing cannot be saved")
	game.state = "idle"
	game._menu_system.open("pause")
	var before: float = game.clock_minutes
	game._process(2.0)
	check(game.clock_minutes == before, "pause freezes time")
	game._menu_system.perform("reset")
	check(game._menu_system.confirmation == "reset" and FileAccess.file_exists(game.save_path), "reset needs confirmation")
	game._menu_system.perform("cancel")
	check(FileAccess.file_exists(game.save_path), "cancel preserves save")
	game._menu_system.close()
	game.riding = false
	game.clock_minutes = 23.0 * 60.0
	game.energy = 0
	game._show_sleep()
	game.wake_hour = 6
	game._sleep_confirm()
	check(game.clock_minutes == 30.0 * 60.0 and game.energy == 87.5, "seven hours across midnight restore 87.5 energy")
	game._show_sleep()
	game.wake_hour = 7
	game._sleep_confirm()
	check(game.clock_minutes == 31.0 * 60.0 and game.energy == 100.0, "eight total hours restore full energy")
	game.riding = true
	game._toggle_catch_box()
	check(game.box_open and game._interaction_ui.lid_label.visible and game._interaction_ui.lid_label.text.contains("Тест"), "catch box shows saved fish")
	game._toggle_catch_box()
	check(not game.box_open and not game._interaction_ui.lid_label.visible, "catch box closes")
	var original_catch: Array = game.pending_fish.duplicate(true)
	for count in [0,9,10]:
		game.pending_fish.clear()
		for i in count: game.pending_fish.append({"name": "Прудовая рыбка"})
		game._toggle_catch_box()
		check(game._interaction_ui.loaded_fish.get_child_count() == mini(1,count), "one model per displayed species")
		check(game._interaction_ui.lid_label.text.contains("Рыб: %d " % count), "lid matches inventory")
		game._toggle_catch_box()
	game.pending_fish = original_catch.duplicate(true)
	for i in range(9): game.pending_fish.append({"name": "Вид %d" % i, "type": "other"})
	game._toggle_catch_box()
	check(game._interaction_ui.lid_label.text.contains("Рыб: 10") and game._interaction_ui.lid_label.text.contains("Вид 0"), "catch box counts all fish")
	var page_event := InputEventKey.new()
	page_event.keycode = KEY_RIGHT
	page_event.pressed = true
	game._unhandled_input(page_event)
	check(game.box_page == 1 and game._interaction_ui.lid_label.text.contains("Вид 8"), "catch box shows remaining species on next page")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	game._unhandled_input(escape)
	check(not game.box_open and not game._menu_system.root.visible, "Escape closes box without opening pause")
	game.pending_fish = original_catch
	game.boat.position = Vector3(-24,0,-51)
	game.boat_velocity = Vector3.ZERO
	check(game._shore_system.landing_point() != null, "land on island")
	for position in [Vector3(98,0,12), Vector3(98,0,-7), Vector3(69.5,0,4), Vector3(186,0,-198.5), Vector3(-12,0,-184), Vector3(192,0,26.8)]:
		game.boat.position = position
		check(not game._boat_blocked(Vector2(position.x, position.z)), "boat can reach shore at %s" % position)
		check(game._shore_system.landing_point() != null, "landing around shore at %s" % position)
	for position in [Vector3(-18.5, 0, 17), Vector3(18.5, 0, 17), Vector3(10, 0, 27.1)]:
		game.boat.position = position
		check(not game._boat_blocked(Vector2(position.x, position.z)) and game._shore_system.landing_point() != null, "safe landing around the home island at %s" % position)
	game.boat.position = Vector3(98, 0, 12)
	var barrier := StaticBody3D.new()
	var barrier_shape := CollisionShape3D.new()
	var barrier_box := BoxShape3D.new()
	barrier_box.size = Vector3(8.0, 2.0, 0.2)
	barrier_shape.shape = barrier_box
	barrier.position = Vector3(98, 0.9, 11)
	barrier.add_child(barrier_shape)
	game.add_child(barrier)
	await physics_frame
	check(game._shore_system.landing_point() == null, "landing cannot pass through a wall")
	barrier_box.size = Vector3(0.12, 2.0, 0.2)
	barrier.position.x = 98.23
	await physics_frame
	check(not game._shore_system._landing_path_clear(game.boat.global_position, Vector3(98, 0, 9.0)), "landing path reserves body clearance beside obstacles")
	barrier.queue_free()
	await physics_frame
	game.boat_velocity = Vector3(3,0,0)
	check(game._shore_system.landing_point() == null, "cannot land at speed")
	var original_path: String = game.save_path
	game.save_path = original_path + ".bad"
	var corrupt = FileAccess.open(game.save_path, FileAccess.WRITE)
	corrupt.store_string("{broken")
	corrupt.close()
	check(not game._save_system._load_game() and FileAccess.get_file_as_string(game.save_path) == "{broken", "invalid save is preserved for recovery")
	game._menu_system.open("main")
	check(game._menu_system.buttons[0].disabled and game._menu_system.status.text.contains("повреждено"), "main menu explains and disables invalid save")
	game._menu_system.perform("new")
	check(game._menu_system.confirmation == "new" and FileAccess.file_exists(game.save_path), "damaged save still needs confirmation before reset")
	game._menu_system.close()
	corrupt = FileAccess.open(game.save_path, FileAccess.WRITE)
	corrupt.store_string("{}")
	corrupt.close()
	check(not game._save_system._load_game(), "empty save is not silently treated as a new game")
	corrupt = FileAccess.open(game.save_path, FileAccess.WRITE)
	corrupt.store_string('{"version":1,"energy":"broken","boat_position":[1,2,3]}')
	corrupt.close()
	var energy_before_bad_load: float = game.energy
	check(not game._save_system._load_game() and game.energy == energy_before_bad_load, "wrong field types do not partially change progress")
	corrupt = FileAccess.open(game.save_path, FileAccess.WRITE)
	corrupt.store_string('{"version":999,"energy":42}')
	corrupt.close()
	game._menu_system.open("main")
	check(game._menu_system.buttons[0].disabled and game._menu_system.status.text.contains("новой версией"), "newer save version is reported without deletion")
	game._menu_system.close()
	game._save_system.reset()
	game.save_path = original_path
	game.save_path = "user://missing_test_directory_%d/save.json" % Time.get_ticks_usec()
	check(not game._save_game() and game.message.contains("Не удалось сохранить"), "failed automatic save warns player")
	game.player.position = game.world_definition.bed_position
	game.riding = false
	game._show_sleep()
	game._sleep_confirm()
	check(game.message.contains("Не удалось сохранить"), "sleep does not hide save failure")
	game.save_path = original_path
	var settings_path = "user://settings_test_%d.json" % Time.get_ticks_usec()
	game._settings_system.path = settings_path
	game.user_reel_assist = true
	game.user_haptic_scale = 0.25
	game._settings_system.save_settings()
	game.user_reel_assist = false
	game.user_haptic_scale = 1.0
	game._settings_system.load_settings()
	check(game.user_reel_assist and is_equal_approx(game.user_haptic_scale, 0.25), "player settings survive save and load")
	game._save_system.reset()
	check(FileAccess.file_exists(settings_path), "resetting progress preserves player settings")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	game.queue_free()
	print("PASS: saves, pause and island landing" if failures == 0 else "FAIL: saves, pause and island landing")
	quit(1 if failures else 0)
