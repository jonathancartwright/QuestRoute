-- The button on the minimap ring. Drag it to move it around the edge.
local _, QR = ...

local Button = {}
QR.MinimapButton = Button

local function Place()
    local angle = math.rad(QR.db.minimapAngle or 200)
    local radius = (Minimap:GetWidth() / 2) + 8
    Button.frame:ClearAllPoints()
    Button.frame:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowCursor()
    local scale = Minimap:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    QR.db.minimapAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX))
    Place()
end

function Button:Create()
    if self.frame or not Minimap then return end
    local frame = CreateFrame("Button", "QuestRouteMinimapButton", Minimap)
    self.frame = frame
    frame:SetSize(31, 31)
    frame:SetFrameStrata("MEDIUM")
    frame:SetFrameLevel(8)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:RegisterForDrag("LeftButton")
    frame:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    back:SetSize(20, 20)
    back:SetPoint("TOPLEFT", 7, -5)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ring = frame:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")

    frame:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            if QR.Nav:Active() then QR.Nav:Stop() else QR.Nav:Start() end
        else
            QR.UI:Toggle()
        end
    end)
    frame:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
    frame:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Quest Route")
        GameTooltip:AddLine("Click: open your route", 1, 1, 1)
        GameTooltip:AddLine("Right-click: start or stop navigating", 1, 1, 1)
        GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    Place()
    frame:SetShown(not QR.db.hideMinimapButton)
end

function Button:Toggle()
    QR.db.hideMinimapButton = not QR.db.hideMinimapButton or nil
    if self.frame then self.frame:SetShown(not QR.db.hideMinimapButton) end
    QR:Print(QR.db.hideMinimapButton and "minimap button hidden." or "minimap button shown.")
end

QR:On("PLAYER_LOGIN", function() Button:Create() end)
