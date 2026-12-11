-- The window: "My Route" (pick quests, order them), "Nearby", "Party", "Plans" and "Setup".
local _, QR = ...

local UI = { tab = "route" }
QR.UI = UI

local WIDTH, HEIGHT = 1040, 480
local ROW = 20

local function Button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- A scrolling column of reusable rows.
local function List(parent, x, width, top, bottom)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -top)
    scroll:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, bottom)
    scroll:SetWidth(width)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)

    local list = { rows = {}, used = 0, height = 0, width = width, content = content }

    function list:Clear()
        for _, row in ipairs(self.rows) do row:Hide() end
        self.used, self.height = 0, 0
    end

    function list:Add(height)
        self.used = self.used + 1
        local row = self.rows[self.used]
        if not row then
            row = CreateFrame("Button", nil, content)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.text:SetJustifyH("LEFT")
            QR.Theme:Text(row.text)
            QR.Theme:Hover(row)
            self.rows[self.used] = row
        end
        row:SetSize(self.width, height or ROW)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -self.height)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.text:SetWidth(self.width - 8)
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", nil)
        row:SetScript("OnEnter", nil)
        row:SetScript("OnLeave", nil)
        row:EnableMouse(false)
        if row.check then row.check:Hide() end
        if row.up then row.up:Hide(); row.down:Hide() end
        if row.share then row.share:Hide() end
        for _, button in ipairs(row.actions or {}) do button:Hide() end
        row:Show()
        self.height = self.height + (height or ROW)
        content:SetHeight(math.max(1, self.height))
        return row
    end

    return list
end

local function Tooltip(row, title, line)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
        if line then GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function SmallArrow(row, direction)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(18, 18)
    button:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. direction .. "Button-Up")
    button:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. direction .. "Button-Down")
    button:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. direction .. "Button-Highlight", "ADD")
    return button
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

