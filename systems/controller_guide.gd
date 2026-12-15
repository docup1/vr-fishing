extends "res://systems/quest_hints.gd"

func _ready():
	super()
	set_process(false)
	custom_minimum_size = Vector2(940,440)

func _draw():
	var font := ThemeDB.fallback_font
	for side in 2:
		var left := side == 0
		var x := 10 + side * 466
		var title := "ЛЕВАЯ РУКА" if left else "ПРАВАЯ РУКА"
		draw_string(font, Vector2(x,26),title,HORIZONTAL_ALIGNMENT_CENTER,454,20,INK)
		var entries := [["stick","Идти","Выбор в меню"],["X","Действие","Войти / выйти"],["Y","Карта","Страницы"],["≡","Пауза","Вернуться"]] if left else [["stick","Поворот","На берегу"],["A","Книга","Подтвердить"],["B","Улов","Оставить рыбу"],["trigger","Ящик","У крышки"]]
		for i in 4:
			var p := Vector2(x+(i%2)*230,39+floori(i/2.0)*118)
			tile(p,222,left,entries[i])
	tile(Vector2(10,284),454,true,["trigger","Вёсла и удочка","Взять у рукояти"])
	tile(Vector2(476,284),454,false,["trigger","Заброс со взмахом","Свободной рукой зажать у катушки"])
	draw_string(font,Vector2(0,429),"Оба курка работают одинаково. Чтобы убрать удочку, нажми стик этой руки.",HORIZONTAL_ALIGNMENT_CENTER,940,18,INK)

func tile(p: Vector2, width: float, left: bool, entry: Array):
	var panel := StyleBoxFlat.new()
	panel.bg_color = INK
	panel.set_corner_radius_all(14)
	draw_style_box(panel,Rect2(p,Vector2(width,110)))
	device(p+Vector2(47,55), left, entry[0],0.68)
	draw_string(ThemeDB.fallback_font,p+Vector2(91,49),entry[1],HORIZONTAL_ALIGNMENT_LEFT,width-94,19,SHELL)
	draw_string(ThemeDB.fallback_font,p+Vector2(91,76),entry[2],HORIZONTAL_ALIGNMENT_LEFT,width-94,16,SUN)
