-- Targetline: кнопки на неймплейтах.
--  • 0.22: Kick у полосы каста каждого кастующего врага. Клик: выбрать врага целью и применить Kick
--    (макрос «/target nameplateN» + «/cast Пинок»).
--  • 0.23: у полосы здоровья героя (она в HUD над целью) — «Ускользание» и лечебное зелье на выбор.
--    2.0.0: все сэйвы (L.SAVES: + «Исчезновение», «Спринт») — у выбранной полосы, при здоровье ниже порога.
--
-- Ограничения игры, вокруг которых всё устроено:
--  • Нажимать за игрока может только защищённая кнопка (SecureActionButtonTemplate). В бою аддону нельзя её
--    создавать, показывать, прятать, двигать, менять ей действие и включать / выключать мышь.
--  • Поэтому кнопки создаются вне боя, по набору на рамку неймплейта NamePlateN (она защищённая — кнопки внутри
--    неё ничего не ломают) и показываются и прячутся вместе с неймплейтом — это делает игра. Привязаны они к самой
--    рамке неймплейта, а не к полосам: защищённая кнопка, привязанная к полосе, запретила бы игре и HUD двигать
--    эту полосу в бою. Место считается вне боя: полоса каста — как её ставит игра, полоса здоровья героя —
--    по раскладке HUD (L.PlayerHealthCenterY).
--  • Сама кнопка всегда невидима. Картинку несёт обычная рамка face — её можно показывать и прятать в бою.
--    Пока кнопка не нужна, поверх лежит невидимый «щит» blocker (обычная рамка с мышью): клик попадает в него.
--  • Макрос Kick привязан к токену nameplateN, который был у рамки вне боя. Если в бою игра отдаст рамку врагу
--    с другим токеном, Kick этой рамки до конца боя закрыт щитом — чтобы не пнуть не того.
--  • Кнопки сэйвов видны только на неймплейте текущей цели (там, где HUD).
local _, ns = ...
local L = ns.Logic
local U = ns.Util

local K = { recs = {}, byUnit = {}, count = 0, mismatches = 0, deferred = 0 }
ns.KickButtons = K

local POINT_SIZE = 20 -- как в HUD: родной размер комбо-поинта
local events, ticker
-- 1.1.0: кнопки всех приёмов (L.SKILL_KEYS) и сэйвов-приёмов (2.0.0): выученный ранг, название на языке клиента, значок
local spells = {}
local applied = {} -- кнопка → что поставлено вне боя (размер, место, действие)

local function Locked() return InCombatLockdown and InCombatLockdown() or false end

local function SkillOn(key)
    local db = ns.db
    return db and db.enabled and db[key .. "Enabled"] and db[key .. "Button"] and spells[key] and spells[key].name ~= nil
        and true or false
end
local function KickOn() return SkillOn("kick") end
local function AnySkillOn()
    for _, key in ipairs(L.SKILL_KEYS) do if SkillOn(key) then return true end end
    return false
end
-- 2.0.0: кнопка сэйва — сэйв включён, кнопка включена, приём выучен (2.15.0: предмет — всегда: нет его — серая)
local function SaveOn(key)
    local db = ns.db
    local sv = L.FindSave(key)
    if not (db and db.enabled and sv and db[sv.enabledKey] and db[key .. "Button"]) then return false end
    if sv.item then return true end
    return spells[key] ~= nil and spells[key].name ~= nil
end
local function AnySaveOn()
    for _, key in ipairs(L.SAVE_KEYS) do if SaveOn(key) then return true end end
    return false
end
local function AnyOn() return AnySkillOn() or AnySaveOn() end

local function Num(v, default)
    v = tonumber(v)
    if v == nil or L.IsSecret(v) then return default end
    return v
end

local function SetupOptions()
    return type(NamePlateSetupOptions) == "table" and NamePlateSetupOptions or {}
end

