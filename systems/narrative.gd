extends RefCounted

var game
var dialogues: Dictionary = {}
var story_config: Dictionary = {}
var deciding := false
var promised_release := false
var species := {}
var transcripts := {}
var current_dialogue := ""
var current_node := ""
var errors: Array[String] = []

func _init(owner):
	game = owner
	var content = FileAccess.get_file_as_string("res://data/dialogues.json")
	var parsed: Variant = JSON.parse_string(content)
	if parsed is Dictionary: dialogues = parsed
	else:
		errors.append("Не удалось прочитать data/dialogues.json")
		return
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/story_config.json"))
	if config is Dictionary: story_config = config
	else:
		errors.append("Не удалось прочитать data/story_config.json")
		return
	if not validate():
		for issue in errors: push_error("Сюжетные данные: " + issue)

func validate() -> bool:
	errors.clear()
	_validate_story_config()
	for dialogue_id in dialogues:
		var dialogue: Variant = dialogues[dialogue_id]
		if not dialogue is Dictionary or not dialogue.get("nodes", []) is Array:
			errors.append("Диалог %s: неверный формат" % dialogue_id)
			continue
		var ids := {}
		for node in dialogue.nodes:
			if not node is Dictionary or str(node.get("id", "")).is_empty():
				errors.append("Диалог %s: у реплики нет ID" % dialogue_id)
				continue
			var id = str(node.id)
			if ids.has(id): errors.append("Диалог %s: повторяется ID %s" % [dialogue_id,id])
			ids[id] = true
			if str(node.get("text", "")).is_empty(): errors.append("Диалог %s/%s: нет текста" % [dialogue_id,id])
		if not ids.has(str(dialogue.get("start", ""))): errors.append("Диалог %s: нет начальной реплики" % dialogue_id)
		for node in dialogue.nodes:
			if not node is Dictionary: continue
			var node_choices: Variant = node.get("choices", [])
			if not node_choices is Array or node_choices.is_empty() or node_choices.size() > 3:
				errors.append("Диалог %s/%s: нужно от 1 до 3 ответов" % [dialogue_id, str(node.get("id", ""))])
				continue
			var has_unconditional := false
			for choice in node_choices:
				if not choice is Dictionary or str(choice.get("text", "")).is_empty():
					errors.append("Диалог %s: пустой ответ" % dialogue_id)
					continue
				var context := "Диалог %s/%s" % [dialogue_id, str(node.get("id", ""))]
				if not choice.has("condition") and not choice.has("condition_all") and not choice.has("condition_not"):
					has_unconditional = true
				for condition_key in ["condition", "condition_not"]:
					if choice.has(condition_key) and (not choice[condition_key] is String or str(choice[condition_key]).is_empty()):
						errors.append("%s: %s должен быть ID флага" % [context, condition_key])
				if choice.has("condition_all"):
					var required_flags: Variant = choice["condition_all"]
					if not required_flags is Array or required_flags.is_empty():
						errors.append("%s: condition_all должен быть непустым списком ID флагов" % context)
					else:
						for required_flag in required_flags:
							if not required_flag is String or str(required_flag).is_empty():
								errors.append("%s: condition_all содержит пустой ID флага" % context)
				if choice.has("next") and not ids.has(str(choice.next)): errors.append("Диалог %s: переход в несуществующую реплику %s" % [dialogue_id,choice.next])
				if choice.has("next") and choice.has("outcome"): errors.append("%s: ответ не может одновременно иметь next и outcome" % context)
				if not choice.has("next") and choice.get("outcome", "") not in ["release", "keep"]: errors.append("Диалог %s: ответ не завершает разговор" % dialogue_id)
				var effects: Variant = choice.get("effects", [])
				if not effects is Array:
					errors.append("Диалог %s: действия должны быть списком" % dialogue_id)
					continue
				for effect in effects:
					if not effect is Dictionary or str(effect.get("type", "")) not in ["flag", "journal", "hint"]:
						errors.append("Диалог %s: неизвестное действие" % dialogue_id)
					elif effect.type == "flag" and str(effect.get("id", "")).is_empty():
						errors.append("Диалог %s: флаг без ID" % dialogue_id)
					elif effect.type == "journal" and str(effect.get("id", "")).is_empty():
						errors.append("%s: запись в дневнике без постоянного ID" % context)
					elif effect.type in ["journal", "hint"] and str(effect.get("text", "")).is_empty():
						errors.append("Диалог %s: пустой текст действия" % dialogue_id)
			if not has_unconditional:
				errors.append("Диалог %s/%s: нужен хотя бы один ответ без условий" % [dialogue_id, str(node.get("id", ""))])
		var pending: Array = [str(dialogue.get("start", ""))]
		var visited := {}
		while not pending.is_empty():
			var current = pending.pop_back()
			if visited.has(current): continue
			visited[current] = true
			for item in dialogue.nodes:
				if item is Dictionary and str(item.get("id", "")) == current:
					var next_choices: Variant = item.get("choices", [])
					if next_choices is Array:
						for option in next_choices:
							if option is Dictionary and option.has("next"): pending.append(str(option.next))
		for id in ids:
			if not visited.has(id): errors.append("Диалог %s: недостижимая реплика %s" % [dialogue_id, id])
	return errors.is_empty()

