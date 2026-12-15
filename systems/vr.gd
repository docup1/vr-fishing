extends RefCounted

var game
var recall_held := false
var sides := [0, 1]
var nearby := [-1, -1]
var rowing := preload("res://systems/rowing.gd").new()
var free_velocity := [0.0, 0.0]

# Keep the blade normal horizontal throughout the sweep, independent of wrist roll.
func oar_frame(axis: Vector3) -> Quaternion:
	var y := axis.normalized()
	var x := y.cross(Vector3.UP).normalized()
	return Basis(x, y, x.cross(y)).get_rotation_quaternion()

func settle_oar(side: int, delta: float) -> void:
	var oar := oar_at(side)
	var tip := oar.get_node("BladeTip") as Node3D
	var depth: float = game._water_height(tip.global_position.x, tip.global_position.z) - tip.global_position.y
	var angle := acos(clampf(oar.basis.y.y, -1.0, 1.0))
	var dt := minf(delta, 0.05)
	var wet := clampf(depth / 0.25, 0.0, 1.0)
	var torque := -5.0 * sin(angle) + 18.0 * maxf(depth, 0.0)
	free_velocity[side] = (free_velocity[side] + torque * dt) * exp(-(1.5 + wet * 5.0) * dt)
	var pitch := clampf(angle + free_velocity[side] * dt, 0.25, 1.95)
	var horizontal := oar.basis.y.slide(Vector3.UP).normalized()
	if horizontal.length_squared() > 0.5:
		oar.quaternion = oar_frame(horizontal * sin(pitch) + Vector3.UP * cos(pitch))


func oar_at(side: int) -> Node3D:
	return game.boat_hull.get_node("RightOar" if side == 0 else "LeftOar")

func nearest_handle(index: int, point: Vector3) -> int:
	var best := -1
	var distance: float = game.tuning.grab_radius
	for side in range(2):
		if game.vr_holding_oar[1-index] and sides[1-index] == side: continue
		var grip := oar_at(side).get_node("GripPoint") as Node3D
		var d := point.distance_to(grip.global_position)
		if d <= distance:
			best = side
			distance = d
	return best


func _init(owner):
	game = owner

func _init_vr() -> void:
	# Headless tests and servers do not have an XR display.
	if DisplayServer.get_name() == "headless":
		return
	var interface = XRServer.find_interface("OpenXR")
	if interface and (interface.is_initialized() or interface.initialize()):
		game.vr_active = true
		game.get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.physics_ticks_per_second = 90
		print("OpenXR подключён: VR-режим включён.")
	else:
		print("OpenXR недоступен. Запуск в обычном режиме; проверьте подключение шлема и OpenXR runtime.")

func _make_controller(tracker_path: String) -> XRController3D:
	var controller = XRController3D.new()
	controller.tracker = tracker_path
	controller.pose = "grip"
	game.xr_origin.add_child(controller)
	var handle = MeshInstance3D.new()
	var mesh = CapsuleMesh.new()
	mesh.radius = 0.035
	mesh.height = 0.18
	handle.mesh = mesh
	controller.add_child(handle)
	handle.visible = false
	var hand_side = "left" if tracker_path == "left_hand" else "right"
	# These glove scenes are rigged for the controller grip and animate fingers
	# from the separate trigger and squeeze axes.
	var hand = (load("res://addons/godot-xr-tools/hands/scenes/lowpoly/%s_tac_glove_low.tscn" % hand_side) as PackedScene).instantiate() as Node3D
	controller.add_child(hand)
	game.hand_visuals.append(hand)
	if tracker_path == "left_hand":
		var watch = game._world_system._mesh_from_asset("res://GLB/Models/watch.glb")
		watch.name = "WristWatch"
		watch.position = game.world_definition.model_alignment.watch_position
		watch.rotation_degrees = game.world_definition.model_alignment.watch_rotation_degrees
		var skeleton := hand.find_child("Skeleton3D", true, false) as Skeleton3D
		var wrist := BoneAttachment3D.new()
		skeleton.add_child(wrist)
		wrist.bone_name = "Wrist_L"
		wrist.add_child(watch)
		game.watch_label = Label3D.new()
		game.watch_label.position = game.world_definition.model_alignment.watch_label_position
		game.watch_label.rotation.x = -PI/2
		game.watch_label.outline_size = 3
		game.watch_label.font_size = 16
		game.watch_label.pixel_size = 0.0005
		game.watch_label.text = "08:00"
		watch.add_child(game.watch_label)
	var anchor = CharacterBody3D.new()
	anchor.name = "PhysicalHandAnchor"
	anchor.set_script(load("res://addons/vr_physics_adapter/hand_anchor.gd"))
	anchor.controller = controller
	anchor.collision_layer = 0
	anchor.collision_mask = 1
	var collision = CollisionShape3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = 0.08
	collision.shape = sphere
	anchor.add_child(collision)
	game.add_child(anchor)
	anchor.global_position = controller.global_position
	game.vr_hand_anchors.append(anchor)
	return controller

