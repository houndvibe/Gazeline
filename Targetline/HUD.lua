-- Targetline: энергия с отметками (Коварный удар, Потрошение) и комбо-поинты над неймплейтом цели.
local _, ns = ...
local L = ns.Logic
local U = ns.Util
local C = L.COLORS

local HUD = { ready = false, inCombat = false }
ns.HUD = HUD

local ENERGY, COMBO, WHITE = U.ENERGY, U.COMBO, U.WHITE
local GAP = 3
local POINT_SIZE = 20     -- родной размер RogueComboPointTemplate
local POINT_SPACING = 3

local frame, energyBar, pipHolder, healthBar, healthText, energyText
local points = {}
local maxEnergy = L.FALLBACK_MAX
local lastPoints
local ssMarker, evisMarker, shankMarker, riposteMarker, kickMarker, gougeMarker, kidneyMarker, ruptureMarker
local sndMarker, exposeMarker, backstabMarker
local specMarkers = {} -- 1.7.0: приёмы из L.SPEC_SKILLS, в том же порядке
local stackNow  -- последняя раскладка из ApplyLayout (по ней ставятся кастбар и имя врага)

---------------------------------------------------------------------------
-- Отметка цены на полосе энергии
---------------------------------------------------------------------------
local Marker = {}
Marker.__index = Marker

-- 1.1.0: «цвет полосы энергии при срабатывании» — у каждого приёма своя закраска поверх заливки полосы.
-- Две рамки (условие «засечка видна» и «засечка горит»): каждое может решать игра по скрытому значению,
-- тогда его прозрачность ставит кривая. Чем позже приём в L.SKILL_KEYS, тем выше его закраска.
local function NewTint(key)
    local index = 1
    for i, k in ipairs(L.SKILL_KEYS) do if k == key then index = i end end
    local outer = CreateFrame("Frame", nil, energyBar)
    outer:SetAllPoints(energyBar)
    outer:SetFrameLevel(energyBar:GetFrameLevel() + index * 2 - 1)
    local inner = CreateFrame("Frame", nil, outer)
    inner:SetAllPoints(outer)
    inner:SetFrameLevel(energyBar:GetFrameLevel() + index * 2)
    local tex = inner:CreateTexture(nil, "ARTWORK")
    if not U.SetAtlasSafe(tex, "UI-HUD-CoolDownManager-Bar", false) then tex:SetTexture(U.OLD_BAR) end
    local fill = energyBar.GetStatusBarTexture and energyBar:GetStatusBarTexture()
    if fill then tex:SetAllPoints(fill) else tex:SetAllPoints(energyBar) end
    outer:Hide()
    return { outer = outer, inner = inner, tex = tex }
end

-- spec: ids, fallbackCost, dim, lit, glowLit, glowKey, glowWidthKey, soundKey, soundIdKey, styleKey
local function NewMarker(spec)
    -- цвета черты — из настроек (spec.lineColorKey); spec.lit / spec.dim остаются запасными
    spec.defaultLit = spec.lit
    spec.lit, spec.dim = L.MarkerColors(ns.db[spec.lineColorKey], L.RGBToHex(spec.lit[1], spec.lit[2], spec.lit[3]))
    spec.lineHex = ns.db[spec.lineColorKey]
    local m = setmetatable({ spec = spec, cost = spec.fallbackCost, key = spec.key }, Marker)
    spec.showKey = spec.key .. "Marker"
    m.holder = CreateFrame("Frame", nil, energyBar)
    m.holder:SetAllPoints(energyBar)
    m.holder:SetFrameLevel(energyBar:GetFrameLevel() + L.MARKER_LEVEL)
    m.tint = NewTint(spec.key)

    local parts = U.NewMarkerParts(m.holder, spec.dim)
    m.glowGate, m.glows, m.line = parts.glowGate, parts.glows, parts.line
    m:ApplyStyle()

    m:RebuildCurves()
    return m
end

function Marker:RebuildCurves()
    if self.spec.gain then
        -- Shank: горит, пока энергия не выше черты
        local t = (self.cost + 0.5) / maxEnergy
        self.curve = U.BuildStepCurve(t, self.spec.lit, self.spec.dim)
        self.glowCurve = U.BuildStepCurve(t, { 1, 1, 1, 1 }, { 1, 1, 1, 0 })
        return
    end
    local t = (self.cost - 0.5) / maxEnergy
    self.curve = U.BuildStepCurve(t, self.spec.dim, self.spec.lit)
    self.glowCurve = U.BuildStepCurve(t, { 1, 1, 1, 0 }, { 1, 1, 1, 1 }) -- прозрачность свечения
end

function Marker:ApplyStyle()
    local db, spec = ns.db, self.spec
    if db[spec.lineColorKey] ~= spec.lineHex then -- цвет черты сменили в настройках
        spec.lineHex = db[spec.lineColorKey]
        local d = spec.defaultLit
        spec.lit, spec.dim = L.MarkerColors(spec.lineHex, L.RGBToHex(d[1], d[2], d[3]))
        self:RebuildCurves()
        U.SetColor(self.line, self.state and spec.lit or spec.dim) -- до следующего UpdateMarkers
    end
    self.extend = U.StyleMarker(self.line, db[spec.styleKey])
    U.SetGlowLook(self.glows, db[spec.glowColorKey], db[spec.glowBrightKey])
end

function Marker:Place()
    local x = L.MarkerOffset(energyBar:GetWidth(), self.cost, maxEnergy)
    U.PlaceMarker(self.line, self.glows, energyBar, x, self.extend, ns.db[self.spec.glowWidthKey])
end

function Marker:ResetSpell()
    self.spellID = nil
    self.known = nil
end

-- Выучен ли приём (для Shank: без него отметки нет).
function Marker:IsKnown()
    if self.known == nil then
        self.known = false
        for _, id in ipairs(self.spec.ids) do
            if U.IsKnown(id) then self.known = true; break end
        end
    end
    return self.known
end

-- Shank: черта = максимум энергии минус прибавка выученного ранга.
function Marker:UpdateGain()
    self.spellID = self.spellID or U.FindKnownSpell(self.spec.ids)
    local gain = L.SHANK_GAIN[self.spellID] or L.SHANK_FALLBACK_GAIN
    local t = L.ShankThreshold(maxEnergy, gain) or (L.FALLBACK_MAX - gain)
    if t ~= self.cost then
        self.cost = t
        self:RebuildCurves()
        self:Place()
        return true
    end
    return false
end

-- Цена в реальном времени; если игра её не отдаёт — последняя известная. true, если изменилась.
function Marker:UpdateCost()
    if self.spec.gain then return self:UpdateGain() end
    self.spellID = self.spellID or U.FindKnownSpell(self.spec.ids)
    if not (C_Spell and C_Spell.GetSpellPowerCost) then return false end
    local ok, cost = pcall(function()
        return L.ExtractEnergyCost(C_Spell.GetSpellPowerCost(self.spellID), ENERGY)
    end)
    if ok and cost and cost ~= self.cost then
        self.cost = cost
        self:RebuildCurves()
        self:Place()
        return true
    end
    return false
end

-- Shank готов (не на перезарядке)? true/false; nil — игра не сказала.
local cooldownRecheck = false
-- Перепроверить отметки через полсекунды (конец перезарядки или окна после парирования приходит не всегда событием).
local function RecheckSoon()
    if cooldownRecheck or not (C_Timer and C_Timer.After) then return end
    cooldownRecheck = true
    C_Timer.After(0.5, function()
        cooldownRecheck = false
        HUD:UpdateMarkers()
    end)
end

function Marker:QueryReady()
    if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, self.spellID)
    if not ok then return nil end
    local ready = L.CooldownReady(info, U.GcdActive()) -- 2.10.2: isOnGCD — только пока идёт общая перезарядка
    -- конец перезарядки проверяем сами: событие приходит не всегда
    if ready == false then RecheckSoon() end
    return ready
end

-- Shank: можно бить без потерь? true/false; nil — энергия скрыта (решает цветовая кривая).
function Marker:QueryGood()
    self.spellID = self.spellID or U.FindKnownSpell(self.spec.ids)
    local ready = self:QueryReady()
    if ready == false then return false end
    local ok, power = pcall(UnitPower, "player", ENERGY)
    if ok and L.Usable(power) then return L.ShankGood(power, self.cost, ready) end
    return nil
end

-- Riposte: открыто ли окно после парирования (self.window: true/false/nil) и можно ли бить (self.usableNow).
function Marker:QueryWindow()
    self.spellID = self.spellID or U.FindKnownSpell(self.spec.ids)
    self.window, self.usableNow = nil, false
    if not (C_Spell and C_Spell.IsSpellUsable) then return nil end
    local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, self.spellID)
    if not ok then return nil end
    self.window = L.ProcWindow(usable, noPower)
    self.usableNow = (self.window and usable == true) and true or false
    if self.window then RecheckSoon() end -- окно закрывается само через несколько секунд
    return self.window
end

-- true/false — точно известно, nil — игра не говорит (тогда работает цветовая кривая).
function Marker:QueryAffordable()
    if self.spec.gain then return self:QueryGood() end
    if self.spec.proc then return (self.usableNow and self:QueryReady() ~= false) and true or false end
    self.spellID = self.spellID or U.FindKnownSpell(self.spec.ids)
    -- 1.7.0: без реагента (Ослепляющий порошок) — тусклая
    local sk = self.spec.skill
    -- 1.8.0: «только кнопка» (Выброс адреналина и т. п.) — горит, когда приём готов; энергия не важна
    if sk and sk.buttonOnly then return self:QueryReady() ~= false end
    if sk and sk.reagent and U.NoReagent(sk.reagent) then return false end -- 2.11.0: и талант «Экономия реагентов»
    -- Kick: на перезарядке — тусклая, сколько бы ни было энергии
    if self.spec.cooldown and self:QueryReady() == false then return false end
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, self.spellID)
        if ok then
            local res = L.AffordableFromUsable(usable, noPower)
            if res ~= nil then return res end
        end
    end
    local ok, power = pcall(UnitPower, "player", ENERGY)
    if ok and L.Usable(power) then return power >= self.cost end
    return nil
end

-- visible: true — отметка видна (можно звучать), false — скрыта.
-- state для подсветки: true/false — точно известно, nil — решает цветовая кривая.
function Marker:UpdateColor(visible)
    local db = ns.db
    self.glowGate:SetShown(db[self.spec.glowKey] and true or false)
    if not visible then
        self.glowGate:SetAlpha(0)
        -- у Riposte отметка появляется сразу горящей — это тоже переход «нельзя → можно»
        -- у Kick так же: черта появляется с началом каста
        local castLike = self.spec.cast or (self.spec.key == "gouge" and db.gougeShow == "cast")
        if (self.spec.proc or castLike) and frame:IsShown() then self.last = false else self.last = nil end
        self.state = false
        return
    end
    local affordable = self:QueryAffordable()
    self.state = affordable
    if affordable ~= nil then
        U.SetColor(self.line, affordable and self.spec.lit or self.spec.dim)
        self.glowGate:SetAlpha(affordable and 1 or 0)
        if frame:IsShown() and db[self.spec.soundKey] and db[self.spec.showKey] and not self.auraUp
            and L.EdgeTrigger(self.last, affordable) then
            U.PlayAlert(db[self.spec.soundIdKey])
        end
        if frame:IsShown() then self.last = affordable else self.last = nil end
        return
    end
    self.last = nil
    if U.ApplyCurveColor(self.line, ENERGY, self.curve) then
        if not U.ApplyCurveAlpha(self.glowGate, ENERGY, self.glowCurve) then self.glowGate:SetAlpha(0) end
        return
    end
    U.SetColor(self.line, self.spec.dim)
    self.glowGate:SetAlpha(0)
end

