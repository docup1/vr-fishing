extends RefCounted

var game
const SAVE_VERSION := 1

func _init(owner):
	game = owner

func has_save() -> bool:
	# A crash between moving the previous save and installing its replacement
	# leaves only the backup. It is still progress and must not be discarded.
	return FileAccess.file_exists(game.save_path) or FileAccess.file_exists(game.save_path + ".bak")

func autosave() -> bool:
	return _save_game(true)

func _save_game(automatic := false) -> bool:
	if not game.persistence_enabled or (game.state != "idle" and not automatic):
		return false
	var data = {"version": SAVE_VERSION, "world_id": game.world_definition.world_id, "clock": game.clock_minutes, "energy": game.energy, "story": game.known_story, "boss": game.caught_boss, "boss_in_box": game.boss_in_box, "other": game.caught_other, "attempts": game.attempts, "story_zones": game.story_zones, "story_flags": game.story_flags, "journal_entries": game.journal_entries, "map_hints": game.map_hints, "caught_bosses": game.caught_bosses, "stored_fish": game.stored_fish, "pending_fish": game.pending_fish, "boat_position": [game.boat.position.x, game.boat.position.y, game.boat.position.z], "boat_yaw": game.boat_hull.rotation.y, "player_position": [game.player.position.x, game.player.position.y, game.player.position.z], "riding": game.riding}
	var story = game._narrative_system
	data["explored"] = game.map_marker.explored
	data["species"] = story.species
	data["transcripts"] = story.transcripts
	if game.state == "dialogue":
		data["catch"] = {"name":game.current_fish,"type":game.current_type,"zone":game.current_zone,"id":story.current_dialogue,"node":story.current_node,"decision":story.deciding,"release":story.promised_release}
	data["journal_entry_ids"] = game.journal_entry_ids
	if not game.vr_active:
		# The catch camera temporarily looks down into the box. Persist the
		# player's original view even if an autosave occurs during the move.
		var pitch: float = game.camera.rotation.x
		if game._catch_presentation.active():
			pitch = game._catch_presentation.home_pose.basis.get_euler().x
		data["desktop_view"] = [game.player.rotation.y, pitch]
	var temp_path: String = game.save_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK:
		return false
	var destination := ProjectSettings.globalize_path(game.save_path)
	var temporary := ProjectSettings.globalize_path(temp_path)
	# Keep the previous save until the replacement has been fully written.
	var backup := destination + ".bak"
	if FileAccess.file_exists(game.save_path):
		if FileAccess.file_exists(game.save_path + ".bak"):
			DirAccess.remove_absolute(backup)
		if DirAccess.rename_absolute(destination, backup) != OK:
			return false
	if DirAccess.rename_absolute(temporary, destination) != OK:
		if FileAccess.file_exists(game.save_path + ".bak"):
			DirAccess.rename_absolute(backup, destination)
		return false
	return true

func inspect_save() -> Dictionary:
	if not game.persistence_enabled or not has_save(): return {"status": "missing"}
	var recovered_backup := not FileAccess.file_exists(game.save_path)
	var load_path: String = game.save_path + ".bak" if recovered_backup else game.save_path
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(load_path)) != OK: return {"status": "invalid"}
	var data: Variant = parser.data
	if not data is Dictionary: return {"status": "invalid"}
	var version: Variant = data.get("version", 0)
	if not _is_number(version) or float(version) < 0.0: return {"status": "invalid"}
	if float(version) > SAVE_VERSION: return {"status": "incompatible"}
	# Early prototypes wrote only the fields they knew. Reject empty or
	# unrelated JSON while keeping those legacy saves loadable.
	var recognizable := false
	for key in ["clock", "energy", "attempts", "story", "boss", "other", "stored_fish", "pending_fish", "story_flags", "boat_position"]:
		if data.has(key):
			recognizable = true
			break
	if not recognizable: return {"status": "invalid"}
	if not _valid_field_types(data): return {"status": "invalid"}
	return {"status": "valid", "data": data, "backup": recovered_backup}

