-- Where to go for a quest step, read from the QuestieDB addon, with the
-- game's own quest marker as the fallback.
local _, QR = ...

local Locations = {}
QR.Locations = Locations

local MAX_SPOTS = 12     -- places kept per step; the route picks the handiest
local CELL = 0.04        -- spawns this close together (as a fraction of a map) count as one place
local OTHER_CONTINENT = 20000

local function DB()
    return _G.LibQuestieDB
end

local function Get(kind, id, field)
    local lib = DB()
    local entity = lib and lib[kind]
    if not entity then return nil end
    local ok, value = pcall(entity.Get, id, field)
    if ok then return value end
end

function Locations:Available()
    return DB() ~= nil
end

function Locations:QuestName(questID)
    return Get("Quest", questID, "name")
end

---------------------------------------------------------------------------
-- QuestieDB stores places by area ID; the game wants map IDs.
---------------------------------------------------------------------------

local zones

local function Decode(value)
    if type(value) == "table" then return value end
    if type(value) ~= "string" then return {} end
    local chunk = loadstring(value)
    if not chunk then return {} end
    local ok, result = pcall(chunk)
    return ok and type(result) == "table" and result or {}
end

local function Zones()
    if zones then return zones end
    zones = { map = {}, parent = {}, dungeons = {} }
    local lib = DB()
    local ok, zoneDB = pcall(function() return lib.Support.Get("ZoneDB") end)
    local private = ok and zoneDB and zoneDB.private
    if not private then return zones end
    for _, key in ipairs({ "areaIdToUiMapId", "areaIdToUiMapIdOverride" }) do
        for area, map in pairs(Decode(private[key])) do zones.map[area] = map end
    end
    for _, key in ipairs({ "subZoneToParentZone", "subZoneToParentZoneOverride" }) do
        for area, parent in pairs(Decode(private[key])) do zones.parent[area] = parent end
    end
    zones.dungeons = type(private.dungeons) == "table" and private.dungeons or {}
    return zones
end

local function MapFor(area)
    local z = Zones()
    for _ = 1, 8 do
        local map = z.map[area]
        if map then return map > 0 and map or nil end
        area = z.parent[area]
        if not area then return nil end
    end
end

---------------------------------------------------------------------------
-- Points
---------------------------------------------------------------------------

local function World(map, x, y)
    local continent, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
    if not continent or not position then return nil end
    local wx, wy = position:GetXY()
    return continent, wx, wy
end

local function Point(map, x, y, who)
    if not map or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    local continent, wx, wy = World(map, x, y)
    if not continent then return nil end
    return { map = map, x = x, y = y, continent = continent, wx = wx, wy = wy, who = who }
end

function Locations:Point(map, x, y, who)
    return Point(map, x, y, who)
end

function Locations:Distance(a, b)
    if not a or not b then return 0 end
    if a.continent ~= b.continent then return OTHER_CONTINENT end
    local dx, dy = a.wx - b.wx, a.wy - b.wy
    return math.sqrt(dx * dx + dy * dy)
end

function Locations:Player()
    local map = C_Map.GetBestMapForUnit("player")
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    if not position then return nil end
    local x, y = position:GetXY()
    return Point(map, x, y)
end

