-- A small map beside the quest list: where your ticked quests are, and where
-- the quest under the mouse would take you. Scroll to zoom, drag to move, and
-- click a zone on a continent map to open it.
local _, QR = ...

local Preview = {}
QR.Preview = Preview

local WIDTH, HEIGHT = 340, 227 -- the shape of the game's zone maps
local CONTINENT = 2            -- Enum.UIMapType.Continent
local MAX_ZOOM = 8
local ZOOM_STEP = 1.3

function Preview:Create(parent, x, top)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -top)
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)
    self.frame = frame
    self.tiles, self.dots = {}, {}
    self.zoom, self.left, self.top = 1, 0, 0
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end

    -- The art sits on a canvas that is scaled and slid about inside the frame.
    self.canvas = CreateFrame("Frame", nil, frame)
    self.canvas:SetSize(WIDTH, HEIGHT)
    self.canvas:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)

    -- Dots sit on their own layer so the map art never covers them.
    self.overlay = CreateFrame("Frame", nil, frame)
    self.overlay:SetAllPoints()
    self.overlay:SetFrameLevel((frame:GetFrameLevel() or 1) + 5)

    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        local x, y = Preview:Cursor()
        Preview:Zoom(delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP, x, y)
    end)
    frame:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local x, y = Preview:Cursor()
        Preview.drag = { x = x, y = y, moved = 0 }
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        local drag = Preview.drag
        Preview.drag = nil
        if button == "RightButton" then
            Preview:Back()
        elseif drag and drag.moved < 4 then
            Preview:Open(Preview:Cursor())
        end
    end)
    frame:SetScript("OnHide", function() Preview.drag = nil end)
    frame:SetScript("OnUpdate", function()
        local drag = Preview.drag
        if not drag then return end
        local x, y = Preview:Cursor()
        local dx, dy = x - drag.x, y - drag.y
        if dx == 0 and dy == 0 then return end
        drag.x, drag.y, drag.moved = x, y, drag.moved + math.abs(dx) + math.abs(dy)
        Preview:Pan(dx, dy)
    end)

    self.title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    self.title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -70)
    QR.Theme:Text(self.title, QR.Theme.BRICK)
    self.detail = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    QR.Theme:Text(self.detail)
    self.detail:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -8)
    self.detail:SetWidth(WIDTH)
    self.detail:SetJustifyH("LEFT")
    self.detail:SetJustifyV("TOP")
end

---------------------------------------------------------------------------
-- Map art
---------------------------------------------------------------------------

local function Tile(index)
    local tile = Preview.tiles[index]
    if not tile then
        tile = Preview.canvas:CreateTexture(nil, "ARTWORK")
        Preview.tiles[index] = tile
    end
    return tile
end

-- Places one piece of art, given in the map's own pixels.
local function Place(index, file, x, y, width, height, right, bottom, scale, level)
    local tile = Tile(index)
    tile:SetTexture(file)
    tile:SetTexCoord(0, right, 0, bottom)
    tile:SetSize(width * scale, height * scale)
    tile:ClearAllPoints()
    tile:SetPoint("TOPLEFT", Preview.canvas, "TOPLEFT", x * scale, -y * scale)
    tile:SetDrawLayer("ARTWORK", level)
    tile:Show()
end

local function PowerOfTwo(size)
    local file = 16
    while file < size do file = file * 2 end
    return file
end

function Preview:DrawArt(map)
    if self.art == map then return end
    self.art = map
    local used = 0
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(map)
    local layer = layers and layers[1]
    if layer then
        local scale = WIDTH / layer.layerWidth
        local tw, th = layer.tileWidth, layer.tileHeight
        local columns = math.ceil(layer.layerWidth / tw)
        local rows = math.ceil(layer.layerHeight / th)
        local files = C_Map.GetMapArtLayerTextures(map, 1) or {}
        for row = 1, rows do
            for column = 1, columns do
                local file = files[(row - 1) * columns + column]
                if file then
                    local x, y = (column - 1) * tw, (row - 1) * th
                    local w = math.min(tw, layer.layerWidth - x)
                    local h = math.min(th, layer.layerHeight - y)
                    used = used + 1
                    Place(used, file, x, y, w, h, w / tw, h / th, scale, 0)
                end
            end
        end
        -- The parts you've explored are separate pieces laid over the blank map.
        local explored = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures(map)
        for _, area in ipairs(explored or {}) do
            local wide = math.ceil(area.textureWidth / tw)
            local tall = math.ceil(area.textureHeight / th)
            for row = 1, tall do
                local h = row < tall and th or (area.textureHeight % th)
                if h == 0 then h = th end
                local fileHeight = row < tall and th or PowerOfTwo(h)
                for column = 1, wide do
                    local w = column < wide and tw or (area.textureWidth % tw)
                    if w == 0 then w = tw end
                    local fileWidth = column < wide and tw or PowerOfTwo(w)
                    local file = area.fileDataIDs[(row - 1) * wide + column]
                    if file then
                        used = used + 1
                        Place(used, file, area.offsetX + (column - 1) * tw, area.offsetY + (row - 1) * th,
                            w, h, w / fileWidth, h / fileHeight, scale, 1)
                    end
                end
            end
        end
    end
    for i = used + 1, #self.tiles do self.tiles[i]:Hide() end
