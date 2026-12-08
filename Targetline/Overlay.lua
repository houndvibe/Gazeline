-- Targetline: подсветки приёмов вокруг центра экрана — копия родных Spell Activation Overlays из ретейла
-- (те же картинки, размеры, появление, пульсация и звук). Когда гореть, решает индикатор (HUD:UpdateOverlays).
local _, ns = ...
local L = ns.Logic

local O = { ready = false }
ns.Overlay = O

local root
local slots = {}

-- Сам файл звука на полной громкости (у набора звуков в игре громкость 0.025 — его почти не слышно).
local function PlayNativeSound()
    if PlaySoundFile and pcall(PlaySoundFile, L.OVERLAY_SOUND_FILE, "Master") then return end
    if PlaySound then pcall(PlaySound, L.OVERLAY_SOUND, "Master") end
end

-- Шаг пульсации: как в родном шаблоне (относительный масштаб), иначе — «от и до».
local function SetScaleStep(anim, from, to)
    if anim.SetScale then
        anim:SetScale(to / from, to / from)
    elseif anim.SetScaleFrom and anim.SetScaleTo then
        anim:SetScaleFrom(from, from)
        anim:SetScaleTo(to, to)
    end
end

-- Одна картинка с родными анимациями: появление 0.2 с, пульсация, исчезновение 0.1 с.
local function NewPart(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:Hide()
    f.texture = f:CreateTexture(nil, "ARTWORK")
    f.texture:SetAllPoints()

    f.pulse = f:CreateAnimationGroup()
    f.pulse:SetLooping("REPEAT")
    local grow = f.pulse:CreateAnimation("Scale")
    SetScaleStep(grow, 1, 1.08)
    grow:SetDuration(0.5)
    grow:SetSmoothing("IN_OUT")
    grow:SetOrder(1)
    local shrink = f.pulse:CreateAnimation("Scale")
    SetScaleStep(shrink, 1.08, 1)
    shrink:SetDuration(0.5)
    shrink:SetSmoothing("IN_OUT")
    shrink:SetOrder(2)

    f.animIn = f:CreateAnimationGroup()
    local fadeIn = f.animIn:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.2)
    f.animIn:SetScript("OnFinished", function()
        f:SetAlpha(1)
        f.pulse:Play()
    end)

    f.animOut = f:CreateAnimationGroup()
    local fadeOut = f.animOut:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(0.1)
    f.animOut:SetScript("OnFinished", function()
        f.pulse:Stop()
        f:Hide()
    end)
    return f
end

-- Слот подсветки: внешняя и внутренняя «заслонки» (прозрачность по скрытым значениям) и до двух картинок.
local function NewSlot(spec)
    local s = { spec = spec, prefix = spec.key .. "Overlay", on = false }
    s.outer = CreateFrame("Frame", nil, root)
    s.outer:SetAllPoints(root)
    s.inner = CreateFrame("Frame", nil, s.outer)
    s.inner:SetAllPoints(s.outer)
    s.parts = { NewPart(s.inner), NewPart(s.inner) }
    return s
end

function O:Init()
    if self.ready then return end
    root = CreateFrame("Frame", "TargetlineOverlay", UIParent)
    root:SetPoint("CENTER")
    root:SetSize(L.OVERLAY_LONG, L.OVERLAY_LONG)
    root:SetFrameStrata("LOW")
    if root.EnableMouse then root:EnableMouse(false) end
    for _, spec in ipairs(L.OVERLAYS) do slots[spec.key] = NewSlot(spec) end
    self.ready = true
    self:ApplyStyle()
end

-- Картинка, положение, размер и прозрачность из настроек.
local function StyleSlot(s)
    local db = ns.db
    -- s.preview — картинка под мышью в списке «Картинка» (примерка, пока список открыт)
    local tex = L.FindOverlayTexture(s.preview or db[s.prefix .. "Tex"]) or L.OVERLAY_TEXTURES[1]
    local pos = L.FindOverlayPosition(db[s.prefix .. "Pos"]) or L.OVERLAY_POSITIONS[1]
    local scale = (db[s.prefix .. "Size"] or 100) / 100
    local alpha = (db[s.prefix .. "Alpha"] or 100) / 100
    s.used = #pos.parts
    for i, f in ipairs(s.parts) do
        local part = pos.parts[i]
        if part then
            local point, rel, x, y, w, h = L.OverlayPart(part, scale)
            f:ClearAllPoints()
            -- точки — от квадрата в центре экрана того же масштаба
            f:SetPoint(point, root, rel, x, y)
            f:SetSize(w, h)
            f.texture:SetTexture(tex.file)
            f.texture:SetTexCoord(L.OverlayTexCoord(tex.shape, part))
            f.texture:SetAlpha(alpha)
        elseif f:IsShown() then
            f.pulse:Stop()
            f:Hide()
        end
    end
    if s.on then
        for i = 1, s.used do
            local f = s.parts[i]
            if not f:IsShown() then
                f:Show()
                f.animIn:Play()
            end
        end
    end
end

local SyncPin -- ниже
function O:ApplyStyle()
    if not self.ready then return end
    for _, s in pairs(slots) do
        StyleSlot(s)
        SyncPin(s)
    end
end

local function ShowSlot(s, withSound)
    if s.on then return end
    s.on = true
    for i = 1, s.used or 0 do
        local f = s.parts[i]
        if f.animOut:IsPlaying() then
            -- гасла — снова горит, без повторного появления
            f.animOut:Stop()
            f:SetAlpha(1)
            f.pulse:Play()
        elseif not f:IsShown() then
            f:SetAlpha(0)
            f:Show()
            f.animIn:Play()
        end
    end
    if withSound and ns.db[s.prefix .. "Sound"] then PlayNativeSound() end