-- Каст юнита: (кастует?, notInterruptible). Данные каста врага скрыты — смотрим только, есть ли ответ.
local function UnitCast(unit)
    if UnitCastingInfo then
        local ok, name, _, _, _, _, _, _, locked = pcall(UnitCastingInfo, unit)
        if ok and L.CastPresent(name) then return true, locked end
    end
    if UnitChannelInfo then
        local ok, name, _, _, _, _, _, locked = pcall(UnitChannelInfo, unit)
        if ok and L.CastPresent(name) then return true, locked end
    end
    return false
end

local function Hostile(unit)
    if UnitExists and not UnitExists(unit) then return false end
    if not UnitCanAttack then return true end
    local ok, can = pcall(UnitCanAttack, "player", unit)
    if not ok then return false end
    if L.IsSecret(can) then return true end
    return can and true or false
end

-- Готов ли Kick: перезарядка и энергия (nil — неизвестно).
local function KickReady()
    local kickID = spells.kick and spells.kick.id
    local aff
    if C_Spell and C_Spell.IsSpellUsable and kickID then
        local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, kickID)
        if ok then aff = L.AffordableFromUsable(usable, noPower) end
    end
    return L.KickReady(U.SpellCooldownReady(kickID), aff)
end

-- Выучены ли приёмы и как они называются на языке клиента (для действий кнопок).
local function SpellInfo(ids)
    local id = U.KnownSpell(ids)
    local info = { id = id }
    if id then
        info.name = U.SpellName({ id }) or U.SpellName(ids)
        if C_Spell and C_Spell.GetSpellTexture then
            local ok, tex = pcall(C_Spell.GetSpellTexture, id)
            if ok and tex and not L.IsSecret(tex) then info.icon = tex end
        end
    end
    return info
end

function K:UpdateSpell()
    for _, sv in ipairs(L.SAVES) do
        if not sv.item then spells[sv.key] = SpellInfo(sv.ids) end
    end
    if ns.Saves and ns.Saves.ready then ns.Saves:UpdateSpells() end -- готовность сэйва — общая с оверлеем
    for _, skill in ipairs(L.SKILLS) do
        local id
        for _, sid in ipairs(skill.ids) do
            if U.IsKnown(sid) then id = sid; break end
        end
        local info = { id = id }
        if id then
            info.name = U.SpellName({ id }) or U.SpellName(skill.ids)
            if C_Spell and C_Spell.GetSpellTexture then
                local ok, tex = pcall(C_Spell.GetSpellTexture, id)
                if ok and tex and not L.IsSecret(tex) then info.icon = tex end
            end
        end
        spells[skill.key] = info
    end
end

---------------------------------------------------------------------------
-- Кнопка: защищённая (невидимая) + картинка + щит
---------------------------------------------------------------------------
local function NewButton(plate, iconTex, withCount)
    K.count = K.count + 1
    local ok, btn = pcall(CreateFrame, "Button", "TargetlinePlateButton" .. K.count, plate, "SecureActionButtonTemplate")
    if not (ok and btn) then return nil end
    btn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    -- слой — как у HUD (неймплейт в WORLD, ниже всего): иначе кнопка под полосами при любом уровне (0.23.9)
    btn:SetFrameStrata(L.PLATE_STRATA)
    btn:SetFrameLevel((plate.GetFrameLevel and plate:GetFrameLevel() or 0) + L.PLATE_BUTTON_LEVEL)

    -- картинка: как у кнопок панели действий (иконка под маской, родная рамка, фон). Между кнопкой и картинкой —
    -- рамка gate: на неё игра ставит прозрачность по скрытому условию «засечка видна» (1.1.0).
    local gate = CreateFrame("Frame", nil, btn)
    gate:SetAllPoints()
    local art = U.NewIconFace(gate, iconTex, withCount)
    local face, icon, border, count = art.face, art.icon, art.border, art.count
    -- ховер и нажатие (анимация — только картинка, кнопку не трогает: можно и в бою)
    -- (под защитой: ошибка — в журнал, не окном; «мышь над кнопкой» — по своему флагу: мерить кнопку на
    -- неймплейте игра не даёт, 0.23.8)
    btn:HookScript("OnEnter", U.SafeHandler("kick enter", function() art.Enter() end))
    btn:HookScript("OnLeave", U.SafeHandler("kick leave", function() art.Leave(); art.Up(false) end))
    btn:HookScript("OnMouseDown", U.SafeHandler("kick down", function(_, button)
        if button == "LeftButton" then art.Down() end
    end))
    btn:HookScript("OnMouseUp", U.SafeHandler("kick up", function(_, button)
        if button == "LeftButton" then art.Up(art.hovered == true) end
    end))

    -- щит от кликов, пока кнопка не нужна
    local blocker = CreateFrame("Frame", nil, btn)
    blocker:SetAllPoints()
    blocker:SetFrameLevel(btn:GetFrameLevel() + 5)
    blocker:EnableMouse(true)

    face:Hide()
    return { btn = btn, gate = gate, face = face, icon = icon, border = border, blocker = blocker, count = count, art = art,
        look = "hide" }
