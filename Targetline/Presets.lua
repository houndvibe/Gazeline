-- Targetline: окно выбора профиля при первом запуске (0.25.0).
-- В каждой строке — неподвижный пример профиля (как предпросмотр в окне настроек, но по настройкам этого
-- профиля: энергия наполовину, 3 комбо-поинта над тестовым врагом), справа — название. Выбор применяет
-- профиль и открывает окно настроек; «Пропустить», крестик или Esc оставляют настройки как есть.
local _, ns = ...
local L = ns.Logic
local U = ns.Util
local T = ns.T
local C = L.COLORS

local P = {}
ns.Presets = P

local POINT, POINT_GAP = 20, 3      -- комбо-поинт и зазор, как в предпросмотре
local TEXT_W = 36                   -- место под текст справа от полос
local MOCK_ENERGY = 50              -- из L.FALLBACK_MAX
local MOCK_COMBO = 3
local MOCK_ENEMY, MOCK_MY, MOCK_CAST = 0.65, 0.75, 0.6
local MY_MAX = 1450
local KICK_ICON, POTION_ICON = 132219, "Interface\\Icons\\INV_Potion_54"
local CAST_ICON = "Interface\\Icons\\Spell_Fire_FlameBolt"
local CAST_BAR_PART, CAST_LINE_GAP = 16 / 28, 4

local WIDTH, ROW_H, PREVIEW_W, PREVIEW_H = 470, 78, 250, 70
local TOP, BOTTOM = 72, 46           -- шапка (заголовок) и низ (кнопка «Пропустить»)

local frame, rows, skipBtn, head
local firstRun = false

---------------------------------------------------------------------------
-- Пример профиля: неподвижный кадр по таблице настроек (L.PresetSettings)
---------------------------------------------------------------------------
local function Icon(parent, tex)
    local f = CreateFrame("Frame", nil, parent)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.icon:SetTexture(tex)
    return f
end

local MARKERS = {
    { prefix = "ss",    on = "ssEnabled",   cost = L.FALLBACK_COST,      lit = C.markerLit },
    { prefix = "evis",  on = "evisEnabled", cost = L.EVIS_FALLBACK_COST, lit = C.evisLit, evis = true },
    { prefix = "shank", on = "shankEnabled", cost = L.FALLBACK_MAX - L.SHANK_FALLBACK_GAIN, lit = C.shankLit },
    { prefix = "gouge", on = "gougeEnabled", cost = L.GOUGE_FALLBACK_COST, lit = C.gougeLit, gouge = true },
    { prefix = "kidney", on = "kidneyEnabled", cost = L.KIDNEY_FALLBACK_COST, lit = C.kidneyLit, minCombo = true },
    { prefix = "rupture", on = "ruptureEnabled", cost = L.RUPTURE_FALLBACK_COST, lit = C.ruptureLit, minCombo = true },
    { prefix = "snd", on = "sndEnabled", cost = L.SND_FALLBACK_COST, lit = C.sndLit, minCombo = true },
    { prefix = "expose", on = "exposeEnabled", cost = L.EXPOSE_FALLBACK_COST, lit = C.exposeLit, minCombo = true },
    { prefix = "backstab", on = "backstabEnabled", cost = L.BACKSTAB_FALLBACK_COST, lit = C.backstabLit },
}
for _, sk in ipairs(L.SPEC_SKILLS) do -- 1.7.0 (у «только кнопки» засечки нет)
    if not sk.buttonOnly then
        MARKERS[#MARKERS + 1] = { prefix = sk.key, on = sk.key .. "Enabled", cost = sk.cost, lit = C[sk.key .. "Lit"],
            minCombo = sk.minCombo and true or nil }
    end
end

