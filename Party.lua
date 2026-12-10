-- Party quest progress.
-- Each player running Party Quest Route tells the group what's in their log. Players
-- running Queston Forever send the same kind of message, so they're read too.
-- For everyone else the game only says whether they're on a quest.
local _, QR = ...

local Party = { peers = {}, queue = {}, told = {}, roster = {}, saidDone = {} }
QR.Party = Party

local PREFIX = "QuestRoute"
local QUESTON_PREFIX = "QuestonPQ"
local SPACING = 0.3 -- seconds between messages, to stay under the game's limit

-- Limits on what's kept, far above anything a real quest log reaches, so a
-- misbehaving sender can't fill your memory or your Party tab.
local MAX_QUESTS = 100
local MAX_DONE = 200
local MAX_OBJECTIVES = 20
local MAX_QUEUE = 200

-- Addon messages can also be whispered by any stranger. These channels only
-- carry messages from people in your group.
local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

function Party:FromGroup(channel)
    return GROUP_CHANNELS[channel] == true
end

-- Is there room for one more key?
local function Room(list, key, most)
    if list[key] ~= nil then return true end
    local count = 0
    for _ in pairs(list) do count = count + 1 end
    return count < most
end

local function Short(name)
    return name and (name:match("^([^%-]+)") or name)
end

local function Channel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

