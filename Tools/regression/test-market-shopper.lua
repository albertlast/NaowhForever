-- Run with Lua 5.1 from the repository root: The Market's shopper for a Crates & Writs plan. It checks the live
-- listings of what the plan still needs one search at a time, waiting while the auction house is busy and asking
-- again when a search goes unanswered; it buys commodities cheapest first and auctions no bigger than the need, only
-- within the step over the cheapest listing, and confirms the game's quote when it is no dearer than that. A price
-- over its usual one or up since first seen, or a dearer quote, takes a second click after a moment. What it buys
-- comes off the listings; a failed buy is checked again and any rise over the price clicked then takes a second click, one confirmed but never
-- answered is held back; leaving the auction house stops it all.
-- A writ's goods wait while the writ is not listed or still checked, and the writ while its goods are not.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local function wipe(t) for k in pairs(t) do t[k] = nil end return t end

local settings = { shopperStep = 20, shopperLimit = 50 }
local scan, keyInfo, commodities, items = {}, {}, {}, {}
local sent, calls, timers = {}, {}, {}
local ready, money, clock = true, 100000, 0
local registry = {}
local planChanged
local plan = { left = {}, toBuy = {} }
local current = plan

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

local function RunTimers()
    local pending = timers
    timers = {}
    for _, fn in ipairs(pending) do fn() end
end