function UI:Create()
    local frame = CreateFrame("Frame", "QuestRouteWindow", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    local saved = QR.db.window
    if saved then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        frame:SetPoint("CENTER")
    end
    QR.Theme:Window(frame)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        QR.db.window = { point, relative, x, y }
    end)
    table.insert(UISpecialFrames, "QuestRouteWindow") -- Escape closes it

    local title = frame:CreateFontString(nil, "OVERLAY", "QuestTitleFont")
    title:SetPoint("TOP", 0, -18)
    title:SetText("Party Quest Route")
    QR.Theme:Text(title)
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(QR.Theme.LOGO)
    logo:SetSize(36, 36)
    logo:SetPoint("RIGHT", title, "LEFT", -8, 0)
    QR.Theme:Rule(frame, 16, 64, WIDTH - 32)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    self.routeTab = Button(frame, "My Route", 100, function() UI:Show("route") end)
    self.routeTab:SetPoint("TOPLEFT", 16, -38)
    self.nearbyTab = Button(frame, "Nearby", 100, function() UI:Show("nearby") end)
    self.nearbyTab:SetPoint("LEFT", self.routeTab, "RIGHT", 4, 0)
    self.gatherTab = Button(frame, "Gather", 100, function() UI:Show("gather") end)
    self.gatherTab:SetPoint("LEFT", self.nearbyTab, "RIGHT", 4, 0)
    self.partyTab = Button(frame, "Party", 100, function() UI:Show("party") end)
    self.partyTab:SetPoint("LEFT", self.gatherTab, "RIGHT", 4, 0)
    self.plansTab = Button(frame, "Plans", 100, function() UI:Show("plans") end)
    self.plansTab:SetPoint("LEFT", self.partyTab, "RIGHT", 4, 0)
    self.setupTab = Button(frame, "Setup", 100, function() UI:Show("setup") end)
    self.setupTab:SetPoint("LEFT", self.plansTab, "RIGHT", 4, 0)

    -- Route page
    local route = CreateFrame("Frame", nil, frame)
    route:SetAllPoints()
    self.routePage = route
    local function Heading(text, x)
        local heading = route:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        heading:SetPoint("TOPLEFT", x, -70)
        heading:SetText(text)
        QR.Theme:Text(heading, QR.Theme.BRICK)
    end
    Heading("1. Tick your quests", 18)
    Heading("2. Your itinerary (click a step to go there now)", 354)
    self.questList = List(route, 16, 300, 90, 46)
    self.stepList = List(route, 354, 292, 90, 46)
    QR.Preview:Create(route, 684, 90)

    local best = Button(route, "Fastest order", 106, function() QR.Route:Optimize() end)
    best:SetPoint("BOTTOMLEFT", 354, 16)
    self.go = Button(route, "Start", 60, function()
        if QR.Nav:Active() then QR.Nav:Stop() else QR.Nav:Start() end
    end)
    self.go:SetPoint("LEFT", best, "RIGHT", 4, 0)
    self.pause = Button(route, "Pause", 70, function()
        if QR.char.paused then QR.Nav:Resume() else QR.Nav:Pause() end
    end)
    self.pause:SetPoint("LEFT", self.go, "RIGHT", 4, 0)
    local skip = Button(route, "Skip", 50, function() QR.Route:Skip() end)
    skip:SetPoint("LEFT", self.pause, "RIGHT", 4, 0)
    local all = Button(route, "All", 60, function() UI:PickAll(true) end)
    all:SetPoint("BOTTOMLEFT", 16, 16)
    local none = Button(route, "None", 60, function() UI:PickAll(false) end)
    none:SetPoint("LEFT", all, "RIGHT", 6, 0)

    -- Nearby page
    local nearby = CreateFrame("Frame", nil, frame)
    nearby:SetAllPoints()
    self.nearbyPage = nearby
    local also = nearby:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    also:SetPoint("TOPLEFT", 18, -76)
    also:SetText("Also show:")
    QR.Theme:Text(also, QR.Theme.BRICK)
    self.filters = {}
    for i, filter in ipairs(QR.Available.FILTERS) do
        local box = CreateFrame("CheckButton", nil, nearby, "UICheckButtonTemplate")
        box:SetSize(22, 22)
        box:SetPoint("TOPLEFT", 100 + (i - 1) * 130, -71)
        box:SetScript("OnClick", function() QR.Available:Toggle(filter.key) end)
        local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint("LEFT", box, "RIGHT", 2, 0)
        text:SetText(filter.label)
        QR.Theme:Text(text)
        self.filters[filter.key] = box
    end
    self.nearbyList = List(nearby, 16, WIDTH - 52, 100, 16)

    -- Gather page
    local gather = CreateFrame("Frame", nil, frame)
    gather:SetAllPoints()
    self.gatherPage = gather
    self.gatherTypes = {}
    for i, kind in ipairs(QR.Gather.TYPES) do
        local button = Button(gather, kind.label, 90, function() QR.Gather:SetType(kind.key) end)
        button:SetPoint("TOPLEFT", 16 + (i - 1) * 94, -70)
        self.gatherTypes[kind.key] = button
    end
    self.gatherGo = Button(gather, "Start gathering", 130, function()
        if QR.Gather:Active() then QR.Gather:Stop() else QR.Gather:Start() end
    end)
    self.gatherGo:SetPoint("TOPLEFT", 420, -70)
    self.gatherSkip = Button(gather, "Skip spot", 90, function() QR.Gather:Skip() end)
    self.gatherSkip:SetPoint("LEFT", self.gatherGo, "RIGHT", 4, 0)
    self.gatherList = List(gather, 16, WIDTH - 52, 100, 16)

    -- Party page
    local party = CreateFrame("Frame", nil, frame)
    party:SetAllPoints()
    self.partyPage = party
    self.partyList = List(party, 16, WIDTH - 52, 70, 16)

    -- Plans page
    local plans = CreateFrame("Frame", nil, frame)
    plans:SetAllPoints()
    self.plansPage = plans
    local label = plans:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 18, -76)
    label:SetText("Name this route:")
    QR.Theme:Text(label, QR.Theme.BRICK)
    local name = CreateFrame("EditBox", nil, plans, "InputBoxTemplate")
    name:SetSize(240, 22)
    name:SetPoint("LEFT", label, "RIGHT", 14, 0)
    name:SetAutoFocus(false)
    name:SetMaxLetters(40)
    name:SetTextColor(1, 0.95, 0.85)
    local function Save()
        if QR.Plans:Save(name:GetText()) then
            name:SetText("")
            name:ClearFocus()
        end
    end
    name:SetScript("OnEnterPressed", Save)
    name:SetScript("OnEscapePressed", name.ClearFocus)
    local save = Button(plans, "Save", 80, Save)
    save:SetPoint("LEFT", name, "RIGHT", 8, 0)
    local send = Button(plans, "Share current route", 150, function() QR.Plans:Share() end)
    send:SetPoint("LEFT", save, "RIGHT", 8, 0)
    self.plansList = List(plans, 16, WIDTH - 52, 108, 16)

    -- Setup page
    local setup = CreateFrame("Frame", nil, frame)
    setup:SetAllPoints()
    self.setupPage = setup
    self.setupList = List(setup, 16, WIDTH - 52, 74, 16)

    frame:Hide()
    self.frame = frame
