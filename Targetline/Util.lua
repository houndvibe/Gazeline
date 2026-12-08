-- Targetline: общие помощники для работы с интерфейсом игры.
local _, ns = ...
local L = ns.Logic

local U = {}
ns.Util = U

U.WHITE = "Interface\\Buttons\\WHITE8X8"
U.OLD_BAR = "Interface\\TargetingFrame\\UI-StatusBar"
U.ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
U.COMBO = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4

-- Ошибка в обработчике (0.23.8): в журнал ns.db.errorLog (его видно в /tl debug и в файле настроек), без окна.
function U.LogError(tag, err)
    local db = ns.db
    if type(db) ~= "table" then return end
    if type(db.errorLog) ~= "table" then db.errorLog = {} end
    local time = date and date("%Y-%m-%d %H:%M:%S") or ""
    L.AddErrorLog(db.errorLog, tostring(tag) .. ": " .. tostring(err), time)
end

-- Вызвать fn(...) под защитой: ошибка не всплывает окном игры, а пишется в журнал. Возвращает true, если без ошибки.
function U.Safe(tag, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then U.LogError(tag, err) end
    return ok
end

-- Обработчик скрипта под защитой (для OnUpdate / OnEvent / хуков, которые срабатывают часто).
function U.SafeHandler(tag, fn)
    return function(...) U.Safe(tag, fn, ...) end
end

function U.SetColor(tex, c)
    tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
end

-- Название предмета с иконкой — для списков выбора (зелье на странице сэйва). 2.0.0: перенесено из расходников.
function U.ItemLabel(item)
    local tex, name = L.ICON_FALLBACK, nil
    if C_Item and C_Item.GetItemIconByID then
        local ok, t = pcall(C_Item.GetItemIconByID, item)
        if ok and t and not L.IsSecret(t) then tex = t end
    end
    if C_Item and C_Item.GetItemNameByID then
        local ok, v = pcall(C_Item.GetItemNameByID, item)
        if ok and not L.IsSecret(v) and type(v) == "string" and v ~= "" then name = v end
    end
    return "|T" .. tostring(tex) .. ":16:16:0:0|t " .. (name or ("item:" .. tostring(item)))
end

function U.HasAtlas(name)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
end

function U.SetAtlasSafe(tex, name, useSize)
    if U.HasAtlas(name) then
        return pcall(tex.SetAtlas, tex, name, useSize) and true or false
    end
    return false
end

function U.SetBarAtlas(bar, name, fallbackFile)
    if U.HasAtlas(name) and pcall(bar.SetStatusBarTexture, bar, name) then return true end
    bar:SetStatusBarTexture(fallbackFile)
    return false
end

function U.Pulse(region, fromAlpha, toAlpha, duration)
    local ag = region:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(fromAlpha)
    a:SetToAlpha(toAlpha)
    a:SetDuration(duration)
    ag:Play()
    return ag
end

-- Вид отметки: текстура из интерфейса игры (обесцвечена — цвет задаёт аддон) или простая линия.
-- Возвращает, насколько отметка выступает за полосу.
function U.StyleMarker(line, key)
    local st = L.MarkerStyle(key)
    local textured = st.atlas and U.SetAtlasSafe(line, st.atlas, false) or false
    if not textured then
        line:SetTexture(U.WHITE)
        line:SetTexCoord(0, 1, 0, 1)
        if st.atlas then st = L.FindStyle("line") end
    end
    if line.SetDesaturated then line:SetDesaturated(textured) end
    line:SetBlendMode(st.blend or "BLEND")
    line:SetWidth(st.width)
    return st.extend
end

-- Части отметки на полосе: свечение (внизу) и сама отметка (сверху).
-- Видимость свечения задаёт прозрачность glowGate: анимация пульса меняет прозрачность
-- самой текстуры glow и поэтому не может «зажечь» скрытое свечение.
U.GLOW_FILE = "Interface\\CastingBar\\UI-CastingBar-Spark"
U.ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

function U.NewMarkerParts(holder, dimColor)
    local parts = {}
    parts.glowGate = CreateFrame("Frame", nil, holder)
    parts.glowGate:SetAllPoints(holder)
    parts.glowGate:SetFrameLevel(holder:GetFrameLevel() + 1)
    parts.glowGate:SetAlpha(0)

    -- Пульс — на отдельном фрейме: прозрачность слоёв задаёт яркость, шторка — видимость.
    local pulse = CreateFrame("Frame", nil, parts.glowGate)
    pulse:SetAllPoints(parts.glowGate)
    U.Pulse(pulse, 0.55, 1, 0.6)

    local mask
    if pulse.CreateMaskTexture then
        local ok, m = pcall(pulse.CreateMaskTexture, pulse)
        if ok and m then
            mask = m
            pcall(mask.SetTexture, mask, U.ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        end
    end
    parts.glows = {}
    for i = 1, L.GLOW_LAYERS do
        local glow = pulse:CreateTexture(nil, "ARTWORK", nil, i)
        glow:SetTexture(U.GLOW_FILE)
        glow:SetTexCoord(0.3, 0.7, 0, 1) -- мягкая середина искры
        glow:SetBlendMode("ADD")
        if mask and glow.AddMaskTexture then pcall(glow.AddMaskTexture, glow, mask) end
        parts.glows[i] = glow
    end
    if mask then
        mask:SetPoint("TOPLEFT", parts.glows[1], "TOPLEFT")
        mask:SetPoint("BOTTOMRIGHT", parts.glows[1], "BOTTOMRIGHT")
    end

    parts.lineFrame = CreateFrame("Frame", nil, holder)
    parts.lineFrame:SetAllPoints(holder)
    parts.lineFrame:SetFrameLevel(holder:GetFrameLevel() + 2)
    parts.line = parts.lineFrame:CreateTexture(nil, "OVERLAY")
    U.SetColor(parts.line, dimColor)
    return parts
end

-- Цвет (RRGGBB) и яркость (%) свечения: яркость набирается наложенными слоями.
function U.SetGlowLook(glows, hex, brightness)
    local r, g, b = L.HexToRGB(hex)
    if not r then r, g, b = 1, 1, 1 end
    local alphas = L.GlowLayerAlphas(brightness, #glows)
    for i, t in ipairs(glows) do
        t:SetVertexColor(r, g, b, alphas[i])
        t:SetShown(alphas[i] > 0)
    end
end

function U.PlaceMarker(line, glows, bar, x, extend, glowWidth)
    line:ClearAllPoints()
    line:SetPoint("TOP", bar, "TOPLEFT", x, extend)
    line:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, -extend)
    for _, glow in ipairs(glows) do
        glow:ClearAllPoints()
        glow:SetWidth(glowWidth or 10)
        glow:SetPoint("TOP", bar, "TOPLEFT", x, extend + 4)
        glow:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, -extend - 4)
    end
end

function U.PlayAlert(id)
    if PlaySound then pcall(PlaySound, L.ResolveSound(id), "Master") end
end

function U.IsKnown(id)
    local check = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
    if not check then return false end
    local ok, known = pcall(check, id)
    return ok and known == true
end

-- Оружие в левой руке (Shank без него не работает). Если игра не отвечает — считаем, что есть.
function U.HasOffhandWeapon()
    if not OffhandHasWeapon then return true end
    local ok, has = pcall(OffhandHasWeapon)
    if not ok or L.IsSecret(has) then return true end
    return has and true or false
end

-- 1.5.0: кинжал в правой руке (Удар в спину без него не работает). Игра не отвечает — считаем, что есть.
-- Ответ запоминаем по предмету: проверка идёт при каждом обновлении засечек.
local daggerItem, daggerAnswer
function U.HasMainhandDagger()
    if not GetInventoryItemID then return true end
    local ok, id = pcall(GetInventoryItemID, "player", INVSLOT_MAINHAND or 16)
    if not ok or L.IsSecret(id) then return true end
    if not id then return false end
    if id == daggerItem then return daggerAnswer end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return true end
    local ok2, _, _, _, _, _, classID, subclassID = pcall(info, id)
    if not ok2 or classID == nil or L.IsSecret(classID) or L.IsSecret(subclassID) then return true end
    daggerItem, daggerAnswer = id, L.IsDagger(classID, subclassID)
    return daggerAnswer
end

-- Название заклинания на языке клиента (первое найденное из списка); nil — игра не знает.
function U.SpellName(ids)
    if not (C_Spell and C_Spell.GetSpellName) then return nil end
    for _, id in ipairs(ids) do
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and type(name) == "string" and not L.IsSecret(name) and name ~= "" then return name end
    end
    return nil
end

-- Значок приёма из L.SKILLS для примеров кнопок (1.1.0): первый, что знает игра; иначе fallback.
function U.SkillIcon(skill, fallback)
    if C_Spell and C_Spell.GetSpellTexture then
        for _, id in ipairs(skill.ids or {}) do
            local ok, tex = pcall(C_Spell.GetSpellTexture, id)
            if ok and tex and not L.IsSecret(tex) then return tex end
        end
    end
    return fallback or L.ICON_FALLBACK
end

-- Старший выученный ранг из списка (от старшего к младшему); иначе младший.
function U.FindKnownSpell(ids)
    for _, id in ipairs(ids) do
        if U.IsKnown(id) then return id end
    end
    return ids[#ids]
end

-- 2.0.0: общее для кнопок (KickButtons) и сигналов сэйвов (Saves): перезарядка, предметы, здоровье игрока.
-- Выученный ранг или nil (U.FindKnownSpell отдаёт запасной, даже если не выучен).
function U.KnownSpell(ids)
    for _, id in ipairs(ids or {}) do
        if U.IsKnown(id) then return id end
    end
    return nil
end

-- Заклинание готово (не на перезарядке; общая перезарядка — не в счёт)? true / false; nil — неизвестно.
function U.SpellCooldownReady(id)
    if not (C_Spell and C_Spell.GetSpellCooldown and id) then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, id)
    if ok then return L.CooldownReady(info, U.GcdActive()) end
    return nil
end

-- 2.11.0: выучен ли талант «Экономия реагентов».
function U.ReagentEconomy()
    return U.KnownSpell(L.REAGENT_ECONOMY_IDS) ~= nil
end

-- 2.11.0: сколько реагента в сумках (nil — игра не ответила).
function U.ReagentCount(item)
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not (count and item) then return nil end
    local ok, n = pcall(count, item)
    if ok then return n end
    return nil
end

-- 2.11.0: приёму точно не хватает реагента (с учётом таланта).
function U.NoReagent(item)
    if not item then return false end
    return L.NoReagent(U.ReagentCount(item), U.ReagentEconomy())
end

-- 2.10.2: идёт ли сейчас общая перезарядка: true / false; nil — игра не сказала.
function U.GcdActive()
    if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, L.GCD_SPELL)
    if not (ok and type(info) == "table") then return nil end
    local a = info.isActive
    if type(a) ~= "boolean" or L.IsSecret(a) then return nil end
    return a
