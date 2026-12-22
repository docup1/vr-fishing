extends RefCounted

const SCHEMA := {
	"acceleration": ["Усилие гребка (коэффициент)", 0.1, 15.0, 0.1, 10.7],
	"stroke_direction": ["Направление гребка (−1 / +1)", -1.0, 1.0, 2.0, -1.0],
	"player_mass": ["Масса игрока (кг)", 30.0, 200.0, 5.0, 70.0],
	"boat_mass": ["Масса лодки (кг)", 10.0, 200.0, 5.0, 15.0],
	"drag": ["Сопротивление", 0.0, 5.0, 0.05, 0.55],
	"turn": ["Поворот", 0.1, 8.0, 0.1, 1.8],
	"turn_drag": ["Сопротивление поворота", 0.0, 8.0, 0.1, 1.4],
	"max_speed": ["Макс. скорость (м/с)", 0.5, 10.0, 0.1, 10.0],
	"grab_radius": ["Радиус хвата (м)", 0.1, 1.2, 0.05, 0.10],
	"water_depth": ["Полное погружение (м)", 0.03, 1.0, 0.01, 0.03],
	"oar_width": ["Ширина уключин (м)", 0.6, 1.6, 0.001, 0.680],
	"oar_height": ["Высота уключин (м)", 0.3, 1.2, 0.001, 0.410],
	"oar_rest_angle": ["Начальный угол вёсел (°)", 10.0, 80.0, 1.0, 80.0],
	"grip_length": ["Длина рукояти (м)", 0.3, 1.2, 0.01, 0.57],
	"blade_length": ["Длина до лопасти (м)", 0.8, 2.0, 0.05, 1.00],
	"seat_height": ["Высота сиденья (м)", 0.1, 1.2, 0.05, 0.5],
	"haptics": ["Сила вибрации", 0.0, 2.0, 0.1, 1.0],
	"hook_velocity": ["Скорость подсечки (м/с)", 0.2, 3.0, 0.1, 0.7],
	"reel_radius": ["Радиус движения руки у катушки (м)", 0.1, 0.6, 0.02, 0.46],
	"reel_speed": ["Чувствительность катушки", 0.1, 3.0, 0.1, 0.4],
	"reel_direction": ["Направление катушки (+1/-1)", -1.0, 1.0, 2.0, 1.0],
	"hud_y": ["Высота относительно взгляда (м)", -0.6, 0.6, 0.01, 0.0],
	"hud_width": ["Ширина интерфейса (м)", 1.5, 4.5, 0.05, 3.8],
	"hud_height": ["Высота интерфейса (м)", 1.0, 3.0, 0.0125, 2.1375],
}

var game
var exchange_path := "user://rowing_tuning_exchange.json"
const PROFILE_NAMES := ["Основной", "Проба 1", "Проба 2"]
const INK := Color("fff4d8")
var _rows := {}
var _title: Label
var _diagnostics: Label
var _feedback: Label
var _scroll: ScrollContainer
var _previous_mouse_mode := Input.MOUSE_MODE_VISIBLE
func _init(owner): game = owner

func initialize():
	for key in SCHEMA: game.tuning[key] = SCHEMA[key][4]
	game.tuning_defaults = game.tuning.duplicate()
	load_profile()
	apply_geometry()

