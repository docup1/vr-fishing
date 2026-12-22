extends Control

const INK := Color("172e37")
const SUN := Color("ffbf43")
const SHELL := Color("fff7de")
var game
var cards := []
var hint_time := 0.0
var layout_key := Vector2.ZERO

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 25

func actions() -> Array:
	if game._catch_presentation.active() and not game._catch_presentation.show_choices(): return []
	var menu = game._menu_system
	if not menu or not is_instance_valid(menu.root) or game.tuning_open: return []
	if menu.root.visible:
		if menu.controller_guide.visible: return []
		return [["L","trigger","Выбор лучом"],["R","trigger","Выбор лучом"]]
	if game.sleep_open: return [["L","stick","Время"],["R","A","Спать"],["R","B","Отмена"]]
	if game.box_open:
		var contents := []
		for i in 2:
			if game._interaction_ui.near_lid(i): contents.append(["L" if i == 0 else "R","grip","Закрыть"])
		if game._interaction_ui.box_pages > 1:
			contents.append(["L","X","Назад"])
			contents.append(["L","Y","Дальше"])
		return contents
	if game.map_open: return [["L","X","Страница"],["L","Y","Закрыть"]]
	if game.book_open: return [["L","X","Назад"],["L","Y","Дальше"],["R","A","Закрыть"]]
	if game.state == "dialogue":
		var list := []
		var choices: Array = game._narrative_system.choices()
		for i in choices.size():
			list.append(["L" if i == 2 else "R",["A","B","X"][i],str(choices[i].get("text", ""))])
		return list
	if not game.riding:
		var action: String = game._boat_system.nearby_action()
		return [] if action.is_empty() else [["L","X",action]]
	var hints := []
	for i in 2:
		var side := "L" if i == 0 else "R"
		var hand: Node3D = game.left_controller if i == 0 else game.right_controller
		if game._interaction_ui.near_lid(i):
			hints.append([side,"grip","Открыть ящик"])
		elif game.rod_mode:
			if game.state == "bite" and i != game.vr_rod_hand:
				hints.append([side,"grip","Зажать и крутить" if game._vr_fishing_system.reel_in_reach else "К ручке катушки"])
			elif i == game.vr_rod_hand and game.state == "idle":
				hints.append([side,"trigger","Отпусти на взмахе"] if game.vr_trigger_pressed else [side,"","Замах назад и вперёд"])
		elif game.vr_holding_oar[i]:
			hints.append([side,"grip","Отпустить весло"])
		elif game._vr_system.nearest_handle(i, hand.global_position) >= 0:
			hints.append([side,"grip","Взять весло"])
		elif game._vr_fishing_system.can_pick_up(i,0.25):
			hints.append([side,"grip","Взять удочку"])
	return hints

func _process(delta):
	var next := actions()
	if next != cards: hint_time = 0.0
	hint_time += delta
	var temporary: bool = game.state == "idle" and not (game.book_open or game.map_open or game.sleep_open or game.box_open or game._menu_system.root.visible)
	modulate.a = clampf((4.0 - hint_time)*3, 0, 1) if temporary else 1.0
	if next != cards or layout_key != game.ui_root.size:
		layout_key = game.ui_root.size
		cards = next
		queue_redraw()

