-- Writs.lua: the Craftsman's Writs by zone with what each zone's open ones cost and give, the zones picked for a plan, and the writs you carry with what each still needs and the rank they bring (Market.Writs).
local ns = _G.NaowhForever

local GetItemCount = C_Item.GetItemCount

local Market = ns.Market

local STORE = "marketWritZones"
local PERCENT = 100
local FACTIONS = { Alliance = 2586, Horde = 2587 }
local CONTINENT = Enum.UIMapType.Continent
local RANKS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }
local TEXT_UNKNOWN = ns.L("Customer Unknown")

local UNKNOWN = Market.Plan.UNKNOWN

local Writs = { UNKNOWN = UNKNOWN }
Market.Writs = Writs

local continents, names = {}, { [UNKNOWN] = TEXT_UNKNOWN }

local function Price(item)
    return ns.AuctionPrice and ns.AuctionPrice(item)
end

function Writs.Picked()
    return ns.Shared.CharacterData(STORE) or {}
end

function Writs.IsPicked(map)
    return Writs.Picked()[map] == true
end

function Writs.Toggle(map)
    local picked = ns.Shared.CharacterData(STORE, true)
    picked[map] = not picked[map] or nil
end

function Writs.Clear()
    wipe(Writs.Picked())
end

function Writs.Continent(map)
    local found = continents[map]
    if found == nil then
        local info = C_Map.GetMapInfo(map)
        while info and info.mapType ~= CONTINENT do
            info = info.parentMapID and info.parentMapID > 0 and C_Map.GetMapInfo(info.parentMapID) or nil
        end
        found = info and info.mapID or false
        continents[map] = found
    end
    return found or nil
end

function Writs.MapName(map)
    local name = names[map]
    if not name then
        local info = C_Map.GetMapInfo(map)
        name = info and info.name or tostring(map)
        names[map] = name
    end
    return name
end

local function Add(zone, writ, item, spot)
    zone.writs[#zone.writs + 1] = writ
    if spot then zone.x, zone.y, zone.spots = zone.x + spot[2], zone.y + spot[3], zone.spots + 1 end
    if not Market.Plan.WritOpen(writ) then
        zone.done = zone.done + 1
        return
    end
    zone.list[#zone.list + 1] = writ
    local cost, unpriced = 0, 0
    for _, id in ipairs({ writ, item }) do
        if GetItemCount(id, true) == 0 then
            local price = Price(id)
            if price then cost = cost + price else unpriced = unpriced + 1 end
        end
    end
    zone.costs[writ], zone.unpricedBy[writ] = cost, unpriced
    if Market.Plan.Skipped(writ) then
        zone.skipped = zone.skipped + 1
        return
    end
    zone.open, zone.rep = zone.open + 1, zone.rep + Market.WRIT_REP[writ]
    if spot then zone.takers[spot[4]] = (zone.takers[spot[4]] or 0) + 1 end
    zone.cost, zone.unpriced = zone.cost + cost, zone.unpriced + unpriced
end

local function Place(zone)
    table.sort(zone.list)
    if zone.spots == 0 then return end
    zone.continent = Writs.Continent(zone.map)
    local left, right, top, bottom
    if zone.continent then left, right, top, bottom = C_Map.GetMapRectOnMap(zone.map, zone.continent) end
    if not left then return end
    zone.cx = left + (right - left) * zone.x / zone.spots / PERCENT
    zone.cy = top + (bottom - top) * zone.y / zone.spots / PERCENT
end

local function Each(zone)
    if zone.rep > 0 and (zone.cost > 0 or zone.unpriced == 0) then return zone.cost / zone.rep end
end

local function Better(a, b)
    if (a.map == UNKNOWN) ~= (b.map == UNKNOWN) then return b.map == UNKNOWN end
    if (a.open > 0) ~= (b.open > 0) then return a.open > 0 end
    local ea, eb = Each(a), Each(b)
    if (ea ~= nil) ~= (eb ~= nil) then return ea ~= nil end
    if ea and ea ~= eb then return ea < eb end
    return a.name < b.name
end

-- Your side's writs by the zone their customer stands in, the best gold per rep first, those with no known customer last.
function Writs.Zones()
    local requests = ns.WritRequests
    if not requests then return end
    local zones, byMap, side = {}, {}, UnitFactionGroup("player")
    for writ, item in pairs(requests) do
        local who = Market.Plan.Customer(writ)
        local spot = who and Market.ORDER_NPCS[who]
        local only = Market.WRIT_SIDE[writ]
        if Market.WRIT_REP[writ] and not (only and only ~= side) then
            local map = spot and spot[1] or UNKNOWN
            local zone = byMap[map]
            if not zone then
                zone = { map = map, name = Writs.MapName(map), writs = {}, list = {}, takers = {}, costs = {}, unpricedBy = {},
                    open = 0, done = 0, skipped = 0, rep = 0, cost = 0, unpriced = 0, x = 0, y = 0, spots = 0 }
                byMap[map], zones[#zones + 1] = zone, zone
            end
            Add(zone, writ, item, spot)
        end
    end
    for _, zone in ipairs(zones) do Place(zone) end
    table.sort(zones, Better)
    return zones
end

local function Taken(writ)
    return C_QuestLog.IsOnQuest(Market.WRIT_QUEST[writ]) == true
end

local function Carried(writ)
    return Market.WRIT_REP[writ] ~= nil and not Market.Plan.WritDone(writ)
        and (GetItemCount(writ) > 0 or Taken(writ))
end

local function ByZone(a, b)
    local ma, mb = Market.Plan.WritMap(a), Market.Plan.WritMap(b)
    if ma ~= mb then
        if not (ma and mb) then return ma ~= nil end
        return Writs.MapName(ma) < Writs.MapName(mb)
    end
    return a < b
end

function Writs.Held(out)
    wipe(out)
    for writ in pairs(Market.WRIT_QUEST) do
        if Carried(writ) then out[#out + 1] = writ end
    end
    table.sort(out, ByZone)
    return out
end

-- Goods: "bags", "bank", "mail" (bought for the plan and not yet taken from the mailbox) or "none".
function Writs.State(writ)
    local requests = ns.WritRequests
    local item = requests and requests[writ]
    local goods = "none"
    if item and GetItemCount(item) > 0 then
        goods = "bags"
    elseif item and GetItemCount(item, true) > 0 then
        goods = "bank"
    elseif item and Market.Plan.Waiting(item) then
        goods = "mail"
    end
    return Taken(writ), goods
end

function Writs.NextToOpen(held)
    for _, writ in ipairs(held) do
        if GetItemCount(writ) > 0 and not Taken(writ) then return writ end
    end
end

function Writs.TimeLeft(writ)
    if not Taken(writ) then return end
    local total, elapsed = C_QuestLog.GetTimeAllowed(Market.WRIT_QUEST[writ])
    if total and total > 0 then return math.max(0, total - (elapsed or 0)) end
end

function Writs.Rep(held)
    local rep = 0
    for _, writ in ipairs(held) do rep = rep + Market.WRIT_REP[writ] end
    return rep
end

function Writs.RankAfter(data, gain)
    local value, rank = data.currentStanding + gain, data.reaction
    while RANKS[rank + 1] and value >= RANKS[rank + 1] do rank = rank + 1 end
    return rank
end

function Writs.Standing()
    local faction = FACTIONS[UnitFactionGroup("player")]
    return faction and C_Reputation.GetFactionDataByID(faction)
end
