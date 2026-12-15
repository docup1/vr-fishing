extends Node3D

# Shared session state and entry points for the gameplay systems.
@export var world_layout: PackedScene = preload("res://scenes/world/prototype_world.tscn")
var camera: Camera3D
var left_handed := false
var ui_distance := 2.0
var user_haptic_scale := 1.0
var user_volume := 1.0
var user_reel_assist := false
var vr_active := false
var rod_mode := false
var rod_dropped := false
var vr_rod_hand := -1
var vr_reel_active := false
var vr_reel_rate := 0.0
var cast_direction_override := Vector3.ZERO
var cast_distance_override := 0.0
var vr_ballistic_cast := false
var vr_cast_velocity := Vector3.ZERO
var vr_simulator := false
var rokid_mode := false
var rokid_ui_viewport: SubViewport
var _rokid_system: Node
var sim_grips := [false, false]
var sim_joy_id := -1
var sim_hand_offsets := [Vector3.ZERO, Vector3.ZERO]
var sim_hand_base := [Vector3.ZERO, Vector3.ZERO]
var sim_hand_grabbed := [false, false]
var xr_origin: XROrigin3D
var left_controller: XRController3D
var right_controller: XRController3D
var vr_hand_anchors: Array[CharacterBody3D] = []
var hand_visuals: Array[Node3D] = []
var oar_auto_grab := [false, false]
var vr_ui_viewport: SubViewport
var vr_ui_screen: MeshInstance3D
var vr_trigger_pressed := false
var watch_trigger_pressed := false
var vr_row_previous := [Vector3.ZERO, Vector3.ZERO]
var vr_row_tracking := [false, false]
var vr_row_strength := 0.0
var vr_oar_force := [0.0, 0.0]
var vr_oar_filtered := [0.0, 0.0]
var vr_oar_depth := [0.0, 0.0]
var vr_oar_tracked := [false, false]
var boat_yaw_velocity := 0.0
var vr_holding_oar := [false, false]
var vr_reel_grip := false
var vr_menu_pose := Transform3D.IDENTITY
var vr_haptic_cooldown := [0.0, 0.0]
const VR_OAR_GRAB_RADIUS := 0.65
const VR_TURN_SPEED := 2.6 # radians per second at full stick deflection
const VR_TRIGGER_PRESS := 0.55
const VR_TRIGGER_RELEASE := 0.35
var catch_box: Node3D
var box_lid: Node3D
var box_tween: Tween
var box_open := false
var box_page := 0
var sleep_open := false
var wake_hour := 8
var watch_label: Label3D
var sleep_panel: Label
var box_panel: Label
var boat: Node3D
var boat_hull: Node3D
var boat_wake: Node3D
var player: CharacterBody3D
var boat_blocker: StaticBody3D
var rod: Node3D
var fish_model: Node3D
var boss_model: Node3D
var rescue_cage: Node3D
var rescue_blessing_light: OmniLight3D
var rescue_blessing_tween: Tween
var sunlight: DirectionalLight3D
var home_light: OmniLight3D
var beacon_lights: Array[OmniLight3D] = []
var dobriki_beacon: Node3D
var dobriki_light: OmniLight3D
var scene_environment: Environment
var scene_sky: Sky
var day_sky_material: Material
var night_sky_material: Material
var pixel_renderer: Control
var pixel_camera: Camera3D
var rod_tip: Node3D
var reel_crank: Node3D
var reeds: Array[Node3D] = []
var water_material: ShaderMaterial
var water_time := 0.0
var boat_velocity := Vector3.ZERO
var vr_boat_head_offset := Vector3.ZERO
var vr_boat_head_height := 0.0
var vr_boat_last_yaw := 0.0
var oar_water_fx: Array[Node3D] = []
var player_velocity := Vector3.ZERO
var bobber: Node3D
var fishing_center := Vector3.ZERO
var fishing_right := Vector3.RIGHT
var fishing_forward := Vector3.FORWARD
var fishing_aim := Vector2.ZERO
var aim_destination := Vector2.ZERO
var fish_offset := Vector2.ZERO
var fish_velocity := Vector2.ZERO
var cast_elapsed := 0.0
var cast_start := Vector3.ZERO
const CAST_DURATION := 0.9
var holding_zone: Node3D
var vr_progress_segments: Array[MeshInstance3D] = []
var fish_wake: Node3D
var swimming_fish: Node3D
var fishing_line: MeshInstance3D
var line_segments: Array[MeshInstance3D] = []
var zone_material: StandardMaterial3D
var zone_ring_material: StandardMaterial3D
var fish_display: Node3D
var hud: Label
var hud_title: Label
var prompt: Label
var info: Label
var overlay: Label
var overlay_background: Panel
var dialogue_buttons: Array[Button] = []
var hud_background: Panel
var prompt_background: Panel
var info_background: Panel
var progress_title: Label
var ui_root: Control
var map_background: Panel
var map_title: Label
var map_legend: Label
var map_footer: Label
var map_image: TextureRect
var map_marker: Control
var map_viewport: SubViewport
var map_camera: Camera3D
var bar: ProgressBar
var riding := false
var state := "idle"
var clock_minutes := 8.0 * 60.0
var energy := 100.0
var wait_seconds := 0.0
var bite_seconds := 0.0
var progress := 0.0
var line_tension := 0.0
var fish_time := 0.0
const ZONE_RADIUS := 0.85
const FISHING_RANGE := 2.2
var current_dialogue_id := ""
var current_fish := ""
var current_type := ""
var known_story := false
var caught_boss := false
var boss_in_box := false
var caught_other := 0
var attempts := 0
var message := ""
var message_time := 0.0
var book_open := false
var book_page := 0
var map_open := false
var map_page := 0
var campfire: Node3D
var collection_root: Node3D
var stored_fish: Array = []
var pending_fish: Array = []
var story_zones: Dictionary = {}
var story_flags: Dictionary = {}
var journal_entries: Array = []
var journal_entry_ids: Dictionary = {}
var map_hints: Array = []
var caught_bosses: Dictionary = {}
var current_zone := 0
var ZONES: Array[Dictionary] = []
var world_definition: Node3D
const SAVE_PATH := "user://fishing_save.json"
var save_path := SAVE_PATH
var persistence_enabled := true
var BOAT_MOORING := Vector3(0, 0, 1.8)

