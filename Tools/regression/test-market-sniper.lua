-- Run with Lua 5.1 from the repository root: The Market's Sniper. Started, it reads the whole auction house page by
-- page whenever the auction house is free, keeps the items at or under the set share of their median price (or, with
-- Vendor Flips, under what a vendor pays), optionally only Watch List items, checks each one's live listings for the
-- cheapest others are selling, and reads it all again after a pause. A find stays while its lowest price is the same.
-- Buying is one press through Purchase: an auction at its buyout, a commodity at the game's quote when it is no dearer.
-- It waits while a purchase is out, stops when another search takes its place, when it is turned off or the auction
-- house closes.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local function wipe(t) for k in pairs(t) do t[k] = nil end return t end

local settings = { sniper = true, sniperPercent = 50, sniperWatchOnly = false, sniperVendor = false,
    sniperSound = false }
local medians, sells, watched, keyInfo, commodities, items = {}, {}, {}, {}, {}, {}
local browse, full = {}, true
local sent, calls, timers, sounds = {}, {}, {}, 0
local ready, money = true, 100000
local registry = {}
local settingListeners = {}

local function Frame()
    local f = {}
    function f:RegisterEvent(event)
        registry[event] = registry[event] or {}
        registry[event][self] = true
    end
    function f:UnregisterAllEvents()
        for _, set in pairs(registry) do set[self] = nil end
    end
    function f:SetScript(_, fn) self.onEvent = fn end
    return f
end

