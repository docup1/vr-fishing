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
	game.riding = true
	game.boat.position = Vector3(20, 0, -30)
	game._vr_fishing_system.toggle_rod()
	game._update_vr_trigger(0.9)
	check(game.state == "casting" and game.bobber.visible, "trigger starts visible cast")
	game._session_system._update_fishing(game.CAST_DURATION)
	check(game.state == "waiting", "bobber lands on the water")
	game.wait_seconds = 0.0
	game._session_system._update_fishing(0.05)
	check(game.state == "bite", "fish bites")
	var fishing = game._vr_fishing_system
	fishing.reset()
	fishing._update_motion(Vector3.ZERO, 0.05)
	fishing._update_motion(Vector3(0, 0.08, 0), 0.05)
	check(game.state == "reeling", "rod-hand movement hooks the fish")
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
