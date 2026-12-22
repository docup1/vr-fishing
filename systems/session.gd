extends RefCounted

var game
func _init(owner): game = owner

func update(delta: float) -> void:
	if game._menu_system.root.visible:
		game._menu_system.update_vr_input()
		return
	if game._catch_presentation.active():
		if game.vr_active: game._vr_system.update_hand_visibility()
		game._catch_presentation.update(delta)
		game._update_ui()
		return
	game._interaction_ui.sync_anchor()
	if game.map_open or game.book_open:
		game._update_ui()
		return
	game._boat_system.align_land_view()
	game.map_marker.explore()
	if game.vr_active: game._interaction_ui.highlight_lid()
	if not game.sleep_open and not game.tuning_open and not game.book_open:
		game.clock_minutes += delta * 1.6
	if game.box_open:
		if is_instance_valid(game.watch_label):
			game.watch_label.text = "%02d:%02d" % [int(game.clock_minutes / 60)%24,int(game.clock_minutes)%60]
		_update_environment()
		game._update_boat_pose(delta)
		if game.vr_simulator: game._update_simulated_hands(delta)
		return
	if game.sleep_open:
		game._interaction_ui.alarm_input()
		return
	if game.tuning_open:
		if game.vr_active and game.riding:
			game.water_time += delta
			game.water_material.set_shader_parameter("wave_time", game.water_time)
			if game.vr_simulator: game._update_simulated_hands(delta)
			game._update_vr_rowing(delta)
			game._move_boat(delta)
			game._update_boat_pose(delta)
			if game.tuning_geometry_pending and not game.vr_holding_oar[0] and not game.vr_holding_oar[1]:
				game._apply_tuning_geometry()
				game.tuning_feedback = "Геометрия обновлена"
		game._update_tuning_panel()
		return
	if game.vr_active: game._update_vr_input(delta)
	if game.sleep_open: return
	if is_instance_valid(game.watch_label):
		var minutes = int(game.clock_minutes) % 1440
		game.watch_label.text = "%02d:%02d\n%d%%" % [minutes / 60, minutes % 60, ceili(game.energy)]
	game.water_time += delta
	game.water_material.set_shader_parameter("wave_time", game.water_time)
	for i in range(game.reeds.size()):
		game.reeds[i].rotation.z = 0.035 * sin(game.water_time * 0.9 + float(i) * 0.7)
	if game.fish_display.visible:
		game.fish_display.position.y = game._world_system.catch_height + 0.035 * sin(game.water_time * 2.0)
		var active_fish = game.boss_model if game.current_type == "boss" else game.fish_model
		active_fish.rotation.y = 0.08 * sin(game.water_time * 2.3)
	if game.message_time > 0.0:
		game.message_time -= delta
		if game.message_time <= 0.0: game.message = ""
	_update_fishing(delta)
	if game.riding and game.state == "idle" and not game.book_open and not game.map_open:
		game._move_boat(delta)
	game._update_boat_pose(delta)
	_update_environment()
	game._update_fishing_visuals()
	game._update_ui()

const GRAVITY := Vector3.DOWN * 9.81

func _advance_float(delta: float) -> void:
	# Exact constant-acceleration motion. Subdivide only to locate first contact.
	var remaining := delta
	while remaining > 0.0000001:
		var step := minf(remaining, 1.0 / 120.0)
		remaining -= step
		var start: Vector3 = game.bobber.global_position
		var velocity: Vector3 = game.vr_cast_velocity
		var point := start + velocity * step + GRAVITY * (0.5 * step * step)
		game.cast_elapsed += step
		game.vr_cast_velocity = velocity + GRAVITY * step
		game.bobber.global_position = point
		var local: Vector3 = game.boat_hull.to_local(point)
		if game.vr_cast_velocity.y > 0.0: continue
		if absf(local.x) < 0.76 and absf(local.z) < 1.95 and local.y < 0.48:
			game._end_attempt("Поплавок в лодке")
			return
		if point.y > game._water_height(point.x,point.z) + 0.16: continue
		var lo := 0.0
		var hi := step
		for i in 10:
			var t := (lo + hi) * 0.5
			var sample := start + velocity * t + GRAVITY * (0.5 * t * t)
			if sample.y > game._water_height(sample.x,sample.z) + 0.16: lo = t
			else: hi = t
		point = start + velocity * hi + GRAVITY * (0.5 * hi * hi)
		point.y = game._water_height(point.x,point.z) + 0.16
		game.bobber.global_position = point
		if not game._shore_system.is_fishable_water(point):
			game._end_attempt("Поплавок попал на берег. Забрось в воду.")
			return
		game.fishing_center = point
		var direction: Vector3 = (point - game.boat.global_position).slide(Vector3.UP).normalized()
		game.fishing_forward = direction
		game.fishing_right = Vector3(-direction.z,0,direction.x)
		game._fishing_system.select_fish()
		game.vr_ballistic_cast = false
		game.state = "waiting"
		return

