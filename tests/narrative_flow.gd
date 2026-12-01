extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://story_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var story = game._narrative_system
	check(story.errors.is_empty(), "bundled dialogue validates")
	story.dialogues["test"] = {"start":"one", "nodes":[
		{"id":"one", "text":"Текст", "choices":[{"text":"Дальше", "next":"two", "effects":[{"type":"flag","id":"met"},{"type":"journal","id":"test_entry","text":"Запись"}]}]},
		{"id":"two", "text":"Вторая реплика", "choices":[{"text":"Отпустить", "condition":"met", "outcome":"release"}, {"text":"Забрать", "outcome":"keep"}]}]}
	check(story.validate(), "branching dialogue validates")
	var original_total: int = game._story_total()
	for entry in story.story_config.entries: game.story_flags[str(entry.flag)] = true
	story.story_config.entries.append({"dialogue": "test", "flag": "met"})
	check(story.validate() and game._story_total() == original_total + 1 and not game._fishing_system._has_all_story_entries(), "new story increases total and gates the return")
	game.story_flags["met"] = true
	check(game._story_count() == original_total + 1 and game._fishing_system._has_all_story_entries(), "new story flag completes data-driven story list")
	story.story_config.entries[-1].flag = "never_set"
	check(not story.validate(), "story flag not emitted by dialogue is reported")
	story.story_config.entries.pop_back()
	game.story_flags.clear()
	story.start("test")
	story.choose(0)
	check(story.current_node == "two" and game.story_flags.get("met", false) and game.journal_entries.has("Запись") and story.choices().size() == 2, "dialogue transition and effects")
	story.dialogues["test"].nodes[0].choices[0].next = "missing"
	check(not story.validate(), "missing dialogue target detected")
	story.dialogues["test"].nodes[0].choices[0].next = "two"
	story.dialogues["test"].nodes[0].choices[0].outcome = "keep"
	check(not story.validate(), "ambiguous transition and outcome detected")
	story.dialogues["test"].nodes[0].choices[0].erase("outcome")
	story.dialogues["test"].nodes[0].choices[0].effects[1].erase("id")
	check(not story.validate(), "journal entry without stable ID detected")
	story.dialogues["test"].nodes[0].choices[0].effects[1].id = "test_entry"
	story.dialogues["test"].nodes[0].choices[0].condition_all = "broken"
	check(not story.validate(), "malformed condition list detected")
	story.dialogues["test"].nodes[0].choices[0].erase("condition_all")
	story.dialogues["malformed"] = {"start": "bad", "nodes": [1, {"id": "bad", "text": "x", "choices": [1]}]}
	check(not story.validate(), "malformed dialogue is reported")
	story.reconcile_journal_ids()
	check(game.journal_entries.has("Запись"), "malformed dialogue does not break saved journal migration")
	story.dialogues.erase("malformed")
	var night_fish = {"friend": "Ночная рыба", "friend_hours": [22.0, 6.0], "friend_requires": ["met"]}
	game.clock_minutes = 23.0 * 60.0
	check(game._fishing_system._fish_available(night_fish, "friend"), "fish appears in its night window after the flag")
	game.clock_minutes = 12.0 * 60.0
	check(not game._fishing_system._fish_available(night_fish, "friend"), "fish is unavailable outside its time window")
	game.clock_minutes = 23.0 * 60.0
	game.story_flags.erase("met")
	check(not game._fishing_system._fish_available(night_fish, "friend"), "fish requires story flag")
	game.journal_entries.assign(["Первый", "Второй", "Третий", "Четвёртый"])
	game.book_open = true
	game.book_page = 0
	game._update_ui()
	check(game.overlay.text.contains("Первый") and not game.overlay.text.contains("Второй"), "journal first page")
	game.book_page = 1
	game._update_ui()
	check(game.overlay.text.contains("Второй") and not game.overlay.text.contains("Первый"), "journal second page")
	game.book_open = false
	game.map_open = true
	game.map_hints.assign(["Старый камень"])
	game.map_page = 1
	game._update_ui()
	game._update_ui()
	check(game.map_legend.text.count("Старый камень") == 1, "map hint does not duplicate each frame")
	game._save_system.reset()
	game.queue_free()
	print("PASS: dialogue validation and effects" if failures == 0 else "FAIL: dialogue validation and effects")
	quit(1 if failures else 0)