func _on_vr_left_button(action: String) -> void:
	if game.sleep_open: return
	if game.book_open and action in ["ax_button", "by_button"]:
		game.book_page = maxi(0, game.book_page + (-1 if action == "ax_button" else 1))
		return
	if action == "trigger_click" and game.riding and not game.box_open and not game._menu_system.root.visible and not game.tuning_open:
		_toggle_hand_interaction(0, action)
		return
	if action == "menu_button":
		if game.tuning_open: game._tuning_toggle()
		elif game._menu_system.root.visible:
			if game._menu_system.mode == "pause": game._menu_system.close()
		else: game._menu_system.open("pause")
		return
	if game.box_open:
		if action == "trigger_click" and game._interaction_ui.near_lid(0): game._toggle_catch_box()
		if action in ["ax_button", "by_button"]: game._interaction_ui.change_box_page(-1 if action == "ax_button" else 1)
		return
	if game._menu_system.root.visible:
		if action == "ax_button": game._menu_system.move_selection(1)
		if action == "by_button": game._menu_system.move_selection(-1)
		return
	if game.tuning_open:
		if action == "primary_click": game._next_tuning_profile()
		if action == "trigger_click":
			game.tuning = game.tuning_defaults.duplicate()
			game.tuning_geometry_pending = true
			game.tuning_feedback = "По умолчанию: применится после отпускания вёсел"
		if action == "ax_button": game.tuning_index = posmod(game.tuning_index + 1, game.tuning.size())
		if action == "by_button": game._save_tuning()
		game._update_tuning_panel()
		return
	if game.map_open and action == "ax_button":
		game.map_page = (game.map_page + 1) % (1 + ceili(float(game.map_hints.size()) / 2.0))
		return
	if action == "ax_button" and game.state == "dialogue":
		game._choose_dialogue(2)
	elif action == "ax_button" and game.state == "idle" and not game.book_open and not game.map_open:
		game._interact()
	elif action == "by_button" and game.state == "idle":
		game.map_open = not game.map_open
		if game.map_open:
			game.map_page = 0
			game._position_vr_ui()
		game.book_open = false

func _on_vr_right_button(action: String) -> void:
	if game.sleep_open:
		if action == "ax_button": game._sleep_confirm()
		if action == "by_button":
			game.sleep_open = false
			game._update_sleep_panel()
		return
	if game.box_open:
		if action == "trigger_click" and game._interaction_ui.near_lid(1): game._toggle_catch_box()
		return
	if game._menu_system.root.visible:
		if action == "ax_button": game._menu_system.select()
		if action == "by_button" and game._menu_system.mode == "pause": game._menu_system.close()
		return
	if game.tuning_open:
		if action == "ax_button": game._tuning_adjust(-1)
		if action == "by_button": game._tuning_adjust(1)
		if action == "primary_click": game._tuning_system.export_profile()
		if action == "trigger_click": game._tuning_system.import_profile()
		return
	if action == "trigger_click" and game.riding:
		_toggle_hand_interaction(1, action)
		return
	if action == "ax_button":
		if game.state == "dialogue":
			game._choose_fish(true)
		elif game.state == "idle":
			game.book_open = not game.book_open
			if game.book_open: game._position_vr_ui()
			game.map_open = false
	elif action == "by_button" and game.state == "dialogue":
		game._choose_fish(false)


