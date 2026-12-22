extends RefCounted

const MapMarker = preload("res://map_marker.gd")
var game
const INK := Color("102b35")
const PAPER := Color("fff4d8")
const GOLD := Color("ffd075")
const MINT := Color("99dfca")
var layout_key := []
var visited: Dictionary = {}
var journal_index: Label
var last_page := -1
var speaker: Label
var shade: ColorRect
var camera_notice: Label
var camera_hud: MeshInstance3D

func update_camera_hud() -> void:
	if not is_instance_valid(camera_hud): return
	var quad := camera_hud.mesh as QuadMesh
	var dimensions := Vector2(game.tuning.hud_width, game.tuning.hud_height)
	if not quad.size.is_equal_approx(dimensions): quad.size = dimensions
	if not is_equal_approx(camera_hud.position.y, game.tuning.hud_y):
		camera_hud.position.y = game.tuning.hud_y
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
		material.no_depth_test = false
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
		if is_instance_valid(game.vr_ui_viewport):
			# Controller hints stay in the headset's field of view even when
			# the dialogue or menu is anchored elsewhere in the world.
			var hint_view := SubViewport.new()
			hint_view.size = game.vr_ui_viewport.size
			hint_view.transparent_bg = true
			hint_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			game.add_child(hint_view)
			hint_view.add_child(hints)
			hints.size = Vector2(hint_view.size)
			var hud := MeshInstance3D.new()
			hud.name = "ControllerHints"
			camera_hud = hud
			var quad := QuadMesh.new()
			# Use a larger angular area than the world panel so hints remain
			# readable near the edge of the headset view.
			quad.size = Vector2(3.8, 2.1375)
			hud.mesh = quad
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_texture = hint_view.get_texture()
			material.no_depth_test = true
			material.render_priority = 125
			hud.material_override = material
			hud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			game.camera.add_child(hud)
			hud.position = Vector3(0, 0, -2.0)
			camera_notice = Label.new()
			camera_notice.name = "CameraNotice"
			camera_notice.position = Vector2(290, 135)
			camera_notice.size = Vector2(700, 80)
			camera_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			camera_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			camera_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			camera_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
			camera_notice.add_theme_font_size_override("font_size", 26)
			camera_notice.add_theme_color_override("font_color", PAPER)
			camera_notice.add_theme_color_override("font_outline_color", INK)
			camera_notice.add_theme_constant_override("outline_size", 7)
			camera_notice.hide()
			hint_view.add_child(camera_notice)
		else:
			game.ui_root.add_child(hints)
	for i in 3:
		var button = game.ui_root.get_node("Answer"+str(i))
		button.pressed.connect(game._choose_dialogue.bind(i))
		game.dialogue_buttons.append(button)
	_skin()
	game.map_camera = game.map_viewport.get_node("map_camera")
	game.map_camera.size = game.world_definition.map_extent
	game.map_camera.position = Vector3(game.world_definition.map_center.x,120,game.world_definition.map_center.y)
	game.map_marker.clip_contents = true
	game.map_marker.game = game
	game.map_marker.tracked_camera = game.camera
	game.map_marker.map_camera = game.map_camera
	for zone in game.ZONES: game.map_marker.zone_centers.append(zone.center)
	_layout_ui()

func style_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 26 if game.vr_active else 19)

