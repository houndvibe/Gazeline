-- Targetline 2.0.0: сэйвы (вкладка «Сэйвы») — оверлей и звук, когда здоровье ниже порога и сэйв готов.
-- Кнопки сэйвов — в KickButtons.lua (защищённые кнопки на неймплейте цели).
-- Здоровье игрока в бою скрыто: тогда оверлей гасит игра по кривой (U.HealthCurveAlpha), а звук молчит —
-- аддон не знает, когда именно здоровье опустилось ниже порога. Звук — только вне боя, на переходе «нет → да».
local _, ns = ...
local L = ns.Logic
local U = ns.Util

local S = { ready = false, ids = {}, last = {}, inCombat = false }
ns.Saves = S

local events, ticker

-- Выученные ранги приёмов-сэйвов (у зелья — нет).
function S:UpdateSpells()
    for _, sv in ipairs(L.SAVES) do
        if not sv.item then self.ids[sv.key] = U.KnownSpell(sv.ids) end
    end
end

-- Состояние сэйва для L.SaveReady.
function S:State(key)
    local sv = L.FindSave(key)
    if not sv then return {} end
    if sv.item then
        local item = U.SaveItem(sv) -- 2.15.0: выбранное или лучшее из сумок
        if not (type(item) == "number" and item > 0) then return { item = 0, count = 0 } end
        return { item = item, count = U.ItemCount(item), onCooldown = U.ItemOnCooldown(item) }
    end
    local id = self.ids[key]
    -- 2.10.2: было «id and U.SpellCooldownReady(id) or nil» — ответ false («на перезарядке») превращался в nil
    -- («неизвестно» = готов), и сэйв-приём на перезарядке выглядел готовым и нажимался.
    local cooldownReady = nil
    if id then cooldownReady = U.SpellCooldownReady(id) end
    local noReagent = nil
    if id and sv.reagent then noReagent = U.NoReagent(sv.reagent) end -- 2.11.0: Исчезновение без порошка
    return { known = id ~= nil, id = id, cooldownReady = cooldownReady, noReagent = noReagent }
end

-- 2.10.2: для /tl debug — что игра говорит о перезарядке каждого сэйва и какой вид у кнопки.
function S:DebugInfo()
    local parts = { "saves: gcd=" .. tostring(U.GcdActive()) }
    local function v(x) return L.IsSecret(x) and "secret" or tostring(x) end
    for _, sv in ipairs(L.SAVES) do
        local st = self:State(sv.key)
        local raw = ""
        if sv.item then
            local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
            if f and st.item and st.item > 0 then
                local ok, a, b, c = pcall(f, st.item)
                raw = ok and (" cd=" .. v(a) .. "/" .. v(b) .. "/" .. v(c)) or " cd=err"
            end
        elseif st.id and C_Spell and C_Spell.GetSpellCooldown then
            local ok, info = pcall(C_Spell.GetSpellCooldown, st.id)
            if ok and type(info) == "table" then
                raw = " active=" .. v(info.isActive) .. " enabled=" .. v(info.isEnabled) .. " onGCD=" .. v(info.isOnGCD)
                    .. " dur=" .. v(info.duration)
            end
        end
        if sv.reagent then
            raw = raw .. " reagent=" .. v(U.ReagentCount(sv.reagent)) .. " economy=" .. tostring(U.ReagentEconomy())
        end
        parts[#parts + 1] = sv.key .. ":" .. L.SaveLook(sv, st) .. raw
    end
    return table.concat(parts, " | ")
end

function S:Ready(key)
    local sv = L.FindSave(key)
    return sv ~= nil and L.SaveReady(sv, self:State(key))
end

-- Оверлеи и звук всех сэйвов.
function S:Update()
    if not self.ready then return end
    local db = ns.db
    local O = ns.Overlay
    local frac = U.PlayerHealthFrac()
    local any = false
    for _, sv in ipairs(L.SAVES) do
        local key = sv.key
        if db.enabled and db[sv.enabledKey] then any = true end
        local cond = L.SaveCondition(db, key, frac, db[sv.enabledKey] and self:Ready(key))
        if O and O.ready then
            local prefix = key .. "Overlay"
            local allowed = db[prefix] and (self.inCombat or not db[prefix .. "Combat"])
            if allowed and cond ~= false then
                local threshold = db[key .. "ButtonHealth"]
                O:Set(key, true, cond == nil and function(region) U.HealthCurveAlpha(region, threshold) end or nil)
            else
                O:Set(key, false)
            end
        end
        if cond == true and self.last[key] == false and db[key .. "Sound"] then U.PlayAlert(db[key .. "SoundId"]) end
        self.last[key] = cond
    end
    -- пока сэйв включён — раз в 0.5 с: конец перезарядки приёма и зелья (события приходят не всегда)
    if ticker then ticker:SetShown(any) end
end

function S:Init()
    if self.ready then return end
    events = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED",
        "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN" }) do
        pcall(events.RegisterEvent, events, e)
    end
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do
        if events.RegisterUnitEvent then pcall(events.RegisterUnitEvent, events, e, "player")
        else pcall(events.RegisterEvent, events, e) end
    end
    events:SetScript("OnEvent", U.SafeHandler("saves event", function(_, event, unit)
        if (event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH") and unit ~= "player" then return end
        if event == "PLAYER_REGEN_DISABLED" then
            S.inCombat = true
        elseif event == "PLAYER_REGEN_ENABLED" then
            S.inCombat = false
        elseif event == "PLAYER_ENTERING_WORLD" then
            S.inCombat = InCombatLockdown and InCombatLockdown() or false
            S:UpdateSpells()
        elseif event == "SPELLS_CHANGED" then
            S:UpdateSpells()
        end
        S:Update()
    end))
    ticker = CreateFrame("Frame")
    local acc = 0
    ticker:SetScript("OnUpdate", U.SafeHandler("saves tick", function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.5 then return end
        acc = 0
        S:Update()
    end))
    ticker:Hide()
    self:UpdateSpells()
    self.ready = true
    self:Update()
end

return S
