extends RefCounted

var game
var box_pages := 1
var lid_label: Label3D
var previous_view: Transform3D
var loaded_fish: Node3D
var lid_light: OmniLight3D
var moving_fish: Node3D
var close_hand := [false,false]

func near_lid(index: int) -> bool:
	if not game.riding or game.state != "idle" or game.book_open or game.map_open: return false
	if game.vr_holding_oar[index] or game.vr_rod_hand == index: return false
	var hand: Node3D = game.left_controller if index == 0 else game.right_controller
	var local: Vector3 = game.box_lid.to_local(hand.global_position)
	var closest := local.clamp(Vector3(-0.26,0,0), Vector3(0.26,0.10,0.35))
	return closest.distance_to(local) <= 0.15

func highlight_lid() -> void:
	lid_light.visible = false
	for i in 2:
		var near := near_lid(i)
		if near and not close_hand[i]: game._vr_system.hand_haptic(i,0.16,0.045)
		close_hand[i] = near
		if near: lid_light.visible = true

func show_contents(names: Array) -> void:
	for child in loaded_fish.get_children():
		loaded_fish.remove_child(child)
		child.queue_free()
	for i in names.size():
		var fish: Node3D = game._world_system.fish_copy(names[i], loaded_fish)
		var bounds: AABB = game._world_system._asset_bounds(fish)
		fish.scale *= 0.125 / maxf(bounds.size[bounds.get_longest_axis_index()], 0.001)
		fish.position = Vector3((i%3-1)*0.145,0.12,0.10+floori(i/3.0)*0.14)

func _init(owner): game = owner

var anchor: Node3D
var last_context := ""

func setup_anchor() -> void:
	anchor = Node3D.new()
	anchor.name = "WorldInterface"
	game.add_child(anchor)
	game.fish_display.reparent(anchor, false)
	if is_instance_valid(game.vr_ui_screen):
		game.vr_ui_screen.reparent(anchor, false)
	position_vr_ui()

func sync_anchor() -> void:
	if not is_instance_valid(anchor): return
	var context := "boat" if game.riding else "land"
	if game.state == "dialogue": context = "dialogue"
	elif game.map_open: context = "map"
	elif game.book_open: context = "book"
	elif game.sleep_open: context = "sleep"
	elif game.box_open: context = "box"
	elif game.tuning_open: context = "tuning"
	if context != last_context:
		last_context = context
		position_vr_ui()

func position_vr_ui() -> void:
	if not is_instance_valid(anchor): return
	# Follow locomotion only. A conversation stays at its original world pose.
	var parent: Node3D = game if game.state == "dialogue" else game.player
	if anchor.get_parent() != parent: anchor.reparent(parent, false)
	anchor.global_transform = game.camera.global_transform.orthonormalized()
	if is_instance_valid(game.vr_ui_screen):
		var screen: MeshInstance3D = game.vr_ui_screen
		var reading: bool = game.map_open or game.book_open
		if game.sleep_open and is_instance_valid(game.watch_label):
			# The watch face supplies both orientation and position.
			if screen.get_parent() != game.watch_label: screen.reparent(game.watch_label, false)
			screen.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.26), Vector3(0,0,0.008))
			return
		if screen.get_parent() != anchor: screen.reparent(anchor, false)
		var distance: float = minf(game.ui_distance, 0.85) if reading else game.ui_distance
		var scale_factor := 0.62 if reading else 1.0
		if game.state == "dialogue" and not game._menu_system.root.visible:
			scale_factor = 1.35
		screen.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), Vector3(0, -0.07, -distance))
		var ratio: float = game.ui_distance / 2.0
		game.fish_display.position.z = -game.ui_distance
		game.fish_display.scale = Vector3.ONE * ratio
		game._world_system.catch_height = 0.45 * ratio
		game.fish_display.position.y = game._world_system.catch_height

var alarm_ready := false