var tuning := {}
var tuning_defaults := {}
var tuning_open := false
var tuning_index := 0
var tuning_profile := 0
var tuning_feedback := ""
var tuning_geometry_pending := false
var tuning_panel: Label
var _menu_system
var _session_system
var _tuning_system
var _remote_tuning: Node
var _interaction_ui
var _settings_system
var _narrative_system
var _vr_fishing_system
var _shore_system
var _world_system
var _vr_system
var _boat_system
var _fishing_system
var _ui_system
var _save_system
var _audio_system

func _ready() -> void:
	_world_system = preload("res://systems/world.gd").new(self)
	_audio_system = preload("res://systems/audio.gd").new(self)
	_vr_system = preload("res://systems/vr.gd").new(self)
	_vr_fishing_system = preload("res://systems/vr_fishing.gd").new(self)
	_boat_system = preload("res://systems/boat.gd").new(self)
	_fishing_system = preload("res://systems/fishing.gd").new(self)
	_narrative_system = preload("res://systems/narrative.gd").new(self)
	_ui_system = preload("res://systems/ui.gd").new(self)
	_interaction_ui = preload("res://systems/interaction_ui.gd").new(self)
	_save_system = preload("res://systems/save.gd").new(self)
	_menu_system = preload("res://systems/menu.gd").new(self)
	_session_system = preload("res://systems/session.gd").new(self)
	_tuning_system = preload("res://systems/tuning.gd").new(self)
	_settings_system = preload("res://systems/settings.gd").new(self)
	_shore_system = preload("res://systems/shore.gd").new(self)
	vr_simulator = "--simulate-vr" in OS.get_cmdline_user_args()
	rokid_mode = "--rokid" in OS.get_cmdline_user_args()
	if vr_simulator:
		vr_active = true
		if save_path == SAVE_PATH: save_path = "user://simulator_save.json"
	elif not rokid_mode:
		_init_vr()
	_build_world()
	_boat_system.align_land_view()
	if vr_active:
		_apply_vr_texture_filter(self)
	elif not rokid_mode:
		_setup_pixel_renderer()
	_build_ui()
	if rokid_mode:
		_rokid_system = preload("res://systems/rokid_mode.gd").new(self)
		add_child(_rokid_system)
	_tuning_system.initialize()
	_setup_tuning_panel()
	if OS.is_debug_build() and vr_active:
		_remote_tuning = preload("res://systems/remote_tuning.gd").new(self)
		add_child(_remote_tuning)
	_setup_box_panel()
	_setup_sleep_panel()
	_settings_system.load_settings()
	_update_ui()
	_menu_system.build()
	get_viewport().size_changed.connect(_ui_system.layout_modals)
	_ui_system.layout_modals()
	if DisplayServer.get_name() == "headless":
		_load_game()
	elif get_tree().root.has_meta("start_new_game"):
		get_tree().root.remove_meta("start_new_game")
	else:
		_menu_system.show_main()
	_refresh_collection()
	if (not vr_active or vr_simulator) and not _menu_system.root.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_show_message("Осмотрись в доме. X — действие, Y — карта." if vr_active else "Осмотрись в доме. Таб — книга, E — взаимодействие.", 8.0)

