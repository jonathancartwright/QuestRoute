-- Guidance along the itinerary.
-- With Shortest Path Forever installed, it draws the real travel path (roads,
-- flights, boats). Our own arrow shows the current step either way.
local _, QR = ...

local Nav = {}
QR.Nav = Nav

local OWNER = "QuestRoute"
local MAX_STOPS = 64
local ARRIVED = 25 -- yards

local function SPF()
    return _G.ShortestPathForever and _G.ShortestPathForever.API
end

-- The steps that have a place, each with the spot chosen for it.
function Nav:Stops()
    local stops, here = {}, QR.Locations:Player()
    for _, step in ipairs(QR.Route.steps) do
        local point = QR.Route:Nearest(step, here)
        if point then
            stops[#stops + 1] = { step = step, point = point }
            here = point
            if #stops == MAX_STOPS then break end
        end
    end
    return stops
end

function Nav:Active()
    return QR.char and QR.char.navigating
end

local function SendToSPF(stops)
    local api = SPF()
    if not api or not api.NavigateRoute then return end
    -- If the player has since picked their own destination (or cleared ours) in
    -- Shortest Path, leave it alone until they press Start or Fastest order again.
    if Nav.sent and api.CurrentStop and not api.CurrentStop(OWNER) then return end
    local list = {}
    for i, stop in ipairs(stops) do
        list[i] = {
            map = stop.point.map,
            x = stop.point.x,
            y = stop.point.y,
            title = stop.step.label,
            questID = stop.step.questID,
            -- Reaching the spot doesn't finish a quest step; the quest log does.
            hold = true,
        }
    end
    local ok, accepted = pcall(api.NavigateRoute, OWNER, list)
    if ok and accepted then Nav.sent = true end
end

local function CancelSPF()
    local api = SPF()
    if api and api.Cancel then pcall(api.Cancel, OWNER) end
end

-- Re-aims after the itinerary changes. The chosen spot stays put while the current
-- step is the same, so the arrow doesn't flip between two spawn areas.
function Nav:Update(force)
    -- An empty quest log means it hasn't loaded yet, not that everything is done.
    if not self:Active() or #QR.Quests.order == 0 then return end
    local stops = self:Stops()
    local first = stops[1]
    if not first then
        local finished = #QR.Route.steps == 0
        self:Stop()
        QR:Print(finished and "route finished." or "no map location is known for those steps.")
        return
    end
    local keys = {}
    for i, stop in ipairs(stops) do keys[i] = stop.step.key end
    local signature = table.concat(keys, ",")
    if not force and signature == self.signature then
        self.target.step = first.step
        return
    end
    if not force and self.target and self.target.step.key == first.step.key then
        first.point = self.target.point
    end
    self.target = first
    if InCombatLockdown() then
        self.signature = nil -- Shortest Path refuses mid-fight; try again after.
    else
        self.signature = signature
        SendToSPF(stops)
    end
    self:ShowArrow()
end

function Nav:Start()
    if #QR.Route.steps == 0 then
        QR:Print("tick at least one quest first.")
        return
    end
    QR.char.navigating = true
    self.sent = nil -- the player asked, so take Shortest Path over
    self:Update(true)
    QR.UI:Refresh()
end

function Nav:Stop()
    if QR.char then QR.char.navigating = false end
    self.target, self.signature, self.sent = nil, nil, nil
    CancelSPF()
    if self.arrow then self.arrow:Hide() end
    if QR.UI then QR.UI:Refresh() end
end

QR:On("PLAYER_REGEN_ENABLED", function()
    if Nav:Active() and not Nav.signature then Nav:Update(true) end
end)
QR:On("ZONE_CHANGED_NEW_AREA", function()
    C_Timer.After(2, function() Nav:Update(true) end)
end)

---------------------------------------------------------------------------
-- Arrow
---------------------------------------------------------------------------

local function CreateArrow()
    local frame = CreateFrame("Frame", "QuestRouteArrow", UIParent)
    frame:SetSize(260, 96)
    local saved = QR.db.arrow
    if saved then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
    end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        QR.db.arrow = { point, relative, x, y }
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then QR.Route:Skip() end
    end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Quest Route")
        GameTooltip:AddLine("Drag to move. Right-click to skip this step.", 1, 1, 1)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    frame.texture = frame:CreateTexture(nil, "ARTWORK")
    frame.texture:SetTexture("Interface\\Minimap\\MinimapArrow")
    frame.texture:SetSize(56, 56)
    frame.texture:SetPoint("TOP")

    frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.label:SetPoint("TOP", frame.texture, "BOTTOM", 0, 2)
    frame.label:SetWidth(260)
    frame.label:SetWordWrap(false)

    frame.detail = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.detail:SetPoint("TOP", frame.label, "BOTTOM", 0, -2)

    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.05 then return end
        elapsed = 0
        Nav:DrawArrow()
    end)
    return frame
end

function Nav:DrawArrow()
    local arrow, target = self.arrow, self.target
    if not target then return end
    local step, point = target.step, target.point
    arrow.label:SetText(step.label .. (step.count and ("  " .. step.count) or ""))

    local me = QR.Locations:Player()
    if not me or me.continent ~= point.continent then
        arrow.texture:Hide()
        local info = C_Map.GetMapInfo(point.map)
        arrow.detail:SetText("Travel to " .. (info and info.name or "another continent"))
        return
    end
    local distance = QR.Locations:Distance(me, point)
    local who = point.who and (point.who .. " - ") or ""
    arrow.detail:SetText(who .. (distance <= ARRIVED and "you're here" or (math.floor(distance) .. " yd")))

    local facing = GetPlayerFacing()
    if facing then
        -- World coordinates: first axis points north, second west. Facing 0 is north, turning left is positive.
        local bearing = math.atan2(point.wy - me.wy, point.wx - me.wx)
        arrow.texture:SetRotation(bearing - facing)
        arrow.texture:Show()
    else
        arrow.texture:Hide()
    end

    -- Several spawn areas can serve one step: once one is reached, stay with it,
    -- but if the player wanders much closer to another, switch to that one.
    local nearest, nearestDistance = QR.Route:Nearest(step, me)
    if nearest and distance > 200 and nearestDistance < distance * 0.5 then
        target.point = nearest
        self:Update(true)
    end
end

function Nav:ShowArrow()
    if QR.db.hideArrow then
        if self.arrow then self.arrow:Hide() end
        return
    end
    self.arrow = self.arrow or CreateArrow()
    self.arrow:Show()
    self:DrawArrow()
end
