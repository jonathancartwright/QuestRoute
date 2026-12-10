-- Which zone each quest keeps you in, and which ones send you somewhere else.
local _, QR = ...

local Areas = {}
QR.Areas = Areas

local UNKNOWN = "Unknown area"

function Areas:Name(map)
    local info = map and C_Map.GetMapInfo(map)
    return info and info.name or UNKNOWN
end

-- The spot to use for a step: one in the `home` zone if it has any, so a step
-- only counts as travel when it can't be done there.
local function Spot(step, home, me)
    local best, bestDistance, bestHome
    for _, point in ipairs(step.points) do
        local inHome = point.map == home
        local distance = me and QR.Locations:Distance(me, point) or 0
        if not best or (inHome and not bestHome) or (inHome == bestHome and distance < bestDistance) then
            best, bestDistance, bestHome = point, distance, inHome
        end
    end
    return best
end

-- One quest: { id, quest, home = mapID, steps = { { label, point, away } }, away = { zone names } }.
-- Its home is the zone of the next thing to do.
function Areas:Quest(questID, me)
    local entry = QR.Quests.log[questID]
    if not entry then return nil end
    me = me or QR.Locations:Player()
    local info = { id = questID, quest = entry, steps = {}, away = {} }
    local seen = {}
    for _, step in ipairs(QR.Route:StepsFor(entry)) do
        local point = Spot(step, info.home or (me and me.map), me)
        if point then
            info.home = info.home or point.map
            local away = point.map ~= info.home
            info.steps[#info.steps + 1] = { label = step.label, point = point, away = away }
            local name = self:Name(point.map)
            if away and not seen[name] then
                seen[name] = true
                info.away[#info.away + 1] = name
            end
        end
    end
    return info
end

-- Every quest in the log grouped by home zone: the zone you're in first, then
-- the nearest. Within a zone, quests that stay there come before ones that leave.
function Areas:Groups()
    local me = QR.Locations:Player()
    local byMap, groups = {}, {}
    for position, questID in ipairs(QR.Quests.order) do
        local quest = self:Quest(questID, me)
        quest.position = position
        local key = quest.home or 0
        local group = byMap[key]
        if not group then
            group = { map = quest.home, name = self:Name(quest.home), quests = {}, distance = math.huge }
            byMap[key] = group
            groups[#groups + 1] = group
        end
        group.quests[#group.quests + 1] = quest
        local first = quest.steps[1]
        if first and me then
            group.distance = math.min(group.distance, QR.Locations:Distance(me, first.point))
        end
    end
    local here = me and me.map
    table.sort(groups, function(a, b)
        local aHere, bHere = a.map ~= nil and a.map == here, b.map ~= nil and b.map == here
        if aHere ~= bHere then return aHere end
        if (a.map == nil) ~= (b.map == nil) then return b.map == nil end
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.name < b.name
    end)
    for _, group in ipairs(groups) do
        group.here = group.map ~= nil and group.map == here
        table.sort(group.quests, function(a, b)
            local aLeaves, bLeaves = #a.away > 0, #b.away > 0
            if aLeaves ~= bLeaves then return bLeaves end
            return a.position < b.position
        end)
    end
    return groups
end

-- Ticking a zone picks the quests that stay in it. If those are all ticked
-- already, it clears the whole zone.
function Areas:Toggle(group)
    local picked = QR.char.picked
    local staying = {}
    for _, quest in ipairs(group.quests) do
        if #quest.away == 0 then staying[#staying + 1] = quest end
    end
    if #staying == 0 then staying = group.quests end
    local allOn = true
    for _, quest in ipairs(staying) do
        if not picked[quest.id] then allOn = false end
    end
    if allOn then
        for _, quest in ipairs(group.quests) do picked[quest.id] = nil end
    else
        for _, quest in ipairs(staying) do picked[quest.id] = true end
    end
    QR.Route:Rebuild()
    QR.Nav:Update()
    QR.UI:Refresh()
end
