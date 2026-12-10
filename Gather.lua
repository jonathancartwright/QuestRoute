-- Gathering mode: a route through the herbs, ore and so on that GatherMate2
-- knows about. Only GatherMate2's saved node list is read; it does the finding.
local _, QR = ...

local Gather = { visited = {} }
QR.Gather = Gather

local ARRIVE = 25   -- yards: close enough to count a spot as checked
local SAME = 40     -- yards: spots this close together are one stop
local RESPAWN = 300 -- seconds before a checked spot is worth another look
local AHEAD = 8     -- stops shown in advance

Gather.TYPES = {
    { key = "Herb Gathering", label = "Herbs", any = "any herb", saved = "GatherMate2HerbDB" },
    { key = "Mining", label = "Ore", any = "any ore", saved = "GatherMate2MineDB" },
    { key = "Fishing", label = "Fishing", any = "any fishing spot", saved = "GatherMate2FishDB" },
    { key = "Treasure", label = "Treasure", any = "any treasure", saved = "GatherMate2TreasureDB" },
}

function Gather:Available()
    local gm = _G.GatherMate2
    return gm ~= nil and gm.GetNameForNode ~= nil and gm.DecodeLoc ~= nil
end

function Gather:Active()
    return QR.char and QR.char.gathering and true or false
end

---------------------------------------------------------------------------
-- What you're after
---------------------------------------------------------------------------

local function Settings()
    QR.db.gather = QR.db.gather or { type = "Herb Gathering", picks = {} }
    return QR.db.gather
end

function Gather:Type()
    local key = Settings().type
    for _, kind in ipairs(self.TYPES) do
        if kind.key == key then return kind end
    end
    return self.TYPES[1]
end

-- The names ticked for the current type. None ticked means all of them.
function Gather:Picks()
    local settings, key = Settings(), self:Type().key
    settings.picks[key] = settings.picks[key] or {}
    return settings.picks[key]
end

function Gather:Wanted(name)
    local picks = self:Picks()
    return not next(picks) or picks[name] == true
end

