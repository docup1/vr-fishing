# Редактирование сюжета и рыб

Основные тексты находятся в [data/dialogues.json](../data/dialogues.json). Порядок шести глав и повторная встреча с профессором задаются в [data/story_config.json](../data/story_config.json). Авторские материалы сохранены в [профилях рыб](Профили%20рыб.md).

## Где менять персонажей

В [main.tscn](../main.tscn) раскройте Habitats и выберите участок. В инспекторе доступны Friend Name, Friend Model, Boss Name, Boss Model, Dialogue и Boss Dialogue. Модели берутся из FishModels. Имена моделей указываются без расширения. FishingCenter задаёт центр попадания поплавка, Radius задаёт радиус участка. Положение Rescue задаёт точку спасения, а Signal служит ночным ориентиром.

Поля Alternate, Night Clue и Requires Night управляют вариантами реплик и ночными встречами. Время встречи главарей сейчас задаётся в fishing_zones в [world_definition.gd](../scenes/world/world_definition.gd). При изменении времени проверяйте границы интервала в tests/story_fish_contract.gd.

## Как устроен диалог

Каждый ключ содержит start и список nodes. Реплика содержит id, speaker, text и choices. Подстановка {fish} выводит имя пойманной рыбы. Подстановка {rescue_hint} берёт подсказку из LakeSettings. Ответ содержит text и либо next с ID следующей реплики, либо outcome со значением release или keep.

У ответа могут быть condition, condition_not и condition_all для проверки флагов. В каждой реплике нужен хотя бы один ответ без условий. Поддерживаются следующие действия в effects.

- `{"type":"flag","id":"story_normisy"}` устанавливает флаг.
- `{"type":"journal","id":"story_normisy","text":"Текст главы"}` добавляет запись с постоянным ID. Все варианты одной главы используют одинаковый ID.
- `{"type":"hint","text":"Текст подсказки"}` добавляет заметку на карту. Для открытия района можно добавить flag с ID вида map_zone_reeds, map_zone_pier, map_zone_snags, map_zone_willow, map_zone_deep или map_zone_moon.

Рыба рассказывает историю после выбора «Отпустить». Выбор «В ящик» оставляет историю доступной при следующей поимке. Варианты с суффиксом _alt используют тот же ID главы. Ночная улика устанавливает dobriki_clue. Старые формулировки записей перечислены в legacy_journal_texts для загрузки прежних сохранений.

После шести глав повторная встреча с профессором открывает план спасения. Главари засчитываются после доставки домой. После возвращения к причалу в ночное время у Rescue загорается сигнал. Открытие клетки включает мягкий свет и переводит разговор к благодарности Кузовка.

## Проверка

Из корня проекта запустите консольную версию Godot 4.7.2.

```powershell
$Godot = "C:\путь\Godot_v4.7.2-stable_win64_console.exe"
& $Godot --headless --path . --xr-mode off --script res://tools/validate_dialogues.gd
& .\tests\run_checks.ps1 -Godot $Godot
```

Тесты story_playthrough и story_playthrough_vr проходят историю через кнопки интерфейса. story_vr_layout проверяет карточки в области 1280 × 720. Для проверки реальной оптики и положения рук нужен шлем.
