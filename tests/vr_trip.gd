extends SceneTree

var game
func _initialize():
	call_deferred("run")

func key(code: Key, down: bool):
	if Input.is_key_pressed(code) == down: return
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key):
	key(code,true)
	key(code,false)

func tick(count := 1):
	for i in count: game._session_system.update(0.05)

func fail(stage: String):
	push_error("%s state=%s player=%s boat=%s progress=%s" % [stage,game.state,game.player.position,game.boat.position,game.progress])
	quit(1)

func run():
	game = load("res://main.tscn").instantiate()
	game.save_path = "user://trip_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	key(KEY_W,true)
	for i in 420:
		await physics_frame
		if game.player.position.z < 5: break
	key(KEY_W,false)
	tap(KEY_X)
	if not game.riding: return fail("board")
	tick(3)
	tap(KEY_5)
	tap(KEY_6)
	if not (game.vr_holding_oar[0] and game.vr_holding_oar[1]): return fail("oars")
	key(KEY_K,true)
	key(KEY_DOWN,true)
	tick(3)
	key(KEY_K,false)
	key(KEY_DOWN,false)
	if game.boat_velocity.z >= 0: return fail("row")
	tap(KEY_5)
	tap(KEY_6)
	key(KEY_R,true)
	tick()
	tap(KEY_6)
	key(KEY_R,false)
	if game.vr_rod_hand != 1: return fail("rod")
	tick(3)
	key(KEY_UP,true)
	key(KEY_SPACE,true)
	tick(3)
	if game.state != "idle": return fail("early cast")
	key(KEY_SPACE,false)
	tick()
	key(KEY_UP,false)
	tick(18)
	if game.state != "waiting": return fail("cast")
	for i in 150:
		tick()
		if game.state == "bite": break
	tick()
	key(KEY_5,true)
	if game.state != "reeling": return fail("hook")
	var ring := [[KEY_L],[KEY_L,KEY_I],[KEY_I],[KEY_I,KEY_J],[KEY_J],[KEY_J,KEY_K],[KEY_K],[KEY_K,KEY_L]]
	for i in 360:
		var dx: float = game.fish_offset.x - game.aim_destination.x
		key(KEY_LEFT,dx < -0.2)
		key(KEY_RIGHT,dx > 0.2)
		for code in [KEY_L,KEY_I,KEY_J,KEY_K]: key(code,ring[i%8].has(code))
		tick()
		if game.state != "reeling": break
	for code in [KEY_LEFT,KEY_RIGHT,KEY_L,KEY_I,KEY_J,KEY_K,KEY_5]: key(code,false)
	if game.state != "dialogue": return fail("reel")
	tap(KEY_2)
	if game.pending_fish.size() != 1: return fail("store")
	tap(KEY_X)
	if game.riding or game.stored_fish.size() != 1: return fail("deliver")
	game._save_system.reset()
	print("PASS: VR simulator from cabin to dock, rowing, casting, winding, delivery")
	# The dummy mixer drains stopped WAV voices on its own thread.
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in game.find_children("*", kind, true, false): player.stop()
	await create_timer(0.15, true, false, true).timeout
	game.queue_free()
	quit()