func setup_panel() -> void:
	game.tuning_panel = Label.new()
	game.tuning_panel.size = Vector2(880, 610)
	game.tuning_panel.add_theme_color_override("font_color", Color(0.12, 0.15, 0.13))
	game.tuning_panel.add_theme_stylebox_override("normal", game.ui_root.theme.get_stylebox("panel", "Panel"))
	game.tuning_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	game.tuning_panel.visible = false
	game.ui_root.add_child(game.tuning_panel)
	_title = Label.new()
	_title.position = Vector2(24, 16)
	_title.size = Vector2(830, 34)
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", INK)
	game.tuning_panel.add_child(_title)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.position = Vector2(24, 57)
	scroll.size = Vector2(832, 376)
	game.tuning_panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 810
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for key in SCHEMA:
		var bounds: Array = SCHEMA[key]
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 31
		list.add_child(row)
		var name_label := Label.new()
		name_label.custom_minimum_size.x = 365
		name_label.add_theme_font_size_override("font_size", 17)
		name_label.add_theme_color_override("font_color", INK)
		row.add_child(name_label)
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(330, 27)
		slider.min_value = bounds[1]
		slider.max_value = bounds[2]
		slider.step = bounds[3]
		slider.value_changed.connect(_slider_changed.bind(key))
		row.add_child(slider)
		var value_label := Label.new()
		value_label.custom_minimum_size.x = 92
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_font_size_override("font_size", 17)
		value_label.add_theme_color_override("font_color", INK)
		row.add_child(value_label)
		_rows[key] = {"name": name_label, "slider": slider, "value": value_label}
	_diagnostics = Label.new()
	_diagnostics.position = Vector2(26, 440)
	_diagnostics.size = Vector2(828, 55)
	_diagnostics.add_theme_font_size_override("font_size", 16)
	_diagnostics.add_theme_color_override("font_color", INK)
	game.tuning_panel.add_child(_diagnostics)
	_feedback = Label.new()
	_feedback.position = Vector2(26, 494)
	_feedback.size = Vector2(828, 24)
	_feedback.add_theme_font_size_override("font_size", 16)
	_feedback.add_theme_color_override("font_color", INK)
	game.tuning_panel.add_child(_feedback)
	var actions := HBoxContainer.new()
	actions.position = Vector2(24, 528)
	actions.size = Vector2(832, 48)
	actions.add_theme_constant_override("separation", 8)
	game.tuning_panel.add_child(actions)
	_add_button(actions, "Профиль", next_profile)
	_add_button(actions, "Сброс", _reset_defaults)
	_add_button(actions, "Экспорт", export_profile)
	_add_button(actions, "Импорт", import_profile)
	_add_button(actions, "Сохранить", save_profile)
	_add_button(actions, "Закрыть", toggle)
	if OS.is_debug_build(): _create_debug_markers()
	update_panel()

func _add_button(parent: HBoxContainer, label_text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label_text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)

func _reset_defaults() -> void:
	game.tuning = game.tuning_defaults.duplicate()
	game._apply_tuning_geometry()
	update_panel()

func _slider_changed(value: float, key: String) -> void:
	game.tuning_index = game.tuning.keys().find(key)
	game.tuning[key] = value
	if key == "stroke_direction": game.tuning[key] = 1.0 if value >= 0.0 else -1.0
	if key in ["oar_width", "oar_height", "oar_rest_angle", "grip_length", "blade_length"]:
		game._apply_tuning_geometry()
	update_panel()

func set_remote_value(key: String, value: Variant) -> bool:
	if not SCHEMA.has(key) or not (value is int or value is float) or not is_finite(float(value)):
		return false
	var bounds: Array = SCHEMA[key]
	game.tuning[key] = clampf(float(value), bounds[1], bounds[2])
	if key in ["reel_direction", "stroke_direction"]: game.tuning[key] = 1.0 if float(value) >= 0.0 else -1.0
	if key in ["oar_width", "oar_height", "oar_rest_angle", "grip_length", "blade_length"]:
		# Remote adjustments must be visible while rowing. The next tracked hand
		# sample will orient the shaft around its unchanged boat-side pivot.
		apply_geometry()
		game.tuning_geometry_pending = false
	game.tuning_feedback = "Изменено с компьютера · профиль ещё не сохранён"
	update_panel()
	return true

func _create_debug_markers() -> void:
	for oar_name in ["LeftOar", "RightOar"]:
		var oar = game.boat_hull.get_node(oar_name) as Node3D
		_make_debug_marker(oar, "DebugPivot", Color(1.0, 0.8, 0.2))
		_make_debug_marker(oar.get_node("GripPoint"), "DebugGrip", Color(0.8, 0.8, 0.8))
		_make_debug_marker(oar.get_node("BladeTip"), "DebugBlade", Color(0.95, 0.55, 0.15))

func _make_debug_marker(parent: Node3D, marker_name: String, color: Color) -> void:
	var marker := MeshInstance3D.new()
	marker.name = marker_name
	var sphere := SphereMesh.new()
	sphere.radius = 0.045
	sphere.height = 0.09
	marker.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.no_depth_test = true
	marker.material_override = material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	parent.add_child(marker)