end

-- 2.9.0: часы перезарядки на кнопке сэйва — родная рамка Cooldown игры (затемнение по кругу и цифры, если они
-- включены в настройках игры). Время перезарядки приёма в бою скрыто от аддона — его передаём игре объектом
-- длительности (C_Spell.GetSpellCooldownDuration), она и рисует. Перезарядку зелья игра не скрывает.
local function NewCooldown(b)
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, b.face, "CooldownFrameTemplate")
    if not (ok and cd) then
        ok, cd = pcall(CreateFrame, "Cooldown", nil, b.face)
        if not (ok and cd) then return nil end
    end
    cd:SetAllPoints(b.icon)
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end -- затемнение по кругу, как часовая стрелка
    if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.75) end
    if cd.SetReverse then cd:SetReverse(false) end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
    cd:Hide()
    return cd
end

local function ShowSaveCooldown(b, sv, st)
    local cd = b and b.cd
    if not cd then return end
    local ok = false
    if sv.item then
        local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
        if f and st.item then
            local okC, start, duration = pcall(f, st.item)
            if okC and start and duration then ok = pcall(cd.SetCooldown, cd, start, duration) end
        end
    elseif st.id then
        if C_Spell and C_Spell.GetSpellCooldownDuration and cd.SetCooldownFromDurationObject then
            local okD, dur = pcall(C_Spell.GetSpellCooldownDuration, st.id, true)
            if okD and dur then ok = pcall(cd.SetCooldownFromDurationObject, cd, dur) end
        end
        if not ok and C_Spell and C_Spell.GetSpellCooldown then
            local okI, info = pcall(C_Spell.GetSpellCooldown, st.id)
            if okI and type(info) == "table" then ok = pcall(cd.SetCooldown, cd, info.startTime, info.duration) end
        end
    end
    cd:SetShown(ok and true or false)
end

local function HideSaveCooldown(b)
    if b and b.cd and b.cd:IsShown() then
        if b.cd.Clear then pcall(b.cd.Clear, b.cd) end
        b.cd:Hide()
    end
end

-- Картинка — над HUD (обычная рамка: слой и уровень можно менять и в бою). Уровень неймплейта игра меняет
-- сама, поэтому — от текущего уровня HUD при каждом показе.
local function RaiseFace(b)
    local strata, level = nil, nil
    if ns.HUD and ns.HUD.Level then strata, level = ns.HUD:Level() end
    if not level then return end
    if b.face:GetFrameStrata() ~= strata then b.face:SetFrameStrata(strata) end
    local want = level + L.PLATE_FACE_ABOVE_HUD
    if b.face:GetFrameLevel() ~= want then b.face:SetFrameLevel(want) end
end

-- Вид кнопки (можно и в бою: только незащищённые рамки). look: "hide" / "ready" / "grey".
local function SetLook(b, look)
    if not b then return end
    local was = b.look
    b.look = look
    if look == "hide" then
        if was ~= "hide" and b.art then b.art.Reset() end -- снова появится без следов ховера и нажатия
        b.face:Hide()
        b.blocker:Show()
        return
    end
    -- 2.9.0: сэйв на перезарядке («cooldown») или нечем («empty») — виден серым, но щит не пускает клик
    local blocked = look == "cooldown" or look == "empty"
    b.blocker:SetShown(blocked)
    if blocked and b.art then b.art.Leave(); b.art.Up(false) end
    RaiseFace(b)
    b.face:Show()
    local grey = look == "grey" or blocked
    b.icon:SetDesaturated(grey)
    b.icon:SetVertexColor(grey and 0.6 or 1, grey and 0.6 or 1, grey and 0.6 or 1)
    b.gate:SetAlpha(1)
    b.face:SetAlpha(1)
