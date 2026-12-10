-- Parchment and ink. Uses only artwork that ships with the game.
local _, QR = ...

local Theme = {}
QR.Theme = Theme

local PARCHMENT = "Interface\\ACHIEVEMENTFRAME\\UI-GuildAchievement-Parchment-Horizontal-Desaturated.png"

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

-- Paper background and a leather-brown edge for a window.
function Theme:Window(frame)
    frame:SetBackdrop({
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 32,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    frame:SetBackdropBorderColor(0.80, 0.62, 0.40)

    -- Light cream underneath. The paper art on top is kept faint: at full strength
    -- it darkens the page so much that the ink is hard to read.
    local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetPoint("TOPLEFT", 8, -8)
    base:SetPoint("BOTTOMRIGHT", -8, 8)
    base:SetColorTexture(0.95, 0.89, 0.74, 1)

    local paper = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    paper:SetPoint("TOPLEFT", 8, -8)
    paper:SetPoint("BOTTOMRIGHT", -8, 8)
    paper:SetTexture(PARCHMENT)
    paper:SetVertexColor(1, 0.95, 0.82, 0.25)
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
