-- Выдержка из Rock'nRogue 1.14.0 Options.lua: страница «Расходники» (очередь со строками и перетаскиванием) и строка макроса.
function Page:Queue()
    local page = self
    -- строки очереди — от края до края, как строки «Расположения»; внутри отсчёт от края строки,
    -- поэтому столбец подписей здесь на EDGE левее
    local LABEL_X = LABEL_X - EDGE
    local holder = CreateFrame("Frame", nil, self.frame)
    holder:SetHeight(40)
    local block = self:Add(holder, 40, { x = EDGE, inset = EDGE })
    local lines = {}

    local emptyNote = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    emptyNote:SetPoint("TOPLEFT", LABEL_X, -NOTE_PAD)
    emptyNote:SetPoint("RIGHT", holder, "RIGHT", -LABEL_X, 0)
    emptyNote:SetJustifyH("LEFT")
    emptyNote:SetTextColor(0.75, 0.75, 0.75)
    Loc:Bind(emptyNote, "Очередь пуста. Нажмите «+ Добавить» и выберите предмет из сумок.")

    local addBtn = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
    addBtn:SetSize(140, 22)
    Loc:Bind(addBtn, "+ Добавить")

    local Rebuild
    local function Changed()
        ns.db.consumeQueue = ns.db.consumeQueue or {}
        Rebuild()
        OnChanged()
        if ns.Consumables then ns.Consumables:Refresh() end
    end
    local function Entry(line) return ns.db.consumeQueue[line.index] end

    local function SetItem(line, id)
        local e = Entry(line)
        if not e then return end
        local kind = ns.Consumables.ItemKind(id)
        local oldKind = e.item and ns.Consumables.ItemKind(e.item)
        e.item = id
        if kind ~= oldKind then
            local ne = L.ConsumeEntry(id, kind)
            e.target, e.minutes = ne.target, ne.minutes
        end
        Changed()
    end

    -- 0.18.3: перетаскивание строк. Тянуть за пустое место строки (ручка ≡ и номер слева);
    -- золотая черта показывает, куда строка встанет.
    local drag
    local dropLine = holder:CreateTexture(nil, "OVERLAY")
    dropLine:SetColorTexture(1, 0.82, 0, 0.9)
    dropLine:SetHeight(2)
    dropLine:Hide()
    local function DragSlot()
        local q = ns.db.consumeQueue or {}
        local _, cy = GetCursorPosition()
        local scale = holder:GetEffectiveScale() or 1
        local top = holder:GetTop() or 0
        return L.DropSlot(top - cy / scale, ROW_H, #q)
    end
    local function DragUpdate()
        if not drag then return end
        local slot = DragSlot()
        dropLine:ClearAllPoints()
        dropLine:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(slot - 1) * ROW_H)
        dropLine:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        dropLine:Show()
    end
    local function DragEnd(apply)
        if not drag then return end
        local from, line = drag.from, drag.line
        drag = nil
        holder:SetScript("OnUpdate", nil)
        dropLine:Hide()
        if line then line:SetAlpha(1) end
        if ResetCursor then pcall(ResetCursor) end
        if apply then
            local q = ns.db.consumeQueue or {}
            local to = L.MoveIndex(q, from, DragSlot())
            if to and to ~= from then UISound("IG_MAINMENU_OPTION_CHECKBOX_ON") end
            Changed()
        end
    end
    holder:SetScript("OnHide", function() DragEnd(false) end)

    local function NewLine()
        local line = CreateFrame("Frame", nil, holder)
        line:SetHeight(ROW_H)
        line:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        line.hover = line:CreateTexture(nil, "BACKGROUND")
        line.hover:SetAllPoints()
        line.hover:SetColorTexture(1, 1, 1, 0.05)
        line.hover:Hide()
        -- ручка: три чёрточки слева от номера
        for k = -1, 1 do
            local g = line:CreateTexture(nil, "ARTWORK")
            g:SetColorTexture(0.7, 0.7, 0.7, 0.8)
            g:SetSize(9, 2)
            g:SetPoint("LEFT", line, "LEFT", 3, k * 4)
        end
        line:EnableMouse(true)
        line:RegisterForDrag("LeftButton")
        line:SetScript("OnEnter", function(f)
            f.hover:Show()
            GameTooltip:SetOwner(f, "ANCHOR_LEFT")
            GameTooltip:AddLine(T("Перетащите строку, чтобы поменять порядок"), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        line:SetScript("OnLeave", function(f)
            if not (drag and drag.line == f) then f.hover:Hide() end
            HideTooltip()
        end)
        line:SetScript("OnDragStart", function(f)
            if not f.index then return end
            HideTooltip()
            drag = { from = f.index, line = f }
            f:SetAlpha(0.5)
            if SetCursor then pcall(SetCursor, "UI_MOVE_CURSOR") end
            holder:SetScript("OnUpdate", DragUpdate)
            DragUpdate()
        end)
        line:SetScript("OnDragStop", function(f)
            f.hover:Hide()
            DragEnd(true)
        end)
        line.num = line:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        line.num:SetPoint("LEFT", LABEL_X - 4, 0)
        line.num:SetWidth(18)
        line.num:SetJustifyH("RIGHT")

        line.itemDD = NewDropdown(line)
        if line.itemDD then
            line.itemDD:SetWidth(170)
            line.itemDD:SetPoint("LEFT", LABEL_X + 18, 0)
            line.itemDD:SetupMenu(function(_, root)
                local e = Entry(line)
                local bag = BagConsumables()
                local inBag = {}
                for _, it in ipairs(bag) do inBag[it.item] = true end
                -- предмет пункта, которого уже нет в сумках, — серым сверху, чтобы было видно, что выбрано
                if e and e.item and not inBag[e.item] then
                    root:CreateRadio("|cff808080" .. ns.Consumables.ItemLabel(e.item) .. " (" .. T("нет в сумках") .. ")|r",
                        function() return true end, function() end)
                end
                for _, g in ipairs(QUEUE_GROUPS) do
                    local sub = root.CreateButton and root:CreateButton(T(g.name)) or root
                    for _, it in ipairs(bag) do
                        if it.kind == g.key then
                            local id = it.item
                            sub:CreateRadio(ns.Consumables.ItemLabel(id),
                                function() local en = Entry(line); return en ~= nil and en.item == id end,
                                function() SetItem(line, id) end)
                        end
                    end
                end
            end)
        else
            -- без выпадающих списков: кнопка перебирает расходники из сумок по кругу
            line.itemBtn = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
            line.itemBtn:SetSize(170, 22)
            line.itemBtn:SetPoint("LEFT", LABEL_X + 18, 0)
            line.itemBtn:SetScript("OnClick", function()
                local bag, e = BagConsumables(), Entry(line)
                if #bag == 0 or not e then return end
                local idx = 0
                for i, it in ipairs(bag) do if it.item == e.item then idx = i end end
                SetItem(line, bag[idx % #bag + 1].item)
            end)
        end

        line.handDD = NewDropdown(line)
        if line.handDD then
            line.handDD:SetWidth(120)
            line.handDD:SetPoint("LEFT", LABEL_X + 194, 0)
            line.handDD:SetupMenu(function(_, root)
                for _, h in ipairs(HANDS) do
                    root:CreateRadio(T(h.name),
                        function() local e = Entry(line); return e ~= nil and e.target == h.key end,
                        function() local e = Entry(line); if e then e.target = h.key; Changed() end end)
                end
            end)
        else
            line.handBtn = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
            line.handBtn:SetSize(120, 22)
            line.handBtn:SetPoint("LEFT", LABEL_X + 194, 0)
            line.handBtn:SetScript("OnClick", function()
                local e = Entry(line)
                if e then e.target = (e.target == "main") and "off" or "main"; Changed() end
            end)
        end
        line.selfText = line:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        line.selfText:SetPoint("LEFT", LABEL_X + 200, 0)
        Loc:Bind(line.selfText, "на себя")

        line.minus = IconButton(line, MINUS, 16)
        line.minus:SetPoint("LEFT", LABEL_X + 320, 0)
        line.minText = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        line.minText:SetPoint("LEFT", line.minus, "RIGHT", 2, 0)
        line.minText:SetWidth(44)
        line.plus = IconButton(line, PLUS, 16)
        line.plus:SetPoint("LEFT", line.minText, "RIGHT", 2, 0)
        local function step(d)
            local e = Entry(line)
            if not e then return end
            e.minutes = math.max(0, math.min(L.CONSUME_MAX_MINUTES, (e.minutes or 0) + d))
            Changed()
        end
        line.minus:SetScript("OnClick", function() step(-1) end)
        line.plus:SetScript("OnClick", function() step(1) end)
        local tip = function(b)
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:AddLine(T("Обновлять, если осталось меньше"), 1, 1, 1, true)
            GameTooltip:Show()
        end
        for _, b in ipairs({ line.minus, line.plus }) do
            b:SetScript("OnEnter", tip)
            b:SetScript("OnLeave", HideTooltip)
        end

        line.up = IconButton(line, "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up", 22)
        line.up:SetPoint("LEFT", line.plus, "RIGHT", 6, 0)
        line.down = IconButton(line, "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up", 22)
        line.down:SetPoint("LEFT", line.up, "RIGHT", 0, 0)
        line.del = IconButton(line, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", 20)
        line.del:SetPoint("LEFT", line.down, "RIGHT", 2, 0)
        local function move(d)
            local q, i = ns.db.consumeQueue, line.index
            local j = i + d
            if not (q[i] and q[j]) then return end
            q[i], q[j] = q[j], q[i]
            Changed()
        end
        line.up:SetScript("OnClick", function() move(-1) end)
        line.down:SetScript("OnClick", function() move(1) end)
        line.del:SetScript("OnClick", function()
            table.remove(ns.db.consumeQueue, line.index)
            Changed()
        end)
        return line
    end

    Rebuild = function()
        local q = ns.db.consumeQueue or {}
        for i, e in ipairs(q) do
            local line = lines[i] or NewLine()
            lines[i] = line
            line.index = i
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(i - 1) * ROW_H)
            line:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
            line.num:SetText(i .. ".")
            local kind = e.item and ns.Consumables.ItemKind(e.item)
            local weapon = (e.item == nil) or kind == "weapon"
            if line.itemDD then
                -- надписи строки пересобираются здесь, в том числе при смене языка
                if line.itemDD.SetDefaultText then line.itemDD:SetDefaultText(T("Выберите предмет")) end
                if line.itemDD.GenerateMenu then pcall(line.itemDD.GenerateMenu, line.itemDD) end
            end
            if line.itemBtn then line.itemBtn:SetText(e.item and ns.Consumables.ItemName(e.item) or T("Выберите предмет")) end
            if line.handDD then
                line.handDD:SetShown(weapon)
                if line.handDD.GenerateMenu then pcall(line.handDD.GenerateMenu, line.handDD) end
            end
            if line.handBtn then
                line.handBtn:SetShown(weapon)
                line.handBtn:SetText(T(e.target == "off" and "Левая рука" or "Правая рука"))
            end
            line.selfText:SetShown(not weapon)
            line.minText:SetText(string.format(T("%d мин"), e.minutes or 0))
            line.up:SetEnabled(i > 1)
            line.down:SetEnabled(i < #q)
            line:Show()
        end
        for i = #q + 1, #lines do lines[i]:Hide() end
        emptyNote:SetShown(#q == 0)
        local top = #q * ROW_H + (#q == 0 and 22 or 0)
        addBtn:ClearAllPoints()
        addBtn:SetPoint("TOPLEFT", holder, "TOPLEFT", LABEL_X, -top - 4)
        local h = top + 32
        holder:SetHeight(h)
        -- раскладка страницы сама вызывает Refresh блока: перекладываем только при смене высоты (без петли)
        if block.h ~= h then
            block.h = h
            page:Relayout()
        end
    end

    addBtn:SetScript("OnClick", function()
        UISound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        ns.db.consumeQueue = ns.db.consumeQueue or {}
        table.insert(ns.db.consumeQueue, { target = "main", minutes = L.CONSUME_MINUTES.weapon })
        Changed()
    end)
    block.Refresh = function() if ns.db then Rebuild() end end
    Loc:OnChange(function() if ns.db then Rebuild() end end) -- «5 мин», «Выберите предмет» — на новом языке
    block.Finalize = function() if ns.db then Rebuild() end end
    self.queue = { add = addBtn, lines = lines, Rebuild = function() Rebuild() end }
    Options.queuePage = self
end

local function ConsumeMacroRow(p)
    local f = CreateFrame("Frame", nil, p.frame)
    f:SetSize(PAGE_W, 44)
    local label = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", LABEL_X, 0)
    Loc:Bind(label, "Макрос для панели")
    local b = CreateFrame("Button", nil, f)
    b:SetSize(36, 36)
    b:SetPoint("LEFT", CONTROL_X, 0)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local tab = L.TABS[L.TabIndex("consume")]
    local tex
    if tab and tab.iconItem and C_Item and C_Item.GetItemIconByID then
        local ok, t = pcall(C_Item.GetItemIconByID, tab.iconItem)
        if ok then tex = t end
    end
    icon:SetTexture(tex or (tab and tab.icon) or L.ICON_FALLBACK)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    local hint = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("LEFT", b, "RIGHT", 10, 0)
    hint:SetPoint("RIGHT", f, "RIGHT", -EDGE, 0)
    hint:SetJustifyH("LEFT")
    Loc:Bind(hint, "Перетащите на панель команд")
    local function Take()
        if ns.Consumables and ns.Consumables:PickupMacro() then UISound("IG_ABILITY_ICON_DROP") end
    end
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", Take)
    b:SetScript("OnClick", Take)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("Макрос расходников"))
        GameTooltip:AddLine(T("Нажатие с панели — как клик по значку: применяет следующий расходник. Работает и с геймпада. Иконка на панели — следующий расходник. Вне боя."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    p:Add(f, 44)
    return b
end

local function BuildPages()
    local p = NewPage(1) -- Общее
    p:Header("Основное", { open = true })

- Расходники
    p:Header("Основное", { open = true })
    p:Check("consumeEnabled", "Расходники одной кнопкой", {
        tooltip = "Значок на экране: клик применяет следующий нужный расходник из очереди. В бою не работает." })
    p:Check("consumeShowIcon", "Показывать значок на экране", { deps = { "consumeEnabled" },
        tooltip = "Без значка расходники применяются макросом с панели команд." })
    p:Slider("consumeSize", "Размер значка", { deps = { "consumeEnabled", "consumeShowIcon" } })
    ConsumeMacroRow(p)
    p:Note("Левый клик — применить, правый — пропустить. Shift + перетащить — сдвинуть.", 2)
    p:Header("Очередь", { open = true })
    p:Queue() -- выученные эффекты предметов (db.consumeLearned) перезаписываются при каждом применении — кнопка сброса не нужна

    for _, skill in ipairs(L.SKILLS) do
