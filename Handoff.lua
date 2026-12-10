-- Switching to a friend's route and back. When one arrives you're asked to save
-- your own first, and reminded to restore it once you've split up.
local _, QR = ...

local Handoff = {}
QR.Handoff = Handoff

local function Dialog(name, settings)
    settings.timeout = 0
    settings.whileDead = true
    settings.hideOnEscape = true
    StaticPopupDialogs[name] = settings
end

Dialog("QUESTROUTE_OFFER_SAVE", {
    text = "%s shared a route with you: %s\n\nSave your current route first, so you can restore it later?",
    button1 = "Save mine and switch",
    button2 = "Not now",
    button3 = "Switch without saving",
    OnAccept = function(_, plan) Handoff:Accept(plan, true) end,
    OnAlt = function(_, plan) Handoff:Accept(plan, false) end,
})

Dialog("QUESTROUTE_OFFER", {
    text = "%s shared a route with you: %s\n\nUse it now?",
    button1 = "Use it",
    button2 = "Not now",
    OnAccept = function(_, plan) Handoff:Accept(plan, false) end,
})

Dialog("QUESTROUTE_RESTORE", {
    text = "You've split up with %s.\n\nGo back to your own route?",
    button1 = "Restore my route",
    button2 = "Not yet",
    OnAccept = function() Handoff:Restore() end,
})

-- Asks what to do with a shared plan. Nothing changes without an answer.
function Handoff:Offer(plan)
    if InCombatLockdown() then
        self.waiting = plan -- no pop-ups in the middle of a fight
        return
    end
    self.waiting = nil
    local which = #QR.Route.steps > 0 and "QUESTROUTE_OFFER_SAVE" or "QUESTROUTE_OFFER"
    StaticPopup_Show(which, plan.from or "Someone", plan.name, plan)
end

function Handoff:Accept(plan, save)
    local mine
    if save and #QR.Route.steps > 0 then
        local steps = {}
        for i, step in ipairs(QR.Route.steps) do steps[i] = step.key end
        mine = { name = "My own route", steps = steps, navigating = QR.Nav:Active() and true or false }
    end
    if not QR.Plans:Load(plan) then return end
    -- If your own route is already set aside (this is a second shared one), keep
    -- that original rather than saving someone else's over it.
    local previous = QR.char.previous or mine
    if previous then
        previous.from = plan.from
        previous.reminded = nil
        QR.char.previous = previous
    end
    if mine then
        QR:Print("your own route is saved. Restore it any time from /qr plans.")
    end
    if plan.from then QR.Plans.received[plan.from] = nil end
    QR.Nav.sent = nil
    QR.Nav:Update(true)
    QR.UI:Refresh()
end

function Handoff:Restore()
    local previous = QR.char.previous
    if not previous then return end
    QR.char.previous = nil
    if QR.Plans:Load(previous) then
        if previous.navigating then QR.Nav:Start() else QR.Nav:Stop() end
    end
    QR.UI:Refresh()
end

function Handoff:Discard()
    QR.char.previous = nil
    QR.UI:Refresh()
end

-- Are we still grouped with whoever sent the route?
local function StillTogether(sender)
    if not IsInGroup() then return false end
    for _, member in ipairs(QR.Party:Members()) do
        -- A name that hasn't loaded yet could be theirs, so wait.
        if not member.name or member.name == sender or member.name == UNKNOWNOBJECT then return true end
    end
    return false
end

-- Reminds once after each switch.
function Handoff:Check()
    local previous = QR.char and QR.char.previous
    if not previous or previous.reminded or not previous.from or StillTogether(previous.from) then return end
    if InCombatLockdown() then return end -- checked again when the fight ends
    previous.reminded = true
    QR:Print("you've split up with " .. previous.from .. ". Your own route can be restored from /qr plans.")
    StaticPopup_Show("QUESTROUTE_RESTORE", previous.from)
end

local function CheckSoon()
    QR:Debounce("handoff", 3, function() Handoff:Check() end)
end

QR:On("GROUP_ROSTER_UPDATE", CheckSoon)
QR:On("PLAYER_LOGIN", function() C_Timer.After(15, function() Handoff:Check() end) end)
QR:On("PLAYER_REGEN_ENABLED", function()
    if Handoff.waiting then Handoff:Offer(Handoff.waiting) end
    CheckSoon()
end)
