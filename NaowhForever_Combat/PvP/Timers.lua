-- Timers.lua: Battleground Timers, bars for the spirit healer's next wave, the flags coming back, the time left to enter a battleground and the battle's start.
local ns = _G.NaowhForever

local GetTime = GetTime

local P = ns.PvP
local S = P.Settings
local St = P.Style
local T = ns.THEME
local UI = ns.UI
local Parts = ns.Shared.Parts

local PAGE, CARD = "PvP/Battlegrounds", "PvP/Battlegrounds:timers"
local MOVER_LABEL = "Battleground Timers"
local HOME_Y = 220
local BAR_W, BAR_H, BAR_GAP = 220, 20, 2
local TEXT_SIZE, TEXT_INSET = 11, 4
local PVP_INSTANCE = "pvp"
local CONFIRM = "confirm"
local SPIRIT_WAVE = 30
local FLAG_RESPAWN = 23
local CAPTURES = "(%d+)/%d+"
local CAPTURE_WIDGETS = { [1891] = "Alliance", [1892] = "Horde" }
local FLAG_ICONS = { Alliance = 132486, Horde = 132485 }
local REZ_ICON, QUEUE_ICON, START_ICON = 135955, 132147, 134376
local KEYS = { enabled = true, bgTimers = true, bgTimersPos = true,
    bgTimerRez = true, bgTimerFlags = true, bgTimerQueue = true, bgTimerStart = true }
local BG_EVENTS = { "START_TIMER", "STOP_TIMER_OF_TYPE", "AREA_SPIRIT_HEALER_IN_RANGE",
    "AREA_SPIRIT_HEALER_OUT_OF_RANGE", "PLAYER_UNGHOST", "UPDATE_UI_WIDGET" }

local TEXT_REZ = ns.L("Spirit Healer")
local TEXT_FLAGS = ns.L("Flags Return")
local TEXT_QUEUE = ns.L("Enter Battleground")
local TEXT_START = ns.L("Battle Begins")

local Readable = P.Readable

local rez = { setting = "bgTimerRez", label = TEXT_REZ, art = REZ_ICON }
local flags = { setting = "bgTimerFlags", label = TEXT_FLAGS, art = FLAG_ICONS.Alliance }
local queue = { setting = "bgTimerQueue", label = TEXT_QUEUE, art = QUEUE_ICON }
local start = { setting = "bgTimerStart", label = TEXT_START, art = START_ICON }
local BARS = { rez, flags, queue, start }

local holder, moving, inBattleground, queueIndex
local captures = {}
local events = CreateFrame("Frame")

local function Layout()
    local y = 0
    for _, b in ipairs(BARS) do
        if b.row and b.row:IsShown() then
            b.row:ClearAllPoints()
            b.row:SetPoint("TOP", holder, "TOP", 0, -y)
            y = y + BAR_H + BAR_GAP
        end
    end
end

local function Stop(b)
    if b.timer then b.timer:Cancel() end
    b.timer = nil
    if not b.row then return end
    b.line:Stop()
    b.row:Hide()
    Layout()
end

