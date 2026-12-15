extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run_test")
func check(value: bool, message: String) -> void:
	if not value:
		push_error("FAILED: " + message)
		failures += 1
func run_test() -> void:
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://sim_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	check(game.vr_simulator and game.vr_active and not root.use_xr, "simulator starts without XR hardware")
	check(game.save_path.begins_with("user://sim_test_"), "simulator uses isolated test save")
	game.tuning.stroke_direction = game.tuning_defaults.stroke_direction
	game.player.position = Vector3(0, 0, 5)
	game._on_vr_left_button("ax_button")
	check(game.riding, "simulator boards boat")
	game.boat.position = Vector3(0, 0, -5)
	game._update_boat_pose(0.016)
	game._update_simulated_hands(0.016)
	game._update_vr_rowing(0.016)
	check(not game.vr_holding_oar[0] and not game.vr_holding_oar[1], "boarding leaves simulated oars released")
	game._on_vr_left_button("grip_click")
	game._update_simulated_hands(0.016)
	game._update_vr_rowing(0.016)
	check(game.vr_holding_oar[0], "simulated grip grips mounted oar")
	var event := InputEventKey.new()
	event.keycode = KEY_K
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	game._update_simulated_hands(0.05)
	game._update_vr_rowing(0.05)
	check(game.vr_row_strength > 0, "simulated backward stroke produces force")
	game._move_boat(0.05)
	check(game.boat_velocity.length() > 0, "simulated stroke moves boat")
	var release := InputEventKey.new()
	release.keycode = KEY_K
	release.pressed = false
	Input.parse_input_event(release)
	game._on_vr_left_button("grip_click")
	game._update_vr_rowing(0.016)
	check(not game.vr_holding_oar[0], "second simulated grip releases oar")
	game.left_handed = false
	game._settings_system.apply()
	game.right_controller.global_position = game.rod.global_position
	check(game._vr_fishing_system.pick_up(1), "right hand takes the rod when it is nearby")
	game.state = "reeling"
	game.vr_reel_grip = true
	game.tuning.reel_direction = 1.0
	game._vr_fishing_system.reset()
	var l_press := InputEventKey.new()
	l_press.keycode = KEY_L
	l_press.pressed = true
	Input.parse_input_event(l_press)
	await process_frame
	game._update_vr_input(0.05)
	var i_press := InputEventKey.new()
	i_press.keycode = KEY_I
	i_press.pressed = true
	Input.parse_input_event(i_press)
	await process_frame
	game._update_vr_input(0.05)
	check(game.vr_reel_active, "simulated second hand rotates the reel")
	var l_release := InputEventKey.new()
	l_release.keycode = KEY_L
	l_release.pressed = false
	Input.parse_input_event(l_release)
	var i_release := InputEventKey.new()
	i_release.keycode = KEY_I
	i_release.pressed = false
	Input.parse_input_event(i_release)
	game.state = "idle"
	game.boat.position = Vector3(20, 0, -30)
	game.sim_hand_offsets = [Vector3.ZERO, Vector3.ZERO]
	game._vr_fishing_system.reset()
	game._update_vr_input(0.05)
	var back_press := InputEventKey.new()
	back_press.keycode = KEY_DOWN
	back_press.pressed = true
	Input.parse_input_event(back_press)
	await process_frame
	game._update_vr_input(0.05)
	var back_release := InputEventKey.new()
	back_release.keycode = KEY_DOWN
	back_release.pressed = false
	Input.parse_input_event(back_release)
	var forward_press := InputEventKey.new()
	forward_press.keycode = KEY_UP
	forward_press.pressed = true
	Input.parse_input_event(forward_press)
	await process_frame
	game._update_vr_input(0.05)
	check(game.state == "idle", "moving the simulated rod does not cast")
	var cast := InputEventKey.new()
	cast.keycode = KEY_SPACE
	cast.pressed = true
	Input.parse_input_event(cast)
	Input.flush_buffered_events()
	game._update_vr_input(0.05)
	check(game.state == "idle" and game.vr_trigger_pressed, "holding trigger opens bail")
	var cast_release := InputEventKey.new()
	cast_release.keycode = KEY_SPACE
	cast_release.pressed = false
	Input.parse_input_event(cast_release)
	Input.flush_buffered_events()
	game._update_vr_input(0.05)
	check(game.state == "casting" and game.vr_ballistic_cast, "trigger release casts during simulated swing")
	var forward_release := InputEventKey.new()
	forward_release.keycode = KEY_UP
	forward_release.pressed = false
	Input.parse_input_event(forward_release)
	game._end_attempt("")
	game._update_vr_trigger(0.0)
	game._vr_fishing_system.toggle_rod(1)
	game.left_controller.global_position = game.rod.global_position
	check(game._vr_fishing_system.pick_up(0), "left hand takes the rod when it is nearby")
	game.state = "reeling"
	game.vr_reel_grip = true
	game._vr_fishing_system.reset()
	Input.parse_input_event(l_press)
	await process_frame
	game._update_vr_input(0.05)
	Input.parse_input_event(i_press)
	await process_frame
	game._update_vr_input(0.05)
	check(game.vr_reel_active, "opposite hand reels when left hand holds rod")
	Input.parse_input_event(l_release)
	Input.parse_input_event(i_release)
	game._save_system.reset()
	game.queue_free()
	print("PASS: simulator, oar grip, stroke and boat movement" if failures == 0 else "Simulator failures: %d" % failures)
	quit(1 if failures else 0)
