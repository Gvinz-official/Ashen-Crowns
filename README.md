# ASHEN CROWNS

Одиночная 2D-изометрическая пиксельная RTS / sandbox city-builder в мире Астерион.
Главный документ требований — [`ASHEN_CROWNS_MASTER_GDD.md`](ASHEN_CROWNS_MASTER_GDD.md).

**Текущий этап:** Milestone 0 — Foundation (тестовая изометрическая карта, камера, минимальный HUD).

![Milestone 0](docs/development_log/m0_screenshot_zoom1.png)

## Требования

- Godot **4.7.x** (проверено на 4.7.2-stable), сборка Standard (GDScript, без .NET).
- Linux или Windows.
- Только для перегенерации placeholder-арта: Python 3 + Pillow.

## Запуск

1. Откройте Godot → **Import** → выберите `project.godot` в корне репозитория.
2. Дождитесь импорта ассетов и нажмите **Run Project** (F5).

Или из терминала (путь к бинарнику Godot подставьте свой):

```bash
godot --path . 
```

## Управление (Milestone 0)

| Действие | Управление |
|---|---|
| Перемещение камеры | WASD или стрелки (работает при любой раскладке — физические клавиши) |
| Приблизить / отдалить | колесо мыши (масштабирование к курсору) |

Масштаб — целые уровни x1…x4, чтобы пиксель-арт оставался чётким. Центр камеры не выходит за ромб карты.

## Проверки

Автотест Milestone 0 (настройки проекта, загрузка сцены, отрисовка карты, панорамирование, zoom, границы):

```bash
godot --headless --path . --script res://tests/test_milestone0.gd
```

Код выхода 0 и строка `RESULT: OK` — все проверки прошли.

## Перегенерация placeholder-арта

Тайлы и спрайты окружения — **временные** процедурные заглушки (см. `docs/ART_STYLE_GUIDE.md`).

```bash
python3 tools/art/generate_placeholder_art.py
```

```bash
godot --headless --import --path .
```

```bash
godot --headless --path . --script res://tools/build_tileset.gd
```

## Структура

```text
scenes/      main/ (корневая сцена), world/ (карта и пропсы), ui/ (HUD)
scripts/     core/ camera/ world/ ui/ (+ пустые папки будущих систем)
assets/      tilesets/ (атлас 72x40, TileSet), sprites/environment/
data/        централизованные игровые данные (с Milestone 1+)
docs/        ART_STYLE_GUIDE.md, architecture/, development_log/
tests/       headless-автотесты
tools/       генератор арта и сборщик TileSet (игнорируются Godot через .gdignore)
```
