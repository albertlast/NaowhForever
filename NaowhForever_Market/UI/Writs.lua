-- Writs.lua: the Writs page: the zones with Craftsman's Writs, priced from your scans, picked here or on the continent's map into a plan of every open writ there, each zone opened to its writs with what each costs and a switch to leave it out, and that plan's way round drawn on the map.
local ns = _G.NaowhForever

local T = ns.THEME
local Market = ns.Market
local St = Market.Style
local Parts = ns.Shared.Parts
local Items = ns.Shared.Items
local Writs, Plan, Route = Market.Writs, Market.Plan, Market.Route

local TEXT_SIZE, SMALL_SIZE, BUTTON_H = St.TEXT_SIZE, St.SMALL_SIZE, St.BUTTON_H
local ZONES_W, PANE_GAP, HEAD_H, ZONE_ROW_H, FOOT_H = 250, 12, 62, 42, 44
local ROW_IN, GAP, SUB_GAP, SCROLL_IN = 8, 6, 4, 4
local WRIT_ROW_H, WRIT_IN = 24, 20
local FOLD_W, FOLD_SIZE, TOGGLE_W, TOGGLE_H = 24, 10, 32, 16
local MAP_HEAD_H, MAP_W = 44, 680
local MARKER, MARKER_RING, STOP = 22, 2, 8
local LINE_THICK, LINE_ALPHA, DONE_ALPHA, IDLE_FILL = 2, 0.8, 0.4, 0.3
local LAYER = 1
local PLAN_W, CLEAR_W, ROUTE_W = 120, 80, 90
local EVENTS = { "BAG_UPDATE_DELAYED", "QUEST_TURNED_IN", "QUEST_ACCEPTED" }
local TEXT_TITLE = ns.L("Writ Zones")
local TEXT_PICK = ns.L("Pick zones here or on the map, then Plan Zones.")
local TEXT_PICKED = ns.L("%d picked: %d writs for %d rep, %s")
local TEXT_ROW = ns.L("%d open  +%d rep")
local TEXT_ROW_DONE = ns.L("All handed in today")
local TEXT_SKIPPED = ns.L("%d left out")
local TEXT_JOIN = "%s  %s"
local TEXT_WRIT_REP = "+%d"
local TEXT_LEFT_OUT = ns.L("Left out")
local TEXT_TIP_TAKER = ns.L("Taken by %s")
local TEXT_TIP_SKIP = ns.L("Click to leave this writ out of plans")
local TEXT_TIP_KEEP = ns.L("Click to put this writ back in plans")
local TEXT_ESTIMATE = ns.L("about %s")
local TEXT_PARTIAL = "%s+"
local TEXT_PLAN = ns.L("Plan Zones")
local TEXT_CLEAR = ns.L("Clear")
local TEXT_CLEAR_PLAN = ns.L("Clear Plan")
local TEXT_ROUTE = ns.L("Route")
local TEXT_PLANNED = ns.L("%d writs for %d rep; buy what is left on Buy's Orders view.")
local TEXT_UNPRICED = ns.L("%d not in your scans left out.")
local TEXT_NO_PLAN = ns.L("Nothing to plan: scan the auction house or pick a zone with open writs.")
local TEXT_NOT_READY = ns.L("Turn on Quality of Life")
local TEXT_TIP_OPEN = ns.L("Open today: %d, handed in: %d")
local TEXT_TIP_REP = ns.L("Reputation: +%d")
local TEXT_TIP_COST = ns.L("About %s at your last scan")
local TEXT_TIP_PART = ns.L("About %s at your last scan, %d not in it")
local TEXT_TIP_PICK, TEXT_TIP_DROP = ns.L("Click to pick this zone"), ns.L("Click to leave this zone out")
local TEXT_TAKER = "%s  x%d"
local TEXT_NO_SCAN = ns.L("Not in your scans yet")
local TEXT_HELD = ns.L("Ready")

local page, zonePane, zoneScroll, zoneList, zoneNote, summary, main, nameText, subText, canvas, continentTabs
local planButton, clearButton, routeButton, clearPlanButton, events
local zoneRows, writRows, markers, tiles, lines, stops = {}, {}, {}, {}, {}, {}
local zones = {}
local open = {}
local asked, ask = {}, {}
local continent, noPlan
local path, pathPlan, pathLeft = {}
local active = false

