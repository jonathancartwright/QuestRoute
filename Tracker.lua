-- A small on-screen list of the next few steps, with pause and side trips.
local _, QR = ...

local Tracker = { rows = {} }
QR.Tracker = Tracker

local WIDTH = 250
local ROW = 18
local MOST = 10

function Tracker:Count()
    return QR.db.trackerSteps or 4
end

function Tracker:SetCount(count)
    QR.db.trackerSteps = math.max(0, math.min(MOST, count))
    QR.UI:Refresh()
end

local function Create()
    local frame = CreateFrame("Frame", "QuestRouteTracker", UIParent)
    frame:SetWidth(WIDTH)
    local saved = QR.db.tracker
    if saved then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        frame:SetPoint("RIGHT", UIParent, "RIGHT", -40, 60)
    end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- Anchored by the top, so the list grows downwards.
        local left, top = self:GetLeft(), self:GetTop()
        if left and top then
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end
        local point, _, relative, x, y = self:GetPoint()
        QR.db.tracker = { point, relative, x, y }
    end)

    QR.Theme:Scrap(frame)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 30, -7)
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(QR.Theme.LOGO)
    logo:SetSize(19, 19)
    logo:SetPoint("TOPLEFT", 7, -4)
    QR.Theme:Text(frame.title, QR.Theme.BRICK)

    frame.main = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.main:SetSize(112, 20)
    frame.main:SetPoint("BOTTOMLEFT", 8, 6)
    frame.nearby = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.nearby:SetSize(112, 20)
    frame.nearby:SetPoint("BOTTOMRIGHT", -8, 6)
    frame.nearby:SetText("Nearby quests")
    frame.nearby:SetScript("OnClick", function() QR.UI:Show("nearby") end)
    return frame
end

local function Row(frame, i)
    local row = Tracker.rows[i]
    if not row then
        row = CreateFrame("Button", nil, frame)
        row:SetSize(WIDTH - 16, ROW)
        row:SetPoint("TOPLEFT", 8, -24 - (i - 1) * ROW)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("LEFT")
        row.text:SetWidth(WIDTH - 16)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        QR.Theme:Text(row.text)
        QR.Theme:Hover(row)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        Tracker.rows[i] = row
    end
    return row
end

local function Describe(row, title, line)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
        GameTooltip:AddLine(line, 1, 1, 1, true)
        GameTooltip:Show()
    end)
end

-- While gathering, the list shows the next few nodes instead.
function Tracker:DrawGathering(count)
    local stops = QR.Gather:Stops()
    if count == 0 or #stops == 0 then
        if self.frame then self.frame:Hide() end
        return
    end
    self.frame = self.frame or Create()
    local frame = self.frame
    for _, row in ipairs(self.rows) do row:Hide() end
    frame.title:SetText("Gathering")
    local me = QR.Locations:Player()
    local used = math.min(count, #stops)
    for i = 1, used do
        local stop = stops[i]
        local away = me and me.continent == stop.point.continent
            and (math.floor(QR.Locations:Distance(me, stop.point)) .. " yd") or QR.Areas:Name(stop.point.map)
        local row = Row(frame, i)
        local text = i .. ". " .. stop.step.label .. "  " .. away
        row.text:SetText(i == 1 and (QR.Theme.green .. "> " .. text .. "|r") or text)
        row:SetScript("OnClick", i == 1 and function() QR.Gather:Skip() end or nil)
        Describe(row, stop.step.label, i == 1 and "Click to skip this spot." or "Coming up.")
        row:Show()
    end
    frame.main:SetText("Stop gathering")
    frame.main:SetScript("OnClick", function() QR.Gather:Stop() end)
    frame:SetHeight(24 + used * ROW + 32)
    frame:Show()
end

function Tracker:Refresh()
    if not QR.char then return end
    if QR.Gather:Active() then return self:DrawGathering(self:Count()) end
    local detour, paused = QR.char.detour, QR.char.paused
    local count = self:Count()
    -- A step held for the party is always shown, even with the list turned off.
    local held = false
    for _, step in ipairs(QR.Route.steps) do held = held or step.held end
    if (count == 0 and not held) or not (QR.Nav:Active() or detour) then
        if self.frame then self.frame:Hide() end
        return
    end
    self.frame = self.frame or Create()
    local frame = self.frame

    for _, row in ipairs(self.rows) do row:Hide() end
    local used = 0
    local function Add(text, onClick, title, line)
        used = used + 1
        local row = Row(frame, used)
        row.text:SetText(text)
        row:SetScript("OnClick", onClick)
        Describe(row, title, line)
        row:Show()
    end

    if detour then
        frame.title:SetText("Side trip")
        Add(QR.Theme.brick .. "> " .. detour.label .. "|r", nil, detour.label,
            "Your route carries on when this is done.")
    elseif paused then
        frame.title:SetText("Route paused")
    else
        frame.title:SetText(count == 0 and "Party reminder" or "Next steps")
    end

    for i, step in ipairs(QR.Route.steps) do
        if i <= count or step.held then
            local text = i .. ". " .. step.label .. (step.count and ("  " .. step.count) or "")
            if step.held then
                text = QR.Theme.red .. "! " .. text .. "|r"
            elseif detour or paused then
                text = QR.Theme.grey .. text .. "|r"
            elseif i == 1 then
                text = QR.Theme.green .. "> " .. text .. "|r"
            end
            if step.held then
                local function MoveOn() QR.Route:MoveOn(step.key) end
                local why = "Not everyone has finished: " .. step.waiting .. ". Click to move on anyway."
                Add(text, MoveOn, step.label, why)
                Add(QR.Theme.red .. "   Waiting for " .. step.waiting .. "|r", MoveOn, step.label, why)
                Add(QR.Theme.brick .. "   Click here to move on|r", MoveOn, step.label, why)
            else
                Add(text, function()
                    QR.Nav:Detour({ kind = "step", questID = step.questID, key = step.key, label = step.label })
                end, step.label, "Click to do this one now. Your route's order stays as it is.")
            end
        end
    end

    if detour then
        frame.main:SetText(QR.Nav:Active() and not paused and "Back to route" or "End side trip")
        frame.main:SetScript("OnClick", function() QR.Nav:EndDetour() end)
    elseif paused then
        frame.main:SetText("Resume")
        frame.main:SetScript("OnClick", function() QR.Nav:Resume() end)
    else
        frame.main:SetText("Pause")
        frame.main:SetScript("OnClick", function() QR.Nav:Pause() end)
    end

    frame:SetHeight(24 + used * ROW + 32)
    frame:Show()
end
