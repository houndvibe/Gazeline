-- Targetline: живой предпросмотр индикатора в окне настроек (тестовые значения, без цели и боя).
local _, ns = ...
local L = ns.Logic
local U = ns.Util
local C = L.COLORS

local P = {}
ns.Preview = P

local WHITE = U.WHITE
local POINT_SIZE, POINT_SPACING, GAP = 20, 3, 3
local BAR_W, BAR_H = L.PREVIEW_BAR_W, L.PREVIEW_BAR_H -- «полоска здоровья врага»: замер из игры (L.PreviewBar)
local MAX_SCALE = 1.6          -- крупнее не увеличиваем; при больших настройках — уменьшаем, чтобы влезло
local PAD, TOP_PAD = 12, 22    -- отступы внутри окна предпросмотра (сверху — подпись)
local TEXT_W = 36              -- место под текст справа от полосы (энергия, здоровье)
local MARK_OUT = 10            -- насколько отметки со свечением выступают за полосу
local MOCK_HEALTH = 0.65       -- доля здоровья у тестового врага
local MOCK_HIT = 0.14          -- доля здоровья, которую снимает Потрошение за поинт

local box, stage, health, hud, energy, pips, seg, kill, offText, hint, myHealth, myHealthText, energyText
local cast, castBar, castIcon, castText, enemyName -- кастбар и имя врага (как у неймплейта в игре)
local CAST_BAR_PART = 16 / 28 -- доля полосы в высоте кастбара (остальное — значок и название заклинания)
local CAST_LINE_GAP = 4       -- зазор между полосой кастбара и строкой значка с названием
local MOCK_CAST = 0.6
local MOCK_MY_MAX = 1450       -- здоровье игрока в предпросмотре (гуляет, чтобы был виден красный цвет)
local ssMarker, evisMarker, shankMarker, riposteMarker, kickMarker, gougeMarker, kidneyMarker, ruptureMarker
local sndMarker, exposeMarker, backstabMarker
local specMarkers = {} -- 1.7.0: приёмы из L.SPEC_SKILLS (ключ → засечка)
-- 1.1.0: кнопки приёмов (у Kick — с 0.23) и сэйвов (2.0.0) — у выбранной полосы;
-- ключ приёма / сэйва → пример, включён ли, сдвиг по Y
local skillBtns, skillBtnOn, skillBtnY = {}, {}, {}
local KICK_ICON = 132219
local POTION_ICON = "Interface\\Icons\\INV_Potion_54"
local MOCK_POTIONS = 5
local points = {}
local elapsed, shownPoints = 0, nil
local pulses, pauseBox, showAllBox = {}, nil, nil
local showButtonsBox -- 1.11.0: «Показать все кнопки»
local SHOW_ALL_W = 130 -- место под подпись «Показать все индикации» справа от галочки (1.11.1: было 80 под «Показать все»)
local parts = L.PreviewParts(nil) -- что показывать на текущей вкладке (на «Общем» — всё)

local function CurrentTabKey()
    local tab = L.TABS[ns.db and ns.db.lastTab or 1]
    return tab and tab.key
end

-- Части текущей вкладки окна настроек (с «Показать все» — как на «Общем»).
-- «Показать все кнопки» включена и действует на этой вкладке (1.11.1: только на вкладках приёмов)
local function ShowButtonsOn()
    return (ns.db and ns.db.previewShowButtons and L.PreviewShowButtonsOffered(CurrentTabKey())) and true or false
end

local function CurrentParts()
    return L.PreviewPartsFor(CurrentTabKey(), ns.db and ns.db.previewShowAll, ShowButtonsOn())
end

