-- Targetline: окно настроек — родное окно игры с вкладками и предпросмотром.
local addonName, ns = ...
local L = ns.Logic
local U = ns.Util

local Options = {}
ns.Options = Options
local Loc = ns.Locale
local T = ns.T
local RESET_QUESTION = "Сбросить настройки? Всё выключится. Язык и профили останутся."

local WIDTH, HEIGHT = 560, 680
local PREVIEW_H = 190
-- Сетка страницы (0.19.5): один столбец текста, один столбец элементов, один шаг строк.
local EDGE = 8                -- отступ слева и справа у блоков во всю ширину (разделы, карточки, «Расположение»)
local LABEL_X = 22            -- откуда начинается любой текст: заголовки, подписи, пояснения, кнопки
local CONTROL_X = 226         -- откуда начинаются галочки, ползунки, списки, образцы цвета
local CONTROL_W = 226         -- ширина ползунков, списков и широких кнопок
local ROW_H = 32              -- высота строки настройки и строки с кнопкой
local HEADER_H = 30           -- высота заголовка раздела (обоих видов)
local SECTION_GAP = 12        -- зазор перед заголовком раздела
local NOTE_PAD = 4            -- зазор над и под пояснением
local PAGE_GAP = 8            -- зазор между предпросмотром (или его полосой) и вкладкой

local window, pageArea, scroll, category, previewBar, previewBox
local hintButton, hintBox -- 2.12.0: подсказка страницы (кнопка в шапке, текст над предпросмотром)
local HINT_PAD = 8
local PAGE_W = WIDTH - 52
local pages, tabs, sideTabs, rows = {}, {}, {}, {}
-- 1.13.0: разделы «Сигнальный оверлей» по ключу оверлея: { page, section } — оверлей горит, пока раздел раскрыт
local overlaySections = {}
local sideOffset, sideReveal, sideArrows -- 1.6.0: прокрутка столбика значков справа

local function UISound(kit)
    local id = SOUNDKIT and SOUNDKIT[kit]
    if id and PlaySound then pcall(PlaySound, id) end
end

local function OnChanged()
    Loc:Apply(ns.db)
    if ns.HUD and ns.HUD.ready then ns.HUD:ApplyLayout() end
    if ns.HUD and ns.HUD.ApplyToggleBinding then ns.HUD:ApplyToggleBinding() end -- 2.6.0: клавишу включили / выключили
    if ns.Minimap then ns.Minimap:Update() end
    if ns.Overlay then ns.Overlay:ApplyStyle() end
    if ns.KickButtons then ns.KickButtons:Refresh() end
    if ns.Saves then ns.Saves:Update() end
    Options:Sync()
end

---------------------------------------------------------------------------
-- Элементы управления (родные шаблоны игры; если шаблона нет — простые замены)
---------------------------------------------------------------------------
local function ShowTooltip(row)
    if not (row.tooltip and GameTooltip) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(T(row.labelText) or "", 1, 0.82, 0)
    GameTooltip:AddLine(T(row.tooltip), 1, 1, 1, true)
    if row.tooltipExtra then
        local text, r, g, b = row.tooltipExtra()
        if text then GameTooltip:AddLine(T(text), r or 1, g or 1, b or 1, true) end
    end
    GameTooltip:Show()
end

local function HideTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

local function NewCheckbox(parent, row)
    local ok, cb = pcall(CreateFrame, "CheckButton", nil, parent, "SettingsCheckboxTemplate")
    if not (ok and cb) then
        cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    end
    cb:SetScript("OnEnter", function() if row then ShowTooltip(row) end end)
    cb:SetScript("OnLeave", HideTooltip)
    return cb
end

local function NewNativeSlider(parent)
    local M = MinimalSliderWithSteppersMixin
    if not (M and M.Event and M.Label and CreateMinimalSliderFormatter) then return nil end
    local ok, s = pcall(CreateFrame, "Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    if ok and s and s.Init and s.RegisterCallback then return s end
    if ok and s then s:Hide() end
    return nil
end

-- Простой ползунок на случай, если родного шаблона нет.
local function NewPlainSlider(parent, range, onChange)
    local s = CreateFrame("Slider", nil, parent)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(220, 16)
    s:SetMinMaxValues(range[1], range[2])
    s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.25, 0.25, 0.25, 0.9)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    s.valueText = s:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    s.valueText:SetPoint("LEFT", s, "RIGHT", 10, 0)
    s:SetScript("OnValueChanged", function(_, v) onChange(v) end)
    return s
end

local function NewDropdown(parent)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then return dd end
    if ok and dd then dd:Hide() end
    return nil
end

---------------------------------------------------------------------------
-- Спойлеры: что открыто, запоминается в ns.db.spoilers (по умолчанию всё закрыто; 1.6.0 — кроме разделов
-- с defaultOpen: для них запоминается и «закрыт» — false)
---------------------------------------------------------------------------
local function SpoilerOpen(id, default)
    local s = ns.db and ns.db.spoilers
    local v
    if type(s) == "table" then v = s[id] end -- не «and/or»: false («закрыт») должен дойти как есть
    if v == nil then return default and true or false end
    return v == true
end

local function SetSpoilerOpen(id, open, default)
    if type(ns.db.spoilers) ~= "table" then ns.db.spoilers = {} end
    open = open and true or false
    if open == (default and true or false) then ns.db.spoilers[id] = nil else ns.db.spoilers[id] = open end
end

local PLUS, MINUS = "Interface\\Buttons\\UI-PlusButton-Up", "Interface\\Buttons\\UI-MinusButton-Up"

-- Полоса раздела, который сворачивается, — как в настройках игры (Esc → Настройки → Назначение клавиш).
local function NewExpandBar(parent, text, textX)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(26)
    local left, right, mid = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    b.native = U.SetAtlasSafe(left, "Options_ListExpand_Left", true)
        and U.SetAtlasSafe(right, "Options_ListExpand_Right", true)
        and U.SetAtlasSafe(mid, "_Options_ListExpand_Middle", true)
    if b.native then
        left:SetPoint("TOPLEFT")
        right:SetPoint("TOPRIGHT")
        mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
        mid:SetPoint("TOPRIGHT", right, "TOPLEFT")
    else
        left:Hide()
        mid:Hide()
        right:SetTexture(U.WHITE)
        right:SetAllPoints()
        right:SetVertexColor(1, 1, 1, 0.08)
        b.sign = b:CreateTexture(nil, "ARTWORK")
        b.sign:SetSize(14, 14)
        b.sign:SetPoint("RIGHT", -8, 0)
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("LEFT", textX or 21, b.native and 2 or 0)
    Loc:Bind(b.text, text)
    b.SetExpanded = function(_, open)
        if b.native then
            U.SetAtlasSafe(right, open and "Options_ListExpand_Right_Expanded" or "Options_ListExpand_Right", true)
        else
            b.sign:SetTexture(open and MINUS or PLUS)
        end
    end
    return b
end

---------------------------------------------------------------------------
-- Страница вкладки: блоки сверху вниз. Каждый раздел (заголовок с чертой) сворачивается целиком;
-- открыт всегда только раздел с opts.open («Основное»). Вложенных спойлеров нет.
---------------------------------------------------------------------------
local Page = {}
Page.__index = Page

local function NewPage(index)
    local f = CreateFrame("Frame", nil, scroll)
    f:SetSize(PAGE_W, 10)
    f:Hide()
    local p = setmetatable({ frame = f, index = index, blocks = {}, headers = {}, height = 10 }, Page)
    pages[index] = p
    return p
end