end

-- Сколько предметов в сумках; nil — неизвестно.
function U.ItemCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return nil end
    local ok, n = pcall(f, id)
    if ok and L.Usable(n) then return n end
    return nil
end

-- 2.15.0: предмет сэйва (зелье, камень здоровья): выбранный вручную или лучший из сумок (L.PickSaveItem).
-- В бою — тот же, что был до боя: на него настроена кнопка, а менять её в бою игра не даёт.
local saveItemCache = {}
function U.SaveItem(sv)
    if not (type(sv) == "table" and sv.item) then return nil end
    local db = ns.db
    local cached = saveItemCache[sv.key]
    if cached ~= nil and InCombatLockdown and InCombatLockdown() then return cached or nil end
    local manual = sv.itemKey and db and db[sv.itemKey]
    local level = UnitLevel and UnitLevel("player")
    if not L.Usable(level) then level = nil end
    local id = L.PickSaveItem(manual, sv.items, U.ItemCount, level)
    saveItemCache[sv.key] = id or false
    return id
end

-- Лучший предмет сэйва из сумок без учёта ручного выбора (окно готовых профилей: выбор — из профиля).
function U.BestSaveItem(sv)
    if not (type(sv) == "table" and sv.item) then return nil end
    local level = UnitLevel and UnitLevel("player")
    if not L.Usable(level) then level = nil end
    return L.PickSaveItem(nil, sv.items, U.ItemCount, level)