end

-- Размер, место, действие и видимость защищённой кнопки — только вне боя.
local function Place(b, key, size, point, plate, rel, x, y, shown, attrs)
    if not b or Locked() then return end
    if applied[b] ~= key then
        b.btn:SetSize(size, size)
        U.SizeIconFace(b.art, size)
        b.btn:ClearAllPoints()
        if point then b.btn:SetPoint(point, plate, rel, x, y) end
        for k, v in pairs(attrs or {}) do b.btn:SetAttribute(k, v) end
        applied[b] = key
    end
    b.btn:SetShown(shown and point ~= nil)
end

-- Всё для одного неймплейта; inCombat — по какой раскладке HUD ставить кнопки у полосы здоровья.
local function Setup(rec, inCombat)
    if Locked() then return false end
    local db = ns.db
    local o = SetupOptions()
    local castH = L.PlateHeights(db)

    if inCombat == nil then inCombat = ns.HUD and ns.HUD.inCombat or false end
    local _, enemyH = L.PreviewBar(db)
    local comboH = POINT_SIZE * (db.comboScale or 100) / 100
    local spacing = Num(o.castBarToHealthBarSpacing, 2)

    -- 1.1.0: кнопки приёмов — сдвиг от середины выбранной полосы (раньше только Kick — от кастбара, 0.23.7)
    for _, key in ipairs(L.SKILL_KEYS) do
        local b = rec.skills[key]
        if b then
            local size = db[key .. "ButtonSize"] or 28
            local center = L.BarCenterY(db, db[key .. "ButtonBar"], comboH, inCombat, castH, spacing, enemyH)
            local bp, br, bx, by = L.SkillButtonAnchor(center, db[key .. "ButtonX"], db[key .. "ButtonY"])
            Place(b, table.concat({ size, tostring(bp), tostring(br), tostring(bx), tostring(by) }, ":"), size, bp, rec.plate,
                br, bx, by, SkillOn(key), { type = "macro" })
            local info = spells[key]
            b.icon:SetTexture((info and info.icon) or L.ICON_FALLBACK)
        end
    end

    -- 2.0.0: сэйвы — тоже у выбранной полосы (по умолчанию — у вашего здоровья), сдвиг от её середины
    local iconOf = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    for _, sv in ipairs(L.SAVES) do
        local key, b = sv.key, rec.saves[sv.key]
        if b then
            local size = db[key .. "ButtonSize"] or 28
            local center = L.BarCenterY(db, db[key .. "ButtonBar"] or "health", comboH, inCombat, castH, spacing, enemyH)
            local bp, br, bx, by = L.SkillButtonAnchor(center, db[key .. "ButtonX"], db[key .. "ButtonY"])
            local attrs, what
            local itemID = sv.item and U.SaveItem(sv) -- 2.15.0: выбранное или лучшее из сумок
            if sv.item then
                what = itemID and ("item:" .. itemID) or nil
                attrs = { type = "item", item = what }
            else
                what = spells[key] and spells[key].name
                attrs = { type = "spell", spell = what }
            end
            Place(b, table.concat({ size, tostring(bp), tostring(br), tostring(bx), tostring(by), tostring(what) }, ":"), size,
                bp, rec.plate, br, bx, by, SaveOn(key), attrs)
            local tex = spells[key] and spells[key].icon or sv.icon
            if sv.item and itemID and iconOf then
                local ok, t = pcall(iconOf, itemID)
                if ok and t then tex = t end
            end
            b.icon:SetTexture(tex)
        end
    end
    return true
end

-- Макросы кнопок приёмов: «выбрать врага целью и применить приём» (только вне боя).
local function SetMacro(rec, unit)
    if Locked() or type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return false end
    for _, key in ipairs(L.SKILL_KEYS) do
        local b = rec.skills[key]
        local macro = L.KickMacro(spells[key] and spells[key].name, unit)
        if b and macro then b.btn:SetAttribute("macrotext", macro) end
    end
    rec.unit = unit
    return true
