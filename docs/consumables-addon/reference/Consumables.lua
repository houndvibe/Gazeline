-- Rock'nRogue: расходники одной кнопкой (0.18).
-- Очередь (db.consumeQueue): яды и точильные камни на руки, эликсиры и еда на себя. Значок — защищённая кнопка
-- игры: клик применяет первый пункт, который кончился или кончается (яд/камень сам наводится на слот оружия
-- атрибутом target-slot). Аддон не может применять предметы сам и не может менять кнопку в бою — поэтому
-- одно нажатие = один пункт, а в бою кнопка выключена.
local _, ns = ...
local L = ns.Logic
local U = ns.Util
local T = ns.T

local C = { ready = false }
ns.Consumables = C

local SLOT = { main = 16, off = 17 }
local function WeaponSlotEnum(target)
    local ws = Enum and Enum.WeaponSlot
    if target == "off" then return ws and ws.OffHand or 1 end
    return ws and ws.MainHand or 0
end
local LEARN_WINDOW = 30 -- сек: сколько ждём новое усиление / бафф после клика
local WELL_FED = L.WELL_FED

local btn, icon, glow, glowAnim, countText, stockText, border, pushed, hl
local cache = {}  -- последний замер вне боя: по пунктам { item, target, info }
local appliedSize
local pending    -- { item, target, kind, spell, before, time } — что применили последним кликом
local placed = false
local lastStates, lastInfos
local lastMacro -- 1.14.0: что последним записали в макрос (номер, иконка, текст) — без лишних EditMacro

local function Plain(v) return v ~= nil and not L.IsSecret(v) end

local function ItemKind(item)
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local ok, _, _, _, _, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, item)
    if not ok or not Plain(classID) or not Plain(subclassID) then return nil end
    return L.ConsumeKind(classID, subclassID)
end
C.ItemKind = ItemKind

local function ItemCount(item)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return 0 end
    local ok, n = pcall(f, item)
    return (ok and Plain(n) and type(n) == "number") and n or 0
end

local function HasWeapon(target)
    if not GetInventoryItemID then return true end
    local ok, id = pcall(GetInventoryItemID, "player", SLOT[target])
    if not ok or not Plain(id) or not id then return false end
    if not (C_Item and C_Item.GetItemInfoInstant) then return true end
    local okI, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, id)
    if not okI or not Plain(classID) then return true end
    return classID == 2 -- оружие
end

local function Enchants(target)
    if not (C_Item and C_Item.GetWeaponEnchantInfo) then return {} end
    local ok, list = pcall(C_Item.GetWeaponEnchantInfo, WeaponSlotEnum(target))
    return (ok and type(list) == "table") and list or {}
end

local function ItemSpell(item)
    if not (C_Item and C_Item.GetItemSpell) then return nil end
    local ok, _, spellID = pcall(C_Item.GetItemSpell, item)
    return (ok and Plain(spellID)) and spellID or nil
end

