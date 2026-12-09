-- Markers.lua: the marker bar: each symbol marks your target with a left-click and places its world marker with a right-click; Ready Check and Pull sit at the end.
local ns = _G.NaowhForever

local T = ns.THEME
local UI = ns.UI
local Parts = ns.Shared.Parts
local RT = ns.RaidTools
local S = RT.Settings

local SHEET = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local CLEAR = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local WORLD = { 5, 6, 3, 2, 7, 1, 4, 8 }
local TIP_MARKER = "Left-click: mark your target\nRight-click: place the world marker\n"
    .. "Shift-left-click: clear your target's marker\nShift-right-click: clear this world marker"
local TIP_CLEAR = "Left-click: clear your target's marker\nRight-click: clear every world marker"
local TIP_READY = "Click to start a ready check"
local TIP_PULL = "Click to start the pull timer"
local TEXT_CLEAR, TEXT_READY, TEXT_PULL = "Clear Markers", "Ready Check", "Pull Timer"
local TEXT_RC, TEXT_PULL_SHORT = "RC", "Pull"
local TEXT_LEAD_ONLY = "Only the raid leader or an assistant can start the pull timer."
local TEXT_MOVER = "Marker Bar"
local TIP_LINE = "%s\n%s"
local SHOW, HIDE = "show", "hide"
local DRIVERS = { raid = "[group:raid] show; hide", group = "[group] show; hide", always = SHOW }
local PAD, DIVIDER_GAP = 4, 6
local UTILITY_WIDTH = 1.5
local REST_ALPHA, NO_LEAD_ALPHA = 0.8, 0.35
local LINE_HEIGHT = 2
local DIVIDER_ALPHA, HOVER_ALPHA = 0.15, 0.25
local TEXT_SIZE = 11
local WORLD_REPAINT = 0.5

local bar, back, divider
local symbols, utilities = {}, {}
local unlocked = false
local events

local Markers = {
    SHOW = { { raid = "In a Raid", group = "In a Group", always = "Always" }, { "raid", "group", "always" } },
}
RT.Markers = Markers

local function Allowed()
    return not IsInRaid() or RT.CanLead()
end

local function RestAlpha()
    return Allowed() and REST_ALPHA or NO_LEAD_ALPHA
end

local function OnEnter(self)
    if Allowed() then self.icon:SetAlpha(1) end
    UI.ShowWidgetTooltip(self, TIP_LINE:format(ns.Color("accent", self.title), self.tip))
end

local function OnLeave(self)
    self.icon:SetAlpha(RestAlpha())
    UI.HideWidgetTooltip()
end

local function Symbol(index)
    local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyDown")
    b:SetAttribute("useOnKeyDown", true)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetAttribute("type1", "raidtarget")
    b:SetAttribute("shift-type1", "raidtarget")
    b:SetAttribute("shift-action1", "clear")
    b:SetAttribute("type2", "worldmarker")
    b:SetAttribute("shift-type2", "worldmarker")
    b:SetAttribute("shift-action2", "clear")
    if index then
        b.icon:SetTexture(SHEET)
        SetRaidTargetIconTexture(b.icon, index)
        b:SetAttribute("marker1", index)
        b:SetAttribute("action1", "toggle")
        b:SetAttribute("marker2", WORLD[index])
        b:SetAttribute("action2", "set")
        b:SetAttribute("shift-marker2", WORLD[index])
        b.world, b.title, b.tip = WORLD[index], NAMES[index], TIP_MARKER
        b.line = CreateFrame("Frame", nil, b)
        b.line:SetAllPoints()
        b.line:SetAlpha(0)
        local line = ns.Solid(b.line, "OVERLAY", T.accent, 1)
        line:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 1, -1)
        line:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", -1, -1)
        line:SetHeight(LINE_HEIGHT)
    else
        b.icon:SetTexture(CLEAR)
        b:SetAttribute("action1", "clear")
        b:SetAttribute("action2", "clear")
        b.title, b.tip = TEXT_CLEAR, TIP_CLEAR
    end
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    return b
end

local function Pull()
    if IsInRaid() and not RT.CanLead() then return RT.Print(TEXT_LEAD_ONLY) end
    C_PartyInfo.DoCountdown(S.Get("markerBarPull"))
end