function P.NewScene(box)
    local s = { box = box }
    s.stage = CreateFrame("Frame", nil, box)
    s.enemy = U.NewBar(s.stage, { 0.8, 0.1, 0.1 })
    s.enemy:SetValue(MOCK_ENEMY)
    s.energy = U.NewBar(s.stage, C.energy)
    s.energy:SetValue(MOCK_ENERGY / L.FALLBACK_MAX)
    s.energyText = U.NewBarText(s.energy)
    s.health = U.NewBar(s.stage, C.playerHealth)
    s.health:SetValue(MOCK_MY)
    s.healthText = U.NewBarText(s.health)
    local markLayer = CreateFrame("Frame", nil, s.energy)
    markLayer:SetAllPoints(s.energy)
    markLayer:SetFrameLevel(s.energy:GetFrameLevel() + 2)
    s.marks = {}
    for i, m in ipairs(MARKERS) do
        local t = markLayer:CreateTexture(nil, "OVERLAY")
        t:SetTexture(U.WHITE)
        t:SetWidth(2)
        s.marks[i] = t
    end
    s.pips = CreateFrame("Frame", nil, s.stage)
    s.points = {}
    for i = 1, L.MAX_COMBO do
        local bg = s.pips:CreateTexture(nil, "BACKGROUND")
        if not U.SetAtlasSafe(bg, "uf-roguecp-bg-dis", false) then
            bg:SetTexture(U.WHITE)
            bg:SetVertexColor(0.15, 0.15, 0.15, 0.9)
        end
        local gem = s.pips:CreateTexture(nil, "ARTWORK")
        if not U.SetAtlasSafe(gem, "uf-roguecp-icon-red", false) then
            gem:SetTexture(U.WHITE)
            gem:SetVertexColor(0.9, 0.1, 0.1)
        end
        s.points[i] = { bg = bg, gem = gem }
    end
    s.cast = CreateFrame("Frame", nil, s.stage)
    s.castBar = U.NewBar(s.cast, { 1, 0.7, 0 })
    s.castBar:SetValue(MOCK_CAST)
    s.castBar:SetPoint("TOPLEFT")
    s.castBar:SetPoint("TOPRIGHT")
    s.castIcon = s.cast:CreateTexture(nil, "ARTWORK")
    s.castIcon:SetTexture(CAST_ICON)
    s.castIcon:SetPoint("BOTTOMLEFT")
    local nameLayer = CreateFrame("Frame", nil, s.stage)
    nameLayer:SetAllPoints(s.stage)
    nameLayer:SetFrameLevel(s.enemy:GetFrameLevel() + 6)
    s.name = nameLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.name:SetText(ns.T(L.PREVIEW_ENEMY_NAME))
    ns.Locale:OnChange(function() s.name:SetText(L.NameText(ns.db, ns.T(L.PREVIEW_ENEMY_NAME))) end)
    local btnLayer = CreateFrame("Frame", nil, s.stage)
    btnLayer:SetAllPoints(s.stage)
    btnLayer:SetFrameLevel(s.stage:GetFrameLevel() + 20)
    s.skillBtns = {} -- 1.1.0: кнопки приёмов (у Kick — с 0.23)
    for _, skill in ipairs(L.SKILLS) do
        s.skillBtns[skill.key] = Icon(btnLayer, U.SkillIcon(skill, skill.key == "kick" and KICK_ICON or nil))
    end
    for _, sv in ipairs(L.SAVES) do -- 2.0.0: кнопки сэйвов
        s.skillBtns[sv.key] = Icon(btnLayer, sv.item and (sv.key == "potion" and POTION_ICON or sv.icon) or U.SkillIcon(sv, sv.icon))
    end
    return s
end

