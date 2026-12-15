extends RefCounted

const MapMarker = preload("res://map_marker.gd")
var game
var dialogue_mouse_active := false
var dialogue_previous_mouse_mode := Input.MOUSE_MODE_VISIBLE

func _init(owner):
	game = owner

func _build_ui() -> void:
	var layer = CanvasLayer.new()
	layer.layer = 2
	if game.rokid_mode:
		game.rokid_ui_viewport = SubViewport.new()
		game.rokid_ui_viewport.size = Vector2i(1280, 720)
		game.rokid_ui_viewport.transparent_bg = true
		game.rokid_ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		game.add_child(game.rokid_ui_viewport)
		game.rokid_ui_viewport.add_child(layer)
	elif game.vr_active and not game.vr_simulator:
		game.vr_ui_viewport = SubViewport.new()
		game.vr_ui_viewport.size = Vector2i(1280, 720)
		game.vr_ui_viewport.transparent_bg = true
		game.vr_ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		game.add_child(game.vr_ui_viewport)
		game.vr_ui_viewport.add_child(layer)
		var ui_screen = MeshInstance3D.new()
		game.vr_ui_screen = ui_screen
		var quad = QuadMesh.new()
		quad.size = Vector2(1.8, 1.0125)
		ui_screen.mesh = quad
		var material = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_texture = game.vr_ui_viewport.get_texture()
		material.no_depth_test = true
		material.render_priority = 120
		ui_screen.material_override = material
		ui_screen.position = Vector3(0, 1.45, -2.0)
		game.xr_origin.add_child(ui_screen)
	else:
		game.add_child(layer)
	game.ui_root = Control.new()
	game.ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(game.ui_root)
	game.hud_background = _panel(Color(0.93, 0.87, 0.73, 0.96), Color(0.52, 0.42, 0.28, 0.9))
	game.hud_title = _label(game.ui_root, Vector2.ZERO, 13)
	game.hud_title.text = "Р Ы Б А Ц К И Й   Д Н Е В Н И К"
	game.hud_title.add_theme_color_override("font_color", Color(0.40, 0.36, 0.25))
	game.hud = _label(game.ui_root, Vector2.ZERO, 19)
	game.hud.add_theme_color_override("font_color", Color(0.18, 0.22, 0.18))
	game.prompt_background = _panel(Color(0.93, 0.87, 0.73, 0.96), Color(0.52, 0.42, 0.28, 0.8))
	game.prompt = _label(game.ui_root, Vector2.ZERO, 18)
	game.prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game.prompt.add_theme_color_override("font_color", Color(0.18, 0.22, 0.18))
	game.info_background = _panel(Color(0.95, 0.86, 0.65, 0.96), Color(0.60, 0.45, 0.28, 0.8))
	game.info = _label(game.ui_root, Vector2.ZERO, 18)
	game.info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game.info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game.info.add_theme_color_override("font_color", Color(0.24, 0.20, 0.15))
	game.overlay_background = _panel(Color(0.91, 0.87, 0.74, 0.98), Color(0.57, 0.47, 0.31))
	game.overlay = _label(game.ui_root, Vector2.ZERO, 21)
	game.overlay.add_theme_color_override("font_color", Color(0.17, 0.20, 0.17))
	game.overlay.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game.overlay.visible = false
	for index in range(3):
		var button := Button.new()
		button.visible = false
		button.add_theme_font_size_override("font_size", 18)
		button.add_theme_color_override("font_color", Color(0.16, 0.19, 0.16))
		button.add_theme_stylebox_override("normal", _panel_style(Color(0.78, 0.82, 0.69), Color(0.42, 0.48, 0.35), 9))
		button.add_theme_stylebox_override("hover", _panel_style(Color(0.93, 0.82, 0.58), Color(0.55, 0.42, 0.25), 9))
		button.pressed.connect(game._choose_dialogue.bind(index))
		game.ui_root.add_child(button)
		game.dialogue_buttons.append(button)
	game.bar = ProgressBar.new()
	game.bar.show_percentage = false
	game.bar.add_theme_stylebox_override("background", _panel_style(Color(0.04, 0.12, 0.12, 0.95), Color(0.66, 0.69, 0.54), 6))
	game.bar.add_theme_stylebox_override("fill", _panel_style(Color(0.63, 0.77, 0.55), Color(0.63, 0.77, 0.55), 6))
	game.bar.visible = false
	game.ui_root.add_child(game.bar)
	game.progress_title = _label(game.ui_root, Vector2.ZERO, 13)
	game.progress_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game.progress_title.text = "В Ы В А Ж И В А Н И Е"
	game.progress_title.add_theme_color_override("font_color", Color(0.24, 0.25, 0.19))
	_build_map()
	_layout_ui()

