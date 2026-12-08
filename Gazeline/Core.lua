-- Gazeline: сохранённые настройки, события, команды.
local addonName, ns = ...
local L = ns.Logic
local HUD = ns.HUD
local T = ns.T

local PREFIX = "|cffb36bffGazeline:|r "
function ns.Print(msg) print(PREFIX .. msg) end

local isRogue = false
local warnedNameplates = false

local events = CreateFrame("Frame")

local function SafeRegister(event)
    pcall(events.RegisterEvent, events, event)
end
local function SafeRegisterUnit(event, ...)
    if not pcall(events.RegisterUnitEvent, events, event, ...) then SafeRegister(event) end
end

local function CheckNameplates()
    if warnedNameplates then return end
    warnedNameplates = true
    local get = (C_CVar and C_CVar.GetCVarBool) or GetCVarBool
    if not get then return end
    local ok, on = pcall(get, "nameplateShowEnemies")
    if ok and on == false then
        ns.Print(T("полосы здоровья врагов выключены — аддону не к чему крепиться. ")
            .. T("Включите их клавишей V."))
    end
end

function ns.SetEnabled(value)
    ns.db.enabled = value and true or false
    ns.Options:Sync()
    if HUD.ready then HUD:Refresh() end
    ns.KickButtons:Refresh()
    ns.Saves:Update()
    ns.Print(value and T("включён.") or T("выключен."))
end

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= addonName then return end
    events:UnregisterEvent("ADDON_LOADED")

    -- 2.16.0: аддон переименован из Rock'nRogue. Если игрок переименовал старый файл настроек
    -- (RocknRogue.lua → Gazeline.lua), в нём лежит RocknRogueDB — берём его; старое имя больше не сохраняется.
    GazelineDB = L.AdoptLegacyDB(GazelineDB, RocknRogueDB)
    RocknRogueDB = nil
    local firstRun = L.IsFirstRun(GazelineDB) -- 0.25.0: настроек ещё нет — предложить готовый профиль
    GazelineDB = L.ApplyDefaults(GazelineDB)
    ns.db = GazelineDB
    if firstRun then
        L.ApplyPreset(ns.db, L.DEFAULT_PRESET, L.STOCK_PROFILES) -- 2.10.0: сразу с профилем по умолчанию
        ns.db.presetPending = true
    end
    ns.Locale:Apply(ns.db)
    local _, class = UnitClass("player")
    isRogue = (class == "ROGUE")
    ns.isRogue = isRogue -- 2.18.0: окно настроек и меню аддонов пишут «только для разбойника»
    ns.Options:Init()

    if not isRogue then
        SafeRegister("PLAYER_ENTERING_WORLD") -- 2.18.0: только чтобы один раз сказать, что аддон здесь выключен
        return
    end

    ns.Overlay:Init()
    HUD:Init()
    HUD:ApplyLayout()
    HUD:ApplyToggleBinding() -- 2.5.0: клавиша показа индикаторов
    ns.Minimap:Init()
    ns.KickButtons:Init()
    ns.Saves:Init() -- 2.0.0: оверлей и звук сэйвов

    SafeRegister("PLAYER_ENTERING_WORLD")
    SafeRegister("PLAYER_TARGET_CHANGED")
    SafeRegister("NAME_PLATE_UNIT_ADDED")
    SafeRegister("NAME_PLATE_UNIT_REMOVED")
    SafeRegister("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED") -- цель вернулась из-за спины: замерить полосу заново
    SafeRegister("PLAYER_REGEN_DISABLED")
    SafeRegister("PLAYER_REGEN_ENABLED")
    SafeRegister("SPELLS_CHANGED")
    SafeRegister("SPELL_UPDATE_USABLE")
    SafeRegister("SPELL_UPDATE_COOLDOWN") -- Shank: перезарядка
    SafeRegister("PLAYER_EQUIPMENT_CHANGED") -- Shank: оружие в левой руке
    SafeRegister("COMBO_TARGET_CHANGED")
    SafeRegisterUnit("UNIT_POWER_FREQUENT", "player")
    SafeRegisterUnit("UNIT_MAXPOWER", "player")
    SafeRegisterUnit("UNIT_DISPLAYPOWER", "player")
    SafeRegisterUnit("UNIT_AURA", "player", "target") -- 1.1.0: и цель — дебаффы для «Только если не действует»
    SafeRegisterUnit("UNIT_SPELLCAST_SUCCEEDED", "player") -- 1.1.0: своё применение Мясорубки — свой таймер баффа
    SafeRegisterUnit("UNIT_ATTACK_POWER", "player")
    -- Kick: каст цели начался / кончился / стал непрерываемым
    for _, e in ipairs(L.TARGET_CAST_EVENTS) do SafeRegisterUnit(e, "target") end
    SafeRegisterUnit("UNIT_HEALTH", "target", "player")
    SafeRegisterUnit("UNIT_MAXHEALTH", "target", "player")
    SafeRegister("SPELL_TEXT_UPDATE")
    SafeRegister("TRAIT_CONFIG_UPDATED")
    SafeRegister("UPDATE_STEALTH")
    SafeRegisterUnit("UNIT_FLAGS", "target")
    SafeRegister("BAG_UPDATE_DELAYED") -- реагент Ослепления
