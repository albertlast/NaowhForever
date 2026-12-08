-- TargetRow.lua: a battleground row that targets a player by name when clicked, its macro set only out of combat (P.TargetRow).
local ns = _G.NaowhForever

local T = ns.THEME
local P = ns.PvP
local St = P.Style

local TEXT_SIZE, TEXT_INSET = 11, 4
local TARGET_MACRO = "/targetexact %s"
local FIRST_NAME = "^[^%s%-]+"
local TEXT_CLICK = ns.L("Click to target them.")
local TEXT_STALE = ns.L("Leave combat to target them: until then a click targets the one shown before.")

local TargetRow = { FIRST_NAME = FIRST_NAME }
P.TargetRow = TargetRow

function TargetRow.New(parent, w, h, withIcon)
    local row = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    row:SetSize(w, h)
    row:RegisterForClicks("AnyUp", "AnyDown")
    row:SetAttribute("type1", "macro")
    ns.Solid(row, "BACKGROUND", T.bg, St.HUD_CARD_ALPHA):SetAllPoints()
    ns.Border(row, St.BORDER_RGB)
    row.text = ns.Font(row, TEXT_SIZE, St.OUTLINE)
    if withIcon then
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("TOPLEFT", St.BORDER, -St.BORDER)
        row.icon:SetPoint("BOTTOMLEFT", St.BORDER, St.BORDER)
        row.icon:SetWidth(h - 2 * St.BORDER)
        row.icon:SetTexCoord(St.ICON_CROP, St.ICON_CROP_HIGH, St.ICON_CROP, St.ICON_CROP_HIGH)
        row.text:SetPoint("LEFT", row.icon, "RIGHT", TEXT_INSET, 0)
    else
        row.text:SetPoint("LEFT", TEXT_INSET, 0)
    end
    row.text:SetPoint("RIGHT", -TEXT_INSET, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    return row
end

function TargetRow.Paint(row, text, color, name, stale)
    local c = stale and T.muted or color or T.fg
    row.text:SetText(text)
    row.text:SetTextColor(c.r, c.g, c.b, 1)
    if name then
        ns.Tooltip(row, name, stale and TEXT_STALE or TEXT_CLICK)
    else
        ns.Tooltip(row, nil, nil)
    end
end

function TargetRow.Aim(row, name)
    row:SetAttribute("macrotext1", name and TARGET_MACRO:format(name:match(FIRST_NAME)) or nil)
end
