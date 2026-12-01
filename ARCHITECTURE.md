# Устройство проекта

Текущий проект — работающий прототип, который постепенно разделяется на сцены и небольшие системы. `main.tscn` запускает `game.gd`, где пока остаётся общая игровая сессия; системы получают ссылку на неё. Это ещё не полностью независимая архитектура.

- `scenes/world/world_definition.gd` и `prototype_world.tscn` — параметры сменяемой локации, точки появления, вода, карта, области и сюжетные участки. Визуальный прототип строится в `systems/world.gd`; альтернативная сцена может отключить его и содержать свою геометрию.
- `scenes/models/model_alignment.tres` — отдельная редактируемая калибровка масштаба и ориентации моделей лодки, вёсел, удочки, часов и рыбы. Сцена мира может использовать свою копию ресурса после обновления моделей.
- `systems/session.gd` — игровой цикл, время суток и переходы состояний; `systems/world.gd` — создание прототипного окружения, лодки, игрока и визуальных объектов.
- `systems/boat.gd` и `systems/shore.gd` — ход лодки, гребля, границы и высадка; доступны прямоугольные области прототипа и проверка коллизий для импортированной локации.
- `systems/vr.gd` — OpenXR, трекинг, захват вёсел, симулятор и вибрация; `systems/vr_fishing.gd` — жесты удочкой и вращение катушки.
- `systems/fishing.gd` — этапы ловли и исход попытки. `data/dialogues.json` и `systems/narrative.gd` — реплики, переходы и сюжетные последствия; `data/story_config.json` задаёт порядок обязательных историй и условия возврата к ведуну без зашитого в коде числа частей.
- `systems/audio.gd` создаёт короткий сигнал поклёвки; общая громкость регулируется в настройках игрока.
- `systems/ui.gd`, `systems/interaction_ui.gd`, `systems/menu.gd` — игровой интерфейс, часы, ящик и меню. `systems/tuning.gd` — параметры физики, внутриигровые слайдеры, диагностика и профили; `systems/remote_tuning.gd` и `tools/vr_tuning.html` — отладочная панель на компьютере, которая меняет эти же параметры в работающей VR-игре через локальное соединение. `systems/settings.gd` — настройки игрока.
- `systems/save.gd` — версионированное сохранение с резервной копией и миграцией старых ключей участков. `world_id` позволяет перенести прогресс в новую локацию и сбросить только несовместимые координаты. Прогресс хранится отдельно от настроек и профилей.

Масса игрока и лодки влияет на ускорение, поворот и приблизительную осадку. Гребля и вода рассчитываются приближённо; указанные коэффициенты не являются полноценной симуляцией жидкости. Реализация трекинга и интерфейса требует проверки в настоящем шлеме.

## Проверки

Используйте Godot версии проекта. Из корня проекта:

Общий запуск в PowerShell: `./tests/run_checks.ps1 -Godot "путь к Godot_console.exe"`. Скрипт проверяет и код завершения, и сообщения об ошибках Godot. Графические проверки запускаются отдельно.

На macOS/Linux: `sh tests/run_checks.sh "/путь/к/Godot"`. В стандартном приложении macOS исполняемый файл находится внутри `Godot.app/Contents/MacOS/`.

```powershell
godot --headless --path . --xr-mode off --script res://tests/flow.gd
godot --headless --path . --xr-mode off --script res://tests/vr_flow.gd
godot --headless --path . --xr-mode off --script res://tests/simulator_flow.gd -- --simulate-vr
godot --headless --path . --xr-mode off --script res://tests/tuning_flow.gd
godot --headless --path . --xr-mode off --script res://tests/persistence_flow.gd
godot --headless --path . --xr-mode off --script res://tests/vr_gestures.gd
godot --headless --path . --xr-mode off --script res://tests/narrative_flow.gd
godot --headless --path . --xr-mode off --script res://tests/model_contract.gd
godot --headless --path . --xr-mode off --script res://tests/desktop_model_contract.gd
godot --headless --path . --xr-mode off --script res://tests/model_alignment.gd
godot --headless --path . --xr-mode off --script res://tests/world_flow.gd
godot --headless --path . --xr-mode off --script res://tests/story_content.gd
godot --headless --path . --xr-mode off --script res://tests/story_layout.gd
godot --headless --path . --xr-mode off --script res://tests/boss_zones.gd
godot --headless --path . --xr-mode off --script res://tests/remote_tuning_flow.gd -- --simulate-vr
```

`tests/gui_menu.gd`, `tests/gui_dialogue.gd` и `tests/gui_tuning.gd` дополнительно проверяют нажатия мышью в настоящем окне Godot; запускаются без `--headless`. Для снимка панели добавьте `-- --capture` к запуску `gui_tuning.gd`.

`tests/gui_model_review.gd -- --simulate-vr` сохраняет снимок вида из лодки в папку данных Godot и проверяет, что подсказки не закрывают руки и вёсла. Это обзор симулятора, а не проверка стереоскопического изображения в шлеме.

Эти тесты проверяют логику и некоторые размеры/направления, но не доказывают удобство хвата, читаемость в VR или производительность на автономном устройстве. После изменений обязательно отдельно проверять Quest/PICO и экспортированный APK.
