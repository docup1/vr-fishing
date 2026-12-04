extends Node

# Stereo desktop mode for HDMI/USB-C display glasses. Head pose is supplied by
# an external tracker through OpenTrack's six-double UDP protocol.
const TRACKER_PORT := 4242
const EYE_SEPARATION := 0.064
const EYE_SIZE := Vector2i(1280, 720)

var game: Node3D
var receiver := PacketPeerUDP.new()
var tracking_available := false
var raw_angles := Vector3.ZERO
var neutral_angles := Vector3.ZERO
var mouse_pitch := 0.0
var eye_cameras: Array[Camera3D] = []
var eye_viewports: Array[SubViewport] = []
var last_packet_ms := 0

func _init(owner: Node3D) -> void:
	game = owner

func _ready() -> void:
	process_priority = 10
	var bind_error := receiver.bind(TRACKER_PORT, "127.0.0.1")
	if bind_error != OK:
		push_warning("Rokid: UDP порт %d занят; поворот головы недоступен." % TRACKER_PORT)
	else:
		print("Rokid: ожидаю OpenTrack UDP на 127.0.0.1:%d" % TRACKER_PORT)
	_build_stereo()
	if DisplayServer.get_name() != "headless":
		var width := 3840 if "--rokid-full-sbs" in OS.get_cmdline_user_args() else 1920
		DisplayServer.window_set_size(Vector2i(width, 1080))

func _exit_tree() -> void:
	receiver.close()

func _input(event: InputEvent) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouse:
		var mapped := event.duplicate() as InputEventMouse
		var window_size := game.get_viewport().get_visible_rect().size
		if window_size.x <= 0.0 or window_size.y <= 0.0:
			return
		var eye_width := window_size.x * 0.5
		mapped.position = Vector2(fposmod(event.position.x, eye_width) / eye_width * EYE_SIZE.x, event.position.y / window_size.y * EYE_SIZE.y)
		mapped.global_position = mapped.position
		game.rokid_ui_viewport.push_input(mapped, true)

func _build_stereo() -> void:
	var composite_layer := CanvasLayer.new()
	composite_layer.layer = 1
	add_child(composite_layer)
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_layer.add_child(screen)
	for index in range(2):
		var viewport := SubViewport.new()
		viewport.name = "LeftEye" if index == 0 else "RightEye"
		viewport.size = EYE_SIZE
		viewport.world_3d = game.get_world_3d()
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		eye_viewports.append(viewport)
		var eye_camera := Camera3D.new()
		eye_camera.current = true
		viewport.add_child(eye_camera)
		eye_cameras.append(eye_camera)
		var half := Control.new()
		half.anchor_left = float(index) * 0.5
		half.anchor_right = float(index + 1) * 0.5
		half.anchor_bottom = 1.0
		half.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(half)
		var world_image := TextureRect.new()
		world_image.texture = viewport.get_texture()
		world_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		world_image.stretch_mode = TextureRect.STRETCH_SCALE
		world_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		world_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		half.add_child(world_image)
		var ui_image := TextureRect.new()
		ui_image.texture = game.rokid_ui_viewport.get_texture()
		ui_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ui_image.stretch_mode = TextureRect.STRETCH_SCALE
		ui_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		half.add_child(ui_image)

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
	for index in range(2):
		var eye := eye_cameras[index]
		eye.global_transform = game.camera.global_transform
		eye.global_position += game.camera.global_basis.x * (EYE_SEPARATION * (-0.5 if index == 0 else 0.5))
		eye.fov = game.camera.fov
		eye.near = game.camera.near
		eye.far = game.camera.far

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
		last_packet_ms = Time.get_ticks_msec()
		if not tracking_available:
			neutral_angles = raw_angles
			tracking_available = true

func recenter() -> void:
	if tracking_available:
		neutral_angles = raw_angles

func add_mouse_pitch(amount: float) -> void:
	mouse_pitch = clampf(mouse_pitch + amount, -1.25, 1.1)