end

-- Значок предмета id; нет — fallback.
function U.ItemIconOr(id, fallback)
    local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if type(id) == "number" and id > 0 and getIcon then
        local ok, tex = pcall(getIcon, id)
        if ok and tex then return tex end
    end
    return fallback
end

-- Значок предмета сэйва; нет предмета — значок сэйва по умолчанию.
function U.SaveItemIcon(sv, fallback)
    return U.ItemIconOr(U.SaveItem(sv), fallback or (sv and sv.icon))
end

-- Предмет (зелье) на перезарядке? true / false; nil — неизвестно.
function U.ItemOnCooldown(id)
    local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not f then return nil end
    local ok, start, duration, enable = pcall(f, id)
    if not (ok and L.Usable(start) and L.Usable(duration)) then return nil end
    -- 2.10.2: enable = 0 — перезарядка «на паузе» (зелье выпито в бою, отсчёт начнётся после боя): пить нельзя
    if L.Usable(enable) and enable == 0 and start > 0 then return true end
    if start <= 0 or duration <= L.GCD_MAX then return false end
    local now = GetTime and GetTime() or 0
    return start + duration > now
end

-- Доля здоровья игрока; nil — скрыта (в бою).
function U.PlayerHealthFrac()
    local okH, hp = pcall(UnitHealth, "player")
    local okM, maxHp = pcall(UnitHealthMax, "player")
    if okH and okM and L.Usable(hp) and L.Usable(maxHp) and maxHp > 0 then return hp / maxHp end
    return nil
