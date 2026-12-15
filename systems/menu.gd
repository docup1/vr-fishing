extends RefCounted

var game
var root: Control
var title: Label
var status: Label
var controller_guide: Control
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
	root = PanelContainer.new()
	root.position = Vector2(365, 105)
	root.size = Vector2(550, 510)
	root.add_theme_stylebox_override("panel", game._ui_system._panel_style(Color(0.94, 0.88, 0.74, 0.98), Color(0.48, 0.36, 0.23), 18))
	game.ui_root.add_child(root)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	root.add_child(column)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.20, 0.23, 0.18))
	column.add_child(title)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Color(0.28, 0.27, 0.21))
	column.add_child(status)
	controller_guide = load("res://systems/controller_guide.gd").new() as Control
	controller_guide.visible = false
	column.add_child(controller_guide)
	root.visible = false

func show_main():
	open("main")
	if not game.vr_active or game.vr_simulator:
		old_mouse_mode = Input.MOUSE_MODE_CAPTURED

func open(next_mode: String):
	if not root.visible:
		old_mouse_mode = Input.mouse_mode
		if game.vr_active and not game.vr_simulator:
			origin_before_menu = game.xr_origin.transform
			game.vr_menu_pose = game.camera.global_transform
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game._position_vr_ui()
	mode = next_mode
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
	root.visible = true
	rebuild()

func close():
	if root.visible and game.vr_active and not game.vr_simulator:
		game.xr_origin.transform = origin_before_menu
		game._boat_system.align_land_view()
	root.visible = false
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
		entries = [["Громкость: %d%%" % int(game.user_volume * 100), "volume"], ["Вибрация: %d%%" % int(game.user_haptic_scale * 100), "haptics"], ["Расстояние интерфейса: %.1f м" % game.ui_distance, "ui_distance"], ["Сторона удочки: %s" % ("левая" if game.left_handed else "правая"), "handedness"], ["Катушка курком: %s" % ("вкл." if game.user_reel_assist else "выкл."), "reel_assist"], ["Назад", "settings_back"]]
	elif mode == "controls":
		title.text = "УПРАВЛЕНИЕ · META QUEST 3"
		status.text = "Схема контроллеров и действия в игре"
		entries = [["Назад", "controls_back"]]
	elif mode == "main":
		title.text = "РЫБАЦКИЙ ДНЕВНИК"
		var save_status: String = game._save_system.inspect_save().status
		status.text = "Сохранение повреждено. Файл сохранён." if save_status == "invalid" else ("Сохранение создано более новой версией игры." if save_status == "incompatible" else "Тихое озеро ждёт вас")
		entries = [["Продолжить", "continue"], ["Новая игра", "new"], ["Управление", "controls"], ["Настройки", "settings"], ["Выход", "quit"]]
	else:
		title.text = "ПАУЗА"
		status.text = "Выберите действие"
		entries = [["Продолжить", "resume"], ["Сохранить", "save"]]
		if OS.is_debug_build() and game.state == "idle": entries.append(["Настройка гребли", "tuning"])
		entries.append_array([["Управление", "controls"], ["Настройки", "settings"], ["Сбросить прогресс", "reset"], ["Главное меню", "main"]])
	root.size.x = 980.0 if controller_guide.visible else 550.0
	var height = 560.0 if controller_guide.visible else 130.0 + entries.size() * 59.0
	root.size.y = height
	for item in entries:
		var button := Button.new()
		button.text = item[0]
		button.custom_minimum_size = Vector2(0, 49)
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_color_override("font_color", Color(0.16, 0.19, 0.16))
		button.add_theme_color_override("font_hover_color", Color(0.16, 0.19, 0.16))
		button.add_theme_color_override("font_focus_color", Color(0.16, 0.19, 0.16))
		button.add_theme_color_override("font_pressed_color", Color(0.16, 0.19, 0.16))
		button.add_theme_color_override("font_disabled_color", Color(0.45, 0.47, 0.43))
		button.add_theme_stylebox_override("normal", game._ui_system._panel_style(Color(0.78, 0.82, 0.69), Color(0.42, 0.48, 0.35), 10))
		button.add_theme_stylebox_override("hover", game._ui_system._panel_style(Color(0.93, 0.82, 0.58), Color(0.55, 0.42, 0.25), 10))
		button.add_theme_stylebox_override("focus", game._ui_system._panel_style(Color(0.93, 0.82, 0.58), Color(0.55, 0.42, 0.25), 10))
		if item[1] == "continue" and game._save_system.inspect_save().status != "valid": button.disabled = true
		button.pressed.connect(perform.bind(item[1]))
		column.add_child(button)
		buttons.append(button)
	if selection >= buttons.size(): selection = 0
	if buttons[selection].disabled and buttons.size() > 1: selection = 1
	buttons[selection].grab_focus()
	game._ui_system.fit_modal(root)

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
