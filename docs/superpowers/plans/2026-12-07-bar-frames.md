# Рамки полос энергии и здоровья — план (Gazeline 2.17.0)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** у полосы энергии и у «вашего здоровья» — отдельно — выбор рамки: Ретейл / Одноцветная (цвет, толщина, фон) / Полоса ретейла / Полоса задания / Кастбар / Подсказка.

**Architecture:** данные и проверка настроек — в `Logic.lua` (тестируемо); рисование — одна функция `U.SetBarFrame` в `Util.lua`, которую зовут HUD, предпросмотр и окно профилей; настройки — в `Options.lua` вместо галочки «Рамка вокруг полосы».

**Tech Stack:** Lua 5.1 (WoW Forever 1.60.1), проверки — `sh tools/run_tests.sh`, `sh tools/run_smoke.sh`.

**Spec:** `docs/superpowers/specs/2026-12-07-bar-frames-design.md`

## Global Constraints
- Стили (ключи): `retail`, `mono`, `bar`, `objective`, `castbar`, `tooltip`; по умолчанию `retail`.
- Ключи настроек на полосу P ∈ {`energy`, `playerHealth`}: `PBorderStyle`, `PBorderColor` (hex, `000000`), `PBorderSize` (1–3, 1), `PBorderBg` (`none` | `dark` | `retail`, по умолчанию `none`).
- Старая галочка `PBorder = true` → `mono`, `000000`, 1, `retail`; ключи `energyBorder` / `playerHealthBorder` удаляются (и при входе, и при загрузке старого профиля).
- Только графика клиента; нет атласа стиля → рисуется `retail`, нет и его → тёмный фон.
- Lua 5.1: не больше 60 upvalue на функцию (проверка — fengari-51 в `run_tests.sh`).
- Все новые русские строки — в `Locale.en` и `tools/i18n` (de/es/fr), `run_tests.sh` без замечаний.
- Проба `/gz borders` удаляется: `_BorderSpike.lua`, строка в `Gazeline.toc`, ветка `borders` в `Core.lua`.
- Версия 2.17.0 (toc, README).

## Review Focus
1. Стиль меняют туда-обратно без /reload: слои прошлого стиля должны прятаться, а не накапливаться (повторный вызов не создаёт новые текстуры).
2. Высота полосы 4 и 28: игровые рамки масштабируются от высоты и не выворачиваются (отрицательные/нулевые размеры).
3. Старый профиль с `energyBorder = true` (снимок до 2.17.0), загруженный кнопкой профиля, выглядит как раньше.
4. Кривые значения в файле настроек (`energyBorderStyle = "foo"`, `energyBorderSize = 7`, `energyBorderColor = "zz"`) → по умолчанию.
5. «Сбросить все настройки» (BLANK) — рамки остаются по умолчанию, ошибок нет.

---

### Task 1: Настройки рамок в Logic

**Files:** Modify `Gazeline/Logic.lua` (DEFAULTS ~312/479, `L.RANGES` ~719, `L.ApplyDefaults` ~1511–1640, `L.ApplyProfile` ~2572); Test `tests/test_logic.lua` (заменить проверки «bar border» ~1790).

**Interfaces — Produces:**
- `L.BAR_FRAME_STYLES` — список `{ key, name }` в порядке: retail «Ретейл», mono «Одноцветная», bar «Полоса ретейла», objective «Полоса задания», castbar «Кастбар», tooltip «Подсказка».
- `L.BAR_FRAME_BGS` — `{ none «Без фона», dark «Тёмный», retail «Подложка ретейла» }`.
- `L.FindBarFrameStyle(key)`, `L.FindBarFrameBg(key)` — запись или nil (как `L.FindHealthText`).
- `L.BAR_FRAME_PREFIXES = { "energy", "playerHealth" }`.
- `L.RANGES.energyBorderSize = { 1, 3 }`, `L.RANGES.playerHealthBorderSize = { 1, 3 }`.

