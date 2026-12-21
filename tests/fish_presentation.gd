extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.persistence_enabled = false
	root.add_child(game)
	await process_frame
	var world = game._world_system
	var holder := Node3D.new()
	game.add_child(holder)
	# Native head directions were checked against the imported models in Godot.
	for fish_name in world.fish_models:
		var model_id := str(world.fish_models[fish_name])
		var native_head := Vector3.BACK
		if model_id == "som": native_head = Vector3.RIGHT
		if model_id == "безумец": native_head = Vector3.FORWARD
		if model_id == "камбала": native_head = Vector3.LEFT
		var model: Node3D = world.fish_copy(fish_name, holder)
		check((model.basis * native_head).normalized().dot(Vector3.RIGHT) > 0.999, "head points right: " + model_id)
		if model_id == "камбала":
			check((model.basis * Vector3.UP).normalized().dot(Vector3.BACK) > 0.999, "flatfish faces camera")
		var bounds: AABB = world._asset_bounds(model)
		check(bounds.get_center().length() < 0.01 and bounds.size.length() > 0.1, "centered model: " + model_id)
		model.free()
		game.current_fish = fish_name
		world.display_species()
		for slot in [game.fish_model, game.boss_model, game.swimming_fish]:
			for visual in slot.get_children():
				if not visual.has_meta("species"): continue
				var heading: Vector3 = (visual.basis * native_head).normalized()
				if slot == game.swimming_fish:
					check(heading.dot(Vector3.RIGHT) > 0.999, "swimming direction: " + model_id)
				else:
					check(heading.dot(Vector3.BACK) > 0.3 and heading.dot(Vector3.RIGHT) > 0.3, "caught fish faces viewer: " + model_id)
	var ordinary: Node3D = world.fish_copy("Прудовая рыбка", holder)
	check((ordinary.get_child(0).basis * Vector3.FORWARD).normalized().dot(Vector3.RIGHT) > 0.999, "ordinary fish swims head first")
	ordinary.free()
	game.current_fish = "Прудовая рыбка"
	world.display_species()
	for slot in [game.fish_model, game.boss_model, game.swimming_fish]:
		for visual in slot.get_children():
			if not visual.has_meta("species"): continue
			var heading: Vector3 = (visual.basis * visual.get_child(0).basis * Vector3.FORWARD).normalized()
			if slot == game.swimming_fish:
				check(heading.dot(Vector3.RIGHT) > 0.999, "ordinary fish follows swimming direction")
			else:
				check(heading.dot(Vector3.BACK) > 0.8, "ordinary fish looks toward the player")
	for fish_name in ["Кривая щучка", "Лещ", "Рогатый Кузовок", "Прудовая рыбка"]:
		game.current_fish = fish_name
		world.display_species()
		for slot in [game.fish_model, game.boss_model, game.swimming_fish]:
			var visible_species := 0
			for child in slot.get_children():
				if child.has_meta("species"):
					if child.visible: visible_species += 1
				elif child is Node3D:
					check(not child.visible, "legacy mesh hidden: " + str(child.name))
			check(visible_species == 1, "one fish model per display: " + fish_name)
	game.queue_free()
	print("PASS: fish presentation" if failures == 0 else "FAIL: fish presentation")
	quit(0 if failures == 0 else 1)
