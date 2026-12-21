extends RefCounted

var game
var lake_view: Camera3D
var root: Control
var title: Label
var status: Label
var controller_guide: Control
const ACTION_ICONS := {
	"continue": "play", "resume": "play", "new": "star", "controls": "info",
	"settings": "key", "quit": "cross", "save": "chest", "cancel": "arrow_left",
	"settings_back": "arrow_left", "controls_back": "arrow_left", "confirm": "check",
	"reset": "cross", "main": "arrow_left", "tuning": "potion"
}
var buttons: Array[Button] = []
var selection := 0
var mode := ""
var confirmation := ""
var old_mouse_mode := Input.MOUSE_MODE_VISIBLE
var settings_parent := "main"
var controls_parent := "main"
var origin_before_menu := Transform3D.IDENTITY
var vr_stick_ready := true

func _init(owner):
	game = owner

func build():
	root = game.ui_root.get_node("Menu")
	if not game.vr_active and not game.rokid_mode:
		lake_view = Camera3D.new()
		lake_view.name = "TitleView"
		game.add_child(lake_view)
		lake_view.global_position = game.BOAT_MOORING + Vector3(7, 2.4, -5)
		lake_view.look_at(game.BOAT_MOORING + Vector3(-3, 0.9, 3))
	title = root.get_node("Column/title")
	status = root.get_node("Column/status")
	controller_guide = root.get_node("Column/controller_guide")
	root.visible = false
	# Keep UI and XR input alive when physics and world animations pause.
	game.process_mode = Node.PROCESS_MODE_ALWAYS
	for child in game.get_children():
		if child == game.player or child is CanvasLayer or child is SubViewport: continue
		if child is Node3D: child.process_mode = Node.PROCESS_MODE_PAUSABLE

func show_main():
	open("main")
	if not game.vr_active or game.vr_simulator:
		old_mouse_mode = Input.MOUSE_MODE_CAPTURED

func open(next_mode: String):
	if not root.visible:
		old_mouse_mode = Input.mouse_mode
		if game.vr_active:
			origin_before_menu = game.xr_origin.transform
			game.vr_menu_pose = game.camera.global_transform
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game._position_vr_ui()
	mode = next_mode
	if is_instance_valid(lake_view): lake_view.current = mode == "main"
	confirmation = ""
	selection = 0
	if game.box_open: game._toggle_catch_box()
	game.book_open = false
	game.map_open = false
	game._update_ui()
	for control in [game.hud_background, game.hud_title, game.hud, game.prompt_background, game.prompt, game.info_background, game.info, game.bar, game.progress_title, game.overlay_background, game.overlay]:
		control.visible = false
	for button in game.dialogue_buttons: button.visible = false
	game.tuning_open = false
	game._update_tuning_panel()
	game.vr_row_tracking = [false, false]
	game.vr_oar_force = [0.0, 0.0]
	game.vr_oar_filtered = [0.0, 0.0]
	# Controllers continue moving while gameplay is paused. Discard old hand
	# samples so resuming cannot turn that movement into a cast or hook.
	game._vr_fishing_system.reset()
	game.get_tree().paused = true
	root.visible = true
	game._ui_system.shade.visible = true
	game.fish_display.visible = false
	game._position_vr_ui()
	rebuild()

func close():
	game.get_tree().paused = false
	game.camera.current = true
	if root.visible and game.vr_active:
		game.xr_origin.transform = origin_before_menu
		game._boat_system.align_land_view()
	root.visible = false
	game._interaction_ui.last_context = ""
	game._update_ui()
	mode = ""
	confirmation = ""
	Input.mouse_mode = old_mouse_mode
	game.vr_row_tracking = [false, false]

func update_vr_input() -> void:
	if not game.vr_active or game.vr_simulator or not root.visible: return
	var stick: Vector2 = game.left_controller.get_vector2("primary")
	if absf(stick.y) < 0.35:
		vr_stick_ready = true
	elif vr_stick_ready and absf(stick.y) > 0.7:
		move_selection(1 if stick.y > 0.0 else -1)
		vr_stick_ready = false

