-- Sniper.lua: the auction house read again and again while Sniper runs, its listings at or under a share of their median price or under what a vendor pays, and buying one with a press (Market.Sniper).
local ns = _G.NaowhForever

local GetItemInfo = C_Item.GetItemInfo

local Market = ns.Market
local C = Market.C
local S = Market.Settings
local Purchase, Watch = Market.Purchase, Market.Watch

local PERCENT = 100
local SELL_PRICE = 11
local ROUND_DELAY = 2
local MAX_CHECKS = 10
local MAX_HITS = 50
local SEARCH_BUDGET = 60
local SEARCH_WINDOW = 60
local SOUND_CHANNEL = "Master"
local KEY_FORMAT = "%d:%d:%d:%d"
local QUERY = {
    searchString = "",
    sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false },
        { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } },
    filters = { Enum.AuctionHouseFilter.PoorQuality, Enum.AuctionHouseFilter.CommonQuality,
        Enum.AuctionHouseFilter.UncommonQuality, Enum.AuctionHouseFilter.RareQuality,
        Enum.AuctionHouseFilter.EpicQuality, Enum.AuctionHouseFilter.LegendaryQuality },
}
local COMMODITY_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
local ITEM_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }
local EVENTS = { "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED" }

local hits, cheap, checks, skip, listeners = {}, {}, {}, {}, {}
local events, hooked, step, waiting, sending, buying, stopped
local read = 0
local gen = 0
local spent = 0

local Sniper = { hits = hits }
Market.Sniper = Sniper

local function Changed()
    for _, fn in ipairs(listeners) do fn() end
end