end

function UI:PickAll(on)
    for _, questID in ipairs(QR.Quests.order) do
        QR.char.picked[questID] = on or nil
    end
    QR.Route:Rebuild()
    QR.Nav:Update()
    self:Refresh()
end

function UI:Show(tab)
    if not self.frame then self:Create() end
    QR.Gather.cache = nil -- GatherMate may have learned or imported nodes
    self.tab = tab or self.tab
    self.frame:Show()
    QR.Quests:Refresh()
    QR.Route:Rebuild()
    self:Refresh()
end

function UI:Toggle()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end

---------------------------------------------------------------------------
-- Route page
---------------------------------------------------------------------------

local function Checkbox(row, indent, checked, onClick)
    if not row.check then
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(22, 22)
    end
    row.check:ClearAllPoints()
    row.check:SetPoint("LEFT", row, "LEFT", indent, 0)
    row.check:SetChecked(checked)
    row.check:SetScript("OnClick", onClick)
    row.check:SetScript("OnEnter", row:GetScript("OnEnter"))
    row.check:Show()
    row.text:SetPoint("LEFT", row, "LEFT", indent + 26, 0)
    row.text:SetWidth(row:GetWidth() - indent - 28)
end

-- The quest log grouped by zone.
function UI:DrawQuests()
    local list = self.questList
    list:Clear()
    for _, group in ipairs(QR.Areas:Groups()) do
        local ticked = 0
        for _, quest in ipairs(group.quests) do
            if QR.char.picked[quest.id] then ticked = ticked + 1 end
        end
        local header = list:Add(24)
        Checkbox(header, 0, ticked > 0, function() QR.Areas:Toggle(group) end)
        header.text:SetText(QR.Theme.brick .. group.name .. "|r (" .. ticked .. "/" .. #group.quests .. ")"
            .. (group.here and "  " .. QR.Theme.green .. "you're here|r" or ""))
        Tooltip(header, group.name, "Tick to pick the quests that stay in this zone. Ones that send you elsewhere are left for you to choose.")

        for _, quest in ipairs(group.quests) do
            local row = list:Add(20)
            local function Show() QR.Preview:Focus(quest.id) end
            row:EnableMouse(true)
            row:SetScript("OnEnter", Show)
            row:SetScript("OnClick", Show)
            Checkbox(row, 16, QR.char.picked[quest.id] == true, function(self)
                QR.Route:Pick(quest.id, self:GetChecked() and true or false)
            end)
            local done = quest.quest.complete and " " .. QR.Theme.green .. "(done)|r" or ""
            row.text:SetText("[" .. quest.quest.level .. "] " .. quest.quest.title .. done)
            if #quest.away > 0 then
                local note = list:Add(14)
                note:EnableMouse(true)
                note:SetScript("OnEnter", Show)
                note:SetScript("OnClick", Show)
                note.text:SetPoint("LEFT", note, "LEFT", 42, 0)
                note.text:SetWidth(list.width - 46)
                note.text:SetText(QR.Theme.orange .. "also goes to " .. table.concat(quest.away, ", ") .. "|r")
            end
        end
    end
    if #QR.Quests.order == 0 then
        list:Add().text:SetText("Your quest log is empty.")
    end
end