-- Нарисовать кадр по настройкам db и вписать его в рамку box.
function P.DrawScene(s, db)
    local bw, bh = L.PreviewBar(db)
    local hw, hh = bw / 2, bh / 2
    s.stage:SetSize(bw, bh)
    s.enemy:ClearAllPoints()
    s.enemy:SetSize(bw, bh)
    s.enemy:SetPoint("CENTER", s.stage, "CENTER")

    local minX, maxX, minY, maxY = -hw - 2, hw + 2, -hh - 2, hh + 2
    local function addY(a, b) if a < minY then minY = a end if b > maxY then maxY = b end end
    local function addX(a, b) if a < minX then minX = a end if b > maxX then maxX = b end end

    local cs = (tonumber(db.comboScale) or 60) / 100
    local stack = L.HudStack(db, POINT * cs)
    local shown = {}
    local function edges(above)
        if above then return "BOTTOM", "TOP", 1 end
        return "TOP", "BOTTOM", -1
    end
    local function place(item, above)
        shown[item.key] = { item = item, above = above }
        local edge, other, dir = edges(above)
        if above then addY(hh + item.y, hh + item.y + item.h) else addY(-hh - item.y - item.h, -hh - item.y) end
        if item.key == "energy" or item.key == "health" then
            local bar = item.key == "energy" and s.energy or s.health
            bar:ClearAllPoints()
            bar:SetSize(bw, item.h)
            bar:SetPoint(edge .. "LEFT", s.enemy, other .. "LEFT", 0, dir * item.y)
        elseif item.key == "combo" then
            local size, gap = POINT * cs, POINT_GAP * cs
            local pw = L.MAX_COMBO * size + (L.MAX_COMBO - 1) * gap
            s.pips:ClearAllPoints()
            s.pips:SetSize(pw, size)
            local x = tonumber(db.comboX) or 0
            s.pips:SetPoint(L.AlignPoint(edge, db.comboAlign), s.enemy, L.AlignPoint(other, db.comboAlign), x, dir * item.y)
            for i, p in ipairs(s.points) do
                p.bg:ClearAllPoints(); p.gem:ClearAllPoints()
                p.bg:SetSize(size, size); p.gem:SetSize(size * 0.7, size * 0.7)
                p.bg:SetPoint("LEFT", s.pips, "LEFT", (i - 1) * (size + gap), 0)
                p.gem:SetPoint("CENTER", p.bg, "CENTER")
                p.gem:SetShown(i <= MOCK_COMBO)
            end
            local left
            if db.comboAlign == "left" then left = -hw + x
            elseif db.comboAlign == "right" then left = hw - pw + x
            else left = -pw / 2 + x end
            addX(left, left + pw)
        elseif item.key == "cast" then
            local castH = item.h
            local barH = math.max(3, math.floor((castH - CAST_LINE_GAP) * CAST_BAR_PART + 0.5))
            local lineH = castH - CAST_LINE_GAP - barH
            s.cast:ClearAllPoints()
            s.cast:SetSize(bw, castH)
            s.castBar:SetHeight(barH)
            s.castIcon:SetSize(lineH, lineH)
            s.castIcon:SetShown(lineH >= 4)
            if above then
                s.cast:SetPoint("BOTTOMLEFT", s.enemy, "TOPLEFT", 0, item.y)
            else
                s.cast:SetPoint("TOPLEFT", s.enemy, "BOTTOMLEFT", 0, -item.y)
            end
        elseif item.key == "name" then
            s.name:SetText(L.NameText(db, ns.T(L.PREVIEW_ENEMY_NAME)))
            s.name:SetWordWrap(not db.nameFitWidth)
            s.name:SetWidth(0)
            local nw, ew = s.name:GetStringWidth(), s.enemy:GetWidth()
            if db.nameFitWidth and type(nw) == "number" and type(ew) == "number" and nw > ew then s.name:SetWidth(ew) end
            s.name:ClearAllPoints()
            s.name:SetJustifyH(L.JustifyFor(db.nameAlign))
            s.name:SetPoint(L.AlignPoint(edge, db.nameAlign), s.enemy, L.AlignPoint(other, db.nameAlign), 0, dir * item.y)
        end
    end
    for _, item in ipairs(stack.above) do place(item, true) end
    for _, item in ipairs(stack.below) do place(item, false) end

    s.energy:SetShown(shown.energy ~= nil)
    s.health:SetShown(shown.health ~= nil)
    U.SetBarFrame(s.energy, db, "energy")
    -- 2.8.1: показываемое по наведению или по клавише в картинке профиля видно всегда (просьба пользователя)
    U.SetBarFrame(s.health, db, "playerHealth")
    s.pips:SetShown(shown.combo ~= nil)
    s.cast:SetShown(shown.cast ~= nil)
    -- имя, которое ставит игра, — внутри полоски врага у левого края (как в предпросмотре настроек)
    if not shown.name then
        s.name:ClearAllPoints()
        s.name:SetJustifyH("LEFT")
        s.name:SetPoint("LEFT", s.enemy, "LEFT", L.PREVIEW_NAME_INSET, 0)
    end

    -- текст у полос
    local eMode, hMode = db.energyText, db.playerHealthText
    s.energyText:SetShown(shown.energy ~= nil and eMode ~= "none")
    s.energyText:SetText(eMode == "percent" and (MOCK_ENERGY .. "%") or tostring(MOCK_ENERGY))
    s.healthText:SetShown(shown.health ~= nil and hMode ~= "none")
    s.healthText:SetText(hMode == "number" and tostring(math.floor(MY_MAX * MOCK_MY)) or (math.floor(MOCK_MY * 100) .. "%"))
    if s.energyText:IsShown() or s.healthText:IsShown() then addX(hw, hw + 8 + TEXT_W) end

    -- засечки цен на шкале энергии (Коварный удар, Потрошение с нужного числа поинтов, Shank, Парализующий удар, добивания)
    for i, m in ipairs(MARKERS) do
        local t = s.marks[i]
        local on = shown.energy and db[m.on] and true or false
        on = on and db[m.prefix .. "Marker"] ~= false and true or false -- 1.1.0: «Показывать засечку»
        if m.evis then on = on and MOCK_COMBO >= (tonumber(db.evisMinCombo) or 5) and true or false end
        if m.gouge then on = on and db.gougeShow ~= "cast" end -- кадр профиля без каста цели
        if m.minCombo then on = on and MOCK_COMBO >= (tonumber(db[m.prefix .. "MinCombo"]) or 1) end
        t:SetShown(on)
        if on then
            local lit, dim = L.MarkerColors(db[m.prefix .. "LineColor"], L.RGBToHex(m.lit[1], m.lit[2], m.lit[3]))
            U.SetColor(t, MOCK_ENERGY >= m.cost and lit or dim)
            t:ClearAllPoints()
            t:SetPoint("CENTER", s.energy, "LEFT", L.MarkerOffset(bw, m.cost, L.FALLBACK_MAX), 0)
            t:SetHeight((tonumber(db.energyHeight) or 8) + 4)
        end
    end

    -- кнопки приёмов и сэйвов — у выбранной полосы (как в игре, L.BarCenterY)
    local castH = L.PlateHeights(db)
    local function button(f, on, size, cx, cy)
        f:SetShown(on and true or false)
        if not on then return end
        size = tonumber(size) or 28
        f:ClearAllPoints()
        f:SetSize(size, size)
        f:SetPoint("CENTER", s.enemy, "CENTER", cx, cy)
        addX(cx - size / 2, cx + size / 2)
        addY(cy - size / 2, cy + size / 2)
    end
    local function place(entry)
        local key = entry.key
        local mid = L.BarCenterY(db, db[key .. "ButtonBar"], POINT * cs, nil, castH, L.PLATE_CAST_GAP, bh)
        local on = db[entry.enabledKey] and db[key .. "Button"] and mid
        button(s.skillBtns[key], on, db[key .. "ButtonSize"], tonumber(db[key .. "ButtonX"]) or 0,
            (mid or 0) - castH - L.PLATE_CAST_GAP - hh + (tonumber(db[key .. "ButtonY"]) or 0))
    end
    for _, skill in ipairs(L.SKILLS) do place(skill) end
    for _, sv in ipairs(L.SAVES) do place(sv) end
    -- 2.15.0: значок — выбранного зелья (в профиле) или лучшего из сумок; камень здоровья — лучший из сумок
    for _, sv in ipairs(L.SAVES) do
        local b = sv.item and s.skillBtns[sv.key]
        if b then
            local fallback = sv.key == "potion" and POTION_ICON or sv.icon
            local manual = sv.itemKey and db[sv.itemKey]
            local id = (type(manual) == "number" and manual > 0) and manual or U.BestSaveItem(sv)
            local tex = U.ItemIconOr(id, fallback)
            b.icon:SetTexture(tex)
        end
    end

    -- вписать в рамку: масштаб, чтобы всё влезло с отступом, центр композиции — в центр рамки
    local bwBox, bhBox = s.box:GetWidth() or 0, s.box:GetHeight() or 0
    if bwBox < 20 then bwBox = PREVIEW_W end
    if bhBox < 20 then bhBox = PREVIEW_H end
    local pad = 6
    local sc = math.min(1.2, (bwBox - 2 * pad) / (maxX - minX), (bhBox - 2 * pad) / (maxY - minY))
    s.stage:SetScale(sc)
    s.stage:ClearAllPoints()
    s.stage:SetPoint("CENTER", s.box, "CENTER", -(minX + maxX) / 2, -(minY + maxY) / 2)
    s.bounds = { minX, maxX, minY, maxY }
    s.scale = sc