end

---------------------------------------------------------------------------
-- Dots
---------------------------------------------------------------------------

-- Where a point falls on `map`, as fractions; nil if it's off that map.
local function On(map, point)
    if point.map == map then return point.x, point.y end
    local _, position = C_Map.GetMapPosFromWorldPos(point.continent, CreateVector2D(point.wx, point.wy), map)
    if not position then return nil end
    local x, y = position:GetXY()
    if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

local function Dot(index)
    local dot = Preview.dots[index]
    if not dot then
        dot = CreateFrame("Frame", nil, Preview.overlay)
        dot.circle = dot:CreateTexture(nil, "ARTWORK")
        dot.circle:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        dot.circle:SetAllPoints()
        dot.number = dot:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        dot.number:SetPoint("CENTER")
        dot.number:SetTextColor(0, 0, 0)
        Preview.dots[index] = dot
    end
    return dot
end

local used = 0
local function AddDot(map, point, size, r, g, b, number)
    local x, y = On(map, point)
    if not x then return end
    used = used + 1
    local dot = Dot(used)
    dot:SetSize(size, size)
    dot:ClearAllPoints()
    dot.mapX, dot.mapY = x, y
    dot.circle:SetVertexColor(r, g, b)
    dot.number:SetText(number or "")
    dot:Show()
end

local function Continent(map)
    for _ = 1, 6 do
        local info = map and C_Map.GetMapInfo(map)
        if not info then return nil end
        if info.mapType == CONTINENT then return map end
        map = info.parentMapID
    end
end

---------------------------------------------------------------------------
-- Zoom and pan. `left` and `top` are how far the view has moved into the
-- zoomed map, in screen units.
---------------------------------------------------------------------------

-- The pointer, measured from the map's top left corner.
function Preview:Cursor()
    local x, y = GetCursorPosition()
    local scale = self.frame:GetEffectiveScale()
    return x / scale - (self.frame:GetLeft() or 0), (self.frame:GetTop() or 0) - y / scale
end

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- Moves the art and dots to match the current zoom and position.
function Preview:Apply()
    self.left = Clamp(self.left, 0, WIDTH * (self.zoom - 1))
    self.top = Clamp(self.top, 0, HEIGHT * (self.zoom - 1))
    self.canvas:SetScale(self.zoom)
    self.canvas:ClearAllPoints()
    self.canvas:SetPoint("TOPLEFT", self.frame, "TOPLEFT", -self.left / self.zoom, self.top / self.zoom)
    for _, dot in ipairs(self.dots) do
        if dot.mapX then
            local x = dot.mapX * WIDTH * self.zoom - self.left
            local y = dot.mapY * HEIGHT * self.zoom - self.top
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", self.overlay, "TOPLEFT", x, -y)
            -- Hidden once off the edge, in case the game doesn't clip it.
            dot:SetShown(dot.used and x >= 0 and x <= WIDTH and y >= 0 and y <= HEIGHT)
        end
    end
end

-- Zooms by `factor`, keeping the spot at (x, y) under the pointer.
function Preview:Zoom(factor, x, y)
    local zoom = Clamp(self.zoom * factor, 1, MAX_ZOOM)
    local change = zoom / self.zoom
    x, y = x or WIDTH / 2, y or HEIGHT / 2
    self.left = (self.left + x) * change - x
    self.top = (self.top + y) * change - y
    self.zoom = zoom
    self:Apply()
end

-- The map follows the pointer: dragging right shows what's to the left.
function Preview:Pan(dx, dy)
    self.left, self.top = self.left - dx, self.top - dy
    self:Apply()
