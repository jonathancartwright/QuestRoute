-- Party Quest Route: shared namespace, events, saved settings and slash command.
local ADDON, QR = ...

QR.handlers = {}

-- Several files listen to the same event, so handlers are kept in a list.
local events = CreateFrame("Frame")
function QR:On(event, handler)
    if not self.handlers[event] then
        self.handlers[event] = {}
        pcall(events.RegisterEvent, events, event)
    end
    table.insert(self.handlers[event], handler)
end

events:SetScript("OnEvent", function(_, event, ...)
    for _, handler in ipairs(QR.handlers[event] or {}) do
        local ok, err = pcall(handler, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

function QR:Print(message)
    print("|cff33ccffParty Quest Route:|r " .. message)
end

-- Runs fn once, `delay` seconds from now, however many times it was asked for meanwhile.
local waiting = {}
function QR:Debounce(key, delay, fn)
    if waiting[key] then return end
    waiting[key] = true
    C_Timer.After(delay, function()
        waiting[key] = nil
        fn()
    end)
end

QR:On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    QuestRouteDB = QuestRouteDB or {}
    QuestRouteCharDB = QuestRouteCharDB or {}
    QR.db = QuestRouteDB
    QR.char = QuestRouteCharDB
    QR.char.picked = QR.char.picked or {}   -- [questID] = true
    QR.char.order = QR.char.order or {}     -- step keys, in travel order
end)

QR:On("PLAYER_LOGIN", function()
    QR.Quests:Refresh()
    QR.Route:Rebuild()
    QR.Nav:Update(true)
    QR.Tracker:Refresh()
    QR.Party:Hello()
    QR:Print("type |cffffff00/qr|r to plan your route.")
end)

-- The quest log fires in bursts; read it once after each burst.
local function LogChanged()
    QR:Debounce("log", 0.4, function()
        QR.Quests:Refresh()
        QR.Route:Rebuild()
        QR.Nav:Update()
        QR.Party:Broadcast()
        QR.UI:Refresh()
    end)
end
QR:On("QUEST_LOG_UPDATE", LogChanged)
QR:On("QUEST_ACCEPTED", LogChanged)
QR:On("QUEST_REMOVED", LogChanged)
QR:On("QUEST_TURNED_IN", LogChanged)

-- The key binding in Bindings.xml. Players choose the key in the game's options.
BINDING_NAME_QUESTROUTE_TOGGLE = "Open or close Party Quest Route"
function QuestRoute_Toggle()
    QR.UI:Toggle()
end

-- Gives the window Ctrl+M, once. The game uses that to switch music off and on,
-- which we take over; a key you've given to anything else is left alone.
local function DefaultKey()
    if not QR.db or QR.db.keyOffered or InCombatLockdown() then return end
    if not (SetBinding and GetBindingKey and GetBindingAction) then return end
    QR.db.keyOffered = true
    if GetBindingKey("QUESTROUTE_TOGGLE") then return end
    local current = GetBindingAction("CTRL-M")
    if current and current ~= "" and current ~= "TOGGLEMUSIC" then
        QR:Print("Ctrl+M is already in use. Pick a key in Options > Keybindings > Party Quest Route.")
    elseif SetBinding("CTRL-M", "QUESTROUTE_TOGGLE") then
        local save = SaveBindings or AttemptToSaveBindings
        if save then save(GetCurrentBindingSet()) end
        QR:Print("press Ctrl+M to open. You can change the key in Options > Keybindings.")
    end
end
-- Wait a moment after login so the saved key bindings are in place.
QR:On("PLAYER_LOGIN", function() C_Timer.After(3, DefaultKey) end)
QR:On("PLAYER_REGEN_ENABLED", DefaultKey)

SLASH_QUESTROUTE1 = "/qr"
SLASH_QUESTROUTE2 = "/questroute"
SlashCmdList.QUESTROUTE = function(input)
    input = strtrim(input or ""):lower()
    if input == "stop" then
        QR.Nav:Stop()
    elseif input == "next" or input == "skip" then
        QR.Route:Skip()
    elseif input == "pause" then
        QR.Nav:Pause()
    elseif input == "resume" then
        QR.Nav:Resume()
    elseif input == "nearby" then
        QR.UI:Show("nearby")
    elseif input == "venture" then
        QR.Nav:SetVenture(true)
    elseif input == "paths" then
        QR.Nav:SetVenture(false)
    elseif input == "gather" then
        QR.UI:Show("gather")
    elseif input == "party" then
        QR.UI:Show("party")
    elseif input == "setup" or input == "settings" then
        QR.UI:Show("setup")
    elseif input == "plans" then
        QR.UI:Show("plans")
    elseif input == "minimap" then
        QR.MinimapButton:Toggle()
    elseif input == "arrow" then
        QR.Nav:SetArrowShown(QR.db.hideArrow)
        QR:Print(QR.db.hideArrow and "navigator hidden." or "navigator shown.")
    elseif input == "reset" then
        QR.db.window, QR.db.arrow, QR.db.tracker, QR.db.minimapAngle = nil, nil, nil, nil
        ReloadUI()
    else
        QR.UI:Toggle()
    end
end