function UI:DrawSteps()
    local list = self.stepList
    list:Clear()
    if not QR.Locations:Available() then
        list:Add().text:SetText(QR.Theme.red .. "Enable the QuestieDB addon for locations.|r")
    end
    for i, step in ipairs(QR.Route.steps) do
        local row = list:Add(22)
        if not row.up then
            row.up = SmallArrow(row, "Up")
            row.down = SmallArrow(row, "Down")
            row.down:SetPoint("RIGHT", row, "RIGHT", -2, 0)
            row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
        end
        row.up:Show()
        row.down:Show()
        row.up:SetScript("OnClick", function() QR.Route:Move(i, -1) end)
        row.down:SetScript("OnClick", function() QR.Route:Move(i, 1) end)
        row.text:SetWidth(list.width - 48)
        local current = i == 1 and QR.Nav:Active()
        local nowhere = #step.points == 0 and " " .. QR.Theme.grey .. "(no location)|r" or ""
        row.text:SetText((current and QR.Theme.green .. "> " or "") .. i .. ". " .. step.label
            .. (step.count and (" " .. step.count) or "") .. (current and "|r" or "") .. nowhere)
        Tooltip(row, step.label, step.held and ("Waiting for " .. step.waiting .. ". Press Skip to move on.")
            or QR.Quests:Title(step.questID))
        if step.held then
            row.text:SetText(QR.Theme.red .. "! " .. i .. ". " .. step.label .. " - waiting for " .. step.waiting .. "|r")
        end
        row:SetScript("OnClick", function() QR.Route:MoveToTop(i) end)
    end
    if #QR.Route.steps == 0 then
        list:Add().text:SetText("Tick quests on the left.")
    end
end

---------------------------------------------------------------------------
-- Party page
---------------------------------------------------------------------------