func _update_vr_input(delta: float) -> void:
	if game.vr_simulator:
		_update_sim_gamepad(delta)
		_update_simulated_hands(delta)
	_update_vr_rowing(delta)
	var bail := game.rod.get_node("Bail") as Node3D
	var opened: bool = game.vr_trigger_pressed or game.vr_ballistic_cast
	bail.rotation.x = move_toward(bail.rotation.x, -PI/2 if opened else 0.0, delta * 16.0)
	if game.vr_simulator:
		if game.rod_mode:
			var rod_controller: XRController3D = game._vr_fishing_system.rod_controller()
			var reel_controller: XRController3D = game._vr_fishing_system.reel_controller()
			game.vr_reel_active = false
			game.vr_reel_rate = 0.0
			var rod_trigger := Input.is_key_pressed(KEY_SPACE)
			if game.sim_joy_id >= 0:
				rod_trigger = rod_trigger or Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_TRIGGER_LEFT if game.vr_rod_hand == 0 else JOY_AXIS_TRIGGER_RIGHT) > game.VR_TRIGGER_PRESS
			game._vr_fishing_system._update_motion(game.xr_origin.to_local(rod_controller.global_position), delta)
			if game.state == "reeling" and game.vr_reel_grip:
				game._vr_fishing_system._update_reel_position(game.rod.to_local(reel_controller.global_position), delta)
			_update_vr_trigger(float(rod_trigger))
	else:
		_update_watch_input()
		game._vr_fishing_system.update(delta)
		var rod_controller: XRController3D = game._vr_fishing_system.rod_controller()
		if game.rod_mode and rod_controller.get_is_active():
			_update_vr_trigger(rod_controller.get_float("grip"))
	if game.state == "reeling" and (not game.vr_reel_grip or (not game.vr_simulator and not game._vr_fishing_system.reel_controller().get_is_active())):
		game._end_attempt("Катушка отпущена. Рыба сорвалась.")
	if not game.riding and game.state != "reeling" and not game.vr_simulator:
		_turn_vr(game.right_controller.get_vector2("primary").x, delta)

func _update_watch_input() -> void:
	if not game.right_controller.get_is_active():
		game.watch_trigger_pressed = false
		return
	var trigger = game.right_controller.get_float("trigger")
	if game.watch_trigger_pressed:
		if trigger <= game.VR_TRIGGER_RELEASE: game.watch_trigger_pressed = false
		return
	if trigger < game.VR_TRIGGER_PRESS: return
	game.watch_trigger_pressed = true
	if game.riding or game.state != "idle" or game.book_open or game.map_open: return
	if not is_instance_valid(game.watch_label): return
	if game.right_controller.global_position.distance_to(game.watch_label.global_position) > 0.18: return
	if game.player.position.distance_to(game.world_definition.bed_position) >= 2.5:
		game._show_message("Будильник можно установить рядом с кроватью.", 4)
		return
	game._show_sleep()

func _update_vr_trigger(value: float) -> void:
	# Squeeze (middle finger) controls the bail. Index trigger handles objects.
	if not game.rod_mode or not game.riding or game.book_open or game.map_open or game.box_open or game._menu_system.root.visible:
		game.vr_trigger_pressed = false
		return
	if recall_held:
		recall_held = value > game.VR_TRIGGER_RELEASE
		return
	if game.vr_trigger_pressed:
		if value > game.VR_TRIGGER_RELEASE: return
		game.vr_trigger_pressed = false
		if game.state == "idle":
			var velocity: Vector3 = game._vr_fishing_system.swing
			if velocity.length() >= 0.35:
				game._vr_fishing_system.launch(velocity)
			else:
				game._show_message("Отпусти скобу во время взмаха", 2)
	elif value >= game.VR_TRIGGER_PRESS:
		if game.state == "idle":
			game.vr_trigger_pressed = true
			game._vr_fishing_system.swing = Vector3.ZERO
			hand_haptic(game.vr_rod_hand, 0.18, 0.035)
		elif game.state in ["casting", "waiting"]:
			recall_held = true
			game._end_attempt("Леска смотана. Удочка осталась в руке.")

func _toggle_hand_interaction(index: int, action: String) -> void:
	if not game.riding or game.book_open or game.map_open: return
	if action == "trigger_click" and game._interaction_ui.near_lid(index):
		game._toggle_catch_box()
		return
	if game.rod_mode:
		if action == "trigger_click" and game.state == "bite" and index != game.vr_rod_hand:
			game._vr_fishing_system.begin_reel(index)
		elif action == "trigger_click" and index == game.vr_rod_hand and game.state != "dialogue":
			if game.state != "idle": game._end_attempt("")
			game._vr_fishing_system.toggle_rod(index)
		return
	if game.state != "idle": return
	if action != "trigger_click": return
	if game.vr_holding_oar[index]:
		game.vr_holding_oar[index] = false
		game.vr_row_tracking[index] = false
		game._vr_fishing_system.release_hand_visual(index)
		return
	var controller: XRController3D = game.left_controller if index == 0 else game.right_controller
	var side := nearest_handle(index, controller.global_position)
	if side < 0:
		if game._vr_fishing_system.can_pick_up(index, 0.25): game._vr_fishing_system.pick_up(index)
		return
	var grip := oar_at(side).get_node("GripPoint") as Marker3D
	sides[index] = side
	sides[1-index] = 1-side
	game.vr_holding_oar[index] = true
	game._vr_fishing_system.attach_hand_visual(index, grip)
	hand_haptic(index, 0.35, 0.07)

