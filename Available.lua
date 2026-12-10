-- Quests in your zone that you could pick up but haven't, worked out from QuestieDB.
local _, QR = ...

local Available = { list = {} }
QR.Available = Available

-- The nearby search is spread over many frames so the game doesn't stutter: each
-- one stops at this many quests, or sooner on a slower computer.
local PER_FRAME = 250
local BUDGET = 8      -- milliseconds
local GREY = 8        -- skip quests this many levels below you
local MAX_SHOWN = 40

-- Kinds of quest that are hidden until you tick them. "you may not qualify"
-- applies to most: the game can't be asked whether you meet the requirement.
Available.FILTERS = {
    { key = "profession", label = "Profession", tag = "profession" },
    { key = "reputation", label = "Reputation", tag = "reputation" },
    { key = "repeatable", label = "Repeatable", tag = "repeatable" },
    { key = "holiday", label = "Holiday", tag = "holiday" },
    { key = "low", label = "Low level", tag = "low level" },
}

function Available:Showing(key)
    return QR.db.nearbyShow and QR.db.nearbyShow[key] or false
end

function Available:Toggle(key)
    QR.db.nearbyShow = QR.db.nearbyShow or {}
    QR.db.nearbyShow[key] = not QR.db.nearbyShow[key] or nil
    QR.UI:Refresh()
end

-- The quests found that pass the filters, nearest first.
function Available:Shown()
    local shown = {}
    for _, entry in ipairs(self.list) do
        local wanted = true
        for _, kind in ipairs(entry.kinds) do wanted = wanted and self:Showing(kind) end
        if wanted then
            shown[#shown + 1] = entry
            if #shown == MAX_SHOWN then break end
        end
    end
    return shown
end

-- QuestieDB's category numbers for holiday and event quests, which are only
-- offered at certain times.
local EVENTS = {}
for _, sort in ipairs({ 22, 284, 364, 365, 366, 368, 369, 370, 374, 375, 376 }) do EVENTS[-sort] = true end

local function Done(questID)
    return C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(questID)
end

local function Taken(questID)
    return QR.Quests.log[questID] ~= nil or Done(questID)
end

-- Is the n-th bit of a race or class mask set? No mask means everyone.
local function Allows(mask, n)
    if not mask or mask == 0 or not n then return true end
    return math.floor(mask / 2 ^ (n - 1)) % 2 == 1
end

-- QuestieDB writes "no requirement" as nothing, 0, or a list of zeros.
local function Needs(value)
    if type(value) == "table" then return (value[1] or 0) ~= 0 end
    return value ~= nil and value ~= 0
end

local function Eligible(questID, me)
    if Taken(questID) then return false end
    local function Field(name) return QR.Locations:QuestField(questID, name) end

    local required = Field("requiredLevel") or 0
    if required > me.level then return false end
    local level = Field("questLevel") or 0
    local highest = Field("requiredMaxLevel") or 0
    if highest > 0 and me.level > highest then return false end
    if not Allows(Field("requiredRaces"), me.race) or not Allows(Field("requiredClasses"), me.class) then return false end

    -- Not ruled out, but noted so they can be filtered.
    local kinds = {}
    if Needs(Field("requiredSkill")) or Needs(Field("requiredSpell")) then kinds[#kinds + 1] = "profession" end
    if Needs(Field("requiredMinRep")) then kinds[#kinds + 1] = "reputation" end
    if (Field("specialFlags") or 0) % 2 == 1 then kinds[#kinds + 1] = "repeatable" end
    if EVENTS[Field("zoneOrSort") or 0] then kinds[#kinds + 1] = "holiday" end
    if level > 0 and level < me.level - GREY then kinds[#kinds + 1] = "low" end

    local single = Field("preQuestSingle")
    if single and #single > 0 then
        local any = false
        for _, id in ipairs(single) do any = any or Done(math.abs(id)) end
        if not any then return false end
    end
    for _, id in ipairs(Field("preQuestGroup") or {}) do
        if not Done(math.abs(id)) then return false end
    end
    for _, id in ipairs(Field("exclusiveTo") or {}) do
        if Taken(id) then return false end
    end
    local parent = Field("parentQuest")
    if parent and parent > 0 and not QR.Quests.log[parent] then return false end
    local later = Field("nextQuestInChain")
    if later and later > 0 and Taken(later) then return false end
    local leadsTo = Field("breadcrumbForQuestId")
    if leadsTo and leadsTo > 0 and Taken(leadsTo) then return false end
    return true, level > 0 and level or me.level, kinds
end

-- The quest's entry for the list, if someone offering it stands in this zone.
local function Check(questID, me)
    local ok, level, kinds = Eligible(questID, me)
    if not ok then return end
    local best, bestDistance
    for _, point in ipairs(QR.Locations:Starters(questID)) do
        if point.map == me.map then
            local distance = me.here and QR.Locations:Distance(me.here, point) or 0
            if not best or distance < bestDistance then best, bestDistance = point, distance end
        end
    end
    if not best then return end
    return {
        id = questID,
        level = level,
        kinds = kinds,
        title = QR.Locations:QuestName(questID) or ("Quest " .. questID),
        who = best.who,
        distance = bestDistance,
    }
end

-- Looks through every quest, a few at a time.
function Available:Scan()
    local map = C_Map.GetBestMapForUnit("player")
    local ids = QR.Locations:AllQuests()
    if not map or not ids then return end
    local me = {
        map = map,
        here = QR.Locations:Player(),
        level = UnitLevel("player"),
        race = select(3, UnitRace("player")),
        class = select(3, UnitClass("player")),
    }
    self.run = (self.run or 0) + 1
    local run, index, found = self.run, 1, {}
    self.scanning, self.map, self.stale = true, map, false

    local function Step()
        if run ~= self.run then return end -- a newer scan has taken over
        local last = math.min(index + PER_FRAME - 1, #ids)
        local started = debugprofilestop()
        while index <= last do
            local ok, entry = pcall(Check, ids[index], me)
            if ok and entry then found[#found + 1] = entry end
            index = index + 1
            if debugprofilestop() - started > BUDGET then break end
        end
        if index <= #ids then
            C_Timer.After(0, Step)
            return
        end
        table.sort(found, function(a, b)
            if a.distance ~= b.distance then return a.distance < b.distance end
            return a.id < b.id
        end)
        self.list, self.scanning = found, false
        QR.UI:Refresh()
    end
    Step()
end

-- Scans again only if you've changed zone or your quests have changed.
function Available:Update()
    local map = C_Map.GetBestMapForUnit("player")
    if self.stale or map ~= self.map then self:Scan() end
end

local function Changed()
    Available.stale = true
end
QR:On("QUEST_ACCEPTED", Changed)
QR:On("QUEST_TURNED_IN", Changed)
QR:On("QUEST_REMOVED", Changed)
QR:On("PLAYER_LEVEL_UP", Changed)

-- Walks you to the quest giver. Accepting the quest adds it to your route.
function Available:Go(entry)
    QR.Nav:Detour({
        kind = "accept",
        questID = entry.id,
        key = entry.id .. ":accept",
        label = "Pick up " .. entry.title,
    })
end