local function Colored(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.r then
        -- Darkened: several class colours are too pale to read on paper.
        return string.format("|cff%02x%02x%02x%s|r", color.r * 130, color.g * 130, color.b * 130, name)
    end
    return name
end

local function MemberText(questID, member)
    local state = member.state
    if state == "missing" then return QR.Theme.red .. "doesn't have it|r" end
    if state == "done" then return QR.Theme.grey .. "already completed it|r" end
    if state == "offline" then return QR.Theme.grey .. "offline|r" end
    if state == "ready" then return QR.Theme.green .. "ready to turn in|r" end
    if state == "unknown" then return "on it (progress unknown - they need Party Quest Route)" end
    local left = QR.Party:Remaining(questID, member.objectives)
    if #left == 0 then return "on it" end
    return QR.Theme.brick .. table.concat(left, ", ") .. "|r"
end

function UI:DrawParty()
    local list = self.partyList
    list:Clear()
    local quests, members = QR.Party:Overview()
    if #members == 0 then
        list:Add().text:SetText("Join a group to compare quests.")
        return
    end
    local toShare = 0
    for _, quest in ipairs(quests) do
        if quest.share then toShare = toShare + 1 end
    end
    list:Add(24).text:SetText(toShare > 0
        and (QR.Theme.brick .. toShare .. " of your quests need sharing. They're listed first.|r")
        or QR.Theme.green .. "Nothing of yours needs sharing right now.|r")

    for _, quest in ipairs(quests) do
        local header = list:Add(24)
        local title = QR.Quests:Title(quest.id)
        header.text:SetWidth(list.width - 90)
        header.text:SetText(QR.Theme.brick .. title .. "|r" .. (quest.mine and "" or "  " .. QR.Theme.red .. "(you don't have this)|r"))
        if quest.share then
            if not header.share then
                header.share = Button(header, "Share", 70)
                header.share:SetPoint("RIGHT", header, "RIGHT", -4, 0)
            end
            header.share:SetScript("OnClick", function() QR.Quests:Share(quest.id) end)
            header.share:Show()
        end
        if quest.mine then
            local mine = QR.Quests.log[quest.id]
            local counts = {}
            for i, objective in ipairs(mine.objectives) do counts[i] = objective end
            local state = mine.complete and "ready" or "progress"
            list:Add(16).text:SetText("    You: " .. MemberText(quest.id, { state = state, objectives = counts }))
        end
        for _, member in ipairs(quest.members) do
            local row = list:Add(16)
            local text = MemberText(quest.id, member)
            row.text:SetText("    " .. Colored(member.name, member.class) .. ": " .. text)
            Tooltip(row, member.name, (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
        end
    end
end

---------------------------------------------------------------------------
-- Plans page
---------------------------------------------------------------------------

-- A row with a name on the left and up to three buttons on the right.
local function PlanRow(list, plan, actions)
    local row = list:Add(28)
    row.actions = row.actions or {}
    local right = -4
    for i = #actions, 1, -1 do
        local button = row.actions[i]
        if not button then
            button = Button(row, "", 70)
            row.actions[i] = button
        end
        button:SetText(actions[i][1])
        button:SetScript("OnClick", actions[i][2])
        button:ClearAllPoints()
        button:SetPoint("RIGHT", row, "RIGHT", right, 0)
        button:Show()
        right = right - 76
    end
    local ids = QR.Plans:Quests(plan)
    local mine, titles = 0, {}
    for i, id in ipairs(ids) do
        if QR.Quests.log[id] then mine = mine + 1 end
        titles[i] = QR.Quests:Title(id)
    end
    row.text:SetWidth(list.width - 250)
    row.text:SetText(QR.Theme.brick .. plan.name .. "|r" .. (plan.from and (" from " .. plan.from) or "")
        .. "  -  " .. #ids .. " quests, you have " .. mine)
    Tooltip(row, plan.name, table.concat(titles, "\n"))
end

function UI:DrawPlans()
    local list = self.plansList
    list:Clear()
    local senders = {}
    for sender in pairs(QR.Plans.received) do senders[#senders + 1] = sender end
    table.sort(senders)
    local previous = QR.char.previous
    if previous then
        list:Add(22).text:SetText("Your route from before you switched")
        PlanRow(list, { name = previous.name, steps = previous.steps }, {
            { "Restore", function() QR.Handoff:Restore() end },
            { "Discard", function() QR.Handoff:Discard() end },
        })
    end
    if #senders > 0 then
        list:Add(22).text:SetText("Shared with you")
        for _, sender in ipairs(senders) do
            local plan = QR.Plans.received[sender]
            PlanRow(list, plan, {
                { "Load", function() QR.Handoff:Offer(plan) end },
                { "Keep", function()
                    QR.Plans:Store({ name = plan.name .. " (" .. sender .. ")", steps = plan.steps })
                    QR.Plans.received[sender] = nil
                    UI:Refresh()
                end },
                { "Dismiss", function() QR.Plans.received[sender] = nil; UI:Refresh() end },
            })
        end
    end
    list:Add(22).text:SetText("Your saved plans")
    for i, plan in ipairs(QR.Plans:Saved()) do
        PlanRow(list, plan, {
            { "Load", function() QR.Plans:Load(plan) end },
            { "Share", function() QR.Plans:Share(plan) end },
            { "Delete", function() QR.Plans:Delete(i) end },
        })
    end
    if #QR.Plans:Saved() == 0 then
        list:Add().text:SetText("None yet. Build a route, type a name above and click Save.")
    end
end

---------------------------------------------------------------------------
-- Setup page
---------------------------------------------------------------------------

-- One button at the right of a row.
local function RowButton(row, text, onClick)
    row.actions = row.actions or {}
    local button = row.actions[1]
    if not button then
        button = Button(row, "", 90)
        row.actions[1] = button
    end
    button:SetSize(90, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    button:ClearAllPoints()
    button:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    button:Show()
end

local function Heading(list, text)
    list:Add(24).text:SetText(QR.Theme.brick .. text .. "|r")
end

---------------------------------------------------------------------------
-- Nearby page
---------------------------------------------------------------------------

local function Yards(distance)
    return QR.Theme.grey .. math.floor(distance) .. " yd|r"
end

function UI:DrawNearby()
    local list = self.nearbyList
    list:Clear()
    for key, box in pairs(self.filters) do box:SetChecked(QR.Available:Showing(key)) end

    -- Finished quests, whether or not they're in the route.
    local here, ready = QR.Locations:Player(), {}
    for _, questID in ipairs(QR.Quests.order) do
        local quest = QR.Quests.log[questID]
        if quest.complete then
            local point, distance = QR.Route:Nearest({ points = QR.Locations:TurnIn(questID) }, here)
            if point then ready[#ready + 1] = { quest = quest, point = point, distance = distance } end
        end
    end
    table.sort(ready, function(a, b) return a.distance < b.distance end)
    Heading(list, "Ready to turn in")
    for _, entry in ipairs(ready) do
        local row = list:Add(26)
        row.text:SetWidth(list.width - 110)
        row.text:SetText(entry.quest.title .. "  -  " .. (entry.point.who and (entry.point.who .. ", ") or "")
            .. Yards(entry.distance))
        RowButton(row, "Go", function()
            QR.Nav:Detour({ kind = "turnin", questID = entry.quest.id, key = entry.quest.id .. ":turnin",
                label = "Turn in " .. entry.quest.title })
        end)
    end
    if #ready == 0 then list:Add().text:SetText("Nothing is ready yet.") end

    list:Add(10).text:SetText("")
    Heading(list, "Quests here that you don't have")
    if not QR.Locations:Available() then
        list:Add().text:SetText(QR.Theme.red .. "Enable the QuestieDB addon to find quests.|r")
        return
    end
    local found = QR.Available
    if found.scanning then
        list:Add().text:SetText("Looking around...")
        return
    end
    local shown = found:Shown()
    for _, entry in ipairs(shown) do
        local row = list:Add(26)
        row.text:SetWidth(list.width - 110)
        local tags = {}
        for _, kind in ipairs(entry.kinds) do
            for _, filter in ipairs(found.FILTERS) do
                if filter.key == kind then tags[#tags + 1] = filter.tag end
            end
        end
        row.text:SetText("[" .. entry.level .. "] " .. entry.title .. "  -  "
            .. (entry.who and (entry.who .. ", ") or "") .. Yards(entry.distance)
            .. (#tags > 0 and ("  " .. QR.Theme.orange .. "(" .. table.concat(tags, ", ") .. ")|r") or ""))
        RowButton(row, "Go", function() found:Go(entry) end)
    end
    if #shown == 0 then
        list:Add().text:SetText(#found.list == 0 and "None found for your level in this zone."
            or "Nothing matches. Tick more under \"Also show\".")
    else
        list:Add(20).text:SetText(QR.Theme.grey .. "Go takes you to the quest giver. Accept it and it joins your route.|r")
        list:Add(20).text:SetText(QR.Theme.grey .. "Tagged quests may need a skill, reputation or event you don't have.|r")
    end
end

local function Setting(list, label, shown, onClick)
    local row = list:Add(24)
    Checkbox(row, 4, shown, onClick)
    row.text:SetText(label)
end

function UI:DrawGather()
    local list = self.gatherList
    list:Clear()
    local gather = QR.Gather
    local ready = gather:Available()
    local kind = gather:Type()
    for key, button in pairs(self.gatherTypes) do button:SetEnabled(ready and key ~= kind.key) end
    self.gatherGo:SetEnabled(ready)
    self.gatherGo:SetText(gather:Active() and "Stop gathering" or "Start gathering")
    self.gatherSkip:SetEnabled(gather:Active())
    if not ready then
        list:Add().text:SetText(QR.Theme.red .. "Turn on the GatherMate2 addon to use gathering.|r")
        return
    end
    local map = C_Map.GetBestMapForUnit("player")
    local names, known = gather:Names(map)
    Heading(list, "Looking for: " .. gather:Describe())
    list:Add(20).text:SetText(QR.Theme.grey .. "Tick the ones you want, or leave them all unticked for " .. kind.any
        .. ". Counts are for " .. QR.Areas:Name(map) .. ".|r")
    for _, entry in ipairs(names) do
        local row = list:Add(22)
        Checkbox(row, 4, gather:Picks()[entry.name] == true, function() gather:Toggle(entry.name) end)
        row.text:SetText(entry.name .. "  -  " .. (entry.here > 0
            and (QR.Theme.green .. entry.here .. " in this zone|r")
            or (QR.Theme.grey .. "none in this zone|r")))
    end
    if known < 100 then
        list:Add(20).text:SetText(QR.Theme.orange .. (known == 0 and "No nodes saved yet. " or "Only a few nodes saved. ")
            .. "Type /gathermate, click Import, then Import GatherMate2Data.|r")
    end
end

function UI:DrawSetup()
    local list = self.setupList
    list:Clear()
    Heading(list, "Addons Party Quest Route works with")
    for _, addon in ipairs(QR.Setup.ADDONS) do
        local status, reason = QR.Setup:Status(addon.folder)
        local state
        if status == "on" then
            state = QR.Theme.green .. "Ready|r"
        elseif status == "off" then
            state = QR.Theme.red .. "Installed, but turned off|r"
        elseif status == "missing" then
            state = QR.Theme.red .. "Not installed|r"
        else
            state = QR.Theme.red .. "Didn't load (" .. tostring(reason or "reload to try again") .. ")|r"
        end
        local row = list:Add(22)
        row.text:SetText(addon.name .. (addon.required and " (needed)" or " (optional)") .. "  -  " .. state)
        if status == "off" then
            RowButton(row, "Turn on", function() QR.Setup:Enable(addon.folder) end)
        end
        local about = addon.gives
        if status == "missing" then
            about = about .. " Install it from CurseForge. Without it: " .. addon.without
        elseif status ~= "on" then
            about = about .. " Without it: " .. addon.without
        end
        list:Add(20).text:SetText("      " .. QR.Theme.grey .. about .. "|r")
    end
    if QR.Setup.needsReload then
        local row = list:Add(28)
        row.text:SetText(QR.Theme.orange .. "Reload to finish turning addons on.|r")
        RowButton(row, "Reload", function() ReloadUI() end)
    end

    list:Add(10).text:SetText("")
    Heading(list, "Settings")
    Setting(list, "Show the on-screen navigator (the direction arrow)", not QR.db.hideArrow, function()
        QR.Nav:SetArrowShown(QR.db.hideArrow)
    end)
    Setting(list, "Stay on travel paths (needs Shortest Path Forever). Untick to venture straight there.",
        not QR.db.venture, function()
        QR.Nav:SetVenture(not QR.db.venture)
    end)
    Setting(list, "Draw the route on the world map", not QR.db.hideMapRoute, function()
        QR.db.hideMapRoute = not QR.db.hideMapRoute or nil
        QR.Map:Draw()
        UI:Refresh()
    end)
    Setting(list, "Show the minimap button", not QR.db.hideMinimapButton, function()
        QR.MinimapButton:Toggle()
        UI:Refresh()
    end)

    Setting(list, "Focus the quest you're on (in the game and on the preview map)", not QR.db.noQuestFocus, function()
        QR.db.noQuestFocus = not QR.db.noQuestFocus or nil
        QR.Nav.focused = nil
        if QR.Nav:Active() then QR.Nav:Update(true) end
        UI:Refresh()
    end)

    Setting(list, "Wait for the party before moving to the next step", not QR.db.noPartyWait, function()
        QR.db.noPartyWait = not QR.db.noPartyWait or nil
        QR.Route:Rebuild()
        QR.Route:Released()
    end)

    local key = GetBindingKey and GetBindingKey("QUESTROUTE_TOGGLE")
    list:Add(22).text:SetText("Key to open Party Quest Route: " .. (key
        or "not set. Choose one in the game menu: Options > Keybindings > Party Quest Route."))

    local steps = QR.Tracker:Count()
    local row = list:Add(26)
    row.text:SetWidth(330)
    row.text:SetText("Next steps shown on screen: " .. (steps == 0 and "off" or steps))
    row.actions = row.actions or {}
    for i, change in ipairs({ { "-", -1 }, { "+", 1 } }) do
        local button = row.actions[i]
        if not button then
            button = Button(row, "", 30)
            row.actions[i] = button
        end
        button:SetSize(30, 22)
        button:SetText(change[1])
        button:SetScript("OnClick", function() QR.Tracker:SetCount(QR.Tracker:Count() + change[2]) end)
        button:ClearAllPoints()
        button:SetPoint("LEFT", row, "LEFT", 340 + (i - 1) * 36, 0)
        button:Show()
    end
end

function UI:Refresh()
    QR.Tracker:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local tab = self.tab
    self.routePage:SetShown(tab == "route")
    self.partyPage:SetShown(tab == "party")
    self.nearbyPage:SetShown(tab == "nearby")
    self.nearbyTab:SetEnabled(tab ~= "nearby")
    self.gatherPage:SetShown(tab == "gather")
    self.gatherTab:SetEnabled(tab ~= "gather")
    self.plansPage:SetShown(tab == "plans")
    self.setupPage:SetShown(tab == "setup")
    self.setupTab:SetEnabled(tab ~= "setup")
    self.routeTab:SetEnabled(tab ~= "route")
    self.partyTab:SetEnabled(tab ~= "party")
    self.plansTab:SetEnabled(tab ~= "plans")
    self.go:SetText(QR.Nav:Active() and "Stop" or "Start")
    self.pause:SetText(QR.char.paused and "Resume" or "Pause")
    self.pause:SetEnabled(QR.Nav:Active() and true or false)
    if tab == "nearby" then
        -- A scan that finishes straight away has already redrawn the page.
        QR.Available:Update()
        self:DrawNearby()
    elseif tab == "gather" then
        self:DrawGather()
    elseif tab == "party" then
        self:DrawParty()
    elseif tab == "plans" then
        self:DrawPlans()
    elseif tab == "setup" then
        self:DrawSetup()
    else
        self:DrawQuests()
        self:DrawSteps()
        QR.Preview:Draw()
    end
end

-- Entry in the minimap's addon menu.
if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
    AddonCompartmentFrame:RegisterAddon({
        text = "Party Quest Route",
        icon = QR.Theme.ICON,
        notCheckable = true,
        func = function() UI:Toggle() end,
    })
end