local function Fire(event, ...)
    local list = {}
    for frame in pairs(registry[event] or {}) do list[#list + 1] = frame end
    for _, frame in ipairs(list) do frame.onEvent(frame, event, ...) end
end

local function Listening(event)
    return next(registry[event] or {}) ~= nil
end

local function RunTimers(delay)
    local pending = timers
    timers = {}
    for _, timer in ipairs(pending) do
        if timer.delay == delay then timer.fn() else timers[#timers + 1] = timer end
    end
end

local function Key(id, level)
    return { itemID = id, itemLevel = level or 0, itemSuffix = 0, battlePetSpeciesID = 0 }
end

local function Set(key, value)
    settings[key] = value
    for _, fn in ipairs(settingListeners) do fn(key, value) end
end

local ns = {
    AuctionMedianList = function() return medians end,
    Market = {
        C = { SEARCH_TIMEOUT = 5, BUY_TIMEOUT = 15, MAX_ROWS = 50 },
        Settings = {
            Get = function(key) return settings[key] end,
            OnChange = function(fn) settingListeners[#settingListeners + 1] = fn end,
        },
        PanelsOn = function() return true end,
        Watch = { Target = function(id) return watched[id] end },
    },
}

local AH = {
    IsThrottledMessageSystemReady = function() return ready end,
    SendBrowseQuery = function(query) sent[#sent + 1] = { browse = query } end,
    SearchForFavorites = function() end,
    SearchForItemKeys = function() end,
    RequestMoreBrowseResults = function() sent[#sent + 1] = { more = true } end,
    HasFullBrowseResults = function() return full end,
    GetBrowseResults = function() return browse end,
    GetItemKeyInfo = function(key) return keyInfo[key.itemID] end,
    SendSearchQuery = function(key, sorts, own)
        sent[#sent + 1] = { item = key.itemID, level = key.itemLevel, sort = sorts[1].sortOrder, own = own }
    end,
    GetNumCommoditySearchResults = function(id) return #(commodities[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return commodities[id][i] end,
    GetNumItemSearchResults = function(key) return #(items[key.itemID] or {}) end,
    GetItemSearchResultInfo = function(key, i) return items[key.itemID][i] end,
    StartCommoditiesPurchase = function(id, quantity) calls[#calls + 1] = { "start", id, quantity } end,
    ConfirmCommoditiesPurchase = function(id, quantity) calls[#calls + 1] = { "confirm", id, quantity } end,
    CancelCommoditiesPurchase = function() calls[#calls + 1] = { "cancel" } end,
    PlaceBid = function(auctionID, price) calls[#calls + 1] = { "bid", auctionID, price } end,
}

local env = setmetatable({
    _G = { NaowhForever = ns },
    Enum = {
        AuctionHouseSortOrder = { Price = 0, Name = 1, Buyout = 4 },
        AuctionHouseFilter = { PoorQuality = 1, CommonQuality = 2, UncommonQuality = 3, RareQuality = 4,
            EpicQuality = 5, LegendaryQuality = 6 },
    },
    CreateFrame = Frame,
    C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end },
    GetMoney = function() return money end,
    C_AuctionHouse = AH,
    C_Item = { GetItemInfo = function(id) return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, sells[id] end },
    PlaySound = function() sounds = sounds + 1 end,
    SOUNDKIT = { RAID_WARNING = 8959 },
    hooksecurefunc = function(t, name, fn)
        local orig = t[name]
        t[name] = function(...)
            local r = orig(...)
            fn(...)
            return r
        end
    end,
    wipe = wipe,
}, { __index = _G })
env._G = env
env.NaowhForever = ns
for _, path in ipairs({ "NaowhForever_Market/Purchase.lua", "NaowhForever_Market/Sniper.lua" }) do
    local fn = assert(loadfile(path))
    setfenv(fn, env)
    fn()
end
local Sniper = ns.Market.Sniper
local changes = 0
Sniper.OnChange(function() changes = changes + 1 end)

local function Row(id, price, level)
    return { itemKey = Key(id, level), minPrice = price, totalQuantity = 1, containsOwnerItem = false }
end

local function Commodity(price, quantity, own)
    return { unitPrice = price, quantity = quantity, numOwnerItems = own or 0 }
end

local function Auction(id, buyout, quantity, own)
    return { auctionID = id, buyoutAmount = buyout, quantity = quantity, containsOwnerItem = own or false }
end

local function Last(list)
    return list[#list] or {}
end

-- 104: a herb, a commodity; 501: a sword, sold as auctions; 105: priced fairly; 106: sells to a vendor for 30;
-- 107: no median and no vendor price; 108: kind not known yet.
medians[104], medians[105], medians[501], medians[108] = 100, 100, 200, 100
sells[106] = 30
keyInfo[104], keyInfo[501], keyInfo[105], keyInfo[106] = { isCommodity = true }, { isCommodity = false },
    { isCommodity = true }, { isCommodity = true }

check("off, it listens for nothing", not Listening("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") and not Sniper.Running())
check("and says so", Sniper.State() == "stopped")

ready = false
Sniper.Start()
check("started while the auction house is busy, it waits", #sent == 0 and Sniper.Running()
    and Sniper.State() == "reading")
ready = true
Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
check("then reads the whole auction house, every quality, cheapest first", #sent == 1 and sent[1].browse
    and sent[1].browse.searchString == "" and #sent[1].browse.filters == 6 and sent[1].browse.sorts[1].sortOrder == 0)

browse, full = { Row(104, 40), Row(105, 80), Row(106, 20) }, false
Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check("a first page asks for the next", Last(sent).more and select(2, Sniper.State()) == 3)
full = true
Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { Row(501, 90, 25), Row(107, 1), Row(108, 10) })
check("the last page goes on to check the cheap ones", Sniper.State() == "checking")
check("one search at a time", #sent == 3)

local function Answer()
    local s = Last(sent)
    if s.item == 104 then return Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 104) end
    if s.item == 501 then return Fire("ITEM_SEARCH_RESULTS_UPDATED", Key(501, 25)) end
end

commodities[104] = { Commodity(40, 5, 2), Commodity(45, 3), Commodity(60, 10) }
items[501] = { Auction(9001, 80, 1, true), Auction(9002, 180, 2), Auction(9003, 95, 1) }
local first = Last(sent)
check("a commodity is searched by price and an auction by buyout, apart from your own",
    (first.item == 104 and first.sort == 0 or first.item == 501 and first.sort == 4 and first.level == 25) and first.own)
check("an item at the share, an item over it, a vendor price unasked for, one with no price, one of unknown kind: two to check",
    first.item == 104 or first.item == 501)
Answer()
check("the second follows the first's answer", #sent == 4 and Last(sent).item ~= first.item)
Answer()
check("then it rests", Sniper.State() == "resting" and select(2, Sniper.State()) == 6)
check("two found", #Sniper.hits == 2)
local herb, sword
for _, hit in ipairs(Sniper.hits) do
    if hit.itemID == 104 then herb = hit else sword = hit end
end
check("the herb: every unit others sell up to its limit, cheapest first", herb.count == 6 and herb.cost == 255
    and herb.unit == 45 and herb.commodity)
check("the sword: the cheapest others sell for one, not your own", sword.auctionID == 9002 and sword.cost == 180
    and sword.unit == 90 and sword.count == 2)
check("each with its share of the median", Sniper.Percent(herb) == 45 and Sniper.Percent(sword) == 45)
check("and no vendor profit", Sniper.Profit(herb) == nil)
check("no sound unless asked", sounds == 0)

local before = #sent
RunTimers(5)
check("an answered search's timer does nothing", #sent == before and #Sniper.hits == 2)
RunTimers(2)
check("after the pause it reads the house again", #sent == before + 1 and Last(sent).browse)

Set("sniperVendor", true)
Set("sniperSound", true)
commodities[106] = { Commodity(20, 4), Commodity(29, 1), Commodity(31, 9) }
browse, full = { Row(104, 40), Row(106, 20) }, true
Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check("a find at the same price is not searched again; Vendor Flips adds one", Last(sent).item == 106)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 106)
check("the sword, gone from the house, is dropped", #Sniper.hits == 2 and Sniper.hits[1] == herb)
local flip = Sniper.hits[2]
check("a vendor flip takes what sells under the vendor", flip.count == 5 and flip.cost == 109 and flip.unit == 29)
check("with its profit for each", Sniper.Profit(flip) == 1)
check("and a find plays a sound", sounds == 1)

RunTimers(2)
local reading = #sent
Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check("a round with nothing new rests at once", #sent == reading and Sniper.State() == "resting")

Sniper.Buy(herb)
check("Buy on a commodity asks the game's price for all of it", Last(calls)[1] == "start" and Last(calls)[2] == 104
    and Last(calls)[3] == 6)
check("and says it is buying", Sniper.State() == "buying")
RunTimers(2)
check("the next round waits for the purchase", Last(sent) ~= nil and #sent == reading)
Sniper.Buy(flip)
check("one purchase at a time", Last(calls)[1] == "start" and #calls == 1)
Fire("COMMODITY_PRICE_UPDATED", 104, 255)
check("a quote no dearer is confirmed in the same press", Last(calls)[1] == "confirm" and Last(calls)[3] == 6)
Fire("COMMODITY_PURCHASE_SUCCEEDED")
check("bought, it leaves the list and the round goes on", #Sniper.hits == 1 and Sniper.hits[1] == flip
    and Last(sent).browse and #sent == reading + 1)

Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
Sniper.Buy(flip)
Fire("COMMODITY_PRICE_UPDATED", 106, 500)
check("a dearer quote is let go and the find dropped", Last(calls)[1] == "cancel" and #Sniper.hits == 0)
check("a find bought is searched again when the house still has it", Last(sent).item == 104)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 104)
check("and comes back", #Sniper.hits == 1 and Sniper.hits[1].itemID == 104 and Sniper.State() == "resting")

Sniper.hits[2] = sword
money = 100
Sniper.Buy(sword)
check("a find you cannot pay for is not bought", Last(calls)[1] == "cancel")
money = 100000
Sniper.Buy(sword)
check("an auction is bought at its buyout in one press", Last(calls)[1] == "bid" and Last(calls)[2] == 9002
    and Last(calls)[3] == 180)
Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9002)
check("and leaves the list", #Sniper.hits == 1)

Set("sniperVendor", false)
Set("sniperWatchOnly", true)
watched[501] = 1000
RunTimers(2)
browse, full = { Row(104, 10), Row(501, 20, 25) }, true
Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check("Watch List Only checks only watched items", Last(sent).item == 501)
local timedOut = #sent
RunTimers(5)
check("an unanswered search is given up and the round rests", #sent == timedOut and Sniper.State() == "resting")

RunTimers(2)
AH.SendBrowseQuery({ searchString = "linen" })
check("another search stops it and says why", not Sniper.Running() and Sniper.State() == "replaced"
    and not Listening("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"))

Sniper.Start()
check("started again, it reads again", Sniper.Running() and Last(sent).browse)
Set("sniper", false)
check("turned off, it stops", not Sniper.Running())
Set("sniper", true)

Sniper.Start()
Sniper.hits[1] = herb
Fire("AUCTION_HOUSE_CLOSED")
check("leaving the auction house stops it and forgets its finds", not Sniper.Running() and #Sniper.hits == 0)
check("it told its view each time", changes > 0)

print(("test-market-sniper: %d checks passed"):format(checks))
