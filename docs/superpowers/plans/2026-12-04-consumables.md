# Расходники одной кнопкой — план работ

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Вкладка «Расходники» с очередью (предмет → рука/на себя → порог) и защищённая кнопка-значок, которая по клику мыши применяет первый нужный пункт очереди.

**Architecture:** Чистые функции выбора и проверки — в `Logic.lua` (тестируются в `tests/test_logic.lua` без игры). Новый модуль `Consumables.lua` — кнопка `SecureActionButtonTemplate`, сбор состояния из игры, выучивание усилений/баффов, события. Страница настроек — в `Options.lua` (новый блок `Page:Queue()`), переводы — `Locale.lua`.

**Tech Stack:** Lua (WoW Forever 1.60.1, Interface 16001), проверки — fengari через node (`lua-check.js`), смоук-стенд `smoke.lua` в папке сессии.

**Spec:** `docs/2026-12-04-rogueinterface-consumables-design.md`

## Global Constraints

- Папка не git-репозиторий — шагов «commit» нет; после каждой задачи — проверки ниже.
- Все русские строки интерфейса пишутся в коде по-русски и получают английский перевод в `Locale.lua` (`Locale.en`); `check_locale.py` должен дать `missing=0`.
- Любое значение из игры может быть «секретным»: сравнения и арифметика — только после `L.IsSecret`, вызовы API — в `pcall`.
- `SetAttribute`, `Show/Hide`, `SetPoint` защищённой кнопки — только когда `InCombatLockdown()` ложно.
- Новая вкладка — в конец `L.TABS` (индекс 11), внизу окна (без `side`).
- Применение — только клик мышью по значку, без назначения клавиши (решение пользователя). Сдвиг значка — Shift + перетащить; Shift-клик ничего не применяет.
- Пороги по умолчанию: оружие (яды, камни) — 5 мин, эликсиры — 2 мин, еда — 1 мин; диапазон 0–30 мин. Заряды ≤ 5 (если игра сообщает заряды > 0) — «кончается».
- Классы предметов Forever (проверено по Item DB2): яды и точильные камни — класс 0 подкласс 8; эликсиры — 0/2, настойки (flask) — 0/3; еда — 0/5.
- Версия после всех задач — 0.18.0.

Команды проверки (из `C:\Users\GGgamers\Desktop\Wow mods`, `S` — папка сессии со скриптами):
- синтаксис: `node "$S/scripts/lua-check.js" "$S/fengari-pkg" syntax RogueInterface/*.lua` → все `OK`
- тесты: `node "$S/scripts/lua-check.js" "$S/fengari-pkg" run tests/test_logic.lua` → `All tests passed`
- перевод: `PYTHONIOENCODING=utf-8 python "$S/check_locale.py" RogueInterface` → `missing=0`
- смоук: семь сценариев `smoke_{plain,secret,nousable,nodesc,comboplain,notemplates,longnote}.lua` → в каждом `pcall-caught errors: 0`, строки проб совпадают с `(expect …)`

## Review Focus

1. Предмета больше нет в сумках (кончился) — пункт пропускается, кнопка не указывает на отсутствующий предмет, в подсказке «нет в сумках». → тест в Task 1 (`ConsumeNext` со `count = 0`), проба в Task 2.
2. В левой руке нет оружия — пункты левой руки пропускаются, не «зависают» как нужные. → тест в Task 1.
3. Бой начался, пока кнопка выставлена: ни одного `SetAttribute` в бою; на `PLAYER_REGEN_DISABLED` кнопка сброшена. → проба в Task 2 (SECRET-сценарий, где `InCombatLockdown()` истинно).
4. Один и тот же яд в очереди на обе руки: на правой свежий, на левой нет — следующей идёт левая. → тест в Task 1.
5. Остаток времени скрыт игрой или непонятен (секрет) — пункт считается действующим, а не «кончился» (анти-цель: не тратить впустую). → тест в Task 1.

---

### Task 1: Логика очереди в Logic.lua

**Files:**
- Modify: `RogueInterface/Logic.lua` (DEFAULTS, RANGES, ApplyDefaults, L.TABS, новые функции в конце файла)
- Test: `tests/test_logic.lua`