func _skin() -> void:
	shade = ColorRect.new()
	shade.color = Color("06192875")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.ui_root.add_child(shade)
	game.ui_root.move_child(shade, 0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.bar.hide()
	var wood: Theme = game.ui_root.theme
	game.sleep_panel.size = Vector2(560, 440)
	game.sleep_panel.draw.connect(game._interaction_ui.draw_alarm)
	for panel in [game.box_panel, game.ui_root.get_node("Menu")]:
		var style := wood.get_stylebox("panel", "Panel").duplicate() as StyleBoxTexture
		style.set_content_margin_all(24 if panel is PanelContainer else 16)
		panel.add_theme_stylebox_override("panel" if panel is PanelContainer else "normal", style)
	for label in [game.prompt, game.info]:
		label.add_theme_constant_override("outline_size", 6)
		label.add_theme_color_override("font_outline_color", INK)
	journal_index = _label(game.overlay_background, Vector2(32,32), 19)
	journal_index.theme_type_variation = &"LakePaperText"
	game.overlay_background.draw.connect(_draw_binding)
	speaker = _label(game.overlay, Vector2.ZERO, 22)
	speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speaker.add_theme_color_override("font_color", GOLD)
	speaker.add_theme_color_override("font_outline_color", INK)
	speaker.add_theme_constant_override("outline_size", 7)
	for button in game.dialogue_buttons:
		style_button(button)
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_color_override("font_color", PAPER)
		button.add_theme_color_override("font_outline_color", INK)
		button.add_theme_constant_override("outline_size", 6)
	game.progress_title.add_theme_color_override("font_color", PAPER)
	game.progress_title.add_theme_color_override("font_outline_color", INK)
	game.progress_title.add_theme_constant_override("outline_size", 6)

func _draw_binding() -> void:
	var panel: Panel = game.overlay_background
	var x: float = panel.size.x * 0.39
	for i in 12:
		var color := Color(0.26,0.12,0.05,0.22 * (1.0-i/12.0))
		for sign_value in [-1,1]:
			var px: float = x + i * sign_value
			panel.draw_line(Vector2(px,7),Vector2(px,panel.size.y-7),color,1)
	panel.draw_line(Vector2(32,76), Vector2(x-30,76), Color("9b643a"),2)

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
	var key := [screen, game.riding, game.state, game.book_open, game.book_page, game.map_open, game.vr_active, game.current_dialogue_id, game._narrative_system.current_node]
	if key == layout_key: return
	layout_key = key
	var margin = 24.0
	var small_screen = screen.x < 980.0 or screen.y < 560.0
	var vr_boat_hud: bool = game.vr_active and game.riding
	game.prompt.add_theme_font_size_override("font_size", 16 if vr_boat_hud else (14 if small_screen else 18))
	game.hud.add_theme_font_size_override("font_size", 15 if small_screen else 19)
	game.overlay.add_theme_font_size_override("font_size", 16 if small_screen else (27 if game.vr_active else 21))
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
	var progress_width := roundf(clampf(screen.x * 0.19, 150.0, 260.0))
	game.bar.position = Vector2((screen.x - progress_width) * 0.5, screen.y - 34)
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
	if not game._catch_presentation.active(): game._interaction_ui.sync_anchor()
	shade.visible = not game.vr_active and (game.book_open or game.map_open or game.sleep_open)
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
	for item in [game.hud, game.hud_title, game.hud_background, game.prompt, game.prompt_background, game.progress_title]:
		item.hide()
	game.bar.hide()
	var clear_view: bool = game.state == "idle" and not (game.book_open or game.map_open or game.sleep_open or game.box_open or game.tuning_open)
	if clear_view and not game.vr_active and game.message.is_empty():
		var action: String = game._boat_system.nearby_action()
		if not action.is_empty():
			game.prompt.text = action + "   [E]"
			var target: Vector3 = game.boat.global_position + Vector3.UP * 0.8
			if action == "Читать": target = game.world_definition.book_position
			elif action == "Отдохнуть": target = game.world_definition.bed_position + Vector3.UP * 0.55
			elif action == "Спать в палатке": target = game._boat_system.nearby_tent().global_position + Vector3.UP
			if game.camera.is_position_in_frustum(target):
				var point: Vector2 = game.camera.unproject_position(target)
				var extent: Vector2 = game.get_viewport().get_visible_rect().size
				var center := point.clamp(Vector2(120,60), extent - Vector2(120,60))
				game.prompt.position = center - game.prompt.size * 0.5 - Vector2(0,30)
				game.prompt.visible = true
	if clear_view and not game.vr_active and Input.is_physical_key_pressed(KEY_T):
		var minutes := posmod(int(game.clock_minutes), 1440)
		game.prompt.position = game.prompt_background.position + Vector2(14,12)
		game.prompt.text = "%02d:%02d    ·    Энергия %d%%" % [minutes / 60, minutes % 60, ceili(game.energy)]
		game.prompt.visible = true
	if not game.vr_active: game.rod.visible = game.riding and (clear_view or game.state in ["casting","waiting","bite","reeling"])
	if clear_view and game.riding and game.message.is_empty():
		var zone: int = game._nearest_fishing_zone()
		if zone >= 0 and not visited.has(zone):
			visited[zone] = true
			_show_message("✦   " + str(game.ZONES[zone].name) + "   ✦", 3.2)
			game._audio_system.play_discovery()
	game.info.text = game.message
	game.info.visible = clear_view and not game.message.is_empty()
	game.info_background.visible = false
	game.info.modulate.a = clampf(game.message_time * 3.0, 0, 1)
	if game.message.begins_with("✦"): game.info.modulate.a *= clampf((3.2-game.message_time)*3,0,1)
	if is_instance_valid(camera_notice):
		camera_notice.text = game.info.text
		camera_notice.modulate.a = game.info.modulate.a
		camera_notice.visible = game.info.visible and (not is_instance_valid(game._menu_system.root) or not game._menu_system.root.visible)
		game.info.hide()
	game.fish_display.visible = game.state == "dialogue" and not game._catch_presentation.hide_source_fish()
	if game.fish_display.visible:
		var ratio: float = game.ui_distance / 2.0 if is_instance_valid(game.vr_ui_screen) else 1.0
		game.fish_display.scale = Vector3.ONE * ratio * (0.48 if is_instance_valid(game.vr_ui_screen) else 0.8)
		game._world_system.catch_height = -0.10 * ratio
		game.fish_display.position.y = game._world_system.catch_height + 0.018 * sin(game.water_time * 2.0)
	if game.fish_display.visible: game._world_system.display_species()
	game.fish_model.visible = game.current_type not in ["boss", "rescue"] or (game.current_type == "rescue" and game.story_flags.get("rescue_freed", false))
	game.boss_model.visible = game.current_type == "boss"
	game.rescue_cage.visible = game.current_type == "rescue" and not game.story_flags.get("rescue_freed", false)
	game.overlay.visible = game.book_open or game.state == "dialogue"
	game.overlay_background.visible = game.book_open
	speaker.visible = dialogue_open
	game.overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if game.overlay.visible:
		game.overlay.theme_type_variation = &"LakeSpeech" if dialogue_open else &"LakePaperText"
	game.map_background.visible = game.map_open
	game.map_title.visible = game.map_open
	game.map_legend.visible = game.map_open
	game.map_footer.visible = game.map_open
	game.map_image.visible = game.map_open
	game.map_marker.visible = game.map_open
	game.map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if game.map_open:
		game.map_marker.explore()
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
		var pages: Array = game._narrative_system.ordered_journal_entries()
		game.book_page = clampi(game.book_page, 0, maxi(0, pages.size()-1))
		var split: float = game.overlay_background.size.x * 0.39
		journal_index.size.x = split - 56
		journal_index.text = "ДНЕВНИК РЫБАКА\n\n\nИстории     %d / %d\nГлавари     %d / %d\nТрофеи     %d\nВ лодке     %d\n\nЭнергия    %d%%" % [game._story_count(), game._story_total(), game.caught_bosses.size(), game.ZONES.size(), game.stored_fish.size(), game.pending_fish.size(), ceili(game.energy)]
		if not game.vr_active: journal_index.text += "\n\n←  →   Листать\nTab    Закрыть"
		game.overlay.position.x = game.overlay_background.position.x + split + 28
		game.overlay.size.x = game.overlay_background.size.x - split - 56
		game.overlay.add_theme_font_size_override("font_size", 18)
		game.overlay.text = "Первая запись\n\nЗдесь появятся истории рыб, которых ты отпустишь." if pages.is_empty() else "Запись %d / %d\n\n%s" % [game.book_page + 1, pages.size(), pages[game.book_page]]
		if last_page != game.book_page:
			last_page = game.book_page
			game.overlay.modulate.a = 0.3
			game.overlay.create_tween().tween_property(game.overlay,"modulate:a",1.0,0.2)
	elif game.state == "dialogue":
		if game._narrative_system.current_dialogue.is_empty(): game._narrative_system.start(game.current_dialogue_id if not game.current_dialogue_id.is_empty() else game.current_type)
		var node: Dictionary = game._narrative_system.node()
		var choices: Array = game._narrative_system.choices()
		for index in choices.size():
			var button: Button = game.dialogue_buttons[index]
			var prefix = ["A", "B", "X"][index] if game.vr_active else str(index + 1)
			button.text = choices[index].get("text","") if game.vr_active else "›  %s   %s" % [prefix, choices[index].get("text", "")]
			button.visible = true
		speaker.text = str(node.get("speaker", "{fish}")).replace("{fish}", game.current_fish) + ":"
		game.overlay.text = "«%s»" % str(node.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)
		if game._narrative_system.deciding:
			speaker.text = game.current_fish
			game.overlay.text = ""
		var font: Font = game.overlay.get_theme_font("font")
		var pixels: int = game.overlay.get_theme_font_size("font_size")
		speaker.add_theme_font_size_override("font_size", pixels)
		var prefix_width := ceilf(font.get_string_size(speaker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
		var gap := ceilf(pixels * 0.35)
		var available: float = game.overlay_background.size.x - 64.0
		var line_width := ceilf(font.get_string_size(game.overlay.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
		var body_width := minf(line_width, available - prefix_width - gap)
		var offset := prefix_width + gap
		game.overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		game.overlay.size.x = body_width
		game.overlay.position.x = roundf(game.overlay_background.position.x + (game.overlay_background.size.x - body_width + offset) * 0.5)
		speaker.position = Vector2(-offset, 0)
		speaker.size = Vector2(prefix_width, 0)
	if game.overlay.visible:
		# Label grows to its wrapped text's minimum size. Grow its paper panel too,
		# otherwise long dialogue and journal entries spill outside the background.
		var screen = Vector2(game.vr_ui_viewport.size) if is_instance_valid(game.vr_ui_viewport) else game.get_viewport().get_visible_rect().size
		var required_height = game.overlay.get_combined_minimum_size().y + ((210.0 if game.vr_active else 112.0) if dialogue_open else 48.0)
		var height = minf(maxf(game.overlay_background.size.y, required_height), screen.y - 48.0)
		if dialogue_open and not game._narrative_system.deciding:
			height = screen.y - 48.0
		game.overlay_background.size.y = height
		game.overlay_background.position.y = screen.y - height - 24.0 if game.state == "dialogue" else (screen.y - height) * 0.5
		game.overlay.position.y = game.overlay_background.position.y + 24.0
		game.overlay.size.y = height - 48.0
		if dialogue_open:
			var count = game._narrative_system.choices().size()
			var gap := 10.0
			var width = (game.overlay_background.size.x - 64.0 - gap * (count - 1)) / count
			for index in count:
				var button: Button = game.dialogue_buttons[index]
				button.position = game.overlay_background.position + Vector2(32.0 + index * (width + gap), height - 64.0)
				button.size = Vector2(width, 42.0)
	if game.vr_active:
		game.map_footer.visible = false
		if game._catch_presentation.show_choices() and game.current_type != "rescue" and not game.vr_simulator:
			for button in game.dialogue_buttons: button.hide()
		if game.book_open: game.overlay.text = game.overlay.text.split("Tab —")[0]
	if game._catch_presentation.active() and not game._catch_presentation.show_choices():
		for control in [game.overlay, game.overlay_background, speaker]:
			control.hide()
		for button in game.dialogue_buttons: button.hide()

func _show_message(text: String, duration: float) -> void:
	if game.vr_active:
		text = text.replace("Нажми F, чтобы подсечь!", "Поднеси свободную руку к катушке!")
		text = text.replace("клавишей M", "кнопкой Y")
		text = text.replace("E: книга", "X: книга")
	game.message = text
	game.message_time = duration
