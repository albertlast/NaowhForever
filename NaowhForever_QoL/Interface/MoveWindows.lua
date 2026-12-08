-- MoveWindows.lua: the game's windows dragged by their title bar and sized with Ctrl and the mouse wheel over it, each kept per account.
local ns = _G.NaowhForever

local S = ns.QoLSettings

local STORE = "blizzardWindows"
local DRAG_BUTTON = "LeftButton"
local STRIP_H = 24
local CLOSE_ROOM = 28
local PORTRAIT_ROOM = 56
local STRIP_LEVEL = 40
local CARD_ORDER = 75
local SCALE_STEP, MIN_SCALE, MAX_SCALE = 0.05, 0.5, 1.5
local SCALE_SNAP = 100
local ROUND = ns.QoLConstants.ROUND
local TEXT_RESET = ns.L("Game windows are back to their usual size; each goes back to its usual place the next time it opens.")
local RESET_ARG = "reset"
local TEXT_USAGE = ns.L("Type /nf windows reset to put the game's windows back in their usual place and size.")
local TEXT_SHIFTER = ns.L("EllesmereUI's Shifter is on and already moves these windows.")

local WINDOWS = {
    { name = "CharacterFrame", panel = "CharacterPanel" },
    { name = "PlayerSpellsFrame", addon = "Blizzard_PlayerSpells", room = 52 },
    { name = "MerchantFrame" },
    { name = "ContainerFrameCombinedBags", left = PORTRAIT_ROOM, ownScale = true },
    { name = "MailFrame" },
    { name = "ClassTrainerFrame", addon = "Blizzard_TrainerUI" },
    { name = "QuestFrame" },
    { name = "GossipFrame" },
    { name = "FriendsFrame" },
    { name = "BankFrame" },
    { name = "DressUpFrame" },
    { name = "MacroFrame", addon = "Blizzard_MacroUI" },
}

local attached = {}
local events, hooked

local MoveWindows = {}
ns.MoveWindows = MoveWindows

local function ShifterOn()
    local eui = _G.EllesmereUIDB
    return type(eui) == "table" and eui.shifterEnabled == true
end

local function On()
    return S.Get("enabled") and S.Get("moveWindows") and not ShifterOn() and not ns.GamepadOwnsPanels()
end

local function Saved()
    local all = ns.AccountSettings()[STORE]
    if type(all) ~= "table" then
        all = {}
        ns.AccountSettings()[STORE] = all
    end
    return all
end

local function OwnedElsewhere(w)
    local panel = w.panel and ns[w.panel]
    return panel ~= nil and panel.On ~= nil and panel.On() == true
end

local function Active(w)
    return On() and not OwnedElsewhere(w)
end

local function Place(w)
    local frame = w.frame
    if w.moving or not (Active(w) and frame:IsShown()) then return end
    local spot = Saved()[w.name]
    if type(spot) ~= "table" or not (spot.x and spot.y and spot.scale) then return end
    frame:SetScale(spot.scale)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot.x / spot.scale, spot.y / spot.scale)
end

local function PlaceAll()
    if not On() then return end
    for _, w in ipairs(attached) do
        w.strip:SetShown(Active(w))
        Place(w)
    end
end

local function Save(w)
    local frame = w.frame
    local scale = frame:GetScale()
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return end
    Saved()[w.name] = { x = left * scale, y = top * scale, scale = scale }
end

local function DragStart(strip)
    local w = strip.w
    local frame = w.frame
    if w.moving or not Active(w) then return end
    w.moving = true
    frame:SetMovable(true)
    frame:StartMoving()
end

local function DragStop(strip)
    local w = strip.w
    if not w.moving then return end
    w.moving = false
    local frame = w.frame
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false)
    Save(w)
end

local function Wheel(strip, delta)
    local w = strip.w
    local frame = w.frame
    if not (IsControlKeyDown() and Active(w)) then return end
    local old = frame:GetScale()
    local scale = math.floor((old + delta * SCALE_STEP) * SCALE_SNAP + ROUND) / SCALE_SNAP
    scale = math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
    local left, top = frame:GetLeft(), frame:GetTop()
    if scale == old or not (left and top) then return end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / scale, top * old / scale)
    Save(w)
