extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + message)

func run() -> void:
	var dialogues: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogues.json"))
	# Distinctive passages and player questions from the full fish profiles.
	var required := {
		"normisy": ["Ты можешь плыть дальше", "В пруду стало небезопасно", "пропал Кузовок"],
		"normisy_alt": ["вокруг одни фрики и наркоманы", "кто-то мутит воду"],
		"veduny": ["Главарям разных частей пруда", "Кузовок сильно нарывался", "В последнее время я много думаю", "странное свечение в западной стороне", "О чём ты думаешь?", "Этот пруд уже достаточно намучился", "собрать побольше информации"],
		"veduny_alt": ["Вот была же раньше молодёжь", "в тростниковых зарослях", "Ещё и кеды носят", "Ты уважал Кузовка?", "Не знаешь, что с ним теперь?", "приплывай снова"],
		"kalyanniki": ["Бро, залетай в наш косячок", "Прости, у меня есть дела", "Прямо как мои кеды", "ребята, живущие среди коряг", "Они не заплывают на наши тусовки(((", "Ты слышал что-нибудь про Кузовка?", "Бро, он РЕАЛЬНО шарил"],
		"kalyanniki_alt": ["Бро, залетай в наш косячок", "Прости, у меня есть дела", "кто обычно к нам заплывает", "Расфуфыренные старики со старого пирса", "Нам РЕАЛЬНО пофиг", "Пусть плесень похайпует напоследок", "Ты слышал что-нибудь про Кузовка?", "Бро, он РЕАЛЬНО шарил"],
		"rybohkton": ["Этот пруд проклят", "Эээ… понятно", "Считаешь нас странными?", "Ночью можно встретить совсем отшибленных"],
		"rybohkton_alt": ["Этот пруд проклят", "Эээ… понятно", "Мы хотя бы не мешаем другим жить", "мы свои мысли не слышим", "мы не можем понять, где они живут"],
		"glubokovodniki": ["Наш брат Кузовок помогал всем", "Не важно, кто они были", "И мы тоже тебе поможем", "Уплывай отсюда, пока можешь", "Как можно дальше"],
		"dobriki": ["Ты меня поймал. Это честно. Карма", "Что ты имеешь в виду?", "Кузовка тоже поймали", "Наши сердца болят за него", "заслуживаем быть пойманными"],
		"rescue_final": ["Спасибо тебе", "как истощена твоя душа", "Взамен на свободу я дарую тебе покой"],
	}
	for id in required:
		check(dialogues.has(id), "dialogue exists: " + id)
		if not dialogues.has(id): continue
		var lines := ""
		for node in dialogues[id].nodes:
			lines += str(node.text) + "\n"
			for choice in node.choices: lines += str(choice.text) + "\n"
		for passage in required[id]:
			check(lines.contains(passage), id + ": " + passage)
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story_config.json"))
	for entry in entries.entries:
		var found := false
		for node in dialogues[entry.dialogue].nodes:
			for choice in node.choices:
				for effect in choice.get("effects", []):
					if effect.type == "journal" and effect.id == entry.flag and str(effect.text).length() > 100:
						found = true
		check(found, "full journal chapter: " + str(entry.flag))
	print("PASS: authored dialogue passages" if failures == 0 else "FAIL: authored dialogue passages")
	quit(0 if failures == 0 else 1)
