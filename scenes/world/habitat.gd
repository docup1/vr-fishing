extends Node3D

@export var title: String
@export_range(1.0,30.0,0.25) var radius := 9.0
@export var friend_name: String
@export var friend_model: String
@export var boss_name: String
@export var boss_model: String
@export var boss_dialogue: String
@export var dialogue: String
@export var alternate := false
@export var night_clue := false
@export var requires_night := false

func friend_data() -> Dictionary:
	var data := {"name":friend_name,"dialogue":dialogue,"story_flag":"story_"+dialogue}
	if alternate: data.dialogues = [dialogue,dialogue+"_alt"]
	if night_clue: data.clue_flag = "dobriki_clue"
	if requires_night:
		data.hours = [22.0,6.0]
		data.requires = ["dobriki_clue"]
	return data