local Page = { WIDTH = ZONES_W + PANE_GAP + MAP_W + St.WINDOW_PAD * 2 }
Market.Pages.writs = Page

local Enable = St.Enable

local function Panel(frame)
    ns.Solid(frame, "BACKGROUND", T.fg, St.PANEL_FILL):SetAllPoints()
    ns.Border(frame, St.BORDER_RGB)
end

local function Cost(copper, unpriced)
    local coins = Parts.Coins(copper, true)
    return TEXT_ESTIMATE:format(unpriced > 0 and TEXT_PARTIAL:format(coins) or coins)
end

local function Toggle(zone)
    if zone.open == 0 and zone.skipped == 0 and not Writs.IsPicked(zone.map) then return end
    Writs.Toggle(zone.map)
    open[zone.map] = nil
    noPlan = false
    Page.Draw()
end

local function ZoneTip(owner, zone)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(zone.name, 1, 1, 1)
    local m = T.muted
    GameTooltip:AddLine(TEXT_TIP_OPEN:format(zone.open, zone.done), 1, 1, 1)
    if zone.open > 0 then
        GameTooltip:AddLine(TEXT_TIP_REP:format(zone.rep), m.r, m.g, m.b)
        local coins = Parts.Coins(zone.cost)
        local line = zone.unpriced > 0 and TEXT_TIP_PART:format(coins, zone.unpriced) or TEXT_TIP_COST:format(coins)
        GameTooltip:AddLine(line, m.r, m.g, m.b)
        for name, count in pairs(zone.takers) do GameTooltip:AddLine(TEXT_TAKER:format(name, count), 1, 1, 1) end
    end
    if Writs.IsPicked(zone.map) then
        GameTooltip:AddLine(TEXT_TIP_DROP, m.r, m.g, m.b)
    elseif zone.open > 0 then
        GameTooltip:AddLine(TEXT_TIP_PICK, m.r, m.g, m.b)
    end
    GameTooltip:Show()
end

local function RowEnter(row)
    row.hover:Show()
    ZoneTip(row, row.zone)
end

local function RowLeave(row)
    row.hover:Hide()
    GameTooltip:Hide()
end

local function Open(zone)
    local shown = open[zone.map]
    if shown == nil then shown = Writs.IsPicked(zone.map) end
    return shown and zone.list[1] ~= nil
end

local function FoldClicked(row)
    open[row.zone.map] = not Open(row.zone)
    Page.Draw()
end

local function FoldHover(row, on)
    local c = on and T.fg or T.muted
    row.fold.arrow:SetVertexColor(c.r, c.g, c.b)
    row.hover:SetShown(on)
end

local function NewZoneRow()
    local row = CreateFrame("Button", nil, zoneList)
    row:SetHeight(ZONE_ROW_H)
    Parts.RowBands(row, 0)
    row.picked = ns.Solid(row, "BACKGROUND", T.accent, St.PICKED_FILL)
    row.picked:SetAllPoints()
    row.fold = CreateFrame("Button", nil, row)
    row.fold:SetPoint("TOPLEFT")
    row.fold:SetPoint("BOTTOMLEFT")
    row.fold:SetWidth(FOLD_W)
    row.fold.arrow = Parts.Arrow(row.fold, FOLD_SIZE, T.muted)
    row.fold.arrow:SetPoint("CENTER")
    row.fold:SetScript("OnClick", function() FoldClicked(row) end)
    row.fold:SetScript("OnEnter", function() FoldHover(row, true) end)
    row.fold:SetScript("OnLeave", function() FoldHover(row, false) end)
    row.name = ns.Font(row, TEXT_SIZE, nil, T.fg, true)
    row.name:SetPoint("TOPLEFT", FOLD_W, -ROW_IN)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.cost = ns.Font(row, SMALL_SIZE, nil, T.fg)
    row.cost:SetPoint("TOPRIGHT", -ROW_IN, -ROW_IN)
    row.name:SetPoint("RIGHT", row.cost, "LEFT", -GAP, 0)
    row.sub = ns.Font(row, SMALL_SIZE, nil, T.muted)
    row.sub:SetPoint("BOTTOMLEFT", FOLD_W, ROW_IN)
    row:SetScript("OnClick", function(self) Toggle(self.zone) end)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", RowLeave)
    return row
end

local function WritClicked(row)
    Plan.Skip(row.writ)
    noPlan = false
    Page.Draw()
end

