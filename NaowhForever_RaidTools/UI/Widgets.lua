-- Widgets.lua: the Raids page's sizes and the few pieces it builds from Naowh Forever's own buttons, fields and lists (ns.RaidTools.UI).
local ns = _G.NaowhForever

local T = ns.THEME
local UI = ns.UI
local RT = ns.RaidTools

local BLACK = { r = 0, g = 0, b = 0 }
local CHOSEN_HEIGHT = 2
local BUTTON_WIDTH = 80

local W = {
    PAGE_WIDTH = 940, PAGE_HEIGHT = 604,
    PAD = 14, GAP = 6, BUTTON_HEIGHT = 24, LABEL_HEIGHT = 16,
    HEAD_SIZE = 20, TITLE_SIZE = 15, BODY_SIZE = 13, SMALL_SIZE = 11,
}
RT.UI = W

function W.Label(parent, size, colour)
    local fs = ns.Font(parent, size, nil, colour)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    return fs
end

function W.Button(parent, text, primary, onClick)
    local b = ns.Button(parent, text, BUTTON_WIDTH, W.BUTTON_HEIGHT, onClick)
    if primary then ns.PrimaryButton(b) end
    b.chosen = ns.Solid(b, "OVERLAY", T.accent, 1)
    b.chosen:SetPoint("BOTTOMLEFT")
    b.chosen:SetPoint("BOTTOMRIGHT")
    b.chosen:SetHeight(CHOSEN_HEIGHT)
    b.chosen:Hide()
    return b
end

function W.Choose(button, on)
    button.chosen:SetShown(on)
end

function W.Field(parent, width)
    local box = ns.NewEditBox(parent)
    box:SetSize(width, W.BUTTON_HEIGHT)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

function W.Row(frame)
    frame.back = ns.Solid(frame, "BACKGROUND", T.panel, 1)
    frame.back:SetAllPoints()
    frame.edge = ns.Border(frame, BLACK)
    return frame
end

function W.Mark(row, on)
    local fill, edge = on and T.grey or T.panel, on and T.accent or BLACK
    row.back:SetColorTexture(fill.r, fill.g, fill.b, 1)
    row.edge:SetColor(edge.r, edge.g, edge.b, 1)
end

function W.Scroll(parent, width)
    local scroll = UI.SlimScroll(parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    return scroll, content
end

function W.Clock(seconds)
    local s = math.abs(seconds)
    local text = ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60))
    if s % 1 > 0 then text = text .. ("%.1f"):format(s % 1):sub(2) end
    return text
end
