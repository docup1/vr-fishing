# Rokid Max в старой версии игры

Режим `--rokid` сохраняет **одно цельное изображение**, старый интерфейс и пиксельный эффект. Гироскоп поворачивает только камеру. Управление персонажем и рыбалкой остаётся клавиатурой и мышью. Клавиша **H** устанавливает текущее направление взгляда как центр.

## Mac

Нужны macOS 14 или новее, Swift toolchain (Xcode Command Line Tools) и `libusb` (`brew install libusb`). Скрипт использует [RokidKit из rokid-spatial](https://github.com/angkaworn-dotcom/rokid-spatial) для чтения датчиков Rokid Max и отправляет их поворот в игру. При первом запуске Swift скачает и соберёт зависимость.

Из папки проекта:

```sh
sh tools/run_rokid_mac.sh
```

Если Godot лежит не в `/Applications/Godot.app`, укажите путь:

```sh
GODOT_BIN="/путь/к/Godot.app/Contents/MacOS/Godot" sh tools/run_rokid_mac.sh
```

После запуска положите очки неподвижно примерно на 8 секунд для калибровки, затем наденьте и нажмите **H**, глядя прямо. В очках оставьте обычный режим 2D; SBS включать не нужно. Если macOS не даёт читать датчики, разрешите Terminal доступ в **System Settings → Privacy & Security → Input Monitoring**.

## Windows или другой источник датчика

Запустите Godot с аргументом `--rokid`, отключив OpenXR:

```sh
godot --path . --xr-mode off -- --rokid
```

Игра принимает стандартный [OpenTrack UDP](https://github.com/opentrack/opentrack/wiki/UDP-Protocol) на `127.0.0.1:4242`: шесть little-endian `double` (`x, y, z, yaw, pitch, roll`) с углами в градусах. Если датчик не подключён, камера продолжит управляться мышью.
