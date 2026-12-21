extends RefCounted

var game
var starting_center := Vector3.ZERO
var fight_factor := 1.0

func _init(owner):
	game = owner

func _advance_reeling(delta: float, reel_pressed: bool) -> void:
	game.fish_time += delta
	# A damped pull gives both the rod and the fish momentum instead of teleporting.
	game.fishing_aim = game.fishing_aim.lerp(game.aim_destination, 1.0 - exp(-9.0 * delta))
	var struggle_speed = fight_factor
	var swim_time = game.fish_time * struggle_speed
	var fish_destination = Vector2(1.5 * sin(swim_time * 0.85) + 0.35 * sin(swim_time * 2.1), 0.85 * sin(swim_time * 1.2)) * (1.0 - game.progress * 0.35)
	var step = minf(delta, 0.05)
	game.fish_velocity += (fish_destination - game.fish_offset) * 8.0 * step
	game.fish_velocity *= exp(-4.0 * step)
	game.fish_offset += game.fish_velocity * step
	if game.vr_active:
		var miss: float = game.fishing_aim.distance_to(game.fish_offset)
		if reel_pressed and miss > game.ZONE_RADIUS:
			game.line_tension += delta * (0.32 + miss * 0.12) * fight_factor
		else:
			game.line_tension = maxf(0, game.line_tension - delta * 0.45)
		if game.line_tension >= 1:
			game._end_attempt("Леска не выдержала натяжения")
			return
		if reel_pressed and miss <= game.ZONE_RADIUS:
			game.progress = minf(1, game.progress + delta * 0.24 * game.vr_reel_rate / fight_factor)
		var endpoint: Vector3 = game.boat.global_position + game.fishing_forward * 2.2
		game.fishing_center = starting_center.lerp(endpoint, game.progress)
		return
	var desired_tension = clampf(game.fishing_aim.distance_to(game.fish_offset) / 2.5 + (0.3 if reel_pressed else 0.0), 0.0, 1.0)
	game.line_tension = lerpf(game.line_tension, desired_tension, 1.0 - exp(-3.0 * delta))
	if reel_pressed:
		if not game.vr_active: game.reel_crank.rotate_object_local(Vector3.RIGHT, delta * 4.0)
		var reel_rate = game.vr_reel_rate if game.vr_active and game.vr_reel_active else 1.0
		if game.fishing_aim.distance_to(game.fish_offset) <= game.ZONE_RADIUS:
			game.progress += delta * 0.19 * reel_rate
		else:
			game.progress -= delta * 0.10 * reel_rate
	game.progress = clampf(game.progress, 0.0, 1.0)

func _water_position(offset: Vector2) -> Vector3:
	var point = game.fishing_center + game.fishing_right * offset.x + game.fishing_forward * offset.y
	point.y = game._water_height(point.x, point.z) + 0.065
	return point

func _update_fishing_visuals() -> void:
	if game.vr_active and game.rod_mode and game.state == "idle":
		game._vr_fishing_system.hanging_float()
		draw_line()
		return
	if game.state not in ["casting", "waiting", "bite", "reeling"]:
		if not game.vr_active or game.rod_mode:
			game.rod.rotation = game.rod.rotation.lerp(Vector3.ZERO, 0.08)
		return
	if game.state == "reeling":
		game.holding_zone.position = _water_position(game.fish_offset if game.vr_active else game.fishing_aim)
		if game.vr_active:
			game.holding_zone.visible = game.vr_reel_grip or game.vr_simulator
			for index in range(game.vr_progress_segments.size()):
				game.vr_progress_segments[index].visible = float(index) / float(game.vr_progress_segments.size()) < game.progress
		game.fish_wake.position = _water_position(game.fish_offset)
		if game.vr_active: game.bobber.position = _water_position(game.fishing_aim)
		game.fish_wake.scale = Vector3.ONE * (1.0 + 0.12 * sin(game.fish_time * 4.0))
		var swim_direction = game.fishing_right * game.fish_velocity.x + game.fishing_forward * game.fish_velocity.y
		if swim_direction.length_squared() > 0.01:
			game.swimming_fish.rotation.y = atan2(-swim_direction.z, swim_direction.x)
		game.swimming_fish.get_node("Tail").rotation.y = 0.45 * sin(game.fish_time * 8.0)
		var in_zone = game.fishing_aim.distance_to(game.fish_offset) <= game.ZONE_RADIUS
		game.zone_material.albedo_color = Color(0.25, 0.95, 0.55, 0.38) if in_zone else Color(0.25, 0.7, 1.0, 0.24)
		game.zone_ring_material.albedo_color = Color(0.55, 1.0, 0.68) if in_zone else Color(0.54, 0.83, 1.0)
		if not game.vr_active: game.bobber.position = game.fish_wake.position
		game.bobber.position.y += 0.14
		if game.vr_active and not in_zone: game.zone_ring_material.albedo_color = Color(1,0.22,0.12)
	elif game.state == "bite":
		game.bobber.position.y = game._water_height(game.bobber.position.x, game.bobber.position.z) + 0.13 + 0.08 * sin(game.bite_seconds * 18.0)
		game.bobber.rotation.z = 0.3 * sin(game.bite_seconds * 13.0)
	elif game.state == "waiting":
		game.bobber.position.y = game._water_height(game.bobber.position.x, game.bobber.position.z) + 0.16
		game.bobber.rotation.z = 0.07 * sin(game.water_time * 2.0)
	var rod_target = Vector3(-game.fishing_aim.y * 0.06, -game.fishing_aim.x * 0.09, -game.fishing_aim.x * 0.05) if game.state == "reeling" else Vector3.ZERO
	if game.state == "reeling":
		rod_target.x += game.line_tension * 0.1 + sin(game.fish_time * 7.0) * game.line_tension * 0.015
	if game.state == "casting":
		rod_target.x = sin(game.cast_elapsed / game.CAST_DURATION * PI) * 0.45
	elif game.state == "bite":
		rod_target.x = 0.035 * sin(game.bite_seconds * 18.0)
	if not game.vr_active:
		game.rod.rotation = game.rod.rotation.lerp(rod_target, 0.12)
	draw_line()

