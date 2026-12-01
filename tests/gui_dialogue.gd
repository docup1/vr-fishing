extends SceneTree

func _initialize(): call_deferred("run")

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://dialogue_gui_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._menu_system.close()
	game.riding = true
	game.current_type = "boss"
	game.current_fish = "Ёрш Игла"
	game.current_zone = 0
	game.state = "dialogue"
	game._narrative_system.start("boss_igla")
	game._update_ui()
	await process_frame
	var button: Button = game.dialogue_buttons[1]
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
	var ok: bool = game.state == "idle" and game.pending_fish.size() == 1 and game.pending_fish[0].name == "Ёрш Игла"
	game._save_system.reset()
	game.queue_free()
	print("PASS: mouse selects dialogue response" if ok else "FAIL: dialogue mouse input")
	quit(0 if ok else 1)
