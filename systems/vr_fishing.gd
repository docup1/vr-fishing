extends RefCounted

var game
var cast_axis := Vector3.ZERO
var backswing := 0.0
var cast_window := 0.0
var forward_travel := 0.0
var stable_time := 0.0

func clear_gesture() -> void:
	cast_axis = Vector3.ZERO
	backswing = 0.0
	forward_travel = 0.0
	cast_window = 0.0
	stable_time = 0.0

func gesture_cast(velocity: Vector3, delta: float) -> void:
	if game.vr_trigger_pressed or game._vr_system.recall_held or game._menu_system.root.visible:
		clear_gesture()
		return
	if stable_time < 0.25:
		stable_time += delta
		return
	if cast_window <= 0.0:
		var horizontal := velocity.slide(Vector3.UP)
		if horizontal.length() < 0.75: return
		# Reject a forward reach as preparation. Gaze never steers the release.
		if horizontal.normalized().dot(-game.camera.global_basis.z) > 0.45: return
		cast_axis = -horizontal.normalized()
		cast_window = 0.85
	cast_window -= delta
	var speed := velocity.dot(cast_axis)
	if speed < 0:
		backswing -= speed * delta
		forward_travel = 0.0
	elif backswing >= 0.14:
		forward_travel += speed * delta
		if speed >= 1.65 and forward_travel >= 0.16 and speed > velocity.slide(Vector3.UP).length() * 0.6:
			launch(velocity)
			return
	if cast_window <= 0: clear_gesture()

var previous_tip := Vector3.ZERO
var swing := Vector3.ZERO
var float_velocity := Vector3.ZERO
var have_hand := false
var reel_in_reach := false
const HANDLE_REACH := 0.15

func guide_reel() -> void:
	var near := false
	if game.state == "bite" and game.rod_mode and game.vr_rod_hand in [0,1]:
		var handle: Node3D = game.reel_crank.get_node("Handle")
		near = reel_controller().global_position.distance_to(handle.global_position) <= HANDLE_REACH
		if near and not reel_in_reach:
			game._vr_system.hand_haptic(1-game.vr_rod_hand, 0.28, 0.06)
	reel_in_reach = near

var reel_previous_angle := 0.0
var reel_tracking := false

func interrupt_reel() -> void:
	reel_tracking = false
	reel_winding_sign = 0.0
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
var reel_accumulated := 0.0
var reel_winding_sign := 0.0
var aim_tip_origin := Vector3.ZERO
var aim_hand_origin := Vector3.ZERO
var drop_tween: Tween

func attach_hand_visual(index: int, grip: Node3D) -> void:
	var hand: Node3D = game.hand_visuals[index]
	if hand.has_method("force_grip_trigger"): hand.force_grip_trigger(1,1)
	hand.reparent(grip, false)
	hand.position = Vector3.ZERO
	hand.rotation = Vector3.ZERO

func release_hand_visual(index: int) -> void:
	var controller: XRController3D = game.left_controller if index == 0 else game.right_controller
	var hand: Node3D = game.hand_visuals[index]
	if hand.get_parent() != controller:
		if hand.has_method("force_grip_trigger"): hand.force_grip_trigger()
		hand.reparent(controller, false)
		hand.position = Vector3.ZERO
		hand.rotation = Vector3.ZERO

func release_oars() -> void:
	for index in range(2):
		game.vr_holding_oar[index] = false
		game.vr_row_tracking[index] = false
		game.vr_oar_force[index] = 0.0
		release_hand_visual(index)

func _init(owner):
	game = owner

func reset():
	clear_gesture()
	game.vr_trigger_pressed = false
	swing = Vector3.ZERO
	float_velocity = Vector3.ZERO
	have_hand = false
	reel_tracking = false
	reel_accumulated = 0.0
	reel_winding_sign = 0.0
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0

func rod_controller() -> XRController3D:
	return game.left_controller if game.vr_rod_hand == 0 else game.right_controller

func reel_controller() -> XRController3D:
	return game.right_controller if game.vr_rod_hand == 0 else game.left_controller

func release_reel() -> void:
	if game.vr_rod_hand in [0,1]: release_hand_visual(1-game.vr_rod_hand)
	game.vr_reel_grip = false
	reel_tracking = false