-- Adds every spawn in a QuestieDB spawn list ({ [area] = { {x, y}, ... } }, in percent).
local function AddSpawns(points, spawns, who)
    if type(spawns) ~= "table" then return end
    for area, coords in pairs(spawns) do
        local dungeon = Zones().dungeons[area]
        if dungeon then
            -- Inside a dungeon: send the player to its door.
            for _, door in ipairs(dungeon[4] or {}) do
                local p = Point(MapFor(door[1]), door[2] / 100, door[3] / 100, who)
                if p then points[#points + 1] = p end
            end
        else
            local map = MapFor(area)
            for _, c in ipairs(coords) do
                local p = c[1] and c[1] >= 0 and Point(map, c[1] / 100, c[2] / 100, who)
                if p then points[#points + 1] = p end
            end
        end
    end
end

local function AddEntity(points, kind, id)
    AddSpawns(points, Get(kind, id, "spawns"), Get(kind, id, "name"))
end

-- Collapses hundreds of spawns into the few densest places.
local function Cluster(points)
    local cells, list = {}, {}
    for _, p in ipairs(points) do
        local key = p.map .. ":" .. math.floor(p.x / CELL) .. ":" .. math.floor(p.y / CELL)
        local cell = cells[key]
        if not cell then
            cell = { point = p, count = 0, key = key }
            cells[key] = cell
            list[#list + 1] = cell
        end
        cell.count = cell.count + 1
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.key < b.key
    end)
    local result = {}
    for i = 1, math.min(#list, MAX_SPOTS) do result[i] = list[i].point end
    return result
end

-- The game's own marker for a quest, for anything QuestieDB can't place.
local function GamePoint(questID)
    if C_QuestLog.GetNextWaypoint then
        local map, x, y = C_QuestLog.GetNextWaypoint(questID)
        local p = map and Point(map, x, y)
        if p then return { p } end
    end
    local map = C_Map.GetBestMapForUnit("player")
    if map and C_QuestLog.GetQuestsOnMap then
        for _, info in ipairs(C_QuestLog.GetQuestsOnMap(map) or {}) do
            if info.questID == questID then
                local p = Point(map, info.x, info.y)
                if p then return { p } end
            end
        end
    end
    return {}
end

-- Spawn data never changes, so each answer is worked out once. The quest log
-- updates often, and some creatures have hundreds of spawns.
local cache = {}

function Locations:TurnIn(questID)
    local key = questID .. ":turnin"
    if cache[key] then return cache[key].points end
    local points = {}
    local finishers = Get("Quest", questID, "finishedBy") or {}
    for _, id in ipairs(finishers[1] or {}) do AddEntity(points, "Npc", id) end
    for _, id in ipairs(finishers[2] or {}) do AddEntity(points, "Object", id) end
    if #points == 0 then return GamePoint(questID) end
    cache[key] = { points = Cluster(points) }
    return cache[key].points
end

function Locations:QuestField(questID, field)
    return Get("Quest", questID, field)
end

function Locations:AllQuests()
    local lib = DB()
    local ok, ids = pcall(function() return lib.Quest.GetAllIds() end)
    if ok then return ids end
end

-- Where the people and things that offer a quest are.
function Locations:Starters(questID)
    local key = questID .. ":start"
    if cache[key] then return cache[key].points end
    local points = {}
    local starters = Get("Quest", questID, "startedBy") or {}
    for _, id in ipairs(starters[1] or {}) do AddEntity(points, "Npc", id) end
    for _, id in ipairs(starters[2] or {}) do AddEntity(points, "Object", id) end
    cache[key] = { points = Cluster(points) }
    return cache[key].points
end

---------------------------------------------------------------------------
-- Objectives
---------------------------------------------------------------------------

-- QuestieDB objectives, each as { type, id, text }, in quest log order.
local function DatabaseObjectives(questID)
    local data = Get("Quest", questID, "objectives") or {}
    local list = {}
    local groups = { { 1, "monster", "Npc" }, { 2, "object", "Object" }, { 3, "item", "Item" } }
    for _, group in ipairs(groups) do
        for _, entry in ipairs(data[group[1]] or {}) do
            list[#list + 1] = { type = group[2], ids = { entry[1] }, name = entry[2] or Get(group[3], entry[1], "name") }
        end
    end
    for _, credit in ipairs(data[5] or {}) do
        list[#list + 1] = { type = "monster", ids = credit[1] or {}, name = credit[3] or Get("Npc", credit[2], "name") }
    end
    local trigger = Get("Quest", questID, "triggerEnd")
    if trigger then
        list[#list + 1] = { type = "event", ids = {}, name = trigger[1], spawns = trigger[2] }
    end
    return list
end

-- Picks the database objective that a quest log line is talking about:
-- by name first, otherwise the n-th of the same type.
local function Match(questID, index, logObjectives)
    local wanted = logObjectives[index]
    if not wanted then return nil end
    local database = DatabaseObjectives(questID)
    local text = (wanted.text or ""):lower()
    local best, bestLength = nil, 0
    for _, objective in ipairs(database) do
        local name = objective.name and objective.name:lower()
        if name and #name > bestLength and text:find(name, 1, true) then
            best, bestLength = objective, #name
        end
    end
    if best then return best end
    local nth = 0
    for i = 1, index do
        if logObjectives[i].type == wanted.type then nth = nth + 1 end
    end
    for _, objective in ipairs(database) do
        if objective.type == wanted.type then
            nth = nth - 1
            if nth == 0 then return objective end
        end
    end
    return database[index]
end

-- Returns the places for one objective, and the verb for it ("Kill", "Buy", ...).
function Locations:Objective(questID, index, logObjectives)
    local key = questID .. ":" .. index
    if cache[key] then return cache[key].points, cache[key].verb end
    local objective = Match(questID, index, logObjectives)
    local points, verb = {}, "Go to"
    if objective then
        if objective.type == "monster" then
            verb = "Kill"
            for _, id in ipairs(objective.ids) do AddEntity(points, "Npc", id) end
        elseif objective.type == "object" then
            verb = "Use"
            for _, id in ipairs(objective.ids) do AddEntity(points, "Object", id) end
        elseif objective.type == "item" then
            local item = objective.ids[1]
            local vendors = Get("Item", item, "vendors") or {}
            if #vendors > 0 then
                verb = "Buy"
                for _, id in ipairs(vendors) do AddEntity(points, "Npc", id) end
            end
            if #points == 0 then
                verb = "Collect"
                for _, id in ipairs(Get("Item", item, "npcDrops") or {}) do AddEntity(points, "Npc", id) end
                for _, id in ipairs(Get("Item", item, "objectDrops") or {}) do AddEntity(points, "Object", id) end
            end
        elseif objective.type == "event" then
            AddSpawns(points, objective.spawns)
        end
    end
    if #points == 0 then return GamePoint(questID), verb end
    cache[key] = { points = Cluster(points), verb = verb }
    return cache[key].points, verb
end
