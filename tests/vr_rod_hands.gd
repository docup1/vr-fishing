extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func swing_without_trigger(game) -> void:
	var fishing = game._vr_fishing_system
	var hand: Node3D = fishing.rod_controller()
	var start := hand.global_position
	var forward: Vector3 = (-game.camera.global_basis.z).slide(Vector3.UP).normalized()
	for speed in [0.0, -1.6, 3.4]:
		for frame in (30 if speed == 0 else 10):
			hand.global_position += forward * speed * 0.016
			fishing._update_motion(game.xr_origin.to_local(hand.global_position),0.016)
			if game.state == "casting": break
		if speed <= 0: check(game.state == "idle", "pickup and backswing do not cast")
	hand.global_position = start

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://rod_hands_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.riding = true
	game.boat.position = Vector3(45, 0, -25)
	check(game.rod.get_parent() == game.boat_hull and game.rod.visible and game.vr_rod_hand == -1, "rod rests on boat before pickup")
	var grip: Vector3 = game.rod.global_position
	for i in range(90): game._fishing_system._update_fishing_visuals()
	var tip: Vector3 = game.rod_tip.global_position
	check((tip - grip).dot(game.boat_hull.global_basis.z) > 1.5, "stowed rod keeps pointing along the boat while idle")
	game.left_controller.global_position = game.rod.global_position
	game._on_vr_left_button("grip_click")
	check(game.rod_mode and game.vr_rod_hand == 0 and game.rod.get_parent() == game.left_controller, "left hand takes rod from boat")
	check(game._vr_fishing_system.reel_controller() == game.right_controller, "right hand becomes reel hand")
	game._settings_system.apply()
	check(game.rod.get_parent() == game.left_controller, "changing preferences does not move held rod to other hand")
	swing_without_trigger(game)
	check(game.state == "casting" and game.bobber.visible, "left-hand swing casts")
	game._end_attempt("")
	game._update_vr_trigger(0.1)
	game._vr_fishing_system.drop_rod()
	check(not game.rod_mode and game.rod_dropped and game.vr_rod_hand == -1 and game.rod.get_parent() == game.boat_hull and game.rod.visible, "released rod returns to boat")
	game.right_controller.global_position = game.rod.global_position
	game._on_vr_right_button("grip_click")
	check(game.rod_mode and not game.rod_dropped and game.vr_rod_hand == 1 and game.rod.get_parent() == game.right_controller, "right hand takes released rod from boat")
	check(game._vr_fishing_system.reel_controller() == game.left_controller, "left hand becomes reel hand")
	swing_without_trigger(game)
	check(game.state == "casting" and game.bobber.visible, "right-hand swing casts")
	game._end_attempt("")
	game.boat.position = game.world_definition.boat_spawn
	game.boat_hull.rotation.y = deg_to_rad(game.world_definition.boat_spawn_yaw_degrees)
	game.player.rotation.y = game.boat_hull.rotation.y + PI
	game._fishing_action()
	check(game.state == "casting", "casting from the starting boat reaches open water")
	game._end_attempt("")
	game.boat_hull.rotation.y = 0.0
	check(game._save_system._save_game() and game._save_system._load_game(), "legacy boat orientation can be restored")
	check(absf(angle_difference(game.boat_hull.rotation.y, PI)) < 0.01 and game.rod.get_parent() == game.boat_hull, "old mooring save faces open water and stows held rod")
	game._save_system.reset()
	game.queue_free()
	print("PASS: either hand can fish with a boat-mounted rod" if failures == 0 else "FAIL: rod hand selection")
	quit(0 if failures == 0 else 1)
