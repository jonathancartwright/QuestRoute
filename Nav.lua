-- Guidance along the itinerary.
-- With Shortest Path Forever installed, it draws the real travel path (roads,
-- flights, boats), unless you've chosen to venture. Our own arrow shows the
-- current step either way.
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
    if QR.Gather:Active() then return QR.Gather:Stops() end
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

local function CancelSPF()
    local api = SPF()
    if api and api.Cancel then pcall(api.Cancel, OWNER) end
end

-- Teldrassil and Darnassus: an island, though it counts as part of Kalimdor.
local ISLAND = { [1438] = true, [1457] = true }

-- Another continent (or that island) takes a boat or zeppelin, so directions are
-- worth having even when venturing.
local function Overseas(stop)
    local me = QR.Locations:Player()
    if not me or not stop then return false end
    return me.continent ~= stop.point.continent or (ISLAND[me.map] or false) ~= (ISLAND[stop.point.map] or false)
end

local function SendToSPF(stops)
    local api = SPF()
    if not api or not api.NavigateRoute then return end
    if QR.db.venture and not Overseas(stops[1]) then
        CancelSPF()
        Nav.sent = nil
        return
    end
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

---------------------------------------------------------------------------
-- The game's focused quest, and the window's preview map, follow the step.
---------------------------------------------------------------------------

local function Focus(questID)
    if QR.db.noQuestFocus or not QR.Quests.log[questID] then return end
    local moved = Nav.focused ~= questID
    Nav.focused = questID
    if moved then QR.Preview:Focus(questID) end
    local api = _G.C_SuperTrack
    if not (api and api.SetSuperTrackedQuestID) then return end
    -- A moment later, because Shortest Path changes what's tracked as it takes a new route.
    C_Timer.After(0.5, function()
        if Nav.focused ~= questID or not QR.Quests.log[questID] then return end
        local current = api.GetSuperTrackedQuestID and api.GetSuperTrackedQuestID()
        -- If you've focused something else yourself, it stays until the route moves to another quest.
        if moved or not current or current == 0 then api.SetSuperTrackedQuestID(questID) end
    end)
end

-- Re-aims after the itinerary changes. The chosen spot stays put while the current
-- step is the same, so the arrow doesn't flip between two spawn areas.
function Nav:Update(force)
    if QR.Gather:Active() then return QR.Gather:Update(force) end
    if QR.char and QR.char.detour then return self:UpdateDetour(force) end
    -- An empty quest log means it hasn't loaded yet, not that everything is done.
    if not self:Active() or QR.char.paused then return end
    if #QR.Quests.order == 0 and not (QR.Route.steps[1] and QR.Route.steps[1].held) then return end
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
    Focus(first.step.questID)
    self:ShowArrow()
end

function Nav:Start()
    if #QR.Route.steps == 0 then
        QR:Print("tick at least one quest first.")
        return
    end
    QR.char.navigating = true
    QR.char.gathering = nil
    QR.char.paused, QR.char.detour = nil, nil
    self.sent = nil -- the player asked, so take Shortest Path over
    self.focused = nil
    self:Update(true)
    QR.UI:Refresh()
end

function Nav:Stop()
    if QR.char then
        QR.char.navigating, QR.char.paused, QR.char.detour = false, nil, nil
        QR.char.gathering = nil
        if QR.char.holds and next(QR.char.holds) then
            QR.char.holds = {}
            QR.Route:Rebuild()
        end
    end
    self.target, self.signature, self.sent, self.focused = nil, nil, nil, nil
    CancelSPF()
    if self.arrow then self.arrow:Hide() end
    if QR.UI then QR.UI:Refresh() end
end

---------------------------------------------------------------------------
-- Pause and side trips
---------------------------------------------------------------------------

-- Stops pointing anywhere, without forgetting the route.
local function Quiet()
    Nav.target, Nav.signature, Nav.sent, Nav.focused = nil, nil, nil, nil
    CancelSPF()
    if Nav.arrow then Nav.arrow:Hide() end
end

function Nav:Quiet()
    Quiet()
end

-- Points the arrow (and Shortest Path) at a list of stops that isn't the quest route.
function Nav:Aim(stops)
    if not stops[1] then return end
    self.target = stops[1]
    if InCombatLockdown() then
        self.signature = nil
    else
        self.signature = "aim"
        SendToSPF(stops)
    end
    self:ShowArrow()
end

