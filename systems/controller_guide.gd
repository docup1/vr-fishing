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
		var panel := StyleBoxFlat.new()
		panel.bg_color = INK
		panel.set_corner_radius_all(16)
		draw_style_box(panel, Rect2(x, 4, 454, 390))
		var title := "L · ЛЕВЫЙ КОНТРОЛЛЕР" if left else "R · ПРАВЫЙ КОНТРОЛЛЕР"
		draw_string(font, Vector2(x,33),title,HORIZONTAL_ALIGNMENT_CENTER,454,20,SUN)
		device(Vector2(x+227,143), left, "", 1.15)
		var entries := ["Стик · ходьба", "X · действие / выбор", "Y · карта", "Меню · пауза"] if left else ["Стик · поворот", "A · книга / выбор", "B · улов / назад", "Захват · предметы"]
		for i in 4:
			draw_string(font,Vector2(x+24+(i%2)*210,263+floori(i/2.0)*43),entries[i],HORIZONTAL_ALIGNMENT_LEFT,205,18,SHELL)
	draw_string(font,Vector2(0,426),"Меню: наведи луч и нажми X или A. Заброс: удерживай указательный курок при взмахе.",HORIZONTAL_ALIGNMENT_CENTER,940,18,INK)
