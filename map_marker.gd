extends Control

var game
var explored := {}
var last_cell := Vector2i(-100,-100)
const GRID := 48

func explore() -> void:
	var pos := tracked_camera.global_position
	var center := Vector2(map_camera.position.x,map_camera.position.z)
	var cell := Vector2i(((Vector2(pos.x,pos.z)-center)/map_camera.size+Vector2.ONE*0.5)*GRID)
	if cell == last_cell: return
	last_cell = cell
	for x in range(-5,6):
		for z in range(-5,6):
			if x*x+z*z > 25: continue
			var c := cell + Vector2i(x,z)
			if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID: continue
			var id := str(c.y*GRID+c.x)
			if explored.has(id): continue
			var point := center + ((Vector2(c)+Vector2.ONE*0.5)/GRID-Vector2.ONE*0.5)*map_camera.size
			explored[id] = game._shore_system.is_fishable_water(Vector3(point.x,0,point.y))

func revealed(index: int) -> bool:
	var zone: Dictionary = game.ZONES[index]
	if game.story_flags.get("map_zone_" + str(zone.id), false): return true
	# Older saves recorded the night clue as a flag and free-form hints.
	if zone.id == "moon" and game.story_flags.get("dobriki_clue", false): return true
	for hint in game.map_hints:
		if str(hint).to_lower().contains(str(zone.name).to_lower()): return true
		if zone.id == "reeds" and str(hint).contains("камыш"): return true
		if zone.id == "deep" and str(hint).contains("глубоко"): return true
	return false

func paper() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("e1cd9f"))
	# Faint shoreline under the explored cells. Clues remain gated by revealed().
	for outline in game._shore_system.banks:
		if outline.size() < 3: continue
		var trace := PackedVector2Array()
		for point in outline:
			trace.append(world_to_map(point))
		trace.append(trace[0])
		draw_polyline(trace, Color("8c7349aa"), 1.6, true)
	var step := size.x / GRID
	for i in range(1,8):
		var x := size.x*i/8
		draw_line(Vector2(x,0),Vector2(x,size.y),Color("b49f7844"))
		draw_line(Vector2(0,x),Vector2(size.x,x),Color("b49f7844"))
	for id in explored:
		var n := int(id)
		var pos := Vector2(n%GRID,floori(n/float(GRID)))*step
		var water := bool(explored[id])
		var color := Color("78aaa4") if water else Color("afbb79")
		draw_circle(pos + Vector2.ONE*step*0.5,step*0.77,color)
		if n%5 == 0:
			draw_line(pos+Vector2(1,step*0.5),pos+Vector2(step,step*0.44),Color("527e79") if water else Color("73824e"),1.1,true)
	draw_rect(Rect2(Vector2.ZERO,size),Color("795940"),false,3)
	var north := Vector2(size.x-32,40)
	draw_circle(north,22,Color("f6e5bb"))
	draw_arc(north,22,0,TAU,32,Color("694936"),1.5)
	draw_colored_polygon(PackedVector2Array([north+Vector2(0,-18),north+Vector2(-6,4),north+Vector2(6,4)]),Color("993827"))
	draw_string(ThemeDB.fallback_font,north+Vector2(-5,18),"С",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("543724"))
	var boat: Vector3 = game.boat.global_position
	if not game.riding:
		var b := world_to_map(Vector2(boat.x,boat.z))
		draw_rect(Rect2(b-Vector2(8,4),Vector2(16,8)),Color("764224"))
	var home: Vector3 = game.world_definition.player_spawn
	var h := world_to_map(Vector2(home.x,home.z))
	draw_rect(Rect2(h-Vector2(5,5),Vector2(10,10)),Color("633924"))
	draw_polyline(PackedVector2Array([h+Vector2(-8,-4),h+Vector2(0,-11),h+Vector2(8,-4)]),Color("633924"),3)

var tracked_camera: Camera3D
var map_camera: Camera3D
var zone_centers: Array[Vector2] = []

func marker_position() -> Vector2:
	if tracked_camera == null or map_camera == null:
		return size * 0.5
	return world_to_map(Vector2(tracked_camera.global_position.x, tracked_camera.global_position.z))

func world_to_map(point: Vector2) -> Vector2:
	if map_camera == null: return size * 0.5
	var offset = point - Vector2(map_camera.global_position.x, map_camera.global_position.z)
	return Vector2((offset.x / map_camera.size + 0.5) * size.x, (offset.y / map_camera.size + 0.5) * size.y)

func _draw() -> void:
	if tracked_camera == null or map_camera == null:
		return
	paper()
	for index in zone_centers.size():
		if not revealed(index): continue
		var point := world_to_map(zone_centers[index])
		draw_arc(point, 9.0, 0.0, TAU, 24, Color(0.98, 0.85, 0.53, 0.9), 2.0)
		draw_string(ThemeDB.fallback_font, point + Vector2(-4, 5), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.9, 0.72))
	var center := marker_position()
	var forward := -tracked_camera.global_basis.z
	var heading := Vector2(forward.x, forward.z).normalized()
	if heading.length_squared() < 0.01:
		heading = Vector2.UP
	var side := Vector2(-heading.y, heading.x)
	# A light cone shows which way the player's camera is facing.
	draw_colored_polygon(PackedVector2Array([center, center + heading * 54.0 + side * 23.0, center + heading * 54.0 - side * 23.0]), Color(1.0, 0.9, 0.55, 0.28))
	draw_circle(center, 9.0, Color(0.07, 0.17, 0.16))
	draw_circle(center, 6.0, Color(1.0, 0.84, 0.42))
	draw_colored_polygon(PackedVector2Array([center + heading * 18.0, center - heading * 4.0 + side * 8.0, center - heading * 4.0 - side * 8.0]), Color(1.0, 0.90, 0.64))
