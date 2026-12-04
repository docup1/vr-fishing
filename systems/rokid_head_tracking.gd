extends Node

# Monoscopic desktop camera driven by OpenTrack-compatible head pose packets.
# No stereo renderer or UI changes are needed for display glasses.
const TRACKER_PORT := 4242

var game: Node3D
var receiver := PacketPeerUDP.new()
var tracking_available := false
var raw_angles := Vector3.ZERO
var neutral_angles := Vector3.ZERO
var mouse_pitch := 0.0

func _init(owner: Node3D) -> void:
	game = owner

func _ready() -> void:
	process_priority = -10
	var bind_error := receiver.bind(TRACKER_PORT, "127.0.0.1")
	if bind_error != OK:
		push_warning("Rokid: UDP порт %d занят; поворот головы недоступен." % TRACKER_PORT)
	else:
		print("Rokid: ожидаю данные гироскопа на 127.0.0.1:%d" % TRACKER_PORT)

func _exit_tree() -> void:
	receiver.close()

func _process(_delta: float) -> void:
	_read_tracking()
	if tracking_available:
		var relative := raw_angles - neutral_angles
		game.camera.rotation = Vector3(
			clampf(mouse_pitch + deg_to_rad(relative.x), -1.4, 1.3),
			deg_to_rad(relative.y),
			deg_to_rad(relative.z)
		)
	else:
		game.camera.rotation.x = mouse_pitch

func _read_tracking() -> void:
	while receiver.get_available_packet_count() > 0:
		var packet := receiver.get_packet()
		if packet.size() != 48:
			continue
		var stream := StreamPeerBuffer.new()
		stream.big_endian = false
		stream.data_array = packet
		stream.seek(24)
		var yaw := stream.get_double()
		var pitch := stream.get_double()
		var roll := stream.get_double()
		if not is_finite(yaw) or not is_finite(pitch) or not is_finite(roll):
			continue
		if absf(yaw) > 3600.0 or absf(pitch) > 3600.0 or absf(roll) > 3600.0:
			continue
		raw_angles = Vector3(pitch, yaw, roll)
		if not tracking_available:
			neutral_angles = raw_angles
			tracking_available = true

func recenter() -> void:
	if tracking_available:
		neutral_angles = raw_angles

func add_mouse_pitch(amount: float) -> void:
	mouse_pitch = clampf(mouse_pitch + amount, -1.25, 1.1)
