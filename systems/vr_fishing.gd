extends RefCounted

var game
var locked_length := -1.0
var previous_tip := Vector3.ZERO
var swing := Vector3.ZERO
var swing_age := 0.0
var previous_hand := Vector3.ZERO
var have_hand := false
var reel_previous_angle := 0.0
var reel_tracking := false
var reel_accumulated := 0.0
var reel_winding_sign := 0.0
var aim_hand_origin := Vector3.ZERO
var drop_tween: Tween

func attach_hand_visual(index: int, grip: Node3D) -> void:
	if game.vr_simulator: return
	var hand: Node3D = game.hand_visuals[index]
	hand.reparent(grip, false)
	hand.position = Vector3.ZERO
	hand.rotation = Vector3.ZERO

func release_hand_visual(index: int) -> void:
	if game.vr_simulator: return
	var controller: XRController3D = game.left_controller if index == 0 else game.right_controller
	var hand: Node3D = game.hand_visuals[index]
	if hand.get_parent() != controller:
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
	swing = Vector3.ZERO
	swing_age = 0.0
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

func place_on_boat(animated: bool) -> void:
	game.bobber.visible = false
	game._set_line_visible(false)
	game.vr_trigger_pressed = false
	game.vr_reel_grip = false
	if is_instance_valid(drop_tween): drop_tween.kill()
	if game.rod.get_parent() != game.boat_hull:
		game.rod.reparent(game.boat_hull, true)
	var alignment = game.world_definition.model_alignment
	var target: Vector3 = alignment.rod_vr_stow_position
	target.x = -absf(target.x)
	var rotation: Vector3 = alignment.rod_vr_stow_rotation_degrees * (PI / 180.0)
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
	game._show_message("Удочка в %s руке. Курок — заброс, другая рука — катушка." % ("левой" if hand_index == 0 else "правой"), 4)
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
	if not game.rod_mode or not game.riding: return
	if game.state in ["casting", "waiting", "bite", "reeling"]:
		game._end_attempt("Удочка выпущена, рыба сорвалась.")
	game.rod_mode = false
	game.rod_dropped = true
	place_on_boat(true)
	game.oar_auto_grab = [false, false]
	reset()
	game._show_message("Удочка на борту. Поднесите любую руку и нажмите L3/R3.", 5)

func update(delta: float):
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
	if not game.rod_mode or not game.riding or game.book_open or game.map_open:
		reset()
		return
	var active_controller := rod_controller()
	if not active_controller.get_is_active():
		reset()
		return
	var hand: Vector3 = game.xr_origin.to_local(active_controller.global_position)
	_update_motion(hand, delta)

func _update_motion(hand: Vector3, delta: float, simulated_trigger: float = -1.0):
	var hand_velocity := Vector3.ZERO
	var had_hand := have_hand
	if had_hand and delta > 0.0 and delta < 0.1:
		hand_velocity = (hand - previous_hand) / delta
	previous_hand = hand
	have_hand = true
	var tip: Vector3 = game.xr_origin.to_local(game.rod_tip.global_position)
	var v := Vector3.ZERO
	if had_hand and delta > 0 and delta < 0.1:
		v = game.xr_origin.global_basis * (tip - previous_tip) / delta
	previous_tip = tip
	swing_age += delta
	if game.state == "idle":
		swing = v.limit_length(12)
		swing_age = 0.0
	elif game.state == "casting" and game.vr_ballistic_cast and game.vr_trigger_pressed and game.cast_elapsed < 0.20:
		if v.length() > 1.2 and v.length() > swing.length():
			swing = v
			game.vr_cast_velocity = (v * 1.8).limit_length(15)
	elif game.state == "reeling":
		# The hook position is the neutral centre of the water target. This lets
		# the player guide the fish by moving the rod hand in both directions.
		var hand_delta: Vector3 = game.xr_origin.to_global(hand) - aim_hand_origin
		game.aim_destination = Vector2(
			clampf(hand_delta.dot(game.fishing_right) * 4.0, -game.FISHING_RANGE, game.FISHING_RANGE),
			clampf(hand_delta.dot(game.fishing_forward) * 4.0, -game.FISHING_RANGE, game.FISHING_RANGE))
		if not game.vr_simulator and game.vr_reel_grip: _update_reel(delta)

func try_cast_with_motion(world_hand_velocity: Vector3, trigger: float) -> bool:
	if game.state != "idle" or not game.rod_mode or trigger < game.VR_TRIGGER_PRESS: return false
	if world_hand_velocity.length() < 1.2 or world_hand_velocity.y < 0.25: return false
	var flat := world_hand_velocity.slide(Vector3.UP)
	if flat.length() < 0.5: return false
	return launch(world_hand_velocity)

func hanging_float() -> void:
	var tip: Vector3 = game.rod_tip.global_position
	if not game.bobber.visible:
		game.bobber.global_position = tip + Vector3.DOWN * 0.32
		game.bobber.visible = true
		game._set_line_visible(true)
	var offset: Vector3 = game.bobber.global_position - tip
	offset = offset.lerp(Vector3.DOWN * 0.32, 0.18)
	game.bobber.global_position = tip + offset.limit_length(0.32)

func launch(velocity: Vector3) -> bool:
	if not game.rod_mode or game.state != "idle" or not game.riding: return false
	hanging_float()
	var start: Vector3 = game.bobber.global_position
	locked_length = -1
	game.vr_cast_velocity = (velocity * 1.8).limit_length(15) if velocity.length() > 1.2 else Vector3.ZERO
	game.vr_ballistic_cast = true
	game.vr_trigger_pressed = true
	game._fishing_action()
	if game.state != "casting":
		game.vr_ballistic_cast = false
		return false
	game.bobber.global_position = start
	game.cast_start = start
	return true

func constrain_line() -> void:
	if locked_length < 0: return
	var offset: Vector3 = game.bobber.global_position - game.rod_tip.global_position
	if offset.length() <= locked_length: return
	var axis := offset.normalized()
	game.bobber.global_position = game.rod_tip.global_position + axis * locked_length
	game.vr_cast_velocity -= axis * maxf(0, game.vr_cast_velocity.dot(axis))

func begin_reel(index: int) -> bool:
	if game.state != "bite" or not game.rod_mode or index == game.vr_rod_hand: return false
	var controller: XRController3D = game.left_controller if index == 0 else game.right_controller
	if not game.vr_simulator and DisplayServer.get_name() != "headless" and controller.global_position.distance_to(game.reel_crank.global_position) > game.tuning.reel_radius:
		return false
	game.vr_reel_grip = true
	game._fishing_action()
	aim_hand_origin = rod_controller().global_position
	reel_tracking = false
	return true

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