-- Everyone in the group but the player: { { unit, name, class } }.
function Party:Members()
    local members = {}
    if not IsInGroup() then return members end
    local prefix, count = "party", 4
    if IsInRaid() then prefix, count = "raid", 40 end
    for i = 1, count do
        local unit = prefix .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local _, class = UnitClass(unit)
            members[#members + 1] = { unit = unit, name = Short(UnitName(unit)), class = class }
        end
    end
    return members
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local function Encode(questID)
    local entry = QR.Quests.log[questID]
    if not entry then return "X:" .. questID end
    local counts = {}
    for i, objective in ipairs(entry.objectives) do
        counts[i] = objective.have .. "/" .. objective.need
    end
    return "Q:" .. questID .. ":" .. (entry.complete and 1 or 0) .. ":" .. table.concat(counts, ",")
end

local ticking = false
local function Pump()
    local message = table.remove(Party.queue, 1)
    local channel = Channel()
    if not message or not channel then
        Party.queue = {}
        ticking = false
        return
    end
    local result = C_ChatInfo.SendAddonMessage(PREFIX, message, channel)
    -- 3 and 8 are the game's "slow down" answers.
    if result == 3 or result == 8 then
        table.insert(Party.queue, 1, message)
        C_Timer.After(1.5, Pump)
    else
        C_Timer.After(SPACING, Pump)
    end
end

local function Send(message)
    if not Channel() or #Party.queue >= MAX_QUEUE then return end
    table.insert(Party.queue, message)
    if not ticking then
        ticking = true
        Pump()
    end
end

function Party:Send(message)
    Send(message)
end

-- Sends whatever changed since last time.
function Party:Broadcast()
    if not Channel() then return end
    for _, questID in ipairs(QR.Quests.order) do
        local message = Encode(questID)
        if self.told[questID] ~= message then
            self.told[questID] = message
            Send(message)
        end
    end
    if #QR.Quests.order > 0 then
        for questID in pairs(self.told) do
            if not QR.Quests.log[questID] then
                self.told[questID] = nil
                Send("X:" .. questID)
            end
        end
    end
end

-- Asks the others for their logs and sends ours.
function Party:Hello()
    if not Channel() then return end
    Send("H")
    self.told = {}
    self:Broadcast()
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local function Peer(name)
    local peer = Party.peers[name]
    if not peer then
        peer = { quests = {}, done = {} }
        Party.peers[name] = peer
    end
    return peer
end

local function Changed()
    QR:Debounce("party-ui", 0.5, function()
        QR.Route:PartyChanged()
        QR.UI:Refresh()
    end)
end

QR:On("CHAT_MSG_ADDON", function(prefix, message, channel, sender)
    if prefix ~= PREFIX and prefix ~= QUESTON_PREFIX then return end
    if not Party:FromGroup(channel) then return end
    if issecretvalue and (issecretvalue(message) or issecretvalue(sender)) then return end
    local name = Short(sender)
    if not name or name == UnitName("player") then return end

    if prefix == PREFIX then Peer(name).route = true end
    if message == "H" and prefix == PREFIX then
        Peer(name).addon = true
        QR:Debounce("party-answer", 3, function()
            Party.told = {}
            Party:Broadcast()
        end)
        return
    end

    local kind, id, rest = message:match("^(%u):(%d+):?(.*)$")
    id = tonumber(id)
    if not id then return end
    local peer = Peer(name)
    peer.addon = true
    if kind == "Q" then
        local complete, counts = rest:match("^(%d):?(.*)$")
        if not complete then return end
        local objectives = {}
        for have, need in counts:gmatch("(%d+)/(%d+)") do
            if #objectives == MAX_OBJECTIVES then break end
            objectives[#objectives + 1] = { have = tonumber(have), need = tonumber(need) }
        end
        if not Room(peer.quests, id, MAX_QUESTS) then return end
        peer.quests[id] = { complete = complete == "1", objectives = objectives }
        peer.done[id] = nil
        -- They're on a quest we already finished: say so, so they don't try to share it back and forth.
        if prefix == PREFIX and not Party.saidDone[id] and not QR.Quests.log[id]
            and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) then
            Party.saidDone[id] = true
            Send("D:" .. id)
        end
    elseif kind == "X" then
        peer.quests[id] = nil
    elseif kind == "D" then
        peer.quests[id] = nil
        if Room(peer.done, id, MAX_DONE) then peer.done[id] = true end
    end
    Changed()
end)

QR:On("GROUP_ROSTER_UPDATE", function()
    local roster, joined = {}, false
    for _, member in ipairs(Party:Members()) do
        if member.name then
            roster[member.name] = true
            if not Party.roster[member.name] then joined = true end
        end
    end
    Party.roster = roster
    for name in pairs(Party.peers) do
        if not roster[name] then Party.peers[name] = nil end
    end
    if joined then
        Party.saidDone = {} -- the newcomer hasn't heard
        QR:Debounce("party-hello", 2, function() Party:Hello() end)
    end
    Changed()
end)

QR:On("PLAYER_LOGIN", function()
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    C_ChatInfo.RegisterAddonMessagePrefix(QUESTON_PREFIX)
end)

---------------------------------------------------------------------------
-- What each member is doing on a quest
---------------------------------------------------------------------------

-- state: "progress", "ready", "missing", "done", "unknown" (on it, no details) or "offline".
function Party:Status(questID, member)
    if UnitIsConnected and not UnitIsConnected(member.unit) then return "offline" end
    local peer = self.peers[member.name]
    if peer then
        local quest = peer.quests[questID]
        if quest then
            return quest.complete and "ready" or "progress", quest.objectives
        end
        if peer.done[questID] then return "done" end
    end
    if C_QuestLog.IsUnitOnQuest and C_QuestLog.IsUnitOnQuest(member.unit, questID) then
        return "unknown"
    end
    return "missing"
end

-- Every quest anyone in the group is on: ours first, those needing a share at the top.
function Party:Overview()
    local members = self:Members()
    local quests, seen = {}, {}
    local function Add(questID)
        if seen[questID] then return end
        seen[questID] = true
        local quest = { id = questID, mine = QR.Quests.log[questID] ~= nil, members = {}, missing = 0 }
        for _, member in ipairs(members) do
            local state, objectives = self:Status(questID, member)
            if state == "missing" then quest.missing = quest.missing + 1 end
            quest.members[#quest.members + 1] = {
                name = member.name, class = member.class, state = state, objectives = objectives,
            }
        end
        quest.share = quest.mine and quest.missing > 0 and QR.Quests:CanShare(questID)
        quests[#quests + 1] = quest
    end
    for _, questID in ipairs(QR.Quests.order) do Add(questID) end
    for _, peer in pairs(self.peers) do
        for questID in pairs(peer.quests) do Add(questID) end
    end
    local function Rank(quest)
        if quest.share then return 1 end
        if quest.mine then return 2 end
        return 3
    end
    table.sort(quests, function(a, b)
        if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
        return a.id < b.id
    end)
    return quests, members
end

-- Online group members who can't receive a plan, because they don't run Party Quest Route.
function Party:WithoutRoute()
    local list = {}
    for _, member in ipairs(self:Members()) do
        local peer = self.peers[member.name]
        if not (peer and peer.route) and not (UnitIsConnected and not UnitIsConnected(member.unit)) then
            list[#list + 1] = member
        end
    end
    return list
end

-- Who still has a step to do: an objective number, or nil for the turn-in.
-- Returns { "Bob (needs 3)", ... }. Someone whose counts we can't see is only
-- waited for at the turn-in, where being on the quest is enough to know.
function Party:Behind(questID, objective)
    local behind = {}
    for _, member in ipairs(self:Members()) do
        local state, objectives = self:Status(questID, member)
        local theirs = objective and objectives and objectives[objective]
        if objective then
            if state == "progress" and theirs and theirs.have < theirs.need then
                behind[#behind + 1] = member.name .. " (needs " .. (theirs.need - theirs.have) .. ")"
            end
        elseif state == "progress" or state == "ready" or state == "unknown" then
            behind[#behind + 1] = member.name
        end
    end
    return behind
end

-- "Thunder Ale 4/7 (needs 3)" for each thing still missing.
function Party:Remaining(questID, objectives)
    local parts = {}
    for i, objective in ipairs(objectives or {}) do
        local left = objective.need - objective.have
        if left > 0 then
            parts[#parts + 1] = string.format("%s %d/%d (needs %d)",
                QR.Quests:ObjectiveName(questID, i), objective.have, objective.need, left)
        end
    end
    return parts
end