---------------------------------------------------------------------------
-- Полоска энергии (оригинальная текстура полосок над врагами / центральной полоски)
---------------------------------------------------------------------------
local function CreatePlayerHealthBar()
    healthBar = U.NewBar(frame, C.playerHealth)
    healthText = U.NewBarText(healthBar)
end

local function CreateEnergyBar()
    energyBar = CreateFrame("StatusBar", nil, frame)
    energyText = U.NewBarText(energyBar)
    U.SetBarAtlas(energyBar, "UI-HUD-CoolDownManager-Bar", U.OLD_BAR)
    energyBar:SetStatusBarColor(C.energy[1], C.energy[2], C.energy[3])
    energyBar:SetMinMaxValues(0, L.FALLBACK_MAX)
    energyBar:SetValue(0)

    U.AddBarBg(energyBar) -- 2.17.0: подложку прячет U.SetBarFrame, если выбрана другая рамка

    -- 1.7.0: приёмы из L.SPEC_SKILLS — по описанию
    for _, sk in ipairs(L.SPEC_SKILLS) do
        local p = sk.key
        specMarkers[#specMarkers + 1] = NewMarker({
            key = p, ids = sk.ids, fallbackCost = sk.cost, cooldown = sk.cooldown, skill = sk,
            dim = C[p .. "Dim"], lit = C[p .. "Lit"],
            glowKey = p .. "Glow", glowWidthKey = p .. "GlowWidth",
            glowColorKey = p .. "GlowColor", glowBrightKey = p .. "GlowBright", soundKey = p .. "Sound",
            soundIdKey = p .. "SoundId", styleKey = p .. "MarkerStyle", lineColorKey = p .. "LineColor",
        })
    end
    ssMarker = NewMarker({
        key = "ss", ids = L.SS_IDS, fallbackCost = L.FALLBACK_COST,
        dim = C.markerDim, lit = C.markerLit, glowDim = C.glowDim, glowLit = C.glowLit,
        glowKey = "energyGlow", glowWidthKey = "ssGlowWidth",
        glowColorKey = "ssGlowColor", glowBrightKey = "ssGlowBright", soundKey = "energySound", soundIdKey = "energySoundId", styleKey = "ssMarkerStyle",
        lineColorKey = "ssLineColor",
    })
    evisMarker = NewMarker({
        key = "evis", ids = L.EVIS_IDS, fallbackCost = L.EVIS_FALLBACK_COST,
        dim = C.evisDim, lit = C.evisLit, glowDim = C.evisGlowDim, glowLit = C.evisGlowLit,
        glowKey = "evisGlow", glowWidthKey = "evisGlowWidth",
        glowColorKey = "evisGlowColor", glowBrightKey = "evisGlowBright", soundKey = "evisSound", soundIdKey = "evisSoundId", styleKey = "evisMarkerStyle",
        lineColorKey = "evisLineColor",
    })
    riposteMarker = NewMarker({
        key = "riposte", ids = L.RIPOSTE_IDS, fallbackCost = L.RIPOSTE_FALLBACK_COST, proc = true,
        dim = C.riposteDim, lit = C.riposteLit,
        glowKey = "riposteGlow", glowWidthKey = "riposteGlowWidth",
        glowColorKey = "riposteGlowColor", glowBrightKey = "riposteGlowBright", soundKey = "riposteSound", soundIdKey = "riposteSoundId", styleKey = "riposteMarkerStyle",
        lineColorKey = "riposteLineColor",
    })
    kickMarker = NewMarker({
        key = "kick", ids = L.KICK_IDS, fallbackCost = L.KICK_FALLBACK_COST, cast = true, cooldown = true,
        dim = C.kickDim, lit = C.kickLit,
        glowKey = "kickGlow", glowWidthKey = "kickGlowWidth",
        glowColorKey = "kickGlowColor", glowBrightKey = "kickGlowBright", soundKey = "kickSound", soundIdKey = "kickSoundId", styleKey = "kickMarkerStyle",
        lineColorKey = "kickLineColor",
    })
    shankMarker = NewMarker({
        key = "shank", ids = L.SHANK_IDS, fallbackCost = L.FALLBACK_MAX - L.SHANK_FALLBACK_GAIN, gain = true,
        dim = C.shankDim, lit = C.shankLit,
        glowKey = "shankGlow", glowWidthKey = "shankGlowWidth",
        glowColorKey = "shankGlowColor", glowBrightKey = "shankGlowBright", soundKey = "shankSound", soundIdKey = "shankSoundId", styleKey = "shankMarkerStyle",
        lineColorKey = "shankLineColor",
    })
    gougeMarker = NewMarker({
        key = "gouge", ids = L.GOUGE_IDS, fallbackCost = L.GOUGE_FALLBACK_COST, cooldown = true,
        dim = C.gougeDim, lit = C.gougeLit,
        glowKey = "gougeGlow", glowWidthKey = "gougeGlowWidth",
        glowColorKey = "gougeGlowColor", glowBrightKey = "gougeGlowBright", soundKey = "gougeSound", soundIdKey = "gougeSoundId", styleKey = "gougeMarkerStyle",
        lineColorKey = "gougeLineColor",
    })
    -- 1.3.0: добивания — засечка с выбранного числа комбо-поинтов (как у Потрошения)
    kidneyMarker = NewMarker({
        key = "kidney", ids = L.KIDNEY_IDS, fallbackCost = L.KIDNEY_FALLBACK_COST, cooldown = true,
        dim = C.kidneyDim, lit = C.kidneyLit,
        glowKey = "kidneyGlow", glowWidthKey = "kidneyGlowWidth",
        glowColorKey = "kidneyGlowColor", glowBrightKey = "kidneyGlowBright", soundKey = "kidneySound", soundIdKey = "kidneySoundId", styleKey = "kidneyMarkerStyle",
        lineColorKey = "kidneyLineColor",
    })
    ruptureMarker = NewMarker({
        key = "rupture", ids = L.RUPTURE_IDS, fallbackCost = L.RUPTURE_FALLBACK_COST,
        dim = C.ruptureDim, lit = C.ruptureLit,
        glowKey = "ruptureGlow", glowWidthKey = "ruptureGlowWidth",
        glowColorKey = "ruptureGlowColor", glowBrightKey = "ruptureGlowBright", soundKey = "ruptureSound", soundIdKey = "ruptureSoundId", styleKey = "ruptureMarkerStyle",
        lineColorKey = "ruptureLineColor",
    })
    -- 1.4.0: Мясорубка и Ослабление доспеха — так же, без перезарядки
    sndMarker = NewMarker({
        key = "snd", ids = L.SND_IDS, fallbackCost = L.SND_FALLBACK_COST,
        dim = C.sndDim, lit = C.sndLit,
        glowKey = "sndGlow", glowWidthKey = "sndGlowWidth",
        glowColorKey = "sndGlowColor", glowBrightKey = "sndGlowBright", soundKey = "sndSound", soundIdKey = "sndSoundId", styleKey = "sndMarkerStyle",
        lineColorKey = "sndLineColor",
    })
    exposeMarker = NewMarker({
        key = "expose", ids = L.EXPOSE_IDS, fallbackCost = L.EXPOSE_FALLBACK_COST,
        dim = C.exposeDim, lit = C.exposeLit,
        glowKey = "exposeGlow", glowWidthKey = "exposeGlowWidth",
        glowColorKey = "exposeGlowColor", glowBrightKey = "exposeGlowBright", soundKey = "exposeSound", soundIdKey = "exposeSoundId", styleKey = "exposeMarkerStyle",
        lineColorKey = "exposeLineColor",
    })
    -- 1.5.0: Удар в спину — нужен кинжал в правой руке
    backstabMarker = NewMarker({
        key = "backstab", ids = L.BACKSTAB_IDS, fallbackCost = L.BACKSTAB_FALLBACK_COST,
        dim = C.backstabDim, lit = C.backstabLit,
        glowKey = "backstabGlow", glowWidthKey = "backstabGlowWidth",
        glowColorKey = "backstabGlowColor", glowBrightKey = "backstabGlowBright", soundKey = "backstabSound", soundIdKey = "backstabSoundId", styleKey = "backstabMarkerStyle",
        lineColorKey = "backstabLineColor",
    })

    energyBar:SetScript("OnSizeChanged", function()
        HUD:PlaceMarkers()
        HUD:MeasurePlate()
    end)
end

---------------------------------------------------------------------------
-- Комбо-поинты: оригинальный шаблон игры + запасной вариант для скрытых значений
---------------------------------------------------------------------------
local function CreateNativePoint(parent)
    local ok, f = pcall(CreateFrame, "Frame", nil, parent, "RogueComboPointTemplate")
    if ok and f and f.Setup and f.SetActive and f.SetActiveNoAnimation then
        pcall(f.Setup, f)
        return f
    end
    if ok and f then f:Hide() end
    return nil
end

-- Те же текстуры, но заливку решает игра (StatusBar принимает скрытые значения).
local function CreateFallbackPoint(parent, index)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(POINT_SIZE, POINT_SIZE)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    if not U.SetAtlasSafe(bg, "uf-roguecp-bg-dis", true) then
        bg:SetTexture(WHITE)
        bg:SetVertexColor(0.15, 0.15, 0.15, 0.9)
        bg:SetSize(POINT_SIZE - 4, POINT_SIZE - 4)
    end
    bg:SetPoint("CENTER")
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetSize(14, 14)
    bar:SetPoint("CENTER")
    if not U.SetBarAtlas(bar, "uf-roguecp-icon-red", WHITE) then
        bar:SetStatusBarColor(0.9, 0.1, 0.1)
    end
    bar:SetMinMaxValues(index - 1, index)
    bar:SetValue(0)
    f.bar = bar
    return f
end

-- Свечение 5/5: StatusBar с диапазоном 4..5 горит только при 5 поинтах — работает и со скрытыми.
local function CreatePointGlow(parent, anchor)
    local g = CreateFrame("StatusBar", nil, parent)
    g:SetSize(POINT_SIZE + 8, POINT_SIZE + 8)
    g:SetPoint("CENTER", anchor, "CENTER")
    if not U.SetBarAtlas(g, "uf-roguecp-frame-glow", WHITE) then
        g:SetStatusBarColor(1, 0.3, 0.2, 0.6)
    end
    g:GetStatusBarTexture():SetBlendMode("ADD")
    g:SetMinMaxValues(L.MAX_COMBO - 1, L.MAX_COMBO)
    g:SetValue(0)
    g:SetFrameLevel(anchor:GetFrameLevel() + 5)
    U.Pulse(g, 0.3, 1, 0.55)
    return g
end

-- Разовая вспышка в момент набора 5-го поинта.
local function CreatePointFlash(parent, anchor)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(36, 36)
    holder:SetPoint("CENTER", anchor, "CENTER")
    holder:SetFrameLevel(anchor:GetFrameLevel() + 6)
    local tex = holder:CreateTexture(nil, "OVERLAY")
    if not U.SetAtlasSafe(tex, "uf-roguecp-bg-glow", false) then
        tex:SetTexture(WHITE)
        tex:SetVertexColor(1, 0.4, 0.2)
    end
    tex:SetAllPoints()
    tex:SetBlendMode("ADD")
    tex:SetAlpha(0)
    local ag = tex:CreateAnimationGroup()
    local fadeIn = ag:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.1)
    local fadeOut = ag:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetStartDelay(0.1)
    fadeOut:SetDuration(0.45)
    local grow = ag:CreateAnimation("Scale")
    if grow.SetScaleFrom then
        grow:SetScaleFrom(0.7, 0.7)
        grow:SetScaleTo(1.4, 1.4)
    end
    grow:SetDuration(0.55)
    return ag
end

local function CreatePoints()
    pipHolder = CreateFrame("Frame", nil, frame)
    for i = 1, L.MAX_COMBO do
        local p = {}
        p.native = CreateNativePoint(pipHolder)
        p.fallback = CreateFallbackPoint(pipHolder, i)
        p.anchor = p.native or p.fallback
        if p.native then
            p.native:SetSize(POINT_SIZE, POINT_SIZE)
            p.fallback:SetAllPoints(p.native)
            p.fallback:Hide()
        end
        p.glow = CreatePointGlow(pipHolder, p.anchor)
        p.flash = CreatePointFlash(pipHolder, p.anchor)
        points[i] = p
    end
