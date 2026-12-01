extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://tuning_gui_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._menu_system.close()
	game._tuning_toggle()
	await process_frame
	var slider := game._tuning_system._rows["acceleration"].slider as HSlider
	var old_value: float = game.tuning.acceleration
	var click_at := slider.get_global_rect().position + Vector2(slider.get_global_rect().size.x * 0.75, slider.get_global_rect().size.y * 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = click_at
	press.global_position = click_at
	root.push_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = click_at
	release.global_position = click_at
	root.push_input(release)
	await process_frame
	var ok: bool = game.tuning_open and game.tuning.acceleration > old_value and game.tuning_panel.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await process_frame
		var path := "user://tuning_panel_review.png"
		var error := root.get_texture().get_image().save_png(path)
		print("TUNING_SCREENSHOT: ", ProjectSettings.globalize_path(path) if error == OK else "capture failed")
	game._tuning_toggle()
	ok = ok and not game.tuning_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	game._save_system.reset()
	game.queue_free()
	print("PASS: mouse slider changes rowing physics" if ok else "FAIL: tuning slider")
	quit(0 if ok else 1)
