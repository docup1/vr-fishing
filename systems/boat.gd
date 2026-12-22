extends RefCounted

const SEATED_EYE_OFFSET := 0.55


var game
var shade: MeshInstance3D
var shade_material: StandardMaterial3D
var head_probe: PhysicsShapeQueryParameters3D
var impact_delay := 0.0

func _init(owner):
	game = owner

func align_land_view() -> void:
	if not game.vr_active or game.riding: return
	var floor_offset := 0.20
	if game.world_definition.use_prototype_environment:
		var pos: Vector3 = game.player.position
		if absf(pos.x) <= 4.5 and pos.z >= 16.5 and pos.z <= 23.5:
			floor_offset = 0.30
		elif absf(pos.x) <= 1.5 and pos.z >= 4 and pos.z <= 14:
			floor_offset = 0.29
	# Keep the tracked rotation, compensating the seated headset translation.
	game.xr_origin.position = Vector3.UP * (floor_offset + 1.70) - game.xr_origin.basis * game.camera.position

func check_head(delta: float) -> void:
	if not game.vr_active: return
	if not shade:
		shade = MeshInstance3D.new()
		var plane := QuadMesh.new()
		plane.size = Vector2(1.5,1.5)
		shade.mesh = plane
		shade.position.z = -0.15
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade_material = StandardMaterial3D.new()
		shade_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shade_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade_material.no_depth_test = true
		shade_material.albedo_color = Color(0,0,0,0)
		shade_material.render_priority = 110
		shade.material_override = shade_material
		game.camera.add_child(shade)
		head_probe = PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.13
		head_probe.shape = sphere
		head_probe.collision_mask = 1
		head_probe.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	head_probe.transform = Transform3D(Basis.IDENTITY,game.camera.global_position)
	var inside: bool = not game.get_world_3d().direct_space_state.intersect_shape(head_probe,1).is_empty()
	var target := 0.65 if game._menu_system.root.visible else (1.0 if inside else 0.0)
	shade_material.albedo_color.a = move_toward(shade_material.albedo_color.a,target,delta*5)
	shade.visible = shade_material.albedo_color.a > 0.001

func _move_player(delta: float) -> void:
	var v = game._movement_input()
	if v.length() > 1: v = v.normalized()
	var direction = game._movement_direction(v)
	var speed = 5.0 if not game.vr_active and Input.is_key_pressed(KEY_SHIFT) else 3.0
	game.player_velocity = game.player_velocity.move_toward(direction * speed, 12.0 * delta)
	game.player.velocity = game.player_velocity
	var previous_position: Vector3 = game.player.position
	game.player.move_and_slide()
	if not game._shore_system.is_walkable(game.player.position):
		game.player.position = previous_position
		game.player.velocity = Vector3.ZERO
	elif game.world_definition.use_collision_landing:
		var ground = game._shore_system.ground_height(game.player.position)
		if ground != null:
			var target_height: float = ground - 0.20
			if absf(target_height - previous_position.y) > 0.35:
				game.player.position = previous_position
				game.player.velocity = Vector3.ZERO
			else:
				game.player.position.y = move_toward(game.player.position.y, target_height, delta * 1.2)
	game.player_velocity = game.player.velocity
	if not game.vr_active:
		var walking_bob = sin(game.water_time * 8.0) * 0.025 * clampf(game.player_velocity.length() / 3.0, 0.0, 1.0)
		game.camera.position.y = lerpf(game.camera.position.y, 1.65 + walking_bob, 1.0 - exp(-8.0 * delta))

func _move_boat(delta: float) -> void:
	if game.vr_active:
		var left: int = game._vr_system.sides.find(0)
		if not game.rod_mode and game.boat_velocity.length() > 0.02:
			var p: Vector3 = game.boat.position
			var dx: float = game._water_height(p.x-0.5,p.z) - game._water_height(p.x+0.5,p.z)
			var dz: float = game._water_height(p.x,p.z-0.5) - game._water_height(p.x,p.z+0.5)
			game.boat_velocity += Vector3(dx,0,dz) * delta
		_advance_rowing_boat(delta, game.vr_oar_force[left], game.vr_oar_force[1-left])
	else:
		_advance_boat(delta, game._movement_input())