end

function handlers.PLAYER_ENTERING_WORLD()
    if not isRogue then -- 2.18.0: один раз на каждом персонаже другого класса
        events:UnregisterEvent("PLAYER_ENTERING_WORLD")
        if L.NonRogueNoticeDue(ns.db, UnitGUID and UnitGUID("player")) then
            ns.Print(T("работает только для разбойника — на этом персонаже выключен."))
        end
        return
    end
    HUD.inCombat = InCombatLockdown and InCombatLockdown() or false
    CheckNameplates()
    HUD:OnSpellsChanged()
    HUD:RefreshSoon()
    -- 0.25.0: первый запуск — окно выбора профиля (пока его не закрыли — и после /reload)
    if ns.db.presetPending and ns.Presets and not ns.Presets:IsShown() then ns.Presets:Show(true) end
end

-- Вход в незаметность и выход из неё (Незаметность, Исчезновение, Слиться с тенью).
function handlers.UPDATE_STEALTH()
    HUD:UpdateMarkers() -- 1.7.0: приёмы «только в незаметности»
end

function handlers.PLAYER_TARGET_CHANGED()
    HUD:OnTargetChanged()
end
function handlers.SPELL_UPDATE_USABLE() HUD:UpdateMarkers() end
for _, e in ipairs(L.TARGET_CAST_EVENTS) do handlers[e] = function() HUD:UpdateMarkers() end end
function handlers.SPELL_UPDATE_COOLDOWN() HUD:UpdateMarkers() end
function handlers.PLAYER_EQUIPMENT_CHANGED() HUD:UpdateMarkers() end
function handlers.COMBO_TARGET_CHANGED() HUD:UpdateCombo() end
function handlers.NAME_PLATE_UNIT_ADDED() HUD:RefreshSoon() end
function handlers.NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED() HUD:RefreshSoon() end
function handlers.NAME_PLATE_UNIT_REMOVED() HUD:RefreshSoon() end

function handlers.PLAYER_REGEN_DISABLED()
    HUD.inCombat = true
    HUD:ApplyLayout()
end

function handlers.PLAYER_REGEN_ENABLED()
    HUD.inCombat = false
    HUD:ApplyLayout()
    HUD:OnCombatEnded() -- 2.5.0: клавишу, назначенную в бою, ставим сейчас
end

function handlers.SPELLS_CHANGED() HUD:OnSpellsChanged() end

function handlers.UNIT_POWER_FREQUENT(_, powerToken)
    if powerToken == "COMBO_POINTS" then
        HUD:UpdateCombo()
    else
        HUD:UpdatePower()
    end
end

function handlers.UNIT_MAXPOWER()
    HUD:UpdateCost()
    HUD:UpdatePower()
end

function handlers.UNIT_DISPLAYPOWER() HUD:Refresh() end

-- Poised и подобные эффекты меняют цену удара через ауры.
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit == "player" then HUD:OnPlayerCast(spellID) end
end
function handlers.UNIT_AURA(unit)
    if unit == "target" then HUD:UpdateMarkers() else HUD:UpdateCost() end -- 1.1.0: дебафф на цели
end
function handlers.BAG_UPDATE_DELAYED() HUD:UpdateMarkers() end -- 1.7.0: реагент Ослепления
-- 1.7.0: цель вступила в бой / вышла из боя (Ошеломление)
function handlers.UNIT_FLAGS(unit) if unit == "target" then HUD:UpdateMarkers() end end

-- Урон Потрошения: здоровье цели, сила атаки, описание заклинания и таланты.
local function OnHealth(unit)
    if unit == "target" then HUD:UpdateDamage() end
    if unit == "player" then HUD:UpdatePlayerHealth() end
end
handlers.UNIT_HEALTH = OnHealth
handlers.UNIT_MAXHEALTH = OnHealth
function handlers.UNIT_ATTACK_POWER(unit) if unit == "player" then HUD:UpdateDamage() end end
function handlers.SPELL_TEXT_UPDATE()
    ns.Damage:ResetSpell()
    HUD:UpdateDamage()