func _init_vr() -> void:
	_vr_system._init_vr()

func _build_world() -> void:
	_world_system._build_world()

func _make_controller(tracker_path: String) -> XRController3D:
	return _vr_system._make_controller(tracker_path)

func _on_vr_left_button(action: String) -> void:
	_vr_system._on_vr_left_button(action)

func _on_vr_right_button(action: String) -> void:
	_vr_system._on_vr_right_button(action)

func _on_vr_hand_released(action: String, index: int) -> void:
	if action == "primary_click" and vr_reel_grip and vr_rod_hand != index:
		vr_reel_grip = false
		if state == "reeling" and not _menu_system.root.visible: _end_attempt("Катушка отпущена. Рыба сорвалась.")

func _update_vr_input(delta: float) -> void:
	_vr_system._update_vr_input(delta)

func _update_vr_trigger(value: float) -> void:
	_vr_system._update_vr_trigger(value)

func _row_hand_strength(index: int, local_position: Vector3, gripping: bool, delta: float) -> float:
	return _vr_system._row_hand_strength(index, local_position, gripping, delta)

func _update_vr_rowing(delta: float) -> void:
	_vr_system._update_vr_rowing(delta)

func _oar_water_force(hand_force: float, depth: float, gripping: bool) -> float:
	return _vr_system._oar_water_force(hand_force, depth, gripping)

func _update_oar_grab(index: int, hand_position: Vector3, pressed: bool, can_row: bool) -> bool:
	return _vr_system._update_oar_grab(index, hand_position, pressed, can_row)

func _update_simulated_hands(delta: float) -> void:
	_vr_system._update_simulated_hands(delta)

func _turn_vr(axis: float, delta: float) -> void:
	_vr_system._turn_vr(axis, delta)

func _movement_input() -> Vector2:
	return _vr_system._movement_input()

func _movement_direction(v: Vector2) -> Vector3:
	return _vr_system._movement_direction(v)

func _apply_vr_texture_filter(node: Node) -> void:
	_world_system._apply_vr_texture_filter(node)

func _setup_pixel_renderer() -> void:
	_world_system._setup_pixel_renderer()

