extends RefCounted

const MapMarker = preload("res://map_marker.gd")
var game
const INK := Color("102b35")
const PAPER := Color("fff4d8")
const GOLD := Color("ffd075")
const MINT := Color("99dfca")
var shade: ColorRect
var dialogue_mouse_active := false
var dialogue_previous_mouse_mode := Input.MOUSE_MODE_VISIBLE

func _init(owner):
	game = owner

func _build_ui() -> void:
	var layer = game.get_node("HUD")
	layer.visible = true
	layer.layer = 2
	if game.rokid_mode:
		game.rokid_ui_viewport = SubViewport.new()
		game.rokid_ui_viewport.size = Vector2i(1280, 720)
		game.rokid_ui_viewport.transparent_bg = true
		game.rokid_ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		game.add_child(game.rokid_ui_viewport)
		layer.reparent(game.rokid_ui_viewport)
	elif game.vr_active and not game.vr_simulator:
		game.vr_ui_viewport = SubViewport.new()
		game.vr_ui_viewport.size = Vector2i(1280, 720)
		game.vr_ui_viewport.transparent_bg = true
		game.vr_ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		game.add_child(game.vr_ui_viewport)
		layer.reparent(game.vr_ui_viewport)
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
		game.camera.add_child(ui_screen)
	game.ui_root = layer.get_node("Interface")
	for key in "hud_background hud_title hud prompt_background prompt info_background info overlay_background overlay bar progress_title map_background map_title map_legend map_footer map_viewport map_image map_marker box_panel sleep_panel".split(" "):
		game.set(key, game.ui_root.get_node(key))
	if game.vr_active:
		game._interaction_ui.setup_anchor()
		var hints = preload("res://systems/quest_hints.gd").new()
		hints.game = game
		game.ui_root.add_child(hints)
	for i in 3:
		var button = game.ui_root.get_node("Answer"+str(i))
		button.pressed.connect(game._choose_dialogue.bind(i))
		game.dialogue_buttons.append(button)
	_skin()
	game.map_camera = game.map_viewport.get_node("map_camera")
	game.map_camera.size = game.world_definition.map_extent
	game.map_camera.position = Vector3(game.world_definition.map_center.x,120,game.world_definition.map_center.y)
	game.map_marker.game = game
	game.map_marker.tracked_camera = game.camera
	game.map_marker.map_camera = game.map_camera
	for zone in game.ZONES: game.map_marker.zone_centers.append(zone.center)
	_layout_ui()

func style_button(button: Button) -> void:
	for state in ["normal", "disabled", "hover", "focus", "pressed"]:
		var active: bool = state in ["hover", "focus", "pressed"]
		var fill := GOLD if active else Color("23515a")
		if state == "disabled": fill = Color("193740")
		if state == "pressed": fill = MINT
		var style := _panel_style(fill, GOLD if active else Color("47747a"), 9)
		style.shadow_size = 0
		if active: style.border_width_left = 6
		button.add_theme_stylebox_override(state, style)
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		button.add_theme_color_override(key, INK if active else (Color("a7baba") if state == "disabled" else PAPER))
	button.add_theme_color_override("font_hover_pressed_color", INK)
	button.add_theme_font_size_override("font_size", 21 if game.vr_active else 19)