func _update_fishing(delta: float) -> void:
	match game.state:
		"casting":
			if game.vr_active and game.vr_ballistic_cast:
				_advance_float(delta)
			else:
				game.cast_elapsed = minf(game.cast_elapsed + delta, game.CAST_DURATION)
				var t: float = game.cast_elapsed / game.CAST_DURATION
				var destination: Vector3 = game._water_position(Vector2.ZERO) + Vector3(0, 0.12, 0)
				game.bobber.global_position = game.cast_start.lerp(destination, t) + Vector3(0, 2.0 * 4.0 * t * (1.0 - t), 0)
				if t >= 1.0:
					game.state = "waiting"
		"waiting":
			game.wait_seconds -= delta
			if game.wait_seconds <= 0.0:
				game.state = "bite"
				game.bite_seconds = 5.0 if game.vr_active else 3.5
				game._audio_system.play_bite()
				if game.vr_active:
					game._vr_system.hand_haptic(game.vr_rod_hand if game.vr_rod_hand in [0, 1] else 1, 0.65, 0.18)
		"bite":
			game.bite_seconds -= delta
			if game.bite_seconds <= 0.0: game._end_attempt("Рыба сорвалась. Попробуй ещё раз.")
		"reeling":
			var pressed = Input.is_key_pressed(KEY_SPACE)
			if game.vr_active: pressed = game.vr_reel_grip and game.vr_reel_active
			var previous_progress: float = game.progress
			game._advance_reeling(delta, pressed)
			var gained := maxf(0, game.progress - previous_progress)
			var factor: float = game._fishing_system.fight_factor
			var cost := clampf(2.5 * factor,2,3) if factor <= 1.1 else clampf(5.0 * factor,5,7)
			if game.current_type == "boss": cost = clampf(9 * factor,10,15)
			game.energy = maxf(0,game.energy - gained * cost)
			if game.state == "reeling" and game.progress >= 1.0:
				if game.vr_active:
					game._vr_fishing_system.release_reel()
				game.map_open = false
				game.state = "dialogue"
				game._narrative_system.catch_fish()
				game._position_vr_ui()
				game._catch_presentation.begin()
				game.bobber.visible = false
				game.holding_zone.visible = false
				game.fish_wake.visible = false
				game._set_line_visible(false)
				game._show_message("", 0)

func _update_environment() -> void:
	var daytime = maxf(0.0, sin((fmod(game.clock_minutes, 1440.0) / 1440.0 - 0.25) * TAU))
	game.sunlight.light_energy = lerpf(0.2, 1.2, daytime)
	game.sunlight.light_color = Color(0.58, 0.66, 0.82).lerp(Color(1.0, 0.91, 0.77), daytime)
	game.home_light.light_energy = lerpf(2.4, 1.35, daytime) if game._world_system.default_lake else lerpf(1.5, 0.35, daytime)
	var hour = fmod(game.clock_minutes, 1440.0) / 60.0
	var hours: Vector2 = game.world_definition.rescue_hours
	var in_window: bool = (hour >= hours.x or hour < hours.y) if hours.x > hours.y else (hour >= hours.x and hour < hours.y)
	var signal_active: bool = game.story_flags.get("rescue_ready", false) and not game.story_flags.get("rescue_freed", false) and not game.story_flags.get("ending_complete", false) and in_window
	for beacon in game.beacon_lights:
		beacon.light_energy = lerpf(1.4, 0.15, daytime)
	if is_instance_valid(game.rescue_signal):
		game.rescue_signal.visible = signal_active
		game.rescue_signal.get_node("Light").light_energy = 2.0 + 0.65 * sin(game.water_time * 2.0)
	if is_instance_valid(game.dobriki_beacon):
		var revealed = game.story_flags.get("dobriki_clue", false) and (hour >= 22.0 or hour < 6.0)
		game.dobriki_beacon.visible = revealed
		game.dobriki_light.visible = revealed
	var selected_sky = game.night_sky_material if hour < 6.0 or hour >= 19.0 else game.day_sky_material
	if game.scene_sky.sky_material != selected_sky: game.scene_sky.sky_material = selected_sky
	game.scene_environment.ambient_light_energy = lerpf(0.35, 0.8, daytime)

func update_physics(delta: float) -> void:
	if game._menu_system.root.visible or game.map_open or game.book_open or game._catch_presentation.active(): return
	game._boat_system.check_head(delta)
	if game.tuning_open or game.box_open or game.sleep_open or game._menu_system.root.visible: return
	if not game.riding and game.state == "idle" and not game.book_open and not game.map_open:
		game._move_player(delta)
	else:
		game.player_velocity = Vector3.ZERO