end

---------------------------------------------------------------------------
-- Создание
---------------------------------------------------------------------------
-- Слой и уровень HUD — чтобы кнопки на неймплейте рисовались над ним (nil — HUD не показан).
function HUD:Level()
    if not (frame and frame:IsShown()) then return nil end
    local ok, strata, level = pcall(function() return frame:GetFrameStrata(), frame:GetFrameLevel() end)
    if ok and type(level) == "number" then return strata, level end
    return nil
end

function HUD:Init()
    if self.ready then return end
    frame = CreateFrame("Frame", "TargetlineHUD", UIParent)
    frame:SetFrameStrata(L.PLATE_STRATA) -- кнопки на неймплейте — в том же слое, выше (KickButtons)
    frame:Hide()
    CreateEnergyBar()
    CreatePlayerHealthBar()
    CreatePoints()
    ns.Damage:Init()
    -- 2.3.0: «имя врага по наведению» — наведение на индикаторы (и на полоску врага под фреймом)
    for _, f in ipairs({ frame, energyBar, healthBar, pipHolder }) do
        f:HookScript("OnEnter", U.SafeHandler("name hover", function(self) HUD:SetHovered(self, true) end))
        f:HookScript("OnLeave", U.SafeHandler("name hover", function(self) HUD:SetHovered(self, false) end))
    end
    self.ready = true
end

---------------------------------------------------------------------------
-- Раскладка: элементы над и под полоской здоровья врага, в порядке из «Расположения»
---------------------------------------------------------------------------
function HUD:ApplyLayout()
    if not self.ready then return end
    local db = ns.db
    local h = db.energyHeight
    local scale = db.comboScale / 100

    energyBar:SetHeight(h)
    pipHolder:SetScale(scale)
    pipHolder:SetSize(L.MAX_COMBO * POINT_SIZE + (L.MAX_COMBO - 1) * POINT_SPACING, POINT_SIZE)
    for i, p in ipairs(points) do
        p.anchor:ClearAllPoints()
        p.anchor:SetPoint("LEFT", pipHolder, "LEFT", (i - 1) * (POINT_SIZE + POINT_SPACING), 0)
        if p.native then p.fallback:SetAllPoints(p.native) end
        p.glow:SetShown(db.comboGlow)
    end

    -- «Только в бою» у каждого элемента своё: вне боя такой элемент скрыт, остальные сдвигаются.
    local inCombat = self.inCombat and true or false
    energyBar:SetShown(L.ItemShown(db, "energy", inCombat))
    healthBar:SetShown(L.ItemShown(db, "health", inCombat))
    healthBar:SetHeight(db.playerHealthHeight)
    U.SetBarFrame(energyBar, db, "energy") -- 2.17.0: рамка по выбору
    U.SetBarFrame(healthBar, db, "playerHealth")
    self:ApplyHoverMouse()
    pipHolder:SetShown(L.ItemShown(db, "combo", inCombat))
    energyBar:ClearAllPoints()
    healthBar:ClearAllPoints()
    pipHolder:ClearAllPoints()

    -- Порядок задаёт список «Расположение»: что выше полоски врага — над ней, что ниже — под ней.
    -- Фрейм совпадает с полоской здоровья врага; элементы цепляются к её верхнему или нижнему краю.
    local stack = L.HudStack(db, POINT_SIZE * scale, inCombat)
    stackNow = stack -- кастбар и имя врага ставит PlacePlateParts (из Refresh)
    local bars = { energy = energyBar, health = healthBar }
    local function place(item, above)
        local y = item.y
        local edge, other, dir = "BOTTOM", "TOP", 1
        if not above then edge, other, dir = "TOP", "BOTTOM", -1 end
        local bar = bars[item.key]
        if bar then
            bar:SetPoint(edge .. "LEFT", frame, other .. "LEFT", 0, dir * y)
            bar:SetPoint(edge .. "RIGHT", frame, other .. "RIGHT", 0, dir * y)
        elseif item.key == "combo" then
            -- смещения у масштабированного фрейма задаются в его собственных единицах;
            -- comboX — пользовательский сдвиг вправо/влево в экранных пикселях
            pipHolder:SetPoint(L.AlignPoint(edge, db.comboAlign), frame, L.AlignPoint(other, db.comboAlign),
                db.comboX / scale, dir * y / scale)
        end
    end
    for _, item in ipairs(stack.above) do place(item, true) end
    for _, item in ipairs(stack.below) do place(item, false) end

    ssMarker:ApplyStyle()
    evisMarker:ApplyStyle()
    shankMarker:ApplyStyle()
    riposteMarker:ApplyStyle()
    kickMarker:ApplyStyle()
    gougeMarker:ApplyStyle()
    kidneyMarker:ApplyStyle()
    ruptureMarker:ApplyStyle()
    sndMarker:ApplyStyle()
    exposeMarker:ApplyStyle()
    backstabMarker:ApplyStyle()
    for _, m in ipairs(specMarkers) do m:ApplyStyle() end
    self:PlaceMarkers()
    self:Refresh()
end

-- Замер полоски здоровья врага (в единицах нашего фрейма) — по нему рисуется предпросмотр.
local function PlainNumber(v)
    return type(v) == "number" and not L.IsSecret(v)
end

-- Неймплейт, к которому прицеплен HUD, всё ещё неймплейт цели? (0.23.7) Цель сняли — игра сразу
-- уменьшает её неймплейт до обычного, а отцепляемся мы чуть позже: такой замер портил предпросмотр.
local function StillTarget(plate)
    if not plate then return false end
    if UnitExists and not UnitExists("target") then return false end
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return true end
    local ok, tp = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    return ok and tp == plate
end

-- Цель за камерой (1.0.1): игра не убирает её неймплейт, а держит у края экрана с меткой «за камерой» и в
-- другом масштабе — такой замер уменьшал полосу врага в предпросмотре, пока вы отвёрнуты от цели.
-- Не узнать (скрытое значение) — тоже не мерим: остаётся прошлый замер.
local function BehindCamera(plate)
    local ok, v = pcall(function()
        local uf = plate and plate.UnitFrame
        if not uf then return false end
        local api = C_NamePlateManager and C_NamePlateManager.IsNamePlateUnitBehindCamera
        if api and uf.unit then
            local okApi, r = pcall(api, uf.unit)
            if okApi and r ~= nil then return r end
        end
        return uf.isBehindCamera -- то же, что запомнила игра по событию
    end)
    if not ok or L.IsSecret(v) then return true end
    return v == true
end
HUD.BehindCamera = BehindCamera -- для проверок

-- Полоса цели сейчас видна на экране? (1.0.2) Отвернулись от цели — её неймплейт уходит за край экрана
-- (а не только «за камеру»), и игра держит его в обычном масштабе, не в масштабе цели: такой замер снова
-- уменьшал полосу в предпросмотре. Мерим только видимую на экране полосу, иначе остаётся прошлый замер.
local function Hidden(region)
    if not (region and region.IsVisible) then return false end
    local ok, v = pcall(region.IsVisible, region)
    return ok and v == false -- не узнали — судим по остальным признакам
end

local rectBroken -- координаты рамки не читаются (запрет игры) — больше не пробуем до /reload
local function OffScreen()
    if rectBroken or not UIParent then return false end
    local ok, off = pcall(function()
        local l, b, w, h = frame:GetRect()
        local s, ps = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        local vals = { l, b, w, h, s, ps, sw, sh }
        for i = 1, 8 do
            if not PlainNumber(vals[i]) then return nil end -- нет координат — не знаем
        end
        l, b, w, h, sw, sh = l * s, b * s, w * s, h * s, sw * ps, sh * ps
        return l >= sw or l + w <= 0 or b >= sh or b + h <= 0
    end)
    if not ok then rectBroken = true return false end
    return off == true
end

local function PlateOnScreen(plate)
    if BehindCamera(plate) then return false end
    if Hidden(frame) or Hidden(plate) or Hidden(plate and plate.UnitFrame) then return false end
    return not OffScreen()
end
HUD.PlateOnScreen = PlateOnScreen -- для проверок

-- Последние замеры, менявшие предпросмотр: /tl debug пишет их в debugPlate (не сохраняются сами).
local measureLog = {}
local function ScaleOf(region)
    if not (region and region.GetEffectiveScale) then return "-" end
    local ok, s = pcall(region.GetEffectiveScale, region)
    if ok and PlainNumber(s) then return string.format("%.3f", s) end
    return "?"
end
local function LogMeasure(what, old, new)
    local plate = HUD.plate
    local uf = plate and plate.UnitFrame
    measureLog[#measureLog + 1] = string.format("%s %s %s->%s scale plate=%s uf=%s hc=%s hud=%s",
        date and date("%H:%M:%S") or "?", what, tostring(old), tostring(new),
        plate and ScaleOf(plate) or "-", uf and ScaleOf(uf) or "-", HUD.anchor and ScaleOf(HUD.anchor) or "-", ScaleOf(frame))
    if #measureLog > 10 then table.remove(measureLog, 1) end
end

function HUD:MeasurePlate()
    local anchor, bar = self.anchor, self.healthBar or self.anchor
    if not (self.ready and anchor and frame:IsShown()) then return end
    if not StillTarget(self.plate) or not PlateOnScreen(self.plate) then return end
    -- 1.0.3: мерим только полосу здоровья, которая сейчас стоит в этом неймплейте. Отвернулись от цели —
    -- игра на миг забирает у неймплейта UnitFrame (возвращает в пул), HUD висит на пустой рамке неймплейта,
    -- и замер давал всю рамку — 238x95 вместо 208x25 (журнал /tl debug пользователя).
    local uf = self.plate and self.plate.UnitFrame
    if not uf or (anchor ~= uf.HealthBarsContainer and anchor ~= uf.healthBar) then return end
    local ok, w, h = pcall(function()
        local fs = frame:GetEffectiveScale()
        local aw, as = anchor:GetWidth(), anchor:GetEffectiveScale()
        local bh, bs = bar:GetHeight(), bar:GetEffectiveScale()
        if not (PlainNumber(fs) and PlainNumber(aw) and PlainNumber(as) and PlainNumber(bh) and PlainNumber(bs)) then return nil end
        if fs <= 0 then return nil end
        return aw * as / fs, bh * bs / fs
    end)
    if not (ok and w and h and w > 20) then return end
    w, h = math.floor(w + 0.5), math.floor(h + 0.5)
    local db = ns.db
    -- Масштаб неймплейта плавно меняется с расстоянием, и округление прыгает 207↔208 — это не изменение.
    local function Moved(old, new) return type(old) ~= "number" or math.abs(old - new) > 1 end
    if Moved(db.plateWidth, w) or Moved(db.plateHeight, h) then
        LogMeasure("bar", tostring(db.plateWidth) .. "x" .. tostring(db.plateHeight), w .. "x" .. h)
        db.plateWidth, db.plateHeight = w, h
        if ns.Preview then ns.Preview:Layout() end
    end
end

function HUD:PlaceMarkers()
    if not self.ready then return end
    ssMarker:Place()
    evisMarker:Place()
    shankMarker:Place()
    riposteMarker:Place()
    kickMarker:Place()
    gougeMarker:Place()
    kidneyMarker:Place()
    ruptureMarker:Place()
    sndMarker:Place()
    exposeMarker:Place()
    backstabMarker:Place()
    for _, m in ipairs(specMarkers) do m:Place() end
end

---------------------------------------------------------------------------
-- Привязка к неймплейту цели
---------------------------------------------------------------------------
local function TargetIsHostile()
    if not UnitExists("target") then return false end
    local ok, can = pcall(UnitCanAttack, "player", "target")
    if not ok then return false end
    if L.IsSecret(can) then return true end
    return can and true or false