end

local function HideSlot(s)
    if not s.on then return end
    s.on = false
    for _, f in ipairs(s.parts) do
        if f:IsShown() then
            f.animIn:Stop()
            f.pulse:Pause()
            f.animOut:Play()
        end
    end
end

-- on: true — гореть, false — погаснуть. outerFn/innerFn(frame) — прозрачность по скрытым значениям,
-- когда игра не говорит, выполнено ли условие (тогда без звука).
function O:Set(key, on, outerFn, innerFn)
    local s = self.ready and slots[key]
    if not s or s.test or s.preview then return end
    if not on then return HideSlot(s) end
    s.outer:SetAlpha(1)
    s.inner:SetAlpha(1)
    if outerFn then outerFn(s.outer) end
    if innerFn then innerFn(s.inner) end
    ShowSlot(s, not (outerFn or innerFn))
end

-- Погасить подсветки приёмов (цели нет, аддон выключен). 2.0.0: сэйвы не трогаем — ими управляет Saves.lua,
-- они горят и без цели.
function O:HideAll()
    if not self.ready then return end
    for _, s in pairs(slots) do
        if not (s.test or s.preview or s.spec.save) then HideSlot(s) end
    end
end

-- Условия поменялись (раздел свёрнут, примерка кончилась): заново решают HUD (приёмы) и Saves (сэйвы).
local function Recheck()
    if ns.HUD and ns.HUD.ready then ns.HUD:UpdateMarkers() end
    if ns.Saves then ns.Saves:Update() end
end

-- 1.13.0: раздел «Сигнальный оверлей» приёма раскрыт в настройках (O:Pin) — подсветка горит постоянно,
-- без цели и боя (если «Показывать оверлей» включена). Родной звук (если включён) — один раз при появлении.
-- Раздел свёрнут, другая вкладка, окно закрыто — гаснет.
SyncPin = function(s)
    local db = ns.db
    local want = (db[s.prefix] and s.pinned) and true or false
    if want == (s.test or false) then return end
    if want then
        s.test = true
        s.outer:SetAlpha(1)
        s.inner:SetAlpha(1)
        HideSlot(s)
        for _, f in ipairs(s.parts) do f.animOut:Stop(); f:Hide() end
        ShowSlot(s, true)
    else
        s.test = nil
        HideSlot(s)
        Recheck()
    end
end

-- Примерка картинки из списка «Картинка»: горит с этой картинкой и остальными настройками подсветки, без звука.
function O:Preview(key, texKey)
    local s = self.ready and slots[key]
    if not (s and L.FindOverlayTexture(texKey)) then return end
    s.preview = texKey
    StyleSlot(s)
    s.outer:SetAlpha(1)
    s.inner:SetAlpha(1)
    ShowSlot(s, false)
end

-- Конец примерки: обычная картинка; дальше — как было (открытый раздел или условие приёма).
function O:StopPreview(key)
    local s = self.ready and slots[key]
    if not (s and s.preview) then return end
    s.preview = nil
    StyleSlot(s)
    if s.test then return end
    HideSlot(s)
    Recheck()
end

function O:StopPreviews()
    for _, spec in ipairs(L.OVERLAYS) do self:StopPreview(spec.key) end
end

-- Раздел «Сигнальный оверлей» приёма раскрыт (on) или нет — из Options:SyncOverlayPins.
-- (1.13.0: заменило галочку «Тест» и пример в такт предпросмотру.)
function O:Pin(key, on)
    local s = self.ready and slots[key]
    if not s then return end
    on = on and true or nil
    if s.pinned == on then return end
    s.pinned = on
    SyncPin(s)
end

-- Сведения для /tl debug и файла настроек: что горит, какая картинка загрузилась, видна ли.
local function Num(v)
    if L.IsSecret(v) then return "secret" end -- прозрачность, заданная игрой по скрытому значению
    return type(v) == "number" and string.format("%.2f", v) or tostring(v)
end
function O:DebugInfo()
    if not self.ready then return "overlay: not ready" end
    local out = { "overlay root " .. tostring(root:IsVisible()) .. " " .. tostring(root:GetFrameStrata()) .. " x" .. Num(root:GetEffectiveScale()) }
    for _, spec in ipairs(L.OVERLAYS) do
        local s = slots[spec.key]
        local f = s.parts[1]
        local okT, tex = pcall(f.texture.GetTexture, f.texture)
        local w, h = f:GetSize()
        out[#out + 1] = spec.key .. " on=" .. tostring(s.on) .. " test=" .. tostring(s.test == true)
            .. " tex=" .. tostring(okT and tex) .. " shown=" .. tostring(f:IsShown()) .. " vis=" .. tostring(f:IsVisible())
            .. " a=" .. Num(f:GetAlpha()) .. "/" .. Num(s.inner:GetAlpha()) .. "/" .. Num(s.outer:GetAlpha())
            .. " size=" .. Num(w) .. "x" .. Num(h)
    end
    return table.concat(out, " | ")
end

function O:Record(reason)
    if not ns.db then return end
    local ok, info = pcall(self.DebugInfo, self)
    ns.db.debugOverlay = { reason = reason, time = date and date("%Y-%m-%d %H:%M:%S") or "?",
        info = ok and info or ("error: " .. tostring(info)) }
    return ns.db.debugOverlay.info
end

function O:IsShown(key)
    local s = slots[key]
    return s and s.on or false
end

return O