func _row_hand_strength(index: int, local_position: Vector3, gripping: bool, delta: float) -> float:
	if not gripping:
		game.vr_row_tracking[index] = false
		return 0.0
	if not game.vr_row_tracking[index] or delta <= 0.0 or delta > 0.1:
		game.vr_row_previous[index] = local_position
		game.vr_row_tracking[index] = true
		return 0.0
	var displacement: Vector3 = local_position - game.vr_row_previous[index]
	game.vr_row_previous[index] = local_position
	# Compare tracked hand movement in the play space, excluding boat motion.
	var hand_velocity = game.xr_origin.global_basis * displacement / delta
	var forward = game.boat_hull.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	return clampf(-hand_velocity.dot(forward) / 1.2, -1.0, 1.0) * game.tuning.stroke_direction

func _update_vr_rowing(delta: float) -> void:
	var can_row = game.riding and game.state == "idle" and not game.rod_mode and not game.book_open and not game.map_open
	var controllers = [game.left_controller, game.right_controller]
	for side in range(2):
		oar_at(side).get_node("GripPoint/Highlight").visible = false
		if game.vr_holding_oar[sides.find(side)]:
			free_velocity[side] = 0.0
		elif game.riding and not game.tuning_open:
			settle_oar(side, delta)
	game.vr_row_strength = 0.0
	for index in range(2):
		var controller: XRController3D = controllers[index]
		game.vr_oar_tracked[index] = game.vr_simulator or controller.get_is_active()
		if not game.vr_oar_tracked[index]:
			if game.vr_holding_oar[index]: game._vr_fishing_system.release_hand_visual(index)
			game.vr_oar_depth[index] = 0.0
			game.vr_row_tracking[index] = false
			game.vr_holding_oar[index] = false
			game.vr_oar_force[index] = 0.0
			game.vr_oar_filtered[index] = 0.0
			game.hand_visuals[index].visible = false
			game.oar_water_fx[sides[index]].visible = false
			continue
		game.hand_visuals[index].visible = true
		game.vr_haptic_cooldown[index] = maxf(0.0, game.vr_haptic_cooldown[index] - delta)
		var pressed: bool = game.vr_holding_oar[index]
		var hand_position: Vector3 = controller.global_position
		var candidate := nearest_handle(index, hand_position) if can_row and not pressed else -1
		if candidate >= 0:
			oar_at(candidate).get_node("GripPoint/Highlight").visible = true
			if nearby[index] != candidate: hand_haptic(index, 0.17, 0.04)
		nearby[index] = candidate
		var was_gripping: bool = game.vr_holding_oar[index]
		var sampled: bool = game.vr_row_tracking[index]
		var gripping = _update_oar_grab(index, hand_position, pressed, can_row)
		if gripping and not was_gripping:
			hand_haptic(index, 0.35, 0.07)
		elif was_gripping and not gripping:
			game._vr_fishing_system.release_hand_visual(index)
		var local_hand = game.xr_origin.to_local(hand_position)
		var hand_force = _row_hand_strength(index, local_hand, gripping, delta)
		var oar = oar_at(sides[index])
		var blade = (oar.get_node("BladeTip") as Marker3D).global_position
		var depth = game._water_height(blade.x, blade.z) - blade.y
		game.vr_oar_depth[index] = depth
		var submerged = depth > 0.0
		var target_force: float = rowing.sample(game, oar, sides[index], hand_force, depth, gripping, sampled, delta)
		if not gripping or not submerged:
			game.vr_oar_filtered[index] = 0.0
		else:
			game.vr_oar_filtered[index] = lerpf(game.vr_oar_filtered[index], target_force, 1.0 - exp(-12.0 * delta))
		game.vr_oar_force[index] = game.vr_oar_filtered[index] + rowing.braking(game, sides[index])
		if gripping and absf(game.vr_oar_force[index]) > 0.15 and game.vr_haptic_cooldown[index] <= 0.0:
			hand_haptic(index, 0.1 + absf(game.vr_oar_force[index]) * 0.22, 0.08)
			game.vr_haptic_cooldown[index] = 0.12
		var fx = game.oar_water_fx[sides[index]]
		# Show a waterline ring even when the oar is still or not held.
		fx.visible = submerged
		fx.global_position = Vector3(blade.x, game._water_height(blade.x, blade.z) + 0.04, blade.z)
		fx.scale = Vector3.ONE * (0.9 + absf(hand_force) * 0.45)
		game.vr_row_strength += game.vr_oar_force[index] * 0.6
	game.vr_row_strength = clampf(game.vr_row_strength, 0.0, 1.0)
	game.rod.visible = true