end

-- Здоровье скрыто: прозрачность region ставит игра по кривой «здоровья меньше threshold % — видно».
local healthCurves = {}
function U.HealthCurveAlpha(region, threshold)
    threshold = tonumber(threshold) or 100
    local cv = healthCurves[threshold]
    if cv == nil then
        cv = U.BuildStepCurve(threshold / 100, { 1, 1, 1, 1 }, { 1, 1, 1, 0 }) or false
        healthCurves[threshold] = cv
    end
    if not (cv and UnitHealthPercent) then return end -- нечем сравнить: видно
    pcall(function() region:SetAlpha(select(4, UnitHealthPercent("player", true, cv):GetRGBA())) end)
end

-- Шаговая цветовая кривая: ниже порога — below, с порога — above.
function U.BuildStepCurve(threshold, below, above)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    if threshold < 0.001 then threshold = 0.001 end
    if threshold > 1 then threshold = 1 end
    local ok, curve = pcall(function()
        local cv = C_CurveUtil.CreateColorCurve()
        if cv.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
            cv:SetType(Enum.LuaCurveType.Step)
        end
        cv:AddPoint(0, CreateColor(below[1], below[2], below[3], below[4] or 1))
        cv:AddPoint(threshold, CreateColor(above[1], above[2], above[3], above[4] or 1))
        return cv
    end)
    if ok then return curve end
    return nil
end

-- Цвет кривой для текущего процента ресурса игрока (игра сравнивает сама, даже скрытые значения).
function U.CurveColor(powerType, curve)
    if not curve or not UnitPowerPercent then return nil end
    local ok, color = pcall(UnitPowerPercent, "player", powerType, false, curve)
    if ok and color then return color end
    return nil
end

function U.ApplyCurveColor(tex, powerType, curve)
    local color = U.CurveColor(powerType, curve)
    if not color then return false end
    return pcall(function() tex:SetVertexColor(color:GetRGBA()) end) and true or false
end

function U.ApplyCurveAlpha(region, powerType, curve)
    local color = U.CurveColor(powerType, curve)
    if not color then return false end
    return pcall(function() region:SetAlpha(select(4, color:GetRGBA())) end) and true or false
end

---------------------------------------------------------------------------
-- Полоса (тот же вид, что у энергии) и здоровье игрока
---------------------------------------------------------------------------
-- Подложка полосы как у ретейла (UI-HUD-CoolDownManager-Bar-BG); нет атласа — тёмный прямоугольник.
-- 2.17.0: хранится в bar.tlBaseBg — её показывает или прячет U.SetBarFrame.
function U.AddBarBg(bar)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    if U.SetAtlasSafe(bg, "UI-HUD-CoolDownManager-Bar-BG", false) then
        bg:SetPoint("TOPLEFT", -2, 3)
        bg:SetPoint("BOTTOMRIGHT", 6, -7)
    else
        bg:SetTexture(U.WHITE)
        bg:SetVertexColor(0, 0, 0, 0.8)
        bg:SetPoint("TOPLEFT", -1, 1)
        bg:SetPoint("BOTTOMRIGHT", 1, -1)
    end
    bar.tlBaseBg = bg
    return bg
end

function U.NewBar(parent, color)
    local bar = CreateFrame("StatusBar", nil, parent)
    U.SetBarAtlas(bar, "UI-HUD-CoolDownManager-Bar", U.OLD_BAR)
    bar:SetStatusBarColor(color[1], color[2], color[3])
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    U.AddBarBg(bar)
    return bar
end