end

local function ShouldShow()
    local db = ns.db
    if not db or not db.enabled then return false end
    -- Элементы прячутся по отдельности (ApplyLayout); урон Потрошения на полоске врага виден всегда.
    return TargetIsHostile()
end

local function GetTargetPlate()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if ok then return plate end
    return nil
end

---------------------------------------------------------------------------
-- Кастбар и имя врага: у неймплейта цели их ставит аддон — по списку «Расположение»
---------------------------------------------------------------------------
-- Кастбар двигается целиком (CastBarsContainer: полоса, значок и название заклинания). Полоска здоровья
-- врага в игре стоит НА кастбаре, поэтому на старое место кастбара ставится невидимая подставка, и полоска
-- здоровья цепляется к ней — остаётся на месте. Смена цели / выключение — всё возвращается как было.
-- Читать точки привязки частей неймплейта игра аддонам не даёт («Can't measure restricted regions»), размеры —
-- даёт. Поэтому на место всё возвращается так, как ставит сама игра (UpdateAnchors в Forever, её NamePlateSetupOptions).
local moved      -- { uf, cast = { w, h, xOff }, name = true }
local proxy      -- подставка на старом месте кастбара
local hooked = setmetatable({}, { __mode = "k" })
local trace = { cast = "-", name = "-", places = 0, hooks = 0, err = nil } -- для /tl debug: где остановилась перестановка

local function SetupOptions()
    return type(NamePlateSetupOptions) == "table" and NamePlateSetupOptions or {}
end

local function Num(v, default)
    v = tonumber(v)
    if v == nil or L.IsSecret(v) then return default end
    return v
end

-- Насколько полоска здоровья у́же кастбара справа (место под значок разницы уровней; обычно 0).
local function LevelShift(uf)
    local ok, a, b = pcall(function() return uf.HealthBarsContainer:GetWidth(), uf.CastBarsContainer:GetWidth() end)
    if not (ok and PlainNumber(a) and PlainNumber(b)) then return 0 end
    local d = a - b
    if math.abs(d) < 0.5 then d = 0 end
    return d
end

-- Как в игре: кастбар — внизу неймплейта, с отступами по бокам.
local function GameCastPoints(region, uf)
    local inset = Num(SetupOptions().insetWidth, 12)
    region:ClearAllPoints()
    region:SetPoint("BOTTOMLEFT", uf, "BOTTOMLEFT", inset, 0)
    region:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -inset, 0)
end

-- Как в игре: полоска здоровья стоит на кастбаре (или на подставке на его месте).
local function GameHealthPoints(hc, base, xOff)
    local sp = Num(SetupOptions().castBarToHealthBarSpacing, 2)
    hc:ClearAllPoints()
    hc:SetPoint("BOTTOMLEFT", base, "TOPLEFT", 0, sp)
    hc:SetPoint("BOTTOMRIGHT", base, "TOPRIGHT", xOff or 0, sp)
end

-- Как в игре: имя врага по стилю из настроек неймплейтов (в Forever — над полоской, по центру).
local function GameNamePoints(name, uf)
    local o = SetupOptions()
    local hc = uf.HealthBarsContainer
    local text = hc and hc.healthBar and hc.healthBar.Text
    local styles = NamePlateConstants and NamePlateConstants.NAME_ANCHOR_STYLES or {}
    local style = o.unitNameAnchorStyle
    local above = Num(o.healthBarToNameAboveSpacing, 2)
    name:ClearAllPoints()
    if style ~= nil and style == styles.InsideHealthBar then
        name:SetJustifyH("LEFT")
        name:SetPoint("LEFT", hc, "LEFT", 4, 0)
        name:SetPoint("RIGHT", text or hc, text and "LEFT" or "RIGHT", text and -2 or -4, 0)
    elseif style ~= nil and style == styles.CenteredAboveHealthBar then
        name:SetJustifyH("CENTER")
        name:SetPoint("BOTTOM", hc, "TOP", 0, above)
    else
        name:SetJustifyH(o.nameJustificationWhenAboveHealthBar or "CENTER")
        name:SetPoint("BOTTOMLEFT", hc, "TOPLEFT", 0, above)
        local level = uf.PlayerLevelDiffFrame
        if o.healthTextInsideBarWhenNameAboveHealthBar ~= false or not text then
            if level and LevelShift(uf) < 0 then
                name:SetPoint("RIGHT", level, "RIGHT", 0, 0)
            else
                name:SetPoint("RIGHT", hc, "RIGHT", 0, 0)
            end
        else
            name:SetPoint("RIGHT", text, "LEFT", -2, 0)
        end
    end
end

-- Множитель: смещение в единицах нашего фрейма → в единицах scaled (смещения задаются в единицах самого региона).
local function Ratio(scaled)
    local fs, rs = frame:GetEffectiveScale(), scaled:GetEffectiveScale()
    if not (PlainNumber(fs) and PlainNumber(rs)) or rs <= 0 then return nil end
    return fs / rs
end

local function HideProxy()
    if proxy then
        proxy:ClearAllPoints()
        proxy:Hide()
    end
end

local function RestoreCast()
    local m = moved and moved.cast
    if not m then return end
    moved.cast = nil
    local uf = moved.uf
    local ok, err = pcall(GameCastPoints, uf.CastBarsContainer, uf)
    if ok then ok, err = pcall(GameHealthPoints, uf.HealthBarsContainer, uf.CastBarsContainer, m.xOff) end
    if not ok then trace.err = "restore cast: " .. tostring(err) end
    HideProxy()
end

-- 2.1.0: сокращение имени врага. Текст ставит игра (SetText); если он не скрытый и включено «до N знаков» —
-- ставим поверх сокращённый. Если «по ширине полос» — у строки своя ширина и без переноса: лишнее игра сама
-- заменяет на «...». Ширину текста меряем на своей строке вне неймплейта (неймплейт мерить нельзя).
local nameState = setmetatable({}, { __mode = "k" }) -- [строка имени] = { orig, ours, wrap }
local settingName = false
local measurer

local function TextWidth(name, text)
    if type(text) ~= "string" or L.IsSecret(text) then return nil end
    local ok, w = pcall(function()
        if not measurer then
            measurer = UIParent:CreateFontString(nil, "BACKGROUND", "GameFontHighlightSmall")
            measurer:Hide()
        end
        local font, size, flags = name:GetFont()
        if font and not L.IsSecret(font) then measurer:SetFont(font, size, flags) end
        measurer:SetText(text)
        return measurer:GetStringWidth()
    end)
    if ok and PlainNumber(w) then return w end
    return nil
end

local function SetNameText(name, text)
    settingName = true
    local ok, err = pcall(name.SetText, name, text)
    settingName = false
    if not ok then trace.err = "name text: " .. tostring(err) end
end

-- Сокращение (текст и ширина) по настройкам; text — что поставила игра (nil — взять со строки).
local function FitName(name, ratio, text)
    local st = nameState[name]
    if not st then
        local okW, wrap = pcall(name.GetWordWrap, name)
        st = { wrap = (okW and type(wrap) == "boolean") and wrap or nil }
        nameState[name] = st
    end
    if text == nil then
        local ok, t = pcall(name.GetText, name)
        if ok then
            text = t
            -- на строке наш сокращённый текст — значит, игра его ещё не меняла
            if st.ours ~= nil and not L.IsSecret(t) and t == st.ours then text = st.orig end
        end
    end
    st.orig = text
    local db = ns.db
    local shown = L.NameText(db, text)
    if shown ~= text then
        st.ours = shown
        SetNameText(name, shown)
    elseif st.ours ~= nil then
        st.ours = nil -- сокращение выключили — вернуть полный текст
        SetNameText(name, text)
    end
    if db.nameFitWidth and ratio then
        local limit = L.PreviewBar(db) * ratio
        pcall(name.SetWordWrap, name, false)
        local w = TextWidth(name, shown)
        -- ширина текста неизвестна (имя скрыто) — своя ширина всегда; иначе только если не влезает
        if w == nil or w > limit then pcall(name.SetWidth, name, limit) else pcall(name.SetWidth, name, 0) end
    else
        pcall(name.SetWidth, name, 0)
    end
end

-- Вернуть имени текст и перенос, как у игры.
local function UnfitName(name)
    local st = name and nameState[name]
    if not st then return end
    if st.ours ~= nil then
        st.ours = nil
        if st.orig ~= nil then SetNameText(name, st.orig) end
    end
    if st.wrap ~= nil then pcall(name.SetWordWrap, name, st.wrap) end
end

-- 2.3.0: имя врага — только при наведении на индикаторы над ним (2.4.0 — и сами индикаторы). Мышь у наших фреймов — только движение
-- (наведение), щелчки проходят насквозь. Имя прячется прозрачностью (показ/скрытие строки — дело игры).
local hovered = {}
local hoverHideToken = 0
local function ClearHovered() for k in pairs(hovered) do hovered[k] = nil end end

-- 2.4.0: так же — полосы энергии и здоровья и комбо-поинты (у каждой своя галочка). Спрятанное — прозрачное,
-- но мышь ловит: навести можно и на пустое место, где оно стоит.
function HUD:ApplyNameHover()
    if not self.ready then return end
    local db, away, keyShown = ns.db, next(hovered) == nil, self.keyShown
    energyBar:SetAlpha(L.IndicatorHidden(db, "energy", away, keyShown) and 0 or 1)
    healthBar:SetAlpha(L.IndicatorHidden(db, "health", away, keyShown) and 0 or 1)
    pipHolder:SetAlpha(L.IndicatorHidden(db, "combo", away, keyShown) and 0 or 1)
    if ns.Preview and ns.Preview.UpdateNameHover then pcall(ns.Preview.UpdateNameHover, ns.Preview) end
    local name = moved and moved.name and moved.uf and moved.uf.name
    if not name then return end
    pcall(name.SetAlpha, name, L.IndicatorHidden(db, "name", away, keyShown) and 0 or 1)
end

-- 2.5.0: клавиша (общая настройка «Полос») переключает показ индикаторов с галочкой «Отображать по нажатию
-- клавиши». Клавиша — привязка-перекрытие на нашу кнопку: ставится только вне боя (так устроена игра),
-- в бою — после боя. Сама кнопка ничего защищённого не делает — жмётся и в бою.
-- 2.10.1: после входа в игру и после загрузки профиля индикаторы видны (было: спрятаны до первого нажатия —
-- пользователя путало, что интерфейса нет).
HUD.keyShown = true
local toggleButton, bindingPending

function HUD:SetKeyShown(on)
    self.keyShown = on and true or false
    self:ApplyNameHover()
    if ns.KickButtons and ns.KickButtons.UpdateAll then ns.KickButtons:UpdateAll() end -- 2.6.0: и кнопки
    if ns.Preview and ns.Preview.Animate then pcall(ns.Preview.Animate, ns.Preview) end
end

function HUD:ToggleKeyShown()
    self:SetKeyShown(not self.keyShown)
end

function HUD:ApplyToggleBinding()
    if not toggleButton then
        toggleButton = CreateFrame("Button", "TargetlineToggleButton", UIParent)
        toggleButton:SetScript("OnClick", U.SafeHandler("toggle key", function() HUD:ToggleKeyShown() end))
    end
    if InCombatLockdown and InCombatLockdown() then
        bindingPending = true
        return false
    end
    bindingPending = false
    if not (ClearOverrideBindings and SetOverrideBindingClick) then return false end
    local key = ns.db.toggleKeyEnabled and ns.db.toggleKey or "" -- 2.6.0: выключено — клавиши нет
    local ok, err = pcall(function()
        ClearOverrideBindings(toggleButton)
        if type(key) == "string" and key ~= "" then
            SetOverrideBindingClick(toggleButton, true, key, "TargetlineToggleButton")
        end
    end)
    if not ok then U.LogError("toggle binding", err) end
    return ok