func _advance_rowing_boat(delta: float, left_force: float, right_force: float) -> void:
	# Oars act independently in the horizontal plane; equal strokes propel
	# forward, while unequal strokes create yaw around the hull's centre.
	var left = clampf(left_force, -1.0, 1.0)
	var right = clampf(right_force, -1.0, 1.0)
	var forward = game.boat_hull.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	# Convert the tuned stroke into a force calibrated for the default 130 kg load.
	# Buoyancy is still approximated separately by sampled wave height.
	var mass_factor = 130.0 / (game.tuning.player_mass + game.tuning.boat_mass)
	game.boat_velocity += forward * ((left + right) * game.tuning.acceleration * mass_factor * delta)
	game.boat_velocity *= exp(-game.tuning.drag * delta)
	game.boat_velocity = game.boat_velocity.limit_length(game.tuning.max_speed)
	game.boat_yaw_velocity += (right - left) * game.tuning.turn * mass_factor * delta
	game.boat_yaw_velocity *= exp(-game.tuning.turn_drag * delta)
	var old_rotation: Vector3 = game.boat_hull.rotation
	game.boat_hull.rotation.y += game.boat_yaw_velocity * delta
	if _boat_blocked(Vector2(game.boat.position.x, game.boat.position.z)):
		game.boat_hull.rotation = old_rotation
		game.boat_yaw_velocity = 0.0
	_move_boat_position(delta)

func _advance_boat(delta: float, v: Vector2) -> void:
	if v.length() > 1: v = v.normalized()
	var direction = game._movement_direction(v)
	direction.y = 0.0
	# A boat carries momentum and eases to a stop after the player releases WASD.
	var acceleration = (4.0 if game.vr_active else 1.8) if v.length_squared() > 0.0 else (0.55 if game.vr_active else 1.0)
	game.boat_velocity = game.boat_velocity.move_toward(direction * (4.2 if game.vr_active else 3.0), acceleration * delta)
	_move_boat_position(delta)
	if game.boat_velocity.length_squared() > 0.04:
		var heading = atan2(game.boat_velocity.x, game.boat_velocity.z)
		game.boat_hull.rotation.y = lerp_angle(game.boat_hull.rotation.y, heading, 1.0 - exp(-2.0 * delta))

func _move_boat_position(delta: float) -> void:
	impact_delay = maxf(0, impact_delay - delta)
	var initial_speed: float = game.boat_velocity.length()
	var bounds: Rect2 = game.world_definition.water_bounds
	# Check the path in short steps so a delayed frame cannot move the boat
	# directly across a narrow dock while both endpoints are in open water.
	var distance = Vector2(game.boat_velocity.x, game.boat_velocity.z).length() * maxf(delta, 0.0)
	var steps = clampi(ceili(distance / 0.1), 1, 256)
	var step_time = maxf(delta, 0.0) / float(steps)
	for i in range(steps):
		var next_x = clampf(game.boat.position.x + game.boat_velocity.x * step_time, bounds.position.x, bounds.end.x)
		if _boat_blocked(Vector2(next_x, game.boat.position.z)):
			game.boat_velocity.x = 0.0
		else:
			game.boat.position.x = next_x
		var next_z = clampf(game.boat.position.z + game.boat_velocity.z * step_time, bounds.position.y, bounds.end.y)
		if _boat_blocked(Vector2(game.boat.position.x, next_z)):
			game.boat_velocity.z = 0.0
		else:
			game.boat.position.z = next_z
		if game.boat.position.x <= bounds.position.x or game.boat.position.x >= bounds.end.x: game.boat_velocity.x = 0.0
		if game.boat.position.z <= bounds.position.y or game.boat.position.z >= bounds.end.y: game.boat_velocity.z = 0.0
		if is_zero_approx(game.boat_velocity.x) and is_zero_approx(game.boat_velocity.z): break

	var loss: float = initial_speed - game.boat_velocity.length()
	if loss > 0.15 and impact_delay <= 0:
		impact_delay = 0.35
		var strength := clampf(loss / 3.0, 0.1, 1)
		game._audio_system.impact(strength)
		if game.vr_active:
			for hand in 2: game._vr_system.hand_haptic(hand, strength, 0.11)

func _boat_blocked(pos: Vector2) -> bool:
	if not game._shore_system.is_inside_water(pos): return true
	var yaw: float = game.boat_hull.global_rotation.y
	for x in [-0.73, 0.73]:
		for z in [-1.9, 0.0, 1.9]:
			var corner := pos + Vector2(x, z).rotated(-yaw)
			if not game._shore_system.is_inside_water(corner): return true
			if game.world_definition.use_prototype_environment:
				for land in game.world_definition.walkable_areas:
					if land.has_point(corner): return true
	if game.world_definition.use_collision_boat:
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.5, 0.55, 3.8)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis(Vector3.UP, game.boat_hull.global_rotation.y), Vector3(pos.x, game._water_height(pos.x, pos.y) + 0.23, pos.y))
		query.collision_mask = 1
		query.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
		if not game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(): return true
	for obstacle in game.world_definition.boat_obstacles:
		if obstacle.has_point(pos): return true
	return false