func haptic_strength(intensity: float) -> float:
	return clampf(intensity * game.tuning.haptics * game.user_haptic_scale * XRToolsUserSettings.haptics_scale, 0.0, 1.0)

func hand_haptic(index: int, intensity: float, duration: float) -> void:
	var strength = haptic_strength(intensity)
	if strength <= 0.0: return
	if game.vr_simulator:
		if game.sim_joy_id >= 0:
			Input.start_joy_vibration(game.sim_joy_id, strength if index == 0 else 0.0, strength if index == 1 else 0.0, duration)
	elif XRServer.primary_interface:
		var controller = game.left_controller if index == 0 else game.right_controller
		XRServer.primary_interface.trigger_haptic_pulse("haptic", controller.tracker, 0.0, strength, duration, 0.0)

func _oar_water_force(hand_force: float, depth: float, gripping: bool) -> float:
	return hand_force * clampf(depth / game.tuning.water_depth, 0.0, 1.0) if gripping and depth > 0.0 else 0.0

func _update_oar_grab(index: int, hand_position: Vector3, pressed: bool, can_row: bool) -> bool:
	# The boat's +Z bow faces the player, so its model sides are reversed in view.
	var oar = oar_at(sides[index])
	var grip_point = oar.get_node("GripPoint") as Marker3D
	if not can_row or not pressed:
		game.vr_holding_oar[index] = false
	elif not game.vr_holding_oar[index]:
		if hand_position.distance_to(grip_point.global_position) <= game.tuning.grab_radius:
			game.vr_holding_oar[index] = true
	if game.vr_holding_oar[index]:
		# One fixed oarlock is a two-axis joint. The shaft may pitch and sweep,
		# but its handle cannot flip through the hull or rise above the seated head.
		var direction: Vector3 = game.boat_hull.global_basis.inverse() * (hand_position - oar.global_position)
		if direction.length_squared() > 0.01:
			var inward := 1.0 if oar.name == "LeftOar" else -1.0
			direction.x = inward * clampf(direction.x * inward, 0.20, 1.0)
			direction.y = clampf(direction.y, -0.50, 0.40)
			direction.z = clampf(direction.z, -0.55, 0.55)
			var before := oar_frame(oar.basis.y)
			var goal := oar_frame(direction)
			var steps := clampi(ceili(before.angle_to(goal) / 0.08), 1, 32)
			for i in steps:
				var previous: Quaternion = oar.quaternion
				oar.quaternion = oar_frame(before.slerp(goal, float(i + 1) / steps) * Vector3.UP)
				if shaft_blocked(oar):
					oar.quaternion = previous
					break
	return game.vr_holding_oar[index]

func _update_sim_gamepad(delta: float) -> void:
	var devices = Input.get_connected_joypads()
	if devices.is_empty():
		game.sim_joy_id = -1
		return
	if not devices.has(game.sim_joy_id):
		game.sim_joy_id = devices[0]
		if Input.has_joy_motion_sensors(game.sim_joy_id):
			Input.set_joy_motion_sensors_enabled(game.sim_joy_id, true)
	if Input.has_joy_motion_sensors(game.sim_joy_id):
		var gyro = Input.get_joy_gyroscope(game.sim_joy_id)
		if absf(gyro.y) > 0.025:
			_turn_vr(-signf(gyro.y), minf(absf(gyro.y) * delta / game.VR_TURN_SPEED, 0.05))
		if absf(gyro.x) > 0.025:
			game.camera.rotation.x = clampf(game.camera.rotation.x + gyro.x * delta, -1.25, 1.1)

