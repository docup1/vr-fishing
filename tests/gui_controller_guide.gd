extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://controller_guide_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._menu_system.open("main")
	game._menu_system.perform("controls")
	await process_frame
	var guide: Control = game._menu_system.controller_guide
	var ok: bool = game._menu_system.mode == "controls" and guide.visible and guide.size.x >= 940
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		var path := "user://controller_guide_review.png"
		var error := root.get_texture().get_image().save_png(path)
		print("GUIDE_SCREENSHOT: ", ProjectSettings.globalize_path(path) if error == OK else "capture failed")
		ok = ok and error == OK
	game._menu_system.perform("controls_back")
	ok = ok and game._menu_system.mode == "main" and not guide.visible
	game._save_system.reset()
	game.queue_free()
	print("PASS: Quest controller guide opens and closes" if ok else "FAIL: Quest controller guide")
	quit(0 if ok else 1)