-- Бафф игрока по заклинанию: секунды до конца, 0 — без срока, nil — нет, "unknown" — скрыт.
local function AuraLeft(spellID)
    if not (spellID and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
    if not ok or a == nil then return nil end
    if L.IsSecret(a) or L.IsSecret(a.expirationTime) then return "unknown" end
    local exp = a.expirationTime
    if type(exp) ~= "number" or exp == 0 then return math.huge end -- без срока — считаем действующим
    return exp - GetTime()
end

-- Перебор баффов игрока (вне боя данные открыты).
local function EachAura(fn)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or a == nil then return end
        if not L.IsSecret(a) then fn(a) end
    end
end

-- «Сытость», пока еда не выучена: бафф с этим именем.
local function WellFedLeft()
    local left
    EachAura(function(a)
        if left == nil and L.PlainString(a.name) and WELL_FED[a.name] then
            if L.IsSecret(a.expirationTime) then left = "unknown"
            elseif type(a.expirationTime) ~= "number" or a.expirationTime == 0 then left = math.huge
            else left = a.expirationTime - GetTime() end
        end
    end)
    return left
end

-- Состояние каждого пункта очереди.
function C:Gather()
    local db = ns.db
    local learned = db.consumeLearned or {}
    local states, infos = {}, {}
    local combat = InCombatLockdown()
    local now = GetTime()
    local queue = db.consumeQueue or {}
    for i, e in ipairs(queue) do
        local info = {}
        if type(e.item) == "number" then
            info.count = ItemCount(e.item)
            if e.target == "main" or e.target == "off" then
                info.hasWeapon = HasWeapon(e.target)
                if learned[e.item] then
                    info.left, info.charges = L.EnchantLeft(Enchants(e.target), learned[e.item])
                end
            elseif combat then
                -- в бою игра скрывает баффы: берём последний замер вне боя и досчитываем остаток
                local c = cache[i]
                local aged = L.AgeInfo(c and c.item == e.item and c.target == e.target and c.info or nil, now)
                info.left = aged.left
            else
                local id = learned[e.item]
                local kind = ItemKind(e.item)
                if kind == "food" then
                    -- любая «Сытость» тоже считается: съели другую еду — эту не тратим
                    info.left = L.BestLeft(id and AuraLeft(id) or nil, WellFedLeft())
                elseif id then
                    info.left = AuraLeft(id)
                else
                    info.left = AuraLeft(ItemSpell(e.item))
                end
                local snap = { left = info.left }
                if type(info.left) == "number" and info.left ~= math.huge then snap.untilT = now + info.left end
                cache[i] = { item = e.item, target = e.target, info = snap }
            end
        end
        infos[i] = info
        states[i] = L.ConsumeState(e, info)
    end
    for i = #queue + 1, #cache do cache[i] = nil end
    -- второй яд на ту же руку не нужен, пока держится другой яд из очереди
    L.ApplyRivals(queue, states, infos, function(id) return L.WeaponGroup(id, C.ItemName(id)) end)
    return states, infos
end

local function ItemIcon(item)
    if item and C_Item and C_Item.GetItemIconByID then
        local ok, tex = pcall(C_Item.GetItemIconByID, item)
        if ok and tex then return tex end
    end
    return L.ICON_FALLBACK
end

function C.ItemName(item)
    if C_Item and C_Item.GetItemNameByID then
        local ok, name = pcall(C_Item.GetItemNameByID, item)
        if ok and L.PlainString(name) then return name end
    end
    return "item:" .. tostring(item)
end

-- Название с иконкой — для списков выбора предмета.
function C.ItemLabel(item)
    return "|T" .. tostring(ItemIcon(item)) .. ":16:16:0:0|t " .. C.ItemName(item)
end

-- Размер значка (вне боя); рамки игры — 46×45 на кнопку 45×45.
local function ApplySize()
    local size = ns.db.consumeSize or 40
    if appliedSize == size or InCombatLockdown() then return end
    btn:SetSize(size, size)
    local k = size / 45
    for _, t in ipairs({ border, pushed, hl }) do
        if t and not t.plain then t:SetSize(46 * k, 45 * k) end
    end
    appliedSize = size
end

-- Позиция и неизменные атрибуты — один раз, вне боя (аддон мог загрузиться в бою после /reload).
local function Place()
    ApplySize()
    if placed or InCombatLockdown() then return end
    btn:SetAttribute("shift-type1", "none") -- Shift-клик ничего не применяет: Shift — для перетаскивания
    btn:SetAttribute("type2", "none")       -- правый клик ничего не применяет: он пропускает пункт (PostClick)
    -- 1.14.0: срабатывать при отпускании — так же, как от мыши. /click из макроса нажимает «отпусканием»;
    -- без этого при включённой настройке игры «срабатывать при нажатии клавиши» макрос ничего бы не делал.
    btn:SetAttribute("useOnKeyDown", false)
    local p = ns.db.consumePos
    btn:ClearAllPoints()
    if type(p) == "table" and type(p[1]) == "string" and type(p[3]) == "number" and type(p[4]) == "number" then
        btn:SetPoint(p[1], UIParent, p[2] or p[1], p[3], p[4])
    else
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, 0) -- 0.24.6: по умолчанию — в центре экрана
    end
    placed = true