-- Галочка в углу предпросмотра с подписью справа и подсказкой.
local function NewPreviewCheck(parent, text, tipText, onClick, hitW)
    local ok, cb = pcall(CreateFrame, "CheckButton", nil, parent, "UICheckButtonTemplate")
    if not (ok and cb) then return nil end
    cb:SetSize(22, 22)
    local label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", cb, "RIGHT", 1, 1)
    ns.Locale:Bind(label, text)
    cb.label = label
    cb:SetHitRectInsets(0, -(hitW or 80), 0, 0)
    cb:SetScript("OnClick", onClick)
    cb:SetScript("OnEnter", function(b)
        if not GameTooltip then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.T(text), 1, 0.82, 0)
        GameTooltip:AddLine(ns.T(tipText), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return cb
end

---------------------------------------------------------------------------
-- Создание
---------------------------------------------------------------------------
local function NewMarker(dim, lit, prefix)
    local m = { dim = dim, lit = lit, defaultLit = lit, lineKey = prefix .. "LineColor",
        extend = 2, styleKey = prefix .. "MarkerStyle", widthKey = prefix .. "GlowWidth",
        colorKey = prefix .. "GlowColor", brightKey = prefix .. "GlowBright" }
    m.holder = CreateFrame("Frame", nil, energy)
    m.holder:SetAllPoints(energy)
    m.holder:SetFrameLevel(energy:GetFrameLevel() + 2)
    local parts = U.NewMarkerParts(m.holder, dim)
    m.glowGate, m.glows, m.line = parts.glowGate, parts.glows, parts.line
    m.extend = U.StyleMarker(m.line, ns.db[m.styleKey])
    return m
end

local function PlaceMarker(m, cost)
    local x = L.MarkerOffset(BAR_W, cost, L.FALLBACK_MAX)
    U.PlaceMarker(m.line, m.glows, energy, x, m.extend, ns.db[m.widthKey])
end

local function CreateBar(parent, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    U.SetBarAtlas(bar, "UI-HUD-CoolDownManager-Bar", U.OLD_BAR)
    bar:SetStatusBarColor(r, g, b)
    U.AddBarBg(bar)
    return bar
end

-- Значок приёма для примера кнопки (как у настоящей — значок заклинания из игры).
local function SkillIcon(skill)
    return U.SkillIcon(skill, skill.key == "kick" and KICK_ICON or nil)
end

-- Значок сэйва: приёма — из игры; зелья — выбранного зелья (2.0.0).
local function SaveIcon(sv)
    if sv.item then -- 2.15.0: выбранное или лучшее из сумок
        return U.SaveItemIcon(sv, sv.key == "potion" and POTION_ICON or sv.icon)
    end
    return U.SkillIcon(sv, sv.icon)
end

-- Пример кнопки: та же картинка, что у настоящей (без действия).
local function NewButtonSample(parent, icon, withCount)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(28, 28)
    f.art = U.NewIconFace(f, icon, withCount)
    U.SizeIconFace(f.art, 28)
    return f
end

local function PlaceButtonSample(f, size, point, rel, relPoint, x, y)
    f:SetSize(size, size)
    U.SizeIconFace(f.art, size)
    f:ClearAllPoints()
    f:SetPoint(point, rel, relPoint, x, y)
end

local function CreatePoint(index)
    local p = {}
    local ok, f = pcall(CreateFrame, "Frame", nil, pips, "RogueComboPointTemplate")
    if ok and f and f.Setup and f.SetActive and f.SetActiveNoAnimation then
        pcall(f.Setup, f)
        p.native = f
    elseif ok and f then
        f:Hide()
    end
    if not p.native then
        local holder = CreateFrame("Frame", nil, pips)
        local bg = holder:CreateTexture(nil, "BACKGROUND")
        if not U.SetAtlasSafe(bg, "uf-roguecp-bg-dis", true) then
            bg:SetTexture(WHITE)
            bg:SetVertexColor(0.15, 0.15, 0.15, 0.9)
            bg:SetSize(POINT_SIZE - 4, POINT_SIZE - 4)
        end
        bg:SetPoint("CENTER")
        local gem = holder:CreateTexture(nil, "ARTWORK")
        if not U.SetAtlasSafe(gem, "uf-roguecp-icon-red", false) then
            gem:SetTexture(WHITE)
            gem:SetVertexColor(0.9, 0.1, 0.1)
        end
        gem:SetSize(14, 14)
        gem:SetPoint("CENTER")
        p.gem = gem
        p.native = nil
        p.frame = holder
    end
    p.frame = p.frame or p.native
    p.frame:SetSize(POINT_SIZE, POINT_SIZE)
    p.frame:SetPoint("LEFT", pips, "LEFT", (index - 1) * (POINT_SIZE + POINT_SPACING), 0)

    local glowFrame = CreateFrame("Frame", nil, pips)
    glowFrame:SetSize(POINT_SIZE + 8, POINT_SIZE + 8)
    glowFrame:SetPoint("CENTER", p.frame, "CENTER")
    glowFrame:SetFrameLevel(p.frame:GetFrameLevel() + 5)
    local glow = glowFrame:CreateTexture(nil, "OVERLAY")
    if not U.SetAtlasSafe(glow, "uf-roguecp-frame-glow", false) then
        glow:SetTexture(WHITE)
        glow:SetVertexColor(1, 0.3, 0.2, 0.6)
    end
    glow:SetAllPoints()
    glow:SetBlendMode("ADD")
    pulses[#pulses + 1] = U.Pulse(glowFrame, 0.3, 1, 0.55)
    p.glow = glowFrame
    return p
end

-- 1.10.1: засечки приёмов — отдельно от P:Create. В игре (Lua 5.1) функция может обращаться не больше чем
-- к 60 внешним локальным переменным; с засечками всех приёмов P:Create за этот предел выходила и файл не загружался.
local function CreateSkillMarkers()
    ssMarker = NewMarker(C.markerDim, C.markerLit, "ss")
    evisMarker = NewMarker(C.evisDim, C.evisLit, "evis")
    shankMarker = NewMarker(C.shankDim, C.shankLit, "shank")
    riposteMarker = NewMarker(C.riposteDim, C.riposteLit, "riposte")
    kickMarker = NewMarker(C.kickDim, C.kickLit, "kick")
    gougeMarker = NewMarker(C.gougeDim, C.gougeLit, "gouge")
    kidneyMarker = NewMarker(C.kidneyDim, C.kidneyLit, "kidney")
    ruptureMarker = NewMarker(C.ruptureDim, C.ruptureLit, "rupture")
    sndMarker = NewMarker(C.sndDim, C.sndLit, "snd")
    exposeMarker = NewMarker(C.exposeDim, C.exposeLit, "expose")
    backstabMarker = NewMarker(C.backstabDim, C.backstabLit, "backstab")
    for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.8.0: у приёмов «только кнопка» засечки нет
        if not sk.buttonOnly then specMarkers[sk.key] = NewMarker(C[sk.key .. "Dim"], C[sk.key .. "Lit"], sk.key) end
    end
end

-- Вид и место засечек по настройкам (из P:Layout — по той же причине: предел внешних переменных).
local function StyleSkillMarkers(db)
    local styled = { ssMarker, evisMarker, shankMarker, riposteMarker, kickMarker, gougeMarker, kidneyMarker, ruptureMarker,
        sndMarker, exposeMarker, backstabMarker }
    for _, sk in ipairs(L.SPEC_SKILLS) do
        if specMarkers[sk.key] then styled[#styled + 1] = specMarkers[sk.key] end
    end
    for _, m in ipairs(styled) do
        local d = m.defaultLit
        m.lit, m.dim = L.MarkerColors(db[m.lineKey], L.RGBToHex(d[1], d[2], d[3])) -- «Цвет отметки» на вкладке приёма
        m.extend = U.StyleMarker(m.line, db[m.styleKey])
        U.SetGlowLook(m.glows, db[m.colorKey], db[m.brightKey])
    end
    PlaceMarker(ssMarker, L.FALLBACK_COST)
    PlaceMarker(evisMarker, L.EVIS_FALLBACK_COST)
    PlaceMarker(shankMarker, L.FALLBACK_MAX - L.SHANK_FALLBACK_GAIN)
    PlaceMarker(riposteMarker, L.RIPOSTE_FALLBACK_COST)
    PlaceMarker(kickMarker, L.KICK_FALLBACK_COST)
    PlaceMarker(gougeMarker, L.GOUGE_FALLBACK_COST)
    PlaceMarker(kidneyMarker, L.KIDNEY_FALLBACK_COST)
    PlaceMarker(ruptureMarker, L.RUPTURE_FALLBACK_COST)
    PlaceMarker(sndMarker, L.SND_FALLBACK_COST)
    PlaceMarker(exposeMarker, L.EXPOSE_FALLBACK_COST)
    PlaceMarker(backstabMarker, L.BACKSTAB_FALLBACK_COST)
    for _, sk in ipairs(L.SPEC_SKILLS) do
        if specMarkers[sk.key] then PlaceMarker(specMarkers[sk.key], sk.cost) end
    end
end

-- Засечки в списках «что видно» (P.regions) и «что под мышью» (P.hover).
local function AddMarkerParts(regions, hover)
    local list = { ss = ssMarker, evis = evisMarker, shank = shankMarker, riposte = riposteMarker, kick = kickMarker,
        gouge = gougeMarker, kidney = kidneyMarker, rupture = ruptureMarker, snd = sndMarker, expose = exposeMarker,
        backstab = backstabMarker }
    for key, m in pairs(specMarkers) do list[key] = m end
    for key, m in pairs(list) do
        regions[key] = m.holder
        hover[key] = { m.line, pad = 4 }
    end
end

function P:Create(parent)
    if box then return box end
    box = CreateFrame("Frame", nil, parent)
    if box.SetClipsChildren then box:SetClipsChildren(true) end
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.35)

    stage = CreateFrame("Frame", nil, box)
    stage:SetSize(BAR_W, BAR_H)

    kill = CreateFrame("Frame", nil, stage)
    local killTex = kill:CreateTexture(nil, "BACKGROUND")
    killTex:SetAllPoints()
    killTex:SetTexture(WHITE)
    killTex:SetBlendMode("ADD")
    U.SetColor(killTex, C.kill)
    pulses[#pulses + 1] = U.Pulse(kill, 0.35, 1, 0.5)

    health = CreateBar(stage, 0.8, 0.1, 0.1)
    health:SetSize(BAR_W, BAR_H)
    health:SetPoint("CENTER", stage, "CENTER")
    health:SetMinMaxValues(0, 1)
    health:SetValue(MOCK_HEALTH)
    kill:SetPoint("TOPLEFT", health, "TOPLEFT", -3, 3)
    kill:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 3, -3)
    kill:SetFrameLevel(math.max(1, health:GetFrameLevel() - 1))

    local segFrame = CreateFrame("Frame", nil, health)
    segFrame:SetAllPoints(health)
    segFrame:SetFrameLevel(health:GetFrameLevel() + 2)
    seg = segFrame:CreateTexture(nil, "OVERLAY")
    seg:SetTexture(WHITE)
    seg:SetBlendMode("ADD")
    U.SetColor(seg, C.segment)
    local fill = health:GetStatusBarTexture()
    seg:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
    seg:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")

    -- кастбар врага: полоса, под ней значок и название заклинания (как у неймплейта в игре)
    cast = CreateFrame("Frame", nil, stage)
    castBar = CreateBar(cast, 1, 0.7, 0)
    castBar:SetMinMaxValues(0, 1)
    castBar:SetValue(MOCK_CAST)
    castBar:SetPoint("TOPLEFT")
    castBar:SetPoint("TOPRIGHT")
    -- значок и название — на своём слое поверх полосы: подложка полосы выступает вниз и закрывала их
    local castLine = CreateFrame("Frame", nil, cast)
    castLine:SetAllPoints(cast)
    castLine:SetFrameLevel(castBar:GetFrameLevel() + 2)
    castIcon = castLine:CreateTexture(nil, "ARTWORK")
    castIcon:SetTexture("Interface\\Icons\\Spell_Fire_FlameBolt")
    castIcon:SetPoint("BOTTOMLEFT")
    castText = castLine:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    castText:SetPoint("LEFT", castIcon, "RIGHT", 3, 0)
    ns.Locale:Bind(castText, "Заклинание врага")
    -- имя — на своём слое выше полосы врага: когда его ставит игра, оно рисуется прямо в полосе (0.24.4)
    local nameLayer = CreateFrame("Frame", nil, stage)
    nameLayer:SetAllPoints(stage)
    nameLayer:SetFrameLevel(health:GetFrameLevel() + 6)
    enemyName = nameLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    enemyName:SetText(ns.T(L.PREVIEW_ENEMY_NAME))
    ns.Locale:OnChange(function() enemyName:SetText(L.NameText(ns.db, ns.T(L.PREVIEW_ENEMY_NAME))) end)

    hud = CreateFrame("Frame", nil, stage)
    energy = CreateBar(hud, C.energy[1], C.energy[2], C.energy[3])
    energy:SetMinMaxValues(0, L.FALLBACK_MAX)
    energyText = U.NewBarText(energy)
    myHealth = U.NewBar(hud, C.playerHealth)
    myHealthText = U.NewBarText(myHealth)
    CreateSkillMarkers()

    pips = CreateFrame("Frame", nil, hud)
    pips:SetSize(L.MAX_COMBO * POINT_SIZE + (L.MAX_COMBO - 1) * POINT_SPACING, POINT_SIZE)
    for i = 1, L.MAX_COMBO do points[i] = CreatePoint(i) end

    -- кнопки: поверх всего; кнопки приёмов — у выбранной полосы (как настоящие)
    local btnLayer = CreateFrame("Frame", nil, stage)
    btnLayer:SetAllPoints(stage)
    btnLayer:SetFrameLevel(stage:GetFrameLevel() + 20)
    for _, skill in ipairs(L.SKILLS) do skillBtns[skill.key] = NewButtonSample(btnLayer, SkillIcon(skill)) end
    for _, sv in ipairs(L.SAVES) do
        local b = NewButtonSample(btnLayer, SaveIcon(sv), sv.item)
        if sv.item and b.art.count then b.art.count:SetText(tostring(MOCK_POTIONS)) end
        skillBtns[sv.key] = b
    end

    hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 4)
    ns.Locale:Bind(hint, "Размер полосы врага примерный — возьмите врага в цель.")

    -- «Остановить»: неподвижный кадр, на котором видны все элементы сразу.
    pauseBox = NewPreviewCheck(box, "Остановить",
        "Остановить анимацию и показать все элементы сразу.",
        function(b)
            ns.db.previewPaused = b:GetChecked() and true or false
            P:ApplyPause()
        end)
    if pauseBox then pauseBox:SetPoint("TOPLEFT", box, "TOPLEFT", 4, -1) end

    -- «Показать все кнопки» (1.11.0): справа от «Остановить», на вкладках приёмов — все включённые кнопки сразу,
    -- чтобы удобно расставить их относительно друг друга.
    showButtonsBox = NewPreviewCheck(box, "Показать все кнопки",
        "Кнопки всех включённых приёмов и у полосы здоровья, всегда видны — удобно расставлять их относительно друг друга.",
        function(b)
            ns.db.previewShowButtons = b:GetChecked() and true or false
            P:Layout()
        end, 120)
    if showButtonsBox then
        if pauseBox then
            showButtonsBox:SetPoint("LEFT", pauseBox.label, "RIGHT", 10, -1)
        else
            showButtonsBox:SetPoint("TOPLEFT", box, "TOPLEFT", 110, -1)
        end
    end

    -- «Показать все индикации» (0.23.6; до 1.11.1 — «Показать все»): справа вверху, на всех вкладках, кроме «Общего», — элементы всех вкладок.
    showAllBox = NewPreviewCheck(box, "Показать все индикации",
        "Все элементы в предпросмотре на любой вкладке.",
        function(b)
            ns.db.previewShowAll = b:GetChecked() and true or false
            P:Layout()
        end, SHOW_ALL_W)
    if showAllBox then showAllBox:SetPoint("TOPRIGHT", box, "TOPRIGHT", -(4 + SHOW_ALL_W), -1) end

    offText = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    offText:SetPoint("BOTTOM", box, "BOTTOM", 0, 6)
    ns.Locale:Bind(offText, "Аддон выключен")

    -- для проверок: что сейчас видно
    P.regions = { energy = energy, health = myHealth, combo = pips, dmg = seg,
        cast = cast, name = enemyName, hud = hud, enemy = health }
    for key, b in pairs(skillBtns) do P.regions[key .. "Btn"] = b end

    -- Подсказки при наведении (0.19.5): какие области у каждой части; pad — запас вокруг узких черт.
    P.hover = {
        dmg = { seg }, combo = { pips }, name = { enemyName },
        cast = { cast }, energy = { energy }, health = { myHealth }, enemy = { health },
    }
    for key, b in pairs(skillBtns) do P.hover[key .. "Btn"] = { b } end
    AddMarkerParts(P.regions, P.hover)
    -- Мышь не ловим (окно по-прежнему можно тянуть за предпросмотр) — просто смотрим, что под ней.
    local hoverWatch = CreateFrame("Frame", nil, box)
    local acc = 0
    hoverWatch:SetScript("OnUpdate", U.SafeHandler("preview hover", function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.05 then return end
        acc = 0
        P:UpdateHover()
    end))

    box:SetScript("OnSizeChanged", function() P:Layout() end)
    box:SetScript("OnHide", function() P:ShowTip(nil) end)
    box:SetScript("OnShow", function()
        elapsed, shownPoints = 0, nil
        P:Layout()
    end)
    box:SetScript("OnUpdate", U.SafeHandler("preview animate", function(_, dt)
        if ns.db.previewPaused then return end
        elapsed = elapsed + (dt or 0)
        P:Animate()
    end))
    return box
end

---------------------------------------------------------------------------
-- Подсказка при наведении на часть предпросмотра
---------------------------------------------------------------------------
local function Over(region, pad, evenTransparent)
    if not (region and region.IsMouseOver and region:IsVisible()) then return false end
    -- IsVisible не смотрит на прозрачность, но подсказки над спрятанным «по наведению» не нужны
    if not evenTransparent and region.GetAlpha and region:GetAlpha() == 0 then return false end
    pad = pad or 0
    local ok, over = pcall(region.IsMouseOver, region, pad, -pad, -pad, pad)
    return ok and over == true
end

-- Часть под мышью (первая по L.PREVIEW_TIP_ORDER) или nil.
function P:HoverKey()
    if not (box and Over(box)) then return nil end
    if pauseBox and Over(pauseBox) then return nil end -- у «Остановить» своя подсказка
    if showAllBox and showAllBox:IsShown() and Over(showAllBox, 0) then return nil end
    if showButtonsBox and showButtonsBox:IsShown() and Over(showButtonsBox, 0) then return nil end
    for _, key in ipairs(L.PREVIEW_TIP_ORDER) do
        local t = self.hover and self.hover[key]
        if t then
            for _, region in ipairs(t) do
                if Over(region, t.pad) then return key end
            end
        end
    end
    return nil
end

local tipKey
function P:ShowTip(key)
    if not GameTooltip then return end
    if tipKey and not (GameTooltip.IsOwned and GameTooltip:IsOwned(box)) then tipKey = nil end -- подсказку забрал другой
    if key == tipKey then return end
    tipKey = key
    local tip = key and L.PREVIEW_TIPS[key]
    if not tip then
        if GameTooltip.IsOwned and GameTooltip:IsOwned(box) then GameTooltip:Hide() end
        return
    end
    if not pcall(GameTooltip.SetOwner, GameTooltip, box, "ANCHOR_CURSOR_RIGHT", 16, 0) then
        GameTooltip:SetOwner(box, "ANCHOR_CURSOR")
    end
    GameTooltip:SetText(ns.T(tip[1]), 1, 0.82, 0)
    GameTooltip:AddLine(ns.T(tip[2]), 1, 1, 1, true)
    if L.PREVIEW_GOTO[key] then GameTooltip:AddLine(ns.T("Клик — открыть эту настройку."), 0.6, 0.6, 0.6, true) end
    GameTooltip:Show()
end

-- Пример кнопки под мышью подсвечивается, как настоящая (кликов предпросмотр не ловит — только ховер).
local hoveredSample
function P:UpdateHover()
    local key = self:HoverKey()
    self:ShowTip(key)
    local sample = P.regions[key or ""]
    if not (key and key:match("Btn$")) then sample = nil end
    if sample ~= hoveredSample then
        if hoveredSample then hoveredSample.art.Leave() end
        if sample then sample.art.Enter() end
        hoveredSample = sample
    end
    self:UpdateNameHover()
end

-- 2.3.0: «имя врага только при наведении» (2.4.0 — и полосы, и комбо-поинты) — как в игре: видно, пока мышь над индикаторами или полоской врага.
function P:UpdateNameHover()
    if not enemyName then return end
    local db = ns.db
    local away = true
    local keyShown = ns.HUD and ns.HUD.keyShown -- 2.5.0: клавиша показа индикаторов
    if L.AnyOnHover(db) then away = not (Over(energy, 0, true) or Over(myHealth, 0, true) or Over(pips, 0, true) or Over(health)) end
    enemyName:SetAlpha(L.IndicatorHidden(db, "name", away, keyShown) and 0 or 1)
    energy:SetAlpha(L.IndicatorHidden(db, "energy", away, keyShown) and 0 or 1) -- 2.4.0
    myHealth:SetAlpha(L.IndicatorHidden(db, "health", away, keyShown) and 0 or 1)
    pips:SetAlpha(L.IndicatorHidden(db, "combo", away, keyShown) and 0 or 1)
end

-- Остановка и запуск: пульсация свечения тоже замирает, кадр перерисовывается без анимации.
function P:ApplyPause()
    if not box then return end
    local paused = ns.db.previewPaused and true or false
    if pauseBox then pauseBox:SetChecked(paused) end
    for _, ag in ipairs(pulses) do
        if paused then ag:Stop() elseif not ag:IsPlaying() then ag:Play() end
    end
    shownPoints = nil
    self:Animate()
end

---------------------------------------------------------------------------
-- Раскладка по настройкам (как у настоящего индикатора)
---------------------------------------------------------------------------
function P:Layout()
    if not box then return end
    local db = ns.db
    local h = db.energyHeight
    local scale = db.comboScale / 100

    parts = CurrentParts()
    BAR_W, BAR_H = L.PreviewBar(db)
    stage:SetSize(BAR_W, BAR_H)
    health:SetSize(BAR_W, BAR_H)
    hint:SetShown(not (db.plateWidth and db.plateWidth > 0))
    local offerAll = showAllBox and L.PreviewShowAllOffered(CurrentTabKey()) or false
    if showAllBox then
        showAllBox:SetShown(offerAll)
        showAllBox:SetChecked(db.previewShowAll and true or false)
    end
    if showButtonsBox then
        showButtonsBox:SetShown(L.PreviewShowButtonsOffered(CurrentTabKey()))
        showButtonsBox:SetChecked(db.previewShowButtons and true or false)
    end
    -- верх занят галочками — подсказка о примерном размере всегда внизу, в правом углу (1.11.0)
    hint:ClearAllPoints()
    hint:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 4)
    energy:SetHeight(h)
    energy:SetWidth(BAR_W)
    pips:SetScale(scale)
    myHealth:SetHeight(db.playerHealthHeight)
    myHealth:SetWidth(BAR_W)
    U.SetBarFrame(energy, db, "energy")
    U.SetBarFrame(myHealth, db, "playerHealth")
    -- элементы чужих вкладок прячем, но места оставляем как в игре: позиция видимых — настоящая
    energy:SetShown(db.showEnergy and parts.energy)
    myHealth:SetShown(db.showPlayerHealth and parts.health)
    myHealthText:SetShown(db.playerHealthText ~= "none")
    energyText:SetShown(db.energyText ~= "none")
    pips:SetShown(db.showCombo and parts.combo)
    energy:ClearAllPoints()
    myHealth:ClearAllPoints()
    pips:ClearAllPoints()

    -- Как у настоящего индикатора: элементы цепляются к верхнему или нижнему краю полоски врага.
    local stack = L.HudStack(db, POINT_SIZE * scale)
    hud:ClearAllPoints()
    hud:SetAllPoints(health)
    local bars = { energy = energy, health = myHealth }
    local function place(item, above)
        local y = item.y
        local edge, other, dir = "BOTTOM", "TOP", 1
        if not above then edge, other, dir = "TOP", "BOTTOM", -1 end
        local bar = bars[item.key]
        if bar then
            bar:SetPoint(edge .. "LEFT", hud, other .. "LEFT", 0, dir * y)
        elseif item.key == "combo" then -- кастбар и имя врага ставятся ниже, отдельно
            pips:SetPoint(L.AlignPoint(edge, db.comboAlign), hud, L.AlignPoint(other, db.comboAlign),
                db.comboX / scale, dir * y / scale)
        end
    end
    for _, item in ipairs(stack.above) do place(item, true) end
    for _, item in ipairs(stack.below) do place(item, false) end

    -- Кастбар и имя врага: по списку (если их ставит аддон) или там, где их ставит игра.
    local castH, nameH = L.PlateHeights(db)
    local castItem, castAbove, nameItem, nameAbove
    for side, list in pairs({ above = stack.above, below = stack.below }) do
        for _, item in ipairs(list) do
            if item.key == "cast" then castItem, castAbove = item, side == "above" end
            if item.key == "name" then nameItem, nameAbove = item, side == "above" end
        end
    end
    -- полоса, зазор CAST_LINE_GAP, строка значка и названия — вместе ровно castH (как в игре)
    local barH = math.max(4, math.floor((castH - CAST_LINE_GAP) * CAST_BAR_PART + 0.5))
    local lineH = castH - CAST_LINE_GAP - barH
    cast:SetSize(BAR_W, castH)
    castBar:SetHeight(barH)
    castIcon:SetSize(lineH, lineH)
    castIcon:SetShown(lineH >= 4)
    castText:SetShown(lineH >= 4)
    -- выключен в «Расположении» (его ставит игра) — в предпросмотре не рисуется (0.24.4)
    cast:SetShown((parts.cast and castItem) and true or false)
    cast:ClearAllPoints()
    if castItem then
        if castAbove then
            cast:SetPoint("BOTTOMLEFT", hud, "TOPLEFT", 0, castItem.y)
        else
            cast:SetPoint("TOPLEFT", hud, "BOTTOMLEFT", 0, -castItem.y)
        end
    else
        cast:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, -L.PLATE_CAST_GAP)
    end
    enemyName:SetShown(parts.name and true or false)
    self:UpdateNameHover()
    enemyName:ClearAllPoints()
    -- 2.1.0: сокращение имени — как в игре (до N знаков; по ширине полос — только если имя ставит аддон)
    enemyName:SetText(L.NameText(db, ns.T(L.PREVIEW_ENEMY_NAME)))
    enemyName:SetWordWrap(not db.nameFitWidth)
    pcall(enemyName.SetWidth, enemyName, 0) -- ширина по тексту
    local nameW = enemyName:GetStringWidth()
    if nameItem and db.nameFitWidth and type(nameW) == "number" and nameW > BAR_W then enemyName:SetWidth(BAR_W) end
    if nameItem then
        -- как в игре: одна точка — у левого края, по центру или у правого края полоски врага
        local edge, other, dir = "BOTTOM", "TOP", 1
        if not nameAbove then edge, other, dir = "TOP", "BOTTOM", -1 end
        enemyName:SetJustifyH(L.JustifyFor(db.nameAlign))
        enemyName:SetPoint(L.AlignPoint(edge, db.nameAlign), hud, L.AlignPoint(other, db.nameAlign), 0, dir * nameItem.y)
    else
        -- выключено в «Расположении»: имя прямо в полоске врага, у левого края (0.24.4, просьба пользователя)
        enemyName:SetJustifyH("LEFT")
        enemyName:SetPoint("LEFT", health, "LEFT", L.PREVIEW_NAME_INSET, 0)
    end

    -- Кнопки — там же, где в игре: сдвиги от середины выбранной полосы (приёмы и сэйвы, 2.0.0).
    -- Середина полосы — как у настоящих кнопок (L.BarCenterY), от середины полоски врага.
    local centerFrom = castH + L.PLATE_CAST_GAP + BAR_H / 2
    local function placeButton(entry, icon)
        local key, b = entry.key, skillBtns[entry.key]
        local mid = L.BarCenterY(db, db[key .. "ButtonBar"], POINT_SIZE * scale, nil, castH, L.PLATE_CAST_GAP, BAR_H)
        local on = (parts.skillBtns[key] and db[entry.enabledKey] and db[key .. "Button"] and mid) and true or false
        skillBtnOn[key] = on
        if on then
            local size = db[key .. "ButtonSize"] or 28
            skillBtnY[key] = mid - centerFrom
            PlaceButtonSample(b, size, "CENTER", hud, "CENTER", tonumber(db[key .. "ButtonX"]) or 0,
                skillBtnY[key] + (tonumber(db[key .. "ButtonY"]) or 0))
            b.art.icon:SetTexture(icon)
        else
            b:Hide() -- иначе показывает Animate
        end
    end
    for _, skill in ipairs(L.SKILLS) do placeButton(skill, SkillIcon(skill)) end
    for _, sv in ipairs(L.SAVES) do placeButton(sv, SaveIcon(sv)) end

    StyleSkillMarkers(db)

    -- Границы всей композиции в единицах stage (центр полоски здоровья — 0,0).
    local hw, hh = BAR_W / 2, BAR_H / 2
    local minX, maxX, minY, maxY = -hw - 4, hw + 4, -hh - 4, hh + 4
    local function addY(a, b)
        if a < minY then minY = a end
        if b > maxY then maxY = b end
    end
    local function addX(a, b)
        if a < minX then minX = a end
        if b > maxX then maxX = b end
    end
    -- Элемент на отступе y от края полоски врага высотой eh, с выступами out сверху и снизу.
    local function addItem(y, eh, out, above)
        if above then
            addY(hh + y - out, hh + y + eh + out)
        else
            addY(-hh - y - eh - out, -hh - y + out)
        end
    end
    local function addSide(list, above)
        for _, item in ipairs(list) do
            if not parts[item.key] then
                -- скрыт на этой вкладке: в рамку не входит
            elseif item.key == "energy" then
                addItem(item.y, h, MARK_OUT, above)
                if db.energyText ~= "none" then addX(hw, hw + 8 + TEXT_W) end
            elseif item.key == "health" then
                addItem(item.y, db.playerHealthHeight, 7, above)
                if db.playerHealthText ~= "none" then addX(hw, hw + 8 + TEXT_W) end
            elseif item.key == "cast" or item.key == "name" then
                addItem(item.y, item.h, 2, above)
            else
                local pw, glow = pips:GetWidth() * scale, 6 * scale
                local dy = 0
                if above then
                    addY(hh + item.y + dy - glow, hh + item.y + item.h + dy + glow)
                else
                    addY(-hh - item.y - item.h + dy - glow, -hh - item.y + dy + glow)
                end
                local left
                if db.comboAlign == "left" then
                    left = -hw + db.comboX
                elseif db.comboAlign == "right" then
                    left = hw - pw + db.comboX
                else
                    left = -pw / 2 + db.comboX
                end
                addX(left - glow, left + pw + glow)
            end
        end
    end
    addSide(stack.above, true)
    addSide(stack.below, false)
    -- кастбар и имя, которые ставит игра, места в рамке не занимают: кастбара нет, имя — внутри полоски
    -- кнопки приёмов и сэйвов входят в рамку, даже пока не видны (иначе предпросмотр «прыгал» бы)
    for key, on in pairs(skillBtnOn) do
        if on then
            local size = db[key .. "ButtonSize"] or 28
            local x, y = tonumber(db[key .. "ButtonX"]) or 0, skillBtnY[key] + (tonumber(db[key .. "ButtonY"]) or 0)
            addY(y - size / 2, y + size / 2)
            addX(x - size / 2, x + size / 2)
        end
    end

    -- Масштаб: чтобы всё влезло с отступами, но не крупнее MAX_SCALE.
    local bw, bh = box:GetWidth() or 0, box:GetHeight() or 0
    if bw < 50 then bw = 560 end
    if bh < 50 then bh = 180 end
    local availW, availH = bw - 2 * PAD, bh - TOP_PAD - PAD
    local s = math.min(MAX_SCALE, availW / (maxX - minX), availH / (maxY - minY))
    stage:SetScale(s)
    -- Центр композиции — в центр свободной области (смещения у масштабированного фрейма — в его единицах).
    local cx, cy = (minX + maxX) / 2, (minY + maxY) / 2
    local areaShiftY = -(TOP_PAD - PAD) / 2
    stage:ClearAllPoints()
    stage:SetPoint("CENTER", box, "CENTER", -cx, -cy + areaShiftY / s)

    for _, p in ipairs(points) do p.glow:SetShown(false) end
    stage:SetAlpha(db.enabled and 1 or 0.35)
    offText:SetShown(not db.enabled)
    self:ApplyPause()
