extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func run():
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://gesture_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.riding = true
	game.boat.position = Vector3(20,0,-30)
	var system = game._vr_fishing_system
	game.right_controller.global_position = game.rod.global_position
	system.toggle_rod()
	check(game.rod_mode and game.rod.visible, "toggle draws rod")
	system._update_motion(Vector3.ZERO, 0.02)
	system._update_motion(Vector3(0,0,0.03), 0.02)
	system._update_motion(Vector3(0,0,-0.1), 0.02)
	check(game.state == "idle", "moving the rod alone does not cast")
	game._fishing_action()
	check(game.state == "casting", "rod-hand swing casts")
	game.state = "waiting"
	game.wait_seconds = 0.0
	game._session_system._update_fishing(0.02)
	check(game.state == "bite", "bite event works without a connected XR device")
	check(game._audio_system.bite_player.playing and game._audio_system.bite_player.stream.data.size() > 0, "bite plays a sound cue")
	game.user_haptic_scale = 0.0
	check(is_zero_approx(game._vr_system.haptic_strength(0.65)), "haptics setting silences all controller feedback")
	game.user_haptic_scale = 1.0
	game.state = "bite"
	check(system.begin_reel(0), "second hand grips the reel")
	check(game.state == "reeling", "reel grip starts hooking")
	var aim_origin: Vector3 = game.xr_origin.to_local(system.aim_hand_origin)
	system._update_motion(aim_origin, 0.02)
	check(game.aim_destination.length() < 0.01, "rod aim begins at the centre of the water target")
	system._update_motion(aim_origin + Vector3(0.3,0,0), 0.02)
	check(game.aim_destination.length() > 0.5, "moving the rod hand steers the fishing target")
	var center: Vector3 = game.reel_crank.position
	game.vr_reel_active = false
	system._update_reel_position(center + Vector3(0,0,0.10), 0.02)
	system._update_reel_position(center + Vector3(0,0.04,0.092), 0.02)
	check(game.vr_reel_active and game.vr_reel_rate > 0.0, "circular hand movement reels at a measured speed")
	check(absf(game.reel_crank.rotation.x) > 0.01, "reel crank follows hand rotation")
	game.vr_reel_active = false
	system._update_reel_position(center + Vector3(0,0,0.10), 0.02)
	check(not game.vr_reel_active, "opposite rotation does not reel")
	system._update_reel_position(center + Vector3(1,0,0), 0.02)
	check(not game.vr_reel_active, "hand away from reel cannot reel")
	system._update_reel_position(center + Vector3(0,0,0.35), 0.02)
	system._update_reel_position(center + Vector3(0,0.05,0.346), 0.02)
	check(game.vr_reel_active, "a wider hand circle still turns the reel")
	game.user_reel_assist = false
	check(not system._apply_button_reel(1.0, 0.02), "trigger does not reel while accessibility option is disabled")
	game.user_reel_assist = true
	check(system._apply_button_reel(0.8, 0.02) and game.vr_reel_active and is_equal_approx(game.vr_reel_rate, 0.8), "enabled trigger reels at proportional speed")
	game.vr_reel_active = false
	check(not system._apply_button_reel(0.1, 0.02), "released trigger does not reel")
	game.user_reel_assist = false
	game._on_vr_right_button("by_button")
	check(game.state == "reeling" and game.rod_mode, "B does not override the assigned L3/R3 reel hold")
	game._on_vr_hand_released("primary_click", 0)
	check(game.state == "idle" and game.rod_mode, "releasing reel-hand L3 loses fish but keeps rod")
	game.right_controller.global_position = game.rod.global_position
	game._on_vr_right_button("primary_click")
	check(not game.rod_mode, "R3 stows the rod")
	game.right_controller.global_position = game.rod.global_position
	game._on_vr_right_button("primary_click")
	check(game.rod_mode, "R3 equips the rod again")
	system.drop_rod()
	check(game.rod_dropped and not game.rod_mode and game.rod.get_parent() == game.boat_hull and game.rod.visible, "released rod stays in the boat")
	game._on_vr_right_button("primary_click")
	check(game.rod_mode and not game.rod_dropped and game.rod.get_parent() == game.right_controller, "R3 picks the rod back up")
	system.reset()
	game.rod_mode = true
	system._update_motion(Vector3.ZERO, 0.02)
	system._update_motion(Vector3(0,0,-10), 1.0)
	check(game.state == "idle", "tracking gap does not cause a cast")
	game.state = "bite"
	system.reset()
	system._update_motion(Vector3.ZERO, 0.02)
	game._menu_system.open("pause")
	game._menu_system.close()
	system._update_motion(Vector3(0, 1, 0), 0.02)
	check(game.state == "bite", "moving rod while paused cannot cause a hook on resume")
	game.state = "idle"
	system.reset()
	system._update_motion(Vector3.ZERO, 0.02)
	game._toggle_catch_box()
	game._toggle_catch_box()
	system._update_motion(Vector3(0, 0, -0.5), 0.02)
	check(game.state == "idle", "moving rod while box is open cannot cast on close")
	game._save_system.reset()
	await create_timer(0.35).timeout
	game._audio_system.bite_player.stop()
	game.queue_free()
	print("PASS: VR gesture logic" if failures == 0 else "FAIL: VR gesture logic")
	quit(1 if failures else 0)
