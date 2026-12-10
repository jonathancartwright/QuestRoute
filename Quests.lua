-- The player's quest log as plain tables.
local _, QR = ...

local Quests = { log = {}, order = {} }
QR.Quests = Quests

local function ReadObjectives(questID)
    local result = {}
    for index, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
        local have, need = objective.numFulfilled, objective.numRequired
        if not need or need <= 0 then
            have, need = objective.finished and 1 or 0, 1
        end
        result[index] = {
            text = objective.text or "",
            type = objective.type,
            finished = objective.finished and true or false,
            have = have or 0,
            need = need,
        }
    end
    return result
end

local function ReadEntry(index)
    if C_QuestLog.GetInfo then
        local info = C_QuestLog.GetInfo(index)
        if not info or info.isHeader or info.isHidden then return nil end
        local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(info.questID)
        if complete == nil then complete = info.isComplete end
        return info.questID, info.title, info.level, complete and true or false
    end
    local title, level, _, isHeader, _, complete, _, questID = GetQuestLogTitle(index)
    if isHeader then return nil end
    return questID, title, level, complete == 1 or complete == true
end

function Quests:Refresh()
    local log, order = {}, {}
    local count = (C_QuestLog.GetNumQuestLogEntries or GetNumQuestLogEntries)()
    for index = 1, count or 0 do
        local questID, title, level, complete = ReadEntry(index)
        if questID and questID > 0 and not log[questID] then
            log[questID] = {
                id = questID,
                index = index,
                title = title or ("Quest " .. questID),
                level = level or 0,
                complete = complete,
                objectives = ReadObjectives(questID),
            }
            order[#order + 1] = questID
        end
    end
    self.log, self.order = log, order
end

function Quests:Title(questID)
    local entry = self.log[questID]
    if entry then return entry.title end
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)
    return title or QR.Locations:QuestName(questID) or ("Quest " .. questID)
end

-- "Thunder Ale: 4/7" -> "Thunder Ale". The count is shown separately.
function Quests:ObjectiveName(questID, index)
    local entry = self.log[questID]
    local objective = entry and entry.objectives[index]
    local text = objective and objective.text
    if not text or text == "" then
        local list = C_QuestLog.GetQuestObjectives(questID)
        text = list and list[index] and list[index].text
    end
    if not text or text == "" then return "Objective " .. index end
    text = text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*", " ")
    text = strtrim(text):gsub("%s+slain$", "")
    return text ~= "" and text or ("Objective " .. index)
end

function Quests:Share(questID)
    local entry = self.log[questID]
    if not entry then return end
    if not IsInGroup() then
        QR:Print("you're not in a group.")
    elseif InCombatLockdown() then
        QR:Print("can't share quests during combat.")
    elseif C_QuestLog.IsPushableQuest and not C_QuestLog.IsPushableQuest(questID) then
        QR:Print("the game doesn't allow sharing " .. entry.title .. ".")
    else
        local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(questID) or entry.index
        if SelectQuestLogEntry then SelectQuestLogEntry(index) end
        QuestLogPushQuest(index)
        QR:Print("shared " .. entry.title .. " with your party.")
    end
end

function Quests:CanShare(questID)
    if not self.log[questID] then return false end
    if not C_QuestLog.IsPushableQuest then return true end
    return C_QuestLog.IsPushableQuest(questID) and true or false
end
