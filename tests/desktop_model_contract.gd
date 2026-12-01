extends SceneTree

func _initialize(): call_deferred("run")

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://desktop_model_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var bounds: AABB = game._world_system._asset_bounds(game.rod.get_child(0))
	var correct_tip: bool = absf(bounds.position.z - game.rod_tip.position.z) < 0.03
	var correct_reel: bool = bounds.has_point(game.reel_crank.position)
	var attached_to_camera: bool = game.rod.get_parent() == game.camera
	var ok = correct_tip and correct_reel and attached_to_camera
	if not ok: push_error("Desktop rod tip, reel or camera attachment does not match model")
	game._save_system.reset()
	game.queue_free()
	print("PASS: desktop rod model and interaction points" if ok else "FAIL: desktop rod model")
	quit(0 if ok else 1)