local function Utility(label, title, tip, onClick)
    local b = CreateFrame("Button", nil, bar)
    b:RegisterForClicks("AnyUp")
    ns.Solid(b, "BACKGROUND", T.grey, 1):SetAllPoints()
    b.icon = ns.Font(b, TEXT_SIZE)
    b.icon:SetPoint("CENTER")
    b.icon:SetText(label)
    ns.Solid(b, "HIGHLIGHT", T.accent, HOVER_ALPHA):SetAllPoints()
    b.title, b.tip = title, tip
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    return b
end

local function Paint()
    if not bar then return end
    local alpha = RestAlpha()
    for _, b in ipairs(symbols) do
        b.icon:SetAlpha(alpha)
        if b.world then
            local down = IsRaidMarkerActive(b.world)
            b.icon:SetDesaturation(C_CurveUtil.EvaluateColorValueFromBoolean(down, 1, 0))
            b.line:SetAlphaFromBoolean(down, 1, 0)
        end
    end
    for _, b in ipairs(utilities) do b.icon:SetAlpha(alpha) end
end

local function SavePosition(pos)
    S.Set("markerBarPos", pos)
end

local function Build()
    bar = CreateFrame("Frame", nil, UIParent)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    back = Parts.HudBackdrop(bar)
    for i = 1, #NAMES do symbols[i] = Symbol(i) end
    symbols[#NAMES + 1] = Symbol(nil)
    divider = ns.Solid(bar, "ARTWORK", T.fg, DIVIDER_ALPHA)
    divider:SetWidth(1)
    utilities[1] = Utility(TEXT_RC, TEXT_READY, TIP_READY, function() DoReadyCheck() end)
    utilities[2] = Utility(TEXT_PULL_SHORT, TEXT_PULL, TIP_PULL, Pull)
    for _, b in ipairs(symbols) do
        b:SetScript("PostClick", function()
            Paint()
            C_Timer.After(WORLD_REPAINT, Paint)
        end)
    end
    bar.mover = UI.AttachMover(bar, TEXT_MOVER, SavePosition, RT.MARKERS_PAGE, RT.MARKERS_PAGE .. ":markerBar")
end

local function Layout()
    local size, spacing, buttons = S.Get("markerBarSize"), S.Get("markerBarSpacing"), S.Get("markerBarButtons")
    local step, wide = size + spacing, size * UTILITY_WIDTH
    for i, b in ipairs(symbols) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (i - 1) * step, 0)
    end
    local width = #symbols * step - spacing
    divider:SetShown(buttons)
    divider:ClearAllPoints()
    divider:SetPoint("TOPLEFT", width + DIVIDER_GAP, -PAD)
    divider:SetHeight(size - PAD * 2)
    for i, b in ipairs(utilities) do
        b:SetSize(wide, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", width + DIVIDER_GAP * 2 + (i - 1) * (wide + spacing), 0)
        b:SetShown(buttons)
    end
    if buttons then width = width + DIVIDER_GAP * 2 + #utilities * (wide + spacing) - spacing end
    bar:SetSize(width, size)
    local pos = S.Get("markerBarPos")
    bar:ClearAllPoints()
    bar:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    back:SetMode(S.Get("markerBarBackground"))
    bar.mover:SetShown(unlocked)
    local on = RT.On() and S.Get("markerBar")
    RegisterStateDriver(bar, "visibility", not on and HIDE or unlocked and SHOW or DRIVERS[S.Get("markerBarShow")])
    Paint()
end

local function OnEvent(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
        Markers.Apply()
    else
        Paint()
    end
end

function Markers.Apply()
    local on = RT.On() and S.Get("markerBar")
    if not (on or bar) then return end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if not bar then Build() end
    Layout()
    if on then
        events:RegisterEvent("RAID_TARGET_UPDATE")
        events:RegisterEvent("GROUP_ROSTER_UPDATE")
        events:RegisterEvent("PARTY_LEADER_CHANGED")
    else
        events:UnregisterAllEvents()
    end
end

local function OnSet(key)
    if key == "enabled" or key:find("^markerBar") then Markers.Apply() end
end

local function OnUnlock()
    unlocked = RT.On() and S.Get("markerBar") == true
    Markers.Apply()
end

local function OnLock()
    unlocked = false
    if bar then Markers.Apply() end
end

hooksecurefunc(S, "Set", OnSet)
ns.OnApply(Markers.Apply)
hooksecurefunc(ns, "ShowUnlockMode", OnUnlock)
hooksecurefunc(ns, "HideUnlockMode", OnLock)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Markers.Apply)
