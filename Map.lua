-- The itinerary drawn on the world map: numbered stops joined by a line.
-- Works on OpenMap's seamless map and on the game's own.
local _, QR = ...

local Map = { pins = {}, lines = {} }
QR.Map = Map

local PIN = 20
local MAX_PINS = 30

local function Enabled()
    return QR.db and not QR.db.hideMapRoute
end

local function OpenMap()
    local api = _G.OpenMapAPI
    if api and api.CanvasFromWorldPos and api.IsStitched and api.IsStitched() then return api end
end

-- Where a point falls on the map now showing, as fractions of its canvas.
local function OnCanvas(point, openMap)
    if openMap then
        return openMap.CanvasFromWorldPos(point.continent, point.wx, point.wy)
    end
    local shown = WorldMapFrame:GetMapID()
    if not shown then return nil end
    if shown == point.map then return point.x, point.y end
    local _, position = C_Map.GetMapPosFromWorldPos(point.continent, CreateVector2D(point.wx, point.wy), shown)
    if not position then return nil end
    local x, y = position:GetXY()
    if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

local function Pin(index)
    local pin = Map.pins[index]
    if pin then return pin end
    pin = CreateFrame("Frame", nil, Map.overlay)
    pin:SetSize(PIN, PIN)
    pin.circle = pin:CreateTexture(nil, "ARTWORK")
    pin.circle:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    pin.circle:SetAllPoints()
    pin.number = pin:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pin.number:SetPoint("CENTER")
    pin.number:SetTextColor(0, 0, 0)
    pin:EnableMouse(true)
    pin:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.title or "")
        if self.quest then GameTooltip:AddLine(self.quest, 1, 1, 1) end
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Map.pins[index] = pin
    return pin
end

local function Line(index)
    local line = Map.lines[index]
    if not line then
        line = Map.overlay:CreateLine(nil, "ARTWORK")
        line:SetColorTexture(0.2, 0.8, 1, 0.8)
        Map.lines[index] = line
    end
    return line
end

function Map:Draw()
    local overlay = self.overlay
    if not overlay then return end
    local pins, lines = 0, 0
    if Enabled() then
        local openMap = OpenMap()
        local art = openMap and openMap.ArtTopLevel and openMap.ArtTopLevel()
        overlay:SetFrameLevel(math.min(9000, math.max(2200, (art or 0) + 10)))
        local width, height = overlay:GetWidth(), overlay:GetHeight()
        local scale = WorldMapFrame.GetCanvasScale and WorldMapFrame:GetCanvasScale() or 1
        if not scale or scale <= 0 then scale = 1 end

        local previous
        local me = QR.Locations:Player()
        if me and (QR.Nav:Active() or QR.Gather:Active()) then
            local x, y = OnCanvas(me, openMap)
            if x then previous = { x = x * width, y = y * height } end
        end

        for number, stop in ipairs(QR.Nav:Stops()) do
            if number > MAX_PINS then break end
            local point = stop.point
            if number == 1 and QR.Nav.target then point = QR.Nav.target.point end
            local x, y = OnCanvas(point, openMap)
            if x then
                local here = { x = x * width, y = y * height }
                if previous then
                    lines = lines + 1
                    local line = Line(lines)
                    line:SetThickness(3 / scale)
                    line:SetStartPoint("TOPLEFT", overlay, previous.x, -previous.y)
                    line:SetEndPoint("TOPLEFT", overlay, here.x, -here.y)
                    line:Show()
                end
                pins = pins + 1
                local pin = Pin(pins)
                -- Pins keep the same size on screen at any zoom; offsets are in the pin's own scale.
                pin:SetScale(1 / scale)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", overlay, "TOPLEFT", here.x * scale, -here.y * scale)
                if number == 1 then
                    pin.circle:SetVertexColor(0.3, 1, 0.3)
                else
                    pin.circle:SetVertexColor(1, 0.82, 0)
                end
                pin.number:SetText(number)
                pin.title = number .. ". " .. stop.step.label
                pin.quest = stop.step.questID and QR.Quests:Title(stop.step.questID)
                pin:Show()
                previous = here
            else
                previous = nil
            end
        end
    end
    for i = pins + 1, #self.pins do self.pins[i]:Hide() end
    for i = lines + 1, #self.lines do self.lines[i]:Hide() end
end

local function Attach()
    if Map.overlay or not WorldMapFrame or not WorldMapFrame.GetCanvas then return end
    local canvas = WorldMapFrame:GetCanvas()
    local overlay = CreateFrame("Frame", nil, canvas)
    overlay:SetAllPoints(canvas)
    Map.overlay = overlay
    -- OnUpdate only runs while the map is open; it follows panning and zooming.
    local elapsed = 1
    overlay:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.1 then return end
        elapsed = 0
        Map:Draw()
    end)
end

local function RegisterToggle()
    local api = _G.OpenMapAPI
    if not api or not api.RegisterMenuToggle then return end
    api.RegisterMenuToggle("QuestRoute", {
        id = "route",
        label = "Quest route",
        icon = QR.Theme.ICON,
        get = Enabled,
        set = function(on)
            QR.db.hideMapRoute = not on or nil
            Map:Draw()
        end,
    })
end

QR:On("PLAYER_LOGIN", function()
    Attach()
    RegisterToggle()
end)
QR:On("ADDON_LOADED", function(name)
    if name == "Blizzard_WorldMap" then Attach() end
end)