**Interfaces:**
- Produces:
  - `L.CONSUME_MINUTES = { weapon = 5, elixir = 2, food = 1 }`, `L.CONSUME_CHARGES_LOW = 5`, `L.CONSUME_MAX_MINUTES = 30`
  - `L.ConsumeKind(classID, subclassID) -> "weapon"|"elixir"|"food"|nil` (0/8 → weapon; 0/2, 0/3 → elixir; 0/5 → food)
  - `L.ConsumeEntry(itemID, kind) -> { item = itemID, target = "main"|"self", minutes = L.CONSUME_MINUTES[kind] }` (weapon → "main", иначе "self")
  - `L.SanitizeQueue(queue) -> queue` — выбрасывает записи без числового `item`; `target` ∉ {main, off, self} → "main"; `minutes` — целое, зажато 0..30, нечисло → 5
  - `L.EnchantLeft(enchants, enchantID) -> seconds|nil|"unknown"` — по списку `{ hasEnchant, enchantID, timeLeft (мс), charges }`; нет такого усиления → nil; секретный `timeLeft`/`enchantID` → "unknown"; иначе `timeLeft/1000, charges`
  - `L.ConsumeState(entry, info) -> "need"|"ok"|"missing"|"skip"`; `info = { count, hasWeapon, left, charges }`: нет `entry.item` → "skip"; `count` не > 0 → "missing"; цель main/off и `hasWeapon == false` → "skip"; `left == "unknown"` → "ok"; `left == nil` → "need"; `left < minutes*60` → "need"; `charges` > 0 и ≤ 5 → "need"; иначе "ok"
  - `L.ConsumeNext(states) -> index|nil, needCount` — первый "need" и сколько всего "need"
  - `L.NewOf(before, after) -> id|nil` — первый ID из списка `after`, которого нет в множестве `before` (для выучивания усиления/баффа)
  - DEFAULTS: `consumeEnabled = true`; в ApplyDefaults: `db.consumeQueue = L.SanitizeQueue(…)` (новая таблица, если нет), `db.consumeLearned` — таблица, если не таблица; `db.consumePos` не трогать
  - `L.TABS[11] = { key = "consume", name = "Расходники", noPreview = true }`

- [ ] **Step 1: Write the failing tests** (в `tests/test_logic.lua`, раздел `-- 0.18: расходники`)

```lua
check("tabs count", #tabs == 11)                                   -- заменить старую проверку == 10
check("bottom tabs", same(L.TabsOnEdge(false), { 1, 2, 3, 4, 9, 11 }))  -- заменить старую
check("consume tab", L.TABS[11].key == "consume" and not L.TABS[11].side and L.TABS[11].noPreview)
check("consume kinds", L.ConsumeKind(0, 8) == "weapon" and L.ConsumeKind(0, 2) == "elixir"
    and L.ConsumeKind(0, 3) == "elixir" and L.ConsumeKind(0, 5) == "food" and L.ConsumeKind(7, 7) == nil)
local e = L.ConsumeEntry(6947, "weapon")
check("consume entry defaults", e.item == 6947 and e.target == "main" and e.minutes == 5
    and L.ConsumeEntry(8949, "elixir").minutes == 2 and L.ConsumeEntry(2687, "food").target == "self")
local q = L.SanitizeQueue({ { item = 1, target = "x", minutes = 99 }, { target = "main" }, { item = 2, target = "off", minutes = "a" } })
check("queue sanitized", #q == 2 and q[1].target == "main" and q[1].minutes == 30 and q[2].target == "off" and q[2].minutes == 5)
check("defaults: queue and learned tables", type(L.ApplyDefaults({ version = 2 }).consumeQueue) == "table"
    and type(L.ApplyDefaults({ version = 2, consumeLearned = 5 }).consumeLearned) == "table"
    and L.ApplyDefaults({ version = 2 }).consumeEnabled == true)
local ench = { { hasEnchant = true, enchantID = 323, timeLeft = 600000, charges = 40 } }
local left, ch = L.EnchantLeft(ench, 323)
check("enchant left", left == 600 and ch == 40 and L.EnchantLeft(ench, 7) == nil)
local w = { item = 6947, target = "main", minutes = 5 }
check("state: fresh / expiring / absent", L.ConsumeState(w, { count = 3, hasWeapon = true, left = 600 }) == "ok"
    and L.ConsumeState(w, { count = 3, hasWeapon = true, left = 120 }) == "need"
    and L.ConsumeState(w, { count = 3, hasWeapon = true, left = nil }) == "need")
check("state: low charges", L.ConsumeState(w, { count = 3, hasWeapon = true, left = 900, charges = 4 }) == "need"
    and L.ConsumeState(w, { count = 3, hasWeapon = true, left = 900, charges = 0 }) == "ok")
check("state: missing item", L.ConsumeState(w, { count = 0, hasWeapon = true }) == "missing")       -- Review Focus 1
check("state: no off-hand weapon", L.ConsumeState({ item = 6947, target = "off", minutes = 5 }, { count = 3, hasWeapon = false }) == "skip") -- RF 2
check("state: unknown time keeps item", L.ConsumeState(w, { count = 3, hasWeapon = true, left = "unknown" }) == "ok") -- RF 5
check("state: empty row", L.ConsumeState({ target = "main", minutes = 5 }, { count = 3 }) == "skip")
local i, n = L.ConsumeNext({ "ok", "need", "missing", "need" })
check("next: first need", i == 2 and n == 2 and L.ConsumeNext({ "ok", "skip" }) == nil)
check("next: same poison both hands", L.ConsumeNext({ "ok", "need" }) == 2)                         -- RF 4
check("new id", L.NewOf({ [1] = true }, { 1, 5 }) == 5 and L.NewOf({ [1] = true }, { 1 }) == nil)
_G.issecretvalue = function(v) return v == "SECRET_T" end
check("enchant left secret -> unknown", L.EnchantLeft({ { hasEnchant = true, enchantID = 323, timeLeft = "SECRET_T" } }, 323) == "unknown")
_G.issecretvalue = nil
```

