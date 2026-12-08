-- Targetline: круглая кнопка на краю миникарты и запись в меню аддонов у часов.
local _, ns = ...
local L = ns.Logic
local U = ns.Util

local M = {}
ns.Minimap = M
local T = ns.T

local button

local function Place()
    if not (button and Minimap) then return end
    local radius = (Minimap:GetWidth() or 140) / 2 + L.MINIMAP_PAD
    local x, y = L.MinimapOffset(ns.db.minimapAngle, radius)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    if not (mx and my) then return end
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    ns.db.minimapAngle = L.AngleFromOffset(px / scale - mx, py / scale - my)
    Place()
end

function M.ShowTooltip(owner)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText("Targetline", 1, 0.82, 0)
    if ns.isRogue == false then -- 2.18.0
        GameTooltip:AddLine(T("Только для разбойника — на этом персонаже аддон не работает."), 1, 0.3, 0.3, true)
    end
    if ns.db.enabled then
        GameTooltip:AddLine(T("Включён"), 0.3, 1, 0.3)
    else
        GameTooltip:AddLine(T("Выключен"), 1, 0.3, 0.3)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(T("Левый клик"), T("окно настроек"), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(T("Правый клик"), T("включить / выключить"), 1, 1, 1, 1, 1, 1)
    if owner == button then
        GameTooltip:AddDoubleLine(T("Перетащить"), T("сдвинуть кнопку"), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:Show()
end

function M.OnClick(mouseButton)
    if mouseButton == "RightButton" then
        ns.SetEnabled(not ns.db.enabled)
        if button and GameTooltip and GameTooltip:IsOwned(button) then M.ShowTooltip(button) end
    else
        ns.Options:Toggle()
    end
end

function M:Init()
    if button or not Minimap then return end
    local name = "TargetlineMinimapButton"
    local ok, b = pcall(CreateFrame, "Button", name, Minimap, "MiniMapButtonTemplate")
    if not (ok and b) then b = CreateFrame("Button", name, Minimap) end
    button = b

    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    -- Имя иконки нужно шаблону: он сдвигает её при нажатии.
    local icon = b:CreateTexture(name .. "Icon", "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    if not U.SetAtlasSafe(icon, "classicon-rogue", false) then
        icon:SetTexture("Interface\\Icons\\ClassIcon_Rogue")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    b.icon = icon

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, mouseButton) M.OnClick(mouseButton) end)
    b:SetScript("OnEnter", function(self) M.ShowTooltip(self) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        if GameTooltip then GameTooltip:Hide() end
        self:SetScript("OnUpdate", FollowCursor)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)

    self:Update()
end

function M:Update()
    if not button then return end
    button:SetShown(not ns.db.minimapHide)
    Place()
end

-- Меню аддонов у часов миникарты (строки AddonCompartmentFunc в .toc).
function Targetline_OnAddonCompartmentClick(_, mouseButton)
    M.OnClick(mouseButton)
end

function Targetline_OnAddonCompartmentEnter(_, menuButton)
    if menuButton then M.ShowTooltip(menuButton) end
end

function Targetline_OnAddonCompartmentLeave()
    if GameTooltip then GameTooltip:Hide() end
end