end

local function TargetPlate()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target", issecure and issecure() or false)
    if ok and type(plate) == "table" then return plate end
    return nil
end

-- Состояние приёма для кнопки: active (засечка видна), lit (горит), outer / inner — скрытые условия.
-- Kick — по касту этого врага; остальные — из HUD (он над целью).
local function SkillState(key, unit)
    if key == "kick" then
        local casting, lockRaw = UnitCast(unit)
        local locked = L.CastLocked(lockRaw)
        local st = { active = casting and locked ~= true, lit = KickReady() }
        -- «нельзя сбить» скрыто: картинку прячет игра (кнопка при этом нажимается — проверить это аддон не может)
        if st.active and locked == "secret" then
            st.outer = function(region)
                if not (region.SetAlphaFromBoolean and pcall(region.SetAlphaFromBoolean, region, lockRaw, 0, 255)) then
                    region:SetAlpha(1)
                end
            end
        end
        return st
    end
    if ns.HUD and ns.HUD.SkillState then return ns.HUD:SkillState(key) end
    return { active = false }
end

-- Вид кнопок одного неймплейта по касту врага, цели и готовности.
function K:UpdateRec(rec, targetPlate, targetHostile)
    local unit = rec.shown
    local db = ns.db
    -- кнопки приёмов — только у текущей цели (Kick — с 0.23.5): у других появятся, когда игрок переключится на них
    local here = unit and rec.plate == targetPlate and not rec.mismatch and rec.unit == unit and Hostile(unit)
    local keyShown = ns.HUD and ns.HUD.keyShown -- 2.6.0: «по нажатию клавиши»: спрятана — как «не нужна» (щит)
    for _, key in ipairs(L.SKILL_KEYS) do
        local b = rec.skills[key]
        local look, inner, st = "hide", false, nil
        if b and here and SkillOn(key) and b.btn:IsShown() and not L.ButtonHiddenByKey(db, key, keyShown) then
            st = SkillState(key, unit)
            local show = db[key .. "ButtonShow"]
            if show == "always" and key ~= "kick" and not st.hidden then st.active, st.outer = true, nil end -- у Kick — пока враг кастует
            look, inner = L.SkillButtonLook(show, st.active, st.lit) -- 1.1.0: st.hidden (бафф висит) — кнопки нет при любом «Когда видна»
        end
        SetLook(b, look)
        if look ~= "hide" then
            if st.outer then st.outer(b.gate) end
            if inner and st.inner then st.inner(b.face) end
        end
    end

    -- сэйвы — только на неймплейте цели и при здоровье ниже порога; серые — на перезарядке (зелий нет)
    local isTarget = unit ~= nil and rec.plate == targetPlate and targetHostile
    local frac = U.PlayerHealthFrac()
    for _, sv in ipairs(L.SAVES) do
        local key, b = sv.key, rec.saves[sv.key]
        local want = L.HealthButtonWanted(db[key .. "ButtonHealth"], frac)
        local look = "hide"
        if b and isTarget and want ~= false and SaveOn(key) and b.btn:IsShown()
            and not L.ButtonHiddenByKey(db, key, keyShown) then
            local st = ns.Saves and ns.Saves:State(key) or {}
            if sv.item and b.count then b.count:SetText(st.count and tostring(st.count) or "") end
            look = L.SaveLook(sv, st) -- 2.9.0: «ready» / «cooldown» / «empty»
            if look == "cooldown" and b.look ~= "cooldown" then ShowSaveCooldown(b, sv, st) end
        end
        if look ~= "cooldown" then HideSaveCooldown(b) end
        SetLook(b, look)
        if look ~= "hide" and want == nil then U.HealthCurveAlpha(b.face, db[key .. "ButtonHealth"]) end
    end
end

local function Visible(rec)
    for _, key in ipairs(L.SKILL_KEYS) do
        local b = rec.skills[key]
        if b and b.look ~= "hide" then return true end
    end
    for _, b in pairs(rec.saves) do
        if b.look ~= "hide" then return true end
    end
    return false