- [ ] **Step 2: Run tests — expect FAIL** (`attempt to call a nil value (field 'ConsumeKind')`, tabs count)
- [ ] **Step 3: Implement** the Interfaces above in `Logic.lua`; add `"Расходники"` to `Locale.lua` (`"Consumables"`).
- [ ] **Step 4: Run tests, syntax, locale — expect PASS / missing=0.** Также поправить смоук-пробы, которые считают вкладки (если есть), чтобы ожидали 11.

### Task 2: Consumables.lua — кнопка, состояние, выучивание, события

**Files:**
- Create: `RogueInterface/Consumables.lua`
- Modify: `RogueInterface/RogueInterface.toc` (после `Overlay.lua`), `RogueInterface/Core.lua` (Init + обработчики)
- Test: смоук-стенд `$S/scripts/smoke.lua` (заглушки и пробы)

**Interfaces:**
- Consumes: Task 1 (`L.ConsumeKind`, `L.ConsumeState`, `L.ConsumeNext`, `L.EnchantLeft`, `L.NewOf`, `L.CONSUME_*`).
- Produces (`ns.Consumables = C`):
  - `C:Init()` — создаёт кнопку `CreateFrame("Button", "RogueInterfaceConsumeButton", UIParent, "SecureActionButtonTemplate")` 40×40: иконка, рамка (атлас кнопки панели действий через `U.SetAtlasSafe`, иначе белая рамка), счётчик (FontString в правом нижнем углу), мерцание `U.Pulse`. `RegisterForClicks("LeftButtonDown", "LeftButtonUp")`; атрибут `shift-type1 = "none"` (Shift-клик не применяет); `SetMovable(true)`, `RegisterForDrag("LeftButton")`, перетаскивание только при `IsShiftKeyDown()` и не в бою; позиция → `db.consumePos = { point, relPoint, x, y }` (по умолчанию CENTER UIParent 0, -200). Тикер `C_Timer.NewTicker(10, Refresh)`.
  - `C:Gather() -> states, infos` — для каждого пункта `db.consumeQueue`: `count` (`C_Item.GetItemCount(item)`), `hasWeapon` (`GetInventoryItemID("player", 16/17)` есть и `C_Item.GetItemInfoInstant` → класс 2), `left/charges`: для main/off — `L.EnchantLeft(C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand/OffHand), learnedID)`; если не выучено — `nil`; для self — бафф: `db.consumeLearned[item]` или заклинание предмета (`C_Item.GetItemSpell`) → `C_UnitAuras.GetPlayerAuraBySpellID` → `expirationTime - GetTime()` (0 → «без срока» = ok, секрет → "unknown"); еда без выученного баффа — ищется бафф с именем «Сытость»/«Well Fed» (`C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")`).
  - `C:Refresh()` — вне боя: `Gather` → `L.ConsumeNext` → атрибуты `type = "item"`, `item = "item:<ID>"`, `target-slot = 16/17/nil`; нечего применять → `type = nil`. Вид: иконка следующего предмета (`C_Item.GetItemIconByID`), счётчик = needCount (пусто при 0), альфа 1 при need, 0.4 иначе; мерцание, когда needCount > 0. Кнопка показана, только если `db.consumeEnabled` и очередь не пуста. В бою — только альфа 0.4 и без мерцания.
  - `C:OnCombatStart()` — вызывается из `PLAYER_REGEN_DISABLED`: `type = nil` (в этом обработчике запрет ещё не действует).
  - Выучивание: `HookScript("PreClick")` запоминает `pending = { item, target, kind, time = GetTime(), before = множество enchantID руки или spellID баффов }`. `C:OnEnchantChanged()` / `C:OnAura()`: если `pending` моложе 30 с — `L.NewOf(before, after)`; для еды пропускаются баффы с тем же заклинанием, что у предмета (сам процесс «Еда»). Найдено → `db.consumeLearned[item] = id`, `pending = nil`, запись `db.consumeCheck = { item, id, kind, time }`.
  - Подсказка (OnEnter, `GameTooltip`): заголовок «Расходники», по строке на пункт: имя предмета, рука, остаток («5 мин», «нет в сумках», «кончился», «действует»), внизу серым «Клик — применить следующий. Shift + перетащить — сдвинуть.»
