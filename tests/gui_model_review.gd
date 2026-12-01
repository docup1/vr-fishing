extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://model_review_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._menu_system.close()
	game.boat.position = Vector3(0, 0, -9)
	game.riding = true
	game.rod_mode = false
	game.player.position = game.boat.position + Vector3(0, game.tuning.seat_height, 0)
	game.player.rotation.y = game.boat_hull.rotation.y + PI
	game.vr_boat_last_yaw = game.boat_hull.rotation.y
	game.camera.rotation = Vector3(-0.9, 0, 0)
	game.oar_auto_grab = [true, true]
	await create_timer(0.5).timeout
	var clear_view: bool = game.prompt_background.position.y < 150.0 and game.info_background.position.y < 150.0
	var path := "user://boat_model_review.png"
	var error := root.get_texture().get_image().save_png(path)
	print("MODEL_SCREENSHOT: ", ProjectSettings.globalize_path(path) if error == OK else "capture failed")
	if not clear_view: push_error("VR rowing hints cover the oar grips")
	game._save_system.reset()
	game.queue_free()
	quit(0 if error == OK and clear_view else 1)