func _update_simulated_hands(delta: float) -> void:
	var controllers = [game.left_controller, game.right_controller]
	# The reel hand depends on the rod hand's current transform.
	var indices = ([0, 1] if game.vr_rod_hand == 0 else [1, 0]) if game.rod_mode else [0, 1]
	for index in indices:
		var controller: XRController3D = controllers[index]
		var oar = oar_at(sides[index])
		var handle = oar.get_node("GripPoint") as Node3D
		if game.riding and game.rod_mode:
			var horizontal := 0.0
			var vertical := 0.0
			if game.sim_joy_id >= 0:
				horizontal = Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_LEFT_X if index == 0 else JOY_AXIS_RIGHT_X)
				vertical = -Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_LEFT_Y if index == 0 else JOY_AXIS_RIGHT_Y)
			var reel_index = 1 - game.vr_rod_hand
			if game.state == "bite" and index == reel_index:
				controller.global_position = game.reel_crank.get_node("Handle").global_position
				continue
			if game.state == "reeling" and index == reel_index:
				# The simulated stick moves this hand around the reel in its local plane.
				horizontal += float(Input.is_key_pressed(KEY_L)) - float(Input.is_key_pressed(KEY_J))
				vertical += float(Input.is_key_pressed(KEY_I)) - float(Input.is_key_pressed(KEY_K))
				var axis = Vector2(horizontal, vertical).limit_length(1.0)
				controller.global_position = game.rod.to_global(game.reel_crank.position + Vector3(0, axis.y * 0.1, axis.x * 0.1))
				continue
			if index == 0:
				horizontal += float(Input.is_key_pressed(KEY_L)) - float(Input.is_key_pressed(KEY_J))
				vertical += float(Input.is_key_pressed(KEY_I)) - float(Input.is_key_pressed(KEY_K))
			else:
				horizontal += float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
				vertical += float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN))
			if absf(horizontal) > 0.15: game.sim_hand_offsets[index].x = clampf(game.sim_hand_offsets[index].x + horizontal * delta * 2.0, -0.5, 0.5)
			var rod_index = game.vr_rod_hand
			if index == rod_index and game.state == "idle":
				if absf(vertical) > 0.15:
					game.sim_hand_offsets[index].z = clampf(game.sim_hand_offsets[index].z - vertical * delta * 2.0, -0.5, 0.5)
					game.sim_hand_offsets[index].y = clampf(game.sim_hand_offsets[index].y + vertical * delta * 0.7, -0.35, 0.35)
			elif absf(vertical) > 0.15:
				game.sim_hand_offsets[index].y = clampf(game.sim_hand_offsets[index].y + vertical * delta * 2.0, -0.5, 0.5)
			var hand_base = Vector3(-0.3 if index == 0 else 0.3, -0.35, -0.55)
			controller.global_position = game.camera.to_global(hand_base + game.sim_hand_offsets[index])
			continue
		if game.riding:
			var holding: bool = game.vr_holding_oar[index]
			if not holding and Input.is_key_pressed(KEY_C):
				controller.global_position = game.box_lid.to_global(Vector3(0,0.1,0.16))
				continue
			if not holding and Input.is_key_pressed(KEY_R):
				controller.global_position = game.rod.global_position
				continue
			if not holding:
				if game.sim_hand_grabbed[index]:
					game.sim_hand_offsets[index] = Vector3.ZERO
				game.sim_hand_grabbed[index] = false
				if game.sim_joy_id >= 0:
					var free_x = Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_LEFT_X if index == 0 else JOY_AXIS_RIGHT_X)
					var free_y = Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_LEFT_Y if index == 0 else JOY_AXIS_RIGHT_Y)
					if absf(free_x) > 0.15: game.sim_hand_offsets[index].x = clampf(game.sim_hand_offsets[index].x + free_x * delta, -0.4, 0.4)
					if absf(free_y) > 0.15: game.sim_hand_offsets[index].z = clampf(game.sim_hand_offsets[index].z + free_y * delta, -0.45, 0.45)
				controller.global_position = handle.global_position + game.boat_hull.global_basis.x * game.sim_hand_offsets[index].x - game.boat_hull.global_basis.z * game.sim_hand_offsets[index].z
			else:
				if not game.sim_hand_grabbed[index]:
					game.sim_hand_base[index] = controller.position
					game.sim_hand_offsets[index] = Vector3.ZERO
					game.sim_hand_grabbed[index] = true
				var back = Input.is_key_pressed(KEY_K if index == 0 else KEY_DOWN)
				var forward = Input.is_key_pressed(KEY_I if index == 0 else KEY_UP)
				var movement = float(back) - float(forward)
				var sideways = 0.0
				if game.sim_joy_id >= 0:
					var axis_x = JOY_AXIS_LEFT_X if index == 0 else JOY_AXIS_RIGHT_X
					var axis_y = JOY_AXIS_LEFT_Y if index == 0 else JOY_AXIS_RIGHT_Y
					var stick_x = Input.get_joy_axis(game.sim_joy_id, axis_x)
					var stick_y = Input.get_joy_axis(game.sim_joy_id, axis_y)
					if absf(stick_x) > 0.15: sideways = stick_x
					if absf(stick_y) > 0.15: movement += stick_y
				game.sim_hand_offsets[index].x = clampf(game.sim_hand_offsets[index].x + sideways * delta, -0.4, 0.4)
				game.sim_hand_offsets[index].z = clampf(game.sim_hand_offsets[index].z + movement * delta * 1.5, -0.45, 0.45)
				controller.position = game.sim_hand_base[index] + (game.xr_origin.global_basis.inverse() * (-game.boat_hull.global_basis.z * game.sim_hand_offsets[index].z + game.boat_hull.global_basis.x * game.sim_hand_offsets[index].x))
		else:
			if game.sim_joy_id >= 0:
				var free_x = Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_LEFT_X if index == 0 else JOY_AXIS_RIGHT_X)
				var free_y = Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_LEFT_Y if index == 0 else JOY_AXIS_RIGHT_Y)
				if absf(free_x) > 0.15: game.sim_hand_offsets[index].x = clampf(game.sim_hand_offsets[index].x + free_x * delta, -0.4, 0.4)
				if absf(free_y) > 0.15: game.sim_hand_offsets[index].z = clampf(game.sim_hand_offsets[index].z + free_y * delta, -0.45, 0.45)
			controller.position = game.camera.position + Vector3(-0.3 if index == 0 else 0.3, -0.4, -0.4) + game.sim_hand_offsets[index]

