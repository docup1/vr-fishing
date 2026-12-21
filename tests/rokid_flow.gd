extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run_flow")

func check(value: bool, description: String) -> void:
	if not value:
		failures += 1
		push_error("FAILED: " + description)

func run_flow() -> void:
	var game = load("res://main.tscn").instantiate()
	game.persistence_enabled = false
	root.add_child(game)
	await process_frame
	check(game.rokid_mode and not game.vr_active, "Rokid mode uses desktop mechanics")
	check(game.find_child("PixelArtRenderer", true, false) == null and game.rokid_ui_viewport != null, "stereo mode owns rendering and UI")
	var stereo = game._rokid_system
	check(stereo.eye_cameras.size() == 2 and stereo.eye_viewports.size() == 2, "two stereo cameras exist")
	var sender := PacketPeerUDP.new()
	check(sender.set_dest_address("127.0.0.1", 4242) == OK, "tracker address is available")
	var packet := StreamPeerBuffer.new()
	packet.big_endian = false
	for value in [0.0, 0.0, 0.0, 10.0, 5.0, 0.0]:
		packet.put_double(value)
	sender.put_packet(packet.data_array)
	await process_frame
	check(stereo.tracking_available, "first tracker packet is received")
	check(stereo.raw_angles.is_equal_approx(stereo.neutral_angles), "first pose is centered")
	packet = StreamPeerBuffer.new()
	packet.big_endian = false
	for value in [0.0, 0.0, 0.0, 25.0, 15.0, 3.0]:
		packet.put_double(value)
	sender.put_packet(packet.data_array)
	await process_frame
	check(absf(game.camera.rotation.y - deg_to_rad(15.0)) < 0.01, "head yaw rotates the camera")
	check(absf(game.camera.rotation.x - deg_to_rad(10.0)) < 0.01, "head pitch rotates the camera")
	stereo.recenter()
	await process_frame
	check(absf(game.camera.rotation.y) < 0.01, "H recenter returns to neutral")
	var separation: float = stereo.eye_cameras[0].global_position.distance_to(stereo.eye_cameras[1].global_position)
	check(absf(separation - 0.064) < 0.001, "stereo camera separation is 64 mm")
	game.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