func draw_line() -> void:
	var line_start = game.rod_tip.global_position
	var line_end = game.bobber.global_position
	var previous = line_start
	var sag = lerpf(0.40, 0.06, game.line_tension) if game.state == "reeling" else 0.42
	for i in range(game.line_segments.size()):
		var t = float(i + 1) / float(game.line_segments.size())
		var point = line_start.lerp(line_end, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var vector = point - previous
		var segment = game.line_segments[i]
		segment.global_position = (previous + point) * 0.5
		if vector.length_squared() > 0.0001:
			segment.look_at(point, Vector3.RIGHT if absf(vector.normalized().y) > 0.999 else Vector3.UP)
			segment.rotate_object_local(Vector3.RIGHT, PI / 2.0)
			segment.scale = Vector3(1, vector.length(), 1)
		previous = point

func _fishing_action() -> void:
	if game.state == "bite":
		starting_center = game.fishing_center
		fight_factor = 1.35 if game.current_type == "boss" else 1.0
		if game.current_zone >= 0:
			var zone: Dictionary = game.ZONES[game.current_zone]
			fight_factor *= clampf(sqrt(float(zone.get("weight_kg",1.0)) * float(zone.get("length_cm",30.0))/30.0),0.7,1.8)
		game.state = "reeling"
		if not game.vr_active:
			game.camera.look_at(_water_position(Vector2.ZERO), Vector3.UP)
		game.progress = 0.0
		game.fish_time = 0.0
		game.fishing_aim = Vector2.ZERO
		game.aim_destination = Vector2.ZERO
		game.fish_offset = Vector2.ZERO
		game.fish_velocity = Vector2.ZERO
		game.line_tension = 0.0
		game.holding_zone.visible = true
		game.fish_wake.visible = true
		game._show_message("", 0)
		return
	if game.state != "idle": return
	if not game.riding:
		game._show_message("Для рыбалки сначала сядь в лодку у причала.", 4)
		return
	if game.energy <= 0:
		game._show_message("Мало энергии. Вернись домой и поспи.", 4)
		return
	game.fishing_forward = game.cast_direction_override if game.cast_direction_override.length_squared() > 0.0 else (-game.camera.global_basis.z if game.vr_active else -game.player.global_basis.z)
	game.fishing_forward.y = 0
	game.fishing_forward = game.fishing_forward.normalized()
	game.fishing_right = Vector3(-game.fishing_forward.z, 0, game.fishing_forward.x)
	var cast_distance = game.cast_distance_override if game.cast_distance_override > 0.0 else clampf(5.0 + game.camera.rotation.x * 2.0, 3.5, 7.0)
	game.cast_direction_override = Vector3.ZERO
	game.cast_distance_override = 0.0
	game.fishing_center = game.boat.position + game.fishing_forward * cast_distance
	# The prototype has rectangular lake bounds and approximate shore obstacles.
	if not game.vr_ballistic_cast and not game._shore_system.is_fishable_water(game.fishing_center):
		game._show_message("Здесь берег: направь заброс в сторону воды.", 4)
		return
	game.boat_velocity = Vector3.ZERO
	game.boat_yaw_velocity = 0.0
	game.energy = maxf(0, game.energy - 1)
	if not game.vr_ballistic_cast: select_fish()
	game.state = "casting"
	game.wait_seconds = randf_range(3.0, 6.0)
	game.fishing_center.y = -0.06
	if not game.vr_active:
		game.camera.look_at(game.fishing_center, Vector3.UP)
	game.cast_elapsed = 0.0
	game.cast_start = game.rod_tip.global_position
	game.bobber.global_position = game.cast_start
	game.bobber.rotation = Vector3.ZERO
	game.bobber.visible = true
	game._set_line_visible(true)
	game._show_message("Заброс...", 1)

func select_fish() -> void:
	game.current_zone = _zone_at(game.fishing_center)
	game.attempts += 1
	var zone: Dictionary = game.ZONES[game.current_zone] if game.current_zone >= 0 else {}
	var kind = "friend" if game.attempts % 2 == 1 else "boss"
	if kind == "friend" and zone.get("friend_pool", []) is Array and not zone.get("friend_pool", []).is_empty():
		zone = _choose_friend_from_pool(zone)
	if game.current_zone < 0 or not _fish_available(zone, kind):
		game.current_fish = "Прудовая рыбка"
		game.current_type = "other"
		game.current_dialogue_id = "other"
	else:
		game.current_fish = str(zone.get(kind, "Прудовая рыбка"))
		game.current_type = kind
		game.current_dialogue_id = str(zone.get(kind + "_dialogue", kind))
		if game.current_dialogue_id in game._narrative_system.story_config.get("return_sources", []):
			if game.story_flags.get("ending_complete", false):
				game.current_dialogue_id = "veduny_finished"
			elif game.story_flags.get("rescue_ready", false):
				game.current_dialogue_id = "veduny_ready"
			elif game.story_flags.get("rescue_planned", false):
				game.current_dialogue_id = "veduny_home" if _all_required_bosses_delivered() else "veduny_wait"
			elif _has_all_story_entries():
				game.current_dialogue_id = str(game._narrative_system.story_config.get("return_dialogue", "veduny_return"))
				if _all_required_bosses_delivered() and game._narrative_system.dialogues.has("veduny_return_delivered"):
					game.current_dialogue_id = "veduny_return_delivered"
			elif game.story_flags.get("story_veduny", false) and game.story_flags.get("dobriki_clue", false):
				game.current_dialogue_id = "veduny_early"
	if _rescue_available(game.fishing_center):
		game.current_type = "rescue"
		game.current_fish = "Рогатый Кузовок"
		game.current_dialogue_id = "rescue_final"

	game._world_system.display_species()

func _rescue_available(point: Vector3) -> bool:
	if not game.story_flags.get("rescue_ready", false) or game.story_flags.get("ending_complete", false) or game.story_flags.get("rescue_freed", false): return false
	if not _all_required_bosses_delivered(): return false
	if Vector2(point.x, point.z).distance_to(game.world_definition.rescue_location) > game.world_definition.rescue_radius: return false
	var hour = fposmod(game.clock_minutes / 60.0, 24.0)
	var hours: Vector2 = game.world_definition.rescue_hours
	return (hour >= hours.x or hour < hours.y) if hours.x > hours.y else (hour >= hours.x and hour < hours.y)

func _all_required_bosses_delivered() -> bool:
	for zone_id in game.world_definition.rescue_required_bosses:
		if not game.caught_bosses.has(zone_id): return false
	return true

func _has_all_story_entries() -> bool:
	var entries: Variant = game._narrative_system.story_config.get("entries", [])
	if not entries is Array or entries.is_empty(): return false
	for entry in entries:
		if entry is Dictionary and not game.story_flags.get(str(entry.get("flag", "")), false): return false
	return true

func _choose_friend_from_pool(zone: Dictionary) -> Dictionary:
	var pool: Array = zone.get("friend_pool", [])
	var eligible: Array[Dictionary] = []
	for entry in pool:
		if not entry is Dictionary: continue
		var candidate = zone.duplicate(true)
		candidate["friend"] = str(entry.get("name", ""))
		candidate["friend_dialogue"] = str(entry.get("dialogue", "friend"))
		candidate["friend_variants"] = entry.get("dialogues", [])
		candidate["friend_story_flag"] = str(entry.get("story_flag", ""))
		candidate["friend_clue_flag"] = str(entry.get("clue_flag", ""))
		for key in ["hours", "requires", "excludes"]:
			if entry.has(key): candidate["friend_" + key] = entry[key]
		if not candidate.friend.is_empty() and _fish_available(candidate, "friend"):
			eligible.append(candidate)
	if eligible.is_empty(): return {}
	# Prefer a still-missing story. A global cast counter alone can repeatedly
	# select the same fish when the player alternates locations in a fixed order.
	var missing: Array[Dictionary] = []
	for candidate in eligible:
		var flag: String = candidate.friend_story_flag
		if not flag.is_empty() and not game.story_flags.get(flag, false): missing.append(candidate)
	if not missing.is_empty(): eligible = missing
	# Once all entries are known, make the promised return visit reachable even
	# if the player repeats the same pattern of casts between zones.
	elif _has_all_story_entries() and not game.story_flags.get("rescue_planned", false):
		for candidate in eligible:
			if candidate.friend_dialogue == str(game._narrative_system.story_config.get("return_encounter", "")):
				eligible = [candidate]
				break
	var encounter_index = maxi(0, int((game.attempts - 1) / 2))
	var selected: Dictionary = eligible[posmod(encounter_index, eligible.size())]
	var variants: Variant = selected.get("friend_variants", [])
	var clue_flag: String = selected.friend_clue_flag
	if variants is Array and not variants.is_empty() and (clue_flag.is_empty() or game.story_flags.get(clue_flag, false)):
		selected["friend_dialogue"] = str(variants[posmod(int(encounter_index / eligible.size()), variants.size())])
	return selected

func _fish_available(zone: Dictionary, kind: String) -> bool:
	if not zone.has(kind): return false
	var hours: Variant = zone.get(kind + "_hours", [0.0, 24.0])
	if hours is Array and hours.size() == 2:
		var start = float(hours[0])
		var end = float(hours[1])
		var current = fposmod(game.clock_minutes / 60.0, 24.0)
		if start <= end and not (current >= start and current < end): return false
		if start > end and not (current >= start or current < end): return false
	for flag in zone.get(kind + "_requires", []):
		if not game.story_flags.get(str(flag), false): return false
	for flag in zone.get(kind + "_excludes", []):
		if game.story_flags.get(str(flag), false): return false
	if kind == "boss":
		var zone_id = game._zone_id(game.current_zone)
		if game.caught_bosses.has(zone_id): return false
		for entry in game.pending_fish:
			if entry.get("type", "") == "boss" and str(entry.get("zone_id", game._zone_id(int(entry.get("zone", -1))))) == zone_id: return false
	return true

func _nearest_fishing_zone() -> int:
	return _zone_at(game.boat.position)

func _zone_at(point: Vector3) -> int:
	var location = Vector2(point.x, point.z)
	var best := -1
	var best_priority := -2147483648
	for i in range(game.ZONES.size()):
		var zone: Dictionary = game.ZONES[i]
		var priority = int(zone.get("priority", 0))
		if location.distance_to(zone.center) <= float(zone.get("radius", 9.0)) and priority > best_priority:
			best = i
			best_priority = priority
	return best

func _end_attempt(text: String) -> void:
	game.state = "idle"
	game.vr_ballistic_cast = false
	if game.vr_active: game._vr_fishing_system.release_reel()
	game.bobber.visible = false
	game.holding_zone.visible = false
	game.fish_wake.visible = false
	game._set_line_visible(false)
	game._show_message(text, 5)

func _choose_fish(release: bool) -> void:
	if game.current_type == "rescue" and release:
		# Older saves can resume on the gratitude card before the cage was opened.
		if not game.story_flags.get("rescue_freed", false):
			game.story_flags["rescue_freed"] = true
			game._world_system.play_rescue_blessing()
		game._show_message("Кузовок свободен. Пруд снова обретает надежду.", 8)
	elif game.current_type == "friend" and release:
		game.story_zones[game._zone_id(game.current_zone)] = true
		game.known_story = game.story_zones.has(game._zone_id(0))
		if _has_all_story_entries() and not game.story_flags.get("rescue_planned", false):
			game._show_message("Все истории собраны. Снова поймай профессора у Старого пирса.", 8)
		else:
			game._show_message("Рыба рассказала часть истории Кузовка. Запись в книге.", 6)
	elif not release:
		game._interaction_ui.store_animation()
		game.pending_fish.append({"name": game.current_fish, "type": game.current_type, "zone": game.current_zone, "zone_id": game._zone_id(game.current_zone)})
		if game.current_type == "boss": game.boss_in_box = true
		else: game.caught_other += 1
		game._show_message("%s в ящике. Дома рыба попадёт в коллекцию." % game.current_fish, 6)
	else:
		game._show_message("Рыба уплыла. Её можно будет встретить снова.", 5)
	game.state = "idle"
	game._save_game()