func _turn_vr(axis: float, delta: float) -> void:
	const DEADZONE = 0.2
	if absf(axis) <= DEADZONE:
		return
	var strength = (minf(absf(axis), 1.0) - DEADZONE) / (1.0 - DEADZONE)
	# Rotate the rig around the tracked head without shifting it relative to the boat.
	var head_position = game.camera.global_position
	game.xr_origin.rotate_y(-signf(axis) * strength * game.VR_TURN_SPEED * delta)
	var head_delta = head_position - game.camera.global_position
	game.xr_origin.global_position += Vector3(head_delta.x, 0, head_delta.z)

func _movement_input() -> Vector2:
	if game.vr_simulator:
		var keyboard = Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		if game.sim_joy_id >= 0:
			keyboard += Vector2(float(Input.is_joy_button_pressed(game.sim_joy_id, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(game.sim_joy_id, JOY_BUTTON_DPAD_LEFT)), float(Input.is_joy_button_pressed(game.sim_joy_id, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(game.sim_joy_id, JOY_BUTTON_DPAD_UP)))
		return keyboard.limit_length(1.0)
	if game.vr_active:
		var stick = game.left_controller.get_vector2("primary")
		if stick.length() < 0.2:
			return Vector2.ZERO
		return Vector2(stick.x, -stick.y)
	return Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))

func _movement_direction(v: Vector2) -> Vector3:
	if not game.vr_active:
		return game.player.global_basis * Vector3(v.x, 0, v.y)
	var forward = -game.camera.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	var right = Vector3(-forward.z, 0, forward.x)
	return right * v.x - forward * v.y

