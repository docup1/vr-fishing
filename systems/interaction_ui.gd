extends RefCounted

var game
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

func show_contents() -> void:
	for child in loaded_fish.get_children(): child.queue_free()
	for i in mini(9,game.pending_fish.size()):
		var fish: Node3D = game._world_system._make_downloaded_fish(loaded_fish)
		fish.scale = Vector3.ONE * 0.15
		fish.position = Vector3((i%3-1)*0.14,0.06+floori(i/3.0)*0.05,0.13 if i%2 else 0.21)

func _init(owner): game = owner

func position_vr_ui() -> void:
	if not is_instance_valid(game.vr_ui_screen) or not is_instance_valid(game.camera): return
	var forward = -game.camera.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01: forward = -game.xr_origin.global_basis.z
	forward = forward.normalized()
	var target: Vector3 = game.camera.global_position + forward * game.ui_distance
	target.y = game.camera.global_position.y - 0.1
	game.vr_ui_screen.global_position = target
	# QuadMesh displays its front on +Z; look_at defaults to -Z.
	game.vr_ui_screen.look_at(Vector3(game.camera.global_position.x, target.y, game.camera.global_position.z), Vector3.UP, true)

func setup_sleep_panel() -> void:
	game.sleep_panel = Label.new()
	game.sleep_panel.position = Vector2(325, 180)
	game.sleep_panel.size = Vector2(630, 300)
	game.sleep_panel.add_theme_font_size_override("font_size", 26)
	game.sleep_panel.add_theme_color_override("font_color", Color(0.16, 0.18, 0.14))
	game.sleep_panel.add_theme_stylebox_override("normal", game._ui_system._panel_style(Color(0.94, 0.89, 0.76, 0.98), Color(0.50, 0.40, 0.27), 12))
	game.sleep_panel.visible = false
	game.ui_root.add_child(game.sleep_panel)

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
	if is_instance_valid(game.watch_label) and game.sleep_open:
		game.watch_label.text = "↑%02d:00" % game.wake_hour
	game.sleep_panel.text = "   БУДИЛЬНИК\n\n   Проснуться в %02d:00\n\n   ← / → — время     Enter — спать     Esc — отмена\n   VR: левый стик — время     A — спать     B — отмена" % game.wake_hour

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
	loaded_fish = Node3D.new()
	game.box_lid.get_parent().add_child(loaded_fish)
	loaded_fish.position = game.box_lid.position - Vector3.UP*0.25
	lid_light = OmniLight3D.new()
	lid_light.position = Vector3(0,0.16,0.18)
	lid_light.omni_range = 0.48
	lid_light.visible = false
	game.box_lid.add_child(lid_light)
	game.box_panel = Label.new()
	game.box_panel.position = Vector2(325, 145)
	game.box_panel.size = Vector2(630, 400)
	game.box_panel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game.box_panel.add_theme_font_size_override("font_size", 24)
	game.box_panel.add_theme_color_override("font_color", Color(0.16, 0.18, 0.14))
	game.box_panel.add_theme_stylebox_override("normal", game._ui_system._panel_style(Color(0.94, 0.89, 0.76, 0.98), Color(0.50, 0.40, 0.27), 12))
	game.box_panel.visible = false
	game.ui_root.add_child(game.box_panel)

func toggle_catch_box() -> void:
	if not game.riding or game.state != "idle" or game.book_open or game.map_open: return
	game.box_open = not game.box_open
	if game.box_open:
		position_vr_ui()
		show_contents()
	if is_instance_valid(moving_fish): moving_fish.queue_free()
	game.box_panel.visible = game.box_open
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
	game.box_page = posmod(game.box_page, page_count)
	var page = names.slice(game.box_page * 5, game.box_page * 5 + 5)
	var navigation = ("\n   X / Y — страницы" if game.vr_active else "\n   ← / → — страницы") if page_count > 1 else ""
	var close = "Курок у крышки — закрыть" if game.vr_active else "C / Esc — закрыть"
	game.box_panel.text = "   ЯЩИК С УЛОВОМ   %d / %d\n\n   Рыб: %d\n\n   %s%s\n   %s" % [game.box_page + 1, page_count, game.pending_fish.size(), "\n   ".join(page) if not page.is_empty() else "Пока пусто", navigation, close]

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