-- opts: x (отступ слева), inset (отступ справа; без него ширина не растягивается), gap (зазор перед блоком),
-- header (заголовок раздела), free (не входит в раздел — не прячется, когда раздел свёрнут)
function Page:Add(region, h, opts)
    opts = opts or {}
    local b = { region = region, h = h, x = opts.x or 0, inset = opts.inset, gap = opts.gap or 0, header = opts.header }
    if not (opts.header or opts.free) then
        b.section = self.section
        if self.section then self.section.count = (self.section.count or 0) + 1 end
    end
    self.blocks[#self.blocks + 1] = b
    return b
end

-- Заголовок раздела. opts.open — раздел не сворачивается («Основное»).
function Page:Header(text, opts)
    opts = opts or {}
    local tab = L.TABS[self.index] -- 2.0.0: раздел запоминается по ключу вкладки (номера вкладок сдвигаются)
    local section = { id = (tab and tab.key or self.index) .. ":" .. text, open = opts.open, defaultOpen = opts.defaultOpen }
    self.section = section
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetHeight(26)

    -- обычный вид: золотой текст с линией
    local plain = CreateFrame("Frame", nil, f)
    plain:SetAllPoints()
    -- текст — в столбце подписей, черта — во всю ширину, как полоса сворачиваемого вида
    local h = plain:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", LABEL_X, -6)
    Loc:Bind(h, text)
    local line = plain:CreateTexture(nil, "ARTWORK")
    if not U.SetAtlasSafe(line, "Options_HorizontalDivider", true) then
        line:SetTexture(U.WHITE)
        line:SetVertexColor(1, 0.82, 0, 0.25)
        line:SetHeight(1)
    end
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", EDGE - LABEL_X, -4)
    line:SetPoint("RIGHT", plain, "RIGHT", -EDGE, 0)

    -- сворачиваемый вид: полоса от края до края, текст — в столбце подписей
    local bar = NewExpandBar(f, text, LABEL_X - EDGE)
    bar:SetPoint("TOPLEFT", EDGE, 0)
    bar:SetPoint("TOPRIGHT", -EDGE, 0)
    bar:SetScript("OnClick", function()
        UISound("U_CHAT_SCROLL_BUTTON")
        SetSpoilerOpen(section.id, not SpoilerOpen(section.id, section.defaultOpen), section.defaultOpen)
        self:Relayout()
    end)

    -- вспышка при переходе к разделу кликом по предпросмотру (0.23.4)
    local flash = f:CreateTexture(nil, "BACKGROUND")
    flash:SetPoint("TOPLEFT", EDGE, 0)
    flash:SetPoint("BOTTOMRIGHT", -EDGE, 0)
    flash:SetColorTexture(1, 0.82, 0, 1)
    flash:SetBlendMode("ADD")
    flash:SetAlpha(0)
    local flashAnim = flash:CreateAnimationGroup()
    local fa = flashAnim:CreateAnimation("Alpha")
    fa:SetFromAlpha(0.35)
    fa:SetToAlpha(0)
    fa:SetDuration(1.2)
    if fa.SetSmoothing then fa:SetSmoothing("IN") end
    flashAnim:SetScript("OnFinished", function() flash:SetAlpha(0) end)

    -- Оба вида одной высоты и с одним зазором — разделы на всех вкладках идут одним шагом.
    local b = self:Add(f, HEADER_H, { header = true, inset = 0, gap = SECTION_GAP })
    -- первый раздел с таким заголовком на странице — для перехода из предпросмотра
    if not self.headers[text] then
        self.headers[text] = { section = section, block = b,
            Flash = function() flashAnim:Stop(); flashAnim:Play() end }
    end
    -- Вид выбирается, когда страница собрана: есть ли в разделе главная галочка.
    b.Finalize = function()
        section.collapsible = not section.open and (section.count or 0) > 0
        plain:SetShown(not section.collapsible)
        bar:SetShown(section.collapsible)
    end
    b.Refresh = function() if section.collapsible then bar:SetExpanded(SpoilerOpen(section.id, section.defaultOpen)) end end
    self.sectionBlock = b
end

-- Подзаголовок внутри раздела (1.1.0): «Свечение» и «Звуковой сигнал» внутри «Засечки на шкале энергии».
local SUBHEADER_H = 22
function Page:SubHeader(text)
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetHeight(SUBHEADER_H)
    local t = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    t:SetPoint("BOTTOMLEFT", LABEL_X, 2)
    Loc:Bind(t, text)
    self:Add(f, SUBHEADER_H, { inset = 0, gap = 4 })
    return t
end

-- Блоки после этого не относятся ни к какому разделу (всегда видны).
function Page:EndSection()
    self.section = nil
end

function Page:Space(h)
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetSize(1, h)
    self:Add(f, h, { free = true })
end

local function BlockVisible(b)
    if b.header then return true end
    local s = b.section
    return not (s and s.collapsible and not SpoilerOpen(s.id, s.defaultOpen))
end

function Page:Finalize()
    for _, b in ipairs(self.blocks) do if b.Finalize then b.Finalize() end end
    self:Relayout()
end

-- Раскладывает видимые блоки сверху вниз.
function Page:Relayout()
    local y, first = -4, true
    for _, b in ipairs(self.blocks) do
        local show = BlockVisible(b)
        b.region:SetShown(show)
        if show then
            if b.Measure then b.Measure() end -- высота по тексту (пояснения)
            if not first then y = y - b.gap end
            first = false
            b.region:ClearAllPoints()
            b.region:SetPoint("TOPLEFT", self.frame, "TOPLEFT", b.x, y)
            b.y = y
            if b.inset then b.region:SetPoint("RIGHT", self.frame, "RIGHT", -b.inset, 0) end
            y = y - b.h
            if b.Refresh then b.Refresh() end
        end
    end
    self.height = -y + SECTION_GAP
    self.frame:SetHeight(self.height)
    if self.frame:IsShown() then Options:UpdateScrollBar() end
    if Options.SyncOverlayPins then Options:SyncOverlayPins() end
end

-- Пояснение: одинаковый зазор сверху и снизу; высота — по тексту (на любом языке столько строк, сколько вышло).
local NOTE_W = PAGE_W - LABEL_X - LABEL_X
function Page:Note(text, lines)
    local h = (lines or 1) * 13 + 2 * NOTE_PAD
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetHeight(h)
    local t = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", LABEL_X, -NOTE_PAD)
    t:SetWidth(NOTE_W) -- ширина задана явно: высоту текста можно замерить сразу
    t:SetJustifyH("LEFT")
    t:SetTextColor(0.75, 0.75, 0.75)
    Loc:Bind(t, text)
    local b = self:Add(f, h, { inset = 0 })
    b.Measure = function()
        local sh = t:GetStringHeight()
        if type(sh) == "number" and sh > 0 then
            b.h = math.ceil(sh) + 2 * NOTE_PAD
            f:SetHeight(b.h)
        end
    end
    if not self.relayoutOnLang then -- после смены языка текст другой длины
        self.relayoutOnLang = true
        Loc:OnChange(function() self:Relayout() end)
    end
    return t
end

-- opts: tooltip, deps (ключи, которые должны быть включены)
function Page:Row(label, opts)
    opts = opts or {}
    local row = CreateFrame("Frame", nil, self.frame)
    row:SetHeight(ROW_H)
    local indent = (opts.deps and opts.indent ~= false) and 14 or 0 -- indent = false: без отступа, хоть и зависит
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.label:SetPoint("LEFT", LABEL_X + indent, 0)
    row.label:SetWidth(CONTROL_X - LABEL_X - 12 - indent)
    row.label:SetJustifyH("LEFT")
    Loc:Bind(row.label, label)
    row.labelText = label
    row.deps = opts.deps
    row.tooltip = opts.tooltip
    row.tooltipExtra = opts.tooltipExtra -- функция: строка состояния (текст, r, g, b) в конце подсказки
    if row.tooltip then
        row:EnableMouse(true)
        row:SetScript("OnEnter", ShowTooltip)
        row:SetScript("OnLeave", HideTooltip)
    end
    self:Add(row, ROW_H, { inset = 0 })
    rows[#rows + 1] = row
    return row
end

function Page:Check(key, label, opts)
    opts = opts or {}
    local row = self:Row(label, opts)
    local cb = NewCheckbox(row, row)
    cb:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
    cb:SetHitRectInsets(-(CONTROL_X - LABEL_X), 0, 0, 0) -- щёлкать можно и по подписи
    cb:SetScript("OnClick", function(b)
        local on = b:GetChecked() and true or false
        UISound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
        if opts.invert then on = not on end
        if L.SOUND_PARTNER[key] then
            L.SetExclusiveSound(ns.db, key, on) -- родной звук подсветки и звук приёма — «или-или»
        else
            ns.db[key] = on
        end
        OnChanged()
    end)
    row.Sync = function()
        local v = ns.db[key]
        if opts.invert then v = not v end
        cb:SetChecked(v and true or false)
    end
    row.SetControlEnabled = function(_, on) cb:SetEnabled(on) end
    row.check = cb
    return row
end

function Page:Slider(key, label, opts)
    opts = opts or {}
    local row = self:Row(label, opts)
    local range = L.RANGES[key]
    local suffix = opts.suffix or ""
    local syncing = false
    local function fmt(v) return tostring(math.floor(v + 0.5)) .. suffix end
    local function set(v)
        if syncing then return end
        v = math.floor(v + 0.5)
        if ns.db[key] ~= v then
            ns.db[key] = v
            OnChanged()
        end
    end

    local s = NewNativeSlider(row)
    if s then
        local M = MinimalSliderWithSteppersMixin
        -- как в настройках игры: ползунок со стрелками — с той же точки, что и галочка
        s:SetWidth(CONTROL_W)
        s:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
        local formatters = {}
        formatters[M.Label.Right] = CreateMinimalSliderFormatter(M.Label.Right, fmt)
        s:Init(ns.db[key], range[1], range[2], range[2] - range[1], formatters)
        s:RegisterCallback(M.Event.OnValueChanged, function(_, v) set(v) end, row)
        row.Sync = function()
            syncing = true
            s:SetValue(ns.db[key])
            syncing = false
        end
        row.SetControlEnabled = function(_, on) s:SetEnabled(on) end
    else
        local plain = NewPlainSlider(row, range, function(v)
            row.plain.valueText:SetText(fmt(v))
            set(v)
        end)
        row.plain = plain
        plain:SetPoint("LEFT", row, "LEFT", CONTROL_X + 4, 0)
        row.Sync = function()
            syncing = true
            plain:SetValue(ns.db[key])
            plain.valueText:SetText(fmt(ns.db[key]))
            syncing = false
        end
        row.SetControlEnabled = function(_, on) plain:SetEnabled(on) end
    end
    return row
end

-- Выбор звука: выпадающий список + «Прослушать».
function Page:Sound(key, label, opts)
    local row = self:Row(label, opts)
    local play = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    play:SetSize(96, 22)
    Loc:Bind(play, "Прослушать")
    play:SetScript("OnClick", function() U.PlayAlert(ns.db[key]) end)

    local dd = NewDropdown(row)
    if dd then
        dd:SetWidth(150)
        dd:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
        play:SetPoint("LEFT", dd, "RIGHT", 8, 0)
        dd:SetupMenu(function(_, root)
            for _, snd in ipairs(L.SOUNDS) do
                root:CreateRadio(T(snd.name),
                    function() return ns.db[key] == snd.id end,
                    function()
                        ns.db[key] = snd.id
                        U.PlayAlert(snd.id)
                    end)
            end
        end)
        row.Sync = function() if dd.GenerateMenu then pcall(dd.GenerateMenu, dd) end end
        row.SetControlEnabled = function(_, on)
            dd:SetEnabled(on)
            play:SetEnabled(on)
        end
    else
        local prev = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        prev:SetSize(24, 22)
        prev:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
        prev:SetText("<")
        local name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        name:SetSize(130, 22)
        name:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        local nextBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        nextBtn:SetSize(24, 22)
        nextBtn:SetPoint("LEFT", name, "RIGHT", 4, 0)
        nextBtn:SetText(">")
        play:SetPoint("LEFT", nextBtn, "RIGHT", 8, 0)
        local function step(dir)
            ns.db[key] = L.CycleSound(ns.db[key], dir)
            name:SetText(T(L.SoundName(ns.db[key])))
            U.PlayAlert(ns.db[key])
        end
        prev:SetScript("OnClick", function() step(-1) end)
        nextBtn:SetScript("OnClick", function() step(1) end)
        row.Sync = function() name:SetText(T(L.SoundName(ns.db[key]))) end
        row.SetControlEnabled = function(_, on)
            prev:SetEnabled(on)
            nextBtn:SetEnabled(on)
            play:SetEnabled(on)
        end
    end
    return row
end

-- Выбор из списка: list = { { key=..., name=... }, ... }.
function Page:Choice(key, label, list, opts)
    local row = self:Row(label, opts)
    local function nameOf(k)
        for _, item in ipairs(list) do if item.key == k then return T(item.name) end end
        return "?"
    end
    local dd = NewDropdown(row)
    if dd then
        dd:SetWidth(CONTROL_W)
        dd:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
        -- opts.onHover(itemKey) / opts.onHoverEnd(): примерка, пока мышь над строкой списка.
        -- Если список закрылся, а мышь «не ушла» со строки, примерку снимает проверка ниже.
        local hovering, watcher = false, nil
        local function endHover()
            if not hovering then return end
            hovering = false
            if watcher then watcher:SetScript("OnUpdate", nil) end
            opts.onHoverEnd()
        end
        local function addRadio(menu, item)
            local d = menu:CreateRadio(T(item.name),
                function() return ns.db[key] == item.key end,
                function()
                    if opts and opts.onSet and ns.db[key] ~= item.key then opts.onSet(item.key) end
                    ns.db[key] = item.key
                    OnChanged()
                end)
            if opts and opts.onHover and d and d.SetOnEnter and d.SetOnLeave then
                d:SetOnEnter(function()
                    hovering = true
                    opts.onHover(item.key)
                    if dd.IsMenuOpen then
                        watcher = watcher or CreateFrame("Frame", nil, UIParent)
                        watcher:SetScript("OnUpdate", function() if not dd:IsMenuOpen() then endHover() end end)
                    end
                end)
                d:SetOnLeave(endHover)
            end
        end
        -- длинный список: подменю по группам (opts.groups, поле opts.groupField) с прокруткой
        local function scrollable(menu, count)
            if count > 20 and menu.SetScrollMode then pcall(menu.SetScrollMode, menu, 20 * 20) end
        end
        dd:SetupMenu(function(_, root)
            if opts and opts.refresh then -- список, который меняется (зелья в сумках)
                local fresh = opts.refresh()
                for i = #list, 1, -1 do list[i] = nil end
                for i, item in ipairs(fresh) do list[i] = item end
            end
            if opts and opts.groups and root.CreateButton then
                for _, g in ipairs(opts.groups) do
                    local text = T(g.name)
                    if g.color then text = "|cff" .. g.color .. text .. "|r" end -- цвет класса
                    local sub = root:CreateButton(text)
                    local n = 0
                    for _, item in ipairs(list) do
                        if item[opts.groupField] == g.key then addRadio(sub, item); n = n + 1 end
                    end
                    scrollable(sub, n)
                end
            else
                for _, item in ipairs(list) do addRadio(root, item) end
                scrollable(root, #list)
            end
        end)
        row.Sync = function() if dd.GenerateMenu then pcall(dd.GenerateMenu, dd) end end
        row.SetControlEnabled = function(_, on) dd:SetEnabled(on) end
    else
        local btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        btn:SetSize(CONTROL_W, 22)
        btn:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
        btn:SetScript("OnClick", function()
            local idx = 1
            for i, item in ipairs(list) do if item.key == ns.db[key] then idx = i end end
            if opts and opts.onSet then opts.onSet(list[idx % #list + 1].key) end
            ns.db[key] = list[idx % #list + 1].key
            OnChanged()
        end)
        row.Sync = function() btn:SetText(nameOf(ns.db[key])) end
        row.SetControlEnabled = function(_, on) btn:SetEnabled(on) end
    end
    return row
end

-- Цвет: образец (щелчок — окно выбора цвета игры) и «По умолчанию».
local function OpenColorPicker(key)
    if not ColorPickerFrame and C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_ColorPickerFrame")
    end
    if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
    local before = ns.db[key]
    local r, g, b = L.HexToRGB(before)
    ColorPickerFrame:SetupColorPickerAndShow({
        r = r, g = g, b = b,
        hasOpacity = false,
        swatchFunc = function()
            local nr, ng, nb = ColorPickerFrame:GetColorRGB()
            ns.db[key] = L.RGBToHex(nr, ng, nb)
            OnChanged()
        end,
        cancelFunc = function()
            ns.db[key] = before
            OnChanged()
        end,
    })
end

function Page:Color(key, label, opts)
    local row = self:Row(label, opts)
    local swatch = CreateFrame("Button", nil, row)
    swatch:SetSize(40, 20)
    swatch:SetPoint("LEFT", row, "LEFT", CONTROL_X + 4, 0)
    local border = swatch:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.8, 0.8, 0.8, 1)
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    local hl = swatch:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.25)
    swatch:SetScript("OnClick", function() OpenColorPicker(key) end)

    local reset = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("LEFT", swatch, "RIGHT", 12, 0)
    Loc:Bind(reset, "По умолчанию")
    reset:SetScript("OnClick", function()
        ns.db[key] = L.DEFAULTS[key]
        OnChanged()
    end)

    row.Sync = function()
        local r, g, b = L.HexToRGB(ns.db[key])
        fill:SetColorTexture(r or 1, g or 1, b or 1, 1)
    end
    row.SetControlEnabled = function(_, on)
        swatch:SetEnabled(on)
        reset:SetEnabled(on)
        swatch:SetAlpha(on and 1 or 0.4)
    end
    return row
end

-- Кнопка — строкой той же высоты, что и настройки, от столбца подписей.
function Page:Button(text, width, onClick)
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetSize(LABEL_X + width, ROW_H)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("LEFT", LABEL_X, 0)
    Loc:Bind(b, text)
    b:SetScript("OnClick", onClick)
    self:Add(f, ROW_H)
    return b
end

-- 2.0.1: несколько кнопок в одной строке. buttons — { { text, onClick }, … }; → кнопки по порядку.
local BUTTON_GAP = 8
function Page:ButtonRow(buttons, width)
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetSize(LABEL_X + #buttons * (width + BUTTON_GAP), ROW_H)
    local out, prev = {}, nil
    for _, spec in ipairs(buttons) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(width, 24)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", BUTTON_GAP, 0) else b:SetPoint("LEFT", LABEL_X, 0) end
        Loc:Bind(b, spec[1])
        b:SetScript("OnClick", spec[2])
        out[#out + 1] = b
        prev = b
    end
    self:Add(f, ROW_H)
    return out
end

-- 2.5.0: назначение клавиши. Щелчок — ждём нажатия (Esc — отмена), «Снять» — без клавиши.
-- Клавиша — как в игре: "ALT-CTRL-SHIFT-F"; ставит её HUD:ApplyToggleBinding (в бою — после боя).
local KEY_BTN_W, KEY_CLEAR_W = 140, 80 -- вместе с зазором 6 — ровно CONTROL_W
function Page:KeyBind(key, label, opts)
    local row = self:Row(label, opts)
    local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    b:SetSize(KEY_BTN_W, 22)
    b:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
    local clear = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    clear:SetSize(KEY_CLEAR_W, 22)
    clear:SetPoint("LEFT", b, "RIGHT", 6, 0)
    Loc:Bind(clear, "Снять")
    local listening = false
    local function show()
        if listening then b:SetText(ns.T("Нажмите клавишу…")); return end
        local k = ns.db[key]
        if type(k) == "string" and k ~= "" then
            local ok, text = false, nil
            if GetBindingText then ok, text = pcall(GetBindingText, k) end
            b:SetText((ok and type(text) == "string" and text ~= "") and text or k)
        else
            b:SetText(ns.T("Не назначена"))
        end
    end
    local function stop()
        listening = false
        b:SetScript("OnKeyDown", nil)
        pcall(b.EnableKeyboard, b, false)
        show()
    end
    local function set(v)
        local was = GetBindingAction and v ~= "" and select(2, pcall(GetBindingAction, v)) or nil
        ns.db[key] = v
        stop()
        local applied = ns.HUD and ns.HUD.ApplyToggleBinding and ns.HUD:ApplyToggleBinding()
        if v ~= "" and applied == false then ns.Print(ns.T("клавиша заработает после боя.")) end
        if type(was) == "string" and was ~= "" and was ~= "CLICK TargetlineToggleButton:LeftButton" then
            local name = _G["BINDING_NAME_" .. was] or was
            ns.Print(string.format(ns.T("клавиша %s была назначена на «%s» — пока она у аддона, это действие с неё не работает."),
                v, tostring(name)))
        end
        OnChanged()
    end
    b:SetScript("OnClick", function()
        if listening then return stop() end
        listening = true
        show()
        pcall(b.EnableKeyboard, b, true)
        if b.SetPropagateKeyboardInput then pcall(b.SetPropagateKeyboardInput, b, false) end
        b:SetScript("OnKeyDown", function(_, k)
            if k == "ESCAPE" then return stop() end
            local combo = L.KeyCombo(k, IsAltKeyDown(), IsControlKeyDown(), IsShiftKeyDown())
            if combo then set(combo) end
        end)
    end)
    b:SetScript("OnHide", function() if listening then stop() end end)
    clear:SetScript("OnClick", function() set("") end)
    row.Sync = show
    row.SetControlEnabled = function(_, on) b:SetEnabled(on); clear:SetEnabled(on) end
    row.keyButton, row.clearButton = b, clear
    return row
end

---------------------------------------------------------------------------
-- Вкладка «Приёмы»: карточки приёмов с выбором
---------------------------------------------------------------------------
local function SpellIcon(ids, fallback)
    local id = U.FindKnownSpell(ids)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, id)
        if ok and tex then return tex end
    end
    return fallback or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Значок предмета (зелье сэйва); nil — нет предмета или значка.
local function ItemIcon(id)
    if not (type(id) == "number" and id > 0) then return nil end
    local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if not getIcon then return nil end
    local ok, tex = pcall(getIcon, id)
    if ok and tex then return tex end
    return nil
end

-- Имя приёма из игры — только если язык аддона совпадает с языком клиента: игра отдаёт имена на языке
-- клиента, и на русском клиенте с английским аддоном они были бы русскими. Иначе — своё имя из словаря.
local function GameSpellName(ids)
    local client = GetLocale and GetLocale() or "enUS"
    if Loc.lang == Loc.ForClient(client) then return U.SpellName(ids) end
    return nil
end

local function SkillCard(page, skill)
    local card = CreateFrame("Frame", nil, page.frame)
    card:SetHeight(62)
    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.05)
    local hover = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.05)
    hover:Hide()

    local cb = NewCheckbox(card)
    cb:SetPoint("LEFT", 8, 0)

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(40, 40)
    icon:SetPoint("LEFT", cb, "RIGHT", 8, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Название и описание — от верха карточки; описание переносится на столько строк, сколько нужно,
    -- а карточка растёт под него (CardFit).
    local textX = 8 + (cb:GetWidth() or 26) + 8 + 40 + 10
    local name = card:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    name:SetPoint("TOPLEFT", card, "TOPLEFT", textX, -10)
    name:SetJustifyH("LEFT")
    local function SetName() name:SetText((skill.gameName and GameSpellName(skill.ids)) or T(skill.name)) end
    SetName()
    Loc:OnChange(SetName)
    -- 1.6.0: приём не выучен — карточка серая с пометкой, но включить его можно
    local unknown = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    unknown:SetPoint("LEFT", name, "RIGHT", 8, 0)
    Loc:Bind(unknown, "Не изучен")

    local note = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    note:SetJustifyH("LEFT")
    note:SetJustifyV("TOP")
    if note.SetWordWrap then note:SetWordWrap(true) end
    if note.SetMaxLines then note:SetMaxLines(0) end
    note:SetWidth(PAGE_W - 8 - 8 - textX - 124)
    Loc:Bind(note, skill.note)

    local btn = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
    btn:SetSize(104, 24)
    btn:SetPoint("RIGHT", -10, 0)
    Loc:Bind(btn, "Настроить")
    btn:SetScript("OnClick", function() Options:SelectTab(L.TabForSkill(skill.key)) end)

    cb:SetScript("OnClick", function(b)
        local on = b:GetChecked() and true or false
        UISound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
        ns.db[skill.enabledKey] = on
        OnChanged()
    end)
    -- Щелчок по карточке тоже переключает приём.
    card:EnableMouse(true)
    card:SetScript("OnMouseUp", function() cb:Click() end)
    card:SetScript("OnEnter", function() hover:Show() end)
    card:SetScript("OnLeave", function() hover:Hide() end)

    card.Sync = function()
        local on = ns.db[skill.enabledKey] and true or false
        local known = skill.item and true or false -- 2.0.0: зелье (2.15.0: и камень здоровья) «изучать» не нужно
        for _, id in ipairs(skill.ids or {}) do if U.IsKnown(id) then known = true break end end
        cb:SetChecked(on)
        btn:SetEnabled(on)
        if skill.item then
            icon:SetTexture(U.SaveItemIcon(skill))
        else
            icon:SetTexture(SpellIcon(skill.ids, skill.icon))
        end
        icon:SetDesaturated(not (on and known))
        if on and known then name:SetTextColor(1, 0.82, 0) else name:SetTextColor(0.5, 0.5, 0.5) end
        unknown:SetShown(not known)
        card.Fit()
    end
    rows[#rows + 1] = card
    local block = page:Add(card, 70, { x = EDGE, inset = EDGE })
    -- Высота карточки по тексту (после смены языка — заново).
    card.Fit = function()
        local nameH = name:GetStringHeight() or 18
        local noteH = note:GetStringHeight() or 13
        local h = math.max(62, math.ceil(10 + nameH + 4 + noteH + 10))
        if h ~= card:GetHeight() then card:SetHeight(h) end
        if block.h ~= h + 8 then
            block.h = h + 8
            page:Relayout()
        end
    end
end

---------------------------------------------------------------------------
-- «Расположение»: список элементов сверху вниз, как на экране.
-- Полоска здоровья врага — неподвижный разделитель: что выше неё — над ней, что ниже — под ней.
---------------------------------------------------------------------------
local ITEM_H = 28

-- Стрелки — те же текстуры, что у родных кнопок прокрутки.
local function NewArrow(parent, up)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 16)
    local path = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. (up and "Up" or "Down") .. "Button-"
    b:SetNormalTexture(path .. "Up")
    b:SetPushedTexture(path .. "Down")
    b:SetDisabledTexture(path .. "Disabled")
    b:SetHighlightTexture(path .. "Highlight", "ADD")
    return b
end

local function SimpleTooltip(owner, text)
    owner:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(T(text), 1, 1, 1)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", HideTooltip)
end

local LINE_COLOR_TIP = "Цвет горящей засечки. Пока не горит — вдвое темнее."
local BUTTON_KEY_TIP = "Кнопка видна, только когда индикаторы показали клавишей («Общее» → «Основное») или /tl toggle. Меняется и в бою." -- 2.6.0
local BUTTON_SHIFT_TIP = "0 — по середине выбранной полосы. Меняется только вне боя."
-- 0.23: зелья в сумках (класс 0, подкласс 1) для кнопки у полосы здоровья; выбранное — всегда в списке.
local function PotionChoices()
    local list, seen = { { key = 0, name = "Лучшее из сумок" } }, { [0] = true } -- 2.15.0 (Choice переводит названия сам)
    local function add(id)
        if seen[id] then return end
        seen[id] = true
        local name = U.ItemLabel(id)
        list[#list + 1] = { key = id, name = name }
    end
    local Cn = C_Container
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if Cn and Cn.GetContainerNumSlots and Cn.GetContainerItemID and info then
        for bag = 0, 4 do
            local okN, n = pcall(Cn.GetContainerNumSlots, bag)
            if okN and type(n) == "number" then
                for slot = 1, n do
                    local okI, id = pcall(Cn.GetContainerItemID, bag, slot)
                    if okI and type(id) == "number" then
                        local ok, _, _, _, _, _, classID, subClassID = pcall(info, id)
                        if ok and L.IsPotionClass(classID, subClassID) then add(id) end
                    end
                end
            end
        end
    end
    local cur = ns.db and ns.db.potionItem
    if type(cur) == "number" and cur > 0 then add(cur) end
    if #list == 0 then list[1] = { key = 0, name = "Нет зелий в сумках" } end
    return list
end

local PLATE_TIP = "Только у цели. Вкл — по списку «Расположение», выкл — как ставит игра."

local function LayoutEditor(page)
    local list = CreateFrame("Frame", nil, page.frame)
    list:SetHeight(#L.DefaultLayout() * ITEM_H)
    page:Add(list, #L.DefaultLayout() * ITEM_H + 4, { x = EDGE, inset = EDGE })

    local items, drag = {}, nil
    local editor = {}

    local function Commit(layout)
        ns.db.layout = layout
        OnChanged()
    end

    -- Ставит строки по местам списка (перетаскиваемую — под курсор).
    local function Place()
        for i, key in ipairs(ns.db.layout) do
            local it = items[key]
            it.index = i
            if not (drag and drag.key == key) then
                it:ClearAllPoints()
                it:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * ITEM_H)
                it:SetPoint("RIGHT", list, "RIGHT")
            end
        end
    end

    local function CursorY()
        local _, y = GetCursorPosition()
        return (list:GetTop() or 0) - y / list:GetEffectiveScale()
    end

    local function StopDrag()
        if not drag then return end
        local it = items[drag.key]
        drag = nil
        it:SetScript("OnUpdate", nil)
        it:SetFrameLevel(list:GetFrameLevel() + 1)
        it.lift:Hide()
        Place()
    end

    local function NewItem(key)
        local info = L.LAYOUT_ITEMS[key]
        local it = CreateFrame("Frame", nil, list)
        it:SetHeight(ITEM_H - 2)
        it:SetFrameLevel(list:GetFrameLevel() + 1)
        it.key = key
        items[key] = it

        if key == "enemy" then
            -- Разделитель: выглядит как сама полоска здоровья врага.
            local bar = U.NewBar(it, { 0.8, 0.1, 0.1 })
            bar:SetValue(1)
            bar:SetPoint("LEFT", 34, 0)
            bar:SetPoint("RIGHT", -52, 0)
            bar:SetHeight(14)
            local name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            name:SetPoint("CENTER")
            Loc:Bind(name, info.name)
            it:EnableMouse(true)
            SimpleTooltip(it, "Полоса врага стоит на месте. Ставьте остальное выше или ниже неё.")
            return it
        end

        local bg = it:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.05)
        local hover = it:CreateTexture(nil, "BACKGROUND", nil, 1)
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.06)
        hover:Hide()
        it.lift = it:CreateTexture(nil, "BORDER")
        it.lift:SetAllPoints()
        it.lift:SetColorTexture(1, 0.82, 0, 0.18)
        it.lift:Hide()

        -- «Ручка» из шести точек: за неё (и за всю строку) можно тянуть.
        it.grip = {}
        for col = 0, 1 do
            for line = 0, 2 do
                local dot = it:CreateTexture(nil, "ARTWORK")
                dot:SetSize(3, 3)
                dot:SetColorTexture(0.8, 0.8, 0.8, 0.9)
                dot:SetPoint("LEFT", it, "LEFT", LABEL_X - EDGE + col * 5, (1 - line) * 5) -- ручка — в столбце подписей
                it.grip[#it.grip + 1] = dot
            end
        end

        local cb = NewCheckbox(it)
        cb:SetPoint("LEFT", LABEL_X - EDGE + 18, 0)
        cb:SetScript("OnClick", function(b)
            local on = b:GetChecked() and true or false
            UISound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
            ns.db[info.show] = on
            OnChanged()
        end)
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if info.plate then
                -- кастбар и имя врага рисует игра: галочка решает, ставит ли их аддон
                GameTooltip:SetText(T("Ставить по списку"), 1, 1, 1)
                GameTooltip:AddLine(T(PLATE_TIP), nil, nil, nil, true)
            else
                GameTooltip:SetText(T("Показывать"), 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        it.cb = cb

        it.name = it:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        it.name:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        Loc:Bind(it.name, info.name)

        it.down = NewArrow(it, false)
        it.down:SetPoint("RIGHT", -10, 0)
        it.up = NewArrow(it, true)
        it.up:SetPoint("RIGHT", it.down, "LEFT", -4, 0)
        SimpleTooltip(it.up, "Выше")
        SimpleTooltip(it.down, "Ниже")
        it.up:SetScript("OnClick", function()
            UISound("U_CHAT_SCROLL_BUTTON")
            Commit(L.StepLayoutItem(ns.db.layout, key, -1))
        end)
        it.down:SetScript("OnClick", function()
            UISound("U_CHAT_SCROLL_BUTTON")
            Commit(L.StepLayoutItem(ns.db.layout, key, 1))
        end)

        it:EnableMouse(true)
        it:RegisterForDrag("LeftButton")
        it:SetScript("OnEnter", function() hover:Show() end)
        it:SetScript("OnLeave", function() hover:Hide() end)
        it:SetScript("OnDragStart", function()
            drag = { key = key, grab = CursorY() - (it.index - 1) * ITEM_H }
            it:SetFrameLevel(list:GetFrameLevel() + 10)
            it.lift:Show()
            UISound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            it:SetScript("OnUpdate", function()
                if not drag then return end
                local maxTop = (#ns.db.layout - 1) * ITEM_H
                local top = math.max(0, math.min(maxTop, CursorY() - drag.grab))
                it:ClearAllPoints()
                it:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -top)
                it:SetPoint("RIGHT", list, "RIGHT")
                -- Место в списке — по центру строки; меняем порядок сразу, предпросмотр тоже.
                local index = math.floor(top / ITEM_H + 0.5) + 1
                if index ~= it.index then Commit(L.MoveLayoutItem(ns.db.layout, key, index)) end
            end)
        end)
        it:SetScript("OnDragStop", function()
            StopDrag()
            UISound("IG_MAINMENU_OPTION_CHECKBOX_OFF")
        end)
        it:SetScript("OnHide", StopDrag)
        return it
    end

    for _, key in ipairs(L.DefaultLayout()) do NewItem(key) end

    editor.Sync = function()
        local db = ns.db
        if not L.ValidLayout(db.layout) then db.layout = L.DefaultLayout() end
        Place()
        local last = #db.layout
        for key, it in pairs(items) do
            if it.cb then
                local on = db[L.LAYOUT_ITEMS[key].show] and true or false
                it.cb:SetChecked(on)
                local c = on and 1 or 0.5
                it.name:SetTextColor(c, c, c)
                for _, dot in ipairs(it.grip) do dot:SetAlpha(on and 1 or 0.5) end
                it.up:SetEnabled(it.index > 1)
                it.down:SetEnabled(it.index < last)
            end
        end
    end
    editor.items, editor.StopDrag = items, StopDrag -- для проверок
    rows[#rows + 1] = editor
    Options.layoutEditor = editor
    return editor
end

---------------------------------------------------------------------------
-- Содержимое вкладок
---------------------------------------------------------------------------
-- Раздел «Сигнальный оверлей» (до 1.1.0 — «Подсветка (как в ретейле)») на вкладке приёма или комбо-поинтов.
-- extra(p, d) — свои строки раздела сразу после «Только в бою».
local function OverlaySection(p, key, deps, extra)
    local k = key .. "Overlay"
    local d = { k }
    for _, dep in ipairs(deps or {}) do d[#d + 1] = dep end
    p:Header("Сигнальный оверлей")
    overlaySections[key] = { page = p, section = p.section }
    p:Check(k, "Показывать оверлей", { deps = deps,
        tooltip = "Картинка вокруг центра экрана, как у срабатываний в ретейле. Горит, пока условие выполнено." })
    p:Check(k .. "Combat", "Только в бою", { deps = d })
    if extra then extra(p, d) end
    p:Choice(k .. "Tex", "Картинка", L.OVERLAY_TEXTURES, { deps = d,
        groups = L.OVERLAY_CLASSES, groupField = "class",
        onHover = function(texKey) if ns.Overlay then ns.Overlay:Preview(key, texKey) end end,
        onHoverEnd = function() if ns.Overlay then ns.Overlay:StopPreview(key) end end,
        tooltip = "Картинки подсветок из игры, по классам. Наведите на название — она покажется на экране." })
    p:Choice(k .. "Pos", "Положение", L.OVERLAY_POSITIONS, { deps = d })
    p:Slider(k .. "Size", "Размер", { suffix = "%", deps = d })
    p:Slider(k .. "Alpha", "Видимость", { suffix = "%", deps = d })
    p:Check(k .. "Sound", "Родной звук оверлея", { deps = d,
        tooltip = "Звук оверлея из ретейла. Заменяет звуковой сигнал засечки." })
end

-- 1.13.0 (вместо галочки «Тест»): оверлей приёма горит на экране, пока на его вкладке раскрыт раздел
-- «Сигнальный оверлей»; раздел свёрнут, другая вкладка или окно закрыто (closing) — гаснет.
function Options:SyncOverlayPins(closing)
    if not ns.Overlay then return end
    local open = not closing and window and window:IsShown() and ns.db and ns.db.lastTab
    for key, sec in pairs(overlaySections) do
        local s = sec.section
        local on = open == sec.page.index
            and (not s.collapsible or SpoilerOpen(s.id, s.defaultOpen))
        ns.Overlay:Pin(key, on and true or false)
    end
end
Options.overlaySections = overlaySections -- для проверок

-- 1.1.0: вкладка приёма по единой схеме — засечка (со свечением и звуком), цвет полосы, кнопка, оверлей.
-- c: marker — описание засечки; glow / sound / soundId — ключи свечения и звука (у Коварного удара — energy…);
-- glowLabel / soundLabel — подписи галочек; tint — подсказка к цвету полосы; button — подсказка к кнопке;
-- condition(p, deps) — свои строки условия засечки (Потрошение: число поинтов); overlay(p, d) — свои строки оверлея.
-- 1.7.0: галочка у приёмов из незаметности
local STEALTH_ONLY_TIP = "Засечка, цвет полосы, кнопка и оверлей — только в незаметности. Без галочки приём виден всегда, остальные условия остаются."
local STEALTH_ONLY_BUTTON_TIP = "Кнопка и оверлей — только в незаметности. Без галочки — всегда."

local ButtonSection -- ниже
-- 1.0.0: у добивающих число поинтов засечки и кнопки — раздельно
local MARKER_COMBO_TIP = "С этого числа поинтов засечка видна. Цвет полосы — тоже."
local BUTTON_COMBO_TIP = "С этого числа поинтов кнопка активна. Отдельно от засечки."

-- 1.1.0: «Только если не действует» — у приёмов из L.AURA_SKILLS (Мясорубка, Рваная рана, Ослабление доспеха, Гаррота)
-- Раздел засечки: <key>AuraOnly — засечка и сигналы; раздел «Кнопка»: <key>ButtonAuraOnly — только кнопка.
local AURA_TIPS = {
    player = "Пока бафф висит, засечка скрыта, сигналы молчат.",
    target = "Пока дебафф висит на цели, засечка скрыта, сигналы молчат.",
}
local AURA_BUTTON_TIPS = {
    player = "Пока бафф висит, кнопки нет.",
    target = "Пока дебафф висит на цели, кнопки нет.",
}
local AURA_REMIND_TIP = "За столько секунд до конца всё вернётся. 0 — когда спадёт."
local function AuraRows(p, key, prefix, deps)
    local a = L.FindAuraSkill(key)
    if not a then return end
    local ak = key .. prefix .. "AuraOnly"
    local tips = prefix == "" and AURA_TIPS or AURA_BUTTON_TIPS
    local d = {}
    for _, k in ipairs(deps or {}) do d[#d + 1] = k end
    p:Check(ak, a.unit == "player" and "Только если бафф не действует" or "Только если дебаффа нет на цели",
        { deps = deps, tooltip = tips[a.unit] })
    d[#d + 1] = ak
    p:Slider(key .. prefix .. "AuraRemind", "Напомнить до конца, секунд", { deps = d, tooltip = AURA_REMIND_TIP })
end

local function SkillPage(p, key, c)
    local mk = key .. "Marker"
    local md = { mk }
    p:Header("Засечка на шкале энергии")
    if c.first then c.first(p) end
    p:Note(c.marker, 2)
    if c.condition then c.condition(p) end
    p:Check(mk, "Показывать засечку")
    AuraRows(p, key, "") -- 1.1.0: засечка и сигналы — и без засечки (свечение, полоса, оверлей, звук)
    p:Choice(key .. "MarkerStyle", "Вид засечки", L.MARKER_STYLES, { deps = md })
    p:Color(key .. "LineColor", "Цвет засечки", { deps = md, tooltip = LINE_COLOR_TIP })
    p:SubHeader("Свечение")
    p:Check(c.glow, c.glowLabel, { deps = md })
    local gd = { mk, c.glow }
    p:Color(key .. "GlowColor", "Цвет свечения", { deps = gd })
    p:Slider(key .. "GlowBright", "Яркость свечения", { suffix = "%", deps = gd })
    p:Slider(key .. "GlowWidth", "Толщина свечения", { deps = gd })
    p:SubHeader("Звуковой сигнал")
    p:Check(c.sound, c.soundLabel, { deps = md, tooltip = c.soundTip })
    p:Sound(c.soundId, "Какой звук", { deps = { mk, c.sound } })

    p:Header("Цвет полосы энергии при срабатывании")
    p:Check(key .. "BarTint", "Перекрашивать полосу энергии", { tooltip = c.tint })
    p:Color(key .. "BarColor", "Цвет полосы", { deps = { key .. "BarTint" } })

    ButtonSection(p, key, c)
    OverlaySection(p, key, nil, c.overlay)
end

-- Раздел «Кнопка» страницы приёма. c.buttonNote — пояснение в начале, c.buttonFirst(p) — что поставить перед ним.
function ButtonSection(p, key, c)
    local bk = key .. "Button"
    local bd = { bk }
    p:Header("Кнопка")
    if c.buttonFirst then c.buttonFirst(p) end
    if c.buttonNote then p:Note(c.buttonNote, 2) end
    p:Check(bk, "Показывать кнопку", { tooltip = c.button })
    if L.IS_FINISHER[key] then -- 1.0.0: своё число поинтов у кнопки добивающего
        p:Slider(bk .. "MinCombo", "С какого числа комбо-поинтов", { deps = bd, tooltip = BUTTON_COMBO_TIP })
    end
    AuraRows(p, key, "Button", bd) -- 1.0.0: кнопки нет, пока бафф / дебафф висит
    p:Choice(bk .. "Show", "Когда видна", L.BUTTON_SHOW, { deps = bd,
        tooltip = c.showTip or "Серая — засечка видна, но ещё не горит." })
    p:Choice(bk .. "Bar", "Рядом с полосой", L.BUTTON_BARS, { deps = bd,
        tooltip = "Сдвиги — от середины этой полосы. Нет полосы на экране — нет и кнопки." })
    p:Slider(bk .. "Size", "Размер кнопки", { deps = bd })
    p:Slider(bk .. "X", "Сдвиг по горизонтали", { deps = bd, tooltip = BUTTON_SHIFT_TIP })
    p:Slider(bk .. "Y", "Сдвиг по вертикали", { deps = bd, tooltip = BUTTON_SHIFT_TIP })
    p:Check(bk .. "OnKey", "Отображать по нажатию клавиши", { deps = { bk, "toggleKeyEnabled" }, tooltip = BUTTON_KEY_TIP })
    p:Note("Меняется только вне боя. Кнопка видна только у цели. Место кнопки не пропускает клики, даже пустое.", 2)
end

---------------------------------------------------------------------------
-- 0.24: профили — «Сохранить текущий профиль» и список своих профилей
---------------------------------------------------------------------------
-- Подтверждение окном игры; без него (нет StaticPopup) — сразу.
local function Confirm(text, onAccept)
    if not (StaticPopup_Show and StaticPopupDialogs) then return onAccept() end
    local d = StaticPopupDialogs.TARGETLINE_CONFIRM or { timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3 }
    StaticPopupDialogs.TARGETLINE_CONFIRM = d
    d.text = (text:gsub("%%", "%%%%")) -- окно пропускает текст через format: «%» в названии профиля — буквально
    d.button1, d.button2 = YES or T("Да"), NO or T("Нет")
    d.OnAccept = function() onAccept() end
    StaticPopup_Show("TARGETLINE_CONFIRM")
end
Options.Confirm = Confirm -- 0.25.0: окно выбора профиля

-- 2.0.0: вкладка сэйва — условие (порог здоровья), кнопка у выбранной полосы, звук, оверлей.
local SAVE_SOUND_TIP = "Только вне боя: в бою игра скрывает ваше здоровье от аддонов. Оверлей и кнопка работают и в бою."
local function SavePage(p, sv)
    local key, bk = sv.key, sv.key .. "Button"
    local bd = { bk }
    p:Header("Условие")
    p:Note((sv.key == "healthstone" and "Здоровье ниже порога, камень здоровья есть в сумках и не на перезарядке. Берётся самый сильный."
        or sv.item and "Здоровье ниже порога, зелье есть в сумках и не на перезарядке.")
        or "Здоровье ниже порога, приём выучен и не на перезарядке.", 2)
    if sv.itemKey then
        p:Choice(sv.itemKey, "Какое зелье", PotionChoices(), { refresh = PotionChoices,
            tooltip = "«Лучшее из сумок» — самое сильное лечебное зелье, которое есть в сумках и подходит по уровню. Кнопка показывает, сколько их осталось." })
    end
    p:Slider(bk .. "Health", "Здоровье ниже", { suffix = "%",
        tooltip = "Кнопка, оверлей и звук — только когда здоровья меньше. 100% — всегда." })

    p:Header("Кнопка")
    p:Check(bk, "Показывать кнопку", { tooltip = (sv.key == "healthstone"
        and "Кнопка у выбранной полосы. Клик — использовать камень здоровья. Серая — камня нет или перезарядка.")
        or (sv.item and "Кнопка у выбранной полосы. Клик — выпить зелье. Серая — зелий нет или перезарядка.")
        or "Кнопка у выбранной полосы. Клик — приём. Серая — на перезарядке." })
    p:Choice(bk .. "Bar", "Рядом с полосой", L.BUTTON_BARS, { deps = bd,
        tooltip = "Сдвиги — от середины этой полосы. Нет полосы на экране — нет и кнопки." })
    p:Slider(bk .. "Size", "Размер кнопки", { deps = bd })
    p:Slider(bk .. "X", "Сдвиг по горизонтали", { deps = bd, tooltip = BUTTON_SHIFT_TIP })
    p:Slider(bk .. "Y", "Сдвиг по вертикали", { deps = bd, tooltip = BUTTON_SHIFT_TIP })
    p:Check(bk .. "OnKey", "Отображать по нажатию клавиши", { deps = { bk, "toggleKeyEnabled" }, tooltip = BUTTON_KEY_TIP })
    p:Note("Меняется только вне боя. Кнопка видна только у цели. Место кнопки не пропускает клики, даже пустое.", 2)

    p:Header("Звуковой сигнал")
    p:Check(key .. "Sound", "Звук, когда здоровье опускается ниже порога", { tooltip = SAVE_SOUND_TIP })
    p:Sound(key .. "SoundId", "Какой звук", { deps = { key .. "Sound" } })

    OverlaySection(p, key)
end

local function ProfilesSection(p)
    p:Header("Профили")

    local list -- ниже
    -- true — сохранено или ждёт ответа «Заменить?»; false — пустое название (окно ввода не закрывать).
    local function Save(text)
        local name = L.ProfileName(text)
        if not name then
            ns.Print(T("введите название профиля."))
            return false
        end
        local own = ns.db.profiles
        local function DoSave()
            own[name] = { time = date and date("%Y-%m-%d %H:%M") or "", data = L.MakeProfile(ns.db) }
            ns.Print(string.format(T("профиль «%s» сохранён."), name))
            list:Sync()
        end
        if own[name] then
            Confirm(string.format(T("Профиль «%s» уже есть. Заменить?"), name), DoSave)
        else
            DoSave()
        end
        return true
    end
    Options.SaveProfile = Save

    -- 0.25.1: «Сохранить текущий профиль» — окно игры с полем для названия, «ОК» и «Отмена».
    local function EditBoxOf(dialog)
        if not dialog then return nil end
        if dialog.GetEditBox then return dialog:GetEditBox() end
        return dialog.EditBox or dialog.editBox
    end
    local function OkButtonOf(dialog)
        if not dialog then return nil end
        if dialog.GetButton1 then return dialog:GetButton1() end
        return dialog.button1 or dialog.Button1
    end
    local function UpdateOk(eb)
        local ok = OkButtonOf(eb and eb:GetParent())
        if ok and ok.SetEnabled then ok:SetEnabled(L.ProfileName(eb:GetText()) ~= nil) end
    end
    local function AskName()
        if not (StaticPopup_Show and StaticPopupDialogs) then return end
        StaticPopupDialogs.TARGETLINE_SAVE_PROFILE = {
            text = T("Название профиля:"),
            button1 = OKAY or "OK", button2 = CANCEL or T("Отмена"),
            hasEditBox = 1, maxLetters = L.PROFILE_NAME_MAX,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            OnShow = function(dialog)
                local eb = EditBoxOf(dialog)
                if eb then
                    eb:SetText("")
                    eb:SetFocus()
                    UpdateOk(eb)
                end
            end,
            OnAccept = function(dialog)
                local eb = EditBoxOf(dialog)
                if not Save(eb and eb:GetText() or "") then return true end -- true — окно не закрывать
            end,
            EditBoxOnEnterPressed = function(eb)
                if Save(eb:GetText()) then eb:GetParent():Hide() end
            end,
            EditBoxOnEscapePressed = function(eb) eb:GetParent():Hide() end,
            EditBoxOnTextChanged = function(eb) UpdateOk(eb) end,
        }
        StaticPopup_Show("TARGETLINE_SAVE_PROFILE")
    end
    Options.AskProfileName = AskName
    -- 0.25.0: «Выбрать готовый профиль…» — то же окно, что при первом запуске (встроенные профили с картинками).
    -- 2.0.1: обе кнопки в одной строке (просьба пользователя).
    p:ButtonRow({
        { "Выбрать готовый профиль…", function() if ns.Presets then ns.Presets:Show(false) end end },
        { "Сохранить текущий профиль", AskName },
    }, 220)

    -- Список своих профилей (встроенные — в окне «Выбрать готовый профиль…»): название, «Загрузить», «Удалить».
    local f = CreateFrame("Frame", nil, p.frame)
    f:SetHeight(ROW_H)
    local block = p:Add(f, ROW_H, { inset = 0 })
    local lines = {}
    local empty = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", LABEL_X, -(ROW_H - 12) / 2)
    empty:SetTextColor(0.6, 0.6, 0.6)

    local function Load(name, title)
        local data = L.FindProfile(ns.db.profiles, nil, name)
        if not data then return end
        title = title or name
        Confirm(string.format(T("Загрузить профиль «%s»? Текущие настройки заменятся."), title), function()
            L.ApplyProfile(ns.db, data)
            if ns.HUD and ns.HUD.SetKeyShown then ns.HUD:SetKeyShown(true) end -- 2.10.1: сразу виден
            OnChanged()
            ns.Print(string.format(T("профиль «%s» загружен."), title))
        end)
    end
    local function Delete(name)
        Confirm(string.format(T("Удалить профиль «%s»?"), name), function()
            ns.db.profiles[name] = nil
            list:Sync()
        end)
    end

    local function Line(i)
        local line = lines[i]
        if line then return line end
        line = CreateFrame("Frame", nil, f)
        line:SetHeight(ROW_H)
        line:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        line:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        line.name = line:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        line.name:SetPoint("LEFT", LABEL_X, 0)
        line.name:SetWidth(CONTROL_X - LABEL_X - 12)
        line.name:SetJustifyH("LEFT")
        if line.name.SetWordWrap then line.name:SetWordWrap(false) end
        line.load = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
        line.load:SetSize(110, 22)
        line.load:SetPoint("LEFT", line, "LEFT", CONTROL_X, 0)
        line.load:SetScript("OnClick", function() Load(line.profile, line.title) end)
        line.del = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
        line.del:SetSize(CONTROL_W - 110 - 6, 22)
        line.del:SetPoint("LEFT", line.load, "RIGHT", 6, 0)
        line.del:SetScript("OnClick", function() Delete(line.profile) end)
        lines[i] = line
        return line
    end

    list = { block = block, lines = lines }
    function list:Sync()
        local entries = L.ProfileList(ns.db.profiles, nil, Loc.lang)
        for i, e in ipairs(entries) do
            local line = Line(i)
            line.profile, line.title = e.name, e.title
            line.name:SetText(e.title)
            line.load:SetText(T("Загрузить"))
            line.del:SetText(T("Удалить"))
            line:Show()
        end
        for i = #entries + 1, #lines do lines[i]:Hide() end
        empty:SetText(T("Сохранённых профилей пока нет."))
        empty:SetShown(#entries == 0)
        local h = math.max(1, #entries) * ROW_H
        if block.h ~= h then
            block.h = h
            f:SetHeight(h)
            p:Relayout()
        end
    end
    list.entries = function() return L.ProfileList(ns.db.profiles, nil, Loc.lang) end
    rows[#rows + 1] = list
    Loc:OnChange(function() list:Sync() end)
    Options.profileList = list
end

-- 1.12.0: внизу страницы приёма — «Отключить»: то же, что снять галочку на «Приёмах», и переход туда.
-- 2.0.0: у сэйвов — на «Сэйвы» (backTab).
-- Блок вне разделов (free) — виден, даже если последний раздел свёрнут.
local function DisableSkillButton(p, skill, backTab)
    local f = CreateFrame("Frame", nil, p.frame)
    f:SetSize(LABEL_X + 160, ROW_H)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(160, 24)
    b:SetPoint("LEFT", LABEL_X, 0)
    Loc:Bind(b, "Отключить")
    b:SetScript("OnClick", function()
        UISound("IG_MAINMENU_OPTION_CHECKBOX_OFF")
        ns.db[skill.enabledKey] = false
        OnChanged()
        Options:SelectTab(backTab or L.SKILLS_TAB)
    end)
    p:Add(f, ROW_H, { free = true, gap = SECTION_GAP })
    return b
end

local function BuildPages()
    local p = NewPage(L.TabIndex("general")) -- Общее
    p:Header("Основное", { open = true })
    p:Choice("language", "Язык / Language", Loc.LANGUAGES)
    p:Check("enabled", "Включить аддон")
    p:Check("minimapHide", "Кнопка у миникарты", { invert = true,
        tooltip = "Без кнопки окно открывается командой /tl." })
    -- 2.5.0 / 2.6.0: клавиша показа индикаторов и кнопок с галочкой «Отображать по нажатию клавиши»
    p:Check("toggleKeyEnabled", "Переключать отображение индикаторов по нажатию клавиши", {
        tooltip = "Клавиша показывает и прячет индикаторы и кнопки с галочкой «Отображать по нажатию клавиши». Без этой галочки они видны как обычно." })
    p:KeyBind("toggleKey", "Клавиша показа индикаторов", { deps = { "toggleKeyEnabled" },
        tooltip = "Щелчок — назначить (можно с Shift, Ctrl, Alt), Esc — отмена. То же — команда /tl toggle." })
    p:Header("Расположение")
    p:Note("Перетаскивайте строки или двигайте стрелками.")
    LayoutEditor(p)
    p:Button("По умолчанию", 140, function()
        ns.db.layout = L.DefaultLayout()
        OnChanged()
    end)
    ProfilesSection(p)
    p:EndSection()
    p:Space(SECTION_GAP)
    p:Button("Сбросить все настройки", 200, function()
        if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.TARGETLINE_RESET then
            local dlg = StaticPopupDialogs.TARGETLINE_RESET
            dlg.text = T(RESET_QUESTION)
            dlg.button1, dlg.button2 = YES or T("Да"), NO or T("Нет")
            StaticPopup_Show("TARGETLINE_RESET")
        else
            Options:Reset()
        end
    end)
    p:Note("/tl — это окно,  /tl on / off — включить / выключить,  /tl presets — готовые профили")

    local COMBAT_TIP = "Вне боя этот элемент скрыт, остальные сдвигаются на его место."
    local SHIFT_X_TIP = "0 — по центру полосы. Меняется только вне боя."
    local SHIFT_Y_TIP = "0 — по центру полосы. Меняется только вне боя."
    local OFFSET_TIP = "Расстояние до соседа со стороны полосы врага. Меньше нуля — элементы налезут друг на друга."
    local HOVER_TIP = "Видно, только пока указатель мыши над индикаторами над целью или над её полоской здоровья. Место остаётся."
    local BORDER_TIP = "Вид рамки вокруг полосы. «Одноцветная» — простая линия: цвет, толщина и фон настраиваются ниже."
    -- 2.17.0: рамка полосы — стиль; цвет, толщина и фон — только у «Одноцветной»
    local function FrameRows(prefix, show)
        local mono = function(db) return db[prefix .. "BorderStyle"] == "mono" end
        p:Choice(prefix .. "BorderStyle", "Рамка", L.BAR_FRAME_STYLES, { deps = { show }, tooltip = BORDER_TIP })
        p:Color(prefix .. "BorderColor", "Цвет рамки", { deps = { show, mono } })
        p:Slider(prefix .. "BorderSize", "Толщина рамки", { suffix = " px", deps = { show, mono } })
        p:Choice(prefix .. "BorderBg", "Фон", L.BAR_FRAME_BGS, { deps = { show, mono } })
    end
    local KEY_TIP = "Индикатор виден, только когда его показали клавишей («Общее» → «Основное») или /tl toggle. Вместе с «Только при наведении» — виден и при наведении."
    p = NewPage(L.TabIndex("energy")) -- Полосы
    p:Header("Полоса энергии")
    p:Check("showEnergy", "Показывать полосу энергии")
    p:Check("energyCombatOnly", "Только в бою", { deps = { "showEnergy" }, tooltip = COMBAT_TIP })
    p:Slider("energyHeight", "Высота полосы", { deps = { "showEnergy" } })
    p:Check("energyOnHover", "Только при наведении", { deps = { "showEnergy" }, tooltip = HOVER_TIP })
    p:Check("energyOnKey", "Отображать по нажатию клавиши", { deps = { "showEnergy", "toggleKeyEnabled" }, tooltip = KEY_TIP })
    FrameRows("energy", "showEnergy")
    p:Slider("energyOffset", "Отступ", { deps = { "showEnergy" }, tooltip = OFFSET_TIP })
    p:Choice("energyText", "Текст", L.HEALTH_TEXTS, { deps = { "showEnergy" } })
    p:Note("Засечки цен приёмов настраиваются на вкладке «Приёмы».", 2)
    p:Header("Ваше здоровье")
    p:Check("showPlayerHealth", "Показывать ваше здоровье", {
        tooltip = "Ваше здоровье рядом с энергией. Ниже 35% полоса краснеет." })
    p:Check("healthCombatOnly", "Только в бою", { deps = { "showPlayerHealth" }, tooltip = COMBAT_TIP })
    p:Slider("playerHealthHeight", "Высота полосы", { deps = { "showPlayerHealth" } })
    p:Check("playerHealthOnHover", "Только при наведении", { deps = { "showPlayerHealth" }, tooltip = HOVER_TIP })
    p:Check("playerHealthOnKey", "Отображать по нажатию клавиши", { deps = { "showPlayerHealth", "toggleKeyEnabled" }, tooltip = KEY_TIP })
    FrameRows("playerHealth", "showPlayerHealth")
    p:Slider("healthOffset", "Отступ", { deps = { "showPlayerHealth" }, tooltip = OFFSET_TIP })
    p:Choice("playerHealthText", "Текст", L.HEALTH_TEXTS, { deps = { "showPlayerHealth" } })
    -- 0.19: части полоски врага из игры — двигает аддон, если включено
    p:Header("Кастбар врага")
    p:Check("moveEnemyCast", "Ставить по списку «Расположение»", { tooltip = PLATE_TIP })
    p:Slider("castOffset", "Отступ", { deps = { "moveEnemyCast" }, tooltip = OFFSET_TIP })
    p:Header("Имя врага")
    p:Check("moveEnemyName", "Ставить по списку «Расположение»", { tooltip = PLATE_TIP })
    p:Slider("nameOffset", "Отступ", { deps = { "moveEnemyName" }, tooltip = OFFSET_TIP })
    p:Choice("nameAlign", "Выравнивание", L.COMBO_ALIGNS, { deps = { "moveEnemyName" } })
    -- 2.1.0: сокращение имени врага
    p:Check("nameShorten", "Сокращать до числа знаков", { deps = { "moveEnemyName" },
        tooltip = "Длинное имя обрезается до заданного числа знаков, в конце ставится многоточие." })
    p:Slider("nameMaxChars", "Число знаков", { deps = { "moveEnemyName", "nameShorten" } })
    p:Check("nameOnHover", "Только при наведении", { deps = { "moveEnemyName" },
        tooltip = "Имя видно, только пока указатель мыши над индикаторами над целью или над её полоской здоровья. Место под имя остаётся." })
    p:Check("nameOnKey", "Отображать по нажатию клавиши", { deps = { "moveEnemyName", "toggleKeyEnabled" }, tooltip = KEY_TIP })
    p:Check("nameFitWidth", "Не шире полос", { deps = { "moveEnemyName" },
        tooltip = "Имя, которое шире полос над целью, обрезается по их ширине, в конце ставится многоточие." })

    p = NewPage(L.TabIndex("combo")) -- Комбо-поинты
    p:Header("Комбо-поинты")
    p:Check("showCombo", "Показывать комбо-поинты")
    p:Check("comboCombatOnly", "Только в бою", { deps = { "showCombo" }, tooltip = COMBAT_TIP })
    p:Check("comboOnHover", "Только при наведении", { deps = { "showCombo" }, tooltip = HOVER_TIP })
    p:Check("comboOnKey", "Отображать по нажатию клавиши", { deps = { "showCombo", "toggleKeyEnabled" }, tooltip = KEY_TIP })
    p:Choice("comboAlign", "Выравнивание", L.COMBO_ALIGNS, { deps = { "showCombo" },
        onSet = function() ns.db.comboX = 0 end })
    p:Slider("comboScale", "Масштаб", { suffix = "%", deps = { "showCombo" } })
    p:Slider("comboX", "Сдвиг влево / вправо", { deps = { "showCombo" },
        tooltip = "Сдвиг от выбранного выравнивания, в пикселях." })
    p:Slider("comboOffset", "Отступ", { deps = { "showCombo" }, tooltip = OFFSET_TIP })
    p:Header("Сигнал на 5 комбо-поинтах")
    p:Check("comboGlow", "Свечение и вспышка")
    p:Check("comboSound", "Звук")
    p:Sound("comboSoundId", "Какой звук", { deps = { "comboSound" } })
    OverlaySection(p, "combo")

    p = NewPage(L.TabIndex("skills")) -- Приёмы
    p:Note("Отметьте приёмы. У каждого справа от окна появится значок с его настройками.", 2)
    -- 1.6.0: разделы по специализациям (пустые не показываются); «Общие» и «Бой» открыты, пока их не свернули
    for _, group in ipairs(L.SKILL_GROUPS) do
        local first = true
        for _, skill in ipairs(L.SKILLS) do
            if skill.group == group.key then
                if first then p:Header(group.name, { defaultOpen = group.open }); first = false end
                SkillCard(p, skill)
            end
        end
    end

    p = NewPage(L.TabIndex("ss")) -- Коварный удар
    SkillPage(p, "ss", {
        marker = "Стоит на цене удара (из игры — с учётом талантов). Горит, когда энергии хватает.",
        glow = "energyGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "energySound", soundId = "energySoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Коварный удар по цели.",
    })

    p = NewPage(L.TabIndex("evis")) -- Потрошение
    SkillPage(p, "evis", {
        marker = "Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда энергии хватает.",
        condition = function(sp)
            sp:Slider("evisMinCombo", "С какого числа комбо-поинтов", {
                tooltip = MARKER_COMBO_TIP })
        end,
        glow = "evisGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "evisSound", soundId = "evisSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Потрошение по цели.",
        overlay = function(sp, d)
            sp:Slider("evisOverlayMinCombo", "С какого числа комбо-поинтов", { deps = d,
                tooltip = "Горит с этого числа комбо-поинтов, если энергии хватает." })
        end,
    })
    p:Header("Урон на полосе здоровья врага")
    p:Check("evisDamage", "Показывать ожидаемый урон", {
        tooltip = "Подсвечивает здоровье, которое снимет Потрошение. Оценка: без брони и крита." })
    p:Check("killGlow", "Красная рамка, если убьёт", { deps = { "evisDamage" },
        tooltip = "Рамка вокруг полосы врага, если Потрошение его добьёт (оценка)." })

    p = NewPage(L.TabIndex("shank")) -- Shank
    SkillPage(p, "shank", {
        marker = "Стоит на «максимум энергии минус прибавка Shank» (15 или 25). Видна, если приём выучен и в левой руке оружие. Горит, когда приём готов и прибавка не уйдёт в потолок.",
        glow = "shankGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "shankSound", soundId = "shankSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Shank по цели.",
    })

    p = NewPage(L.TabIndex("riposte")) -- Riposte
    SkillPage(p, "riposte", {
        marker = "Видна несколько секунд после парирования. Горит, когда приём готов и энергии хватает.",
        glow = "riposteGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "riposteSound", soundId = "riposteSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "После парирования, пока Riposte готов, — даже если энергии мало.",
        button = "Кнопка у выбранной полосы. Клик — Riposte по цели.",
    })

    p = NewPage(L.TabIndex("kick")) -- Kick
    SkillPage(p, "kick", {
        marker = "Видна, пока цель кастует (кроме непрерываемых кастов). Горит, когда Kick готов и энергии хватает.",
        glow = "kickGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "kickSound", soundId = "kickSoundId", soundLabel = "Звук, когда засечка загорается",
        soundTip = "Цель начала каст, а Kick готов и энергии хватает.",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы, пока цель кастует. Клик — Kick по цели.",
        showTip = "«Всегда» у Kick — пока цель кастует. Серая — Kick не готов.",
    })

    -- 1.2.0: Парализующий удар — страница последняя (номера страниц не сдвигаются), значок — перед Kick
    p = NewPage(L.TabIndex("gouge")) -- Парализующий удар
    SkillPage(p, "gouge", {
        marker = "Стоит на цене приёма. Горит, когда приём готов и энергии хватает. Цель должна стоять к вам лицом — это аддон не проверяет.",
        condition = function(sp)
            sp:Choice("gougeShow", "Засечка видна", L.GOUGE_SHOWS, {
                tooltip = "«Пока цель кастует» — как запасное прерывание, когда Kick на перезарядке." })
        end,
        glow = "gougeGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "gougeSound", soundId = "gougeSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Парализующий удар по цели.",
    })

    -- 1.3.0: добивания — страницы в конце (номера не сдвигаются), значки — после Потрошения
    p = NewPage(L.TabIndex("kidney")) -- Удар по почкам
    SkillPage(p, "kidney", {
        marker = "Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда приём готов и энергии хватает.",
        condition = function(sp)
            sp:Slider("kidneyMinCombo", "С какого числа комбо-поинтов", {
                tooltip = MARKER_COMBO_TIP })
        end,
        glow = "kidneyGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "kidneySound", soundId = "kidneySoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Удар по почкам по цели.",
    })

    p = NewPage(L.TabIndex("rupture")) -- Рваная рана
    SkillPage(p, "rupture", {
        marker = "Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда энергии хватает.",
        condition = function(sp)
            sp:Slider("ruptureMinCombo", "С какого числа комбо-поинтов", {
                tooltip = MARKER_COMBO_TIP })
        end,
        glow = "ruptureGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "ruptureSound", soundId = "ruptureSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Рваная рана по цели.",
    })

    -- 1.4.0: Мясорубка и Ослабление доспеха — страницы 15 и 16, значки — после Рваной раны
    p = NewPage(L.TabIndex("snd")) -- Мясорубка
    SkillPage(p, "snd", {
        marker = "Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда энергии хватает.",
        condition = function(sp)
            sp:Slider("sndMinCombo", "С какого числа комбо-поинтов", {
                tooltip = MARKER_COMBO_TIP })
        end,
        glow = "sndGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "sndSound", soundId = "sndSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Мясорубка.",
    })

    p = NewPage(L.TabIndex("expose")) -- Ослабление доспеха
    SkillPage(p, "expose", {
        marker = "Видна с выбранного числа комбо-поинтов. Стоит на цене приёма. Горит, когда энергии хватает.",
        condition = function(sp)
            sp:Slider("exposeMinCombo", "С какого числа комбо-поинтов", {
                tooltip = MARKER_COMBO_TIP })
        end,
        glow = "exposeGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "exposeSound", soundId = "exposeSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Ослабление доспеха по цели.",
    })

    -- 1.5.0: Удар в спину — страница 17, значок — между Коварным ударом и Потрошением
    p = NewPage(L.TabIndex("backstab")) -- Удар в спину
    SkillPage(p, "backstab", {
        marker = "Видна с кинжалом в правой руке. Стоит на цене удара. Горит, когда энергии хватает. Аддон не проверяет стоите ли вы за спиной цели.",
        glow = "backstabGlow", glowLabel = "Свечение, когда засечка горит",
        sound = "backstabSound", soundId = "backstabSoundId", soundLabel = "Звук, когда засечка загорается",
        tint = "Пока засечка горит.",
        button = "Кнопка у выбранной полосы. Клик — Удар в спину по цели.",
    })

    -- 1.7.0: приёмы из L.SPEC_SKILLS — страницы в конце, по одной на приём
    for _, sk in ipairs(L.SPEC_SKILLS) do
        local key = sk.key
        p = NewPage(L.TabIndex(key))
        local stealthCheck = sk.stealth and function(sp)
            sp:Check(key .. "StealthOnly", "Показывать только в незаметности", { tooltip = STEALTH_ONLY_TIP })
        end or nil
        if sk.buttonOnly then -- 1.8.0: без засечки и цвета полосы; галочка незаметности — в «Кнопке» (Умысел)
            local buttonStealth = sk.stealth and function(sp)
                sp:Check(key .. "StealthOnly", "Показывать только в незаметности", { tooltip = STEALTH_ONLY_BUTTON_TIP })
            end or nil
            ButtonSection(p, key, { button = sk.button, buttonNote = sk.buttonNote, buttonFirst = buttonStealth,
                showTip = "Серая — приём не готов." })
            OverlaySection(p, key)
        else
            SkillPage(p, key, {
                marker = sk.marker, first = stealthCheck,
                condition = sk.minCombo and function(sp) -- 1.10.0: Метка смерти
                    sp:Slider(key .. "MinCombo", "С какого числа комбо-поинтов", {
                        tooltip = MARKER_COMBO_TIP })
                end or nil,
                glow = key .. "Glow", glowLabel = "Свечение, когда засечка горит",
                sound = key .. "Sound", soundId = key .. "SoundId", soundLabel = "Звук, когда засечка загорается",
                tint = "Пока засечка горит.",
                button = sk.button,
            })
        end
    end

    -- 2.0.0: «Сэйвы» — карточки, как на «Приёмах»; у каждого включённого — своя вкладка справа
    p = NewPage(L.TabIndex("saves")) -- Сэйвы
    p:Note("Отметьте сэйвы. Когда здоровье ниже порога и сэйв готов — кнопка, оверлей и звук. У каждого справа от окна появится значок с его настройками.", 2)
    for _, sv in ipairs(L.SAVES) do SkillCard(p, sv) end
    for _, sv in ipairs(L.SAVES) do
        p = NewPage(L.TabIndex(sv.key))
        SavePage(p, sv)
    end

    for _, skill in ipairs(L.SKILLS) do
        local page = pages[L.TabIndex(skill.key)]
        if page then DisableSkillButton(page, skill) end
    end
    for _, sv in ipairs(L.SAVES) do
        local page = pages[L.TabIndex(sv.key)]
        if page then DisableSkillButton(page, sv, L.SAVES_TAB) end
    end

    for _, page in pairs(pages) do page:Finalize() end
end

---------------------------------------------------------------------------
-- Вкладки: разделы внизу окна, приёмы — значками на правом краю
---------------------------------------------------------------------------
-- Ширина вкладок: если все не помещаются под окном, укорачиваются самые длинные
-- (родной шаблон сам подрежет текст и покажет полное название при наведении).
local function FitTabs()
    if tabs[1] and tabs[1].fallback then
        local n = 0
        for _, tab in ipairs(tabs) do if tab:IsShown() then n = n + 1 end end
        local w = math.min(96, math.floor((WIDTH - 16 - 3 * (n - 1)) / math.max(n, 1)))
        for _, tab in ipairs(tabs) do tab:SetWidth(w) end
        return
    end
    if not (PanelTemplates_TabResize and tabs[1]) then return end
    window.maxTabWidth = nil
    local visible, widths = {}, {}
    for _, tab in ipairs(tabs) do
        if tab:IsShown() then
            pcall(PanelTemplates_TabResize, tab, 0)
            visible[#visible + 1] = tab
            widths[#widths + 1] = tab:GetWidth() or 0
        end
    end
    local avail = WIDTH - 16 - 3 * (#visible - 1)
    local cap = L.TabCap(widths, avail)
    if cap then
        window.maxTabWidth = math.floor(cap)
        for _, tab in ipairs(visible) do
            pcall(PanelTemplates_TabResize, tab, 0, nil, nil, window.maxTabWidth)
        end
    end
end

-- Название вкладки: у приёмов из игры — имя заклинания на языке клиента.
local function TabTitle(info)
    return (info.spellIds and GameSpellName(info.spellIds)) or T(info.name)
end

local function LayoutTabs()
    local prev
    for _, tab in ipairs(tabs) do
        local visible = L.TabVisible(L.TABS[tab.page], ns.db)
        tab:SetShown(visible)
        if visible then
            tab:ClearAllPoints()
            if prev then
                tab:SetPoint("TOPLEFT", prev, "TOPRIGHT", 3, 0)
            else
                tab:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 11, 2)
            end
            prev = tab
        end
    end
    FitTabs()

    -- Значки приёмов столбиком на правом краю окна сверху; выключенные приёмы не показываются.
    -- 1.6.0: не влезают по высоте окна — стрелки ▲▼ и колесо мыши (L.SideTabWindow).
    -- 2.0.1: значки сэйвов — отдельно, внизу правого края; столбику приёмов остаётся место над ними.
    local shown, saves = {}, {}
    for _, st in ipairs(sideTabs) do
        local info = L.TABS[st.page]
        if not L.TabVisible(info, ns.db) then
            st:Hide()
        elseif info.save then
            saves[#saves + 1] = st
        else
            shown[#shown + 1] = st
        end
    end
    local function SetSideIcon(st, info)
        local icon = info.icon or L.ICON_FALLBACK
        if info.iconIds then icon = SpellIcon(info.iconIds, icon) end
        if info.iconItemSave then -- 2.0.0: значок предмета сэйва (2.15.0: выбранного или лучшего из сумок)
            icon = U.SaveItemIcon(L.FindSave(info.iconItemSave), icon)
        end
        st.Icon:SetTexture(icon)
    end
    local below
    for i = #saves, 1, -1 do -- снизу вверх: последний сэйв — у нижнего края
        local st = saves[i]
        SetSideIcon(st, L.TABS[st.page])
        st:ClearAllPoints()
        if below then
            st:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, L.SIDE_TABS.gap)
        else
            st:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", 0, L.SIDE_TABS.bottom)
        end
        st:Show()
        below = st
    end
    local plain, scrolled = L.SideTabCaps(HEIGHT - L.SideSavesHeight(#saves))
    local selected
    if sideReveal then
        for pos, st in ipairs(shown) do if st.page == sideReveal then selected = pos end end
        sideReveal = nil
    end
    local first, last, arrows, offset = L.SideTabWindow(#shown, plain, scrolled, sideOffset, selected)
    sideOffset = offset
    local ST = L.SIDE_TABS
    local top = -ST.top
    if sideArrows then
        sideArrows.up:SetShown(arrows)
        sideArrows.down:SetShown(arrows)
        if arrows then
            sideArrows.up:ClearAllPoints()
            sideArrows.up:SetPoint("TOP", window, "TOPRIGHT", ST.size / 2, top)
            sideArrows.up:SetEnabled(first > 1)
            top = top - ST.arrow - ST.gap
        end
    end
    prev = nil
    for pos, st in ipairs(shown) do
        local info = L.TABS[st.page]
        local visible = pos >= first and pos <= last
        st:SetShown(visible)
        if visible then
            SetSideIcon(st, info)
            st:ClearAllPoints()
            if prev then
                st:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -ST.gap)
            else
                st:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, top)
            end
            prev = st
        end
    end
    if sideArrows and arrows and prev then
        sideArrows.down:ClearAllPoints()
        sideArrows.down:SetPoint("TOP", prev, "BOTTOM", 0, -ST.gap)
        sideArrows.down:SetEnabled(last < #shown)
    end
end

-- Прокрутка столбика значков на delta шагов (+1 — вниз).
local function ScrollSideTabs(delta)
    sideOffset = (sideOffset or 0) + delta
    LayoutTabs()
end

-- Боковая вкладка: родной шаблон (как закладки старой книги заклинаний) или такая же вручную.
local function NewSideTab(i)
    local name = "TargetlineFrameSideTab" .. i
    local ok, st = pcall(CreateFrame, "CheckButton", name, window, "RightSideTabTemplate")
    if not (ok and st and st.Icon) then
        if ok and st then st:Hide() end
        st = CreateFrame("CheckButton", (not ok) and name or nil, window)
        st:SetSize(32, 32)
        local border = st:CreateTexture(nil, "BORDER")
        border:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
        border:SetSize(64, 64)
        border:SetPoint("TOPLEFT", -3, 11)
        st.Icon = st:CreateTexture(nil, "ARTWORK")
        st.Icon:SetSize(30, 30)
        st.Icon:SetPoint("CENTER")
        st.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
        st:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        st:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight", "ADD")
        st.fallback = true
    end
    return st
end

local function CreateTabs()
    for _, i in ipairs(L.TabsOnEdge(false)) do
        local info = L.TABS[i]
        local pos = #tabs + 1
        local ok, tab = pcall(CreateFrame, "Button", "TargetlineFrameTab" .. pos, window, "PanelTabButtonTemplate")
        if not (ok and tab) then
            tab = CreateFrame("Button", "TargetlineFrameTab" .. pos, window, "UIPanelButtonTemplate")
            tab:SetSize(96, 24)
            tab.fallback = true
        end
        tab:SetID(pos)
        tab.page = i
        Loc:Bind(tab, info.name)
        tab:SetScript("OnClick", function(self)
            UISound("IG_CHARACTER_INFO_TAB")
            Options:SelectTab(self.page)
        end)
        tabs[pos] = tab
    end
    window.Tabs = tabs
    if PanelTemplates_SetNumTabs and not tabs[1].fallback then
        pcall(PanelTemplates_SetNumTabs, window, #tabs)
    end

    for _, i in ipairs(L.TabsOnEdge(true)) do
        local st = NewSideTab(i)
        st.page = i
        st:SetScript("OnClick", function(self)
            UISound("IG_CHARACTER_INFO_TAB")
            Options:SelectTab(self.page)
        end)
        st:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(TabTitle(L.TABS[self.page]), 1, 1, 1)
            GameTooltip:Show()
        end)
        st:SetScript("OnLeave", HideTooltip)
        if st.EnableMouseWheel then
            st:EnableMouseWheel(true)
            st:SetScript("OnMouseWheel", function(_, delta) ScrollSideTabs(delta > 0 and -1 or 1) end)
        end
        sideTabs[#sideTabs + 1] = st
    end
    -- 1.6.0: стрелки прокрутки столбика (видны, только когда значки не влезают)
    sideArrows = { up = NewArrow(window, true), down = NewArrow(window, false) }
    sideArrows.up:SetScript("OnClick", function() UISound("U_CHAT_SCROLL_BUTTON"); ScrollSideTabs(-1) end)
    sideArrows.down:SetScript("OnClick", function() UISound("U_CHAT_SCROLL_BUTTON"); ScrollSideTabs(1) end)
    for _, a in pairs(sideArrows) do
        if a.EnableMouseWheel then
            a:EnableMouseWheel(true)
            a:SetScript("OnMouseWheel", function(_, delta) ScrollSideTabs(delta > 0 and -1 or 1) end)
        end
    end
    LayoutTabs()
end

function Options:UpdateScrollBar()
    local bar = scroll and scroll.ScrollBar
    if type(bar) ~= "table" or not bar.SetShown then return end
    local ok, range = pcall(scroll.GetVerticalScrollRange, scroll)
    bar:SetShown(ok and type(range) == "number" and range > 1)
end

-- Переход к настройке части предпросмотра (0.23.4): вкладка, раздел развёрнут, прокручен наверх, заголовок вспыхивает.
function Options:GoTo(tabKey, header)
    if not window then return false end
    local index = L.TabForSkill(tabKey)
    if not index then return false end
    self:SelectTab(index)
    local page = pages[index]
    if not (page and page.frame:IsShown()) then return false end -- вкладка скрыта (приём выключен) — открылись «Приёмы»
    local h = header and page.headers[header]
    if not h then return false end -- такого раздела нет (ошибка в L.PREVIEW_GOTO)
    if h.section.collapsible and not SpoilerOpen(h.section.id, h.section.defaultOpen) then
        SetSpoilerOpen(h.section.id, true, h.section.defaultOpen)
        page:Relayout()
    end
    local function ScrollTo()
        if not scroll then return end
        if scroll.UpdateScrollChildRect then pcall(scroll.UpdateScrollChildRect, scroll) end
        local ok, range = pcall(scroll.GetVerticalScrollRange, scroll)
        local v = math.max(0, -(h.block.y or 0) - 4)
        if ok and type(range) == "number" then v = math.min(v, range) end
        scroll:SetVerticalScroll(v)
        Options:UpdateScrollBar()
    end
    ScrollTo()
    if C_Timer and C_Timer.After then C_Timer.After(0, ScrollTo) end -- высота страницы пересчитывается кадром позже
    h.Flash()
    return true
end

-- Клик по части предпросмотра → её настройка.
function Options:PreviewClick()
    local key = ns.Preview and ns.Preview:HoverKey()
    local g = key and L.PREVIEW_GOTO[key]
    if not g then return false end
    UISound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    return self:GoTo(g[1], g[2])
end

function Options:SelectTab(index)
    if not window then return end
    index = L.ResolveTab(index, ns.db)
    ns.db.lastTab = index
    self:LayoutPreview()
    if ns.Preview then ns.Preview:Layout() end -- на каждой вкладке — только её части
    for i, p in pairs(pages) do p.frame:SetShown(i == index) end
    local page = pages[index]
    if page and scroll then
        page:Relayout()
        scroll:SetScrollChild(page.frame)
        scroll:SetVerticalScroll(0)
        Options:UpdateScrollBar()
        if C_Timer and C_Timer.After then C_Timer.After(0, function() Options:UpdateScrollBar() end) end
    end
    -- Внизу горит своя вкладка; у страницы приёма или сэйва — никакая (2.0.0), сбоку отмечен открытый значок.
    local bottom = L.BottomTabFor(index)
    local pos
    for p, tab in ipairs(tabs) do
        if tab.page == bottom then pos = p end
    end
    if tabs[1] and not tabs[1].fallback and PanelTemplates_SetTab then
        pcall(PanelTemplates_SetTab, window, pos or 0)
    else
        for p, tab in ipairs(tabs) do
            if p == pos then tab:LockHighlight() else tab:UnlockHighlight() end
        end
    end
    for _, st in ipairs(sideTabs) do st:SetChecked(st.page == index) end
    if L.TABS[index] and L.TABS[index].side then
        sideReveal = index
        LayoutTabs()
    end
end

---------------------------------------------------------------------------
-- Окно
---------------------------------------------------------------------------
local function SavePosition()
    local point, _, relPoint, x, y = window:GetPoint(1)
    if point then ns.db.window = { point, relPoint, x, y } end
end

local function RestorePosition()
    window:ClearAllPoints()
    local w = ns.db.window
    if L.ValidWindowPos(w) then
        window:SetPoint(w[1], UIParent, w[2], w[3], w[4])
    else
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

local function CreateWindow()
    local ok, w = pcall(CreateFrame, "Frame", "TargetlineFrame", UIParent, "ButtonFrameTemplate")
    if not (ok and w and w.Inset) then
        if ok and w then w:Hide() end
        w = CreateFrame("Frame", "TargetlineFrame", UIParent)
        local bg = w:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
        local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        w.Inset = CreateFrame("Frame", nil, w)
        w.Inset:SetPoint("TOPLEFT", 4, -60)
        w.Inset:SetPoint("BOTTOMRIGHT", -6, 4)
        w.plainTitle = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        w.plainTitle:SetPoint("TOP", 0, -6)
    elseif ButtonFrameTemplate_HideButtonBar then
        pcall(ButtonFrameTemplate_HideButtonBar, w)
    end
    window = w
    w:Hide()
    w:SetSize(WIDTH, HEIGHT)
    w:SetFrameStrata("HIGH")
    if w.SetToplevel then w:SetToplevel(true) end
    w:SetClampedToScreen(true)
    -- значки приёмов справа и вкладки снизу тоже не уезжают за край экрана
    if w.SetClampRectInsets then w:SetClampRectInsets(0, 36, 0, -32) end
    w:SetMovable(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    -- окно тянется и за предпросмотр; клик без перетаскивания по части предпросмотра — к её настройке
    local dragged = false
    w:SetScript("OnDragStart", function(self) dragged = true; self:StartMoving() end)
    w:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    w:HookScript("OnMouseDown", function() dragged = false end)
    w:HookScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and not dragged then Options:PreviewClick() end
    end)

    -- Заголовок и портрет: эмблема разбойника.
    if w.SetTitle then
        w:SetTitle("Targetline")
    elseif w.plainTitle then
        w.plainTitle:SetText("Targetline")
    end
    if w.SetPortraitAtlasRaw and U.HasAtlas("classicon-rogue") then
        pcall(w.SetPortraitAtlasRaw, w, "classicon-rogue")
    elseif w.SetPortraitToAsset then
        pcall(w.SetPortraitToAsset, w, "Interface\\Icons\\ClassIcon_Rogue")
    end

    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local okV, version = false, nil
    if getMeta then okV, version = pcall(getMeta, addonName, "Version") end
    local versionText
    if okV and version then
        local v = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        v:SetPoint("TOPRIGHT", -14, -34)
        v:SetText("v" .. version)
        versionText = v
    end

    -- 2.12.0: «Показать подсказку» — в строке шапки с версией; подсказка — над предпросмотром
    hintButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    hintButton:SetSize(160, 20)
    if versionText then
        hintButton:SetPoint("RIGHT", versionText, "LEFT", -10, 0)
    else
        hintButton:SetPoint("TOPRIGHT", -14, -30)
    end
    -- 2.18.0: на персонаже другого класса — красная строка в шапке (настройки общие, их можно менять заранее)
    if ns.isRogue == false then
        local warn = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        warn:SetPoint("LEFT", w, "TOPLEFT", 64, -40)
        warn:SetPoint("RIGHT", hintButton, "LEFT", -10, 0)
        warn:SetJustifyH("LEFT")
        warn:SetTextColor(1, 0.3, 0.3)
        Loc:Bind(warn, "Только для разбойника — на этом персонаже аддон не работает.")
        w.nonRogueWarn = warn
    end
    hintButton:SetScript("OnClick", function()
        UISound(ns.db.hintOpen and "IG_MAINMENU_OPTION_CHECKBOX_OFF" or "IG_MAINMENU_OPTION_CHECKBOX_ON")
        ns.db.hintOpen = not ns.db.hintOpen
        Options:LayoutPreview()
    end)
    hintBox = CreateFrame("Frame", nil, w.Inset)
    local hbg = hintBox:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(1, 0.82, 0, 0.07)
    local hline = hintBox:CreateTexture(nil, "BORDER")
    hline:SetPoint("TOPLEFT")
    hline:SetPoint("BOTTOMLEFT")
    hline:SetWidth(2)
    hline:SetColorTexture(1, 0.82, 0, 0.6)
    hintBox.text = hintBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintBox.text:SetPoint("TOPLEFT", HINT_PAD + 4, -HINT_PAD)
    hintBox.text:SetPoint("TOPRIGHT", -HINT_PAD, -HINT_PAD)
    hintBox.text:SetJustifyH("LEFT")
    if hintBox.text.SetJustifyV then hintBox.text:SetJustifyV("TOP") end
    if hintBox.text.SetWordWrap then hintBox.text:SetWordWrap(true) end
    hintBox:Hide()

    -- Предпросмотр под спойлером (по умолчанию открыт); вкладка под ним занимает освободившееся место.
    -- текст полосы — над столбцом подписей вкладки (полоса и вкладка начинаются от одного края)
    previewBar = NewExpandBar(w.Inset, "Предпросмотр", LABEL_X)
    previewBar:SetPoint("TOPLEFT", w.Inset, "TOPLEFT", 6, -6)
    previewBar:SetPoint("TOPRIGHT", w.Inset, "TOPRIGHT", -6, -6)
    previewBar:SetScript("OnClick", function()
        UISound("U_CHAT_SCROLL_BUTTON")
        ns.db.previewOpen = not ns.db.previewOpen
        Options:LayoutPreview()
    end)
    previewBox = ns.Preview:Create(w.Inset)
    previewBox:SetPoint("TOPLEFT", previewBar, "BOTTOMLEFT", 0, -4)
    previewBox:SetPoint("TOPRIGHT", previewBar, "BOTTOMRIGHT", 0, -4)
    previewBox:SetHeight(PREVIEW_H)

    pageArea = CreateFrame("Frame", nil, w.Inset)

    -- Страница вкладки прокручивается, если не помещается.
    local okS, sf = pcall(CreateFrame, "ScrollFrame", nil, pageArea, "ScrollFrameTemplate")
    if not (okS and sf) then sf = CreateFrame("ScrollFrame", nil, pageArea) end
    scroll = sf
    scroll:SetPoint("TOPLEFT", pageArea, "TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", pageArea, "BOTTOMRIGHT", -24, 0)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local v = (self:GetVerticalScroll() or 0) - delta * 40
        if v < 0 then v = 0 end
        if v > range then v = range end
        self:SetVerticalScroll(v)
    end)

    w:SetScript("OnShow", function()
        UISound("IG_CHARACTER_INFO_OPEN")
        Options:Sync()
        Options:SelectTab(ns.db.lastTab)
    end)
    w:SetScript("OnHide", function()
        UISound("IG_CHARACTER_INFO_CLOSE")
        -- примерка картинки и оверлей открытого раздела живут, только пока открыто окно
        if ns.Overlay then ns.Overlay:StopPreviews() end
        Options:SyncOverlayPins(true)
        Options:Sync()
    end)
    if UISpecialFrames then tinsert(UISpecialFrames, w:GetName()) end
    Options:LayoutPreview()
end

-- Где начинается вкладка: под открытым предпросмотром, под его свёрнутой полосой или с самого верха.
-- 2.12.0: подсказка страницы: текст по вкладке, высота — по тексту; кнопка — «Показать» / «Скрыть».
local function LayoutHint()
    if not hintBox then return nil end
    local key = L.PageHintKey(ns.db.lastTab)
    local open = ns.db.hintOpen and key ~= nil
    hintButton:SetText(T(ns.db.hintOpen and "Скрыть подсказку" or "Показать подсказку"))
    hintButton:SetShown(key ~= nil)
    hintBox:ClearAllPoints()
    hintBox:SetPoint("TOPLEFT", window.Inset, "TOPLEFT", 6, -6)
    hintBox:SetPoint("TOPRIGHT", window.Inset, "TOPRIGHT", -6, -6)
    if not open then
        hintBox:Hide()
        return nil
    end
    local text = T(L.PAGE_HINTS[key])
    if L.TabHasPreview(ns.db.lastTab) then text = text .. " " .. T(L.HINT_PREVIEW) end
    hintBox.text:SetText(text)
    local h = hintBox.text:GetStringHeight()
    if type(h) ~= "number" or h <= 0 then h = 48 end
    hintBox:SetHeight(math.floor(h + 2 * HINT_PAD + 0.5))
    hintBox:Show()
    return hintBox
end

-- для проверок
function Options.HintParts() return hintButton, hintBox, previewBar, pageArea end

function Options:LayoutPreview()
    if not (pageArea and window) then return end
    local top = LayoutHint() -- 2.12.0: подсказка — над предпросмотром
    previewBar:ClearAllPoints()
    if top then
        previewBar:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -PAGE_GAP)
        previewBar:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -PAGE_GAP)
    else
        previewBar:SetPoint("TOPLEFT", window.Inset, "TOPLEFT", 6, -6)
        previewBar:SetPoint("TOPRIGHT", window.Inset, "TOPRIGHT", -6, -6)
    end
    local has = L.TabHasPreview(ns.db.lastTab)
    local open = has and ns.db.previewOpen and true or false
    previewBar:SetShown(has)
    previewBar:SetExpanded(open)
    previewBox:SetShown(open)
    pageArea:ClearAllPoints()
    pageArea:SetPoint("BOTTOMRIGHT", window.Inset, "BOTTOMRIGHT", -6, 6)
    if open then
        pageArea:SetPoint("TOPLEFT", previewBox, "BOTTOMLEFT", 0, -PAGE_GAP)
    elseif has then
        pageArea:SetPoint("TOPLEFT", previewBar, "BOTTOMLEFT", 0, -PAGE_GAP)
    elseif top then
        pageArea:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -PAGE_GAP)
    else
        pageArea:SetPoint("TOPLEFT", window.Inset, "TOPLEFT", 6, -6)
    end
    self:UpdateScrollBar()
end

---------------------------------------------------------------------------
-- Кнопка в Esc → Настройки → Модификации
---------------------------------------------------------------------------
local function RegisterGameSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Targetline")
    local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    text:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    text:SetJustifyH("LEFT")
    Loc:Bind(text, "Настройки — в отдельном окне: кнопка у миникарты или /tl.")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(280, 26)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
    Loc:Bind(open, "Открыть настройки Targetline")
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
        if GameMenuFrame and GameMenuFrame:IsShown() then pcall(HideUIPanel, GameMenuFrame) end
        Options:Show()
    end)
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, "Targetline")
    if ok and cat then
        category = cat
        pcall(Settings.RegisterAddOnCategory, cat)
    end
end

---------------------------------------------------------------------------
-- Снаружи
---------------------------------------------------------------------------
function Options:Sync()
    if not window then return end
    local db = ns.db
    for _, row in ipairs(rows) do
        if row.Sync then row:Sync() end
        if row.SetControlEnabled then
            local on = true
            -- условие: ключ-галочка или функция от настроек (например, «только для вида „черта“»)
            for _, dep in ipairs(row.deps or {}) do
                local ok
                if type(dep) == "function" then ok = dep(db) else ok = db[dep] end
                if not ok then on = false end
            end
            row:SetControlEnabled(on)
            if row.label then
                if on then row.label:SetTextColor(1, 1, 1) else row.label:SetTextColor(0.5, 0.5, 0.5) end
            end
        end
    end
    LayoutTabs()
    if window:IsShown() then
        local current = ns.db.lastTab
        if L.ResolveTab(current, db) ~= current then self:SelectTab(current) end
    end
    ns.Preview:Layout()
end

-- Настройки поменяли снаружи (окно выбора профиля): применить везде.
function Options:Changed() OnChanged() end

-- 0.24.5: пустой аддон (L.BlankSettings); «Дополнительно», «Расходники», язык, окно и профили — как были.
function Options:Reset()
    L.BlankSettings(ns.db)
    OnChanged()
    self:SelectTab(1)
end

function Options:Show(tabIndex)
    if not window then return end
    window:Show()
    if window.Raise then window:Raise() end
    if tabIndex then self:SelectTab(tabIndex) end
end

function Options:Toggle()
    if not window then return end
    if window:IsShown() then window:Hide() else self:Show() end
end

-- /tl и старые вызовы
function Options:Open() self:Toggle() end

-- Смена языка: ширина вкладок под новый текст.
Loc:OnChange(function() LayoutTabs(); Options:LayoutPreview() end) -- 2.12.0: и текст подсказки

function Options:Init()
    if window then return end
    CreateWindow()
    BuildPages()
    CreateTabs()
    RestorePosition()
    RegisterGameSettings()

    if StaticPopupDialogs then
        StaticPopupDialogs.TARGETLINE_RESET = {
            text = T(RESET_QUESTION),
            button1 = YES or T("Да"),
            button2 = NO or T("Нет"),
            OnAccept = function() Options:Reset() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
    end
end