func _extra_draft() -> float:
	return clampf((game.tuning.player_mass + game.tuning.boat_mass - 130.0) / 2800.0, -0.08, 0.15)

func _seated_eye_height() -> float:
	var level: float = game.world_definition.water_origin.y + 0.1 - _extra_draft()
	return level + game.tuning.seat_height + SEATED_EYE_OFFSET + clampf((game.boat_hull.global_position.y - level) * 0.3, -0.035, 0.035)

func _update_boat_pose(delta: float) -> void:
	# Sample both ends and sides of the hull; the shader uses the same waves.
	var yaw_basis = Basis(Vector3.UP, game.boat_hull.rotation.y)
	var front = game.boat.position + yaw_basis * Vector3(0, 0, 1.5)
	var rear = game.boat.position + yaw_basis * Vector3(0, 0, -1.5)
	var right = game.boat.position + yaw_basis * Vector3(0.55, 0, 0)
	var left = game.boat.position + yaw_basis * Vector3(-0.55, 0, 0)
	var front_height = game._water_height(front.x, front.z)
	var rear_height = game._water_height(rear.x, rear.z)
	var right_height = game._water_height(right.x, right.z)
	var left_height = game._water_height(left.x, left.z)
	# Approximate extra draft from mass using a 2.8 m² waterplane and fresh water.
	# The default 130 kg load preserves the calibrated model waterline.
	var extra_draft = _extra_draft()
	var height = (front_height + rear_height + right_height + left_height) * 0.25 + 0.10 - extra_draft
	var smoothing = 1.0 - exp(-4.0 * delta)
	game.boat_hull.position.y = lerpf(game.boat_hull.position.y, height - game.boat.global_position.y, smoothing)
	game.boat_hull.rotation.x = lerp_angle(game.boat_hull.rotation.x, -atan2(front_height - rear_height, 3.0), smoothing)
	game.boat_hull.rotation.z = lerp_angle(game.boat_hull.rotation.z, atan2(right_height - left_height, 1.1), smoothing)
	var stroke_strength = clampf(game.boat_velocity.length() / 2.5, 0.0, 1.0)
	for oar_name in ["LeftOar", "RightOar"]:
		var oar = game.boat_hull.get_node(oar_name) as Node3D
		if not game.vr_active:
			if not oar.has_meta("rest_basis"): oar.set_meta("rest_basis",oar.basis)
			oar.basis = Basis(Vector3.UP,sin(game.water_time * 2.5) * 0.24 * stroke_strength) * oar.get_meta("rest_basis")
	game.boat_wake.visible = game.boat_velocity.length() > 0.25
	game.boat_wake.position = game.boat.position
	game.boat_wake.position.y = game._water_height(game.boat.position.x, game.boat.position.z) + 0.08
	game.boat_wake.scale = Vector3(1.0, 1.0, 1.0 + game.boat_velocity.length() * 0.3)
	if not game.riding:
		game.boat_blocker.rotation.y = game.boat_hull.rotation.y
		return
	if game.vr_active:
		var yaw_delta = angle_difference(game.vr_boat_last_yaw, game.boat_hull.rotation.y)
		game.player.rotate_y(yaw_delta)
		game.vr_boat_last_yaw = game.boat_hull.rotation.y
		var seat = game.boat.position + Basis(Vector3.UP, game.boat_hull.rotation.y) * game.boat_hull.get_node("Seat").position.slide(Vector3.UP)
		var tracked_head_offset = game.camera.global_position - game.player.global_position
		var lean: Vector3 = tracked_head_offset - game.player.global_basis * game.vr_boat_head_offset
		lean.y = 0.0
		lean = lean.limit_length(0.30)
		lean.y = clampf(tracked_head_offset.y - game.vr_boat_head_height, -0.18, 0.10)
		seat.y = _seated_eye_height()
		game.player.global_position = seat + lean - tracked_head_offset
	else:
		game.player.position = game.boat.position
		game.player.position.y += game.tuning.seat_height + game.boat_hull.position.y

func nearby_tent() -> Node3D:
	if game.riding: return null
	for tent in game.get_tree().get_nodes_in_group("sleep_tents"):
		if not game.is_ancestor_of(tent) or not tent.is_visible_in_tree(): continue
		var point: Vector3 = tent.to_local(game.player.global_position)
		if absf(point.y) < 1.5 and Vector2(point.x, point.z).length() <= 2.8:
			return tent
	return null

func nearby_action() -> String:
	if game.riding or game.state != "idle": return ""
	if Vector2(game.player.position.x - game.boat.position.x, game.player.position.z - game.boat.position.z).length() < 3.5 and game._shore_system.can_reach_boat(): return "Сесть в лодку"
	if game.player.position.distance_to(game.world_definition.book_position) < 2.5: return "Читать"
	if game.player.position.distance_to(game.world_definition.bed_position) < 2.5: return "Отдохнуть"
	if nearby_tent(): return "Спать в палатке"
	return ""