function Nav:Pause()
    if not self:Active() then
        QR:Print("there's no route running.")
        return
    end
    QR.char.paused, QR.char.detour = true, nil
    Quiet()
    QR:Print("route paused. Click Resume, or type /qr resume.")
    QR.UI:Refresh()
end

function Nav:Resume()
    if not self:Active() then return self:Start() end
    QR.char.paused, QR.char.detour = nil, nil
    Quiet()
    self:Update(true)
    QR.UI:Refresh()
end

-- A one-off trip ({ kind = "accept" | "turnin" | "step", questID, key, label }).
-- The route waits, and carries on once the trip is done.
function Nav:Detour(detour)
    Quiet()
    QR.char.gathering = nil
    QR.char.detour = detour
    QR:Print("side trip: " .. detour.label .. ".")
    self:UpdateDetour(true)
    QR.UI:Refresh()
end

function Nav:EndDetour()
    QR.char.detour = nil
    Quiet()
    self:Update(true) -- does nothing if the route is paused or not running
    QR.UI:Refresh()
end

local function DetourDone(detour)
    local id = detour.questID
    local entry = QR.Quests.log[id]
    if detour.kind == "accept" then return entry ~= nil end
    if not entry then
        -- Gone from the log: handed in or dropped. An empty log may just not have loaded.
        return #QR.Quests.order > 0
            or (C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id)) or false
    end
    local objective = detour.kind == "step" and tonumber(detour.key:match(":(%d+)$"))
    if objective then
        return entry.complete or (entry.objectives[objective] and entry.objectives[objective].finished) or false
    end
    return false
end

local function DetourPoints(detour)
    if detour.kind == "accept" then return QR.Locations:Starters(detour.questID) end
    local entry = QR.Quests.log[detour.questID]
    if detour.kind == "step" and entry then
        for _, step in ipairs(QR.Route:StepsFor(entry)) do
            if step.key == detour.key then return step.points end
        end
    end
    return QR.Locations:TurnIn(detour.questID)
end

function Nav:UpdateDetour(force)
    local detour = QR.char.detour
    if DetourDone(detour) then
        if detour.kind == "accept" then
            QR.char.picked[detour.questID] = true
            QR.Route:Rebuild()
            QR:Print("added " .. QR.Quests:Title(detour.questID) .. " to your route.")
        else
            QR:Print("side trip done.")
        end
        return self:EndDetour()
    end
    if not force and self.target and self.target.step.key == detour.key then return end
    local points = DetourPoints(detour)
    local point = QR.Route:Nearest({ points = points }, QR.Locations:Player())
    if not point then
        -- A quest log that hasn't loaded yet isn't a reason to give up.
        if detour.kind ~= "accept" and not QR.Quests.log[detour.questID] then return end
        QR:Print("no map location is known for that.")
        return self:EndDetour()
    end
    local step = { key = detour.key, questID = detour.questID, label = detour.label, points = points }
    self.target = { step = step, point = point }
    if InCombatLockdown() then
        self.signature = nil
    else
        self.signature = "side:" .. detour.key
        SendToSPF({ self.target })
    end
    Focus(detour.questID)
    self:ShowArrow()
end

QR:On("PLAYER_REGEN_ENABLED", function()
    if not Nav.signature then Nav:Update(true) end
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
        if button ~= "RightButton" then return end
        if QR.Gather:Active() then
            QR.Gather:Skip()
        elseif QR.char.detour then
            Nav:EndDetour()
        else
            QR.Route:Skip()
        end
    end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Party Quest Route")
        GameTooltip:AddLine("Drag to move. Right-click to skip this step or end a side trip.", 1, 1, 1)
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

    frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.close:SetSize(22, 22)
    frame.close:SetPoint("TOP", 42, 0)
    frame.close:SetScript("OnClick", function()
        Nav:SetArrowShown(false)
        QR:Print("navigator hidden. Turn it back on in Setup, or type /qr arrow.")
    end)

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

-- Venture: just the arrow and the map line, pointing straight there.
-- Otherwise Shortest Path also lays out the way by road, flight and boat.
function Nav:SetVenture(on)
    QR.db.venture = on or nil
    self.sent = nil
    self:Update(true)
    QR:Print(on and "venturing: the arrow points straight there. Go any way you like."
        or "following travel paths: Shortest Path Forever shows the way.")
    QR.UI:Refresh()
end

function Nav:SetArrowShown(shown)
    QR.db.hideArrow = not shown or nil
    if not shown then
        if self.arrow then self.arrow:Hide() end
    elseif self.target then
        self:ShowArrow()
    end
    QR.UI:Refresh()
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
