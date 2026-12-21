extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func finish_read(story):
	for step in 12:
		var options: Array = story.choices()
		if options.is_empty(): return
		var terminal: bool = not options[0].has("next")
		story.choose(0)
		if terminal: return

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://six_stories_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var story = game._narrative_system
	check(story.errors.is_empty(), "six caste dialogues are valid")
	var reeds: Dictionary = game.ZONES[0]
	game.attempts = 1
	var first: Dictionary = game._fishing_system._choose_friend_from_pool(reeds)
	game.story_flags[first.friend_story_flag] = true
	game.attempts = 5 # Same parity in this zone after visiting a different one.
	var second: Dictionary = game._fishing_system._choose_friend_from_pool(game.ZONES[3])
	check(first.friend_story_flag != second.friend_story_flag, "alternating zones cannot repeat one completed story forever")
	game.story_flags.clear()
	game.clock_minutes = 12.0 * 60.0
	game.attempts = 5
	game.story_flags["story_glubokovodniki"] = true
	var wise: Dictionary = game._fishing_system._choose_friend_from_pool(game.ZONES[1])
	check(wise.friend_dialogue == "veduny", "missing night clue uses the wise fish dialogue that reveals it")
	game.story_flags.clear()
	var zone: Dictionary = game.ZONES[1]
	var pool: Array = game.ZONES[5].friend_pool
	var dobrik = game.ZONES[5].duplicate(true)
	dobrik["friend"] = pool[0].name
	dobrik["friend_hours"] = pool[0].hours
	dobrik["friend_requires"] = pool[0].requires
	game.clock_minutes = 23.0 * 60.0
	check(not game._fishing_system._fish_available(dobrik, "friend"), "dobriki require a clue")
	game._session_system._update_environment()
	check(not game.dobriki_beacon.visible, "night location does not glow before the clue")
	game.current_type = "friend"
	game.current_zone = 1
	game.state = "dialogue"
	story.start("veduny_alt")
	finish_read(story)
	check(not game.story_flags.get("dobriki_clue", false), "wise fish variant without night clue does not reveal dobriki")
	game.story_flags.clear()
	game.journal_entries.clear()
	game.journal_entry_ids.clear()
	game.map_hints.clear()
	for id in ["normisy", "veduny", "kalyanniki", "rybohkton", "glubokovodniki", "dobriki"]:
		game.current_type = "friend"
		game.current_zone = 0
		game.state = "dialogue"
		story.start(id)
		finish_read(story)
	check(game._story_count() == 6 and game.journal_entries.size() == 6, "six stories are recorded once")
	var ordered: Array = story.ordered_journal_entries()
	check(ordered[0] == game.journal_entries[0] and ordered[1] == game.journal_entries[2] and ordered[2] == game.journal_entries[4] and ordered[3] == game.journal_entries[1] and ordered[4] == game.journal_entries[5] and ordered[5] == game.journal_entries[3], "journal follows story chronology regardless of encounter order")
	var edited_effect: Dictionary = story.dialogues.normisy.nodes[-1].choices[0].effects[1]
	var original_text: String = edited_effect.text
	edited_effect.text = "Изменённый текст от автора"
	game.state = "dialogue"
	story.start("normisy")
	finish_read(story)
	check(game.journal_entries.size() == 6 and story.ordered_journal_entries()[0] == ordered[0], "stable journal ID preserves entry and order after text edit")
	edited_effect.text = original_text
	check(game.story_flags.get("dobriki_clue", false), "wise fish or chtonic fish provide the clue")
	check(game._fishing_system._fish_available(dobrik, "friend"), "dobriki are available at night after the clue")
	game._session_system._update_environment()
	check(game.dobriki_beacon.visible, "night location glows after the clue")
	game.clock_minutes = 12.0 * 60.0
	game._session_system._update_environment()
	check(not game.dobriki_beacon.visible, "dobriki location does not glow in daytime")
	check(not game._fishing_system._fish_available(dobrik, "friend"), "dobriki are unavailable in daytime")
	story.start("normisy")
	game.state = "dialogue"
	finish_read(story)
	check(game.journal_entries.size() == 6, "repeated fish does not duplicate a journal entry")
	check(game._fishing_system._has_all_story_entries(), "six stories unlock return to the wise fish")
	game.attempts = 3
	check(game._fishing_system._choose_friend_from_pool(zone).friend_dialogue in ["veduny", "veduny_alt"], "wise fish return is reachable even when cast counter favours another fish")
	game.riding = true
	game.boat.position = Vector3(-24, 0, -51)
	game.player.rotation.y = PI
	game.attempts = 0
	game._fishing_action()
	check(game.current_dialogue_id == "veduny_return", "meeting the wise fish after six stories opens the rescue conversation")
	game._end_attempt("")
	story.start("veduny_return")
	game.state = "dialogue"
	finish_read(story)
	check(game.story_flags.get("rescue_planned", false), "wise fish unlocks rescue")
	game.clock_minutes = 23.0 * 60.0
	check(not game._fishing_system._rescue_available(Vector3(-24, 0, -119)), "rescue waits until bosses are delivered home")
	for zone_id in game.world_definition.rescue_required_bosses:
		game.caught_bosses[zone_id] = true
	check(not game._fishing_system._rescue_available(Vector3(-24, 0, -119)), "final trip begins after returning home")
	game.riding = true
	game.boat.position = game.BOAT_MOORING
	game.boat_velocity = Vector3.ZERO
	game._interact()
	check(game.story_flags.get("rescue_ready", false) and game.message.contains("Путь открыт"), "home return announces final trip")
	game._session_system._update_environment()
	check(game.rescue_signal.visible and game.rescue_signal.get_node("Light").light_energy > 1.3, "night signal marks the final trip")
	game.riding = true
	game.boat.position = Vector3(-24, 0, -114)
	game.player.rotation = Vector3.ZERO
	game._fishing_action()
	check(game.state == "casting" and game.current_type == "rescue", "night cast at rescue point finds the cage")
	game.state = "dialogue"
	story.start("rescue_final")
	finish_read(story)
	check(game.story_flags.get("ending_complete", false), "releasing Kuzovok completes the story")
	game.rescue_blessing_tween.custom_step(0.7)
	check(game.rescue_blessing_light.light_energy > 1.0, "rescue creates a gradual light effect")
	game.rescue_blessing_tween.custom_step(3.0)
	check(is_zero_approx(game.rescue_blessing_light.light_energy), "rescue light fades out")
	game.story_flags.clear()
	game.journal_entries.clear()
	check(game._save_system._load_game() and game._story_count() == 6 and game.journal_entries.size() == 7 and game.story_flags.get("ending_complete", false), "stories and ending survive save and load")
	check(game.journal_entry_ids.has("story_normisy") and game.journal_entry_ids.has("ending_rescue"), "journal IDs survive save and load")
	var legacy_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
	legacy_data.erase("journal_entry_ids")
	var legacy_file = FileAccess.open(game.save_path, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(legacy_data))
	legacy_file.close()
	game.journal_entry_ids.clear()
	check(game._save_system._load_game() and game.journal_entry_ids.has("story_normisy"), "text-only saves migrate matching journal IDs")
	game._save_system.reset()
	game.queue_free()
	print("PASS: six story groups, clue and persistence" if failures == 0 else "FAIL: story content")
	quit(1 if failures else 0)