-- 2.17.0: рамка полосы энергии / вашего здоровья по настройкам prefix .. "BorderStyle" / "BorderColor" /
-- "BorderSize" / "BorderBg" (L.BAR_FRAME_STYLES). Слои каждого стиля создаются один раз (bar.tlFrame[стиль]),
-- потом только показываются, прячутся и подгоняются под высоту полосы. Нет картинки стиля — «Ретейл».
-- Возвращает стиль, который нарисован.
-- 2.17.1: кадр рамки — на уровне самой полосы (как подложка «Ретейла»): всё, что выше полосы (комбо-поинты,
-- засечки, закраски), рисуется поверх рамки. Было +2 — рамка перекрывала заехавшие на полосу комбо-поинты.
local FRAME_LAYER = 0

local function FrameTex(holder, layer, sub)
    local t = holder:CreateTexture(nil, layer, nil, sub or 0)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    return t
end

local function Holder(bar)
    local h = CreateFrame("Frame", nil, bar)
    h:SetFrameLevel(bar:GetFrameLevel() + FRAME_LAYER)
    return h
end

local function Atlas(t, names)
    for _, n in ipairs(names) do
        if U.SetAtlasSafe(t, n, false) then return true end
    end
    return false
end

local function DarkFill(bar)
    local t = FrameTex(bar, "BACKGROUND", -1)
    t:SetTexture(U.WHITE)
    t:SetVertexColor(0, 0, 0, 0.6)
    t:SetAllPoints(bar)
    return t
end

-- три части (левая, середина, правая) по рамке holder
local function Three(holder, layer, names)
    local l, m, r = FrameTex(holder, layer), FrameTex(holder, layer), FrameTex(holder, layer)
    local ok = Atlas(l, { names[1] }) and Atlas(m, { names[2] }) and Atlas(r, { names[3] })
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT")
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT")
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    return { l = l, m = m, r = r }, ok
end

local function Around(frame, bar, dx, dy)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", bar, "TOPLEFT", -dx, dy)
    frame:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", dx, -dy)
end

-- Строители: create(bar) → слой или nil (нет картинки); fit(layer, bar, h, opts) — размеры под высоту h.
local BUILD = {}

BUILD.mono = {
    create = function(bar)
        local edges = {}
        for i = 1, 4 do
            local t = FrameTex(bar, "OVERLAY", 7)
            t:SetTexture(U.WHITE)
            edges[i] = t
        end
        return { edges = edges, dark = DarkFill(bar) }
    end,
    fit = function(f, bar, h, o)
        local px, c = o.size, o.color
        local e = f.edges
        for _, t in ipairs(e) do t:ClearAllPoints(); t:SetVertexColor(c[1], c[2], c[3], 1) end
        e[1]:SetPoint("TOPRIGHT", bar, "TOPLEFT", 0, px); e[1]:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 0, -px); e[1]:SetWidth(px)
        e[2]:SetPoint("TOPLEFT", bar, "TOPRIGHT", 0, px); e[2]:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", 0, -px); e[2]:SetWidth(px)
        e[3]:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 0); e[3]:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 0); e[3]:SetHeight(px)
        e[4]:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0); e[4]:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0); e[4]:SetHeight(px)
        f.dark:SetShown(o.bg == "dark")
    end,
    parts = function(f) local t = { f.dark }; for _, e in ipairs(f.edges) do t[#t + 1] = e end; return t end,
    baseBg = function(o) return o.bg == "retail" end,
}

BUILD.bar = {
    create = function(bar)
        local bgHolder = CreateFrame("Frame", nil, bar)
        bgHolder:SetFrameLevel(math.max(0, bar:GetFrameLevel() - 1))
        local bg, okBg = Three(bgHolder, "BACKGROUND", { "ui-frame-bar-bgleft", "ui-frame-bar-bgcenter", "ui-frame-bar-bgright" })
        local holder = Holder(bar)
        local border, ok = Three(holder, "OVERLAY", { "ui-frame-bar-borderleft", "ui-frame-bar-bordercenter", "ui-frame-bar-borderright" })
        if not (ok and okBg) then return nil end
        return { bgHolder = bgHolder, bg = bg, holder = holder, border = border }
    end,
    fit = function(f, bar, h)
        local s = h / 18
        Around(f.bgHolder, bar, 0, 0)
        f.bg.l:SetWidth(29 * s); f.bg.r:SetWidth(29 * s)
        Around(f.holder, bar, 3 * s, 6.5 * s)
        f.border.l:SetWidth(35 * s); f.border.r:SetWidth(35 * s)
    end,
    parts = function(f) return { f.bgHolder, f.holder } end,
}

