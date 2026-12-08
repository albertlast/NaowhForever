-- Timers.lua: Battleground Timers, bars for the spirit healer's next wave, the flags coming back, the time left to enter a battleground, the battle's start, captures and the likely winner.
local ns = _G.NaowhForever

local GetTime = GetTime

local P = ns.PvP
local S = P.Settings
local St = P.Style
local T = ns.THEME
local UI = ns.UI
local Parts = ns.Shared.Parts
local D = ns.PvPBattlegrounds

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
local POI_ICONS = "Interface/Minimap/POIIcons"
local CAPTURE_RANGES = { base = { 10, 180 }, tower = { 60, 600 }, graveyard = { 60, 600 } }
local KEYS = { enabled = true, bgTimers = true, bgTimersPos = true,
    bgTimerRez = true, bgTimerFlags = true, bgTimerQueue = true, bgTimerStart = true,
    bgTimerCaptures = true, bgTimerWin = true }
local BG_EVENTS = { "START_TIMER", "STOP_TIMER_OF_TYPE", "AREA_SPIRIT_HEALER_IN_RANGE",
    "AREA_SPIRIT_HEALER_OUT_OF_RANGE", "PLAYER_UNGHOST", "UPDATE_UI_WIDGET", "AREA_POIS_UPDATED" }

local TEXT_REZ = ns.L("Spirit Healer")
local TEXT_FLAGS = ns.L("Flags Return")
local TEXT_QUEUE = ns.L("Enter Battleground")
local TEXT_START = ns.L("Battle Begins")
local TEXT_WINS = { Alliance = ns.L("Alliance Wins"), Horde = ns.L("Horde Wins") }

local Readable = P.Readable

local rez = { setting = "bgTimerRez", label = TEXT_REZ, art = REZ_ICON }
local flags = { setting = "bgTimerFlags", label = TEXT_FLAGS, art = FLAG_ICONS.Alliance }
local queue = { setting = "bgTimerQueue", label = TEXT_QUEUE, art = QUEUE_ICON }
local start = { setting = "bgTimerStart", label = TEXT_START, art = START_ICON }
local win = { setting = "bgTimerWin", label = TEXT_WINS.Alliance, art = FLAG_ICONS.Alliance }
local BARS = { rez, flags, queue, start, win }

local holder, moving, inBattleground, queueIndex, instanceID, map, winSide, winFrom
local captures = {}
local nodes, captureBars, rates = {}, {}, {}
local held = { Alliance = 0, Horde = 0 }
local last = { Alliance = {}, Horde = {} }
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

local function OnTick(side, value)
    local seen = last[side]
    if seen.value == value then return end
    local now, bases = GetTime(), held[side]
    if seen.pending then rates[bases] = seen.pending end
    seen.pending = nil
    if seen.time and bases > 0 and value > seen.value then
        seen.pending = (value - seen.value) / (now - seen.time)
    end
    seen.time = seen.value and now or nil
    seen.value = value
end

local function OnHeld(side, count)
    if held[side] == count then return end
    held[side] = count
    last[side].time, last[side].pending = nil, nil
end

local function Eta(side, value, max)
    if held[side] == 0 then return false end
    local rate = rates[held[side]]
    if not rate then return end
    local since = last[side].time
    return (max - value) / rate - (since and GetTime() - since or 0)
end

local function OnResources()
    if not S.Get("bgTimerWin") then return end
    local bar = C_UIWidgetManager.GetDoubleStatusBarWidgetVisualizationInfo(map.resources)
    if not bar then return end
    local alliance, horde, max = bar.leftBarValue, bar.rightBarValue, bar.leftBarMax
    if not (Readable(alliance) and Readable(horde) and Readable(max)) then return end
    OnTick("Alliance", alliance)
    OnTick("Horde", horde)
    local allianceEta, hordeEta = Eta("Alliance", alliance, max), Eta("Horde", horde, max)
    if allianceEta == nil or hordeEta == nil or not (allianceEta or hordeEta) then
        winSide = nil
        return Stop(win)
    end
    local side, eta = "Alliance", allianceEta
    if hordeEta and (not eta or hordeEta < eta) then side, eta = "Horde", hordeEta end
    local now = GetTime()
    if side ~= winSide then winSide, winFrom = side, now end
    Run(win, winFrom, now + eta - winFrom, TEXT_WINS[side], FLAG_ICONS[side])