func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _valid_field_types(data: Dictionary) -> bool:
	if data.has("world_id") and (not data["world_id"] is String or str(data["world_id"]).is_empty()): return false
	for key in ["clock", "energy", "other", "attempts", "boat_yaw"]:
		if data.has(key) and not _is_number(data[key]): return false
	for key in ["story", "boss", "boss_in_box", "riding"]:
		if data.has(key) and not data[key] is bool: return false
	for key in ["story_zones", "story_flags", "journal_entry_ids", "caught_bosses"]:
		if data.has(key) and not data[key] is Dictionary: return false
	for key in ["journal_entries", "map_hints", "stored_fish", "pending_fish"]:
		if data.has(key) and not data[key] is Array: return false
	for key in ["journal_entries", "map_hints"]:
		for entry in data.get(key, []):
			if not entry is String: return false
	for key in ["stored_fish", "pending_fish"]:
		for entry in data.get(key, []):
			if not entry is Dictionary: return false
	for key in ["boat_position", "player_position", "desktop_view"]:
		if not data.has(key): continue
		var coords: Variant = data[key]
		var expected = 2 if key == "desktop_view" else 3
		if not coords is Array or coords.size() != expected: return false
		for coord in coords:
			if not _is_number(coord): return false
	return true

func _load_game() -> bool:
	var inspection = inspect_save()
	if inspection.status != "valid": return false
	var data: Dictionary = inspection.data
	var recovered_backup: bool = inspection.backup
	game.clock_minutes = float(data.get("clock", game.clock_minutes))
	game.energy = clampf(float(data.get("energy", game.energy)), 0.0, 100.0)
	game.known_story = bool(data.get("story", false))
	game.caught_boss = bool(data.get("boss", false))
	game.boss_in_box = bool(data.get("boss_in_box", false))
	game.caught_other = int(data.get("other", 0))
	game.attempts = int(data.get("attempts", 0))
	game.story_zones = data.get("story_zones", {}) if data.get("story_zones", {}) is Dictionary else {}
	game.story_flags = data.get("story_flags", {}) if data.get("story_flags", {}) is Dictionary else {}
	game.journal_entries = data.get("journal_entries", []) if data.get("journal_entries", []) is Array else []
	game.journal_entry_ids = data.get("journal_entry_ids", {}) if data.get("journal_entry_ids", {}) is Dictionary else {}
	game._narrative_system.reconcile_journal_ids()
	game.map_hints = data.get("map_hints", []) if data.get("map_hints", []) is Array else []
	game.caught_bosses = data.get("caught_bosses", {}) if data.get("caught_bosses", {}) is Dictionary else {}
	game.stored_fish = data.get("stored_fish", []) if data.get("stored_fish", []) is Array else []
	game.pending_fish = data.get("pending_fish", []) if data.get("pending_fish", []) is Array else []
	if not data.has("story_zones") and game.known_story: game.story_zones[game._zone_id(0)] = true
	if not data.has("caught_bosses") and game.caught_boss:
		game.caught_bosses[game._zone_id(0)] = true
		game.stored_fish.append({"name": "Ёрш Игла", "type": "boss", "zone": 0})
	if not data.has("pending_fish"):
		if game.boss_in_box: game.pending_fish.append({"name": "Ёрш Игла", "type": "boss", "zone": 0})
		for i in range(game.caught_other): game.pending_fish.append({"name": "Прудовая рыбка", "type": "other", "zone": 0})
	game.story_zones = _migrate_zone_keys(game.story_zones)
	game.caught_bosses = _migrate_zone_keys(game.caught_bosses)
	for collection in [game.stored_fish, game.pending_fish]:
		for fish in collection:
			if fish is Dictionary and not fish.has("zone_id"):
				fish["zone_id"] = game._zone_id(int(fish.get("zone", -1)))
	# Saves before world_id existed belong to the prototype map. A different
	# layout can reuse story and inventory, but not world-space positions.
	var saved_world_id := str(data.get("world_id", "prototype_lake_v1"))
	var moved_world := saved_world_id != str(game.world_definition.world_id)
	var boat_pos = data.get("boat_position", [])
	var player_pos = data.get("player_position", [])
	if moved_world:
		game.boat.position = game.world_definition.boat_spawn
		game.player.position = game.world_definition.player_spawn
	else:
		if boat_pos is Array and boat_pos.size() == 3:
			game.boat.position = Vector3(float(boat_pos[0]), float(boat_pos[1]), float(boat_pos[2]))
		if player_pos is Array and player_pos.size() == 3:
			game.player.position = Vector3(float(player_pos[0]), float(player_pos[1]), float(player_pos[2]))
	var desktop_view = data.get("desktop_view", [])
	if not game.vr_active and desktop_view is Array and desktop_view.size() == 2:
		game.player.rotation.y = float(desktop_view[0])
		game.camera.rotation.x = clampf(float(desktop_view[1]), -1.25, 1.1)
	var saved_boat_yaw := float(data.get("boat_yaw", 0.0))
	var default_boat_yaw := deg_to_rad(game.world_definition.boat_spawn_yaw_degrees)
	var at_old_mooring: bool = Vector2(game.boat.position.x - game.world_definition.boat_spawn.x, game.boat.position.z - game.world_definition.boat_spawn.z).length() < 2.2
	game.boat_hull.rotation.y = default_boat_yaw if moved_world or (at_old_mooring and absf(angle_difference(saved_boat_yaw, 0.0)) < 0.05) else saved_boat_yaw
	if game.vr_active and game.rod_mode:
		game.rod_mode = false
		game._vr_fishing_system.place_on_boat(false)
		game._vr_fishing_system.reset()
	game.riding = false if moved_world else bool(data.get("riding", false))
	if not game.riding and not moved_world and _inside_cabin_object():
		game.player.position = game.world_definition.player_spawn
		game._show_message("Место занято. Вы перемещены к свободной точке дома.", 4)
	game.boat_blocker.collision_layer = 0 if game.riding else 1
	game.boat_velocity = Vector3.ZERO
	game.boat_yaw_velocity = 0.0
	if game.vr_active and game.riding:
		game.player.rotation.y = game.boat_hull.rotation.y + PI
		var offset: Vector3 = game.camera.global_position - game.player.global_position
		game.vr_boat_head_height = offset.y
		game.vr_boat_head_offset = game.player.global_basis.inverse() * Vector3(offset.x, 0, offset.z)
		game.vr_boat_last_yaw = game.boat_hull.rotation.y
	var story = game._narrative_system
	game.map_marker.explored = data.explored if not moved_world and data.get("explored") is Dictionary else {}
	game.map_marker.last_cell = Vector2i(-100,-100)
	story.species = data.species if data.get("species") is Dictionary else {}
	story.transcripts = data.transcripts if data.get("transcripts") is Dictionary else {}
	if not moved_world and data.get("catch") is Dictionary:
		var record: Dictionary = data["catch"]
		if story.dialogues.has(record.get("id","")) and record.has_all(["name","type","zone","node"]):
			game.current_fish = str(record.name)
			game.current_type = str(record.type)
			game.current_zone = clampi(int(record.zone),-1,game.ZONES.size()-1)
			game.current_dialogue_id = str(record.id)
			story.start(game.current_dialogue_id)
			story.current_node = str(record.node)
			story.deciding = bool(record.get("decision",false))
			story.promised_release = bool(record.get("release",false))
			game.state = "dialogue"
			game._position_vr_ui()
	game._refresh_collection()
	if moved_world:
		game._show_message("Локация обновилась. Игрок и лодка перенесены к дому; прогресс сохранён.", 8.0)
	elif recovered_backup:
		game._show_message("Восстановлено резервное сохранение после прерванной записи.", 8.0)
	return true

func reset() -> bool:
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = game.save_path + suffix
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			return false
	return true

func _migrate_zone_keys(values: Dictionary) -> Dictionary:
	var result := {}
	for old_key in values:
		var key := str(old_key)
		if key.is_valid_int():
			var stable_id: String = game._zone_id(int(key))
			if not stable_id.is_empty(): key = stable_id
		result[key] = values[old_key]
	return result

# Loading can run before the first physics tick. Use authored box transforms.
func _inside_cabin_object() -> bool:
	if not game._world_system.default_lake: return false
	var capsule := game.player.find_children("*", "CollisionShape3D", false, false).front() as CollisionShape3D
	if not capsule or not capsule.shape is CapsuleShape3D: return false
	var radius: float = capsule.shape.radius
	for key in ["Table", "Designer_bed", "Designer_chair", "Designer_house"]:
		for collider in game.get_node(key).find_children("*", "CollisionShape3D", true, false):
			if collider.disabled or not collider.shape is BoxShape3D: continue
			var local: Vector3 = collider.to_local(capsule.global_position)
			var half: Vector3 = collider.shape.size * 0.5
			half.y += capsule.shape.height * 0.5 - radius
			if local.distance_to(local.clamp(-half, half)) < radius - 0.001: return true
	return false