local function WritEnter(row)
    row.hover:Show()
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.writ)
    local m = T.muted
    local who = Plan.Customer(row.writ)
    local spot = who and Market.ORDER_NPCS[who]
    if spot then GameTooltip:AddLine(TEXT_TIP_TAKER:format(spot[4]), 1, 1, 1) end
    GameTooltip:AddLine(Plan.Skipped(row.writ) and TEXT_TIP_KEEP or TEXT_TIP_SKIP, m.r, m.g, m.b)
    GameTooltip:Show()
end

local function NewWritRow()
    local row = CreateFrame("Button", nil, zoneList)
    row:SetHeight(WRIT_ROW_H)
    Parts.RowBands(row, 0)
    row.toggle = ns.UI.BuildToggleControl(row, nil, function() return not Plan.Skipped(row.writ) end,
        function() WritClicked(row) end, TOGGLE_W, TOGGLE_H)
    row.toggle:SetPoint("LEFT", WRIT_IN, 0)
    row.state = ns.Font(row, SMALL_SIZE, nil, T.muted)
    row.state:SetPoint("RIGHT", -ROW_IN, 0)
    row.cost = ns.Font(row, SMALL_SIZE, nil, T.fg)
    row.cost:SetPoint("RIGHT", row.state, "LEFT", -GAP, 0)
    row.name = ns.Font(row, SMALL_SIZE, nil, T.fg)
    row.name:SetPoint("LEFT", row.toggle, "RIGHT", GAP, 0)
    row.name:SetPoint("RIGHT", row.cost, "LEFT", -GAP, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnClick", WritClicked)
    row:SetScript("OnEnter", WritEnter)
    row:SetScript("OnLeave", RowLeave)
    return row
end

local function ZoneSub(zone)
    local text = zone.open > 0 and TEXT_ROW:format(zone.open, zone.rep) or nil
    if zone.skipped > 0 then
        local skipped = TEXT_SKIPPED:format(zone.skipped)
        text = text and TEXT_JOIN:format(text, skipped) or skipped
    end
    return text or TEXT_ROW_DONE
end

local function WritCost(zone, writ)
    local cost, unpriced = zone.costs[writ], zone.unpricedBy[writ]
    if cost == 0 then return unpriced > 0 and TEXT_NO_SCAN or TEXT_HELD end
    return Cost(cost, unpriced)
end

local function DrawWrits(zone, y, n)
    local requests = ns.WritRequests
    if not requests then return y, n end
    for _, writ in ipairs(zone.list) do
        local item = requests[writ]
        if not asked[item] then
            asked[item] = true
            ask[#ask + 1] = item
        end
        n = n + 1
        local row = writRows[n] or NewWritRow()
        writRows[n] = row
        row.writ = writ
        local skipped = Plan.Skipped(writ)
        row.stripe:Hide()
        row.name:SetText(Items.Name(item))
        row.toggle._refreshValue()
        row.cost:SetText(WritCost(zone, writ))
        row.state:SetText(skipped and TEXT_LEFT_OUT or TEXT_WRIT_REP:format(Market.WRIT_REP[writ]))
        row.name:SetAlpha(skipped and DONE_ALPHA or 1)
        row.cost:SetAlpha(skipped and DONE_ALPHA or 1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", zoneList, "RIGHT")
        row:Show()
        y = y + WRIT_ROW_H
    end
    return y, n
end

local function DrawZones()
    local y, n = 0, 0
    for i, zone in ipairs(zones) do
        local row = zoneRows[i] or NewZoneRow()
        zoneRows[i] = row
        row.zone = zone
        local picked, shown = Writs.IsPicked(zone.map), Open(zone)
        row.stripe:SetShown(i % 2 == 0)
        row.fold:SetShown(zone.list[1] ~= nil)
        row.fold.arrow:SetRotation(shown and St.OPEN_TURN or 0)
        row.picked:SetShown(picked)
        row.name:SetText(zone.name)
        row.sub:SetText(ZoneSub(zone))
        row.cost:SetText(zone.open > 0 and Cost(zone.cost, zone.unpriced) or "")
        row:SetAlpha((zone.open > 0 or zone.skipped > 0) and 1 or DONE_ALPHA)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", zoneList, "RIGHT")
        row:Show()
        y = y + ZONE_ROW_H
        if shown then y, n = DrawWrits(zone, y, n) end
    end
    for i = #zones + 1, #zoneRows do zoneRows[i]:Hide() end
    for i = n + 1, #writRows do writRows[i]:Hide() end
    zoneList:SetHeight(math.max(1, y))
    if ask[1] then
        Items.OnLoaded(ask, Page.Draw)
        wipe(ask)
    end
end

local function DrawSummary()
    local count, writs, rep, cost, unpriced = 0, 0, 0, 0, 0
    for _, zone in ipairs(zones) do
        if Writs.IsPicked(zone.map) and zone.open > 0 then
            count, writs, rep = count + 1, writs + zone.open, rep + zone.rep
            cost, unpriced = cost + zone.cost, unpriced + zone.unpriced
        end
    end
    summary:SetText(count > 0 and TEXT_PICKED:format(count, writs, rep, Cost(cost, unpriced)) or TEXT_PICK)
    Enable(planButton, count > 0)
    Enable(clearButton, next(Writs.Picked()) ~= nil)
end

local function Fit()
    local layers = C_Map.GetMapArtLayers(continent)
    local info = layers and layers[LAYER]
    if not info then return end
    local roomW = main:GetWidth()
    local roomH = main:GetHeight() - MAP_HEAD_H - St.TAB_H - GAP * 2
    local scale = math.min(roomW / info.layerWidth, roomH / info.layerHeight)
    canvas:SetSize(info.layerWidth * scale, info.layerHeight * scale)
    return info, scale
end

local function DrawTiles(info, scale)
    local textures = C_Map.GetMapArtLayerTextures(continent, LAYER) or {}
    local cols = math.ceil(info.layerWidth / info.tileWidth)
    local rows = math.ceil(info.layerHeight / info.tileHeight)
    local w, h, n = info.tileWidth * scale, info.tileHeight * scale, 0
    for row = 1, rows do
        for col = 1, cols do
            n = n + 1
            local tile = tiles[n]
            if not tile then
                tile = canvas:CreateTexture(nil, "BACKGROUND")
                tiles[n] = tile
            end
            tile:SetTexture(textures[(row - 1) * cols + col], nil, nil, "TRILINEAR")
            tile:SetSize(w, h)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", (col - 1) * w, -(row - 1) * h)
            tile:Show()
        end
    end
    for i = n + 1, #tiles do tiles[i]:Hide() end
end

local function MarkerEnter(marker)
    ZoneTip(marker, marker.zone)
end

local function NewMarker()
    local marker = CreateFrame("Button", nil, canvas)
    marker:SetSize(MARKER, MARKER)
    marker.ring = marker:CreateTexture(nil, "ARTWORK")
    marker.ring:SetAllPoints()
    marker.ring:SetTexture(St.ROUND)
    marker.ring:SetVertexColor(0, 0, 0, 1)
    marker.dot = marker:CreateTexture(nil, "OVERLAY")
    marker.dot:SetPoint("TOPLEFT", MARKER_RING, -MARKER_RING)
    marker.dot:SetPoint("BOTTOMRIGHT", -MARKER_RING, MARKER_RING)
    marker.dot:SetTexture(St.ROUND)
    marker.count = ns.Font(marker, SMALL_SIZE, "OUTLINE", T.fg, true)
    marker.count:SetPoint("CENTER", 0, 0)
    marker:SetScript("OnClick", function(self)
        Toggle(self.zone)
        MarkerEnter(self)
    end)
    marker:SetScript("OnEnter", MarkerEnter)
    marker:SetScript("OnLeave", GameTooltip_Hide)
    return marker
end

local function DrawMarkers(width, height)
    local n = 0
    for _, zone in ipairs(zones) do
        if zone.continent == continent and zone.cx then
            n = n + 1
            local marker = markers[n] or NewMarker()
            markers[n] = marker
            marker.zone = zone
            local picked = Writs.IsPicked(zone.map)
            local c = picked and T.accent or T.fg
            marker.dot:SetVertexColor(c.r, c.g, c.b, picked and 1 or IDLE_FILL)
            marker.count:SetText(zone.open)
            marker:SetAlpha(zone.open > 0 and 1 or DONE_ALPHA)
            marker:SetFrameLevel(canvas:GetFrameLevel() + 3)
            marker:ClearAllPoints()
            marker:SetPoint("CENTER", canvas, "TOPLEFT", zone.cx * width, -zone.cy * height)
            marker:Show()
        end
    end
    for i = n + 1, #markers do markers[i]:Hide() end
end

local function OnContinent(stop)
    if Writs.Continent(stop[2]) ~= continent then return end
    local left, right, top, bottom = C_Map.GetMapRectOnMap(stop[2], continent)
    if not left then return end
    return left + (right - left) * stop[3] / 100, top + (bottom - top) * stop[4] / 100
end

local function Dot(n)
    local dot = stops[n]
    if not dot then
        dot = canvas:CreateTexture(nil, "OVERLAY", nil, 1)
        dot:SetTexture(St.ROUND)
        dot:SetSize(STOP, STOP)
        stops[n] = dot
    end
    return dot
end

local function Line(n)
    local line = lines[n]
    if not line then
        line = canvas:CreateLine(nil, "ARTWORK")
        line:SetThickness(LINE_THICK)
        lines[n] = line
    end
    return line
end

local function DrawRoute(width, height)
    local plan = Plan.Current("writs")
    if plan ~= pathPlan or plan and #plan.orders ~= pathLeft then
        path, pathPlan, pathLeft = plan and Route.Path(plan) or {}, plan, plan and #plan.orders
    end
    local gold = St.GOLD_RGB
    local dots, segments, lastX, lastY = 0, 0, nil, nil
    for _, stop in ipairs(path) do
        local x, y = OnContinent(stop)
        if x then
            x, y = x * width, -y * height
            dots = dots + 1
            local dot = Dot(dots)
            dot:SetVertexColor(gold.r, gold.g, gold.b, 1)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", canvas, "TOPLEFT", x, y)
            dot:Show()
            if lastX then
                segments = segments + 1
                local line = Line(segments)
                line:SetColorTexture(gold.r, gold.g, gold.b, LINE_ALPHA)
                line:SetStartPoint("TOPLEFT", canvas, lastX, lastY)
                line:SetEndPoint("TOPLEFT", canvas, x, y)
                line:Show()
            end
        end
        lastX, lastY = x, y
    end
    for i = dots + 1, #stops do stops[i]:Hide() end
    for i = segments + 1, #lines do lines[i]:Hide() end
end

local function PlanLine(plan)
    if not plan then return noPlan and TEXT_NO_PLAN or "" end
    local reward = 0
    for _, order in ipairs(plan.orders) do reward = reward + order.reward end
    local text = TEXT_PLANNED:format(#plan.orders, reward)
    if plan.unpriced and plan.unpriced > 0 then text = text .. " " .. TEXT_UNPRICED:format(plan.unpriced) end
    return text
end

local function DrawMap()
    local info, scale
    if continent then info, scale = Fit() end
    canvas:SetShown(info ~= nil)
    nameText:SetText(continent and Writs.MapName(continent) or "")
    local plan = Plan.Current("writs")
    subText:SetText(PlanLine(plan))
    routeButton:SetShown(plan ~= nil)
    clearPlanButton:SetShown(plan ~= nil)
    if not info then return end
    DrawTiles(info, scale)
    local width, height = canvas:GetSize()
    DrawMarkers(width, height)
    DrawRoute(width, height)
end

local function ContinentItems()
    local items, seen = {}, {}
    for _, zone in ipairs(zones) do
        local id = zone.cx and zone.continent
        if id and not seen[id] then
            seen[id] = true
            items[#items + 1] = { key = id, label = Writs.MapName(id) }
        end
    end
    table.sort(items, function(a, b) return a.label < b.label end)
    return items
end

local function PickContinent(items)
    for _, item in ipairs(items) do
        if item.key == continent then return end
    end
    local here = C_Map.GetBestMapForUnit("player")
    local mine = here and Writs.Continent(here)
    continent = items[1] and items[1].key
    for _, item in ipairs(items) do
        if item.key == mine then continent = mine end
    end
end

function Page.Draw()
    if not active then return end
    local found = Writs.Zones()
    zones = found or {}
    zoneNote:SetShown(found == nil)
    zoneNote:SetText(TEXT_NOT_READY)
    local items = ContinentItems()
    PickContinent(items)
    Parts.SetTabs(continentTabs, items)
    Parts.PaintTabs(continentTabs, continent)
    DrawZones()
    DrawSummary()
    DrawMap()
end

local function ContinentPicked(key)
    continent = key
    Page.Draw()
end

local function PlanClicked()
    noPlan = not Plan.Make("writs", 0, Plan.ZONES, Writs.Picked())
    Page.Draw()
end

local function ClearClicked()
    Writs.Clear()
    noPlan = false
    Page.Draw()
end

local function RouteClicked()
    local plan = Plan.Current("writs")
    if plan then Route.Start(plan) end
end

local function ClearPlanClicked()
    Plan.Clear()
    Page.Draw()
end

local function BuildZones()
    zonePane = CreateFrame("Frame", nil, page)
    zonePane:SetPoint("TOPLEFT")
    zonePane:SetPoint("BOTTOMLEFT")
    zonePane:SetWidth(ZONES_W)
    Panel(zonePane)
    local title = ns.Font(zonePane, St.TITLE_SIZE, nil, T.fg, true)
    title:SetPoint("TOPLEFT", ROW_IN, -ROW_IN)
    title:SetText(TEXT_TITLE)
    summary = ns.Font(zonePane, SMALL_SIZE, nil, T.muted)
    summary:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -SUB_GAP)
    summary:SetPoint("RIGHT", -ROW_IN, 0)
    summary:SetJustifyH("LEFT")
    local foot = CreateFrame("Frame", nil, zonePane)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(FOOT_H)
    planButton = ns.Button(foot, TEXT_PLAN, PLAN_W, BUTTON_H, PlanClicked)
    ns.PrimaryButton(planButton)
    planButton:SetPoint("LEFT", ROW_IN, 0)
    clearButton = ns.Button(foot, TEXT_CLEAR, CLEAR_W, BUTTON_H, ClearClicked)
    clearButton:SetPoint("RIGHT", -ROW_IN, 0)
    zoneScroll = ns.UI.SlimScroll(zonePane)
    zoneScroll:SetPoint("TOPLEFT", 0, -HEAD_H)
    zoneScroll:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", -(St.SCROLLBAR + SCROLL_IN), 0)
    zoneList = CreateFrame("Frame", nil, zoneScroll)
    zoneList:SetWidth(ZONES_W - St.SCROLLBAR - SCROLL_IN)
    zoneList:SetHeight(1)
    zoneScroll:SetScrollChild(zoneList)
    zoneNote = ns.Font(zonePane, SMALL_SIZE, nil, T.muted)
    zoneNote:SetPoint("TOPLEFT", ROW_IN, -HEAD_H)
    zoneNote:SetPoint("RIGHT", -ROW_IN, 0)
    zoneNote:SetJustifyH("LEFT")
end

local function BuildMain()
    main = CreateFrame("Frame", nil, page)
    main:SetPoint("TOPLEFT", ZONES_W + PANE_GAP, 0)
    main:SetPoint("BOTTOMRIGHT")
    local head = CreateFrame("Frame", nil, main)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(MAP_HEAD_H)
    nameText = ns.Font(head, St.TITLE_SIZE, nil, T.fg, true)
    nameText:SetPoint("TOPLEFT")
    subText = ns.Font(head, SMALL_SIZE, nil, T.muted)
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -SUB_GAP)
    routeButton = ns.Button(head, TEXT_ROUTE, ROUTE_W, BUTTON_H, RouteClicked)
    ns.PrimaryButton(routeButton)
    routeButton:SetPoint("TOPRIGHT")
    clearPlanButton = ns.Button(head, TEXT_CLEAR_PLAN, PLAN_W, BUTTON_H, ClearPlanClicked)
    clearPlanButton:SetPoint("RIGHT", routeButton, "LEFT", -GAP, 0)
    subText:SetPoint("RIGHT", clearPlanButton, "LEFT", -GAP, 0)
    subText:SetJustifyH("LEFT")
    continentTabs = Parts.Tabs(main, MAP_W, {}, ContinentPicked, true)
    continentTabs:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -GAP)
    continentTabs:SetPoint("RIGHT")
    canvas = CreateFrame("Frame", nil, main)
    canvas:SetPoint("TOP", continentTabs, "BOTTOM", 0, -GAP)
    canvas:SetClipsChildren(true)
    ns.Border(canvas, St.BORDER_RGB)
end

local function Redraw()
    Page.Draw()
end

function Page.Build(parent)
    page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    BuildZones()
    BuildMain()
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", Redraw)
    Plan.OnChange(Redraw)
end

function Page.Show()
    page:Show()
    active = true
    for _, event in ipairs(EVENTS) do events:RegisterEvent(event) end
    Page.Draw()
end

function Page.Hide()
    page:Hide()
    active = false
    events:UnregisterAllEvents()
end