func place_on_boat(animated: bool) -> void:
	release_reel()
	game.bobber.visible = false
	game._set_line_visible(false)
	game.vr_trigger_pressed = false
	game.vr_reel_grip = false
	if is_instance_valid(drop_tween): drop_tween.kill()
	if game.rod.get_parent() != game.boat_hull:
		game.rod.reparent(game.boat_hull, true)
	var alignment = game.world_definition.model_alignment
	var target: Vector3 = game._world_system.authored_rod.origin
	if game.left_handed: target.x *= -1
	var rotation: Vector3 = game._world_system.authored_rod.basis.get_euler()
	if animated:
		drop_tween = game.create_tween().set_parallel()
		drop_tween.tween_property(game.rod, "position", target, 0.35).set_trans(Tween.TRANS_CUBIC)
		drop_tween.tween_property(game.rod, "rotation", rotation, 0.35).set_trans(Tween.TRANS_CUBIC)
	else:
		game.rod.position = target
		game.rod.rotation = rotation
	game.rod.visible = true
	game.vr_rod_hand = -1

func can_pick_up(hand_index: int, reach: float = 0.75) -> bool:
	if hand_index not in [0, 1] or not game.riding or game.rod_mode or game.state != "idle": return false
	var controller: XRController3D = game.left_controller if hand_index == 0 else game.right_controller
	return (game.vr_simulator or controller.get_is_active() or DisplayServer.get_name() == "headless") and controller.global_position.distance_to(game.rod.global_position) <= reach

func pick_up(hand_index: int) -> bool:
	if not can_pick_up(hand_index): return false
	game.vr_reel_grip = false
	if is_instance_valid(drop_tween): drop_tween.kill()
	var controller: XRController3D = game.left_controller if hand_index == 0 else game.right_controller
	game.rod.reparent(controller, false)
	game.rod.position = game.world_definition.model_alignment.rod_vr_position
	game.rod.rotation = Vector3.ZERO
	game.vr_rod_hand = hand_index
	var side := 1.0 if hand_index == 1 else -1.0
	game.reel_crank.position.x = -0.027 * side
	game.reel_crank.basis = Basis.from_scale(Vector3(side,1,1))
	game.rod_mode = true
	game.rod_dropped = false
	game.rod.visible = true
	game.oar_auto_grab = [false, false]
	release_oars()
	game.sim_hand_offsets = [Vector3.ZERO, Vector3.ZERO]
	game.vr_oar_force = [0.0, 0.0]
	game.vr_oar_filtered = [0.0, 0.0]
	game.vr_row_tracking = [false, false]
	reset()
	game._show_message("Удочка в %s руке. Вторая рука свободна для катушки." % ("левой" if hand_index == 0 else "правой"), 4)
	game._vr_system.hand_haptic(hand_index, 0.3, 0.07)
	return true

func toggle_rod(hand_index: int = -1) -> void:
	if not game.riding or game.state != "idle" or game.book_open or game.map_open: return
	if game.rod_mode:
		game.rod_mode = false
		place_on_boat(true)
		game.oar_auto_grab = [false, false]
		reset()
		game._show_message("Удочка лежит на борту. Гребите руками.", 4)
		return
	if hand_index < 0: hand_index = 0 if game.left_handed else 1
	if not pick_up(hand_index):
		game._show_message("Поднесите контроллер к рукояти удочки на борту.", 4)

func drop_rod() -> void:
	if not game.rod_mode or not game.riding or game.state == "reeling": return
	if game.state in ["casting", "waiting", "bite", "reeling"]:
		game._end_attempt("Удочка выпущена, рыба сорвалась.")
	game.rod_mode = false
	game.rod_dropped = true
	place_on_boat(true)
	game.oar_auto_grab = [false, false]
	reset()
	game._show_message("Удочка на борту.", 5)

func update(delta: float):
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
	if not game.rod_mode or not game.riding or game.book_open or game.map_open:
		reset()
		return
	var active_controller := rod_controller()
	if not active_controller.get_is_active():
		reset()
		if game.state == "reeling": interrupt_reel()
		return
	var hand: Vector3 = game.xr_origin.to_local(active_controller.global_position)
	_update_motion(hand, delta)

