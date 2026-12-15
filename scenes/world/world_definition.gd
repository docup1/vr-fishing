extends Node3D
const ModelAlignment = preload("res://scenes/models/model_alignment.gd")
## Editable layout for the current prototype. Replace this scene for a new map.
@export var world_id := "prototype_lake_v1"
@export var model_alignment: ModelAlignment = preload("res://scenes/models/model_alignment.tres")
@export var use_prototype_environment := true
## Enable for imported maps that have solid collision on walkable terrain.
@export var use_collision_landing := false
@export var use_collision_boat := false
## When enabled, child Marker3D nodes under Markers override layout coordinates.
## The marker names form a stable contract for imported world scenes.
@export var use_scene_markers := false
@export var max_shore_height := 1.0
@export_range(0.1, 1.0) var min_ground_normal_y := 0.75
@export var player_spawn := Vector3(0, 0, 20)
@export var boat_spawn := Vector3(0, 0, 1.8)
@export var boat_spawn_yaw_degrees := 0.0
@export var home_exit_spawn := Vector3(0, 0, 4.8)
@export var book_position := Vector3(-2.5, 0, 21)
@export var bed_position := Vector3(2.15, 0, 21)
@export var home_light_position := Vector3(0, 2.7, 18.8)
@export var collection_anchor := Vector3(0, 2.15, 23.02)
@export var water_origin := Vector3(0, -0.1, 0)
@export var water_size := Vector2(100, 100)
@export_range(16, 256) var water_subdivisions := 96
# Temporary rescue point for the prototype; update it with the final location.
@export var rescue_location := Vector2(-33, -35)
@export var rescue_radius := 6.0
@export var rescue_hours := Vector2(22, 6)
@export var rescue_hint := "глубокий участок к северу от старого причала, с 22:00 до 6:00"
@export var rescue_required_bosses := PackedStringArray(["reeds", "pier", "snags", "willow", "deep", "moon"])
@export var map_center := Vector2.ZERO
@export var map_extent := 104.0
@export var water_bounds := Rect2(-50, -50, 100, 100)
## Optional irregular navigable water shapes in X/Z coordinates.
@export var water_polygons: Array[PackedVector2Array] = []
@export var walkable_areas: Array[Rect2] = [
	Rect2(-16, 10, 32, 14), Rect2(-1.5, 4, 3, 8),
	Rect2(-16, -22, 32, 5.3), Rect2(-45.5, -22.5, 17, 9),
	Rect2(28.5, -22.5, 17, 9),
]
@export var boat_obstacles: Array[Rect2] = [
	Rect2(-3.5, 1.9, 7, 8), Rect2(-18, 8, 36, 18), Rect2(-18, -24, 36, 9.3),
	Rect2(-47.5, -24.5, 21, 13), Rect2(26.5, -24.5, 21, 13),
]
@export var fishing_zones: Array[Dictionary] = [
	{"id": "reeds", "name": "Камышовая заводь", "center": Vector2(0, -10), "friend": "Нормис", "boss": "Ёрш Игла", "boss_dialogue": "boss_igla", "friend_pool": [{"name": "Нормис", "dialogue": "normisy", "dialogues": ["normisy", "normisy_alt"], "story_flag": "story_normisy"}, {"name": "Кальянник", "dialogue": "kalyanniki", "dialogues": ["kalyanniki", "kalyanniki_alt"], "story_flag": "story_kalyanniki"}]},
	{"id": "pier", "name": "Старый причал", "center": Vector2(-33, -8), "friend": "Ведун", "boss": "Окунь Секач", "boss_dialogue": "boss_sekach", "friend_pool": [{"name": "Ведун", "dialogue": "veduny", "dialogues": ["veduny", "veduny_alt"], "story_flag": "story_veduny", "clue_flag": "dobriki_clue"}, {"name": "Глубоководник", "dialogue": "glubokovodniki", "story_flag": "story_glubokovodniki"}, {"name": "Добрик", "dialogue": "dobriki", "story_flag": "story_dobriki", "hours": [22.0, 6.0], "requires": ["dobriki_clue"]}]},
	{"id": "snags", "name": "Коряжник", "center": Vector2(33, -8), "friend": "Рыбохтонь", "boss": "Щука Костяная", "boss_dialogue": "boss_kostyanaya", "friend_pool": [{"name": "Рыбохтонь", "dialogue": "rybohkton", "dialogues": ["rybohkton", "rybohkton_alt"], "story_flag": "story_rybohkton", "clue_flag": "dobriki_clue"}]},
	# Temporary positions until the designers' full location is integrated.
	{"id": "willow", "name": "Ивовая бухта", "center": Vector2(-35, -38), "boss": "Ротан Хмурый", "boss_dialogue": "boss_hmury", "boss_hours": [5.0, 12.0]},
	{"id": "deep", "name": "Тихая глубина", "center": Vector2(0, -38), "boss": "Сом Безмолвный", "boss_dialogue": "boss_bezmolvny", "boss_hours": [22.0, 6.0]},
	{"id": "moon", "name": "Лунная отмель", "center": Vector2(35, -38), "boss": "Налим Ночной", "boss_dialogue": "boss_nochnoy", "boss_hours": [22.0, 6.0]},
]

func _ready() -> void:
	if not use_scene_markers: return
	var marker_root := get_node_or_null("Markers")
	if marker_root == null: return
	var position_fields := {
		"PlayerSpawn": "player_spawn",
		"BoatSpawn": "boat_spawn",
		"HomeExit": "home_exit_spawn",
		"Book": "book_position",
		"Bed": "bed_position",
		"HomeLight": "home_light_position",
		"Collection": "collection_anchor",
	}
	for marker_name in position_fields:
		var marker := marker_root.get_node_or_null(marker_name) as Marker3D
		if marker != null: set(position_fields[marker_name], to_local(marker.global_position))
	var rescue := marker_root.get_node_or_null("Rescue") as Marker3D
	if rescue != null:
		var rescue_point := to_local(rescue.global_position)
		rescue_location = Vector2(rescue_point.x, rescue_point.z)
	for zone in fishing_zones:
		var zone_marker := marker_root.get_node_or_null("Zone_" + str(zone.get("id", ""))) as Marker3D
		if zone_marker != null:
			var zone_point := to_local(zone_marker.global_position)
			zone["center"] = Vector2(zone_point.x, zone_point.z)