func _validate_story_config() -> void:
	var entries: Variant = story_config.get("entries", [])
	if not entries is Array or entries.is_empty():
		errors.append("Сюжет: entries должен быть непустым списком")
		return
	var seen_flags := {}
	var seen_dialogues := {}
	for entry in entries:
		if not entry is Dictionary:
			errors.append("Сюжет: запись должна содержать dialogue и flag")
			continue
		var dialogue_id := str(entry.get("dialogue", ""))
		var flag := str(entry.get("flag", ""))
		if dialogue_id.is_empty() or not dialogues.has(dialogue_id): errors.append("Сюжет: неизвестный диалог %s" % dialogue_id)
		if flag.is_empty() or seen_flags.has(flag): errors.append("Сюжет: пустой или повторный флаг %s" % flag)
		if dialogues.has(dialogue_id) and not flag.is_empty() and not _dialogue_sets_flag(dialogue_id, flag):
			errors.append("Сюжет: диалог %s не устанавливает флаг %s" % [dialogue_id, flag])
		if seen_dialogues.has(dialogue_id): errors.append("Сюжет: повторный диалог %s" % dialogue_id)
		seen_flags[flag] = true
		seen_dialogues[dialogue_id] = true
	var return_sources: Variant = story_config.get("return_sources", [])
	if not return_sources is Array or return_sources.is_empty():
		errors.append("Сюжет: return_sources должен быть непустым списком")
	else:
		for source in return_sources:
			if not dialogues.has(str(source)): errors.append("Сюжет: неизвестный диалог возврата %s" % source)
	for field in ["return_encounter", "return_dialogue"]:
		if not dialogues.has(str(story_config.get(field, ""))): errors.append("Сюжет: неизвестный %s" % field)

func _dialogue_sets_flag(dialogue_id: String, flag: String) -> bool:
	var dialogue: Variant = dialogues.get(dialogue_id, {})
	if not dialogue is Dictionary or not dialogue.get("nodes", []) is Array: return false
	for story_node in dialogue.get("nodes", []):
		if not story_node is Dictionary or not story_node.get("choices", []) is Array: continue
		for choice in story_node.get("choices", []):
			if not choice is Dictionary or not choice.get("effects", []) is Array: continue
			for effect in choice.get("effects", []):
				if effect is Dictionary and effect.get("type", "") == "flag" and effect.get("id", "") == flag:
					return true
	return false

func catch_fish() -> void:
	start(game.current_dialogue_id if not game.current_dialogue_id.is_empty() else game.current_type)
	species[game.current_fish] = true
	# The rescue cage has its own scripted opening sequence.
	deciding = game.current_type != "rescue"
	if game.vr_active:
		game.rod_mode = false
		game._vr_fishing_system.place_on_boat(true)
	game._save_system.autosave()

func start(id: String):
	deciding = false
	promised_release = false
	current_dialogue = id if dialogues.has(id) else "other"
	current_node = str(dialogues.get(current_dialogue, {}).get("start", ""))

func ordered_journal_entries() -> Array:
	var result: Array = []
	for story_entry in story_config.get("entries", []):
		if not story_entry is Dictionary: continue
		var dialogue_id := str(story_entry.get("dialogue", ""))
		for effect in _journal_effects(dialogues.get(dialogue_id)):
			var id = str(effect.get("id", ""))
			var current_text = str(effect.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)
			var entry = str(game.journal_entry_ids.get(id, current_text)) if not id.is_empty() else current_text
			if game.journal_entries.has(entry) and not result.has(entry): result.append(entry)
	# Preserve other notes and older saves, even if authors later change text.
	for entry in game.journal_entries:
		if not result.has(entry): result.append(entry)
	return result