- [ ] **Step 1: тесты** (вместо трёх «bar border»):
```lua
local d = L.ApplyDefaults({})
check("bar frame: defaults", d.energyBorderStyle == "retail" and d.playerHealthBorderStyle == "retail"
    and d.energyBorderColor == "000000" and d.energyBorderSize == 1 and d.energyBorderBg == "none")
check("bar frame: six styles, retail first", #L.BAR_FRAME_STYLES == 6 and L.BAR_FRAME_STYLES[1].key == "retail"
    and L.FindBarFrameStyle("tooltip") and not L.FindBarFrameStyle("legacy"))
local m = L.ApplyDefaults({ energyBorder = true, playerHealthBorder = false })
check("bar frame: old tick migrates", m.energyBorderStyle == "mono" and m.energyBorderColor == "000000"
    and m.energyBorderSize == 1 and m.energyBorderBg == "retail" and m.playerHealthBorderStyle == "retail"
    and m.energyBorder == nil and m.playerHealthBorder == nil)
local bad = L.ApplyDefaults({ energyBorderStyle = "foo", energyBorderSize = 7, energyBorderColor = "zz", energyBorderBg = 3 })
check("bar frame: bad values -> defaults", bad.energyBorderStyle == "retail" and bad.energyBorderSize == 1
    and bad.energyBorderColor == "000000" and bad.energyBorderBg == "none")
local snap = L.MakeProfile(L.ApplyDefaults({ energyBorderStyle = "bar" }))
check("bar frame: in profiles", snap.energyBorderStyle == "bar" and snap.playerHealthBorderStyle == "retail")
local db2 = L.ApplyDefaults({})
L.ApplyProfile(db2, { playerHealthBorder = true })
check("bar frame: old profile migrates", db2.playerHealthBorderStyle == "mono" and db2.playerHealthBorderBg == "retail")
local blank = L.ApplyDefaults({ energyBorderStyle = "tooltip" }); L.BlankSettings(blank)
check("bar frame: blank reset -> retail", blank.energyBorderStyle == "retail" and blank.energyBorderSize == 1)
```
- [ ] **Step 2:** `sh tools/run_tests.sh` — Expected: эти проверки FAIL.
- [ ] **Step 3: реализация.** DEFAULTS: 8 ключей вместо `energyBorder`/`playerHealthBorder`. В `ApplyDefaults` — до общих проверок: если `db[P.."Border"] == true` и `db[P.."BorderStyle"] == nil` → mono/000000/1/retail; затем `db[P.."Border"] = nil`; проверки: стиль и фон по `Find…`, цвет по `L.HexToRGB` (+ `:lower()`), размер — целое в `L.RANGES` (как прочие ползунки). В `ApplyProfile` до `L.ApplyDefaults(db)`: если `data[P.."BorderStyle"] == nil` и `data[P.."Border"] == true` → `db[P.."Border"] = true; db[P.."BorderStyle"] = nil`.
- [ ] **Step 4:** `sh tools/run_tests.sh` — Expected: «All tests passed», «Проверки: OK» (Options ещё со старыми ключами — галочки просто не работают; исправит Task 3).

### Task 2: Рисование `U.SetBarFrame` и подключение

**Files:** Modify `Gazeline/Util.lua` (`U.NewBar` ~404, `U.SetBarBorder` ~426 — заменить), `Gazeline/HUD.lua` (`CreateEnergyBar` ~260, вызовы ~532), `Gazeline/Preview.lua` ~540, `Gazeline/Presets.lua` ~205; `tools/smoke/smoke.lua` (проба); Delete `Gazeline/_BorderSpike.lua`, строку в `Gazeline.toc`, ветку `borders` в `Core.lua`.

**Interfaces:**
- Consumes: ключи и списки Task 1.
- Produces: `U.SetBarFrame(bar, db, prefix)` — рисует рамку полосы `bar` по `db[prefix.."BorderStyle"/"Color"/"Size"/"Bg"]`; повторный вызов только переключает видимость/цвет/размер уже созданных слоёв (кэш в `bar.gzFrame[style]`). Возвращает фактически нарисованный стиль (с учётом запасного `retail`).

- [ ] **Step 1: smoke-проба** в `smoke.lua` (рядом с прочими пробами HUD): для каждой полосы и каждого стиля из `L.BAR_FRAME_STYLES` поставить стиль, `ns.HUD:Refresh()` (или функция, которой HUD применяет настройки), высоты 4 и 28; вывести строку
  `bar frames: styles=<N ок>/12 textures after 3 rounds=<a>/<b> (expect 12/12, a == b)` — b = число текстур полосы после первого круга, a — после третьего (слои не копятся). И `old tick: style=mono bg=retail` после `L.ApplyDefaults({energyBorder=true})`.
