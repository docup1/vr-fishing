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
	var menu = game._menu_system
	if not menu or not is_instance_valid(menu.root) or game.tuning_open: return []
	if menu.root.visible:
		if menu.controller_guide.visible: return []
		return [["L","stick","Выбор"],["R","A","Открыть"]]
	if game.sleep_open: return [["L","stick","Время"],["R","A","Спать"],["R","B","Отмена"]]
	if game.box_open: return [["L","X","Назад"],["L","Y","Дальше"],["LR","grip","Закрыть"]]
	if game.map_open: return [["L","X","Страница"],["L","Y","Закрыть"]]
	if game.book_open: return [["L","X","Назад"],["L","Y","Дальше"],["R","A","Закрыть"]]
	if game.state == "dialogue":
		var list := []
		for i in game._narrative_system.choices().size():
			list.append(["L" if i == 2 else "R",["A","B","X"][i],""])
		return list
	if not game.riding:
		var action: String = game._boat_system.nearby_action()
		return [] if action.is_empty() else [["L","X",action]]
	for i in 2:
		if game._interaction_ui.near_lid(i): return [["L" if i == 0 else "R","grip","Открыть ящик"]]
	if game.rod_mode:
		if game.state in ["waiting", "casting", "reeling"]: return []
		var hand := "R" if game.vr_rod_hand == 1 else "L"
		if game.state in ["bite","reeling"]:
			return [["L" if hand == "R" else "R","grip","Зажать у катушки" if game.state == "bite" else "Держать и крутить"]]
		if game.vr_trigger_pressed: return [[hand,"trigger","Отпусти на взмахе"]]
		return [[hand,"trigger","Открыть скобу" if game.state == "idle" else "Вернуть"],[hand,"grip","Убрать"]]
	for i in 2:
		if not game.vr_holding_oar[i] and game._vr_fishing_system.can_pick_up(i,0.25):
			return [["L" if i == 0 else "R","grip","Взять удочку"]]
	for i in 2:
		var hand: Node3D = game.left_controller if i == 0 else game.right_controller
		if not game.vr_holding_oar[i] and game._vr_system.nearest_handle(i, hand.global_position) >= 0:
			return [["L" if i == 0 else "R","grip","Взять весло"]]
	return []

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
	var width := minf(280, (screen.x-30)/cards.size())
	var y := 67.0 if game.riding and not menu and not game.box_open and not game.map_open and not game.book_open and not dialog else screen.y-68
	for i in cards.size():
		var card: Array = cards[i]
		var center := Vector2(screen.x/2 + (i-(cards.size()-1)*0.5)*width,y)
		if menu or game.map_open:
			center = Vector2(screen.x/2 + (-1 if i == 0 else 1) * minf(screen.x/2-70, 385 if menu else 545),screen.y/2)
		elif dialog:
			center = game.dialogue_buttons[i].get_global_rect().get_center() - Vector2(0,75)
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