func _draw():
	if cards.is_empty(): return
	var menu: bool = game._menu_system.root.visible
	var dialog: bool = not menu and game.state == "dialogue"
	var screen: Vector2 = game.ui_root.size
	if dialog:
		var deciding: bool = game._catch_presentation.show_choices() and game._narrative_system.deciding
		for i in cards.size():
			var card: Array = cards[i]
			var center := Vector2(screen.x - 190, 86 + i * 72)
			if deciding:
				center = screen * 0.5 + Vector2((i - 0.5) * 334, 172)
			var style := StyleBoxFlat.new()
			style.bg_color = Color("102b32f5")
			style.set_corner_radius_all(14)
			draw_style_box(style, Rect2(center - Vector2(160, 30), Vector2(320, 60)))
			device(center - Vector2(130, 0), card[0] == "L", card[1], 0.46)
			var badge := center - Vector2(83, 0)
			draw_circle(badge, 15, SUN)
			draw_string(ThemeDB.fallback_font, badge + Vector2(-13, 7), card[1], HORIZONTAL_ALIGNMENT_CENTER, 26, 20, INK)
			var label := fit_text(str(card[2]), 222, 21)
			draw_string(ThemeDB.fallback_font, center + Vector2(-58, 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, SHELL)
		return
	var width := minf(280, (screen.x-30)/cards.size())
	var y := 67.0 if game.riding and not menu and not game.box_open and not game.map_open and not game.book_open and not dialog else screen.y-68
	for i in cards.size():
		var card: Array = cards[i]
		var center := Vector2(screen.x/2 + (i-(cards.size()-1)*0.5)*width,y)
		if menu or game.map_open:
			center = Vector2(screen.x/2 + (-1 if i == 0 else 1) * minf(screen.x/2-70, 385 if menu else 545),screen.y/2)
		elif y == 67.0:
			center.x = screen.x-24-(cards.size()-i-0.5)*minf(width, (screen.x-500)/cards.size())
		var vertical: bool = menu or game.map_open or dialog
		var w := 120.0 if vertical else minf(width-8, maxf(204, 102+ThemeDB.fallback_font.get_string_size(card[2],0,-1,18).x))
		if y == 67.0: w = minf(w,(screen.x-500)/cards.size()-6)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("102b32f5")
		style.set_corner_radius_all(18)
		var h := 126 if vertical and not dialog else 94
		draw_style_box(style,Rect2(center-Vector2(w,h)*0.5,Vector2(w,h)))
		var at := center + (Vector2(0,0 if dialog else -13) if vertical else Vector2(46-w/2,0))
		for j in card[0].length():
			var both: bool = card[0].length()==2
			device(at+Vector2((j*2-1)*19 if both else 0,0),card[0][j]=="L",card[1],0.46 if both else 0.62)
		if not dialog:
			var start := center + (Vector2(-w/2,50) if vertical else Vector2(83-w/2,6))
			draw_string(ThemeDB.fallback_font,start,card[2],HORIZONTAL_ALIGNMENT_CENTER,w if vertical else w-88,18,SHELL)

func fit_text(value: String, width: float, font_size: int) -> String:
	var font := ThemeDB.fallback_font
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width: return value
	while not value.is_empty() and font.get_string_size(value + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		value = value.left(value.length() - 1)
	return value + "…"

func device(center: Vector2,left: bool,active: String,scale_factor: float):
	draw_set_transform(center,0,Vector2.ONE*scale_factor)
	var d := 1 if left else -1
	var body := Vector2(0,-22)
	draw_line(body,Vector2(-19*d,47),SHELL,43,true)
	draw_circle(Vector2(-19*d,47),21.5,SHELL)
	draw_circle(body,47,SHELL)
	var grip := Vector2(13*d,19)
	draw_line(grip,grip+Vector2(-6*d,20),SUN if active=="grip" else Color("8ba1ac"),14 if active=="grip" else 8,true)
	draw_circle(body,42,Color("26363e"))
	draw_line(Vector2(-10,-66),Vector2(10,-66),SUN if active=="trigger" else SHELL,12,true)
	if active=="trigger":
		draw_arc(body,49,-2.25,-0.89,30,SUN,9,true)
	var keys := [["stick",-17,-33],["Y" if left else "B",18,-36],["X" if left else "A",10,-9],["≡" if left else "●",-14,0]]
	for key in keys:
		var p := Vector2(key[1]*d,key[2])
		var lit: bool = active==key[0]
		var radius := 15 if key[0]=="stick" else 12
		if lit: draw_circle(p,radius+4,SUN)
		draw_circle(p,radius,INK if not lit else SUN)
		if key[0]=="stick":
			draw_circle(p,10,Color("61727a") if not lit else INK)
		else:
			draw_string(ThemeDB.fallback_font,p-Vector2(13,-6),key[0],HORIZONTAL_ALIGNMENT_CENTER,26,17,INK if lit else SHELL)
	draw_set_transform(Vector2.ZERO)