end

-- Подсветка приёма текущей вкладки (если включена): пример горит на экране, остальные примеры гаснут.

---------------------------------------------------------------------------
-- Анимация: энергия набирается, поинты прибавляются
---------------------------------------------------------------------------
local function SetMarker(m, visible, lit, glowOn)
    m.holder:SetShown(visible)
    if not visible then return end
    U.SetColor(m.line, lit and m.lit or m.dim)
    m.glowGate:SetShown(glowOn and true or false)
    m.glowGate:SetAlpha(lit and 1 or 0)
end

function P:Animate()
    if not box then return end
    local db = ns.db
    local paused = db.previewPaused
    local tab = L.TABS[db.lastTab or 1]
    local scene = L.PreviewScene(tab and tab.key, elapsed, db) -- на вкладке приёма — все его случаи
    local value, n = scene.energy, scene.combo
    if paused then value, n = L.PREVIEW_STILL.energy, L.PREVIEW_STILL.combo end
    energy:SetValue(value)
    energyText:SetText(L.PowerText(db.energyText, value, L.FALLBACK_MAX) or "")

    -- Здоровье игрока: медленно гуляет 25–95%, ниже 35% — красное.
    local frac = paused and L.PREVIEW_STILL.health or L.PreviewHealth(elapsed)
    myHealth:SetMinMaxValues(0, 1)
    myHealth:SetValue(frac)
    local hc = L.PlayerHealthColor(frac)
    myHealth:SetStatusBarColor(hc[1], hc[2], hc[3])
    if db.playerHealthText == "number" then
        local hp = math.floor(MOCK_MY_MAX * frac)
        myHealthText:SetText(AbbreviateNumbers and AbbreviateNumbers(hp) or tostring(hp))
    else
        myHealthText:SetText(string.format("%d%%", math.floor(frac * 100 + 0.5)))
    end

    -- Засечки (1.1.0): «видна» и «горит» — как в игре; от них же кнопки и цвет полосы энергии.
    -- Riposte — окно после «парирования», Kick — пока «цель кастует»; в остановленном кадре видны все.
    local state = L.PreviewSkillStates({ energy = value, combo = n, riposte = paused or scene.riposte,
        kick = paused or scene.kick }, db)
    local mk = parts.markers
    local glowKey = { ss = "energyGlow" }
    local animated = { ss = ssMarker, evis = evisMarker, shank = shankMarker, riposte = riposteMarker, kick = kickMarker,
        gouge = gougeMarker, kidney = kidneyMarker, rupture = ruptureMarker,
        snd = sndMarker, expose = exposeMarker, backstab = backstabMarker }
    for key, m in pairs(specMarkers) do animated[key] = m end
    for key, m in pairs(animated) do
        local st = state[key]
        SetMarker(m, (mk[key] and st.active and db[key .. "Marker"]) and true or false, st.lit, db[glowKey[key] or (key .. "Glow")])
    end
    -- кнопки сэйвов: выше порога здоровья в игре их нет — здесь бледные (видно место и порог)
    -- 1.11.0: с «Показать все кнопки» все включённые кнопки видны всегда (яркие), чтобы их было удобно расставлять
    local allButtons = ShowButtonsOn()
    for _, sv in ipairs(L.SAVES) do
        local b = skillBtns[sv.key]
        b:SetShown(skillBtnOn[sv.key] and true or false)
        b:SetAlpha((allButtons or L.HealthButtonWanted(db[sv.key .. "ButtonHealth"], frac)) and 1 or 0.25)
    end
    -- кнопки приёмов: когда видны — по «Когда видна»; серые, пока засечка не горит (нажать всё равно можно)
    for key, b in pairs(skillBtns) do
        local look = "hide"
        if L.FindSave(key) then
            look = skillBtnOn[key] and "ready" or "hide" -- сэйв: прозрачность — выше
        elseif skillBtnOn[key] then
            local st = state[key]
            local active = st.active
            if st.buttonActive ~= nil then active = st.buttonActive end -- 1.0.0: у добивающих — свои поинты
            if db[key .. "ButtonShow"] == "always" and key ~= "kick" then active = true end
            look = L.SkillButtonLook(db[key .. "ButtonShow"], active, st.lit)
            if allButtons then look = "ready" end
        end
        -- 2.6.0: «по нажатию клавиши» — как в игре (с «Показать все кнопки» — видна, чтобы расставлять)
        if look ~= "hide" and not allButtons and L.ButtonHiddenByKey(db, key, ns.HUD and ns.HUD.keyShown) then look = "hide" end
        b:SetShown(look ~= "hide")
        if look ~= "hide" then
            local grey = look == "grey"
            local icon = b.art.icon
            icon:SetDesaturated(grey)
            icon:SetVertexColor(grey and 0.6 or 1, grey and 0.6 or 1, grey and 0.6 or 1)
        end
    end
    -- цвет полосы энергии при срабатывании: сверху — последний в L.SKILL_KEYS (как в игре);
    -- в остановленном кадре полоса обычного цвета
    local tintKey = not paused and L.PreviewTintKey(state, db, mk) or nil
    local r, g, b = C.energy[1], C.energy[2], C.energy[3]
    if tintKey then r, g, b = L.HexToRGB(db[tintKey .. "BarColor"]) end
    energy:SetStatusBarColor(r, g, b)

    if n ~= shownPoints then
        for i, p in ipairs(points) do
            if p.native then
                if n == 0 or shownPoints == nil then
                    p.native:SetActiveNoAnimation(i <= n)
                else
                    p.native:SetActive(i <= n)
                end
            else
                p.gem:SetShown(i <= n)
            end
            p.glow:SetShown(db.comboGlow and n >= L.MAX_COMBO)
        end
        shownPoints = n

        local showDamage = parts.damage and db.evisEnabled and db.evisDamage and n >= 1
        if showDamage then
            local frac = math.min(n * MOCK_HIT, MOCK_HEALTH)
            seg:SetWidth(math.max(BAR_W * frac, 1))
            seg:Show()
            kill:SetShown(db.killGlow and n * MOCK_HIT >= MOCK_HEALTH)
        else
            seg:Hide()
            kill:Hide()
        end
    end
end