end

function HUD:OnCombatEnded()
    if bindingPending then self:ApplyToggleBinding() end
end

function HUD:SetHovered(f, on)
    if on then
        hovered[f] = true
        hoverHideToken = hoverHideToken + 1
        return self:ApplyNameHover()
    end
    hovered[f] = nil
    -- перешли с одной полосы на другую: «ушли» и «пришли» почти разом — не мигать
    hoverHideToken = hoverHideToken + 1
    local token = hoverHideToken
    if C_Timer and C_Timer.After then
        C_Timer.After(0.1, function() if token == hoverHideToken then HUD:ApplyNameHover() end end)
    else
        self:ApplyNameHover()
    end
end

function HUD:ApplyHoverMouse()
    local on = L.AnyOnHover(ns.db)
    for _, f in ipairs({ frame, energyBar, healthBar, pipHolder }) do
        pcall(function()
            if on then
                f:EnableMouse(true)
                if f.SetMouseClickEnabled then f:SetMouseClickEnabled(false) end
            else
                f:EnableMouse(false)
            end
        end)
    end
    if not on then ClearHovered() end
    self:ApplyNameHover()
end

local function RestoreName()
    local m = moved and moved.name
    if not m then return end
    moved.name = nil
    pcall(moved.uf.name.SetAlpha, moved.uf.name, 1) -- имя снова видно (его ставит игра)
    pcall(UnfitName, moved.uf.name)
    local ok, err = pcall(GameNamePoints, moved.uf.name, moved.uf)
    if not ok then trace.err = "restore name: " .. tostring(err) end
end

function HUD:RestorePlateParts()
    if not moved then return end
    RestoreCast()
    RestoreName()
    moved = nil
end

local function FindItem(key)
    if not stackNow then return nil end
    for _, item in ipairs(stackNow.above) do if item.key == key then return item, true end end
    for _, item in ipairs(stackNow.below) do if item.key == key then return item, false end end
    return nil
end

local function PlaceCast(uf)
    local item, above = FindItem("cast")
    local container, hc = uf.CastBarsContainer, uf.HealthBarsContainer
    if not (item and container and hc) then
        trace.cast = not item and "not in stack" or not container and "no CastBarsContainer" or "no HealthBarsContainer"
        return RestoreCast()
    end
    local ratio = Ratio(container)
    if not ratio then trace.cast = "scale secret"; return RestoreCast() end
    if not moved.cast then
        local w, h = container:GetWidth(), container:GetHeight()
        if not (PlainNumber(w) and PlainNumber(h)) then trace.cast = "size secret"; return end
        moved.cast = { w = w, h = h, xOff = LevelShift(uf) }
    end
    local m = moved.cast
    if not proxy then proxy = CreateFrame("Frame") end
    proxy:SetParent(uf)
    GameCastPoints(proxy, uf)
    proxy:SetHeight(m.h)
    proxy:Show()
    GameHealthPoints(hc, proxy, m.xOff)
    container:ClearAllPoints()
    container:SetWidth(m.w)
    -- левый край — как в игре (у полоски здоровья и кастбара он общий)
    if above then
        container:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, item.y * ratio)
    else
        container:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -item.y * ratio)
    end
    trace.cast = "placed y=" .. tostring(item.y) .. (above and " above" or " below")
end

local function PlaceName(uf)
    local item, above = FindItem("name")
    local name = uf.name
    if not (item and name and name.GetParent) then
        trace.name = not item and "not in stack" or "no name"
        return RestoreName()
    end
    local ratio = Ratio(name:GetParent())
    if not ratio then trace.name = "scale secret"; return RestoreName() end
    moved.name = true
    if not hooked[name] and hooksecurefunc then
        hooked[name] = true
        -- игра поставила новый текст имени (смена цели, UNIT_NAME_UPDATE) — сократить заново
        hooksecurefunc(name, "SetText", U.SafeHandler("name text", function(fs, text)
            if settingName or L.platePartsBlocked then return end
            if not (moved and moved.name and moved.uf and moved.uf.name == fs) then return end
            local r = Ratio(fs:GetParent())
            FitName(fs, r, text)
        end))
    end
    local y = item.y * ratio
    -- Одна точка привязки — у левого края, по центру или у правого края полоски врага; ширина — по тексту.
    -- (Растянутое на ширину полоски имя с выравниванием текста внутри в игре всегда стояло справа.)
    local align = ns.db.nameAlign
    local edge, other, dir = "BOTTOM", "TOP", 1
    if not above then edge, other, dir = "TOP", "BOTTOM", -1 end
    name:ClearAllPoints()
    HUD:ApplyNameHover() -- 2.3.0: «только по наведению»
    FitName(name, ratio) -- ширина: 0 — по тексту; «по ширине полос» — своя, если текст не влезает
    name:SetJustifyH(L.JustifyFor(align))
    name:SetPoint(L.AlignPoint(edge, align), frame, L.AlignPoint(other, align), 0, dir * y)
    trace.name = "placed y=" .. tostring(item.y) .. (above and " above" or " below")
end

-- Замер высот кастбара и строки имени (в единицах нашего фрейма); true — изменились.
local function MeasureParts(uf)
    local ok, castH, nameH = pcall(function()
        local fs = frame:GetEffectiveScale()
        if not PlainNumber(fs) or fs <= 0 then return nil end
        local c, n
        local container = uf.CastBarsContainer
        if container then
            local h, sc = container:GetHeight(), container:GetEffectiveScale()
            if PlainNumber(h) and PlainNumber(sc) then c = h * sc / fs end
        end
        local name = uf.name
        if name and name.GetLineHeight and name.GetParent then
            local h, sc = name:GetLineHeight(), name:GetParent():GetEffectiveScale()
            if PlainNumber(h) and PlainNumber(sc) then n = h * sc / fs end
        end
        return c, n
    end)
    if not ok then return false end
    local db, changed = ns.db, false
    if castH and castH >= 4 then
        castH = math.floor(castH + 0.5)
        if db.plateCastHeight ~= castH then
            LogMeasure("cast", db.plateCastHeight, castH)
            db.plateCastHeight, changed = castH, true
        end
    end
    if nameH and nameH >= 4 then
        nameH = math.floor(nameH + 0.5)
        if db.plateNameHeight ~= nameH then
            LogMeasure("name", db.plateNameHeight, nameH)
            db.plateNameHeight, changed = nameH, true
        end
    end
    return changed
end

-- Игра не дала тронуть части неймплейта (0.23.8): «Can't measure restricted regions», «Lua Taint» и т. п.
-- Каждая такая попытка — ошибка в коде игры, приписанная аддону; повторяясь при каждом обновлении неймплейта,
-- они вызывают окно «аддоны вызывают много ошибок». Поэтому до конца сессии кастбар и имя врага ставит игра,
-- а раскладка HUD перестаёт оставлять под них место (L.ItemShown).
function HUD:BlockPlateParts(err)
    if L.platePartsBlocked then return end
    L.platePartsBlocked = true
    trace.blocked = tostring(err)
    U.LogError("plate parts blocked", err)
    pcall(self.RestorePlateParts, self)
    if (ns.db.moveEnemyCast or ns.db.moveEnemyName) and ns.Print then
        ns.Print(ns.T("игра не даёт аддону двигать кастбар и имя врага — до перезагрузки их ставит игра."))
    end
    if ns.Preview then pcall(ns.Preview.Layout, ns.Preview) end
    self:ApplyLayout()
end

function HUD:PlacePlateParts(uf)
    if moved and moved.uf ~= uf then self:RestorePlateParts() end
    if not uf or L.platePartsBlocked then return end
    if not hooked[uf] and uf.UpdateAnchors and hooksecurefunc then
        hooked[uf] = true
        -- Игра сама заново расставляет свои части (настройки, масштаб, смена юнита) — ставим их снова.
        hooksecurefunc(uf, "UpdateAnchors", U.SafeHandler("plate anchors", function(f)
            trace.hooks = trace.hooks + 1
            if L.platePartsBlocked then return end
            if not (moved and moved.uf == f) then return end
            -- игра заново поставила кастбар, полоску здоровья и имя на свои места (все три сразу)
            moved.cast, moved.name = nil, nil
            HideProxy()
            local plate = GetTargetPlate()
            if plate and plate.UnitFrame == f and frame:IsShown() then
                HUD:PlacePlateParts(f)
            else
                moved = nil
            end
        end))
    end
    moved = moved or { uf = uf }
    if PlateOnScreen(self.plate) and MeasureParts(uf) then
        if ns.Preview then ns.Preview:Layout() end
        return self:ApplyLayout() -- новые высоты — новая раскладка; ApplyLayout → Refresh → сюда же
    end
    trace.places = trace.places + 1
    local ok, err = pcall(PlaceCast, uf)
    if not ok then
        trace.cast, trace.err = "error", tostring(err)
        if L.IsPlateBlockError(err) then return self:BlockPlateParts(err) end
        pcall(RestoreCast)
    end
    ok, err = pcall(PlaceName, uf)
    if not ok then
        trace.name, trace.err = "error", tostring(err)
        if L.IsPlateBlockError(err) then return self:BlockPlateParts(err) end
        pcall(RestoreName)
    end
end

