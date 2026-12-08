-- Smoke test: loads the addon against stubbed WoW API. Run from project root.
-- Flags: SMOKE_SECRET (energy/combo/health hidden), SMOKE_NOUSABLE (no C_Spell.IsSpellUsable),
--        SMOKE_NODESC (no spell description -> table fallback)
local SECRET_MODE = (SMOKE_SECRET == true)
local NO_USABLE = (SMOKE_NOUSABLE == true)
local NO_DESC = (SMOKE_NODESC == true)
local unpack = table.unpack or unpack
local print_real = print
local origPcall = pcall
local caught = {}
pcall = function(f, ...)
    local r = { origPcall(f, ...) }
    if not r[1] then caught[#caught + 1] = tostring(r[2]) end
    return unpack(r)
end

-- Проверка перевода: любой русский текст, попавший на экран при английском языке аддона
CYR_LOG = {}
function CYR(where, v)
    if not SMOKE_CYR or type(v) ~= "string" then return end
    local nsx = SMOKE_NS
    if not (nsx and nsx.Locale and nsx.Locale.lang == (SMOKE_LANG or "en")) then return end
    if v:find("[" .. string.char(208, 209) .. "][" .. string.char(128) .. "-" .. string.char(191) .. "]") and not CYR_LOG[v] then CYR_LOG[v] = where end
end

local secretMT = {}
for _, mm in ipairs({ "__lt", "__le", "__add", "__sub", "__mul", "__div", "__unm", "__concat" }) do
    secretMT[mm] = function() error("operation on secret value (" .. mm .. ")") end
end
local SECRET = setmetatable({}, secretMT)
if SECRET_MODE then issecretvalue = function(v) return v == SECRET end end

local textures, ALL = {}, {}
local function makeRegion(kind)
    local o = { kind = kind, shown = true, width = 0, scripts = {}, alpha = 1 }
    local methods = {
        SetVertexColor = function(self, r, g, b, a) self.color = { r, g, b, a } end,
        SetTextColor = function(self, r, g, b) self.color = { r, g, b } end,
        SetColorTexture = function(self, r, g, b, a) self.colorTex = { r, g, b, a } end,
        SetBlendMode = function(self, m) self.blend = m end,
        SetStatusBarColor = function(self, r, g, b) self.barColor = { r, g, b } end,
        SetFormattedText = function(self, f, v) CYR("SetFormattedText", f); if v == SECRET then self.text = "secret-fmt" else self.text = string.format(f, v) end end,
        AddLine = function(self, t) CYR("Tooltip:AddLine", t) end,
        AddDoubleLine = function(self, a, b) CYR("Tooltip:AddDoubleLine", a); CYR("Tooltip:AddDoubleLine", b) end,
        SetDefaultText = function(self, t) CYR("SetDefaultText", t); self.defaultText = t end,
        SetWidth = function(self, w) self.width = w end,
        SetAtlas = function(self, a) self.atlas = a; return true end,
        SetTexture = function(self, t) self.atlas = nil; self.file = t; return true end,
        GetTexture = function(self) return self.file end,
        GetHeight = function(self) return self.height or 0 end,
        SetHeight = function(self, h) self.height = h end,
        GetWidth = function(self) return self.width end,
        SetSize = function(self, w) self.width = w end,
        GetFrameLevel = function(self) return self.level or 5 end,
        SetFrameLevel = function(self, l) self.level = l end,
        GetFrameStrata = function(self) return self.strata or "MEDIUM" end,
        SetFrameStrata = function(self, s) self.strata = s end,
        SetParent = function(self, p) self.parentSet = p end,
        GetParent = function(self) return self.parentSet or self.gateParent end,
        IsVisible = function(self) return self.shown end,
        IsShown = function(self) return self.shown end,
        IsMouseOver = function(self) return self.mouseOver == true end,
        GetAlpha = function(self) return self.alpha end,
        IsMouseEnabled = function(self) return self.mouse == true end,
        EnableMouse = function(self, v) self.mouse = v and true or false end,
        IsMouseClickEnabled = function(self) return self.mouse == true end,
        IsMouseMotionEnabled = function(self) return self.mouse == true end,
        SetMouseClickEnabled = function(self, v) self.mouse = v and true or false end,
        SetMouseMotionEnabled = function(self, v) self.mouse = (v and true) or self.mouse end,
        IsProtected = function(self) return self.protected == true end,
        GetChildren = function(self)
            local t = {}
            for _, f in ipairs(ALL) do if f.gateParent == self then t[#t + 1] = f end end
            return table.unpack(t)
        end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end,
        SetAlpha = function(self, a) self.alpha = a end,
        SetAlphaFromBoolean = function(self, v, t, f) self.alphaBool = { v, t, f }; self.alpha = "fromBool" end,
        GetChecked = function(self) return self.checked or false end,
        SetChecked = function(self, v) self.checked = v and true or false end,
        Click = function(self)
            self.checked = not self.checked
            if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end
        end,
        SetEnabled = function(self, v) self.enabled = v end,
        GetPoint = function(self) return "CENTER", UIParent, "CENTER", 12, 34 end,
        GetCenter = function() return 100, 100 end,
        GetRect = function(self) if self.rect then return table.unpack(self.rect) end end,
        GetEffectiveScale = function() return 1 end,
        GetTop = function(self) return self.top or 500 end,
        IsOwned = function() return false end,
        GetID = function(self) return self.id end,
        SetID = function(self, v) self.id = v end,
        GetValue = function(self) return self.value or 0 end,
        SetValue = function(self, v)
            if v == SECRET then self.secretValue = true; self.value = nil else self.secretValue = false; self.value = v end
        end,
        SetMinMaxValues = function(self, a, b)
            self.min = (a == SECRET) and "S" or a
            self.max = (b == SECRET) and "S" or b
        end,
        SetReverseFill = function(self, v) self.reverse = v end,
        SetText = function(self, t) CYR("SetText", t); self.text = t end,
        SetShadowOffset = function(self) self.isDmgText = true end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        HookScript = function(self, name, fn) self.hooks = self.hooks or {}; self.hooks[name] = fn end,
        SetAttribute = function(self, k, v)
            if InCombatLockdown() then ATTR_IN_COMBAT = (ATTR_IN_COMBAT or 0) + 1 end
            self.attrs = self.attrs or {}; self.attrs[k] = v
        end,
        GetAttribute = function(self, k) return self.attrs and self.attrs[k] end,
        GetName = function(self) return self.name end,
        CreateTexture = function(self)
            local t = makeRegion("Texture"); t.parent = self; textures[#textures + 1] = t; return t
        end,
        CreateMaskTexture = function() return makeRegion("Mask") end,
        SetBackdrop = function(self, b) self.backdrop = b end, -- 2.17.0: рамка «Подсказка» (BackdropTemplate)
        SetBackdropBorderColor = function(self, r, g, b, a) self.backdropBorder = { r, g, b, a } end,
        CreateFontString = function(self)
            local t = makeRegion("FontString"); t.parent = self; textures[#textures + 1] = t; return t
        end,
        GetStatusBarTexture = function(self)
            self.fill = self.fill or makeRegion("Texture"); return self.fill
        end,
        RegisterEvent = function(self, e) self.events = self.events or {}; self.events[e] = true end,
        RegisterUnitEvent = function(self, e) self.events = self.events or {}; self.events[e] = true end,
        UnregisterEvent = function(self, e) if self.events then self.events[e] = nil end end,
        Restart = function(self) self.restarts = (self.restarts or 0) + 1 end,
        Play = function(self) self.playing = true end,
        Stop = function(self) self.playing = false end,
        Pause = function(self) self.playing = false end,
        IsPlaying = function(self) return self.playing or false end,
        SetPoint = function(self, ...) self.lastPoint = { ... } end,
        SetScale = function(self, s) self.scale = s end,
        GetVerticalScrollRange = function() return 0 end,
        -- примерная высота текста: ~3 единицы ширины на байт (кириллица — 2 байта на букву), строка 12
        GetStringHeight = function(self)
            local w = (type(self.width) == "number" and self.width > 0) and self.width or 300
            return 12 * math.max(1, math.ceil(#(self.text or "") * (SMOKE_STRING_FACTOR or 3) / w))
        end,
        GetVerticalScroll = function() return 0 end,
        GetText = function(self) return self.text end,
    }
    return setmetatable(o, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) == "string" and k:match("^%u") then
            return function() return makeRegion("Stub") end
        end
        return nil
    end })
end

UIParent = makeRegion("Frame")
WorldFrame = makeRegion("Frame"); WorldFrame.width = 1920; WorldFrame.height = 1080
SMOKE_NOW = 1000
function GetTime() return SMOKE_NOW end
function IsStealthed() return SMOKE_STEALTH == true end
SLIDERS, DROPDOWNS = {}, {}
Minimap = makeRegion("Frame"); Minimap.width = 140
GameTooltip = makeRegion("Frame")
function GetCursorPosition() return 100, 300 end
MinimalSliderWithSteppersMixin = { Event = { OnValueChanged = 1 }, Label = { Left = 1, Right = 2 } }
function CreateMinimalSliderFormatter(_, fn) return fn end
function PanelTemplates_SetNumTabs(f, n) f.numTabs = n end
function PanelTemplates_SetTab(f, i) f.selectedTab = i end
StaticPopupDialogs = {}
ColorPickerFrame = { SetupColorPickerAndShow = function(self, info) self.info = info end,
    GetColorRGB = function() return 0, 1, 0 end }
-- Окно без поля — сразу «Да». С полем (hasEditBox) — окно в SMOKE_POPUP: проба вводит текст и жмёт «ОК» (ClickOk).
function StaticPopup_Show(name)
    local d = StaticPopupDialogs[name]
    if not d.hasEditBox then return d.OnAccept() end
    local dialog, ok, eb = { shown = true, which = name }, { enabled = true }, { text = "", focus = false }
    function dialog:Hide() self.shown = false end
    function dialog:GetEditBox() return eb end
    function dialog:GetButton1() return ok end
    function dialog:ClickOk() if not d.OnAccept(self) then self:Hide() end end
    function ok:SetEnabled(v) self.enabled = v and true or false end
    function eb:SetText(t) self.text = t; if d.EditBoxOnTextChanged then d.EditBoxOnTextChanged(self) end end
    function eb:GetText() return self.text end
    function eb:SetFocus() self.focus = true end
    function eb:GetParent() return dialog end
    dialog.ok, dialog.eb = ok, eb
    SMOKE_POPUP = dialog
    if d.OnShow then d.OnShow(dialog) end
end
C_AddOns = { GetAddOnMetadata = function() return "0.4.0" end }
YES, NO = "Да", "Нет"
function GetLocale() return SMOKE_CLIENT_LOCALE or "ruRU" end
local NO_TEMPLATES = (SMOKE_NOTEMPLATES == true)
local MISSING = { ButtonFrameTemplate = 1, MinimalSliderWithSteppersTemplate = 1, WowStyle1DropdownTemplate = 1,
    SettingsCheckboxTemplate = 1, PanelTabButtonTemplate = 1, MiniMapButtonTemplate = 1, RightSideTabTemplate = 1 }
function CreateFrame(kind, name, parent, template)
    local f0parent = parent
    if NO_TEMPLATES and MISSING[template] then error("Couldn't find inherited node: " .. template) end
    local f = makeRegion(kind); f.name = name; f.template = template; f.gateParent = f0parent
    ALL[#ALL + 1] = f
    if name then _G[name] = f end
    if kind == "CheckButton" then f.Text = makeRegion("FontString") end
    if kind == "PlayerModel" then
        MODEL_FRAME = f
        f.SetUnit = function(self, u) self.unit = u; SMOKE_MODEL_SETS = (SMOKE_MODEL_SETS or 0) + 1 end
        f.GetModelFileID = function(self)
            if not self.unit then return nil end
            if TARGET_MODEL_SECRET then return SECRET end
            return TARGET_MODEL_ID
        end
        f.ClearModel = function(self) self.unit = nil end
    end
    if template == "ButtonFrameTemplate" then f.Inset = makeRegion("Frame"); f.SetTitle = function(self, t) self.title = t end end
    if template == "MinimalSliderWithSteppersTemplate" then
        f.Init = function(self, v) self.value = v end
        f.RegisterCallback = function(self, ev, cb, owner) self.cb = cb; self.owner = owner end
        f.SetValue = function(self, v) self.value = v; if self.cb then self.cb(self.owner, v) end end
        SLIDERS[#SLIDERS + 1] = f
    end
    if template == "WowStyle1DropdownTemplate" then
        f.SetupMenu = function(self, gen)
            self.genFn = gen
            self.radios = {}
            local function menu()
                local m = {}
                m.CreateRadio = function(_, text, isSel, setSel)
                    CYR("menu radio", text)
                    local r = { text, isSel, setSel }
                    self.radios[#self.radios + 1] = r
                    return { SetOnEnter = function(_, fn) r.enter = fn end, SetOnLeave = function(_, fn) r.leave = fn end }
                end
                m.CreateButton = function(_, text) CYR("menu button", text); self.subs = (self.subs or 0) + 1; return menu() end
                m.SetScrollMode = function(_, h) self.scroll = h end
                return m
            end
            local root = menu()
            gen(self, root)
        end
        f.GenerateMenu = function(self) self.generated = (self.generated or 0) + 1 end
        f.IsMenuOpen = function(self) return self.menuOpen or false end
        DROPDOWNS[#DROPDOWNS + 1] = f
    end
    if template == "RightSideTabTemplate" then f.Icon = makeRegion("Texture") end
    if template == "RogueComboPointTemplate" then
        f.Setup = function(self) self.active = false end
        f.SetActive = function(self, v) assert(type(v) == "boolean"); self.active = v end
        f.SetActiveNoAnimation = function(self, v) assert(type(v) == "boolean"); self.active = v end
    end
    return f
end

Enum = { PowerType = { Energy = 3, ComboPoints = 4 }, LuaCurveType = { Step = 1 }, WeaponSlot = { MainHand = 0, OffHand = 1 } }
-- 0.18: расходники
SMOKE_BAG, SMOKE_ENCH, SMOKE_AURAS = {}, { [0] = {}, [1] = {} }, {}
SMOKE_MH, SMOKE_OH = 1001, 1002
ITEM_CLASS = { [6950] = { 0, 8 }, [1001] = { 2, 4 }, [1003] = { 2, 15 }, [1002] = { 2, 4 }, [6947] = { 0, 8 }, [8949] = { 0, 2 }, [2687] = { 0, 5 } }
ITEM_SPELL = { [8949] = 11328, [2687] = 433 }
function GetInventoryItemID(_, slot) if slot == 16 then return SMOKE_MH elseif slot == 17 then return SMOKE_OH end end
function IsShiftKeyDown() return SMOKE_SHIFT == true end
C_Item = {
    GetItemCount = function(id) return SMOKE_BAG[id] or 0 end,
    GetItemInfoInstant = function(id) local c = ITEM_CLASS[id]; if c then return id, "t", "s", "", 134400, c[1], c[2] end end,
    GetWeaponEnchantInfo = function(slot) return SMOKE_ENCH[slot] or {} end,
    GetItemSpell = function(id) local sp = ITEM_SPELL[id]; if sp then return "Spell" .. sp, sp end end,
    GetItemIconByID = function(id) return 100000 + id end,
    GetItemNameByID = function(id) return "Item" .. id end,
}
SMOKE_BAGSLOTS = { 6947, 8949, 2687, 1001 }
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #SMOKE_BAGSLOTS or 0 end,
    GetContainerItemID = function(bag, slot) if bag == 0 then return SMOKE_BAGSLOTS[slot] end end,
    GetItemCooldown = function(id) if SMOKE_ITEM_CD and SMOKE_ITEM_CD[id] then return GetTime() - 1, 60, 1 end return 0, 0, 1 end,
}
C_UnitAuras = {
    GetPlayerAuraBySpellID = function(sp) for _, a in ipairs(SMOKE_AURAS) do if a.spellId == sp then return a end end end,
    GetAuraDataByIndex = function(_, i) return SMOKE_AURAS[i] end,
    -- 1.1.0: дебаффы на цели («Только если не действует»)
    GetUnitAuraBySpellID = function(unit, sp)
        local list = unit == "player" and SMOKE_AURAS or SMOKE_TARGET_AURAS
        for _, a in ipairs(list or {}) do if a.spellId == sp then return a end end
    end,
}
function UnitClass() return "Разбойник", SMOKE_CLASS or "ROGUE" end -- 2.18.0: smoke_warrior — другой класс
function UnitExists() return true end
function UnitCanAttack() return true end
function InCombatLockdown() return SECRET_MODE or SMOKE_LOCKDOWN == true end
local energy, combo, health, maxHealth = 60, 3, 3000, 5000
local COMBO_PLAIN = (SMOKE_COMBOPLAIN == true)
function UnitPower(_, t)
    if t == 4 and COMBO_PLAIN then return combo end
    if SECRET_MODE then return SECRET end
    return t == 4 and combo or energy
end
function UnitPowerMax(_, t) return t == 4 and 5 or 100 end
function GetComboPoints() if SECRET_MODE and not COMBO_PLAIN then return SECRET end return combo end
local myHp, myMax = 300, 1000
function UnitHealth(u) if SECRET_MODE then return SECRET end if u == "player" then return myHp end return health end
function UnitHealthMax(u) if SECRET_MODE then return SECRET end if u == "player" then return myMax end return maxHealth end
function UnitHealthPercent(u, pred, curve)
    if curve == CurveConstants.ScaleTo100 then return SECRET_MODE and SECRET or myHp / myMax * 100 end
    if not (curve and curve.pts) then return nil end
    local res = curve.pts[1][2]
    local frac = (u == "player") and (myHp / myMax) or (health / maxHealth)
    for _, p in ipairs(curve.pts) do if frac >= p[1] then res = p[2] end end
    return res
end
function SMOKE_SET_TARGET_HP(v) health = v end
function SMOKE_SET_MY_HP(v) myHp = v end
TARGET_IS_PLAYER, TARGET_CLASS = false, "normal"
function UnitIsPlayer(u) if u == "target" then return TARGET_IS_PLAYER end return u == "player" end
function UnitClassification(u) return TARGET_CLASS end
TARGET_TYPE_ID, TARGET_TYPE_SECRET = 7, false
TARGET_MODEL_ID, TARGET_MODEL_SECRET = 119940, false
TARGET_NAME, TARGET_GUID = "Bandit", "Creature-0-1-2-3-100-A"
function UnitName(u) if u == "target" then return TARGET_NAME end return "Player" end
function UnitGUID(u) if u == "target" then return TARGET_GUID end return "Player-1" end
function UnitCreatureType(u)
    if TARGET_TYPE_SECRET then return SECRET, SECRET end
    return (TARGET_TYPE_ID == 7) and "Гуманоид" or "Зверь", TARGET_TYPE_ID
end
CurveConstants = { ScaleTo100 = { scale = true } }
function AbbreviateNumbers(v) if v == SECRET then return "S" end return tostring(v) end
function UnitAttackPower() return 1000, 0, 0 end
SHANK_KNOWN, SHANK_CD, SHANK_OFFHAND = true, false, true
RIPOSTE_WINDOW = false
KICK_CD = false
TARGET_CAST = nil -- nil | "cast" | "channel" | "locked" | "secretlocked"
function IsPlayerSpell(id) return id == 1752 or id == 31016 or (SHANK_KNOWN and id == 1329549) or (RIPOSTE_KNOWN ~= false and id == 14251) or id == 1769 or (SMOKE_EVASION and id == 5277) end
local function castReply(kind)
    if TARGET_CAST == nil or (kind == "cast") == (TARGET_CAST == "channel") then return nil end
    local name = SECRET_MODE and SECRET or "Огненный шар"
    local locked = (TARGET_CAST == "locked") or (TARGET_CAST == "secretlocked" and SECRET) or nil
    return name, locked
end
function UnitCastingInfo(unit)
    local name, locked = castReply("cast")
    if not name then return nil end
    return name, name, 1, 0, 1, false, "guid", locked, 133
end
function UnitChannelInfo(unit)
    local name, locked = castReply("channel")
    if not name then return nil end
    return name, name, 1, 0, 1, false, locked, 133
end
function OffhandHasWeapon() return SHANK_OFFHAND end
local function costOf(id) if id == 14251 then return 10 end if id == 1769 then return 25 end return (id == 31016) and 35 or 45 end
C_Spell = { GetSpellPowerCost = function(id) return { { type = 3, cost = costOf(id) } } end,
    GetSpellCooldown = function(id)
        if id == 1769 and KICK_CD then return { isActive = true, isOnGCD = false, duration = SECRET_MODE and SECRET or 10 } end
        if id == 1329549 and SHANK_CD then return { isActive = true, isOnGCD = false, duration = SECRET_MODE and SECRET or 10 } end
        return { isActive = false, isOnGCD = false, duration = 0 }
    end,
    GetSpellName = function(id) if id == 1329549 or id == 1329283 then return "Заточка" end if id == 1769 then return "Пинок" end if id == 5277 then return "Evasion" end return nil end }
if not NO_USABLE then
    C_Spell.IsSpellUsable = function(id)
        if id == 14251 and not RIPOSTE_WINDOW then return false, false end
        return energy >= costOf(id), energy < costOf(id)
    end
end
if not NO_DESC then
    C_Spell.GetSpellDescription = function()
        return "Завершающий удар:\n1 прием: 224-332 ед. урона\n2 приема: 394-502 ед. урона\n"
            .. "3 приема: 564-672 ед. урона\n4 приема: 734-842 ед. урона\n5 приемов: 904-1012 ед. урона."
    end
end
C_Texture = { GetAtlasInfo = function(name) return { width = 22, height = 22, name = name } end }
local plate = makeRegion("Frame")
local hbar = makeRegion("StatusBar"); hbar.width = 120
plate.UnitFrame = { HealthBarsContainer = makeRegion("Frame") }
plate.UnitFrame.HealthBarsContainer.healthBar = hbar
plate.UnitFrame.HealthBarsContainer.width = 205
hbar.height = 12
-- вкладки: ширина = длина текста * 6 + 20 (как TAB_SIDES_PADDING), maxWidth — как у игры
function PanelTemplates_TabResize(tab, padding, absoluteSize, minWidth, maxWidth)
    local w = #(tab.text or "") / 2 * 6 + 20 + (padding or 0)
    if maxWidth and w > maxWidth then w = maxWidth end
    tab.width = w
end
C_NamePlate = { GetNamePlateForUnit = function() return plate end, GetNamePlates = function() return { plate } end }
plate.strata, plate.level = "WORLD", 0
plate.IsForbidden = function() return false end
plate.IsProtected = function() return false end
plate.UnitFrame.GetFrameLevel = function(self) return self.level or 0 end
plate.UnitFrame.GetFrameStrata = function() return "WORLD" end
plate.UnitFrame.SetFrameLevel = function(self, l) self.level = l end
-- 0.19: кастбар и имя врага у неймплейта — с запоминанием точек привязки, как в игре
do
    local uf = plate.UnitFrame
    local function trackPoints(r)
        r.pts = {}
        r.ClearAllPoints = function(self) self.pts = {} end
        r.SetPoint = function(self, ...) self.lastPoint = { ... }; self.pts[#self.pts + 1] = { ... } end
        r.GetNumPoints = function(self) return #self.pts end
        -- как в игре: аддону читать точки привязки частей неймплейта нельзя
        r.GetPoint = function() error("Action[FrameMeasurement] failed because[Can't measure restricted regions]") end
        r.SetJustifyH = function(self, j) self.justify = j end
        r.GetJustifyH = function(self) return self.justify end
        return r
    end
    local cbc = trackPoints(makeRegion("Frame")); cbc.width, cbc.height = 181, 28
    cbc.GetParent = function() return uf end
    local hc = trackPoints(uf.HealthBarsContainer)
    local nm = trackPoints(makeRegion("FontString"))
    nm.GetLineHeight = function() return 11 end
    nm.GetParent = function() return hc end
    uf.CastBarsContainer, uf.name = cbc, nm
    uf.anchorCalls = 0
    -- настройки неймплейтов Forever: имя над полоской по центру
    NamePlateConstants = { NAME_ANCHOR_STYLES = { InsideHealthBar = 1, CenteredAboveHealthBar = 2, AboveHealthBar = 3 } }
    NamePlateSetupOptions = { insetWidth = 12, castBarToHealthBarSpacing = 2, healthBarToNameAboveSpacing = 2,
        unitNameAnchorStyle = 3, nameJustificationWhenAboveHealthBar = "CENTER", healthTextInsideBarWhenNameAboveHealthBar = true }
    -- как UpdateAnchors в игре: кастбар внизу, полоска здоровья на нём, имя над ней
    uf.UpdateAnchors = function(self)
        self.anchorCalls = self.anchorCalls + 1
        cbc:ClearAllPoints(); cbc:SetPoint("BOTTOMLEFT", uf, "BOTTOMLEFT", 12, 0); cbc:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -12, 0)
        hc:ClearAllPoints(); hc:SetPoint("BOTTOMLEFT", cbc, "TOPLEFT", 0, 2); hc:SetPoint("BOTTOMRIGHT", cbc, "TOPRIGHT", 0, 2)
        nm:ClearAllPoints(); nm.justify = "CENTER"; nm:SetPoint("BOTTOMLEFT", hc, "TOPLEFT", 0, 2); nm:SetPoint("RIGHT", hc, "RIGHT", 0, 0)
    end
    uf:UpdateAnchors(); uf.anchorCalls = 0
    hooksecurefunc = hooksecurefunc or function(t, k, fn)
        local orig = t[k]
        t[k] = function(...) local res = { orig(...) }; fn(...); return table.unpack(res) end
    end
    SMOKE_UF = uf
end
local timerDepth = 0
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function(_, f)
    if timerDepth > 3 then return end -- повторные таймеры (проверка перезарядки) не крутим бесконечно
    timerDepth = timerDepth + 1; f(); timerDepth = timerDepth - 1
end }
C_CVar = { GetCVarBool = function() return true end }
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGBA = function(c) return c.r, c.g, c.b, c.a end,
    GetRGB = function(c) return c.r, c.g, c.b end } end
C_CurveUtil = { CreateColorCurve = function()
    local pts = {}
    return { SetType = function() end, AddPoint = function(_, x, c) pts[#pts + 1] = { x, c } end, pts = pts }
end }
function UnitPowerPercent(_, t, _, curve)
    local pct = (t == 4) and (combo / 5) or (energy / 100)
    if curve == CurveConstants.ScaleTo100 then return SECRET_MODE and SECRET or pct * 100 end
    local res = curve.pts[1][2]
    for _, p in ipairs(curve.pts) do if pct >= p[1] then res = p[2] end end
    return res
end
local sounds = {}
function PlaySound(id) sounds[#sounds + 1] = id end
function PlaySoundFile(id) sounds[#sounds + 1] = "file:" .. tostring(id) end
Settings = {
    RegisterCanvasLayoutCategory = function() return { GetID = function() return 42 end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) OPENED = id end,
}
UISpecialFrames = {}
tinsert = table.insert
strlower = string.lower
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
SlashCmdList = {}
local printed = {}
print = function(...) local t = table.concat({ ... }, " "); CYR("chat", t); printed[#printed + 1] = t end

local ns = {}
SMOKE_NS = ns
for _, file in ipairs({ "Logic.lua", "StockProfiles.lua", "Locale.lua", "Locale_de.lua", "Locale_es.lua", "Locale_fr.lua", "Util.lua", "Damage.lua", "HUD.lua", "Overlay.lua", "Saves.lua", "KickButtons.lua", "Preview.lua", "Options.lua", "Presets.lua", "Minimap.lua", "Core.lua" }) do
    assert(loadfile("Targetline/" .. file))("Targetline", ns)
    -- 2.14.0: тексты, для которых нет перевода на проверяемый язык (de/es/fr) — показались бы по-английски
    if file == "Locale_fr.lua" then
        local Loc, orig = ns.Locale, ns.Locale.T
        MISS_LOG = {}
        Loc.T = function(text)
            local d = Loc[Loc.lang]
            if SMOKE_CYR and Loc.lang == SMOKE_LANG and type(text) == "string" and not (type(d) == "table" and d[text]) then MISS_LOG[text] = true end
            return orig(text)
        end
        ns.T = Loc.T
    end
end
local eventsFrame
for _, f in ipairs(ALL) do if f.scripts.OnEvent then eventsFrame = f end end
local function fire(ev, ...) eventsFrame.scripts.OnEvent(eventsFrame, ev, ...) end

-- probes
local function lines()
    local all = {}
    for _, t in ipairs(textures) do
        if t.color and t.atlas == "UI-HUD-CoolDownManager-Bar-Pip" then all[#all + 1] = t end
    end
    -- маркеры HUD создаются после предпросмотра, по порядку: ss, evis, riposte, kick, shank, gouge (1.2.0);
    -- до 1.2.0 здесь брались два последних — на деле Kick и Shank; оставлено так же, чтобы эталоны не поплыли
    return { all[#all - 7], all[#all - 6] } -- после Shank — ещё шесть засечек: Парализующий удар … Удар в спину (1.2.0–1.5.0)
end
local function fmtc(c) return c and string.format("%.2f,%.2f,%.2f", c[1], c[2], c[3]) or "nil" end
local function markers()
    local l = lines()
    return "ss=" .. fmtc(l[1] and l[1].color) .. " evis=" .. fmtc(l[2] and l[2].color)
end
local seg, dmgText, evisHolder
local function locate()
    for _, f in ipairs(ALL) do if f.reverse then seg = f end end
    for _, t in ipairs(textures) do if t.isDmgText then dmgText = t end end
    local l = lines()
    evisHolder = l[2] and l[2].parent and l[2].parent.gateParent
end
local function findKill()
    for _, f in ipairs(ALL) do
        if f.kind == "StatusBar" and type(f.min) == "number" and type(f.max) == "number" and f.max == f.min + 1 and f.min > 5 then
            return f
        end
    end
end
local function nativeState()
    local s = {}
    for _, f in ipairs(ALL) do
        if f.template == "RogueComboPointTemplate" then s[#s + 1] = (f.shown and "" or "h:") .. (f.active and "X" or "o") end
    end
    return table.concat(s, "", #s - 4, #s)
end
-- 0.24.6: числа урона больше нет — ищем любую видимую надпись вида «~123»
local function dmgNumber()
    for _, t in ipairs(textures) do
        if t.kind == "FontString" and t.shown ~= false and type(t.text) == "string" and t.text:find("^~%d") then return t.text end
    end
    return "none"
end
local function dmgState()
    local k = findKill()
    return string.format("seg[w=%s max=%s val=%s] number=%s kill[%s..%s val=%s]",
        tostring(seg and seg.width), tostring(seg and seg.max), tostring(seg and seg.value),
        dmgNumber(), tostring(k and k.min), tostring(k and k.max),
        k and (k.secretValue and "S" or tostring(k.value)) or "-")
end
local function evisVis()
    if not evisHolder then return "?" end
    return "evisHolder shown=" .. tostring(evisHolder.shown) .. " alpha=" .. tostring(evisHolder.alpha)
end
local function setAndFire(e, c)
    energy, combo = e, c
    fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
    fire("SPELL_UPDATE_USABLE")
    fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end
local function snd() return table.concat(sounds, " ") end
local function glowGates()
    local all = {}
    for _, t in ipairs(textures) do
        if t.file and tostring(t.file):find("UI%-CastingBar%-Spark") and not t.counted then
        -- слои свечения: шторка — родитель фрейма пульса
        local gate = t.parent and t.parent.gateParent
        if gate and all[#all] ~= gate then all[#all + 1] = gate end
    end
    end
    return all[#all - 7], all[#all - 6] -- HUD создаётся после предпросмотра; после Shank — ещё шесть засечек (1.2.0–1.5.0)
end
local function glowState()
    local a, b = glowGates()
    local function f(g) return g and (tostring(g.shown) .. "/" .. tostring(g.alpha)) or "?" end
    return "glow ss=" .. f(a) .. " evis=" .. f(b)
end

local mode = (NO_TEMPLATES and "NOTEMPLATES+" or "") .. (SECRET_MODE and "SECRET" or "PLAIN") .. (COMBO_PLAIN and "+COMBOPLAIN" or "") .. (NO_USABLE and "+NOUSABLE" or "") .. (NO_DESC and "+NODESC" or "")
local function out(s) print_real(mode .. " | " .. s) end

fire("ADDON_LOADED", "Targetline")
-- 2.18.0: персонаж другого класса — аддон выключен, но говорит об этом; дальше проверки разбойника не идут
if SMOKE_CLASS and SMOKE_CLASS ~= "ROGUE" then
    local before = #printed
    fire("PLAYER_ENTERING_WORLD")
    local first = printed[#printed]
    fire("PLAYER_ENTERING_WORLD")
    local afterTwo = #printed - before
    TargetlineDB.nonRogueNoticed = nil
    fire("PLAYER_ENTERING_WORLD") -- другой персонаж (отметки нет) — снова
    local afterNew = #printed - before
    local W = _G.TargetlineFrame
    local warn = W and W.nonRogueWarn
    local lines = {}
    if GameTooltip then
        local add = GameTooltip.AddLine
        GameTooltip.AddLine = function(self, t, ...) lines[#lines + 1] = t; if add then return add(self, t, ...) end end
        pcall(Targetline_OnAddonCompartmentEnter, nil, W)
        GameTooltip.AddLine = add
    end
    local ok = pcall(SlashCmdList.TARGETLINE, "")
    out("non-rogue: hud=" .. tostring(_G.TargetlineHUD ~= nil and _G.TargetlineHUD.shown) .. " chat once=" .. afterTwo
        .. " msg=" .. tostring(first) .. " | again for new char=" .. afterNew
        .. " | window warn=" .. tostring(warn and warn.text) .. " | tooltip=" .. tostring(lines[1])
        .. " | /tl ok=" .. tostring(ok) .. " errors=" .. tostring(#(TargetlineDB.errorLog or {}))
        .. " (expect hud false/nil, once=1, new char=2, red line in window and tooltip, no errors)")
    return
end
locate()
fire("PLAYER_ENTERING_WORLD")
do -- 0.25.0: первый запуск — окно выбора профиля; пропускаем его, чтобы дальше всё шло как раньше
    local PF = _G.TargetlinePresetFrame
    out("preset window on first run: pending=" .. tostring(TargetlineDB.presetPending) .. " shown=" .. tostring(PF and PF.shown)
        .. " rows=" .. tostring(ns.Presets.rows() and #ns.Presets.rows()) .. " head=" .. tostring(ns.Presets.head() and ns.Presets.head().text)
        .. " (expect true true 7 Добро пожаловать в Targetline!)")
    if PF then PF:Hide(); PF.scripts.OnHide(PF) end
    out("preset window skipped: pending=" .. tostring(TargetlineDB.presetPending) .. " (expect nil)")
end
do -- 2.10.0: первый запуск — сразу профиль по умолчанию; старые проверки ждут L.DEFAULTS — возвращаем их
    local L = ns.Logic
    local db = TargetlineDB
    out("first run default preset (2.10.0): " .. tostring(L.DEFAULT_PRESET) .. " vanish=" .. tostring(db.vanishEnabled)
        .. " potionHealth=" .. tostring(db.potionButtonHealth) .. " nameOffset=" .. tostring(db.nameOffset)
        .. " (expect Бой + индикации + сэйвы true 40 11)")
    L.ApplyProfile(db, {})
    if ns.HUD and ns.HUD.ApplyLayout then pcall(ns.HUD.ApplyLayout, ns.HUD) end
end
do -- 2.7.0: по умолчанию кнопки — по Caps Lock; старые проверки кнопок ждут видимых кнопок — «клавиша нажата»
    local db = TargetlineDB
    out("key defaults: enabled=" .. tostring(db.toggleKeyEnabled) .. " key=" .. tostring(db.toggleKey) .. " kick=" .. tostring(db.kickButtonOnKey)
        .. " evasion=" .. tostring(db.evasionButtonOnKey) .. " bars=" .. tostring(db.energyOnKey) .. "/" .. tostring(db.playerHealthOnKey)
        .. "/" .. tostring(db.comboOnKey) .. " name=" .. tostring(db.nameOnKey) .. " (expect true CAPSLOCK true true bars=true/true/true name=false)")
    out("key shown after login (2.10.1): " .. tostring(ns.HUD.keyShown) .. " (expect true)")
    ns.HUD.keyShown = true
end
energy, combo = 30, 0
fire("PLAYER_TARGET_CHANGED")
out("target: shown=" .. tostring(TargetlineHUD.shown) .. " seg found=" .. tostring(seg ~= nil))
out("c=0 " .. evisVis())
setAndFire(30, 2)
out("e=30 c=2 " .. glowState() .. " (ss must be alpha 0)")
out("e=30 c=2 " .. markers() .. " pts=" .. nativeState() .. " " .. evisVis())
out("   dmg (expect ~508): " .. dmgState())
setAndFire(40, 4)
out("e=40 c=4 " .. markers() .. " " .. evisVis() .. " sounds=" .. snd())
TargetlineDB.evisSound = true
setAndFire(30, 5)
setAndFire(40, 5)
out("e=30->40 c=5 (evis sound on) " .. markers() .. " " .. evisVis() .. " sounds=" .. snd())
out("   dmg (expect ~1108): " .. dmgState())
setAndFire(50, 5)
out("e=50 c=5 " .. glowState() .. " (ss alpha 1)")
out("e=50 c=5 " .. markers() .. " sounds=" .. snd())
health = 900
fire("UNIT_HEALTH", "target")
out("health=900 (kill expected) dmg: " .. dmgState())
TargetlineDB.evisMinCombo = 3
setAndFire(50, 3)
out("evisMinCombo=3, c=3 " .. markers() .. " " .. evisVis())
TargetlineDB.evisDamage = false
setAndFire(50, 3)
out("evisDamage off -> " .. dmgState() .. " (expect number=none)")
TargetlineDB.evisDamage = true
fire("SPELL_TEXT_UPDATE"); fire("TRAIT_CONFIG_UPDATED"); fire("UNIT_ATTACK_POWER", "player"); fire("UNIT_MAXHEALTH", "target")
fire("UNIT_AURA", "player"); fire("SPELLS_CHANGED"); fire("PLAYER_REGEN_DISABLED"); fire("PLAYER_REGEN_ENABLED")
fire("COMBO_TARGET_CHANGED")
SlashCmdList.TARGETLINE("off")
out("/tl off shown=" .. tostring(TargetlineHUD.shown))
SlashCmdList.TARGETLINE("on")
SlashCmdList.TARGETLINE("")
out("/tl opened=" .. tostring(OPENED) .. " shown=" .. tostring(TargetlineHUD.shown))
-- 0.4: окно, вкладки, приёмы, кнопка у миникарты
local W = TargetlineFrame
out("window: title=" .. tostring(W.title) .. " shown=" .. tostring(W.shown) .. " tabs=" .. tostring(W.numTabs) .. " selected=" .. tostring(W.selectedTab))
local preview
for _, f in ipairs(ALL) do if f.scripts.OnUpdate and f.parent == nil and f ~= TargetlineMinimapButton then preview = preview or (f.scripts.OnShow and f) end end
if preview then
    preview.scripts.OnShow(preview)
    for _ = 1, 40 do preview.scripts.OnUpdate(preview, 0.4) end
end
out("preview animated: " .. tostring(preview ~= nil))
if not NO_TEMPLATES then
local function isOffsetRow(r) return r and type(r.tooltip) == "string" and r.tooltip:find("Расстояние до соседа", 1, true) end
local offsetSlider, offsetCount = nil, 0
for _, f in ipairs(SLIDERS) do if isOffsetRow(f.owner) then offsetCount = offsetCount + 1; offsetSlider = offsetSlider or f end end
offsetSlider:SetValue(7.4)
out("offset sliders=" .. offsetCount .. " (expect 3); first -> energyOffset=" .. tostring(TargetlineDB.energyOffset) .. " (expect 7) old offset=" .. tostring(TargetlineDB.offset) .. " comboY=" .. tostring(TargetlineDB.comboY))
local function isLang(d) for _, r in ipairs(d.radios or {}) do if r[1] == "English" then return true end end end
local dd
for _, d in ipairs(DROPDOWNS) do if not dd and not isLang(d) and #(d.radios or {}) > 6 then dd = d end end -- 2.17.0: > 6 — мимо списка «Рамка» (6 стилей), к списку звуков
dd.radios[3][3]()
out("dropdown radios=" .. #dd.radios .. " pick #3 -> comboSoundId=" .. tostring(TargetlineDB.comboSoundId) .. " last sound=" .. tostring(sounds[#sounds]))
else
local plainSlider
for _, f in ipairs(ALL) do if f.kind == "Slider" and f.scripts.OnValueChanged and f.gateParent and type(f.gateParent.tooltip) == "string" and f.gateParent.tooltip:find("Расстояние до соседа", 1, true) then plainSlider = plainSlider or f end end
plainSlider.scripts.OnValueChanged(plainSlider, 9.6)
out("plain slider -> energyOffset=" .. tostring(TargetlineDB.energyOffset) .. " (expect 10)")
end
local tab6 = TargetlineFrameSideTab6
function SIDE_TIP(i)
    local st = _G["TargetlineFrameSideTab" .. i]
    if not (st and st.scripts.OnEnter) then return "none" end
    st.scripts.OnEnter(st)
    return tostring(GameTooltip.text) .. (st.shown and "" or "(hidden)")
end
out("bottom tabs=" .. tostring(W.numTabs) .. ": " .. tostring(TargetlineFrameTab1.text) .. "," .. tostring(TargetlineFrameTab4.text)
    .. "," .. tostring(TargetlineFrameTab5 and TargetlineFrameTab5.text) .. "," .. tostring(TargetlineFrameTab6 and TargetlineFrameTab6.text)
    .. " side9=" .. tostring(TargetlineFrameSideTab9) .. " (expect 5: Общее,Приёмы,Сэйвы,nil nil)")
-- 2.0.0: «Сэйвы» — пятая нижняя вкладка (страница 30)
do
    local t5 = TargetlineFrameTab5
    t5.scripts.OnClick(t5)
    out("bottom saves click: lastTab=" .. tostring(TargetlineDB.lastTab) .. " bottom selected=" .. tostring(W.selectedTab) .. " (expect 30 5)")
end
-- 1.6.0: столбик значков справа — зазор 6, прокрутка, когда не влезают
do
    local db, Lg = TargetlineDB, ns.Logic
    local keys = {}
    for _, sk in ipairs(Lg.SKILLS) do keys[#keys + 1] = sk.enabledKey end
    local saved = {}
    for i, k in ipairs(keys) do saved[i] = db[k]; db[k] = true end
    ns.Options:Sync()
    local function shownSide()
        local n, first = 0, nil
        for _, i in ipairs(Lg.TabsOnEdge(true)) do
            local st = _G["TargetlineFrameSideTab" .. i]
            if st and st.shown then n = n + 1; first = first or i end
        end
        return n, first
    end
    local up, down
    for _, f in ipairs(ALL) do
        if f.scripts and f.scripts.OnClick and f.textures and f.lastPoint and f.lastPoint[2] == W and f.lastPoint[3] == "TOPRIGHT" and f.lastPoint[1] == "TOP" then up = f end
    end
    local all, firstAll = shownSide()
    local s2 = TargetlineFrameSideTab17 -- второй значок (Удар в спину)
    local gap = s2 and s2.lastPoint and s2.lastPoint[5]
    local realCaps = Lg.SideTabCaps
    Lg.SideTabCaps = function() return 5, 4 end
    ns.Options:Sync()
    local few, firstFew = shownSide()
    local st5 = TargetlineFrameSideTab5
    if st5 and st5.scripts.OnMouseWheel then st5.scripts.OnMouseWheel(st5, -1) end
    local wheel, firstWheel = shownSide()
    ns.Options:SelectTab(8) -- Riposte — последний значок: прокрутится к нему
    local rev, firstRev = shownSide()
    local rip = TargetlineFrameSideTab8
    local ripShown, ripChecked = rip and rip.shown, rip and rip.checked
    Lg.SideTabCaps = realCaps
    for i, k in ipairs(keys) do db[k] = saved[i] end
    ns.Options:SelectTab(1); ns.Options:Sync()
    local after = shownSide()
    out("side tabs: all on shown=" .. all .. " first=" .. tostring(firstAll) .. " gap=" .. tostring(gap)
        .. " | cap 4: shown=" .. few .. " first=" .. tostring(firstFew) .. " | wheel down first=" .. tostring(firstWheel)
        .. " | select Riposte shown=" .. rev .. " riposte=" .. tostring(ripShown) .. " checked=" .. tostring(ripChecked)
        .. " | restored shown=" .. after
        .. " (expect 15 = window fits 16, more icons -> arrows; first=5 gap=-6 | 4 first=5 | first=15 | 4 true true | defaults)")
end
tab6.scripts.OnClick(tab6)
out("side tab 6 click: lastTab=" .. tostring(TargetlineDB.lastTab) .. " bottom selected=" .. tostring(W.selectedTab) .. " (expect 6, 0 — 2.0.0: у страницы приёма нижняя вкладка не горит)"
    .. " checked=" .. tostring(tab6.checked) .. " ss checked=" .. tostring(TargetlineFrameSideTab5.checked)
    .. " icon=" .. tostring(tab6.Icon.file) .. " tip=" .. SIDE_TIP(6) .. " point=" .. tostring(tab6.lastPoint and tab6.lastPoint[3]))
TargetlineFrameTab4.scripts.OnClick(TargetlineFrameTab4)
out("bottom Приёмы click: lastTab=" .. tostring(TargetlineDB.lastTab) .. " side 6 checked=" .. tostring(tab6.checked))
ns.Options:SelectTab(6)
-- выключить Потрошение через карточку на вкладке «Приёмы»
local cards = {}
for _, f in ipairs(ALL) do if f.scripts.OnMouseUp then cards[#cards + 1] = f end end
out("skill cards: n=" .. #cards .. " heights=" .. tostring(cards[1].height) .. "," .. tostring(cards[2].height) .. "," .. tostring(cards[3] and cards[3].height)
    .. " (taller than 62 when the note needs more lines)")
for _, t in ipairs(textures) do
    if t.parent == cards[3] and t.text then out("  card3 text w=" .. tostring(t.width) .. " h=" .. tostring(t:GetStringHeight()) .. " " .. t.text:sub(1, 30)) end -- отладка карточек
end
-- 1.6.0: разделы на вкладке «Приёмы» — «Общие» и «Бой» открыты по умолчанию; «Не изучен» у невыученных
do
    ns.Options:SelectTab(4)
    local bars = {}
    for _, f in ipairs(ALL) do
        if f.scripts and f.scripts.OnClick and type(f.text) == "table" and f.text.text then bars[f.text.text] = f end
    end
    local function names() local o = {} for _, n in ipairs({ "Общие", "Бой", "Ликвидация", "Скрытность" }) do o[#o + 1] = n .. "=" .. tostring(bars[n] and bars[n].shown) end return table.concat(o, " ") end
    local before = tostring(cards[1].shown) .. "/" .. tostring(cards[#cards].shown)
    bars["Общие"].scripts.OnClick(bars["Общие"])
    local closed = tostring(cards[1].shown) .. "/" .. tostring(cards[#cards].shown) .. " saved=" .. tostring(TargetlineDB.spoilers["skills:Общие"])
    bars["Общие"].scripts.OnClick(bars["Общие"])
    local reopened = tostring(cards[1].shown) .. " saved=" .. tostring(TargetlineDB.spoilers["skills:Общие"])
    local unknown = 0
    for _, t in ipairs(textures) do if t.text == "Не изучен" and t.shown ~= false then unknown = unknown + 1 end end
    out("skill sections: " .. names() .. " | open " .. before .. " | close Общие " .. closed .. " | reopen " .. reopened
        .. " | not learned labels=" .. unknown .. " (expect Общие=true Бой=true Ликвидация=true Скрытность=true | true/false (last card sits in Скрытность, closed by default) | false/false saved=false | true saved=nil | mock knows few spells)")
    ns.Options:SelectTab(6)
end
-- карточки идут в порядке L.SKILLS; с 1.5.0 вторая — Удар в спину, поэтому ищем Потрошение по ключу
local evisCard = 2
for i, sk in ipairs(ns.Logic.SKILLS) do if sk.key == "evis" then evisCard = i end end
cards[evisCard].scripts.OnMouseUp(cards[evisCard])
setAndFire(50, 5)
out("evis off: evisEnabled=" .. tostring(TargetlineDB.evisEnabled) .. " tab6 shown=" .. tostring(tab6.shown)
    .. " selected=" .. tostring(W.selectedTab) .. " " .. evisVis() .. " number=" .. dmgNumber())
cards[1].scripts.OnMouseUp(cards[1])
setAndFire(50, 5)
local l = lines()
out("ss off: ssEnabled=" .. tostring(TargetlineDB.ssEnabled) .. " ssHolder shown=" .. tostring(l[1] and l[1].parent.gateParent.shown))
local mb = TargetlineMinimapButton
out("minimap: exists=" .. tostring(mb ~= nil) .. " shown=" .. tostring(mb and mb.shown) .. " point=" .. tostring(mb and mb.lastPoint and string.format("%.1f,%.1f", mb.lastPoint[4], mb.lastPoint[5])))
mb.scripts.OnDragStart(mb); mb.scripts.OnUpdate(mb); mb.scripts.OnDragStop(mb)
out("minimap drag (cursor straight up) -> angle=" .. tostring(TargetlineDB.minimapAngle))
local before = TargetlineDB.enabled
mb.scripts.OnClick(mb, "RightButton")
out("minimap right click: enabled " .. tostring(before) .. " -> " .. tostring(TargetlineDB.enabled))
mb.scripts.OnClick(mb, "RightButton")
local wasShown = W.shown
mb.scripts.OnClick(mb, "LeftButton")
out("minimap left click: window " .. tostring(wasShown) .. " -> " .. tostring(W.shown))
Targetline_OnAddonCompartmentClick("Targetline", "LeftButton")
Targetline_OnAddonCompartmentEnter("Targetline", makeRegion("Button"))
Targetline_OnAddonCompartmentLeave()
out("compartment click: window -> " .. tostring(W.shown))
SlashCmdList.TARGETLINE("minimap")
out("/tl minimap -> hidden=" .. tostring(TargetlineDB.minimapHide) .. " button shown=" .. tostring(mb.shown))
W.scripts.OnDragStop(W)
out("window saved pos: " .. tostring(TargetlineDB.window and table.concat(TargetlineDB.window, ",")))
-- 0.24.5: сброс — пустой аддон; дальше пробам нужны значения по умолчанию — SMOKE_OLD_RESET (прежний сброс)
function SMOKE_OLD_RESET()
    local db = TargetlineDB
    local keepWindow, keepW, keepH = db.window, db.plateWidth, db.plateHeight
    for k, v in pairs(ns.Logic.DEFAULTS) do db[k] = v end
    db.layout = ns.Logic.DefaultLayout()
    db.window, db.plateWidth, db.plateHeight = keepWindow, keepW, keepH
    local realBlank = ns.Logic.BlankSettings
    ns.Logic.BlankSettings = function(d) return d end
    ns.Options:Reset()
    ns.Logic.BlankSettings = realBlank
end
TargetlineDB.evasionEnabled = true
StaticPopup_Show("TARGETLINE_RESET")
out("after reset: ss=" .. tostring(TargetlineDB.ssEnabled) .. " energy=" .. tostring(TargetlineDB.showEnergy)
    .. " castMove=" .. tostring(TargetlineDB.moveEnemyCast) .. " kickBtn=" .. tostring(TargetlineDB.kickButton)
    .. " minimapHide=" .. tostring(TargetlineDB.minimapHide) .. " window kept=" .. tostring(TargetlineDB.window ~= nil)
    .. " evasion=" .. tostring(TargetlineDB.evasionEnabled)
    .. " hud shown=" .. tostring(TargetlineHUD and TargetlineHUD.shown)
    .. " tab=" .. tostring(W.selectedTab) .. " tab6 shown=" .. tostring(tab6.shown)
    .. " (expect false false false false true true false; hud shown=true — пустая рамка, полосы скрыты)")
SMOKE_OLD_RESET()
local real = {}
for _, e in ipairs(caught) do if not e:find("Couldn't find inherited node", 1, true) then real[#real + 1] = e end end
-- 0.4.1: выравнивание, вид отметок, высота
local hudLines = lines()
local pipHolderHUD
for _, f in ipairs(ALL) do if f.scale and f.lastPoint and f.lastPoint[2] == TargetlineHUD then pipHolderHUD = f end end
TargetlineDB.comboAlign = "right"; TargetlineDB.energyHeight = 28; TargetlineDB.ssMarkerStyle = "line"
ns.HUD:ApplyLayout()
out("align right -> pip point=" .. tostring(pipHolderHUD and pipHolderHUD.lastPoint[1]) .. "; ss style line -> width=" .. tostring(hudLines[1] and hudLines[1].width)
    .. " atlas=" .. tostring(hudLines[1] and hudLines[1].atlas) .. "; evis style -> width=" .. tostring(hudLines[2] and hudLines[2].width) .. " atlas=" .. tostring(hudLines[2] and hudLines[2].atlas))
TargetlineDB.comboAlign = "left"; ns.HUD:ApplyLayout()
out("align left -> pip point=" .. tostring(pipHolderHUD and pipHolderHUD.lastPoint[1]))
do -- 0.18.11: свой отступ у комбо-поинтов
    local function pipY() return pipHolderHUD and pipHolderHUD.lastPoint[5] end
    local before = pipY()
    TargetlineDB.comboOffset = TargetlineDB.comboOffset + 20; ns.HUD:ApplyLayout()
    local after = pipY()
    TargetlineDB.comboOffset = TargetlineDB.comboOffset - 20; ns.HUD:ApplyLayout()
    out("comboOffset +20 -> pip y " .. tostring(before) .. " -> " .. tostring(after) .. " (expect |diff|=20/scale)")
end
-- Предпросмотр при самых больших настройках: масштаб должен уменьшиться, чтобы всё влезло.
local stageScales = {}
local stageW = ns.Logic.PreviewBar(TargetlineDB)
for _, f in ipairs(ALL) do if f.scale and f.width == stageW then stageScales[#stageScales + 1] = f end end
local stageF = stageScales[1]
TargetlineDB.energyOffset = 40; TargetlineDB.healthOffset = 40; TargetlineDB.comboOffset = 40; TargetlineDB.comboScale = 150; TargetlineDB.comboX = 80
ns.Options:Sync()
local bigScale = stageF and stageF.scale
TargetlineDB.energyOffset = 2; TargetlineDB.healthOffset = 3; TargetlineDB.comboOffset = 3; TargetlineDB.comboScale = 60; TargetlineDB.comboX = 0; TargetlineDB.energyHeight = 8
ns.Options:Sync()
out(string.format("preview scale: max settings=%.2f default=%.2f", bigScale or -1, stageF and stageF.scale or -1))
-- 0.4.3: цвет и яркость свечения
local swatch
for _, f in ipairs(ALL) do if f.kind == "Button" and f.width == 40 and f.scripts.OnClick then swatch = swatch or f end end
swatch.scripts.OnClick(swatch)
ColorPickerFrame.info.swatchFunc()
local gl = {}
for _, t in ipairs(textures) do if t.file and tostring(t.file):find("UI%-CastingBar%-Spark") then gl[#gl + 1] = t end end
local function c4(t) return t.color and string.format("%.2f,%.2f,%.2f,a%.2f", t.color[1], t.color[2], t.color[3], t.color[4]) or "nil" end
local hudSS = { gl[#gl - 23], gl[#gl - 22], gl[#gl - 21] } -- 1.2.0: последние три — свечение Парализующего удара
out("color pick -> ssGlowColor=" .. tostring(TargetlineDB.ssGlowColor) .. " HUD ss layers: " .. c4(hudSS[1]) .. " | " .. c4(hudSS[2]) .. " | " .. c4(hudSS[3]))
ColorPickerFrame.info.cancelFunc()
TargetlineDB.ssGlowBright = 300; ns.Options:Sync(); ns.HUD:ApplyLayout()
out("cancel -> " .. tostring(TargetlineDB.ssGlowColor) .. "; bright 300 -> layers " .. c4(hudSS[1]) .. " | " .. c4(hudSS[2]) .. " | " .. c4(hudSS[3]))
-- 0.7: здоровье игрока
do
    local bar
    for _, f in ipairs(ALL) do
        if f.barColor and f.max == (SECRET_MODE and "S" or 1000) and f.gateParent == TargetlineHUD then bar = f end
    end
    local txt
    for _, t in ipairs(textures) do if bar and t.parent == bar and t.kind == "FontString" then txt = t end end -- 2.17.1: у полосы теперь и текстуры рамки
    out("player hp: bar=" .. tostring(bar ~= nil) .. " value=" .. tostring(bar and (bar.secretValue and "S" or bar.value))
        .. " color=" .. fmtc(bar and bar.barColor) .. " text=" .. tostring(txt and txt.text) .. " shown=" .. tostring(txt and txt.shown))
    TargetlineDB.playerHealthText = "number"; ns.HUD:UpdatePlayerHealth()
    out("  number text=" .. tostring(txt and txt.text))
    TargetlineDB.playerHealthText = "none"; ns.HUD:UpdatePlayerHealth()
    out("  none shown=" .. tostring(txt and txt.shown))
    TargetlineDB.playerHealthText = "percent"
    out("  stack: health anchor y=" .. tostring(bar and bar.lastPoint and bar.lastPoint[5]))
end

-- 0.8: порядок элементов — стрелки, перетаскивание, привязка к краям полоски врага
do
    local ed = ns.Options.layoutEditor
    local it = ed and ed.items
    local function lay() return table.concat(TargetlineDB.layout, ",") end
    if it then
        it.energy.up.scripts.OnClick(it.energy.up)
        it.energy.up.scripts.OnClick(it.energy.up)
        it.health.down.scripts.OnClick(it.health.down)
        it.combo.down.scripts.OnClick(it.combo.down)
        out("layout arrows -> " .. lay() .. " (expect energy,name,combo,health,enemy,cast) up-disabled-top=" .. tostring(it.energy.up.enabled == false))
        local eBar, hBar, pip
        for _, f in ipairs(ALL) do
            if f.lastPoint and f.lastPoint[2] == TargetlineHUD then
                if f.scale then pip = f
                elseif f.barColor and f.max == (SECRET_MODE and "S" or 1000) then hBar = f
                elseif f.kind == "StatusBar" then eBar = eBar or f end
            end
        end
        local function pt(f) return f and f.lastPoint and (f.lastPoint[1] .. ">" .. f.lastPoint[3] .. " y=" .. tostring(f.lastPoint[5])) or "nil" end
        out("  hud anchors: energy " .. pt(eBar) .. " | health " .. pt(hBar) .. " | combo " .. pt(pip))
        -- перетаскивание: energy (место 1) тянем в самый низ
        local list = it.energy.gateParent
        list.top = 500
        GetCursorPosition = function() return 0, 500 - 10 end
        it.energy.scripts.OnDragStart(it.energy)
        GetCursorPosition = function() return 0, 500 - (5 * 28 + 10) end
        it.energy.scripts.OnUpdate(it.energy, 0.01)
        it.energy.scripts.OnDragStop(it.energy)
        GetCursorPosition = function() return 100, 300 end
        out("  drag energy to bottom -> " .. lay() .. " (expect name,combo,health,enemy,cast,energy)")
        TargetlineDB.showPlayerHealth = false; ns.Options:Sync()
        out("  health hidden -> checkbox=" .. tostring(it.health.cb.checked) .. " name grey=" .. tostring(it.health.name.color and it.health.name.color[1]))
        TargetlineDB.showPlayerHealth = true
        local def
        for _, f in ipairs(ALL) do if f.text == "По умолчанию" and f.scripts.OnClick then def = def or f end end
        if def then def.scripts.OnClick(def) end
        out("  default button -> " .. lay() .. " (expect combo,health,energy,name,enemy,cast)")
    else
        out("layout editor missing")
    end
end

-- 0.9: «Только в бою» у каждого элемента, спойлеры, предпросмотр под спойлером
do
    local eBar
    for _, f in ipairs(ALL) do
        if f.kind == "StatusBar" and f.lastPoint and f.lastPoint[2] == TargetlineHUD
            and f.max ~= (SECRET_MODE and "S" or 1000) then eBar = eBar or f end
    end
    TargetlineDB.energyCombatOnly = true
    ns.HUD.inCombat = false; ns.HUD:ApplyLayout()
    local outShown = eBar and eBar.shown
    ns.HUD.inCombat = true; ns.HUD:ApplyLayout()
    out("combat-only energy: out of combat shown=" .. tostring(outShown) .. " in combat shown=" .. tostring(eBar and eBar.shown)
        .. " hud shown=" .. tostring(TargetlineHUD.shown))
    TargetlineDB.energyCombatOnly = false; ns.HUD.inCombat = false; ns.HUD:ApplyLayout()

    local heightRow, toggle, layoutBar, previewBar
    for _, r in ipairs(ALL) do
        if r.labelText == "Высота полосы" then heightRow = heightRow or r end
        if r.SetExpanded and r.text and r.text.text == "Полоса энергии" then toggle = r end
        if r.SetExpanded and r.text and r.text.text == "Расположение" then layoutBar = r end
        if r.SetExpanded and r.text and r.text.text == "Предпросмотр" then previewBar = r end
    end
    ns.Options:SelectTab(2)
    local before = heightRow and heightRow.shown
    toggle.scripts.OnClick(toggle)
    out("spoiler: energy height row hidden=" .. tostring(before == false) .. " -> after click shown=" .. tostring(heightRow.shown)
        .. " saved=" .. tostring(TargetlineDB.spoilers["energy:Полоса энергии"]))
    local etext
    for _, t in ipairs(textures) do if t.kind == "FontString" and t.parent and t.parent.gateParent == TargetlineHUD
        and t.parent.max ~= (SECRET_MODE and "S" or 1000) and t.isDmgText then etext = etext or t end end
    ns.HUD:UpdatePower()
    out("energy text (number): " .. tostring(etext and etext.text) .. " shown=" .. tostring(etext and etext.shown))
    TargetlineDB.energyText = "percent"; ns.HUD:UpdatePower()
    out("  percent: " .. tostring(etext and etext.text))
    TargetlineDB.energyText = "none"; ns.HUD:UpdatePower()
    out("  none shown=" .. tostring(etext and etext.shown))
    TargetlineDB.energyText = "number"; ns.HUD:UpdatePower()
    toggle.scripts.OnClick(toggle)
    ns.Options:SelectTab(1)
    local list = ns.Options.layoutEditor.items.energy.gateParent
    local lb = list.shown
    layoutBar.scripts.OnClick(layoutBar)
    out("section: layout bar shown=" .. tostring(layoutBar.shown) .. " list hidden=" .. tostring(lb == false) .. " -> open shown=" .. tostring(list.shown))
    layoutBar.scripts.OnClick(layoutBar)
    ns.Options:SelectTab(30)
    out("saves tab: preview bar shown=" .. tostring(previewBar.shown))
    ns.Options:SelectTab(2)
    local wasOpen = previewBar.shown
    previewBar.scripts.OnClick(previewBar)
    out("preview bar on tab 2 shown=" .. tostring(wasOpen) .. " click -> previewOpen=" .. tostring(TargetlineDB.previewOpen))
    previewBar.scripts.OnClick(previewBar)
end

-- 0.11: «Остановить» в предпросмотре
do
    local box
    for _, f in ipairs(ALL) do if f.scripts.OnUpdate and f.scripts.OnShow and f.parent == nil and f ~= TargetlineMinimapButton then box = box or f end end
    local cb
    for _, f in ipairs(ALL) do if f.kind == "CheckButton" and f.gateParent == box then cb = f end end
    ns.Options:SelectTab(2)
    if TargetlineDB.previewOpen == false then TargetlineDB.previewOpen = true end
    cb:Click()
    for _ = 1, 10 do box.scripts.OnUpdate(box, 0.7) end
    local function find(txt) for _, t in ipairs(textures) do if t.text == txt and t.shown then return true end end return false end
    out("pause: db=" .. tostring(TargetlineDB.previewPaused) .. " energy text 80=" .. tostring(find("80"))
        .. " health 70%=" .. tostring(find("70%")))
    cb:Click()
    for _ = 1, 3 do box.scripts.OnUpdate(box, 0.7) end
    out("  resume: db=" .. tostring(TargetlineDB.previewPaused) .. " still 80=" .. tostring(find("80")))
end

-- 0.12: подсветки приёмов
do
    local O = ns.Overlay
    local function st() return "ss=" .. tostring(O:IsShown("ss")) .. " evis=" .. tostring(O:IsShown("evis")) .. " combo=" .. tostring(O:IsShown("combo")) end
    ns.HUD.inCombat = false
    setAndFire(60, 5)
    out("overlay out of combat (combat-only): " .. st())
    ns.HUD.inCombat = true
    setAndFire(60, 5)
    out("  in combat e=60 c=5: " .. st() .. " sounds=" .. snd())
    setAndFire(10, 2)
    out("  e=10 c=2: " .. st())
    TargetlineDB.ssOverlayCombat = false; ns.HUD.inCombat = false
    setAndFire(60, 2)
    out("  ss combat-only off, out of combat e=60: " .. st())
    TargetlineDB.ssOverlayCombat = true
    setAndFire(60, 2)
    -- звук: родной вместо звука приёма
    local nativeRow
    for _, r in ipairs(ALL) do if r.labelText == "Родной звук оверлея" then nativeRow = nativeRow or r end end
    local before = TargetlineDB.comboSound
    nativeRow.check:Click()
    out("native sound click (combo tab): comboOverlaySound=" .. tostring(TargetlineDB.comboOverlaySound)
        .. " comboSound " .. tostring(before) .. "->" .. tostring(TargetlineDB.comboSound) .. " checkbox synced=" .. tostring(nativeRow.check.checked))
    sounds = {}
    ns.HUD.inCombat = true
    setAndFire(60, 4); setAndFire(60, 5)
    out("  5 points with native sound: combo=" .. tostring(O:IsShown("combo")) .. " sounds=" .. snd() .. " (expect file:568016 only once)")
    nativeRow.check:Click()
    TargetlineDB.comboSound = true; TargetlineDB.comboOverlaySound = false
    ns.HUD.inCombat = false; setAndFire(60, 2)
    -- 1.13.0: галочки «Тест» нет; раскрытый раздел оверлея (O:Pin) — горит постоянно
    local testRows = {}
    for _, r in ipairs(ALL) do if r.labelText == "Тест" or r.labelText == "Test" then testRows[#testRows + 1] = r end end
    TargetlineDB.evisOverlaySound = true; TargetlineDB.evisSound = false
    sounds = {}
    O:Pin("evis", true)
    out("pinned evis out of combat: test rows=" .. #testRows
        .. " evis=" .. tostring(O:IsShown("evis")) .. " sounds=" .. snd() .. " (expect 0, true, file:568016)")
    setAndFire(10, 0)
    out("  pin survives conditions: evis=" .. tostring(O:IsShown("evis")))
    out("  debug: " .. tostring(O:DebugInfo()))
    TargetlineDB.evisOverlayPos = "sides"; TargetlineDB.evisOverlaySize = 150; ns.Overlay:ApplyStyle()
    local part
    for _, f in ipairs(ALL) do if f.texture and f.animIn and f.shown then part = part or f end end
    out("  restyle: part tex=" .. tostring(part and part.texture.file) .. " size=" .. tostring(part and part.width))
    TargetlineDB.evisOverlayPos = "top"; TargetlineDB.evisOverlaySize = 100; ns.Overlay:ApplyStyle()
    -- 0.12.2: все 82 картинки в подменю по форме
    local texDD
    for _, d in ipairs(DROPDOWNS) do
        for _, r in ipairs(d.radios or {}) do if r[1] == "Азарт охоты 1" then texDD = texDD or d end end
    end
    out("  texture dropdown: radios=" .. tostring(texDD and #texDD.radios) .. " submenus=" .. tostring(texDD and texDD.subs)
        .. " scroll=" .. tostring(texDD and texDD.scroll) .. " (expect 82, 12, nil)")
    if texDD then
        for _, r in ipairs(texDD.radios) do if r[1] == "Тень смерти" then r[3]() end end
        -- 0.13.1: примерка картинки при наведении
        local O = ns.Overlay
        local hov
        for _, r in ipairs(texDD.radios) do if r[1] == "Внезапный рок" then hov = r end end
        texDD.menuOpen = true
        sounds = {}
        hov.enter()
        local which
        for _, k in ipairs({ "ss", "evis", "combo", "shank" }) do if O:IsShown(k) then which = (which and which .. "," or "") .. k end end
        local partTex
        for _, f in ipairs(ALL) do if f.texture and f.animIn and f.shown and f.texture.file == 450932 then partTex = 450932 end end
        out("  hover Внезапный рок: shown=" .. tostring(which) .. " tex=" .. tostring(partTex) .. " sounds=" .. snd() .. " (expect combo, 450932, none)")
        setAndFire(10, 0)
        out("  hover survives HUD updates: combo=" .. tostring(O:IsShown("combo")))
        texDD.menuOpen = false
        for _, f in ipairs(ALL) do if f.scripts and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end end
        out("  menu closed -> preview off: combo=" .. tostring(O:IsShown("combo")) .. " tex back=" .. tostring(TargetlineDB.comboOverlayTex))
        texDD.menuOpen = true
        hov.enter(); hov.leave()
        out("  enter+leave -> off: combo=" .. tostring(O:IsShown("combo")))
        out("  picked Тень смерти -> " .. tostring(TargetlineDB.ssOverlayTex) .. "/" .. tostring(TargetlineDB.evisOverlayTex)
            .. "/" .. tostring(TargetlineDB.comboOverlayTex))
    end
    ns.HUD:Detach()
    out("  detach hides (pin stays): " .. st())
    local onHide = TargetlineFrame and TargetlineFrame.scripts and TargetlineFrame.scripts.OnHide
    if onHide then onHide(TargetlineFrame) end
    out("  window closed -> pin off: evis=" .. tostring(O:IsShown("evis")) .. " (expect false)")
    ns.HUD:RefreshSoon()
    -- 0.13.3: подсветка Потрошения со своего числа поинтов, без отметки
    ns.HUD.inCombat = true
    TargetlineDB.evisMarker = false; TargetlineDB.evisOverlayMinCombo = 3
    setAndFire(60, 2); local e2 = tostring(O:IsShown("evis"))
    setAndFire(60, 3); local e3 = tostring(O:IsShown("evis"))
    setAndFire(20, 4); local e4 = tostring(O:IsShown("evis"))
    out("evis overlay from 3 points, marker off: c=2 -> " .. e2 .. ", c=3 -> " .. e3 .. ", c=4 e=20 -> " .. e4
        .. " (plain: false, true, false; secret: curves decide)")
    TargetlineDB.evisMarker = true; TargetlineDB.evisOverlayMinCombo = 5
    local sliderFound = false
    for _, r in ipairs(ALL) do if r.labelText == "С какого числа комбо-поинтов" then sliderFound = (sliderFound or 0) + 1 end end
    out("  'С какого числа комбо-поинтов' rows: " .. tostring(sliderFound) .. " (expect 13: two on Eviscerate + Kidney, Rupture, Slice and Dice, Expose Armor, Death Mark + one on each of their buttons)")
    -- 0.13: Shank — черта 75 (ранг 2), горит ниже неё, когда приём готов
    ns.HUD.inCombat = true
    TargetlineDB.shankSound = true; TargetlineDB.shankOverlaySound = false
    sounds = {}
    setAndFire(90, 1)
    local a = tostring(O:IsShown("shank"))
    setAndFire(60, 1)
    local b = tostring(O:IsShown("shank"))
    out("shank e=90 -> " .. a .. ", e=60 -> " .. b .. " sounds=" .. snd() .. " (expect false, true, 8960 unless secret)")
    SHANK_CD = true; fire("SPELL_UPDATE_COOLDOWN")
    out("  on cooldown: " .. tostring(O:IsShown("shank")))
    SHANK_CD = false; fire("SPELL_UPDATE_COOLDOWN")
    out("  cooldown over: " .. tostring(O:IsShown("shank")))
    SHANK_OFFHAND = false; fire("PLAYER_EQUIPMENT_CHANGED")
    out("  no off-hand weapon: " .. tostring(O:IsShown("shank")))
    SHANK_OFFHAND = true; fire("PLAYER_EQUIPMENT_CHANGED")
    out("  side7=" .. SIDE_TIP(7) .. " side8=" .. SIDE_TIP(8))
    -- 0.14: Riposte — окно после парирования
    local eBar
    for _, f in ipairs(ALL) do
        if f.kind == "StatusBar" and f.lastPoint and f.lastPoint[2] == TargetlineHUD
            and f.max ~= (SECRET_MODE and "S" or 1000) then eBar = eBar or f end
    end
    local function col()
        local _, r, g, b = ns.HUD:ActiveTint() -- 1.1.0: цвет полосы — закраска поверх заливки
        if r then return string.format("%.2f,%.2f,%.2f", r, g, b) end
        local c = eBar and eBar.barColor; return c and string.format("%.2f,%.2f,%.2f", c[1], c[2], c[3]) or "?"
    end
    TargetlineDB.riposteOverlayCombat = true
    sounds = {}
    RIPOSTE_WINDOW = false; setAndFire(60, 1)
    out("riposte closed: overlay=" .. tostring(O:IsShown("riposte")) .. " bar=" .. col())
    RIPOSTE_WINDOW = true; setAndFire(60, 1)
    out("  parry, e=60: overlay=" .. tostring(O:IsShown("riposte")) .. " bar=" .. col() .. " sounds=" .. snd() .. " (expect true, 1.00,0.50,0.00, 8960)")
    sounds = {}
    setAndFire(5, 1)
    out("  e=5: overlay=" .. tostring(O:IsShown("riposte")) .. " bar=" .. col() .. " (expect false, still orange)")
    setAndFire(30, 1)
    out("  e=30 again: overlay=" .. tostring(O:IsShown("riposte")) .. " sounds=" .. snd() .. " (expect true, 8960)")
    RIPOSTE_WINDOW = false; fire("SPELL_UPDATE_USABLE")
    out("  window closed: overlay=" .. tostring(O:IsShown("riposte")) .. " bar=" .. col() .. " (expect false, 1.00,1.00,0.00)")
    out("  side8=" .. SIDE_TIP(8) .. " side9=" .. SIDE_TIP(9) .. " (1.6.0: 9 — нижняя вкладка, значка нет)")
    -- 1.0.3: Скрытность / Ликвидация — нет Shank и Riposte (талант Боя): их отметки молчат, остальное работает
    do
        SHANK_KNOWN, RIPOSTE_KNOWN = false, false; fire("SPELLS_CHANGED")
        RIPOSTE_WINDOW = true; sounds = {}
        setAndFire(60, 1)
        out("spec without Shank/Riposte: hud=" .. tostring(TargetlineHUD.shown) .. " energy=" .. tostring(eBar and eBar.value)
            .. " shank=" .. tostring(O:IsShown("shank")) .. " riposte=" .. tostring(O:IsShown("riposte")) .. " bar=" .. col()
            .. " sounds=" .. snd() .. " (expect true, 60 unless secret, false, false, 1.00,1.00,0.00, no 8960 from shank/riposte)")
        RIPOSTE_WINDOW = false
        SHANK_KNOWN, RIPOSTE_KNOWN = true, nil; fire("SPELLS_CHANGED")
        setAndFire(60, 1)
        out("  combat again: shank=" .. tostring(O:IsShown("shank")) .. " (expect true)")
    end
    -- 0.16: Kick — черта, пока цель кастует
    TargetlineDB.kickOverlayCombat = true
    local function k() return tostring(O:IsShown("kick")) end
    sounds = {}
    TARGET_CAST = nil; setAndFire(60, 1)
    out("kick, no cast: overlay=" .. k() .. " sounds=" .. snd() .. " (expect false, none)")
    TARGET_CAST = "cast"; fire("UNIT_SPELLCAST_START", "target")
    out("  cast starts, e=60: overlay=" .. k() .. " sounds=" .. snd() .. " (expect true, 8959)")
    TARGET_CAST = nil; fire("UNIT_SPELLCAST_STOP", "target")
    out("  cast ends: overlay=" .. k() .. " (expect false)")
    sounds = {}
    TARGET_CAST = "channel"; fire("UNIT_SPELLCAST_CHANNEL_START", "target")
    out("  channel: overlay=" .. k() .. " sounds=" .. snd() .. " (expect true, 8959)")
    KICK_CD = true; fire("SPELL_UPDATE_COOLDOWN")
    out("  kick on cooldown: overlay=" .. k() .. " (expect false)")
    KICK_CD = false; fire("SPELL_UPDATE_COOLDOWN")
    setAndFire(10, 1)
    out("  e=10: overlay=" .. k() .. " (expect false)")
    sounds = {}
    setAndFire(60, 1)
    out("  e=60 again: overlay=" .. k() .. " sounds=" .. snd() .. " (expect true, 8959)")
    TARGET_CAST = "locked"; fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
    out("  can't interrupt (plain flag): overlay=" .. k() .. " (expect false)")
    TARGET_CAST = "secretlocked"; fire("UNIT_SPELLCAST_START", "target")
    local gated = 0
    for _, f in ipairs(ALL) do if f.alphaBool then gated = gated + 1 end end
    out("  can't interrupt (hidden flag): overlay=" .. k() .. " alpha-from-boolean regions=" .. gated
        .. (SECRET_MODE and " (expect >=1)" or " (plain run: flag not secret -> 0)"))
    TARGET_CAST = nil; fire("UNIT_SPELLCAST_STOP", "target")
    TargetlineDB.kickEnabled = false; TARGET_CAST = "cast"; fire("UNIT_SPELLCAST_START", "target")
    out("  kick off in settings: overlay=" .. k() .. " side10=" .. SIDE_TIP(10) .. " (expect false, hidden)")
    TargetlineDB.kickEnabled = true; TARGET_CAST = nil; ns.Options:Sync(); fire("UNIT_SPELLCAST_STOP", "target")
    out("  side10=" .. SIDE_TIP(10))
    -- 1.2.0: Парализующий удар — засечка всегда или пока цель кастует; не выучен — нет засечки
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        local gougeKnown = true
        IsPlayerSpell = function(id) if id == 11286 then return gougeKnown end return realKnown(id) end
        db.gougeEnabled, db.gougeOverlay, db.gougeBarTint, db.gougeSound = true, true, true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function g() local st = ns.HUD:SkillState("gouge"); return tostring(st.active) .. "/" .. tostring(st.lit) end
        sounds = {}
        TARGET_CAST = nil; setAndFire(60, 1)
        local always = g() .. " overlay=" .. tostring(O:IsShown("gouge")) .. " tint=" .. tostring((ns.HUD:ActiveTint()))
        setAndFire(20, 1)
        local low = g() .. " overlay=" .. tostring(O:IsShown("gouge"))
        db.gougeShow = "cast"; setAndFire(60, 1)
        local noCast = g() .. " overlay=" .. tostring(O:IsShown("gouge"))
        sounds = {}
        TARGET_CAST = "locked"; fire("UNIT_SPELLCAST_START", "target")
        local locked = g() .. " sounds=" .. snd()
        TARGET_CAST = nil; fire("UNIT_SPELLCAST_STOP", "target")
        local stopped = g()
        db.gougeShow = "always"; gougeKnown = false; fire("SPELLS_CHANGED"); setAndFire(60, 1)
        local unknown = g()
        IsPlayerSpell = realKnown
        db.gougeEnabled, db.gougeOverlay, db.gougeBarTint, db.gougeSound = false, false, false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("gouge: always e=60 " .. always .. " | e=20 " .. low .. " | cast mode, no cast " .. noCast
            .. " | uninterruptible cast " .. locked .. " | cast ends " .. stopped .. " | not learned " .. unknown
            .. " | side12=" .. SIDE_TIP(12)
            .. " (expect true/true overlay=true tint=gouge (secret: lit nil, curve) | true/false overlay=false | false/false overlay=false"
            .. " | true/true sounds=8960 | false/false | false/false | hidden)")
    end
    -- 1.3.0: Удар по почкам (с 1 поинта) и Рваная рана (с 5) — порог комбо-поинтов, энергия, не выучен
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        local known = true
        IsPlayerSpell = function(id) if id == 1324475 or id == 11275 then return known end return realKnown(id) end
        db.kidneyEnabled, db.ruptureEnabled, db.kidneyOverlay, db.ruptureOverlay = true, true, true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function s(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        local function both() return "k=" .. s("kidney") .. " r=" .. s("rupture") end
        TARGET_CAST = nil
        setAndFire(60, 0); local c0 = both()
        setAndFire(60, 1); local c1 = both() .. " ovK=" .. tostring(O:IsShown("kidney"))
        setAndFire(20, 1); local low = both()
        setAndFire(60, 4); local c4 = both()
        setAndFire(60, 5); local c5 = both() .. " ovR=" .. tostring(O:IsShown("rupture"))
        db.kidneyMinCombo, db.kidneyButtonMinCombo = 3, 3; setAndFire(60, 2); local k3 = s("kidney") -- 1.0.0: и у кнопки
        db.kidneyMinCombo, db.kidneyButtonMinCombo = 1, 1
        known = false; fire("SPELLS_CHANGED"); setAndFire(60, 5); local unknown = both()
        IsPlayerSpell = realKnown
        db.kidneyEnabled, db.ruptureEnabled, db.kidneyOverlay, db.ruptureOverlay = false, false, false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("finishers: c=0 " .. c0 .. " | c=1 e=60 " .. c1 .. " | c=1 e=20 " .. low .. " | c=4 " .. c4 .. " | c=5 " .. c5
            .. " | kidney from 3, c=2 " .. k3 .. " | not learned " .. unknown
            .. " | side13=" .. SIDE_TIP(13) .. " side14=" .. SIDE_TIP(14)
            .. " (expect plain: k=false r=false | k=true/true r=false ovK=true | k=true/false | k=true/true r=false"
            .. " | k=true/true r=true/true ovR=true | false | k=false r=false | hidden hidden; secret: curves decide)")
    end
    -- 1.4.0: Мясорубка (с 1 поинта) и Ослабление доспеха (с 5)
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        local known = true
        IsPlayerSpell = function(id) if id == 6774 or id == 11198 then return known end return realKnown(id) end
        db.sndEnabled, db.exposeEnabled, db.sndOverlay, db.exposeOverlay = true, true, true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function s(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        local function both() return "s=" .. s("snd") .. " x=" .. s("expose") end
        TARGET_CAST = nil
        setAndFire(60, 0); local c0 = both()
        setAndFire(60, 1); local c1 = both() .. " ovS=" .. tostring(O:IsShown("snd"))
        setAndFire(20, 1); local low = both()
        setAndFire(60, 4); local c4 = both()
        setAndFire(60, 5); local c5 = both() .. " ovX=" .. tostring(O:IsShown("expose"))
        known = false; fire("SPELLS_CHANGED"); setAndFire(60, 5); local unknown = both()
        IsPlayerSpell = realKnown
        db.sndEnabled, db.exposeEnabled, db.sndOverlay, db.exposeOverlay = false, false, false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("snd/expose: c=0 " .. c0 .. " | c=1 e=60 " .. c1 .. " | c=1 e=20 " .. low .. " | c=4 " .. c4 .. " | c=5 " .. c5
            .. " | not learned " .. unknown .. " | side15=" .. SIDE_TIP(15) .. " side16=" .. SIDE_TIP(16)
            .. " (expect plain: s=false x=false | s=true/true x=false ovS=true | s=true/false | s=true/true x=false"
            .. " | s=true/true x=true/true ovX=true | s=false x=false | hidden hidden; secret: curves decide)")
    end
    -- 1.1.0: «Только если не действует»: Мясорубка (бафф на вас) и Ослабление доспеха (дебафф на цели)
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        IsPlayerSpell = function(id) if id == 6774 or id == 11198 then return true end return realKnown(id) end
        db.sndEnabled, db.exposeEnabled, db.sndOverlay, db.exposeOverlay = true, true, true, true
        db.sndAuraOnly, db.exposeAuraOnly, db.sndAuraRemind, db.exposeAuraRemind = true, true, 3, 3
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function s(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        local function view()
            return "s=" .. s("snd") .. " ovS=" .. tostring(O:IsShown("snd")) .. " x=" .. s("expose")
                .. " ovX=" .. tostring(O:IsShown("expose"))
        end
        TARGET_CAST = nil
        local savedAuras = SMOKE_AURAS
        SMOKE_AURAS, SMOKE_TARGET_AURAS = {}, {}
        setAndFire(60, 5); local none = view()
        SMOKE_AURAS = { { spellId = 6774, expirationTime = GetTime() + 20 } }
        SMOKE_TARGET_AURAS = { { spellId = 11198, expirationTime = GetTime() + 20 } }
        fire("UNIT_AURA", "target"); setAndFire(60, 5); local up = view()
        db.sndButtonAuraOnly, db.exposeButtonAuraOnly = true, true -- своя галочка кнопки
        setAndFire(60, 5); local upBtn = view()
        SMOKE_AURAS[1].expirationTime = GetTime() + 2
        setAndFire(60, 5); local remind = view()
        local dbg = ns.HUD:AuraDebugInfo()
        db.sndAuraOnly, db.exposeAuraOnly = false, false
        setAndFire(60, 5); local onlyBtn = view()
        db.sndButtonAuraOnly, db.exposeButtonAuraOnly = false, false
        setAndFire(60, 5); local off = view()
        SMOKE_AURAS, SMOKE_TARGET_AURAS = savedAuras, nil
        IsPlayerSpell = realKnown
        db.sndEnabled, db.exposeEnabled, db.sndOverlay, db.exposeOverlay = false, false, false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("aura only: none " .. none .. " | up, tick only " .. up .. " | + button " .. upBtn .. " | 2s left " .. remind
            .. " | button only " .. onlyBtn .. " | off " .. off
            .. " (expect plain: none s=true/true ovS=true x=true/true ovX=true | tick only: s=true/true ovS=false"
            .. " x=true/true ovX=false | + button: s=false/nil ovS=false x=false/nil ovX=false"
            .. " | 2s left: s=true/true ovS=true x=false/nil ovX=false | button only: s=true/true ovS=true x=false/nil"
            .. " ovX=true | off = none)")
        out("aura debug: " .. tostring(dbg))
    end
    -- 1.0.0: у кнопки добивающего — своё число комбо-поинтов (засечка Мясорубки с 1, кнопка с 3; Потрошение: засечка 5, кнопка 2)
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        IsPlayerSpell = function(id) if id == 6774 then return true end return realKnown(id) end
        local sv = { db.sndEnabled, db.sndMinCombo, db.sndButtonMinCombo, db.evisEnabled, db.evisMinCombo, db.evisButtonMinCombo }
        db.sndEnabled, db.sndMinCombo, db.sndButtonMinCombo = true, 1, 3
        db.evisEnabled, db.evisMinCombo, db.evisButtonMinCombo = true, 5, 2
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function st(k)
            local x = ns.HUD:SkillState(k)
            return tostring(x.active) .. "/" .. tostring(x.lit)
        end
        local function view(c)
            setAndFire(60, c)
            return c .. "cp btn s=" .. st("snd") .. " e=" .. st("evis")
        end
        local r1, r2, r3, r5 = view(1), view(2), view(3), view(5)
        IsPlayerSpell = realKnown
        db.sndEnabled, db.sndMinCombo, db.sndButtonMinCombo, db.evisEnabled, db.evisMinCombo, db.evisButtonMinCombo =
            sv[1], sv[2], sv[3], sv[4], sv[5], sv[6]
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("finisher button combo: " .. r1 .. " | " .. r2 .. " | " .. r3 .. " | " .. r5
            .. " (expect btn snd false then true from 3; evis false at 1, true from 2; plain lit true; secret: active nil)")
    end
    -- 1.0.0: в бою игра молчит о дебаффе на цели — свой отсчёт от вашей Рваной раны (только для той цели; промах — сброс)
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        IsPlayerSpell = function(id) if id == 11275 then return true end return realKnown(id) end
        db.ruptureEnabled, db.ruptureButtonAuraOnly, db.ruptureButtonAuraRemind = true, true, 0
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function s()
            local st = ns.HUD:SkillState("rupture")
            return st.hidden and "hidden" or (tostring(st.active) .. "/" .. tostring(st.lit))
        end
        local savedTargetAuras, savedGuid, savedNow, savedCombat = SMOKE_TARGET_AURAS, TARGET_GUID, SMOKE_NOW, ns.HUD.inCombat
        SMOKE_TARGET_AURAS = {}
        ns.HUD.inCombat = true
        setAndFire(60, 5); local before = s()
        fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-r1", 11275); setAndFire(60, 0); local cast = s()
        TARGET_GUID = "Creature-other"; fire("PLAYER_TARGET_CHANGED"); setAndFire(60, 5); local other = s()
        TARGET_GUID = savedGuid; fire("PLAYER_TARGET_CHANGED"); setAndFire(60, 0); local back = s()
        SMOKE_NOW = SMOKE_NOW + 17; setAndFire(60, 5); local expired = s()
        SMOKE_NOW = SMOKE_NOW + 1 -- поинты набраны не перед самым ударом
        fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-r2", 11275); setAndFire(60, 5); local missWait = s()
        SMOKE_NOW = SMOKE_NOW + 2; setAndFire(60, 5); local miss = s()
        local dbg = ns.HUD:AuraDebugInfo():match("rupture casts=[^|]*") or "?"
        SMOKE_TARGET_AURAS, TARGET_GUID, SMOKE_NOW, ns.HUD.inCombat = savedTargetAuras, savedGuid, savedNow, savedCombat
        IsPlayerSpell = realKnown
        db.ruptureEnabled, db.ruptureButtonAuraOnly, db.ruptureButtonAuraRemind = false, false, 3
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("rupture own timer: before " .. before .. " | after cast " .. cast .. " | other target " .. other
            .. " | back " .. back .. " | 17s later " .. expired .. " | cast, points kept " .. missWait .. " | 2s later " .. miss
            .. " | " .. dbg .. " (expect true/true | hidden | true/true | hidden | true/true | hidden | true/true"
            .. " | casts=2 points=5 duration=16 miss=1; secret: lit nil)")
    end
    -- 1.5.0: Удар в спину — кинжал в правой руке, 60 энергии
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        local known = true
        IsPlayerSpell = function(id) if id == 25300 then return known end return realKnown(id) end
        local savedMH = SMOKE_MH
        db.backstabEnabled, db.backstabOverlay = true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function b() local st = ns.HUD:SkillState("backstab"); return tostring(st.active) .. "/" .. tostring(st.lit) end
        TARGET_CAST = nil
        SMOKE_MH = 1001; fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(100, 1); local mace = b()
        SMOKE_MH = 1003; fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(100, 1)
        local dagger = b() .. " ov=" .. tostring(O:IsShown("backstab"))
        setAndFire(40, 1); local low = b() .. " ov=" .. tostring(O:IsShown("backstab"))
        SMOKE_MH = nil; fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(100, 1); local empty = b()
        SMOKE_MH = 1003; known = false; fire("SPELLS_CHANGED"); setAndFire(100, 1); local unknown = b()
        IsPlayerSpell = realKnown; SMOKE_MH = savedMH
        db.backstabEnabled, db.backstabOverlay = false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(60, 1)
        out("backstab: mace " .. mace .. " | dagger e=100 " .. dagger .. " | e=40 " .. low .. " | empty hand " .. empty
            .. " | not learned " .. unknown .. " | side17=" .. SIDE_TIP(17)
            .. " (expect false/false | true/true ov=true (secret: lit nil, curve) | true/false ov=false | false/false | false/false | hidden)")
    end
    -- 1.7.0: приёмы по описанию — незаметность, кинжал, цель не в бою, Ослепляющий порошок
    do
        local db = TargetlineDB
        local realKnown = IsPlayerSpell
        IsPlayerSpell = function(id)
            if id == 11290 or id == 11269 or id == 1833 or id == 11297 or id == 2094 then return true end
            return realKnown(id)
        end
        local savedMH, savedStealth, savedCombat, savedPowder = SMOKE_MH, SMOKE_STEALTH, UnitAffectingCombat, SMOKE_BAG[5530]
        local targetCombat = false
        UnitAffectingCombat = function(u) if u == "target" then return targetCombat end return false end
        db.garroteEnabled, db.ambushEnabled, db.sapEnabled, db.blindEnabled = true, true, true, true
        db.blindOverlay, db.garroteOverlay = true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function b(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        TARGET_CAST = nil
        SMOKE_BAG[5530] = 2
        SMOKE_STEALTH = false; fire("UPDATE_STEALTH"); setAndFire(100, 1)
        local outside = "garrote " .. b("garrote") .. " sap " .. b("sap") .. " cheap(off) " .. b("cheapshot") .. " blind " .. b("blind")
        SMOKE_STEALTH = true; fire("UPDATE_STEALTH")
        local inside = "garrote " .. b("garrote") .. " ov=" .. tostring(O:IsShown("garrote")) .. " sap " .. b("sap")
        setAndFire(40, 1); local low = "garrote " .. b("garrote") .. " sap " .. b("sap")
        setAndFire(100, 1)
        SMOKE_MH = 1001; fire("PLAYER_EQUIPMENT_CHANGED"); local mace = b("ambush")
        SMOKE_MH = 1003; fire("PLAYER_EQUIPMENT_CHANGED"); local dagger = b("ambush")
        targetCombat = true; fire("UNIT_FLAGS", "target"); local sapFight = b("sap")
        targetCombat = false; fire("UNIT_FLAGS", "target")
        db.garroteStealthOnly = false; SMOKE_STEALTH = false; fire("UPDATE_STEALTH"); local always = b("garrote")
        SMOKE_BAG[5530] = 0; fire("BAG_UPDATE_DELAYED")
        local noPowder = b("blind") .. " ov=" .. tostring(O:IsShown("blind"))
        SMOKE_BAG[5530] = 3; fire("BAG_UPDATE_DELAYED")
        local powder = b("blind") .. " ov=" .. tostring(O:IsShown("blind"))
        do -- 2.11.0: без порошка, но с талантом «Экономия реагентов» — горит
            local known2 = IsPlayerSpell
            IsPlayerSpell = function(id) if id == 1262662 then return true end return known2(id) end
            SMOKE_BAG[5530] = 0; fire("BAG_UPDATE_DELAYED")
            local econ = b("blind")
            IsPlayerSpell = known2; fire("BAG_UPDATE_DELAYED")
            out("blind reagent economy (2.11.0): no powder + talent " .. econ .. " | no talent " .. b("blind") .. " (expect true/true | true/false)")
        end
        IsPlayerSpell = realKnown; SMOKE_MH, SMOKE_STEALTH, UnitAffectingCombat = savedMH, savedStealth, savedCombat
        SMOKE_BAG[5530] = savedPowder
        db.garroteEnabled, db.ambushEnabled, db.sapEnabled, db.blindEnabled = false, false, false, false
        db.blindOverlay, db.garroteOverlay, db.garroteStealthOnly = false, false, true
        ns.Options:Sync(); fire("SPELLS_CHANGED"); fire("UPDATE_STEALTH"); fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(60, 1)
        out("spec skills: no stealth " .. outside .. " | stealth " .. inside .. " | e=40 " .. low .. " | ambush mace " .. mace
            .. " dagger " .. dagger .. " | sap target in combat " .. sapFight .. " | garrote unchecked, no stealth " .. always
            .. " | blind no powder " .. noPowder .. " | powder " .. powder .. " | side18=" .. SIDE_TIP(18) .. " side22=" .. SIDE_TIP(22)
            .. " (expect plain: false/false false/false false/false true/true | true/true ov=true true/true | true/false true/false"
            .. " | false/false true/true | false/false | true/true | true/false ov=false | true/true ov=true | hidden hidden)")
    end
    -- 1.8.0: Шквал клинков (перезарядка + энергия) и Выброс адреналина (только кнопка и оверлей)
    do
        local db = TargetlineDB
        local realKnown, realCD = IsPlayerSpell, C_Spell.GetSpellCooldown
        IsPlayerSpell = function(id) if id == 13877 or id == 13750 then return true end return realKnown(id) end
        local onCD = false
        C_Spell.GetSpellCooldown = function(id)
            if (id == 13877 or id == 13750) and onCD then return { startTime = 1, duration = 120, isEnabled = true, isActive = true } end
            return realCD(id)
        end
        db.bladeflurryEnabled, db.adrenalineEnabled, db.adrenalineOverlay = true, true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function b(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        setAndFire(100, 1)
        local ready = "flurry " .. b("bladeflurry") .. " adr " .. b("adrenaline") .. " ov=" .. tostring(O:IsShown("adrenaline"))
        setAndFire(10, 1); local low = "flurry " .. b("bladeflurry") .. " adr " .. b("adrenaline")
        onCD = true; fire("SPELL_UPDATE_COOLDOWN"); setAndFire(100, 1)
        local cd = "flurry " .. b("bladeflurry") .. " adr " .. b("adrenaline") .. " ov=" .. tostring(O:IsShown("adrenaline"))
        IsPlayerSpell, C_Spell.GetSpellCooldown = realKnown, realCD
        db.bladeflurryEnabled, db.adrenalineEnabled, db.adrenalineOverlay = false, false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); setAndFire(60, 1)
        out("combat skills: e=100 " .. ready .. " | e=10 " .. low .. " | cooldown " .. cd .. " | side23=" .. SIDE_TIP(23)
            .. " side24=" .. SIDE_TIP(24) .. " (expect true/true true/true ov=true | true/false true/true | true/false true/false ov=false | hidden hidden)")
    end
    -- 1.9.0: Расправа (кинжал в правой руке) и Хладнокровие (только кнопка)
    do
        local db = TargetlineDB
        local realKnown, realCD = IsPlayerSpell, C_Spell.GetSpellCooldown
        IsPlayerSpell = function(id) if id == 399956 or id == 14177 then return true end return realKnown(id) end
        local onCD = false
        C_Spell.GetSpellCooldown = function(id)
            if id == 14177 and onCD then return { startTime = 1, duration = 180, isEnabled = true, isActive = true } end
            return realCD(id)
        end
        local savedMH = SMOKE_MH
        db.mutilateEnabled, db.coldbloodEnabled = true, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function b(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        SMOKE_MH = 1003; fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(100, 1)
        local dagger = "mut " .. b("mutilate") .. " cb " .. b("coldblood")
        setAndFire(30, 1); local low = "mut " .. b("mutilate") .. " cb " .. b("coldblood")
        SMOKE_MH = 1001; fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(100, 1); local mace = "mut " .. b("mutilate")
        onCD = true; fire("SPELL_UPDATE_COOLDOWN"); local cd = "cb " .. b("coldblood")
        IsPlayerSpell, C_Spell.GetSpellCooldown, SMOKE_MH = realKnown, realCD, savedMH
        db.mutilateEnabled, db.coldbloodEnabled = false, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); fire("PLAYER_EQUIPMENT_CHANGED"); setAndFire(60, 1)
        out("assassination skills: dagger e=100 " .. dagger .. " | e=30 " .. low .. " | mace " .. mace .. " | cooldown " .. cd
            .. " | side25=" .. SIDE_TIP(25) .. " side26=" .. SIDE_TIP(26)
            .. " (expect true/true true/true | true/false true/true | false/false | true/false | hidden hidden)")
    end
    -- 1.10.0: «Скрытность» — Кровоизлияние, Призрачный удар, Метка смерти (порог поинтов), Умысел (в незаметности), Подготовка
    do
        local db = TargetlineDB
        local realKnown, realCD = IsPlayerSpell, C_Spell.GetSpellCooldown
        local ids = { [16511] = true, [14278] = true, [1316709] = true, [14183] = true, [14185] = true }
        IsPlayerSpell = function(id) if ids[id] then return true end return realKnown(id) end
        local onCD = false
        C_Spell.GetSpellCooldown = function(id)
            if (id == 14278 or id == 14185) and onCD then return { startTime = 1, duration = 600, isEnabled = true, isActive = true } end
            return realCD(id)
        end
        local savedStealth = SMOKE_STEALTH
        db.hemorrhageEnabled, db.ghostlyEnabled, db.deathmarkEnabled, db.premeditationEnabled, db.preparationEnabled = true, true, true, true, true
        db.deathmarkMinCombo, db.deathmarkButtonMinCombo, db.deathmarkOverlay = 3, 3, true
        ns.Options:Sync(); fire("SPELLS_CHANGED")
        local function b(k) local st = ns.HUD:SkillState(k); return tostring(st.active) .. "/" .. tostring(st.lit) end
        SMOKE_STEALTH = false; fire("UPDATE_STEALTH")
        setAndFire(100, 2)
        local two = "hemo " .. b("hemorrhage") .. " ghost " .. b("ghostly") .. " mark " .. b("deathmark") .. " ov=" .. tostring(O:IsShown("deathmark"))
            .. " premed " .. b("premeditation") .. " prep " .. b("preparation")
        setAndFire(100, 3); local three = "mark " .. b("deathmark") .. " ov=" .. tostring(O:IsShown("deathmark"))
        setAndFire(30, 3); local low = "hemo " .. b("hemorrhage") .. " ghost " .. b("ghostly") .. " mark " .. b("deathmark")
        SMOKE_STEALTH = true; fire("UPDATE_STEALTH"); local stealth = "premed " .. b("premeditation")
        onCD = true; setAndFire(100, 3); local cd = "ghost " .. b("ghostly") .. " prep " .. b("preparation")
        IsPlayerSpell, C_Spell.GetSpellCooldown, SMOKE_STEALTH = realKnown, realCD, savedStealth
        db.hemorrhageEnabled, db.ghostlyEnabled, db.deathmarkEnabled, db.premeditationEnabled, db.preparationEnabled = false, false, false, false, false
        db.deathmarkMinCombo, db.deathmarkButtonMinCombo, db.deathmarkOverlay = 1, 1, false
        ns.Options:Sync(); fire("SPELLS_CHANGED"); fire("UPDATE_STEALTH"); setAndFire(60, 1)
        out("subtlety skills: e=100 cp=2 " .. two .. " | cp=3 " .. three .. " | e=30 " .. low .. " | stealth " .. stealth
            .. " | cooldown " .. cd .. " | side27=" .. SIDE_TIP(27) .. " side31=" .. SIDE_TIP(31)
            .. " (expect plain: true/true true/true false/false ov=false false/false true/true | true/true ov=true"
            .. " | false/false false/false true/true | true/true | true/false true/false | hidden hidden; secret: curves decide)")
    end
    ns.HUD.inCombat = false
end

-- 0.6.1: замер полоски врага, сброс сдвига, вкладки
do
    TARGET_TYPE_SECRET = false; TARGET_TYPE_ID = 7
    SMOKE_SET_TARGET_HP(3000); fire("UNIT_HEALTH", "target")
    out("plate measured: " .. tostring(TargetlineDB.plateWidth) .. "x" .. tostring(TargetlineDB.plateHeight) .. " (expect 205x12)")
    -- 0.23.7: цель сняли — игра уменьшила неймплейт раньше, чем HUD отцепился: такой замер не записывается
    do
        local hc = plate.UnitFrame.HealthBarsContainer
        local w0 = hc.width
        local realGet = C_NamePlate.GetNamePlateForUnit
        C_NamePlate.GetNamePlateForUnit = function() return nil end
        hc.width = 150; ns.HUD:MeasurePlate()
        local lost = TargetlineDB.plateWidth
        C_NamePlate.GetNamePlateForUnit = realGet
        ns.HUD:MeasurePlate(); local back = TargetlineDB.plateWidth
        hc.width = w0; ns.HUD:MeasurePlate()
        out("plate measure after target lost: " .. tostring(lost) .. " | target again " .. tostring(back) .. " | restored " .. tostring(TargetlineDB.plateWidth)
            .. " (expect 205 | 150 | 205)")
    end
    -- 1.0.1: цель за камерой — игра держит её неймплейт у края экрана в другом масштабе: замер не записывается
    do
        local hc, uf = plate.UnitFrame.HealthBarsContainer, plate.UnitFrame
        local w0 = hc.width
        uf.isBehindCamera = true
        hc.width = 160; ns.HUD:MeasurePlate()
        local behindField = TargetlineDB.plateWidth
        uf.isBehindCamera = nil; uf.unit = "nameplate1"
        C_NamePlateManager = { IsNamePlateUnitBehindCamera = function(u) return u == "nameplate1" end }
        ns.HUD:MeasurePlate()
        local behindApi = TargetlineDB.plateWidth
        C_NamePlateManager.IsNamePlateUnitBehindCamera = function() return false end
        ns.HUD:MeasurePlate()
        local front = TargetlineDB.plateWidth
        C_NamePlateManager, uf.unit = nil, nil
        hc.width = w0; ns.HUD:MeasurePlate()
        out("plate behind camera: field " .. tostring(behindField) .. " | api " .. tostring(behindApi) .. " | in front " .. tostring(front)
            .. " | restored " .. tostring(TargetlineDB.plateWidth) .. " (expect 205 | 205 | 160 | 205)")
    end
    -- 1.0.2: полоса цели вне экрана или скрыта — замер не записывается; /tl debug показывает журнал замеров
    do
        local hc, uf = plate.UnitFrame.HealthBarsContainer, plate.UnitFrame
        local w0, ufShown, ufVis = hc.width, uf.shown, uf.IsVisible
        uf.IsVisible = function(self) return self.shown ~= false end
        uf.shown = false
        hc.width = 170; ns.HUD:MeasurePlate()
        local hidden = TargetlineDB.plateWidth
        uf.shown, uf.IsVisible = ufShown, ufVis
        UIParent.width, UIParent.height = 1000, 600
        TargetlineHUD.rect = { -400, 300, 170, 20 }
        ns.HUD:MeasurePlate()
        local off = TargetlineDB.plateWidth
        TargetlineHUD.rect = { 400, 300, 170, 20 }
        ns.HUD:MeasurePlate()
        local on = TargetlineDB.plateWidth
        TargetlineHUD.rect, UIParent.width, UIParent.height = nil, nil, nil
        hc.width = w0; ns.HUD:MeasurePlate()
        local info = ns.HUD:PlateDebugInfo()
        out("plate off screen: hidden " .. tostring(hidden) .. " | off " .. tostring(off) .. " | on " .. tostring(on)
            .. " | restored " .. tostring(TargetlineDB.plateWidth) .. " | log " .. tostring(info:find("bar 205x", 1, true) ~= nil and info:find("->170x", 1, true) ~= nil)
            .. " (expect 205 | 205 | 170 | 205 | true)")
    end
    -- 1.0.3: у неймплейта на миг нет UnitFrame — HUD на пустой рамке, её размер не записывается; ±1 — не изменение
    do
        local uf = plate.UnitFrame
        local hc = uf.HealthBarsContainer
        local w0 = hc.width
        plate.width = 238; plate.UnitFrame = false
        ns.HUD:Refresh()
        local bare = TargetlineDB.plateWidth
        plate.UnitFrame = uf
        ns.HUD:Refresh()
        hc.width = w0 + 1; ns.HUD:MeasurePlate()
        local jitter = TargetlineDB.plateWidth
        hc.width = w0; ns.HUD:MeasurePlate()
        out("plate without UnitFrame: bare " .. tostring(bare) .. " | jitter " .. tostring(jitter) .. " | back " .. tostring(TargetlineDB.plateWidth)
            .. " (expect 205 | 205 | 205)")
    end
    TargetlineDB.comboX = 55
    local alignDD
    for _, d in ipairs(DROPDOWNS) do
        for _, r in ipairs(d.radios or {}) do if r[1] == "По правому краю" then alignDD = d end end
    end
    if alignDD then
        for _, r in ipairs(alignDD.radios) do if r[1] == "По правому краю" then r[3]() end end
        out("align right -> comboAlign=" .. TargetlineDB.comboAlign .. " comboX=" .. TargetlineDB.comboX .. " (expect 0)")
        for _, r in ipairs(alignDD.radios) do if r[1] == "По центру" then r[3]() end end
    end
    local total, n = 0, 0
    for i = 1, 9 do local t = _G["TargetlineFrameTab" .. i]; if t and t.shown then total = total + (t.width or 0); n = n + 1 end end
    out("tabs visible=" .. n .. " total width=" .. total .. " cap=" .. tostring(TargetlineFrame.maxTabWidth) .. " (window 560)")
    ns.Options:Reset()
    out("after reset plate kept: " .. tostring(TargetlineDB.plateWidth))
    SMOKE_OLD_RESET()
end

-- 0.18.5: предпросмотр — только части текущей вкладки
do
    local R = ns.Preview.regions
    local db = TargetlineDB
    local saved = { db.ssEnabled, db.evisEnabled, db.shankEnabled, db.riposteEnabled, db.kickEnabled, db.showEnergy, db.showCombo,
        db.showPlayerHealth, db.evisDamage, db.previewPaused, db.lastTab }
    db.ssEnabled, db.evisEnabled, db.shankEnabled, db.riposteEnabled, db.kickEnabled = true, true, true, true, true
    db.showEnergy, db.showCombo, db.showPlayerHealth, db.evisDamage, db.previewPaused = true, true, true, true, true
    local function seen()
        local o = {}
        for _, k in ipairs({ "energy", "health", "combo", "dmg", "ss", "evis", "shank", "riposte", "kick" }) do
            if R[k] and R[k].shown then o[#o + 1] = k end
        end
        return table.concat(o, ",")
    end
    for _, t in ipairs({ { 1, "energy,health,combo,dmg,ss,evis,shank,riposte,kick" }, { 2, "energy,health,combo" }, { 3, "energy,health,combo" },
        { 4, "energy,health,combo,dmg,ss,evis,shank,riposte,kick" }, { 5, "energy,health,combo,ss" }, { 6, "energy,health,combo,dmg,evis" },
        { 9, "energy,health,combo,kick" } }) do
        ns.Options:SelectTab(t[1])
        local got = seen()
        out("  preview tab " .. t[1] .. ": " .. got .. (got == t[2] and " OK" or (" (expect " .. t[2] .. ")")))
    end
    -- 0.18.8: живой кадр на вкладке приёма — все случаи индикации
    db.previewPaused = false
    local box = ns.Preview:Create()
    local function run(tab, field)
        ns.Options:SelectTab(tab)
        box.scripts.OnShow(box)
        local o = {}
        for _ = 1, 6 do
            box.scripts.OnUpdate(box, ns.Logic.PREVIEW_STEP)
            o[#o + 1] = field()
        end
        return table.concat(o, ",")
    end
    out("  riposte tab, marker per step: " .. run(8, function() return tostring(R.riposte.shown) end) .. " (expect 2 of 3 true)")
    out("  kick tab, marker per step: " .. run(10, function() return tostring(R.kick.shown) end) .. " (expect 2 of 3 true)")
    local saveMin, saveMk = db.evisMinCombo, db.evisMarker
    db.evisMarker, db.evisMinCombo = true, 4
    out("  evis tab (min 4), marker/damage per step: " .. run(6, function() return tostring(R.evis.shown) .. "/" .. tostring(R.dmg.shown) end)
        .. " (expect all true/true)")
    out("  general tab, riposte per step: " .. run(1, function() return tostring(R.riposte.shown) end) .. " (expect 1 of 3 true)")
    db.evisMinCombo, db.evisMarker = saveMin, saveMk
    -- 0.18.9: подсветка (как в ретейле) в предпросмотре на вкладке приёма
    local so = { db.ssOverlay, db.ssOverlayPos, db.riposteOverlay, db.comboOverlay }
    db.ssOverlay, db.ssOverlayPos, db.riposteOverlay, db.comboOverlay = true, "outside", true, true
    local function ovSeq(tab, n, dt)
        ns.Options:SelectTab(tab)
        box.scripts.OnShow(box)
        local o = {}
        for _ = 1, n or 6 do
            box.scripts.OnUpdate(box, ns.Logic.PREVIEW_STEP * (dt or 0.75)) -- три четверти шага: энергии уже хватает
            o[#o + 1] = tostring(ns.Overlay:IsShown(ns.Logic.TABS[tab].key) and true or false)
        end
        return table.concat(o, ",")
    end
    -- 1.13.0: оверлей горит, пока на вкладке приёма раскрыт раздел «Сигнальный оверлей»; в такт предпросмотру — нет
    local secs = ns.Options.overlaySections
    local savedSp = db.spoilers
    db.spoilers = {}
    local savedShown = TargetlineFrame.shown
    TargetlineFrame.shown = true
    local function setOpen(key, open)
        local sec = secs[key]
        db.spoilers[sec.section.id] = open
        sec.page:Relayout()
    end
    local nsecs = 0
    for _ in pairs(secs) do nsecs = nsecs + 1 end
    out("  overlay sections: " .. nsecs .. "/" .. #ns.Logic.OVERLAYS .. " ss collapsible=" .. tostring(secs.ss.section.collapsible)
        .. " (expect N/N true)")
    out("  ss tab, section closed, per step: " .. ovSeq(5) .. " (expect all false)")
    setOpen("ss", true)
    out("  ss section open, per step: " .. ovSeq(5) .. " (expect all true)")
    setOpen("ss", false)
    out("  ss section collapsed: " .. tostring(ns.Overlay:IsShown("ss")) .. " (expect false)")
    setOpen("ss", true)
    ns.Options:SelectTab(1); local onGeneral = tostring(ns.Overlay:IsShown("ss"))
    ns.Options:SelectTab(5); local back = tostring(ns.Overlay:IsShown("ss"))
    out("  ss open: general tab " .. onGeneral .. " | back to ss " .. back .. " (expect false | true)")
    out("  riposte tab (its section closed) per step: " .. ovSeq(8) .. " | ss meanwhile " .. tostring(ns.Overlay:IsShown("ss"))
        .. " (expect all false | false)")
    setOpen("combo", true)
    out("  combo section open, per step: " .. ovSeq(3, 4, 1) .. " (expect all true)")
    ns.Options:SelectTab(5)
    db.ssOverlay = false; ns.Overlay:ApplyStyle()
    out("  ss open but «Показывать оверлей» off: " .. ovSeq(5) .. " (expect all false)")
    db.ssOverlay = true; ns.Overlay:ApplyStyle()
    local beforeClose = tostring(ns.Overlay:IsShown("ss"))
    TargetlineFrame.scripts.OnHide(TargetlineFrame)
    out("  window closed: before " .. beforeClose .. " after " .. tostring(ns.Overlay:IsShown("ss")) .. " (expect true after false)")
    db.spoilers = savedSp
    TargetlineFrame.shown = savedShown
    db.ssOverlay = false
    db.ssOverlay, db.ssOverlayPos, db.riposteOverlay, db.comboOverlay = so[1], so[2], so[3], so[4]
    db.ssEnabled, db.evisEnabled, db.shankEnabled, db.riposteEnabled, db.kickEnabled, db.showEnergy, db.showCombo,
        db.showPlayerHealth, db.evisDamage, db.previewPaused, db.lastTab = unpack(saved, 1, 11)
    ns.Options:SelectTab(db.lastTab or 1)
end

-- 0.19: кастбар и имя врага ставит аддон (только у цели)
do
    local db, uf = TargetlineDB, SMOKE_UF
    local cbc, hc, nm = uf.CastBarsContainer, uf.HealthBarsContainer, uf.name
    local function pt(r, i) local p = r.pts[i or 1]; return p and (p[1] .. "/" .. (p[2] == uf and "uf" or p[2] == cbc and "cast" or p[2] == hc and "hc" or "other") .. "/" .. tostring(p[5])) or "none" end
    db.moveEnemyCast, db.moveEnemyName, db.castOffset, db.nameOffset = true, true, 4, 1
    ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    out("plate moved: cast=" .. pt(cbc) .. " (expect TOPLEFT/other/-4) hc=" .. pt(hc) .. " (expect BOTTOMLEFT/other/2 — подставка)"
        .. " name=" .. pt(nm) .. "+" .. pt(nm, 2) .. " justify=" .. tostring(nm.justify) .. " (expect BOTTOM/other/1+none, CENTER)")
    out("plate measured: cast=" .. tostring(db.plateCastHeight) .. " name=" .. tostring(db.plateNameHeight) .. " (expect 28, 11)")
    local hcProxy = hc.pts[1] and hc.pts[1][2]
    local lp = hcProxy and hcProxy.lastPoint
    out("proxy sits where cast was: " .. tostring(lp and lp[1]) .. "/" .. tostring(lp and lp[2] == uf) .. "/" .. tostring(lp and lp[4])
        .. " h=" .. tostring(hcProxy and hcProxy.height) .. " (expect BOTTOMRIGHT/true/-12 h=28)")
    uf:UpdateAnchors() -- игра расставила заново (в моке — ничего не сделала): аддон ставит снова
    out("after game re-anchor: cast=" .. pt(cbc) .. " hc=" .. pt(hc) .. " name=" .. pt(nm) .. " calls=" .. uf.anchorCalls .. " (expect moved again)")
    db.moveEnemyName = false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    ns.Preview.regions.name.SetJustifyH = function(self, j) self.justify = j end
    for _, al in ipairs({ "left", "right", "center" }) do
        db.moveEnemyName, db.nameAlign = true, al; ns.HUD:ApplyLayout(); ns.HUD:Refresh(); ns.Preview:Layout()
        local pn = ns.Preview.regions.name
        local pp = pn.lastPoint or {}
        out("name align " .. al .. " -> game name " .. pt(nm) .. " to " .. tostring(nm.pts[1] and nm.pts[1][3]) .. " points=" .. #nm.pts
            .. " justify=" .. tostring(nm.justify) .. " | preview " .. tostring(pp[1]) .. " to " .. tostring(pp[3]) .. " justify=" .. tostring(pn.justify))
    end
    db.moveEnemyName = false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    out("name unticked: name=" .. pt(nm) .. " justify=" .. tostring(nm.justify) .. " (expect BOTTOMLEFT/hc/2, CENTER) cast still=" .. pt(cbc))
    ns.HUD:OnTargetChanged(); ns.HUD:Detach()
    out("target changed: cast=" .. pt(cbc) .. " (expect BOTTOMLEFT/uf/0) hc=" .. pt(hc) .. " (expect BOTTOMLEFT/cast/2)")
    db.moveEnemyCast = false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    out("cast unticked: cast=" .. pt(cbc) .. " hc=" .. pt(hc) .. " (expect game places)")
    db.moveEnemyCast, db.castOffset, db.nameOffset = true, 2, 2
    ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local info = ns.HUD:Record("smoke") or ""
    for part in info:gmatch("[^|]+") do out("  debug: " .. part) end
end

-- 0.24: профили («Общее» → «Профили»)
do
    local db, L, O = TargetlineDB, ns.Logic, ns.Options
    local list = O.profileList
    local printed = {}
    local realPrint = ns.Print
    ns.Print = function(m) printed[#printed + 1] = m end
    local savedH, savedLang = db.energyHeight, db.language
    local realStock, realStockNames = L.STOCK_PROFILES, L.STOCK_PROFILE_NAMES -- 0.24.4: проба — без настоящих встроенных
    L.STOCK_PROFILES, L.STOCK_PROFILE_NAMES = {}, {}
    db.profiles = {}
    db.energyHeight = 17
    -- 0.25.1: «Сохранить текущий профиль» — окно с полем, «ОК» и «Отмена»
    local function Ask(text)
        SMOKE_POPUP = nil
        O.AskProfileName()
        local dlg = SMOKE_POPUP
        if dlg and text then dlg.eb:SetText(text) end
        return dlg
    end
    local dlg = Ask(nil)
    local d = StaticPopupDialogs.TARGETLINE_SAVE_PROFILE
    out("profile ask: shown=" .. tostring(dlg and dlg.shown) .. " text='" .. tostring(dlg and dlg.eb.text) .. "' focus=" .. tostring(dlg and dlg.eb.focus)
        .. " okEnabled=" .. tostring(dlg and dlg.ok.enabled) .. " label=" .. tostring(d and d.text) .. " buttons=" .. tostring(d and d.button1) .. "/" .. tostring(d and d.button2)
        .. " max=" .. tostring(d and d.maxLetters) .. " (expect true '' true false Название профиля: OK/Cancel-ish 32)")
    dlg.eb:SetText("  Тест  ")
    local okOn = dlg.ok.enabled
    dlg:ClickOk()
    local p1 = db.profiles["Тест"]
    out("profile save: okEnabled=" .. tostring(okOn) .. " closed=" .. tostring(not dlg.shown) .. " saved=" .. tostring(p1 ~= nil) .. " h=" .. tostring(p1 and p1.data.energyHeight)
        .. " lang=" .. tostring(p1 and p1.data.language) .. " rows=" .. #list.entries() .. " line=" .. tostring(list.lines[1] and list.lines[1].name.text)
        .. " del=" .. tostring(list.lines[1] and list.lines[1].del.shown) .. " h=" .. tostring(list.block.h)
        .. " (expect true true true 17 nil 1 Тест true 32)")
    db.energyHeight = 20
    dlg = Ask("Тест"); d.EditBoxOnEnterPressed(dlg.eb) -- Enter; уже есть: окно «Заменить?» (в моке — сразу «Да»)
    local n = 0; for _ in pairs(db.profiles) do n = n + 1 end
    out("profile overwrite (Enter): count=" .. n .. " h=" .. tostring(db.profiles["Тест"].data.energyHeight) .. " closed=" .. tostring(not dlg.shown)
        .. " confirm=" .. tostring(StaticPopupDialogs.TARGETLINE_CONFIRM ~= nil) .. " (expect 1 20 true true)")
    local before = #printed
    dlg = Ask("   ")
    local okBlank = dlg.ok.enabled
    dlg:ClickOk()
    d.EditBoxOnEnterPressed(dlg.eb)
    n = 0; for _ in pairs(db.profiles) do n = n + 1 end
    out("profile empty name: okEnabled=" .. tostring(okBlank) .. " stillOpen=" .. tostring(dlg.shown) .. " count=" .. n .. " hint=" .. tostring(#printed > before) .. " (expect false true 1 true)")
    d.EditBoxOnEscapePressed(dlg.eb)
    out("profile ask escape: closed=" .. tostring(not dlg.shown) .. " count=" .. n .. " (expect true 1)")

    L.STOCK_PROFILES["Сток"] = { energyHeight = 9 }
    list:Sync()
    local l1, l2 = list.lines[1], list.lines[2]
    out("profile list (own only): rows=" .. #list.entries() .. " line1=" .. tostring(l1.name.text) .. " del=" .. tostring(l1.del.shown)
        .. " line2=" .. tostring(l2 and l2.shown) .. " h=" .. tostring(list.block.h) .. " (expect 1 Тест true nil/false 32)")
    db.energyHeight, db.language = 30, "ru"
    l1.load.scripts.OnClick(l1.load)
    out("profile load: own=" .. tostring(db.energyHeight) .. " lang=" .. tostring(db.language)
        .. " layout=" .. tostring(L.ValidLayout(db.layout)) .. " (expect 20 ru true)")
    L.STOCK_PROFILES["Сток"] = nil
    l1.del.scripts.OnClick(l1.del)
    ns.Print = realPrint
    out("profile delete: own=" .. tostring(db.profiles["Тест"] ~= nil) .. " rows=" .. #list.entries() .. " line1shown=" .. tostring(l1.shown) .. " (expect false 0 false)")
    db.energyHeight, db.language = savedH, savedLang
    L.STOCK_PROFILES, L.STOCK_PROFILE_NAMES = realStock, realStockNames
    list:Sync()
    out("profile real stock not listed: rows=" .. #list.entries() .. " (expect 0)")
    ns.Options:Sync()
end

-- 0.23.8: ошибки обработчиков — в журнал; игра не дала двигать части неймплейта — больше не двигаем
do
    local db, uf, U, L = TargetlineDB, SMOKE_UF, ns.Util, ns.Logic
    local before = #caught
    db.errorLog = nil
    local function boom() error("boom") end
    local okSafe = U.Safe("probe", boom)
    U.Safe("probe", boom)
    local log = db.errorLog or {}
    out("safe: ok=" .. tostring(okSafe) .. " entries=" .. #log .. " count=" .. tostring(log[1] and log[1].count)
        .. " msg=" .. tostring(log[1] and log[1].msg and log[1].msg:match("^probe:") ~= nil) .. " (expect false 1 2 true)")

    -- кнопка: прозрачность гасит игра (скрытое число), мерить кнопку нельзя — ховер и нажатие без ошибок
    local art = U.NewIconFace(UIParent, 132219)
    U.SizeIconFace(art, 30)
    art.over.GetAlpha = function() return SECRET end
    art.face.GetWidth = function() error("Action[FrameMeasurement] failed because[Can't measure restricted regions]") end
    local okArt, errArt = origPcall(function()
        art.Enter()
        for _ = 1, 5 do if art.face.scripts.OnUpdate then art.face.scripts.OnUpdate(art.face, 0.05) end end
        art.Down()
        art.Up(true)
        art.Leave()
        for _ = 1, 8 do if art.face.scripts.OnUpdate then art.face.scripts.OnUpdate(art.face, 0.05) end end
    end)
    out("icon feedback with secret alpha: ok=" .. tostring(okArt) .. " " .. tostring(errArt or "")
        .. " overAlpha=" .. tostring(art.over.alpha) .. " fadeDone=" .. tostring(art.face.scripts.OnUpdate == nil) .. " (expect true 0 true)")
    art.Down()
    local ip = art.icon.lastPoint or {}
    out("pressed inset from stored size: " .. tostring(ip[4]) .. "," .. tostring(ip[5]) .. " (expect -2,2)")

    -- игра запрещает трогать кастбар врага: один раз — и до перезагрузки его ставит игра
    local cbc = uf.CastBarsContainer
    local realSet = cbc.SetPoint
    local setCalls = 0
    cbc.SetPoint = function()
        setCalls = setCalls + 1
        error("FontString:GetPoint(): Action[FrameMeasurement] failed because[Can't measure restricted regions] Lua Taint: Targetline")
    end
    local printed = 0
    local realPrint = ns.Print
    ns.Print = function() printed = printed + 1 end
    db.moveEnemyCast, db.moveEnemyName = true, true
    ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local callsAfterBlock = setCalls
    ns.HUD:Refresh(); ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local retries = setCalls - callsAfterBlock
    if uf.UpdateAnchors then origPcall(uf.UpdateAnchors, uf) end -- игра расставила сама (мок зовёт SetPoint) — аддон не вмешивается
    retries = retries + (setCalls - callsAfterBlock - retries - 1)
    ns.Print = realPrint
    local stack = L.LayoutStack and L.LayoutStack(db, nil)
    local info = ns.HUD:PlateDebugInfo() or ""
    out("plate blocked: flag=" .. tostring(L.platePartsBlocked) .. " castShown=" .. tostring(L.ItemShown(db, "cast", nil))
        .. " printed=" .. printed .. " retriesAfterBlock=" .. retries
        .. " debugBlocked=" .. tostring(info:find("blocked=", 1, true) ~= nil and info:find("blocked=false", 1, true) == nil)
        .. " logged=" .. tostring((function() for _, e in ipairs(db.errorLog or {}) do if e.msg:find("plate parts blocked", 1, true) then return true end end return false end)())
        .. " (expect true false 1 0 true true)")
    -- назад, чтобы остальные пробы шли как раньше
    L.platePartsBlocked = false
    cbc.SetPoint = realSet
    ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    db.errorLog = nil
    for i = #caught, before + 1, -1 do table.remove(caught, i) end -- ошибки этой пробы — намеренные
end

-- 0.22: кнопка Kick у полосы каста врага
do
    local db = ns.db
    local K = ns.KickButtons
    local p1 = CreateFrame("Frame", "NamePlate1", WorldFrame); p1.unitToken = "nameplate1"
    local p2 = CreateFrame("Frame", "NamePlate2", WorldFrame); p2.unitToken = "nameplate2"
    local p3 = CreateFrame("Frame", "NamePlate3", WorldFrame); p3.unitToken = "nameplate3"
    local platesBy = { nameplate1 = p1, nameplate2 = p2 }
    local savedNP = C_NamePlate
    C_NamePlate = { GetNamePlateForUnit = function(u) return platesBy[u] end,
        GetNamePlates = function() local t = {} for _, p in pairs(platesBy) do t[#t + 1] = p end return t end }
    local casting = {}
    local savedCast, savedChan = UnitCastingInfo, UnitChannelInfo
    UnitCastingInfo = function(u)
        local c = casting[u]
        if not c then return nil end
        local locked = (c == "locked") or (c == "secret" and SECRET) or nil
        return SECRET_MODE and SECRET or "Огненный шар", nil, 1, 0, 1, false, "guid", locked, 133
    end
    UnitChannelInfo = function() return nil end
    local attrBefore = ATTR_IN_COMBAT or 0
    local lockBefore = SMOKE_LOCKDOWN
    SMOKE_LOCKDOWN = false
    db.kickButton = true
    K:Refresh()
    K:OnPlateAdded("nameplate1"); K:OnPlateAdded("nameplate2")
    local r1, r2 = K.recs[p1], K.recs[p2]
    platesBy.target = p1 -- 0.23.5: Kick — только у цели
    local function st(r) if not r then return "none" end return (r.kick.face.shown and "face" or "-") .. "/" .. (r.kick.blocker.shown == false and "open" or "shield") .. "/" .. tostring(r.kick.look) end
    if not r1 then
        out("kick buttons: no button (" .. K:Describe() .. ")" .. (SECRET_MODE and " (secret: lockdown always on — expected)" or " EXPECTED A BUTTON"))
    else
        local b = r1.kick.btn
        out("kick buttons: created tmpl=" .. tostring(b.template) .. " parent=" .. tostring(b.gateParent == p1) .. " type=" .. tostring(b.attrs and b.attrs.type)
            .. " macro=" .. tostring(b.attrs and b.attrs.macrotext):gsub("\n", "\n") .. " shown=" .. tostring(b.shown ~= false) .. " size=" .. tostring(b.width)
            .. " idle=" .. st(r1) .. " (expect SecureActionButtonTemplate true macro /target nameplate1\n/cast Пинок true 28 -/shield/hide)")
        casting.nameplate1 = true; K:OnCast("nameplate1")
        local s1, s2 = st(r1), st(r2)
        KICK_CD = true; K:UpdateAll(); local sCd = st(r1); KICK_CD = false
        casting.nameplate1 = "locked"; K:OnCast("nameplate1"); local sLock = st(r1)
        casting.nameplate1 = "secret"; K:OnCast("nameplate1"); local sSecret = st(r1) .. " face a=" .. tostring(r1.kick.face.alpha)
        casting.nameplate1 = nil; K:OnCast("nameplate1"); local sEnd = st(r1)
        out("kick buttons: cast " .. s1 .. " other " .. s2 .. " | cooldown " .. sCd .. " | locked " .. sLock .. " | secret lock " .. sSecret .. " | end " .. sEnd
            .. " (expect face/open/ready -/shield/hide | face/open/grey | -/shield/hide | face/open/ready a=fromBool | -/shield/hide)")
        -- 0.23.5: другой кастер — без кнопки, пока игрок не переключится на него
        casting.nameplate2 = true; K:OnCast("nameplate2"); local o1 = st(r2)
        platesBy.target = p2; K:UpdateAll(); local o2 = st(r2)
        casting.nameplate1 = true; K:OnCast("nameplate1"); local o3 = st(r1)
        platesBy.target = p1; K:UpdateAll(); local o4 = st(r1) .. " " .. st(r2)
        casting.nameplate1, casting.nameplate2 = nil, nil; K:UpdateAll()
        out("kick target only: other caster " .. o1 .. " | switched " .. o2 .. " | old target casts " .. o3 .. " | back " .. o4
            .. " (expect -/shield/hide | face/open/ready | -/shield/hide | face/open/ready -/shield/hide)")
        -- бой: рамка 1 досталась врагу с другим токеном, появилась новая рамка 3
        SMOKE_LOCKDOWN = true
        local attrs0 = ATTR_IN_COMBAT or 0
        platesBy.nameplate5 = p1; platesBy.nameplate1 = nil; p1.unitToken = "nameplate5"
        K:OnPlateRemoved("nameplate1"); K:OnPlateAdded("nameplate5")
        casting.nameplate5 = true; K:OnCast("nameplate5")
        local sMis = st(r1) .. " mismatch=" .. tostring(r1.mismatch)
        platesBy.nameplate3 = p3
        K:OnPlateAdded("nameplate3")
        local made3 = K.recs[p3] ~= nil
        local attrsCombat = (ATTR_IN_COMBAT or 0) - attrs0
        SMOKE_LOCKDOWN = false
        K:Refresh()
        out("kick buttons: combat new token " .. sMis .. " new plate made=" .. tostring(made3) .. " attrs in combat=" .. attrsCombat
            .. " | after combat macro=" .. tostring(r1.kick.btn.attrs.macrotext):gsub("\n", "\n") .. " " .. st(r1) .. " plate3=" .. tostring(K.recs[p3] ~= nil)
            .. " (expect -/shield/hide true false 0 | /target nameplate5\n/cast Пинок face/open/ready true)")
        db.kickButtonSide, db.kickButtonSize = "left", 36
        K:Refresh()
        local pt, w36 = r1.kick.btn.lastPoint, r1.kick.btn.width
        db.kickButton = false; K:Refresh()
        local offShown = r1.kick.btn.shown
        db.kickButton, db.kickButtonSide, db.kickButtonSize = true, "right", 28
        K:Refresh()
        out("kick buttons: left side point=" .. tostring(pt and pt[1]) .. "/" .. tostring(pt and pt[3]) .. " size=" .. tostring(w36)
            .. " | off shown=" .. tostring(offShown) .. " | " .. K:Describe() .. " (expect CENTER/BOTTOM 36 | false)")
        -- сдвиги Kick
        db.kickButtonX, db.kickButtonY = 10, -5; K:Refresh()
        local kpt = r1.kick.btn.lastPoint
        db.kickButtonX, db.kickButtonY = 0, 0; K:Refresh()
        out("kick buttons: shifted x=" .. tostring(kpt and kpt[4]) .. " y=" .. tostring(kpt and kpt[5]) .. " (expect 10 9)")
        -- 1.1.0: кнопки остальных приёмов — у выбранной полосы, только у цели; засечка выключена — кнопка и цвет полосы работают
        do
            local sv = { db.ssButton, db.ssMarker, db.ssBarTint, db.ssButtonBar, db.ssButtonShow, db.ssButtonY }
            platesBy.target = p1
            db.ssButton, db.ssMarker, db.ssBarTint, db.ssButtonY = true, false, true, 0
            local realName = C_Spell.GetSpellName -- в моке у Коварного удара нет имени: без имени нет и макроса
            C_Spell.GetSpellName = function(id) if id == 1752 then return "Коварный удар" end return realName(id) end
            K:UpdateSpell()
            K:Refresh()
            local sb = r1.skills.ss
            local function sst() return (sb.face.shown and "face" or "-") .. "/" .. tostring(sb.look) end
            local function tint() return tostring((ns.HUD:ActiveTint())) end
            setAndFire(60, 1); K:UpdateAll()
            local hi = sst() .. " tint=" .. tint() .. " active=" .. tostring(ns.HUD:SkillState("ss").active)
            setAndFire(10, 1); K:UpdateAll()
            local lo = sst() .. " tint=" .. tint()
            db.ssButtonShow = "lit"; K:UpdateAll()
            local litOnly = sst()
            db.ssButtonShow = "visible"
            local yEnergy = sb.btn.lastPoint and sb.btn.lastPoint[5]
            db.ssButtonBar = "cast"; K:Refresh()
            local yCast = sb.btn.lastPoint and sb.btn.lastPoint[5]
            db.ssButtonBar = "energy"; K:Refresh()
            -- сверху — последний в L.SKILL_KEYS: окно Riposte перекрывает Коварный удар
            setAndFire(60, 1)
            RIPOSTE_WINDOW = true; fire("SPELL_UPDATE_USABLE")
            local both = tint()
            RIPOSTE_WINDOW = false; fire("SPELL_UPDATE_USABLE")
            local after = tint()
            platesBy.target = p2; K:UpdateAll()
            local other = sst()
            platesBy.target = p1
            db.ssButton, db.ssMarker, db.ssBarTint, db.ssButtonBar, db.ssButtonShow, db.ssButtonY = sv[1], sv[2], sv[3], sv[4], sv[5], sv[6]
            C_Spell.GetSpellName = realName
            K:UpdateSpell()
            K:Refresh(); K:UpdateAll()
            out("skill buttons: ss macro=" .. tostring(sb.btn.attrs and sb.btn.attrs.macrotext):gsub("%c", " ") .. " | e=60 " .. hi .. " | e=10 " .. lo
                .. " | lit only " .. litOnly .. " | y energy=" .. tostring(yEnergy) .. " cast=" .. tostring(yCast)
                .. " | riposte+ss tint=" .. both .. " then " .. after .. " | not target " .. other .. " | " .. K:Describe()
                .. " (expect /target nameplate5 /cast Коварный удар | face/ready tint=ss active=true (засечка выключена) | face/grey tint=nil (secret: ready, curve)"
                .. " | -/hide | energy > cast | riposte then ss | -/hide)")
        end
        -- 1.1.0: «Только если бафф не действует» у кнопки: пока Мясорубка висит — кнопки нет при любом «Когда видна»
        do
            local sv = { db.sndEnabled, db.sndButton, db.sndButtonShow, db.sndButtonAuraOnly, db.sndAuraOnly }
            local realKnown, realName, savedAuras = IsPlayerSpell, C_Spell.GetSpellName, SMOKE_AURAS
            IsPlayerSpell = function(id) if id == 6774 then return true end return realKnown(id) end
            C_Spell.GetSpellName = function(id) if id == 6774 then return "Мясорубка" end return realName(id) end
            platesBy.target = p1
            db.sndEnabled, db.sndButton, db.sndButtonShow, db.sndButtonAuraOnly, db.sndAuraOnly = true, true, "always", true, false
            fire("SPELLS_CHANGED"); K:UpdateSpell(); K:Refresh()
            local sb = r1.skills.snd
            local function look() return (sb.face.shown and "face" or "-") .. "/" .. tostring(sb.look) end
            SMOKE_AURAS = {}
            setAndFire(60, 1); K:UpdateAll(); local none = look()
            SMOKE_AURAS = { { spellId = 6774, expirationTime = GetTime() + 20 } }
            setAndFire(60, 1); K:UpdateAll(); local up = look()
            setAndFire(60, 0); K:UpdateAll(); local upNoPoints = look() -- сразу после Мясорубки поинтов нет
            db.sndButtonShow = "visible"; setAndFire(60, 1); K:UpdateAll(); local upVisible = look()
            db.sndButtonAuraOnly = false; setAndFire(60, 1); K:UpdateAll(); local optOff = look()
            -- в бою игра молчит о баффе: прячем по своему таймеру от вашего применения
            db.sndButtonAuraOnly = true; SMOKE_AURAS = {}
            local savedCombat = ns.HUD.inCombat
            ns.HUD.inCombat = true
            setAndFire(60, 5); K:UpdateAll(); local silent = look()
            fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 6774); K:UpdateAll(); local timer = look()
            ns.HUD.inCombat = false; setAndFire(60, 1); K:UpdateAll(); local outCombat = look()
            ns.HUD.inCombat = savedCombat
            local dbg = ns.HUD:AuraDebugInfo():match("snd casts=[^|]*") or "?"
            SMOKE_AURAS = savedAuras
            IsPlayerSpell, C_Spell.GetSpellName = realKnown, realName
            db.sndEnabled, db.sndButton, db.sndButtonShow, db.sndButtonAuraOnly, db.sndAuraOnly = sv[1], sv[2], sv[3], sv[4], sv[5]
            fire("SPELLS_CHANGED"); K:UpdateSpell(); K:Refresh(); K:UpdateAll()
            out("snd button aura: none " .. none .. " | buff up (always) " .. up .. " | buff up, 0 points (always) " .. upNoPoints .. " | buff up (visible) " .. upVisible
                .. " | option off " .. optOff .. " | combat, game silent " .. silent .. " | after own cast " .. timer
                .. " | out of combat " .. outCombat .. " | " .. dbg
                .. " (expect face/ready | -/hide | -/hide | -/hide | face/ready | face/ready | -/hide | face/ready | casts=1 points=5 duration=21; secret: ready or curve)")
        end
        -- 0.23: «Ускользание» и зелье у полосы здоровья героя — только на неймплейте цели (2.0.0: сэйвы)
        SMOKE_EVASION = true; SMOKE_BAG[118] = 3
        db.evasionEnabled, db.potionEnabled, db.potionItem = true, true, 118
        db.evasionButtonHealth, db.potionButtonHealth = 100, 100
        db.evasionButtonX, db.evasionButtonY = 10, -5
        platesBy.target = p2
        K:UpdateSpell(); K:Refresh(); K:UpdateAll()
        local function hb(r, key) local b = r.saves[key]; return tostring(b.look) .. (b.face.shown and "+face" or "") end
        local e, pz = r2.saves.evasion.btn, r2.saves.potion.btn
        local ept, ppt = e.lastPoint or {}, pz.lastPoint or {}
        out("health buttons: evasion " .. tostring(ept[1]) .. "/" .. tostring(ept[3]) .. " x=" .. tostring(ept[4]) .. " type=" .. tostring(e.attrs and e.attrs.type)
            .. " spell=" .. tostring(e.attrs and e.attrs.spell ~= nil) .. " size=" .. tostring(e.width)
            .. " | potion x=" .. tostring(ppt[4]) .. " dy=" .. tostring((ppt[5] or 0) - (ept[5] or 0)) .. " type=" .. tostring(pz.attrs and pz.attrs.type)
            .. " item=" .. tostring(pz.attrs and pz.attrs.item) .. " icon=" .. tostring(r2.saves.potion.icon.file) .. " count=" .. tostring(r2.saves.potion.count and r2.saves.potion.count.text)
            .. " | target " .. hb(r2, "evasion") .. " " .. hb(r2, "potion") .. " other " .. hb(r1, "evasion") .. " " .. hb(r1, "potion")
            .. " (expect CENTER/BOTTOM x=10 spell true 28 | x=233 dy=5 item:118 100118 3 | ready+face ready+face other hide hide)")
        -- 0.23.2: ховер и нажатие — только картинка
        do
            local b, art = r2.saves.evasion.btn, r2.saves.evasion.art
            local h = b.hooks or {}
            local attrs0 = ATTR_IN_COMBAT or 0
            SMOKE_LOCKDOWN = true
            local function fs() return string.format("over=%s pushed=%s hov=%s", tostring(art.over.alpha), tostring(art.pushed.shown), tostring(art.hovered)) end
            h.OnEnter(b); local s1 = tostring(art.face.scripts and art.face.scripts.OnUpdate ~= nil)
            art.face.scripts.OnUpdate(art.face, 1); local s2 = fs()
            h.OnMouseDown(b, "LeftButton"); local s3 = fs() .. " inset=" .. tostring(art.icon.lastPoint and art.icon.lastPoint[4])
            b.mouseOver = true; h.OnMouseUp(b, "LeftButton"); b.mouseOver = nil; local s4 = fs() .. " inset=" .. tostring(art.icon.lastPoint and art.icon.lastPoint[4])
            h.OnLeave(b); art.face.scripts.OnUpdate(art.face, 1); local s5 = fs() .. " running=" .. tostring(art.face.scripts.OnUpdate ~= nil)
            h.OnEnter(b); h.OnMouseDown(b, "LeftButton")
            SMOKE_BAG[118] = 3; db.evasionEnabled = true
            local savedTarget = platesBy.target; platesBy.target = nil; K:UpdateAll(); platesBy.target = savedTarget; K:UpdateAll()
            local s6 = fs()
            SMOKE_LOCKDOWN = false
            out("button feedback: enter anim=" .. s1 .. " | " .. s2 .. " | down " .. s3 .. " | up " .. s4 .. " | leave " .. s5 .. " | hidden+shown " .. s6
                .. " attrs in combat=" .. ((ATTR_IN_COMBAT or 0) - attrs0)
                .. " (expect true | over=1 pushed=false hov=true | pushed=true inset=-2 (size 28) | pushed=false inset=0 | over=0 hov=false running=false | over=0 pushed=false hov=false 0)")
        end
        -- 0.23.3: порог здоровья (здоровье игрока 30%) и слой выше HUD
        do
            db.evasionButtonHealth, db.potionButtonHealth = 50, 20
            K:UpdateAll(); local t1 = hb(r2, "evasion") .. " " .. hb(r2, "potion")
            SMOKE_SET_MY_HP(100); K:UpdateAll(); local t2 = hb(r2, "evasion") .. " " .. hb(r2, "potion")
            SMOKE_SET_MY_HP(300)
            local realHp = UnitHealth
            UnitHealth = function(u) if u == "player" then return SECRET end return realHp(u) end
            K:UpdateAll()
            local t3 = hb(r2, "evasion") .. " a=" .. tostring(r2.saves.evasion.face.alpha) .. " " .. hb(r2, "potion") .. " a=" .. tostring(r2.saves.potion.face.alpha)
            UnitHealth = realHp
            db.evasionButtonHealth, db.potionButtonHealth = 100, 100
            K:UpdateAll()
            local lvl = (r2.saves.evasion.btn.level or 0) - (p2.level or 5)
            out("health threshold: hp30 ev<50 pot<20 " .. t1 .. " | hp10 " .. t2 .. " | secret hp " .. t3 .. " | level over plate=" .. lvl
                .. " (expect ready+face hide | ready+face ready+face | ready+face a=1 ready+face a=0 | 40)")
            -- 0.23.9: неймплейт — в слое WORLD (ниже всего); кнопка и картинка — в слое HUD, картинка выше HUD
            local hs, hl = ns.HUD:Level()
            if not hl then ns.HUD:Refresh(); hs, hl = ns.HUD:Level() end
            K:UpdateAll()
            local f = r2.saves.evasion.face
            out("plate button layer: btn=" .. tostring(r2.saves.evasion.btn.strata) .. " hud=" .. tostring(hs) .. " face=" .. tostring(f:GetFrameStrata())
                .. " faceOverHud=" .. tostring(hl and f.level and (f.level - hl)) .. " (expect MEDIUM MEDIUM MEDIUM 30)")
        end
        local function blk(b) return " shield=" .. tostring(b.blocker.shown ~= false) .. " cd=" .. tostring(b.cd and b.cd.shown) end
        SMOKE_BAG[118] = 0; K:UpdateAll(); local empty = hb(r2, "potion") .. blk(r2.saves.potion)
        SMOKE_BAG[118] = 3; SMOKE_ITEM_CD = { [118] = true }; K:UpdateAll(); local cd = hb(r2, "potion") .. blk(r2.saves.potion); SMOKE_ITEM_CD = nil
        K:UpdateAll(); local after = hb(r2, "potion") .. blk(r2.saves.potion)
        out("save cooldown (2.9.0): empty " .. empty .. " | cooldown " .. cd .. " | ready again " .. after
            .. " (expect empty+face shield=true cd=false | cooldown+face shield=true cd=true | ready+face shield=false cd=false)")
        do -- 2.10.2: залипший isOnGCD при настоящей перезарядке, перезарядка «на паузе», зелье «на паузе»
            local realCd = C_Spell.GetSpellCooldown
            local mode
            C_Spell.GetSpellCooldown = function(id)
                if id == 61304 then return { isActive = mode == "gcd", isEnabled = true, startTime = 0, duration = 0 } end
                if id == 5277 then
                    if mode == "real" then return { isActive = true, isEnabled = true, isOnGCD = false, startTime = 100, duration = 120 } end
                    if mode == "hold" then return { isActive = false, isEnabled = false, startTime = SECRET, duration = SECRET } end
                    return { isActive = true, isEnabled = true, isOnGCD = true, startTime = SECRET, duration = SECRET }
                end
                return realCd(id)
            end
            mode = "real"; K:UpdateAll(); local real = hb(r2, "evasion") .. blk(r2.saves.evasion)
            mode = "stale"; K:UpdateAll(); local stale = hb(r2, "evasion") .. blk(r2.saves.evasion)
            mode = "gcd"; K:UpdateAll(); local gcd = hb(r2, "evasion")
            mode = "hold"; K:UpdateAll(); local hold = hb(r2, "evasion") .. blk(r2.saves.evasion)
            C_Spell.GetSpellCooldown = realCd
            local realC = C_Container and C_Container.GetItemCooldown
            local realG = GetItemCooldown
            local function held() return 1000, 0, 0 end
            if C_Container then C_Container.GetItemCooldown = held end
            GetItemCooldown = held
            K:UpdateAll(); local pot = hb(r2, "potion") .. blk(r2.saves.potion)
            if C_Container then C_Container.GetItemCooldown = realC end
            GetItemCooldown = realG
            K:UpdateAll(); local back = hb(r2, "evasion") .. " " .. hb(r2, "potion")
            do -- 2.11.0: Исчезновение без порошка — серое и не нажимается; с талантом «Экономия реагентов» — готово
                local known0 = IsPlayerSpell
                local econ = false
                IsPlayerSpell = function(id)
                    if id == 1856 then return true end
                    if id == 1262662 then return econ end
                    return known0(id)
                end
                local realName = C_Spell.GetSpellName
                C_Spell.GetSpellName = function(id) if id == 1856 then return "Vanish" end return realName(id) end
                ns.Saves:UpdateSpells()
                local vOn, vH, vB = db.vanishEnabled, db.vanishButtonHealth, db.vanishButton
                db.vanishEnabled, db.vanishButtonHealth, db.vanishButton = true, 100, true
                fire("SPELLS_CHANGED"); K:Refresh(); K:UpdateAll()
                SMOKE_BAG[5140] = 0; K:UpdateAll(); local none = hb(r2, "vanish") .. blk(r2.saves.vanish)
                SMOKE_BAG[5140] = 5; K:UpdateAll(); local have = hb(r2, "vanish") .. blk(r2.saves.vanish)
                SMOKE_BAG[5140] = 0; econ = true; K:UpdateAll(); local talent = hb(r2, "vanish") .. blk(r2.saves.vanish)
                local dbg = ns.Saves:DebugInfo():match("vanish:[^|]*")
                IsPlayerSpell = known0; SMOKE_BAG[5140] = nil; C_Spell.GetSpellName = realName
                ns.Saves:UpdateSpells()
                db.vanishEnabled, db.vanishButtonHealth, db.vanishButton = vOn, vH, vB
                fire("SPELLS_CHANGED"); K:Refresh(); K:UpdateAll()
                out("vanish reagent (2.11.0): no powder " .. none .. " | powder " .. have .. " | no powder + talent " .. talent
                    .. " | debug " .. tostring(dbg)
                    .. " (expect empty+face shield=true cd=false | ready+face shield=false cd=false | ready+face shield=false cd=false | vanish:ready reagent=0 economy=true)")
            end
            out("save cooldown (2.10.2): real cd " .. real .. " | stale onGCD " .. stale .. " | during gcd " .. gcd .. " | on hold " .. hold
                .. " | potion on hold " .. pot .. " | back " .. back
                .. " (expect cooldown+face shield=true cd=true | cooldown+face shield=true | ready+face | cooldown+face shield=true | cooldown+face shield=true | ready+face ready+face)")
        end
        db.playerHealthText = "none"; K:Refresh(); local xNoText = (r2.saves.evasion.btn.lastPoint or {})[4]
        db.playerHealthText = "percent"
        db.evasionEnabled = false; K:Refresh(); local potAlone = (r2.saves.potion.btn.lastPoint or {})[4]
        platesBy.target = nil; db.evasionEnabled = true; K:Refresh(); K:UpdateAll()
        out("health buttons: empty " .. empty .. " | cooldown " .. cd .. " | no text x=" .. tostring(xNoText) .. " | potion alone x=" .. tostring(potAlone)
            .. " | no target " .. hb(r2, "evasion") .. " " .. hb(r2, "potion") .. " | " .. K:Describe()
            .. " (expect empty+face … | cooldown+face … | x=10 (text no longer matters) | x=233 (2.0.0: не зависит от «Ускользания») | hide hide)")
        db.evasionEnabled, db.potionEnabled, db.potionItem, db.evasionButtonX, db.evasionButtonY = false, false, 0, 137, 0
        db.evasionButtonHealth, db.potionButtonHealth = 50, 40
        SMOKE_EVASION = false; K:UpdateSpell(); K:Refresh()
    end
    casting = {}
    UnitCastingInfo, UnitChannelInfo = savedCast, savedChan
    C_NamePlate = savedNP
    SMOKE_LOCKDOWN = lockBefore
    if attrBefore ~= (ATTR_IN_COMBAT or 0) then out("kick buttons: ATTRIBUTES SET IN COMBAT: " .. ((ATTR_IN_COMBAT or 0) - attrBefore)) end
    for _, r in pairs(K.recs) do r.shown = nil end
    K.byUnit = {}
end

-- 0.23.6: «Показать все» в правом верхнем углу предпросмотра (кроме «Общего»)
do
    local db, R = TargetlineDB, ns.Preview.regions
    local saved = { db.ssEnabled, db.kickEnabled, db.kickButton, db.previewPaused, db.lastTab, db.previewShowAll }
    db.ssEnabled, db.kickEnabled, db.kickButton, db.previewPaused = true, true, true, true
    local cb
    for _, f in ipairs(ALL) do
        local lp = f.lastPoint
        if f.template == "UICheckButtonTemplate" and lp and lp[1] == "TOPRIGHT" then cb = f end
    end
    local function st() return (R.kick.shown and "kick" or "-") .. "/" .. (R.kickBtn.shown and "btn" or "-") end
    db.previewShowAll = false
    db.lastTab = 1; ns.Preview:Layout(); local g = tostring(cb and cb.shown) .. " " .. st()
    db.lastTab = 5; ns.Preview:Layout(); local off = tostring(cb and cb.shown) .. " " .. st()
    if cb then cb.checked = true; cb.GetChecked = function(self) return self.checked end; cb.scripts.OnClick(cb) end
    local on = tostring(db.previewShowAll) .. " " .. st()
    db.lastTab = 2; ns.Preview:Layout(); local bars = tostring(cb and cb.shown) .. " " .. st()
    db.lastTab = 1; ns.Preview:Layout(); local g2 = tostring(cb and cb.shown)
    db.ssEnabled, db.kickEnabled, db.kickButton, db.previewPaused, db.lastTab, db.previewShowAll = unpack(saved)
    ns.Preview:Layout()
    out("preview show all: found=" .. tostring(cb ~= nil) .. " general " .. g .. " | ss off " .. off .. " | ss on " .. on .. " | bars " .. bars .. " | general again " .. g2
        .. " (expect true general false kick/btn | ss off true -/- | ss on true kick/btn | bars true kick/btn | general again false)")
end

-- 0.23: кнопки в предпросмотре
do
    local db, R = TargetlineDB, ns.Preview.regions
    local saved = { db.kickEnabled, db.kickButton, db.evasionEnabled, db.potionEnabled, db.potionItem, db.previewPaused, db.lastTab, db.showPlayerHealth }
    db.kickEnabled, db.kickButton, db.evasionEnabled, db.potionEnabled, db.potionItem = true, true, true, true, 118
    db.showPlayerHealth, db.previewPaused = true, true
    local function st()
        local function one(f) return f and f.shown ~= false and "1" or "0" end
        return one(R.kickBtn) .. one(R.evasionBtn) .. one(R.potionBtn)
    end
    local res = {}
    for _, t in ipairs({ { "general", 1 }, { "bars", 2 }, { "kick", 9 }, { "ss", 5 }, { "saves", 30 }, { "potion", 34 } }) do
        db.lastTab = t[2]; ns.Preview:Layout()
        res[#res + 1] = t[1] .. "=" .. st()
    end
    db.lastTab = 1; ns.Preview:Layout()
    local kp, ep, pp = R.kickBtn.lastPoint or {}, R.evasionBtn.lastPoint or {}, R.potionBtn.lastPoint or {}
    local potIcon = R.potionBtn.art and R.potionBtn.art.icon and R.potionBtn.art.icon.file
    db.kickButtonX, db.kickButtonY, db.kickButtonSide = 10, -5, "left"; ns.Preview:Layout()
    local kp2 = R.kickBtn.lastPoint or {}
    db.kickButtonX, db.kickButtonY, db.kickButtonSide = 0, 0, "right"
    db.kickButton = false; ns.Preview:Layout(); local offKick = st()
    db.kickEnabled, db.kickButton, db.evasionEnabled, db.potionEnabled, db.potionItem, db.previewPaused, db.lastTab, db.showPlayerHealth = unpack(saved)
    ns.Preview:Layout()
    out("preview buttons: " .. table.concat(res, " ") .. " | kick " .. tostring(kp[1]) .. "/" .. tostring(kp[3]) .. " x=" .. tostring(kp[4])
        .. " left shifted " .. tostring(kp2[1]) .. "/" .. tostring(kp2[3]) .. " x=" .. tostring(kp2[4]) .. " y-diff=" .. tostring((kp2[5] or 0) - (kp[5] or 0))
        .. " | evasion " .. tostring(ep[1]) .. "/" .. tostring(ep[3]) .. " x=" .. tostring(ep[4]) .. " potion x=" .. tostring(pp[4]) .. " icon=" .. tostring(potIcon)
        .. " | kick off " .. offKick
        .. " (expect general=111 bars=000 kick=100 ss=000 saves=011 potion=001 | CENTER/CENTER x=0 (93 in secret: defaults) left CENTER/CENTER x=10 y-diff=-5 | CENTER/CENTER x=137 potion x=233 icon=100118 | 011)")
end

-- 1.1.0: кнопки остальных приёмов в предпросмотре — на «Общем» и своей вкладке, у выбранной полосы
do
    local db, R = TargetlineDB, ns.Preview.regions
    local saved = { db.ssEnabled, db.ssButton, db.ssMarker, db.ssButtonBar, db.ssButtonShow, db.previewPaused, db.lastTab }
    db.ssEnabled, db.ssButton, db.ssMarker, db.previewPaused = true, true, false, true
    local function one(f) return f and f.shown ~= false and "1" or "0" end
    local res = {}
    for _, t in ipairs({ { "general", 1 }, { "ss", 5 }, { "kick", 10 } }) do
        db.lastTab = t[2]; ns.Preview:Layout()
        res[#res + 1] = t[1] .. "=" .. one(R.ssBtn)
    end
    db.lastTab = 5; ns.Preview:Layout()
    local yE = (R.ssBtn.lastPoint or {})[5]
    db.ssButtonBar = "cast"; ns.Preview:Layout()
    local yC = (R.ssBtn.lastPoint or {})[5]
    db.ssButtonBar = "energy"; db.ssButtonShow = "lit"; ns.Preview:Layout()
    local lit = one(R.ssBtn)
    db.ssEnabled, db.ssButton, db.ssMarker, db.ssButtonBar, db.ssButtonShow, db.previewPaused, db.lastTab = unpack(saved)
    ns.Preview:Layout()
    out("preview skill buttons: " .. table.concat(res, " ") .. " | y energy=" .. tostring(yE) .. " cast=" .. tostring(yC)
        .. " | lit only (paused, energy enough) " .. lit .. " | goto ssBtn=" .. tostring(ns.Logic.PREVIEW_GOTO.ssBtn[2])
        .. " (expect general=1 ss=1 kick=0 | energy above cast | 1 | Кнопка)")
end

-- 1.12.0: «Отключить» внизу страницы каждого приёма — приём выключается, открываются «Приёмы»
do
    local db = TargetlineDB
    local saved = { db.ssEnabled, db.kickEnabled, db.lastTab }
    local btns = {}
    for _, f in ipairs(ALL) do
        if f.template == "UIPanelButtonTemplate" and (f.text == "Отключить" or f.text == "Disable") then btns[#btns + 1] = f end
    end
    db.ssEnabled, db.kickEnabled = true, true
    ns.Options:Sync()
    ns.Options:SelectTab(5)
    local ssBtn
    for _, b in ipairs(btns) do
        local par = b.gateParent and b.gateParent.gateParent
        if par and par.shown ~= false then ssBtn = ssBtn or b end
    end
    local before = tostring(db.lastTab)
    if ssBtn and ssBtn.scripts.OnClick then ssBtn.scripts.OnClick(ssBtn) end
    local res = tostring(db.ssEnabled) .. " tab=" .. tostring(db.lastTab) .. " kick still " .. tostring(db.kickEnabled)
    db.ssEnabled, db.kickEnabled = saved[1], saved[2]
    ns.Options:Sync(); ns.Options:SelectTab(saved[3] or 1)
    out("disable skill button: count=" .. #btns .. "/" .. (#ns.Logic.SKILLS + #ns.Logic.SAVES) .. " on ss page=" .. tostring(ssBtn ~= nil)
        .. " | before tab=" .. before .. " after ss=" .. res .. " (expect count=N/N on ss page=true | before tab=5 after ss=false tab=4 kick still true)")
end

-- 1.11.0: «Показать все кнопки» — справа от «Остановить», все включённые кнопки на любой вкладке, всегда видны
do
    local db, R = TargetlineDB, ns.Preview.regions
    local saved = { db.ssEnabled, db.ssButton, db.ssButtonShow, db.kickEnabled, db.kickButton, db.evasionEnabled, db.potionEnabled,
        db.potionItem, db.showPlayerHealth, db.previewPaused, db.lastTab, db.previewShowButtons, db.gougeEnabled, db.gougeButton }
    db.ssEnabled, db.ssButton, db.ssButtonShow, db.kickEnabled, db.kickButton = true, true, "lit", true, true
    db.evasionEnabled, db.potionEnabled, db.potionItem, db.showPlayerHealth, db.previewPaused = true, true, 118, true, true
    db.gougeEnabled, db.gougeButton = false, true
    local cb
    for _, f in ipairs(ALL) do
        local lp = f.lastPoint
        local t = f.label and f.label.text
        if f.template == "UICheckButtonTemplate" and lp and (t == "Показать все кнопки" or t == "Show all buttons") then cb = f end
    end
    local function one(f) return f and f.shown ~= false and "1" or "0" end
    local function st() return one(R.ssBtn) .. one(R.kickBtn) .. one(R.evasionBtn) .. one(R.potionBtn) .. one(R.gougeBtn) end
    db.previewShowButtons = false
    db.lastTab = 5; ns.Preview:Layout(); local off = st()
    if cb then cb.checked = true; cb.GetChecked = function(self) return self.checked end; cb.scripts.OnClick(cb) end
    local on = tostring(db.previewShowButtons) .. " " .. st()
    db.lastTab = 9; ns.Preview:Layout(); local kick = tostring(cb and cb.shown) .. " " .. st()
    db.lastTab = 1; ns.Preview:Layout(); local gen = tostring(cb and cb.shown) .. " " .. st()
    db.lastTab = 2; ns.Preview:Layout(); local bars = tostring(cb and cb.shown) .. " " .. st()
    db.lastTab = 3; ns.Preview:Layout(); local combo = tostring(cb and cb.shown)
    db.lastTab = 4; ns.Preview:Layout(); local skills = tostring(cb and cb.shown) .. " " .. st()
    db.lastTab = 30; ns.Preview:Layout(); skills = skills .. " | saves " .. tostring(cb and cb.shown) .. " " .. st()
    local hover = tostring(ns.Preview:HoverKey())
    db.ssEnabled, db.ssButton, db.ssButtonShow, db.kickEnabled, db.kickButton, db.evasionEnabled, db.potionEnabled,
        db.potionItem, db.showPlayerHealth, db.previewPaused, db.lastTab, db.previewShowButtons, db.gougeEnabled, db.gougeButton = unpack(saved)
    ns.Preview:Layout()
    out("preview show buttons: found=" .. tostring(cb ~= nil) .. " anchor=" .. tostring(cb and cb.lastPoint and cb.lastPoint[1])
        .. " | ss off " .. off .. " | ss on " .. on .. " | kick tab " .. kick .. " | general " .. gen .. " | bars " .. bars
        .. " | combo " .. combo .. " | skills " .. skills
        .. " (expect found=true anchor=LEFT | ss off 10000 | ss on true 11110 | kick tab true 11110 | general false 11110 | bars false 00000"
        .. " | combo false | skills true 11110 | saves true 11110; gouge disabled stays 0)")
end

-- 0.19.5: сетка окна настроек и подсказки предпросмотра
do
    -- все галочки, ползунки и списки строк настроек — с одной точки
    local xs, list = {}, {}
    for _, f in ipairs(ALL) do
        local lp = f.lastPoint
        local ctl = f.template == "MinimalSliderWithSteppersTemplate" or f.template == "WowStyle1DropdownTemplate" or f.template == "SettingsCheckboxTemplate"
        if ctl and lp and lp[1] == "LEFT" and lp[3] == "LEFT" and type(lp[4]) == "number" and type(lp[2]) == "table" and lp[2].label then
            xs[lp[4]] = (xs[lp[4]] or 0) + 1
        end
    end
    for x, n in pairs(xs) do list[#list + 1] = x .. ":" .. n end
    table.sort(list)
    out("settings control x: " .. table.concat(list, " ") .. " (expect only 226)")
    -- пояснения: высота блока = высота текста + 4 сверху и снизу
    local notes, bad = 0, 0
    for _, t in ipairs(textures) do
        if t.kind == "FontString" and t.width == 464 and t.parent and t.parent.height and t.parent.shown then -- скрытые замеряются, когда раздел откроют
            notes = notes + 1
            if t.parent.height ~= math.ceil(t:GetStringHeight()) + 8 then bad = bad + 1 end
        end
    end
    out("settings notes measured: " .. notes .. " wrong height=" .. bad .. " (expect >=3, 0)")

    -- подсказки предпросмотра
    local P = ns.Preview
    ns.Options:SelectTab(1)
    local box = P:Create()
    local saved = { GameTooltip.SetOwner, GameTooltip.IsOwned, GameTooltip.Hide }
    GameTooltip.SetOwner = function(self, o, a) self.owner, self.anchor, self.shown = o, a, false end
    GameTooltip.IsOwned = function(self, o) return self.owner == o end
    local function tip() return (GameTooltip.shown and GameTooltip.owner == box) and tostring(GameTooltip.text) or "none" end
    local function clear() for _, t in pairs(P.hover) do for _, r in ipairs(t) do r.mouseOver = nil end end end
    box.mouseOver = true; clear()
    P.regions.energy.mouseOver = true; P:UpdateHover()
    local a = tip()
    P.hover.ss[1].mouseOver = true; P.hover.ss[1].shown = true; P.regions.ss.shown = true; P:UpdateHover()
    local b = tip()
    clear(); P.regions.cast.mouseOver = true; P:UpdateHover()
    local c = tip()
    clear(); P:UpdateHover()
    local d = tip()
    P.regions.enemy.mouseOver = true; box.mouseOver = false; P:UpdateHover()
    local e = tip()
    out("preview tips: energy=" .. a .. " | ss over energy=" .. b .. " | cast=" .. c .. " | empty=" .. d .. " | outside box=" .. e)
    out("preview tip anchor: " .. tostring(GameTooltip.anchor))
    -- 0.23.4: клик по части предпросмотра — к её настройке; перетаскивание окна — нет
    do
        local db = TargetlineDB
        local W = TargetlineFrame
        local h = W.hooks or {}
        local savedSk = {} -- 1.7.0: все приёмы включены (у каждого — своя вкладка)
        for _, sk in ipairs(ns.Logic.SKILLS) do savedSk[sk.enabledKey] = db[sk.enabledKey] == true; db[sk.enabledKey] = true end
        for _, sv in ipairs(ns.Logic.SAVES) do savedSk[sv.enabledKey] = db[sv.enabledKey] == true; db[sv.enabledKey] = true end
        db.spoilers = db.spoilers or {}
        ns.Options:SelectTab(1)
        clear(); box.mouseOver = true; P.regions.cast.mouseOver = true
        db.spoilers["energy:Кастбар врага"] = nil
        h.OnMouseDown(W, "LeftButton"); h.OnMouseUp(W, "LeftButton")
        local click = "tab=" .. tostring(db.lastTab) .. " open=" .. tostring(db.spoilers["energy:Кастбар врага"])
        ns.Options:SelectTab(1)
        h.OnMouseDown(W, "LeftButton"); W.scripts.OnDragStart(W); W.scripts.OnDragStop(W); h.OnMouseUp(W, "LeftButton")
        local drag = "tab=" .. tostring(db.lastTab)
        clear(); P.regions.energy.mouseOver = false
        h.OnMouseDown(W, "LeftButton"); h.OnMouseUp(W, "LeftButton")
        local empty = "tab=" .. tostring(db.lastTab)
        local bad = {}
        for key, g in pairs(ns.Logic.PREVIEW_GOTO) do
            if not ns.Options:GoTo(g[1], g[2]) then bad[#bad + 1] = key end
        end
        table.sort(bad)
        clear(); box.mouseOver = false
        for k, v in pairs(savedSk) do db[k] = v end
        ns.Options:SelectTab(1)
        out("preview click: cast " .. click .. " | drag " .. drag .. " | empty " .. empty .. " | missing sections: " .. (#bad > 0 and table.concat(bad, ",") or "none")
            .. " (expect tab=2 open=true | tab=1 | tab=1 | none)")
    end
    clear()
    GameTooltip.SetOwner, GameTooltip.IsOwned, GameTooltip.Hide = saved[1], saved[2], saved[3]
    GameTooltip.owner = nil
end

-- 0.19.4: цвет отметки цены у каждого приёма — в игре и в предпросмотре
do
    local db = TargetlineDB
    local function greens()
        local n = 0
        for _, t in ipairs(textures) do
            local c = t.color
            if c and t.atlas == "UI-HUD-CoolDownManager-Bar-Pip" and c[1] == 0 and c[3] == 0 and c[2] > 0 then n = n + 1 end
        end
        return n
    end
    local before = greens()
    db.ssLineColor = "00ff00"; ns.HUD:ApplyLayout(); ns.HUD:UpdateMarkers()
    local hud = greens()
    ns.Preview:Layout(); ns.Preview:Animate()
    local both = greens()
    out("ss line color: green lines before=" .. before .. " hud=" .. hud .. " (expect 1) hud+preview=" .. both .. " (expect 2)")
    db.ssLineColor = "bf4dff"; ns.HUD:ApplyLayout(); ns.HUD:UpdateMarkers(); ns.Preview:Layout(); ns.Preview:Animate()
    out("ss line color restored: green lines=" .. greens() .. " (expect 0)")
end

-- 0.19.2: геометрия предпросмотра — где на самом деле оказывается каждый элемент (по точкам привязки)
do
    local db, R, L = TargetlineDB, ns.Preview.regions, ns.Logic
    local keys = { "energy", "health", "combo", "cast", "name" }
    for _, k in ipairs(keys) do
        local r = R[k]
        r.pts = {}
        r.ClearAllPoints = function(self) self.pts = {} end
        r.SetPoint = function(self, ...) self.lastPoint = { ... }; self.pts[#self.pts + 1] = { ... } end
    end
    local saved = {}
    for _, k in ipairs({ "layout", "moveEnemyCast", "moveEnemyName", "energyOffset", "healthOffset", "comboOffset",
        "castOffset", "nameOffset", "showEnergy", "showPlayerHealth", "showCombo", "lastTab" }) do saved[k] = db[k] end
    db.lastTab = 1
    local function vpos(pt) if pt:find("TOP") then return 1 elseif pt:find("BOTTOM") then return -1 end return 0 end
    -- интервал [низ, верх] относительно центра полоски врага
    local function interval(k, hh, castH, nameH)
        local r = R[k]
        local hgt, sc = r.height or 0, 1
        if k == "combo" then hgt, sc = 20, (db.comboScale / 100) end
        if k == "cast" then hgt = castH end
        if k == "name" then hgt = nameH end
        local res, bad
        for _, pt in ipairs(r.pts) do
            local p, rel, rp, _, y = pt[1], pt[2], pt[3], pt[4], pt[5]
            if rel ~= R.hud and rel ~= R.enemy then bad = "anchored to something else" end
            local ay = vpos(rp) * hh + (y or 0) * sc
            local lo
            local v = vpos(p)
            if v == -1 then lo = ay elseif v == 1 then lo = ay - hgt * sc else lo = ay - hgt * sc / 2 end
            local iv = { lo, lo + hgt * sc }
            if res and (math.abs(res[1] - iv[1]) > 0.01) then bad = "conflicting points" end
            res = res or iv
        end
        return res, bad, #r.pts
    end
    local cases = {
        { "default", { "combo", "health", "energy", "name", "enemy", "cast" } },
        { "all below", { "name", "enemy", "cast", "energy", "health", "combo" } },
        { "bars below, combo above", { "combo", "name", "enemy", "cast", "energy", "health" } },
        { "name below, cast above", { "combo", "cast", "energy", "enemy", "health", "name" } },
        { "plate parts outermost", { "name", "combo", "health", "enemy", "energy", "cast" } },
    }
    db.showEnergy, db.showPlayerHealth, db.showCombo = true, true, true
    db.energyOffset, db.healthOffset, db.comboOffset, db.castOffset, db.nameOffset = 2, 3, 3, 2, 2
    local problems = 0
    for _, case in ipairs(cases) do
        for _, moveOn in ipairs({ true, false }) do
            db.layout = case[2]; db.moveEnemyCast, db.moveEnemyName = moveOn, moveOn
            ns.Preview:Layout()
            local bw, bh = L.PreviewBar(db)
            local hh = bh / 2
            local castH, nameH = L.PlateHeights(db)
            local stack = L.HudStack(db, 20 * db.comboScale / 100)
            local got, msgs = {}, {}
            for _, k in ipairs(keys) do
                local iv, bad, n = interval(k, hh, castH, nameH)
                got[k] = iv
                if bad then msgs[#msgs + 1] = k .. ": " .. bad .. " (" .. n .. " points)" end
                if not iv then msgs[#msgs + 1] = k .. ": no points" end
            end
            -- элементы списка — ровно там, где их ставит раскладка игры
            for side, list in pairs({ above = stack.above, below = stack.below }) do
                for _, item in ipairs(list) do
                    local iv = got[item.key]
                    local want = side == "above" and (hh + item.y) or (-hh - item.y)
                    local have = iv and (side == "above" and iv[1] or iv[2])
                    if not have or math.abs(have - want) > 0.01 then
                        msgs[#msgs + 1] = string.format("%s %s: edge %.1f, expected %.1f", item.key, side, have or -999, want)
                    end
                end
            end
            -- при неотрицательных отступах ничего ни с чем и с полоской врага не пересекается
            local shown = {}
            for _, k in ipairs(keys) do if got[k] then shown[#shown + 1] = k end end
            for i = 1, #shown do
                local a = got[shown[i]]
                if a[1] < hh - 0.01 and a[2] > -hh + 0.01 then msgs[#msgs + 1] = shown[i] .. " overlaps enemy bar" end
                for j = i + 1, #shown do
                    local b = got[shown[j]]
                    if a[1] < b[2] - 0.01 and b[1] < a[2] - 0.01 then msgs[#msgs + 1] = shown[i] .. " overlaps " .. shown[j] end
                end
            end
            -- всё влезает в окно предпросмотра (оно обрезает края): переводим в пиксели окна
            local stageF = R.enemy.gateParent
            local box = stageF.gateParent
            local sc = stageF.scale or 1
            local oy = stageF.lastPoint and stageF.lastPoint[5] or 0
            local boxH = (box.height and box.height >= 50) and box.height or 180
            for _, k in ipairs(keys) do
                local iv = got[k]
                if iv then
                    local lo, hi = (iv[1] + oy) * sc, (iv[2] + oy) * sc
                    if lo < -boxH / 2 - 0.5 or hi > boxH / 2 + 0.5 then
                        msgs[#msgs + 1] = string.format("%s clipped (%.0f..%.0f of +-%.0f)", k, lo, hi, boxH / 2)
                    end
                end
            end
            -- 0.24.4: выключенные в «Расположении» части неймплейта — кастбара в превью нет, имя внутри полоски у левого края
            if not moveOn then
                if R.cast.shown ~= false then msgs[#msgs + 1] = "game cast still drawn" end
                local np = R.name.pts
                if not (#np == 1 and np[1][1] == "LEFT" and np[1][2] == R.enemy and np[1][3] == "LEFT"
                    and np[1][4] == L.PREVIEW_NAME_INSET and (np[1][5] or 0) == 0 and R.name.justify == "LEFT") then
                    msgs[#msgs + 1] = "game name not inside enemy bar at left"
                end
            else
                if R.cast.shown ~= true then msgs[#msgs + 1] = "listed cast hidden" end
            end
            -- в «игровом» режиме элементы аддона могут лечь на кастбар/имя — это правда игры, не ошибка превью
            if not moveOn then
                local keep = {}
                for _, m in ipairs(msgs) do if not (m:find("overlaps") and (m:find("cast") or m:find("name"))) then keep[#keep + 1] = m end end
                msgs = keep
            end
            problems = problems + #msgs
            out("preview geometry [" .. case[1] .. ", plate " .. (moveOn and "by list" or "by game") .. "]: "
                .. (#msgs == 0 and "ok" or table.concat(msgs, "; ")))
        end
    end
    out("preview geometry problems: " .. problems .. " (expect 0)")
    for k, v in pairs(saved) do db[k] = v end
    ns.Preview:Layout()
end

-- 0.5: язык
out("language at load=" .. tostring(TargetlineDB.language) .. " tab1=" .. tostring(TargetlineFrameTab1.text))
local langDD
for _, dd in ipairs(DROPDOWNS) do
    for _, r in ipairs(dd.radios or {}) do if r[1] == "English" then langDD = dd end end
end
local function setLang(key, name)
    if langDD then
        for _, r in ipairs(langDD.radios) do if r[1] == name then r[3]() end end
    else
        TargetlineDB.language = key; ns.Locale:Apply(TargetlineDB); ns.Options:Sync()
    end
end
setLang("en", "English")
printed = {}
SlashCmdList.TARGETLINE("off"); SlashCmdList.TARGETLINE("on")
local sub
for _, t in ipairs(textures) do if t.text == "Rogue energy, combo points and abilities above the enemy" or t.text == "Энергия, комбо-поинты и приёмы разбойника над врагом" then sub = t end end
out("after English: language=" .. TargetlineDB.language .. " tabs=" .. tostring(TargetlineFrameTab1.text) .. "," .. tostring(TargetlineFrameTab3.text)
    .. "," .. tostring(TargetlineFrameTab6 and TargetlineFrameTab6.text) .. "," .. tostring(TargetlineFrameTab5 and TargetlineFrameTab5.text) .. " no subtitle=" .. tostring(sub == nil) .. " chat=" .. tostring(printed[1]))
if SMOKE_CYR then
    -- обход: наведение на всё, что умеет подсказку, и все выпадающие списки — на английском
    -- 2.0.0: все сэйвы включены — их вкладки и карточки тоже проверяются на английском
    for _, sv in ipairs(ns.Logic.SAVES) do TargetlineDB[sv.enabledKey] = true end
    setLang("ru", "Русский"); setLang(SMOKE_LANG or "en", SMOKE_LANG_NAME or "English")
    for _, c in ipairs({ "off", "on", "debug", "minimap", "minimap", "help", "zzz" }) do origPcall(SlashCmdList.TARGETLINE, c) end
    SMOKE_BAG[8949] = 0
    for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_TARGET_CHANGED", "UPDATE_STEALTH" }) do origPcall(fire, ev) end
    ns.Options:Sync()
    -- (no rebuild)
    for _, f in ipairs(ALL) do
        if f.scripts.OnEnter then origPcall(f.scripts.OnEnter, f) end
        if f.scripts.OnLeave then origPcall(f.scripts.OnLeave, f) end
    end
    for _, dd in ipairs(DROPDOWNS) do
        if dd.genFn then origPcall(dd.SetupMenu, dd, dd.genFn) end
        for _, r in ipairs(dd.radios or {}) do if r.enter then origPcall(r.enter, {}) end end
    end
    -- что осталось на экране русским после переключения (надписи, заданные один раз при создании)
    local function scan(r, kind)
        if type(r) ~= "table" then return end
        local x, depth = r, 0
        while type(x) == "table" and depth < 2 do -- спрятанная строка очереди (сама надпись или её строка) не на экране
            if x.shown == false then return end
            x = x.parent or x.parentSet or x.gateParent; depth = depth + 1
        end
        for _, k in ipairs({ "text", "defaultText" }) do
            if type(r[k]) == "string" then CYR("STALE " .. kind .. "." .. k, r[k]) end
        end
    end
    for _, t in ipairs(textures) do scan(t, t.kind or "region") end
    for _, f in ipairs(ALL) do scan(f, (f.template or f.kind or "frame")); if f.Text then scan(f.Text, "CheckButton.Text") end end
    local list = {}
    for v, w in pairs(CYR_LOG) do list[#list + 1] = w .. ": " .. v end
    table.sort(list)
    out("RUSSIAN TEXT IN ENGLISH UI: " .. #list)
    for _, l in ipairs(list) do print_real("    " .. l) end
    if SMOKE_LANG then
        local miss = {}
        for v in pairs(MISS_LOG or {}) do miss[#miss + 1] = v end
        table.sort(miss)
        out("NO " .. SMOKE_LANG .. " TRANSLATION: " .. #miss)
        for _, l in ipairs(miss) do print_real("    " .. l) end
    end
end
setLang("ru", "Русский")
out("back to Russian: tab1=" .. tostring(TargetlineFrameTab1.text) .. " subtitle=" .. tostring(sub and sub.text))
-- 0.25.0: окно выбора профиля — строки, примеры, выбор
do
    local db, L = TargetlineDB, ns.Logic
    local PF = _G.TargetlinePresetFrame
    local before = #caught
    ns.Presets:Show(false)
    local rows = ns.Presets.rows()
    local titles = {}
    for _, r in ipairs(rows) do if r.shown ~= false then titles[#titles + 1] = tostring(r.title.text) end end
    out("presets window: shown=" .. tostring(PF.shown) .. " rows=" .. #titles .. " first=" .. tostring(titles[1]) .. " last=" .. tostring(titles[#titles])
        .. " width=" .. tostring(PF.width) .. " head=" .. tostring(ns.Presets.head().text) .. " (expect true 7 Только комбо поинты, С нуля, Выберите готовый профиль)")
    local bad = {}
    for i, r in ipairs(rows) do
        local s, e = r.scene, r.entry
        local sdb = L.PresetSettings(e.key, L.STOCK_PROFILES, db)
        local function want(name, got, exp) if (got and true or false) ~= (exp and true or false) then bad[#bad + 1] = i .. ":" .. name end end
        want("energy", s.energy.shown, sdb.showEnergy)
        want("health", s.health.shown, sdb.showPlayerHealth)
        want("combo", s.pips.shown, sdb.showCombo)
        want("cast", s.cast.shown, sdb.moveEnemyCast)
        -- 2.8.1: в картинке профиля всё видно (не прозрачно), даже «по клавише» / «по наведению»
        for _, part in ipairs({ "energy", "health", "pips", "name" }) do
            if s[part].alpha == 0 then bad[#bad + 1] = i .. ":" .. part .. " transparent" end
        end
        for _, sk in ipairs(L.SKILLS) do
            want(sk.key .. "Btn", s.skillBtns[sk.key].shown, sdb[sk.enabledKey] and sdb[sk.key .. "Button"])
        end
        for _, sv in ipairs(L.SAVES) do -- 2.0.0: сэйвы — у выбранной полосы (по умолчанию — здоровья)
            local bar = sdb[sv.key .. "ButtonBar"] ~= "health" or sdb.showPlayerHealth
            want(sv.key .. "Btn", s.skillBtns[sv.key].shown, sdb[sv.enabledKey] and sdb[sv.key .. "Button"] and bar)
        end
        local np = s.name.lastPoint or {}
        if not sdb.moveEnemyName and np[1] ~= "LEFT" then bad[#bad + 1] = i .. ":name not inside" end
        local b = s.bounds
        if (b[2] - b[1]) * s.scale > (r.box.width or 250) + 0.01 or (b[4] - b[3]) * s.scale > (r.box.height or 70) + 0.01 then bad[#bad + 1] = i .. ":does not fit" end -- мок SetSize помнит только ширину
        out(string.format("  preset %d %s: energy=%s health=%s combo=%s cast=%s kick=%s scale=%.2f", i, tostring(r.title.text),
            tostring(s.energy.shown), tostring(s.health.shown), tostring(s.pips.shown), tostring(s.cast.shown), tostring(s.skillBtns.kick.shown), s.scale))
    end
    out("presets scenes match their profiles: problems=" .. #bad .. " " .. table.concat(bad, ",") .. " (expect 0)")

    local printed, realPrint = {}, ns.Print
    ns.Print = function(m) printed[#printed + 1] = m end
    local src = L.STOCK_PROFILES[rows[1].entry.key]
    db.energyHeight, db.language = 23, "ru"
    StaticPopupDialogs.TARGETLINE_CONFIRM = nil
    _G.TargetlineFrame:Hide()
    rows[1].scripts.OnClick(rows[1])
    local d = StaticPopupDialogs.TARGETLINE_CONFIRM
    out("preset chosen (from button): asked=" .. tostring(d ~= nil and d.text ~= nil) .. " energyH=" .. tostring(db.energyHeight) .. "/" .. tostring(src.energyHeight)
        .. " showEnergy=" .. tostring(db.showEnergy) .. " window=" .. tostring(PF.shown) .. " options=" .. tostring(_G.TargetlineFrame.shown)
        .. " tab=" .. tostring(db.lastTab) .. " msg=" .. tostring(printed[#printed]) .. " (expect true same false false true 1 загружен)")
    db.presetPending = true
    ns.Presets:Show(true)
    StaticPopupDialogs.TARGETLINE_CONFIRM = nil
    ns.HUD.keyShown = false
    rows[7].scripts.OnClick(rows[7])
    out("key shown after preset chosen (2.10.1): " .. tostring(ns.HUD.keyShown) .. " (expect true)")
    out("preset chosen on first run (blank): asked=" .. tostring(StaticPopupDialogs.TARGETLINE_CONFIRM ~= nil) .. " combo=" .. tostring(db.showCombo)
        .. " energy=" .. tostring(db.showEnergy) .. " pending=" .. tostring(db.presetPending) .. " msg=" .. tostring(printed[#printed])
        .. " (expect false false false nil «С нуля»)")
    SlashCmdList.TARGETLINE("presets")
    out("/tl presets: window=" .. tostring(PF.shown) .. " (expect true)")
    PF:Hide(); PF.scripts.OnHide(PF)
    ns.Print = realPrint
    SMOKE_OLD_RESET()
    out("presets probe: new caught errors=" .. (#caught - before) .. " (expect 0)")
end
-- 2.0.0: «Сэйвы» — карточки, вкладки сэйвов справа, условие и готовность
do
    local db = TargetlineDB
    local rows, bars = 0, 0
    for _, f in ipairs(ALL) do
        if f.labelText == "Здоровье ниже" then rows = rows + 1 end
        if f.labelText == "Рядом с полосой" then bars = bars + 1 end
    end
    local hidden = _G["TargetlineFrameSideTab32"] and _G["TargetlineFrameSideTab32"].shown
    db.vanishEnabled = true; ns.Options:Sync()
    local shown = _G["TargetlineFrameSideTab32"] and _G["TargetlineFrameSideTab32"].shown
    local tip = SIDE_TIP(32)
    local vp = _G["TargetlineFrameSideTab32"].lastPoint or {}
    tip = tip .. " at " .. tostring(vp[1]) .. "/" .. tostring(vp[2] == W and "window" or vp[2]) .. "/" .. tostring(vp[3]) .. " y=" .. tostring(vp[5])
    ns.Options:SelectTab(32)
    local sel = tostring(db.lastTab) .. "/" .. tostring(W.selectedTab)
    db.vanishEnabled = false; ns.Options:Sync()
    local back = tostring(db.lastTab)
    SMOKE_EVASION = true; ns.KickButtons:UpdateSpell()
    local ready = ns.Saves:Ready("evasion")
    SMOKE_EVASION = false; ns.KickButtons:UpdateSpell()
    out("saves: 'Здоровье ниже' rows=" .. rows .. " 'Рядом с полосой' rows=" .. bars .. " vanish tab " .. tostring(hidden) .. "->" .. tostring(shown)
        .. " tip=" .. tip .. " select=" .. sel .. " off -> lastTab " .. back .. " evasion ready=" .. tostring(ready) .. "->" .. tostring(ns.Saves:Ready("evasion"))
        .. " (expect 4, skills+4, false->true, Исчезновение at BOTTOMLEFT/window/BOTTOMRIGHT y=24, 32/0, 30, true->false)")
end
-- 2.0.1: «Выбрать готовый профиль…» и «Сохранить текущий профиль» — в одной строке; в «Расположении» — короткое пояснение
do
    local pick, save
    for _, f in ipairs(ALL) do
        if f.template == "UIPanelButtonTemplate" and f.text == "Выбрать готовый профиль…" then pick = f end
        if f.template == "UIPanelButtonTemplate" and f.text == "Сохранить текущий профиль" then save = f end
    end
    local sp = save and save.lastPoint or {}
    local note = false
    for _, t in ipairs(textures) do if t.text == "Перетаскивайте строки или двигайте стрелками." then note = true end end
    out("profile buttons: same row=" .. tostring(pick ~= nil and sp[2] == pick and sp[1] == "LEFT" and sp[3] == "RIGHT")
        .. " widths=" .. tostring(pick and pick.width) .. "/" .. tostring(save and save.width) .. " short layout note=" .. tostring(note)
        .. " (expect true 220/220 true)")
end
-- 2.1.0: сокращение имени врага (в игре и в предпросмотре)
do
    local db, uf = TargetlineDB, SMOKE_UF
    local nm = uf.name
    nm.GetText = function(self) return self.text end
    nm.GetWordWrap = function(self) return self.wrap ~= false end
    nm.SetWordWrap = function(self, v) self.wrap = v end
    ns.HUD:OnTargetChanged()
    nm:SetText("Капитан стражи Штормграда")
    db.moveEnemyName, db.nameShorten, db.nameMaxChars, db.nameFitWidth = true, true, 7, false
    ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local t1 = nm.text
    nm:SetText("Разбойник Скверноликий") -- игра поставила новое имя
    local t2 = nm.text
    db.nameMaxChars = 40; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local t3 = nm.text
    db.nameFitWidth = true; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local w4, wrap4 = nm.width, nm.wrap
    db.nameShorten, db.nameFitWidth = false, false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local t5, w5 = nm.text, nm.width
    db.nameShorten, db.nameMaxChars = true, 5; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    db.moveEnemyName = false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local t6, wrap6 = nm.text, nm.wrap
    local pn = ns.Preview.regions.name
    pn.GetStringWidth = function() return 999 end
    db.moveEnemyName, db.nameShorten, db.nameMaxChars, db.nameFitWidth = true, true, 8, true; ns.Preview:Layout()
    local p1, pw = pn.text, pn.width
    db.nameShorten, db.nameFitWidth = false, false; ns.Preview:Layout()
    out("enemy name: " .. tostring(t1) .. " | " .. tostring(t2) .. " | " .. tostring(t3) .. " | fit w=" .. tostring(w4) .. " wrap=" .. tostring(wrap4)
        .. " | off " .. tostring(t5) .. " w=" .. tostring(w5) .. " | unticked " .. tostring(t6) .. " wrap=" .. tostring(wrap6)
        .. " | preview " .. tostring(p1) .. " w=" .. tostring(pw) .. " -> " .. tostring(pn.text)
        .. " (expect Капитан... | Разбойн... | Разбойник Скверноликий | fit w=bar wrap=false | off full w=0 | unticked full wrap=nil(mock) | preview Очень дл... w=bar -> full)")
end
-- 2.2.0: рамка вокруг полос; 2.17.0: стиль рамки (U.SetBarFrame)
do
    local db = TargetlineDB
    local R = ns.Preview.regions
    local saved = { db.energyBorderStyle, db.playerHealthBorderStyle, db.energyHeight, db.playerHealthHeight, db.energyBorderBg }
    local function apply() ns.Preview:Layout(); ns.HUD:ApplyLayout() end
    local drawnOk, total, counts = 0, 0, {}
    for round = 1, 3 do
        for _, st in ipairs(ns.Logic.BAR_FRAME_STYLES) do
            for _, h in ipairs({ 4, 28 }) do
                db.energyBorderStyle, db.playerHealthBorderStyle = st.key, st.key
                db.energyHeight, db.playerHealthHeight = h, h
                apply()
                if round == 1 then
                    total = total + 2
                    if ns.Util.SetBarFrame(R.energy, db, "energy") == st.key then drawnOk = drawnOk + 1 end
                    if ns.Util.SetBarFrame(R.health, db, "playerHealth") == st.key then drawnOk = drawnOk + 1 end
                end
            end
        end
        counts[round] = #textures
    end
    -- видимые слои: у «Ретейла» — только подложка; у «Одноцветной» без фона — 4 линии, без подложки
    db.energyBorderStyle = "retail"; apply()
    local retailBase = R.energy.tlBaseBg and R.energy.tlBaseBg.shown
    db.energyBorderStyle, db.energyBorderBg, db.energyBorderSize, db.energyBorderColor = "mono", "none", 2, "ff0000"; apply()
    local f = R.energy.tlFrame.mono
    local monoBase = R.energy.tlBaseBg.shown
    local e = f.edges[1]
    local monoLine = tostring(e.shown) .. " w=" .. tostring(e.width) .. " c=" .. string.format("%.1f", e.color[1])
    local barHidden = R.energy.tlFrame.bar and R.energy.tlFrame.bar.holder.shown
    db.energyBorderBg = "retail"; apply()
    local monoRetail = R.energy.tlBaseBg.shown
    -- 2.17.1: кадры рамок не выше полосы — иначе перекрывают заехавшие на полосу комбо-поинты
    local above = 0
    for _, st in pairs(R.energy.tlFrame) do
        if st then
            for _, k in ipairs({ "holder", "bgHolder" }) do
                local hf = st[k]
                if hf and hf.GetFrameLevel and hf:GetFrameLevel() > R.energy:GetFrameLevel() then above = above + 1 end
            end
        end
    end
    local m = ns.Logic.ApplyDefaults({ energyBorder = true })
    db.energyBorderStyle, db.playerHealthBorderStyle, db.energyHeight, db.playerHealthHeight, db.energyBorderBg = unpack(saved)
    db.energyBorderSize, db.energyBorderColor = 1, "000000"; apply()
    out("bar frames: styles=" .. drawnOk .. "/" .. total .. " textures after rounds 1/3=" .. counts[1] .. "/" .. counts[3]
        .. " | retail base=" .. tostring(retailBase) .. " | mono base=" .. tostring(monoBase) .. " line=" .. monoLine
        .. " bar layer=" .. tostring(barHidden) .. " | mono+retail bg base=" .. tostring(monoRetail)
        .. " | old tick: style=" .. tostring(m.energyBorderStyle) .. " bg=" .. tostring(m.energyBorderBg)
        .. " | frames above bar=" .. above
        .. " (expect 24/24, equal counts | true | false true w=2 c=1.0 false | true | mono retail | 0)")
end
-- 2.3.0: имя врага только при наведении
do
    local db, uf = TargetlineDB, SMOKE_UF
    local nm, hudf = uf.name, _G.TargetlineHUD
    local mouse = {}
    hudf.EnableMouse = function(self, v) mouse.on = v end
    hudf.SetMouseClickEnabled = function(self, v) mouse.click = v end
    local function a(r) return tostring(r.alpha == nil and 1 or r.alpha) end
    db.moveEnemyName, db.nameOnHover = true, true
    ns.HUD:OnTargetChanged(); ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local hidden, m1, c1 = a(nm), tostring(mouse.on), tostring(mouse.click)
    ns.HUD:SetHovered(hudf, true)
    local over = a(nm)
    ns.HUD:SetHovered(hudf, false)
    local left = a(nm)
    db.nameOnHover = false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local off, m2 = a(nm), tostring(mouse.on)
    db.nameOnHover = true; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    db.moveEnemyName = false; ns.HUD:ApplyLayout(); ns.HUD:Refresh()
    local unticked = a(nm)
    local pn = ns.Preview.regions.name
    db.moveEnemyName = true; ns.Preview:Layout()
    local pv = a(pn)
    db.nameOnHover = false; ns.Preview:Layout()
    out("name on hover: hidden=" .. hidden .. " mouse=" .. m1 .. " click=" .. c1 .. " over=" .. over .. " left=" .. left
        .. " off=" .. off .. " mouse=" .. m2 .. " unticked=" .. unticked .. " preview=" .. pv .. "->" .. a(pn)
        .. " (expect 0 true false 1 0 1 false 1 preview 0->1)")
end
-- 2.4.0: полосы и комбо-поинты по наведению
do
    local db = TargetlineDB
    local hudf = _G.TargetlineHUD
    local R = ns.Preview.regions
    local function a(r) return tostring(r.alpha == nil and 1 or r.alpha) end
    db.energyOnHover, db.playerHealthOnHover, db.comboOnHover, db.nameOnHover = true, false, true, false
    db.energyOnKey, db.playerHealthOnKey, db.comboOnKey = false, false, false -- 2.8.0: по клавише — отдельно
    ns.HUD:OnTargetChanged(); ns.HUD:ApplyLayout(); ns.HUD:Refresh(); ns.Preview:Layout()
    local hid = {}
    for _, c in ipairs({ hudf:GetChildren() }) do
        if c.alpha == 0 then hid[#hid + 1] = c.objectType or c.kind or "?" end
    end
    local pv = a(R.energy) .. "/" .. a(R.health) .. "/" .. a(R.combo)
    ns.HUD:SetHovered(hudf, true)
    local back = 0
    for _, c in ipairs({ hudf:GetChildren() }) do if c.alpha == 0 then back = back + 1 end end
    ns.HUD:SetHovered(hudf, false)
    db.energyOnHover, db.comboOnHover = false, false; ns.HUD:ApplyLayout(); ns.Preview:Layout()
    local mouseOff = 0
    for _, c in ipairs({ hudf:GetChildren() }) do if c.alpha == 0 then mouseOff = mouseOff + 1 end end
    out("bars on hover: hidden children=" .. #hid .. " preview e/h/c=" .. pv .. " hovered hidden=" .. back
        .. " off hidden=" .. mouseOff .. " preview " .. a(R.energy) .. "/" .. a(R.combo) .. " (expect 2, 0/1/0, 0, 0, 1/1)")
end
-- 2.5.0: клавиша показа индикаторов
do
    local db = TargetlineDB
    local binds, cleared = {}, 0
    ClearOverrideBindings = function() cleared = cleared + 1; for k in pairs(binds) do binds[k] = nil end end
    SetOverrideBindingClick = function(_, _, key, name) binds[key] = name end
    GetBindingText = function(k) return "txt:" .. k end
    GetBindingAction = function(k) return k == "CTRL-F" and "TOGGLEWORLDMAP" or "" end
    BINDING_NAME_TOGGLEWORLDMAP = "Карта мира"
    IsAltKeyDown = function() return false end
    IsShiftKeyDown = function() return false end
    IsControlKeyDown = function() return true end
    local kb
    for _, f in ipairs(ALL) do
        if f.labelText == "Клавиша показа индикаторов" then kb = f.keyButton end
    end
    db.toggleKey = ""; ns.Options:Sync() -- 2.7.0: по умолчанию Caps Lock — начинаем с «не назначена»
    local printed = {}
    local oldPrint = ns.Print
    ns.Print = function(m) printed[#printed + 1] = m end
    local wasLock = SMOKE_LOCKDOWN
    SMOKE_LOCKDOWN = false
    db.toggleKeyEnabled = true -- 2.6.0: общая галочка
    local before = kb and kb.text
    if kb then kb.scripts.OnClick(kb) end
    local listen = kb and kb.text
    if kb and kb.scripts.OnKeyDown then kb.scripts.OnKeyDown(kb, "LCTRL") end
    local afterMod = tostring(db.toggleKey)
    if kb and kb.scripts.OnKeyDown then kb.scripts.OnKeyDown(kb, "F") end
    local keyF, boundF, textF = tostring(db.toggleKey), tostring(binds["CTRL-F"]), kb and kb.text
    local btn = _G.TargetlineToggleButton
    db.energyOnKey, db.comboOnKey, db.playerHealthOnKey = true, false, false
    db.energyOnHover, db.comboOnHover, db.playerHealthOnHover, db.nameOnHover = false, false, false, false
    ns.HUD.keyShown = false; ns.HUD:ApplyLayout(); ns.Preview:Layout()
    local R = ns.Preview.regions
    local function a(r) return tostring(r.alpha == nil and 1 or r.alpha) end
    local hiddenE, prevE = 0, a(R.energy)
    for _, c in ipairs({ _G.TargetlineHUD:GetChildren() }) do if c.alpha == 0 then hiddenE = hiddenE + 1 end end
    if btn then btn.scripts.OnClick(btn) end
    local shownE = 0
    for _, c in ipairs({ _G.TargetlineHUD:GetChildren() }) do if c.alpha == 0 then shownE = shownE + 1 end end
    local prevE2 = a(R.energy)
    SlashCmdList.TARGETLINE("toggle")
    local slash = tostring(ns.HUD.keyShown)
    SMOKE_LOCKDOWN = true
    local cl = kb and kb.scripts and kb
    for _, f in ipairs(ALL) do
        if f.template == "UIPanelButtonTemplate" and (f.text == "Снять" or f.text == "Clear") then cl = f end
    end
    db.toggleKey = "F5"; local applied = ns.HUD:ApplyToggleBinding()
    local inCombat = tostring(binds.F5)
    SMOKE_LOCKDOWN = false
    if not SECRET_MODE then ns.HUD:OnCombatEnded() end
    local afterCombat = tostring(binds.F5)
    if cl and cl.scripts.OnClick then cl.scripts.OnClick(cl) end
    local nb = 0; for _ in pairs(binds) do nb = nb + 1 end
    db.energyOnKey = false; ns.HUD.keyShown = true; ns.HUD:ApplyLayout()
    SMOKE_LOCKDOWN = wasLock
    ns.Print = oldPrint
    out("toggle key: " .. tostring(before) .. " -> " .. tostring(listen) .. " | after LCTRL key=" .. afterMod
        .. " | key=" .. keyF .. " bound=" .. boundF .. " text=" .. tostring(textF)
        .. " | hidden=" .. hiddenE .. " preview=" .. prevE .. " | pressed hidden=" .. shownE .. " preview=" .. prevE2
        .. " | slash keyShown=" .. slash .. " | in combat applied=" .. tostring(applied) .. " F5=" .. inCombat
        .. " after=" .. afterCombat .. " | cleared binds=" .. nb .. " | prints=" .. #printed .. " " .. tostring(printed[1])
        .. " (expect Не назначена -> Нажмите клавишу… | after LCTRL key= | key=CTRL-F bound=TargetlineToggleButton text=txt:CTRL-F"
        .. " | hidden=1 preview=0 | pressed hidden=0 preview=1 | slash keyShown=false | in combat applied=false F5=nil after=TargetlineToggleButton"
        .. " (secret: nil) | cleared binds=0 | prints=1 …Карта мира…)")
end
-- 2.6.0: кнопки по клавише; галочка «Переключать…» выключает клавишу
do
    local db = TargetlineDB
    local binds = {}
    ClearOverrideBindings = function() for k in pairs(binds) do binds[k] = nil end end
    SetOverrideBindingClick = function(_, _, key, name) binds[key] = name end
    local wasLock = SMOKE_LOCKDOWN
    SMOKE_LOCKDOWN = false
    local R = ns.Preview.regions
    db.ssEnabled, db.ssButton, db.ssButtonShow, db.ssButtonOnKey = true, true, "always", true
    db.toggleKeyEnabled, db.toggleKey, db.previewShowButtons = true, "F6", false
    ns.HUD.keyShown = false
    ns.Options:SelectTab(ns.Logic.TabIndex("ss")); ns.Preview:Layout(); ns.Preview:Animate()
    local hidden = tostring(R.ssBtn and R.ssBtn.shown)
    ns.HUD:ToggleKeyShown(); ns.Preview:Animate()
    local shown = tostring(R.ssBtn and R.ssBtn.shown)
    ns.HUD:ApplyToggleBinding()
    local bound = tostring(binds.F6)
    -- «Переключать…» сняли: клавиши нет, кнопка видна всегда
    local cb
    for _, f in ipairs(ALL) do
        if f.labelText == "Переключать отображение индикаторов по нажатию клавиши" then cb = f.check end
    end
    ns.HUD.keyShown = false
    if cb then cb.checked = true; cb:Click() end
    ns.Preview:Animate()
    out("buttons on key: hidden=" .. hidden .. " after key=" .. shown .. " bound=" .. bound .. " | master row=" .. tostring(cb ~= nil)
        .. " off: master=" .. tostring(db.toggleKeyEnabled) .. " F6=" .. tostring(binds.F6) .. " button=" .. tostring(R.ssBtn and R.ssBtn.shown)
        .. " (expect false true TargetlineToggleButton | true off: false nil true; secret: bound nil)")
    db.ssEnabled, db.ssButton, db.ssButtonOnKey, db.toggleKey = false, false, false, ""
    ns.HUD.keyShown = true
    ns.Options:Sync(); ns.HUD:ApplyLayout()
    SMOKE_LOCKDOWN = wasLock
end
do -- 2.12.0: подсказка страницы — кнопка в шапке, текст над предпросмотром
    local O = ns.Options
    local db = TargetlineDB
    local btn, box, bar, area = O.HintParts()
    local wasOpen, wasTab, wasLang = db.hintOpen, db.lastTab, db.language
    _G.TargetlineFrame:Show()
    db.hintOpen = false; O:SelectTab(1)
    local closed = tostring(btn and btn.text) .. " box=" .. tostring(box and box.shown) .. " bar@" .. tostring(bar.lastPoint and bar.lastPoint[2] == _G.TargetlineFrame.Inset)
    btn.scripts.OnClick(btn)
    local function anchorName(f) local pt = f.lastPoint and f.lastPoint[2]; return pt == box and "hint" or (pt == _G.TargetlineFrame.Inset and "inset" or tostring(pt)) end
    local open1 = tostring(btn.text) .. " box=" .. tostring(box.shown) .. " bar@" .. anchorName(bar) .. " text=" .. tostring(box.text.text):sub(1, 30)
    local seen, bad = {}, {}
    for i = 1, #ns.Logic.TABS do
        O:SelectTab(i)
        if db.lastTab == i then
            local t = tostring(box.text.text)
            if not box.shown or t == "" or t == "nil" then bad[#bad + 1] = ns.Logic.TABS[i].key end
            seen[#seen + 1] = i
        end
    end
    O:SelectTab(1)
    db.language = "en"; ns.Locale:Apply(db); O:LayoutPreview()
    local en = tostring(btn.text) .. " | " .. tostring(box.text.text):sub(1, 30)
    db.language = wasLang; ns.Locale:Apply(db)
    btn.scripts.OnClick(btn)
    local closed2 = tostring(btn.text) .. " box=" .. tostring(box.shown) .. " bar@" .. anchorName(bar)
    db.hintOpen = wasOpen; O:SelectTab(wasTab); _G.TargetlineFrame:Hide()
    out("page hint (2.12.0): closed " .. closed .. " | open " .. open1 .. " | tabs checked=" .. #seen .. " without text=" .. #bad .. " " .. table.concat(bad, ",")
        .. " | en " .. en .. " | closed again " .. closed2
        .. " (expect Показать подсказку box=false bar@true | Скрыть подсказку box=true bar@hint text=Здесь — основное | без текста 0 | Hide tip | The basics | Показать подсказку box=false bar@inset)")
end
do -- 2.13.0: /tl firstrun и /tl restore
    local db = TargetlineDB
    local realReload, reloads = ReloadUI, 0
    ReloadUI = function() reloads = reloads + 1 end
    local h0, prof0 = db.energyHeight, db.profiles
    db.energyHeight = 21
    local saved = {}
    for k, v in pairs(db) do saved[k] = v end
    StaticPopupDialogs.TARGETLINE_CONFIRM = nil
    SlashCmdList.TARGETLINE("firstrun"); local asked = StaticPopupDialogs.TARGETLINE_CONFIRM ~= nil -- мок сам жмёт «Да»
    local first = tostring(ns.Logic.IsFirstRun(TargetlineDB)) .. " same=" .. tostring(TargetlineDB == db and ns.db == db)
        .. " energyH=" .. tostring(db.energyHeight) .. " backupH=" .. tostring(db.firstRunBackup and db.firstRunBackup.energyHeight)
    local r1 = reloads
    StaticPopupDialogs.TARGETLINE_CONFIRM = nil
    SlashCmdList.TARGETLINE("restore")
    local back = "energyH=" .. tostring(db.energyHeight) .. " backup=" .. tostring(db.firstRunBackup) .. " reloads=" .. reloads
    local printed, realPrint = nil, ns.Print
    ns.Print = function(m) printed = m end
    SlashCmdList.TARGETLINE("restore")
    ns.Print = realPrint
    for k in pairs(db) do db[k] = nil end
    for k, v in pairs(saved) do db[k] = v end
    db.energyHeight = h0
    ReloadUI = realReload
    out("firstrun (2.13.0): asked=" .. tostring(asked) .. " first run " .. first .. " reload=" .. r1 .. " | restore " .. back
        .. " | restore again: " .. tostring(printed)
        .. " (expect true true same=true energyH=nil backupH=21 1 | energyH=21 backup=nil reloads=2 | резервной копии нет)")
end
-- 2.15.0: зелье «лучшее из сумок» и камень здоровья
do
    local db, L, U = TargetlineDB, ns.Logic, ns.Util
    local was = { db.potionItem, db.potionEnabled, db.healthstoneEnabled, SMOKE_BAG[929], SMOKE_BAG[118], SMOKE_BAG[5509] }
    local before = #caught
    db.potionItem, db.potionEnabled, db.healthstoneEnabled = 0, true, true
    SMOKE_BAG[929], SMOKE_BAG[118], SMOKE_BAG[5509] = 2, 4, 1
    fire("BAG_UPDATE_DELAYED")
    local pot, hs = L.FindSave("potion"), L.FindSave("healthstone")
    local p1, c1 = U.SaveItem(pot), ns.Saves:State("potion").count
    SMOKE_BAG[929] = 0; fire("BAG_UPDATE_DELAYED")
    local p2 = U.SaveItem(pot)
    local h1, hlook1 = U.SaveItem(hs), L.SaveLook(hs, ns.Saves:State("healthstone"))
    SMOKE_BAG[5509] = 0; fire("BAG_UPDATE_DELAYED")
    local h2, hlook2 = U.SaveItem(hs), L.SaveLook(hs, ns.Saves:State("healthstone"))
    db.potionItem = 3928
    local man, mlook = U.SaveItem(pot), L.SaveLook(pot, ns.Saves:State("potion"))
    out("save items (2.15.0): auto potion " .. tostring(p1) .. " x" .. tostring(c1) .. " -> " .. tostring(p2)
        .. " | healthstone " .. tostring(h1) .. " " .. hlook1 .. " -> " .. tostring(h2) .. " " .. hlook2
        .. " | manual " .. tostring(man) .. " " .. mlook .. " | new errors=" .. (#caught - before)
        .. " (expect 929 x2 -> 118 | 5509 ready -> nil empty | 3928 empty | 0)")
    db.potionItem, db.potionEnabled, db.healthstoneEnabled, SMOKE_BAG[929], SMOKE_BAG[118], SMOKE_BAG[5509] =
        was[1], was[2], was[3], was[4], was[5], was[6]
    fire("BAG_UPDATE_DELAYED")
end
out("pcall-caught errors: " .. #real .. " (missing-template probes: " .. (#caught - #real) .. ")")
for _, e in ipairs(real) do print_real("    " .. e) end
