extends SceneTree

var game
var failures := 0

func _initialize(): call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func cast_at(id: String, kind: String, hour := 23.0):
	var zone: Dictionary = {}
	for candidate in game.ZONES:
		if candidate.id == id: zone = candidate
	check(not zone.is_empty(), "zone exists " + id)
	game.riding = true
	game.state = "idle"
	game.clock_minutes = hour * 60.0
	game.energy = 100
	game.boat.position = Vector3(zone.center.x, 0, zone.center.y + 5)
	game.cast_direction_override = Vector3.FORWARD
	game.cast_distance_override = 5.0
	game.attempts = 0 if kind == "friend" else 1
	game._fishing_action()
	check(game.state == "casting" and game.current_type == kind and game.current_zone >= 0, "cast " + id + " " + kind)
	game.state = "dialogue"
	game._narrative_system.catch_fish()

func answer(index: int):
	game._update_ui()
	check(game.overlay.visible, "dialogue card is visible")
	check(index < game.dialogue_buttons.size() and game.dialogue_buttons[index].visible, "answer button is visible")
	if index < game.dialogue_buttons.size() and game.dialogue_buttons[index].visible:
		game.dialogue_buttons[index].pressed.emit()

func finish_read():
	var story = game._narrative_system
	for step in 12:
		if game.state != "dialogue": return
		var choices: Array = story.choices()
		if choices.is_empty():
			check(false, "dialogue has choices")
			return
		var terminal: bool = not choices[0].has("next")
		answer(0)
		if terminal: return
	check(false, "dialogue terminates")

func run():
	game = load("res://main.tscn").instantiate()
	game.save_path = "user://story_playthrough_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var story = game._narrative_system
	# Keeping a friend leaves their story available for a later catch.
	cast_at("pier", "friend")
	answer(1)
	check(not game.story_flags.has("story_veduny") and game.pending_fish.size() == 1, "kept professor gives no story")
	cast_at("pier", "friend")
	answer(0)
	check(story.promised_release and story.choices()[0].has("next"), "release opens the conversation")
	answer(0)
	var saved_node: String = story.current_node
	game.state = "idle"
	story.current_dialogue = ""
	check(game._save_system._load_game() and game.state == "dialogue" and story.current_node == saved_node and story.promised_release, "conversation resumes after save")
	finish_read()
	check(game.story_flags.get("story_veduny", false) and game.story_flags.get("dobriki_clue", false), "professor gives story and night clue")
	cast_at("pier", "friend")
	check(game.current_dialogue_id == "veduny_early", "early return gives a reminder")
	answer(0)
	finish_read()
	check(not game.story_flags.get("rescue_planned", false), "early visit cannot unlock the plan")
	for id in ["snags", "moon", "deep", "reeds", "willow"]:
		cast_at(id, "friend")
		answer(0)
		finish_read()
	check(game._story_count() == 6 and game.journal_entries.size() == 6, "six released friends complete the book")
	check(game.story_flags.get("map_zone_moon", false), "night clue reveals the moon area")
	# Deliver all bosses before the plan, then return to the professor.
	for id in ["reeds", "pier", "snags", "willow", "deep", "moon"]:
		cast_at(id, "boss", 8.0 if id == "willow" else 23.0)
		answer(1)
	game.riding = true
	game.boat.position = game.BOAT_MOORING
	game.boat_velocity = Vector3.ZERO
	game._interact()
	check(game.caught_bosses.size() == 6 and not game.story_flags.get("rescue_ready", false), "delivery alone does not unlock rescue")
	cast_at("pier", "friend")
	check(game.current_dialogue_id == "veduny_return_delivered", "plan acknowledges already delivered bosses")
	answer(0)
	finish_read()
	check(game.story_flags.get("rescue_planned", false), "professor sets plan")
	game.riding = true
	game.boat.position = game.BOAT_MOORING
	game.boat_velocity = Vector3.ZERO
	game._interact()
	check(game.story_flags.get("rescue_ready", false), "return after delivery opens rescue")
	var rescue: Vector2 = game.world_definition.rescue_location
	check(game._fishing_system._rescue_available(Vector3(rescue.x,0,rescue.y)), "rescue available at night")
	game.clock_minutes = 12 * 60
	check(not game._fishing_system._rescue_available(Vector3(rescue.x,0,rescue.y)), "rescue unavailable in daylight")
	game._session_system._update_environment()
	check(not game.rescue_signal.visible, "signal is off in daylight")
	game.clock_minutes = 23 * 60
	game._session_system._update_environment()
	check(game.rescue_signal.visible, "night signal marks the rescue point")
	game.riding = true
	game.boat.position = Vector3(rescue.x,0,rescue.y + 5)
	game.cast_direction_override = Vector3.FORWARD
	game.cast_distance_override = 5.0
	game._fishing_action()
	check(game.current_type == "rescue", "night cast retrieves cage")
	game.state = "dialogue"
	story.catch_fish()
	check(story.current_node == "open" and not game.story_flags.get("rescue_freed", false), "cage awaits release")
	answer(0)
	check(story.current_node == "freedom" and game.story_flags.get("rescue_freed", false), "freeing cage precedes gratitude")
	game._session_system._update_environment()
	check(not game.rescue_signal.visible, "signal turns off when the cage opens")
	var blessing = game.rescue_blessing_tween
	game.state = "idle"
	story.current_dialogue = ""
	check(game._save_system._load_game() and game.state == "dialogue" and story.current_node == "freedom", "gratitude resumes after save")
	check(game.rescue_blessing_tween == blessing, "loading does not replay the light")
	finish_read()
	check(game.story_flags.get("ending_complete", false) and game.journal_entry_ids.has("ending_rescue"), "ending recorded")
	check(not game._fishing_system._rescue_available(Vector3(rescue.x,0,rescue.y)), "rescue cannot repeat")
	var legacy: Dictionary = story.story_config.legacy_journal_texts
	var old_text: String = legacy["story_normisy"][0]
	game.journal_entry_ids.erase("story_normisy")
	game.journal_entries.erase(story.dialogues.normisy.nodes[-1].choices[0].effects[1].text)
	game.journal_entries.append(old_text)
	story.reconcile_journal_ids()
	check(game.journal_entry_ids.get("story_normisy", "") == old_text, "legacy journal wording retains its ID")
	game._save_system.reset()
	game.queue_free()
	print("PASS: story playthrough, delivery, rescue and recovery" if failures == 0 else "FAIL: story playthrough")
	quit(1 if failures else 0)