func reconcile_journal_ids() -> void:
	# Match previous wording before reconciling the current text.
	var legacy: Dictionary = story_config.get("legacy_journal_texts", {})
	for id in legacy:
		if game.journal_entry_ids.has(id): continue
		for previous in legacy[id]:
			if game.journal_entries.has(previous):
				game.journal_entry_ids[id] = previous
				break
	# Map older text-only saves to stable IDs where the original text matches.
	for dialogue in dialogues.values():
		for effect in _journal_effects(dialogue):
			var id = str(effect.get("id", ""))
			var entry = str(effect.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)
			if not id.is_empty() and not game.journal_entry_ids.has(id) and game.journal_entries.has(entry):
				game.journal_entry_ids[id] = entry

func _journal_effects(dialogue: Variant) -> Array:
	var result: Array = []
	if not dialogue is Dictionary or not dialogue.get("nodes", []) is Array: return result
	for story_node in dialogue.get("nodes", []):
		if not story_node is Dictionary or not story_node.get("choices", []) is Array: continue
		for choice in story_node.get("choices", []):
			if not choice is Dictionary or not choice.get("effects", []) is Array: continue
			for effect in choice.get("effects", []):
				if effect is Dictionary and effect.get("type", "") == "journal": result.append(effect)
	return result

func node() -> Dictionary:
	if deciding:
		return {"speaker":"{fish}", "text":"", "choices":[{"text":"Отпустить"},{"text":"Убрать в ящик"}]}
	for item in dialogues.get(current_dialogue, {}).get("nodes", []):
		if item is Dictionary and str(item.get("id", "")) == current_node: return item
	return {}

func choices() -> Array:
	var result: Array = []
	var authored_choices: Variant = node().get("choices", [])
	if not authored_choices is Array: return [{"text": "Отпустить", "outcome": "release"}]
	for choice in authored_choices:
		if not choice is Dictionary: continue
		var condition = str(choice.get("condition", ""))
		if not condition.is_empty() and not game.story_flags.get(condition, false): continue
		var all_met = true
		var requirements: Variant = choice.get("condition_all", [])
		if not requirements is Array: continue
		for required in requirements:
			if not game.story_flags.get(str(required), false): all_met = false
		if not all_met: continue
		var absent = str(choice.get("condition_not", ""))
		if not absent.is_empty() and game.story_flags.get(absent, false): continue
		if promised_release and choice.get("outcome","") == "keep": continue
		if promised_release and choice.get("outcome", "") == "release" and choice.get("text", "") == "Отпустить":
			choice = choice.duplicate()
			choice["text"] = "Дальше"
		result.append(choice)
	if result.is_empty():
		# An incorrectly authored condition must not trap the player forever.
		result.append({"text": "Отпустить", "outcome": "release"})
	return result

func choose(index: int):
	var options = choices()
	if index < 0 or index >= options.size(): return
	if deciding:
		deciding = false
		if index == 1:
			game._fishing_system._choose_fish(false)
			current_dialogue = ""
			current_node = ""
			game.current_dialogue_id = ""
		else:
			# Ordinary fish have no story. Other fish keep their authored
			# dialogue and effects after the release animation.
			if current_dialogue == "other":
				var release_options := choices()
				for i in release_options.size():
					if release_options[i].get("outcome", "") == "release":
						choose(i)
						return
			promised_release = true
			game._save_system.autosave()
		return
	var choice: Dictionary = options[index]
	var line := str(node().get("text","")).replace("{rescue_hint}",game.world_definition.rescue_hint)
	if not transcripts.has(game.current_fish): transcripts[game.current_fish] = []
	transcripts[game.current_fish].append(line + "\n› " + str(choice.get("text","")))
	var effects: Variant = choice.get("effects", [])
	if not effects is Array: effects = []
	for effect in effects:
		if not effect is Dictionary: continue
		match str(effect.get("type", "")):
			"flag":
				var flag := str(effect.get("id", ""))
				if flag == "rescue_freed" and not game.story_flags.get(flag, false):
					game._world_system.play_rescue_blessing()
				game.story_flags[flag] = true
			"journal":
				var text = str(effect.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)
				var id = str(effect.get("id", ""))
				if not id.is_empty() and game.journal_entry_ids.has(id): continue
				if not game.journal_entries.has(text): game.journal_entries.append(text)
				if not id.is_empty(): game.journal_entry_ids[id] = text
			"hint":
				var text = str(effect.get("text", "")).replace("{rescue_hint}", game.world_definition.rescue_hint)
				if not game.map_hints.has(text): game.map_hints.append(text)
	if choice.has("next"):
		current_node = str(choice.next)
		game._save_system.autosave()
	else:
		game._fishing_system._choose_fish(choice.get("outcome", "") == "release")
		current_dialogue = ""
		current_node = ""
		game.current_dialogue_id = ""
