-- Saved routes, and sending them to the party.
-- A plan is a name plus the steps in order: { name = "...", steps = { "123:1", "123:turnin" } }.
local _, QR = ...

local Plans = { received = {}, incoming = {}, offered = {} }
QR.Plans = Plans

local PREFIX = "QuestRoute"
local CHUNK = 200      -- characters per message; the game allows 255
local MAX_CHUNKS = 20
local MAX_NAME = 40
local MAX_STEPS = 300  -- more than a full quest log needs
local QUIET = 10       -- seconds before the same person can pop up another offer

-- Saved plans are shared by all your characters.
function Plans:Saved()
    QR.db.plans = QR.db.plans or {}
    return QR.db.plans
end

local function CleanName(name)
    name = strtrim((name or ""):gsub("[|:]", ""))
    return name:sub(1, MAX_NAME)
end

local function Current(name)
    local steps = {}
    for i, step in ipairs(QR.Route.steps) do steps[i] = step.key end
    return { name = name, steps = steps }
end

-- Saving under a name that exists replaces that plan.
function Plans:Store(plan)
    local saved = self:Saved()
    for i, other in ipairs(saved) do
        if other.name == plan.name then
            saved[i] = plan
            return
        end
    end
    table.insert(saved, plan)
end

function Plans:Save(name)
    if #QR.Route.steps == 0 then
        QR:Print("tick some quests first, then save.")
        return false
    end
    name = CleanName(name)
    if name == "" then name = "Plan " .. (#self:Saved() + 1) end
    self:Store(Current(name))
    QR:Print("saved " .. name .. ".")
    QR.UI:Refresh()
    return true
end

function Plans:Delete(index)
    table.remove(self:Saved(), index)
    QR.UI:Refresh()
end

-- The quest IDs in a plan, in order of first appearance.
function Plans:Quests(plan)
    local list, seen = {}, {}
    for _, key in ipairs(plan.steps) do
        local id = tonumber(key:match("^(%d+):"))
        if id and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    return list
end

-- Ticks the plan's quests and restores their order. Quests you don't have are named.
function Plans:Load(plan)
    local have, missing = {}, {}
    for _, id in ipairs(self:Quests(plan)) do
        if QR.Quests.log[id] then
            have[#have + 1] = id
        else
            missing[#missing + 1] = QR.Quests:Title(id)
        end
    end
    if #have == 0 then
        QR:Print("you don't have any of the quests in " .. plan.name .. ".")
        return false
    end
    local picked = QR.char.picked
    for id in pairs(picked) do picked[id] = nil end
    for _, id in ipairs(have) do picked[id] = true end
    local order = {}
    for i, key in ipairs(plan.steps) do order[i] = key end
    QR.char.order = order
    QR.char.holds = {}
    QR.Route:Rebuild()
    QR.Nav:Update()
    QR:Print("loaded " .. plan.name .. ".")
    if #missing > 0 then
        QR:Print("you don't have: " .. table.concat(missing, ", ") .. ". Load it again once you do.")
    end
    QR.UI:Show("route")
    return true
end

---------------------------------------------------------------------------
-- Sharing
---------------------------------------------------------------------------

function Plans:Share(plan)
    plan = plan or Current("Route")
    if #plan.steps == 0 then
        QR:Print("there's nothing to share yet.")
    elseif not IsInGroup() then
        QR:Print("you're not in a group.")
    else
        local data = table.concat(plan.steps, ",")
        local total = math.ceil(#data / CHUNK)
        if total > MAX_CHUNKS then
            QR:Print("that plan is too long to share.")
            return false
        end
        QR.Party:Send("PS:" .. total .. ":" .. CleanName(plan.name))
        for i = 1, total do
            QR.Party:Send("PC:" .. i .. ":" .. data:sub((i - 1) * CHUNK + 1, i * CHUNK))
        end
        QR:Print("sent " .. plan.name .. " to your group.")
        self:OfferQuests(plan)
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- For friends without Party Quest Route: share the plan's quests through the game.
---------------------------------------------------------------------------

-- The game shows them one offer at a time, so each is sent with its own click.
StaticPopupDialogs.QUESTROUTE_SHARE_QUEST = {
    text = "%s can't receive the plan without Party Quest Route, but you can share its quests.\n\n%s",
    button1 = "Share it",
    button2 = "Stop",
    button3 = "Skip",
    OnAccept = function(_, queue)
        QR.Quests:Share(queue.ids[queue.at])
        Plans:NextQuest(queue)
    end,
    OnAlt = function(_, queue) Plans:NextQuest(queue) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function Ask(queue)
    local title = QR.Quests:Title(queue.ids[queue.at])
    StaticPopup_Show("QUESTROUTE_SHARE_QUEST", queue.names,
        "Quest " .. queue.at .. " of " .. #queue.ids .. ": " .. title
        .. (queue.at > 1 and "\n(Give them a moment to accept the last one.)" or ""), queue)
end

function Plans:NextQuest(queue)
    queue.at = queue.at + 1
    if queue.ids[queue.at] then
        -- A moment's pause: this pop-up has to close before it can open again.
        C_Timer.After(0.5, function() Ask(queue) end)
    else
        QR:Print("that's all the plan's quests.")
    end
end

function Plans:OfferQuests(plan)
    local without = QR.Party:WithoutRoute()
    if #without == 0 then return end
    local names = {}
    for i, member in ipairs(without) do names[i] = member.name end
    local ids, cannot = {}, {}
    for _, id in ipairs(self:Quests(plan)) do
        local wanted = false
        for _, member in ipairs(without) do
            wanted = wanted or QR.Party:Status(id, member) == "missing"
        end
        if wanted and QR.Quests.log[id] then
            if QR.Quests:CanShare(id) then
                ids[#ids + 1] = id
            else
                cannot[#cannot + 1] = QR.Quests:Title(id)
            end
        end
    end
    local who = table.concat(names, ", ")
    if #cannot > 0 then
        QR:Print("the game won't let these be shared, so " .. who .. " will need to pick them up: "
            .. table.concat(cannot, ", ") .. ".")
    end
    if #ids > 0 then Ask({ ids = ids, at = 1, names = who }) end
end

local function Finish(sender, incoming)
    local steps = {}
    for key in table.concat(incoming.parts):gmatch("[^,]+") do
        if #steps < MAX_STEPS and (key:match("^%d+:%d+$") or key:match("^%d+:turnin$")) then
            steps[#steps + 1] = key
        end
    end
    if #steps == 0 then return end
    -- Offered, never applied on its own: the player chooses to load it.
    Plans.received[sender] = { name = incoming.name, steps = steps, from = sender }
    local now, last = GetTime(), Plans.offered[sender]
    if last and now - last < QUIET then
        QR.UI:Refresh() -- the newer plan is on the Plans tab, without another pop-up
        return
    end
    Plans.offered[sender] = now
    QR:Print(sender .. " shared a plan: " .. incoming.name .. ". Open /qr plans to load it.")
    QR.UI:Refresh()
    QR.Handoff:Offer(Plans.received[sender])
end

QR:On("CHAT_MSG_ADDON", function(prefix, message, channel, sender)
    if prefix ~= PREFIX or not QR.Party:FromGroup(channel) then return end
    if issecretvalue and (issecretvalue(message) or issecretvalue(sender)) then return end
    local name = sender and (sender:match("^([^%-]+)") or sender)
    if not name or name == UnitName("player") then return end

    local total, title = message:match("^PS:(%d+):(.*)$")
    if total then
        total = tonumber(total)
        if total >= 1 and total <= MAX_CHUNKS then
            title = CleanName(title)
            Plans.incoming[name] = { total = total, name = title ~= "" and title or "Route", parts = {}, count = 0 }
        end
        return
    end

    local index, data = message:match("^PC:(%d+):(.*)$")
    local incoming = Plans.incoming[name]
    index = tonumber(index)
    if not incoming or not index or index < 1 or index > incoming.total or incoming.parts[index] then return end
    incoming.parts[index] = data
    incoming.count = incoming.count + 1
    if incoming.count == incoming.total then
        Plans.incoming[name] = nil
        Finish(name, incoming)
    end
end)