end

local function WheelWithCtrl(strip)
    strip:EnableMouseWheel(IsControlKeyDown())
end

local function StripEnter(strip)
    strip:RegisterEvent("MODIFIER_STATE_CHANGED")
    WheelWithCtrl(strip)
end

local function StripLeave(strip)
    strip:UnregisterEvent("MODIFIER_STATE_CHANGED")
    strip:EnableMouseWheel(false)
end

local function Strip(w)
    local frame = w.frame
    local strip = CreateFrame("Frame", nil, frame)
    strip:SetPoint("TOPLEFT", w.left or 0, 0)
    strip:SetPoint("TOPRIGHT", -(w.room or CLOSE_ROOM), 0)
    strip:SetHeight(STRIP_H)
    strip:SetFrameLevel(frame:GetFrameLevel() + STRIP_LEVEL)
    strip:EnableMouse(true)
    strip:EnableMouseWheel(false)
    strip:RegisterForDrag(DRAG_BUTTON)
    strip:SetScript("OnDragStart", DragStart)
    strip:SetScript("OnDragStop", DragStop)
    strip:SetScript("OnHide", DragStop)
    strip:SetScript("OnMouseWheel", Wheel)
    strip:SetScript("OnEnter", StripEnter)
    strip:SetScript("OnLeave", StripLeave)
    strip:SetScript("OnEvent", WheelWithCtrl)
    strip.w = w
    return strip
end

local function ShowStrips()
    for _, w in ipairs(attached) do w.strip:SetShown(Active(w)) end
end

local function Attach(addon)
    for _, w in ipairs(WINDOWS) do
        local frame = not w.frame and w.addon == addon and _G[w.name]
        if frame and frame:IsProtected() then
            w.frame = frame
        elseif frame then
            w.frame = frame
            w.strip = Strip(w)
            w.strip:SetShown(Active(w))
            attached[#attached + 1] = w
            Place(w)
        end
    end
end

local function OnEvent(_, _, addon)
    Attach(addon)
end

local function Hook()
    hooked = true
    hooksecurefunc("ShowUIPanel", PlaceAll)
    hooksecurefunc("HideUIPanel", PlaceAll)
    if UpdateUIPanelPositions then hooksecurefunc("UpdateUIPanelPositions", PlaceAll) end
    if UpdateContainerFrameAnchors then hooksecurefunc("UpdateContainerFrameAnchors", PlaceAll) end
end

local function UnScale()
    for _, w in ipairs(attached) do
        if Saved()[w.name] and not w.ownScale then w.frame:SetScale(1) end
    end
end

local function Apply()
    if not On() then
        if events then
            events:UnregisterAllEvents()
            UnScale()
            ShowStrips()
        end
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
        Attach(nil)
        for _, w in ipairs(WINDOWS) do
            if w.addon and C_AddOns.IsAddOnLoaded(w.addon) then Attach(w.addon) end
        end
    end
    if not hooked then Hook() end
    events:RegisterEvent("ADDON_LOADED")
    ShowStrips()
    PlaceAll()
end

function MoveWindows.Reset()
    UnScale()
    ns.AccountSettings()[STORE] = nil
    ns.Print(TEXT_RESET)
end

function ns.MoveWindowsCommand(arg)
    if arg == RESET_ARG then return MoveWindows.Reset() end
    ns.Print(TEXT_USAGE)
end

S.OnChange(function(key)
    if key == "enabled" or key == "moveWindows" then Apply() end
end)
ns.OnApply(Apply)

local Settings = ns.Shared and ns.Shared.Settings
if not Settings then return end

local function NoShifter()
    return not ShifterOn()
end

Settings.Page("QoL/Interface", S):Card({
    id = "moveWindows", name = "Game Windows", order = CARD_ORDER, switch = "moveWindows",
    help = "Drag the game's windows by their title bar; hold Ctrl and scroll over it to size them.",
    rows = {
        { label = "Window Places and Sizes", button = MoveWindows.Reset, buttonText = "Reset",
          needs = NoShifter, why = TEXT_SHIFTER,
          help = "Puts every game window back in its usual place and size." },
    },
})
