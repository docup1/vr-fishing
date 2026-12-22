extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAILED: " + message)

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://vr_fishing_playthrough_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	# Ballistic vectors below are expressed in world coordinates with -Z forward.
	game.player.rotation.y = 0.0
	game.riding = true
	game.boat.position = Vector3(45, 0, -25)
	game.player.position = game.boat.position + Vector3(0, 0.5, 0)
	game.right_controller.global_position = game.rod.global_position
	game._vr_fishing_system.toggle_rod()
	var fishing = game._vr_fishing_system
	var forward: Vector3 = (game.rod_tip.global_position - fishing.rod_controller().global_position).slide(Vector3.UP).normalized()
	var direction: Vector3 = (-game.camera.global_basis.z).slide(Vector3.UP).normalized()
	for i in 30: fishing.gesture_cast(direction * 4.0, 0.016)
	check(game.state == "idle", "lifting or extending the rod alone cannot cast")
	for i in 10: fishing.gesture_cast(-direction * 2.0, 0.016)
	fishing.reset()
	for i in 30: fishing.gesture_cast(direction * 4.0, 0.016)
	check(game.state == "idle", "pause discards backswing")
	for i in 10: fishing.gesture_cast(-direction * 2.0, 0.016)
	for i in 3: fishing.gesture_cast(direction * 4.0, 0.016)
	check(game.state == "casting" and game.vr_cast_velocity.dot(direction) > 0, "button-free cast")
	game._end_attempt("")
	for velocity in [Vector3(5,-1,0), Vector3(-3,4,-6), Vector3(1,21,-4)]:
		for hz in [30, 72, 90, 120]:
			fishing.reset()
			for i in 32: fishing.gesture_cast(Vector3.ZERO,0.01)
			var axis: Vector3 = velocity.slide(Vector3.UP).normalized()
			for i in 10: fishing.gesture_cast(-axis * 2.0,0.01)
			for i in 10:
				fishing.gesture_cast(velocity,0.01)
				if game.state == "casting": break
			check(game.state == "casting" and game.vr_cast_velocity.is_equal_approx(velocity), "unchanged release vector")
			game.bobber.global_position = Vector3(45,3,-25)
			var start: Vector3 = game.bobber.global_position
			var frames := int(hz / 3)
			for i in frames: game._session_system._update_fishing(1.0 / hz)
			var t: float = float(frames) / hz
			var expected: Vector3 = start + velocity * t + Vector3.DOWN * 4.905 * t * t
			check(game.bobber.global_position.distance_to(expected) < 0.001, "ballistic position at %d Hz" % hz)
			if velocity.y > 20:
				game._session_system._update_fishing(3.0)
				check(game.state == "casting", "high cast is not cut off")
			game._end_attempt("")
	var distances := []
	for speed in [3.0, 8.0]:
		game._update_vr_trigger(0.9)
		fishing.swing = forward * speed + Vector3.UP * 5.0
		game._update_vr_trigger(0.9)
		check(game.state == "idle", "no flight before release")
		game._update_vr_trigger(0.0)
		for frame in 60:
			game._session_system._update_fishing(0.05)
			if game.state != "casting": break
		check(game.state == "waiting", "test cast reaches water")
		distances.append((game.bobber.global_position - game.cast_start).dot(forward))
		game._end_attempt("")
	check(distances[1] > distances[0] * 2, "faster swing travels farther")
	print("Forward distances in metres: ", distances)
	game._update_vr_trigger(0.9)
	fishing.swing = -forward * 3.0 + Vector3.UP * 2.0
	game._update_vr_trigger(0.0)
	check(game.vr_cast_velocity.dot(forward) < 0, "backward release casts backward")
	game._end_attempt("")
	game._update_vr_trigger(0.9)
	fishing.swing = forward * 8.0 + Vector3.UP * 5.0
	game._update_vr_trigger(0.0)
	check(game.state == "casting" and game.bobber.visible and game.vr_ballistic_cast, "swing starts ballistic bobber flight")
	var reached_water := false
	for i in range(60):
		game._session_system._update_fishing(0.05)
		if game.state == "waiting":
			reached_water = true
			break
	check(reached_water, "ballistic bobber lands on water")
	game.wait_seconds = 0.0
	game._session_system._update_fishing(0.05)
	check(game.state == "bite", "fish bites")
	game.left_controller.global_position = game.reel_crank.get_node("Handle").global_position
	check(fishing.begin_reel(0), "second hand grips the reel during the bite")
	check(game.state == "reeling", "reel grip starts the fight")
	# Feed the same physical hand trajectory through aiming and the reel gesture.
	# Simulator mode only suppresses the absent headset's controller query here.
	game.vr_simulator = true
	var origin: Vector3 = fishing.aim_hand_origin
	for i in range(500):
		if game.state != "reeling": break
		var target_hand = origin + game.fishing_right * game.fish_offset.x / 4.0 + game.fishing_forward * game.fish_offset.y / 4.0
		fishing._update_motion(game.xr_origin.to_local(target_hand), 0.05)
		var angle := float(i) * 0.13
		var reel_hand = game.reel_crank.position + Vector3(0, sin(angle) * 0.15, cos(angle) * 0.15)
		game.vr_reel_active = false
		fishing._update_reel_position(reel_hand, 0.05)
		game._session_system._update_fishing(0.05)
	check(game.state == "dialogue" and game.progress >= 1.0, "physical hand motions complete the catch")
	game._save_system.reset()
	game.queue_free()
	print("PASS: VR fishing playthrough" if failures == 0 else "FAIL: VR fishing playthrough")
	quit(0 if failures == 0 else 1)
