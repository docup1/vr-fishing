extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + description)

func request(method: String, path: String, body := "") -> String:
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host("127.0.0.1", 8765) != OK: return ""
	for i in 120:
		peer.poll()
		if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED: break
		await process_frame
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED: return ""
	var header := "%s %s HTTP/1.1\r\nHost: 127.0.0.1:8765\r\nConnection: close\r\n" % [method, path]
	if method == "POST": header += "Content-Type: application/json\r\nContent-Length: %d\r\n" % body.to_utf8_buffer().size()
	peer.put_data((header + "\r\n" + body).to_utf8_buffer())
	var response := ""
	for i in 120:
		await process_frame
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED: break
		var available := peer.get_available_bytes()
		if available > 0: response += peer.get_utf8_string(available)
	peer.disconnect_from_host()
	return response

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.save_path = "user://remote_tuning_test_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	check(game._remote_tuning != null, "debug VR game starts the PC tuning bridge")
	var page: String = await request("GET", "/")
	check(page.begins_with("HTTP/1.1 200") and page.contains("Настройка VR-физики"), "browser panel is served")
	var state: String = await request("GET", "/api/state")
	var data: Variant = JSON.parse_string(state.substr(state.find("\r\n\r\n") + 4))
	check(data is Dictionary and data.schema.has("oar_height"), "schema and live values are available")
	game.vr_holding_oar = [true, true]
	var changed: String = await request("POST", "/api/set", '{"key":"oar_height","value":0.6}')
	check(changed.begins_with("HTTP/1.1 200") and is_equal_approx(game.tuning.oar_height, 0.6), "PC slider changes live game state")
	check(is_equal_approx(game.boat_hull.get_node("LeftOar").position.y, 0.6), "oar geometry updates even while both hands hold it")
	var direction: String = await request("POST", "/api/set", '{"key":"stroke_direction","value":1}')
	check(direction.begins_with("HTTP/1.1 200") and game.tuning.stroke_direction == 1.0, "PC panel reverses rowing direction without restarting VR")
	var invalid: String = await request("POST", "/api/set", '{"key":"unknown","value":3}')
	check(invalid.begins_with("HTTP/1.1 400") and is_equal_approx(game.tuning.oar_height, 0.6), "invalid control cannot alter tuning")
	game._save_system.reset()
	game.queue_free()
	print("PASS: PC panel changes running VR physics" if failures == 0 else "FAIL: PC tuning bridge")
	quit(0 if failures == 0 else 1)
