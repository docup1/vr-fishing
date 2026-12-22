extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error("FAILED: " + message)
func run():
	var game = load("res://main.tscn").instantiate()
	game.vr_active = true
	game.save_path = "user://model_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.left_handed = false
	game._settings_system.apply()
	game.tuning = game.tuning_defaults.duplicate()
	game._apply_tuning_geometry()
	var hull = game.boat_hull.get_node("DesignerBoat") as Node3D
	check((hull.basis * Vector3.RIGHT).normalized().dot(Vector3.BACK) > 0.99, "model bow follows boat +Z")
	var house = game.get_node_or_null("Designer_house") as Node3D
	var bed = game.get_node_or_null("Designer_bed") as Node3D
	var chair = game.get_node_or_null("Designer_chair") as Node3D
	var mount = game.get_node_or_null("Designer_chuchelnizy") as Node3D
	check(house != null and bed != null and chair != null and mount != null, "all house assets are placed")
	var multipart = game._world_system._mesh_from_asset("res://tests/fixtures/multipart_model.tscn")
	var multipart_bounds: AABB = game._world_system._asset_bounds(multipart)
	check(is_equal_approx(multipart_bounds.position.x, -0.5) and is_equal_approx(multipart_bounds.size.x, 3.0), "asset wrapper preserves every mesh and their relative placement")
	multipart.free()
	var house_size: Vector3 = game._world_system._asset_bounds(house).size
	check(house.scale.is_equal_approx(Vector3.ONE) and house_size.distance_to(Vector3(7.172,7.101,5.367)) < 0.02, "native FBX cabin proportions")
	await physics_frame
	var chair_ray = PhysicsRayQueryParameters3D.create(Vector3(-0.5, 0.9, 21.2), Vector3(-1.1, 0.9, 21.2), 1)
	var chair_hit = game.get_world_3d().direct_space_state.intersect_ray(chair_ray)
	check(not chair_hit.is_empty() and chair_hit.collider.name == "ChairCollider", "designer chair blocks the player")
	check(game.box_lid != null and game.catch_box.get_parent() == game.boat_hull, "animated catch box attached to boat")
	game.riding = true
	var lid: MeshInstance3D = game.box_lid
	var hinge_position: Vector3 = lid.position
	var lid_edge = Vector3(0, 0, lid.get_aabb().end.z)
	var closed_edge: Vector3 = lid.transform * lid_edge
	game._toggle_catch_box()
	await create_timer(0.5).timeout
	var open_edge: Vector3 = lid.transform * lid_edge
	check(lid.position.is_equal_approx(hinge_position) and open_edge.y > closed_edge.y + 0.2, "box lid opens upward around the model hinge")
	game._toggle_catch_box()
	await create_timer(0.5).timeout
	check(absf(lid.rotation.x) < 0.01 and lid.position.is_equal_approx(hinge_position), "box lid returns to its closed position")
	for name in ["LeftOar", "RightOar"]:
		var pivot = game.boat_hull.get_node(name) as Node3D
		var handle = pivot.get_node("GripPoint") as Marker3D
		var blade = pivot.get_node("BladeTip") as Marker3D
		check(handle.position.y > 0.3 and blade.position.y <= -1.0, name + " handle and blade on opposite sides of fulcrum")
		var mesh = pivot.get_node("PaddleVisual").get_child(0) as Node3D
		check((mesh.basis * Vector3.RIGHT).normalized().dot(Vector3.DOWN) > 0.99, name + " blade points outward")
		var paddle_bounds: AABB = game._world_system._asset_bounds(pivot.get_node("PaddleVisual"))
		check(absf(paddle_bounds.position.y - blade.position.y) < 0.03, name + " water contact marker matches visible blade tip")
		check(handle.position.y >= paddle_bounds.position.y and handle.position.y <= paddle_bounds.end.y, name + " grab marker lies on visible handle")
	check(game.rod_tip.position.z < -1.5 and (game.rod.get_child(0).basis * Vector3.RIGHT).normalized().dot(Vector3.FORWARD) > 0.99, "rod tip matches forward rod model")
	var rod_bounds: AABB = game._world_system._asset_bounds(game.rod.get_child(0))
	check(absf(rod_bounds.position.z - game.rod_tip.position.z) < 0.03, "fishing line begins at visible rod tip")
	check(rod_bounds.has_point(game.reel_crank.position), "reel interaction is next to visible reel")
	game.tuning.grip_length = 1.0
	game.tuning.blade_length = 1.7
	game._apply_tuning_geometry()
	var adjusted_oar = game.boat_hull.get_node("LeftOar")
	var rest_basis: Basis = adjusted_oar.basis
	adjusted_oar.rotate_y(0.65)
	game._apply_tuning_geometry()
	check(adjusted_oar.basis.is_equal_approx(rest_basis), "profile restores exact rest angle after a sweep")
	var adjusted_bounds: AABB = game._world_system._asset_bounds(adjusted_oar.get_node("PaddleVisual"))
	check(absf(adjusted_bounds.position.y - adjusted_oar.get_node("BladeTip").position.y) < 0.03, "adjusted blade marker stays at model tip")
	check(game.hand_visuals.size() == 2 and is_instance_valid(game.watch_label), "both hands and watch are present")
	var right_hand = game.hand_visuals[1]
	check(right_hand.get_node_or_null("AnimationTree") != null and right_hand.get_parent() == game.right_controller, "right glove has finger animation and follows controller")
	right_hand.force_grip_trigger(0.7, 0.3)
	var finger_tree = right_hand.get_node("AnimationTree") as AnimationTree
	check(is_equal_approx(finger_tree.get("parameters/Grip/blend_amount"), 0.7) and is_equal_approx(finger_tree.get("parameters/Trigger/blend_amount"), 0.3), "grip and trigger animate separate fingers")
	right_hand.force_grip_trigger()
	game.left_handed = true
	game._settings_system.apply()
	check(game.rod.get_parent() == game.boat_hull and game.rod.position.x > 0.0, "left-handed option places rod on left side of boat")
	game.left_handed = false
	game._settings_system.apply()
	check(game.rod.get_parent() == game.boat_hull and game.rod.position.x < 0.0, "right-handed option places rod on right side of boat")
	game._save_system.reset()
	game.queue_free()
	print("PASS: model orientation and dimensions" if failures == 0 else "FAIL: model orientation and dimensions")
	quit(1 if failures else 0)