func alarm_input() -> void:
	if not game.vr_active: return
	var axis: float = game.left_controller.get_vector2("primary").x
	if absf(axis) < 0.3: alarm_ready = true
	if alarm_ready and absf(axis) > 0.7:
		game.wake_hour = posmod(game.wake_hour + int(signf(axis)),24)
		alarm_ready = false
		update_sleep_panel()

func show_sleep() -> void:
	if game.riding or game.state != "idle": return
	position_vr_ui()
	game.wake_hour = (ceili(game.clock_minutes / 60) + 8) % 24
	game.sleep_open = true
	update_sleep_panel()

func update_sleep_panel() -> void:
	if not is_instance_valid(game.sleep_panel): return
	game.sleep_panel.visible = game.sleep_open
	game._update_ui()
	if is_instance_valid(game.watch_label):
		game.watch_label.text = "↑%02d:00" % game.wake_hour if game.sleep_open else ""
		position_vr_ui()
	game.sleep_panel.text = ""
	game.sleep_panel.queue_redraw()

func draw_alarm() -> void:
	var panel: Label = game.sleep_panel
	var center := panel.size * 0.5
	var ink := Color("102b35")
	var gold := Color("ffce79")
	var now := posmod(int(game.clock_minutes), 1440)
	var delay := posmod(game.wake_hour * 60 - now, 1440)
	if delay == 0: delay = 1440
	panel.draw_circle(center, 168, ink, true, -1, true)
	panel.draw_arc(center, 162, 0, TAU, 128, gold, 3, true)
	var start := PI/2 + TAU * now / 1440.0
	panel.draw_arc(center, 151, start, start + TAU * delay / 1440.0, 128, Color("7edbc5"), 6, true)
	for h in 24:
		var axis := Vector2.DOWN.rotated(TAU * h / 24)
		panel.draw_line(center + axis * 139, center + axis * 145, gold, 2, true)
		if h % 3 == 0:
			_dial_text(str(h), center + axis * 121, 17, gold)
	_dial_text("Сейчас %02d:%02d" % [now / 60, now % 60], center - Vector2(0,61), 18, Color.WHITE)
	_dial_text("‹  %02d:00  ›" % game.wake_hour, center - Vector2(0,13), 35, gold)
	_dial_text("Сон %d ч %02d мин" % [delay / 60, delay % 60], center + Vector2(0,32), 19, Color.WHITE)
	_dial_text("Энергия %d%%" % ceili(game.energy), center + Vector2(0,66), 16, Color("7edbc5"))
	if not game.vr_active:
		_dial_text("← →   Время       Enter   Спать       Esc   Отмена", center + Vector2(0,202), 20, Color.WHITE)

