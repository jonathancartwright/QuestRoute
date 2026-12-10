-- A small map beside the quest list: where your ticked quests are, and where
-- the quest under the mouse would take you.
local _, QR = ...

local Preview = {}
QR.Preview = Preview

local WIDTH, HEIGHT = 340, 227 -- the shape of the game's zone maps
local CONTINENT = 2            -- Enum.UIMapType.Continent

function Preview:Create(parent, x, top)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -top)
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)
    self.frame = frame
    self.tiles, self.dots = {}, {}

    -- Dots sit on their own layer so the map art never covers them.
    self.overlay = CreateFrame("Frame", nil, frame)
    self.overlay:SetAllPoints()
    self.overlay:SetFrameLevel((frame:GetFrameLevel() or 1) + 5)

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
        tile = Preview.frame:CreateTexture(nil, "ARTWORK")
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
    tile:SetPoint("TOPLEFT", Preview.frame, "TOPLEFT", x * scale, -y * scale)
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
    dot:SetPoint("CENTER", Preview.overlay, "TOPLEFT", x * WIDTH, -y * HEIGHT)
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
-- What to show
---------------------------------------------------------------------------

-- The quest to highlight; nil shows just your zone and ticked quests.
function Preview:Focus(questID)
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
    self:DrawArt(map)
    self.title:SetText(QR.Areas:Name(map))

    used = 0
    for _, step in ipairs(QR.Route.steps) do
        if not quest or step.questID ~= quest.id then
            local point = QR.Route:Nearest(step, me)
            if point then AddDot(map, point, 8, 1, 0.82, 0) end
        end
    end
    local lines = {}
    if quest then
        for number, step in ipairs(quest.steps) do
            if step.away then
                AddDot(map, step.point, 16, 1, 0.5, 0.1, number)
            else
                AddDot(map, step.point, 16, 0.3, 1, 0.3, number)
            end
            lines[#lines + 1] = number .. ". " .. step.label .. " - "
                .. (step.away and QR.Theme.orange or QR.Theme.green) .. QR.Areas:Name(step.point.map) .. "|r"
        end
        table.insert(lines, 1, QR.Theme.brick .. quest.quest.title .. "|r")
        if #quest.steps == 0 then lines[#lines + 1] = "No location is known for this quest." end
    else
        lines[1] = "Point at a quest to see where it takes you."
        lines[2] = "Yellow dots are your ticked quests, the blue dot is you."
    end
    if me then AddDot(map, me, 10, 0.2, 0.7, 1) end
    for i = used + 1, #self.dots do self.dots[i]:Hide() end
    self.detail:SetText(table.concat(lines, "\n"))
end
