-- Выдержки из Rock'nRogue 1.14.0 Logic.lua: чистые функции расходников (тесты — tests/test_logic.lua, раздел consume).
-- 0.24.6: значок расходников «знакомит» — виден в центре экрана и по клику открывает вкладку «Расходники»,
-- пока очередь пуста и его ещё ни разу не нажимали. С очередью он работает как обычно.
-- 1.0.0: в подсказке значка расходников число в сумках красное, если предметов осталось столько или меньше.
L.CONSUME_LOW_STOCK = 4
function L.IsLowStock(n)
    return type(n) == "number" and n <= L.CONSUME_LOW_STOCK
end

-- 1.14.0: макрос расходников для панели команд (и геймпада). Сам ничего не применяет — нажимает значок аддона
-- (/click), поэтому очередь, выбор руки для яда и выучивание работают как от клика по значку.
-- #showtooltip item:X — панель показывает иконку и подсказку следующего расходника; аддон обновляет строку вне боя.
L.CONSUME_MACRO_NAME = "RocknRogue"
L.CONSUME_MACRO_ICON = 134400 -- знак вопроса: с #showtooltip панель показывает иконку предмета
L.CONSUME_BUTTON_NAME = "RocknRogueConsumeButton"
function L.ConsumeMacroBody(item)
    local click = "/click " .. L.CONSUME_BUTTON_NAME
    if type(item) == "number" then return "#showtooltip item:" .. item .. "\n" .. click end
    return click
end

function L.ConsumeIntroWanted(db)
    if not db or db.consumeIntroDone then return false end
    if db.presetPending then return false end -- 0.25.0: сначала окно выбора профиля
    local q = db.consumeQueue
    return type(q) ~= "table" or #q == 0
end


    return sc
end

---------------------------------------------------------------------------
-- 0.18: расходники одной кнопкой (яды, точильные камни, эликсиры, еда)
---------------------------------------------------------------------------
L.CONSUME_MINUTES = { weapon = 5, elixir = 2, food = 1 } -- «обновлять, если осталось меньше», мин
L.CONSUME_CHARGES_LOW = 5
L.CONSUME_MAX_MINUTES = 30
L.CONSUME_TARGETS = { main = true, off = true, self = true }

-- Вид расходника по классу предмета (Item DB2 Forever): 0/8 — яды и камни, 0/2 и 0/3 — эликсиры, 0/5 — еда.
function L.ConsumeKind(classID, subclassID)
    if classID ~= 0 then return nil end
    if subclassID == 8 then return "weapon" end
    if subclassID == 2 or subclassID == 3 then return "elixir" end
    if subclassID == 5 then return "food" end
    return nil
end

-- Новый пункт очереди для предмета: на оружие — правая рука, остальное — на себя.
function L.ConsumeEntry(itemID, kind)
    return { item = itemID, target = kind == "weapon" and "main" or "self",
             minutes = L.CONSUME_MINUTES[kind] or L.CONSUME_MINUTES.weapon }
end

