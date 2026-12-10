-- The itinerary: the steps of the picked quests, in the order to do them.
local _, QR = ...

local Route = { steps = {} }
QR.Route = Route

local function Key(questID, objective)
    return questID .. ":" .. (objective or "turnin")
end

-- Every step still to be done for one quest.
local function StepsFor(entry)
    local steps = {}
    if not entry.complete then
        for index, objective in ipairs(entry.objectives) do
            if not objective.finished then
                local points, verb = QR.Locations:Objective(entry.id, index, entry.objectives)
                steps[#steps + 1] = {
                    key = Key(entry.id, index),
                    questID = entry.id,
                    objective = index,
                    points = points,
                    label = verb .. " " .. QR.Quests:ObjectiveName(entry.id, index),
                    count = objective.have .. "/" .. objective.need,
                }
            end
        end
    end
    steps[#steps + 1] = {
        key = Key(entry.id),
        questID = entry.id,
        points = QR.Locations:TurnIn(entry.id),
        label = "Turn in " .. entry.title,
    }
    return steps
end

function Route:StepsFor(entry)
    return StepsFor(entry)
end

---------------------------------------------------------------------------
-- Waiting for the party: a step you've finished stays in the route until
-- everyone else on that quest has finished it too.
---------------------------------------------------------------------------

local function Holds()
    QR.char.holds = QR.char.holds or {}
    return QR.char.holds
end

local function Waiting()
    return QR.Nav:Active() and not QR.db.noPartyWait and IsInGroup()
end

-- Did you just finish this step (rather than drop the quest)?
local function Finished(questID, objective)
    local entry = QR.Quests.log[questID]
    if objective then
        local mine = entry and entry.objectives[objective]
        return entry ~= nil and (entry.complete or (mine and mine.finished)) or false
    end
    return not entry and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(questID) or false
end

-- Starts holding any step that has just been finished while others are behind.
local function Hold(order, byKey)
    if not Waiting() then return end
    local holds = Holds()
    for _, key in ipairs(order) do
        local id, part = key:match("^(%d+):(%w+)$")
        local questID, objective = tonumber(id), tonumber(part)
        if questID and not byKey[key] and not holds[key] and Finished(questID, objective) then
            local behind = QR.Party:Behind(questID, objective)
            if #behind > 0 then
                local label = objective and QR.Quests:ObjectiveName(questID, objective)
                    or ("Turn in " .. QR.Quests:Title(questID))
                holds[key] = { questID = questID, objective = objective, label = label }
                local warning = "not everyone has finished " .. label .. ": " .. table.concat(behind, ", ")
                QR:Print(warning .. ". Waiting for them (Skip to move on).")
                if UIErrorsFrame then UIErrorsFrame:AddMessage("Party Quest Route: " .. warning, 1, 0.6, 0.1) end
            end
        end
    end
end

-- The steps being held, dropping any that everyone has now finished.
local function Held()
    local steps = {}
    local holds = Holds()
    for key, hold in pairs(holds) do
        local behind = Waiting() and QR.Party:Behind(hold.questID, hold.objective) or {}
        if #behind == 0 then
            holds[key] = nil
            if Waiting() then QR:Print("everyone has finished " .. hold.label .. ". Moving on.") end
        else
            local entry = QR.Quests.log[hold.questID]
            local points
            if hold.objective and entry then
                points = QR.Locations:Objective(hold.questID, hold.objective, entry.objectives)
            else
                points = QR.Locations:TurnIn(hold.questID)
            end
            steps[#steps + 1] = {
                key = key,
                questID = hold.questID,
                objective = hold.objective,
                points = points,
                label = hold.label,
                held = true,
                waiting = table.concat(behind, ", "),
            }
        end
    end
    table.sort(steps, function(a, b) return a.key < b.key end)
    return steps
end

-- Stops waiting for this step.
function Route:MoveOn(key)
    Holds()[key] = nil
    for i, step in ipairs(self.steps) do
        if step.key == key then
            table.remove(self.steps, i)
            break
        end
    end
    self:Save()
    self:Released()
end

-- Someone else's progress changed.
function Route:PartyChanged()
    if not QR.char or not next(Holds()) then return end
    self:Rebuild()
    self:Released()
end

function Route:Released()
    if #self.steps == 0 and QR.Nav:Active() then
        QR.Nav:Stop()
        QR:Print("route finished.")
    else
        QR.Nav:Update(true)
    end
    QR.UI:Refresh()
end