local function NewRow(b)
    local row = CreateFrame("Frame", nil, holder)
    row:SetSize(BAR_W, BAR_H)
    ns.Solid(row, "BACKGROUND", T.bg, St.HUD_CARD_ALPHA):SetAllPoints()
    ns.Border(row, St.BORDER_RGB)
    local inner = ns.PixelInset(CreateFrame("Frame", nil, row), St.BORDER)
    b.icon = inner:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT")
    b.icon:SetPoint("BOTTOMLEFT")
    b.icon:SetWidth(BAR_H - 2 * St.BORDER)
    b.icon:SetTexCoord(St.ICON_CROP, St.ICON_CROP_HIGH, St.ICON_CROP, St.ICON_CROP_HIGH)
    local over = CreateFrame("Frame", nil, inner)
    b.time = ns.Font(over, TEXT_SIZE, St.OUTLINE)
    b.time:SetPoint("RIGHT", -TEXT_INSET, 0)
    b.text = ns.Font(over, TEXT_SIZE, St.OUTLINE)
    b.text:SetPoint("LEFT", b.icon, "RIGHT", TEXT_INSET, 0)
    b.text:SetPoint("RIGHT", b.time, "LEFT", -TEXT_INSET, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.line = Parts.TimerLine(inner, BAR_H - 2 * St.BORDER, b.time)
    b.line:SetPoint("TOPLEFT", b.icon, "TOPRIGHT")
    b.line:SetPoint("BOTTOMRIGHT")
    over:SetAllPoints()
    over:SetFrameLevel(b.line:GetFrameLevel() + 1)
    row:Hide()
    b.row = row
    b.onEnd = function() Stop(b) end
end

local function Run(b, from, duration, label, art)
    if not S.Get(b.setting) then return end
    local left = from + duration - GetTime()
    if left <= 0 then return Stop(b) end
    b.text:SetText(label or b.label)
    b.icon:SetTexture(art or b.art)
    b.line:Run(from, duration)
    if b.timer then b.timer:Cancel() end
    b.timer = C_Timer.NewTimer(left, b.onEnd)
    b.row:Show()
    Layout()
end

local function SavePosition(pos)
    S.Set("bgTimersPos", pos)
end

local function Build()
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(BAR_W, #BARS * (BAR_H + BAR_GAP) - BAR_GAP)
    holder.mover = UI.AttachMover(holder, MOVER_LABEL, SavePosition, PAGE, CARD)
    for _, b in ipairs(BARS) do NewRow(b) end
end

local function Place()
    holder:ClearAllPoints()
    local pos = S.Get("bgTimersPos")
    if pos then
        holder:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        holder:SetPoint("CENTER", UIParent, "CENTER", 0, HOME_Y)
    end
end

local function OnSpiritHealer()
    local left = GetAreaSpiritHealerTime()
    if left <= 0 then return Stop(rez) end
    local wave = math.max(left, SPIRIT_WAVE)
    Run(rez, GetTime() + left - wave, wave)
end

local function OnStartTimer(kind, left, total)
    if kind ~= Enum.StartTimerType.PvPBeginTimer then return end
    if left <= 0 then return Stop(start) end
    total = math.max(total, left)
    Run(start, GetTime() + left - total, total)
end

local function Captures(id)
    local widget = C_UIWidgetManager.GetIconAndTextWidgetVisualizationInfo(id)
    local text = widget and widget.text
    if not Readable(text) then return end
    return tonumber(text:match(CAPTURES))
end

local function OnWidget(info)
    local id = info.widgetID
    local side = CAPTURE_WIDGETS[id]
    if not side then return end
    local count = Captures(id)
    if not count then return end
    if captures[id] and count > captures[id] then Run(flags, GetTime(), FLAG_RESPAWN, nil, FLAG_ICONS[side]) end
    captures[id] = count
end

local function OnQueue()
    for i = 1, GetMaxBattlefieldID() do
        local status, mapName = GetBattlefieldStatus(i)
        if Readable(status) and status == CONFIRM then
            if queueIndex == i then return end
            local left = GetBattlefieldPortExpiration(i)
            if Readable(left) and left > 0 then
                queueIndex = i
                Run(queue, GetTime(), left, Readable(mapName) and mapName or nil)
                return
            end
        end
    end
    queueIndex = nil
    Stop(queue)
end

local function OnZone()
    local _, kind = IsInInstance()
    inBattleground = kind == PVP_INSTANCE
    wipe(captures)
    Stop(rez)
    Stop(flags)
    Stop(start)
    for _, event in ipairs(BG_EVENTS) do
        if inBattleground then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
    if not inBattleground then return end
    for id in pairs(CAPTURE_WIDGETS) do captures[id] = Captures(id) end
end

local function OnEvent(_, event, ...)
    if event == "UPDATE_BATTLEFIELD_STATUS" then
        OnQueue()
    elseif event == "PLAYER_ENTERING_WORLD" then
        OnZone()
    elseif event == "START_TIMER" then
        OnStartTimer(...)
    elseif event == "STOP_TIMER_OF_TYPE" then
        local kind = ...
        if kind == Enum.StartTimerType.PvPBeginTimer then Stop(start) end
    elseif event == "AREA_SPIRIT_HEALER_IN_RANGE" then
        OnSpiritHealer()
    elseif event == "UPDATE_UI_WIDGET" then
        OnWidget(...)
    else
        Stop(rez)
    end
end

local function Apply()
    local on = P.Enabled() and S.Get("bgTimers") == true
    if not on then
        events:UnregisterAllEvents()
        if not holder then return end
        queueIndex, inBattleground = nil, nil
        for _, b in ipairs(BARS) do Stop(b) end
        holder:Hide()
        return
    end
    if not holder then Build() end
    for _, b in ipairs(BARS) do
        if not S.Get(b.setting) then Stop(b) end
    end
    Place()
    holder.mover:SetShown(moving == true)
    holder:Show()
    events:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    if inBattleground == nil then OnZone() end
    if not queue.row:IsShown() then queueIndex = nil end
    OnQueue()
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