- Core.lua: в Init `ns.Consumables:Init()`; `SafeRegister("WEAPON_ENCHANT_CHANGED")`, `SafeRegister("BAG_UPDATE_DELAYED")`, `SafeRegisterUnit("UNIT_INVENTORY_CHANGED", "player")`; в существующих `UNIT_AURA` → также `ns.Consumables:OnAura()`, `PLAYER_REGEN_DISABLED` → `OnCombatStart()`, `PLAYER_REGEN_ENABLED` и `PLAYER_ENTERING_WORLD` → `Refresh()`.

- [ ] **Step 1: Smoke stubs** в `$S/scripts/smoke.lua`: `SetAttribute/GetAttribute` у кадров (хранить в `self.attrs`; если `InCombatLockdown()` истинно — считать `ATTR_IN_COMBAT = ATTR_IN_COMBAT + 1`), `C_Item.GetItemCount` (`SMOKE_BAG[id]`), `GetInventoryItemID` (`SMOKE_MH/SMOKE_OH`), `C_Item.GetItemInfoInstant` (оружие → класс 2), `C_Item.GetWeaponEnchantInfo` (`SMOKE_ENCH[slot]`), `C_Item.GetItemSpell`, `C_Item.GetItemIconByID`, `C_UnitAuras.GetPlayerAuraBySpellID`/`GetAuraDataByIndex` (`SMOKE_AURAS`), `Enum.WeaponSlot = { MainHand = 0, OffHand = 1 }`, `C_Timer.NewTicker` (не крутить).
- [ ] **Step 2: Smoke probes** (ожидания в выводе):
  - очередь {яд 6947 main, яд 6947 off, эликсир 8949 self}; всё отсутствует на руках → `type=item item=item:6947 target-slot=16 count=3 shown=true`
  - `SMOKE_ENCH[0]` = выученное усиление 10 мин → следующий — левая рука: `target-slot=17 count=2` (RF 4)
  - `SMOKE_OH = nil` → пункт левой руки пропущен, следующий — эликсир: `target-slot=nil item=item:8949`
  - `SMOKE_BAG[8949] = 0` → `type=nil`, подсказка содержит «нет в сумках» (RF 1)
  - выучивание: PreClick по яду main → `SMOKE_ENCH[0]` получает новое enchantID 323 → `fire("WEAPON_ENCHANT_CHANGED")` → `db.consumeLearned[6947] == 323`
  - Shift-клик: атрибут `shift-type1 == "none"`
  - бой (PLAIN-сценарий; заглушку `InCombatLockdown` сделать `return SECRET_MODE or SMOKE_LOCKDOWN == true`): `fire("PLAYER_REGEN_DISABLED")` при `SMOKE_LOCKDOWN = false` → `type=nil`; затем `SMOKE_LOCKDOWN = true`, `fire("BAG_UPDATE_DELAYED")`, `fire("WEAPON_ENCHANT_CHANGED")` → `ATTR_IN_COMBAT == 0` (RF 3); `SMOKE_LOCKDOWN = false`, `fire("PLAYER_REGEN_ENABLED")` → атрибуты снова выставлены
  - SECRET-сценарии: `InCombatLockdown()` там всегда истинно — пробы атрибутов ожидают «ничего не выставлено» и `ATTR_IN_COMBAT == 0`
  - `db.consumeEnabled = false` → кнопка скрыта; пустая очередь → скрыта
