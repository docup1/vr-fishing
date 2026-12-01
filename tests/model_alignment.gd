extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var alignment = load("res://scenes/models/model_alignment.tres")
	var previous_height: float = alignment.boat_visual_height
	var previous_rod: Vector3 = alignment.rod_vr_position
	alignment.boat_visual_height = -0.31
	alignment.rod_vr_position = Vector3(0.1, -0.08, -0.2)
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://alignment_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var hull_model := game.boat_hull.get_node("DesignerBoat") as Node3D
	var ok: bool = is_equal_approx(hull_model.position.y, -0.31) and game.rod.position == alignment.rod_vr_position
	alignment.boat_visual_height = previous_height
	alignment.rod_vr_position = previous_rod
	game._save_system.reset()
	game.queue_free()
	if not ok: push_error("World model alignment resource was not applied")
	print("PASS: imported model alignment resource" if ok else "FAIL: model alignment resource")
	quit(0 if ok else 1)
