# ASHEN CROWNS

Одиночная 2D-изометрическая пиксельная RTS / sandbox city-builder в мире Астерион.
Главный документ требований — [`ASHEN_CROWNS_MASTER_GDD.md`](ASHEN_CROWNS_MASTER_GDD.md).

**Текущий этап:** Milestone 1 — First Settlement (ратуша, рабочие, рубка деревьев, доставка дерева, счётчик в HUD).

![Milestone 1](docs/development_log/m1_screenshot.png)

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

## Управление

| Действие | Управление |
|---|---|
| Перемещение камеры | WASD или стрелки (работает при любой раскладке — физические клавиши) |
| Приблизить / отдалить | колесо мыши (масштабирование к курсору) |
| Выбрать рабочего | ЛКМ по рабочему (ЛКМ по пустому месту — снять выбор) |
| Идти | ПКМ по земле |
| Рубить дерево | ПКМ по дереву (по стволу или кроне) выбранным рабочим |
| Снять выбор | Esc |

Рабочий сам ходит к дереву, рубит, относит ношу (10 дерева) в ратушу и возвращается.
Когда дерево кончается, остаётся пень, а рабочий переходит к ближайшему дереву.

Масштаб — целые уровни x1…x4, чтобы пиксель-арт оставался чётким. Центр камеры не выходит за ромб карты.

## Проверки

Автотесты (код выхода 0 и строка `RESULT: OK` — все проверки прошли):

```bash
godot --headless --path . --script res://tests/test_milestone0.gd
```

```bash
godot --headless --path . --script res://tests/test_milestone1.gd
```

- Milestone 0: настройки проекта, загрузка сцены, отрисовка карты, панорамирование, zoom, границы.
- Milestone 1: выбор кликом, перемещение, цикл рубки и доставки, сохранение количества дерева, истощение дерева, общий ресурс у нескольких рабочих, недостижимая цель.

## Перегенерация placeholder-арта

Тайлы и спрайты окружения — **временные** процедурные заглушки (см. `docs/ART_STYLE_GUIDE.md`).

```bash
python3 tools/art/generate_placeholder_art.py
```

```bash
cd tools/art && python3 generate_settlement_art.py && cd ../..
```

```bash
godot --headless --import --path .
```

```bash
godot --headless --path . --script res://tools/build_tileset.gd
```

## Структура

```text
scenes/      main/ (корневая сцена), world/ (карта и пропсы), units/, buildings/, ui/ (HUD)
scripts/     core/ camera/ world/ units/ workers/ buildings/ economy/ ui/
assets/      tilesets/, sprites/{environment,units,buildings}/, ui/
data/        игровые данные: units/worker.tres, resources/tree.tres, buildings/town_hall.tres
docs/        ART_STYLE_GUIDE.md, architecture/, development_log/
tests/       headless-автотесты
tools/       генератор арта и сборщик TileSet (игнорируются Godot через .gdignore)
```