func _unhandled_input(event: InputEvent) -> void:
	if game.vr_simulator:
		if event is InputEventJoypadButton:
			if not event.pressed:
				if event.button_index == JOY_BUTTON_LEFT_STICK: game._on_vr_hand_released("primary_click", 0)
				if event.button_index == JOY_BUTTON_RIGHT_STICK: game._on_vr_hand_released("primary_click", 1)
				return
			match event.button_index:
				JOY_BUTTON_A: _on_vr_right_button("ax_button")
				JOY_BUTTON_Y: _on_vr_left_button("by_button")
				JOY_BUTTON_X: _on_vr_left_button("ax_button")
				JOY_BUTTON_B: _on_vr_right_button("by_button")
				JOY_BUTTON_LEFT_STICK: _on_vr_left_button("primary_click")
				JOY_BUTTON_RIGHT_STICK: _on_vr_right_button("primary_click")
		elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_turn_vr(signf(event.relative.x), absf(event.relative.x) * 0.001)
			game.camera.rotation.x = clampf(game.camera.rotation.x - event.relative.y * 0.0025, -1.25, 1.1)
		elif event is InputEventKey and not event.echo:
			match event.keycode:
				KEY_Q:
					if event.pressed: _on_vr_left_button("primary_click")
					else: game._on_vr_hand_released("primary_click", 0)
				KEY_E:
					if event.pressed: _on_vr_right_button("primary_click")
					else: game._on_vr_hand_released("primary_click", 1)
				KEY_X:
					if event.pressed: _on_vr_left_button("ax_button")
				KEY_Y:
					if event.pressed: _on_vr_left_button("by_button")
				KEY_1:
					if event.pressed: _on_vr_right_button("ax_button")
				KEY_2:
					if event.pressed: _on_vr_right_button("by_button")
				KEY_5:
					if event.pressed: _on_vr_left_button("trigger_click")
					else: game._on_vr_hand_released("trigger_click", 0)
				KEY_6:
					if event.pressed: _on_vr_right_button("trigger_click")
					else: game._on_vr_hand_released("trigger_click", 1)
				KEY_3:
					if event.pressed: _on_vr_left_button("primary_click")
					else: game._on_vr_hand_released("primary_click", 0)
				KEY_4:
					if event.pressed: _on_vr_right_button("primary_click")
					else: game._on_vr_hand_released("primary_click", 1)
				KEY_ESCAPE:
					if event.pressed: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		return
	if game.vr_active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion = event as InputEventMouseMotion
		if game.state == "reeling":
			game.aim_destination.x = clampf(game.aim_destination.x + motion.relative.x * 0.008, -game.FISHING_RANGE, game.FISHING_RANGE)
			game.aim_destination.y = clampf(game.aim_destination.y - motion.relative.y * 0.008, -game.FISHING_RANGE, game.FISHING_RANGE)
		else:
			game.player.rotate_y(-motion.relative.x * 0.0025)
			if game.rokid_mode and is_instance_valid(game._rokid_system):
				game._rokid_system.add_mouse_pitch(-motion.relative.y * 0.0025)
			else:
				game.camera.rotation.x = clampf(game.camera.rotation.x - motion.relative.y * 0.0025, -1.25, 1.1)
	if event is InputEventKey and event.pressed and not event.echo:
		var key = (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		elif key in [KEY_LEFT, KEY_RIGHT] and game.map_open:
			game.map_page = posmod(game.map_page + (-1 if key == KEY_LEFT else 1), 1 + ceili(float(game.map_hints.size()) / 2.0))
		elif key in [KEY_LEFT, KEY_RIGHT] and game.book_open:
			game.book_page = maxi(0, game.book_page + (-1 if key == KEY_LEFT else 1))
		elif key == KEY_TAB and game.state == "idle":
			game.book_open = not game.book_open
			if game.book_open: game.book_page = 0
			game.map_open = false
		elif key == KEY_M and game.state == "idle":
			game.map_open = not game.map_open
			if game.map_open: game.map_page = 0
			game.book_open = false
		elif key == KEY_E and game.state == "idle" and not game.book_open and not game.map_open:
			game._interact()
		elif key == KEY_F and not game.book_open and not game.map_open:
			game._fishing_action()
		elif key == KEY_1 and game.state == "dialogue":
			game._choose_fish(true)
		elif key == KEY_2 and game.state == "dialogue":
			game._choose_fish(false)
		elif key == KEY_3 and game.state == "dialogue":
			game._choose_dialogue(2)

func shaft_blocked(oar: Node3D) -> bool:
	var tip := oar.get_node("BladeTip") as Node3D
	var ray := PhysicsRayQueryParameters3D.create(oar.global_position, tip.global_position, 1)
	ray.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	if not game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return true
	if game.world_definition.use_prototype_environment:
		for i in range(1, 9):
			var point := oar.global_position.lerp(tip.global_position, i / 8.0)
			if point.y > 0.30: continue
			for land in game.world_definition.walkable_areas:
				if land.has_point(Vector2(point.x,point.z)): return true
	return false