function Sniper.OnChange(fn)
    listeners[#listeners + 1] = fn
end

function Sniper.On()
    return Market.PanelsOn() and S.Get("sniper") == true
end

local function KeyOf(key)
    return KEY_FORMAT:format(key.itemID, key.itemLevel or 0, key.itemSuffix or 0, key.battlePetSpeciesID or 0)
end

local function Vendor(itemID)
    local sell = select(SELL_PRICE, GetItemInfo(itemID))
    if sell and sell > 0 then return sell end
end

local function Limit(itemID, medians)
    local value = medians and medians[itemID]
    local most = value and math.floor(value * S.Get("sniperPercent") / PERCENT)
    local sell = S.Get("sniperVendor") and Vendor(itemID)
    if sell then most = math.max(most or 0, sell - 1) end
    return most, value, sell
end

local function Read(rows)
    local medians = ns.AuctionMedianList and ns.AuctionMedianList()
    local only = S.Get("sniperWatchOnly")
    for i = 1, #rows do
        local row = rows[i]
        local key, price = row.itemKey, row.minPrice
        if price > 0 and (not only or Watch.Target(key.itemID)) then
            local limit, value, sell = Limit(key.itemID, medians)
            if limit and price <= limit then
                cheap[KeyOf(key)] = { key = key, price = price, limit = limit, value = value, sell = sell }
            end
        end
    end
    read = read + #rows
end

local Send, Next

local function TimedOut(sendGen)
    if sendGen ~= gen or not step or step == "rest" then return end
    if step == "check" then table.remove(checks, 1) end
    Next()
end

local function Retry(sendGen)
    if sendGen == gen and waiting then Send() end
end

local function Refund()
    spent = spent - 1
end

local function BlizzardBuying()
    local ah = _G.AuctionHouseFrame
    if not ah:IsVisible() or ah:GetAlpha() == 0 then return false end
    local mode = ah:GetDisplayMode()
    return mode == AuctionHouseFrameDisplayMode.ItemBuy or mode == AuctionHouseFrameDisplayMode.CommoditiesBuy
end

function Send()
    if not step or step == "rest" then return end
    gen = gen + 1
    local sendGen = gen
    if Purchase.Busy() or BlizzardBuying() then
        waiting = true
        C_Timer.After(C.SEARCH_RETRY, function() Retry(sendGen) end)
        return
    end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then
        waiting = true
        return
    end
    waiting = false
    if step == "browse" then
        sending = true
        C_AuctionHouse.SendBrowseQuery(QUERY)
        sending = false
    elseif step == "more" then
        C_AuctionHouse.RequestMoreBrowseResults()
    else
        local check = checks[1]
        spent = spent + 1
        C_Timer.After(SEARCH_WINDOW, Refund)
        C_AuctionHouse.SendSearchQuery(check.key, check.commodity and COMMODITY_SORTS or ITEM_SORTS, true)
    end
    C_Timer.After(C.SEARCH_TIMEOUT, function() TimedOut(sendGen) end)
end

local function Round(roundGen)
    if roundGen ~= gen or step ~= "rest" then return end
    step, read = "browse", 0
    wipe(cheap)
    Send()
    Changed()
end

local function Rest()
    step = "rest"
    gen = gen + 1
    local roundGen = gen
    C_Timer.After(ROUND_DELAY, function() Round(roundGen) end)
    Changed()
end

local function HitAt(id)
    for i, hit in ipairs(hits) do
        if hit.id == id then return i, hit end
    end
end

local function Drop(id)
    local i = HitAt(id)
    if i then table.remove(hits, i) end
end

local function Kind(entry)
    local info = C_AuctionHouse.GetItemKeyInfo(entry.key)
    return info and info.isCommodity
end

local function Prune()
    for i = #hits, 1, -1 do
        local hit = hits[i]
        local entry = cheap[hit.id]
        if not entry or entry.price ~= hit.seen then table.remove(hits, i) end
    end
    for id, price in pairs(skip) do
        local entry = cheap[id]
        if not entry or entry.price ~= price then skip[id] = nil end
    end
end

local function Checks()
    wipe(checks)
    for id, entry in pairs(cheap) do
        if #checks >= MAX_CHECKS then break end
        if not HitAt(id) and skip[id] ~= entry.price then
            local commodity = Kind(entry)
            if commodity ~= nil then
                entry.id, entry.commodity = id, commodity
                checks[#checks + 1] = entry
            end
        end
    end
end

function Next()
    if step == "browse" or step == "more" then
        Checks()
        step = "check"
    end
    if checks[1] and spent < SEARCH_BUDGET then
        Send()
        return Changed()
    end
    Rest()
end

local function Paged()
    if C_AuctionHouse.HasFullBrowseResults() then
        Prune()
        return Next()
    end
    step = "more"
    Send()
    Changed()
end

local function ReadCommodities(check)
    local count, cost, top = 0, 0, nil
    local itemID = check.key.itemID
    for i = 1, math.min(C_AuctionHouse.GetNumCommoditySearchResults(itemID), C.MAX_ROWS) do
        local result = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if not result or result.unitPrice > check.limit then break end
        local others = result.quantity - (result.numOwnerItems or 0)
        if others > 0 then count, cost, top = count + others, cost + others * result.unitPrice, result.unitPrice end
    end
    if count == 0 then return end
    return { count = count, cost = cost, unit = top }
end

local function ReadItems(check)
    local best
    for i = 1, math.min(C_AuctionHouse.GetNumItemSearchResults(check.key), C.MAX_ROWS) do
        local result = C_AuctionHouse.GetItemSearchResultInfo(check.key, i)
        local buyout = result and result.buyoutAmount
        if buyout and result.quantity > 0 and not result.containsOwnerItem then
            local unit = buyout / result.quantity
            if unit <= check.limit and (not best or unit < best.unit) then
                best = { count = result.quantity, cost = buyout, unit = unit, auctionID = result.auctionID }
            end
        end
    end
    return best
end

local function Checked(check, hit)
    table.remove(checks, 1)
    if hit and #hits < MAX_HITS then
        hit.id, hit.key, hit.itemID, hit.commodity = check.id, check.key, check.key.itemID, check.commodity
        hit.seen, hit.value, hit.sell = check.price, check.value, check.sell
        hits[#hits + 1] = hit
        if S.Get("sniperSound") then PlaySound(SOUNDKIT.RAID_WARNING, SOUND_CHANNEL) end
    elseif not hit then
        skip[check.id] = check.price
    end
    Next()
end

local function OnEvent(_, event, arg)
    if event == "AUCTION_HOUSE_CLOSED" then return Sniper.Stop(true) end
    if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if waiting then Send() end
        return
    end
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        if step ~= "browse" then return end
        Read(C_AuctionHouse.GetBrowseResults())
        return Paged()
    end
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if step ~= "more" then return end
        Read(arg)
        return Paged()
    end
    if event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        if step == "browse" or step == "more" then Next() end
        return
    end
    local check = step == "check" and checks[1]
    if not check then return end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        if check.commodity and arg == check.key.itemID then Checked(check, ReadCommodities(check)) end
    elseif not check.commodity and KeyOf(arg) == check.id then
        Checked(check, ReadItems(check))
    end
end

local function OnOtherBrowse()
    if sending or not step then return end
    Sniper.Stop()
    stopped = "replaced"
    Changed()
end

function Sniper.Start()
    if step then return end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    if not hooked then
        hooked = true
        hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", OnOtherBrowse)
        hooksecurefunc(C_AuctionHouse, "SearchForFavorites", OnOtherBrowse)
        hooksecurefunc(C_AuctionHouse, "SearchForItemKeys", OnOtherBrowse)
    end
    for _, event in ipairs(EVENTS) do events:RegisterEvent(event) end
    stopped = nil
    step = "rest"
    Round(gen)
end

function Sniper.Stop(forget)
    if events then events:UnregisterAllEvents() end
    step, waiting, buying, stopped = nil, false, nil, nil
    gen = gen + 1
    wipe(checks)
    wipe(cheap)
    wipe(skip)
    if forget then wipe(hits) end
    Changed()
end

function Sniper.Running()
    return step ~= nil
end

function Sniper.State()
    if not step then return stopped or "stopped" end
    if buying or Purchase.Busy() then return "buying" end
    if step == "check" then return "checking", #checks end
    if step == "rest" then return "resting", read end
    return "reading", read
end

function Sniper.Percent(hit)
    if hit.value then return math.floor(hit.unit * PERCENT / hit.value + 0.5) end
end

function Sniper.Profit(hit)
    if hit.sell and hit.unit < hit.sell then return hit.sell - math.ceil(hit.unit) end
end

local owner = {}

local function Resume()
    buying = nil
    if waiting then Send() end
    Changed()
end

function owner.onQuote(itemID, count, total)
    if buying and buying.itemID == itemID and buying.count == count and total <= buying.cost then
        Purchase.Confirm()
        return Changed()
    end
    if buying then Drop(buying.id) end
    Purchase.Drop()
    Resume()
end

function owner.onDone()
    if buying then Drop(buying.id) end
    Resume()
end

function Sniper.Buy(hit)
    if buying or Purchase.Busy() or not HitAt(hit.id) or hit.cost > GetMoney() then return end
    buying = hit
    local started
    if hit.commodity then
        started = Purchase.Quote(hit.itemID, hit.count, hit.unit, owner)
    else
        started = Purchase.Item(hit.auctionID, hit.cost, hit.itemID, owner, hit.count)
    end
    if not started then buying = nil end
    Changed()
end

S.OnChange(function()
    wipe(skip)
    if step and not Sniper.On() then Sniper.Stop() end
end)
