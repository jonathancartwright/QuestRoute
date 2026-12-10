-- The addons Party Quest Route works with, and whether each is ready.
local _, QR = ...

local Setup = {}
QR.Setup = Setup

Setup.ADDONS = {
    { folder = "QuestieDB", name = "QuestieDB", required = true,
      gives = "Where quest monsters, items and turn-ins are.",
      without = "Most quest steps will have no location." },
    { folder = "ShortestPathForever", name = "Shortest Path Forever",
      gives = "The travel path: roads, flights and boats.",
      without = "You still get the arrow, in a straight line." },
    { folder = "OpenMap", name = "OpenMap",
      gives = "Your route drawn on the seamless world map.",
      without = "The route is drawn on the game's own map." },
    { folder = "GatherMate2", name = "GatherMate2",
      gives = "Herb, ore and other node locations for the Gather tab.",
      without = "The Gather tab doesn't work." },
    { folder = "QuestonForever", name = "Queston Forever",
      gives = "Quest counts from friends who use Queston.",
      without = "Counts still come from friends who use Party Quest Route." },
}

-- "on", "off" (installed but not ticked), "missing", or "failed" (ticked but didn't load).
function Setup:Status(folder)
    if C_AddOns.IsAddOnLoaded(folder) then return "on" end
    local name, _, _, _, reason = C_AddOns.GetAddOnInfo(folder)
    if not name or reason == "MISSING" then return "missing" end
    if C_AddOns.GetAddOnEnableState(folder, UnitName("player")) == 0 then return "off" end
    return "failed", reason
end

-- Ticks the addon for this character. It loads after a reload.
function Setup:Enable(folder)
    C_AddOns.EnableAddOn(folder, UnitName("player"))
    self.needsReload = true
    QR.UI:Refresh()
end

QR:On("PLAYER_LOGIN", function()
    for _, addon in ipairs(Setup.ADDONS) do
        if addon.required and Setup:Status(addon.folder) ~= "on" then
            QR:Print(addon.name .. " isn't running. " .. addon.without .. " Type /qr setup.")
        end
    end
end)