end

-- Frames the dots that matter, so a continent map starts out close enough to read.
function Preview:Fit(dots)
    self.zoom, self.left, self.top = 1, 0, 0
    if #dots == 0 then return end
    local x1, y1, x2, y2 = 1, 1, 0, 0
    for _, dot in ipairs(dots) do
        x1, y1 = math.min(x1, dot.mapX), math.min(y1, dot.mapY)
        x2, y2 = math.max(x2, dot.mapX), math.max(y2, dot.mapY)
    end
    local span = math.max(x2 - x1, y2 - y1, 0.01)
    self.zoom = Clamp(0.7 / span, 1, 4)
    self.left = (x1 + x2) / 2 * WIDTH * self.zoom - WIDTH / 2
    self.top = (y1 + y2) / 2 * HEIGHT * self.zoom - HEIGHT / 2
end

-- Clicking a zone on a continent map opens that zone's own, detailed map.
function Preview:Open(x, y)
    if not self.shown or Continent(self.shown) ~= self.shown or not C_Map.GetMapInfoAtPosition then return end
    local info = C_Map.GetMapInfoAtPosition(self.shown,
        (self.left + x) / (WIDTH * self.zoom), (self.top + y) / (HEIGHT * self.zoom))
    if info and info.mapID and info.mapID ~= self.shown then
        self.opened = info.mapID
        self:Draw()
    end
end

function Preview:Back()
    if self.opened then
        self.opened = nil
    else
        self.view = nil -- reframe
    end
    self:Draw()
end

---------------------------------------------------------------------------
-- What to show
---------------------------------------------------------------------------

-- The quest to highlight; nil shows just your zone and ticked quests.
function Preview:Focus(questID)
    if questID ~= self.questID then self.opened = nil end
    self.questID = questID
    self:Draw()
end

function Preview:Draw()
    if not self.frame then return end
    local me = QR.Locations:Player()
    local quest = self.questID and QR.Areas:Quest(self.questID, me)
    local map = quest and quest.home or (me and me.map)
    if not map then
        self.title:SetText("Map")
        self.detail:SetText("No map for this spot.")
        return
    end
    -- A quest that leaves the zone is shown on the continent, so the trip is visible.
    if quest and #quest.away > 0 then map = Continent(map) or map end
    map = self.opened or map
    self.shown = map
    self:DrawArt(map)
    self.title:SetText(QR.Areas:Name(map))

    used = 0
    local important = {}
    for _, step in ipairs(QR.Route.steps) do
        if not quest or step.questID ~= quest.id then
            local point = QR.Route:Nearest(step, me)
            if point then AddDot(map, point, 8, 1, 0.82, 0) end
        end
    end
    local lines = {}
    if quest then
        for number, step in ipairs(quest.steps) do
            local before = used
            if step.away then
                AddDot(map, step.point, 16, 1, 0.5, 0.1, number)
            else
                AddDot(map, step.point, 16, 0.3, 1, 0.3, number)
            end
            if used > before then important[#important + 1] = self.dots[used] end
            lines[#lines + 1] = number .. ". " .. step.label .. " - "
                .. (step.away and QR.Theme.orange or QR.Theme.green) .. QR.Areas:Name(step.point.map) .. "|r"
        end
        table.insert(lines, 1, QR.Theme.brick .. quest.quest.title .. "|r")
        if #quest.steps == 0 then lines[#lines + 1] = "No location is known for this quest." end
    else
        lines[1] = "Point at a quest to see where it takes you."
        lines[2] = "Yellow dots are your ticked quests, the blue dot is you."
        lines[3] = "Scroll to zoom, drag to move."
    end
    if me then AddDot(map, me, 10, 0.2, 0.7, 1) end
    for i, dot in ipairs(self.dots) do
        dot.used = i <= used
        if not dot.used then dot:Hide() end
    end
    -- A new view is framed once; after that your zoom and position are left alone.
    local view = map .. ":" .. (quest and quest.id or 0)
    if view ~= self.view then
        self.view = view
        local continent = Continent(map) == map
        self:Fit(continent and important or {})
    end
    self:Apply()
    if Continent(map) == map then
        table.insert(lines, 1, "Scroll to zoom, drag to move, click a zone to open it.")
    elseif self.opened then
        table.insert(lines, 1, "Right-click the map to go back.")
    end
    self.detail:SetText(table.concat(lines, "\n"))
end
