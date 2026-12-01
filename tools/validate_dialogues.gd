extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var narrative = preload("res://systems/narrative.gd").new(null)
	if narrative.errors.is_empty():
		print("PASS: data/dialogues.json")
		quit(0)
	else:
		for issue in narrative.errors: print("Диалоги: ", issue)
		quit(1)