end

function K:UpdateAll()
    local tp = TargetPlate()
    local th = tp ~= nil and Hostile("target")
    local any = false
    for _, rec in pairs(self.recs) do
        self:UpdateRec(rec, tp, th)
        if Visible(rec) then any = true end
    end
    -- пока кнопки видны — раз в 0.2 с: конец перезарядки, энергия, зелья (события приходят не всегда)
    if ticker then ticker:SetShown(any) end
end

---------------------------------------------------------------------------
-- Неймплейты
---------------------------------------------------------------------------
local function PlateFor(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit, issecure and issecure() or false)
    if ok and type(plate) == "table" then return plate end
    return nil
end

local function NewRec(plate)
    local rec = { plate = plate, skills = {}, saves = {} }
    for _, key in ipairs(L.SKILL_KEYS) do
        rec.skills[key] = NewButton(plate, (spells[key] and spells[key].icon) or L.ICON_FALLBACK)
        if not rec.skills[key] then return nil end
    end
    rec.kick = rec.skills.kick
    for _, sv in ipairs(L.SAVES) do
        rec.saves[sv.key] = NewButton(plate, (spells[sv.key] and spells[sv.key].icon) or sv.icon, sv.item)
        if not rec.saves[sv.key] then return nil end
        rec.saves[sv.key].cd = NewCooldown(rec.saves[sv.key]) -- 2.9.0: часы перезарядки
    end
    return rec
end

function K:OnPlateAdded(unit)
    if type(unit) ~= "string" then return end
    local plate = PlateFor(unit)
    if not plate then return end
    local rec = self.recs[plate]
    if not rec then
        if Locked() or not AnyOn() then
            if Locked() then self.deferred = self.deferred + 1 end -- рамка новая, а идёт бой: кнопки появятся после боя
            return
        end
        rec = NewRec(plate)
        if not rec then return end
        self.recs[plate] = rec
        Setup(rec)
    end
    if rec.shown and self.byUnit[rec.shown] == rec then self.byUnit[rec.shown] = nil end
    rec.shown = unit
    self.byUnit[unit] = rec
    if rec.unit ~= unit then
        if SetMacro(rec, unit) then
            rec.mismatch = false
        else
            rec.mismatch = true -- в бою макрос не поменять: кнопки приёмов этой рамки не работают до конца боя
            if AnySkillOn() then self.mismatches = self.mismatches + 1 end
        end
    else
        rec.mismatch = false
    end
    local tp = TargetPlate()
    self:UpdateRec(rec, tp, tp ~= nil and Hostile("target"))
    if Visible(rec) and ticker then ticker:Show() end
end

function K:OnPlateRemoved(unit)
    local rec = self.byUnit[unit]
    if not rec then return end
    self.byUnit[unit] = nil
    rec.shown = nil
    self:UpdateRec(rec, nil, false)
end

-- Все видимые неймплейты заново (вне боя: создать недостающие кнопки, поправить макросы).
function K:Rescan()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates, issecure and issecure() or false)
    if not (ok and type(plates) == "table") then return end
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or plate.unitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if type(unit) == "string" then self:OnPlateAdded(unit) end
    end
end

-- Настройки поменялись / бой кончился / заклинания изменились. inCombat — раскладка HUD для кнопок у полосы
-- здоровья (перед боем — боевая: PLAYER_REGEN_DISABLED приходит ещё до запрета).
function K:Refresh(inCombat)
    if not events then return end
    if not Locked() then
        self:UpdateSpell()
        for _, rec in pairs(self.recs) do
            Setup(rec, inCombat)
            if rec.shown and SetMacro(rec, rec.shown) then rec.mismatch = false end
        end
        self:Rescan()
    end
    self:UpdateAll()
end

-- HUD пересчитал засечки (энергия, поинты, окно Riposte…): кнопки приёмов у цели — заново.
function K:OnSkillStates()
    if not events then return end
    local any = false
    for _, key in ipairs(L.SKILL_KEYS) do
        if key ~= "kick" and SkillOn(key) then any = true end
    end
    if not any then return end
    local tp = TargetPlate()
    local rec = tp and self.recs[tp]
    if not rec then return end
    self:UpdateRec(rec, tp, Hostile("target"))
    if Visible(rec) and ticker then ticker:Show() end