-- Чистит сохранённую очередь: без предмета — выбросить, цель и порог — в допустимые значения.
function L.SanitizeQueue(queue)
    local out = {}
    if type(queue) ~= "table" then return out end
    for _, e in ipairs(queue) do
        if type(e) == "table" and type(e.item) == "number" then
            local m = tonumber(e.minutes)
            m = m and math.floor(m + 0.5) or L.CONSUME_MINUTES.weapon
            m = math.max(0, math.min(L.CONSUME_MAX_MINUTES, m))
            out[#out + 1] = { item = e.item, target = L.CONSUME_TARGETS[e.target] and e.target or "main", minutes = m }
        end
    end
    return out
end

-- Сколько осталось усилению enchantID на руке: секунды и заряды; нет — nil; скрыто игрой — "unknown".
-- enchants — список C_Item.GetWeaponEnchantInfo: { hasEnchant, enchantID, timeLeft (мс), charges }.
function L.EnchantLeft(enchants, enchantID)
    if type(enchants) ~= "table" or enchantID == nil then return nil end
    for _, e in ipairs(enchants) do
        if type(e) == "table" then
            if L.IsSecret(e.enchantID) or L.IsSecret(e.timeLeft) or L.IsSecret(e.hasEnchant) then return "unknown" end
            if e.hasEnchant ~= false and e.enchantID == enchantID then
                if type(e.timeLeft) ~= "number" then return "unknown" end
                local charges = (not L.IsSecret(e.charges) and type(e.charges) == "number") and e.charges or nil
                return e.timeLeft / 1000, charges
            end
        end
    end
    return nil
end

-- Яды разбойника (база игры Forever 1.60.1: улучшения оружия 0/8 «только для разбойника»).
-- Яд и камень/грузило держатся на руке вместе, а два яда — нет: новый заменяет старый.
L.POISON_ITEMS = {}
for _, id in ipairs({ 2892, 2893, 3775, 3776, 5237, 6947, 6949, 6950, 6951, 8926, 8927, 8928, 8984, 8985, 9186,
    10918, 10920, 10921, 10922, 20844, 217345, 217346, 217347, 226374, 234444 }) do L.POISON_ITEMS[id] = true end

-- "poison" — яд, "enhance" — камень, грузило, масло. Неизвестный предмет — по названию («яд» / «Яд» / poison).
function L.WeaponGroup(item, name)
    if L.POISON_ITEMS[item] then return "poison" end
    if type(name) == "string" and (name:find("\209\143\208\180", 1, true) or name:find("\208\175\208\180", 1, true) or name:lower():find("poison", 1, true)) then
        return "poison"
    end
    return "enhance"
end

-- Несколько ядов на одну руку (чтобы чередовать): пока на руке держится другой яд из очереди,
-- остальные яды этой руки не нужны — "covered". Кончается тот — снова "need".
-- groupOf(item) → "poison" | "enhance"; заменяют друг друга только предметы одной группы.
function L.ApplyRivals(queue, states, infos, groupOf)
    for i, e in ipairs(queue or {}) do
        local info = infos[i] or {}
        if states[i] == "need" and (e.target == "main" or e.target == "off") and info.left == nil then
            local g = groupOf(e.item)
            for j, o in ipairs(queue) do
                local oi = infos[j] or {}
                if j ~= i and o.target == e.target and o.item ~= e.item and states[j] == "ok"
                    and type(oi.left) == "number" and groupOf(o.item) == g then
                    states[i] = "covered"
                    break
                end
            end
        end
    end
    return states
end

-- Состояние пункта: "need" — применить; "ok" — действует; "missing" — нет в сумках; "skip" — не к чему применить;
-- "covered" (L.ApplyRivals) — на руке держится другой яд из очереди.
-- info = { count, hasWeapon, left (сек | nil | "unknown"), charges }.
function L.ConsumeState(entry, info)
    if type(entry) ~= "table" or type(entry.item) ~= "number" then return "skip" end
    info = info or {}
    if not (type(info.count) == "number" and info.count > 0) then return "missing" end
    if entry.target ~= "self" and info.hasWeapon == false then return "skip" end
    local left = info.left
    if left == "unknown" then return "ok" end
    if left == nil then return "need" end
    if left < (entry.minutes or 0) * 60 then return "need" end
    local ch = info.charges
    if type(ch) == "number" and ch > 0 and ch <= L.CONSUME_CHARGES_LOW then return "need" end
    return "ok"
end

-- Первый пункт, который нужно применить, и сколько всего таких. from — с какого пункта искать
-- (правый клик «пропустить»): ищем от него до конца, потом с начала.
-- Перетаскивание строки очереди: переставить пункт from на место перед slot (1..#list+1).
-- Возвращает новый номер пункта, nil — если from неверный.
function L.MoveIndex(list, from, slot)
    if type(list) ~= "table" or type(from) ~= "number" or list[from] == nil then return nil end
    slot = math.max(1, math.min(#list + 1, slot or from))
    if slot == from or slot == from + 1 then return from end
    local v = table.remove(list, from)
    if slot > from then slot = slot - 1 end
    table.insert(list, slot, v)
    return slot
end

-- Куда бросили: relY — сколько пикселей от верха первой строки вниз; ответ — место вставки 1..n+1.
function L.DropSlot(relY, rowH, n)
    local slot = math.floor((relY or 0) / rowH + 0.5) + 1
    return math.max(1, math.min(n + 1, slot))
end

function L.ConsumeNext(states, from)
    states = states or {}
    local first, after, n = nil, nil, 0
    from = from or 1
    for i, st in ipairs(states) do
        if st == "need" then
            n = n + 1
            first = first or i
            if i >= from and not after then after = i end
        end
    end
    return after or first, n
end

-- В бою игра скрывает баффы: остаток досчитываем от последнего замера вне боя (untilT — когда кончится).
function L.AgeInfo(info, now)
    if type(info) ~= "table" then return { left = "unknown" } end
    local out = {}
    for k, v in pairs(info) do out[k] = v end
    if type(info.untilT) == "number" and type(now) == "number" then out.left = info.untilT - now end
    return out
end

-- Бафф, который можно выучить для пункта «на себя»: свой (наложен игроком), со сроком; для еды — только «Сытость»
-- (не сам процесс «Еда» — заклинание предмета). Чужие баффы, пришедшие в те же секунды, не выучиваются.
L.WELL_FED = { ["Сытость"] = true, ["Well Fed"] = true }
function L.LearnableAura(a, kind, itemSpell)
    if type(a) ~= "table" or L.IsSecret(a) then return false end
    if L.IsSecret(a.spellId) or L.IsSecret(a.sourceUnit) or L.IsSecret(a.duration) or L.IsSecret(a.name) then return false end
    if a.sourceUnit ~= "player" then return false end
    if not (type(a.duration) == "number" and a.duration > 0) then return false end
    if itemSpell and a.spellId == itemSpell and kind == "food" then return false end
    if kind == "food" then return L.WELL_FED[a.name] == true end
    return true
end

-- Выучивание по снимкам до/после: before — { id → остаток, сек }, after — { { id, left }, ... }.
-- Новый ID — он; иначе ID, чей остаток подскочил (тот же яд нанесли поверх ещё не выученного) больше чем на минуту.
L.LEARN_JUMP = 60
function L.LearnFrom(before, after)
    before = before or {}
    for _, x in ipairs(after or {}) do
        if before[x.id] == nil then return x.id end
    end
    for _, x in ipairs(after or {}) do
        local b = before[x.id]
        if type(b) == "number" and type(x.left) == "number" and x.left > b + L.LEARN_JUMP then return x.id end
    end
    return nil
end

-- Остаток пункта из двух источников (для еды: выученный бафф или любая «Сытость»): больший из известных.
function L.BestLeft(a, b)
    local na, nb = type(a) == "number", type(b) == "number"
    if na and nb then return math.max(a, b) end
    if na then return a end
    if nb then return b end
    if a == "unknown" or b == "unknown" then return "unknown" end
    return nil
end

-- Выучивание: первый ID из списка after, которого не было в множестве before.
function L.NewOf(before, after)
    for _, id in ipairs(after or {}) do
        if not (before and before[id]) then return id end
    end
    return nil
end