func _refresh_collection() -> void:
	_world_system._refresh_collection()

func _water_height(x: float, z: float) -> float:
	return _world_system._water_height(x, z)

func _set_line_visible(value: bool) -> void:
	_world_system._set_line_visible(value)

func _build_ui() -> void:
	_ui_system._build_ui()

func _position_vr_ui() -> void:
	_interaction_ui.position_vr_ui()

func _setup_sleep_panel() -> void:
	_interaction_ui.setup_sleep_panel()

func _show_sleep() -> void:
	_interaction_ui.show_sleep()

func _update_sleep_panel() -> void:
	_interaction_ui.update_sleep_panel()

func _sleep_confirm() -> void:
	_interaction_ui.sleep_confirm()

func _setup_box_panel() -> void:
	_interaction_ui.setup_box_panel()

func _toggle_catch_box() -> void:
	_interaction_ui.toggle_catch_box()

func _setup_tuning_panel() -> void:
	_tuning_system.setup_panel()

func _tuning_toggle() -> void:
	_tuning_system.toggle()

func _tuning_adjust(direction: int) -> void:
	_tuning_system.adjust(direction)

func _apply_tuning_geometry() -> void:
	if vr_holding_oar[0] or vr_holding_oar[1]:
		tuning_geometry_pending = true
		tuning_feedback = "Геометрия применится после отпускания вёсел"
		return
	_tuning_system.apply_geometry()
	tuning_geometry_pending = false

func _update_tuning_panel() -> void:
	_tuning_system.update_panel()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START:
			if tuning_open: _tuning_toggle()
			elif _menu_system.root.visible:
				if _menu_system.mode == "pause": _menu_system.close()
			else: _menu_system.open("pause")
			return
		if _menu_system.root.visible:
			match event.button_index:
				JOY_BUTTON_DPAD_UP: _menu_system.move_selection(-1)
				JOY_BUTTON_DPAD_DOWN: _menu_system.move_selection(1)
				JOY_BUTTON_A: _menu_system.select()
				JOY_BUTTON_B:
					if _menu_system.mode == "pause": _menu_system.close()
			return
		if tuning_open:
			match event.button_index:
				JOY_BUTTON_DPAD_UP: tuning_index = posmod(tuning_index - 1, tuning.size())
				JOY_BUTTON_DPAD_DOWN: tuning_index = posmod(tuning_index + 1, tuning.size())
				JOY_BUTTON_DPAD_LEFT: _tuning_adjust(-1)
				JOY_BUTTON_DPAD_RIGHT: _tuning_adjust(1)
				JOY_BUTTON_Y: _save_tuning()
				JOY_BUTTON_X: _next_tuning_profile()
			_update_tuning_panel()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if rokid_mode and event.keycode == KEY_H and is_instance_valid(_rokid_system):
			_rokid_system.recenter()
			return
		if sleep_open:
			match event.keycode:
				KEY_LEFT: wake_hour = posmod(wake_hour - 1, 24)
				KEY_RIGHT: wake_hour = posmod(wake_hour + 1, 24)
				KEY_ENTER, KEY_KP_ENTER: _sleep_confirm()
				KEY_ESCAPE: sleep_open = false
			_update_sleep_panel()
			return
		if box_open and event.keycode == KEY_ESCAPE:
			_toggle_catch_box()
			return
		if event.keycode == KEY_ESCAPE and not tuning_open:
			if _menu_system.root.visible:
				if _menu_system.mode == "pause": _menu_system.close()
			else: _menu_system.open("pause")
			return
		if _menu_system.root.visible:
			match event.keycode:
				KEY_UP: _menu_system.move_selection(-1)
				KEY_DOWN: _menu_system.move_selection(1)
				KEY_ENTER, KEY_KP_ENTER: _menu_system.select()
			return
	if _menu_system.root.visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C and not vr_active and not tuning_open and not _menu_system.root.visible:
			_toggle_catch_box()
			return
		if box_open and not vr_simulator:
			if event.keycode in [KEY_LEFT, KEY_RIGHT]: _interaction_ui.change_box_page(-1 if event.keycode == KEY_LEFT else 1)
			return
		if event.keycode == KEY_F2:
			_tuning_toggle()
			return
		if tuning_open:
			match event.keycode:
				KEY_UP: tuning_index = posmod(tuning_index - 1, tuning.size())
				KEY_DOWN: tuning_index = posmod(tuning_index + 1, tuning.size())
				KEY_LEFT: _tuning_adjust(-1)
				KEY_RIGHT: _tuning_adjust(1)
				KEY_F5: _save_tuning()
				KEY_F7: _next_tuning_profile()
				KEY_F8: _tuning_system.export_profile()
				KEY_F9: _tuning_system.import_profile()
				KEY_F6:
					tuning = tuning_defaults.duplicate()
					_apply_tuning_geometry()
			_update_tuning_panel()
			return
	if tuning_open: return
	_vr_system._unhandled_input(event)