- [ ] **Step 3: Run smoke — expect FAIL** (нет `ns.Consumables`).
- [ ] **Step 4: Implement** `Consumables.lua`, toc, Core по Interfaces; новые русские строки подсказки — в `Locale.lua`.
- [ ] **Step 5: Run all checks — expect PASS**, все пробы совпадают с ожиданиями во всех семи сценариях.

### Task 3: Вкладка «Расходники» в Options.lua

**Files:**
- Modify: `RogueInterface/Options.lua` (новый метод `Page:Queue()`, страница `NewPage(11)`), `RogueInterface/Locale.lua`
- Test: смоук-пробы страницы

**Interfaces:**
- Consumes: Task 1 (`L.ConsumeKind`, `L.ConsumeEntry`, `L.SanitizeQueue`), Task 2 (`ns.Consumables:Refresh()`).
- Produces: страница 11:
  - `p:Header("Основное", { open = true })`; `p:Check("consumeEnabled", "Расходники одной кнопкой", { tooltip = "Значок на экране: клик применяет следующий нужный расходник из очереди. В бою не работает." })`; `p:Note("Клик по значку — применить следующий нужный пункт. Действующее пропускается. Shift + перетащить — сдвинуть значок.", 2)`
  - `p:Header("Очередь")`; `p:Queue()` — один блок переменной высоты: по строке на пункт `db.consumeQueue` (номер; выпадающий список предмета; выбор цели; порог; ↑ ↓ ×) и кнопка «+ Добавить» внизу. Изменение очереди → `L.SanitizeQueue`, пересборка строк, `self:Relayout()`, `OnChanged()`, `ns.Consumables:Refresh()`.
  - Список предметов: обход сумок (`C_Container.GetContainerNumSlots/GetContainerItemID` по сумкам 0..4), уникальные ID, `L.ConsumeKind` по `C_Item.GetItemInfoInstant`; подменю «На оружие», «Эликсиры», «Еда»; подпись — имя (`C_Item.GetItemNameByID`, пока не загружено — «item:ID»). Текущий предмет, которого уже нет в сумках, всё равно показывается в кнопке списка (серым). Выбор предмета заполняет цель и порог по `L.ConsumeEntry`, если строка была пустой или вид предмета сменился.
  - Цель: для вида weapon — выпадающий «Правая рука» / «Левая рука»; для elixir/food — серый текст «на себя».
  - Порог: числовое поле-кнопки «−» / «+» с подписью «N мин» (шаг 1, 0..30).
  - Строка «+ Добавить» добавляет пустой пункт `{ target = "main", minutes = 5 }`.
- [ ] **Step 1: Smoke probes:** вкладка 11 существует, внизу, называется «Расходники»; «+ Добавить» → в `db.consumeQueue` новый пустой пункт (после Sanitize он отбрасывается только при сохранении, в окне — виден как «Выберите предмет»); выбор эликсира из меню → `target = "self"`, `minutes = 2`; ↑ меняет порядок; × удаляет; «+» у порога 30 → остаётся 30. Ожидания — в выводе пробы.
- [ ] **Step 2: Run smoke — expect FAIL.**
- [ ] **Step 3: Implement** `Page:Queue()` и страницу. Пустые пункты (без `item`) хранятся в окне, но `L.SanitizeQueue` в ApplyDefaults их выбрасывает при следующей загрузке — так задумано.
- [ ] **Step 4: Run all checks — expect PASS**, locale `missing=0`.

### Task 4: Версия и документы

**Files:** `RogueInterface/RogueInterface.toc` (Version 0.18.0, Notes — «расходники одной кнопкой»), `RogueInterface/README.md` (заголовок 0.18.0, раздел «Новое в 0.18.0» с пунктами для проверки в игре из «Проверить в игре» спецификации; в установке — новый файл `Consumables.lua`, нужен перезапуск игры, не `/reload`), `docs/2026-12-03-rogueinterface-design.md` (раздел «Версия 0.18.0» со ссылкой на спецификацию), память проекта.

- [ ] **Step 1:** Обновить файлы.
- [ ] **Step 2:** Финальный прогон всех проверок — PASS.