func _build_map() -> void:
	game.map_background = _panel(Color(0.93, 0.87, 0.73, 0.98), Color(0.52, 0.42, 0.28))
	game.map_title = _label(game.ui_root, Vector2.ZERO, 23)
	game.map_title.text = "КАРТА ПРУДА"
	game.map_title.add_theme_color_override("font_color", Color(0.18, 0.22, 0.18))
	game.map_legend = _label(game.ui_root, Vector2.ZERO, 18)
	game.map_legend.text = "ОРИЕНТИРЫ\n\n▲  Вы и направление взгляда\n\nКамышовая заводь — север\nСтарый причал — запад\nКоряжник — восток\nДом — у южного причала\n\nM — закрыть карту"
	game.map_legend.add_theme_color_override("font_color", Color(0.23, 0.25, 0.20))
	game.map_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game.map_footer = _label(game.ui_root, Vector2.ZERO, 16)
	game.map_footer.text = "M  —  закрыть карту"
	game.map_footer.add_theme_color_override("font_color", Color(0.38, 0.35, 0.26))
	game.map_viewport = SubViewport.new()
	game.map_viewport.size = Vector2i(640, 640)
	game.map_viewport.own_world_3d = false
	game.map_viewport.world_3d = game.get_viewport().world_3d
	game.map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	game.ui_root.add_child(game.map_viewport)
	game.map_camera = Camera3D.new()
	game.map_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	game.map_camera.size = game.world_definition.map_extent
	game.map_camera.position = Vector3(game.world_definition.map_center.x, 120, game.world_definition.map_center.y)
	game.map_camera.far = 220.0
	game.map_camera.rotation_degrees = Vector3(-90, 0, 0)
	game.map_camera.current = true
	game.map_viewport.add_child(game.map_camera)
	game.map_image = TextureRect.new()
	game.map_image.texture = game.map_viewport.get_texture()
	game.map_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	game.map_image.stretch_mode = TextureRect.STRETCH_SCALE
	game.map_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.ui_root.add_child(game.map_image)
	game.map_marker = MapMarker.new()
	game.map_marker.tracked_camera = game.camera
	game.map_marker.map_camera = game.map_camera
	for zone in game.ZONES:
		if zone.get("center") is Vector2: game.map_marker.zone_centers.append(zone.center)
	game.map_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.ui_root.add_child(game.map_marker)

func _panel_style(color: Color, border: Color, radius: int = 10) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0, 0, 0, 0.22)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 2)
	return style

func _panel(color: Color, border: Color) -> Panel:
	var panel = Panel.new()
	panel.add_theme_stylebox_override("panel", _panel_style(color, border))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.ui_root.add_child(panel)
	return panel

func _label(parent: Node, pos: Vector2, font_size: int) -> Label:
	var label = Label.new()
	label.position = pos
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func fit_modal(control: Control) -> void:
	if not is_instance_valid(control): return
	var screen = Vector2(game.vr_ui_viewport.size) if is_instance_valid(game.vr_ui_viewport) else (Vector2(game.rokid_ui_viewport.size) if is_instance_valid(game.rokid_ui_viewport) else game.get_viewport().get_visible_rect().size)
	var factor = minf(1.0, minf((screen.x - 32.0) / control.size.x, (screen.y - 32.0) / control.size.y))
	factor = maxf(0.1, factor)
	control.scale = Vector2.ONE * factor
	control.position = (screen - control.size * factor) * 0.5

func layout_modals() -> void:
	if is_instance_valid(game.tuning_panel): fit_modal(game.tuning_panel)
	if is_instance_valid(game.box_panel): fit_modal(game.box_panel)
	if is_instance_valid(game.sleep_panel): fit_modal(game.sleep_panel)
	if game._menu_system and is_instance_valid(game._menu_system.root): fit_modal(game._menu_system.root)

