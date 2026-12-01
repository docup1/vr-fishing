extends RefCounted

var game
var previous_hand := Vector3.ZERO
var have_hand := false
var reel_previous_angle := 0.0
var reel_tracking := false
var reel_accumulated := 0.0
var reel_winding_sign := 0.0
var aim_hand_origin := Vector3.ZERO
var rod_grip_armed := false
var drop_tween: Tween

func _init(owner):
	game = owner

func reset():
	have_hand = false
	reel_tracking = false
	reel_accumulated = 0.0
	reel_winding_sign = 0.0
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
	rod_grip_armed = false

func rod_controller() -> XRController3D:
	return game.left_controller if game.vr_rod_hand == 0 else game.right_controller

func reel_controller() -> XRController3D:
	return game.right_controller if game.vr_rod_hand == 0 else game.left_controller

func place_on_boat(animated: bool) -> void:
	if is_instance_valid(drop_tween): drop_tween.kill()
	if game.rod.get_parent() != game.boat_hull:
		game.rod.reparent(game.boat_hull, true)
	var alignment = game.world_definition.model_alignment
	var target: Vector3 = alignment.rod_vr_stow_position
	target.x = absf(target.x) * (1.0 if game.left_handed else -1.0)
	var rotation: Vector3 = alignment.rod_vr_stow_rotation_degrees * (PI / 180.0)
	if game.left_handed: rotation.y = TAU - rotation.y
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
	if game.vr_simulator or DisplayServer.get_name() == "headless": return true
	var controller: XRController3D = game.left_controller if hand_index == 0 else game.right_controller
	return controller.get_is_active() and controller.global_position.distance_to(game.rod.global_position) <= reach

func pick_up(hand_index: int) -> bool:
	if not can_pick_up(hand_index): return false
	if is_instance_valid(drop_tween): drop_tween.kill()
	var controller: XRController3D = game.left_controller if hand_index == 0 else game.right_controller
	game.rod.reparent(controller, false)
	game.rod.position = game.world_definition.model_alignment.rod_vr_position
	game.rod.rotation = Vector3.ZERO
	game.vr_rod_hand = hand_index
	game.rod_mode = true
	game.rod_dropped = false
	game.rod.visible = true
	game.oar_auto_grab = [false, false]
	game.sim_hand_offsets = [Vector3.ZERO, Vector3.ZERO]
	game.vr_holding_oar = [false, false]
	game.vr_oar_force = [0.0, 0.0]
	game.vr_oar_filtered = [0.0, 0.0]
	game.vr_row_tracking = [false, false]
	reset()
	if not game.vr_simulator and controller.get_is_active() and controller.get_float("grip") > 0.6:
		rod_grip_armed = true
	game._show_message("Удочка в %s руке. Курок — заброс, другая рука — катушка." % ("левой" if hand_index == 0 else "правой"), 4)
	game._vr_system.hand_haptic(hand_index, 0.3, 0.07)
	return true

func toggle_rod(hand_index: int = -1) -> void:
	if not game.riding or game.state != "idle" or game.book_open or game.map_open: return
	if game.rod_mode:
		game.rod_mode = false
		place_on_boat(true)
		game.oar_auto_grab = [true, true]
		reset()
		game._show_message("Удочка лежит на борту. Гребите руками.", 4)
		return
	if hand_index < 0: hand_index = 0 if game.left_handed else 1
	if not pick_up(hand_index):
		game._show_message("Поднесите контроллер к рукояти удочки на борту.", 4)

func drop_rod() -> void:
	if not game.rod_mode or not game.riding: return
	if game.state in ["casting", "waiting", "bite", "reeling"]:
		game._end_attempt("Удочка выпущена, рыба сорвалась.")
	game.rod_mode = false
	game.rod_dropped = true
	place_on_boat(true)
	game.oar_auto_grab = [true, true]
	reset()
	game._show_message("Удочка на борту. Поднесите любую руку и нажмите хват.", 5)

