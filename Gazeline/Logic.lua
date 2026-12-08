-- Gazeline: чистая логика без обращений к игровому интерфейсу.
local _, ns = ...
ns = ns or {}

local L = {}
ns.Logic = L

-- Ранги Коварного удара, от старшего к младшему.
L.SS_IDS = { 11294, 11293, 8621, 1760, 1759, 1758, 1757, 1752 }
L.FALLBACK_COST = 45
L.FALLBACK_MAX = 100
L.MAX_COMBO = 5
L.DB_VERSION = 3 -- 3: 2.17.1, рамка «Полоса задания» по умолчанию

-- Ранги Потрошения, от старшего к младшему.
L.EVIS_IDS = { 31016, 11300, 11299, 8624, 8623, 6762, 6761, 6760, 2098 }
L.EVIS_FALLBACK_COST = 35
-- Урон по данным игры (SpellEffect, сборка 1.60.1.71139): разброс базы и прибавка за поинт.
L.EVIS_TABLE = {
    [2098]  = { 1, 5, 5 },
    [6760]  = { 3, 11, 11 },
    [6761]  = { 6, 20, 19 },
    [6762]  = { 10, 30, 31 },
    [8623]  = { 15, 45, 45 },
    [8624]  = { 22, 66, 71 },
    [11299] = { 34, 102, 110 },
    [11300] = { 48, 144, 151 },
    [31016] = { 54, 162, 170 },
}
-- Доля силы атаки за поинт (правило классики; в данных Forever не записана — калибруется по игре).
L.EVIS_AP_COEF = 0.03

-- Shank (данные Forever 1.60.1.71139): удар левой рукой, цена 5 энергии, возвращает энергию
-- (ранг 1 — 15, с 24 уровня; ранг 2 — 25, с 44 уровня), перезарядка 10 с. Ранги — от старшего к младшему.
L.SHANK_IDS = { 1329549, 1329283 }
L.SHANK_GAIN = { [1329549] = 25, [1329283] = 15 }
L.SHANK_COST = 5
L.SHANK_FALLBACK_GAIN = 25
L.GCD_MAX = 1.5 -- перезарядка не длиннее — это общая (GCD), приём готов

-- Riposte (талант ветки «Бой» в Forever): доступен только после парирования (~5 с), цена 10 энергии,
-- перезарядка 6 с, 150% урона оружием и обезоруживание на 6 с.
L.RIPOSTE_IDS = { 14251 }
L.RIPOSTE_FALLBACK_COST = 10

-- Kick (данные Forever 1.60.1.71139): прерывание, ранги 12/26/42/58 уровня, 25 энергии, перезарядка 10 с.
-- Черта на полосе — только пока цель кастует. Ранги — от старшего к младшему.
L.KICK_IDS = { 1769, 1768, 1767, 1766 }
L.KICK_FALLBACK_COST = 25

-- 1.2.0: Парализующий удар (данные Forever 1.60.1.71139): ранги 6/18/32/46/60 уровня и 1324481 (запись Forever),
-- 45 энергии, перезарядка 10 с, у всех разбойников. Засечка видна всегда или только пока цель кастует (gougeShow).
L.GOUGE_IDS = { 1324481, 11286, 11285, 8629, 1777, 1776 }
L.GOUGE_FALLBACK_COST = 45

-- 1.3.0: добивания (данные Forever 1.60.1.71139). Засечка видна с выбранного числа комбо-поинтов, как у Потрошения.
-- Удар по почкам: ранги 30/50 уровня и записи Forever 1324474/1324475, 25 энергии, перезарядка 20 с.
L.KIDNEY_IDS = { 1324475, 8643, 1324474, 408 }
L.KIDNEY_FALLBACK_COST = 25
-- Рваная рана: ранги 20–60 уровня, 25 энергии, без перезарядки. Висит ли она уже на цели — не учитывается.
L.RUPTURE_IDS = { 11275, 11274, 11273, 8640, 8639, 1943 }
L.RUPTURE_FALLBACK_COST = 25
-- 1.4.0: Мясорубка — ранги 10/42 уровня, 25 энергии, без перезарядки. Висит ли бафф — не учитывается.
L.SND_IDS = { 6774, 5171 }
L.SND_FALLBACK_COST = 25
-- Ослабление доспеха — ранги 14–56 уровня, 25 энергии, без перезарядки. Висит ли дебафф на цели — не учитывается.
L.EXPOSE_IDS = { 11198, 11197, 8650, 8649, 8647 }
L.EXPOSE_FALLBACK_COST = 25
-- 1.5.0: Удар в спину — ранги 4–60 уровня (и ряд 462709–462717 — какой выучен, решает игра), 60 энергии,
-- без перезарядки. Нужен кинжал в правой руке (проверяем); стоять за спиной цели — не проверить.
L.BACKSTAB_IDS = { 25300, 11281, 11280, 11279, 8721, 2591, 2590, 2589, 53,
    462717, 462716, 462715, 462714, 462713, 462712, 462711, 462710, 462709 }
L.BACKSTAB_FALLBACK_COST = 60
-- Кинжал: класс предмета «оружие» (2), подкласс «кинжал» (15) — Enum.ItemClass / Enum.ItemWeaponSubclass.
function L.IsDagger(classID, subclassID)
    return classID == 2 and subclassID == 15
end

-- 1.7.0: новые приёмы — одной записью; засечка, вкладка, кнопка, оверлей и предпросмотр строятся по ней.
-- ids — ранги (данные Forever 1.60.1.71139; какой выучен — решает игра), cost — запасная цена (настоящую
-- отдаёт игра), color — засечка, свечение и цвет полосы; tex / pos — картинка и место оверлея.
-- Условия: stealth — галочка «Показывать только в незаметности» (<key>StealthOnly, по умолчанию включена;
-- без неё приём виден всегда, остальные условия остаются); dagger — кинжал в правой руке; idleTarget — цель
-- не в бою (игра скрывает это — не учитываем); cooldown — горит, только когда приём готов; reagent — предмет,
-- без которого засечка серая. Тексты: note — карточка на «Приёмах», marker — пояснение у засечки, button —
-- подсказка «Показывать кнопку», tick / btn — подсказки предпросмотра (заголовок, текст).
-- 1.8.0: buttonOnly — без засечки и цвета полосы: только «Кнопка» (buttonNote — пояснение) и «Сигнальный оверлей»;
-- горят, когда приём готов. Кнопка у такого приёма включена сразу — иначе выбранный приём ничего не показывает.
-- 1.10.0: minCombo — засечка с выбранного числа комбо-поинтов (<key>MinCombo, значение — по умолчанию), как у Удара по почкам.
L.SPEC_SKILLS = {
    { key = "garrote", group = "general", name = "Гаррота", cost = 50, color = "c02d4a", icon = 132297,
      ids = { 11290, 11289, 8633, 8632, 8631, 703, 462730, 462729, 462728, 462727, 462726, 462725, 462724 },
      stealth = true, tex = "genericarc_02", pos = "sides",
      note = "Засечка цены на шкале энергии. Видна в незаметности, горит, когда энергии хватает.",
      marker = "Стоит на цене приёма. Горит, когда энергии хватает. Аддон не проверяет стоите ли вы за спиной цели.",
      button = "Кнопка у выбранной полосы. Клик — Гаррота по цели.",
      tick = { "Засечка Гарроты", "Цена Гарроты. Видна в незаметности, горит, когда энергии хватает." },
      btn = { "Кнопка Гарроты", "Клик — Гаррота по цели. Серая, пока засечка не горит." } },
    { key = "ambush", group = "general", name = "Внезапный удар", cost = 60, color = "8fd6ff", icon = 132282,
      ids = { 11269, 11268, 11267, 8725, 8724, 8676, 462723, 462722, 462721, 462720, 462719, 462718 },
      stealth = true, dagger = true, tex = "generictop_01", pos = "top",
      note = "Засечка цены. Видна в незаметности с кинжалом в правой руке, горит, когда энергии хватает.",
      marker = "Видна с кинжалом в правой руке. Стоит на цене приёма. Горит, когда энергии хватает. Аддон не проверяет стоите ли вы за спиной цели.",
      button = "Кнопка у выбранной полосы. Клик — Внезапный удар по цели.",
      tick = { "Засечка Внезапного удара", "Цена Внезапного удара. Видна в незаметности с кинжалом в правой руке, горит, когда энергии хватает." },
      btn = { "Кнопка Внезапного удара", "Клик — Внезапный удар по цели. Серая, пока засечка не горит." } },
    { key = "cheapshot", group = "general", name = "Подлый трюк", cost = 60, color = "ffb347", icon = 132092,
      ids = { 1833, 14902 }, stealth = true, tex = "genericarc_06", pos = "sides",
      note = "Засечка цены на шкале энергии. Видна в незаметности, горит, когда энергии хватает.",
      marker = "Стоит на цене приёма. Горит, когда энергии хватает.",
      button = "Кнопка у выбранной полосы. Клик — Подлый трюк по цели.",
      tick = { "Засечка Подлого трюка", "Цена Подлого трюка. Видна в незаметности, горит, когда энергии хватает." },
      btn = { "Кнопка Подлого трюка", "Клик — Подлый трюк по цели. Серая, пока засечка не горит." } },
    { key = "sap", group = "general", name = "Ошеломление", cost = 65, color = "b48cff", icon = 132310,
      ids = { 11297, 2070, 6770 }, stealth = true, idleTarget = true, tex = "spellactivationoverlay_0", pos = "center",
      note = "Засечка цены. Видна в незаметности, пока цель не в бою, горит, когда энергии хватает.",
      marker = "Видна, пока цель не в бою (если игра это скрывает — не учитывается). Стоит на цене приёма. Горит, когда энергии хватает. Подходит ли цель для Ошеломления, аддон не проверяет.",
      button = "Кнопка у выбранной полосы. Клик — Ошеломление по цели.",
      tick = { "Засечка Ошеломления", "Цена Ошеломления. Видна в незаметности, пока цель не в бою, горит, когда энергии хватает." },
      btn = { "Кнопка Ошеломления", "Клик — Ошеломление по цели. Серая, пока засечка не горит." } },
    { key = "blind", group = "general", name = "Ослепление", cost = 30, color = "e8e070", icon = 136175,
      ids = { 2094 }, cooldown = true, reagent = 5530, tex = "genericarc_01", pos = "sides",
      note = "Засечка цены. Горит, когда приём готов, энергии хватает и есть Ослепляющий порошок.",
      marker = "Стоит на цене приёма. Горит, когда приём готов, энергии хватает и в сумках есть Ослепляющий порошок (без него засечка серая).",
      button = "Кнопка у выбранной полосы. Клик — Ослепление по цели.",
      tick = { "Засечка Ослепления", "Цена Ослепления. Горит, когда приём готов, энергии хватает и есть Ослепляющий порошок." },
      btn = { "Кнопка Ослепления", "Клик — Ослепление по цели. Серая, пока засечка не горит." } },
    -- 1.8.0: «Бой»
    { key = "bladeflurry", group = "combat", name = "Шквал клинков", cost = 25, color = "ff6a3d", icon = 132350,
      ids = { 13877 }, cooldown = true, tex = "blood_surge", pos = "top",
      note = "Засечка цены. Горит, когда приём готов и энергии хватает.",
      marker = "Стоит на цене приёма. Горит, когда приём готов и энергии хватает.",
      button = "Кнопка у выбранной полосы. Клик — Шквал клинков.",
      tick = { "Засечка Шквала клинков", "Цена Шквала клинков. Горит, когда приём готов и энергии хватает." },
      btn = { "Кнопка Шквала клинков", "Клик — Шквал клинков. Серая, пока засечка не горит." } },
    { key = "adrenaline", group = "combat", name = "Выброс адреналина", cost = 0, color = "ffe066", icon = 136206,
      ids = { 13750 }, cooldown = true, buttonOnly = true, tex = "raging_blow", pos = "sides",
      note = "Кнопка и оверлей, когда приём готов.",
      buttonNote = "Кнопка видна, пока приём выбран и выучен. Горит, когда Выброс адреналина готов.",
      button = "Кнопка у выбранной полосы. Клик — Выброс адреналина.",
      btn = { "Кнопка Выброса адреналина", "Клик — Выброс адреналина. Серая, пока приём не готов." } },
    -- 1.9.0: «Ликвидация»
    { key = "mutilate", group = "assassination", name = "Расправа", cost = 60, color = "66cc33", icon = 236270,
      -- 1.10.2: только ранги Forever (399956 → 1241582 → 1241584, значок 236270); старая 1329 давала свой значок
      ids = { 1241584, 1241582, 399956 }, dagger = true, tex = "killing_machine", pos = "sides",
      note = "Засечка цены на шкале энергии. Видна с кинжалом в правой руке, горит, когда энергии хватает.",
      marker = "Видна с кинжалом в правой руке. Стоит на цене удара. Горит, когда энергии хватает.",
      button = "Кнопка у выбранной полосы. Клик — Расправа по цели.",
      tick = { "Засечка Расправы", "Цена Расправы. Видна с кинжалом в правой руке, горит, когда энергии хватает." },
      btn = { "Кнопка Расправы", "Клик — Расправа по цели. Серая, пока засечка не горит." } },
    { key = "coldblood", group = "assassination", name = "Хладнокровие", cost = 0, color = "5fa8ff", icon = 135988,
      ids = { 14177 }, cooldown = true, buttonOnly = true, tex = "frozen_fingers", pos = "sides",
      note = "Кнопка и оверлей, когда приём готов.",
      buttonNote = "Кнопка видна, пока приём выбран и выучен. Горит, когда Хладнокровие готово.",
      button = "Кнопка у выбранной полосы. Клик — Хладнокровие.",
      btn = { "Кнопка Хладнокровия", "Клик — Хладнокровие. Серая, пока приём не готов." } },
    -- 1.10.0: «Скрытность»
    { key = "hemorrhage", group = "subtlety", name = "Кровоизлияние", cost = 35, color = "d9435f", icon = 136168,
      ids = { 16511 }, tex = "genericarc_05", pos = "sides",
      note = "Засечка цены на шкале энергии. Свечение и звук, когда энергии хватает.",
      marker = "Стоит на цене приёма. Горит, когда энергии хватает.",
      button = "Кнопка у выбранной полосы. Клик — Кровоизлияние по цели.",
      tick = { "Засечка Кровоизлияния", "Цена Кровоизлияния. Горит, когда энергии хватает." },
      btn = { "Кнопка Кровоизлияния", "Клик — Кровоизлияние по цели. Серая, пока засечка не горит." } },
    { key = "ghostly", group = "subtlety", name = "Призрачный удар", cost = 40, color = "b0f0ff", icon = 136136,
      ids = { 14278 }, cooldown = true, tex = "shadow_of_death", pos = "top",
      note = "Засечка цены. Горит, когда приём готов и энергии хватает.",
      marker = "Стоит на цене приёма. Горит, когда приём готов и энергии хватает.",
      button = "Кнопка у выбранной полосы. Клик — Призрачный удар по цели.",
      tick = { "Засечка Призрачного удара", "Цена Призрачного удара. Горит, когда приём готов и энергии хватает." },
      btn = { "Кнопка Призрачного удара", "Клик — Призрачный удар по цели. Серая, пока засечка не горит." } },
    { key = "deathmark", group = "subtlety", name = "Метка смерти", cost = 25, color = "a05cff", icon = 132094,
      ids = { 1316709, 1325756, 1325757, 1325758 }, cooldown = true, minCombo = 1, tex = "shadow_word_insanity", pos = "sides",
      note = "Засечка цены с нужного числа комбо-поинтов. Горит, когда приём готов и энергии хватает.",
      marker = "Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда приём готов и энергии хватает.",
      button = "Кнопка у выбранной полосы. Клик — Метка смерти по цели.",
      tick = { "Засечка Метки смерти", "Цена Метки смерти. Видна с нужного числа комбо-поинтов, горит, когда приём готов и энергии хватает." },
      btn = { "Кнопка Метки смерти", "Клик — Метка смерти по цели. Серая, пока засечка не горит." } },
    { key = "premeditation", group = "subtlety", name = "Умысел", cost = 0, color = "c0c0c0", icon = 136183,
      ids = { 14183 }, cooldown = true, buttonOnly = true, stealth = true, tex = "dark_tiger", pos = "sides",
      note = "Кнопка и оверлей в незаметности, когда приём готов.",
      buttonNote = "Кнопка видна, пока приём выбран и выучен. Горит, когда Умысел готов.",
      button = "Кнопка у выбранной полосы. Клик — Умысел по цели.",
      btn = { "Кнопка Умысла", "Клик — Умысел по цели. Серая, пока приём не готов." } },
    { key = "preparation", group = "subtlety", name = "Подготовка", cost = 0, color = "e0e0ff", icon = 136121,
      ids = { 14185 }, cooldown = true, buttonOnly = true, tex = "surge_of_darkness", pos = "sides",
      note = "Кнопка и оверлей, когда приём готов.",
      buttonNote = "Кнопка видна, пока приём выбран и выучен. Горит, когда Подготовка готова.",
      button = "Кнопка у выбранной полосы. Клик — Подготовка.",
      btn = { "Кнопка Подготовки", "Клик — Подготовка. Серая, пока приём не готов." } },
}
function L.FindSpecSkill(key)
    for _, sk in ipairs(L.SPEC_SKILLS) do
        if sk.key == key then return sk end
    end
    return nil
end

-- Видна ли засечка приёма из L.SPEC_SKILLS. c — что известно об игре: known (выучен), stealthed (в незаметности),
-- dagger (кинжал в правой руке), targetInCombat (цель в бою); nil — игра не сказала (условие не мешает).
function L.SpecSkillActive(sk, db, c)
    c = c or {}
    if not (db[sk.key .. "Enabled"] and c.known) then return false end
    if sk.stealth and db[sk.key .. "StealthOnly"] and c.stealthed == false then return false end
    if sk.dagger and c.dagger == false then return false end
    if sk.idleTarget and c.targetInCombat == true then return false end
    return true
end

-- Реагента нет: в сумках точно 0 (игра не ответила — не мешаем).
function L.ReagentMissing(count)
    return type(count) == "number" and not L.IsSecret(count) and count <= 0
end

-- 2.11.0: талант Forever «Экономия реагентов» — способности класса не требуют реагентов от торговцев
-- (Воспламеняющийся и Ослепляющий порошок). 1262662 — вариант разбойника (SpellClassOptions: класс 8),
-- 1225503 — общий (с описанием). Данные: wago.tools, сборка 1.60.1.71139.
L.REAGENT_ECONOMY_IDS = { 1262662, 1225503 }

-- Нечем применить приём: реагента точно 0 и таланта «Экономия реагентов» нет.
function L.NoReagent(count, talent)
    if talent == true then return false end
    return L.ReagentMissing(count)
end
L.GOUGE_SHOWS = {
    { key = "always", name = "Всегда" },
    { key = "cast",   name = "Пока цель кастует" },
}
L.TARGET_CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

L.COLORS = {
    energy       = { 1, 1, 0 },             -- PowerBarColor.ENERGY в Forever
    markerDim    = { 0.35, 0.15, 0.5, 0.9 },
    markerLit    = { 0.75, 0.3, 1, 1 },
    glowDim      = { 0.75, 0.3, 1, 0 },
    glowLit      = { 0.75, 0.3, 1, 0.7 },
    evisDim      = { 0.5, 0.2, 0.05, 0.9 },
    evisLit      = { 1, 0.45, 0.1, 1 },
    evisGlowDim  = { 1, 0.45, 0.1, 0 },
    evisGlowLit  = { 1, 0.45, 0.1, 0.7 },
    shankDim     = { 0.1, 0.3, 0.45, 0.9 },
    shankLit     = { 0.2, 0.8, 1, 1 },
    riposteDim   = { 0.5, 0.4, 0.15, 0.9 },
    riposteLit   = { 1, 0.85, 0.3, 1 },
    kickDim      = { 0.45, 0.1, 0.1, 0.9 },
    kickLit      = { 1, 0.25, 0.25, 1 },
    gougeDim     = { 0.5, 0.41, 0.12, 0.9 },
    gougeLit     = { 1, 0.82, 0.25, 1 },
    kidneyDim    = { 0.09, 0.45, 0.39, 0.9 },
    kidneyLit    = { 0.18, 0.9, 0.78, 1 },
    ruptureDim   = { 0.5, 0.15, 0.3, 0.9 },
    ruptureLit   = { 1, 0.31, 0.6, 1 },
    sndDim       = { 0.25, 0.5, 0.11, 0.9 },
    sndLit       = { 0.49, 1, 0.23, 1 },
    exposeDim    = { 0.16, 0.21, 0.5, 0.9 },
    exposeLit    = { 0.31, 0.42, 1, 1 },
    backstabDim  = { 0.47, 0.47, 0.47, 0.9 },
    backstabLit  = { 0.94, 0.94, 0.94, 1 },
    segment      = { 1, 0.4, 0.1, 0.6 },
    kill         = { 1, 0.1, 0.1, 0.9 },
    playerHealth    = { 0.1, 0.85, 0.1 },  -- здоровье игрока
    playerHealthLow = { 0.9, 0.1, 0.1 },   -- ниже L.LOW_HEALTH
}
for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.7.0: тусклая — вдвое темнее (как L.MarkerColors)
    local function c(i) return tonumber(sk.color:sub(i, i + 1), 16) / 255 end
    local r, g, b = c(1), c(3), c(5)
    L.COLORS[sk.key .. "Lit"] = { r, g, b, 1 }
    L.COLORS[sk.key .. "Dim"] = { r * 0.5, g * 0.5, b * 0.5, 0.9 }
end

-- Встроенные звуки игры (ID проверены по таблице SoundKit сборки 1.60.1.71139).
L.SOUNDS = {
    { id = 3175,  name = "Метка на карте" },
    { id = 8959,  name = "Предупреждение рейда" },
    { id = 8960,  name = "Проверка готовности" },
    { id = 23287, name = "Срабатывание эффекта" },
    { id = 25477, name = "Тик отсчёта" },
    { id = 12889, name = "Будильник" },
    -- 0.19.6: ещё звуки — встроенные звуки интерфейса игры (SOUNDKIT в исходниках интерфейса Forever)
    { id = 12867, name = "Будильник 2" },              -- ALARM_CLOCK_WARNING_2
    { id = 18871, name = "Будильник 3" },              -- ALARM_CLOCK_WARNING_1
    { id = 25478, name = "Конец отсчёта" },            -- UI_BATTLEGROUND_COUNTDOWN_FINISHED
    { id = 12197, name = "Эмоция босса" },             -- RAID_BOSS_EMOTE_WARNING
    { id = 37666, name = "Шёпот босса" },              -- UI_RAID_BOSS_WHISPER_WARNING
    { id = 3081,  name = "Личное сообщение" },         -- TELL_MESSAGE
    { id = 18019, name = "Сообщение Battle.net" },     -- UI_BNET_TOAST
    { id = 880,   name = "Приглашение в группу" },     -- IG_PLAYER_INVITE
    { id = 878,   name = "Задание выполнено" },        -- IG_QUEST_LIST_COMPLETE
    { id = 8459,  name = "Вход на поле боя" },         -- PVP_THROUGH_QUEUE
    { id = 28814, name = "Ловушка готова" },           -- UI_PET_BATTLES_TRAP_READY
    { id = 31578, name = "Эпическая добыча" },         -- UI_EPICLOOT_TOAST
    { id = 15273, name = "Сообщение ГМ" },             -- GM_CHAT_WARNING
    { id = 278769, name = "Колокольчик" },             -- UI_EVENT_SCHEDULER_CHIME
}