- [ ] **Step 2:** `sh tools/run_smoke.sh plain` — Expected: проба падает (функции нет).
- [ ] **Step 3: реализация.** Геометрия стилей — из `_BorderSpike.lua` (одобрена пользователем): `retail` — атлас `UI-HUD-CoolDownManager-Bar-BG`, TOPLEFT -2,3 / BOTTOMRIGHT 6,-7; `mono` — 4 линии толщиной Size снаружи (как бывший `U.SetBarBorder`), фон по Bg (`dark` — WHITE8X8 чёрный 0.6 по полосе; `retail` — как стиль retail); `bar` — s=h/18, фон три части 29·s, рамка три части 35·s, вынос 3·s / 6.5·s; `objective` — s=h/22, фон `objectivewidget-bar-background`, рамка 10·s, вынос 4·s / 5·s; `castbar` — тёмный фон + `ui-castingbar-frame-c60` (иначе `ui-castingbar-frame`), s=h/11, вынос 2.5·s / 2·s; `tooltip` — BackdropTemplate, `UI-Tooltip-Border`, edgeSize 8 (h<12) / 12, вынос 3 / 4, цвет 0.8, тёмный фон. Размеры зависят от высоты — при каждом вызове пересчитывать. `U.NewBar` и `CreateEnergyBar` больше не создают подложку сами; HUD/Preview/Presets зовут `U.SetBarFrame(bar, db, "energy")` / `(…, "playerHealth")` там, где сейчас `U.SetBarBorder`, и после смены высоты.
- [ ] **Step 4:** `sh tools/run_tests.sh` и `sh tools/run_smoke.sh` — Expected: проба `12/12`, `a == b`; прочие отличия от эталона — только новая строка пробы; `pcall-caught errors: 0` во всех 11 вариантах. Эталон обновить `--update` после чтения отличий.

### Task 3: Настройки в окне, переводы, документы

**Files:** Modify `Gazeline/Options.lua` (~1485–1506), `Gazeline/Locale.lua` (`tools/add_locale.py`), `tools/i18n/*.tsv` (`add_keys.py`, `build.py Gazeline`), `Gazeline/Gazeline.toc`, `Gazeline/README.md`, `docs/2026-12-03-rogueinterface-design.md`, `docs/testing-checklist.md`; Test: smoke-строки окна настроек.

- [ ] **Step 1:** у каждой полосы вместо `p:Check(P.."Border", …)`:
  `p:Choice(P.."BorderStyle", "Рамка", L.BAR_FRAME_STYLES, { deps = { show } })`,
  `p:Color(P.."BorderColor", "Цвет рамки", { deps = { show, mono } })`,
  `p:Slider(P.."BorderSize", "Толщина рамки", { suffix = " px", deps = { show, mono } })`,
  `p:Choice(P.."BorderBg", "Фон", L.BAR_FRAME_BGS, { deps = { show, mono } })`,
  где `mono = function(db) return db[P.."BorderStyle"] == "mono" end`; подсказка у «Рамка»: «Вид рамки вокруг полосы. „Одноцветная“ — простая линия: цвет, толщина и фон настраиваются ниже.» Убрать `BORDER_TIP`.
- [ ] **Step 2:** переводы новых строк (названия стилей и фонов, подписи, подсказка) — en/de/es/fr; удалить ключи старой подсказки/подписи, если больше не используются (`unused_locale.py`).
- [ ] **Step 3:** версия 2.17.0 в toc и README (абзац про рамки), раздел 2.17.0 в дизайн-документе и чек-листе (пункты «Проверить в игре» из spec).
- [ ] **Step 4:** `sh tools/run_tests.sh` → «Проверки: OK»; `sh tools/run_smoke.sh` → 11 вариантов без ошибок, на de/es/fr «NO … TRANSLATION: 4»; отличия от эталона — строки окна настроек с новыми контролами и проба Task 2; затем `--update`.
