-- Carriers.lua: Flag Carriers, who holds each flag in a flag battleground, a click on a name targets them; movable in the HUD Editor.
local ns = _G.NaowhForever

local P = ns.PvP
local S = P.Settings
local T = ns.THEME
local UI = ns.UI
local TargetRow = P.TargetRow

local PAGE, CARD = "PvP/Battlegrounds", "PvP/Battlegrounds:flagCarriers"
local MOVER_LABEL = "Flag Carriers"
local HOME_X, HOME_Y = -320, 160
local ROW_W, ROW_H, ROW_GAP = 170, 20, 2
local FLAG_MAPS = { [489] = true, [2996] = true, [2997] = true }
local ENGLISH = { enUS = true, enGB = true }
local PICKED_UP = "^The (%a+) [Ff]lag was picked up by (.+)!$"
local FLAG_NAMED = "(%a+) [Ff]lag"
local FLAGS_RESET = "[Ff]lags are now placed"
local SIDES = { "Alliance", "Horde" }
local FLAG_ICONS = { Alliance = 132486, Horde = 132485 }
local KEYS = { enabled = true, bgFlags = true, bgFlagsPos = true }
local BG_EVENTS = { "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_NEUTRAL" }
local TEXT_AT_BASE = ns.L("No carrier")

local Readable = P.Readable

local holder, moving, inFlagGround
local rows, carriers = {}, {}
local events = CreateFrame("Frame")

local function On()
    return P.Enabled() and S.Get("bgFlags") == true
end

local function GroupClass(name)
    local first = name:match(TargetRow.FIRST_NAME)
    for i = 1, GetNumGroupMembers() do
        local unit = "raid" .. i
        local unitName = UnitName(unit)
        if Readable(unitName) and unitName == first then
            local _, class = UnitClass(unit)
            return Readable(class) and RAID_CLASS_COLORS[class] or nil
        end
    end
end

local function Paint()
    local combat = InCombatLockdown()
    local mine = UnitFactionGroup("player")
    for _, side in ipairs(SIDES) do
        local row, name = rows[side], carriers[side]
        local stale = combat and row.aimed ~= name
        local color = T.muted
        if name then color = side ~= mine and GroupClass(name) or T.fg end
        TargetRow.Paint(row, name or TEXT_AT_BASE, color, name or (stale and row.aimed) or nil, stale)
        if not combat and row.aimed ~= name then
            TargetRow.Aim(row, name)
            row.aimed = name
        end
        if stale then events:RegisterEvent("PLAYER_REGEN_ENABLED") end
    end
end

local function SavePosition(pos)
    S.Set("bgFlagsPos", pos)
end

local function Build()
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(ROW_W, #SIDES * (ROW_H + ROW_GAP) - ROW_GAP)
    holder.mover = UI.AttachMover(holder, MOVER_LABEL, SavePosition, PAGE, CARD)
    for i, side in ipairs(SIDES) do
        local row = TargetRow.New(holder, ROW_W, ROW_H, true)
        row:SetPoint("TOP", holder, "TOP", 0, -(i - 1) * (ROW_H + ROW_GAP))
        row.icon:SetTexture(FLAG_ICONS[side])
        rows[side] = row
    end
end

local function Place()
    holder:ClearAllPoints()
    local pos = S.Get("bgFlagsPos")
    if pos then
        holder:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        holder:SetPoint("CENTER", UIParent, "CENTER", HOME_X, HOME_Y)
    end
end

local function OnAnnouncement(text)
    if not Readable(text) then return end
    local flag, name = text:match(PICKED_UP)
    if FLAG_ICONS[flag] then
        carriers[flag] = name:gsub("%c", "")
    elseif text:find(FLAGS_RESET) then
        wipe(carriers)
    else
        flag = text:match(FLAG_NAMED)
        if FLAG_ICONS[flag] then carriers[flag] = nil end
    end
    Paint()
end

local Apply

local function OnZone()
    local instanceID = select(8, GetInstanceInfo())
    inFlagGround = FLAG_MAPS[instanceID] == true and ENGLISH[GetLocale()] == true
    wipe(carriers)
    for _, event in ipairs(BG_EVENTS) do
        if inFlagGround then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
end

local function OnEvent(_, event, text)
    if event == "PLAYER_ENTERING_WORLD" then
        OnZone()
        Apply()
    elseif event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
        Apply()
    else
        OnAnnouncement(text)
    end
end

function Apply()
    if not (On() or holder) then return end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if not On() then
        events:UnregisterAllEvents()
        inFlagGround = nil
        wipe(carriers)
        holder:Hide()
        return
    end
    if not holder then Build() end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    if inFlagGround == nil then OnZone() end
    Place()
    Paint()
    holder.mover:SetShown(moving == true)
    holder:SetShown(inFlagGround or moving == true)
end

local function OnSettingChanged(key)
    if KEYS[key] then Apply() end
end

local function OnLogin(self)
    self:UnregisterAllEvents()
    Apply()
end

events:SetScript("OnEvent", OnEvent)
hooksecurefunc(S, "Set", OnSettingChanged)
ns.OnApply(Apply)
hooksecurefunc(ns, "ShowUnlockMode", function() moving = true; Apply() end)
hooksecurefunc(ns, "HideUnlockMode", function() moving = false; Apply() end)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", OnLogin)