end

---------------------------------------------------------------------------
-- Окно
---------------------------------------------------------------------------
local function Choose(entry)
    local title = entry.blank and T("С нуля") or entry.title
    local function apply()
        if not L.ApplyPreset(ns.db, entry.key, L.STOCK_PROFILES) then return end
        ns.db.presetPending = nil
        if ns.HUD and ns.HUD.SetKeyShown then ns.HUD:SetKeyShown(true) end -- 2.10.1: сразу виден
        frame:Hide()
        ns.Options:Changed()
        ns.Options:Show(L.TabIndex("general"))
        ns.Print(string.format(T("профиль «%s» загружен."), title))
    end
    if firstRun then
        apply()
    else
        ns.Options.Confirm(string.format(T("Загрузить профиль «%s»? Текущие настройки заменятся."), title), apply)
    end
end

local function NewRow(i)
    local row = CreateFrame("Button", nil, frame)
    row:SetSize(WIDTH - 32, ROW_H - 6)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -TOP - (i - 1) * ROW_H)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.04)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.12)
    row.box = CreateFrame("Frame", nil, row)
    row.box:SetSize(PREVIEW_W, PREVIEW_H)
    row.box:SetPoint("LEFT", row, "LEFT", 4, 0)
    if row.box.SetClipsChildren then row.box:SetClipsChildren(true) end
    local pbg = row.box:CreateTexture(nil, "BACKGROUND")
    pbg:SetAllPoints()
    pbg:SetColorTexture(0, 0, 0, 0.45)
    row.scene = P.NewScene(row.box)
    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetPoint("LEFT", row.box, "RIGHT", 12, 0)
    row.title:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.title:SetJustifyH("LEFT")
    row:SetScript("OnClick", function(b) if b.entry then Choose(b.entry) end end)
    return row
