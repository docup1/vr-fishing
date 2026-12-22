extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func run() -> void:
	for vr in [false, true]:
		var game = load("res://main.tscn").instantiate()
		game.vr_active = vr
		game.persistence_enabled = false
		game.save_path = "user://catch_presentation_test_%d.json" % Time.get_ticks_usec()
		root.add_child(game)
		await process_frame
		if game._menu_system.root.visible: game._menu_system.close()
		game.riding = true
		game.current_fish = "Прудовая рыбка"
		game.current_type = "other"
		game.current_dialogue_id = "other"
		game.state = "dialogue"
		game._narrative_system.catch_fish()
		game._position_vr_ui()
		var view = game._catch_presentation
		var rig: Node3D = game.xr_origin if vr else game.camera
		if vr:
			game.camera.position = Vector3(0.18, 1.35, -0.12)
			game.camera.rotation = Vector3(-0.2, 1.4, 0.12)
		game._update_boat_pose(0.01)
		var eye_start: Vector3 = game.camera.global_position
		var home := rig.transform
		var lid: float = game.box_lid.rotation.x
		view.begin()
		check(view.active() and view.phase == "approach", "catch starts the camera move")
		game._choose_dialogue(1)
		check(game.pending_fish.is_empty(), "choice is locked during approach")
		view.update(view.APPROACH_TIME * 0.5)
		var midpoint: Vector3 = game.camera.global_position
		check(not rig.transform.is_equal_approx(home), "camera moves smoothly")
		if not vr:
			game.persistence_enabled = true
			check(game._save_system.autosave(), "save during camera movement")
			var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
			check(is_equal_approx(float(saved.desktop_view[1]), home.basis.get_euler().x), "save keeps the original camera pitch")
			game.persistence_enabled = false
		view.update(view.APPROACH_TIME)
		check(midpoint.distance_to(eye_start.lerp(game.camera.global_position, 0.5)) < 0.001, "eye travels straight")
		check(absf(game.camera.global_basis.x.y) < 0.001, "view finishes level")
		game._update_ui()
		check(view.show_choices() and is_equal_approx(game.box_lid.rotation.x, view.LID_ANGLE), "box opens before the choice")
		if vr:
			if "--capture" in OS.get_cmdline_user_args():
				await process_frame
				await RenderingServer.frame_post_draw
				var image_path := "user://catch_camera_review.png"
				var image_error := root.get_texture().get_image().save_png(image_path)
				print("CAPTURE: ", ProjectSettings.globalize_path(image_path), " result=", image_error)
			var screen_pose: Transform3D = game.vr_ui_screen.global_transform
			game._menu_system.open("pause")
			game._menu_system.close()
			check(game.vr_ui_screen.global_transform.is_equal_approx(screen_pose), "choice stays above the box after pausing")
		game._choose_dialogue(1)
		check(game.pending_fish.size() == 1 and view.phase == "resolve", "keeping starts the fish flight")
		view.update(view.RETURN_TIME)
		check(not view.active() and rig.transform.is_equal_approx(home), "camera returns after storing")
		check(is_equal_approx(game.box_lid.rotation.x, lid), "lid closes")
		game.current_fish = "Прудовая рыбка"
		game.current_type = "other"
		game.current_dialogue_id = "other"
		game.state = "dialogue"
		game._narrative_system.catch_fish()
		game._position_vr_ui()
		view.begin()
		view.update(view.APPROACH_TIME)
		game._choose_dialogue(0)
		check(game.state == "idle" and game.pending_fish.size() == 1, "release does not add a fish")
		view.update(view.RETURN_TIME)
		check(not view.active() and rig.transform.is_equal_approx(home), "camera returns after release")
		if vr:
			var hints = game.camera.get_node_or_null("ControllerHints")
			for key in {"hud_y":0.2,"hud_width":3.0,"hud_height":1.8}:
				check(game._tuning_system.set_remote_value(key, {"hud_y":0.2,"hud_width":3.0,"hud_height":1.8}[key]), "remote HUD adjustment")
			game._ui_system.update_camera_hud()
			check(hints.mesh.size.is_equal_approx(Vector2(3,1.8)) and is_equal_approx(hints.position.y,0.2), "live HUD size and offset")
			check(hints != null and hints.get_parent() == game.camera and hints.material_override.no_depth_test, "controller hints follow the XR camera without occlusion")
			game._show_message("Проверка подсказки", 3.0)
			game._update_ui()
			check(game._ui_system.camera_notice.visible and not game.info.visible, "notifications use the camera layer")
			game._menu_system.open("pause")
			check(not game._ui_system.camera_notice.visible, "notifications are hidden in the menu")
			game._menu_system.close()
		game.current_fish = "Ёрш Игла"
		game.current_type = "boss"
		game.current_dialogue_id = "boss_igla"
		game.state = "dialogue"
		game._narrative_system.catch_fish()
		view.begin()
		view.update(view.APPROACH_TIME)
		game._choose_dialogue(0)
		view.update(view.RETURN_TIME)
		check(game._narrative_system.promised_release and not game._narrative_system.node().text.is_empty(), "released boss retains its dialogue")
		game._update_ui()
		check(game.fish_display.visible and game.overlay.position.y < 80, "speech appears above the speaking fish")
		if vr and "--capture" in OS.get_cmdline_user_args():
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://speech_review.png")
		game._choose_dialogue(0)
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(game.save_path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path + suffix))
		game.queue_free()
		await process_frame
		if "--capture" in OS.get_cmdline_user_args():
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
	print("PASS: catch presentation" if failures == 0 else "FAIL: catch presentation")
	quit(1 if failures else 0)
