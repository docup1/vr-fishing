extends RefCounted

var game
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
var vr_stick_ready := true
var stick_selected := false
var main_tracking_pending := false
var startup_view := false

func _init(owner):
	game = owner

func build():
	root = game.ui_root.get_node("Menu")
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
	startup_view = true
	# Start at the cabin marker before positioning the menu in front of the player.
	game.player.position = game.world_definition.player_spawn
	game.player_velocity = Vector3.ZERO
	game.player.velocity = Vector3.ZERO
	if game.vr_active:
		game._boat_system.align_land_view()
		var xr := XRServer.primary_interface
		main_tracking_pending = not game.vr_simulator and xr != null and xr.get_tracking_status() != XRInterface.XR_NORMAL_TRACKING
	else:
		game.camera.current = true
	open("main")
	if not game.vr_active or game.vr_simulator:
		old_mouse_mode = Input.MOUSE_MODE_CAPTURED

func place_main_when_tracked() -> void:
	# OpenXR can report normal tracking before it publishes the first real
	# head pose. Compensate translation throughout the startup menu, even
	# while the world is paused. Leave head rotation and the panel independent.
	if startup_view:
		game._boat_system.align_land_view()
	if not main_tracking_pending or mode != "main": return
	var xr := XRServer.primary_interface
	if xr == null or xr.get_tracking_status() != XRInterface.XR_NORMAL_TRACKING: return
	# Tracking may start after the first frame. Recenter once, then leave the
	# menu in space so normal head movement does not drag it around.
	main_tracking_pending = false
	game._boat_system.align_land_view()
	game._position_vr_ui()

func open(next_mode: String):
	stick_selected = false
	vr_stick_ready = true
	if not root.visible:
		old_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game._position_vr_ui()
	mode = next_mode
	confirmation = ""
	selection = 0
	if game.box_open: game._toggle_catch_box()
	game.book_open = false
	game.map_open = false
	game._update_ui()
	if is_instance_valid(game._ui_system.camera_notice): game._ui_system.camera_notice.hide()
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
	if game.vr_active and game.rod_mode: game._vr_system.recall_held = true
	game.get_tree().paused = true
	root.visible = true
	if is_instance_valid(game.vr_ui_screen): game.vr_ui_screen.material_override.no_depth_test = true
	game._ui_system.shade.visible = true
	if not game.vr_active: game.rod.hide()
	game.fish_display.visible = false
	game._position_vr_ui()
	rebuild()

func close():
	startup_view = false
	hide_rays()
	main_tracking_pending = false
	game.get_tree().paused = false
	if is_instance_valid(game.vr_ui_screen): game.vr_ui_screen.material_override.no_depth_test = false
	game.camera.current = true
	if root.visible and game.vr_active:
		game._boat_system.align_land_view()
	root.visible = false
	game._interaction_ui.last_context = ""
	if game._catch_presentation.show_choices(): game._catch_presentation.place_choices()
	game._update_ui()
	mode = ""
	confirmation = ""
	Input.mouse_mode = old_mouse_mode
	game.vr_row_tracking = [false, false]

var rays: Array[MeshInstance3D] = []
var hovered := -1
var ray_targets := [-1, -1]
var trigger_armed := [false, false]

func setup_rays() -> void:
	for controller in [game.left_controller, game.right_controller]:
		var ray := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0015
		mesh.bottom_radius = 0.0015
		mesh.height = 1.0
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ffd075")
		ray.mesh = mesh
		ray.material_override = material
		controller.add_child(ray)
		ray.visible = false
		rays.append(ray)

func navigate_stick(axis: float) -> void:
	if absf(axis) < 0.3:
		vr_stick_ready = true
	elif vr_stick_ready and absf(axis) > 0.65:
		vr_stick_ready = false
		stick_selected = true
		move_selection(-1 if axis > 0 else 1)

func update_vr_input() -> void:
	if not game.vr_active or not root.visible: return
	place_main_when_tracked()
	var axis: float = game.left_controller.get_vector2("primary").y
	var other: float = game.right_controller.get_vector2("primary").y
	navigate_stick(other if absf(other) > absf(axis) else axis)
	game._vr_system.update_hand_visibility()
	if rays.is_empty(): setup_rays()
	hovered = -1
	ray_targets = [-1, -1]
	if not is_instance_valid(game.vr_ui_screen): return
	var screen: MeshInstance3D = game.vr_ui_screen
	var to_panel: Vector3 = game.camera.global_position.direction_to(screen.global_position)
	if to_panel.dot(-game.camera.global_basis.z) < 0.7:
		game._position_vr_ui()
	var quad := screen.mesh as QuadMesh
	for i in 2:
		var controller: XRController3D = game.left_controller if i == 0 else game.right_controller
		var ray := rays[i]
		ray.visible = false
		if not game.vr_simulator and not controller.get_is_active(): continue
		var origin: Vector3 = screen.to_local(controller.global_position)
		var direction: Vector3 = screen.global_basis.inverse() * (-controller.global_basis.z)
		if absf(direction.z) < 0.0001: continue
		var distance := -origin.z / direction.z
		if distance <= 0 or distance > 10: continue
		var hit := origin + direction * distance
		var uv := Vector2(hit.x / quad.size.x + 0.5, 0.5 - hit.y / quad.size.y)
		var end: Vector3 = screen.to_global(hit)
		var local_end: Vector3 = controller.to_local(end)
		ray.position = local_end * 0.5
		ray.quaternion = Quaternion(Vector3.UP, local_end.normalized())
		ray.scale = Vector3(1, local_end.length(), 1)
		ray.visible = true
		if not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv): continue
		var point := uv * Vector2(game.vr_ui_viewport.size)
		for j in buttons.size():
			if not buttons[j].disabled and buttons[j].get_global_rect().has_point(point):
				ray_targets[i] = j
				if hovered < 0: hovered = j
				break
	if hovered >= 0 and not stick_selected:
		selection = hovered
		buttons[selection].grab_focus()
	for i in 2:
		var controller: XRController3D = game.left_controller if i == 0 else game.right_controller
		var value := controller.get_float("trigger")
		if game.vr_simulator:
			value = float(Input.is_key_pressed(KEY_3 if i == 0 else KEY_4))
			if game.sim_joy_id >= 0:
				value = maxf(value, Input.get_joy_axis(game.sim_joy_id, JOY_AXIS_TRIGGER_LEFT if i == 0 else JOY_AXIS_TRIGGER_RIGHT))
		elif not controller.get_is_active():
			trigger_armed[i] = false
			continue
		if update_trigger(i, value): return

func update_trigger(hand: int, value: float) -> bool:
	if value <= 0.25: trigger_armed[hand] = true
	elif value >= 0.75 and trigger_armed[hand]:
		trigger_armed[hand] = false
		if ray_targets[hand] >= 0:
			select_ray(hand)
			return true
	return false

func select_ray(hand: int) -> void:
	stick_selected = false
	var target: int = ray_targets[hand]
	if target >= 0 and target < buttons.size() and not buttons[target].disabled:
		selection = target
		select()

func hide_rays() -> void:
	hovered = -1
	ray_targets = [-1, -1]
	trigger_armed = [false, false]
	for ray in rays: ray.hide()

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