func _layout_ui() -> void:
	var screen = Vector2(game.vr_ui_viewport.size) if is_instance_valid(game.vr_ui_viewport) else (Vector2(game.rokid_ui_viewport.size) if is_instance_valid(game.rokid_ui_viewport) else game.get_viewport().get_visible_rect().size)
	var margin = 24.0
	var small_screen = screen.x < 980.0 or screen.y < 560.0
	var vr_boat_hud: bool = game.vr_active and game.riding
	game.prompt.add_theme_font_size_override("font_size", 16 if vr_boat_hud else (14 if small_screen else 18))
	game.hud.add_theme_font_size_override("font_size", 15 if small_screen else 19)
	game.overlay.add_theme_font_size_override("font_size", 16 if small_screen else 21)
	game.info.add_theme_font_size_override("font_size", 15 if small_screen else 18)
	var hud_width = minf(460.0, screen.x - margin * 2.0)
	game.hud_background.position = Vector2(margin, margin)
	game.hud_background.size = Vector2(hud_width, 102)
	game.hud_title.position = game.hud_background.position + Vector2(20, 13)
	game.hud_title.size = Vector2(hud_width - 40, 20)
	game.hud.position = game.hud_background.position + Vector2(20, 39)
	game.hud.size = Vector2(hud_width - 40, 58)
	var prompt_width = minf(940.0, screen.x - margin * 2.0)
	game.prompt_background.position = Vector2((screen.x - prompt_width) * 0.5, screen.y - 73)
	game.prompt_background.size = Vector2(prompt_width, 49)
	game.prompt.position = game.prompt_background.position + Vector2(14, 12)
	game.prompt.size = Vector2(prompt_width - 28, 26)
	var notice_width = minf(770.0, screen.x - margin * 2.0)
	game.info_background.position = Vector2((screen.x - notice_width) * 0.5, screen.y - 141)
	game.info_background.size = Vector2(notice_width, 48)
	game.info.position = game.info_background.position + Vector2(12, 11)
	game.info.size = Vector2(notice_width - 24, 27)
	if vr_boat_hud and screen.x > hud_width + margin * 3.0 + 260.0:
		# Keep the oar grips and the waterline clear in a seated headset view.
		var card_width := minf(650.0, screen.x - hud_width - margin * 3.0)
		game.prompt_background.position = Vector2(screen.x - card_width - margin, margin)
		game.prompt_background.size = Vector2(card_width, 44)
		game.prompt.position = game.prompt_background.position + Vector2(10, 10)
		game.prompt.size = Vector2(card_width - 20, 24)
		game.info_background.position = Vector2(screen.x - card_width - margin, margin + 52)
		game.info_background.size = Vector2(card_width, 60)
		game.info.position = game.info_background.position + Vector2(12, 7)
		game.info.size = Vector2(card_width - 24, 48)
	var progress_width = minf(420.0, screen.x - margin * 2.0)
	game.bar.position = Vector2((screen.x - progress_width) * 0.5, screen.y - 121)
	game.bar.size = Vector2(progress_width, 12)
	game.progress_title.position = game.bar.position + Vector2(0, -23)
	game.progress_title.size = Vector2(progress_width, 20)
	var dialogue = game.state == "dialogue"
	var panel_width = minf(960.0 if dialogue else 860.0, screen.x - margin * 2.0)
	var panel_height = minf(280.0, screen.y - margin * 2.0) if dialogue else minf(390.0, screen.y - margin * 2.0)
	var panel_y = screen.y - panel_height - margin if dialogue else (screen.y - panel_height) * 0.5
	game.overlay_background.position = Vector2((screen.x - panel_width) * 0.5, panel_y)
	game.overlay_background.size = Vector2(panel_width, panel_height)
	game.overlay.position = game.overlay_background.position + Vector2(32, 24)
	game.overlay.size = Vector2(panel_width - 64, panel_height - 48)
	var map_width = minf(940.0, screen.x - margin * 2.0)
	var map_height = minf(660.0, screen.y - margin * 2.0)
	game.map_background.position = Vector2((screen.x - map_width) * 0.5, (screen.y - map_height) * 0.5)
	game.map_background.size = Vector2(map_width, map_height)
	game.map_title.position = game.map_background.position + Vector2(24, 16)
	var side = minf(map_height - 104.0, map_width * 0.62)
	game.map_image.position = game.map_background.position + Vector2(24, 58)
	game.map_image.size = Vector2(side, side)
	game.map_marker.position = game.map_image.position
	game.map_marker.size = game.map_image.size
	game.map_legend.position = game.map_image.position + Vector2(side + 22, 4)
	game.map_legend.size = Vector2(maxf(100.0, map_width - side - 70), side)
	game.map_legend.add_theme_font_size_override("font_size", 14 if small_screen else 18)
	game.map_footer.position = game.map_background.position + Vector2(24, map_height - 35)

