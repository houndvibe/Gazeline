-- Запуск: lua tests/test_logic.lua (из корня проекта, Lua 5.1+)
local ns = {}
local chunk = assert(loadfile("Gazeline/Logic.lua"))
chunk("Gazeline", ns)
local L = ns.Logic

local failures, count = 0, 0
local function check(name, cond)
    count = count + 1
    if not cond then
        failures = failures + 1
        print("FAIL: " .. name)
    end
end

-- ExtractEnergyCost
check("cost single energy", L.ExtractEnergyCost({ { type = 3, cost = 45 } }, 3) == 45)
check("cost picks energy entry", L.ExtractEnergyCost({ { type = 0, cost = 10 }, { type = 3, cost = 35 } }, 3) == 35)
check("cost nil table", L.ExtractEnergyCost(nil, 3) == nil)
check("cost no energy entry", L.ExtractEnergyCost({ { type = 0, cost = 10 } }, 3) == nil)

-- secret value simulation
local secret = setmetatable({}, { __tostring = function() return "secret" end })
_G.issecretvalue = function(v) return v == secret end
check("cost secret ignored", L.ExtractEnergyCost({ { type = 3, cost = secret } }, 3) == nil)
check("Usable secret false", L.Usable(secret) == false)
check("Usable number true", L.Usable(5) == true)
check("ComboReached secret false", L.ComboReached(4, secret) == false)
_G.issecretvalue = nil

-- MarkerOffset
check("offset normal", L.MarkerOffset(200, 45, 100) == 90)
check("offset zero width", L.MarkerOffset(0, 45, 100) == 0)
check("offset clamp high", L.MarkerOffset(200, 150, 100) == 200)
check("offset zero max", L.MarkerOffset(200, 45, 0) == 0)
check("offset nil width", L.MarkerOffset(nil, 45, 100) == 0)

-- AffordableFromUsable
check("usable -> true", L.AffordableFromUsable(true, false) == true)
check("no power -> false", L.AffordableFromUsable(false, true) == false)
check("unusable other reason -> nil", L.AffordableFromUsable(false, false) == nil)
check("missing values -> nil", L.AffordableFromUsable(nil, nil) == nil)

-- EdgeTrigger
check("edge false->true", L.EdgeTrigger(false, true) == true)
check("edge nil->true (first look)", L.EdgeTrigger(nil, true) == false)
check("edge true->true", L.EdgeTrigger(true, true) == false)
check("edge true->false", L.EdgeTrigger(true, false) == false)
check("edge false->nil", L.EdgeTrigger(false, nil) == false)

-- ComboReached
check("combo 4->5", L.ComboReached(4, 5) == true)
check("combo 3->5", L.ComboReached(3, 5) == true)
check("combo 5->5 no repeat", L.ComboReached(5, 5) == false)
check("combo nil->5 (new target)", L.ComboReached(nil, 5) == false)
check("combo 2->3", L.ComboReached(2, 3) == false)

