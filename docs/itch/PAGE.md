# Страница Ashen Crowns на itch.io

Всё, что нужно для страницы. Загрузку и публикацию делает владелец: войти на
itch.io → **Dashboard → Create new project**, заполнить поля по этому файлу,
загрузить архивы (или `tools/publish_itch.sh`), проверить страницу и нажать
**Save & view page**, затем сменить видимость на **Public**.

## Файлы

| Что | Файл | Куда в форме |
|---|---|---|
| Обложка 630×500 | `cover_630x500.png` | Cover image |
| Баннер 960×220 | `banner_960x220.png` | Edit theme → Banner |
| Скриншоты 1280×720 (7 шт.) | `screenshots/*.png` | Screenshots |
| Иконка 512×512 | `icon_512.png` | (по желанию, для сообществ/соцсетей) |
| Сборка Windows | `builds/AshenCrowns-0.9.0-windows.zip` | Uploads → отметить **Windows** |
| Сборка Linux | `builds/AshenCrowns-0.9.0-linux.zip` | Uploads → отметить **Linux** |

Сборки: `tools/build_release.sh /путь/к/Godot_v4.7.2-stable_linux.x86_64`.
Через butler (вместо ручной загрузки, один раз `butler login`):
`tools/publish_itch.sh <ваш-логин>/ashen-crowns`.

## Поля формы

- **Title:** Ashen Crowns
- **Project URL:** `ashen-crowns`
- **Short description / tagline (RU):** Изометрическая пиксельная RTS: поднимите павшее королевство из пепла.
- **Short description (EN):** An isometric pixel-art RTS: raise a fallen kingdom from the ashes.
- **Classification:** Games
- **Kind of project:** Downloadable
- **Release status:** In development (версия 0.9.0)
- **Pricing:** на ваше усмотрение (для первых тестеров обычно *No payments* или *Donate*)
- **Genre:** Strategy
- **Tags (до 10):** rts, strategy, real-time-strategy, pixel-art, isometric, medieval, fantasy, base-building, singleplayer, godot
- **AI generation disclosure:** **Yes** — честно: код, пиксель-арт (процедурные генераторы), звук и тексты созданы с помощью ИИ-ассистента (Claude) под руководством автора. itch.io требует отметить это при использовании генеративного ИИ.
- **Languages:** Russian (интерфейс и тексты игры на русском)
- **Inputs:** Keyboard, Mouse
- **Accessibility:** Configurable controls (две схемы мыши), Subtitles — нет
- **Community:** Comments (по желанию) — удобно собирать отзывы тестеров
- **Visibility:** сначала **Draft**, проверить страницу, потом **Public** (или **Restricted** для закрытого теста)

## Описание (RU)

**Ashen Crowns — Пепельные короны Астериона**

Двадцать лет назад, в Ночь пепла, Высокая корона Астериона сгорела на алтаре
столицы. Пять корон замолчали, королевство Эстерваль рассыпалось, как зола.
Вы — Хранитель, который ведёт последних поселенцев в Зеленолесье, чтобы заново
разжечь очаг королевства.

Одиночная стратегия в реальном времени в духе классических RTS — со своим
миром, фракциями и пиксель-артом.

**Что в игре**
- Экономика в стиле классических RTS: золотые шахты, лес, еда как лимит армии, содержание войска.
- Стройка с настоящими стадиями: фундамент, каркас в лесах, стены.
- Эпохи и технологии; ратуша растёт от дома старосты до замка.
- Армия: мечники, лучники, всадники, тараны, сторожевые башни.
- Герои с уровнями и способностями: Пепельный рыцарь и Провидица Зари.
- Два соперника со своим характером: Каменный союз и Пепельный орден — война, перемирие, союз, подарки.
- Лагеря нейтральных монстров у богатых шахт, события мира: набеги, беженцы, просьбы соседей.
- Сюжетная хроника из шести глав с портретами героев — или свободная игра.
- Смена дня и ночи, свет окон и костров, дым, пепел, живая вода.
- Обучение для новичков, сохранения, две схемы мыши.

**Управление:** мышь и клавиатура; все клавиши — в игре по F1.

**Язык:** русский.

## Description (EN)

**Ashen Crowns**

Twenty years ago, on the Night of Ash, the High Crown of Asterion burned on
the altar of the capital. The five crowns fell silent and the kingdom of
Esterval crumbled like cinders. You are the Keeper who leads the last settlers
into Greenwood to rekindle the realm.

A single-player real-time strategy game in the spirit of the classic RTS,
with its own world, factions and pixel art.

**Features**
- Classic RTS economy: gold mines, lumber, food as the army limit, upkeep.
- Construction you can watch: foundations, scaffolding, rising walls.
- Eras and technologies; the town hall grows from a manor to a castle.
- Swordsmen, archers, riders, rams and watch towers.
- Heroes with levels and abilities.
- Two rival factions with their own minds — war, truce, alliance and gifts.
- Neutral creep camps guarding rich mines, world events: raids, refugees, requests.
- A six-chapter story chronicle with portraits — or a free sandbox.
- Day and night, glowing windows and fires, smoke, ash and living water.
- A tutorial, saves, two mouse schemes.

**Language:** the game's text is in Russian.

## Системные требования (указать в описании)

- Windows 10/11 64-bit или Linux x86_64.
- Видеокарта с OpenGL 3.3 (рендерер Godot Compatibility).
- 200 МБ на диске, 2 ГБ ОЗУ.

## Перед публикацией

- [ ] Запустить Windows-сборку на настоящей Windows (на этой машине она не проверялась).
- [ ] Решить вопрос лицензии самой игры (сейчас в репозитории её нет) и, если нужно, добавить файл LICENSE.
- [ ] Проверить страницу в режиме Draft, затем открыть доступ.
- [ ] (по желанию) Своя иконка у `.exe`: нужна утилита rcedit (Editor Settings → Export → Windows → rcedit).
