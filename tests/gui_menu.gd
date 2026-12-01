extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://menu_gui_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._menu_system.show_main()
	await process_frame
	await process_frame
	var button: Button = game._menu_system.buttons[2]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = button.get_global_rect().get_center()
	click.global_position = click.position
	root.push_input(click)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = click.position
	release.global_position = click.position
	root.push_input(release)
	await process_frame
	print("MENU_CLICK_OK=", game._menu_system.mode == "settings")
	quit(0 if game._menu_system.mode == "settings" else 1)
