extends RefCounted

var game
var previous_hand := Vector3.ZERO
var have_hand := false
var windup_ready := false
var windup_time := 0.0
var reel_previous_angle := 0.0
var reel_tracking := false
var reel_accumulated := 0.0

func _init(owner):
	game = owner

func reset():
	have_hand = false
	windup_ready = false
	windup_time = 0.0
	reel_tracking = false
	reel_accumulated = 0.0
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0

func toggle_rod():
	if not game.riding or game.state != "idle" or game.book_open or game.map_open: return
	game.rod_mode = not game.rod_mode
	game.oar_auto_grab = [not game.rod_mode, not game.rod_mode]
	game.oar_auto_engaged = [false, false]
	game.sim_hand_offsets = [Vector3.ZERO, Vector3.ZERO]
	game.vr_holding_oar = [false, false]
	game.vr_oar_force = [0.0, 0.0]
	game.vr_oar_filtered = [0.0, 0.0]
	game.vr_row_tracking = [false, false]
	game.rod.visible = game.rod_mode
	reset()
	game._show_message("Отведите удочку назад, затем сделайте взмах вперёд." if game.rod_mode else "Режим гребли. Возьмитесь за вёсла.", 4)

func update(delta: float):
	game.vr_reel_active = false
	game.vr_reel_rate = 0.0
	if not game.rod_mode or not game.riding or game.book_open or game.map_open:
		reset()
		return
	var rod_controller = game.left_controller if game.left_handed else game.right_controller
	if not rod_controller.get_is_active():
		reset()
		return
	var hand: Vector3 = game.xr_origin.to_local(rod_controller.global_position)
	_update_motion(hand, delta)

func _update_motion(hand: Vector3, delta: float):
	var hand_velocity := Vector3.ZERO
	if have_hand and delta > 0.0 and delta < 0.1:
		hand_velocity = (hand - previous_hand) / delta
	previous_hand = hand
	have_hand = true
	if game.state == "idle":
		var direction: Vector3 = game.xr_origin.global_basis * hand_velocity
		direction.y = 0.0
		var forward: Vector3 = -game.camera.global_basis.z
		forward.y = 0.0
		if forward.length_squared() < 0.01: forward = -game.xr_origin.global_basis.z
		forward = forward.normalized()
		var speed = direction.dot(forward)
		if windup_ready:
			windup_time -= delta
			if windup_time <= 0.0: windup_ready = false
		if speed < -game.tuning.cast_velocity * 0.4:
			windup_ready = true
			windup_time = 2.0
		elif windup_ready and speed > game.tuning.cast_velocity:
			game.cast_direction_override = direction.normalized()
			game.cast_distance_override = clampf(direction.length() * 2.0, 3.5, 9.0)
			game._fishing_action()
			game.cast_direction_override = Vector3.ZERO
			game.cast_distance_override = 0.0
			reset()
	elif game.state == "bite" and hand_velocity.y > game.tuning.hook_velocity:
		game._fishing_action()
		reset()
	elif game.state == "reeling":
		var rod_controller = game.left_controller if game.left_handed else game.right_controller
		var rod_axis: Vector3 = game.rod_tip.global_position - rod_controller.global_position
		var aim: Vector3 = rod_axis.normalized()
		game.aim_destination = Vector2(clampf(aim.dot(game.fishing_right) * 2.0, -game.FISHING_RANGE, game.FISHING_RANGE), clampf(aim.dot(game.fishing_forward) * 2.0, -game.FISHING_RANGE, game.FISHING_RANGE))
		if not game.vr_simulator: _update_reel(delta)

func _update_reel(delta: float):
	var reel_controller = game.right_controller if game.left_handed else game.left_controller
	if not reel_controller.get_is_active() or delta <= 0.0 or delta > 0.1:
		reel_tracking = false
		return
	if _apply_button_reel(reel_controller.get_float("trigger"), delta):
		reel_tracking = false
		return
	var hand: Vector3 = game.rod.to_local(reel_controller.global_position)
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
	if absf(offset.x) > 0.25 or radius < 0.035 or radius > game.tuning.reel_radius:
		reel_tracking = false
		return
	var angle := atan2(offset.y, offset.z)
	if reel_tracking:
		var rotation := angle_difference(reel_previous_angle, angle)
		# Limit angular speed to ignore tracking discontinuities.
		if rotation * game.tuning.reel_direction > 0.0 and absf(rotation) < 1.5 and absf(rotation) / delta > game.tuning.reel_speed:
			reel_accumulated += absf(rotation)
			game.vr_reel_active = true
			game.vr_reel_rate = clampf(absf(rotation) / (TAU * delta), 0.0, 2.0)
			game.reel_crank.rotate_object_local(Vector3.RIGHT, rotation)
			reel_accumulated = fmod(reel_accumulated, TAU)
	reel_previous_angle = angle
	reel_tracking = true