-- 2.14.0: допустимые значения db.language.
L.LANGUAGE_KEYS = { ru = true, en = true, de = true, es = true, fr = true, auto = true }

L.DEFAULTS = {
    enabled       = true,
    showEnergy    = true,
    showCombo     = true,
    energyCombatOnly = false, -- полоса энергии только в бою
    healthCombatOnly = false, -- ваше здоровье только в бою
    comboCombatOnly  = false, -- комбо-поинты только в бою
    energyHeight  = 8,
    -- 2.17.0: рамка полосы энергии (L.BAR_FRAME_STYLES); цвет, толщина и фон — для «Одноцветной»
    energyBorderStyle = "objective", -- 2.17.1: по умолчанию «Полоса задания» (выбор пользователя)
    energyBorderColor = "000000",
    energyBorderSize  = 1,
    energyBorderBg    = "none",
    -- 0.18.11: отступ каждого элемента — от соседа ближе к полоске врага (над ней — от элемента ниже,
    -- под ней — от элемента выше), у ближайшего — от самой полоски врага. Заменили общий «offset» и comboY.
    energyOffset  = 2,
    healthOffset  = 3,
    comboOffset   = 3,
    -- 0.19: кастбар и имя врага (части неймплейта цели) — тоже в списке «Расположение».
    -- Выключено — их ставит игра (в Forever кастбар под полоской, имя над ней по центру).
    -- По умолчанию аддон ставит обе на те же места, что и игра, — зато остальные элементы их не перекрывают.
    moveEnemyCast = true,
    moveEnemyName = true,
    castOffset    = 2,
    nameOffset    = 2,
    nameAlign     = "center", -- 0.19.2: имя врага (если его ставит аддон) — по левому краю, по центру, по правому краю
    nameShorten   = false, -- 2.1.0: сокращать имя врага до nameMaxChars знаков, в конце «...»
    nameMaxChars  = 16,
    nameFitWidth  = false, -- 2.1.0: сокращать имя врага, чтобы оно не было шире полос
    nameOnHover   = false, -- 2.3.0: имя врага видно только при наведении мыши на индикаторы над ним
    energyOnHover = false, -- 2.4.0: так же — полоса энергии,
    playerHealthOnHover = false, -- ваше здоровье
    comboOnHover  = false, -- и комбо-поинты
    -- 2.5.0: клавиша переключает показ индикаторов с галочкой «Отображать по нажатию клавиши»
    toggleKeyEnabled = true, -- 2.6.0: «Переключать отображение индикаторов по нажатию клавиши» («Общее»; 2.7.0: вкл.)
    toggleKey     = "CAPSLOCK", -- "" — не назначена; иначе как в игре: "CTRL-SHIFT-F" (2.7.0: Caps Lock)
    energyOnKey   = true, -- 2.8.0: по умолчанию полосы и комбо-поинты — тоже по клавише (просьба пользователя)
    playerHealthOnKey = true,
    comboOnKey    = true,
    nameOnKey     = false,
    comboScale    = 60,
    comboX        = 0,     -- сдвиг комбо-поинтов вправо (+) / влево (-), пикселей
    energyGlow    = true,
    energySound   = true,
    energySoundId = 3175,
    comboGlow     = true,
    comboSound    = true,
    comboSoundId  = 23287,
    evisMarker    = true,
    evisMinCombo  = 5,     -- отметка Потрошения видна с этого числа поинтов
    evisOverlayMinCombo = 5, -- подсветка Потрошения горит с этого числа поинтов
    evisGlow      = true,
    evisSound     = false,
    evisSoundId   = 25477,
    evisDamage    = true,  -- отрезок урона на полоске здоровья (число убрано в 0.24.6)
    killGlow      = true,  -- рамка «убьёт» (экспериментально)
    ssEnabled     = true,  -- следить за Коварным ударом
    evisEnabled   = true,  -- следить за Потрошением
    shankEnabled  = true,  -- следить за Shank
    shankMarkerStyle = "pip",
    shankGlow       = true,     -- свечение, когда можно бить
    shankGlowColor  = "33ccff",
    shankGlowBright = 150,
    shankGlowWidth  = 10,
    shankSound      = false,    -- звук, когда можно бить
    shankSoundId    = 8960,
    riposteEnabled  = true,     -- следить за Riposte
    riposteMarkerStyle = "pip",
    riposteBarTint  = true,     -- перекрашивать полосу энергии, пока Riposte доступен
    riposteBarColor = "ff8000", -- цвет полосы (оранжевый)
    riposteGlow       = true,
    riposteGlowColor  = "ffd24d",
    riposteGlowBright = 150,
    riposteGlowWidth  = 10,
    riposteSound    = true,     -- окно короткое — звук включён по умолчанию
    riposteSoundId  = 8960,
    kickEnabled     = true,     -- следить за Kick
    kickMarkerStyle = "pip",
    kickGlow        = true,     -- свечение, когда можно прервать
    kickGlowColor   = "ff3333",
    kickGlowBright  = 150,
    kickGlowWidth   = 10,
    kickSound       = true,     -- цель начала каст, а Kick готов
    kickSoundId     = 8959,     -- «Предупреждение рейда»
    gougeEnabled    = false,    -- 1.2.0: следить за Парализующим ударом (новый приём — выключен, включает сам игрок)
    gougeShow       = "always", -- засечка видна: "always" — всегда, "cast" — пока цель кастует
    gougeMarkerStyle = "pip",
    gougeGlow       = true,
    gougeGlowColor  = "ffd23f",
    gougeGlowBright = 150,
    gougeGlowWidth  = 10,
    gougeSound      = false,
    gougeSoundId    = 8960,
    gougeLineColor  = "ffd23f",
    -- 1.3.0: Удар по почкам и Рваная рана — новые приёмы, выключены (включает сам игрок)
    kidneyEnabled   = false,
    kidneyMinCombo  = 1,        -- засечка видна с этого числа поинтов
    kidneyMarkerStyle = "pip",
    kidneyGlow      = true,
    kidneyGlowColor = "2ee6c8",
    kidneyGlowBright = 150,
    kidneyGlowWidth = 10,
    kidneySound     = false,
    kidneySoundId   = 8960,
    kidneyLineColor = "2ee6c8",
    ruptureEnabled  = false,
    ruptureMinCombo = 5,
    ruptureMarkerStyle = "pip",
    ruptureGlow     = true,
    ruptureGlowColor = "ff4f9a",
    ruptureGlowBright = 150,
    ruptureGlowWidth = 10,
    ruptureSound    = false,
    ruptureSoundId  = 8960,
    ruptureLineColor = "ff4f9a",
    -- 1.4.0: Мясорубка и Ослабление доспеха — так же выключены
    sndEnabled      = false,
    sndMinCombo     = 1,
    sndMarkerStyle  = "pip",
    sndGlow         = true,
    sndGlowColor    = "7dff3a",
    sndGlowBright   = 150,
    sndGlowWidth    = 10,
    sndSound        = false,
    sndSoundId      = 8960,
    sndLineColor    = "7dff3a",
    exposeEnabled   = false,
    exposeMinCombo  = 5,
    exposeMarkerStyle = "pip",
    exposeGlow      = true,
    exposeGlowColor = "4f6bff",
    exposeGlowBright = 150,
    exposeGlowWidth = 10,
    exposeSound     = false,
    exposeSoundId   = 8960,
    exposeLineColor = "4f6bff",
    -- 1.5.0: Удар в спину — так же выключен
    backstabEnabled = false,
    backstabMarkerStyle = "pip",
    backstabGlow    = true,
    backstabGlowColor = "f0f0f0",
    backstabGlowBright = 150,
    backstabGlowWidth = 10,
    backstabSound   = false,
    backstabSoundId = 8960,
    backstabLineColor = "f0f0f0",
    minimapHide   = false, -- скрыть кнопку у миникарты
    minimapAngle  = 225,   -- положение кнопки на краю миникарты, градусы (0 — справа, 90 — сверху)
    lastTab       = 1,     -- последняя открытая вкладка окна
    comboAlign    = "center", -- комбо-поинты: по левому краю, по центру, по правому краю полосы энергии
    ssMarkerStyle   = "pip",  -- вид отметки Коварного удара
    evisMarkerStyle = "pip",  -- вид отметки Потрошения
    ssGlowWidth     = 10,     -- толщина свечения отметки Коварного удара
    evisGlowWidth   = 10,     -- толщина свечения отметки Потрошения
    ssGlowColor     = "bf4dff", -- цвет свечения Коварного удара (RRGGBB)
    -- 0.19.4: цвет отметки цены на полосе энергии (горящей; тусклая — он же вдвое темнее), у каждого приёма свой
    ssLineColor      = "bf4dff",
    evisLineColor    = "ff7319",
    shankLineColor   = "33ccff",
    riposteLineColor = "ffd94d",
    kickLineColor    = "ff4040",
    kickButton       = true,    -- 0.22: кнопка Kick у полосы каста каждого врага (KickButtons.lua)
    kickButtonSide   = "right", -- с какой стороны от полосы каста
    kickButtonSize   = 28,
    kickButtonX      = 93,      -- 0.23.7: сдвиг кнопки Kick от середины полосы каста (93 — справа от полосы шириной 150;
                                -- на деле считается из замера полоски, L.CenterButtonOffsets)
    kickButtonY      = 0,
    -- 0.23: кнопки «Ускользание» и зелья у полосы здоровья героя; 2.0.0 — вкладка «Сэйвы» (L.SAVES, ниже)
    potionItem       = 0,       -- itemID выбранного зелья (0 — «Лучшее из сумок», 2.15.0)
    evisGlowColor   = "ff7319", -- цвет свечения Потрошения
    ssGlowBright    = 150,    -- яркость свечения, %
    evisGlowBright  = 150,
    language        = "auto", -- "ru", "en", "de", "es", "fr"; "auto" — по языку клиента (заменяется при загрузке)
    plateWidth  = 0,  -- ширина полоски здоровья врага в игре (замер, единицы неймплейта; 0 — ещё не замерена)
    plateHeight = 0,  -- её высота
    plateCastHeight = 0, -- высота кастбара врага в игре (вместе со строкой названия заклинания), замер
    plateNameHeight = 0, -- высота строки имени врага, замер
    showPlayerHealth   = true,      -- полоса здоровья игрока в индикаторе
    playerHealthHeight = 6,
    playerHealthBorderStyle = "objective", -- 2.17.0: рамка вашей полосы здоровья; 2.17.1: «Полоса задания»
    playerHealthBorderColor = "000000",
    playerHealthBorderSize  = 1,
    playerHealthBorderBg    = "none",
    playerHealthText   = "percent", -- "none", "percent", "number"
    energyText         = "number",  -- текст у полоски энергии: "none", "percent", "number"
    previewOpen        = true,      -- предпросмотр в окне настроек развёрнут
    previewPaused      = false,
    hintOpen           = false,     -- 2.12.0: подсказка страницы над предпросмотром (кнопка в шапке окна)
    previewShowButtons = false,     -- 1.11.0: «Показать все кнопки» — все включённые кнопки на любой вкладке, всегда видны
    previewShowAll     = false,     -- 0.23.6: «Показать все» — на любой вкладке предпросмотр как на «Общем»     -- предпросмотр остановлен: неподвижный кадр со всеми элементами
}

-- 1.1.0: единые настройки приёмов (просьба пользователя). У каждого приёма: засечка на полосе энергии
-- (<p>Marker), цвет полосы энергии при срабатывании (<p>BarTint / <p>BarColor) и кнопка (<p>Button…).
-- Порядок — как у вкладок; он же — порядок цвета полосы от слабого к сильному (Kick перекрывает всех).
L.SKILL_KEYS = { "ss", "backstab", "evis", "kidney", "rupture", "snd", "expose", "shank", "riposte", "gouge", "kick" }
L.SKILL_BAR_COLORS = { ss = "33d17a", evis = "e04040", shank = "3fa9f5", riposte = "ff8000", gouge = "ffd23f",
    kick = "c060ff", kidney = "2ee6c8", rupture = "ff4f9a", snd = "7dff3a", expose = "4f6bff",
    backstab = "f0f0f0" }
