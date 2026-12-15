extends Control

const INK := Color(0.13, 0.19, 0.19)
const MUTED := Color(0.32, 0.40, 0.38)
const ACCENT := Color(0.15, 0.48, 0.48)
const BUTTON := Color(0.90, 0.81, 0.61)

func _ready() -> void:
	custom_minimum_size = Vector2(940, 440)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	_draw_side(Vector2(8, 8), true, font)
	_draw_side(Vector2(482, 8), false, font)
	draw_string(font, Vector2(24, 408), "ГРЕБЛЯ: L3/R3 у весла — взять или отпустить, затем двигайте рукой.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	draw_string(font, Vector2(24, 435), "РЫБАЛКА: курок + взмах; при поклёвке держите L3/R3 у катушки и крутите её.", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, INK)

func _draw_side(top: Vector2, left: bool, font: Font) -> void:
	var panel := Rect2(top, Vector2(454, 378))
	draw_rect(panel, Color(0.85, 0.82, 0.73, 0.65))
	draw_rect(panel, Color(0.48, 0.45, 0.36), false, 2.0)
	var title := "ЛЕВЫЙ · QUEST 3 TOUCH PLUS" if left else "ПРАВЫЙ · QUEST 3 TOUCH PLUS"
	draw_string(font, top + Vector2(20, 35), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	var base := top + Vector2(15, 55)
	# Ringless Touch Plus silhouette: face plate, index trigger and handle.
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(82, 118), base + Vector2(143, 126),
		base + Vector2(182, 288), base + Vector2(155, 302),
		base + Vector2(91, 166)]), Color(0.20, 0.30, 0.33))
	draw_circle(base + Vector2(112, 111), 58, Color(0.27, 0.39, 0.41))
	draw_circle(base + Vector2(112, 111), 52, Color(0.34, 0.48, 0.49))
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(130, 48), base + Vector2(161, 52),
		base + Vector2(169, 79), base + Vector2(146, 83)]), BUTTON)
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(151, 155), base + Vector2(175, 164),
		base + Vector2(178, 213), base + Vector2(164, 213)]), BUTTON)
	draw_circle(base + Vector2(82, 91), 17, Color(0.11, 0.22, 0.24))
	draw_circle(base + Vector2(82, 91), 10, ACCENT)
	_button(font, base + Vector2(139, 103), "Y" if left else "B")
	_button(font, base + Vector2(115, 139), "X" if left else "A")
	_button(font, base + Vector2(133, 171), "≡" if left else "●")
	var rows: Array[String] = [
		"Стик — ходьба" if left else "Стик — поворот",
		"L3 — весло / удочка" if left else "R3 — весло / удочка",
		"X — действие" if left else "A — книга / выбор",
		"Y — карта" if left else "B — ящик / отмена",
		"Меню — пауза" if left else "R2 — леска + взмах",
	]
	for i in rows.size():
		var y := 91.0 + float(i) * 51.0
		draw_circle(top + Vector2(211, y - 6), 4, ACCENT)
		draw_string(font, top + Vector2(222, y), rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, INK)
	if left:
		draw_string(font, top + Vector2(20, 357), "L2: леска, если удочка слева.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)
	else:
		draw_string(font, top + Vector2(20, 357), "Вторая рука держит R3/L3 у катушки.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)

func _button(font: Font, center: Vector2, caption: String) -> void:
	draw_circle(center, 15, BUTTON)
	draw_string(font, center + Vector2(-7, 7), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