end
function handlers.TRAIT_CONFIG_UPDATED() HUD:OnSpellsChanged() end

-- Под защитой (0.23.8): ошибка обработчика — в журнал (/gz debug), а не окном при каждом событии.
events:SetScript("OnEvent", function(_, event, ...)
    local handler = handlers[event]
    if handler then ns.Util.Safe(event, handler, ...) end
end)
events:RegisterEvent("ADDON_LOADED")

SLASH_GAZELINE1 = "/gz"
SLASH_GAZELINE2 = "/gazeline"
SLASH_GAZELINE3 = "/rr" -- 2.16.0: старая команда Rock'nRogue — по привычке
SlashCmdList.GAZELINE = function(msg)
    msg = strlower(strtrim(msg or ""))
    if msg == "on" then
        ns.SetEnabled(true)
    elseif msg == "off" then
        ns.SetEnabled(false)
    elseif msg == "debug" then
        local ov = ns.Overlay:Record("command") or ""
        for part in ov:gmatch("[^|]+") do ns.Print(strtrim(part)) end
        local pl = ns.HUD:Record("command") or ""
        for part in pl:gmatch("[^|]+") do ns.Print(strtrim(part)) end
        if ns.KickButtons and ns.KickButtons.Describe then -- 0.22: кнопки Kick на неймплейтах
            local kb = ns.KickButtons:Describe()
            ns.db.debugKickButtons = kb
            ns.Print(kb)
        end
        if ns.HUD.AuraDebugInfo then -- 1.1.0: видит ли аддон баффы / дебаффы (в бою)
            local ok, ad = pcall(ns.HUD.AuraDebugInfo, ns.HUD)
            ad = ok and ad or ("auras: error " .. tostring(ad))
            ns.db.debugAuras = ad
            for part in ad:gmatch("[^|]+") do ns.Print(strtrim(part)) end
        end
        if ns.Saves and ns.Saves.DebugInfo then -- 2.10.2: перезарядка сэйвов
            local ok, sd = pcall(ns.Saves.DebugInfo, ns.Saves)
            sd = ok and sd or ("saves: error " .. tostring(sd))
            ns.db.debugSaves = sd
            for part in sd:gmatch("[^|]+") do ns.Print(strtrim(part)) end
        end
        local log = type(ns.db.errorLog) == "table" and ns.db.errorLog or {} -- 0.23.8: пойманные ошибки
        if #log > 0 then
            local total = 0
            for _, e in ipairs(log) do total = total + (tonumber(e.count) or 0) end
            ns.Print(string.format(T("ошибок в журнале: %d (последняя: %s)"), total, tostring(log[#log].msg)))
        end
    elseif msg == "firstrun" then -- 2.13.0: увидеть аддон как новый игрок (настройки — в резервную копию)
        ns.Options.Confirm(T("Запустить аддон как в первый раз? Настройки и свои профили сохранятся в резервной копии, вернуть их — /gz restore. Интерфейс перезагрузится."), function()
            L.StashForFirstRun(ns.db)
            local reload = (C_UI and C_UI.Reload) or ReloadUI
            if reload then reload() end
        end)
    elseif msg == "restore" then -- 2.13.0: вернуть настройки после /gz firstrun
        if type(ns.db[L.FIRST_RUN_BACKUP]) ~= "table" then
            ns.Print(T("резервной копии нет — нечего возвращать."))
        else
            ns.Options.Confirm(T("Вернуть настройки и профили из резервной копии? Текущие настройки заменятся. Интерфейс перезагрузится."), function()
                if not L.RestoreFromBackup(ns.db) then return end
                local reload = (C_UI and C_UI.Reload) or ReloadUI
                if reload then reload() end
            end)
        end
    elseif msg == "toggle" then -- 2.5.0: то же, что клавиша показа индикаторов
        if HUD.ready then HUD:ToggleKeyShown() end
    elseif msg == "presets" then -- 0.25.0: окно выбора готового профиля
        if not isRogue then ns.Print(T("работает только для разбойника.")) end
        ns.Presets:Show(false)
    elseif msg == "minimap" then
        ns.db.minimapHide = not ns.db.minimapHide
        ns.Minimap:Update()
        ns.Options:Sync()
        ns.Print(ns.db.minimapHide and T("кнопка у миникарты скрыта.") or T("кнопка у миникарты показана."))
    else
        if not isRogue then ns.Print(T("работает только для разбойника.")) end
        ns.Options:Open()
    end
end
