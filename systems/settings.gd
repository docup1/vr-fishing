extends RefCounted
const PATH := "user://player_settings.json"
var game
var path := PATH
func _init(owner): game = owner
func load_settings():
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			game.left_handed = bool(data.get("left_handed", false))
			game.ui_distance = clampf(float(data.get("ui_distance", 2.0)), 1.2, 3.0)
			game.user_haptic_scale = clampf(float(data.get("haptics", 1.0)), 0.0, 1.0)
			game.user_volume = clampf(float(data.get("volume", 1.0)), 0.0, 1.0)
			game.user_reel_assist = bool(data.get("reel_assist", false))
	apply()
func save_settings():
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file: file.store_string(JSON.stringify({"ui_distance": game.ui_distance, "haptics": game.user_haptic_scale, "volume": game.user_volume, "left_handed": game.left_handed, "reel_assist": game.user_reel_assist}))
	apply()
func apply():
	var bus = AudioServer.get_bus_index("Master")
	if bus >= 0: AudioServer.set_bus_volume_linear(bus, game.user_volume)
	if game.vr_active and not game.rod_dropped and is_instance_valid(game.rod):
		var controller = game.left_controller if game.left_handed else game.right_controller
		if game.rod.get_parent() != controller:
			game.rod.reparent(controller, false)
			game._vr_fishing_system.reset()
	game._position_vr_ui()