func _update_motion(hand: Vector3, delta: float):
	var had_hand := have_hand
	have_hand = true
	var tip: Vector3 = game.xr_origin.to_local(game.rod_tip.global_position)
	var v := Vector3.ZERO
	if had_hand and delta > 0 and delta < 0.1:
		v = game.xr_origin.global_basis * (tip - previous_tip) / delta
	var sample_jump := tip.distance_to(previous_tip)
	previous_tip = tip
	if game.state == "idle":
		if not had_hand or delta <= 0 or delta >= 0.1 or not v.is_finite() or sample_jump > 1.5:
			clear_gesture()
			swing = Vector3.ZERO
			float_velocity = Vector3.ZERO
			game.bobber.global_position = game.rod_tip.global_position + Vector3.DOWN * 0.32
		else:
			swing = v
			hanging_float()
			float_velocity = (float_velocity + Vector3.DOWN * 9.81 * delta) * exp(-1.6 * delta)
			var offset: Vector3 = game.bobber.global_position + float_velocity * delta - game.rod_tip.global_position
			if offset.length() >= 0.32:
				var axis := offset.normalized()
				float_velocity -= axis * maxf(0, (float_velocity - swing).dot(axis))
			game.bobber.global_position = game.rod_tip.global_position + offset.limit_length(0.32)
			gesture_cast(swing, delta)
	elif game.state == "reeling":
		# The hook position is the neutral centre of the water target. This lets
		# the player guide the fish by moving the rod hand in both directions.
		var hand_delta: Vector3 = game.xr_origin.to_global(hand) - aim_hand_origin
		var axis: Vector3 = game.rod_tip.global_position - rod_controller().global_position
		var tilt: Vector3 = axis - aim_tip_origin
		hand_delta += tilt * 0.4 + game.fishing_forward * tilt.y * 0.35
		game.aim_destination = Vector2(
			clampf(hand_delta.dot(game.fishing_right) * 4.0, -game.FISHING_RANGE, game.FISHING_RANGE),
			clampf(hand_delta.dot(game.fishing_forward) * 4.0, -game.FISHING_RANGE, game.FISHING_RANGE))
		if not game.vr_simulator and game.vr_reel_grip: _update_reel(delta)

func hanging_float() -> void:
	var tip: Vector3 = game.rod_tip.global_position
	if not game.bobber.visible:
		game.bobber.global_position = tip + Vector3.DOWN * 0.32
		game.bobber.visible = true
		game._set_line_visible(true)

func launch(velocity: Vector3) -> bool:
	clear_gesture()
	if not game.rod_mode or game.state != "idle" or not game.riding: return false
	hanging_float()
	var start: Vector3 = game.bobber.global_position
	game.vr_cast_velocity = velocity
	game.vr_ballistic_cast = true
	game._fishing_action()
	if game.state != "casting":
		game.vr_ballistic_cast = false
		return false
	game.bobber.global_position = start
	game.cast_start = start
	game._vr_system.hand_haptic(game.vr_rod_hand, 0.45, 0.075)
	return true

func begin_reel(index: int) -> bool:
	if game.state != "bite" or not game.rod_mode or index == game.vr_rod_hand: return false
	var controller: XRController3D = game.left_controller if index == 0 else game.right_controller
	var handle := game.reel_crank.get_node("Handle") as Node3D
	if controller.global_position.distance_to(handle.global_position) > HANDLE_REACH:
		return false
	attach_hand_visual(index, handle)
	game._vr_system.hand_haptic(index, 0.5, 0.08)
	game._vr_system.hand_haptic(game.vr_rod_hand, 0.75, 0.12)
	game.vr_reel_grip = true
	aim_tip_origin = game.rod_tip.global_position - rod_controller().global_position
	game._fishing_action()
	aim_hand_origin = rod_controller().global_position
	reel_tracking = false
	return true

func _update_reel(delta: float):
	var other_controller := reel_controller()
	if not other_controller.get_is_active() or delta <= 0.0 or delta > 0.1:
		interrupt_reel()
		return
	var hand: Vector3 = game.rod.to_local(other_controller.global_position)
	_update_reel_position(hand, delta)

func _update_reel_position(hand: Vector3, delta: float):
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
	if not game.vr_reel_grip or delta <= 0 or delta > 0.1:
		interrupt_reel()
		return
	var offset: Vector3 = hand - game.reel_crank.position
	var radius := Vector2(offset.y, offset.z).length()
	if absf(offset.x) > 0.45 or radius < 0.035 or radius > game.tuning.reel_radius:
		reel_tracking = false
		reel_winding_sign = 0.0
		return
	var angle := atan2(offset.y, offset.z)
	if reel_tracking:
		var rotation := angle_difference(reel_previous_angle, angle)
		# Limit angular speed to ignore tracking discontinuities.
		if rotation * game.tuning.reel_direction > delta * game.tuning.reel_speed and absf(rotation) < 1.5:
			var tick := PI / 4.0
			if fmod(reel_accumulated, tick) + absf(rotation) >= tick:
				game._vr_system.hand_haptic(1 - game.vr_rod_hand, 0.27, 0.035)
			reel_accumulated += absf(rotation)
			game.vr_reel_active = true
			game.vr_reel_rate = clampf(absf(rotation) / (TAU * delta), 0.0, 2.0)
			game.reel_crank.rotate_object_local(Vector3.RIGHT, -rotation)
			reel_accumulated = fmod(reel_accumulated, TAU)
	reel_previous_angle = angle
	reel_tracking = true