-- Sounds
check("cycle forward", L.CycleSound(3175, 1) == 8959)
check("cycle back wraps", L.CycleSound(3175, -1) == L.SOUNDS[#L.SOUNDS].id)
check("cycle forward wraps", L.CycleSound(L.SOUNDS[#L.SOUNDS].id, 1) == 3175)
do -- 0.19.6: звуков 20, номера и названия не повторяются, старые на своих местах
    local ids, names, dup = {}, {}, false
    for _, snd in ipairs(L.SOUNDS) do
        if ids[snd.id] or names[snd.name] then dup = true end
        ids[snd.id], names[snd.name] = true, true
    end
    check("sounds: 20 unique", #L.SOUNDS == 20 and not dup)
    check("sounds: old ones kept", L.SOUNDS[1].id == 3175 and L.SOUNDS[6].id == 12889 and L.ResolveSound(278769) == 278769)
end
check("cycle unknown starts at first", L.CycleSound(999, 1) == 8959)
check("resolve unknown", L.ResolveSound(999, 23287) == 23287)
check("sound name", L.SoundName(23287) == "Срабатывание эффекта")

-- ApplyDefaults
local d = L.ApplyDefaults(nil)
for k, v in pairs(L.DEFAULTS) do
    check("defaults " .. k, d[k] == v)
end
check("version set", d.version == L.DB_VERSION)
check("clamp energyHeight", L.ApplyDefaults({ version = 2, energyHeight = 99 }).energyHeight == 28)
check("clamp element offsets", L.ApplyDefaults({ version = 2, energyOffset = -99, comboOffset = 99 }).energyOffset == -20
    and L.ApplyDefaults({ version = 2, comboOffset = 99 }).comboOffset == 40)
do
    local m = L.ApplyDefaults({ version = 2, offset = 5, comboY = 0, layout = { "combo", "health", "energy", "enemy" } })
    check("offset migrates to nearest above", m.energyOffset == 5 and m.healthOffset == 3 and m.comboOffset == 3
        and m.offset == nil and m.comboY == nil)
    m = L.ApplyDefaults({ version = 2, offset = 5, comboY = -4, layout = { "energy", "enemy", "health", "combo" } })
    check("offset migrates per side, comboY below", m.energyOffset == 5 and m.healthOffset == 5 and m.comboOffset == 7)
    m = L.ApplyDefaults({ version = 2, offset = 1, comboY = 6, layout = { "combo", "energy", "enemy", "health" } })
    check("comboY above adds", m.comboOffset == 9 and m.energyOffset == 1 and m.healthOffset == 1)
    m = L.ApplyDefaults({ version = 2, offset = 4, showEnergy = false, layout = { "combo", "health", "energy", "enemy" } })
    check("hidden nearest: next shown gets the offset", m.healthOffset == 4 and m.energyOffset == 4 and m.comboOffset == 3)
    m = L.ApplyDefaults({ version = 2, energyOffset = 7, offset = 1 })
    check("no second migration", m.energyOffset == 7 and m.offset == nil)
end
check("clamp scale", L.ApplyDefaults({ version = 2, comboScale = 500 }).comboScale == 150)
-- 0.19.4: цвет отметки цены у каждого приёма
do
    local lit, dim = L.MarkerColors("ff0000")
    check("marker lit = chosen color", lit[1] == 1 and lit[2] == 0 and lit[3] == 0 and lit[4] == 1)
    check("marker dim = half as bright", dim[1] == 0.5 and dim[2] == 0 and dim[4] == L.MARKER_DIM_ALPHA)
    local l2 = L.MarkerColors("zz", "00ff00")
    check("marker color fallback", l2[1] == 0 and l2[2] == 1)
    local m = L.ApplyDefaults({ version = 2, kickLineColor = "nope", ssLineColor = "AABBCC" })
    check("line colors validated", m.kickLineColor == "ff4040" and m.ssLineColor == "aabbcc" and m.evisLineColor == "ff7319")
    -- по умолчанию — прежние горящие цвета
    local function near(a, b) return math.abs(a - b) < 0.01 end
    local ss = L.MarkerColors(L.DEFAULTS.ssLineColor)
    local kick = L.MarkerColors(L.DEFAULTS.kickLineColor)
    local rip = L.MarkerColors(L.DEFAULTS.riposteLineColor)
    check("default line colors match old ones", near(ss[1], 0.75) and near(ss[2], 0.3) and near(kick[2], 0.25)
        and near(rip[2], 0.85) and near(rip[3], 0.3))
end
-- 0.19.5: подсказки предпросмотра — у каждой части в порядке есть заголовок и текст, лишних нет
do
    local ok, seen, n = true, {}, 0
    for _, key in ipairs(L.PREVIEW_TIP_ORDER) do
        local tip = L.PREVIEW_TIPS[key]
        if not (tip and type(tip[1]) == "string" and type(tip[2]) == "string" and #tip[2] > 0) or seen[key] then ok = false end
        seen[key] = true
    end
    for key in pairs(L.PREVIEW_TIPS) do n = n + 1; if not seen[key] then ok = false end end
    local specTips = 0 -- 1.8.0: у приёма «только кнопка» — одна подсказка (кнопка)
    for _, sk in ipairs(L.SPEC_SKILLS) do specTips = specTips + (sk.buttonOnly and 1 or 2) end
    check("preview tips cover order", ok and n == #L.PREVIEW_TIP_ORDER and n == 34 + specTips) -- 2.15.0: + камень здоровья
    -- узкие черты проверяются раньше полос, под которыми лежат
    local pos = {}
    for i, key in ipairs(L.PREVIEW_TIP_ORDER) do pos[key] = i end
    check("preview tips: markers before energy", pos.ss < pos.energy and pos.kick < pos.energy
        and pos.dmg < pos.enemy)
    check("preview tips: buttons before cast and health", pos.kickBtn < pos.cast and pos.evasionBtn < pos.health
        and pos.potionBtn < pos.health and pos.vanishBtn < pos.health and pos.sprintBtn < pos.health)
end
check("clamp comboX high", L.ApplyDefaults({ version = 2, comboX = 200 }).comboX == 80)
check("keep negative comboX", L.ApplyDefaults({ version = 2, comboX = -15 }).comboX == -15)
check("v2 settings get new keys", L.ApplyDefaults({ version = 2, comboScale = 70 }).comboX == 0)
check("keep false",L.ApplyDefaults({ version = 2, enabled = false }).enabled == false)
check("keep sound off", L.ApplyDefaults({ version = 2, energySound = false }).energySound == false)
check("wrong type replaced", L.ApplyDefaults({ version = 2, comboScale = "big" }).comboScale == L.DEFAULTS.comboScale)
check("bad sound id fixed", L.ApplyDefaults({ version = 2, comboSoundId = 1 }).comboSoundId == L.DEFAULTS.comboSoundId)
local old = L.ApplyDefaults({ energyHeight = 4, comboSize = 8, enabled = false })
check("migrate v1 height", old.energyHeight == 8)
check("migrate v1 drop comboSize", old.comboSize == nil)
check("migrate v1 keep enabled", old.enabled == false)
check("v2 height kept", L.ApplyDefaults({ version = 2, energyHeight = 5 }).energyHeight == 5)
check("evisMinCombo default 5", d.evisMinCombo == 5)
check("evisSound default off", d.evisSound == false)
check("clamp evisMinCombo", L.ApplyDefaults({ version = 2, evisMinCombo = 9 }).evisMinCombo == 5)

-- Eviscerate: description parsing
local ru = "Завершающий удар, наносящий урон в зависимости от длины серии:\n"
    .. "1 прием: 224-332 ед. урона\n2 приема: 394-502 ед. урона\n3 приема: 564-672 ед. урона\n"
    .. "4 приема: 734-842 ед. урона\n5 приемов: 904-1012 ед. урона."
local r = L.ParseEvisDescription(ru)
check("parse ru 5 ranges", r and #r == 5)
check("parse ru 1cp", r and r[1][1] == 224 and r[1][2] == 332)
check("parse ru 5cp", r and r[5][1] == 904 and r[5][2] == 1012)
local en = "Finishing move that causes damage per combo point, increased by Attack Power:\n"
    .. "   1 point  : 224–332 damage\n   2 points: 394–502 damage\n   3 points: 564–672 damage\n"
    .. "   4 points: 734–842 damage\n   5 points: 1,104–1,212 damage"
local e = L.ParseEvisDescription(en)
check("parse en dash + thousands comma", e and e[5][1] == 1104 and e[5][2] == 1212)
local nb = "1: 224-332\n2: 394-502\n3: 564-672\n4: 734-842\n5: 1\194\160104-1\194\160212"
local n5 = L.ParseEvisDescription(nb)
check("parse nbsp thousands", n5 and n5[5][1] == 1104 and n5[5][2] == 1212)
check("parse too few ranges", L.ParseEvisDescription("1 point: 5-10 damage") == nil)
check("parse empty", L.ParseEvisDescription("") == nil)
check("parse nil", L.ParseEvisDescription(nil) == nil)
_G.issecretvalue = function(v) return v == "SECRET_TEXT" end
check("parse secret text", L.ParseEvisDescription("SECRET_TEXT") == nil)
_G.issecretvalue = nil

-- Eviscerate: table + damage
local t = L.EvisRangesFromTable(31016)
check("table r9 1cp", t[1][1] == 224 and t[1][2] == 332)
check("table r9 5cp", t[5][1] == 904 and t[5][2] == 1012)
check("table r1 5cp", L.EvisRangesFromTable(2098)[5][1] == 26)
check("table unknown id uses top rank", L.EvisRangesFromTable(1)[5][2] == 1012)
check("damage 5cp no AP", L.EvisDamage(t, 5, 0) == 958)
check("damage 5cp 1000 AP", L.EvisDamage(t, 5, 1000, 0.03) == 1108)
check("damage 0cp nil", L.EvisDamage(t, 0, 1000) == nil)
check("damage nil ranges", L.EvisDamage(nil, 3, 0) == nil)
check("damage clamps 6cp", L.EvisDamage(t, 6, 0) == 958)
check("damage secret AP ignored", (function()
    _G.issecretvalue = function(v) return v == secret end
    local res = L.EvisDamage(t, 1, secret)
    _G.issecretvalue = nil
    return res == 278
end)())
check("format", L.FormatDamage(958) == "~958")

-- 0.4: выбор приёмов, окно, кнопка у миникарты
check("ss monitored by default", d.ssEnabled == true)
check("evis monitored by default", d.evisEnabled == true)
check("minimap button shown by default", d.minimapHide == false)
check("minimap angle default", d.minimapAngle == 225)
check("v3 settings get skill keys", L.ApplyDefaults({ version = 2, evisMarker = false }).evisEnabled == true)
check("keep skill off", L.ApplyDefaults({ version = 2, ssEnabled = false }).ssEnabled == false)
check("clamp angle", L.ApplyDefaults({ version = 2, minimapAngle = 400 }).minimapAngle == 360)
check("window pos kept", (function()
    local w = L.ApplyDefaults({ version = 2, window = { "TOPLEFT", "BOTTOMLEFT", 10, 20 } }).window
    return w and w[1] == "TOPLEFT" and w[4] == 20
end)())
check("bad window pos dropped", L.ApplyDefaults({ version = 2, window = { "TOPLEFT", 5 } }).window == nil)
check("window pos string dropped", L.ApplyDefaults({ version = 2, window = "x" }).window == nil)
check("bad tab reset", L.ApplyDefaults({ version = 2, lastTab = 99 }).lastTab == 1)

local function skillOrder() local o = {} for _, sk in ipairs(L.SKILLS) do o[#o + 1] = sk.key end return table.concat(o, ",") end
-- 1.6.0: карточки — по разделам (общие, потом «Бой»); L.SKILL_KEYS — порядок цвета полосы (Kick сверху), те же приёмы
-- 1.7.0: приёмы из незаметности и Ослепление — в конце «Общих»
check("skills list", skillOrder() == "ss,backstab,evis,kidney,rupture,snd,expose,gouge,kick,garrote,ambush,cheapshot,sap,blind,shank,riposte,bladeflurry,adrenaline,mutilate,coldblood,hemorrhage,ghostly,deathmark,premeditation,preparation")
check("skill keys: same skills, kick on top", (function()
    local a, b = {}, {}
    for _, sk in ipairs(L.SKILLS) do a[#a + 1] = sk.key end
    for _, k in ipairs(L.SKILL_KEYS) do b[#b + 1] = k end
    table.sort(a); table.sort(b)
    return table.concat(a, ",") == table.concat(b, ",") and L.SKILL_KEYS[#L.SKILL_KEYS] == "kick"
end)())
check("skill groups", (function()
    local known = {}
    for _, g in ipairs(L.SKILL_GROUPS) do known[g.key] = true end
    for _, sk in ipairs(L.SKILLS) do if not known[sk.group] then return false end end
    local last = 0
    for _, sk in ipairs(L.SKILLS) do -- карточки идут разделами, по порядку L.SKILL_GROUPS
        local gi
        for i, g in ipairs(L.SKILL_GROUPS) do if g.key == sk.group then gi = i end end
        if gi < last then return false end
        last = gi
    end
    return L.SKILL_GROUPS[1].open == true and L.SKILL_GROUPS[2].open == true and not L.SKILL_GROUPS[3].open
        and not L.SKILL_GROUPS[4].open and L.SKILL_GROUPS[2].name == "Бой"
end)())
local tabs = L.TABS
check("tabs count", #tabs == 35) -- 2.0.0: + «Сэйвы» и 4 сэйва; 2.15.0: + камень здоровья
check("tab general always", L.TabVisible(tabs[1], { ssEnabled = false }) == true)
check("tab ss visible", L.TabVisible(tabs[5], { ssEnabled = true }) == true)
check("tab ss hidden", L.TabVisible(tabs[5], { ssEnabled = false }) == false)
check("tab evis hidden", L.TabVisible(tabs[6], { evisEnabled = false }) == false)
check("resolve tab visible", L.ResolveTab(6, { ssEnabled = true, evisEnabled = true }) == 6)
check("resolve hidden tab -> skills", L.ResolveTab(6, { ssEnabled = true, evisEnabled = false }) == L.SKILLS_TAB)
check("resolve bad tab -> 1", L.ResolveTab(42, {}) == 1)
check("resolve nil tab -> 1", L.ResolveTab(nil, {}) == 1)
check("tab for skill", L.TabForSkill("evis") == 6 and L.TabForSkill("ss") == 5)
-- 0.15: вкладки приёмов — значками сбоку, внизу только 5
local function same(a, b) return table.concat(a, ",") == table.concat(b, ",") end
-- 2.0.0: «Дополнительно» и «Расходники» убраны
check("bottom tabs", same(L.TabsOnEdge(false), { 1, 2, 3, 4, 30 }))
-- 1.6.0: значки справа — в порядке L.SKILLS (по разделам)
-- 1.7.0: страницы 18–22 (Гаррота … Ослепление) — значками после Kick, перед «Боем»
-- 1.8.0: Шквал клинков (23) и Выброс адреналина (24) — в конце «Боя»
-- 1.9.0: Расправа (25) и Хладнокровие (26) — «Ликвидация», после «Боя»
-- 1.10.0: «Скрытность» — в конце. 2.0.0: номера после двух убранных вкладок сдвинулись
check("side tabs", same(L.TabsOnEdge(true), { 5, 15, 6, 11, 12, 13, 14, 10, 9, 16, 17, 18, 19, 20, 7, 8, 21, 22, 23, 24,
    25, 26, 27, 28, 29, 31, 32, 33, 34, 35 }))
check("skill side tabs have icons", (function()
    for _, i in ipairs(L.TabsOnEdge(true)) do
        local t = L.TABS[i]
        local ids = (type(t.iconIds) == "table" and #t.iconIds > 0) or t.iconItemSave ~= nil
        if not t.bottom and not (t.requires and ids and type(t.icon) == "number") then return false end
    end
    return true
end)())
-- 2.0.0: вкладок «Дополнительно» и «Расходники» нет
check("no effects/consume tabs", L.TabIndex("effects") == nil and L.TabIndex("consume") == nil and L.TabIndex("nope") == nil)
-- столбик справа: сколько значков влезает и прокрутка
-- 2.0.1: значки сэйвов — внизу правого края, приёмам остаётся место над ними
check("side saves height", L.SideSavesHeight(0) == 0 and L.SideSavesHeight(nil) == 0 and L.SideSavesHeight(2) == 2 * 38 + 12
    and select(1, L.SideTabCaps(680 - L.SideSavesHeight(4))) == 11)
local plain, scrolled = L.SideTabCaps(680)
check("side caps for 680", plain == 16 and scrolled == 15)
check("side window: fits", (function()
    local f, l, a, o = L.SideTabWindow(10, 16, 15, 3)
    return f == 1 and l == 10 and a == false and o == 0
end)())
check("side window: scrolls and clamps", (function()
    local f, l, a, o = L.SideTabWindow(25, 16, 15, 99)
    local f2, l2, _, o2 = L.SideTabWindow(25, 16, 15, -4)
    return f == 11 and l == 25 and a == true and o == 10 and f2 == 1 and l2 == 15 and o2 == 0
end)())
check("side window: reveals selected", (function()
    local f, l, _, o = L.SideTabWindow(25, 16, 15, 0, 20)
    local f2, l2, _, o2 = L.SideTabWindow(25, 16, 15, 10, 3)
    local f3, _, _, o3 = L.SideTabWindow(25, 16, 15, 4, 10) -- уже видна — сдвиг не меняется
    return f == 6 and l == 20 and o == 5 and f2 == 3 and l2 == 17 and o2 == 2 and f3 == 5 and o3 == 4
end)())
check("every skill has a side tab", (function()
    for _, sk in ipairs(L.SKILLS) do
        local i = L.TabForSkill(sk.key)
        if not (i and L.TABS[i].side and L.TABS[i].requires == sk.enabledKey) then return false end
    end
    return true
end)())
-- 2.0.0: на странице приёма (значок справа) ни одна нижняя вкладка не горит — «Приёмы» вводили в заблуждение
check("bottom highlight", L.BottomTabFor(6) == nil and L.BottomTabFor(8) == nil and L.BottomTabFor(L.TabIndex("kick")) == nil
    and L.BottomTabFor(2) == 2 and L.BottomTabFor(L.SKILLS_TAB) == L.SKILLS_TAB and L.BottomTabFor(42) == 42)

local function near(a, b) return math.abs(a - b) < 1e-6 end
local x, y = L.MinimapOffset(0, 80)
check("minimap 0 deg right", near(x, 80) and near(y, 0))
x, y = L.MinimapOffset(90, 80)
check("minimap 90 deg top", near(x, 0) and near(y, 80))
x, y = L.MinimapOffset(225, 100)
check("minimap 225 deg bottom-left", x < 0 and y < 0 and near(x, y))
check("angle right", near(L.AngleFromOffset(10, 0), 0))
check("angle top", near(L.AngleFromOffset(0, 5), 90))
check("angle bottom-left", near(L.AngleFromOffset(-3, -3), 225))
check("angle bottom", near(L.AngleFromOffset(0, -1), 270))
check("angle zero vector", L.AngleFromOffset(0, 0) == 0)

-- 0.4.1: высота, выравнивание, вид отметок
check("energyHeight up to 28", L.ApplyDefaults({ version = 2, energyHeight = 28 }).energyHeight == 28)
check("energyHeight clamp 40", L.ApplyDefaults({ version = 2, energyHeight = 40 }).energyHeight == 28)
check("align default center", d.comboAlign == "center")
check("align kept", L.ApplyDefaults({ version = 2, comboAlign = "right" }).comboAlign == "right")
check("align bad fixed", L.ApplyDefaults({ version = 2, comboAlign = "up" }).comboAlign == "center")
check("align point left top", L.AlignPoint("BOTTOM", "left") == "BOTTOMLEFT")
check("align point right", L.AlignPoint("TOP", "right") == "TOPRIGHT")
check("align point center", L.AlignPoint("TOP", "center") == "TOP")
check("align point unknown -> center", L.AlignPoint("TOP", nil) == "TOP")
check("style default pip", d.ssMarkerStyle == "pip" and d.evisMarkerStyle == "pip")
check("style bad fixed", L.ApplyDefaults({ version = 2, evisMarkerStyle = "x" }).evisMarkerStyle == "pip")
check("style kept", L.ApplyDefaults({ version = 2, ssMarkerStyle = "line" }).ssMarkerStyle == "line")
check("style lookup", L.MarkerStyle("tick").atlas ~= nil and L.MarkerStyle("line").atlas == nil)
check("style lookup unknown -> default", L.MarkerStyle("zzz").key == "pip")
check("styles have names", (function()
    for _, st in ipairs(L.MARKER_STYLES) do
        if type(st.name) ~= "string" or type(st.width) ~= "number" or type(st.extend) ~= "number" then return false end
    end
    return #L.MARKER_STYLES >= 5
end)())

check("glow width default", d.ssGlowWidth == 10 and d.evisGlowWidth == 10)
check("glow width clamp", L.ApplyDefaults({ version = 2, ssGlowWidth = 99 }).ssGlowWidth == 24)
check("glow width clamp low", L.ApplyDefaults({ version = 2, evisGlowWidth = 1 }).evisGlowWidth == 4)

-- 0.4.3: цвет и яркость свечения
check("glow color defaults", d.ssGlowColor == "bf4dff" and d.evisGlowColor == "ff7319")
check("glow bright default", d.ssGlowBright == 150 and d.evisGlowBright == 150)
check("glow bright clamp", L.ApplyDefaults({ version = 2, ssGlowBright = 999 }).ssGlowBright == 300)
check("bad color fixed", L.ApplyDefaults({ version = 2, ssGlowColor = "zzz" }).ssGlowColor == "bf4dff")
check("color lowercased", L.ApplyDefaults({ version = 2, evisGlowColor = "00FF80" }).evisGlowColor == "00ff80")
local hr, hg, hb = L.HexToRGB("ff8000")
check("hex to rgb", hr == 1 and math.abs(hg - 128 / 255) < 1e-9 and hb == 0)
check("hex bad", L.HexToRGB("#ff8000") == nil and L.HexToRGB(nil) == nil)
check("rgb to hex", L.RGBToHex(1, 0.5, 0) == "ff8000")
check("rgb to hex clamps", L.RGBToHex(2, -1, 0) == "ff0000")
check("hex roundtrip", L.RGBToHex(L.HexToRGB("bf4dff")) == "bf4dff")
local la = L.GlowLayerAlphas(150)
check("layers 150%", la[1] == 1 and math.abs(la[2] - 0.5) < 1e-9 and la[3] == 0)
la = L.GlowLayerAlphas(50)
check("layers 50%", la[1] == 0.5 and la[2] == 0 and la[3] == 0)
la = L.GlowLayerAlphas(300)
check("layers 300%", la[1] == 1 and la[2] == 1 and la[3] == 1)

local e0, p0 = L.PreviewState(0)
check("preview start", e0 == 0 and p0 == 0)
local e1, p1 = L.PreviewState(L.PREVIEW_STEP * 0.5)
check("preview half energy", near(e1, 50) and p1 == 0)
local e2, p2 = L.PreviewState(L.PREVIEW_STEP * 3.25)
check("preview step 3", near(e2, 25) and p2 == 3)
local _, p6 = L.PreviewState(L.PREVIEW_STEP * 6.1)
check("preview wraps", p6 == 0)

-- 0.6.1: предпросмотр по настоящей ширине полоски врага, подгонка вкладок
check("plate not measured by default", d.plateWidth == 0 and d.plateHeight == 0)
local pw, ph = L.PreviewBar({ plateWidth = 0, plateHeight = 0 })
check("preview bar default", pw == 150 and ph == 10)
pw, ph = L.PreviewBar({ plateWidth = 205, plateHeight = 12 })
check("preview bar measured", pw == 205 and ph == 12)
pw, ph = L.PreviewBar({ plateWidth = 5000, plateHeight = -3 })
check("preview bar junk ignored", pw == 150 and ph == 10)
check("plate size kept on load", L.ApplyDefaults({ version = 2, plateWidth = 205, plateHeight = 12 }).plateWidth == 205)
check("tab cap not needed", L.TabCap({ 50, 60, 70 }, 200) == nil)
check("tab cap trims widest", near(L.TabCap({ 50, 60, 100 }, 190), 80))
check("tab cap trims two", near(L.TabCap({ 50, 100, 100 }, 190), 70))
check("tab cap all equal", near(L.TabCap({ 100, 100 }, 150), 75))

-- 0.7: здоровье игрока в индикаторе
check("player health on by default", d.showPlayerHealth == true)
check("player health height default", d.playerHealthHeight == 6)
check("player health text default", d.playerHealthText == "percent")
check("player health height clamp", L.ApplyDefaults({ version = 2, playerHealthHeight = 99 }).playerHealthHeight == 28)
check("bad health text reset", L.ApplyDefaults({ version = 2, playerHealthText = "zzz" }).playerHealthText == "percent")
check("health texts", #L.HEALTH_TEXTS == 3 and L.FindHealthText("number") ~= nil and L.FindHealthText("x") == nil)
check("bars tab renamed", tabs[2].name == "Полосы")
-- 0.8: порядок элементов (список сверху вниз, полоска врага — разделитель)
local function same(a, b) return table.concat(a, ",") == table.concat(b, ",") end
check("default layout", same(d.layout, { "combo", "health", "energy", "name", "enemy", "cast" }))
check("layout is a copy", d.layout ~= L.DefaultLayout() and L.ApplyDefaults(nil).layout ~= d.layout)
check("old 'below' migrates", same(L.ApplyDefaults({ version = 2, below = true }).layout, { "name", "enemy", "cast", "energy", "health", "combo" }))
check("old 'below' removed", L.ApplyDefaults({ version = 2, below = true }).below == nil)
check("old above keeps default", same(L.ApplyDefaults({ version = 2, below = false }).layout, { "combo", "health", "energy", "name", "enemy", "cast" }))
check("valid layout kept", same(L.ApplyDefaults({ version = 2, layout = { "energy", "name", "enemy", "health", "cast", "combo" } }).layout,
    { "energy", "name", "enemy", "health", "cast", "combo" }))
check("old layout gets name and cast next to enemy", same(L.ApplyDefaults({ version = 2, layout = { "energy", "enemy", "health", "combo" } }).layout,
    { "energy", "name", "enemy", "cast", "health", "combo" }))
check("old layout with enemy on top", same(L.UpgradeLayout({ "enemy", "energy", "health", "combo" }), { "name", "enemy", "cast", "energy", "health", "combo" }))
check("upgrade keeps a valid list", (function() local t = L.DefaultLayout(); return L.UpgradeLayout(t) == t end)())
check("upgrade rejects half-new list", L.UpgradeLayout({ "energy", "name", "enemy", "health", "combo" }) == nil
    and L.UpgradeLayout({ "energy", "enemy", "combo" }) == nil and L.UpgradeLayout({ "energy", "enemy", "energy", "combo" }) == nil
    and L.UpgradeLayout("x") == nil)
check("layout missing item reset", same(L.ApplyDefaults({ version = 2, layout = { "energy", "enemy", "combo" } }).layout, { "combo", "health", "energy", "name", "enemy", "cast" }))
check("old 4-item list is not valid", L.ValidLayout({ "combo", "health", "energy", "enemy" }) == false)
check("layout duplicate reset", L.ValidLayout({ "energy", "energy", "enemy", "combo" }) == false)
check("layout unknown reset", L.ValidLayout({ "energy", "x", "enemy", "combo" }) == false)
local lay = { "combo", "health", "energy", "enemy" }
check("move down across enemy", same(L.MoveLayoutItem(lay, "energy", 4), { "combo", "health", "enemy", "energy" }))
check("move does not mutate", same(lay, { "combo", "health", "energy", "enemy" }))
check("move to top", same(L.MoveLayoutItem(lay, "energy", 1), { "energy", "combo", "health", "enemy" }))
check("move clamps", same(L.MoveLayoutItem(lay, "combo", 99), { "health", "energy", "enemy", "combo" }))
check("enemy not movable", same(L.MoveLayoutItem(lay, "enemy", 1), lay))
check("step down", same(L.StepLayoutItem(lay, "health", 1), { "combo", "energy", "health", "enemy" }))
check("step up at top stays", same(L.StepLayoutItem(lay, "combo", -1), lay))
local full = { showEnergy = true, showPlayerHealth = true, showCombo = true, energyHeight = 12, playerHealthHeight = 6,
    layout = { "combo", "health", "energy", "enemy" } }
-- 0.18.11: у каждого элемента свой отступ — от соседа ближе к полоске врага (или от неё самой)
full.energyOffset, full.healthOffset, full.comboOffset = 2, 3, 4
local st = L.HudStack(full, 17)
check("stack above nearest first", st.above[1].key == "energy" and st.above[1].y == 2 and st.above[1].h == 12)
check("stack health next", st.above[2].key == "health" and st.above[2].y == 17)
check("stack combo outermost", st.above[3].key == "combo" and st.above[3].y == 27 and st.above[3].h == 17)
check("stack heights", st.aboveH == 44 and st.belowH == 0 and #st.below == 0)
full.layout = { "energy", "enemy", "health", "combo" }
st = L.HudStack(full, 17)
check("user example above", #st.above == 1 and st.above[1].key == "energy" and st.above[1].y == 2)
check("user example below", st.below[1].key == "health" and st.below[1].y == 3 and st.below[2].key == "combo" and st.below[2].y == 13)
full.showPlayerHealth = false
st = L.HudStack(full, 17)
check("hidden item: next one keeps its own offset", #st.below == 1 and st.below[1].key == "combo" and st.below[1].y == 4 and st.belowH == 21)
full.comboOffset = -5
st = L.HudStack(full, 17)
check("negative offset overlaps", st.below[1].y == -5)
-- 0.19: кастбар и имя врага — элементы списка (если их двигает аддон)
do
    local db = { showEnergy = true, showPlayerHealth = false, showCombo = false, energyHeight = 8, playerHealthHeight = 6,
        moveEnemyCast = true, moveEnemyName = true, energyOffset = 2, castOffset = 3, nameOffset = 1,
        layout = { "combo", "health", "energy", "name", "enemy", "cast" } }
    local s = L.HudStack(db, 17)
    check("name nearest above", s.above[1].key == "name" and s.above[1].y == 1 and s.above[1].h == L.PLATE_NAME_H)
    check("energy above name", s.above[2].key == "energy" and s.above[2].y == 1 + L.PLATE_NAME_H + 2)
    check("cast below", #s.below == 1 and s.below[1].key == "cast" and s.below[1].y == 3 and s.below[1].h == L.PLATE_CAST_H)
    db.plateCastHeight, db.plateNameHeight = 20, 9
    s = L.HudStack(db, 17)
    check("measured plate heights used", s.below[1].h == 20 and s.above[1].h == 9 and s.above[2].y == 1 + 9 + 2)
    db.moveEnemyName, db.moveEnemyCast = false, false
    s = L.HudStack(db, 17)
    check("unmoved plate parts take no room", #s.below == 0 and s.above[1].key == "energy" and s.above[1].y == 2)
    check("plate items never combat-hidden", L.ItemShown({ moveEnemyCast = true }, "cast", false) == true)
    local c, n = L.PlateHeights({ plateCastHeight = 0, plateNameHeight = 500 })
    check("plate heights fallback", c == L.PLATE_CAST_H and n == L.PLATE_NAME_H)
    db.layout = { "energy", "enemy", "health", "combo" } -- старый список: имя и кастбар встают к полоске врага
    db.moveEnemyCast = true
    s = L.HudStack(db, 17)
    check("old list in stack: cast nearest below", s.below[1].key == "cast")
    local m = L.ApplyDefaults({ version = 2, offset = 5, layout = { "combo", "health", "energy", "enemy" } })
    check("offset migration skips plate items", m.energyOffset == 5 and m.castOffset == 2 and m.nameOffset == 2
        and m.moveEnemyCast == true and m.moveEnemyName == true)
    check("name align default center", m.nameAlign == "center" and L.ApplyDefaults({ version = 2, nameAlign = "x" }).nameAlign == "center"
        and L.ApplyDefaults({ version = 2, nameAlign = "right" }).nameAlign == "right")
    check("justify for align", L.JustifyFor("left") == "LEFT" and L.JustifyFor("center") == "CENTER"
        and L.JustifyFor("right") == "RIGHT" and L.JustifyFor(nil) == "CENTER")
    local pp = L.PreviewParts("energy")
    check("preview shows cast and name everywhere", pp.cast == true and pp.name == true and L.PreviewParts(nil).cast == true)
end
check("side of item", L.LayoutSide({ "energy", "enemy", "health", "combo" }, "energy") == "above"
    and L.LayoutSide({ "energy", "enemy", "health", "combo" }, "combo") == "below")
-- 0.9: «Только в бою» у каждого элемента
do
    local m = L.ApplyDefaults({ version = 2, combatOnly = true })
    check("combatOnly migrates to all three", m.energyCombatOnly == true and m.healthCombatOnly == true
        and m.comboCombatOnly == true and m.combatOnly == nil)
    m = L.ApplyDefaults({ version = 2, combatOnly = false })
    check("combatOnly off migrates off", m.energyCombatOnly == false and m.comboCombatOnly == false and m.combatOnly == nil)
    m = L.ApplyDefaults({ version = 2 })
    check("new per-element defaults off", m.energyCombatOnly == false and m.healthCombatOnly == false and m.comboCombatOnly == false)
    local c = { showEnergy = true, showPlayerHealth = true, showCombo = true, energyHeight = 12, playerHealthHeight = 6,
        healthCombatOnly = true, layout = { "combo", "health", "energy", "enemy" } }
    check("item shown in combat", L.ItemShown(c, "health", true) == true)
    check("combat-only item hidden out of combat", L.ItemShown(c, "health", false) == false)
    check("combat ignored when nil (preview)", L.ItemShown(c, "health", nil) == true)
    check("unchecked item never shown", L.ItemShown({ showEnergy = false }, "energy", true) == false)
    check("enemy is not an item", L.ItemShown(c, "enemy", true) == false)
    local o = L.HudStack(c, 17, false)
    check("out of combat stack closes gap", #o.above == 2 and o.above[2].key == "combo" and o.above[2].y == 17)
    o = L.HudStack(c, 17, true)
    check("in combat stack full", #o.above == 3 and o.above[2].key == "health")
end
-- 0.10: текст у полоски энергии
check("power text number", L.PowerText("number", 57, 100) == "57")
check("power text percent", L.PowerText("percent", 55, 110) == "50%")
check("power text none", L.PowerText("none", 57, 100) == nil)
check("power text percent zero max", L.PowerText("percent", 5, 0) == nil)
check("energyText default number", L.ApplyDefaults({ version = 2 }).energyText == "number")
check("energyText bad value fixed", L.ApplyDefaults({ version = 2, energyText = "huge" }).energyText == "number")
check("energyText keeps percent", L.ApplyDefaults({ version = 2, energyText = "percent" }).energyText == "percent")
-- 0.11: остановленный предпросмотр показывает всё сразу
check("still frame lights both markers", L.PREVIEW_STILL.energy >= L.FALLBACK_COST and L.PREVIEW_STILL.energy >= L.EVIS_FALLBACK_COST
    and L.PREVIEW_STILL.energy <= L.FALLBACK_MAX)
check("still frame full combo", L.PREVIEW_STILL.combo == L.MAX_COMBO)
check("still frame health green", L.PlayerHealthColor(L.PREVIEW_STILL.health) == L.COLORS.playerHealth)
check("live preview health in range", L.PreviewHealth(0) > 0.2 and L.PreviewHealth(3.5) <= 0.95 and L.PreviewHealth(10) >= 0.25)
check("previewPaused default off", L.ApplyDefaults({ version = 2 }).previewPaused == false)
-- 0.12: подсветки приёмов
do
    local d0 = L.ApplyDefaults({ version = 2 })
    check("overlay defaults on", d0.ssOverlay == true and d0.evisOverlay == true and d0.comboOverlay == true)
    check("overlay combat-only default", d0.ssOverlayCombat == true and d0.comboOverlayCombat == true)
    check("overlay default places", d0.ssOverlayPos == "sides" and d0.evisOverlayPos == "top" and d0.comboOverlayPos == "outside")
    check("overlay native sound off by default", d0.ssOverlaySound == false and d0.energySound == true)
    check("default textures exist", L.FindOverlayTexture(d0.ssOverlayTex) and L.FindOverlayTexture(d0.evisOverlayTex)
        and L.FindOverlayTexture(d0.comboOverlayTex))
    check("82 overlay textures, unique keys and files", (function()
        local keys, files, n = {}, {}, 0
        for _, t in ipairs(L.OVERLAY_TEXTURES) do
            if keys[t.key] or files[t.file] then return false end
            keys[t.key], files[t.file], n = true, true, n + 1
        end
        return n == 82
    end)())
    check("every texture has a shape and a class group", (function()
        local g = {}
        for _, c in ipairs(L.OVERLAY_CLASSES) do g[c.key] = true end
        for _, t in ipairs(L.OVERLAY_TEXTURES) do
            if not g[t.class] then return false end
            if t.shape ~= "tall" and t.shape ~= "wide" and t.shape ~= "square" then return false end
        end
        return true
    end)())
    check("every class group has images", (function()
        for _, c in ipairs(L.OVERLAY_CLASSES) do
            local n = 0
            for _, t in ipairs(L.OVERLAY_TEXTURES) do if t.class == c.key then n = n + 1 end end
            if n == 0 then return false end
        end
        return true
    end)())
    check("original owners", L.FindOverlayTexture("sudden_death").class == "warrior"
        and L.FindOverlayTexture("bandits_guile").class == "rogue" and L.FindOverlayTexture("hot_streak").class == "mage"
        and L.FindOverlayTexture("nightfall").class == "warlock" and L.FindOverlayTexture("genericarc_01").class == "generic"
        and L.OVERLAY_CLASSES[1].key == "rogue")
    check("known shapes from game files", L.FindOverlayTexture("hot_streak").shape == "tall"
        and L.FindOverlayTexture("shadow_of_death").shape == "wide"
        and L.FindOverlayTexture("spellactivationoverlay_0").shape == "square")
    check("native sound file id", L.OVERLAY_SOUND_FILE == 568016)
    local function tc(shape, part) return table.concat({ L.OverlayTexCoord(shape, part) }, ",") end
    check("tall on left: as is", tc("tall", "left") == "0,0,0,1,1,0,1,1")
    check("tall on right: mirrored", tc("tall", "right") == "1,0,1,1,0,0,0,1")
    check("wide on top: as is", tc("wide", "top") == "0,0,0,1,1,0,1,1")
    check("wide on bottom: flipped", tc("wide", "bottom") == "0,1,0,0,1,1,1,0")
    check("tall on top: turned clockwise", tc("tall", "top") == "0,1,1,1,0,0,1,0")
    check("wide on left: turned counter-clockwise", tc("wide", "left") == "1,0,0,0,1,1,0,1")
    check("square in center: as is", tc("square", "center") == "0,0,0,1,1,0,1,1")
    local bad = L.ApplyDefaults({ version = 2, ssOverlayTex = "nope", evisOverlayPos = "under", comboOverlaySize = 999, ssOverlayAlpha = 1 })
    check("bad overlay values fixed", bad.ssOverlayTex == "nightfall" and bad.evisOverlayPos == "top"
        and bad.comboOverlaySize == 200 and bad.ssOverlayAlpha == 20)
    local both = L.ApplyDefaults({ version = 2, evisSound = true, evisOverlaySound = true })
    check("both sounds on -> skill sound wins", both.evisSound == true and both.evisOverlaySound == false)
    local x = { energySound = true, ssOverlaySound = false }
    L.SetExclusiveSound(x, "ssOverlaySound", true)
    check("native sound turns skill sound off", x.ssOverlaySound == true and x.energySound == false)
    L.SetExclusiveSound(x, "energySound", true)
    check("skill sound turns native sound off", x.energySound == true and x.ssOverlaySound == false)
    L.SetExclusiveSound(x, "energySound", false)
    check("turning off leaves partner off", x.energySound == false and x.ssOverlaySound == false)
    local y = { comboSound = true }
    L.SetExclusiveSound(y, "comboOverlaySound", true)
    check("combo pair", y.comboSound == false and y.comboOverlaySound == true)
    local pt, rp, ox, oy, w, h, hf, vf = L.OverlayPart("rightOut", 1)
    check("right outside part", pt == "LEFT" and rp == "RIGHT" and math.abs(ox - 102.4) < 0.01 and math.abs(w - 102.4) < 0.01
        and math.abs(h - 204.8) < 0.01 and hf == true and vf == false)
    pt, rp, ox, oy, w, h, hf, vf = L.OverlayPart("bottom", 2)
    check("bottom part scaled and flipped", pt == "TOP" and math.abs(w - 409.6) < 0.01 and math.abs(h - 204.8) < 0.01 and vf == true)
    check("every overlay texture has a file id", (function()
        for _, t in ipairs(L.OVERLAY_TEXTURES) do if type(t.file) ~= "number" or t.file < 1 then return false end end
        return true
    end)())
    check("every position has known parts", (function()
        for _, pos in ipairs(L.OVERLAY_POSITIONS) do
            for _, part in ipairs(pos.parts) do if not L.OverlayPart(part, 1) then return false end end
        end
        return true
    end)())
end
-- 0.13: Shank и «Тест» подсветок
do
    local d0 = L.ApplyDefaults({ version = 2 })
    check("shank on by default, own tab", d0.shankEnabled == true and L.TabForSkill("shank") == 7
        and L.TabVisible(L.TABS[7], { shankEnabled = false }) == false)
    check("shank threshold", L.ShankThreshold(100, 25) == 75 and L.ShankThreshold(100, 15) == 85
        and L.ShankThreshold(20, 25) == 0 and L.ShankThreshold(nil, 25) == nil)
    check("shank gain by rank", L.SHANK_GAIN[L.SHANK_IDS[1]] == 25 and L.SHANK_GAIN[L.SHANK_IDS[2]] == 15)
    check("cooldown ready: not active", L.CooldownReady({ isActive = false }) == true)
    check("cooldown ready: gcd only", L.CooldownReady({ isActive = true, isOnGCD = true }) == true
        and L.CooldownReady({ isActive = true, duration = 1 }) == true)
    check("cooldown not ready", L.CooldownReady({ isActive = true, isOnGCD = false, duration = 10 }) == false
        and L.CooldownReady({ isActive = true }) == false)
    check("cooldown unknown", L.CooldownReady(nil) == nil and L.CooldownReady({}) == nil)
    check("shank good below line", L.ShankGood(60, 75, true) == true and L.ShankGood(75, 75, nil) == true)
    check("shank wastes above line", L.ShankGood(80, 75, true) == false)
    check("shank needs 5 energy", L.ShankGood(4, 75, true) == false)
    check("shank on cooldown", L.ShankGood(60, 75, false) == false and L.ShankGood(nil, 75, false) == false)
    check("shank energy hidden", L.ShankGood(nil, 75, true) == nil)
    check("shank overlay defaults", d0.shankOverlay == true and d0.shankOverlayPos == "bottom"
        and d0.shankOverlayTex == "generictop_02" and d0.shankSound == false)
    check("shank sound pair", L.SOUND_PARTNER.shankOverlaySound == "shankSound")
    check("evis overlay min combo default 5", d0.evisOverlayMinCombo == 5)
    -- 0.14: Riposte
    check("riposte on by default, tab 8", d0.riposteEnabled == true and L.TabForSkill("riposte") == 8
        and L.TabVisible(L.TABS[8], { riposteEnabled = false }) == false)
    check("riposte bar tint orange by default", d0.riposteBarTint == true and d0.riposteBarColor == "ff8000")
    check("riposte sound on by default", d0.riposteSound == true and d0.riposteOverlaySound == false)
    check("riposte overlay defaults", d0.riposteOverlayPos == "center" and d0.riposteOverlayTex == "sword_and_board")
    check("riposte window: usable", L.ProcWindow(true, false) == true)
    check("riposte window: no energy yet", L.ProcWindow(false, true) == true)
    check("riposte window: closed", L.ProcWindow(false, false) == false)
    check("riposte window: unknown", L.ProcWindow(nil, nil) == nil)
    local rb = L.ApplyDefaults({ version = 2, riposteBarColor = "nope", riposteGlowColor = "FFAA00", riposteSoundId = 2 })
    -- 0.16: Kick
    check("kick ranks newest first", L.KICK_IDS[1] == 1769 and L.KICK_IDS[4] == 1766 and L.KICK_FALLBACK_COST == 25)
    check("kick on by default, tab 9 after riposte", d0.kickEnabled == true and L.TabForSkill("kick") == 9
        and L.TABS[8].key == "riposte" and L.TabVisible(L.TABS[9], { kickEnabled = false }) == false)
    check("kick sound raid warning on", d0.kickSound == true and d0.kickSoundId == 8959 and d0.kickOverlaySound == false)
    check("kick overlay defaults", d0.kickOverlay == true and d0.kickOverlayPos == "top" and d0.kickOverlayTex == "ultimatum"
        and L.FindOverlayTexture("ultimatum") ~= nil)
    check("kick glow red", d0.kickGlow == true and d0.kickGlowColor == "ff3333")
    local kb = L.ApplyDefaults({ version = 2, kickGlowColor = "zz", kickSoundId = 3, kickMarkerStyle = "nope", kickGlowWidth = 99 })
    check("kick bad values fixed", kb.kickGlowColor == "ff3333" and kb.kickSoundId == 8959
        and kb.kickMarkerStyle == "pip" and kb.kickGlowWidth == 24)
    check("cast present: name", L.CastPresent("Огненный шар") == true)
    check("cast present: nothing", L.CastPresent(nil) == false)
    _G.issecretvalue = function(v) return v == "SECRET_CAST" end
    check("cast present: hidden name is a cast", L.CastPresent("SECRET_CAST") == true)
    check("cast locked: hidden flag", L.CastLocked("SECRET_CAST") == "secret")
    _G.issecretvalue = nil
    check("cast locked: plain", L.CastLocked(true) == true and L.CastLocked(false) == false and L.CastLocked(nil) == false)
    check("kick listens to target casts", (function()
        local want = { UNIT_SPELLCAST_START = 1, UNIT_SPELLCAST_STOP = 1, UNIT_SPELLCAST_CHANNEL_START = 1,
            UNIT_SPELLCAST_CHANNEL_STOP = 1, UNIT_SPELLCAST_INTERRUPTED = 1, UNIT_SPELLCAST_NOT_INTERRUPTIBLE = 1 }
        for _, e in ipairs(L.TARGET_CAST_EVENTS) do want[e] = nil end
        return next(want) == nil
    end)())
    check("preview kick and riposte on different steps", (function()
        for i = 0, 8 do
            local t = (i + 0.5) * L.PREVIEW_STEP
            if L.PreviewKick(t) and L.PreviewRiposte(t) then return false end
        end
        return L.PreviewKick(2.5 * L.PREVIEW_STEP) == true
    end)())
    check("riposte bad values fixed", rb.riposteBarColor == "ff8000" and rb.riposteGlowColor == "ffaa00" and rb.riposteSoundId == 8960)
    check("evis overlay min combo clamped", L.ApplyDefaults({ version = 2, evisOverlayMinCombo = 9 }).evisOverlayMinCombo == 5
        and L.ApplyDefaults({ version = 2, evisOverlayMinCombo = 0 }).evisOverlayMinCombo == 1)
    local t = L.ApplyDefaults({ version = 2, ssOverlayTest = true, shankOverlayTest = true })
    check("overlay test toggles dropped on load (1.13.0)", t.ssOverlayTest == nil and t.shankOverlayTest == nil
        and t.comboOverlayTest == nil and t.evisOverlayTest == nil and L.DEFAULTS.ssOverlayTest == nil)
    local bad = L.ApplyDefaults({ version = 2, shankSoundId = 1, shankGlowColor = "zz", shankMarkerStyle = "x", shankGlowBright = 999 })
    check("shank bad values fixed", bad.shankSoundId == 8960 and bad.shankGlowColor == "33ccff"
        and bad.shankMarkerStyle == "pip" and bad.shankGlowBright == 300)
end
check("health color normal", L.PlayerHealthColor(0.8) == L.COLORS.playerHealth)
check("health color low", L.PlayerHealthColor(0.2) == L.COLORS.playerHealthLow)
check("health color at threshold", L.PlayerHealthColor(L.LOW_HEALTH) == L.COLORS.playerHealth)

-- 0.18.9: подсветка (как в ретейле) в предпросмотре на вкладке приёма
local odb = { ssEnabled = true, evisEnabled = true, shankEnabled = true, riposteEnabled = true, kickEnabled = true,
    ssOverlay = true, evisOverlay = true, shankOverlay = true, riposteOverlay = true, kickOverlay = true, comboOverlay = true,
    evisOverlayMinCombo = 4 }
local function ov(key, v, n, win, cast, db) return L.PreviewOverlayOn(key, { energy = v, combo = n, riposte = win, kick = cast }, db or odb) end
check("overlay preview: only on own tab", L.PreviewOverlayKey("ss") == "ss" and L.PreviewOverlayKey("combo") == "combo"
    and L.PreviewOverlayKey("general") == nil and L.PreviewOverlayKey("skills") == nil and L.PreviewOverlayKey("energy") == nil)
check("overlay preview: sinister strike by energy", ov("ss", 50, 0) and not ov("ss", 40, 0))
check("overlay preview: eviscerate by its own min combo and energy", ov("evis", 40, 4) and not ov("evis", 40, 3) and not ov("evis", 30, 5))
check("overlay preview: shank below the line", ov("shank", 50, 0) and not ov("shank", 90, 0) and not ov("shank", 3, 0))
check("overlay preview: riposte only in window", ov("riposte", 50, 0, true) and not ov("riposte", 50, 0, false) and not ov("riposte", 5, 0, true))
check("overlay preview: kick only while casting", ov("kick", 50, 0, false, true) and not ov("kick", 50, 0, true, false))
check("overlay preview: combo at 5", ov("combo", 0, 5) and not ov("combo", 100, 4))
check("overlay preview: off when overlay or skill is off", not ov("ss", 90, 0, nil, nil, { ssEnabled = true, ssOverlay = false })
    and not ov("ss", 90, 0, nil, nil, { ssEnabled = false, ssOverlay = true }))
-- 0.18.8: на вкладке приёма предпросмотр показывает все случаи его индикации
local function scene(key, step, db)
    local sc = L.PreviewScene(key, (step + 0.5) * L.PREVIEW_STEP, db or {})
    return sc
end
local function seq(key, field, n, db)
    local o = {}
    for st = 0, n - 1 do o[#o + 1] = tostring(scene(key, st, db)[field]) end
    return table.concat(o, ",")
end
check("scene: general keeps old cycle", seq("general", "combo", 7) == "0,1,2,3,4,5,0"
    and seq("general", "riposte", 3) == "false,true,false" and seq("general", "kick", 3) == "false,false,true")
check("scene: energy ramps inside a step", L.PreviewScene("ss", 0.1 * L.PREVIEW_STEP, {}).energy < L.PreviewScene("ss", 0.9 * L.PREVIEW_STEP, {}).energy)
check("scene: eviscerate from threshold to 5", seq("evis", "combo", 4, { evisMarker = true, evisMinCombo = 3 }) == "3,4,5,3"
    and seq("evis", "combo", 3, { evisMarker = true, evisMinCombo = 5 }) == "5,5,5")
check("scene: eviscerate without marker shows damage from 1", seq("evis", "combo", 6, { evisMarker = false, evisMinCombo = 5 }) == "1,2,3,4,5,1")
check("scene: riposte window two steps of three", seq("riposte", "riposte", 6) == "true,true,false,true,true,false")
check("scene: kick cast two steps of three", seq("kick", "kick", 6) == "true,true,false,true,true,false")
-- 0.18.5: предпросмотр показывает только части текущей вкладки
local function parts(key)
    local p = L.PreviewParts(key)
    local o = {}
    for _, k in ipairs({ "energy", "health", "combo", "damage" }) do if p[k] then o[#o + 1] = k end end
    for _, k in ipairs({ "ss", "evis", "shank", "riposte", "kick" }) do if p.markers[k] then o[#o + 1] = k end end
    return table.concat(o, ",")
end
check("preview: general shows all", parts("general") == "energy,health,combo,damage,ss,evis,shank,riposte,kick" and parts(nil) == parts("general"))
-- 0.18.7: энергия, здоровье и комбо-поинты — на всех вкладках (если включены в настройках)
check("preview: bars tab", parts("energy") == "energy,health,combo")
-- 0.23 / 1.1.0: кнопки приёмов — на «Общем» и вкладке приёма, у полосы здоровья — на «Общем» и «Полосах»
local function btns(key)
    local p, o = L.PreviewParts(key), {}
    local sv = {}
    for _, k in ipairs(L.SKILL_KEYS) do if p.skillBtns[k] then o[#o + 1] = k end end
    for _, k in ipairs(L.SAVE_KEYS) do if p.skillBtns[k] then sv[#sv + 1] = k end end
    return table.concat(o, ",") .. "/" .. table.concat(sv, ",")
end
-- 2.0.0: кнопки сэйвов — на «Общем», «Сэйвах» и своей вкладке; у «Полос» кнопок больше нет
check("preview buttons: general", btns("general") == "ss,backstab,evis,kidney,rupture,snd,expose,shank,riposte,gouge,garrote,ambush,cheapshot,sap,blind,bladeflurry,adrenaline,mutilate,coldblood,hemorrhage,ghostly,deathmark,premeditation,preparation,kick/evasion,vanish,sprint,potion,healthstone" and btns(nil) == btns("general"))
check("preview buttons: bars", btns("energy") == "/")
check("preview buttons: kick", btns("kick") == "kick/")
check("preview buttons: ss and combo", btns("ss") == "ss/" and btns("combo") == "/")
check("preview buttons: saves", btns("saves") == "/evasion,vanish,sprint,potion,healthstone" and btns("vanish") == "/vanish"
    and btns("potion") == "/potion" and btns("healthstone") == "/healthstone")
-- первая кнопка у полосы здоровья — правее текста здоровья
check("health buttons start: no text", L.HealthButtonsStart({ playerHealthText = "none" }) == L.KICK_BUTTON_GAP)
check("health buttons start: text", L.HealthButtonsStart({ playerHealthText = "percent" }) == L.KICK_BUTTON_GAP + 44
    and L.HealthButtonsStart({ playerHealthText = "number" }) == L.KICK_BUTTON_GAP + 44)
-- 0.23.4: клик по части предпросмотра — у каждой части есть вкладка и раздел
do
    local ok, bad = true, {}
    for _, key in ipairs(L.PREVIEW_TIP_ORDER) do
        local g = L.PREVIEW_GOTO[key]
        if not (g and L.TabForSkill(g[1]) and type(g[2]) == "string") then ok = false; bad[#bad + 1] = key end
    end
    check("preview goto covers every part " .. table.concat(bad, ","), ok)
    check("preview goto: kick button -> kick tab", L.PREVIEW_GOTO.kickBtn[1] == "kick" and L.PREVIEW_GOTO.evasionBtn[1] == "evasion"
        and L.PREVIEW_GOTO.potionBtn[2] == "Кнопка")
end
-- 0.23.6: «Показать все»
check("show all: ss tab like general", parts("ss") ~= parts("general")
    and table.concat({ tostring(L.PreviewPartsFor("ss", true).damage), tostring(L.PreviewPartsFor("ss", true).markers.kick),
        tostring(L.PreviewPartsFor("ss", true).skillBtns.kick) }, ",") == "true,true,true")
check("show all off: own parts", L.PreviewPartsFor("ss", false).damage == false and L.PreviewPartsFor("ss", false).markers.ss == true)
check("show all offered", L.PreviewShowAllOffered("ss") and L.PreviewShowAllOffered("energy")
    and not L.PreviewShowAllOffered("general") and not L.PreviewShowAllOffered(nil))
check("show all default off", L.ApplyDefaults({}).previewShowAll == false)
-- 1.11.0: «Показать все кнопки» — кнопки всех приёмов и у полосы здоровья на любой вкладке
check("show buttons: default off, not in profiles", L.ApplyDefaults({}).previewShowButtons == false
    and L.ProfileSkips("previewShowButtons"))
check("show buttons: all skills and health on any tab", (function()
    for _, tab in ipairs({ "combo", "ss", "energy", "general" }) do
        local p = L.PreviewPartsFor(tab, false, true)
        for _, sk in ipairs(L.SKILLS) do if not p.skillBtns[sk.key] then return false end end
        for _, sv in ipairs(L.SAVES) do if not p.skillBtns[sv.key] then return false end end
    end
    local own = L.PreviewPartsFor("ss", false, true)
    return own.markers.ss == true and own.markers.kick == nil and own.damage == false
end)())
check("show buttons: offered only on skill tabs", L.PreviewShowButtonsOffered("ss") and L.PreviewShowButtonsOffered("kick")
    and L.PreviewShowButtonsOffered(L.SPEC_SKILLS[1].key)
    and not L.PreviewShowButtonsOffered("general") and not L.PreviewShowButtonsOffered("energy")
    and not L.PreviewShowButtonsOffered("combo") and L.PreviewShowButtonsOffered("skills")
    and L.PreviewShowButtonsOffered("saves") -- 2.0.1
    and not L.PreviewShowButtonsOffered(nil))
check("show buttons off: own buttons only", L.PreviewPartsFor("combo", false, false).skillBtns.ss == nil
    and L.PreviewPartsFor("combo", false, false).skillBtns.evasion == nil
    and L.PreviewPartsFor("ss", false, false).skillBtns.ss == true and L.PreviewPartsFor("ss", false, false).skillBtns.kick == nil)
check("health threshold: 100 always", L.HealthButtonWanted(100, 0.99) == true and L.HealthButtonWanted(100, nil) == true
    and L.HealthButtonWanted(nil, 0.5) == true)
check("health threshold: below shows", L.HealthButtonWanted(50, 0.49) == true and L.HealthButtonWanted(50, 0.5) == false
    and L.HealthButtonWanted(35, 0.8) == false)
check("health threshold: unknown health", L.HealthButtonWanted(50, nil) == nil)
-- 2.0.0: порог — условие сэйва, по умолчанию свой у каждого
check("health threshold defaults", L.ApplyDefaults({}).evasionButtonHealth == 50 and L.ApplyDefaults({}).potionButtonHealth == 40
    and L.ApplyDefaults({}).vanishButtonHealth == 30 and L.ApplyDefaults({}).sprintButtonHealth == 30
    and L.ApplyDefaults({ potionButtonHealth = 2 }).potionButtonHealth == 5)
check("health buttons start: no db", L.HealthButtonsStart(nil) == L.KICK_BUTTON_GAP)
check("preview: combo tab", parts("combo") == "energy,health,combo")
check("preview: skills tab", parts("skills") == "energy,health,combo,damage,ss,evis,shank,riposte,kick")
check("preview: sinister strike", parts("ss") == "energy,health,combo,ss")
check("preview: eviscerate", parts("evis") == "energy,health,combo,damage,evis")
check("preview: shank, riposte, kick", parts("shank") == "energy,health,combo,shank" and parts("riposte") == "energy,health,combo,riposte"
    and parts("kick") == "energy,health,combo,kick")
check("preview: every preview tab has a rule", (function()
    for _, t in ipairs(L.TABS) do if not t.noPreview and parts(t.key) == "" then return false end end
    return true end)())
-- 0.5: язык. Каждая русская фраза в коде должна иметь английский перевод.
local locNs = {}
assert(loadfile("Gazeline/Locale.lua"))("Gazeline", locNs)
local Loc = locNs.Locale
check("language default auto", d.language == "auto")
check("language bad -> auto", L.ApplyDefaults({ version = 2, language = "xx" }).language == "auto")
check("language de/es/fr kept", L.ApplyDefaults({ version = 2, language = "de" }).language == "de"
    and L.ApplyDefaults({ version = 2, language = "es" }).language == "es" and L.ApplyDefaults({ version = 2, language = "fr" }).language == "fr")
check("language kept", L.ApplyDefaults({ version = 2, language = "en" }).language == "en")
check("client ruRU -> ru", Loc.ForClient("ruRU") == "ru")
check("client enUS -> en", Loc.ForClient("enUS") == "en" and Loc.ForClient("koKR") == "en" and Loc.ForClient(nil) == "en")
check("client deDE/esES/esMX/frFR", Loc.ForClient("deDE") == "de" and Loc.ForClient("esES") == "es"
    and Loc.ForClient("esMX") == "es" and Loc.ForClient("frFR") == "fr")
check("T ru passthrough", Loc.T("Общее") == "Общее")
local dbLang = { language = "en" }
local fake = { text = nil, SetText = function(self, t) self.text = t end }
Loc:Bind(fake, "Общее")
check("bind ru", fake.text == "Общее")
check("apply en changes", Loc:Apply(dbLang) == true and Loc.T("Общее") == "General" and fake.text == "General")
check("apply same no change", Loc:Apply(dbLang) == false)
check("T unknown falls back", Loc.T("нет такой фразы") == "нет такой фразы")
check("apply auto resolves", (function()
    _G.GetLocale = function() return "ruRU" end
    local db = { language = "auto" }
    Loc:Apply(db)
    _G.GetLocale = nil
    return db.language == "ru" and Loc.T("Общее") == "Общее"
end)())

-- 2.14.0: немецкий, испанский, французский
for _, f in ipairs({ "Locale_de.lua", "Locale_es.lua", "Locale_fr.lua" }) do
    assert(loadfile("Gazeline/" .. f))("Gazeline", locNs)
end
check("languages listed", (function()
    local keys = {}
    for _, l in ipairs(Loc.LANGUAGES) do keys[#keys + 1] = l.key end
    return table.concat(keys, ",") == "ru,en,de,es,fr"
end)())
check("every language key accepted by ApplyDefaults", (function()
    for _, l in ipairs(Loc.LANGUAGES) do
        if L.ApplyDefaults({ version = 2, language = l.key }).language ~= l.key then return false end
    end
    return true
end)())
local function specs(s)
    local t = {}
    for m in s:gmatch("%%[sd]") do t[#t + 1] = m end
    return table.concat(t)
end
for _, lang in ipairs({ "de", "es", "fr" }) do
    local dict, missingL, badSpec = Loc[lang], {}, {}
    for k, en in pairs(Loc.en) do
        local v = type(dict) == "table" and dict[k]
        if type(v) ~= "string" or v == "" then missingL[#missingL + 1] = k
        elseif specs(v) ~= specs(en) or (en:sub(-1) == " ") ~= (v:sub(-1) == " ") then badSpec[#badSpec + 1] = k end
    end
    check(lang .. ": every English text translated (" .. #missingL .. " missing)", #missingL == 0)
    check(lang .. ": %s/%d and trailing space kept (" .. table.concat(badSpec, " | ") .. ")", #badSpec == 0)
    for _, k in ipairs({ "Kick", "Shank", "Riposte" }) do
        check(lang .. ": english-keyed skill " .. k, type(dict[k]) == "string" and dict[k] ~= "")
    end
end
-- официальные названия (wago, клиент 1.60.1)
check("de official names", Loc.de["Коварный удар"] == "Finsterer Stoß" and Loc.de["Удар в спину"] == "Meucheln"
    and Loc.de["Мясорубка"] == "Zerhäckseln" and Loc.de["Kick"] == "Tritt" and Loc.de["Исчезновение"] == "Verschwinden"
    and Loc.de["Разбойник"] == "Schurke")
check("es official names", Loc.es["Коварный удар"] == "Golpe siniestro" and Loc.es["Потрошение"] == "Eviscerar"
    and Loc.es["Мясорубка"] == "Hacer picadillo" and Loc.es["Kick"] == "Patada" and Loc.es["Исчезновение"] == "Esfumar"
    and Loc.es["Разбойник"] == "Pícaro")
check("fr official names", Loc.fr["Коварный удар"] == "Attaque pernicieuse" and Loc.fr["Удар по почкам"] == "Aiguillon perfide"
    and Loc.fr["Мясорубка"] == "Débiter" and Loc.fr["Kick"] == "Coup de pied" and Loc.fr["Исчезновение"] == "Disparition"
    and Loc.fr["Разбойник"] == "Voleur")
do
    local fake2 = { text = nil, SetText = function(self, t) self.text = t end }
    Loc:Bind(fake2, "Общее")
    check("apply de changes bound text", Loc:Apply({ language = "de" }) == true and Loc.T("Общее") == "Allgemein" and fake2.text == "Allgemein")
    Loc.en["__тест 2.14"] = "only english"
    check("de: missing text falls back to english, then russian", Loc.T("__тест 2.14") == "only english" and Loc.T("нет такой фразы") == "нет такой фразы")
    Loc.en["__тест 2.14"] = nil
    check("de: english-keyed skill", Loc.T("Kick") == "Tritt")
    _G.GetLocale = function() return "esES" end
    Loc:Apply({ language = "es" })
    check("esES: Spain names", Loc.T("Парализующий удар") == "Incapacitación" and Loc.T("Riposte") == "Estocada" and fake2.text == "General")
    _G.GetLocale = function() return "esMX" end
    Loc:Apply({ language = "fr" })
    Loc:Apply({ language = "es" })
    check("esMX: Mexican names", Loc.T("Парализующий удар") == "Gubia" and Loc.T("Riposte") == "Contestación"
        and Loc.T("Кнопка Ошеломления") == "Botón: Porrazo" and Loc.T("Общее") == "General")
    local db = { language = "auto" }
    Loc:Apply(db)
    check("auto on esMX client -> es", db.language == "es")
    _G.GetLocale = function() return "frFR" end
    Loc:Apply({ language = "fr" })
    check("fr applied", Loc.T("Общее") == "Général" and Loc.T("Kick") == "Coup de pied")
    _G.GetLocale = nil
    Loc:Apply({ language = "ru" })
    check("back to ru", Loc.T("Общее") == "Общее" and fake2.text == "Общее")
end

-- 0.22: кнопка Kick у полосы каста врага
do
    check("kick macro: target then cast", L.KickMacro("Пинок", "nameplate3") == "/target nameplate3\n/cast Пинок")
    check("kick macro: bad unit or name -> nil", L.KickMacro("Пинок", "target") == nil and L.KickMacro("Пинок", "nameplate") == nil
        and L.KickMacro(nil, "nameplate1") == nil and L.KickMacro("", "nameplate1") == nil and L.KickMacro("a\n/run x", "nameplate1") == nil)
    local look, gate = L.KickButtonLook(true, true, false, true)
    check("kick button: casting + ready -> ready", look == "ready" and gate == false)
    check("kick button: not ready -> grey (still clickable)", (L.KickButtonLook(true, true, false, false)) == "grey")
    check("kick button: unknown readiness -> ready", (L.KickButtonLook(true, true, false, nil)) == "ready")
    check("kick button: no cast / locked / off -> hide", (L.KickButtonLook(true, false, false, true)) == "hide"
        and (L.KickButtonLook(true, true, true, true)) == "hide" and (L.KickButtonLook(false, true, false, true)) == "hide")
    local l2, g2 = L.KickButtonLook(true, true, "secret", true)
    check("kick button: hidden lock -> shown, game decides", l2 == "ready" and g2 == true)
    check("kick ready", L.KickReady(true, true) == true and L.KickReady(false, true) == false and L.KickReady(true, false) == false
        and L.KickReady(nil, true) == nil and L.KickReady(nil, nil) == nil)
    -- 0.23.7: сдвиг — от середины полосы каста (низ неймплейта, по центру, высота castH)
    local p1, r1, x1, y1 = L.KickButtonAnchor(28)
    check("kick button anchor: middle of cast bar", p1 == "CENTER" and r1 == "BOTTOM" and x1 == 0 and y1 == 14)
    local p3, r3, x3, y3 = L.KickButtonAnchor(28, 93, -5)
    check("kick button anchor: offsets", p3 == "CENTER" and x3 == 93 and y3 == 9)
    -- 0.23: кнопки у полосы здоровья героя
    local hdb = L.ApplyDefaults({ layout = { "combo", "health", "energy", "enemy" }, energyOffset = 2, healthOffset = 3,
        comboOffset = 3, energyHeight = 10, playerHealthHeight = 6, showEnergy = true, showPlayerHealth = true, showCombo = true,
        moveEnemyCast = false, moveEnemyName = false, energyCombatOnly = false, healthCombatOnly = false, comboCombatOnly = false })
    -- над полоской врага: низ полоски врага = 28 + 2, высота 10 → 30 + 10 + середина полосы героя в стопке
    local hy0
    for _, it in ipairs(L.HudStack(hdb, 20, true).above) do if it.key == "health" then hy0 = it.y + it.h / 2 end end
    check("player health center above enemy bar", hy0 and L.PlayerHealthCenterY(hdb, 20, true, 28, 2, 10) == 30 + 10 + hy0)
    hdb.layout = { "combo", "energy", "enemy", "health" }
    -- под полоской врага: здоровье от 3 до 9 ниже её низа (30) → середина 30 - 3 - 3 = 24
    check("player health center below enemy bar", L.PlayerHealthCenterY(hdb, 20, true, 28, 2, 10) == 24)
    hdb.showPlayerHealth = false
    check("player health hidden -> nil", L.PlayerHealthCenterY(hdb, 20, true, 28, 2, 10) == nil)
    hdb.showPlayerHealth, hdb.healthCombatOnly = true, true
    check("player health only in combat -> nil out of combat", L.PlayerHealthCenterY(hdb, 20, false, 28, 2, 10) == nil
        and L.PlayerHealthCenterY(hdb, 20, true, 28, 2, 10) == 24)
    local hp, hr, hx, hy = L.HealthButtonAnchor(58, 10, -3)
    check("health button anchor: from bar middle", hp == "CENTER" and hr == "BOTTOM" and hx == 10 and hy == 55)
    -- 0.23.7: старые сдвиги (от края) пересчитываются от середины — кнопки остаются на месте
    local m = { plateWidth = 120, kickButtonX = 5, kickButtonY = -3, kickButtonSize = 28, kickButtonSide = "right",
        evasionButton = true, potionButton = true, evasionButtonX = 0, evasionButtonSize = 28, potionButtonX = 2, potionButtonSize = 24,
        playerHealthText = "percent" }
    L.ApplyDefaults(m)
    -- Kick справа: край полосы 60 + зазор 4 + полкнопки 14 + 5 = 83; «Ускользание»: 60 + 48 + 14 = 122;
    -- зелье за ним: 60 + 48 + 28 + 4 + 12 + 2 = 154
    check("center offsets: kick right", m.kickButtonX == 83 and m.kickButtonY == -3 and m.buttonOffsetsCentered == true)
    check("center offsets: evasion and potion", m.evasionButtonX == 122 and m.potionButtonX == 154)
    L.ApplyDefaults(m)
    check("center offsets: only once", m.kickButtonX == 83 and m.evasionButtonX == 122)
    local ml = L.ApplyDefaults({ plateWidth = 120, kickButtonSide = "left", kickButtonX = -2, playerHealthText = "none",
        potionButton = true, evasionButton = false, evasionButtonX = 0, potionButtonX = 0 })
    check("center offsets: kick left, no text, potion alone", ml.kickButtonX == -80 and ml.potionButtonX == 78 and ml.evasionButtonX == 78)
    local fresh = L.ApplyDefaults({})
    -- 2.0.0: у новой установки сдвиги сэйвов — свои по умолчанию (L.SAVES), без пересчёта
    check("center offsets: fresh install right of bars", fresh.kickButtonX == 93 and fresh.evasionButtonX == 137
        and fresh.vanishButtonX == 169 and fresh.sprintButtonX == 201 and fresh.potionButtonX == 233)
    check("potion class", L.IsPotionClass(0, 1) and not L.IsPotionClass(0, 5) and not L.IsPotionClass(2, 1))
    check("evasion ids", L.EVASION_IDS[1] == 5277)
    local d2 = L.ApplyDefaults({ evasionButtonX = 999, potionItem = "x" })
    check("health buttons defaults", d2.evasionEnabled == false and d2.potionEnabled == false
        and d2.evasionButton == true and d2.potionButton == true and d2.potionItem == 0
        and d2.evasionButtonX == 300 and d2.kickButtonX == 93 and d2.kickButtonY == 0 and d2.potionButtonSize == 28)
    local d = L.ApplyDefaults({ kickButtonSide = "up" })
    check("kick button defaults", d.kickButton == true and d.kickButtonSide == "right" and d.kickButtonSize == 28
        and L.RANGES.kickButtonSize[1] == 16 and L.RANGES.kickButtonSize[2] == 48)
end

local missing = {}
-- 0.23.8: журнал ошибок и блокировка перестановки частей неймплейта
do
    local log = {}
    local e = L.AddErrorLog(log, "a: boom", "t1")
    check("error log adds entry", #log == 1 and e.count == 1 and e.time == "t1")
    L.AddErrorLog(log, "a: boom", "t2")
    check("same error counted, not duplicated", #log == 1 and log[1].count == 2 and log[1].time == "t2")
    for i = 1, L.ERROR_LOG_MAX + 5 do L.AddErrorLog(log, "e" .. i, "t") end
    check("error log capped", #log == L.ERROR_LOG_MAX)
    check("oldest errors pushed out", log[#log].msg == "e" .. (L.ERROR_LOG_MAX + 5) and log[1].msg ~= "a: boom")
    check("non-string error stored as text", L.AddErrorLog({}, nil, "t").msg == "nil")

    check("restricted measure is a block error",
        L.IsPlateBlockError("FontString:GetPoint(): Action[FrameMeasurement] failed because[Can't measure restricted regions]") == true)
    check("taint is a block error", L.IsPlateBlockError("...\nLua Taint: Gazeline") == true)
    check("forbidden is a block error", L.IsPlateBlockError("attempt to access forbidden object") == true)
    check("ordinary error is not a block error", L.IsPlateBlockError("attempt to index a nil value") == false)
    check("nil is not a block error", L.IsPlateBlockError(nil) == false)

    local db = { moveEnemyCast = true, moveEnemyName = true, showEnergy = true }
    check("plate part shown before block", L.ItemShown(db, "cast", nil) == true)
    L.platePartsBlocked = true
    check("cast hidden from layout while blocked", L.ItemShown(db, "cast", nil) == false)
    check("name hidden from layout while blocked", L.ItemShown(db, "name", true) == false)
    L.platePartsBlocked = false
    check("block flag resets", L.ItemShown(db, "cast", nil) == true)
end

-- 0.24: профили
do
    local keys = L.ProfileKeys()
    local has = {}
    for _, k in ipairs(keys) do has[k] = true end
    check("profile keeps look settings", has.energyHeight and has.kickButtonX and has.ssLineColor and has.kickButton)
    check("profile keeps layout", has.layout)
    -- 2.0.0: в старых профилях остались ключи убранных вкладок — при загрузке они не попадают в настройки
    check("profile skip by prefix", L.ProfileSkips("fleeSomethingNew") and L.ProfileSkips("consumeNew") and not L.ProfileSkips("energyHeight"))
    local dx = L.ApplyDefaults({})
    L.ApplyProfile(dx, { fleeLine = true, stealthFilter = false, combatHideChat = false, hideInCombat = true, consumeQueue = {} })
    check("old profile: removed tabs' keys not loaded", dx.fleeLine == nil and dx.stealthFilter == nil
        and dx.combatHideChat == nil and dx.hideInCombat == nil and dx.consumeQueue == nil)
    check("profile skips language/enabled/minimap/state",
        not has.language and not has.enabled and not has.minimapHide and not has.lastTab and not has.previewOpen and not has.plateWidth)
    check("profile skips overlay test toggles", not has.ssOverlayTest)
    check("profile skips its own list", not has.profiles)

    local db = L.ApplyDefaults({})
    db.energyHeight, db.kickButtonX, db.language, db.layout = 14, -50, "en", L.BelowLayout()
    local snap = L.MakeProfile(db)
    check("snapshot takes values", snap.energyHeight == 14 and snap.kickButtonX == -50 and snap.language == nil)
    check("snapshot copies tables", snap.layout ~= db.layout and snap.layout[1] == db.layout[1])
    db.layout[1] = "x"
    check("snapshot independent of db", snap.layout[1] ~= "x")

    local db2 = L.ApplyDefaults({})
    db2.language, db2.energyHeight, db2.enabled = "ru", 3, false
    check("apply profile ok", L.ApplyProfile(db2, snap) == true)
    check("apply sets values", db2.energyHeight == 14 and db2.kickButtonX == -50)
    check("apply keeps language and enabled", db2.language == "ru" and db2.enabled == false)
    check("apply copies tables", db2.layout ~= snap.layout and L.ValidLayout(db2.layout))
    local old = { energyHeight = 12 } -- профиль старой версии: остального нет — по умолчанию
    db2.kickButtonX = 5
    L.ApplyProfile(db2, old)
    check("missing keys get defaults", db2.energyHeight == 12 and db2.kickButtonX == L.DEFAULTS.kickButtonX)
    check("bad values fixed by defaults", (function() local d = L.ApplyDefaults({}); L.ApplyProfile(d, { energyHeight = "big", ssLineColor = "zzz" }); return type(d.energyHeight) == "number" and L.HexToRGB(d.ssLineColor) ~= nil end)())
    check("apply rejects non-table", L.ApplyProfile(db2, nil) == false)

    check("name trimmed", L.ProfileName("  Мой  ") == "Мой")
    check("empty name rejected", L.ProfileName("   ") == nil and L.ProfileName(nil) == nil)
    check("long name rejected", L.ProfileName(string.rep("a", 65)) == nil)
    check("cyrillic 32 letters ok", L.ProfileName(string.rep("я", 32)) ~= nil)

    local own = { ["Б"] = { data = {} }, ["а"] = { data = {} }, ["Общий"] = { data = {} }, bad = { x = 1 } }
    local stock = { ["Общий"] = {}, ["Ярко"] = {} }
    local list = L.ProfileList(own, stock)
    local names = {}
    for _, e in ipairs(list) do names[#names + 1] = e.name .. (e.stock and "*" or "") end
    check("list: stock first, own shadows stock, bad skipped", table.concat(names, ",") == "Ярко*,Б,Общий,а")
    check("list: own same-name hides stock", (function() for _, e in ipairs(list) do if e.name == "Общий" and e.stock then return false end end return true end)())
    check("list: stock entry present", list[1].name == "Ярко" and list[1].stock == true)
    check("find own first", select(2, L.FindProfile(own, stock, "Общий")) == false)
    check("find stock", select(2, L.FindProfile(own, stock, "Ярко")) == true)
    check("find missing", L.FindProfile(own, stock, "нет") == nil)
    local san = L.SanitizeProfiles({ ok = { data = {} }, bad = 5, worse = { data = 1 } })
    check("sanitize keeps only valid", san.ok ~= nil and san.bad == nil and san.worse == nil)
    check("sanitize non-table", next(L.SanitizeProfiles(nil)) == nil)
    check("apply defaults creates profiles table", type(L.ApplyDefaults({}).profiles) == "table")
    check("stock profiles table exists", type(L.STOCK_PROFILES) == "table")

    -- 0.24.3: названия встроенных профилей на языке интерфейса
    check("stock names table exists", type(L.STOCK_PROFILE_NAMES) == "table")
    local savedNames = L.STOCK_PROFILE_NAMES
    L.STOCK_PROFILE_NAMES = { ["Ярко"] = { en = "Bright" }, ["Общий"] = { en = "Common" }, ["Тихо"] = { en = "" } }
    check("title: stock en translated", L.ProfileTitle("Ярко", true, "en") == "Bright")
    check("title: stock ru is key", L.ProfileTitle("Ярко", true, "ru") == "Ярко")
    check("title: own never translated", L.ProfileTitle("Общий", false, "en") == "Общий")
    check("title: empty translation falls back", L.ProfileTitle("Тихо", true, "en") == "Тихо")
    check("title: no translation falls back", L.ProfileTitle("Нет", true, "en") == "Нет")
    L.STOCK_PROFILE_NAMES["Eng"] = { ru = "Англ" }
    check("title: ru translation for english key", L.ProfileTitle("Eng", true, "ru") == "Англ" and L.ProfileTitle("Eng", true, "en") == "Eng")
    -- 2.14.0: нет перевода на de/es/fr — английское название
    L.STOCK_PROFILE_NAMES["Немецкий"] = { en = "German", de = "Deutsch" }
    check("title: de translated", L.ProfileTitle("Немецкий", true, "de") == "Deutsch")
    check("title: fr falls back to en", L.ProfileTitle("Немецкий", true, "fr") == "German" and L.ProfileTitle("Ярко", true, "es") == "Bright")
    check("title: ru still key", L.ProfileTitle("Немецкий", true, "ru") == "Немецкий")
    local stock2 = { ["Ярко"] = {}, ["Ясно"] = {} }
    L.STOCK_PROFILE_NAMES["Ясно"] = { en = "Clear" }
    local enList = L.ProfileList({ ["Мой"] = { data = {} } }, stock2, "en")
    local t = {}
    for _, e in ipairs(enList) do t[#t + 1] = e.title .. "=" .. e.name end
    check("list en: titles translated, stock reversed, own sorted", table.concat(t, ",") == "Clear=Ясно,Bright=Ярко,Мой=Мой")
    local ruList = L.ProfileList({}, stock2, "ru")
    check("list ru: titles are keys, stock reversed", ruList[1].title == "Ясно" and ruList[2].title == "Ярко")
    check("list without lang: titles are keys", L.ProfileList({}, stock2)[2].title == "Ярко")
    L.STOCK_PROFILE_NAMES = savedNames

    -- 0.24.4: встроенные профили пользователя (StockProfiles.lua)
    assert(loadfile("Gazeline/StockProfiles.lua"))("Gazeline", ns)
    local stockNames = {}
    for name in pairs(L.STOCK_PROFILES) do stockNames[#stockNames + 1] = name end
    check("stock: six profiles", #stockNames == 6) -- 2.0.0: + Ликвидация и Скрытность; 2.0.1: без «Комбат рога с индикациями»
    for _, name in ipairs(stockNames) do
        local data = L.STOCK_PROFILES[name]
        local en = L.STOCK_PROFILE_NAMES[name] and L.STOCK_PROFILE_NAMES[name].en
        check("stock " .. name .. ": english title", type(en) == "string" and en ~= "" and not en:find("[\128-\255]"))
        local extra
        for k in pairs(data) do if L.ProfileSkips(k) then extra = k end end
        check("stock " .. name .. ": no skipped keys", extra == nil)
        local db = L.ApplyDefaults({ language = "en", minimapHide = true })
        check("stock " .. name .. ": applies", L.ApplyProfile(db, data) == true)
        check("stock " .. name .. ": layout valid", L.ValidLayout(db.layout) and #db.layout == #data.layout)
        check("stock " .. name .. ": keeps language and minimap", db.language == "en" and db.minimapHide == true)
        local unknown
        for k in pairs(data) do if L.DEFAULTS[k] == nil and k ~= "layout" then unknown = k end end
        check("stock " .. name .. ": only known keys", unknown == nil)
    end
    local enStock = L.ProfileList({}, L.STOCK_PROFILES, "en")
    -- 2.0.1: встроенные — в порядке L.STOCK_PROFILE_ORDER, на любом языке
    local function titles(list, n) local o = {} for i = 1, n do o[i] = list[i].title end return table.concat(o, "|") end
    check("stock en list in fixed order", titles(enStock, 6) == "Combo points only|Combo points + energy|Combo + energy + HP|"
        .. "Assassination + indicators + saves|Combat + indicators + saves|Subtlety + indicators + saves")
    local ruStock = L.ProfileList({ ["а"] = { data = {} }, ["б"] = { data = {} } }, L.STOCK_PROFILES, "ru")
    check("stock ru fixed order, own after in order", titles(ruStock, 8) == "Только комбо поинты|Комбо поинты + энергия|Комбо + энергия + hp|"
        .. "Ликвидация + индикации + сэйвы|Бой + индикации + сэйвы|Скрытность + индикации + сэйвы|а|б")
    check("stock order covers all profiles", #L.STOCK_PROFILE_ORDER == 6 and (function()
        for _, n in ipairs(L.STOCK_PROFILE_ORDER) do if not L.STOCK_PROFILES[n] then return false end end
        return true
    end)())
    check("stock: old names gone", L.STOCK_PROFILES["Комбат рога с индикациями"] == nil
        and L.STOCK_PROFILES["Комбат + индикации + сэйвы"] == nil)

    -- 0.25.0: окно выбора профиля при первом запуске
    check("first run: no saved table", L.IsFirstRun(nil) == true)
    -- 2.18.0: сообщение «только для разбойника» — один раз на персонажа
    local nr = {}
    check("non-rogue notice: first time", L.NonRogueNoticeDue(nr, "Player-1-A") == true)
    check("non-rogue notice: not again", L.NonRogueNoticeDue(nr, "Player-1-A") == false)
    check("non-rogue notice: other character", L.NonRogueNoticeDue(nr, "Player-1-B") == true)
    check("non-rogue notice: no guid / bad db", L.NonRogueNoticeDue(nr, nil) == false and L.NonRogueNoticeDue(nil, "x") == false)
    check("non-rogue notice: not in profiles", L.MakeProfile(L.ApplyDefaults({ nonRogueNoticed = { a = true } })).nonRogueNoticed == nil)
    -- 2.16.0: переименование Rock'nRogue → Gazeline
    local mine, old = { energyHeight = 9 }, { energyHeight = 7 }
    check("legacy db: own settings win", L.AdoptLegacyDB(mine, old) == mine)
    check("legacy db: old settings adopted", L.AdoptLegacyDB(nil, old) == old)
    check("legacy db: none -> nil", L.AdoptLegacyDB(nil, nil) == nil and L.AdoptLegacyDB(nil, "x") == nil)
    check("first run: empty table", L.IsFirstRun({}) == true)
    check("first run: not with saved settings", L.IsFirstRun({ energyHeight = 9 }) == false)
    local presets = L.PresetList(L.STOCK_PROFILES, "en")
    check("presets: 6 stock + blank last", #presets == 7 and presets[7].key == L.PRESET_BLANK and presets[7].blank == true)
    check("presets: stock in profile-list order, titles translated", presets[1].key == "Только комбо поинты" and presets[1].title == "Combo points only"
        and presets[5].key == "Бой + индикации + сэйвы" and presets[5].title == "Combat + indicators + saves")
    -- 1.12.1: в «Комбат + индикации + сэйвы» Kick выключен, засечка Потрошения — с 3 комбо-поинтов
    check("stock combat+saves: no kick, evis from 3", L.STOCK_PROFILES["Бой + индикации + сэйвы"].kickEnabled == false
        and L.STOCK_PROFILES["Бой + индикации + сэйвы"].evisMinCombo == 3 and L.STOCK_PROFILES["Комбат индикации + хэлперы"] == nil)
    -- 2.0.0: профили спеков — по одному на Ликвидацию и Скрытность: только основные приёмы, сэйвы как у «Комбата»
    do
        local function on(name)
            local db = L.ApplyDefaults({})
            L.ApplyProfile(db, L.STOCK_PROFILES[name])
            local o = {}
            for _, sk in ipairs(L.SKILLS) do if db[sk.enabledKey] then o[#o + 1] = sk.key end end
            for _, sv in ipairs(L.SAVES) do if db[sv.enabledKey] then o[#o + 1] = sv.key end end
            return table.concat(o, ","), db
        end
        local a, adb = on("Ликвидация + индикации + сэйвы")
        local sb, sdb = on("Скрытность + индикации + сэйвы")
        local c, cdb = on("Бой + индикации + сэйвы")
        check("stock assassination: skills", a == "backstab,evis,snd,mutilate,evasion,vanish,potion" and adb.evisMinCombo == 3 and adb.kickEnabled == false)
        check("stock subtlety: skills", sb == "evis,snd,ambush,hemorrhage,evasion,vanish,potion" and sdb.evisMinCombo == 3)
        check("stock combat: skills", c == "ss,evis,snd,shank,riposte,evasion,vanish,potion" and cdb.evasionOverlay == false
            and cdb.potionButtonHealth == 40 and cdb.potionItem == 0) -- 2.15.0: «лучшее из сумок»
        -- 1.1.0: Мясорубка в трёх профилях спеков — только кнопка, пока бафф не висит (настройки пользователя)
        for _, d in ipairs({ adb, sdb, cdb }) do
            check("stock spec profiles: snd button while buff is down", d.sndEnabled == true and d.sndMarker == false
                and d.sndButton == true and d.sndButtonAuraOnly == true and d.sndButtonAuraRemind == 0
                and d.sndButtonX == 15 and d.sndButtonY == 16 and d.sndAuraOnly == false)
        end
        check("stock profiles: no fixed potion", adb.potionItem == 0 and sdb.potionItem == 0)
        check("stock spec profiles: same look", adb.energyHeight == cdb.energyHeight and sdb.comboScale == cdb.comboScale
            and table.concat(adb.layout, ",") == table.concat(cdb.layout, ","))
        local _, plain = on("Только комбо поинты")
        check("stock: saves off keep overlay default", plain.evasionEnabled == false and plain.evasionOverlay == true
            and plain.evasionButtonHealth == 50)
    end
    check("presets ru: titles are keys", L.PresetList(L.STOCK_PROFILES, "ru")[1].title == "Только комбо поинты")
    local base = { plateWidth = 210, plateHeight = 12, plateCastHeight = 30, plateNameHeight = 13, energyHeight = 25 }
    local ps = L.PresetSettings("Только комбо поинты", L.STOCK_PROFILES, base)
    local src = L.STOCK_PROFILES["Только комбо поинты"]
    check("preset settings: profile values", ps.showCombo == src.showCombo and ps.showEnergy == src.showEnergy
        and table.concat(ps.layout, ",") == table.concat(src.layout, ","))
    check("preset settings: plate measurements from current settings", ps.plateWidth == 210 and ps.plateCastHeight == 30)
    check("preset settings: base untouched", base.energyHeight == 25)
    local pb = L.PresetSettings(L.PRESET_BLANK, L.STOCK_PROFILES, base)
    check("preset settings blank: nothing shown", not pb.showEnergy and not pb.showCombo and not pb.showPlayerHealth and not pb.moveEnemyCast)
    check("preset settings unknown: nil", L.PresetSettings("нет такого", L.STOCK_PROFILES, base) == nil)
    local adb = L.ApplyDefaults({ language = "en", minimapHide = true, presetPending = true })
    check("apply preset: stock", L.ApplyPreset(adb, "Только комбо поинты", L.STOCK_PROFILES) == true and adb.showEnergy == src.showEnergy
        and adb.language == "en" and adb.minimapHide == true)
    check("apply preset: blank", L.ApplyPreset(adb, L.PRESET_BLANK, L.STOCK_PROFILES) == true and adb.showCombo == false)
    check("apply preset: unknown refused", L.ApplyPreset(adb, "нет", L.STOCK_PROFILES) == false)
    -- 0.24.5: «Сбросить все настройки» — пустой аддон; язык, окно, профили — как были
    local bdb = L.ApplyDefaults({ language = "en", enabled = true, minimapHide = true, lastTab = 4,
        energyHeight = 20, ssLineColor = "00ff00", showEnergy = true, layout = { "enemy", "name", "cast", "energy", "health", "combo" } })
    bdb.profiles = { ["Мой"] = { data = {} } }
    L.BlankSettings(bdb)
    local stillOn = {}
    for _, k in ipairs(L.ProfileKeys()) do
        if bdb[k] == true and not (k:find("OverlayCombat$") or k:find("CombatOnly$")) then stillOn[#stillOn + 1] = k end
    end
    check("blank: every switch off (" .. table.concat(stillOn, ",") .. ")", #stillOn == 0)
    check("blank: rows off", not bdb.showEnergy and not bdb.showPlayerHealth and not bdb.showCombo and not bdb.moveEnemyCast and not bdb.moveEnemyName)
    check("blank: skills, buttons, sounds off", not bdb.ssEnabled and not bdb.evisEnabled and not bdb.kickEnabled and not bdb.kickButton
        and not bdb.energySound and not bdb.riposteBarTint and not bdb.killGlow and not bdb.ssOverlay)
    check("blank: bar texts none", bdb.energyText == "none" and bdb.playerHealthText == "none")
    check("blank: combat-only modifiers at defaults", bdb.ssOverlayCombat == true and bdb.energyCombatOnly == false)
    check("blank: other values default", bdb.energyHeight == L.DEFAULTS.energyHeight and bdb.ssLineColor == L.DEFAULTS.ssLineColor)
    check("blank: default layout", table.concat(bdb.layout, ",") == table.concat(L.DefaultLayout(), ","))
    check("blank: language, enabled, window state, profiles untouched", bdb.language == "en" and bdb.enabled == true
        and bdb.minimapHide == true and bdb.lastTab == 4 and bdb.profiles["Мой"] ~= nil)
end

local files = { "Logic.lua", "Util.lua", "Overlay.lua", "KickButtons.lua", "Damage.lua", "HUD.lua", "Preview.lua", "Options.lua", "Presets.lua", "Minimap.lua", "Core.lua" }
if io and io.open then
    for _, name in ipairs(files) do
        local f = io.open("Gazeline/" .. name, "r")
        if f then
            for line in f:lines() do
                if not line:match("^%s*%-%-") then
                    for lit in line:gmatch('"([^"]*)"') do
                        if lit:find("[\208\209]") then
                            local text = lit:gsub("\\n", "\n")
                            if not Loc.en[text] then missing[#missing + 1] = name .. ": " .. text end
                        end
                    end
                end
            end
            f:close()
        end
    end
    check("all Russian texts translated", #missing == 0)
    for _, m in ipairs(missing) do print("  no translation: " .. m) end
else
    print("(io.open недоступен — проверка полноты перевода пропущена)")
end

-- 1.0.0: служебные записи проверок удаляются при загрузке, остальное не трогается
do
    local db = L.ApplyDefaults({ fleeTypeCheck = { open = 3 }, fleeTrollCheck = {}, fleeEmoteCheck = {}, consumeCheck = {},
        errorLog = { { msg = "x", count = 1 } }, debugPlate = { info = "p" }, energyHeight = 17, version = L.DB_VERSION })
    check("retired keys removed", db.fleeTypeCheck == nil and db.fleeTrollCheck == nil and db.fleeEmoteCheck == nil and db.consumeCheck == nil)
    check("error log, /gz debug record and settings kept", type(db.errorLog) == "table" and db.debugPlate ~= nil and db.energyHeight == 17)
end

-- 2.0.0: настройки убранных вкладок «Дополнительно» и «Расходники» удаляются при загрузке
do
    local db = L.ApplyDefaults({ stealthFilter = true, stealthFilterStyle = "smoke", fleeLine = true, fleePercent = 30,
        combatHideChat = true, combatHideBar3 = true, hideInCombat = true, hideWithTarget = true, debugCombatHide = "x",
        consumeEnabled = true, consumeQueue = { { item = 1 } }, consumeLearned = { [1] = 2 }, consumePos = { "CENTER" },
        consumeIntroDone = true, consumeShowIcon = false, consumeSize = 40, debugInfo = "x", energyHeight = 17, version = 2 })
    local left = {}
    for k in pairs(db) do
        if k:find("^stealthFilter") or k:find("^flee") or k:find("^combatHide") or k:find("^consume")
            or k == "hideInCombat" or k == "hideWithTarget" or k == "debugCombatHide" or k == "debugInfo" then left[#left + 1] = k end
    end
    check("removed tabs: settings dropped (" .. table.concat(left, ",") .. ")", #left == 0 and db.energyHeight == 17)
    for k in pairs(L.DEFAULTS) do
        if k:find("^stealthFilter") or k:find("^flee") or k:find("^combatHide") or k:find("^consume") then left[#left + 1] = k end
    end
    check("removed tabs: no defaults left", #left == 0)
end

-- 2.0.0: последняя вкладка и открытые разделы — по ключу вкладки (номера сдвинулись)
do
    local function mig(t) return L.ApplyDefaults(t) end
    check("tab keys: old kick (10) -> kick", mig({ lastTab = 10 }).lastTab == L.TabIndex("kick"))
    check("tab keys: old gouge (12) -> gouge", mig({ lastTab = 12 }).lastTab == L.TabIndex("gouge"))
    check("tab keys: old spec page -> same skill", mig({ lastTab = 18 }).lastTab == L.TabIndex(L.SPEC_SKILLS[1].key))
    check("tab keys: old extras / consumables -> general", mig({ lastTab = 9 }).lastTab == 1 and mig({ lastTab = 11 }).lastTab == 1)
    check("tab keys: general stays", mig({ lastTab = 1 }).lastTab == 1 and mig({}).lastTab == 1)
    local sp = mig({ lastTab = 2, spoilers = { ["2:Ваше здоровье"] = true, ["10:Кнопка"] = true, ["9:Незаметность"] = true,
        ["12:Звук"] = false, ["x"] = true } }).spoilers
    check("tab keys: spoilers by key", sp["energy:Ваше здоровье"] == true and sp["kick:Кнопка"] == true
        and sp["gouge:Звук"] == false and sp["effects:Незаметность"] == nil and sp["9:Незаметность"] == nil and sp.x == nil)
    local once = mig({ lastTab = 10 })
    local again = L.ApplyDefaults(once)
    check("tab keys: migrated once", again.lastTab == L.TabIndex("kick") and again.tabKeys == true)
    local fresh = L.ApplyDefaults({ lastTab = 6, spoilers = { ["evis:Кнопка"] = true }, tabKeys = true })
    check("tab keys: new settings untouched", fresh.lastTab == 6 and fresh.spoilers["evis:Кнопка"] == true)
end

-- 1.1.0: единые настройки приёмов — засечка, цвет полосы энергии, кнопка
do
    local d = L.ApplyDefaults({})
    local ok = true
    for _, k in ipairs(L.SKILL_KEYS) do
        local sk = L.FindSpecSkill(k)
        if d[k .. "Marker"] ~= not (sk and sk.buttonOnly) or d[k .. "ButtonSize"] ~= 28 or d[k .. "ButtonShow"] ~= "visible"
            or type(d[k .. "BarColor"]) ~= "string" then ok = false end
    end
    check("skill defaults: marker on, size 28, show while visible", ok)
    check("skill defaults: only Riposte tints the bar", d.riposteBarTint == true and not d.ssBarTint and not d.evisBarTint
        and not d.shankBarTint and not d.kickBarTint)
    check("skill defaults: only Kick button on, next to cast bar", d.kickButton == true and not d.ssButton and not d.evisButton
        and not d.shankButton and not d.riposteButton and d.kickButtonBar == "cast" and d.ssButtonBar == "energy")
    local bad = L.ApplyDefaults({ ssButtonBar = "nope", evisButtonShow = 3, shankBarColor = "zz", riposteBarColor = "FF00AA" })
    check("skill settings validated", bad.ssButtonBar == "energy" and bad.evisButtonShow == "visible"
        and bad.shankBarColor == L.DEFAULTS.shankBarColor and bad.riposteBarColor == "ff00aa")
    check("button bars and show lists", L.FindButtonBar("cast") ~= nil and L.FindButtonBar("x") == nil
        and L.FindButtonShow("lit") ~= nil and L.FindButtonShow("x") == nil)
end

-- середина полосы от низа неймплейта: полоса врага — над кастбаром на месте игры
do
    local db = L.ApplyDefaults({})
    check("bar center: enemy", L.BarCenterY(db, "enemy", 20, true, 10, 2, 12) == 18)
    check("bar center: unknown bar is nil", L.BarCenterY(db, "nope", 20, true, 10, 2, 12) == nil)
    local st = L.HudStack(db, 20, true)
    local want
    for _, it in ipairs(st.above) do if it.key == "energy" then want = 10 + 2 + 12 + it.y + it.h / 2 end end
    for _, it in ipairs(st.below) do if it.key == "energy" then want = 10 + 2 - it.y - it.h / 2 end end
    check("bar center: energy from the stack", want ~= nil and L.BarCenterY(db, "energy", 20, true, 10, 2, 12) == want)
    local hidden = L.ApplyDefaults({ showEnergy = false })
    check("bar center: hidden bar is nil", L.BarCenterY(hidden, "energy", 20, true, 10, 2, 12) == nil)
    local gameCast = L.ApplyDefaults({ moveEnemyCast = false })
    check("bar center: cast where the game puts it", L.BarCenterY(gameCast, "cast", 20, true, 10, 2, 12) == 5)
    local p, rp, x, y = L.SkillButtonAnchor(18, 30, -4)
    check("skill button anchor", p == "CENTER" and rp == "BOTTOM" and x == 30 and y == 14 and L.SkillButtonAnchor(nil, 1, 1) == nil)
end

-- вид кнопки: прячется вместе с засечкой; серая, пока не горит; «Пока горит» — только горящая
do
    local function look(...) local a, b = L.SkillButtonLook(...); return a .. "/" .. tostring(b) end
    check("button look: marker hidden", look("visible", false, true) == "hide/false" and look("always", false, true) == "hide/false")
    check("button look: visible", look("visible", true, false) == "grey/false" and look("visible", true, true) == "ready/false"
        and look("visible", nil, nil) == "ready/false")
    check("button look: lit only", look("lit", true, false) == "hide/false" and look("lit", true, true) == "ready/false"
        and look("lit", nil, nil) == "ready/true")
end

-- 1.1.0: сдвиг Kick считался от кастбара на месте игры — пересчёт, чтобы кнопка осталась на месте
do
    local moved = { "combo", "energy", "name", "enemy", "health", "cast" } -- кастбар ниже здоровья героя
    local old = L.ApplyDefaults({ kickButtonY = -18, kickButtonX = 92, buttonOffsetsCentered = true, moveEnemyCast = true,
        layout = moved, version = L.DB_VERSION })
    -- на месте: середина кастбара + новый сдвиг = середина кастбара на месте игры + старый сдвиг (±1 — округление)
    local function samePlace(db, oldY)
        local castH = L.PlateHeights(db)
        local _, enemyH = L.PreviewBar(db)
        local center = L.BarCenterY(db, "cast", 20 * db.comboScale / 100, true, castH, L.PLATE_CAST_GAP, enemyH)
        return db.kickButtonY ~= oldY and math.abs(center + db.kickButtonY - (castH / 2 + oldY)) <= 1
    end
    check("kick bar migration: same place on screen", old.kickButtonBar == "cast" and samePlace(old, -18) and old.kickButtonX == 92)
    local again = L.ApplyDefaults(old)
    check("kick bar migration: once", again.kickButtonY == old.kickButtonY)
    local fresh = L.ApplyDefaults({})
    check("kick bar migration: not for new settings", fresh.kickButtonY == L.DEFAULTS.kickButtonY)
    local stay = L.ApplyDefaults({ kickButtonY = -18, buttonOffsetsCentered = true, moveEnemyCast = false })
    check("kick bar migration: cast not moved — no change", stay.kickButtonY == -18)
    -- профиль до 1.1.0 (без kickButtonBar) — тот же пересчёт
    local db = L.ApplyDefaults({})
    L.ApplyProfile(db, { kickButtonY = -18, moveEnemyCast = true, layout = moved })
    check("kick bar migration: old profile", samePlace(db, -18))
    local db2 = L.ApplyDefaults({})
    L.ApplyProfile(db2, { kickButtonY = -18, kickButtonBar = "cast", moveEnemyCast = true, layout = moved })
    check("kick bar migration: new profile kept", db2.kickButtonY == -18)
end

-- предпросмотр: засечки, кнопки и цвет полосы — как в игре
do
    local db = L.ApplyDefaults({})
    local st = L.PreviewSkillStates({ energy = 50, combo = 2, riposte = false, kick = true }, db)
    check("preview states: ss lit at 50", st.ss.active and st.ss.lit == (50 >= L.FALLBACK_COST))
    check("preview states: evis needs combo", st.evis.active == (2 >= db.evisMinCombo))
    check("preview states: riposte only in window, kick while casting", st.riposte.active == false and st.kick.active == true)
    db.riposteEnabled = false
    check("preview states: disabled skill hidden", L.PreviewSkillStates({ riposte = true }, db).riposte.active == false)
    local t = L.ApplyDefaults({ ssBarTint = true, kickBarTint = true })
    local lit = L.PreviewSkillStates({ energy = 100, combo = 5, riposte = true, kick = true }, t)
    check("preview tint: topmost wins", L.PreviewTintKey(lit, t) == "kick")
    check("preview tint: only shown skills", L.PreviewTintKey(lit, t, { ss = true }) == "ss")
    local dark = L.PreviewSkillStates({ energy = 0, combo = 5, riposte = true, kick = false }, t)
    check("preview tint: riposte in window even without energy", L.PreviewTintKey(dark, t) == "riposte")
    check("preview tint: none", L.PreviewTintKey(L.PreviewSkillStates({ energy = 0 }, L.ApplyDefaults({})), L.ApplyDefaults({})) == nil)
end

-- 1.2.0: Парализующий удар
do
    local d = L.ApplyDefaults({})
    check("gouge: off by default, tick always", d.gougeEnabled == false and d.gougeShow == "always" and d.gougeMarker == true)
    check("gouge: button, bar color and overlay off", d.gougeButton == false and d.gougeBarTint == false
        and d.gougeOverlay == false and d.gougeBarColor == "ffd23f" and d.gougeLineColor == "ffd23f")
    check("gouge: show validated", L.ApplyDefaults({ gougeShow = "nope" }).gougeShow == "always"
        and L.ApplyDefaults({ gougeShow = "cast" }).gougeShow == "cast")
    check("gouge: before kick (and the 1.7.0 skills)", L.SKILL_KEYS[#L.SKILL_KEYS - 1 - #L.SPEC_SKILLS] == "gouge"
        and L.SKILL_KEYS[#L.SKILL_KEYS] == "kick")
    check("gouge: tab", L.TABS[L.TabForSkill("gouge")].requires == "gougeEnabled" and L.TabForSkill("gouge") == 10)
    local always = L.ApplyDefaults({ gougeEnabled = true })
    local cast = L.ApplyDefaults({ gougeEnabled = true, gougeShow = "cast" })
    local quiet = { energy = 50, kick = false }
    local casting = { energy = 50, kick = true }
    check("gouge: always visible", L.PreviewSkillStates(quiet, always).gouge.active == true
        and L.PreviewSkillStates(quiet, always).gouge.lit == true)
    check("gouge: cast mode only while casting", L.PreviewSkillStates(quiet, cast).gouge.active == false
        and L.PreviewSkillStates(casting, cast).gouge.active == true)
    check("gouge: lit from 45 energy", L.PreviewSkillStates({ energy = 44 }, always).gouge.lit == false)
    check("gouge: overlay", L.PreviewOverlayOn("gouge", quiet, L.ApplyDefaults({ gougeEnabled = true, gougeOverlay = true })) == true
        and L.PreviewOverlayOn("gouge", quiet, L.ApplyDefaults({ gougeEnabled = true, gougeOverlay = true, gougeShow = "cast" })) == false)
    check("gouge: preview cast steps in cast mode", L.PreviewScene("gouge", 0, cast).kick == true)
    check("tint levels below ticks", #L.SKILL_KEYS * 2 < L.MARKER_LEVEL)
end

-- 1.3.0: Удар по почкам и Рваная рана — добивания с порогом комбо-поинтов
do
    local d = L.ApplyDefaults({})
    check("finishers: off by default", d.kidneyEnabled == false and d.ruptureEnabled == false)
    check("finishers: thresholds 1 and 5", d.kidneyMinCombo == 1 and d.ruptureMinCombo == 5)
    check("finishers: button, tint, sound and overlay off", not d.kidneyButton and not d.ruptureButton and not d.kidneyBarTint
        and not d.ruptureBarTint and not d.kidneySound and not d.ruptureSound and not d.kidneyOverlay and not d.ruptureOverlay)
    check("finishers: colors", d.kidneyBarColor == "2ee6c8" and d.ruptureBarColor == "ff4f9a"
        and d.kidneyLineColor == "2ee6c8" and d.ruptureLineColor == "ff4f9a")
    check("finishers: threshold clamped", L.ApplyDefaults({ kidneyMinCombo = 9 }).kidneyMinCombo == 5
        and L.ApplyDefaults({ ruptureMinCombo = 0 }).ruptureMinCombo == 1)
    check("finishers: tabs", L.TabForSkill("kidney") == 11 and L.TabForSkill("rupture") == 12
        and L.TABS[11].requires == "kidneyEnabled" and L.TABS[12].requires == "ruptureEnabled")
    local db = L.ApplyDefaults({ kidneyEnabled = true, ruptureEnabled = true })
    local st = L.PreviewSkillStates({ energy = 30, combo = 3 }, db)
    check("finishers: kidney from 1 point, rupture from 5", st.kidney.active == true and st.rupture.active == false)
    check("finishers: lit from 25 energy", st.kidney.lit == true
        and L.PreviewSkillStates({ energy = 24, combo = 5 }, db).rupture.lit == false
        and L.PreviewSkillStates({ energy = 24, combo = 5 }, db).rupture.active == true)
    db.kidneyOverlay, db.ruptureOverlay = true, true
    check("finishers: overlay by threshold", L.PreviewOverlayOn("kidney", { energy = 30, combo = 1 }, db) == true
        and L.PreviewOverlayOn("rupture", { energy = 30, combo = 4 }, db) == false
        and L.PreviewOverlayOn("rupture", { energy = 30, combo = 5 }, db) == true)
    db.ruptureMinCombo = 3
    check("finishers: preview combo from threshold", L.PreviewScene("rupture", 0, db).combo == 3
        and L.PreviewScene("kidney", 0, db).combo == 1)
    check("finishers: in preview parts", L.PreviewParts("kidney").markers.kidney == true
        and L.PreviewParts("rupture").skillBtns.rupture == true and L.PreviewParts(nil).markers.rupture == true)
end

-- 1.4.0: Мясорубка (с 1 поинта) и Ослабление доспеха (с 5)
do
    local d = L.ApplyDefaults({})
    check("snd/expose: off by default", d.sndEnabled == false and d.exposeEnabled == false)
    check("snd/expose: thresholds 1 and 5", d.sndMinCombo == 1 and d.exposeMinCombo == 5)
    check("snd/expose: tick and glow on", d.sndMarker == true and d.exposeMarker == true and d.sndGlow == true and d.exposeGlow == true)
    check("snd/expose: button, tint, sound and overlay off", not d.sndButton and not d.exposeButton and not d.sndBarTint
        and not d.exposeBarTint and not d.sndSound and not d.exposeSound and not d.sndOverlay and not d.exposeOverlay)
    check("snd/expose: colors", d.sndBarColor == "7dff3a" and d.exposeBarColor == "4f6bff"
        and d.sndLineColor == "7dff3a" and d.exposeLineColor == "4f6bff" and d.sndGlowColor == "7dff3a"
        and d.exposeGlowColor == "4f6bff")
    check("snd/expose: threshold clamped", L.ApplyDefaults({ sndMinCombo = 9 }).sndMinCombo == 5
        and L.ApplyDefaults({ exposeMinCombo = 0 }).exposeMinCombo == 1)
    check("snd/expose: tabs", L.TabForSkill("snd") == 13 and L.TabForSkill("expose") == 14
        and L.TABS[13].requires == "sndEnabled" and L.TABS[14].requires == "exposeEnabled")
    check("snd/expose: ids", L.SND_IDS[1] == 6774 and #L.SND_IDS == 2 and L.EXPOSE_IDS[1] == 11198 and #L.EXPOSE_IDS == 5
        and L.SND_FALLBACK_COST == 25 and L.EXPOSE_FALLBACK_COST == 25)
    local db = L.ApplyDefaults({ sndEnabled = true, exposeEnabled = true })
    local st = L.PreviewSkillStates({ energy = 30, combo = 1 }, db)
    check("snd/expose: snd from 1 point, expose from 5", st.snd.active == true and st.snd.lit == true and st.expose.active == false)
    st = L.PreviewSkillStates({ energy = 24, combo = 5 }, db)
    check("snd/expose: lit from 25 energy", st.expose.active == true and st.expose.lit == false and st.snd.lit == false)
    db.sndOverlay, db.exposeOverlay = true, true
    check("snd/expose: overlay by threshold", L.PreviewOverlayOn("snd", { energy = 30, combo = 1 }, db) == true
        and L.PreviewOverlayOn("expose", { energy = 30, combo = 4 }, db) == false
        and L.PreviewOverlayOn("expose", { energy = 30, combo = 5 }, db) == true
        and L.PreviewOverlayOn("snd", { energy = 30, combo = 0 }, db) == false)
    db.exposeMinCombo = 2
    check("snd/expose: preview combo from threshold", L.PreviewScene("expose", 0, db).combo == 2
        and L.PreviewScene("snd", 0, db).combo == 1)
    check("snd/expose: in preview parts", L.PreviewParts("snd").markers.snd == true
        and L.PreviewParts("expose").skillBtns.expose == true and L.PreviewParts(nil).markers.expose == true)
    check("snd/expose: goto and tips", L.PREVIEW_GOTO.sndBtn[1] == "snd" and L.PREVIEW_GOTO.expose[2] == "Засечка на шкале энергии"
        and L.PREVIEW_TIPS.snd ~= nil and L.PREVIEW_TIPS.exposeBtn ~= nil)
    db.sndEnabled = false
    check("snd/expose: off hides", L.PreviewSkillStates({ energy = 60, combo = 5 }, db).snd.active == false
        and L.PreviewOverlayOn("snd", { energy = 60, combo = 5 }, db) == false)
end

-- 1.5.0: Удар в спину — 60 энергии, нужен кинжал в правой руке
do
    local d = L.ApplyDefaults({})
    check("backstab: off by default, tick and glow on", d.backstabEnabled == false and d.backstabMarker == true and d.backstabGlow == true)
    check("backstab: button, tint, sound and overlay off", not d.backstabButton and not d.backstabBarTint
        and not d.backstabSound and not d.backstabOverlay)
    check("backstab: colors", d.backstabBarColor == "f0f0f0" and d.backstabLineColor == "f0f0f0" and d.backstabGlowColor == "f0f0f0")
    check("backstab: ids and cost", L.BACKSTAB_IDS[1] == 25300 and L.BACKSTAB_IDS[9] == 53 and #L.BACKSTAB_IDS == 18
        and L.BACKSTAB_FALLBACK_COST == 60)
    check("backstab: tab", L.TabForSkill("backstab") == 15 and L.TABS[15].requires == "backstabEnabled" and L.TABS[15].icon == 132090)
    check("backstab: dagger", L.IsDagger(2, 15) == true and L.IsDagger(2, 4) == false and L.IsDagger(4, 15) == false
        and L.IsDagger(nil, nil) == false)
    local db = L.ApplyDefaults({ backstabEnabled = true })
    check("backstab: lit from 60 energy", L.PreviewSkillStates({ energy = 60 }, db).backstab.lit == true
        and L.PreviewSkillStates({ energy = 59 }, db).backstab.lit == false
        and L.PreviewSkillStates({ energy = 0, combo = 0 }, db).backstab.active == true)
    db.backstabOverlay = true
    check("backstab: overlay", L.PreviewOverlayOn("backstab", { energy = 60 }, db) == true
        and L.PreviewOverlayOn("backstab", { energy = 59 }, db) == false)
    check("backstab: in preview parts", L.PreviewParts("backstab").markers.backstab == true
        and L.PreviewParts("backstab").skillBtns.backstab == true and L.PreviewParts(nil).markers.backstab == true)
    check("backstab: goto and tips", L.PREVIEW_GOTO.backstabBtn[1] == "backstab" and L.PREVIEW_GOTO.backstab[1] == "backstab"
        and L.PREVIEW_TIPS.backstab ~= nil and L.PREVIEW_TIPS.backstabBtn ~= nil)
    db.backstabEnabled = false
    check("backstab: off hides", L.PreviewSkillStates({ energy = 100 }, db).backstab.active == false
        and L.PreviewOverlayOn("backstab", { energy = 100 }, db) == false)
    check("backstab: tint order below evis", L.PreviewTintKey({ backstab = { active = true, lit = true },
        evis = { active = true, lit = true } }, { backstabBarTint = true, evisBarTint = true }) == "evis")
end

-- 1.7.0: приёмы по описанию (L.SPEC_SKILLS): Гаррота, Внезапный удар, Подлый трюк, Ошеломление, Ослепление
do
    local d = L.ApplyDefaults({})
    local keys = {}
    for _, sk in ipairs(L.SPEC_SKILLS) do keys[#keys + 1] = sk.key end
    check("spec: skills", table.concat(keys, ",") == "garrote,ambush,cheapshot,sap,blind,bladeflurry,adrenaline,mutilate,coldblood,hemorrhage,ghostly,deathmark,premeditation,preparation")
    check("spec: data complete", (function()
        local seen = {}
        for _, sk in ipairs(L.SPEC_SKILLS) do
            if seen[sk.key] or L.SKILL_BAR_COLORS[sk.key] ~= sk.color then return false end
            seen[sk.key] = true
            if type(sk.ids) ~= "table" or #sk.ids == 0 or type(sk.cost) ~= "number" or not L.HexToRGB(sk.color)
                or type(sk.icon) ~= "number" or not L.FindOverlayTexture(sk.tex) or not L.FindOverlayPosition(sk.pos)
                or type(sk.note) ~= "string" or type(sk.button) ~= "string" or type(sk.btn[2]) ~= "string" then return false end
            if sk.buttonOnly then
                if type(sk.buttonNote) ~= "string" or sk.marker or sk.tick then return false end
            elseif type(sk.marker) ~= "string" or type(sk.tick[1]) ~= "string" then return false end
            local grp = false
            for _, g in ipairs(L.SKILL_GROUPS) do if g.key == sk.group then grp = true end end
            if not grp then return false end
        end
        return true
    end)())
    check("spec: defaults (off, tick and glow on, the rest off)", (function()
        for _, sk in ipairs(L.SPEC_SKILLS) do
            local p = sk.key
            local bo = sk.buttonOnly == true -- 1.8.0: без засечки, кнопка сразу включена
            if d[p .. "Enabled"] ~= false or d[p .. "Marker"] ~= not bo or d[p .. "Glow"] ~= true or d[p .. "Sound"] ~= false
                or d[p .. "Button"] ~= bo or d[p .. "BarTint"] ~= false or d[p .. "Overlay"] ~= false
                or d[p .. "MarkerStyle"] ~= "pip" or d[p .. "LineColor"] ~= sk.color or d[p .. "GlowColor"] ~= sk.color
                or d[p .. "BarColor"] ~= sk.color or d[p .. "ButtonBar"] ~= "energy" then return false end
            if (d[p .. "StealthOnly"] == true) ~= (sk.stealth == true) then return false end
        end
        return true
    end)())
    check("spec: stealth checkbox only for stealth openers", d.garroteStealthOnly == true and d.ambushStealthOnly == true
        and d.cheapshotStealthOnly == true and d.sapStealthOnly == true and d.blindStealthOnly == nil
        and d.premeditationStealthOnly == true and d.preparationStealthOnly == nil)
    check("spec: data", L.FindSpecSkill("garrote").cost == 50 and L.FindSpecSkill("ambush").cost == 60
        and L.FindSpecSkill("ambush").dagger and L.FindSpecSkill("cheapshot").cost == 60 and L.FindSpecSkill("sap").cost == 65
        and L.FindSpecSkill("sap").idleTarget and L.FindSpecSkill("blind").cost == 30 and L.FindSpecSkill("blind").cooldown
        and L.FindSpecSkill("blind").reagent == 5530 and L.FindSpecSkill("garrote").ids[6] == 703
        and L.FindSpecSkill("blind").ids[1] == 2094 and L.FindSpecSkill("nope") == nil)
    check("spec: validated", (function()
        local db = L.ApplyDefaults({ garroteGlowColor = "zz", garroteLineColor = "ABCDEF", garroteMarkerStyle = "nope",
            garroteGlowWidth = 99, garroteGlowBright = 1, garroteSoundId = -5 })
        return db.garroteGlowColor == "c02d4a" and db.garroteLineColor == "abcdef" and db.garroteMarkerStyle == "pip"
            and db.garroteGlowWidth == 24 and db.garroteGlowBright == 25 and db.garroteSoundId == 8960
    end)())
    check("spec: tabs and overlays", (function()
        for i, sk in ipairs(L.SPEC_SKILLS) do
            local t = L.TABS[15 + i]
            if not (t and t.key == sk.key and t.side and t.requires == sk.key .. "Enabled" and t.icon == sk.icon) then return false end
            local o
            for _, ov in ipairs(L.OVERLAYS) do if ov.key == sk.key then o = ov end end
            if not (o and o.tex == sk.tex and o.soundKey == sk.key .. "Sound") then return false end
            if L.PREVIEW_GOTO[sk.key .. "Btn"][2] ~= "Кнопка" then return false end
            if sk.buttonOnly then
                if L.PREVIEW_GOTO[sk.key] or L.PREVIEW_TIPS[sk.key] or L.PreviewParts(sk.key).markers[sk.key] then return false end
            elseif L.PREVIEW_GOTO[sk.key][2] ~= "Засечка на шкале энергии" or not L.PreviewParts(sk.key).markers[sk.key] then
                return false
            end
            if not (L.PreviewParts(sk.key).skillBtns[sk.key] and L.PreviewParts(nil).skillBtns[sk.key]) then return false end
        end
        return true
    end)())
    check("spec: tint colors", L.COLORS.garroteLit[1] > 0.75 and L.COLORS.garroteDim[1] < L.COLORS.garroteLit[1] and L.COLORS.blindLit[4] == 1)
    local g = { known = true, stealthed = true, dagger = true, targetInCombat = false }
    local function act(key, db, over)
        local c = {}
        for k, v in pairs(g) do c[k] = v end
        for k, v in pairs(over or {}) do c[k] = v end
        return L.SpecSkillActive(L.FindSpecSkill(key), db, c)
    end
    local db = L.ApplyDefaults({ garroteEnabled = true, ambushEnabled = true, sapEnabled = true, blindEnabled = true })
    check("spec: active when all met", act("garrote", db) and act("ambush", db) and act("sap", db) and act("blind", db))
    check("spec: off or unknown hides", not act("cheapshot", db) and not act("garrote", db, { known = false }))
    check("spec: stealth only", not act("garrote", db, { stealthed = false }) and act("garrote", db, { stealthed = nil })
        and act("blind", db, { stealthed = false }))
    db.garroteStealthOnly = false
    check("spec: stealth checkbox off — always", act("garrote", db, { stealthed = false }))
    check("spec: ambush needs dagger", not act("ambush", db, { dagger = false }) and act("ambush", db, { dagger = nil }))
    db.ambushStealthOnly = false
    check("spec: ambush unchecked still needs dagger", not act("ambush", db, { stealthed = false, dagger = false }))
    check("spec: sap target out of combat", not act("sap", db, { targetInCombat = true }) and act("sap", db, { targetInCombat = nil }))
    db.sapStealthOnly = false
    check("spec: sap unchecked still needs idle target", act("sap", db, { stealthed = false })
        and not act("sap", db, { stealthed = false, targetInCombat = true }))
    check("spec: reagent", L.ReagentMissing(0) == true and L.ReagentMissing(3) == false and L.ReagentMissing(nil) == false
        and L.ReagentMissing("x") == false)
    check("spec: preview states", L.PreviewSkillStates({ energy = 50 }, db).garrote.lit == true
        and L.PreviewSkillStates({ energy = 49 }, db).garrote.lit == false
        and L.PreviewSkillStates({ energy = 0 }, db).garrote.active == true
        and L.PreviewSkillStates({ energy = 100 }, db).cheapshot.active == false)
    db.blindOverlay = true
    check("spec: preview overlay", L.PreviewOverlayOn("blind", { energy = 30 }, db) == true
        and L.PreviewOverlayOn("blind", { energy = 29 }, db) == false and L.PreviewOverlayOn("garrote", { energy = 100 }, db) == false)
    check("spec: preview key", L.PreviewOverlayKey("sap") == "sap")
    check("spec: tint order — before kick", L.PreviewTintKey({ blind = { active = true, lit = true },
        gouge = { active = true, lit = true }, kick = { active = true, lit = true } },
        { blindBarTint = true, gougeBarTint = true, kickBarTint = true }) == "kick"
        and L.PreviewTintKey({ blind = { active = true, lit = true }, gouge = { active = true, lit = true } },
        { blindBarTint = true, gougeBarTint = true }) == "blind")
    check("spec: marker level", L.MARKER_LEVEL == 2 * #L.SKILL_KEYS + 2 and #L.SKILL_KEYS == 25 and L.MARKER_LEVEL == 52)
    check("spec: in skills tab", (function()
        for _, skill in ipairs(L.SKILLS) do
            if skill.key == "blind" then return skill.group == "general" and skill.enabledKey == "blindEnabled" and skill.spec ~= nil end
        end
        return false
    end)())
end

-- 1.8.0: Шквал клинков (перезарядка + энергия) и Выброс адреналина (только кнопка и оверлей)
do
    local bf, ar = L.FindSpecSkill("bladeflurry"), L.FindSpecSkill("adrenaline")
    check("combat: data", bf.group == "combat" and bf.cost == 25 and bf.cooldown and bf.ids[1] == 13877 and not bf.stealth
        and ar.group == "combat" and ar.buttonOnly and ar.cooldown and ar.ids[1] == 13750 and ar.cost == 0)
    local d = L.ApplyDefaults({})
    check("combat: adrenaline button on, no tick or tint", d.adrenalineEnabled == false and d.adrenalineButton == true
        and d.adrenalineMarker == false and d.adrenalineBarTint == false and d.adrenalineOverlay == false)
    local forced = L.ApplyDefaults({ adrenalineMarker = true, adrenalineBarTint = true })
    check("combat: adrenaline tick and tint stay off", forced.adrenalineMarker == false and forced.adrenalineBarTint == false)
    check("combat: blade flurry like others", d.bladeflurryMarker == true and d.bladeflurryButton == false)
    local db = L.ApplyDefaults({ bladeflurryEnabled = true, adrenalineEnabled = true, adrenalineOverlay = true })
    local st = L.PreviewSkillStates({ energy = 0 }, db)
    check("combat: adrenaline lit in preview", st.adrenaline.active == true and st.adrenaline.lit == true
        and st.bladeflurry.lit == false and L.PreviewSkillStates({ energy = 25 }, db).bladeflurry.lit == true)
    check("combat: adrenaline overlay in preview", L.PreviewOverlayOn("adrenaline", { energy = 0 }, db) == true)
    check("combat: adrenaline never tints", L.PreviewTintKey(st, db) == nil)
    check("combat: tabs", L.TABS[21].key == "bladeflurry" and L.TABS[22].key == "adrenaline" and L.TABS[22].icon == 136206)
end

-- 1.9.0: Расправа (кинжал, 60 энергии) и Хладнокровие (только кнопка)
do
    local mu, cb = L.FindSpecSkill("mutilate"), L.FindSpecSkill("coldblood")
    check("assassination: data", mu.group == "assassination" and mu.cost == 60 and mu.dagger and not mu.stealth
        and mu.ids[3] == 399956 and #mu.ids == 3 and cb.group == "assassination" and cb.buttonOnly and cb.cooldown and cb.ids[1] == 14177)
    local d = L.ApplyDefaults({})
    check("assassination: defaults", d.mutilateEnabled == false and d.mutilateMarker == true and d.mutilateButton == false
        and d.coldbloodButton == true and d.coldbloodMarker == false)
    local db = L.ApplyDefaults({ mutilateEnabled = true })
    local c = { known = true, dagger = false }
    check("assassination: mutilate needs dagger", L.SpecSkillActive(mu, db, c) == false
        and L.SpecSkillActive(mu, db, { known = true, dagger = true }) == true)
    check("assassination: mutilate lit at 60", L.PreviewSkillStates({ energy = 60 }, db).mutilate.lit == true
        and L.PreviewSkillStates({ energy = 59 }, db).mutilate.lit == false)
    check("assassination: section has skills", (function()
        local n = 0
        for _, sk in ipairs(L.SKILLS) do if sk.group == "assassination" then n = n + 1 end end
        return n == 2
    end)())
end

-- 1.10.0: «Скрытность» — Кровоизлияние, Призрачный удар, Метка смерти, Умысел, Подготовка
do
    local F = L.FindSpecSkill
    check("subtlety: data", F("hemorrhage").cost == 35 and not F("hemorrhage").cooldown and F("hemorrhage").ids[1] == 16511
        and F("ghostly").cost == 40 and F("ghostly").cooldown and F("deathmark").cost == 25 and F("deathmark").cooldown
        and F("deathmark").minCombo == 1 and F("deathmark").ids[1] == 1316709 and #F("deathmark").ids == 4
        and F("premeditation").buttonOnly and F("premeditation").stealth and F("preparation").buttonOnly
        and not F("preparation").stealth and F("preparation").ids[1] == 14185)
    local d = L.ApplyDefaults({})
    check("subtlety: defaults", d.deathmarkMinCombo == 1 and d.hemorrhageMarker == true and d.premeditationButton == true
        and d.preparationMarker == false and d.ghostlyEnabled == false)
    check("subtlety: min combo clamped", L.ApplyDefaults({ deathmarkMinCombo = 9 }).deathmarkMinCombo == 5
        and L.ApplyDefaults({ deathmarkMinCombo = 0 }).deathmarkMinCombo == 1)
    local db = L.ApplyDefaults({ deathmarkEnabled = true, deathmarkMinCombo = 3, deathmarkOverlay = true, premeditationEnabled = true })
    check("subtlety: death mark from chosen combo", L.PreviewSkillStates({ energy = 100, combo = 2 }, db).deathmark.active == false
        and L.PreviewSkillStates({ energy = 100, combo = 3 }, db).deathmark.active == true
        and L.PreviewSkillStates({ energy = 24, combo = 3 }, db).deathmark.lit == false)
    check("subtlety: death mark overlay", L.PreviewOverlayOn("deathmark", { energy = 25, combo = 3 }, db) == true
        and L.PreviewOverlayOn("deathmark", { energy = 25, combo = 2 }, db) == false)
    check("subtlety: death mark preview combo from threshold", L.PreviewScene("deathmark", 0, db).combo == 3)
    local pm = F("premeditation")
    check("subtlety: premeditation only in stealth", L.SpecSkillActive(pm, db, { known = true, stealthed = false }) == false
        and L.SpecSkillActive(pm, db, { known = true, stealthed = true }) == true)
    db.premeditationStealthOnly = false
    check("subtlety: premeditation unchecked — always", L.SpecSkillActive(pm, db, { known = true, stealthed = false }) == true)
    check("subtlety: section has five", (function()
        local n = 0
        for _, sk in ipairs(L.SKILLS) do if sk.group == "subtlety" then n = n + 1 end end
        return n == 5 and #L.SKILLS == 25
    end)())
end

-- 2.0.0: сэйвы — вкладка «Сэйвы», условие (порог здоровья + готовность), миграция с «Полос»
do
    check("saves: five in order", #L.SAVES == 5 and L.SAVE_KEYS[1] == "evasion" and L.SAVE_KEYS[2] == "vanish"
        and L.SAVE_KEYS[3] == "sprint" and L.SAVE_KEYS[4] == "potion" and L.SAVE_KEYS[5] == "healthstone")
    check("saves: find", L.FindSave("vanish").enabledKey == "vanishEnabled" and L.FindSave("ss") == nil)
    local fresh = L.ApplyDefaults({})
    check("saves: off by default, button on, at health bar", fresh.evasionEnabled == false and fresh.potionEnabled == false
        and fresh.vanishButton == true and fresh.sprintButtonBar == "health" and fresh.potionButtonSize == 28)
    check("saves: overlay on, sound off by default", fresh.evasionOverlay == true and fresh.vanishOverlay == true
        and fresh.evasionSound == false and fresh.potionSoundId == 8959)
    check("saves: ranges", L.ApplyDefaults({ vanishButtonHealth = 200, sprintButtonSize = 2 }).vanishButtonHealth == 100
        and L.ApplyDefaults({ sprintButtonSize = 2 }).sprintButtonSize == 16)
    check("saves: bad bar -> health", L.ApplyDefaults({ vanishButtonBar = "nope" }).vanishButtonBar == "health"
        and L.ApplyDefaults({ vanishButtonBar = "energy" }).vanishButtonBar == "energy")

    -- готовность
    local ev, pot = L.FindSave("evasion"), L.FindSave("potion")
    check("save ready: spell", L.SaveReady(ev, { known = true, cooldownReady = true })
        and L.SaveReady(ev, { known = true }) -- перезарядка неизвестна — готов
        and not L.SaveReady(ev, { known = true, cooldownReady = false })
        and not L.SaveReady(ev, { known = false }) and not L.SaveReady(ev, nil))
    check("save ready: potion", L.SaveReady(pot, { item = 118, count = 3 })
        and L.SaveReady(pot, { item = 118 }) -- число неизвестно — готов
        and not L.SaveReady(pot, { item = 118, count = 0 })
        and not L.SaveReady(pot, { item = 118, count = 2, onCooldown = true })
        and not L.SaveReady(pot, { item = 0, count = 2 }))

    -- условие
    local db = { enabled = true, evasionEnabled = true, evasionButtonHealth = 50 }
    check("save condition: below threshold", L.SaveCondition(db, "evasion", 0.4, true) == true
        and L.SaveCondition(db, "evasion", 0.6, true) == false)
    check("save condition: hidden health -> nil", L.SaveCondition(db, "evasion", nil, true) == nil)
    check("save condition: not ready / off", L.SaveCondition(db, "evasion", 0.1, false) == false
        and L.SaveCondition({ enabled = true, evasionEnabled = false, evasionButtonHealth = 50 }, "evasion", 0.1, true) == false
        and L.SaveCondition({ enabled = false, evasionEnabled = true, evasionButtonHealth = 50 }, "evasion", 0.1, true) == false)

    -- миграция: «Ускользание» и зелье с «Полос»
    local m = L.ApplyDefaults({ version = 2, evasionButton = true, evasionButtonHealth = 70, potionButton = false,
        potionButtonHealth = 100 })
    check("migrate saves: evasion on keeps threshold", m.evasionEnabled == true and m.evasionButton == true
        and m.evasionButtonHealth == 70 and m.evasionOverlay == false)
    check("migrate saves: potion off gets new threshold", m.potionEnabled == false and m.potionButton == true
        and m.potionButtonHealth == 40 and m.potionOverlay == false)
    check("migrate saves: vanish untouched", m.vanishEnabled == false and m.vanishOverlay == true)
    L.ApplyDefaults(m)
    check("migrate saves: once", m.evasionEnabled == true and m.evasionOverlay == false)
    m.evasionOverlay = true
    L.ApplyDefaults(m)
    check("migrate saves: later changes kept", m.evasionOverlay == true)

    -- старый профиль (до 2.0.0) — так же, как при входе
    local pdb = L.ApplyDefaults({})
    pdb.evasionEnabled, pdb.evasionOverlay = false, true
    L.ApplyProfile(pdb, { evasionButton = true, evasionButtonHealth = 60 })
    check("migrate saves: old profile", pdb.evasionEnabled == true and pdb.evasionButtonHealth == 60
        and pdb.evasionOverlay == false)
    local snap = L.MakeProfile(pdb)
    check("saves in profiles", snap.evasionEnabled == true and snap.vanishButtonBar == "health"
        and snap.potionButtonHealth ~= nil)

    -- вкладки
    local st = L.SAVES_TAB
    check("saves tab: bottom, after skills", st == 30 and L.TABS[st].key == "saves" and not L.TABS[st].side)
    check("save tabs: side, need enabled", L.TABS[31].key == "evasion" and L.TABS[34].key == "potion"
        and L.TabVisible(L.TABS[32], { vanishEnabled = true }) and not L.TabVisible(L.TABS[32], { vanishEnabled = false }))
    check("save tabs: hidden -> saves", L.ResolveTab(33, { sprintEnabled = false }) == st
        and L.ResolveTab(33, { sprintEnabled = true }) == 33 and L.ResolveTab(6, { evisEnabled = false }) == L.SKILLS_TAB)
    check("save tabs: no bottom highlight", L.BottomTabFor(31) == nil and L.BottomTabFor(st) == st
        and L.BottomTabFor(L.SKILLS_TAB) == L.SKILLS_TAB)
    check("save tab: potion and healthstone icon from their item", L.TABS[34].iconItemSave == "potion"
        and L.TABS[35].iconItemSave == "healthstone" and L.TABS[31].iconItemSave == nil and L.TABS[31].spellIds[1] == 5277)

    -- оверлеи сэйвов
    local seen = {}
    for _, o in ipairs(L.OVERLAYS) do if o.save then seen[#seen + 1] = o.key end end
    check("save overlays", table.concat(seen, ",") == "evasion,vanish,sprint,potion,healthstone")

    -- 2.15.0: зелье — выбранное или лучшее из сумок; камень здоровья — лучший из сумок
    local bag = {}
    local function count(id) return bag[id] end
    check("pick: manual wins even if none left", L.PickSaveItem(3928, L.HEALING_POTIONS, count, 60) == 3928)
    check("pick: nothing in bags -> nil", L.PickSaveItem(0, L.HEALING_POTIONS, count, 60) == nil)
    bag[118], bag[929] = 5, 2
    check("pick: best owned", L.PickSaveItem(0, L.HEALING_POTIONS, count, 60) == 929)
    check("pick: level too low -> weaker", L.PickSaveItem(0, L.HEALING_POTIONS, count, 10) == 118)
    check("pick: unknown level -> best owned", L.PickSaveItem(nil, L.HEALING_POTIONS, count, nil) == 929)
    bag[929] = 0
    check("pick: used up -> next", L.PickSaveItem(0, L.HEALING_POTIONS, count, 60) == 118)
    bag[13446], bag[3928] = 1, 3
    check("pick: major over superior", L.PickSaveItem(0, L.HEALING_POTIONS, count, 60) == 13446)
    check("pick: counts that are not numbers ignored", L.PickSaveItem(0, L.HEALING_POTIONS, function() return nil end, 60) == nil)
    check("pick: bad list", L.PickSaveItem(0, nil, count, 60) == nil and L.PickSaveItem(0, L.HEALING_POTIONS, nil, 60) == nil)
    local hs = { [5512] = 1, [5509] = 1 }
    check("pick: healthstone best", L.PickSaveItem(nil, L.HEALTHSTONES, function(id) return hs[id] end, 60) == 5509
        and L.PickSaveItem(nil, L.HEALTHSTONES, function(id) return hs[id] end, 20) == 5512)
    local hsSave = L.FindSave("healthstone")
    check("healthstone save: item, no manual choice, own defaults", hsSave.item == true and hsSave.itemKey == nil
        and hsSave.items == L.HEALTHSTONES and fresh.healthstoneEnabled == false and fresh.healthstoneButtonHealth == 35
        and fresh.healthstoneButtonX == 265)
    check("potion save: manual key", L.FindSave("potion").itemKey == "potionItem" and L.FindSave("potion").items == L.HEALING_POTIONS)
    local potionIds, stoneIds = {}, {}
    for _, e in ipairs(L.HEALING_POTIONS) do potionIds[#potionIds + 1] = e[1] end
    for _, e in ipairs(L.HEALTHSTONES) do stoneIds[#stoneIds + 1] = e[1] end
    check("lists: no healthstone among potions, levels are numbers", (function()
        local set = {}
        for _, id in ipairs(stoneIds) do set[id] = true end
        for _, e in ipairs(L.HEALING_POTIONS) do if set[e[1]] or type(e[2]) ~= "number" then return false end end
        return #potionIds >= 20 and #stoneIds == 15
    end)())
    check("preview: save tab shows its button", L.PreviewShowButtonsOffered("evasion")
        and L.PreviewPartsFor("evasion", false, false).skillBtns.evasion == true
        and L.PreviewPartsFor("evasion", false, false).skillBtns.vanish == nil)
end

-- 2.1.0: сокращение имени врага
do
    check("name: short stays", L.ShortenName("Кабан", 5) == "Кабан" and L.ShortenName("Boar", 10) == "Boar")
    check("name: cut utf8 + ellipsis", L.ShortenName("Капитан стражи", 7) == "Капитан...")
    check("name: no trailing space before ellipsis", L.ShortenName("Капитан стражи", 8) == "Капитан...")
    check("name: ascii", L.ShortenName("Defias Pillager", 6) == "Defias...")
    check("name: non-string / bad max untouched", L.ShortenName(nil, 5) == nil and L.ShortenName("Abc", nil) == "Abc"
        and L.ShortenName("Abc", 0) == "Abc")
    check("name: utf8 chars", #L.Utf8Chars("Ёж-1") == 4)
    local d = L.ApplyDefaults({})
    check("name: defaults off", d.nameShorten == false and d.nameFitWidth == false and d.nameMaxChars == 16)
    check("name: range", L.ApplyDefaults({ nameMaxChars = 1 }).nameMaxChars == 3
        and L.ApplyDefaults({ nameMaxChars = 99 }).nameMaxChars == 40)
    check("name text: off -> as is", L.NameText({ nameShorten = false, nameMaxChars = 3 }, "Длинное") == "Длинное")
    check("name text: on", L.NameText({ nameShorten = true, nameMaxChars = 3 }, "Длинное") == "Дли...")
    check("name in profiles", L.MakeProfile(L.ApplyDefaults({ nameShorten = true })).nameShorten == true)
end

-- 2.2.0: рамка вокруг полос; 2.17.0: стиль рамки у каждой полосы
do
    local d = L.ApplyDefaults({})
    check("bar frame: defaults", d.energyBorderStyle == "objective" and d.playerHealthBorderStyle == "objective"
        and d.energyBorderColor == "000000" and d.energyBorderSize == 1 and d.energyBorderBg == "none"
        and d.playerHealthBorderColor == "000000" and d.playerHealthBorderSize == 1 and d.playerHealthBorderBg == "none")
    check("bar frame: six styles, retail first", #L.BAR_FRAME_STYLES == 6 and L.BAR_FRAME_STYLES[1].key == "retail"
        and L.FindBarFrameStyle("tooltip") ~= nil and L.FindBarFrameStyle("legacy") == nil
        and #L.BAR_FRAME_BGS == 3 and L.FindBarFrameBg("dark") ~= nil and L.FindBarFrameBg("x") == nil)
    local m = L.ApplyDefaults({ energyBorder = true, playerHealthBorder = false })
    check("bar frame: old tick migrates", m.energyBorderStyle == "mono" and m.energyBorderColor == "000000"
        and m.energyBorderSize == 1 and m.energyBorderBg == "retail" and m.playerHealthBorderStyle == "objective"
        and m.energyBorder == nil and m.playerHealthBorder == nil)
    local bad = L.ApplyDefaults({ energyBorderStyle = "foo", energyBorderSize = 7, energyBorderColor = "zz", energyBorderBg = 3 })
    check("bar frame: bad values -> defaults", bad.energyBorderStyle == "objective" and bad.energyBorderSize == 3
        and bad.energyBorderColor == "000000" and bad.energyBorderBg == "none")
    check("bar frame: color lowercased", L.ApplyDefaults({ energyBorderColor = "FFAA00" }).energyBorderColor == "ffaa00")
    local snap = L.MakeProfile(L.ApplyDefaults({ energyBorderStyle = "bar" }))
    check("bar frame: in profiles", snap.energyBorderStyle == "bar" and snap.playerHealthBorderStyle == "objective"
        and snap.energyBorderSize == 1 and snap.energyBorder == nil)
    local db2 = L.ApplyDefaults({})
    L.ApplyProfile(db2, { playerHealthBorder = true })
    check("bar frame: old profile migrates", db2.playerHealthBorderStyle == "mono" and db2.playerHealthBorderBg == "retail"
        and db2.playerHealthBorder == nil)
    local db3 = L.ApplyDefaults({})
    L.ApplyProfile(db3, { playerHealthBorder = true, playerHealthBorderStyle = "tooltip" })
    check("bar frame: new profile keeps its style", db3.playerHealthBorderStyle == "tooltip")
    local blank = L.ApplyDefaults({ energyBorderStyle = "tooltip", energyBorderSize = 3 }); L.BlankSettings(blank)
    check("bar frame: blank reset -> default", blank.energyBorderStyle == "objective" and blank.energyBorderSize == 1)
    local up = L.ApplyDefaults({ version = 2, energyBorderStyle = "retail", playerHealthBorderStyle = "tooltip" })
    check("bar frame: 2.17.0 retail -> quest bar once", up.energyBorderStyle == "objective" and up.playerHealthBorderStyle == "tooltip")
    local keep = L.ApplyDefaults({ version = 3, energyBorderStyle = "retail" })
    check("bar frame: retail chosen after 2.17.1 stays", keep.energyBorderStyle == "retail")
end

-- 2.3.0: имя врага только при наведении
do
    check("name on hover: off by default", L.ApplyDefaults({}).nameOnHover == false)
    check("name on hover: in profiles", L.MakeProfile(L.ApplyDefaults({ nameOnHover = true })).nameOnHover == true)
end

-- 2.4.0: полосы и комбо-поинты по наведению
do
    local d = L.ApplyDefaults({})
    check("on hover: all off by default", d.energyOnHover == false and d.playerHealthOnHover == false
        and d.comboOnHover == false and not L.AnyOnHover(d))
    check("on hover: energy", L.AnyOnHover({ energyOnHover = true }) and L.HiddenByHover({ energyOnHover = true }, "energy", true)
        and not L.HiddenByHover({ energyOnHover = true }, "energy", false)
        and not L.HiddenByHover({ energyOnHover = true }, "health", true))
    check("on hover: name needs moveEnemyName", not L.AnyOnHover({ nameOnHover = true, moveEnemyName = false })
        and L.HiddenByHover({ nameOnHover = true, moveEnemyName = true }, "name", true))
    check("on hover: health, combo", L.HiddenByHover({ playerHealthOnHover = true }, "health", true)
        and L.HiddenByHover({ comboOnHover = true }, "combo", true))
    local snap = L.MakeProfile(L.ApplyDefaults({ comboOnHover = true }))
    check("on hover: in profiles", snap.comboOnHover == true and snap.energyOnHover == false)
end

-- 2.5.0: клавиша показа индикаторов
do
    local d = L.ApplyDefaults({})
    check("on key: defaults", d.toggleKey == "CAPSLOCK" and d.energyOnKey == true and d.playerHealthOnKey == true
        and d.comboOnKey == true and d.nameOnKey == false)
    check("on key: bad key -> Caps Lock", L.ApplyDefaults({ toggleKey = 5 }).toggleKey == "CAPSLOCK")
    check("on key: key not in profiles", L.MakeProfile(L.ApplyDefaults({ toggleKey = "F5", comboOnKey = true })).toggleKey == nil
        and L.MakeProfile(L.ApplyDefaults({ comboOnKey = true })).comboOnKey == true)
    local db = { toggleKeyEnabled = true, energyOnKey = true }
    check("on key: hidden until key", L.IndicatorHidden(db, "energy", true, false) == true
        and L.IndicatorHidden(db, "energy", true, true) == false
        and L.IndicatorHidden(db, "energy", false, false) == true) -- наведение без своей галочки не показывает
    check("on key: other untouched", L.IndicatorHidden(db, "health", true, false) == false)
    local both = { toggleKeyEnabled = true, comboOnKey = true, comboOnHover = true }
    check("on key + hover: either shows", L.IndicatorHidden(both, "combo", false, false) == false
        and L.IndicatorHidden(both, "combo", true, true) == false and L.IndicatorHidden(both, "combo", true, false) == true)
    check("on key: name needs moveEnemyName", L.IndicatorHidden({ toggleKeyEnabled = true, nameOnKey = true, moveEnemyName = false }, "name", true, false) == false
        and L.IndicatorHidden({ toggleKeyEnabled = true, nameOnKey = true, moveEnemyName = true }, "name", true, false) == true)
    check("key combo", L.KeyCombo("F", false, false, false) == "F" and L.KeyCombo("F", true, true, true) == "ALT-CTRL-SHIFT-F"
        and L.KeyCombo("Q", false, true, false) == "CTRL-Q" and L.KeyCombo("LSHIFT", false, false, true) == nil
        and L.KeyCombo("RCTRL", false, true, false) == nil and L.KeyCombo(nil) == nil and L.KeyCombo("") == nil)
end

-- 2.6.0: общая галочка клавиши, кнопки по клавише
do
    local d = L.ApplyDefaults({})
    check("key master: on by default (2.7.0)", d.toggleKeyEnabled == true)
    check("key master: off -> indicators as usual", L.IndicatorHidden({ energyOnKey = true }, "energy", true, false) == false)
    check("key master: not in profiles", L.MakeProfile(L.ApplyDefaults({ toggleKeyEnabled = true })).toggleKeyEnabled == nil)
    local all = true
    for _, k in ipairs(L.SKILL_KEYS) do if d[k .. "ButtonOnKey"] ~= true then all = false end end
    for _, k in ipairs(L.SAVE_KEYS) do if d[k .. "ButtonOnKey"] ~= true then all = false end end
    check("button on key: every skill and save, on (2.7.0)", all)
    check("button on key: in profiles", L.MakeProfile(L.ApplyDefaults({ kickButtonOnKey = true })).kickButtonOnKey == true)
    local db = { toggleKeyEnabled = true, kickButtonOnKey = true, vanishButtonOnKey = true }
    check("button on key: hidden until key", L.ButtonHiddenByKey(db, "kick", false) and not L.ButtonHiddenByKey(db, "kick", true)
        and L.ButtonHiddenByKey(db, "vanish", false) and not L.ButtonHiddenByKey(db, "ss", false))
    check("button on key: master off", not L.ButtonHiddenByKey({ kickButtonOnKey = true }, "kick", false))
end

-- 2.7.0: клавиша по умолчанию — включена, Caps Lock; у включённых кнопок — «по клавише»
do
    -- настройки 2.6.0: клавиша выключена, кнопки «по клавише» выключены
    local m = L.ApplyDefaults({ version = 2, toggleKeyEnabled = false, toggleKey = "", kickButton = true, kickButtonOnKey = false,
        ssButton = false, ssButtonOnKey = false, vanishButton = true, vanishButtonOnKey = false })
    check("migrate key: on, Caps Lock", m.toggleKeyEnabled == true and m.toggleKey == "CAPSLOCK")
    check("migrate key: enabled buttons on key", m.kickButtonOnKey == true and m.vanishButtonOnKey == true and m.ssButtonOnKey == false)
    m.toggleKeyEnabled, m.kickButtonOnKey = false, false
    L.ApplyDefaults(m)
    check("migrate key: once", m.toggleKeyEnabled == false and m.kickButtonOnKey == false)
    check("migrate key: own key kept", L.ApplyDefaults({ toggleKey = "CTRL-F" }).toggleKey == "CTRL-F")
    -- готовые профили: кнопки «по клавише»
    local ok = true
    for name, data in pairs(L.STOCK_PROFILES) do
        local db = L.ApplyDefaults({})
        L.ApplyProfile(db, data)
        for _, k in ipairs(L.SKILL_KEYS) do if db[k .. "Button"] and not db[k .. "ButtonOnKey"] then ok = false end end
        for _, k in ipairs(L.SAVE_KEYS) do if db[k .. "Button"] and not db[k .. "ButtonOnKey"] then ok = false end end
    end
    check("stock profiles: buttons on key", ok)
end

-- 2.8.0: полосы и комбо-поинты по клавише по умолчанию
do
    local m = L.ApplyDefaults({ version = 2, keyDefaults270 = true, energyOnKey = false, playerHealthOnKey = false,
        comboOnKey = false, nameOnKey = false, toggleKeyEnabled = false })
    check("migrate 2.8.0: bars and combo on key", m.energyOnKey and m.playerHealthOnKey and m.comboOnKey
        and m.nameOnKey == false and m.toggleKeyEnabled == false) -- 2.7.0 уже было — его не повторяем
    m.energyOnKey = false
    L.ApplyDefaults(m)
    check("migrate 2.8.0: once", m.energyOnKey == false)
    local ok = true
    for _, data in pairs(L.STOCK_PROFILES) do
        local db = L.ApplyDefaults({})
        L.ApplyProfile(db, data)
        if not (db.energyOnKey and db.playerHealthOnKey and db.comboOnKey) then ok = false end
    end
    check("stock profiles: bars and combo on key", ok)
    local d = L.ApplyDefaults({})
    check("defaults: indicators hidden until key", L.IndicatorHidden(d, "energy", true, false)
        and L.IndicatorHidden(d, "combo", true, false) and not L.IndicatorHidden(d, "energy", true, true))
end

-- 2.9.0: кнопка сэйва на перезарядке — часы и не нажимается
do
    local ev, pot = L.FindSave("evasion"), L.FindSave("potion")
    check("save look: spell", L.SaveLook(ev, { known = true, cooldownReady = true }) == "ready"
        and L.SaveLook(ev, { known = true }) == "ready"
        and L.SaveLook(ev, { known = true, cooldownReady = false }) == "cooldown"
        and L.SaveLook(ev, { known = false }) == "empty" and L.SaveLook(ev, nil) == "empty")
    check("save look: potion", L.SaveLook(pot, { item = 118, count = 3 }) == "ready"
        and L.SaveLook(pot, { item = 118, count = 3, onCooldown = true }) == "cooldown"
        and L.SaveLook(pot, { item = 118, onCooldown = true }) == "cooldown" -- число неизвестно, но перезарядка
        and L.SaveLook(pot, { item = 118, count = 0, onCooldown = true }) == "empty"
        and L.SaveLook(pot, { item = 0 }) == "empty")
end

-- 2.10.0: «Бой + индикации + сэйвы» из настроек пользователя, он же — при первом запуске; Ликвидация и
-- Скрытность — копии, кроме приёмов
do
    local C, A, Sb = "Бой + индикации + сэйвы", "Ликвидация + индикации + сэйвы", "Скрытность + индикации + сэйвы"
    check("default preset is combat", L.DEFAULT_PRESET == C and type(L.STOCK_PROFILES[C]) == "table")
    local function full(name) local d = L.ApplyDefaults({}); L.ApplyPreset(d, name, L.STOCK_PROFILES); return L.MakeProfile(d) end
    local c = full(C)
    check("new combat: user values", c.vanishEnabled == true and c.vanishButtonHealth == 20 and c.potionButtonHealth == 40
        and c.evasionButtonX == -133 and c.nameFitWidth == true and c.nameOnKey == true and c.nameOffset == 11
        and c.kickEnabled == false and c.evisMinCombo == 3)
    local skillKey = {}
    for _, sk in ipairs(L.SKILLS) do skillKey[sk.key] = true end
    local function isSkill(k)
        for p in pairs(skillKey) do
            if k == p or (k:sub(1, #p) == p and k:sub(#p + 1, #p + 1):match("%u")) then return true end
        end
        return false
    end
    local function same(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then return a == b end
        for k, v in pairs(a) do if not same(v, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    for _, nm in ipairs({ A, Sb }) do
        local o, diff, skillDiff = full(nm), 0, 0
        for _, k in ipairs(L.ProfileKeys()) do
            if not same(o[k], c[k]) then
                if isSkill(k) then skillDiff = skillDiff + 1 else diff = diff + 1 end
            end
        end
        check("spec profile like combat except skills: " .. nm, diff == 0 and skillDiff > 0)
    end
    local a, sb = full(A), full(Sb)
    check("assassination skills kept", a.mutilateEnabled == true and a.backstabEnabled == true and a.ssEnabled == false)
    check("subtlety skills kept", sb.hemorrhageEnabled == true and sb.ambushEnabled == true and sb.ssEnabled == false)
end

-- 2.10.2: сэйв на перезарядке не должен считаться готовым из-за залипшего isOnGCD или перезарядки «на паузе»
check("cd: stale isOnGCD, gcd not running -> not ready", L.CooldownReady({ isActive = true, isOnGCD = true }, false) == false)
check("cd: isOnGCD while gcd running -> ready", L.CooldownReady({ isActive = true, isOnGCD = true }, true) == true)
check("cd: isOnGCD, gcd unknown -> ready (as before)", L.CooldownReady({ isActive = true, isOnGCD = true }, nil) == true)
check("cd: duration beats isOnGCD", L.CooldownReady({ isActive = true, isOnGCD = true, duration = 120 }, true) == false
    and L.CooldownReady({ isActive = true, isOnGCD = false, duration = 1 }) == true)
check("cd: on hold (isEnabled=false) -> not ready", L.CooldownReady({ isActive = false, isEnabled = false }) == false)
check("cd: enabled, inactive -> ready", L.CooldownReady({ isActive = false, isEnabled = true }) == true)
do
    local ev = L.FindSave("evasion")
    local st = { known = true, cooldownReady = L.CooldownReady({ isActive = true, isOnGCD = true }, false) }
    check("save on real cooldown with stale isOnGCD -> cooldown look", L.SaveLook(ev, st) == "cooldown")
end

-- 2.11.0: Исчезновение без порошка недоступно, если нет таланта «Экономия реагентов»
check("no reagent: 0 and no talent", L.NoReagent(0, false) == true and L.NoReagent(0, nil) == true)
check("no reagent: talent", L.NoReagent(0, true) == false)
check("no reagent: have powder / unknown", L.NoReagent(3, false) == false and L.NoReagent(nil, false) == false)
check("reagent economy ids", L.REAGENT_ECONOMY_IDS[1] == 1262662)
do
    local va = L.FindSave("vanish")
    check("vanish reagent", va.reagent == 5140)
    check("vanish no reagent -> empty", L.SaveReady(va, { known = true, cooldownReady = true, noReagent = true }) == false
        and L.SaveLook(va, { known = true, cooldownReady = true, noReagent = true }) == "empty")
    check("vanish no reagent + cooldown -> cooldown", L.SaveLook(va, { known = true, cooldownReady = false, noReagent = true }) == "cooldown")
    check("vanish with reagent -> ready", L.SaveLook(va, { known = true, cooldownReady = true, noReagent = false }) == "ready")
end

-- 2.12.0: подсказка на каждой странице окна
do
    local missing = {}
    for i, tab in ipairs(L.TABS) do
        local k = L.PageHintKey(i)
        if not (k and type(L.PAGE_HINTS[k]) == "string" and L.PAGE_HINTS[k] ~= "") then missing[#missing + 1] = tab.key end
    end
    check("every tab has a hint: " .. table.concat(missing, ","), #missing == 0)
    check("hint keys by kind", L.PageHintKey(L.TabIndex("general")) == "general" and L.PageHintKey(L.TabIndex("ss")) == "skill"
        and L.PageHintKey(L.TabIndex("vanish")) == "save" and L.PageHintKey(L.TabIndex("saves")) == "saves"
        and L.PageHintKey(L.TabIndex("mutilate")) == "skill" and L.PageHintKey(999) == nil)
    check("hint closed by default, not in profile", L.DEFAULTS.hintOpen == false and L.ProfileSkips("hintOpen"))
end

-- 2.13.0: /gz firstrun — копия настроек, первый запуск; /gz restore — вернуть
do
    local db = { energyHeight = 17, profiles = { ["Мой"] = { time = 1, data = { energyHeight = 17 } } }, lastTab = 5 }
    local same = L.StashForFirstRun(db)
    check("firstrun: same table, only backup", same == db and db.energyHeight == nil and db.profiles == nil
        and type(db.firstRunBackup) == "table" and db.firstRunBackup.energyHeight == 17)
    check("firstrun: counts as first run", L.IsFirstRun(db) == true and L.IsFirstRun({}) == true and L.IsFirstRun(nil) == true
        and L.IsFirstRun({ enabled = true }) == false)
    -- новый игрок: настройки по умолчанию + профиль, копия остаётся
    L.ApplyDefaults(db); L.ApplyPreset(db, L.DEFAULT_PRESET, L.STOCK_PROFILES); db.energyHeight = 5
    check("firstrun: backup survives defaults", type(db.firstRunBackup) == "table" and L.IsFirstRun(db) == false)
    -- повторный firstrun не затирает настоящую копию
    L.StashForFirstRun(db)
    check("firstrun twice keeps original backup", db.firstRunBackup.energyHeight == 17)
    check("restore", L.RestoreFromBackup(db) == true and db.energyHeight == 17 and db.lastTab == 5
        and db.profiles["Мой"].data.energyHeight == 17 and db.firstRunBackup == nil)
    check("restore without backup", L.RestoreFromBackup(db) == false and L.RestoreFromBackup(nil) == false)
end

-- 1.1.0: «Только если не действует» (бафф Мясорубки, дебаффы на цели)
do
    local G = L.AuraGate
    check("aura: no answer -> unknown", G(false, nil, 100, 3) == nil)
    check("aura: none -> down", G(true, nil, 100, 3) == "down")
    check("aura: up long -> up", G(true, { expirationTime = 120 }, 100, 3) == "up")
    check("aura: within remind -> down", G(true, { expirationTime = 103 }, 100, 3) == "down"
        and G(true, { expirationTime = 102.5 }, 100, 3) == "down" and G(true, { expirationTime = 103.1 }, 100, 3) == "up")
    check("aura: remind 0", G(true, { expirationTime = 100.5 }, 100, 0) == "up")
    check("aura: no expiration -> up", G(true, { expirationTime = 0 }, 100, 3) == "up" and G(true, {}, 100, 3) == "up")
    check("aura: mine only", G(true, { expirationTime = 120, isFromPlayerOrPlayerPet = false }, 100, 3, true) == "down"
        and G(true, { expirationTime = 120, isFromPlayerOrPlayerPet = true }, 100, 3, true) == "up"
        and G(true, { expirationTime = 120 }, 100, 3, true) == nil
        and G(true, { expirationTime = 120, isFromPlayerOrPlayerPet = false }, 100, 3) == "up")
    local secret = {}
    _G.issecretvalue = function(v) return v == secret end
    check("aura: secret expiration -> up, no remind", G(true, { expirationTime = secret }, 100, 3) == "up")
    check("aura: secret owner -> unknown", G(true, { expirationTime = 120, isFromPlayerOrPlayerPet = secret }, 100, 3, true) == nil)
    check("aura: secret table -> unknown", G(true, secret, 100, 3) == nil)
    _G.issecretvalue = nil
    check("aura skills", #L.AURA_SKILLS == 4 and L.FindAuraSkill("snd").unit == "player"
        and L.FindAuraSkill("rupture").mine == true and L.FindAuraSkill("expose").unit == "target"
        and L.FindAuraSkill("garrote").ids ~= nil and L.FindAuraSkill("ss") == nil)
    check("aura defaults off, remind 3", L.DEFAULTS.sndAuraOnly == false and L.DEFAULTS.garroteAuraRemind == 3
        and L.RANGES.ruptureAuraRemind[1] == 0 and L.RANGES.ruptureAuraRemind[2] == 10)
    local db = L.ApplyDefaults({ sndAuraOnly = "yes", sndAuraRemind = 99, exposeAuraRemind = -4 })
    check("aura settings validated", db.sndAuraOnly == false and db.sndAuraRemind == 10 and db.exposeAuraRemind == 0)
    check("button aura: own setting", L.DEFAULTS.sndButtonAuraOnly == false and L.DEFAULTS.garroteButtonAuraRemind == 3
        and L.ApplyDefaults({ ruptureButtonAuraRemind = 50 }).ruptureButtonAuraRemind == 10)
    check("snd duration: 6 + 3 per point", L.SndDuration(1, 0) == 9 and L.SndDuration(5, 0) == 21
        and L.SndDuration(0, 0) == 9 and L.SndDuration(9, 0) == 21 and L.SndDuration(nil, nil) == 9)
    check("snd duration: talent +15% per rank", math.abs(L.SndDuration(5, 3) - 30.45) < 0.001
        and math.abs(L.SndDuration(2, 1) - 13.8) < 0.001 and L.SndDuration(3, 7) == L.SndDuration(3, 3))
    local ok1, a1 = L.AuraWithTimer(true, nil, 120, 100, true)
    check("timer: game silent in combat -> timer", ok1 == true and a1.expirationTime == 120 and a1.fromTimer
        and L.AuraGate(ok1, a1, 100, 3) == "up"
        and L.AuraGate(select(1, L.AuraWithTimer(true, nil, 102, 100, true)), select(2, L.AuraWithTimer(true, nil, 102, 100, true)), 100, 3) == "down")
    check("timer: game answer wins", select(2, L.AuraWithTimer(true, { expirationTime = 150 }, 120, 100, true)).expirationTime == 150)
    check("timer: out of combat game nil is final", select(2, L.AuraWithTimer(true, nil, 120, 100, false)) == nil)
    check("timer: expired or none", select(2, L.AuraWithTimer(true, nil, 90, 100, true)) == nil
        and select(2, L.AuraWithTimer(true, nil, nil, 100, true)) == nil)
    -- 1.0.0: своё число комбо-поинтов у кнопок добивающих
    check("button min combo: finishers", L.IS_FINISHER.evis and L.IS_FINISHER.snd and L.IS_FINISHER.deathmark
        and not L.IS_FINISHER.ss and L.DEFAULTS.ruptureButtonMinCombo == L.DEFAULTS.ruptureMinCombo
        and L.DEFAULTS.evisButtonMinCombo == 5 and L.RANGES.sndButtonMinCombo[1] == 1)
    local old = L.ApplyDefaults({ version = 3, evisMinCombo = 3, kidneyMinCombo = 2, sndButtonMinCombo = 4, sndMinCombo = 1 })
    check("button min combo: old settings keep the tick's number", old.evisButtonMinCombo == 3 and old.kidneyButtonMinCombo == 2
        and old.sndButtonMinCombo == 4 and old.ruptureButtonMinCombo == L.DEFAULTS.ruptureMinCombo)
    local fresh = L.ApplyDefaults({})
    check("button min combo: new install = defaults", fresh.evisButtonMinCombo == 5 and fresh.sndButtonMinCombo == 1)
    local pdb = L.ApplyDefaults({})
    L.ApplyProfile(pdb, { evisMinCombo = 3, exposeMinCombo = 4, exposeButtonMinCombo = 2 })
    check("button min combo: old profile keeps the tick's number", pdb.evisButtonMinCombo == 3 and pdb.exposeButtonMinCombo == 2
        and pdb.kidneyButtonMinCombo == L.DEFAULTS.kidneyMinCombo)
    check("button min combo: in profiles", L.MakeProfile(pdb).evisButtonMinCombo == 3)
    local ps = L.PreviewSkillStates({ energy = 100, combo = 2 }, { evisEnabled = true, evisMinCombo = 5, evisButtonMinCombo = 2,
        sndEnabled = true, sndMinCombo = 1, sndButtonMinCombo = 3, deathmarkEnabled = true, deathmarkMinCombo = 1,
        deathmarkButtonMinCombo = 4 })
    check("button min combo: preview", ps.evis.active == false and ps.evis.buttonActive == true
        and ps.snd.active == true and ps.snd.buttonActive == false and ps.kidney.buttonActive == false
        and ps.deathmark.buttonActive == false)
    -- 1.0.0: свой отсчёт дебаффов на цели
    check("aura duration: rupture 6 + 2 per point, max 16", L.AuraDuration("rupture", 1) == 8 and L.AuraDuration("rupture", 5) == 16
        and L.AuraDuration("rupture", 5, 0, true) == 20 and L.AuraDuration("rupture", nil) == 8)
    check("aura duration: garrote 18 (+6), expose 30", L.AuraDuration("garrote", 5) == 18 and L.AuraDuration("garrote", 1, 0, true) == 24
        and L.AuraDuration("expose", 3) == 30 and L.AuraDuration("expose", 3, 0, true) == 30)
    check("aura duration: snd same as SndDuration", L.AuraDuration("snd", 5, 3) == L.SndDuration(5, 3)
        and L.AuraDuration("snd", 2, 0) == 12 and L.AuraDuration("kidney", 5) == nil)
    local tt = { ends = 120, guid = "G1", serial = 4 }
    check("own timer: same target by guid", L.OwnTimerEnd(tt, "target", "G1", 9) == 120)
    check("own timer: other target", L.OwnTimerEnd(tt, "target", "G2", 4) == nil)
    check("own timer: guid hidden -> same target serial", L.OwnTimerEnd(tt, "target", nil, 4) == 120
        and L.OwnTimerEnd(tt, "target", nil, 5) == nil
        and L.OwnTimerEnd({ ends = 120, serial = 2 }, "target", "G1", 2) == 120)
    check("own timer: player buff ignores target", L.OwnTimerEnd(tt, "player", "G9", 1) == 120
        and L.OwnTimerEnd(nil, "target", "G1", 4) == nil and L.OwnTimerEnd({}, "player") == nil)
    check("landed: points changed -> hit", L.AuraLanded(5, 0, 100, 100.2) == "hit" and L.AuraLanded(0, 1, 100, 100.2) == "hit")
    check("landed: unchanged -> wait, then miss", L.AuraLanded(5, 5, 100, 101) == nil and L.AuraLanded(5, 5, 100, 102) == "miss")
    check("landed: points unknown -> nil", L.AuraLanded(nil, 0, 100, 103) == nil and L.AuraLanded(5, nil, 100, 103) == nil)
    check("timer: game error -> timer", select(2, L.AuraWithTimer(false, nil, 120, 100, true)).expirationTime == 120)
    check("aura settings in profiles", L.MakeProfile(L.ApplyDefaults({ ruptureAuraOnly = true })).ruptureAuraOnly == true)
end

if failures == 0 then
    print("All tests passed (" .. count .. ")")
else
    print(failures .. " of " .. count .. " tests failed")
    os.exit(1)
end