-- 1.7.0: приёмы из L.SPEC_SKILLS — выключены; засечка и свечение включены, звук, кнопка, цвет полосы и оверлей
-- выключены (просьба пользователя). В порядке цвета полосы — перед Kick (его цвет остаётся сверху).
for _, sk in ipairs(L.SPEC_SKILLS) do
    local d, p = L.DEFAULTS, sk.key
    d[p .. "Enabled"] = false
    d[p .. "MarkerStyle"] = "pip"
    d[p .. "Glow"] = true
    d[p .. "GlowColor"] = sk.color
    d[p .. "GlowBright"] = 150
    d[p .. "GlowWidth"] = 10
    d[p .. "Sound"] = false
    d[p .. "SoundId"] = 8960
    d[p .. "LineColor"] = sk.color
    if sk.stealth then d[p .. "StealthOnly"] = true end
    if sk.buttonOnly then d[p .. "Marker"], d[p .. "BarTint"], d[p .. "Button"] = false, false, true end
    if sk.minCombo then d[p .. "MinCombo"] = sk.minCombo end
    table.insert(L.SKILL_KEYS, #L.SKILL_KEYS, p)
    L.SKILL_BAR_COLORS[p] = sk.color
end
L.MARKER_LEVEL = 2 * #L.SKILL_KEYS + 2 -- засечки — выше закрасок «цвета полосы» (уровни +1…+2 × число приёмов)
for _, p in ipairs(L.SKILL_KEYS) do
    local d = L.DEFAULTS
    if d[p .. "Marker"] == nil then d[p .. "Marker"] = true end
    if d[p .. "BarTint"] == nil then d[p .. "BarTint"] = false end -- у Riposte задано выше (true)
    if d[p .. "BarColor"] == nil then d[p .. "BarColor"] = L.SKILL_BAR_COLORS[p] end
    if d[p .. "Button"] == nil then d[p .. "Button"] = false end   -- у Kick задано выше (true)
    if d[p .. "ButtonSize"] == nil then d[p .. "ButtonSize"] = 28 end
    if d[p .. "ButtonX"] == nil then d[p .. "ButtonX"] = 120 end    -- справа от полосы (от её середины)
    if d[p .. "ButtonY"] == nil then d[p .. "ButtonY"] = 0 end
    if d[p .. "ButtonBar"] == nil then d[p .. "ButtonBar"] = (p == "kick") and "cast" or "energy" end
    if d[p .. "ButtonShow"] == nil then d[p .. "ButtonShow"] = "visible" end
    if d[p .. "ButtonOnKey"] == nil then d[p .. "ButtonOnKey"] = true end -- 2.6.0: «Отображать по нажатию клавиши» (2.7.0: вкл.)
end

-- Рядом с какой полосой кнопка приёма (сдвиги X / Y — от середины этой полосы).
L.BUTTON_BARS = {
    { key = "energy", name = "Полоса энергии" },
    { key = "health", name = "Ваше здоровье" },
    { key = "enemy",  name = "Полоса здоровья врага" },
    { key = "cast",   name = "Кастбар врага" },
}
-- Когда кнопка приёма видна. У Kick «Всегда» — пока цель кастует: без каста кнопка ни к чему.
L.BUTTON_SHOW = {
    { key = "always",  name = "Всегда" },
    { key = "visible", name = "Пока видна засечка" },
    { key = "lit",     name = "Пока горит засечка" },
}
local function FindKey(list, key)
    for _, it in ipairs(list) do if it.key == key then return it end end
    return nil
end
function L.FindButtonBar(key) return FindKey(L.BUTTON_BARS, key) end
function L.FindButtonShow(key) return FindKey(L.BUTTON_SHOW, key) end

-- 2.0.0: вкладка «Сэйвы» (просьба пользователя) — приёмы и зелье, которые спасают при малом здоровье.
-- Условие у всех: здоровье ниже порога (<key>ButtonHealth, имя ключа — с 0.23) и сэйв готов (выучен и не на
-- перезарядке; зелье — есть в сумках и не на перезарядке). По условию — кнопка у выбранной полосы, оверлей и звук.
-- ids — ранги, новые первыми (Forever 1.60.1, SkillLineAbility); icon — номер файла значка (SpellMisc / Item).
-- x — сдвиг кнопки от середины полосы по умолчанию (справа от вашего здоровья, одна за другой).
L.EVASION_IDS = { 5277 } -- «Ускользание» (у игроков-разбойников — только этот ранг; 4086 и 15087 — у NPC)
L.EVASION_ICON = 136205
-- 2.15.0: лечебные зелья и камни здоровья клиента Forever (wago.tools, ItemSparse 1.60.1) — { itemID, уровень }.
-- Порядок — от сильного к слабому (по уровню предмета); у равных скоропортящиеся первыми. «Лучшее из сумок» —
-- первое, которое есть в сумках и подходит по уровню. Зелья для полей боя (Healing Draught) не берутся.
L.HEALING_POTIONS = {
    { 241650, 60 }, -- Major Discolored Healing Potion
    { 282011, 1 },  -- Restored Healing Potion
    { 13446, 45 },  -- Major Healing Potion
    { 223913, 40 }, -- Major Healing Potion (Forever)
    { 3928, 35 },   -- Superior Healing Potion
    { 247242, 35 }, -- Superior Discolored Healing Potion
    { 18839, 35 },  -- Combat Healing Potion
    { 1710, 21 },   -- Greater Healing Potion
    { 247241, 21 }, -- Greater Discolored Healing Potion
    { 223914, 20 }, -- Greater Healing Potion (Forever)
    { 287977, 1 },  -- Greater Healing Potion (Forever)
    { 288896, 1 },  -- Superior Healing Potion (Forever, уровень предмета 30)
    { 268883, 12 }, -- Perishable Healing Potion
    { 929, 12 },    -- Healing Potion
    { 247240, 12 }, -- Discolored Healing Potion
    { 4596, 5 },    -- Minor Discolored Healing Potion
    { 268882, 3 },  -- Perishable Lesser Healing Potion
    { 858, 3 },     -- Lesser Healing Potion
    { 247239, 3 },  -- Lesser Discolored Healing Potion
    { 287967, 1 },  -- Lesser Healing Potion (Forever)
    { 268881, 1 },  -- Perishable Minor Healing Potion
    { 118, 1 },     -- Minor Healing Potion
    { 287966, 1 },  -- Minor Healing Potion (Forever)
}
L.HEALTHSTONES = {
    { 19013, 48 }, { 19012, 48 }, { 9421, 48 },  -- Major Healthstone (с талантом чернокнижника — сильнее)
    { 19011, 36 }, { 19010, 36 }, { 5510, 36 },  -- Greater Healthstone
    { 19009, 24 }, { 19008, 24 }, { 5509, 24 },  -- Healthstone
    { 19007, 12 }, { 19006, 12 }, { 5511, 12 },  -- Lesser Healthstone
    { 19005, 1 }, { 19004, 1 }, { 5512, 1 },     -- Minor Healthstone
}

-- 2.15.0: какой предмет у сэйва-предмета. manual > 0 — выбран вручную (его и берём, даже если кончился);
-- иначе — первый из list, который есть (countOf(id) > 0) и подходит по уровню (level — уровень игрока, nil — не знаем).
function L.PickSaveItem(manual, list, countOf, level)
    if type(manual) == "number" and manual > 0 then return manual end
    if type(list) ~= "table" or type(countOf) ~= "function" then return nil end
    for _, e in ipairs(list) do
        local id, need = e[1], e[2] or 1
        if not (type(level) == "number" and level < need) then
            local n = countOf(id)
            if type(n) == "number" and n > 0 then return id end
        end
    end
    return nil
end

L.SAVES = {
    { key = "evasion", name = "Ускользание", ids = L.EVASION_IDS, icon = L.EVASION_ICON, health = 50, x = 137,
      tex = "genericarc_02", pos = "sides", note = "Уклонение от атак. Кнопка, оверлей и звук — при малом здоровье, пока приём готов." },
    { key = "vanish", name = "Исчезновение", ids = { 1857, 1856 }, icon = 132331, health = 30, x = 169,
      reagent = 5140, -- 2.11.0: Воспламеняющийся порошок (SpellReagents 1856/1857)
      tex = "genericarc_06", pos = "outside", note = "Уйти из боя в незаметность. Сигнал — при малом здоровье, пока приём готов." },
    { key = "sprint", name = "Спринт", ids = { 11305, 8696, 2983 }, icon = 132307, health = 30, x = 201,
      tex = "generictop_01", pos = "top", note = "Убежать. Сигнал — при малом здоровье, пока приём готов." },
    { key = "potion", name = "Лечебное зелье", item = true, itemKey = "potionItem", items = L.HEALING_POTIONS,
      icon = 134830, health = 40, x = 233,
      tex = "surge_of_light", pos = "sides", note = "Зелье из ваших сумок. Сигнал — при малом здоровье, пока зелье есть и не на перезарядке." },
    -- 2.15.0: камень здоровья — отдельная перезарядка от зелий; выбирать не нужно — лучший из сумок
    { key = "healthstone", name = "Камень здоровья", item = true, items = L.HEALTHSTONES, icon = 135230, health = 35, x = 265,
      tex = "genericarc_04", pos = "sides",
      note = "Камень здоровья из ваших сумок (его делает чернокнижник). Сигнал — при малом здоровье, пока камень есть и не на перезарядке." },
}
L.SAVE_KEYS = {}
for _, sv in ipairs(L.SAVES) do
    local d, p = L.DEFAULTS, sv.key
    L.SAVE_KEYS[#L.SAVE_KEYS + 1] = p
    sv.enabledKey = p .. "Enabled"
    d[p .. "Enabled"] = false
    d[p .. "Button"] = true        -- кнопка видна, когда сэйв включён (снять — без кнопки, только оверлей и звук)
    d[p .. "ButtonBar"] = "health"
    d[p .. "ButtonSize"] = 28
    d[p .. "ButtonX"] = sv.x
    d[p .. "ButtonY"] = 0
    d[p .. "ButtonHealth"] = sv.health
    d[p .. "ButtonOnKey"] = true -- 2.6.0 (2.7.0: по умолчанию включено)
    d[p .. "Sound"] = false
    d[p .. "SoundId"] = 8959         -- «Предупреждение рейда»
end
function L.FindSave(key)
    for _, sv in ipairs(L.SAVES) do if sv.key == key then return sv end end
    return nil
end
-- «Ускользание» и зелье до 2.0.0 стояли на «Полосах» (evasionButton / potionButton — «кнопка включена»).
-- Была включена — сэйв включён, с той же кнопкой и порогом; оверлея у них не было — выключен. Была выключена —
-- сэйв выключен, порог — новый по умолчанию (старый «100%» значил бы «сигнал всегда»).
function L.MigrateSaves(db)
    for _, key in ipairs({ "evasion", "potion" }) do
        if db[key .. "Enabled"] == nil and db[key .. "Button"] ~= nil then
            local on = db[key .. "Button"] == true
            db[key .. "Enabled"] = on
            db[key .. "Button"] = true
            db[key .. "Overlay"] = false
            if not on then db[key .. "ButtonHealth"] = L.FindSave(key).health end
        end
    end
end

-- 2.7.0 (просьба пользователя): переключение по клавише включено, клавиша — Caps Lock, у всех включённых кнопок
-- приёмов и сэйвов — «Отображать по нажатию клавиши». Один раз для уже сохранённых настроек (новые получают
-- это из значений по умолчанию). Сохранённые профили игрока не трогаются.
function L.MigrateKeyDefaults(db)
    -- 2.8.0: так же — полосы энергии и здоровья и комбо-поинты (один раз)
    if not db.keyDefaults280 then
        db.keyDefaults280 = true
        db.energyOnKey, db.playerHealthOnKey, db.comboOnKey = true, true, true
    end
    if db.keyDefaults270 then return end
    db.keyDefaults270 = true
    db.toggleKeyEnabled = true
    if type(db.toggleKey) ~= "string" or db.toggleKey == "" then db.toggleKey = "CAPSLOCK" end
    for _, key in ipairs(L.SKILL_KEYS) do
        if db[key .. "Button"] then db[key .. "ButtonOnKey"] = true end
    end
    for _, key in ipairs(L.SAVE_KEYS) do
        if db[key .. "Button"] then db[key .. "ButtonOnKey"] = true end
    end
end

-- Готов ли сэйв. st: заклинание — known, cooldownReady (false — на перезарядке, nil — неизвестно);
-- зелье — item (выбранное), count (nil — неизвестно), onCooldown. → true / false.
function L.SaveReady(save, st)
    st = st or {}
    if save.item then
        if not (type(st.item) == "number" and st.item > 0) then return false end
        if type(st.count) == "number" and st.count <= 0 then return false end
        return st.onCooldown ~= true
    end
    if not st.known then return false end
    if st.noReagent == true then return false end -- 2.11.0: нет порошка и нет таланта «Экономия реагентов»
    return st.cooldownReady ~= false
end

-- 2.9.0: вид кнопки сэйва: "ready" — можно нажать; "cooldown" — на перезарядке (серая, с часами перезарядки,
-- не нажимается); "empty" — нечем (зелий нет / приём не выучен / зелье не выбрано): серая, не нажимается.
function L.SaveLook(save, st)
    st = st or {}
    if L.SaveReady(save, st) then return "ready" end
    if save.item then
        if type(st.item) == "number" and st.item > 0 and not (type(st.count) == "number" and st.count <= 0)
            and st.onCooldown == true then
            return "cooldown"
        end
        return "empty"
    end
    if st.known and st.cooldownReady == false then return "cooldown" end
    return "empty" -- не выучен, не выбран или нет реагента (2.11.0)
end

-- Условие сигнала сэйва: аддон и сэйв включены, сэйв готов, здоровье ниже порога.
-- frac — доля здоровья (nil — скрыта, в бою) → true / false / nil (nil — решает кривая игры по скрытому здоровью).
function L.SaveCondition(db, key, frac, ready)
    if not (db and db.enabled and db[key .. "Enabled"] and ready) then return false end
    return L.HealthButtonWanted(db[key .. "ButtonHealth"], frac)
end
function L.FindGougeShow(key) return FindKey(L.GOUGE_SHOWS, key) end

L.RANGES = {
    energyHeight = { 4, 28 },
    energyBorderSize = { 1, 3 },       -- 2.17.0
    playerHealthBorderSize = { 1, 3 },
    energyOffset = { -20, 40 },
    healthOffset = { -20, 40 },
    comboOffset  = { -20, 40 },
    castOffset   = { -20, 40 },
    nameOffset   = { -20, 40 },
    nameMaxChars = { 3, 40 },
    comboScale   = { 40, 150 },
    comboX       = { -80, 80 },
    evisMinCombo = { 1, 5 },
    evisOverlayMinCombo = { 1, 5 },
    minimapAngle = { 0, 360 },
    ssGlowWidth  = { 4, 24 },
    evisGlowWidth = { 4, 24 },
    ssGlowBright  = { 25, 300 },
    evisGlowBright = { 25, 300 },
    shankGlowWidth = { 4, 24 },
    shankGlowBright = { 25, 300 },
    riposteGlowWidth = { 4, 24 },
    riposteGlowBright = { 25, 300 },
    kickGlowWidth = { 4, 24 },
    kickGlowBright = { 25, 300 },
    gougeGlowWidth = { 4, 24 },
    gougeGlowBright = { 25, 300 },
    kidneyGlowWidth = { 4, 24 },
    kidneyGlowBright = { 25, 300 },
    kidneyMinCombo = { 1, 5 },
    ruptureGlowWidth = { 4, 24 },
    ruptureGlowBright = { 25, 300 },
    ruptureMinCombo = { 1, 5 },
    sndGlowWidth = { 4, 24 },
    sndGlowBright = { 25, 300 },
    sndMinCombo = { 1, 5 },
    exposeGlowWidth = { 4, 24 },
    exposeGlowBright = { 25, 300 },
    exposeMinCombo = { 1, 5 },
    backstabGlowWidth = { 4, 24 },
    backstabGlowBright = { 25, 300 },
    -- 1.7.0: у приёмов из L.SPEC_SKILLS — ниже, циклом
    kickButtonSize = { 16, 48 },
    kickButtonX    = { -200, 200 },
    kickButtonY    = { -100, 100 },
    playerHealthHeight = { 3, 28 },
}
for _, sk in ipairs(L.SPEC_SKILLS) do
    L.RANGES[sk.key .. "GlowWidth"] = { 4, 24 }
    L.RANGES[sk.key .. "GlowBright"] = { 25, 300 }
    if sk.minCombo then L.RANGES[sk.key .. "MinCombo"] = { 1, 5 } end
end
for _, p in ipairs(L.SAVE_KEYS) do -- 2.0.0: сэйвы (у «Ускользания» и зелья — как с 0.23)
    L.RANGES[p .. "ButtonSize"] = { 16, 48 }
    L.RANGES[p .. "ButtonX"] = { -300, 300 }
    L.RANGES[p .. "ButtonY"] = { -150, 150 }
    L.RANGES[p .. "ButtonHealth"] = { 5, 100 }
end
-- 1.0.0: у кнопки добивающего — своё «с какого числа комбо-поинтов» (<key>ButtonMinCombo), по умолчанию как у засечки.
-- Раньше кнопка жила по числу поинтов засечки; при входе и загрузке старого профиля берётся оно (L.CopyButtonMinCombo).
L.FINISHER_KEYS = { "evis", "kidney", "rupture", "snd", "expose" }
for _, sk in ipairs(L.SPEC_SKILLS) do
    if sk.minCombo then L.FINISHER_KEYS[#L.FINISHER_KEYS + 1] = sk.key end
end
L.IS_FINISHER = {}
for _, p in ipairs(L.FINISHER_KEYS) do
    L.IS_FINISHER[p] = true
    L.DEFAULTS[p .. "ButtonMinCombo"] = L.DEFAULTS[p .. "MinCombo"]
    L.RANGES[p .. "ButtonMinCombo"] = { 1, 5 }
end
-- Нет своего числа у кнопки (настройки или профиль до 1.0.0) — взять число засечки из src. → сколько скопировано.
function L.CopyButtonMinCombo(db, src)
    local n = 0
    for _, p in ipairs(L.FINISHER_KEYS) do
        if src[p .. "ButtonMinCombo"] == nil and src[p .. "MinCombo"] ~= nil then
            db[p .. "ButtonMinCombo"] = src[p .. "MinCombo"]
            n = n + 1
        end
    end
    return n
end
for _, p in ipairs(L.SKILL_KEYS) do -- 1.1.0: кнопки всех приёмов — как у Kick
    L.RANGES[p .. "ButtonSize"] = L.RANGES[p .. "ButtonSize"] or { 16, 48 }
    L.RANGES[p .. "ButtonX"] = L.RANGES[p .. "ButtonX"] or { -200, 200 }
    L.RANGES[p .. "ButtonY"] = L.RANGES[p .. "ButtonY"] or { -100, 100 }
end

---------------------------------------------------------------------------
-- Подсветки приёмов — как родные Spell Activation Overlays в ретейле (картинки — из клиента Forever).
---------------------------------------------------------------------------
-- key — префикс настроек; soundKey — звук приёма, который не играет вместе с родным звуком подсветки.
L.OVERLAYS = {
    { key = "ss",    soundKey = "energySound", tex = "nightfall",    pos = "sides" },
    { key = "evis",  soundKey = "evisSound",   tex = "hot_streak",   pos = "top" },
    { key = "combo", soundKey = "comboSound",  tex = "sudden_death", pos = "outside" },
    { key = "shank", soundKey = "shankSound",  tex = "generictop_02", pos = "bottom" },
    { key = "riposte", soundKey = "riposteSound", tex = "sword_and_board", pos = "center" },
    { key = "kick",    soundKey = "kickSound",    tex = "ultimatum",     pos = "top" },
    { key = "gouge",   soundKey = "gougeSound",   tex = "genericarc_01", pos = "sides" },
    { key = "kidney",  soundKey = "kidneySound",  tex = "genericarc_03", pos = "top" },
    { key = "rupture", soundKey = "ruptureSound", tex = "genericarc_05", pos = "sides" },
    { key = "snd",     soundKey = "sndSound",     tex = "slice_and_dice", pos = "top" }, -- родная картинка разбойника
    { key = "expose",  soundKey = "exposeSound",  tex = "genericarc_04", pos = "sides" },
    { key = "backstab", soundKey = "backstabSound", tex = "bandits_guile", pos = "sides" }, -- родная картинка разбойника
}
for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.7.0
    L.OVERLAYS[#L.OVERLAYS + 1] = { key = sk.key, soundKey = sk.key .. "Sound", tex = sk.tex, pos = sk.pos }
end
for _, sv in ipairs(L.SAVES) do -- 2.0.0: сэйвы (save — горят и без цели: ими управляет Saves.lua, не HUD)
    L.OVERLAYS[#L.OVERLAYS + 1] = { key = sv.key, soundKey = sv.key .. "Sound", tex = sv.tex, pos = sv.pos, save = true }
end
-- Звук родных подсветок: SOUNDKIT.UI_POWER_AURA_GENERIC (23287). У этого набора в игре громкость 0.025 —
-- его почти не слышно, поэтому играем сам его звуковой файл на полной громкости.
L.OVERLAY_SOUND = 23287
L.OVERLAY_SOUND_FILE = 568016

-- Все 82 картинки Textures/SpellActivationOverlays клиента Forever. shape — форма файла:
-- tall — вытянута вверх (рисована для левого бока), wide — вширь (для верха), square — квадрат; class — группа в списке.
-- В другом положении картинка поворачивается (L.OverlayTexCoord), чтобы не сплющиваться.
-- file — номер файла в клиенте (wago.tools, сборка 1.60.1.71139): по имени эти файлы игра не находит.
L.OVERLAY_TEXTURES = {
    { key = "thrill_of_the_hunt_1",       name = "Азарт охоты 1", shape = "tall", class = "hunter", file = 1029138 },
    { key = "thrill_of_the_hunt_2",       name = "Азарт охоты 2", shape = "tall", class = "hunter", file = 1029139 },
    { key = "thrill_of_the_hunt_3",       name = "Азарт охоты 3", shape = "tall", class = "hunter", file = 1029140 },
    { key = "white_tiger",                name = "Белый тигр", shape = "tall", class = "druid", file = 603339 },
    { key = "natures_grace",              name = "Благосклонность природы", shape = "tall", class = "druid", file = 450929 },
    { key = "monk_ox",                    name = "Бык", shape = "tall", class = "monk", file = 623950 },
    { key = "monk_ox_2",                  name = "Бык 2", shape = "tall", class = "monk", file = 1028091 },
    { key = "monk_ox_3",                  name = "Бык 3", shape = "tall", class = "monk", file = 1028092 },
    { key = "grand_crusader",             name = "Великий крестоносец", shape = "tall", class = "paladin", file = 450925 },
    { key = "sudden_death",               name = "Внезапная смерть", shape = "tall", class = "warrior", file = 449493 },
    { key = "sudden_doom",                name = "Внезапный рок", shape = "tall", class = "deathknight", file = 450932 },
    { key = "blood_boil",                 name = "Вскипание крови", shape = "tall", class = "deathknight", file = 511104 },
    { key = "demonic_core_vertical",      name = "Демоническое ядро (стоячее)", shape = "tall", class = "warlock", file = 2888300 },
    { key = "genericarc_01",              name = "Дуга 1", shape = "tall", class = "generic", file = 450917 },
    { key = "genericarc_02",              name = "Дуга 2", shape = "tall", class = "generic", file = 450918 },
    { key = "genericarc_03",              name = "Дуга 3", shape = "tall", class = "generic", file = 450919 },
    { key = "genericarc_04",              name = "Дуга 4", shape = "tall", class = "generic", file = 450920 },
    { key = "genericarc_05",              name = "Дуга 5", shape = "tall", class = "generic", file = 450921 },
    { key = "genericarc_06",              name = "Дуга 6", shape = "tall", class = "generic", file = 450922 },
    { key = "monk_serpent",               name = "Змей", shape = "tall", class = "monk", file = 623951 },
    { key = "feral_omenofclarity",        name = "Знамение ясности", shape = "tall", class = "druid", file = 510823 },
    { key = "art_of_war",                 name = "Искусство войны", shape = "tall", class = "paladin", file = 450913 },
    { key = "tooth_and_claw",             name = "Клыки и когти", shape = "tall", class = "druid", file = 774420 },
    { key = "monk_tigerpalm",             name = "Лапа тигра", shape = "tall", class = "monk", file = 1001512 },
    { key = "frozen_fingers",             name = "Ледяные пальцы", shape = "tall", class = "mage", file = 449489 },
    { key = "eclipse_moon",               name = "Лунное затмение", shape = "tall", class = "druid", file = 450914 },
    { key = "killing_machine",            name = "Машина смерти", shape = "tall", class = "deathknight", file = 458740 },
    { key = "sword_and_board",            name = "Меч и щит", shape = "tall", class = "warrior", file = 449494 },
    { key = "hot_streak",                 name = "Огненная полоса", shape = "tall", class = "mage", file = 449490 },
    { key = "surge_of_light",             name = "Прилив света", shape = "tall", class = "priest", file = 450933 },
    { key = "surge_of_darkness",          name = "Прилив тьмы", shape = "tall", class = "priest", file = 592058 },
    { key = "molten_core",                name = "Расплавленное ядро", shape = "tall", class = "warlock", file = 458741 },
    { key = "molten_core_green",          name = "Расплавленное ядро (зелёное)", shape = "tall", class = "warlock", file = 801268 },
    { key = "daybreak",                   name = "Рассвет", shape = "tall", class = "paladin", file = 459313 },
    { key = "shadow_word_insanity",       name = "Слово Тьмы: Безумие", shape = "tall", class = "priest", file = 656728 },
    { key = "eclipse_sun",                name = "Солнечное затмение", shape = "tall", class = "druid", file = 450915 },
    { key = "nightfall",                  name = "Сумерки", shape = "tall", class = "warlock", file = 449492 },
    { key = "monk_tiger",                 name = "Тигр", shape = "tall", class = "monk", file = 623952 },
    { key = "dark_tiger",                 name = "Тёмный тигр", shape = "tall", class = "druid", file = 603338 },
    { key = "monk_blackoutkick",          name = "Удар чёрного быка", shape = "tall", class = "monk", file = 1001511 },
    { key = "imp_empowerment",            name = "Усиление беса", shape = "tall", class = "warlock", file = 449491 },
    { key = "imp_empowerment_green",      name = "Усиление беса (зелёное)", shape = "tall", class = "warlock", file = 801267 },
    { key = "bandits_guile",              name = "Хитрость бандита", shape = "tall", class = "rogue", file = 1030393 },
    { key = "arcane_missiles",            name = "Чародейские стрелы", shape = "tall", class = "mage", file = 449486 },
    { key = "arcane_missiles_1",          name = "Чародейские стрелы 1", shape = "tall", class = "mage", file = 1027131 },
    { key = "arcane_missiles_2",          name = "Чародейские стрелы 2", shape = "tall", class = "mage", file = 1027132 },
    { key = "arcane_missiles_3",          name = "Чародейские стрелы 3", shape = "tall", class = "mage", file = 1027133 },
    { key = "echo_of_the_elements",       name = "Эхо стихий", shape = "tall", class = "shaman", file = 1057288 },
    { key = "raging_blow",                name = "Яростный выпад", shape = "tall", class = "warrior", file = 962497 },
    { key = "berserk",                    name = "Берсерк", shape = "wide", class = "druid", file = 510822 },
    { key = "demonic_core",               name = "Демоническое ядро", shape = "wide", class = "warlock", file = 2851787 },
    { key = "hand_of_light",              name = "Длань света", shape = "wide", class = "paladin", file = 459314 },
    { key = "brain_freeze",               name = "Заморозка мозгов", shape = "wide", class = "mage", file = 449488 },
    { key = "impact",                     name = "Импульс", shape = "wide", class = "mage", file = 457658 },
    { key = "rime",                       name = "Иней", shape = "wide", class = "deathknight", file = 450930 },
    { key = "focus_fire",                 name = "Концентрированный огонь", shape = "wide", class = "hunter", file = 450916 },
    { key = "generictop_01",              name = "Корона 1", shape = "wide", class = "generic", file = 450923 },
    { key = "generictop_02",              name = "Корона 2", shape = "wide", class = "generic", file = 450924 },
    { key = "master_marksman",            name = "Мастер-стрелок", shape = "wide", class = "hunter", file = 450928 },
    { key = "slice_and_dice",             name = "Мясорубка", shape = "wide", class = "rogue", file = 450931 },
    { key = "lock_and_load",              name = "На изготовку", shape = "wide", class = "hunter", file = 450926 },
    { key = "necropolis",                 name = "Некрополь", shape = "wide", class = "deathknight", file = 511105 },
    { key = "denounce",                   name = "Обличение", shape = "wide", class = "paladin", file = 511469 },
    { key = "backlash",                   name = "Обратный поток", shape = "wide", class = "warlock", file = 460830 },
    { key = "backlash_green",             name = "Обратный поток (зелёный)", shape = "wide", class = "warlock", file = 801266 },
    { key = "maelstrom_weapon",           name = "Оружие водоворота", shape = "wide", class = "shaman", file = 450927 },
    { key = "maelstrom_weapon_1",         name = "Оружие водоворота 1", shape = "wide", class = "shaman", file = 1028136 },
    { key = "maelstrom_weapon_2",         name = "Оружие водоворота 2", shape = "wide", class = "shaman", file = 1028137 },
    { key = "maelstrom_weapon_3",         name = "Оружие водоворота 3", shape = "wide", class = "shaman", file = 1028138 },
    { key = "maelstrom_weapon_4",         name = "Оружие водоворота 4", shape = "wide", class = "shaman", file = 1028139 },
    { key = "shooting_stars",             name = "Падающие звёзды", shape = "wide", class = "druid", file = 463452 },
    { key = "high_tide",                  name = "Прилив", shape = "wide", class = "shaman", file = 2851788 },
    { key = "blood_surge",                name = "Прилив крови", shape = "wide", class = "warrior", file = 449487 },
    { key = "serendipity",                name = "Прозорливость", shape = "wide", class = "priest", file = 469752 },
    { key = "fulmination",                name = "Сверкание", shape = "wide", class = "shaman", file = 467696 },
    { key = "shadow_of_death",            name = "Тень смерти", shape = "wide", class = "priest", file = 627609 },
    { key = "dark_transformation",        name = "Тёмное превращение", shape = "wide", class = "deathknight", file = 461878 },
    { key = "ultimatum",                  name = "Ультиматум", shape = "wide", class = "warrior", file = 627610 },
    { key = "predatory_swiftness",        name = "Хищная стремительность", shape = "wide", class = "druid", file = 898423 },
    { key = "predatory_swiftness_green",  name = "Хищная стремительность (зелёная)", shape = "wide", class = "druid", file = 1518303 },
    { key = "fury_of_stormrage",          name = "Ярость Громовой Ярости", shape = "wide", class = "druid", file = 460831 },
    { key = "spellactivationoverlay_0",   name = "Большое сияние", shape = "square", class = "generic", file = 424570 },
}
-- Группы в списке выбора картинки: класс, у которого подсветка была в оригинале (по названию исходного
-- заклинания, сверено с таблицей SpellActivationOverlay ретейла), цвет класса; «Общие» — безымянные дуги и короны.
L.OVERLAY_CLASSES = {
    { key = "rogue",       name = "Разбойник",      color = "fff468" },
    { key = "warrior",     name = "Воин",           color = "c69b6d" },
    { key = "paladin",     name = "Паладин",        color = "f48cba" },
    { key = "hunter",      name = "Охотник",        color = "aad372" },
    { key = "priest",      name = "Жрец",           color = "ffffff" },
    { key = "deathknight", name = "Рыцарь смерти",  color = "c41e3a" },
    { key = "shaman",      name = "Шаман",          color = "0070dd" },
    { key = "mage",        name = "Маг",            color = "3fc7eb" },
    { key = "warlock",     name = "Чернокнижник",   color = "8788ee" },
    { key = "monk",        name = "Монах",          color = "00ff98" },
    { key = "druid",       name = "Друид",          color = "ff7c0a" },
    { key = "generic",     name = "Общие" },
}

-- Положения вокруг центра экрана (как ScreenLocationType у родных подсветок).
L.OVERLAY_POSITIONS = {
    { key = "sides",   name = "По бокам",         parts = { "left", "right" } },
    { key = "outside", name = "По бокам снаружи", parts = { "leftOut", "rightOut" } },
    { key = "top",     name = "Сверху",           parts = { "top" } },
    { key = "bottom",  name = "Снизу",            parts = { "bottom" } },
    { key = "center",  name = "По центру",        parts = { "center" } },
}

for _, o in ipairs(L.OVERLAYS) do
    local k = o.key .. "Overlay"
    L.DEFAULTS[k] = true              -- показывать подсветку
    L.DEFAULTS[k .. "Combat"] = true  -- только в бою
    L.DEFAULTS[k .. "Tex"] = o.tex
    L.DEFAULTS[k .. "Pos"] = o.pos
    L.DEFAULTS[k .. "Size"] = 100     -- %
    L.DEFAULTS[k .. "Alpha"] = 100    -- %
    L.DEFAULTS[k .. "Sound"] = false  -- родной звук подсветки (вместо звука приёма)
    L.RANGES[k .. "Size"] = { 50, 200 }
    L.RANGES[k .. "Alpha"] = { 20, 100 }
end
L.DEFAULTS.gougeOverlay = false -- 1.2.0: у нового приёма оверлей выключен (просьба пользователя)
L.DEFAULTS.kidneyOverlay = false -- 1.3.0: так же у Удара по почкам и Рваной раны
L.DEFAULTS.ruptureOverlay = false
L.DEFAULTS.sndOverlay = false -- 1.4.0: и у Мясорубки с Ослаблением доспеха
L.DEFAULTS.exposeOverlay = false
L.DEFAULTS.backstabOverlay = false -- 1.5.0
for _, sk in ipairs(L.SPEC_SKILLS) do L.DEFAULTS[sk.key .. "Overlay"] = false end -- 1.7.0

local function FindKey(list, key)
    for _, item in ipairs(list) do
        if item.key == key then return item end
    end
    return nil
end

function L.FindOverlayTexture(key) return FindKey(L.OVERLAY_TEXTURES, key) end
function L.FindOverlayPosition(key) return FindKey(L.OVERLAY_POSITIONS, key) end

-- Родной звук подсветки и звук приёма — «или-или»: включили один — другой выключается.
L.SOUND_PARTNER = {}
for _, o in ipairs(L.OVERLAYS) do
    L.SOUND_PARTNER[o.key .. "OverlaySound"] = o.soundKey
    L.SOUND_PARTNER[o.soundKey] = o.key .. "OverlaySound"
end

function L.SetExclusiveSound(db, key, on)
    db[key] = on and true or false
    local partner = L.SOUND_PARTNER[key]
    if on and partner then db[partner] = false end
end

-- Размеры родных подсветок: 256 и 128 × 0.8. Возвращает точку, точку центра, сдвиг, размер и отражение картинки.
local OVERLAY_LONG, OVERLAY_SHORT = 256 * 0.8, 128 * 0.8
L.OVERLAY_LONG = OVERLAY_LONG
function L.OverlayPart(part, scale)
    local l, sh = OVERLAY_LONG * scale, OVERLAY_SHORT * scale
    if part == "center"   then return "CENTER", "CENTER", 0, 0, l, l, false, false end
    if part == "left"     then return "RIGHT", "LEFT", 0, 0, sh, l, false, false end
    if part == "leftOut"  then return "RIGHT", "LEFT", -sh, 0, sh, l, false, false end
    if part == "right"    then return "LEFT", "RIGHT", 0, 0, sh, l, true, false end
    if part == "rightOut" then return "LEFT", "RIGHT", sh, 0, sh, l, true, false end
    if part == "top"      then return "BOTTOM", "TOP", 0, 0, l, sh, false, false end
    if part == "bottom"   then return "TOP", "BOTTOM", 0, 0, l, sh, false, true end
    return nil
end

-- Углы картинки для SetTexCoord (UL, LL, UR, LR — по x и y). Вытянутая вверх картинка рисована для левого
-- бока (свечение внутрь — вправо), вширь — для верха (внутрь — вниз). В чужом положении её поворачиваем
-- на 90°, чтобы она смотрела внутрь и не сплющивалась; затем отражаем, как у родных подсветок справа и снизу.
local SIDE_PARTS = { left = true, right = true, leftOut = true, rightOut = true }
local TOP_PARTS = { top = true, bottom = true }
function L.OverlayTexCoord(shape, part)
    local _, _, _, _, _, _, hflip, vflip = L.OverlayPart(part, 1)
    -- углы: { x, y } для UL, LL, UR, LR
    local ul, ll, ur, lr = { 0, 0 }, { 0, 1 }, { 1, 0 }, { 1, 1 }
    if shape == "tall" and TOP_PARTS[part] then
        ul, ll, ur, lr = { 0, 1 }, { 1, 1 }, { 0, 0 }, { 1, 0 } -- по часовой: правый край → низ
    elseif shape == "wide" and SIDE_PARTS[part] then
        ul, ll, ur, lr = { 1, 0 }, { 0, 0 }, { 1, 1 }, { 0, 1 } -- против часовой: нижний край → право
    end
    if hflip then ul, ur, ll, lr = ur, ul, lr, ll end
    if vflip then ul, ll, ur, lr = ll, ul, lr, ur end
    return ul[1], ul[2], ll[1], ll[2], ur[1], ur[2], lr[1], lr[2]
end

-- 2.1.0: имя врага — не длиннее max знаков (UTF-8), в конце «...». Не строка, скрытое или max нет — как есть.
L.NAME_ELLIPSIS = "..."
function L.Utf8Chars(s)
    local out = {}
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
    return out
end

function L.ShortenName(text, max)
    if type(text) ~= "string" or L.IsSecret(text) then return text end
    max = tonumber(max)
    if not max or max < 1 then return text end
    local chars = L.Utf8Chars(text)
    if #chars <= max then return text end
    local short = table.concat(chars, "", 1, max):gsub("[%s%.,;:%-]+$", "")
    return short .. L.NAME_ELLIPSIS
end

-- Текст имени врага по настройкам (сокращение по числу знаков).
function L.NameText(db, text)
    if not (db and db.nameShorten) then return text end
    return L.ShortenName(text, db.nameMaxChars)
end

-- 2.3.0/2.4.0: «только при наведении» — что так показывается (имя — только если его ставит аддон).
L.HOVER_KEYS = { energy = "energyOnHover", health = "playerHealthOnHover", combo = "comboOnHover", name = "nameOnHover" }

function L.OnHover(db, key)
    local k = L.HOVER_KEYS[key]
    if not (db and k and db[k]) then return false end
    if key == "name" and not db.moveEnemyName then return false end
    return true
end

function L.AnyOnHover(db)
    for key in pairs(L.HOVER_KEYS) do if L.OnHover(db, key) then return true end end
    return false
end

-- away — мышь не над индикаторами
function L.HiddenByHover(db, key, away)
    return (away and L.OnHover(db, key)) and true or false
end

-- 2.5.0: «отображать по нажатию клавиши»
L.ON_KEY_KEYS = { energy = "energyOnKey", health = "playerHealthOnKey", combo = "comboOnKey", name = "nameOnKey" }

function L.OnKey(db, key)
    local k = L.ON_KEY_KEYS[key]
    if not (db and db.toggleKeyEnabled and k and db[k]) then return false end
    if key == "name" and not db.moveEnemyName then return false end
    return true
end

-- Спрятан ли индикатор: у него есть способ показа (наведение и/или клавиша), и ни один сейчас не показывает.
-- away — мышь не над индикаторами; keyShown — клавишей включён показ.
function L.IndicatorHidden(db, key, away, keyShown)
    local hover, onKey = L.OnHover(db, key), L.OnKey(db, key)
    if not (hover or onKey) then return false end
    if hover and not away then return false end
    if onKey and keyShown then return false end
    return true
end

-- 2.6.0: кнопка приёма / сэйва с галочкой «Отображать по нажатию клавиши» — видна, только когда клавишей
-- включён показ (и общая галочка «Переключать … по нажатию клавиши» стоит).
function L.ButtonOnKey(db, key)
    return (db and db.toggleKeyEnabled and db[key .. "ButtonOnKey"]) and true or false
end

function L.ButtonHiddenByKey(db, key, keyShown)
    return (L.ButtonOnKey(db, key) and not keyShown) and true or false
end

-- Клавиша из нажатия: key — как в OnKeyDown, модификаторы — нажаты ли. → "ALT-CTRL-SHIFT-F" (порядок как в игре)
-- или nil, если нажат только модификатор.
L.MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, SHIFT = true, CTRL = true, ALT = true, META = true }
function L.KeyCombo(key, alt, ctrl, shift)
    if type(key) ~= "string" or key == "" or L.MODIFIER_KEYS[key] then return nil end
    return (alt and "ALT-" or "") .. (ctrl and "CTRL-" or "") .. (shift and "SHIFT-" or "") .. key
end

-- Скрытое значение (secret value): его нельзя сравнивать и складывать.
function L.IsSecret(v)
    local f = issecretvalue
    if f then
        local ok, res = pcall(f, v)
        return ok and res and true or false
    end
    return false
end

function L.Usable(v)
    return type(v) == "number" and not L.IsSecret(v)
end

-- Из результата C_Spell.GetSpellPowerCost берём цену в энергии.
function L.ExtractEnergyCost(costs, energyType)
    if type(costs) ~= "table" then return nil end
    for _, entry in ipairs(costs) do
        if type(entry) == "table" and entry.type == energyType then
            local cost = entry.cost
            if L.Usable(cost) then return cost end
            return nil
        end
    end
    return nil
end

function L.MarkerOffset(width, cost, max)
    if not (L.Usable(width) and L.Usable(cost) and L.Usable(max)) then return 0 end
    if width <= 0 or max <= 0 then return 0 end
    local x = width * cost / max
    if x < 0 then return 0 end
    if x > width then return width end
    return x
end

-- Хватает ли энергии на удар по ответу C_Spell.IsSpellUsable. nil — ответ ничего не говорит.
function L.AffordableFromUsable(usable, insufficientPower)
    if type(usable) ~= "boolean" or type(insufficientPower) ~= "boolean" then return nil end
    if L.IsSecret(usable) or L.IsSecret(insufficientPower) then return nil end
    if usable then return true end
    if insufficientPower then return false end
    return nil -- недоступен по другой причине (не выучен и т.п.)
end

-- Shank: черта там, где прибавка энергии ещё не пропадёт (максимум минус прибавка).
function L.ShankThreshold(max, gain)
    if not (L.Usable(max) and L.Usable(gain)) then return nil end
    local t = max - gain
    if t < 0 then t = 0 end
    return t
end

-- Готов ли приём по ответу C_Spell.GetSpellCooldown: true/false; nil — игра не сказала.
-- isActive, isEnabled и isOnGCD игра не скрывает даже в бою; длительность в бою скрыта.
-- 2.10.2 (жалоба: сэйв на перезарядке выглядел готовым и нажимался):
-- • isEnabled = false — перезарядка «на паузе» (начнётся позже), приём не применить: не готов (isActive тогда false).
-- • длительность (если видна) важнее isOnGCD: по описанию API isOnGCD верен только в момент события
--   SPELL_UPDATE_COOLDOWN, а мы опрашиваем по таймеру — он залипал в true на всю перезарядку.
-- • isOnGCD = true верим, только если общая перезарядка сейчас идёт: gcdActive — от U.GcdActive()
--   (false — точно не идёт → это настоящая перезарядка; nil — неизвестно → как раньше).
L.GCD_SPELL = 61304 -- служебный приём «Общая перезарядка»
function L.CooldownReady(info, gcdActive)
    if type(info) ~= "table" or type(info.isActive) ~= "boolean" or L.IsSecret(info.isActive) then return nil end
    if info.isEnabled == false and not L.IsSecret(info.isEnabled) then return false end
    if not info.isActive then return true end
    if L.Usable(info.duration) then return info.duration <= L.GCD_MAX end
    if info.isOnGCD == true and not L.IsSecret(info.isOnGCD) and gcdActive ~= false then return true end
    return false
end

-- Открыто ли окно приёма «после парирования» по ответу C_Spell.IsSpellUsable: доступен (usable) или доступен,
-- но не хватает энергии (insufficientPower). nil — ответ ничего не говорит.
function L.ProcWindow(usable, insufficientPower)
    if type(usable) ~= "boolean" or type(insufficientPower) ~= "boolean" then return nil end
    if L.IsSecret(usable) or L.IsSecret(insufficientPower) then return nil end
    return usable or insufficientPower
end

-- 0.22: кнопка Kick у полосы каста врага. Один клик: выбрать врага целью и применить Kick.
-- Токен неймплейта (nameplate1…) и название приёма на языке клиента — макрос защищённой кнопки.
function L.KickMacro(spellName, unit)
    if type(spellName) ~= "string" or spellName == "" or spellName:find("\n") then return nil end
    if type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return nil end
    return "/target " .. unit .. "\n/cast " .. spellName
end

-- Как выглядит кнопка: "hide" (выключено, каста нет, каст нельзя сбить), "ready" или "grey" (перезарядка,
-- мало энергии; нажать всё равно можно). Второе значение — true, если «нельзя сбить» скрыто от аддона:
-- видимость решает игра (SetAlphaFromBoolean).
function L.KickButtonLook(enabled, casting, locked, ready)
    if not enabled or not casting or locked == true then return "hide", false end
    return (ready == false) and "grey" or "ready", locked == "secret"
end

-- Готов ли Kick: перезарядка (CooldownReady) и энергия (AffordableFromUsable). nil — неизвестно (считаем готовым).
function L.KickReady(cooldownReady, affordable)
    if cooldownReady == false or affordable == false then return false end
    if cooldownReady == true and affordable == true then return true end
    return nil
end

L.KICK_BUTTON_SIDES = {
    { key = "right", name = "Справа" },
    { key = "left",  name = "Слева" },
}
L.KICK_BUTTON_GAP = 4
-- Кнопки на неймплейте — выше HUD (его рамка — уровень неймплейта +20, полосы и отметки — до ~+28):
-- иначе полосы аддона рисуются поверх кнопок.
L.PLATE_BUTTON_LEVEL = 40
-- Слой (strata) HUD и кнопок на неймплейте (0.23.9). Сам неймплейт — в слое WORLD, а он ниже всех: кнопка,
-- унаследовавшая его, рисуется под HUD при любом уровне. Поэтому и HUD, и кнопки — явно в одном слое,
-- а картинка кнопки — на L.PLATE_FACE_ABOVE_HUD уровней выше HUD.
L.PLATE_STRATA = "MEDIUM"
L.PLATE_FACE_ABOVE_HUD = 30

-- Середина полосы здоровья героя от низа неймплейта цели, в единицах неймплейта; nil — полоса не видна.
-- Полоса врага в игре стоит на полосе каста (castH) с зазором spacing; HUD раскладывается от её краёв
-- (L.HudStack), enemyH — её высота.
function L.PlayerHealthCenterY(db, comboH, inCombat, castH, spacing, enemyH)
    return L.BarCenterY(db, "health", comboH, inCombat, castH, spacing, enemyH)
end

-- 1.1.0: середина полосы bar ("energy", "health", "enemy", "cast") от низа неймплейта цели; nil — полоса не видна.
-- Кастбар, который ставит аддон, — по раскладке HUD; иначе — где его ставит игра (внизу неймплейта).
function L.BarCenterY(db, bar, comboH, inCombat, castH, spacing, enemyH)
    castH = tonumber(castH) or L.PLATE_CAST_H
    local y0 = castH + (tonumber(spacing) or 2)
    enemyH = tonumber(enemyH) or L.PREVIEW_BAR_H
    if bar == "enemy" then return y0 + enemyH / 2 end
    local stack = L.HudStack(db, comboH, inCombat)
    for _, it in ipairs(stack.above) do
        if it.key == bar then return y0 + enemyH + it.y + it.h / 2 end
    end
    for _, it in ipairs(stack.below) do
        if it.key == bar then return y0 - it.y - it.h / 2 end
    end
    if bar == "cast" then return castH / 2 end
    return nil
end

-- Кнопка приёма (1.1.0): сдвиг dx / dy — от середины выбранной полосы. → точка кнопки, точка неймплейта, x, y;
-- nil — полоса не видна (кнопки нет).
function L.SkillButtonAnchor(centerY, dx, dy)
    if type(centerY) ~= "number" then return nil end
    return "CENTER", "BOTTOM", tonumber(dx) or 0, centerY + (tonumber(dy) or 0)
end

-- Вид кнопки приёма: show — L.BUTTON_SHOW, active — засечка видна (true / false; nil — решает игра по скрытому
-- значению), lit — засечка горит (nil — решает кривая). → "hide" / "ready" / "grey" и нужна ли кривая «горит»
-- для видимости картинки (только «Пока горит засечка» при неизвестном lit).
function L.SkillButtonLook(show, active, lit)
    if active == false then return "hide", false end
    if show == "lit" then
        if lit == false then return "hide", false end
        return "ready", lit == nil
    end
    return (lit == false) and "grey" or "ready", false
end

-- 1.1.0: раньше сдвиг Kick считался от места, где кастбар ставит игра, даже если его переставил аддон;
-- теперь — от самого кастбара. Сдвиг по вертикали пересчитывается, чтобы кнопка осталась на месте (в бою).
function L.MigrateKickButtonBar(db)
    local castH = L.PlateHeights(db)
    local _, enemyH = L.PreviewBar(db)
    local comboH = 20 * (tonumber(db.comboScale) or 100) / 100 -- родной размер комбо-поинта — 20
    local ok, center = pcall(L.BarCenterY, db, "cast", comboH, true, castH, L.PLATE_CAST_GAP, enemyH)
    if not (ok and type(center) == "number") then return end
    local y = math.floor((tonumber(db.kickButtonY) or 0) + castH / 2 - center + 0.5)
    local r = L.RANGES.kickButtonY
    db.kickButtonY = math.max(r[1], math.min(r[2], y))
end

-- Кнопка у полосы здоровья героя (0.23.7): сдвиг dx / dy — от середины полосы (полоса стоит по центру неймплейта).
-- → точка кнопки, точка неймплейта, x, y.
function L.HealthButtonAnchor(centerY, dx, dy)
    return "CENTER", "BOTTOM", tonumber(dx) or 0, (tonumber(centerY) or 0) + (tonumber(dy) or 0)
end

-- Первая кнопка у полосы здоровья — правее текста здоровья (текст стоит на 8 от полосы, ширина ~36).
L.HEALTH_TEXT_SPACE = 44
function L.HealthButtonsStart(db)
    local text = db and db.playerHealthText
    return L.KICK_BUTTON_GAP + ((text and text ~= "none") and L.HEALTH_TEXT_SPACE or 0)
end

-- Порог здоровья кнопки (0.23.3): кнопка видна, пока здоровья меньше threshold %; 100 — всегда.
-- frac — доля здоровья (0..1); nil — неизвестно (в бою здоровье скрыто) → nil, решает кривая игры.
function L.HealthButtonWanted(threshold, frac)
    threshold = tonumber(threshold) or 100
    if threshold >= 100 then return true end
    if type(frac) ~= "number" then return nil end
    return frac * 100 < threshold
end

-- Зелье для кнопки: расходник класса 0, подкласса 1 (зелья).
function L.IsPotionClass(classID, subClassID)
    return classID == 0 and subClassID == 1
end

-- Место кнопки Kick (0.23.7): полоса каста в игре — внизу неймплейта, по центру, высотой castH; сдвиг dx / dy —
-- от её середины. → точка кнопки, точка неймплейта, x, y.
function L.KickButtonAnchor(castH, dx, dy)
    castH = tonumber(castH) or 28
    return "CENTER", "BOTTOM", tonumber(dx) or 0, castH / 2 + (tonumber(dy) or 0)
end

-- 0.23.7: сдвиги кнопок считались от края полосы (Kick — с выбранной стороны, у полосы здоровья — правее её текста,
-- зелье — за «Ускользанием»), теперь — от середины. Пересчёт, чтобы кнопки остались на месте; barW — ширина полосы.
function L.CenterButtonOffsets(db, barW)
    local half = (tonumber(barW) or L.PREVIEW_BAR_W) / 2
    local gap = L.KICK_BUTTON_GAP
    local ks = tonumber(db.kickButtonSize) or 28
    local kx = tonumber(db.kickButtonX) or 0
    if db.kickButtonSide == "left" then
        db.kickButtonX = math.floor(-half - gap - ks / 2 + kx + 0.5)
    else
        db.kickButtonX = math.floor(half + gap + ks / 2 + kx + 0.5)
    end
    local text = db.playerHealthText
    if text == nil then text = L.DEFAULTS.playerHealthText end
    local start = L.HealthButtonsStart({ playerHealthText = text })
    local es = tonumber(db.evasionButtonSize) or 28
    local ps = tonumber(db.potionButtonSize) or 28
    -- 2.0.0: сдвига нет (новая установка, до 0.23) — пересчитывать нечего, останется новый по умолчанию (L.SAVES)
    if db.evasionButtonX ~= nil then
        db.evasionButtonX = math.floor(half + start + es / 2 + (tonumber(db.evasionButtonX) or 0) + 0.5)
    end
    -- зелье стояло за «Ускользанием», если оно включено; обе выключены (не настраивались) — тоже место за ним
    local afterEvasion = db.evasionButton == true or db.potionButton ~= true
    local pBase = start + (afterEvasion and (es + gap) or 0)
    if db.potionButtonX ~= nil then
        db.potionButtonX = math.floor(half + pBase + ps / 2 + (tonumber(db.potionButtonX) or 0) + 0.5)
    end
end

-- Кастует ли цель: name из UnitCastingInfo / UnitChannelInfo. Скрытое (secret) значение — тоже каст,
-- нет ответа — каста нет.
function L.CastPresent(name)
    if L.IsSecret(name) then return true end
    return name ~= nil
end

-- Каст нельзя прервать? true/false по открытому значению; "secret" — решает игра (SetAlphaFromBoolean).
function L.CastLocked(notInterruptible)
    if L.IsSecret(notInterruptible) then return "secret" end
    return notInterruptible == true
end

-- Можно бить Shank без потерь (по открытым значениям): готов, энергии хватает на цену и она не выше черты.
function L.ShankGood(power, threshold, ready)
    if ready == false then return false end
    if not (L.Usable(power) and L.Usable(threshold)) then return nil end
    return power >= L.SHANK_COST and power <= threshold
end

-- Сигнал звучит только при переходе «не хватало» → «хватает».
function L.EdgeTrigger(prev, now)
    return prev == false and now == true
end

-- Сигнал 5 поинтов: только в момент набора, без повторов.
function L.ComboReached(prev, now, maxPoints)
    maxPoints = maxPoints or L.MAX_COMBO
    if not (L.Usable(prev) and L.Usable(now)) then return false end
    return prev < maxPoints and now >= maxPoints
end

function L.SoundIndex(id)
    for i, s in ipairs(L.SOUNDS) do
        if s.id == id then return i end
    end
    return nil
end

function L.ResolveSound(id, fallback)
    if L.SoundIndex(id) then return id end
    return fallback or L.SOUNDS[1].id
end

function L.CycleSound(id, dir)
    local n = #L.SOUNDS
    local i = L.SoundIndex(id) or 1
    i = ((i - 1 + dir) % n) + 1
    return L.SOUNDS[i].id
end

function L.SoundName(id)
    local i = L.SoundIndex(id)
    return i and L.SOUNDS[i].name or "?"
end

---------------------------------------------------------------------------
-- Выравнивание комбо-поинтов и вид отметок
---------------------------------------------------------------------------
L.COMBO_ALIGNS = {
    { key = "left",   name = "По левому краю",  point = "LEFT" },
    { key = "center", name = "По центру",       point = "" },
    { key = "right",  name = "По правому краю", point = "RIGHT" },
}

function L.FindAlign(key)
    for _, a in ipairs(L.COMBO_ALIGNS) do
        if a.key == key then return a end
    end
    return nil
end

-- Выравнивание текста (SetJustifyH) по ключу выравнивания: "LEFT", "CENTER", "RIGHT".
function L.JustifyFor(key)
    local a = L.FindAlign(key)
    if not a or a.point == "" then return "CENTER" end
    return a.point
end

-- edge: "TOP"/"BOTTOM" → точка привязки, например "BOTTOMLEFT".
function L.AlignPoint(edge, align)
    local a = L.FindAlign(align) or L.FindAlign("center")
    return edge .. a.point
end

-- Отметки на полосе энергии: текстуры из интерфейса игры (атласы сборки 1.60.1.71139).
-- width — ширина на полосе, extend — насколько выступает за полосу сверху и снизу.
L.MARKER_STYLES = {
    { key = "pip",   name = "Искра полосы",          atlas = "UI-HUD-CoolDownManager-Bar-Pip",         width = 6, extend = 4 },
    { key = "xp",    name = "Деление шкалы опыта",   atlas = "UI-HUD-ExperienceBar-Frame-Pip-Camelot", width = 8, extend = 3 },
    { key = "cast",  name = "Риска полосы заклинаний", atlas = "UI-CastingBar-Pip",                    width = 3, extend = 3 },
    { key = "tick",  name = "Засечка рамки",          atlas = "UI-Frame-Bar-BorderTick",               width = 9, extend = 5 },
    { key = "spark", name = "Искра",                  atlas = "UI-Frame-Bar-Spark",                    width = 6, extend = 5 },
    { key = "line",  name = "Простая линия",          width = 2, extend = 2 },
}

function L.FindStyle(key)
    for _, st in ipairs(L.MARKER_STYLES) do
        if st.key == key then return st end
    end
    return nil
end

function L.MarkerStyle(key)
    return L.FindStyle(key) or L.MARKER_STYLES[1]
end

---------------------------------------------------------------------------
-- Цвет и яркость свечения
---------------------------------------------------------------------------
function L.HexToRGB(hex)
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then return nil end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- Цвета отметки цены по выбранному цвету (RRGGBB): горящая — он сам, тусклая (энергии не хватает) — вдвое темнее.
L.MARKER_DIM_FACTOR, L.MARKER_DIM_ALPHA = 0.5, 0.9
function L.MarkerColors(hex, fallbackHex)
    local r, g, b = L.HexToRGB(hex)
    if not r then r, g, b = L.HexToRGB(fallbackHex) end
    if not r then r, g, b = 1, 1, 1 end
    local f = L.MARKER_DIM_FACTOR
    return { r, g, b, 1 }, { r * f, g * f, b * f, L.MARKER_DIM_ALPHA }
end

function L.RGBToHex(r, g, b)
    local function c(v)
        v = math.floor((tonumber(v) or 0) * 255 + 0.5)
        if v < 0 then v = 0 elseif v > 255 then v = 255 end
        return v
    end
    return string.format("%02x%02x%02x", c(r), c(g), c(b))
end

L.GLOW_LAYERS = 3
-- Яркость складывается из наложенных друг на друга слоёв свечения: 150% = слой 1 полностью + слой 2 наполовину.
function L.GlowLayerAlphas(brightness, layers)
    layers = layers or L.GLOW_LAYERS
    local b = (tonumber(brightness) or 100) / 100
    local out = {}
    for i = 1, layers do
        local a = b - (i - 1)
        if a < 0 then a = 0 elseif a > 1 then a = 1 end
        out[i] = a
    end
    return out
end

-- Сохранённая позиция окна: { точка, точка UIParent, x, y }.
function L.ValidWindowPos(t)
    return type(t) == "table" and type(t[1]) == "string" and type(t[2]) == "string"
        and type(t[3]) == "number" and type(t[4]) == "number"
end

-- 1.0.0: записи, которые аддон раньше сам писал в файл настроек для проверок в игре; при загрузке удаляются.
L.RETIRED_KEYS = { "fleeTypeCheck", "fleeTrollCheck", "fleeEmoteCheck", "consumeCheck",
    -- 2.0.0: вкладки «Дополнительно» и «Расходники» убраны (расходники — в отдельный аддон)
    "stealthFilter", "stealthFilterStyle", "stealthFilterStrength",
    "fleeLine", "fleePercent", "fleeColor", "fleeStyle", "fleeWidth", "fleeLineBright", "fleeFillBright",
    "fleeHumanoidOnly", "hideInCombat", "hideWithTarget", "debugCombatHide",
    "consumeSize", "consumeEnabled", "consumeShowIcon", "consumeIntroDone", "consumeQueue", "consumeLearned",
    "consumePos", "debugInfo" }
-- …и все «Скрывать во время боя» (combatHide…) — по началу ключа
L.RETIRED_PREFIXES = { "combatHide" }

-- 2.0.0: номера вкладок до 2.0 (по ним запомнены последняя вкладка и открытые разделы окна)
local OLD_TABS = { "general", "energy", "combo", "skills", "ss", "evis", "shank", "riposte", "effects", "kick",
    "consume", "gouge", "kidney", "rupture", "snd", "expose", "backstab" }
function L.OldTabKey(index)
    if type(index) ~= "number" then return nil end
    if OLD_TABS[index] then return OLD_TABS[index] end
    local sk = L.SPEC_SKILLS[index - #OLD_TABS]
    return sk and sk.key or nil
end

-- 2.0.0: lastTab и раздел «вкладка:заголовок» в spoilers — по ключу вкладки, а не по её номеру
-- (номера сдвинулись: две вкладки убраны, «Сэйвы» добавлены). Разделы убранных вкладок — забываются.
function L.MigrateTabKeys(db)
    if db.tabKeys then return end
    db.tabKeys = true
    local key = L.OldTabKey(db.lastTab)
    db.lastTab = key and L.TabIndex(key) or 1
    if type(db.spoilers) ~= "table" then return end
    local out = {}
    for id, v in pairs(db.spoilers) do
        local num, text = tostring(id):match("^(%d+):(.*)$")
        local k = num and L.OldTabKey(tonumber(num))
        if k and L.TabIndex(k) then out[k .. ":" .. text] = v end
    end
    db.spoilers = out
end

function L.ApplyDefaults(db, defaults)
    defaults = defaults or L.DEFAULTS
    if type(db) ~= "table" then db = {} end

    -- Миграция с версии 0.1: ползунок размера заменён масштабом, полоска стала выше.
    if type(db.version) ~= "number" or db.version < 2 then
        if db.energyHeight ~= nil then db.energyHeight = defaults.energyHeight end
        db.comboSize = nil
    end
    local oldVersion = db.version
    db.version = L.DB_VERSION
    -- 2.17.1: «Ретейл» был по умолчанию одну версию — у кого он остался, переходят на новую «Полосу задания»
    if type(oldVersion) == "number" and oldVersion < 3 then
        for _, p in ipairs(L.BAR_FRAME_PREFIXES) do
            if db[p .. "BorderStyle"] == "retail" then db[p .. "BorderStyle"] = "objective" end
        end
    end

    -- 2.17.0: галочка «Рамка вокруг полосы» → стиль «Одноцветная»: чёрная, 1 px, на подложке ретейла (вид как раньше).
    for _, p in ipairs(L.BAR_FRAME_PREFIXES) do
        if db[p .. "Border"] == true and db[p .. "BorderStyle"] == nil then
            db[p .. "BorderStyle"], db[p .. "BorderColor"], db[p .. "BorderSize"], db[p .. "BorderBg"] = "mono", "000000", 1, "retail"
        end
        db[p .. "Border"] = nil
    end

    -- 1.0.0: своё число комбо-поинтов у кнопок добивающих — сначала как у засечки (кнопки не сдвигаются)
    L.CopyButtonMinCombo(db, db)

    -- 0.8: порядок элементов заменил галочку «Под полоской здоровья». 0.19: + имя и кастбар врага.
    db.layout = L.UpgradeLayout(db.layout) or db.layout
    if not L.ValidLayout(db.layout) then
        db.layout = (db.below == true) and L.BelowLayout() or L.DefaultLayout()
    end
    db.below = nil

    -- 0.18.11: общий отступ от полоски врага (offset) и сдвиг комбо-поинтов (comboY) → свой отступ у каждого элемента.
    if db.energyOffset == nil and db.healthOffset == nil and db.comboOffset == nil then
        L.MigrateOffsets(db, defaults)
    end
    db.offset, db.comboY = nil, nil

    -- 1.1.0: кнопка Kick — у своей «родительской» полосы (по умолчанию кастбар). Кастбар, который переставил аддон,
    -- теперь учитывается: сдвиг по вертикали пересчитаем ниже, чтобы кнопка осталась на месте.
    local kickBarNew = db.kickButtonBar == nil and type(db.kickButtonY) == "number"

    -- 0.23.7: сдвиги кнопок Kick / «Ускользание» / зелья — от середины полосы (раньше — от края).
    if db.buttonOffsetsCentered ~= true then
        L.CenterButtonOffsets(db, (L.PreviewBar(db)))
        db.buttonOffsetsCentered = true
    end

    -- Открытые спойлеры окна настроек: id → true.
    if type(db.spoilers) ~= "table" then db.spoilers = {} end
    -- 0.24: сохранённые профили
    db.profiles = L.SanitizeProfiles(db.profiles)

    L.MigrateTabKeys(db)
    L.MigrateSaves(db) -- 2.0.0: «Ускользание» и зелье — с «Полос» на «Сэйвы»
    L.MigrateKeyDefaults(db) -- 2.7.0: клавиша показа — включена, Caps Lock; у включённых кнопок — «по клавише»

    -- 0.9: общая «Только в бою» разделена на три — по одной у каждого элемента.
    if db.combatOnly ~= nil then
        local on = db.combatOnly == true
        for _, key in ipairs({ "energyCombatOnly", "healthCombatOnly", "comboCombatOnly" }) do
            if db[key] == nil then db[key] = on end
        end
        db.combatOnly = nil
    end

    for k, v in pairs(defaults) do
        if type(db[k]) ~= type(v) then db[k] = v end
    end
    for k, range in pairs(L.RANGES) do
        if db[k] < range[1] then db[k] = range[1] end
        if db[k] > range[2] then db[k] = range[2] end
    end
    db.energySoundId = L.ResolveSound(db.energySoundId, defaults.energySoundId)
    db.comboSoundId = L.ResolveSound(db.comboSoundId, defaults.comboSoundId)
    db.evisSoundId = L.ResolveSound(db.evisSoundId, defaults.evisSoundId)
    db.shankSoundId = L.ResolveSound(db.shankSoundId, defaults.shankSoundId)
    db.riposteSoundId = L.ResolveSound(db.riposteSoundId, defaults.riposteSoundId)
    db.kickSoundId = L.ResolveSound(db.kickSoundId, defaults.kickSoundId)
    db.gougeSoundId = L.ResolveSound(db.gougeSoundId, defaults.gougeSoundId)
    db.kidneySoundId = L.ResolveSound(db.kidneySoundId, defaults.kidneySoundId)
    db.ruptureSoundId = L.ResolveSound(db.ruptureSoundId, defaults.ruptureSoundId)
    db.sndSoundId = L.ResolveSound(db.sndSoundId, defaults.sndSoundId)
    db.exposeSoundId = L.ResolveSound(db.exposeSoundId, defaults.exposeSoundId)
    db.backstabSoundId = L.ResolveSound(db.backstabSoundId, defaults.backstabSoundId)
    for _, p in ipairs(L.SAVE_KEYS) do -- 2.0.0
        db[p .. "SoundId"] = L.ResolveSound(db[p .. "SoundId"], defaults[p .. "SoundId"])
        if not L.FindButtonBar(db[p .. "ButtonBar"]) then db[p .. "ButtonBar"] = defaults[p .. "ButtonBar"] end
    end
    for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.7.0
        local p = sk.key
        db[p .. "SoundId"] = L.ResolveSound(db[p .. "SoundId"], defaults[p .. "SoundId"])
        for _, k in ipairs({ p .. "GlowColor", p .. "LineColor" }) do
            if not L.HexToRGB(db[k]) then db[k] = defaults[k] end
            db[k] = db[k]:lower()
        end
        if not L.FindStyle(db[p .. "MarkerStyle"]) then db[p .. "MarkerStyle"] = defaults[p .. "MarkerStyle"] end
        if sk.buttonOnly then db[p .. "Marker"], db[p .. "BarTint"] = false, false end -- 1.8.0: засечки и цвета нет
    end
    if not L.ValidWindowPos(db.window) then db.window = nil end
    if not L.HexToRGB(db.ssGlowColor) then db.ssGlowColor = defaults.ssGlowColor end
    if not L.HexToRGB(db.evisGlowColor) then db.evisGlowColor = defaults.evisGlowColor end
    if not L.HexToRGB(db.shankGlowColor) then db.shankGlowColor = defaults.shankGlowColor end
    db.ssGlowColor, db.evisGlowColor = db.ssGlowColor:lower(), db.evisGlowColor:lower()
    db.shankGlowColor = db.shankGlowColor:lower()
    for _, k in ipairs({ "riposteGlowColor", "riposteBarColor", "kickGlowColor",
        "ssLineColor", "evisLineColor", "shankLineColor", "riposteLineColor", "kickLineColor",
        "gougeGlowColor", "gougeLineColor", "kidneyGlowColor", "kidneyLineColor", "ruptureGlowColor", "ruptureLineColor",
        "sndGlowColor", "sndLineColor", "exposeGlowColor", "exposeLineColor",
        "backstabGlowColor", "backstabLineColor" }) do
        if not L.HexToRGB(db[k]) then db[k] = defaults[k] end
        db[k] = db[k]:lower()
    end
    if not L.LANGUAGE_KEYS[db.language] then db.language = "auto" end
    if not L.FindAlign(db.comboAlign) then db.comboAlign = defaults.comboAlign end
    if not L.FindAlign(db.nameAlign) then db.nameAlign = defaults.nameAlign end
    if not L.FindStyle(db.ssMarkerStyle) then db.ssMarkerStyle = defaults.ssMarkerStyle end
    if not L.FindStyle(db.evisMarkerStyle) then db.evisMarkerStyle = defaults.evisMarkerStyle end
    if not L.FindStyle(db.shankMarkerStyle) then db.shankMarkerStyle = defaults.shankMarkerStyle end
    if not L.FindStyle(db.riposteMarkerStyle) then db.riposteMarkerStyle = defaults.riposteMarkerStyle end
    if not L.FindStyle(db.kickMarkerStyle) then db.kickMarkerStyle = defaults.kickMarkerStyle end
    if not L.FindStyle(db.gougeMarkerStyle) then db.gougeMarkerStyle = defaults.gougeMarkerStyle end
    if not L.FindStyle(db.kidneyMarkerStyle) then db.kidneyMarkerStyle = defaults.kidneyMarkerStyle end
    if not L.FindStyle(db.ruptureMarkerStyle) then db.ruptureMarkerStyle = defaults.ruptureMarkerStyle end
    if not L.FindStyle(db.sndMarkerStyle) then db.sndMarkerStyle = defaults.sndMarkerStyle end
    if not L.FindStyle(db.exposeMarkerStyle) then db.exposeMarkerStyle = defaults.exposeMarkerStyle end
    if not L.FindStyle(db.backstabMarkerStyle) then db.backstabMarkerStyle = defaults.backstabMarkerStyle end
    if not L.FindGougeShow(db.gougeShow) then db.gougeShow = defaults.gougeShow end
    if not L.FindHealthText(db.playerHealthText) then db.playerHealthText = defaults.playerHealthText end
    if not L.FindHealthText(db.energyText) then db.energyText = defaults.energyText end
    for _, p in ipairs(L.BAR_FRAME_PREFIXES) do -- 2.17.0
        if not L.FindBarFrameStyle(db[p .. "BorderStyle"]) then db[p .. "BorderStyle"] = defaults[p .. "BorderStyle"] end
        if not L.FindBarFrameBg(db[p .. "BorderBg"]) then db[p .. "BorderBg"] = defaults[p .. "BorderBg"] end
        if not L.HexToRGB(db[p .. "BorderColor"]) then db[p .. "BorderColor"] = defaults[p .. "BorderColor"] end
        db[p .. "BorderColor"] = db[p .. "BorderColor"]:lower()
    end
    if db.kickButtonSide ~= "right" and db.kickButtonSide ~= "left" then db.kickButtonSide = defaults.kickButtonSide end
    if type(db.potionItem) ~= "number" or db.potionItem < 0 then db.potionItem = 0 end
    for _, p in ipairs(L.SKILL_KEYS) do
        if not L.HexToRGB(db[p .. "BarColor"]) then db[p .. "BarColor"] = defaults[p .. "BarColor"] end
        db[p .. "BarColor"] = db[p .. "BarColor"]:lower()
        if not L.FindButtonBar(db[p .. "ButtonBar"]) then db[p .. "ButtonBar"] = defaults[p .. "ButtonBar"] end
        if not L.FindButtonShow(db[p .. "ButtonShow"]) then db[p .. "ButtonShow"] = defaults[p .. "ButtonShow"] end
    end
    if kickBarNew then L.MigrateKickButtonBar(db) end
    for _, k in ipairs(L.RETIRED_KEYS) do db[k] = nil end -- 1.0.0: служебные записи; 2.0.0: убранные вкладки
    for k in pairs(db) do
        if type(k) == "string" then
            for _, prefix in ipairs(L.RETIRED_PREFIXES) do
                if k:sub(1, #prefix) == prefix then db[k] = nil end
            end
        end
    end
    for _, o in ipairs(L.OVERLAYS) do
        local k = o.key .. "Overlay"
        if not L.FindOverlayTexture(db[k .. "Tex"]) then db[k .. "Tex"] = defaults[k .. "Tex"] end
        if not L.FindOverlayPosition(db[k .. "Pos"]) then db[k .. "Pos"] = defaults[k .. "Pos"] end
        if db[k .. "Sound"] and db[o.soundKey] then db[k .. "Sound"] = false end
        db[k .. "Test"] = nil -- 1.13.0: галочка «Тест» убрана (оверлей горит, пока раскрыт его раздел)
    end
    if not L.TABS[db.lastTab] then db.lastTab = 1 end
    return db
end

---------------------------------------------------------------------------
-- Урон Потрошения
---------------------------------------------------------------------------

-- Разбор описания заклинания: 5 диапазонов «мин-макс» по числу поинтов.
-- Работает и с русским текстом («5 приемов: 904-1012 ед. урона»), и с разделителями тысяч.
function L.ParseEvisDescription(text)
    if type(text) ~= "string" or L.IsSecret(text) or text == "" then return nil end
    local s = text
    s = s:gsub("\226\128\147", "-")       -- длинное тире –
    s = s:gsub("\226\128\148", "-")       -- тире —
    s = s:gsub("\194\160", " ")           -- неразрывный пробел
    s = s:gsub("\226\128\175", " ")       -- узкий неразрывный пробел
    local before
    repeat
        before = s
        s = s:gsub("(%d)[ ,%.](%d%d%d)(%D)", "%1%2%3")
        s = s:gsub("(%d)[ ,%.](%d%d%d)$", "%1%2")
    until s == before

    local ranges = {}
    for lo, hi in s:gmatch("(%d+)%s*%-%s*(%d+)") do
        lo, hi = tonumber(lo), tonumber(hi)
        if lo and hi and lo <= hi then
            local prev = ranges[#ranges]
            if prev and lo < prev[1] then return nil end
            ranges[#ranges + 1] = { lo, hi }
            if #ranges == L.MAX_COMBO then return ranges end
        end
    end
    return nil
end

function L.EvisRangesFromTable(id)
    local t = L.EVIS_TABLE[id] or L.EVIS_TABLE[L.EVIS_IDS[1]]
    local ranges = {}
    for n = 1, L.MAX_COMBO do
        ranges[n] = { t[1] + n * t[3], t[2] + n * t[3] }
    end
    return ranges
end

-- Средний урон без брони и крита. nil — показывать нечего.
function L.EvisDamage(ranges, points, ap, apCoef)
    if type(ranges) ~= "table" or not L.Usable(points) or points < 1 then return nil end
    local n = points > L.MAX_COMBO and L.MAX_COMBO or points
    local r = ranges[n]
    if not r then return nil end
    local avg = (r[1] + r[2]) / 2
    if L.Usable(ap) and ap > 0 then
        avg = avg + n * ap * (apCoef or L.EVIS_AP_COEF)
    end
    return math.floor(avg + 0.5)
end

function L.FormatDamage(n)
    return "~" .. tostring(n)
end

---------------------------------------------------------------------------
-- Окно настроек: приёмы и вкладки
---------------------------------------------------------------------------

-- Разделы списка на вкладке «Приёмы» (1.6.0): общие — у любого разбойника, остальные — у своей специализации.
-- open — раздел открыт, пока игрок его не свернул.
L.SKILL_GROUPS = {
    { key = "general",       name = "Общие",      open = true },
    { key = "combat",        name = "Бой",        open = true },
    { key = "assassination", name = "Ликвидация" },
    { key = "subtlety",      name = "Скрытность" },
}

-- Приёмы, за которыми умеет следить аддон. У каждого выбранного — своя вкладка.
-- Порядок — карточек на вкладке «Приёмы» и значков справа (по разделам L.SKILL_GROUPS).
L.SKILLS = {
    { key = "ss", group = "general", enabledKey = "ssEnabled", name = "Коварный удар", ids = L.SS_IDS,
      note = "Засечка цены на шкале энергии. Свечение и звук, когда энергии хватает." },
    { key = "backstab", group = "general", enabledKey = "backstabEnabled", name = "Удар в спину", ids = L.BACKSTAB_IDS,
      note = "Засечка цены на шкале энергии. Видна с кинжалом в правой руке, горит, когда энергии хватает." },
    { key = "evis", group = "general", enabledKey = "evisEnabled", name = "Потрошение", ids = L.EVIS_IDS,
      note = "Засечка цены с нужного числа комбо-поинтов и ожидаемый урон на полосе здоровья врага." },
    { key = "kidney", group = "general", enabledKey = "kidneyEnabled", name = "Удар по почкам", ids = L.KIDNEY_IDS,
      note = "Засечка цены с нужного числа комбо-поинтов. Горит, когда приём готов и энергии хватает." },
    { key = "rupture", group = "general", enabledKey = "ruptureEnabled", name = "Рваная рана", ids = L.RUPTURE_IDS,
      note = "Засечка цены с нужного числа комбо-поинтов. Горит, когда энергии хватает." },
    { key = "snd", group = "general", enabledKey = "sndEnabled", name = "Мясорубка", ids = L.SND_IDS,
      note = "Засечка цены с нужного числа комбо-поинтов. Горит, когда энергии хватает." },
    { key = "expose", group = "general", enabledKey = "exposeEnabled", name = "Ослабление доспеха", ids = L.EXPOSE_IDS,
      note = "Засечка цены с нужного числа комбо-поинтов. Горит, когда энергии хватает." },
    { key = "gouge", group = "general", enabledKey = "gougeEnabled", name = "Парализующий удар", ids = L.GOUGE_IDS,
      note = "Засечка цены — всегда или пока цель кастует. Горит, когда приём готов и энергии хватает." },
    { key = "kick", group = "general", enabledKey = "kickEnabled", name = "Kick", ids = L.KICK_IDS, gameName = true,
      note = "Засечка цены, пока цель кастует. Горит, когда Kick готов." },
    { key = "shank", group = "combat", enabledKey = "shankEnabled", name = "Shank", ids = L.SHANK_IDS, gameName = true,
      note = "Засечка: ниже неё бейте — энергия от удара не пропадёт." },
    { key = "riposte", group = "combat", enabledKey = "riposteEnabled", name = "Riposte", ids = L.RIPOSTE_IDS, gameName = true,
      note = "Только после парирования: засечка, цвет полосы энергии, звук и оверлей." },
}
-- 1.7.0: приёмы из L.SPEC_SKILLS — в конец своего раздела
for _, sk in ipairs(L.SPEC_SKILLS) do
    local entry = { key = sk.key, group = sk.group, enabledKey = sk.key .. "Enabled", name = sk.name, ids = sk.ids,
        note = sk.note, spec = sk }
    local at = #L.SKILLS + 1
    for i, other in ipairs(L.SKILLS) do
        if other.group == sk.group then at = i + 1 end
    end
    table.insert(L.SKILLS, at, entry)
end

-- 1.1.0: «Только если не действует» — пока бафф (на вас) или дебафф (на цели) приёма висит, его засечка скрыта
-- и сигналы молчат (<key>AuraOnly), кнопки нет (<key>ButtonAuraOnly — отдельно, в разделе «Кнопка»);
-- за <key>AuraRemind / <key>ButtonAuraRemind секунд до конца — снова как обычно.
-- unit — где висит; mine — считать только свой (кровотечения: чужая Рваная рана не мешает своей).
L.AURA_SKILLS = {
    { key = "snd",     unit = "player" },
    { key = "rupture", unit = "target", mine = true },
    { key = "expose",  unit = "target" },
    { key = "garrote", unit = "target", mine = true },
}
for _, a in ipairs(L.AURA_SKILLS) do
    for _, sk in ipairs(L.SKILLS) do
        if sk.key == a.key then a.ids, a.name = sk.ids, sk.name end
    end
    L.DEFAULTS[a.key .. "AuraOnly"] = false
    L.DEFAULTS[a.key .. "AuraRemind"] = 3
    L.RANGES[a.key .. "AuraRemind"] = { 0, 10 }
    L.DEFAULTS[a.key .. "ButtonAuraOnly"] = false
    L.DEFAULTS[a.key .. "ButtonAuraRemind"] = 3
    L.RANGES[a.key .. "ButtonAuraRemind"] = { 0, 10 }
end
function L.FindAuraSkill(key)
    for _, a in ipairs(L.AURA_SKILLS) do if a.key == key then return a end end
    return nil
end

-- 1.1.0: в бою игра может не сказать о баффе (GetPlayerAuraBySpellID → nil). Тогда Мясорубку засекаем сами — по своему
-- применению: SpellDuration 185 — 6 с + 3 с за комбо-поинт (до 21 с); талант «Улучшенная Мясорубка» 14165/14166/14167 —
-- +15 % за ранг (SpellEffect aura 108, данные клиента 1.60.1).
L.SND_DURATION = { base = 6, perPoint = 3, max = 21 }
L.IMPROVED_SND_IDS = { 14165, 14166, 14167 } -- ранг = номер в списке
L.IMPROVED_SND_PCT = 15
function L.SndDuration(points, talentRank)
    local cp = math.max(1, math.min(L.MAX_COMBO, math.floor(tonumber(points) or 1)))
    local d = math.min(L.SND_DURATION.max, L.SND_DURATION.base + L.SND_DURATION.perPoint * cp)
    local rank = math.max(0, math.min(3, math.floor(tonumber(talentRank) or 0)))
    return d * (1 + L.IMPROVED_SND_PCT * rank / 100)
end

-- 1.0.0: свой отсчёт и для дебаффов на цели — в бою игра прячет и их (функции «аура по заклинанию» в описании API
-- помечены RequiresNonSecretAura). Длительности — SpellDuration (сборка 1.60.1): Рваная рана 6 с + 2 с за поинт,
-- не больше 16; Гаррота 18; Ослабление доспеха 30. Талант Forever «Blood Splatter» (1329256): +4 с Рваной ране,
-- +6 с Гарроте (SpellEffect: аура 107, длительность).
L.BLOOD_SPLATTER_ID = 1329256
L.AURA_DURATION = {
    snd     = { base = 6, perPoint = 3, max = 21, pctIds = L.IMPROVED_SND_IDS, pct = L.IMPROVED_SND_PCT },
    rupture = { base = 6, perPoint = 2, max = 16, flatId = L.BLOOD_SPLATTER_ID, flat = 4 },
    garrote = { base = 18, flatId = L.BLOOD_SPLATTER_ID, flat = 6 },
    expose  = { base = 30 },
}
-- Длительность в секундах: points — комбо-поинты на момент применения, pctRank — ранг таланта «+N %»,
-- flatKnown — выучен ли талант «+N с». nil — приём без своего отсчёта.
function L.AuraDuration(key, points, pctRank, flatKnown)
    local d = L.AURA_DURATION[key]
    if not d then return nil end
    local sec = d.base
    if d.perPoint then
        local cp = math.max(1, math.min(L.MAX_COMBO, math.floor(tonumber(points) or 1)))
        sec = math.min(d.max or math.huge, d.base + d.perPoint * cp)
    end
    if d.pctIds then
        local rank = math.max(0, math.min(#d.pctIds, math.floor(tonumber(pctRank) or 0)))
        sec = sec * (1 + d.pct * rank / 100)
    end
    if flatKnown and d.flat then sec = sec + d.flat end
    return sec
end

-- Конец своего отсчёта, если он про эту цель. t = { ends, guid, serial }: guid цели на момент применения
-- (nil — игра его скрыла), serial — номер смены цели. Отсчёт бафа на вас (unit "player") — без проверки цели.
function L.OwnTimerEnd(t, unit, guid, serial)
    if type(t) ~= "table" or type(t.ends) ~= "number" then return nil end
    if unit == "target" then
        if t.guid ~= nil and guid ~= nil then
            if t.guid ~= guid then return nil end
        elseif t.serial ~= serial then
            return nil
        end
    end
    return t.ends
end

-- Промах: добивающий приём (и Гаррота) меняет комбо-поинты, если попал. Поинты не изменились за 1,5 с — не попал.
-- → "hit", "miss" или nil (ещё ждём / поинты неизвестны).
L.AURA_MISS_WINDOW = 1.5
function L.AuraLanded(pointsAtCast, pointsNow, castAt, now)
    if type(pointsAtCast) ~= "number" or type(pointsNow) ~= "number" then return nil end
    if pointsNow ~= pointsAtCast then return "hit" end
    if type(castAt) == "number" and type(now) == "number" and now - castAt > L.AURA_MISS_WINDOW then return "miss" end
    return nil
end

-- Ответ игры и свой таймер вместе. Игра ответила баффом — верим ей. Ответа нет (nil или ошибка), а свой таймер
-- идёт и useTimer (в бою — там игра прячет баффы) — бафф висит до timerEnd. Возвращает readOk, aura для L.AuraGate.
function L.AuraWithTimer(readOk, aura, timerEnd, now, useTimer)
    if readOk and aura ~= nil then return readOk, aura end
    if useTimer and type(timerEnd) == "number" and type(now) == "number" and timerEnd > now then
        return true, { expirationTime = timerEnd, isFromPlayerOrPlayerPet = true, fromTimer = true }
    end
    return readOk, aura
end

-- Висит ли бафф / дебафф приёма: "up" — да (сигналы прятать), "down" — нет или осталось не больше remind секунд,
-- nil — неизвестно (сигналы как обычно). readOk — игра ответила без ошибки; aura — её ответ (AuraData или nil).
-- Время конца скрыто или его нет — "up" без напоминания: что бафф висит, известно точно.
function L.AuraGate(readOk, aura, now, remind, mineOnly)
    if not readOk then return nil end
    if aura == nil then return "down" end
    if type(aura) ~= "table" or L.IsSecret(aura) then return nil end
    if mineOnly then
        local mine = aura.isFromPlayerOrPlayerPet
        if L.IsSecret(mine) or mine == nil then return nil end
        if not mine then return "down" end
    end
    local exp = aura.expirationTime
    if L.IsSecret(exp) or type(exp) ~= "number" or exp <= 0 or type(now) ~= "number" then return "up" end
    if exp - now <= (tonumber(remind) or 0) then return "down" end
    return "up"
end

L.TABS = {
    { key = "general", name = "Общее" },
    { key = "energy",  name = "Полосы" },
    { key = "combo",   name = "Комбо-поинты" },
    { key = "skills",  name = "Приёмы" },
    -- Вкладки приёмов — значки на правом краю окна (side), иконка — из игры по iconIds.
    { key = "ss",      name = "Коварный удар", requires = "ssEnabled", side = true,
      iconIds = L.SS_IDS, icon = 136189 },
    { key = "evis",    name = "Потрошение",    requires = "evisEnabled", side = true,
      iconIds = L.EVIS_IDS, icon = 132292 },
    { key = "shank",   name = "Shank",         requires = "shankEnabled", side = true, spellIds = L.SHANK_IDS,
      iconIds = L.SHANK_IDS, icon = 132090 },
    { key = "riposte", name = "Riposte",       requires = "riposteEnabled", side = true, spellIds = L.RIPOSTE_IDS,
      iconIds = L.RIPOSTE_IDS, icon = 132336 },
    -- порядок значков справа — по L.SKILLS (L.TabsOnEdge); lastTab и разделы запоминаются по ключу (2.0.0)
    { key = "kick",    name = "Kick",          requires = "kickEnabled", side = true, spellIds = L.KICK_IDS,
      iconIds = L.KICK_IDS, icon = 132219 },
    { key = "gouge",   name = "Парализующий удар", requires = "gougeEnabled", side = true, spellIds = L.GOUGE_IDS,
      iconIds = L.GOUGE_IDS, icon = 132155 },
    -- 1.3.0: добивания — значками сразу после Потрошения
    { key = "kidney",  name = "Удар по почкам", requires = "kidneyEnabled", side = true, spellIds = L.KIDNEY_IDS,
      iconIds = L.KIDNEY_IDS, icon = 132298 },
    { key = "rupture", name = "Рваная рана", requires = "ruptureEnabled", side = true, spellIds = L.RUPTURE_IDS,
      iconIds = L.RUPTURE_IDS, icon = 132302 },
    -- 1.4.0: Мясорубка и Ослабление доспеха — значками после Рваной раны
    { key = "snd",     name = "Мясорубка", requires = "sndEnabled", side = true, spellIds = L.SND_IDS,
      iconIds = L.SND_IDS, icon = 132306 },
    { key = "expose",  name = "Ослабление доспеха", requires = "exposeEnabled", side = true, spellIds = L.EXPOSE_IDS,
      iconIds = L.EXPOSE_IDS, icon = 132354 },
    -- 1.5.0: Удар в спину — значок между Коварным ударом и Потрошением
    { key = "backstab", name = "Удар в спину", requires = "backstabEnabled", side = true, spellIds = L.BACKSTAB_IDS,
      iconIds = L.BACKSTAB_IDS, icon = 132090 },
}
-- 1.7.0: страницы приёмов из L.SPEC_SKILLS — в конце (номера старых не сдвигаются); место значка — по L.SKILLS
for _, sk in ipairs(L.SPEC_SKILLS) do
    L.TABS[#L.TABS + 1] = { key = sk.key, name = sk.name, requires = sk.key .. "Enabled", side = true,
        spellIds = sk.ids, iconIds = sk.ids, icon = sk.icon }
end
-- 2.0.0: «Сэйвы» — нижняя вкладка после «Приёмов»; страницы сэйвов — значками справа после приёмов.
-- У зелья и камня здоровья значок — того предмета, который нажмёт кнопка (iconItemSave, 2.15.0).
L.TABS[#L.TABS + 1] = { key = "saves", name = "Сэйвы" }
for _, sv in ipairs(L.SAVES) do
    L.TABS[#L.TABS + 1] = { key = sv.key, name = sv.name, requires = sv.enabledKey, side = true, save = true,
        spellIds = sv.ids, iconIds = sv.ids, icon = sv.icon, iconItemSave = sv.item and sv.key or nil }
end

-- Номер вкладки по ключу (nil — нет такой).
function L.TabIndex(key)
    for i, t in ipairs(L.TABS) do
        if t.key == key then return i end
    end
    return nil
end

L.SKILLS_TAB = 4
L.SAVES_TAB = L.TabIndex("saves")
L.ICON_FALLBACK = 134400 -- знак вопроса

-- Номера вкладок внизу окна (side = false) или сбоку (side = true), по порядку L.TABS.
function L.TabsOnEdge(side)
    local list = {}
    for i, tab in ipairs(L.TABS) do
        if (tab.side and true or false) == (side and true or false) then list[#list + 1] = i end
    end
    -- 1.6.0: значки справа — в порядке L.SKILLS (по разделам), хотя страницы новых приёмов в конце списка;
    -- сэйвы (2.0.0) — после приёмов, по порядку L.SAVES; нижние вкладки — по order (иначе по номеру)
    local function key(i)
        local tab = L.TABS[i]
        if side then
            for pos, sk in ipairs(L.SKILLS) do if sk.key == tab.key then return pos end end
            return 1000 + i
        end
        return tab.order or i
    end
    table.sort(list, function(a, b)
        local oa, ob = key(a), key(b)
        if oa ~= ob then return oa < ob end
        return a < b
    end)
    return list
end

-- Какая нижняя вкладка горит. 2.0.0: у страницы приёма или сэйва (значок справа) — никакая: подсветка «Приёмов»
-- путала (просьба пользователя); открытую страницу показывает отмеченный значок справа.
function L.BottomTabFor(index)
    local tab = L.TABS[index]
    if tab and tab.side then return nil end
    return index
end

-- Столбик значков справа (1.6.0): сколько влезает по высоте окна без стрелок и со стрелками прокрутки.
L.SIDE_TABS = { top = 48, bottom = 24, size = 32, gap = 6, arrow = 16 }
function L.SideTabCaps(height)
    local t = L.SIDE_TABS
    local avail = height - t.top - t.bottom
    local step = t.size + t.gap
    local plain = math.max(1, math.floor((avail + t.gap) / step))
    local scrolled = math.max(1, math.floor((avail - 2 * (t.arrow + t.gap) + t.gap) / step))
    return plain, scrolled
end

-- 2.0.1: значки сэйвов — отдельной группой внизу правого края (просьба пользователя); столько места по высоте
-- они занимают (с зазором над группой). Столбику приёмов остаётся высота окна минус это.
function L.SideSavesHeight(n)
    local t = L.SIDE_TABS
    n = tonumber(n) or 0
    if n <= 0 then return 0 end
    return n * (t.size + t.gap) + 2 * t.gap
end

-- Какие из n значков видны: (первый, последний, нужны ли стрелки, сдвиг). selected — номер значка,
-- который должен оказаться в видимой части (открытая страница), или nil.
function L.SideTabWindow(n, plain, scrolled, offset, selected)
    if n <= plain then return 1, n, false, 0 end
    local cap = math.max(1, scrolled)
    offset = math.max(0, math.min(tonumber(offset) or 0, n - cap))
    if selected then
        if selected <= offset then offset = selected - 1 end
        if selected > offset + cap then offset = selected - cap end
    end
    return offset + 1, offset + cap, true, offset
end

-- На вкладке есть предпросмотр (на «Особых эффектах» его нет).
-- 2.12.0: подсказка «что можно делать на этой странице» (над предпросмотром, по кнопке в шапке окна).
-- Страницы приёмов и сэйвов (значки справа) — общая подсказка на вид страницы.
L.PAGE_HINTS = {
    general = "Здесь — основное: язык, включение аддона и клавиша, которая показывает и прячет индикаторы (по умолчанию Caps Lock). «Расположение» — порядок полос над целью: перетаскивайте строки или двигайте стрелками. «Профили» — готовые и свои наборы настроек: сохранить, загрузить, удалить.",
    energy = "Полосы над целью: энергия, ваше здоровье, кастбар и имя врага. У каждой можно выбрать высоту, текст, рамку и отступ, а также показывать её только в бою, при наведении мыши или по клавише. Изменения сразу видны в предпросмотре.",
    combo = "Комбо-поинты над целью: выравнивание, масштаб, сдвиг и отступ, показ только в бою, при наведении или по клавише. Ниже — сигнал на 5 комбо-поинтах: свечение, вспышка и звук.",
    skills = "Отметьте приёмы, за которыми следить. У каждого отмеченного справа от окна появится значок — там его настройки: засечка цены на шкале энергии, цвет полосы, кнопка и сигнальный оверлей. Невыученные приёмы помечены «Не изучен».",
    skill = "Настройки приёма: засечка его цены на шкале энергии и её свечение, цвет полосы энергии, когда приём можно применить, кнопка у выбранной полосы и сигнальный оверлей у центра экрана. «Показать все кнопки» в предпросмотре помогает расставить кнопки разных приёмов. «Отключить» внизу — перестать следить за приёмом.",
    saves = "Сэйвы — приёмы, зелье и камень здоровья на случай малого здоровья. Отметьте нужные: когда здоровье ниже порога, появятся кнопка у выбранной полосы, сигнальный оверлей и звук. Настройки каждого сэйва — на его значке справа от окна.",
    save = "Настройки сэйва: порог здоровья, кнопка (полоса, размер, сдвиги, показ по клавише), звук и сигнальный оверлей. Кнопка серая и не нажимается, пока сэйв на перезарядке или его нечем применить (нет зелий или реагента).",
}
L.HINT_PREVIEW = "В предпросмотре наведите мышь на любую часть — появится подсказка, щёлкните — откроется её настройка."

-- Какая подсказка у вкладки (ключ L.PAGE_HINTS); nil — нет.
function L.PageHintKey(index)
    local tab = L.TABS[index]
    if not tab then return nil end
    if tab.save then return "save" end
    if tab.side then return "skill" end
    if L.PAGE_HINTS[tab.key] then return tab.key end
    return nil
end

function L.TabHasPreview(index)
    local tab = L.TABS[index]
    return tab ~= nil and not tab.noPreview
end

-- Что видно в предпросмотре на вкладке. Полосы энергии и здоровья и комбо-поинты — на всех вкладках
-- (если включены в настройках); отметки приёмов и урон Потрошения — на «Общем» и на своих вкладках.
local ALL_MARKERS = { ss = true, evis = true, shank = true, riposte = true, gouge = true, kick = true,
    kidney = true, rupture = true, snd = true, expose = true, backstab = true }
local PREVIEW_PARTS = {
    energy  = {},
    combo   = {},
    skills  = { damage = true, markers = ALL_MARKERS },
    ss      = { markers = { ss = true }, skillBtns = { ss = true } },
    evis    = { damage = true, markers = { evis = true }, skillBtns = { evis = true } },
    shank   = { markers = { shank = true }, skillBtns = { shank = true } },
    riposte = { markers = { riposte = true }, skillBtns = { riposte = true } },
    kick    = { markers = { kick = true }, skillBtns = { kick = true } },
    gouge   = { markers = { gouge = true }, skillBtns = { gouge = true } },
    kidney  = { markers = { kidney = true }, skillBtns = { kidney = true } },
    rupture = { markers = { rupture = true }, skillBtns = { rupture = true } },
    snd     = { markers = { snd = true }, skillBtns = { snd = true } },
    expose  = { markers = { expose = true }, skillBtns = { expose = true } },
    backstab = { markers = { backstab = true }, skillBtns = { backstab = true } },
}
for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.7.0
    ALL_MARKERS[sk.key] = true
    PREVIEW_PARTS[sk.key] = { markers = sk.buttonOnly and {} or { [sk.key] = true }, skillBtns = { [sk.key] = true } }
end
-- 2.0.0: кнопки сэйвов — вместе с кнопками приёмов (skillBtns): на «Общем», «Сэйвах» и странице сэйва
local ALL_BUTTONS, SAVE_BUTTONS = {}, {}
for key in pairs(ALL_MARKERS) do ALL_BUTTONS[key] = true end
for _, sv in ipairs(L.SAVES) do
    ALL_BUTTONS[sv.key], SAVE_BUTTONS[sv.key] = true, true
    PREVIEW_PARTS[sv.key] = { skillBtns = { [sv.key] = true } }
end
PREVIEW_PARTS.saves = { skillBtns = SAVE_BUTTONS }
-- Кнопки: приёмов (1.1.0; Kick — с 0.23) — на «Общем» и вкладке приёма; сэйвов — на «Общем», «Сэйвах» и своей.
function L.PreviewParts(tabKey)
    local p = PREVIEW_PARTS[tabKey]
    if not p then
        return { energy = true, health = true, combo = true, cast = true, name = true,
            damage = true, markers = ALL_MARKERS, skillBtns = ALL_BUTTONS }
    end
    return { energy = true, health = true, combo = true, cast = true, name = true,
        damage = p.damage or false, markers = p.markers or {}, skillBtns = p.skillBtns or {} }
end

-- С галочкой «Показать все» (0.23.6) — части как на «Общем» на любой вкладке.
-- 1.11.0: с «Показать все кнопки» (showButtons) — ещё и кнопки всех приёмов и сэйвов (2.0.0).
function L.PreviewPartsFor(tabKey, showAll, showButtons)
    local parts = showAll and L.PreviewParts(nil) or L.PreviewParts(tabKey)
    if showButtons then
        parts.skillBtns = {}
        for key in pairs(ALL_BUTTONS) do parts.skillBtns[key] = true end
    end
    return parts
end

-- Галочка «Показать все кнопки» (1.11.1) — только на вкладках приёмов и сэйвов (2.0.0),
-- 2.0.1: и на самих «Приёмах» и «Сэйвах» (просьба пользователя).
function L.PreviewShowButtonsOffered(tabKey)
    if tabKey == nil then return false end
    if tabKey == "skills" or tabKey == "saves" then return true end
    for _, sk in ipairs(L.SKILLS) do
        if sk.key == tabKey then return true end
    end
    return L.FindSave(tabKey) ~= nil
end

-- Галочка «Показать все» — на всех вкладках с предпросмотром, кроме «Общего» (там и так всё).
function L.PreviewShowAllOffered(tabKey)
    return tabKey ~= nil and tabKey ~= "general"
end

-- Подсказки предпросмотра (0.19.5): что это за часть и где её настроить.
-- Порядок — кто «сверху», если под мышью несколько частей: узкие черты и надписи раньше полос.
L.PREVIEW_TIP_ORDER = { "ssBtn", "backstabBtn", "evisBtn", "kidneyBtn", "ruptureBtn", "sndBtn", "exposeBtn", "shankBtn", "riposteBtn", "gougeBtn", "kickBtn",
    "evasionBtn", "vanishBtn", "sprintBtn", "potionBtn", "healthstoneBtn", "ss", "backstab", "evis", "kidney", "rupture", "snd", "expose", "shank", "riposte", "gouge", "kick", "dmg", "combo",
    "name", "cast", "energy", "health", "enemy" }
L.PREVIEW_TIPS = {
    ssBtn   = { "Кнопка Коварного удара", "Клик — Коварный удар по цели. Серая, пока засечка не горит." },
    evisBtn = { "Кнопка Потрошения", "Клик — Потрошение по цели. Серая, пока засечка не горит." },
    shankBtn = { "Кнопка Shank", "Клик — Shank по цели. Серая, пока засечка не горит." },
    riposteBtn = { "Кнопка Riposte", "Клик — Riposte по цели. Серая, пока засечка не горит." },
    kidneyBtn = { "Кнопка Удара по почкам", "Клик — Удар по почкам по цели. Серая, пока засечка не горит." },
    ruptureBtn = { "Кнопка Рваной раны", "Клик — Рваная рана по цели. Серая, пока засечка не горит." },
    sndBtn = { "Кнопка Мясорубки", "Клик — Мясорубка. Серая, пока засечка не горит." },
    exposeBtn = { "Кнопка Ослабления доспеха", "Клик — Ослабление доспеха по цели. Серая, пока засечка не горит." },
    backstabBtn = { "Кнопка Удара в спину", "Клик — Удар в спину по цели. Серая, пока засечка не горит." },
    gougeBtn = { "Кнопка Парализующего удара", "Клик — Парализующий удар по цели. Серая, пока засечка не горит." },
    kickBtn = { "Кнопка Kick", "Появляется, пока цель кастует. Клик — сбить каст." },
    evasionBtn = { "Кнопка «Ускользание»", "Клик — «Ускользание». Видна при малом здоровье." },
    vanishBtn = { "Кнопка «Исчезновение»", "Клик — «Исчезновение». Видна при малом здоровье." },
    sprintBtn = { "Кнопка «Спринт»", "Клик — «Спринт». Видна при малом здоровье." },
    potionBtn = { "Кнопка зелья", "Клик — выпить зелье. Число — сколько осталось." },
    healthstoneBtn = { "Кнопка камня здоровья", "Клик — использовать камень здоровья. Число — сколько осталось." },
    ss      = { "Засечка Коварного удара", "Цена Коварного удара. Горит, когда энергии хватает." },
    evis    = { "Засечка Потрошения", "Цена Потрошения. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает." },
    shank   = { "Засечка Shank", "Горит, пока можно бить без потери энергии." },
    riposte = { "Засечка Riposte", "Цена Riposte. Видна несколько секунд после парирования." },
    kidney  = { "Засечка Удара по почкам", "Цена Удара по почкам. Видна с нужного числа комбо-поинтов, горит, когда приём готов и энергии хватает." },
    rupture = { "Засечка Рваной раны", "Цена Рваной раны. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает." },
    snd     = { "Засечка Мясорубки", "Цена Мясорубки. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает." },
    expose  = { "Засечка Ослабления доспеха", "Цена Ослабления доспеха. Видна с нужного числа комбо-поинтов, горит, когда энергии хватает." },
    backstab = { "Засечка Удара в спину", "Цена Удара в спину. Видна с кинжалом в правой руке, горит, когда энергии хватает." },
    gouge   = { "Засечка Парализующего удара", "Цена Парализующего удара. Горит, когда приём готов и энергии хватает." },
    kick    = { "Засечка Kick", "Цена Kick. Видна, пока цель кастует." },
    dmg     = { "Урон Потрошения", "Сколько здоровья снимет Потрошение (оценка)." },
    combo   = { "Комбо-поинты", "Комбо-поинты на цели. На пяти — свечение и звук." },
    name    = { "Имя врага", "Имя цели. Его рисует игра, аддон может переставить." },
    cast    = { "Кастбар врага", "Каст врага. Его рисует игра, аддон может переставить." },
    energy  = { "Полоса энергии", "Ваша энергия. Засечки на ней — цены приёмов." },
    health  = { "Ваше здоровье", "Ваше здоровье. Ниже 35% полоса краснеет." },
    enemy   = { "Полоса здоровья врага", "Здоровье цели. Остальное стоит над ней или под ней." },
}

-- Клик по части предпросмотра (0.23.4): вкладка (ключ из L.TABS) и раздел (заголовок), где она настраивается.
L.PREVIEW_GOTO = {
    ssBtn   = { "ss", "Кнопка" },
    evisBtn = { "evis", "Кнопка" },
    shankBtn = { "shank", "Кнопка" },
    riposteBtn = { "riposte", "Кнопка" },
    gougeBtn = { "gouge", "Кнопка" },
    kidneyBtn = { "kidney", "Кнопка" },
    ruptureBtn = { "rupture", "Кнопка" },
    sndBtn = { "snd", "Кнопка" },
    exposeBtn = { "expose", "Кнопка" },
    backstabBtn = { "backstab", "Кнопка" },
    kickBtn = { "kick", "Кнопка" },
    evasionBtn = { "evasion", "Кнопка" },
    vanishBtn = { "vanish", "Кнопка" },
    sprintBtn = { "sprint", "Кнопка" },
    potionBtn = { "potion", "Кнопка" },
    healthstoneBtn = { "healthstone", "Кнопка" },
    ss      = { "ss", "Засечка на шкале энергии" },
    evis    = { "evis", "Засечка на шкале энергии" },
    shank   = { "shank", "Засечка на шкале энергии" },
    riposte = { "riposte", "Засечка на шкале энергии" },
    gouge   = { "gouge", "Засечка на шкале энергии" },
    kidney  = { "kidney", "Засечка на шкале энергии" },
    rupture = { "rupture", "Засечка на шкале энергии" },
    snd     = { "snd", "Засечка на шкале энергии" },
    expose  = { "expose", "Засечка на шкале энергии" },
    backstab = { "backstab", "Засечка на шкале энергии" },
    kick    = { "kick", "Засечка на шкале энергии" },
    dmg     = { "evis", "Урон на полосе здоровья врага" },
    combo   = { "combo", "Комбо-поинты" },
    name    = { "energy", "Имя врага" },
    cast    = { "energy", "Кастбар врага" },
    energy  = { "energy", "Полоса энергии" },
    health  = { "energy", "Ваше здоровье" },
    enemy   = { "general", "Расположение" },
}
-- 1.7.0: подсказки и переходы для приёмов из L.SPEC_SKILLS; в порядке «кто сверху» — перед Kick
for _, sk in ipairs(L.SPEC_SKILLS) do
    local p = sk.key
    local function before(list, key, new)
        for i, k in ipairs(list) do
            if k == key then table.insert(list, i, new); return end
        end
        list[#list + 1] = new
    end
    before(L.PREVIEW_TIP_ORDER, "kickBtn", p .. "Btn")
    L.PREVIEW_TIPS[p .. "Btn"] = sk.btn
    L.PREVIEW_GOTO[p .. "Btn"] = { p, "Кнопка" }
    if not sk.buttonOnly then
        before(L.PREVIEW_TIP_ORDER, "kick", p)
        L.PREVIEW_TIPS[p] = sk.tick
        L.PREVIEW_GOTO[p] = { p, "Засечка на шкале энергии" }
    end
end

function L.TabVisible(tab, db)
    if not tab then return false end
    if not tab.requires then return true end
    return (db and db[tab.requires]) and true or false
end

-- Номер вкладки, которую можно показать: скрытая вкладка приёма → «Приёмы», сэйва → «Сэйвы», неизвестная → «Общее».
function L.ResolveTab(index, db)
    local tab = L.TABS[index]
    if not tab then return 1 end
    if L.TabVisible(tab, db) then return index end
    return tab.save and L.SAVES_TAB or L.SKILLS_TAB
end

function L.TabForSkill(key)
    for i, tab in ipairs(L.TABS) do
        if tab.key == key then return i end
    end
    return nil
end

---------------------------------------------------------------------------
-- Кнопка у миникарты
---------------------------------------------------------------------------
L.MINIMAP_PAD = 10 -- насколько центр кнопки выходит за край круглой миникарты

local function Atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    return math.atan(y, x)
end

-- Смещение центра кнопки от центра миникарты.
function L.MinimapOffset(angle, radius)
    local a = math.rad(angle or 0)
    return math.cos(a) * radius, math.sin(a) * radius
end

-- Угол (0..360) по смещению курсора от центра миникарты.
function L.AngleFromOffset(dx, dy)
    if dx == 0 and dy == 0 then return 0 end
    return math.deg(Atan2(dy, dx)) % 360
end

---------------------------------------------------------------------------
-- Здоровье игрока и порядок полос в индикаторе
---------------------------------------------------------------------------
L.LOW_HEALTH = 0.35 -- ниже этой доли полоса здоровья красная

L.HEALTH_TEXTS = {
    { key = "none",    name = "Без текста" },
    { key = "percent", name = "Проценты" },
    { key = "number",  name = "Число" },
}

-- Текст у полоски энергии по открытым (не скрытым) значениям; nil — показывать нечего.
function L.PowerText(mode, power, max)
    if mode == "number" then return tostring(math.floor(power + 0.5)) end
    if mode == "percent" and max and max > 0 then
        return string.format("%d%%", math.floor(power / max * 100 + 0.5))
    end
    return nil
end

-- 2.17.0: рамки полос энергии и вашего здоровья (рисует U.SetBarFrame)
L.BAR_FRAME_PREFIXES = { "energy", "playerHealth" }
L.BAR_FRAME_STYLES = {
    { key = "retail",    name = "Ретейл" },
    { key = "mono",      name = "Одноцветная" },
    { key = "bar",       name = "Полоса ретейла" },
    { key = "objective", name = "Полоса задания" },
    { key = "castbar",   name = "Кастбар" },
    { key = "tooltip",   name = "Подсказка" },
}
L.BAR_FRAME_BGS = {
    { key = "none",   name = "Без фона" },
    { key = "dark",   name = "Тёмный" },
    { key = "retail", name = "Подложка ретейла" },
}
function L.FindBarFrameStyle(key)
    for _, t in ipairs(L.BAR_FRAME_STYLES) do if t.key == key then return t end end
    return nil
end
function L.FindBarFrameBg(key)
    for _, t in ipairs(L.BAR_FRAME_BGS) do if t.key == key then return t end end
    return nil
end

function L.FindHealthText(key)
    for _, t in ipairs(L.HEALTH_TEXTS) do
        if t.key == key then return t end
    end
    return nil
end

-- Цвет полосы по доле здоровья (для обычных чисел; скрытые значения красит цветовая кривая игры).
function L.PlayerHealthColor(frac)
    if frac < L.LOW_HEALTH then return L.COLORS.playerHealthLow end
    return L.COLORS.playerHealth
end

---------------------------------------------------------------------------
-- Порядок элементов: список сверху вниз, как на экране; "enemy" — полоска здоровья врага (не двигается).
-- Что выше неё — над полоской, что ниже — под ней.
---------------------------------------------------------------------------
L.LAYOUT_ITEMS = {
    energy = { name = "Полоса энергии", show = "showEnergy",       combat = "energyCombatOnly" },
    health = { name = "Ваше здоровье",  show = "showPlayerHealth", combat = "healthCombatOnly" },
    combo  = { name = "Комбо-поинты",   show = "showCombo",        combat = "comboCombatOnly" },
    -- plate — часть неймплейта врага: галочка не показывает/прячет, а решает, двигает ли её аддон.
    name   = { name = "Имя врага",      show = "moveEnemyName", plate = true },
    cast   = { name = "Кастбар врага",  show = "moveEnemyCast", plate = true },
    enemy  = { name = "Полоса здоровья врага" },
}
local DEFAULT_LAYOUT = { "combo", "health", "energy", "name", "enemy", "cast" }
local BELOW_LAYOUT = { "name", "enemy", "cast", "energy", "health", "combo" }
-- Высоты частей неймплейта, пока их не замерили в игре (единицы неймплейта): кастбар 16 + строка заклинания 12.
L.PLATE_CAST_H, L.PLATE_NAME_H = 28, 12
L.PLATE_CAST_GAP = 2 -- зазор игры между полоской врага и кастбаром (castBarToHealthBarSpacing)

local function Copy(t)
    local out = {}
    for i, v in ipairs(t) do out[i] = v end
    return out
end

function L.DefaultLayout() return Copy(DEFAULT_LAYOUT) end
function L.BelowLayout() return Copy(BELOW_LAYOUT) end

function L.ValidLayout(t)
    if type(t) ~= "table" or #t ~= #DEFAULT_LAYOUT then return false end
    local seen = {}
    for _, key in ipairs(t) do
        if not L.LAYOUT_ITEMS[key] or seen[key] then return false end
        seen[key] = true
    end
    return true
end

local function IndexOf(t, key)
    for i, v in ipairs(t) do if v == key then return i end end
    return nil
end

-- 0.19: в списке появились имя и кастбар врага. Список из прежней версии (без них) дополняется:
-- имя — сразу над полоской врага, кастбар — сразу под ней (там их ставит игра). Годный список — как есть, иначе nil.
function L.UpgradeLayout(t)
    if L.ValidLayout(t) then return t end
    if type(t) ~= "table" then return nil end
    local seen, n = {}, 0
    for _, key in ipairs(t) do
        local info = L.LAYOUT_ITEMS[key]
        if not info or info.plate or seen[key] then return nil end
        seen[key] = true
        n = n + 1
    end
    if n ~= #t or not seen.enemy then return nil end
    for _, key in ipairs(DEFAULT_LAYOUT) do
        if not L.LAYOUT_ITEMS[key].plate and not seen[key] then return nil end
    end
    local out = Copy(t)
    local e = IndexOf(out, "enemy")
    table.insert(out, e + 1, "cast")
    table.insert(out, e, "name")
    return out
end

-- Новый список, где key стоит на месте index (полоску врага двигать нельзя).
function L.MoveLayoutItem(layout, key, index)
    local out = Copy(layout)
    local from = IndexOf(out, key)
    if not from or key == "enemy" then return out end
    table.remove(out, from)
    if index < 1 then index = 1 end
    if index > #out + 1 then index = #out + 1 end
    table.insert(out, index, key)
    return out
end

-- Шаг вверх (-1) или вниз (+1).
function L.StepLayoutItem(layout, key, dir)
    local from = IndexOf(layout, key)
    if not from then return Copy(layout) end
    return L.MoveLayoutItem(layout, key, from + dir)
end

function L.LayoutSide(layout, key)
    local i, e = IndexOf(layout, key), IndexOf(layout, "enemy")
    if not (i and e) then return nil end
    return i < e and "above" or "below"
end

-- Виден ли элемент сейчас: включён и (если он «только в бою») идёт бой.
-- inCombat = nil — без учёта боя (предпросмотр и редактор).
function L.ItemShown(db, key, inCombat)
    local info = L.LAYOUT_ITEMS[key]
    if not (info and info.show and db[info.show]) then return false end
    if info.plate and L.platePartsBlocked then return false end -- игра не дала двигать: их ставит она (0.23.8)
    if inCombat ~= nil and db[info.combat] and not inCombat then return false end
    return true
end

-- Раскладка: для каждой стороны — показанные элементы от полоски врага наружу,
-- y — расстояние от края полоски врага, h — высота; aboveH / belowH — высота стопки.
-- У каждого элемента свой отступ (energyOffset / healthOffset / comboOffset) от соседа ближе к полоске врага
-- (скрытые пропускаются), у ближайшего — от самой полоски. inCombat — идёт ли бой; nil — без учёта боя.
-- Кастбар и имя врага (если их двигает аддон) — такие же элементы, высоты — замер из игры (L.PlateHeights).
L.ITEM_OFFSET = { energy = "energyOffset", health = "healthOffset", combo = "comboOffset",
    cast = "castOffset", name = "nameOffset" }

-- Высоты кастбара и имени врага: замеренные в игре, иначе примерные.
function L.PlateHeights(db)
    local c, n = db and db.plateCastHeight, db and db.plateNameHeight
    if type(c) ~= "number" or c < 4 or c > 80 then c = L.PLATE_CAST_H end
    if type(n) ~= "number" or n < 4 or n > 40 then n = L.PLATE_NAME_H end
    return c, n
end

function L.HudStack(db, comboH, inCombat)
    local castH, nameH = L.PlateHeights(db)
    local heights = { energy = db.energyHeight, health = db.playerHealthHeight, combo = comboH or 0,
        cast = castH, name = nameH }
    local layout = L.UpgradeLayout(db.layout) or DEFAULT_LAYOUT
    local e = IndexOf(layout, "enemy")
    local function side(from, to, step)
        local list, edge = {}, 0
        for i = from, to, step do
            local key = layout[i]
            if L.ItemShown(db, key, inCombat) then
                local k = L.ITEM_OFFSET[key]
                local y = edge + (tonumber(db[k]) or L.DEFAULTS[k] or 0)
                list[#list + 1] = { key = key, y = y, h = heights[key] }
                edge = y + heights[key]
            end
        end
        return list, edge
    end
    local out = {}
    out.above, out.aboveH = side(e - 1, 1, -1)
    out.below, out.belowH = side(e + 1, #layout, 1)
    return out
end

-- Перенос старых настроек: общий отступ — ближайшему показанному элементу каждой стороны (и скрытым перед ним),
-- остальным — прежний зазор 3 px; сдвиг комбо-поинтов comboY (вверх = +) прибавляется к их отступу.
function L.MigrateOffsets(db, defaults)
    defaults = defaults or L.DEFAULTS
    local base = tonumber(db.offset) or 2
    local gap = 3
    local layout = L.UpgradeLayout(db.layout) or DEFAULT_LAYOUT
    local e = IndexOf(layout, "enemy")
    local function side(from, to, step)
        local first = true
        for i = from, to, step do
            local key = layout[i]
            local info = L.LAYOUT_ITEMS[key]
            if info and not info.plate then -- кастбар и имя — новые, у них свой отступ по умолчанию
                db[L.ITEM_OFFSET[key]] = first and base or gap
                if first and db[info.show] ~= false then first = false end
            end
        end
    end
    side(e - 1, 1, -1)
    side(e + 1, #layout, 1)
    local dy = tonumber(db.comboY) or 0
    if dy ~= 0 then
        local above = IndexOf(layout, "combo") < e
        db.comboOffset = db.comboOffset + (above and dy or -dy)
    end
end

---------------------------------------------------------------------------
-- Предпросмотр: энергия растёт 0 → 100 за шаг, поинты 0 → 5 по шагам
---------------------------------------------------------------------------
L.PREVIEW_STEP = 2.5

-- Размер «полоски здоровья врага» в предпросмотре: замеренный в игре, иначе примерный.
L.PREVIEW_BAR_W, L.PREVIEW_BAR_H = 150, 10
L.PREVIEW_ENEMY_NAME = "Очень длинное имя врага" -- 2.1.0: длинное — чтобы было видно сокращение
L.PREVIEW_NAME_INSET = 3 -- имя внутри полоски врага (его ставит игра): отступ от левого края (0.24.4)

function L.PreviewBar(db)
    local w, h = db and db.plateWidth, db and db.plateHeight
    if type(w) ~= "number" or w < 40 or w > 600 then w = L.PREVIEW_BAR_W end
    if type(h) ~= "number" or h < 2 or h > 60 then h = L.PREVIEW_BAR_H end
    return w, h
end

-- Вкладки не помещаются: наибольшая ширина вкладки, при которой влезут все (укорачиваются только самые длинные).
-- nil — укорачивать не нужно.
function L.TabCap(widths, avail)
    local sum = 0
    for _, w in ipairs(widths) do sum = sum + w end
    if sum <= avail then return nil end
    local sorted = {}
    for i, w in ipairs(widths) do sorted[i] = w end
    table.sort(sorted)
    local remaining, n = avail, #sorted
    for i, w in ipairs(sorted) do
        local left = n - i + 1
        if w * left > remaining then return remaining / left end
        remaining = remaining - w
    end
    return nil
end

-- Остановленный предпросмотр: энергии хватает на обе отметки, 5 поинтов (свечение, урон, рамка «убьёт»),
-- здоровье игрока — зелёное.
L.PREVIEW_STILL = { energy = 80, combo = 5, health = 0.7 }

-- Здоровье игрока в живом предпросмотре: медленно гуляет 25–95%, чтобы был виден красный цвет.
function L.PreviewHealth(t)
    return 0.6 + 0.35 * math.sin(t * 0.45)
end

-- Предпросмотр Riposte: «парирование» на каждом третьем шаге анимации (окно — один шаг).
function L.PreviewRiposte(t)
    local step = math.floor(t / L.PREVIEW_STEP)
    return step % 3 == 1
end

-- Предпросмотр Kick: «цель кастует» на другом шаге, чем окно Riposte.
function L.PreviewKick(t)
    local step = math.floor(t / L.PREVIEW_STEP)
    return step % 3 == 2
end

function L.PreviewState(t)
    local steps = L.MAX_COMBO + 1
    local step = math.floor(t / L.PREVIEW_STEP)
    local frac = (t - step * L.PREVIEW_STEP) / L.PREVIEW_STEP
    return frac * L.FALLBACK_MAX, step % steps
end

-- Пример подсветки (как в ретейле) на экране: только на вкладке своего приёма (и «Комбо-поинты»).
local OVERLAY_KEYS = {}
for _, o in ipairs(L.OVERLAYS) do OVERLAY_KEYS[o.key] = true end
function L.PreviewOverlayKey(tabKey)
    return OVERLAY_KEYS[tabKey] and tabKey or nil
end

-- Горит ли подсветка в кадре предпросмотра — те же условия, что у настоящей (HUD:UpdateOverlays),
-- на тестовых значениях. scene = { energy, combo, riposte (окно), kick (каст) }.
local OVERLAY_SKILL = { ss = "ssEnabled", evis = "evisEnabled", shank = "shankEnabled", riposte = "riposteEnabled", kick = "kickEnabled",
    gouge = "gougeEnabled", kidney = "kidneyEnabled", rupture = "ruptureEnabled",
    snd = "sndEnabled", expose = "exposeEnabled", backstab = "backstabEnabled" }
for _, sk in ipairs(L.SPEC_SKILLS) do OVERLAY_SKILL[sk.key] = sk.key .. "Enabled" end -- 1.7.0
-- В предпросмотре условия приёмов из L.SPEC_SKILLS выполнены: выучен, незаметность, кинжал, цель не в бою, реагент есть.
local PREVIEW_GAME = { known = true, stealthed = true, dagger = true, targetInCombat = false }
function L.PreviewOverlayOn(key, scene, db)
    if not (db[key .. "Overlay"]) then return false end
    if OVERLAY_SKILL[key] and not db[OVERLAY_SKILL[key]] then return false end
    local v, n = scene.energy or 0, scene.combo or 0
    local sk = L.FindSpecSkill(key)
    if sk then return L.SpecSkillActive(sk, db, PREVIEW_GAME) and v >= sk.cost
        and (not sk.minCombo or n >= (tonumber(db[key .. "MinCombo"]) or sk.minCombo)) end
    if key == "ss" then return v >= L.FALLBACK_COST end
    if key == "evis" then return n >= (db.evisOverlayMinCombo or L.MAX_COMBO) and v >= L.EVIS_FALLBACK_COST end
    if key == "shank" then return L.ShankGood(v, L.FALLBACK_MAX - L.SHANK_FALLBACK_GAIN, true) == true end
    if key == "riposte" then return scene.riposte and v >= L.RIPOSTE_FALLBACK_COST or false end
    if key == "kick" then return scene.kick and v >= L.KICK_FALLBACK_COST or false end
    if key == "kidney" then return n >= (db.kidneyMinCombo or 1) and v >= L.KIDNEY_FALLBACK_COST end
    if key == "rupture" then return n >= (db.ruptureMinCombo or 5) and v >= L.RUPTURE_FALLBACK_COST end
    if key == "snd" then return n >= (db.sndMinCombo or 1) and v >= L.SND_FALLBACK_COST end
    if key == "expose" then return n >= (db.exposeMinCombo or 5) and v >= L.EXPOSE_FALLBACK_COST end
    if key == "backstab" then return v >= L.BACKSTAB_FALLBACK_COST end
    if key == "gouge" then
        return (db.gougeShow ~= "cast" or scene.kick) and v >= L.GOUGE_FALLBACK_COST or false
    end
    if key == "combo" then return n >= L.MAX_COMBO end
    return false
end

-- Засечки приёмов в кадре предпросмотра (1.1.0): видна ли (active) и горит ли (lit) — как в игре, на тестовых
-- значениях; от них — кнопки и цвет полосы энергии. scene = { energy, combo, riposte (окно), kick (каст) }.
function L.PreviewSkillStates(scene, db)
    local v, n = scene.energy or 0, scene.combo or 0
    local function on(key) return db[key .. "Enabled"] and true or false end
    local states = {
        ss = { active = on("ss"), lit = v >= L.FALLBACK_COST },
        evis = { active = on("evis") and n >= (tonumber(db.evisMinCombo) or 1), lit = v >= L.EVIS_FALLBACK_COST },
        shank = { active = on("shank"), lit = L.ShankGood(v, L.FALLBACK_MAX - L.SHANK_FALLBACK_GAIN, true) == true },
        riposte = { active = on("riposte") and scene.riposte and true or false, lit = v >= L.RIPOSTE_FALLBACK_COST },
        kick = { active = on("kick") and scene.kick and true or false, lit = v >= L.KICK_FALLBACK_COST },
        kidney = { active = on("kidney") and n >= (tonumber(db.kidneyMinCombo) or 1), lit = v >= L.KIDNEY_FALLBACK_COST },
        rupture = { active = on("rupture") and n >= (tonumber(db.ruptureMinCombo) or 5), lit = v >= L.RUPTURE_FALLBACK_COST },
        snd = { active = on("snd") and n >= (tonumber(db.sndMinCombo) or 1), lit = v >= L.SND_FALLBACK_COST },
        expose = { active = on("expose") and n >= (tonumber(db.exposeMinCombo) or 5), lit = v >= L.EXPOSE_FALLBACK_COST },
        backstab = { active = on("backstab"), lit = v >= L.BACKSTAB_FALLBACK_COST },
        gouge = { active = on("gouge") and (db.gougeShow ~= "cast" or scene.kick) and true or false,
            lit = v >= L.GOUGE_FALLBACK_COST },
    }
    for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.7.0
        local base = L.SpecSkillActive(sk, db, PREVIEW_GAME)
        local active = base
        if sk.minCombo then active = active and n >= (tonumber(db[sk.key .. "MinCombo"]) or sk.minCombo) end
        states[sk.key] = { active = active, lit = v >= sk.cost }
        if sk.minCombo then
            states[sk.key].buttonActive = base and n >= (tonumber(db[sk.key .. "ButtonMinCombo"]) or sk.minCombo) or false
        end
    end
    -- 1.0.0: кнопки добивающих — со своего числа поинтов (<key>ButtonMinCombo)
    for _, key in ipairs({ "evis", "kidney", "rupture", "snd", "expose" }) do
        states[key].buttonActive = on(key) and n >= (tonumber(db[key .. "ButtonMinCombo"]) or 1) or false
    end
    return states
end

-- Чей цвет у полосы энергии в кадре (как HUD:ActiveTint): сверху — последний в L.SKILL_KEYS. Riposte
-- перекрашивает всё окно после парирования, остальные — пока засечка горит. shown — приёмы текущей вкладки.
function L.PreviewTintKey(states, db, shown)
    for i = #L.SKILL_KEYS, 1, -1 do
        local key = L.SKILL_KEYS[i]
        local st = states[key]
        if (not shown or shown[key]) and db[key .. "BarTint"] and st and st.active and (key == "riposte" or st.lit) then
            return key
        end
    end
    return nil
end

-- Кадр предпросмотра для вкладки: { energy, combo, riposte, kick }. На вкладке приёма — все случаи его индикации:
-- Потрошение — поинты от порога отметки до 5 (отметка, урон, рамка «убьёт» видны всегда);
-- Riposte и Kick — окно / каст два шага из трёх (третий — без окна, для сравнения).
-- Внутри шага энергия набирается от 0 до максимума: видно, как отметка загорается.
function L.PreviewScene(tabKey, t, db)
    db = db or {}
    local energy, combo = L.PreviewState(t)
    local step = math.floor(t / L.PREVIEW_STEP)
    local sc = { energy = energy, combo = combo, riposte = L.PreviewRiposte(t), kick = L.PreviewKick(t) }
    local spec = L.FindSpecSkill(tabKey)
    if tabKey == "evis" or tabKey == "kidney" or tabKey == "rupture" or tabKey == "snd" or tabKey == "expose"
        or (spec and spec.minCombo) then
        local lo = 1
        if tabKey ~= "evis" or db.evisMarker then
            lo = math.max(1, math.min(L.MAX_COMBO, tonumber(db[tabKey .. "MinCombo"]) or 1))
        end
        sc.combo = lo + step % (L.MAX_COMBO - lo + 1)
    elseif tabKey == "riposte" then
        sc.riposte = step % 3 ~= 2
    elseif tabKey == "kick" or (tabKey == "gouge" and db.gougeShow == "cast") then
        sc.kick = step % 3 ~= 2
    end
    return sc
end

---------------------------------------------------------------------------
-- Профили (0.24.0): снимок настроек под именем. Свои — в db.profiles[имя] = { time, data },
-- встроенные — L.STOCK_PROFILES[имя] = data (StockProfiles.lua; удалить их нельзя, свой с тем же именем — главнее).
---------------------------------------------------------------------------
L.PROFILE_NAME_MAX = 32
-- Не настройки внешнего вида, а состояние, замеры и личный выбор — в профиль не входят.
L.PROFILE_SKIP = {
    enabled = true, language = true, minimapHide = true, minimapAngle = true, lastTab = true,
    previewOpen = true, previewPaused = true, previewShowAll = true, previewShowButtons = true, hintOpen = true,
    plateWidth = true, plateHeight = true, plateCastHeight = true, plateNameHeight = true,
    kickButtonSide = true, -- старый ключ, нужен только для пересчёта 0.23.7
    -- 0.24.1: вкладки «Дополнительно» и «Расходники» с профилями не связаны (2.0.0: вкладок нет, но в старых
    -- профилях эти ключи остались — при загрузке профиля их не берём)
    hideInCombat = true, hideWithTarget = true, tabKeys = true,
    toggleKey = true, -- 2.5.0: клавиша — своя у игрока, с профилем не меняется
    toggleKeyEnabled = true, -- 2.6.0: и включена ли она — тоже
}
L.PROFILE_SKIP_PREFIXES = { "stealthFilter", "flee", "combatHide", "consume" }
L.PROFILE_EXTRA = { "layout" } -- настройки не из L.DEFAULTS

function L.ProfileSkips(k)
    if L.PROFILE_SKIP[k] or k:find("OverlayTest$") then return true end
    for _, prefix in ipairs(L.PROFILE_SKIP_PREFIXES) do
        if k:sub(1, #prefix) == prefix then return true end
    end
    return false
end

L.STOCK_PROFILES = L.STOCK_PROFILES or {}
-- 0.24.3: название встроенного профиля на языке интерфейса — L.STOCK_PROFILE_NAMES[имя] = { en = "…", ru = "…" }.
-- Имя-ключ остаётся прежним (по нему загрузка и «свой заменяет встроенный»); свои профили не переводятся.
L.STOCK_PROFILE_NAMES = L.STOCK_PROFILE_NAMES or {}

function L.ProfileTitle(name, isStock, lang)
    if isStock and lang then
        local names = L.STOCK_PROFILE_NAMES[name]
        local t = type(names) == "table" and names[lang]
        -- 2.14.0: нет перевода на этот язык — английское название (кроме русского: там сам ключ).
        if not (type(t) == "string" and t ~= "") and lang ~= "ru" and type(names) == "table" then t = names.en end
        if type(t) == "string" and t ~= "" then return t end
    end
    return name
end

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end
L.DeepCopy = DeepCopy

-- Ключи, которые сохраняет профиль (по алфавиту).
function L.ProfileKeys(defaults)
    defaults = defaults or L.DEFAULTS
    local keys = {}
    for k in pairs(defaults) do
        if not L.ProfileSkips(k) then keys[#keys + 1] = k end
    end
    for _, k in ipairs(L.PROFILE_EXTRA) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end

-- Снимок текущих настроек.
function L.MakeProfile(db)
    local data = {}
    for _, k in ipairs(L.ProfileKeys()) do
        if db[k] ~= nil then data[k] = DeepCopy(db[k]) end
    end
    return data
end

-- Загрузить снимок: чего в нём нет (профиль старой версии) — по умолчанию; остальное (язык, окно…) не трогается.
-- Потом — те же проверки, что при входе в игру (L.ApplyDefaults).
function L.ApplyProfile(db, data)
    if type(data) ~= "table" then return false end
    for _, k in ipairs(L.ProfileKeys()) do
        if data[k] ~= nil then
            db[k] = DeepCopy(data[k])
        elseif L.DEFAULTS[k] ~= nil then
            db[k] = DeepCopy(L.DEFAULTS[k])
        else
            db[k] = nil
        end
    end
    db.buttonOffsetsCentered = true -- сдвиги в профиле уже от середины (профили появились после 0.23.7)
    L.CopyButtonMinCombo(db, data) -- профиль до 1.0.0: кнопка — с числа поинтов засечки, как было
    -- профиль до 1.1.0: сдвиг Kick там — от кастбара на месте игры; пересчитать, как при входе (L.MigrateKickButtonBar)
    if data.kickButtonBar == nil and data.kickButtonY ~= nil then db.kickButtonBar = nil end
    -- профиль до 2.17.0: галочка рамки — как при входе (L.ApplyDefaults переносит её в стиль)
    for _, p in ipairs(L.BAR_FRAME_PREFIXES) do
        if data[p .. "BorderStyle"] == nil and data[p .. "Border"] == true then
            db[p .. "Border"], db[p .. "BorderStyle"] = true, nil
        end
    end
    -- профиль до 2.0.0: «Ускользание» и зелье — как при входе (L.MigrateSaves)
    for _, key in ipairs({ "evasion", "potion" }) do
        if data[key .. "Enabled"] == nil and data[key .. "Button"] ~= nil then db[key .. "Enabled"] = nil end
    end
    L.ApplyDefaults(db)
    return true
end

-- 0.24.5: «Сбросить все настройки» — пустой аддон (просьба пользователя): всё, что входит в профиль, —
-- по умолчанию, но каждая галочка выключена (строки «Расположения», приёмы, свечения, звуки, подсветки, кнопки),
-- текст у полос — «нет». Уточнения «только в бою» сами ничего не показывают — остаются по умолчанию.
-- Не входит в профиль — не трогается: «Дополнительно», «Расходники», язык, «Включить аддон», окно, профили.
L.BLANK_KEEP_SUFFIXES = { "OverlayCombat", "CombatOnly" }
L.BLANK_VALUES = { energyText = "none", playerHealthText = "none" }

function L.BlankSettings(db)
    for _, k in ipairs(L.ProfileKeys()) do
        local v = L.BLANK_VALUES[k]
        if v == nil then v = L.DEFAULTS[k] end
        if v == true then
            local keep = false
            for _, suffix in ipairs(L.BLANK_KEEP_SUFFIXES) do
                if k:sub(-#suffix) == suffix then keep = true end
            end
            if not keep then v = false end
        end
        db[k] = DeepCopy(v)
    end
    db.layout = L.DefaultLayout()
    db.buttonOffsetsCentered = true
    L.ApplyDefaults(db)
    return db
end

---------------------------------------------------------------------------
-- 0.25.0: окно выбора профиля при первом запуске. db.presetPending = true — окно ещё не закрыли
-- (ставится, когда файла настроек не было); выбор или пропуск снимает его.
---------------------------------------------------------------------------
L.PRESET_BLANK = "__blank__" -- «С нуля»: пустой аддон (L.BlankSettings); ключ не из встроенных профилей
L.PRESET_PLATE_KEYS = { "plateWidth", "plateHeight", "plateCastHeight", "plateNameHeight" }

-- Первый запуск: настроек ещё нет.
-- 2.13.0: или остались только резервная копия от /gz firstrun (L.StashForFirstRun).
L.FIRST_RUN_BACKUP = "firstRunBackup"
function L.IsFirstRun(saved)
    if type(saved) ~= "table" then return true end
    for k in pairs(saved) do
        if k ~= L.FIRST_RUN_BACKUP then return false end
    end
    return true
end

-- 2.18.0: на персонаже не-разбойнике — одно сообщение в чат за всё время на каждом персонаже (по GUID).
-- true — пора показать (и отметка уже поставлена). Отметки — в db.nonRogueNoticed, не в профиле.
function L.NonRogueNoticeDue(db, guid)
    if type(db) ~= "table" or type(guid) ~= "string" or guid == "" then return false end
    if type(db.nonRogueNoticed) ~= "table" then db.nonRogueNoticed = {} end
    if db.nonRogueNoticed[guid] then return false end
    db.nonRogueNoticed[guid] = true
    return true
end

-- 2.16.0: настройки после переименования Rock'nRogue → Gazeline: свои, а если их нет — старые (RocknRogueDB).
function L.AdoptLegacyDB(current, legacy)
    if type(current) == "table" then return current end
    if type(legacy) == "table" then return legacy end
    return current
end

-- 2.13.0: /gz firstrun — «как у нового игрока»: все настройки и свои профили — в резервную копию внутри
-- настроек, остальное стирается (таблица та же: на неё ссылается и ns.db). Копия уже есть (повторный
-- firstrun) — остаётся прежняя, иначе первый запуск затёр бы настоящие настройки.
function L.StashForFirstRun(db)
    if type(db) ~= "table" then return nil end
    local backup = db[L.FIRST_RUN_BACKUP]
    if type(backup) ~= "table" then
        backup = {}
        for k, v in pairs(db) do backup[k] = DeepCopy(v) end
    end
    for k in pairs(db) do db[k] = nil end
    db[L.FIRST_RUN_BACKUP] = backup
    return db
end

-- 2.13.0: /gz restore — вернуть настройки из копии. false — копии нет.
function L.RestoreFromBackup(db)
    if type(db) ~= "table" or type(db[L.FIRST_RUN_BACKUP]) ~= "table" then return false end
    local backup = db[L.FIRST_RUN_BACKUP]
    for k in pairs(db) do db[k] = nil end
    for k, v in pairs(backup) do
        if k ~= L.FIRST_RUN_BACKUP then db[k] = DeepCopy(v) end
    end
    return true
end

-- Строки окна: встроенные — как в списке профилей, в конце «С нуля» (название даёт окно).
function L.PresetList(stock, lang)
    local list = {}
    for _, e in ipairs(L.ProfileList({}, stock, lang)) do
        list[#list + 1] = { key = e.name, title = e.title }
    end
    list[#list + 1] = { key = L.PRESET_BLANK, blank = true }
    return list
end

-- Настройки, по которым рисуется пример профиля: по умолчанию + профиль (или пустой); замеры полоски врага —
-- из текущих настроек, чтобы пример был в масштабе игры. nil — нет такого профиля.
function L.PresetSettings(key, stock, base)
    local db = L.ApplyDefaults({})
    for _, k in ipairs(L.PRESET_PLATE_KEYS) do
        if base and base[k] ~= nil then db[k] = base[k] end
    end
    if key == L.PRESET_BLANK then
        L.BlankSettings(db)
    elseif type(stock) == "table" and type(stock[key]) == "table" then
        L.ApplyProfile(db, stock[key])
    else
        return nil
    end
    return db
end

-- Применить выбранную строку окна к настройкам.
function L.ApplyPreset(db, key, stock)
    if key == L.PRESET_BLANK then
        L.BlankSettings(db)
        return true
    end
    if type(stock) ~= "table" or type(stock[key]) ~= "table" then return false end
    return L.ApplyProfile(db, stock[key])
end

-- Имя профиля без пробелов по краям; nil — пустое или слишком длинное.
function L.ProfileName(text)
    if type(text) ~= "string" then return nil end
    local name = text:match("^%s*(.-)%s*$")
    if name == "" or #name > L.PROFILE_NAME_MAX * 2 then return nil end -- *2: кириллица — 2 байта на букву
    return name
end

-- Список для окна: встроенные и свои, свой с тем же именем заменяет встроенный; по алфавиту, встроенные — первыми.
-- title — что показать (встроенные — на языке lang), name — ключ для загрузки и удаления.
function L.ProfileList(own, stock, lang)
    local list, seen = {}, {}
    for name, p in pairs(own or {}) do
        if type(name) == "string" and type(p) == "table" and type(p.data) == "table" then
            list[#list + 1] = { name = name, title = name, stock = false, time = p.time }
            seen[name] = true
        end
    end
    for name, data in pairs(stock or {}) do
        if type(name) == "string" and type(data) == "table" and not seen[name] then
            list[#list + 1] = { name = name, title = L.ProfileTitle(name, true, lang), stock = true }
        end
    end
    -- 0.24.5: встроенные — в обратном порядке (просьба пользователя), свои — по алфавиту
    -- 2.0.1: встроенные из L.STOCK_PROFILE_ORDER — в его порядке, раньше остальных
    local pos = {}
    for i, name in ipairs(L.STOCK_PROFILE_ORDER or {}) do pos[name] = i end
    table.sort(list, function(a, b)
        if a.stock ~= b.stock then return a.stock end
        if a.stock then
            local pa, pb = pos[a.name], pos[b.name]
            if pa and pb then return pa < pb end
            if pa or pb then return pa ~= nil end
        end
        local ta, tb = a.title:lower(), b.title:lower()
        if ta ~= tb then
            if a.stock then return ta > tb end
            return ta < tb
        end
        return a.name < b.name
    end)
    return list
end

-- Данные профиля по имени: свой, иначе встроенный.
function L.FindProfile(own, stock, name)
    local p = own and own[name]
    if type(p) == "table" and type(p.data) == "table" then return p.data, false end
    local s = stock and stock[name]
    if type(s) == "table" then return s, true end
    return nil
end

-- Свои профили: только записи { data = таблица }.
function L.SanitizeProfiles(profiles)
    if type(profiles) ~= "table" then return {} end
    for name, p in pairs(profiles) do
        if type(name) ~= "string" or type(p) ~= "table" or type(p.data) ~= "table" then profiles[name] = nil end
    end
    return profiles
end

---------------------------------------------------------------------------
-- Ошибки (0.23.8): ошибка в частом обработчике не должна сыпаться окнами по нескольку раз в секунду —
-- её ловят, запоминают в журнал (файл настроек и /gz debug) и продолжают.
---------------------------------------------------------------------------
L.ERROR_LOG_MAX = 20

-- Добавить ошибку в журнал: одинаковые — счётчиком, новые — в конец, старые вытесняются. Возвращает запись.
function L.AddErrorLog(log, msg, time)
    msg = tostring(msg)
    for _, e in ipairs(log) do
        if e.msg == msg then
            e.count = (tonumber(e.count) or 0) + 1
            e.time = time
            return e
        end
    end
    while #log >= L.ERROR_LOG_MAX do table.remove(log, 1) end
    local e = { msg = msg, count = 1, time = time }
    log[#log + 1] = e
    return e
end

-- Игра запретила трогать части неймплейта (замер скрытых областей, «порча» защищённого кода):
-- двигать кастбар и имя врага в этой сессии больше нельзя.
L.platePartsBlocked = false
function L.IsPlateBlockError(err)
    local s = string.lower(tostring(err or ""))
    return s:find("restricted", 1, true) ~= nil or s:find("taint", 1, true) ~= nil
        or s:find("forbidden", 1, true) ~= nil or s:find("secret", 1, true) ~= nil
end

return L
