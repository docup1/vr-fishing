extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var alignment = load("res://scenes/models/model_alignment.tres")
	var previous_height: float = alignment.boat_visual_height
	var previous_rod: Vector3 = alignment.rod_vr_position
	var previous_stow: Vector3 = alignment.rod_vr_stow_position
	alignment.boat_visual_height = -0.31
	alignment.rod_vr_position = Vector3(0.1, -0.08, -0.2)
	alignment.rod_vr_stow_position = Vector3(-0.72, 0.32, -0.68)
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://alignment_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.left_handed = false
	game._settings_system.apply()
	var hull_model := game.boat_hull.get_node("DesignerBoat") as Node3D
	var ok: bool = is_equal_approx(hull_model.position.y, -0.31) and game.rod.position == alignment.rod_vr_stow_position
	game.riding = true
	game.right_controller.global_position = game.rod.global_position
	game._vr_fishing_system.pick_up(1)
	ok = ok and game.rod.position == alignment.rod_vr_position
	alignment.boat_visual_height = previous_height
	alignment.rod_vr_position = previous_rod
	alignment.rod_vr_stow_position = previous_stow
	game._save_system.reset()
	game.queue_free()
	if not ok: push_error("World model alignment resource was not applied")
	print("PASS: imported model alignment resource" if ok else "FAIL: model alignment resource")
	quit(0 if ok else 1)