end

function K:OnCast(unit)
    local rec = self.byUnit[unit]
    if not rec then return end
    local tp = TargetPlate()
    self:UpdateRec(rec, tp, tp ~= nil and Hostile("target"))
    if Visible(rec) and ticker then ticker:Show() end
end

-- /tl debug: сколько наборов кнопок, сколько врагов с ними, сколько раз рамка в бою досталась другому токену.
function K:Describe()
    local attached, kicks, health, skills = 0, 0, 0, 0
    for _, rec in pairs(self.recs) do
        if rec.shown then attached = attached + 1 end
        if rec.kick and rec.kick.look ~= "hide" then kicks = kicks + 1 end
        for key, b in pairs(rec.skills) do
            if key ~= "kick" and b.look ~= "hide" then skills = skills + 1 end
        end
        for _, b in pairs(rec.saves) do
            if b.look ~= "hide" then health = health + 1 end
        end
    end
    local kickID = spells.kick and spells.kick.id
    return "kickButtons=" .. self.count .. " plates=" .. attached .. " kick=" .. kicks .. " skills=" .. skills .. " health=" .. health
        .. " mismatch=" .. self.mismatches .. " deferred=" .. self.deferred
        .. " kickSpell=" .. tostring(kickID) .. ((spells.kick and spells.kick.name) and " named" or " noname")
        .. " evasion=" .. tostring(spells.evasion and spells.evasion.id) .. " potion=" .. tostring(ns.db and ns.db.potionItem)
        .. " on=" .. tostring(KickOn() and true or false) .. "/" .. tostring(SaveOn("evasion")) .. "/"
        .. tostring(SaveOn("potion")) .. "/" .. tostring(SaveOn("healthstone"))
        .. " items=" .. tostring(U.SaveItem(L.FindSave("potion"))) .. "/" .. tostring(U.SaveItem(L.FindSave("healthstone")))
end

function K:Init()
    if events then return end
    events = CreateFrame("Frame")
    for _, e in ipairs(L.TARGET_CAST_EVENTS) do pcall(events.RegisterEvent, events, e) end
    for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
        "SPELLS_CHANGED", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
        "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN" }) do
        pcall(events.RegisterEvent, events, e)
    end
    -- здоровье игрока — для порога кнопок сэйвов
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do
        if events.RegisterUnitEvent then pcall(events.RegisterUnitEvent, events, e, "player")
        else pcall(events.RegisterEvent, events, e) end
    end
    events:SetScript("OnEvent", U.SafeHandler("kick buttons event", function(_, event, unit)
        if event == "NAME_PLATE_UNIT_ADDED" then
            K:OnPlateAdded(unit)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            K:OnPlateRemoved(unit)
        elseif event == "PLAYER_REGEN_DISABLED" then
            K:Refresh(true)   -- ещё до запрета: кнопки у полосы здоровья — по боевой раскладке HUD
        elseif event == "PLAYER_REGEN_ENABLED" then
            K:Refresh(false)
        elseif event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
            K:Refresh()
        elseif event == "BAG_UPDATE_DELAYED" and not Locked() then
            K:Refresh() -- 2.15.0: лучшее зелье / камень здоровья могли смениться — кнопке нужен новый предмет
        elseif event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_USABLE" or event == "PLAYER_TARGET_CHANGED"
            or event == "BAG_UPDATE_DELAYED" or event == "BAG_UPDATE_COOLDOWN" then
            K:UpdateAll()
        elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
            if unit == "player" then K:UpdateAll() end
        elseif type(unit) == "string" and K.byUnit[unit] then
            K:OnCast(unit)
        end
    end))
    ticker = CreateFrame("Frame")
    local acc = 0
    ticker:SetScript("OnUpdate", U.SafeHandler("kick buttons tick", function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.2 then return end
        acc = 0
        K:UpdateAll()
    end))
    ticker:Hide()
    self:Refresh()
end
