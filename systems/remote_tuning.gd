extends Node

# Debug-only HTTP bridge. ADB forwards the PC's localhost port to the same
# localhost port inside the headset; nothing listens on the headset's Wi-Fi.
const PORT := 8765
const MAX_REQUEST_BYTES := 8192
const MAX_CLIENTS := 8
const CLIENT_TIMEOUT_MS := 5000

var game
var server := TCPServer.new()
var clients: Array[Dictionary] = []

func _init(owner):
	game = owner

func _ready() -> void:
	var error := server.listen(PORT, "127.0.0.1")
	if error != OK:
		push_warning("VR tuning bridge could not listen on localhost:%d (%s)" % [PORT, error_string(error)])
	else:
		print("VR tuning: http://127.0.0.1:%d/" % PORT)

func _exit_tree() -> void:
	for client in clients:
		(client.peer as StreamPeerTCP).disconnect_from_host()
	clients.clear()
	server.stop()

func _process(_delta: float) -> void:
	if not server.is_listening(): return
	while server.is_connection_available():
		var peer := server.take_connection()
		if clients.size() >= MAX_CLIENTS:
			peer.disconnect_from_host()
		else:
			clients.append({"peer": peer, "data": "", "started": Time.get_ticks_msec()})
	for index in range(clients.size() - 1, -1, -1):
		var client: Dictionary = clients[index]
		var peer: StreamPeerTCP = client.peer
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - int(client.started) > CLIENT_TIMEOUT_MS:
			peer.disconnect_from_host()
			clients.remove_at(index)
			continue
		var available := peer.get_available_bytes()
		if available > 0:
			client.data += peer.get_utf8_string(mini(available, MAX_REQUEST_BYTES))
		if client.data.length() > MAX_REQUEST_BYTES:
			_reply(peer, 413, "text/plain", "Request too large")
			clients.remove_at(index)
			continue
		if _request_complete(client.data):
			_serve(peer, client.data)
			clients.remove_at(index)

func _request_complete(data: String) -> bool:
	var split := data.find("\r\n\r\n")
	if split < 0: return false
	var header := data.substr(0, split).to_lower()
	var content_length := 0
	for line in header.split("\r\n"):
		if line.begins_with("content-length:"):
			content_length = int(line.substr(15).strip_edges())
	return data.substr(split + 4).to_utf8_buffer().size() >= content_length

func _serve(peer: StreamPeerTCP, request: String) -> void:
	var split := request.find("\r\n\r\n")
	var header := request.substr(0, split)
	var first := header.get_slice("\r\n", 0).split(" ")
	if first.size() < 2:
		_reply(peer, 400, "text/plain", "Bad request")
		return
	var host_ok := false
	var json_type := false
	for line in header.split("\r\n"):
		var lower := line.to_lower()
		if lower.begins_with("host:"):
			var host := lower.substr(5).strip_edges()
			host_ok = host == "127.0.0.1:%d" % PORT or host == "localhost:%d" % PORT
		if lower.begins_with("content-type:"):
			json_type = lower.contains("application/json")
	if not host_ok:
		_reply(peer, 403, "text/plain", "Localhost only")
		return
	var method: String = first[0]
	var route: String = first[1]
	if method == "GET" and route == "/":
		_reply(peer, 200, "text/html; charset=utf-8", FileAccess.get_file_as_string("res://tools/vr_tuning.html"))
	elif method == "GET" and route == "/api/state":
		_json(peer, 200, _state())
	elif method == "POST" and route in ["/api/set", "/api/action"] and json_type:
		var body: Variant = JSON.parse_string(request.substr(split + 4))
		if not body is Dictionary:
			_json(peer, 400, {"error": "Invalid JSON"})
		elif route == "/api/set":
			if game._tuning_system.set_remote_value(str(body.get("key", "")), body.get("value")):
				_json(peer, 200, _state())
			else:
				_json(peer, 400, {"error": "Unknown key or invalid value"})
		else:
			var action: String = str(body.get("action", ""))
			match action:
				"save": game._tuning_system.save_profile()
				"reset":
					game._tuning_system._reset_defaults()
					game._tuning_system.apply_geometry()
					game.tuning_geometry_pending = false
				"next_profile":
					game._tuning_system.next_profile()
					game._tuning_system.apply_geometry()
					game.tuning_geometry_pending = false
				_:
					_json(peer, 400, {"error": "Unknown action"})
					return
			_json(peer, 200, _state())
	else:
		_reply(peer, 404, "text/plain", "Not found")

func _state() -> Dictionary:
	var schema := {}
	for key in game._tuning_system.SCHEMA:
		var entry: Array = game._tuning_system.SCHEMA[key]
		schema[key] = {"label": entry[0], "min": entry[1], "max": entry[2], "step": entry[3]}
	return {
		"schema": schema,
		"values": game.tuning.duplicate(),
		"profile": game.tuning_profile,
		"profile_name": game._tuning_system.PROFILE_NAMES[game.tuning_profile],
		"feedback": game.tuning_feedback,
		"riding": game.riding,
		"speed": game.boat_velocity.length(),
		"force": game.vr_oar_force.duplicate(),
		"depth": game.vr_oar_depth.duplicate(),
		"holding": game.vr_holding_oar.duplicate(),
		"geometry_pending": game.tuning_geometry_pending,
	}

func _json(peer: StreamPeerTCP, status: int, value: Dictionary) -> void:
	_reply(peer, status, "application/json; charset=utf-8", JSON.stringify(value))

func _reply(peer: StreamPeerTCP, status: int, content_type: String, body: String) -> void:
	var payload := body.to_utf8_buffer()
	var reason := "OK" if status == 200 else "Error"
	var header := "HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n" % [status, reason, content_type, payload.size()]
	peer.put_data(header.to_utf8_buffer())
	peer.put_data(payload)
	peer.disconnect_from_host()
