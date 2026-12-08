-- Targetline: урон Потрошения на полоске здоровья цели.
-- Здоровье врага скрыто от аддонов, поэтому ширину отрезка считает сама игра:
-- StatusBar получает максимум здоровья (скрытый) и наш урон (обычное число).
local _, ns = ...
local L = ns.Logic
local U = ns.Util
local C = L.COLORS

local D = { ready = false, attached = false }
ns.Damage = D

local hb                       -- полоска здоровья цели (Blizzard)
local clip, seg                -- окно «текущее здоровье» и отрезок урона в нём
local killHolder, killBar, killTex -- рамка «убьёт»
local ranges, evisID
function D:Init()
    if self.ready then return end

    clip = CreateFrame("Frame", nil, UIParent)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    clip:Hide()
    seg = CreateFrame("StatusBar", nil, clip)
    U.SetBarAtlas(seg, "UI-HUD-CoolDownManager-Bar", U.WHITE)
    seg:SetStatusBarColor(C.segment[1], C.segment[2], C.segment[3], C.segment[4])
    seg:GetStatusBarTexture():SetBlendMode("ADD")
    if seg.SetReverseFill then seg:SetReverseFill(true) end
    seg:SetMinMaxValues(0, 1)
    seg:SetValue(0)

    -- Рамка «убьёт»: StatusBar с диапазоном урон..урон+1 и значением «текущее здоровье».
    -- Пока здоровья больше урона, заливка полная и красная текстура (от правого края заливки
    -- до правого края рамки) имеет нулевую ширину; когда урон добивает — заливка пустая
    -- и текстура закрывает всю рамку. Экспериментально, не проверено в игре.
    killHolder = CreateFrame("Frame", nil, UIParent)
    killHolder:Hide()
    killBar = CreateFrame("StatusBar", nil, killHolder)
    killBar:SetAllPoints(killHolder)
    killBar:SetStatusBarTexture(U.WHITE)
    killBar:GetStatusBarTexture():SetVertexColor(0, 0, 0, 0)
    killBar:SetMinMaxValues(0, 1)
    killBar:SetValue(1)
    killTex = killHolder:CreateTexture(nil, "ARTWORK")
    killTex:SetTexture(U.WHITE)
    U.SetColor(killTex, C.kill)
    killTex:SetBlendMode("ADD")
    killTex:SetPoint("TOPLEFT", killBar:GetStatusBarTexture(), "TOPRIGHT")
    killTex:SetPoint("BOTTOMRIGHT", killHolder, "BOTTOMRIGHT")
    U.Pulse(killTex, 0.4, 1, 0.45)

    self.ready = true
end

function D:ResetSpell()
    ranges, evisID = nil, nil
end

-- Диапазоны урона по поинтам: из описания заклинания (учтены таланты), иначе из таблицы.
local function GetRanges()
    if ranges then return ranges end
    evisID = evisID or U.FindKnownSpell(L.EVIS_IDS)
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, desc = pcall(C_Spell.GetSpellDescription, evisID)
        if ok then
            local parsed = L.ParseEvisDescription(desc)
            if parsed then
                ranges = parsed
                return ranges
            end
        end
    end
    return L.EvisRangesFromTable(evisID) -- не кэшируем: описание может загрузиться позже
end

local function GetAttackPower()
    if not UnitAttackPower then return 0 end
    local ok, base, pos, neg = pcall(UnitAttackPower, "player")
    if not ok then return 0 end
    if not (L.Usable(base) and L.Usable(pos or 0) and L.Usable(neg or 0)) then return 0 end
    return base + (pos or 0) + (neg or 0)
end

local function HideAll()
    clip:Hide()
    killHolder:Hide()
end

function D:Attach(plate, healthBar)
    if not self.ready then return end
    hb = healthBar
    local ok = pcall(function()
        local fill = hb:GetStatusBarTexture()
        local level = hb:GetFrameLevel()

        clip:SetParent(hb)
        clip:SetFrameLevel(level + 2)
        clip:ClearAllPoints()
        clip:SetPoint("TOPLEFT", hb, "TOPLEFT")
        clip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")

        seg:ClearAllPoints()
        seg:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
        seg:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")

        killHolder:SetParent(plate)
        killHolder:SetFrameLevel(math.max(1, level - 1))
        killHolder:ClearAllPoints()
        killHolder:SetPoint("TOPLEFT", hb, "TOPLEFT", -3, 3)
        killHolder:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", 3, -3)
    end)
    self.attached = ok
    if not ok then HideAll() end
end

function D:Detach()
    if not self.ready then return end
    self.attached = false
    hb = nil
    HideAll()
    clip:ClearAllPoints()
    clip:SetParent(UIParent)
    killHolder:SetParent(UIParent)
end

-- points: число или скрытое значение. Урон считается только по известному числу поинтов.
function D:Update(points)
    if not (self.ready and self.attached and hb) then return end
    local db = ns.db
    if not (db.evisEnabled and db.evisDamage) then return HideAll() end

    local damage = L.EvisDamage(GetRanges(), points, GetAttackPower(), L.EVIS_AP_COEF)
    if not damage then return HideAll() end

    -- Отрезок: полная ширина полоски здоровья, правый край — у края текущего здоровья.
    local okW, width = pcall(hb.GetWidth, hb)
    if okW and L.Usable(width) and width > 0 then seg:SetWidth(width) end
    local okMax = pcall(function()
        seg:SetMinMaxValues(0, UnitHealthMax("target"))
        seg:SetValue(damage)
    end)
    clip:SetShown(okMax)
    -- 0.24.6: числа урона справа от полоски больше нет (просьба пользователя) — только отрезок

    if db.killGlow then
        local okKill = pcall(function()
            killBar:SetMinMaxValues(damage, damage + 1)
            killBar:SetValue(UnitHealth("target"))
        end)
        killHolder:SetShown(okKill)
    else
        killHolder:Hide()
    end
end
