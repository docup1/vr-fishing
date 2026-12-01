extends SceneTree

var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://boss_zones_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	check(game.ZONES.size() == 6, "six prototype areas")
	var dialogue_ids := {}
	for zone in game.ZONES:
		var dialogue_id = str(zone.get("boss_dialogue", ""))
		check(game._narrative_system.dialogues.has(dialogue_id) and not dialogue_ids.has(dialogue_id), "each boss has its own dialogue")
		dialogue_ids[dialogue_id] = true
	game.riding = true
	game.energy = 100
	for index in range(3, 6):
		var zone: Dictionary = game.ZONES[index]
		game.clock_minutes = (7.0 if index == 3 else 23.0) * 60.0
		game.attempts = 1
		game.boat.position = Vector3(zone.center.x, 0, zone.center.y + 5.0)
		game.player.rotation = Vector3.ZERO
		game._fishing_action()
		check(game.state == "casting" and game.current_zone == index and game.current_fish == zone.boss, "catch boss in " + zone.id)
		check(game.current_dialogue_id == zone.boss_dialogue, "boss uses dialogue assigned to its area")
		game.state = "dialogue"
		game._fishing_system._choose_fish(false)
		check(not game._fishing_system._fish_available(zone, "boss"), "boss in box cannot be caught twice")
	check(game.pending_fish.size() == 3, "three new bosses remain in catch box")
	game.boat.position = game.BOAT_MOORING
	game.boat_velocity = Vector3.ZERO
	game._interact()
	check(game.caught_bosses.has("willow") and game.caught_bosses.has("deep") and game.caught_bosses.has("moon"), "new bosses reach home collection")
	game.caught_bosses.clear()
	check(game._save_system._load_game() and game.caught_bosses.has("moon"), "new boss IDs persist")
	game._save_system.reset()
	game.queue_free()
	print("PASS: six-area boss collection" if failures == 0 else "FAIL: boss areas")
	quit(0 if failures == 0 else 1)