func _next_tuning_profile() -> void:
	_tuning_system.next_profile()

func _save_tuning() -> void:
	_tuning_system.save_profile()

func _process(delta: float) -> void:
	_session_system.update(delta)

func _physics_process(delta: float) -> void:
	_session_system.update_physics(delta)

func _advance_reeling(delta: float, reel_pressed: bool) -> void:
	_fishing_system._advance_reeling(delta, reel_pressed)

func _water_position(offset: Vector2) -> Vector3:
	return _fishing_system._water_position(offset)

func _update_fishing_visuals() -> void:
	_fishing_system._update_fishing_visuals()

func _move_player(delta: float) -> void:
	_boat_system._move_player(delta)

func _move_boat(delta: float) -> void:
	_boat_system._move_boat(delta)

func _advance_rowing_boat(delta: float, left_force: float, right_force: float) -> void:
	_boat_system._advance_rowing_boat(delta, left_force, right_force)

func _advance_boat(delta: float, v: Vector2) -> void:
	_boat_system._advance_boat(delta, v)

func _boat_blocked(pos: Vector2) -> bool:
	return _boat_system._boat_blocked(pos)

func _update_boat_pose(delta: float) -> void:
	_boat_system._update_boat_pose(delta)

func _interact() -> void:
	_boat_system._interact()

func _fishing_action() -> void:
	_fishing_system._fishing_action()

func _story_count() -> int:
	var count := 0
	for entry in _narrative_system.story_config.get("entries", []):
		if entry is Dictionary and story_flags.get(str(entry.get("flag", "")), false): count += 1
	return count

func _story_total() -> int:
	return _narrative_system.story_config.get("entries", []).size()

func _zone_id(index: int) -> String:
	if index < 0 or index >= ZONES.size(): return ""
	return str(ZONES[index].get("id", index))

func _nearest_fishing_zone() -> int:
	return _fishing_system._nearest_fishing_zone()

func _end_attempt(text: String) -> void:
	_fishing_system._end_attempt(text)

func _choose_dialogue(index: int) -> void:
	if state != "dialogue": return
	if _narrative_system.current_dialogue.is_empty():
		_narrative_system.start(current_dialogue_id if not current_dialogue_id.is_empty() else current_type)
	_narrative_system.choose(index)

func _choose_fish(release: bool) -> void:
	_choose_dialogue(0 if release else 1)

func _update_ui() -> void:
	_ui_system._update_ui()

func _show_message(text: String, duration: float) -> void:
	_ui_system._show_message(text, duration)

func _save_game() -> bool:
	var saved: bool = _save_system._save_game()
	if not saved and persistence_enabled and state == "idle":
		_show_message("Не удалось сохранить! Проверьте доступ к файлам.", 10.0)
	return saved

func _load_game() -> void:
	_save_system._load_game()