-- "Copper Vein, Tin Vein" or "any ore".
function Gather:Describe()
    local names = {}
    for name in pairs(self:Picks()) do names[#names + 1] = name end
    table.sort(names)
    if #names == 0 then return self:Type().any end
    return table.concat(names, ", ")
end

local function Changed()
    Gather.cache, Gather.current, Gather.visited = nil, nil, {}
    if Gather:Active() then Gather:Update(true) end
    QR.UI:Refresh()
end

function Gather:SetType(key)
    Settings().type = key
    Changed()
end

function Gather:Toggle(name)
    local picks = self:Picks()
    picks[name] = not picks[name] or nil
    Changed()
end

---------------------------------------------------------------------------
-- GatherMate2's nodes
---------------------------------------------------------------------------

local function Saved(kind)
    local saved = _G[kind.saved]
    return type(saved) == "table" and saved or {}
end

local function Node(map, coord, name)
    local x, y = _G.GatherMate2:DecodeLoc(coord)
    local point = QR.Locations:Point(map, x, y, name)
    if point then return { key = map .. ":" .. coord, name = name, point = point } end
end

-- The wanted nodes on one map.
function Gather:Nodes(map)
    self.cache = self.cache or {}
    if self.cache[map] then return self.cache[map] end
    local kind, nodes = self:Type(), {}
    for coord, id in pairs(Saved(kind)[map] or {}) do
        local name = _G.GatherMate2:GetNameForNode(kind.key, id)
        if name and self:Wanted(name) then
            nodes[#nodes + 1] = Node(map, coord, name)
        end
    end
    table.sort(nodes, function(a, b) return a.key < b.key end)
    self.cache[map] = nodes
    return nodes
end

-- Every name of the current type: { name, here, total }, ones in `map` first.
function Gather:Names(map)
    local kind, byName, list, all = self:Type(), {}, {}, 0
    for zone, nodes in pairs(Saved(kind)) do
        for _, id in pairs(nodes) do
            local name = _G.GatherMate2:GetNameForNode(kind.key, id)
            if name then
                local entry = byName[name]
                if not entry then
                    entry = { name = name, here = 0, total = 0 }
                    byName[name] = entry
                    list[#list + 1] = entry
                end
                entry.total = entry.total + 1
                if zone == map then entry.here = entry.here + 1 end
                all = all + 1
            end
        end
    end
    table.sort(list, function(a, b)
        if (a.here > 0) ~= (b.here > 0) then return a.here > 0 end
        return a.name < b.name
    end)
    return list, all
end

-- The nearest wanted node anywhere. The distance is nil if it's on another continent.
function Gather:Closest(me)
    local kind = self:Type()
    local best, bestDistance, far
    for map, nodes in pairs(Saved(kind)) do
        for coord, id in pairs(nodes) do
            local name = _G.GatherMate2:GetNameForNode(kind.key, id)
            if name and self:Wanted(name) then
                local node = Node(map, coord, name)
                if node and me and node.point.continent == me.continent then
                    local distance = QR.Locations:Distance(me, node.point)
                    if not best or distance < bestDistance then best, bestDistance = node, distance end
                elseif node and (not far or node.key < far.key) then
                    far = node
                end
            end
        end
    end
    return best or far, bestDistance
end

---------------------------------------------------------------------------
-- The route
---------------------------------------------------------------------------

local function Fresh(node)
    local seen = Gather.visited[node.key]
    return not seen or GetTime() - seen > RESPAWN
end

local function Nearest(nodes, from, usable)
    local best, bestDistance
    for _, node in ipairs(nodes) do
        if not usable or usable(node) then
            local distance = from and QR.Locations:Distance(from, node.point) or 0
            if not best or distance < bestDistance then best, bestDistance = node, distance end
        end
    end
    return best, bestDistance
end

-- Counts this spot, and any right beside it, as checked.
local function Check(node)
    local now = GetTime()
    Gather.visited[node.key] = now
    for _, other in ipairs(Gather:Nodes(node.point.map)) do
        if QR.Locations:Distance(node.point, other.point) <= SAME then Gather.visited[other.key] = now end
    end
end

-- Where to go next: the nearest node in your zone, or failing that the nearest anywhere.
local function Next(me, map)
    local here = map and Gather:Nodes(map) or {}
    if #here > 0 then
        local node = Nearest(here, me, Fresh)
        if not node then
            Gather.visited = {} -- been round them all: start again
            node = Nearest(here, me)
        end
        return node
    end
    local node, distance = Gather:Closest(me)
    if node then
        local zone = QR.Areas:Name(node.point.map)
        QR:Print("no " .. Gather:Describe() .. " known in " .. QR.Areas:Name(map) .. ". Closest: " .. node.name
            .. " in " .. zone .. (distance and (", " .. math.floor(distance) .. " yd away.") or ", on another continent."))
    end
    return node
end

-- The current target and the few after it.
function Gather:Stops()
    local current = self.current
    if not current then return {} end
    local function Stop(node)
        return { point = node.point, step = { key = "gather:" .. node.key, label = node.name, points = { node.point } } }
    end
    local stops, taken, from = { Stop(current) }, { current }, current.point
    local nodes = self:Nodes(current.point.map)
    while #stops < AHEAD do
        local node = Nearest(nodes, from, function(candidate)
            if not Fresh(candidate) then return false end
            for _, other in ipairs(taken) do
                if QR.Locations:Distance(other.point, candidate.point) <= SAME then return false end
            end
            return true
        end)
        if not node then break end
        taken[#taken + 1] = node
        stops[#stops + 1] = Stop(node)
        from = node.point
    end
    return stops
end

-- Moves on when you reach a spot. `force` re-aims the arrow even if nothing changed.
function Gather:Update(force)
    if not self:Active() or not self:Available() then return end
    local me = QR.Locations:Player()
    local map = me and me.map or C_Map.GetBestMapForUnit("player")
    local current = self.current
    local before = current and current.key

    if current and me then
        local distance = QR.Locations:Distance(me, current.point)
        if me.continent == current.point.continent and distance <= ARRIVE then
            Check(current)
            current = nil
        elseif current.point.map ~= map and #self:Nodes(map) > 0 then
            current = nil -- you've reached a zone that has some
        elseif distance > 150 then
            local other, otherDistance = Nearest(self:Nodes(map), me, Fresh)
            if other and otherDistance < distance * 0.5 then current = other end
        end
    end
    current = current or Next(me, map)
    self.current = current

    if not current then
        QR:Print("GatherMate has no " .. self:Describe() .. " saved anywhere. Type /gathermate and use Import.")
        self:Stop()
    elseif force or current.key ~= before then
        QR.Nav:Aim(self:Stops())
        QR.UI:Refresh()
    end
end

function Gather:Start()
    if not self:Available() then
        QR:Print("gathering needs the GatherMate2 addon.")
        return
    end
    QR.Nav:Quiet()
    QR.char.detour = nil
    QR.char.gathering = true
    self.cache, self.current, self.visited = nil, nil, {}
    self:Update(true)
    QR.UI:Refresh()
end

-- Back to the quest route, if one was running.
function Gather:Stop()
    QR.char.gathering = nil
    self.current = nil
    QR.Nav:Quiet()
    QR.Nav:Update(true)
    QR.UI:Refresh()
end

function Gather:Skip()
    if not self.current then return end
    Check(self.current)
    self.current = nil
    self:Update(true)
end

local watch = CreateFrame("Frame")
local elapsed = 0
watch:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.5 then return end
    elapsed = 0
    if Gather:Active() then Gather:Update() end
end)
