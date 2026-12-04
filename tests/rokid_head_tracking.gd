extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run_checks")

func check(value: bool, description: String) -> void:
	if not value:
		failures += 1
		push_error("FAILED: " + description)

func run_checks() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	check(game.rokid_mode and not game.vr_active, "head tracking uses desktop controls")
	check(game.pixel_renderer != null and game.vr_ui_viewport == null, "screen stays mono with original UI")
	var tracker = game._rokid_tracking
	var sender := PacketPeerUDP.new()
	check(sender.set_dest_address("127.0.0.1", 4242) == OK, "tracker address is available")
	var packet := StreamPeerBuffer.new()
	packet.big_endian = false
	for value in [0.0, 0.0, 0.0, 10.0, 5.0, 0.0]:
		packet.put_double(value)
	sender.put_packet(packet.data_array)
	await process_frame
	check(tracker.tracking_available and tracker.raw_angles.is_equal_approx(tracker.neutral_angles), "first pose is centered")
	packet = StreamPeerBuffer.new()
	packet.big_endian = false
	for value in [0.0, 0.0, 0.0, 25.0, 15.0, 3.0]:
		packet.put_double(value)
	sender.put_packet(packet.data_array)
	await process_frame
	check(absf(game.camera.rotation.y - deg_to_rad(15.0)) < 0.01, "gyro yaw moves camera")
	check(absf(game.camera.rotation.x - deg_to_rad(10.0)) < 0.01, "gyro pitch moves camera")
	check(game.pixel_camera.global_basis.z.distance_to(game.camera.global_basis.z) < 0.01, "pixel renderer follows tracked camera")
	tracker.recenter()
	await process_frame
	check(absf(game.camera.rotation.y) < 0.01, "recenter returns gaze to neutral")
	game.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