func _interact() -> void:
	if game.riding:
		if game.boat_velocity.length() > 0.6:
			game._show_message("Сначала останови лодку у берега.", 4)
			return
		if Vector2(game.boat.position.x - game.BOAT_MOORING.x, game.boat.position.z - game.BOAT_MOORING.z).length() < 2.2:
			if game.vr_active and game.rod_mode:
				game.rod_mode = false
				game._vr_fishing_system.place_on_boat(false)
				game._vr_fishing_system.reset()
			game.riding = false
			if game.vr_active: game._vr_fishing_system.release_oars()
			game.oar_auto_grab = [false, false]
			game.boat_blocker.collision_layer = 1
			game.boat_velocity = Vector3.ZERO
			game.player_velocity = Vector3.ZERO
			game.player.position = game.world_definition.home_exit_spawn
			if game.vr_active:
				align_land_view()
			for entry in game.pending_fish:
				game.stored_fish.append(entry)
				if entry.get("type", "") == "boss":
					game.caught_bosses[str(entry.get("zone_id", game._zone_id(int(entry.get("zone", 0)))))] = true
			game.caught_boss = game.caught_bosses.has(game._zone_id(0))
			game.boss_in_box = false
			var delivered = game.pending_fish.size()
			game.pending_fish.clear()
			game._refresh_collection()
			if game.story_flags.get("rescue_planned", false) and not game.story_flags.get("rescue_ready", false) and game._fishing_system._all_required_bosses_delivered():
				game.story_flags["rescue_ready"] = true
				game._show_message("Путь открыт! Ночью загораются сигнальные огни.", 8)
			else:
				game._show_message("Дома! Рыб в коллекции: %d. Привезено за выход: %d." % [game.stored_fish.size(), delivered], 7)
			game.caught_other = 0
			game._save_game()
		else:
			var landing = game._shore_system.landing_point()
			if landing == null:
				game._show_message("Остановись рядом с безопасным берегом.", 4)
				return
			if game.vr_active and game.rod_mode:
				game.rod_mode = false
				game._vr_fishing_system.place_on_boat(false)
				game._vr_fishing_system.reset()
			game.riding = false
			if game.vr_active: game._vr_fishing_system.release_oars()
			game.oar_auto_grab = [false, false]
			game.boat_blocker.collision_layer = 1
			game.boat_velocity = Vector3.ZERO
			game.player_velocity = Vector3.ZERO
			game.player.position = landing
			align_land_view()
			game._show_message("Вы на острове. Подойдите к лодке, чтобы сесть обратно.", 4)
			game._save_game()
	elif nearby_action() == "Сесть в лодку":
		game.riding = true
		game.rod_mode = false
		game.oar_auto_grab = [false, false]
		game.vr_holding_oar = [false, false]
		game.boat_blocker.collision_layer = 0
		game.boat_velocity = Vector3.ZERO
		game.player_velocity = Vector3.ZERO
		game.boat_yaw_velocity = 0.0
		if game.vr_active:
			game.player.rotation.y = game.boat_hull.rotation.y + PI
			var gaze: Vector3 = game.player.global_basis.inverse() * game.camera.global_basis.z
			if Vector2(gaze.x, gaze.z).length() > 0.01:
				game.xr_origin.rotate_y(-atan2(gaze.x, gaze.z))
			var head_offset = game.camera.global_position - game.player.global_position
			game.vr_boat_head_height = head_offset.y
			game.vr_boat_head_offset = game.player.global_basis.inverse() * Vector3(head_offset.x, 0, head_offset.z)
			game.vr_boat_last_yaw = game.boat_hull.rotation.y
			var seat = game.boat.position + Basis(Vector3.UP, game.boat_hull.rotation.y) * game.boat_hull.get_node("Seat").position.slide(Vector3.UP)
			game.player.position = seat - Vector3(head_offset.x, 0, head_offset.z)
			game.player.position.y = _seated_eye_height() - game.vr_boat_head_height
		else:
			game.player.position = game.boat.position + Vector3(0, game.tuning.seat_height + game.boat_hull.position.y, 0)
		game._show_message("Вёсла по бортам. Ящик за спиной." if game.vr_active else "Плыви к месту ловли или острову. M — карта, C — ящик.", 6)
	elif nearby_action() == "Читать":
		game.book_open = true
		game.book_page = 0
		game._position_vr_ui()
	elif nearby_action() in ["Отдохнуть", "Спать в палатке"]:
		game._show_sleep()
	else:
		game._show_message("E: книга на столе, кровать или лодка у причала.", 4)