func rebuild():
	var column = title.get_parent()
	for button in buttons:
		column.remove_child(button)
		button.queue_free()
	buttons.clear()
	controller_guide.visible = mode == "controls" and confirmation.is_empty()
	var entries: Array = []
	if confirmation != "":
		title.text = "Начать заново?"
		status.text = "Текущий прогресс будет удалён. Настройки останутся."
		entries = [["Да, сбросить прогресс", "confirm"], ["Отмена", "cancel"]]
	elif mode == "settings":
		title.text = "НАСТРОЙКИ"
		status.text = "Нажмите на параметр, чтобы изменить"
		entries = [["Громкость: %d%%" % int(game.user_volume * 100), "volume"], ["Вибрация: %d%%" % int(game.user_haptic_scale * 100), "haptics"], ["Расстояние интерфейса: %.1f м" % game.ui_distance, "ui_distance"], ["Назад", "settings_back"]]
	elif mode == "controls":
		title.text = "УПРАВЛЕНИЕ · META QUEST 3"
		status.text = "Схема контроллеров и действия в игре"
		entries = [["Назад", "controls_back"]]
	elif mode == "main":
		title.text = "Рыбацкий дневник"
		var save_status: String = game._save_system.inspect_save().status
		status.text = "Сохранение повреждено. Файл сохранён." if save_status == "invalid" else ("Сохранение создано более новой версией игры." if save_status == "incompatible" else "Тихое озеро ждёт вас")
		entries = [["Продолжить", "continue"], ["Новая игра", "new"], ["Управление", "controls"], ["Настройки", "settings"], ["Выход", "quit"]]
	else:
		title.text = "ПАУЗА"
		status.text = "Выберите действие"
		entries = [["Продолжить", "resume"], ["Сохранить", "save"]]
		if OS.is_debug_build() and game.state == "idle": entries.append(["Настройка гребли", "tuning"])
		entries.append_array([["Управление", "controls"], ["Настройки", "settings"], ["Сбросить прогресс", "reset"], ["Главное меню", "main"]])
	root.custom_minimum_size.x = 980.0 if controller_guide.visible else 550.0
	root.size = Vector2(root.custom_minimum_size.x, 0)
	for item in entries:
		var button := Button.new()
		button.text = item[0]
		if ACTION_ICONS.has(item[1]):
			button.icon = load("res://addons/pixel_ui/icons/%s.png" % ACTION_ICONS[item[1]])
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", 26)
		button.custom_minimum_size = Vector2(0, 49)
		game._ui_system.style_button(button)
		if item[1] == "continue" and game._save_system.inspect_save().status != "valid": button.disabled = true
		button.pressed.connect(perform.bind(item[1]))
		column.add_child(button)
		buttons.append(button)
	if selection >= buttons.size(): selection = 0
	if buttons[selection].disabled and buttons.size() > 1: selection = 1
	buttons[selection].grab_focus()
	root.reset_size()
	game._ui_system.fit_modal(root)
	_refit.call_deferred()

func _refit() -> void:
	if not is_instance_valid(root) or not root.visible: return
	root.reset_size()
	game._ui_system.fit_modal(root)
	if mode == "main" and is_instance_valid(lake_view) and game.ui_root.size.x > 1000:
		root.position.x = game.ui_root.size.x * 0.06

func move_selection(step: int):
	if buttons.is_empty(): return
	for i in buttons.size():
		selection = posmod(selection + step, buttons.size())
		if not buttons[selection].disabled: break
	buttons[selection].grab_focus()

func select():
	if not buttons.is_empty() and not buttons[selection].disabled:
		buttons[selection].pressed.emit()

func perform(action: String):
	match action:
		"continue":
			if game.vr_active and not game.vr_simulator:
				game.xr_origin.transform = origin_before_menu
			if game._save_system._load_game(): close()
			else: status.text = "Не удалось прочитать сохранение. Файл сохранён."
		"new", "reset":
			if action == "new" and not game._save_system.has_save():
				close()
				return
			confirmation = action
			selection = 0
			rebuild()
		"cancel":
			confirmation = ""
			selection = 0
			rebuild()
		"confirm":
			if game._save_system.reset():
				game.get_tree().root.set_meta("start_new_game", true)
				close()
				game.get_tree().reload_current_scene()
			else: status.text = "Не удалось сбросить сохранение."
		"resume": close()
		"save":
			if game.state != "idle": status.text = "Закончите рыбалку перед сохранением."
			elif game._save_system._save_game(): status.text = "Игра сохранена."
			else: status.text = "Не удалось сохранить игру."
		"tuning":
			close()
			game._tuning_toggle()
		"settings":
			settings_parent = mode
			mode = "settings"
			selection = 0
			rebuild()
		"controls":
			controls_parent = mode
			mode = "controls"
			selection = 0
			rebuild()
		"controls_back":
			mode = controls_parent
			selection = 0
			rebuild()
		"settings_back":
			mode = settings_parent
			selection = 0
			rebuild()
		"volume":
			game.user_volume = 0.0 if game.user_volume >= 0.99 else minf(1.0, game.user_volume + 0.25)
			game._settings_system.save_settings()
			rebuild()
		"haptics":
			game.user_haptic_scale = 0.0 if game.user_haptic_scale >= 0.99 else minf(1.0, game.user_haptic_scale + 0.25)
			game._settings_system.save_settings()
			rebuild()
		"ui_distance":
			game.ui_distance = 1.2 if game.ui_distance >= 2.99 else minf(3.0, game.ui_distance + 0.3)
			game._settings_system.save_settings()
			rebuild()
		"handedness":
			if game.state != "idle":
				status.text = "Закончите рыбалку перед сменой стороны удочки."
				return
			game.left_handed = not game.left_handed
			game._settings_system.save_settings()
			rebuild()
		"reel_assist":
			game.user_reel_assist = not game.user_reel_assist
			game._settings_system.save_settings()
			rebuild()
		"main":
			if game.state != "idle":
				status.text = "Завершите или отмените рыбалку перед выходом."
			elif not game._save_system._save_game():
				status.text = "Не удалось сохранить игру. Проверьте доступ к файлам."
			else:
				open("main")
		"quit": game.get_tree().quit()