-- Brings the itinerary up to date with the quest log, keeping the order the player has.
function Route:Rebuild()
    local picked, order = QR.char.picked, QR.char.order
    local byKey, fresh = {}, {}
    for _, questID in ipairs(QR.Quests.order) do
        if picked[questID] then
            for _, step in ipairs(StepsFor(QR.Quests.log[questID])) do
                byKey[step.key] = step
                fresh[#fresh + 1] = step
            end
        end
    end
    Hold(order, byKey)
    for _, step in ipairs(Held()) do
        byKey[step.key] = step
        fresh[#fresh + 1] = step
    end
    -- Quests that left the log are forgotten. An empty log means it hasn't loaded yet.
    if #QR.Quests.order > 0 then
        for questID in pairs(picked) do
            if not QR.Quests.log[questID] then picked[questID] = nil end
        end
    end

    local steps, placed = {}, {}
    for _, key in ipairs(order) do
        if byKey[key] and not placed[key] then
            steps[#steps + 1] = byKey[key]
            placed[key] = true
        end
    end
    -- New steps go at the end, except that objectives go ahead of their quest's turn-in.
    for _, step in ipairs(fresh) do
        if not placed[step.key] then
            local at = #steps + 1
            if step.objective then
                for i, other in ipairs(steps) do
                    if other.questID == step.questID and not other.objective then
                        at = i
                        break
                    end
                end
            end
            table.insert(steps, at, step)
            placed[step.key] = true
        end
    end
    self.steps = steps
    self:Save()
end

function Route:Save()
    if #QR.Quests.order == 0 then return end
    local order = {}
    for i, step in ipairs(self.steps) do order[i] = step.key end
    QR.char.order = order
end

-- The closest of a step's places to `from`.
function Route:Nearest(step, from)
    local best, bestDistance
    for _, point in ipairs(step.points) do
        local distance = from and QR.Locations:Distance(from, point) or 0
        if not best or distance < bestDistance then
            best, bestDistance = point, distance
        end
    end
    return best, bestDistance or 0
end

local function Length(self, steps, start)
    local total, here = 0, start
    for _, step in ipairs(steps) do
        local point, distance = self:Nearest(step, here)
        if point then
            total = total + distance
            here = point
        end
    end
    return total
end

-- A quest can only be handed in after its objectives.
local function Valid(steps)
    local handedIn = {}
    for _, step in ipairs(steps) do
        if not step.objective then
            handedIn[step.questID] = true
        elseif handedIn[step.questID] then
            return false
        end
    end
    return true
end

-- Finds a short order: always go to the closest thing you're allowed to do next,
-- then keep moving single steps to better slots while that makes the trip shorter.
function Route:Optimize()
    local start = QR.Locations:Player()
    local left, unknown = {}, {}
    for _, step in ipairs(self.steps) do
        if #step.points > 0 then left[#left + 1] = step else unknown[#unknown + 1] = step end
    end

    local result, here = {}, start
    while #left > 0 do
        local waitingOn = {}
        for _, step in ipairs(left) do
            if step.objective then waitingOn[step.questID] = true end
        end
        local best, bestDistance, bestPoint
        for i, step in ipairs(left) do
            if step.objective or not waitingOn[step.questID] then
                local point, distance = self:Nearest(step, here)
                if not best or distance < bestDistance then
                    best, bestDistance, bestPoint = i, distance, point
                end
            end
        end
        result[#result + 1] = table.remove(left, best)
        here = bestPoint
    end

    local length = Length(self, result, start)
    for _ = 1, 4 do
        local improved = false
        for from = 1, #result do
            for to = 1, #result do
                if from ~= to then
                    local step = table.remove(result, from)
                    table.insert(result, to, step)
                    local newLength = Valid(result) and Length(self, result, start)
                    if newLength and newLength < length - 1 then
                        length, improved = newLength, true
                    else
                        table.remove(result, to)
                        table.insert(result, from, step)
                    end
                end
            end
        end
        if not improved then break end
    end

    for _, step in ipairs(unknown) do result[#result + 1] = step end
    self.steps = result
    self:Save()
    QR.Nav.sent = nil
    QR.Nav:Update(true)
    QR.UI:Refresh()
end

function Route:Pick(questID, on)
    QR.char.picked[questID] = on or nil
    self:Rebuild()
    QR.Nav:Update()
    QR.UI:Refresh()
end

function Route:Move(index, by)
    local target = index + by
    if not self.steps[index] or not self.steps[target] then return end
    self.steps[index], self.steps[target] = self.steps[target], self.steps[index]
    self:Save()
    QR.Nav:Update()
    QR.UI:Refresh()
end

function Route:MoveToTop(index)
    local step = self.steps[index]
    if not step then return end
    table.remove(self.steps, index)
    table.insert(self.steps, 1, step)
    self:Save()
    QR.Nav:Start()
    QR.UI:Refresh()
end

-- Puts the current step at the back of the line.
function Route:Skip()
    local first = self.steps[1]
    if first and first.held then return self:MoveOn(first.key) end
    if #self.steps < 2 then return end
    table.insert(self.steps, table.remove(self.steps, 1))
    self:Save()
    QR.Nav:Update()
    QR.UI:Refresh()
end