-- /tl debug: что видно у неймплейта цели и где остановилась перестановка кастбара и имени.
local function Describe(region, names)
    if not region then return "nil" end
    local out = {}
    local okN, n = pcall(region.GetNumPoints, region)
    out[#out + 1] = "pts=" .. tostring(okN and n) -- сами точки игра читать не даёт
    local okW, w = pcall(region.GetWidth, region)
    local okH, h = pcall(region.GetHeight, region)
    local okS, sc = pcall(function() return region.GetEffectiveScale and region:GetEffectiveScale() end)
    local okV, vis = pcall(region.IsShown, region)
    out[#out + 1] = string.format("size=%s x %s scale=%s shown=%s", tostring(okW and w), tostring(okH and h),
        tostring(okS and sc), tostring(okV and vis))
    return table.concat(out, " ")
end

function HUD:PlateDebugInfo()
    local db = ns.db
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    add(string.format("plate: moveCast=%s moveName=%s castOffset=%s nameOffset=%s castH=%s nameH=%s layout=%s",
        tostring(db.moveEnemyCast), tostring(db.moveEnemyName), tostring(db.castOffset), tostring(db.nameOffset),
        tostring(db.plateCastHeight), tostring(db.plateNameHeight), table.concat(db.layout or {}, ",")))
    local st = {}
    for _, side in ipairs({ "above", "below" }) do
        for _, item in ipairs(stackNow and stackNow[side] or {}) do st[#st + 1] = side .. ":" .. item.key .. "@" .. tostring(item.y) end
    end
    add("stack: " .. (stackNow and table.concat(st, " ") or "nil"))
    add(string.format("trace: cast=%s name=%s places=%d hooks=%d blocked=%s err=%s", trace.cast, trace.name, trace.places,
        trace.hooks, tostring(trace.blocked or false), tostring(trace.err)))
    local plate = GetTargetPlate()
    local uf = plate and plate.UnitFrame
    add(string.format("target plate=%s uf=%s movedUf=%s hudShown=%s hudParentIsPlate=%s hooked=%s UpdateAnchors=%s",
        tostring(plate ~= nil), tostring(uf ~= nil), tostring(moved and moved.uf == uf), tostring(frame and frame:IsShown()),
        tostring(frame and plate and frame:GetParent() == plate), tostring(uf and hooked[uf] or false), type(uf and uf.UpdateAnchors)))
    if uf then
        local names = { [frame] = "HUD", [uf] = "uf", [plate] = "plate" }
        if proxy then names[proxy] = "proxy" end
        if uf.CastBarsContainer then names[uf.CastBarsContainer] = "cast" end
        if uf.HealthBarsContainer then names[uf.HealthBarsContainer] = "hc" end
        add("cast: " .. Describe(uf.CastBarsContainer, names))
        add("hc: " .. Describe(uf.HealthBarsContainer, names))
        add("name: " .. Describe(uf.name, names))
        if uf.name then
            local okJ, j = pcall(uf.name.GetJustifyH, uf.name)
            local okS, sw = pcall(uf.name.GetStringWidth, uf.name)
            add("name text: align=" .. tostring(db.nameAlign) .. " justify=" .. tostring(okJ and j) .. " stringW=" .. tostring(okS and sw))
        end
        local pn = ns.Preview and ns.Preview.regions and ns.Preview.regions.name
        if pn then
            local okW, w = pcall(pn.GetWidth, pn)
            add("preview name: justify=" .. tostring(pn:GetJustifyH()) .. " w=" .. tostring(okW and w) .. " stringW=" .. tostring(pn:GetStringWidth()))
        end
        add("HUD: " .. Describe(frame, names))
        local keys = {}
        for k, v in pairs(uf) do
            if type(k) == "string" and type(v) == "table" and k:match("^%u") then keys[#keys + 1] = k end
        end
        table.sort(keys)
        add("uf children: " .. table.concat(keys, ","))
    end
    add("measures: " .. (#measureLog > 0 and table.concat(measureLog, " ; ") or "none"))
    return table.concat(lines, " | ")
end

function HUD:Record(reason)
    if not ns.db then return end
    local ok, info = pcall(self.PlateDebugInfo, self)
    ns.db.debugPlate = { reason = reason, time = date and date("%Y-%m-%d %H:%M:%S") or "?",
        info = ok and info or ("error: " .. tostring(info)) }
    return ns.db.debugPlate.info
end

function HUD:Detach()
    if not self.ready then return end
    self:RestorePlateParts()
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetParent(UIParent)
    self.anchor, self.healthBar, self.plate = nil, nil, nil
    lastPoints = nil
    if ns.Overlay then ns.Overlay:HideAll() end
    ssMarker.last, evisMarker.last, shankMarker.last, riposteMarker.last, kickMarker.last = nil, nil, nil, nil, nil
    gougeMarker.last, kidneyMarker.last, ruptureMarker.last = nil, nil, nil
    sndMarker.last, exposeMarker.last, backstabMarker.last = nil, nil, nil
    for _, m in ipairs(specMarkers) do m.last = nil end
    ns.Damage:Detach()
end

function HUD:Refresh()
    if not self.ready then return end
    if not ShouldShow() then return self:Detach() end

    local plate = GetTargetPlate()
    if not plate then return self:Detach() end

    local uf = plate.UnitFrame
    if uf and uf.IsForbidden then
        local ok, forbidden = pcall(uf.IsForbidden, uf)
        if not ok or forbidden then return self:Detach() end
    end
    local container = uf and uf.HealthBarsContainer
    local healthBar = (container and container.healthBar) or (uf and uf.healthBar)
    local anchor = container or healthBar or plate
    local db = ns.db

    local wasShown = frame:IsShown()
    local ok = pcall(function()
        frame:SetParent(plate)
        frame:SetFrameStrata(L.PLATE_STRATA)
        frame:SetFrameLevel(plate:GetFrameLevel() + 20)
        frame:ClearAllPoints()
        frame:SetAllPoints(anchor) -- элементы раскладываются от её краёв (ApplyLayout)
        frame:Show()
    end)
    if not ok then return self:Detach() end
    self.anchor, self.healthBar, self.plate = anchor, healthBar, plate
    self:MeasurePlate()
    self:PlacePlateParts(uf)

    if healthBar then
        ns.Damage:Attach(plate, healthBar)
    else
        ns.Damage:Detach()
    end

    self:UpdateCost()
    self:UpdatePower()
    self:UpdatePlayerHealth()
    self:UpdateCombo(not wasShown)
end

-- Неймплейт может заполниться чуть позже события — проверяем ещё раз на следующем кадре.
function HUD:RefreshSoon()
    self:Refresh()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() HUD:Refresh() end)
    end
end

-- Новая цель: сигналы не должны срабатывать от «первого взгляда» на неё.
local targetSerial = 0 -- 1.0.0: номер смены цели (свой отсчёт дебаффа — только для той цели)
function HUD:OnTargetChanged()
    targetSerial = targetSerial + 1 -- 1.0.0: свой отсчёт дебаффа — только для той цели, по которой били
    ClearHovered() -- новая цель: мышь ещё не наведена на её индикаторы
    if self.ready then self:Detach() end
    self:RefreshSoon()
end

---------------------------------------------------------------------------
-- Цены, энергия, отметки
---------------------------------------------------------------------------
function HUD:OnSpellsChanged()
    if not self.ready then return end
    ssMarker:ResetSpell()
    evisMarker:ResetSpell()
    shankMarker:ResetSpell()
    riposteMarker:ResetSpell()
    kickMarker:ResetSpell()
    gougeMarker:ResetSpell()
    kidneyMarker:ResetSpell()
    ruptureMarker:ResetSpell()
    sndMarker:ResetSpell()
    exposeMarker:ResetSpell()
    backstabMarker:ResetSpell()
    for _, m in ipairs(specMarkers) do m:ResetSpell() end
    ns.Damage:ResetSpell()
    self:UpdateCost()
end

function HUD:UpdateCost()
    if not self.ready then return end
    local okMax, max = pcall(UnitPowerMax, "player", ENERGY)
    if okMax and L.Usable(max) and max > 0 and max ~= maxEnergy then
        maxEnergy = max
        ssMarker:RebuildCurves()
        evisMarker:RebuildCurves()
        shankMarker:RebuildCurves()
        riposteMarker:RebuildCurves()
        kickMarker:RebuildCurves()
        gougeMarker:RebuildCurves()
        kidneyMarker:RebuildCurves()
        ruptureMarker:RebuildCurves()
        sndMarker:RebuildCurves()
        exposeMarker:RebuildCurves()
        backstabMarker:RebuildCurves()
        for _, m in ipairs(specMarkers) do m:RebuildCurves() end
        self:PlaceMarkers()
    end
    ssMarker:UpdateCost()
    evisMarker:UpdateCost()
    shankMarker:UpdateCost()
    riposteMarker:UpdateCost()
    kickMarker:UpdateCost()
    gougeMarker:UpdateCost()
    kidneyMarker:UpdateCost()
    ruptureMarker:UpdateCost()
    sndMarker:UpdateCost()
    exposeMarker:UpdateCost()
    backstabMarker:UpdateCost()
    for _, m in ipairs(specMarkers) do m:UpdateCost() end
    self:UpdateMarkers()
end

function HUD:UpdatePlayerHealth()
    if not (self.ready and frame:IsShown() and ns.db.showPlayerHealth) then return end
    U.UpdatePlayerHealth(healthBar, healthText, ns.db.playerHealthText)
end

function HUD:UpdatePower()
    if not (self.ready and frame:IsShown()) then return end
    pcall(function()
        energyBar:SetMinMaxValues(0, UnitPowerMax("player", ENERGY))
        energyBar:SetValue(UnitPower("player", ENERGY))
    end)
    U.UpdatePowerText(energyText, ns.db.energyText, ENERGY)
    self:UpdateMarkers()
end

-- Отметка Потрошения видна с evisMinCombo поинтов. Если поинты скрыты — прозрачность решает игра.
local evisAlphaCurve, evisAlphaFor
-- Потрошение: засечка видна с evisMinCombo поинтов. → true / false; nil — поинты скрыты (решает кривая,
-- evisMarker.outer — как её применить к рамке). Галочка «Показывать засечку» здесь ни при чём (1.1.0).
local function UpdateEvisGate(value)
    local db = ns.db
    evisMarker.outer = nil
    if not db.evisEnabled then return false end
    if L.Usable(value) then return value >= db.evisMinCombo end
    if evisAlphaFor ~= db.evisMinCombo then
        evisAlphaFor = db.evisMinCombo
        evisAlphaCurve = U.BuildStepCurve((db.evisMinCombo - 0.5) / L.MAX_COMBO, { 1, 1, 1, 0 }, { 1, 1, 1, 1 })
    end
    local curve = evisAlphaCurve
    evisMarker.outer = function(region)
        if not U.ApplyCurveAlpha(region, COMBO, curve) then region:SetAlpha(1) end
    end
    return nil
end

-- 1.3.0: то же для добиваний (Удар по почкам, Рваная рана): засечка видна с db[key .. "MinCombo"] поинтов.
-- Приём выключен или не выучен — false. → true / false; nil — поинты скрыты (m.outer — кривая для рамки).
local comboGateCurves = {}
local function UpdateComboGate(m, on, minCombo, value)
    m.outer = nil
    if not on then return false end
    minCombo = tonumber(minCombo) or 1
    if L.Usable(value) then return value >= minCombo end
    if comboGateCurves[minCombo] == nil then
        comboGateCurves[minCombo] = U.BuildStepCurve((minCombo - 0.5) / L.MAX_COMBO, { 1, 1, 1, 0 }, { 1, 1, 1, 1 }) or false
    end
    local curve = comboGateCurves[minCombo]
    m.outer = function(region)
        if not (curve and U.ApplyCurveAlpha(region, COMBO, curve)) then region:SetAlpha(1) end
    end
    return nil
end

-- 1.0.0: кнопка добивающего — со своего числа поинтов (<key>ButtonMinCombo). Расчёт как у засечки, но в m.btn:
-- active (nil — поинты скрыты, решает m.btn.outer), lit — «горит» (энергии хватает). Засечку не трогает.
local function ButtonComboGate(m, on, minCombo, value)
    local b = m.btn or {}
    m.btn = b
    local markerOuter = m.outer
    b.active = UpdateComboGate(m, on, minCombo, value)
    b.outer = m.outer
    m.outer = markerOuter
    if b.active == false then
        b.lit = false
    elseif m.active ~= false then
        b.lit = m.state -- засечка видна: «горит» уже посчитано
    else
        b.lit = m:QueryAffordable()
    end
end

-- 1.7.0: в незаметности ли игрок / в бою ли цель; nil — игра не сказала (условие не мешает).
local function Stealthed()
    if not IsStealthed then return nil end
    local ok, v = pcall(IsStealthed)
    if not ok or L.IsSecret(v) then return nil end
    return v and true or false
end
local function TargetInCombat()
    if not UnitAffectingCombat then return nil end
    local ok, v = pcall(UnitAffectingCombat, "target")
    if not ok or L.IsSecret(v) then return nil end
    return v and true or false
end

-- 1.1.0: «Только если не действует». Спросить игру о баффе / дебаффе приёма: ok (ответила без ошибки), aura.
-- Свои кровотечения (a.mine) — по названию с фильтром игры PLAYER; иначе — по номерам заклинания.
local auraNames = {}
local function ReadAura(a)
    local CU = C_UnitAuras
    if not CU then return false end
    if a.unit == "target" and not (UnitExists and UnitExists("target")) then return true, nil end
    if a.mine and CU.GetAuraDataBySpellName then
        local name = auraNames[a.key]
        if name == nil then
            local get = C_Spell and C_Spell.GetSpellName
            local ok, n = false, nil
            if get then ok, n = pcall(get, a.ids[1]) end
            name = (ok and type(n) == "string" and not L.IsSecret(n) and n ~= "") and n or false
            auraNames[a.key] = name
        end
        if name then
            local ok, aura = pcall(CU.GetAuraDataBySpellName, a.unit, name, "HARMFUL|PLAYER")
            if not ok then return false end
            return true, aura
        end
    end
    local byId
    if a.unit == "player" then
        byId = CU.GetPlayerAuraBySpellID
    elseif CU.GetUnitAuraBySpellID then
        byId = function(id) return CU.GetUnitAuraBySpellID(a.unit, id) end
    end
    if not byId then return false end
    for _, id in ipairs(a.ids or {}) do
        local ok, aura = pcall(byId, id)
        if not ok then return false end
        if aura ~= nil then return true, aura end
    end
    return true, nil
end

-- Для /tl debug: что аддон видел о баффах / дебаффах (в бою — отдельно: там игра может их скрывать).
local auraStats = {}
local auraTicking = false

-- 1.0.0: свой отсчёт баффа / дебаффа — от вашего применения (в бою игра прячет ауры: функции «аура по заклинанию»
-- возвращают nil). Мясорубка — на вас; Рваная рана, Гаррота, Ослабление доспеха — на той цели, по которой били.
-- Комбо-поинты к событию уже потрачены: берём последние ненулевые за 3 с до него.
-- Не изменились поинты за 1,5 с после удара — промах: отсчёт сбрасываем (L.AuraLanded).
local ownAuraEnd = {}   -- ключ приёма → { ends, guid, serial, points, at }
local spentPoints, spentPointsAt, curPoints, pointsChangedAt
local auraCasts = {}    -- для /tl debug: ключ → { count, points, rank, flat, duration, miss }
local function NotePoints(value)
    local was = curPoints
    curPoints = L.Usable(value) and value or nil
    if curPoints ~= was and GetTime then pointsChangedAt = GetTime() end
    if curPoints and curPoints > 0 and GetTime then spentPoints, spentPointsAt = curPoints, GetTime() end
    if not curPoints or not GetTime then return end
    local now = GetTime()
    for key, t in pairs(ownAuraEnd) do
        if t.points ~= nil then
            local landed = L.AuraLanded(t.points, curPoints, t.at, now)
            if landed == "hit" then
                t.points = nil
            elseif landed == "miss" then
                ownAuraEnd[key] = nil
                local c = auraCasts[key]
                if c then c.miss = (c.miss or 0) + 1 end
            end
        end
    end
end
local function KnownSpell(id)
    if not (IsPlayerSpell and id) then return false end
    local ok, known = pcall(IsPlayerSpell, id)
    return ok and known == true
end
local function TalentRank(ids)
    if not ids then return 0 end
    for rank = #ids, 1, -1 do
        if KnownSpell(ids[rank]) then return rank end
    end
    return 0
end
local function TargetGuid()
    if not UnitGUID then return nil end
    local ok, g = pcall(UnitGUID, "target")
    if not ok or L.IsSecret(g) or type(g) ~= "string" then return nil end
    return g
end
function HUD:OnPlayerCast(spellID)
    if L.IsSecret(spellID) or type(spellID) ~= "number" or not GetTime then return end
    local a
    for _, as in ipairs(L.AURA_SKILLS) do
        for _, id in ipairs(as.ids or {}) do if id == spellID then a = as end end
    end
    local d = a and L.AURA_DURATION[a.key]
    if not d then return end
    local now = GetTime()
    local cp = (spentPointsAt and now - spentPointsAt <= 3) and spentPoints or nil
    local rank = TalentRank(d.pctIds)
    local flat = d.flatId and KnownSpell(d.flatId) or false
    local dur = L.AuraDuration(a.key, cp or 1, rank, flat)
    -- попал ли — по поинтам: до удара (у добивающих — потраченные), сейчас
    local before = d.perPoint and cp or curPoints
    if a.key == "expose" then before = cp end
    local t = { ends = now + dur, serial = targetSerial, at = now, points = before }
    if a.unit == "target" then t.guid = TargetGuid() end
    if t.points ~= nil and curPoints ~= nil and L.AuraLanded(t.points, curPoints, now, now) == "hit" then t.points = nil end
    -- поинты сменились перед самым событием (игра прислала их раньше) — это и есть попадание
    if pointsChangedAt and now - pointsChangedAt <= 0.3 then t.points = nil end
    ownAuraEnd[a.key] = t
    local c = auraCasts[a.key] or { count = 0 }
    auraCasts[a.key] = c
    c.count, c.points, c.rank, c.flat, c.duration = c.count + 1, cp, rank, flat, dur
    self:UpdateMarkers()
end
-- m.auraUp — прятать засечку и сигналы (<key>AuraOnly), m.buttonAuraUp — прятать кнопку (<key>ButtonAuraOnly).
-- Бафф проверяется и когда засечка не видна (0 поинтов сразу после Мясорубки): кнопка при «Когда видна: всегда» —
-- по нему, а не по засечке.
local function AuraGates(m)
    m.auraUp, m.buttonAuraUp = false, false
    local key = m.spec.key
    local a = L.FindAuraSkill(key)
    local db = ns.db
    if not (a and db[key .. "Enabled"] and (db[key .. "AuraOnly"] or db[key .. "ButtonAuraOnly"])) then return end
    local okCall, readOk, aura = pcall(ReadAura, a)
    if not okCall then readOk, aura = false, nil end
    local now = GetTime and GetTime() or nil
    local inCombat = HUD.inCombat or (InCombatLockdown and InCombatLockdown()) or false
    local raw = not readOk and "error" or aura == nil and "nil" or L.IsSecret(aura) and "secret" or "aura"
    local timerEnd = L.OwnTimerEnd(ownAuraEnd[key], a.unit, a.unit == "target" and TargetGuid() or nil, targetSerial)
    readOk, aura = L.AuraWithTimer(readOk, aura, timerEnd, now, inCombat) -- игра молчит в бою — свой отсчёт
    if db[key .. "AuraOnly"] then
        m.auraUp = L.AuraGate(readOk, aura, now, db[key .. "AuraRemind"], a.mine) == "up"
    end
    if db[key .. "ButtonAuraOnly"] then
        m.buttonAuraUp = L.AuraGate(readOk, aura, now, db[key .. "ButtonAuraRemind"], a.mine) == "up"
    end
    local gate = L.AuraGate(readOk, aura, now, 0, a.mine) -- для /tl debug: висит ли вообще
    local s = auraStats[key]
    if not s then
        s = { up = 0, down = 0, unknown = 0, secretTime = 0, timer = 0, raw = {} }
        auraStats[key] = s
    end
    s.last = gate or "unknown"
    local rk = (inCombat and "combat " or "") .. raw -- что ответила игра: aura / nil / error / secret
    s.raw[rk] = (s.raw[rk] or 0) + 1
    if type(aura) == "table" and aura.fromTimer then s.timer = s.timer + 1 end
    if inCombat then
        s[gate or "unknown"] = s[gate or "unknown"] + 1
        if type(aura) == "table" and not L.IsSecret(aura) and L.IsSecret(aura.expirationTime) then
            s.secretTime = s.secretTime + 1
        end
    end
    if gate == "up" then auraTicking = true end -- напоминание за N секунд: событий тогда нет — проверяем сами
end

-- Засечка и сигналы молчат, пока бафф висит. Настоящее состояние (для кнопки без своей галочки) — в m.real.
-- Звук при этом не звучит (UpdateColor смотрит m.auraUp); бафф спадёт — прозвучит, как при появлении засечки.
local function SuppressForAura(m)
    local r = m.real or {}
    m.real = r
    r.active, r.state, r.outer = m.active, m.state, m.outer
    if not m.auraUp then return end
    m.holder:Hide()
    m.glowGate:SetAlpha(0)
    m.active, m.state = false, false
    if frame:IsShown() then m.last = false end
end

function HUD:AuraDebugInfo()
    local parts = {}
    for _, a in ipairs(L.AURA_SKILLS) do
        local s = auraStats[a.key] or {}
        local raw = {}
        for k, n in pairs(s.raw or {}) do raw[#raw + 1] = k .. "=" .. n end
        table.sort(raw)
        parts[#parts + 1] = string.format("aura %s tick=%s button=%s last=%s combat up=%d down=%d unknown=%d secretTime=%d timer=%d game: %s",
            a.key, tostring(ns.db[a.key .. "AuraOnly"]), tostring(ns.db[a.key .. "ButtonAuraOnly"]), tostring(s.last),
            s.up or 0, s.down or 0, s.unknown or 0, s.secretTime or 0, s.timer or 0, table.concat(raw, ","))
    end
    for _, a in ipairs(L.AURA_SKILLS) do
        local c = auraCasts[a.key]
        if c then
            parts[#parts + 1] = string.format("%s casts=%d last points=%s talent=%s/%s duration=%s miss=%d",
                a.key, c.count, tostring(c.points), tostring(c.rank), tostring(c.flat), tostring(c.duration), c.miss or 0)
        end
    end
    return table.concat(parts, " | ")
end

-- Каст цели: (кастует?, notInterruptible). Данные каста врага скрыты — смотрим только, есть ли ответ.
local function TargetCast()
    if UnitCastingInfo then
        local ok, name, _, _, _, _, _, _, locked = pcall(UnitCastingInfo, "target")
        if ok and L.CastPresent(name) then return true, locked end
    end
    if UnitChannelInfo then
        local ok, name, _, _, _, _, _, locked = pcall(UnitChannelInfo, "target")
        if ok and L.CastPresent(name) then return true, locked end
    end
    return false
end

-- Непрерываемый каст прячет черту / подсветку. Скрытый признак отдаём игре: SetAlphaFromBoolean
-- (если игра его не примет — остаётся видно).
local function ApplyLockGate(region, lockRaw)
    if L.CastLocked(lockRaw) == "secret" then
        if region.SetAlphaFromBoolean and pcall(region.SetAlphaFromBoolean, region, lockRaw, 0, 255) then return end
    end
    region:SetAlpha(1)
end

-- Прозрачность рамки по скрытому значению (энергия / поинты): кривая решает, видно ли.
local function CurveGate(powerType, curve)
    return function(gate)
        if not (curve and U.ApplyCurveAlpha(gate, powerType, curve)) then gate:SetAlpha(0) end
    end
end

-- Засечка приёма: m.active — условие «засечка видна» (true / false; nil — решает игра, m.outer применяет его
-- к рамке), m.state — «горит». Сама черта видна, только если включена галочка «Показывать засечку»;
-- цвет полосы, кнопка и сигнальный оверлей от неё не зависят (1.1.0).
local function ShowMarker(m, active)
    m.active = active
    local on = active ~= false and ns.db[m.spec.showKey] and true or false
    m.holder:SetShown(on)
    m.holder:SetAlpha(1)
    if on and m.outer then m.outer(m.holder) end
end

function HUD:UpdateMarkers()
    if not self.ready then return end
    local db = ns.db
    ssMarker.outer = nil
    ShowMarker(ssMarker, db.ssEnabled and true or false)
    ssMarker:UpdateColor(ssMarker.active)
    local backstabOn = (db.backstabEnabled and backstabMarker:IsKnown() and U.HasMainhandDagger()) and true or false
    backstabMarker.outer = nil
    ShowMarker(backstabMarker, backstabOn)
    backstabMarker:UpdateColor(backstabOn)
    local points = U.GetPoints()
    NotePoints(points) -- 1.0.0: для своего отсчёта баффов и дебаффов (и промаха)
    local evisVisible = UpdateEvisGate(points)
    ShowMarker(evisMarker, evisVisible)
    evisMarker:UpdateColor(evisVisible ~= false)
    if evisVisible ~= true then evisMarker.last = nil end -- видимость неизвестна (решает кривая): без звука
    ButtonComboGate(evisMarker, db.evisEnabled, db.evisButtonMinCombo, points)
    local shankOn = (db.shankEnabled and shankMarker:IsKnown() and U.HasOffhandWeapon()) and true or false
    shankMarker.outer = nil
    ShowMarker(shankMarker, shankOn)
    shankMarker:UpdateColor(shankOn)
    -- Riposte: черта только в окне после парирования
    local riposteOn = false
    if db.riposteEnabled and riposteMarker:IsKnown() then riposteOn = riposteMarker:QueryWindow() and true or false end
    riposteMarker.outer = nil
    ShowMarker(riposteMarker, riposteOn)
    riposteMarker:UpdateColor(riposteOn)
    -- Kick: черта только пока цель кастует (и каст можно прервать)
    local kickOn = false
    kickMarker.lockRaw = nil
    if db.kickEnabled and kickMarker:IsKnown() then
        local casting, lockRaw = TargetCast()
        if casting and L.CastLocked(lockRaw) ~= true then
            kickOn = true
            kickMarker.lockRaw = lockRaw
        end
    end
    local raw = kickMarker.lockRaw
    kickMarker.outer = (kickOn and L.CastLocked(raw) == "secret") and function(region) ApplyLockGate(region, raw) end or nil
    ShowMarker(kickMarker, kickOn)
    kickMarker:UpdateColor(kickOn)
    -- Парализующий удар (1.2.0): всегда или только пока цель кастует (непрерываемость каста не важна — это контроль)
    local gougeOn = false
    if db.gougeEnabled and gougeMarker:IsKnown() then
        gougeOn = db.gougeShow ~= "cast" or (TargetCast() and true or false)
    end
    gougeMarker.outer = nil
    ShowMarker(gougeMarker, gougeOn)
    gougeMarker:UpdateColor(gougeOn)
    auraTicking = false
    for _, m in ipairs({ kidneyMarker, ruptureMarker, sndMarker, exposeMarker }) do
        local key = m.spec.key
        local visible = UpdateComboGate(m, db[key .. "Enabled"] and m:IsKnown(), db[key .. "MinCombo"], points)
        AuraGates(m) -- 1.1.0: бафф / дебафф висит
        ShowMarker(m, visible)
        m:UpdateColor(visible ~= false)
        if visible ~= true then m.last = nil end -- видимость неизвестна (решает кривая): без звука
        ButtonComboGate(m, db[key .. "Enabled"] and m:IsKnown(), db[key .. "ButtonMinCombo"], points)
        SuppressForAura(m)
    end
    -- 1.7.0: приёмы из L.SPEC_SKILLS — условия из описания (незаметность, кинжал, цель не в бою)
    local game = { stealthed = Stealthed(), targetInCombat = TargetInCombat() }
    for _, m in ipairs(specMarkers) do
        local sk = m.spec.skill
        game.known = m:IsKnown()
        game.dagger = nil
        if sk.dagger then game.dagger = U.HasMainhandDagger() and true or false end
        local on = L.SpecSkillActive(sk, db, game)
        AuraGates(m) -- 1.1.0: Гаррота уже на цели
        if sk.minCombo then -- 1.10.0: с выбранного числа комбо-поинтов (скрыты — решает кривая)
            local visible = UpdateComboGate(m, on, db[sk.key .. "MinCombo"], points)
            ShowMarker(m, visible)
            m:UpdateColor(visible ~= false)
            if visible ~= true then m.last = nil end
            ButtonComboGate(m, on, db[sk.key .. "ButtonMinCombo"], points)
        else
            m.outer = nil
            ShowMarker(m, on)
            m:UpdateColor(on)
        end
        SuppressForAura(m)
    end
    if auraTicking then RecheckSoon() end
    self:UpdateTints()
    self:UpdateOverlays()
    if ns.KickButtons and ns.KickButtons.OnSkillStates then ns.KickButtons:OnSkillStates() end
end

local markersByKey
local function MarkerOf(key)
    markersByKey = markersByKey or { ss = ssMarker, evis = evisMarker, shank = shankMarker, riposte = riposteMarker,
        kick = kickMarker, gouge = gougeMarker, kidney = kidneyMarker, rupture = ruptureMarker,
        snd = sndMarker, expose = exposeMarker, backstab = backstabMarker }
    for _, m in ipairs(specMarkers) do markersByKey[m.key] = m end
    return markersByKey[key]
end

-- Состояние приёма для кнопки (KickButtons): active / lit (true / false / nil — решает игра),
-- outer(region) / inner(region) — как применить скрытые условия «видна» / «горит» к рамке.
function HUD:SkillState(key)
    local m = self.ready and frame:IsShown() and MarkerOf(key)
    if not m then return { active = false } end
    if m.buttonAuraUp then return { active = false, hidden = true } end -- 1.1.0: бафф / дебафф висит — кнопки нет
    local active, lit, outer = m.active, m.state, m.outer
    if m.auraUp and m.real then active, lit, outer = m.real.active, m.real.state, m.real.outer end -- спрятана только засечка
    if m.btn and L.IS_FINISHER[key] then active, lit, outer = m.btn.active, m.btn.lit, m.btn.outer end -- 1.0.0: свои поинты
    if active == false then lit = false end
    return { active = active, lit = lit, outer = outer,
        inner = (lit == nil) and CurveGate(ENERGY, m.glowCurve) or nil }
end

---------------------------------------------------------------------------
-- Подсветки приёмов (Overlay.lua): горят, пока горит отметка / пока на цели 5 поинтов
---------------------------------------------------------------------------
local fullComboCurve

-- «Цвет полосы энергии при срабатывании» (1.1.0): закраска приёма видна, пока его засечка горит.
-- Riposte — как раньше: всё окно после парирования, пока приём не на перезарядке, даже если энергии мало.
function HUD:UpdateTints()
    local db = ns.db
    for _, key in ipairs(L.SKILL_KEYS) do
        local m = MarkerOf(key)
        local t = m.tint
        local on, inner = false, nil
        if db[key .. "BarTint"] and m.active ~= false then
            if key == "riposte" then
                on = riposteMarker:QueryReady() ~= false
            elseif m.state ~= false then
                on = true
                if m.state == nil then inner = CurveGate(ENERGY, m.glowCurve) end
            end
        end
        if on then
            local r, g, b = L.HexToRGB(db[key .. "BarColor"])
            t.tex:SetVertexColor(r or 1, g or 1, b or 1)
            t.outer:SetAlpha(1)
            t.inner:SetAlpha(1)
            if m.outer then m.outer(t.outer) end
            if inner then inner(t.inner) end
        end
        t.outer:SetShown(on)
    end
end

-- Какой цвет полосы энергии сейчас сверху (для проверок и /tl debug): ключ приёма и r, g, b; nil — обычный.
function HUD:ActiveTint()
    if not self.ready then return nil end
    for i = #L.SKILL_KEYS, 1, -1 do
        local key = L.SKILL_KEYS[i]
        local t = MarkerOf(key).tint
        if t.outer:IsShown() then
            local r, g, b = L.HexToRGB(ns.db[key .. "BarColor"])
            return key, r, g, b
        end
    end
    return nil
end

local evisOverlayCurve, evisOverlayFor
function HUD:UpdateOverlays()
    local O = ns.Overlay
    if not (O and O.ready) then return end
    if not frame:IsShown() then return O:HideAll() end
    local db = ns.db
    local inCombat = self.inCombat and true or false
    local function allowed(prefix, enabled)
        return enabled and db[prefix] and (inCombat or not db[prefix .. "Combat"]) and true or false
    end

    if allowed("ssOverlay", db.ssEnabled) and ssMarker.state ~= false then
        O:Set("ss", true, nil, ssMarker.state == nil and CurveGate(ENERGY, ssMarker.glowCurve) or nil)
    else
        O:Set("ss", false)
    end

    -- Потрошение: со своего числа поинтов (evisOverlayMinCombo), пока энергии хватает; отметка не нужна.
    local evisOn = false
    if allowed("evisOverlay", db.evisEnabled) then
        local afford = evisMarker:QueryAffordable()
        local value = U.GetPoints()
        local enough
        if L.Usable(value) then enough = value >= db.evisOverlayMinCombo else enough = "curve" end
        if enough and afford ~= false then
            evisOn = true
            local outer
            if enough == "curve" then
                if evisOverlayFor ~= db.evisOverlayMinCombo then
                    evisOverlayFor = db.evisOverlayMinCombo
                    evisOverlayCurve = U.BuildStepCurve((db.evisOverlayMinCombo - 0.5) / L.MAX_COMBO, { 1, 1, 1, 0 }, { 1, 1, 1, 1 })
                end
                outer = CurveGate(COMBO, evisOverlayCurve)
            end
            O:Set("evis", true, outer, afford == nil and CurveGate(ENERGY, evisMarker.glowCurve) or nil)
        end
    end
    if not evisOn then O:Set("evis", false) end

    if allowed("backstabOverlay", db.backstabEnabled) and backstabMarker.active and backstabMarker.state ~= false then
        O:Set("backstab", true, nil, backstabMarker.state == nil and CurveGate(ENERGY, backstabMarker.glowCurve) or nil)
    else
        O:Set("backstab", false)
    end

    if allowed("shankOverlay", db.shankEnabled) and shankMarker.active and shankMarker.state ~= false then
        O:Set("shank", true, nil, shankMarker.state == nil and CurveGate(ENERGY, shankMarker.glowCurve) or nil)
    else
        O:Set("shank", false)
    end

    if allowed("riposteOverlay", db.riposteEnabled) and riposteMarker.active and riposteMarker.state == true then
        O:Set("riposte", true)
    else
        O:Set("riposte", false)
    end

    if allowed("kickOverlay", db.kickEnabled) and kickMarker.active and kickMarker.state ~= false then
        local raw = kickMarker.lockRaw
        O:Set("kick", true, L.CastLocked(raw) == "secret" and function(gate) ApplyLockGate(gate, raw) end or nil,
            kickMarker.state == nil and CurveGate(ENERGY, kickMarker.glowCurve) or nil)
    else
        O:Set("kick", false)
    end

    if allowed("gougeOverlay", db.gougeEnabled) and gougeMarker.active and gougeMarker.state ~= false then
        O:Set("gouge", true, nil, gougeMarker.state == nil and CurveGate(ENERGY, gougeMarker.glowCurve) or nil)
    else
        O:Set("gouge", false)
    end

    local overlayMarkers = { kidneyMarker, ruptureMarker, sndMarker, exposeMarker }
    for _, m in ipairs(specMarkers) do overlayMarkers[#overlayMarkers + 1] = m end -- 1.7.0
    for _, m in ipairs(overlayMarkers) do
        local key = m.spec.key
        if allowed(key .. "Overlay", db[key .. "Enabled"]) and m.active ~= false and m.state ~= false then
            O:Set(key, true, m.outer, m.state == nil and CurveGate(ENERGY, m.glowCurve) or nil)
        else
            O:Set(key, false)
        end
    end

    if allowed("comboOverlay", true) then
        local value = U.GetPoints()
        if L.Usable(value) then
            O:Set("combo", value >= L.MAX_COMBO)
        else
            fullComboCurve = fullComboCurve
                or U.BuildStepCurve((L.MAX_COMBO - 0.5) / L.MAX_COMBO, { 1, 1, 1, 0 }, { 1, 1, 1, 1 })
            O:Set("combo", true, CurveGate(COMBO, fullComboCurve))
        end
    else
        O:Set("combo", false)
    end
end

---------------------------------------------------------------------------
-- Комбо-поинты
---------------------------------------------------------------------------
function HUD:UpdateCombo(instant)
    if not (self.ready and frame:IsShown()) then return end
    local value = U.GetPoints()
    local plain = L.Usable(value)

    for i, p in ipairs(points) do
        pcall(p.glow.SetValue, p.glow, value)
        if p.native and plain then
            p.native:Show()
            p.fallback:Hide()
            if instant then
                p.native:SetActiveNoAnimation(i <= value)
            else
                p.native:SetActive(i <= value)
            end
        else
            if p.native then p.native:Hide() end
            p.fallback:Show()
            pcall(p.fallback.bar.SetValue, p.fallback.bar, value)
        end
    end

    if plain then
        if not instant and L.ComboReached(lastPoints, value, L.MAX_COMBO) then
            if ns.db.comboGlow then
                for _, p in ipairs(points) do p.flash:Restart() end
            end
            if ns.db.comboSound then U.PlayAlert(ns.db.comboSoundId) end
        end
        lastPoints = value
    else
        lastPoints = nil
    end

    self:UpdateMarkers()
    ns.Damage:Update(value)
end

function HUD:UpdateDamage()
    if not (self.ready and frame:IsShown()) then return end
    ns.Damage:Update(U.GetPoints())
end