func update(delta: float):
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
	if game.riding and not game.rod_mode and game.state == "idle" and not game.book_open and not game.map_open:
		var nearest_hand := -1
		var nearest_distance := INF
		for hand_index in range(2):
			var controller: XRController3D = game.left_controller if hand_index == 0 else game.right_controller
			var pressed: bool = controller.get_is_active() and controller.get_float("grip") > 0.6
			var distance: float = controller.global_position.distance_to(game.rod.global_position)
			if pressed and distance < nearest_distance and can_pick_up(hand_index, 0.24):
				nearest_hand = hand_index
				nearest_distance = distance
		if nearest_hand >= 0: pick_up(nearest_hand)
	if not game.rod_mode or not game.riding or game.book_open or game.map_open:
		reset()
		return
	var active_controller := rod_controller()
	if not active_controller.get_is_active():
		reset()
		return
	if not game.vr_simulator:
		var grip: float = active_controller.get_float("grip")
		if grip > 0.6: rod_grip_armed = true
		elif rod_grip_armed and grip < 0.25:
			drop_rod()
			return
	var hand: Vector3 = game.xr_origin.to_local(active_controller.global_position)
	_update_motion(hand, delta)

func _update_motion(hand: Vector3, delta: float):
	var hand_velocity := Vector3.ZERO
	if have_hand and delta > 0.0 and delta < 0.1:
		hand_velocity = (hand - previous_hand) / delta
	previous_hand = hand
	have_hand = true
	if game.state == "bite" and hand_velocity.y > game.tuning.hook_velocity:
		game._fishing_action()
		reset()
		aim_hand_origin = game.xr_origin.to_global(hand)
	elif game.state == "reeling":
		# The hook position is the neutral centre of the water target. This lets
		# the player guide the fish by moving the rod hand in both directions.
		var hand_delta: Vector3 = game.xr_origin.to_global(hand) - aim_hand_origin
		game.aim_destination = Vector2(
			clampf(hand_delta.dot(game.fishing_right) * 4.0, -game.FISHING_RANGE, game.FISHING_RANGE),
			clampf(hand_delta.dot(game.fishing_forward) * 4.0, -game.FISHING_RANGE, game.FISHING_RANGE))
		if not game.vr_simulator: _update_reel(delta)

func _update_reel(delta: float):
	var other_controller := reel_controller()
	if not other_controller.get_is_active() or delta <= 0.0 or delta > 0.1:
		reel_tracking = false
		reel_winding_sign = 0.0
		return
	if _apply_button_reel(other_controller.get_float("trigger"), delta):
		reel_tracking = false
		reel_winding_sign = 0.0
		return
	var hand: Vector3 = game.rod.to_local(other_controller.global_position)
	_update_reel_position(hand, delta)

func _apply_button_reel(trigger: float, delta: float) -> bool:
	if not game.user_reel_assist or game.state != "reeling" or trigger < 0.55: return false
	game.vr_reel_active = true
	game.vr_reel_rate = clampf(trigger, 0.55, 1.0)
	game.reel_crank.rotate_object_local(Vector3.RIGHT, delta * 4.0 * game.vr_reel_rate * game.tuning.reel_direction)
	return true

func _update_reel_position(hand: Vector3, delta: float):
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
		if absf(rotation) < 1.5 and absf(rotation) / delta > game.tuning.reel_speed:
			if is_zero_approx(reel_winding_sign): reel_winding_sign = signf(rotation)
		if signf(rotation) == reel_winding_sign and absf(rotation) < 1.5 and absf(rotation) / delta > game.tuning.reel_speed:
			reel_accumulated += absf(rotation)
			game.vr_reel_active = true
			game.vr_reel_rate = clampf(absf(rotation) / (TAU * delta), 0.0, 2.0)
			game.reel_crank.rotate_object_local(Vector3.RIGHT, rotation)
			reel_accumulated = fmod(reel_accumulated, TAU)
	reel_previous_angle = angle
	reel_tracking = true