end

local function Durations()
    local account = ns.AccountSettings()
    if type(account.pvpCaptureTimes) ~= "table" then account.pvpCaptureTimes = {} end
    local times = account.pvpCaptureTimes
    if not times[instanceID] then times[instanceID] = {} end
    return times[instanceID]
end

local function CaptureBar(name)
    local b = captureBars[name]
    if b then return b end
    b = { setting = "bgTimerCaptures" }
    NewRow(b)
    BARS[#BARS + 1] = b
    captureBars[name] = b
    return b
end

local function StartCapture(name, node)
    local duration = Durations()[node.kind]
    if not duration or not S.Get("bgTimerCaptures") then return end
    local b = CaptureBar(name)
    Run(b, node.from, duration, name, POI_ICONS)
    b.icon:SetTexCoord(C_Minimap.GetPOITextureCoords(node.index))
end

local function OnNode(name, index)
    local node = nodes[name]
    if not node then
        nodes[name] = { index = index }
        return
    end
    if node.index == index then
        node.confirmed = true
        return
    end
    local was, confirmed = node.index, node.confirmed
    node.index, node.confirmed = index, false
    local kind = D.contested[index]
    if kind then
        if not D.contested[was] then node.prior = was end
        node.kind, node.from, node.learn = kind, GetTime(), confirmed
        return StartCapture(name, node)
    end
    local took = node.from and math.floor(GetTime() - node.from + 0.5)
    local range = took and CAPTURE_RANGES[node.kind]
    if node.learn and index ~= node.prior and took >= range[1] and took <= range[2] then
        Durations()[node.kind] = took
    end
    node.from, node.learn = nil, nil
    if captureBars[name] then Stop(captureBars[name]) end
end

local function OnPois()
    if not map or not (S.Get("bgTimerCaptures") or S.Get("bgTimerWin")) then return end
    local alliance, horde = 0, 0
    for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(map.uiMap)) do
        local poi = C_AreaPoiInfo.GetAreaPOIInfo(map.uiMap, id)
        local index = poi and poi.textureIndex
        if Readable(index) and Readable(poi.name) then
            OnNode(poi.name, index)
            local side = D.held[index]
            if side == "Alliance" then alliance = alliance + 1 elseif side == "Horde" then horde = horde + 1 end
        end
    end
    OnHeld("Alliance", alliance)
    OnHeld("Horde", horde)
    if map.resources then OnResources() end
end

local function OnWidget(info)
    local id = info.widgetID
    if map and id == map.resources then return OnResources() end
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
    instanceID = select(8, GetInstanceInfo())
    map = inBattleground and D.maps[instanceID] or nil
    wipe(captures)
    wipe(nodes)
    wipe(rates)
    wipe(last.Alliance)
    wipe(last.Horde)
    held.Alliance, held.Horde = 0, 0
    winSide = nil
    Stop(rez)
    Stop(flags)
    Stop(start)
    Stop(win)
    for _, b in pairs(captureBars) do Stop(b) end
    for _, event in ipairs(BG_EVENTS) do
        if inBattleground then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
    if not inBattleground then return end
    for id in pairs(CAPTURE_WIDGETS) do captures[id] = Captures(id) end
    OnPois()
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
    elseif event == "AREA_POIS_UPDATED" then
        OnPois()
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
    if not (S.Get("bgTimerCaptures") or S.Get("bgTimerWin")) then wipe(nodes) end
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
