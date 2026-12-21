extends SceneTree

var failures := 0

func _initialize(): call_deferred("run")

func check_layout(game, description: String) -> void:
	var panel: Rect2 = game.overlay_background.get_global_rect()
	var label: Rect2 = game.overlay.get_global_rect()
	var logical_screen: Rect2 = root.get_visible_rect()
	var window_screen := Rect2(Vector2.ZERO, Vector2(root.size)).grow(1.0)
	var window_transform: Transform2D = root.get_final_transform()
	if label.position.y < panel.position.y or label.end.y > panel.end.y + 0.1 or label.position.x < panel.position.x or label.end.x > panel.end.x + 0.1:
		failures += 1
		push_error("Text outside paper panel: " + description)
	if not logical_screen.encloses(panel) or not window_screen.encloses(window_transform * panel):
		failures += 1
		push_error("Paper panel outside screen: " + description)
	if not logical_screen.encloses(game.hud_background.get_global_rect()):
		failures += 1
		push_error("HUD outside screen: " + description)
	if game.state == "dialogue":
		var previous_end := panel.position.x
		for button in game.dialogue_buttons:
			if not button.visible: continue
			var button_rect: Rect2 = button.get_global_rect()
			if button_rect.position.x < previous_end - 0.1 or button_rect.end.x > panel.end.x + 0.1 or button_rect.end.y > panel.end.y + 0.1 or button_rect.position.y < label.position.y + game.overlay.get_combined_minimum_size().y - 0.1:
				failures += 1
				push_error("Dialogue buttons overlap content: " + description)
			previous_end = button_rect.end.x

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://layout_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	# Test both the project's scaled canvas and genuinely small logical viewports.
	for dimensions in [
		[Vector2i(1280, 720), Vector2i(1280, 720)],
		[Vector2i(851, 540), Vector2i(1280, 720)],
		[Vector2i(1024, 768), Vector2i(1280, 720)],
		[Vector2i(1920, 1080), Vector2i(1280, 720)],
		[Vector2i(800, 600), Vector2i(800, 600)],
	]:
		var screen_size: Vector2i = dimensions[0]
		root.size = screen_size
		root.content_scale_size = dimensions[1]
		await process_frame
		game.state = "dialogue"
		game.book_open = false
		for id in game._narrative_system.dialogues:
			game._narrative_system.start(id)
			for node in game._narrative_system.dialogues[id].nodes:
				game._narrative_system.current_node = node.id
				game._ui_system._update_ui()
				await process_frame
				game._ui_system._update_ui()
				check_layout(game, "%s/%s at %s" % [id, node.id, screen_size])
		game.state = "idle"
		game.book_open = true
		for id in ["normisy", "veduny", "kalyanniki", "rybohkton", "glubokovodniki", "dobriki"]:
			game.state = "dialogue"
			game.current_type = "friend"
			game._narrative_system.start(id)
			for step in 12:
				var options: Array = game._narrative_system.choices()
				var terminal: bool = not options[0].has("next")
				game._narrative_system.choose(0)
				if terminal: break
		for page in game.journal_entries.size():
			game.book_page = page
			game._ui_system._update_ui()
			await process_frame
			game._ui_system._update_ui()
			check_layout(game, "journal page %d at %s" % [page, screen_size])
		game.book_open = false
		game.map_hints = ["Ведун упомянул молодых рыб у камышей.", "Кто-то шумит глубоко под водой.", "Ночью ищи необычное свечение у дальнего берега.", "Ведун: глубокий участок к северу от старого причала, с 22:00 до 6:00. Там нужно выловить клетку."]
		game.map_open = true
		for map_page in range(3):
			game.map_page = map_page
			game._ui_system._update_ui()
			await process_frame
			if game.map_legend.get_global_rect().end.y > game.map_footer.get_global_rect().position.y:
				failures += 1
				push_error("Map page %d overlaps footer at %s" % [map_page, screen_size])
		game.map_open = false
	game._save_system.reset()
	game.queue_free()
	print("PASS: dialogue and journal panel layouts" if failures == 0 else "FAIL: story layout")
	quit(1 if failures else 0)
