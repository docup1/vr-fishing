extends Node3D

const FULL_WIDTH := 0.408
@onready var fill: MeshInstance3D = $Fill
var fill_material: StandardMaterial3D

func _ready() -> void:
	fill_material = (fill.mesh as QuadMesh).material.duplicate() as StandardMaterial3D
	fill.material_override = fill_material

func set_energy(value: float) -> void:
	var ratio := clampf(value / 100.0, 0.0, 1.0)
	fill.visible = ratio > 0.0
	fill.scale.x = maxf(ratio, 0.0001)
	fill.position.x = -FULL_WIDTH * (1.0 - ratio) * 0.5
	if fill_material:
		fill_material.albedo_color = Color("99cf75") if value > 30 else (Color("ffc35e") if value > 10 else Color("f47050"))