local ns = {
    AuctionPrice = function(id) return scan[id] end,
    Market = {
        C = { SEARCH_TIMEOUT = 5, BUY_TIMEOUT = 15, MAX_ROWS = 50 },
        Settings = { Get = function(key) return settings[key] end },
        Plan = {
            ToBuy = function(_, out)
                wipe(out)
                for _, item in ipairs(plan.toBuy) do
                    if plan.left[item] > 0 then out[#out + 1] = item end
                end
                return 0, false
            end,
            Left = function(_, item) return plan.left[item] end,
            Current = function() return current end,
            OnChange = function(fn) planChanged = fn end,
        },
    },
}

local env = setmetatable({
    _G = { NaowhForever = ns },
    Enum = { AuctionHouseSortOrder = { Price = 0, Buyout = 4 } },
    CreateFrame = Frame,
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end },
    GetTime = function() return clock end,
    GetMoney = function() return money end,
    C_AuctionHouse = {
        IsThrottledMessageSystemReady = function() return ready end,
        MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
        GetItemKeyInfo = function(key) return keyInfo[key.itemID] end,
        SendSearchQuery = function(key, sorts) sent[#sent + 1] = { item = key.itemID, sort = sorts[1].sortOrder } end,
        GetNumCommoditySearchResults = function(id) return #(commodities[id] or {}) end,
        GetCommoditySearchResultInfo = function(id, i) return commodities[id][i] end,
        GetNumItemSearchResults = function(key) return #(items[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, i) return items[key.itemID][i] end,
        StartCommoditiesPurchase = function(id, quantity, unit)
            calls[#calls + 1] = { "start", id, quantity, unit }
        end,
        ConfirmCommoditiesPurchase = function(id, quantity) calls[#calls + 1] = { "confirm", id, quantity } end,
        CancelCommoditiesPurchase = function() calls[#calls + 1] = { "cancel" } end,
        PlaceBid = function(auctionID, price) calls[#calls + 1] = { "bid", auctionID, price } end,
    },
    wipe = wipe,
}, { __index = _G })
env._G = env
env.NaowhForever = ns
for _, path in ipairs({ "NaowhForever_Market/Purchase.lua", "NaowhForever_Market/Shopper.lua" }) do
    local fn = assert(loadfile(path))
    setfenv(fn, env)
    fn()
end
local Shopper, Purchase = ns.Market.Shopper, ns.Market.Purchase
local changes = 0
Shopper.OnChange(function() changes = changes + 1 end)
local boughtLog = {}
Purchase.OnBought(function(item, count)
    boughtLog[#boughtLog + 1] = item .. "x" .. count
    if plan.left[item] then plan.left[item] = math.max(0, plan.left[item] - count) end
end)

local function Commodity(price, quantity, own)
    return { unitPrice = price, quantity = quantity, numOwnerItems = own or 0 }
end

local function Auction(id, buyout, quantity, own)
    return { auctionID = id, buyoutAmount = buyout, quantity = quantity, containsOwnerItem = own or false }
end

local function Last()
    return calls[#calls] or {}
end

-- 104: a herb, a commodity; 501: a writ, sold as auctions; 52: goods whose kind is not known yet
plan.toBuy, plan.left = { 104, 501, 52 }, { [104] = 20, [501] = 2, [52] = 1 }
keyInfo[104], keyInfo[501] = { isCommodity = true }, { isCommodity = false }

check("not started, it listens for nothing", not Listening("COMMODITY_SEARCH_RESULTS_UPDATED"))
check("first it asks to check every price", select(1, Shopper.Step(plan)) == "check"
    and select(2, Shopper.Step(plan)) == 3)
ready = false
Shopper.Buy(plan)
check("checking waits while the auction house is busy", #sent == 0 and Shopper.Step(plan) == "checking"
    and Shopper.State(104, 20) == "checking")
ready = true
Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
check("then searches one item at a time, a commodity by price", #sent == 1 and sent[1].item == 104
    and sent[1].sort == 0)

commodities[104] = { Commodity(100, 12, 2), Commodity(115, 5), Commodity(130, 10) }
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 104)
check("an answer sends the next search, an auction item by buyout", #sent == 2 and sent[2].item == 501
    and sent[2].sort == 4)
local state, count, cost, all, total, listed = Shopper.State(104, 20)
check("commodities are taken cheapest first, yours left out, up to the step over the cheapest",
    state == "ready" and count == 15 and cost == 1000 + 575 and all == 15 and total == 1575 and listed == 25)
check("the goods whose kind is not known wait for it", Shopper.State(52, 1) == "checking")

items[501] = { Auction(1, 300, 3), Auction(2, 220, 1), Auction(3, 230, 1, true), Auction(4, 260, 1), Auction(5, 900, 1) }
Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 501 })
local _, n, price, need, totalCost, shown, lot = Shopper.State(501, 2)
check("auctions go cheapest each, not yours, none bigger than the need", n == 1 and price == 220 and lot.auctionID == 2
    and need == 2 and totalCost == 480 and shown == 6)
check("with nothing left to search the queue is idle", #sent == 2)

keyInfo[52] = { isCommodity = true }
Fire("ITEM_KEY_ITEM_INFO_RECEIVED", 52)
check("once its kind is known it is searched", #sent == 3 and sent[3].item == 52)
RunTimers()
check("an unanswered search is asked again", #sent == 4 and sent[4].item == 52)
RunTimers()
RunTimers()
check("and after three tries is unchecked again", #sent == 5 and Shopper.State(52, 1) == "unknown"
    and Shopper.Step(plan) == "check")
Shopper.Check(plan)
commodities[52] = {}
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 52)
check("checked again, an empty answer is not listed", #sent == 6 and sent[6].item == 52
    and Shopper.State(52, 1) == "none")

local step, item, many, price2, auction = Shopper.Step(plan)
check("the next buy is the first item with a price", step == "buy" and item == 104 and many == 15 and price2 == 1575
    and auction == nil)
local cost2, missing = Shopper.Totals(plan)
check("the whole list at today's prices, with what is not listed", cost2 == 1575 + 480 and missing == 1)

Shopper.Buy(plan)
check("a commodity buy asks the game for its price", Last()[1] == "start" and Last()[2] == 104 and Last()[3] == 15
    and Last()[4] == 105 and Shopper.Step(plan) == "busy")
Fire("COMMODITY_PRICE_UPDATED", 105, 1575)
check("a quote no dearer than the listings is confirmed", Last()[1] == "confirm" and Last()[3] == 15)
Fire("COMMODITY_PURCHASE_SUCCEEDED")
check("what is bought counts for the plan", boughtLog[1] == "104x15" and plan.left[104] == 5)
state, count, cost = Shopper.State(104, 5)
check("and comes off the listings", state == "ready" and count == 5 and cost == 650)

step, item = Shopper.Step(plan)
check("the step went up from the price first seen, so it waits for a second click", step == "buy" and item == 104
    and Shopper.Risk(104, 5) == "raised")
Shopper.Buy(plan)
check("the first click only arms it", Shopper.Armed(104) and not Shopper.Ready() and Last()[1] == "confirm")
Shopper.Buy(plan)
check("a second click too soon does nothing", Last()[1] == "confirm")
clock = 1
Shopper.Buy(plan)
check("a moment later it buys", Last()[1] == "start" and Last()[3] == 5 and not Shopper.Armed(104))
Fire("COMMODITY_PRICE_UPDATED", 140, 700)
local quote = Shopper.Quoted()
check("a dearer quote waits for a second click", Shopper.Step(plan) == "quoted" and quote.total == 700
    and quote.cost == 650 and Last()[1] == "start")
Shopper.Buy(plan)
check("not before a moment has passed", Last()[1] == "start")
clock = 2
Shopper.Buy(plan)
check("then confirms it", Last()[1] == "confirm" and Last()[3] == 5)
Fire("COMMODITY_PURCHASE_FAILED")
check("a failed buy checks the price again", Shopper.State(104, 5) == "checking" and sent[#sent].item == 104)
commodities[104] = { Commodity(130, 10) }
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 104)

step, item = Shopper.Step(plan)
check("checked again at the price you said yes to, it buys without asking", step == "buy" and item == 104
    and Shopper.Risk(104, 5) == nil)
scan[501] = 100
plan.left[104] = 0
step, item, _, _, auction = Shopper.Step(plan)
check("over half again its usual price it waits for a second click", step == "buy" and item == 501
    and auction.auctionID == 2 and Shopper.Risk(501, 2) == "usual")
Shopper.Buy(plan)
clock = 3
Shopper.Buy(plan)
check("which bids on that auction for its buyout", Last()[1] == "bid" and Last()[2] == 2 and Last()[3] == 220)
Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 2)
check("bought, it counts and comes off", boughtLog[#boughtLog] == "501x1" and plan.left[501] == 1)
step, _, _, price2, auction = Shopper.Step(plan)
check("a price you said yes to does not ask again", step == "buy" and auction.auctionID == 4 and price2 == 260
    and Shopper.Risk(501, 1) == nil)
Shopper.Buy(plan)
check("within the step it bids straight away", Last()[1] == "bid" and Last()[2] == 4)
Fire("AUCTION_HOUSE_SHOW_ERROR")
check("an auction gone before the bid lands checks the price again", Shopper.State(501, 1) == "checking"
    and sent[#sent].item == 501)
items[501] = { Auction(8, 300, 1), Auction(5, 900, 1) }
Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 501 })
step, _, _, price2, auction = Shopper.Step(plan)
check("any rise over the price you clicked, even within the step, is named", step == "buy" and price2 == 300
    and auction.auctionID == 8 and Shopper.Risk(501, 1) == "missed" and not Shopper.Armed(501))
Shopper.Buy(plan)
check("so the next click only arms it", Last()[1] == "bid" and Last()[2] == 4 and Shopper.Armed(501))
clock = 4
Shopper.Buy(plan)
check("a moment later it bids at the new price", Last()[1] == "bid" and Last()[2] == 8 and Last()[3] == 300)
Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 8)
plan.left[501] = 1

money = 100
check("more than your gold is not bought", Shopper.Step(plan) == "poor")
money = 100000
Purchase.Quote(999, 1, 10)
check("while another buy is under way it waits", Shopper.Step(plan) == "busy")
Purchase.Drop()

Shopper.Recheck(501)
check("a recheck searches again", Shopper.State(501, 1) == "checking" and sent[#sent].item == 501)
Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 501 })
plan.left[501], plan.left[52] = 0, 0
check("with nothing left to buy it says so", Shopper.Step(plan) == "empty")
plan.left[52] = 1
check("with only unlisted goods left it is done", Shopper.Step(plan) == "done")

plan.left[104] = 5
Shopper.Buy(plan)
Fire("COMMODITY_PRICE_UPDATED", 130, 650)
RunTimers()
check("a confirmed buy the game never answers is held back, not bought again", Last()[1] == "confirm"
    and Shopper.State(104, 5) == "unsure" and Shopper.Step(plan) == "done" and plan.left[104] == 5)
Shopper.Recheck(104)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 104)
check("until its price is checked again", Shopper.State(104, 5) == "ready")
Shopper.Buy(plan)
Fire("COMMODITY_PRICE_UPDATED", 200, 2000)
check("a quote is waiting", Shopper.Quoted() ~= nil)
Fire("AUCTION_HOUSE_CLOSED")
check("leaving the auction house drops the quote and forgets the prices", Last()[1] == "cancel"
    and Shopper.Quoted() == nil and Shopper.State(104, 5) == "unknown")
check("and stops listening", not Listening("COMMODITY_SEARCH_RESULTS_UPDATED") and not Listening("PLAYER_MONEY"))

Shopper.Check(plan)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 104)
check("checked again it has prices", Shopper.State(104, 5) == "ready")
current = nil
planChanged()
check("a plan cleared stops it too", Shopper.State(104, 5) == "unknown" and changes > 0)

-- 602: goods two writs need, two each; 601 and 603: the writs, sold as auctions
plan = { kind = "writs", toBuy = { 602, 601, 603 }, left = { [601] = 1, [602] = 4, [603] = 1 },
    buy = { [601] = 1, [602] = 4, [603] = 1 },
    orders = { { id = 601, goods = 602, count = 2 }, { id = 603, goods = 602, count = 2 } } }
current = plan
keyInfo[601], keyInfo[602], keyInfo[603] = { isCommodity = false }, { isCommodity = true }, { isCommodity = false }
commodities[602] = { Commodity(50, 10) }
items[601], items[603] = {}, { Auction(7, 400, 1) }
Shopper.Check(plan)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 602)
check("goods listed wait while their writs are still checked", Shopper.State(602, 4) == "ready"
    and Shopper.Held(plan, 602) == 4 and Shopper.Step(plan) == "checking")
Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 601 })
Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 603 })
step, item, many = Shopper.Step(plan)
check("goods whose writ is not listed are held back, the rest bought", Shopper.State(601, 1) == "none"
    and Shopper.Held(plan, 602) == 2 and step == "buy" and item == 602 and many == 2)