end

local function Create()
    if frame then return frame end
    local ok, w = pcall(CreateFrame, "Frame", "TargetlinePresetFrame", UIParent, "ButtonFrameTemplate")
    if not (ok and w) then
        w = CreateFrame("Frame", "TargetlinePresetFrame", UIParent)
        local bg = w:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
        local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
    elseif ButtonFrameTemplate_HideButtonBar then
        pcall(ButtonFrameTemplate_HideButtonBar, w)
    end
    frame = w
    w:Hide()
    w:SetFrameStrata("DIALOG")
    if w.SetToplevel then w:SetToplevel(true) end
    w:SetClampedToScreen(true)
    w:SetMovable(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(f) f:StartMoving() end)
    w:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)
    w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    if w.SetTitle then pcall(w.SetTitle, w, "Targetline") end
    if w.SetPortraitAtlasRaw and U.HasAtlas("classicon-rogue") then
        pcall(w.SetPortraitAtlasRaw, w, "classicon-rogue")
    elseif w.SetPortraitToAsset then
        pcall(w.SetPortraitToAsset, w, "Interface\\Icons\\ClassIcon_Rogue")
    end

    -- заголовок: при первом запуске — приветствие, открыли сами — «Выберите готовый профиль» (текст — в P:Sync)
    head = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    head:SetPoint("TOPLEFT", 66, -34)

    rows = {}
    skipBtn = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    skipBtn:SetSize(140, 24)
    skipBtn:SetPoint("BOTTOM", w, "BOTTOM", 0, 14)
    ns.Locale:Bind(skipBtn, "Пропустить")
    skipBtn:SetScript("OnClick", function() w:Hide() end)

    -- закрыли, ничего не выбрав (крестик, Esc, «Пропустить»): настройки как есть, само окно больше не появится
    w:SetScript("OnHide", function()
        if ns.db and ns.db.presetPending then ns.db.presetPending = nil end
    end)
    if UISpecialFrames then tinsert(UISpecialFrames, w:GetName()) end
    ns.Locale:OnChange(function() P:Sync() end) -- названия и «Имя врага» — на новом языке
    return w
end

-- Строки и примеры по текущему языку и замерам полоски врага.
function P:Sync()
    if not frame then return end
    head:SetText(firstRun and T("Добро пожаловать в Targetline!") or T("Выберите готовый профиль"))
    local list = L.PresetList(L.STOCK_PROFILES, ns.Locale.lang)
    for i, entry in ipairs(list) do
        local row = rows[i] or NewRow(i)
        rows[i] = row
        row.entry = entry
        row.title:SetText(entry.blank and T("С нуля") or entry.title)
        local db = L.PresetSettings(entry.key, L.STOCK_PROFILES, ns.db)
        if db then P.DrawScene(row.scene, db) end
        row:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    frame:SetSize(WIDTH, TOP + #list * ROW_H + BOTTOM)
end

-- first — показ при первом запуске (выбор без подтверждения); иначе — по кнопке или /tl presets.
function P:Show(first)
    Create()
    firstRun = first and true or false
    self:Sync()
    frame:Show()
    if frame.Raise then frame:Raise() end
end

function P:IsShown() return frame ~= nil and frame:IsShown() end
P.rows = function() return rows end
P.head = function() return head end