func _skin() -> void:
	shade = ColorRect.new()
	shade.color = Color("06192896")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.ui_root.add_child(shade)
	game.ui_root.move_child(shade, 0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for panel in [game.hud_background, game.prompt_background, game.info_background, game.overlay_background, game.map_background, game.sleep_panel, game.box_panel, game.ui_root.get_node("Menu")]:
		var style := _panel_style(Color("102b35f7"), Color("528080"), 16)
		style.border_width_top = 3
		style.border_color = GOLD if panel in [game.overlay_background, game.info_background, game.ui_root.get_node("Menu")] else MINT
		if panel is PanelContainer: style.set_content_margin_all(24)
		if panel is Label: style.set_content_margin_all(16)
		panel.add_theme_stylebox_override("normal" if panel is Label else "panel", style)
	for label in [game.hud, game.prompt, game.info, game.overlay, game.map_legend, game.map_footer, game.sleep_panel, game.box_panel, game.ui_root.get_node("Menu/Column/status")]:
		label.add_theme_color_override("font_color", PAPER)
	for label in [game.hud_title, game.map_title, game.ui_root.get_node("Menu/Column/title")]:
		label.add_theme_color_override("font_color", GOLD)
	for button in game.dialogue_buttons: style_button(button)
	game.bar.add_theme_stylebox_override("background", _panel_style(INK, INK))
	game.bar.add_theme_stylebox_override("fill", _panel_style(MINT, MINT))
	game.progress_title.add_theme_color_override("font_color", PAPER)
	game.progress_title.add_theme_color_override("font_outline_color", INK)
	game.progress_title.add_theme_constant_override("outline_size", 6)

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
	game.overlay.add_theme_font_size_override("font_size", 16 if small_screen else (23 if game.vr_active else 21))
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
	var panel_height = minf(280.0 if game.vr_active else 210.0, screen.y - margin * 2.0) if dialogue else minf(390.0, screen.y - margin * 2.0)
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
	game._interaction_ui.sync_anchor()
	shade.visible = game.book_open or game.map_open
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
	game.hud.text = "%02d:%02d     Энергия  %d%%\nИстории  %d/%d    Главари  %d/%d    Улов  %d" % [total_minutes / 60, total_minutes % 60, int(game.energy), game._story_count(), game._story_total(), game.caught_bosses.size(), game.ZONES.size(), game.pending_fish.size()]
	if game.vr_active:
		game.hud_background.size = Vector2(225, 64)
		game.hud_title.text = ""
		game.hud.position = game.hud_background.position + Vector2(18,14)
		game.hud.size = Vector2(190,36)
		game.hud.add_theme_font_size_override("font_size",24)
		game.hud.text = "Энергия   %d%%" % ceili(game.energy)
		game.hud.add_theme_color_override("font_color", Color("ff9887") if game.energy <= 10 else (GOLD if game.energy <= 30 else MINT))
	game.info.text = game.message
	game.info.visible = not game.message.is_empty() and game.state != "dialogue" and not game.book_open and not game.map_open
	game.info_background.visible = game.info.visible
	game.prompt.text = "WASD — движение   |   Мышь — обзор   |   E — действие   |   Tab — книга   |   M — карта"
	game.bar.visible = game.state == "reeling" and not game.vr_active
	game.progress_title.visible = game.bar.visible
	game.fish_display.visible = game.state == "dialogue"
	if game.fish_display.visible: game._world_system.display_species()
	game.fish_model.visible = game.current_type not in ["boss", "rescue"] or (game.current_type == "rescue" and game.story_flags.get("rescue_freed", false))
	game.boss_model.visible = game.current_type == "boss"
	game.rescue_cage.visible = game.current_type == "rescue" and not game.story_flags.get("rescue_freed", false)
	game.prompt.visible = game.state != "dialogue" and not game.map_open and not game.book_open
	game.prompt_background.visible = game.prompt.visible
	game.hud.visible = not (game.map_open or game.book_open or dialogue_open)
	game.hud_title.visible = game.hud.visible and not game.vr_active
	game.hud_background.visible = game.hud.visible
	game.overlay.visible = game.book_open or game.state == "dialogue"
	game.overlay_background.visible = game.overlay.visible
	game.map_background.visible = game.map_open
	game.map_title.visible = game.map_open
	game.map_legend.visible = game.map_open
	game.map_footer.visible = game.map_open
	game.map_image.visible = game.map_open
	game.map_marker.visible = game.map_open
	game.map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if game.map_open:
		game.map_marker.queue_redraw()
		var names: Array[String] = []
		for index in game.ZONES.size():
			if game.map_marker.revealed(index): names.append("%d. %s" % [index + 1, str(game.ZONES[index].get("name", "Участок"))])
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
			button.text = choices[index].get("text","") if game.vr_active else "%s — %s" % [prefix, choices[index].get("text", "")]
			button.visible = true
		game.overlay.text = "%s\n\n«%s»" % [str(node.get("speaker", "{fish}")).replace("{fish}", game.current_fish), str(node.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)]
	if game.overlay.visible:
		# Label grows to its wrapped text's minimum size. Grow its paper panel too,
		# otherwise long dialogue and journal entries spill outside the background.
		var screen = Vector2(game.vr_ui_viewport.size) if is_instance_valid(game.vr_ui_viewport) else game.get_viewport().get_visible_rect().size
		var required_height = game.overlay.get_combined_minimum_size().y + ((210.0 if game.vr_active else 112.0) if dialogue_open else 48.0)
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
		game.prompt.visible = false
		game.prompt_background.visible = false
		game.map_footer.visible = false
		if game.book_open: game.overlay.text = game.overlay.text.split("Tab —")[0]
		if game.riding:
			game.info_background.position.y = 126
			game.info.position.y = 133
		else:
			game.info_background.position.y -= 36
			game.info.position.y -= 36

func _show_message(text: String, duration: float) -> void:
	if game.vr_active:
		text = text.replace("Нажми F, чтобы подсечь!", "Поднеси свободную руку к катушке!")
		text = text.replace("клавишей M", "кнопкой Y")
		text = text.replace("E: книга", "X: книга")
	game.message = text
	game.message_time = duration