func _dial_text(value: String, at: Vector2, height: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	game.sleep_panel.draw_string(font, at + Vector2(-width/2, height*0.35), value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)

func sleep_confirm() -> void:
	if not game.sleep_open: return
	var target_minutes = float(game.wake_hour * 60)
	var current = fposmod(game.clock_minutes, 1440.0)
	var duration = fposmod(target_minutes - current, 1440.0)
	if duration < 1.0: duration = 1440.0
	game.clock_minutes += duration
	game.energy = minf(100.0, game.energy + duration / 60.0 * 12.5)
	game.sleep_open = false
	update_sleep_panel()
	game._show_message("Вы проснулись. Энергия восстановлена.", 5)
	game._save_game()

func setup_box_panel() -> void:
	lid_label = Label3D.new()
	game.box_lid.add_child(lid_label)
	lid_label.position = Vector3(0, -0.036, 0.18)
	lid_label.rotation.x = PI / 2.0
	lid_label.font_size = 30
	lid_label.pixel_size = 0.0011
	lid_label.outline_size = 9
	lid_label.hide()
	loaded_fish = Node3D.new()
	game.box_lid.get_parent().add_child(loaded_fish)
	loaded_fish.position = game.box_lid.position - Vector3.UP*0.25
	lid_light = OmniLight3D.new()
	lid_light.position = Vector3(0,0.16,0.18)
	lid_light.omni_range = 0.48
	lid_light.visible = false
	game.box_lid.add_child(lid_light)
func toggle_catch_box() -> void:
	if not game.riding or game.state != "idle" or game.book_open or game.map_open: return
	game.box_open = not game.box_open
	if game.box_open:
		position_vr_ui()
		if not game.vr_active:
			previous_view = game.camera.transform
			var target: Vector3 = game.box_lid.global_position
			game.camera.global_position = target + game.boat_hull.global_basis * Vector3(0,0.42,0.56)
			game.camera.look_at(target + Vector3.UP * 0.06)
			game.rod.hide()
	elif not game.vr_active:
		game.camera.transform = previous_view
		game.rod.show()
	if is_instance_valid(moving_fish): moving_fish.queue_free()
	lid_label.visible = game.box_open
	loaded_fish.visible = game.box_open
	game._update_ui()
	if game.box_open:
		game._vr_fishing_system.reset()
		game.box_page = 0
		update_box_panel()
		game.vr_oar_force = [0.0, 0.0]
		game.vr_oar_filtered = [0.0, 0.0]
		game.vr_row_tracking = [false, false]
	if is_instance_valid(game.box_lid):
		if is_instance_valid(game.box_tween): game.box_tween.kill()
		game.box_tween = game.create_tween()
		game.box_tween.tween_property(game.box_lid, "rotation:x", -1.35 if game.box_open else 0.0, 0.35)

func update_box_panel() -> void:
	var groups := {}
	for fish in game.pending_fish:
		var fish_name = str(fish.get("name", "Рыба"))
		groups[fish_name] = int(groups.get(fish_name, 0)) + 1
	var names: Array[String] = []
	for fish_name in groups: names.append("%s × %d" % [fish_name, groups[fish_name]])
	var page_count = maxi(1, ceili(float(names.size()) / 5.0))
	box_pages = page_count
	game.box_page = posmod(game.box_page, page_count)
	var page = names.slice(game.box_page * 5, game.box_page * 5 + 5)
	var navigation = "\n‹   ›" if page_count > 1 else ""
	var longest := 1
	for line in page: longest = maxi(longest, line.length())
	lid_label.pixel_size = minf(0.0012, minf(0.46 / (longest * 19.0), 0.30 / ((page.size()+2) * 42.0)))
	show_contents(groups.keys().slice(game.box_page * 5, game.box_page * 5 + 5))
	lid_label.text = "Рыб: %d    ·    %d/%d\n%s%s" % [game.pending_fish.size(), game.box_page + 1, page_count, "\n".join(page) if not page.is_empty() else "Пока пусто", navigation]

func change_box_page(direction: int) -> void:
	if not game.box_open: return
	game.box_page += direction
	update_box_panel()

func store_animation() -> void:
	if not is_instance_valid(game.box_lid): return
	if is_instance_valid(game.box_tween): game.box_tween.kill()
	var model: Node3D = (game.boss_model if game.current_type == "boss" else game.fish_model).duplicate()
	moving_fish = model
	game.add_child(model)
	model.visible = true
	model.global_transform = game.fish_display.global_transform
	model.scale = Vector3.ONE * 0.28
	var target: Vector3 = game.box_lid.to_global(Vector3(0,0,0.17))
	game.box_tween = game.create_tween()
	game.box_tween.tween_property(game.box_lid,"rotation:x",-1.35,0.28)
	game.box_tween.tween_property(model,"global_position",target + Vector3.UP*0.4,0.48)
	game.box_tween.tween_property(model,"global_position",target,0.22)
	game.box_tween.tween_callback(model.queue_free)
	game.box_tween.tween_property(game.box_lid,"rotation:x",0.0,0.3)
