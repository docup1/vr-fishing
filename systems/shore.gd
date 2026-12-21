extends RefCounted

var game
var islands: Array[PackedVector2Array] = []
var landing_candidates: Array[Vector3] = []
var banks: Array[PackedVector2Array] = []
func _init(owner):
	game = owner

func add_island(outline: PackedVector2Array):
	islands.append(outline)
	for inset in Geometry2D.offset_polygon(outline, -0.5):
		for i in inset.size():
			var a: Vector2 = inset[i - 1]
			var b: Vector2 = inset[i]
			var count := maxi(1, ceili(a.distance_to(b) / 0.5))
			for j in count:
				var point := a.lerp(b, float(j) / count)
				landing_candidates.append(Vector3(point.x, 0, point.y))

func ground_height(point: Vector3) -> Variant:
	if not game.world_definition.use_collision_landing: return null
	var ray = PhysicsRayQueryParameters3D.create(point + Vector3(0, 1.4, 0), point - Vector3(0, 1.0, 0), 1)
	ray.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	var hit = game.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < game.world_definition.min_ground_normal_y: return null
	if hit.position.y <= game._water_height(point.x, point.z): return null
	return float(hit.position.y)

func is_walkable(point: Vector3) -> bool:
	if game.world_definition.use_collision_landing:
		return ground_height(point) != null
	for island in islands:
		if Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), island): return true
	for area in game.world_definition.walkable_areas:
		if area.has_point(Vector2(point.x, point.z)):
			return true
	return false

func landing_point() -> Variant:
	if game.boat_velocity.length() > 0.6:
		return null
	if game.world_definition.use_collision_landing:
		return _collision_landing()
	var boat_pos: Vector3 = game.boat.global_position
	var best: Variant = null
	var best_distance := 3.4
	var candidates: Array[Vector3] = landing_candidates.duplicate()
	for area in game.world_definition.walkable_areas:
		# Sample the entire perimeter and search nearby alternatives if an
		# obstacle makes the nearest point unsafe.
		var x0: float = area.position.x + 0.5
		var x1: float = area.end.x - 0.5
		var z0: float = area.position.y + 0.5
		var z1: float = area.end.y - 0.5
		var step_count_x = maxi(1, ceili((x1 - x0) / 0.6))
		var step_count_z = maxi(1, ceili((z1 - z0) / 0.6))
		for i in range(step_count_x + 1):
			var x = lerpf(x0, x1, float(i) / step_count_x)
			candidates.append(Vector3(x, 0.0, z0))
			candidates.append(Vector3(x, 0.0, z1))
		for i in range(step_count_z + 1):
			var z = lerpf(z0, z1, float(i) / step_count_z)
			candidates.append(Vector3(x0, 0.0, z))
			candidates.append(Vector3(x1, 0.0, z))
	for target in candidates:
		var distance := Vector2(target.x - boat_pos.x, target.z - boat_pos.z).length()
		if distance >= best_distance: continue
		var shape := CapsuleShape3D.new()
		shape.radius = 0.28
		shape.height = 1.45
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, target + Vector3(0, 1.025, 0))
		query.collision_mask = 1
		query.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
		if not game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(): continue
		if not _landing_path_clear(boat_pos, target): continue
		best = target
		best_distance = distance
	return best

func _collision_landing() -> Variant:
	var space = game.get_world_3d().direct_space_state
	var boat_pos: Vector3 = game.boat.global_position
	var water: float = game._water_height(boat_pos.x, boat_pos.z)
	var exclusions: Array[RID] = [game.player.get_rid(), game.boat_blocker.get_rid()]
	for radius in [1.0, 1.5, 2.0, 2.5, 3.0]:
		for step in range(32):
			var angle = TAU * float(step) / 32.0
			var point = boat_pos + Vector3(cos(angle) * radius, 0, sin(angle) * radius)
			var ray = PhysicsRayQueryParameters3D.create(Vector3(point.x, water + game.world_definition.max_shore_height + 0.3, point.z), Vector3(point.x, water - 0.1, point.z), 1)
			ray.exclude = exclusions
			var hit = space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < game.world_definition.min_ground_normal_y: continue
			if hit.position.y <= game._water_height(point.x, point.z) or hit.position.y > water + game.world_definition.max_shore_height: continue
			var target: Vector3 = hit.position - Vector3(0, 0.20, 0)
			var shape := CapsuleShape3D.new()
			shape.radius = 0.28
			shape.height = 1.45
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.transform = Transform3D(Basis.IDENTITY, target + Vector3(0, 1.025, 0))
			query.collision_mask = 1
			query.exclude = exclusions
			if not space.intersect_shape(query, 1).is_empty(): continue
			if not _landing_path_clear(boat_pos, target): continue
			return target
	return null

func _landing_path_clear(boat_pos: Vector3, target: Vector3) -> bool:
	var water: float = game._water_height(boat_pos.x, boat_pos.z)
	var path_start := Vector3(boat_pos.x, water + 0.9, boat_pos.z)
	var path = PhysicsRayQueryParameters3D.create(path_start, target + Vector3(0, 0.9, 0), 1)
	path.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	var space = game.get_world_3d().direct_space_state
	if not space.intersect_ray(path).is_empty(): return false
	# The centre line alone is too narrow: reserve space for the player's body.
	var clearance := SphereShape3D.new()
	clearance.radius = 0.28
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = clearance
	sweep.transform = Transform3D(Basis.IDENTITY, path_start)
	sweep.motion = target + Vector3(0, 0.9, 0) - path_start
	sweep.collision_mask = 1
	sweep.exclude = path.exclude
	var fractions: PackedFloat32Array = space.cast_motion(sweep)
	return fractions.size() == 2 and fractions[0] >= 0.999

func is_inside_water(location: Vector2) -> bool:
	if not game.world_definition.water_bounds.has_point(location): return false
	for bank in banks:
		if Geometry2D.is_point_in_polygon(location, bank): return false
	var polygons: Array = game.world_definition.water_polygons
	if polygons.is_empty(): return true
	for polygon in polygons:
		if polygon.size() >= 3 and Geometry2D.is_point_in_polygon(location, polygon): return true
	return false

func is_fishable_water(point: Vector3) -> bool:
	var location := Vector2(point.x, point.z)
	if not is_inside_water(location): return false
	if not game.world_definition.use_collision_landing:
		for area in game.world_definition.walkable_areas:
			if area.has_point(location): return false
		return true
	var water: float = game._water_height(point.x, point.z)
	var ray = PhysicsRayQueryParameters3D.create(Vector3(point.x, water + game.world_definition.max_shore_height + 3.0, point.z), Vector3(point.x, water + 0.01, point.z), 1)
	ray.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	ray.hit_from_inside = true
	return game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func can_reach_boat() -> bool:
	var start: Vector3 = game.camera.global_position if game.vr_active else game.player.global_position + Vector3(0, 1.0, 0)
	var target: Vector3 = game.boat.global_position
	target.y = game._water_height(target.x, target.z) + 1.0
	start.y = target.y
	var ray = PhysicsRayQueryParameters3D.create(start, target, 1)
	ray.exclude = [game.player.get_rid(), game.boat_blocker.get_rid()]
	return game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
