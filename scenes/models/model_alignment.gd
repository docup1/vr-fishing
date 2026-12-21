class_name FishingModelAlignment
extends Resource

## Calibration of imported designer assets in metres and degrees.
## Duplicate the .tres resource for a new asset revision without editing gameplay code.
@export var boat_visual_yaw_degrees := -90.0
@export var boat_visual_height := -0.18
@export var oar_visual_rotation_degrees := Vector3(0, 0, -90)
@export var oar_visual_scale := 1.25
@export var oar_native_length := 1.597
@export var catch_box_position := Vector3(0.565, 0.045, -1.32)
@export var rod_vr_position := Vector3(0, -0.04, -0.10)
@export var rod_vr_stow_position := Vector3(-0.50, 0.50, -0.72)
@export var rod_vr_stow_rotation_degrees := Vector3(0, 190, 0)
@export var rod_vr_rotation_degrees := Vector3(0, 90, 0)
@export var rod_vr_model_offset := Vector3.ZERO
@export var rod_vr_tip := Vector3(0, 0, -1.98)
@export var rod_vr_reel := Vector3(-0.027, -0.067, 0.148)
@export var rod_desktop_position := Vector3(0.38, -0.32, -1.15)
@export var rod_desktop_rotation_degrees := Vector3(0, 90, 0)
@export var rod_desktop_tip := Vector3(0, 0, -1.98)
@export var rod_desktop_reel := Vector3(-0.027, -0.067, 0.148)
@export var watch_position := Vector3(0, 0.009, 0)
@export var watch_rotation_degrees := Vector3(90, -90, 0)
@export var watch_label_position := Vector3(0, 0.040, 0)
@export var fish_model_scale := 0.35
## Most imported fish face +Z. The displayed profile faces +X.
@export var fish_model_yaw_degrees := 90.0
@export var fish_yaw_overrides: Dictionary = {
	"fish1": -90.0,
	"som": 0.0,
	"безумец": -90.0,
	"камбала": 180.0,
}
## Some models were authored lying flat. Apply this after the yaw.
@export var fish_pitch_overrides: Dictionary = {"камбала": 90.0}
## Turn caught fish toward the viewer while keeping their swimming direction intact.
@export var catch_yaw_degrees := -50.0
@export var catch_yaw_overrides: Dictionary = {"fish1": -65.0, "безумец": -65.0, "камбала": -20.0}