BUILD.objective = {
    create = function(bar)
        local bg = FrameTex(bar, "BACKGROUND", -1)
        local holder = Holder(bar)
        local border, ok = Three(holder, "OVERLAY", { "objectivewidget-bar-border-left", "objectivewidget-bar-border-middle",
            "objectivewidget-bar-border-right" })
        if not (ok and Atlas(bg, { "objectivewidget-bar-background" })) then return nil end
        bg:SetAllPoints(bar)
        return { bg = bg, holder = holder, border = border }
    end,
    fit = function(f, bar, h)
        local s = h / 22
        Around(f.holder, bar, 4 * s, 5 * s)
        f.border.l:SetWidth(10 * s); f.border.r:SetWidth(10 * s)
    end,
    parts = function(f) return { f.bg, f.holder } end,
}

BUILD.castbar = {
    create = function(bar)
        local holder = Holder(bar)
        local t = FrameTex(holder, "OVERLAY")
        if not Atlas(t, { "ui-castingbar-frame-c60", "ui-castingbar-frame" }) then return nil end
        t:SetAllPoints(holder)
        return { dark = DarkFill(bar), holder = holder }
    end,
    fit = function(f, bar, h)
        local s = h / 11
        Around(f.holder, bar, 2.5 * s, 2 * s)
    end,
    parts = function(f) return { f.dark, f.holder } end,
}

BUILD.tooltip = {
    create = function(bar)
        local holder = CreateFrame("Frame", nil, bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
        if not holder.SetBackdrop then return nil end
        holder:SetFrameLevel(bar:GetFrameLevel() + FRAME_LAYER)
        return { dark = DarkFill(bar), holder = holder }
    end,
    fit = function(f, bar, h)
        local big = h >= 12
        local pad = big and 4 or 3
        Around(f.holder, bar, pad, pad)
        local edge = big and 12 or 8
        if f.edge ~= edge then
            f.edge = edge
            f.holder:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = edge })
            f.holder:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)
        end
    end,
    parts = function(f) return { f.dark, f.holder } end,
}

function U.SetBarFrame(bar, db, prefix)
    if not (bar and db) then return nil end
    local style = db[prefix .. "BorderStyle"] or "retail"
    local h = db[prefix .. "Height"] or (bar.GetHeight and bar:GetHeight()) or 8
    if type(h) ~= "number" or h <= 0 then h = 8 end
    local frames = bar.tlFrame
    if not frames then frames = {}; bar.tlFrame = frames end
    local b = BUILD[style]
    if b and frames[style] == nil then frames[style] = b.create(bar) or false end
    if not (b and frames[style]) then style = "retail"; b = nil end
    local o = { size = db[prefix .. "BorderSize"] or 1, bg = db[prefix .. "BorderBg"] or "none",
        color = { L.HexToRGB(db[prefix .. "BorderColor"] or "000000") } }
    if o.color[1] == nil then o.color = { 0, 0, 0 } end
    for key, f in pairs(frames) do
        if f then
            local on = key == style
            for _, r in ipairs(BUILD[key].parts(f)) do r:SetShown(on) end
        end
    end
    if b then b.fit(frames[style], bar, h, o) end
    if bar.tlBaseBg then
        bar.tlBaseBg:SetShown(style == "retail" or (b and b.baseBg and b.baseBg(o)) or false)
    end
    return style
end

-- Текст у полосы здоровья: справа от неё.
-- Картинка кнопки как у панели действий: фон, иконка под маской, родная рамка, число (по желанию),
-- подсветка (показывает владелец). Кнопки у неймплейтов и их пример в предпросмотре.
function U.NewIconFace(parent, iconTex, withCount)
    local face = CreateFrame("Frame", nil, parent)
    face:SetAllPoints()
    local bg = face:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if not U.SetAtlasSafe(bg, "UI-HUD-ActionBar-IconFrame-Background", false) then bg:SetColorTexture(0, 0, 0, 0.6) end
    local icon = face:CreateTexture(nil, "BACKGROUND", nil, 1)
    icon:SetAllPoints()
    if iconTex then icon:SetTexture(iconTex) end
    local mask = face.CreateMaskTexture and face:CreateMaskTexture() or nil
    if mask and U.SetAtlasSafe(mask, "UI-HUD-ActionBar-IconFrame-Mask", false) then
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
    else
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    local border = face:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT")
    if not U.SetAtlasSafe(border, "UI-HUD-ActionBar-IconFrame", false) then border:Hide() end
    local count
    if withCount then
        count = face:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        count:SetPoint("BOTTOMRIGHT", -2, 2)
    end
    local art = { face = face, icon = icon, border = border, count = count }
    U.AddIconFeedback(art)
    return art