Shopper.Recheck(602)
commodities[602] = {}
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 602)
check("a writ whose goods are not listed is held back too", Shopper.Held(plan, 603) == 1
    and Shopper.Step(plan) == "done")
plan.left[602] = 0
step, item = Shopper.Step(plan)
check("with the goods in hand the writ is bought", Shopper.Held(plan, 603) == 0 and step == "buy" and item == 603)
plan.kind = "crates"
plan.left[602] = 4
check("crates are never held", Shopper.Held(plan, 603) == 0)
plan.kind, plan.left[602], plan.buy[602] = "writs", 2, 2
plan.orders[1].buyGoods, plan.orders[2].buyGoods = 0, 2
Shopper.Recheck(602)
commodities[602] = { Commodity(50, 10) }
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 602)
step, item, many = Shopper.Step(plan)
check("goods in your bags cover the writ that waits, so the other writ's are still bought",
    Shopper.Held(plan, 602) == 0 and step == "buy" and item == 602 and many == 2)
plan.orders[1].buyGoods, plan.orders[2].buyGoods = 1, 1
local cost3, missing3 = Shopper.Totals(plan)
check("goods only partly held are priced for the rest", Shopper.Held(plan, 602) == 1 and cost3 == 50 + 400
    and missing3 == 1)

print(("test-market-shopper: %d checks passed"):format(checks))
