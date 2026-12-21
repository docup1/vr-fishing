extends SceneTree

var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://fish_contract_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var expected := {
		"reeds": ["Рыба в кедах", "Нюхалка", "boss_nyuhalka"],
		"pier": ["Безумный профессор", "Философ Сомовски", "boss_somovski"],
		"snags": ["Рукастик", "Многоротик", "boss_mnogorotik"],
		"willow": ["Кривая щучка", "Лещ", "boss_leshch"],
		"deep": ["Тренога", "Ночник", "boss_nochnik"],
		"moon": ["Лунный ангел", "Плоский ангел", "boss_ploskiy_angel"]
	}
	for i in game.ZONES.size():
		var zone: Dictionary = game.ZONES[i]
		var names: Array = expected[zone.id]
		check(zone.friend == names[0] and zone.boss == names[1] and zone.boss_dialogue == names[2], "scene mapping " + zone.id)
		check(game._narrative_system.dialogues.has(zone.boss_dialogue), "boss dialogue " + zone.id)
		for fish_name in [zone.friend, zone.boss]:
			var model := str(game._world_system.fish_models.get(fish_name, ""))
			check(game.has_node("FishModels/" + model), "model " + fish_name)
		game.fishing_center = Vector3(zone.center.x, 0, zone.center.y)
		game.clock_minutes = 8 * 60 if zone.id == "willow" else 23 * 60
		game.attempts = 1
		game._fishing_system.select_fish()
		check(game.current_type == "boss" and game.current_fish == names[1] and game.current_dialogue_id == names[2], "caught boss identity " + zone.id)
		game.current_zone = i
		if zone.id in ["willow", "deep", "moon"]:
			var start := 5 if zone.id == "willow" else 22
			var end := 12 if zone.id == "willow" else 6
			for sample in [[start * 60 - 1, false], [start * 60, true], [end * 60 - 1, true], [end * 60, false]]:
				game.clock_minutes = sample[0]
				check(game._fishing_system._fish_available(zone, "boss") == sample[1], "boss hours " + zone.id + " " + str(sample[0]))
		if zone.id == "moon":
			var friend: Dictionary = zone.duplicate()
			friend.friend_hours = [22.0, 6.0]
			friend.friend_requires = ["dobriki_clue"]
			game.clock_minutes = 23 * 60
			game.story_flags.erase("dobriki_clue")
			check(not game._fishing_system._fish_available(friend, "friend"), "moon requires clue")
			game.story_flags["dobriki_clue"] = true
			for sample in [[1319, false], [1320, true], [359, true], [360, false]]:
				game.clock_minutes = sample[0]
				check(game._fishing_system._fish_available(friend, "friend") == sample[1], "moon hours " + str(sample[0]))
	# A legacy save may have the professor's chapter without the night clue.
	game.story_flags.clear()
	game.story_flags["story_veduny"] = true
	game.clock_minutes = 12 * 60
	for zone in game.ZONES:
		if zone.id != "pier": continue
		game.fishing_center = Vector3(zone.center.x, 0, zone.center.y)
		game.attempts = 0
		game._fishing_system.select_fish()
		check(game.current_dialogue_id == "veduny", "legacy professor can still provide the missing clue")
	game._save_system.reset()
	game.queue_free()
	print("PASS: fish scene, models and boss dialogues" if failures == 0 else "FAIL: fish contract")
	quit(1 if failures else 0)