func _update_debug_markers() -> void:
	if not OS.is_debug_build(): return
	for index in range(2):
		# Controller indices are mapped to the opposite model-side names.
		var oar = game.boat_hull.get_node("RightOar" if index == 0 else "LeftOar") as Node3D
		var pivot = oar.get_node("DebugPivot") as MeshInstance3D
		var grip = oar.get_node("GripPoint/DebugGrip") as MeshInstance3D
		var blade = oar.get_node("BladeTip/DebugBlade") as MeshInstance3D
		pivot.visible = game.tuning_open
		grip.visible = game.tuning_open
		blade.visible = game.tuning_open
		(grip.material_override as StandardMaterial3D).albedo_color = Color(0.3, 0.9, 0.5) if game.vr_holding_oar[index] else Color(0.8, 0.8, 0.8)
		(blade.material_override as StandardMaterial3D).albedo_color = Color(0.55, 0.55, 0.55) if not game.vr_oar_tracked[index] else (Color(0.25, 0.75, 1.0) if game.vr_oar_depth[index] > 0 else Color(0.95, 0.55, 0.15))

func toggle() -> void:
	if not OS.is_debug_build(): return
	if game.state != "idle" or game.book_open or game.map_open: return
	if game.tuning_open and game.tuning_geometry_pending and (game.vr_holding_oar[0] or game.vr_holding_oar[1]):
		game.tuning_feedback = "Отпустите вёсла, чтобы применить геометрию и закрыть панель"
		update_panel()
		return
	game.tuning_open = not game.tuning_open
	game._update_ui()
	if not game.vr_active or game.vr_simulator:
		if game.tuning_open:
			_previous_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = _previous_mouse_mode
	game.vr_holding_oar = [false, false]
	if not game.tuning_open and game.tuning_geometry_pending:
		game._apply_tuning_geometry()
	game.vr_row_tracking = [false, false]
	game.vr_oar_force = [0.0, 0.0]
	game.vr_oar_filtered = [0.0, 0.0]
	update_panel()

func adjust(direction: int) -> void:
	var keys = game.tuning.keys()
	var key: String = keys[game.tuning_index]
	var data: Array = SCHEMA[key]
	game.tuning[key] = clampf(float(game.tuning[key]) + direction * data[3], data[1], data[2])
	if key == "stroke_direction": game.tuning[key] = 1.0 if game.tuning[key] >= 0.0 else -1.0
	if key in ["oar_width", "oar_height", "oar_rest_angle", "grip_length", "blade_length"]:
		game._apply_tuning_geometry()
	update_panel()

func apply_geometry() -> void:
	if not is_instance_valid(game.boat_hull) or game.tuning.is_empty(): return
	for oar_name in ["LeftOar", "RightOar"]:
		var oar = game.boat_hull.get_node_or_null(oar_name) as Node3D
		if not oar: continue
		oar.position.x = (-1.0 if oar_name == "LeftOar" else 1.0) * game.tuning.oar_width
		oar.position.y = game.tuning.oar_height
		var rest: float = (-1.0 if oar_name == "LeftOar" else 1.0) * deg_to_rad(game.tuning.oar_rest_angle)
		oar.basis = Basis(Vector3.BACK, rest)
		if game.vr_active: oar.quaternion = game._vr_system.oar_frame(oar.basis.y)
		(oar.get_node("GripPoint") as Node3D).position.y = game.tuning.grip_length
		(oar.get_node("BladeTip") as Node3D).position.y = -game.tuning.blade_length
		var mesh = oar.get_node("PaddleVisual").get_child(0) as Node3D
		mesh.position.y = game.tuning.grip_length
		mesh.scale.x = (game.tuning.grip_length + game.tuning.blade_length) / game.world_definition.model_alignment.oar_native_length

func update_panel() -> void:
	if not is_instance_valid(game.tuning_panel): return
	game.tuning_panel.visible = game.tuning_open
	_update_debug_markers()
	var keys = game.tuning.keys()
	_title.text = "НАСТРОЙКА ФИЗИКИ  •  %s  (%d/%d)" % [PROFILE_NAMES[game.tuning_profile], game.tuning_index + 1, keys.size()]
	for i in range(keys.size()):
		var key: String = keys[i]
		var row: Dictionary = _rows[key]
		row.name.text = ("▶ " if i == game.tuning_index else "   ") + SCHEMA[key][0]
		row.slider.set_value_no_signal(game.tuning[key])
		row.value.text = "%.2f" % game.tuning[key]
	if game.tuning_open and game.tuning_index >= 0 and game.tuning_index < keys.size():
		var selected: Control = _rows[keys[game.tuning_index]].name.get_parent()
		if selected.position.y < _scroll.scroll_vertical:
			_scroll.scroll_vertical = int(selected.position.y)
		elif selected.position.y + selected.size.y > _scroll.scroll_vertical + _scroll.size.y:
			_scroll.scroll_vertical = int(selected.position.y + selected.size.y - _scroll.size.y)
	_diagnostics.text = "Скорость %.2f м/с  •  усилие Л/П %.2f / %.2f  •  глубина лопастей %.2f / %.2f м\nХват Л/П: %s / %s  •  лопасти: %s / %s" % [game.boat_velocity.length(), game.vr_oar_force[0], game.vr_oar_force[1], game.vr_oar_depth[0], game.vr_oar_depth[1], "да" if game.vr_holding_oar[0] else "нет", "да" if game.vr_holding_oar[1] else "нет", ("вода" if game.vr_oar_depth[0] > 0 else "воздух") if game.vr_oar_tracked[0] else "нет данных", ("вода" if game.vr_oar_depth[1] > 0 else "воздух") if game.vr_oar_tracked[1] else "нет данных"]
	_feedback.text = game.tuning_feedback if not game.tuning_feedback.is_empty() else "F2 / Menu — закрыть  •  ↑↓ — выбрать  •  ←→ — изменить"