end

-- Рамка игры поверх кнопки (атлас 46×45, от левого верхнего угла); без атласа — заливка по иконке.
local function FrameTexture(face, layer, sub, atlas, r, g, b, a)
    local t = face:CreateTexture(nil, layer, nil, sub)
    t:SetPoint("TOPLEFT")
    if not U.SetAtlasSafe(t, atlas, false) then
        t:ClearAllPoints()
        t:SetAllPoints()
        t:SetColorTexture(r, g, b, a)
        t.plain = true
    end
    return t
end

-- Ховер и нажатие как у кнопок панели действий, с анимацией (0.23.2):
-- мышь над кнопкой — рамка «под мышью» плавно проявляется; нажата — рамка «нажата» и иконка чуть сжимается;
-- отпущена над кнопкой — вспышка и короткий «отскок». Только незащищённые части — работает и в бою.
-- art.Enter / Leave / Down / Up(over) / Reset.
function U.AddIconFeedback(art)
    local face, icon = art.face, art.icon
    local over = FrameTexture(face, "OVERLAY", 2, "UI-HUD-ActionBar-IconFrame-Mouseover", 1, 1, 1, 0.18)
    over:SetAlpha(0)
    local pushed = FrameTexture(face, "OVERLAY", 3, "UI-HUD-ActionBar-IconFrame-Down", 0, 0, 0, 0.3)
    pushed:Hide()
    local flash = face:CreateTexture(nil, "OVERLAY", nil, 4)
    flash:SetAllPoints(icon)
    flash:SetColorTexture(1, 1, 1, 1)
    flash:SetBlendMode("ADD")
    flash:SetAlpha(0)
    -- плавно: проявляется за 0.15 с, гаснет за 0.25 с (OnUpdate — только пока идёт).
    -- Прозрачность помним сами: у картинки, которую гасит игра по скрытому значению (порог здоровья, «нельзя
    -- сбить»), GetAlpha может вернуть скрытое число — сравнивать его нельзя (0.23.8).
    local target, cur = 0, 0
    local function Step(_, dt)
        local a = cur
        if target > a then a = math.min(target, a + (dt or 0) / 0.15) else a = math.max(target, a - (dt or 0) / 0.25) end
        cur = a
        over:SetAlpha(a)
        if a == target then face:SetScript("OnUpdate", nil) end
    end
    local function FadeOver(to)
        target = to
        face:SetScript("OnUpdate", Step)
    end

    local flashAnim = flash:CreateAnimationGroup()
    local fa = flashAnim:CreateAnimation("Alpha")
    fa:SetFromAlpha(0.55)
    fa:SetToAlpha(0)
    fa:SetDuration(0.3)
    flashAnim:SetScript("OnFinished", function() flash:SetAlpha(0) end)

    local bounce = face:CreateAnimationGroup()
    local s = bounce:CreateAnimation("Scale")
    if s.SetScaleFrom and s.SetScaleTo then
        s:SetScaleFrom(0.88, 0.88)
        s:SetScaleTo(1, 1)
    elseif s.SetFromScale and s.SetToScale then
        s:SetFromScale(0.88, 0.88)
        s:SetToScale(1, 1)
    end
    s:SetDuration(0.15)
    if s.SetSmoothing then s:SetSmoothing("OUT") end
    if s.SetOrigin then s:SetOrigin("CENTER", 0, 0) end

    local function SetIconInset(d)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", face, "TOPLEFT", d, -d)
        icon:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -d, d)
    end

    art.over, art.pushed, art.flash = over, pushed, flash
    function art.Enter()
        art.hovered = true
        FadeOver(1)
    end
    function art.Leave()
        art.hovered = false
        FadeOver(0)
    end
    function art.Down()
        art.down = true
        pushed:Show()
        -- размер — запомненный (U.SizeIconFace): кнопка на неймплейте, мерить её игра аддону не даёт
        SetIconInset(math.max(1, math.floor((tonumber(art.size) or 28) * 0.06 + 0.5)))
    end
    function art.Up(isOver)
        if not art.down then return end
        art.down = false
        pushed:Hide()
        SetIconInset(0)
        if isOver then
            flashAnim:Stop(); flashAnim:Play()
            bounce:Stop(); bounce:Play()
        end
    end
    function art.Reset()
        art.hovered, art.down = false, false
        flashAnim:Stop(); bounce:Stop()
        target, cur = 0, 0
        face:SetScript("OnUpdate", nil)
        over:SetAlpha(0)
        flash:SetAlpha(0)
        pushed:Hide()
        SetIconInset(0)
    end
