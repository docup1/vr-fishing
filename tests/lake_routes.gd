extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://route_test_%d.json" % Time.get_ticks_usec()
	var authored = game.get_node("Habitats/moon/FishingCenter")
	authored.position.x += 0.25
	var expected = game.get_node("Habitats/moon").transform * authored.position
	root.add_child(game)
	await process_frame
	var targets = [game.world_definition.rescue_location]
	for zone in game.ZONES:
		targets.append(zone.center)
	if not targets.has(Vector2(expected.x, expected.z)) or targets.size() != 7:
		push_error("FishingCenter edit lost during startup")
		quit(1)
		return
	var origin = Vector2i(roundi(game.BOAT_MOORING.x), roundi(game.BOAT_MOORING.z))
	var queue = [origin]
	var visited = {origin:true}
	var cursor := 0
	while cursor < queue.size():
		var cell: Vector2i = queue[cursor]
		cursor += 1
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + direction
			if visited.has(next): continue
			var open: bool = not game._boat_blocked(Vector2(next))
			visited[next] = open
			if open: queue.append(next)
	var failed := false
	for point in targets:
		if not visited.get(Vector2i(point.round()), false) or not game._shore_system.is_fishable_water(Vector3(point.x,0,point.y)):
			push_error("Unreachable fishing target %s" % point)
			failed = true
	if not failed: print("PASS: edited marker, six fishing grounds and rescue reachable on 1m grid")
	game.queue_free()
	quit(1 if failed else 0)