func path() -> String:
	return "user://rowing_tuning.json" if game.tuning_profile == 0 else "user://rowing_tuning_%d.json" % (game.tuning_profile + 1)

func next_profile() -> void:
	game.tuning_profile = (game.tuning_profile + 1) % 3
	game.tuning = game.tuning_defaults.duplicate()
	load_profile()
	game._apply_tuning_geometry()
	update_panel()

func load_profile() -> void:
	if not FileAccess.file_exists(path()): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path()))
	if not data is Dictionary: return
	# Old defaults put both handles around eye level. Keep intentional custom
	# profiles, but migrate the exact former factory settings on this device.
	var old_oars: bool = is_equal_approx(float(data.get("oar_height", -1.0)), 0.65) and is_equal_approx(float(data.get("oar_rest_angle", -1.0)), 48.7)
	for key in game.tuning:
		if data.has(key) and (data[key] is float or data[key] is int):
			var bounds: Array = SCHEMA[key]
			game.tuning[key] = clampf(float(data[key]), bounds[1], bounds[2])
			if key in ["reel_direction", "stroke_direction"]: game.tuning[key] = 1.0 if float(data[key]) >= 0.0 else -1.0
	var legacy := {"oar_width":0.98, "oar_height":0.50, "grip_length":0.70}
	for key in legacy:
		var old_default: float = legacy[key]
		if is_equal_approx(float(data.get(key, -1.0)), old_default): game.tuning[key] = SCHEMA[key][4]
	if old_oars:
		game.tuning.oar_height = SCHEMA.oar_height[4]
		game.tuning.oar_rest_angle = SCHEMA.oar_rest_angle[4]
	if is_equal_approx(float(data.get("reel_radius", -1.0)), 0.28):
		game.tuning.reel_radius = SCHEMA.reel_radius[4]

func save_profile() -> void:
	var file = FileAccess.open(path(), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(game.tuning, "  "))
		game.tuning_feedback = "Профиль сохранён"
	else:
		game.tuning_feedback = "Не удалось сохранить профиль"
	update_panel()

func export_profile() -> void:
	var file = FileAccess.open(exchange_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"version": 1, "values": game.tuning}, "  "))
		file.flush()
		game.tuning_feedback = "Экспорт: rowing_tuning_exchange.json" if file.get_error() == OK else "Ошибка записи экспорта"
		file.close()
	else:
		game.tuning_feedback = "Не удалось записать файл экспорта"
	update_panel()

func import_profile() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(exchange_path)) if FileAccess.file_exists(exchange_path) else null
	if not parsed is Dictionary or parsed.get("version") != 1 or not parsed.get("values") is Dictionary:
		game.tuning_feedback = "Файл импорта отсутствует или повреждён"
		update_panel()
		return
	var values: Dictionary = parsed.values
	var imported := {}
	for key in SCHEMA:
		var value: Variant = values.get(key)
		if key == "stroke_direction" and value == null:
			imported[key] = SCHEMA[key][4]
			continue
		if not (value is int or value is float) or not is_finite(float(value)):
			game.tuning_feedback = "В файле отсутствует параметр: " + key
			update_panel()
			return
		var bounds: Array = SCHEMA[key]
		imported[key] = clampf(float(value), bounds[1], bounds[2])
		if key in ["reel_direction", "stroke_direction"]: imported[key] = 1.0 if float(value) >= 0.0 else -1.0
	game.tuning = imported
	game._apply_tuning_geometry()
	if not game.tuning_geometry_pending: game.tuning_feedback = "Импорт готов. F5 / Y — сохранить профиль"
	update_panel()
