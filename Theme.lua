-- Torn parchment and ink. The paper and icon in Art\ were generated for this addon.
local _, QR = ...

local Theme = {}
QR.Theme = Theme

Theme.INK = { 0.07, 0.03, 0.00 }
Theme.BRICK = { 0.42, 0.10, 0.02 }

-- Colour codes that stay readable on paper.
Theme.brick = "|cff6b1a05"
Theme.green = "|cff0f4d05"
Theme.red = "|cff8a0000"
Theme.orange = "|cff7a3000"
Theme.grey = "|cff3d2f1c"

function Theme:Text(fontString, color)
    color = color or self.INK
    fontString:SetTextColor(color[1], color[2], color[3])
    fontString:SetShadowOffset(0, 0)
end

local ART = "Interface\\AddOns\\PartyQuestRoute\\Art\\"
Theme.ICON = ART .. "Icon"
Theme.LOGO = ART .. "Logo" -- larger, for headings
Theme.PIN = ART .. "Pin" -- round, for the minimap button

-- A torn sheet of old paper behind a window. It reaches a little past the frame
-- so the ragged edges don't run under the buttons and lists.
function Theme:Window(frame)
    local paper = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    paper:SetTexture(ART .. "Paper")
    paper:SetPoint("TOPLEFT", -28, 24)
    paper:SetPoint("BOTTOMRIGHT", 28, -24)
end

-- A smaller torn scrap, for a panel whose height changes. The top and bottom
-- keep their shape and only the middle stretches.
function Theme:Scrap(frame)
    local OUT, CAP, CUT = 18, 34, 0.12
    local function Piece(from, to)
        local piece = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        piece:SetTexture(ART .. "Scrap")
        piece:SetTexCoord(0, 1, from, to)
        return piece
    end
    local top = Piece(0, CUT)
    top:SetPoint("TOPLEFT", -OUT, OUT)
    top:SetPoint("TOPRIGHT", OUT, OUT)
    top:SetHeight(CAP)
    local bottom = Piece(1 - CUT, 1)
    bottom:SetPoint("BOTTOMLEFT", -OUT, -OUT)
    bottom:SetPoint("BOTTOMRIGHT", OUT, -OUT)
    bottom:SetHeight(CAP)
    local middle = Piece(CUT, 1 - CUT)
    middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
    middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
end

-- A thin ruled line, as under a heading in a journal.
function Theme:Rule(frame, x, y, width)
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(0.38, 0.26, 0.14, 0.55)
    rule:SetSize(width, 1)
    rule:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
end

-- A wash of ink under the pointer.
function Theme:Hover(button)
    local wash = button:CreateTexture(nil, "HIGHLIGHT")
    wash:SetAllPoints()
    wash:SetColorTexture(0.20, 0.12, 0.05, 0.12)
end