func _update_ui() -> void:
	_layout_ui()
	var dialogue_open = game.state == "dialogue"
	if not game.vr_active or game.vr_simulator:
		if dialogue_open and not dialogue_mouse_active:
			dialogue_previous_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			dialogue_mouse_active = true
		elif not dialogue_open and dialogue_mouse_active:
			Input.mouse_mode = dialogue_previous_mouse_mode
			dialogue_mouse_active = false
	for button in game.dialogue_buttons: button.visible = false
	var total_minutes = int(game.clock_minutes) % (24 * 60)
	game.hud.text = "%02d:%02d     Энергия  %d / 100\nИстория  %d / %d     Главари  %d / %d     Улов  %d" % [total_minutes / 60, total_minutes % 60, int(game.energy), game._story_count(), game._story_total(), game.caught_bosses.size(), game.ZONES.size(), game.pending_fish.size()]
	if game.vr_active:
		game.hud_background.size = Vector2(225, 64)
		game.hud_title.text = ""
		game.hud.position = game.hud_background.position + Vector2(18,14)
		game.hud.size = Vector2(190,36)
		game.hud.add_theme_font_size_override("font_size",24)
		game.hud.text = "Энергия   %d%%" % ceili(game.energy)
		game.hud.add_theme_color_override("font_color", Color("922822") if game.energy <= 10 else (Color("875312") if game.energy <= 30 else Color("183c34")))
	game.info.text = game.message
	game.info.visible = not game.message.is_empty() and game.state != "dialogue" and not game.book_open and not game.map_open
	game.info_background.visible = game.info.visible
	game.prompt.text = "WASD — движение   |   Мышь — обзор   |   E — действие   |   Tab — книга   |   M — карта"
	game.bar.visible = game.state == "reeling" and not game.vr_active
	game.progress_title.visible = game.bar.visible
	game.fish_display.visible = game.state == "dialogue"
	game.fish_model.visible = game.current_type not in ["boss", "rescue"]
	game.boss_model.visible = game.current_type == "boss"
	game.rescue_cage.visible = game.current_type == "rescue"
	game.prompt.visible = game.state != "dialogue" and not game.map_open
	game.prompt_background.visible = game.prompt.visible
	game.hud.visible = not game.map_open
	game.hud_title.visible = not game.map_open
	game.hud_background.visible = not game.map_open
	game.overlay.visible = game.book_open or game.state == "dialogue"
	game.overlay_background.visible = game.overlay.visible
	game.map_background.visible = game.map_open
	game.map_title.visible = game.map_open
	game.map_legend.visible = game.map_open
	game.map_footer.visible = game.map_open
	game.map_image.visible = game.map_open
	game.map_marker.visible = game.map_open
	game.map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if game.map_open else SubViewport.UPDATE_DISABLED
	if game.map_open:
		game.map_marker.queue_redraw()
		var names: Array[String] = []
		for index in game.ZONES.size(): names.append("%d. %s" % [index + 1, str(game.ZONES[index].get("name", "Участок"))])
		var page_count = 1 + ceili(float(game.map_hints.size()) / 2.0)
		game.map_page = clampi(game.map_page, 0, page_count - 1)
		if game.map_page == 0:
			game.map_legend.text = "ОРИЕНТИРЫ\n\n▲  Вы и направление взгляда\n\n" + "\n".join(names)
		else:
			var first = (game.map_page - 1) * 2
			game.map_legend.text = "ЗАМЕТКИ  %d / %d\n\n" % [game.map_page, page_count - 1] + "\n\n".join(game.map_hints.slice(first, first + 2))
		game.map_footer.text = ("X — страницы  •  Y — закрыть карту" if game.vr_active else "← / → — страницы  •  M — закрыть карту") if page_count > 1 else ("Y — закрыть карту" if game.vr_active else "M — закрыть карту")
	if game.book_open:
		game.overlay.text = "КНИГА РЫБАКА\n\nЗдесь хранятся истории и заметки об озере.\n\nЧастей истории: %d / %d     Главарей: %d / %d\nРыб в коллекции дома: %d\n\nTab — закрыть книгу" % [game._story_count(), game._story_total(), game.caught_bosses.size(), game.ZONES.size(), game.stored_fish.size()]
		if not game.journal_entries.is_empty():
			var journal_pages: Array = game._narrative_system.ordered_journal_entries()
			var page_count = maxi(1, journal_pages.size())
			game.book_page = clampi(game.book_page, 0, page_count - 1)
			var first = game.book_page
			var page = journal_pages.slice(first, mini(first + 1, journal_pages.size()))
			game.overlay.text = "КНИГА РЫБАКА    •    ЗАПИСЬ  %d / %d\n\n" % [game.book_page + 1, page_count] + "\n".join(page) + "\n\nTab — закрыть книгу"
			if page_count > 1: game.overlay.text += "\n" + ("X / Y" if game.vr_active else "← / →") + " — страницы"
	elif game.state == "dialogue":
		if game._narrative_system.current_dialogue.is_empty(): game._narrative_system.start(game.current_dialogue_id if not game.current_dialogue_id.is_empty() else game.current_type)
		var node: Dictionary = game._narrative_system.node()
		var choices: Array = game._narrative_system.choices()
		for index in choices.size():
			var button: Button = game.dialogue_buttons[index]
			var prefix = ["A", "B", "X"][index] if game.vr_active else str(index + 1)
			button.text = "%s — %s" % [prefix, choices[index].get("text", "")]
			button.visible = true
		game.overlay.text = "%s\n\n«%s»" % [str(node.get("speaker", "{fish}")).replace("{fish}", game.current_fish), str(node.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)]
	if game.overlay.visible:
		# Label grows to its wrapped text's minimum size. Grow its paper panel too,
		# otherwise long dialogue and journal entries spill outside the background.
		var screen = Vector2(game.vr_ui_viewport.size) if is_instance_valid(game.vr_ui_viewport) else game.get_viewport().get_visible_rect().size
		var required_height = game.overlay.get_combined_minimum_size().y + (112.0 if dialogue_open else 48.0)
		var height = minf(maxf(game.overlay_background.size.y, required_height), screen.y - 48.0)
		game.overlay_background.size.y = height
		game.overlay_background.position.y = screen.y - height - 24.0 if game.state == "dialogue" else (screen.y - height) * 0.5
		game.overlay.position.y = game.overlay_background.position.y + 24.0
		if dialogue_open:
			var count = game._narrative_system.choices().size()
			var gap := 10.0
			var width = (game.overlay_background.size.x - 64.0 - gap * (count - 1)) / count
			for index in count:
				var button: Button = game.dialogue_buttons[index]
				button.position = game.overlay_background.position + Vector2(32.0 + index * (width + gap), height - 64.0)
				button.size = Vector2(width, 42.0)
	if game.state == "reeling":
		game.bar.value = game.progress * 100.0
	if game.riding and game.state == "idle":
		var zone_index = game._nearest_fishing_zone()
		var location_name: String = game.ZONES[zone_index].name if zone_index >= 0 else "Озеро"
		game.prompt.text = "%s   •   WASD — плыть   |   F — ловить   |   M — карта   |   E — выйти у берега" % location_name
	elif game.state == "bite":
		game.prompt.text = "ПОКЛЁВКА! Нажми F сейчас"
	elif game.state == "casting":
		game.prompt.text = "Заброс: леска летит к воде"
	elif game.state == "reeling":
		game.prompt.text = "Мышь — веди круг за рыбой на воде   |   Пробел — сматывать"
	if game.vr_active:
		game.prompt.text = "Левый стик — движение   |   X — действие   |   Y — карта   |   A — книга"
		if game.riding and game.state == "idle":
			game.prompt.text = "Курок №5 у весла — взять или отпустить; у удочки — взять" if not game.rod_mode else "Удерживай курок и взмахни удочкой для заброса; L3/R3 — положить"
		elif game.state == "bite":
			game.prompt.text = "ПОКЛЁВКА! Другой рукой удерживай курок №5 у катушки"
		elif game.state == "reeling":
			game.prompt.text = "Держи курок №5, веди удочку за рыбой и крути катушку"
		if game.book_open:
			game.overlay.text = game.overlay.text.replace("Tab — закрыть книгу", "A — закрыть книгу")
		if game.vr_simulator and game.state != "dialogue":
			game.prompt.text = "SIM: 3/4 — L3/R3, 5/6 — курки  •  пробел + взмах — заброс" if game.riding else "SIM: WASD / мышь  •  X — действие  •  Y — карта"

func _show_message(text: String, duration: float) -> void:
	if game.vr_active:
		text = text.replace("Нажми F, чтобы подсечь!", "Поднеси другую руку к катушке и удерживай курок №5!")
		text = text.replace("клавишей M", "кнопкой Y")
		text = text.replace("E: книга", "X: книга")
	game.message = text
	game.message_time = duration
