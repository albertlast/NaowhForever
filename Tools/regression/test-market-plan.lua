-- Run with Lua 5.1 from the repository root: The Market's plan for Crates & Writs. Writs you carry go in first, then
-- the least gold per rep up to the amount, each writ once, none handed in today or of the other side;
-- Fastest keeps to the zones already in the plan unless that costs much more; crates repeat the best one, each using
-- goods you hold once. The plan counts what is left to buy as you buy it, prices it against its own prices, takes
-- hand-ins off and logs the run with what you spent at the auction house and what each Coin Pouch paid.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local prices, counts, bankCounts, done = {}, {}, {}, {}
local money, ahShown = 100000, true
local character = {}
local frames, hooks, applies = {}, {}, {}
local now, clock = 1000, 0
local bought

local function wipe(t) for k in pairs(t) do t[k] = nil end return t end

local ns = {
    AuctionPrice = function(id) return prices[id] end,
    AuctionHouseShown = function() return ahShown end,
    OnApply = function(fn) applies[#applies + 1] = fn end,
    Shared = { CharacterData = function(key, create)
        if not character[key] and create then character[key] = {} end
        return character[key]
    end },
    WritRequests = { [501] = 51, [502] = 52, [503] = 53, [504] = 54, [505] = 55 },
    WaylaidCrates = { [601] = { { 61, 10 } }, [602] = { { 62, 5 }, { 63, 2 } } },
    Market = {
        WRIT_REP = { [501] = 75, [502] = 75, [503] = 200, [504] = 125, [505] = 75 },
        WRIT_QUEST = { [501] = 9501, [502] = 9502, [503] = 9503, [504] = 9504, [505] = 9505 },
        WRIT_POUCH = { [501] = 701, [502] = 701, [503] = 703, [504] = 702, [505] = 701 },
        WRIT_SIDE = { [505] = "Alliance" },
        CRATE_FAVOR = { [601] = 10, [602] = 20 },
        CRATE_QUEST = { [601] = 9601, [602] = 9602 },
        ORDER_NPC = { [9501] = 801, [9502] = 802, [9503] = 803, [9504] = 801, [9505] = 805,
            [9601] = { Horde = 900, Alliance = 901 }, [9602] = { Horde = 900, Alliance = 901 } },
        ORDER_NPCS = { [801] = { 10, 1, 1, "A" }, [802] = { 20, 1, 1, "B" }, [803] = { 10, 2, 2, "C" },
            [805] = { 30, 1, 1, "E" }, [900] = { 40, 5, 5, "Dokimi" } },
        Orders = { On = function() return true end },
        Purchase = { OnBought = function(fn) bought = fn end },
        Settings = { OnChange = function() end },
    },
}

local env = setmetatable({
    _G = { NaowhForever = ns },
    C_Item = { GetItemCount = function(id, bank) return (counts[id] or 0) + (bank and bankCounts[id] or 0) end },
    C_QuestLog = { IsQuestFlaggedCompleted = function(quest) return done[quest] == true end },
    C_Container = { GetContainerItemID = function(bag, slot) return bag * 100 + slot end },
    CreateFrame = function()
        local f = { events = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:UnregisterEvent(e) self.events[e] = nil end
        function f:UnregisterAllEvents() wipe(self.events) end
        function f:SetScript(_, fn) self.onEvent = fn end
        frames[#frames + 1] = f
        return f
    end,
    hooksecurefunc = function(_, name, fn) hooks[name] = fn end,
    UnitFactionGroup = function() return "Horde" end,
    GetMoney = function() return money end,
    time = function() return now end,
    GetTime = function() return clock end,
    wipe = wipe,
}, { __index = _G })
local fn = assert(loadfile("NaowhForever_Market/Plan.lua"))
setfenv(fn, env)
fn()
local Plan = ns.Market.Plan
local events = frames[1]
local function Fire(event, ...) events.onEvent(events, event, ...) end
local changes = 0
Plan.OnChange(function() changes = changes + 1 end)
applies[1]()

local function Ids(plan)
    local ids = {}
    for i, order in ipairs(plan.orders) do ids[i] = order.id end
    return table.concat(ids, ",")
end

-- writs: 501 costs 100 + 10, 502 100 + 30, 503 100 + 200, 504 100 + 100 (same customer as 501), 505 Alliance only
prices = { [501] = 100, [502] = 100, [503] = 100, [504] = 100, [505] = 1, [51] = 10, [52] = 30, [53] = 200, [54] = 100,
    [55] = 1 }
check("nothing to plan without an amount or a writ you carry", Plan.Make("writs", 0, Plan.CHEAPEST) == nil
    and Plan.Current() == nil)
local plan = Plan.Make("writs", 150, Plan.CHEAPEST)
check("the least gold per rep up to the amount", Ids(plan) == "501,503" and plan.reward == 275)
check("none of the other side", not Ids(plan):find("505"))
check("kept as the plan", Plan.Current("writs") == plan and Plan.Current("crates") == nil)

counts[504] = 1
plan = Plan.Make("writs", 0, Plan.CHEAPEST)
check("a writ you carry goes in, priced for its goods only", Ids(plan) == "504" and plan.cost == 100)
check("each order keeps how many of its writ and goods it buys", plan.orders[1].buyID == 0
    and plan.orders[1].buyGoods == 1)
check("and the old plan, with nothing handed in, logs no run", #Plan.Runs() == 0)
plan = Plan.Make("writs", 200, Plan.CHEAPEST)
check("and its customer's other writs can still go in", Ids(plan) == "504,501")
counts[504] = nil

done[9501] = true
plan = Plan.Make("writs", 300, Plan.CHEAPEST)
check("a writ handed in today is left out, not its customer's others", Ids(plan) == "503,504")
done[9501] = nil

prices[53] = 30
plan = Plan.Make("writs", 100, Plan.CHEAPEST)
check("the least per rep, one bigger writ when it is cheaper", Ids(plan) == "503")
prices[52], prices[53], prices[54] = 20, 230, 1000
plan = Plan.Make("writs", 150, Plan.FASTEST)
check("fastest stays in a zone it already visits when it costs not much more", Ids(plan) == "501,503")
plan = Plan.Make("writs", 150, Plan.CHEAPEST)
check("which cheapest does not", Ids(plan) == "501,502")
prices[53] = 400
plan = Plan.Make("writs", 150, Plan.FASTEST)
check("nor fastest when it costs much more", Ids(plan) == "501,502")
plan = Plan.Make("writs", 0, Plan.ZONES, { [10] = true })
check("picked zones take every open writ there, whatever the amount", Ids(plan) == "501,503,504"
    and plan.unpriced == 0)
prices[53] = nil
counts[502] = 1
plan = Plan.Make("writs", 0, Plan.ZONES, { [10] = true })
check("one with no price is left out and counted, a writ you carry from elsewhere goes in",
    Ids(plan) == "502,501,504" and plan.unpriced == 1)
Plan.Skip(504)
check("a writ is left out per character", Plan.Skipped(504) and character.marketWritSkip[504] == true)
plan = Plan.Make("writs", 0, Plan.ZONES, { [10] = true })
check("a writ left out stays out of a zone plan", Ids(plan) == "502,501" and plan.unpriced == 1)
counts[504] = 1
plan = Plan.Make("writs", 0, Plan.ZONES, { [10] = true })
check("unless you carry it", Ids(plan) == "502,504,501")
counts[502], counts[504] = nil, nil
Plan.Skip(504)
Plan.Skip(501)
prices[53] = 400
plan = Plan.Make("writs", 150, Plan.CHEAPEST)
check("and out of a plan to an amount", Ids(plan) == "502,503" and not Plan.Skipped(504))
Plan.Skip(501)
ns.Market.ORDER_NPC[9503] = nil
plan = Plan.Make("writs", 0, Plan.ZONES, { [Plan.UNKNOWN] = true })
check("writs with no known customer are planned as a zone of their own", Ids(plan) == "503")
ns.Market.ORDER_NPC[9503] = 803

-- crates: 601 needs 10 of 61, 602 needs 5 of 62 or 2 of 63
prices = { [601] = 50, [602] = 500, [61] = 5, [62] = 100, [63] = 1000 }
bankCounts[61] = 12
plan = Plan.Make("crates", 30, Plan.CHEAPEST)
check("crates repeat the best one", Ids(plan) == "601,601,601" and plan.reward == 30)
check("goods you hold count once", plan.orders[1].cost == 50 and plan.orders[2].cost == 90
    and plan.orders[3].cost == 100)
check("what to buy: the crates and the goods past what you hold", plan.buy[601] == 3 and plan.buy[61] == 18
    and plan.price[61] == 5)

check("a huge amount stops at a plan's size", #Plan.Make("crates", 999999, Plan.CHEAPEST).orders == 40)
plan = Plan.Make("crates", 30, Plan.CHEAPEST)
local list = {}
local total = Plan.ToBuy(plan, list)
check("left to buy, priced from your scans", #list == 2 and list[1] == 61 and list[2] == 601
    and total == 18 * 5 + 3 * 50)
bought(61, 4)
check("bought at the auction house counts while it waits in the mailbox", Plan.Left(plan, 61) == 14
    and Plan.Wanted(61) == 14 and Plan.Wanted(62) == nil)
counts[61] = 10
check("buying counts off what is left", Plan.Left(plan, 61) == 8)
counts[61] = 0
check("using it later does not count it back", Plan.Left(plan, 61) == 8)
check("a price at or under the plan's", select(2, Plan.Against(plan, 61)) == "under")
prices[61] = 5.4
check("a little over", select(2, Plan.Against(plan, 61)) == "near")
prices[61] = 9
check("well over", select(2, Plan.Against(plan, 61)) == "over")

check("a plan listens for hand-ins and gold", events.events.QUEST_TURNED_IN and events.events.PLAYER_MONEY)
money = 90000
Fire("PLAYER_MONEY")
check("gold spent at the auction house counts", plan.spent == 10000)
ahShown = false
money = 80000
Fire("PLAYER_MONEY")
check("gold spent elsewhere does not", plan.spent == 10000)
local before = changes
Fire("QUEST_TURNED_IN", 9601)
check("a hand-in takes one order off", #plan.orders == 2 and #plan.done == 1 and plan.done[1].id == 601
    and changes == before + 1)
counts[61] = 8
check("goods bought after a hand-in that used held ones count", Plan.Left(plan, 61) == 0)
Fire("QUEST_TURNED_IN", 1234)
check("another quest does nothing", #plan.orders == 2)
now = 1600
Fire("QUEST_TURNED_IN", 9601)
Fire("QUEST_TURNED_IN", 9601)
check("the last hand-in ends the plan", Plan.Current() == nil)
local run = Plan.Runs()[1]
check("and logs the run", run and run.kind == "crates" and run.reward == 30 and run.spent == 10000 and #run.done == 3
    and run.ended - run.began == 600)
check("with nothing left to listen for", not events.events.QUEST_TURNED_IN and not events.events.PLAYER_MONEY)

counts[501], prices[51] = 1, 10
check("a plan of the writ you carry", Plan.Make("writs", 0, Plan.CHEAPEST) ~= nil)
Fire("QUEST_TURNED_IN", 9501)
check("a writ handed in keeps its pouch", Plan.Current() == nil and Plan.Runs()[1].done[1].pouch == 701)
hooks.UseContainerItem(7, 1)
money = money - 200
Fire("PLAYER_MONEY")
check("gold leaving first is not the pouch", Plan.Runs()[1].done[1].paid == nil)
money = money + 3500
Fire("PLAYER_MONEY")
local paid = Plan.Runs()[1].done[1].paid
check("opening its Coin Pouch records what it paid", paid == 3500)
check("and averages the pouch for the next plan", Plan.PouchAverage(501) == 3500 and Plan.PouchAverage(503) == nil)
hooks.UseContainerItem(7, 1)
clock = 10
money = money + 900
Fire("PLAYER_MONEY")
check("gold long after opening a pouch is not its", Plan.PouchAverage(501) == 3500)
plan = Plan.Make("writs", 0, Plan.CHEAPEST)
check("a plan's Coin Pouches, from what yours paid", Plan.Pouches(plan) == 3500)
Plan.Clear()
check("clearing with nothing handed in logs nothing", Plan.Current() == nil and #Plan.Runs() == 2)
check("and keeps the old runs newest first", Plan.Runs()[1].kind == "writs" and Plan.Runs()[2].kind == "crates")

ns.WritRequests = nil
check("without QoL's data there is no plan", Plan.Make("writs", 100, Plan.CHEAPEST) == nil)

print(("test-market-plan: %d checks passed"):format(checks))