end

function C:Init()
    if self.ready then return end
    -- аддон мог загрузиться в бою (/reload): защищённую кнопку создаём и настраиваем только вне боя
    if InCombatLockdown() then
        self.deferInit = true
        return
    end
    self.deferInit = nil
    local ok, b = pcall(CreateFrame, "Button", L.CONSUME_BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
    if not (ok and b) then return end
    btn = b
    btn:SetFrameStrata("MEDIUM")
    btn:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp")
    btn:SetMovable(true)
    btn:SetClampedToScreen(true)
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(f)
        if IsShiftKeyDown() and not InCombatLockdown() then f:StartMoving() end
    end)
    btn:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint()
        if point then ns.db.consumePos = { point, relPoint, x, y } end
    end)

    -- вид как у кнопок панели действий: иконка под круглой маской, родная рамка, фон, подсветки
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if not U.SetAtlasSafe(bg, "UI-HUD-ActionBar-IconFrame-Background", false) then bg:SetColorTexture(0, 0, 0, 0.6) end
    icon = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    icon:SetAllPoints()
    local mask = btn.CreateMaskTexture and btn:CreateMaskTexture() or nil
    if mask and U.SetAtlasSafe(mask, "UI-HUD-ActionBar-IconFrame-Mask", false) then
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
    else
        mask = nil
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    border = btn:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT")
    if not U.SetAtlasSafe(border, "UI-HUD-ActionBar-IconFrame", false) then border:Hide() end
    pushed = btn:CreateTexture(nil, "OVERLAY", nil, 1)
    pushed:SetPoint("TOPLEFT")
    if U.SetAtlasSafe(pushed, "UI-HUD-ActionBar-IconFrame-Down", false) and btn.SetPushedTexture then
        btn:SetPushedTexture(pushed)
    else
        pushed:Hide()
    end
    glow = btn:CreateTexture(nil, "ARTWORK")
    glow:SetAllPoints(icon)
    glow:SetTexture(U.WHITE)
    glow:SetVertexColor(1, 0.82, 0, 1)
    glow:SetBlendMode("ADD")
    if mask then glow:AddMaskTexture(mask) end
    glow:Hide()
    glowAnim = U.Pulse(glow, 0, 0.45, 0.8)
    if glowAnim and glowAnim.Stop then glowAnim:Stop() end
    -- слева вверху — сколько пунктов очереди ещё нужно (золотым), справа внизу — сколько текущего предмета в сумках
    countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countText:SetPoint("TOPLEFT", 3, -3)
    countText:SetTextColor(1, 0.82, 0)
    self.countText = countText
    stockText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    stockText:SetPoint("BOTTOMRIGHT", -3, 3)
    self.stockText = stockText
    hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT")
    if not U.SetAtlasSafe(hl, "UI-HUD-ActionBar-IconFrame-Mouseover", false) then
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.15)
        hl.plain = true
    end

    btn:HookScript("PreClick", function(_, button)
        if button ~= "LeftButton" then return end
        C.from = nil -- применили — пропуск сбрасывается, очередь снова по порядку
        C:Remember()
    end)
    btn:HookScript("PostClick", function(_, button)
        -- 0.24.6: первый клик (пока очередь пуста) — открыть вкладку «Расходники»; кнопка при этом ничего не применяет
        if button == "LeftButton" then
            if C.intro and not ns.db.consumeIntroDone then C:OpenSettings() end
            return
        end
        -- правый клик: пропустить текущий пункт — дальше ищем со следующего (по кругу)
        if button ~= "RightButton" or InCombatLockdown() or not C.nextIndex then return end
        C.from = C.nextIndex + 1
        C:Refresh()
    end)
    btn:SetScript("OnEnter", function(f) C:ShowTooltip(f) end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    btn:Hide()
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(10, function() C:Refresh() end) end
    self.ready = true
    self:Refresh()
end

-- Снимок усилений руки / своих баффов: { { id, left } } (left — секунды; для выучивания по скачку остатка).
local function Current(target, kind, itemSpell)
    local list = {}
    if target == "main" or target == "off" then
        for _, e in ipairs(Enchants(target)) do
            if type(e) == "table" and e.hasEnchant ~= false and Plain(e.enchantID) and Plain(e.timeLeft) then
                list[#list + 1] = { id = e.enchantID, left = type(e.timeLeft) == "number" and e.timeLeft / 1000 or nil }
            end
        end
    else
        EachAura(function(a)
            if L.LearnableAura(a, kind, itemSpell) then
                local exp = a.expirationTime
                list[#list + 1] = { id = a.spellId, left = (type(exp) == "number" and exp > 0) and (exp - GetTime()) or nil }
            end
        end)
    end
    return list
end

local function Snapshot(target, kind, itemSpell)
    local set = {}
    for _, x in ipairs(Current(target, kind, itemSpell)) do set[x.id] = x.left or 0 end
    return set
end

-- PreClick: запоминаем, что сейчас применится (для выучивания).
function C:Remember()
    if IsShiftKeyDown() or not self.nextIndex then return end
    local e = ns.db.consumeQueue[self.nextIndex]
    if not (e and e.item) then return end
    local kind, spell = ItemKind(e.item), ItemSpell(e.item)
    pending = { item = e.item, target = e.target, kind = kind, spell = spell,
                before = Snapshot(e.target, kind, spell), time = GetTime() }
end

local function TryLearn(weapon)
    if not pending then return end
    -- в бою не учимся: баффы и усиления в бою — не от этого предмета (Мясорубка, чужие заклинания)
    if InCombatLockdown() or GetTime() - pending.time > LEARN_WINDOW then pending = nil; return end
    local isWeapon = pending.target == "main" or pending.target == "off"
    if isWeapon ~= weapon then return end
    local id = L.LearnFrom(pending.before, Current(pending.target, pending.kind, pending.spell))
    if id then
        local db = ns.db
        db.consumeLearned[pending.item] = id
        pending = nil
    end
end

function C:OnEnchantChanged()
    TryLearn(true)
    self:Refresh()
end

function C:OnAura()
    TryLearn(false)
    self:Refresh()
end

-- PLAYER_REGEN_DISABLED: запрет ещё не действует — сбрасываем кнопку, чтобы в бою она ничего не тратила.
function C:OnCombatStart()
    pending = nil -- то, что появится в бою, — не от последнего клика
    if not (self.ready and btn) or InCombatLockdown() then return end
    btn:SetAttribute("type", nil)
    self.nextIndex = nil
    if not self.intro then btn:SetAlpha(0.4) end
    glow:Hide()
end

local function SetGlow(on)
    glow:SetShown(on)
    if glowAnim then
        if on then glowAnim:Play() elseif glowAnim.Stop then glowAnim:Stop() end
    end
end

-- 0.24.6: знакомство кончилось — открыть вкладку «Расходники».
function C:OpenSettings()
    ns.db.consumeIntroDone = true
    self.intro = false
    if ns.Options and ns.Options.Show then ns.Options:Show(L.TabIndex("consume")) end
    self:Refresh()
end

-- 1.14.0: макрос «RocknRogue» (персонажа): номер или 0 — нет.
local function MacroIndex()
    if not GetMacroIndexByName then return 0 end
    local ok, i = pcall(GetMacroIndexByName, L.CONSUME_MACRO_NAME)
    return (ok and type(i) == "number") and i or 0
end

local function ConsumeTabIcon()
    local tab = L.TABS[L.TabIndex("consume")]
    return ItemIcon(tab and tab.iconItem)
end

-- Иконка и подсказка макроса — следующий расходник (вне боя, только если что-то изменилось).
-- Макрос удалили — не создаём заново: он появляется, только когда его берут со страницы «Расходники».
local function UpdateMacro(item)
    if InCombatLockdown() or not EditMacro then return end
    local idx = MacroIndex()
    if idx == 0 then lastMacro = nil; return end
    local body = L.ConsumeMacroBody(item)
    local tex = item and L.CONSUME_MACRO_ICON or ConsumeTabIcon()
    local sig = idx .. "|" .. tostring(tex) .. "|" .. body
    if sig == lastMacro then return end
    if pcall(EditMacro, idx, nil, tex, body) then lastMacro = sig end
end

-- Значок макроса на странице «Расходники»: взять макрос на курсор (создать, если его нет) — дальше на панель.
function C:PickupMacro()
    if InCombatLockdown() then ns.Print(T("в бою макрос взять нельзя.")); return false end
    if not (GetMacroIndexByName and CreateMacro and PickupMacro) then return false end
    local idx = MacroIndex()
    if idx == 0 then
        local consts = Constants and Constants.MacroConsts
        local max = consts and consts.MAX_CHARACTER_MACROS or 18
        local okN, _, nChar = pcall(GetNumMacros)
        if okN and type(nChar) == "number" and nChar >= max then
            ns.Print(T("нет места для макроса персонажа — удалите ненужный в окне «Макросы» (/macro)."))
            return false
        end
        local ok, i = pcall(CreateMacro, L.CONSUME_MACRO_NAME, L.CONSUME_MACRO_ICON, L.ConsumeMacroBody(nil), true)
        if not ok or type(i) ~= "number" or i == 0 then
            ns.Print(T("не удалось создать макрос."))
            return false
        end
    end
    lastMacro = nil
    self:Refresh() -- записать в макрос следующий расходник
    idx = MacroIndex()
    if idx == 0 then return false end
    PickupMacro(idx)
    return true
end
C.MacroIndex = MacroIndex

function C:Refresh()
    if not self.ready and self.deferInit and not InCombatLockdown() then self:Init() end
    if not (self.ready and btn and ns.db) then return end
    local db = ns.db
    local queue = db.consumeQueue or {}
    if #queue > 0 then db.consumeIntroDone = true end -- очередь уже есть — знакомить не с чем
    local on = db.enabled ~= false and db.consumeEnabled
    local showIcon = db.consumeShowIcon ~= false -- 1.14.0: без значка на экране работает макрос с панели
    local intro = on and showIcon and L.ConsumeIntroWanted(db) or false
    local want = on and (#queue > 0 or intro)
    local states, infos = self:Gather()
    lastStates, lastInfos = states, infos
    local idx, n = L.ConsumeNext(states, self.from)
    local e = idx and queue[idx]

    local shownItem = (e and e.item) or (queue[1] and queue[1].item) or nil
    icon:SetTexture(ItemIcon(shownItem))
    countText:SetText(n > 0 and tostring(n) or "")
    stockText:SetText(shownItem and tostring(ItemCount(shownItem)) or "")

    if intro then -- значок вкладки, без цифр
        local tab = L.TABS[L.TabIndex("consume")]
        icon:SetTexture(ItemIcon(tab and tab.iconItem))
        countText:SetText("")
        stockText:SetText("")
    end

    if InCombatLockdown() then
        if not self.intro then btn:SetAlpha(0.4) end -- в знакомстве клик работает и в бою (ничего не применяет)
        SetGlow(false)
        return
    end
    UpdateMacro(shownItem)
    Place()
    self.intro = intro
    if intro then
        btn:SetAttribute("type", nil)
        self.nextIndex = nil
        btn:SetAlpha(1)
        SetGlow(true)
        btn:Show()
        return
    end
    if not want then
        btn:SetAttribute("type", nil)
        self.nextIndex = nil
        btn:Hide()
        SetGlow(false)
        return
    end
    if e then
        btn:SetAttribute("type", "item")
        btn:SetAttribute("item", "item:" .. e.item)
        btn:SetAttribute("target-slot", SLOT[e.target])
        self.nextIndex = idx
    else
        btn:SetAttribute("type", nil)
        self.nextIndex = nil
    end
    btn:SetAlpha(e and 1 or 0.4)
    SetGlow(e ~= nil)
    btn:SetShown(showIcon) -- скрытая кнопка всё равно нажимается макросом
end

local function LeftText(st, info)
    if st == "missing" then return T("нет в сумках"), 1, 0.3, 0.3 end
    if st == "skip" then return T("нет оружия"), 0.6, 0.6, 0.6 end
    if st == "covered" then return T("на руке другой яд"), 0.6, 0.6, 0.6 end
    if st == "need" then
        if info.left == nil or (type(info.left) == "number" and info.left <= 0) then return T("кончился"), 1, 0.5, 0.2 end
        return T("кончается"), 1, 0.82, 0
    end
    if type(info.left) == "number" and info.left ~= math.huge then
        return string.format(T("%d мин"), math.floor(info.left / 60)), 0.3, 1, 0.3
    end
    return T("действует"), 0.3, 1, 0.3
end

local TARGET_NAMES = { main = "Правая рука", off = "Левая рука", self = "на себя" }

-- Строки подсказки: слева — номер, значок, название, куда и сколько в сумках; справа — сколько осталось действовать.
function C:TooltipRows()
    local rows = {}
    local states, infos = lastStates or {}, lastInfos or {}
    for i, e in ipairs(ns.db.consumeQueue or {}) do
        local text, r, g, b = LeftText(states[i] or "skip", infos[i] or {})
        local name, bag = "?", ""
        if e.item then
            name = "|T" .. tostring(ItemIcon(e.item)) .. ":16:16:0:0|t " .. C.ItemName(e.item)
            local n = ItemCount(e.item)
            local num = L.IsLowStock(n) and ("|cffff3333" .. n .. "|cffaaaaaa") or tostring(n) -- мало — число красное
            bag = "  |cffaaaaaa" .. string.format(T("в сумках: %s"), num) .. "|r"
        end
        rows[#rows + 1] = { left = string.format("%d. %s (%s)%s", i, name, T(TARGET_NAMES[e.target] or "на себя"), bag),
            right = text, r = r, g = g, b = b }
    end
    return rows
end

-- Те же строки одной строкой (для проверки без игры).
function C:TooltipLines()
    local lines = {}
    for _, row in ipairs(self:TooltipRows()) do lines[#lines + 1] = row.left .. " — " .. row.right end
    return lines
end

function C:ShowTooltip(owner)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(T("Расходники"))
    if self.intro then
        GameTooltip:AddLine(T("Одна кнопка для ядов, точильных камней, эликсиров и еды. Клик — открыть настройки и собрать список."), 1, 1, 1, true)
        GameTooltip:AddLine(T("Shift + перетащить — сдвинуть."), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
        return
    end
    for _, row in ipairs(self:TooltipRows()) do
        GameTooltip:AddDoubleLine(row.left, row.right, 1, 1, 1, row.r, row.g, row.b)
    end
    GameTooltip:AddLine(T("Клик — применить следующий. Правый клик — пропустить. Shift + перетащить — сдвинуть."), 0.6, 0.6, 0.6, true)
    if InCombatLockdown() then GameTooltip:AddLine(T("В бою не работает."), 1, 0.3, 0.3) end
    GameTooltip:Show()
end
