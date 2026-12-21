extends SceneTree

var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://story_vr_layout_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	check(game.vr_active, "VR simulation initialized")
	# The simulator draws directly on the desktop. Match the headset's UI viewport.
	if not is_instance_valid(game.vr_ui_viewport):
		game.vr_ui_viewport = SubViewport.new()
		game.vr_ui_viewport.size = Vector2i(1280, 720)
		game.add_child(game.vr_ui_viewport)
		game.get_node("HUD").reparent(game.vr_ui_viewport)
	var screen := Rect2(Vector2.ZERO, Vector2(game.vr_ui_viewport.size))
	game.state = "dialogue"
	game.current_fish = "Безумный профессор"
	for id in game._narrative_system.dialogues:
		var story = game._narrative_system
		story.start(id)
		for node in story.dialogues[id].nodes:
			story.current_node = node.id
			game._update_ui()
			await process_frame
			game._update_ui()
			var panel: Rect2 = game.overlay_background.get_global_rect()
			var label: Rect2 = game.overlay.get_global_rect()
			check(screen.encloses(panel) and panel.encloses(label), "card fits " + id + "/" + node.id)
			for i in story.choices().size():
				var button: Rect2 = game.dialogue_buttons[i].get_global_rect()
				check(panel.encloses(button) and button.position.y >= label.position.y + game.overlay.get_combined_minimum_size().y, "answer fits " + id + "/" + node.id)
	game._save_system.reset()
	game.queue_free()
	print("PASS: VR dialogue card layout" if failures == 0 else "FAIL: VR dialogue layout")
	quit(1 if failures else 0)