end

-- Родная рамка рассчитана на кнопку 45×45 (сама чуть шире) — под размер кнопки.
function U.SizeIconFace(art, size)
    if not art then return end
    art.size = size
    for _, t in ipairs({ art.border, art.over, art.pushed }) do
        if t and not t.plain then t:SetSize(46 * size / 45, 45 * size / 45) end
    end
end

function U.NewBarText(bar)
    local fs = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", bar, "RIGHT", 8, 0)
    fs:SetShadowOffset(1, -1)
    return fs
end

-- Текст у полоски энергии. В бою энергия скрыта: текст получает её через SetFormattedText, не трогая в Lua.
function U.UpdatePowerText(text, mode, powerType)
    text:SetShown(mode ~= "none")
    if mode == "none" then return end
    local okP, power = pcall(UnitPower, "player", powerType)
    local okM, max = pcall(UnitPowerMax, "player", powerType)
    if okP and okM and L.Usable(power) and L.Usable(max) then
        text:SetText(L.PowerText(mode, power, max) or "")
        return
    end
    local shown = false
    if mode == "percent" and UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
        shown = pcall(function()
            text:SetFormattedText("%.0f%%", UnitPowerPercent("player", powerType, false, CurveConstants.ScaleTo100))
        end)
    elseif mode == "number" and okP then
        shown = pcall(function() text:SetFormattedText("%d", power) end)
    end
    if not shown then text:SetText("") end
end

local healthCurve
-- Здоровье игрока скрыто от аддонов: полоса, цвет и текст получают значения, не трогая их в Lua.
function U.UpdatePlayerHealth(bar, text, mode)
    local C = L.COLORS
    local okHp, hp = pcall(UnitHealth, "player")
    local okMax, maxHp = pcall(UnitHealthMax, "player")
    if not (okHp and okMax) then return end
    pcall(function()
        bar:SetMinMaxValues(0, maxHp)
        bar:SetValue(hp)
    end)
    local plain = L.Usable(hp) and L.Usable(maxHp) and maxHp > 0
    if plain then
        local frac = hp / maxHp
        local c = L.PlayerHealthColor(frac)
        bar:SetStatusBarColor(c[1], c[2], c[3])
        if mode == "percent" then
            text:SetText(string.format("%d%%", math.floor(frac * 100 + 0.5)))
        elseif mode == "number" then
            text:SetText(AbbreviateNumbers and AbbreviateNumbers(hp) or tostring(hp))
        end
    else
        healthCurve = healthCurve or U.BuildStepCurve(L.LOW_HEALTH, C.playerHealthLow, C.playerHealth)
        local colored = false
        if healthCurve and UnitHealthPercent then
            colored = pcall(function()
                local color = UnitHealthPercent("player", true, healthCurve)
                bar:SetStatusBarColor(color:GetRGB())
            end)
        end
        if not colored then bar:SetStatusBarColor(C.playerHealth[1], C.playerHealth[2], C.playerHealth[3]) end
        local shown = false
        if mode == "percent" and UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
            shown = pcall(function()
                text:SetFormattedText("%.0f%%", UnitHealthPercent("player", true, CurveConstants.ScaleTo100))
            end)
        elseif mode == "number" and AbbreviateNumbers then
            shown = pcall(function() text:SetText(AbbreviateNumbers(hp)) end)
        end
        if not shown then text:SetText("") end
    end
    text:SetShown(mode ~= "none")
end

-- Комбо-поинты: число или скрытое значение; 0, если узнать нельзя.
function U.GetPoints()
    local function ok(v) return L.IsSecret(v) or type(v) == "number" end
    if GetComboPoints then
        local s, value = pcall(GetComboPoints, "player", "target")
        if s and ok(value) then return value end
    end
    local s, value = pcall(UnitPower, "player", U.COMBO)
    if s and ok(value) then return value end
    return 0
end
