-- Plan.lua: a plan to earn an amount of reputation from Craftsman's Writs or Merchant's Favor from Waylaid Crates, what it still needs bought, and a log of each run with what it cost and what the Coin Pouches paid (Market.Plan).
local ns = _G.NaowhForever

local GetItemCount = C_Item.GetItemCount

local Market = ns.Market

local STORE = "marketPlan"
local SKIP = "marketWritSkip"
local RUNS_KEPT = 20
local MAX_ORDERS = 40
local POUCH_WAIT = 5
local FASTEST_LIMIT = 1.5
local PRICE_SLACK = 1.1

local Plan = { CHEAPEST = "cheapest", FASTEST = "fastest", ZONES = "zones", UNKNOWN = 0 }
Market.Plan = Plan

local events = CreateFrame("Frame")
local listeners = {}
local pouches, hooked, pending, money

local function Mine(create)
    local mine = ns.Shared.CharacterData(STORE, create)
    if mine then mine.runs = mine.runs or {} end
    return mine
end

local function Price(item)
    return ns.AuctionPrice and ns.AuctionPrice(item)
end

local function Changed()
    for _, fn in ipairs(listeners) do fn() end
end

function Plan.OnChange(fn)
    listeners[#listeners + 1] = fn
end

function Plan.Current(kind)
    local mine = Mine()
    local plan = mine and mine.plan
    if plan and (not kind or plan.kind == kind) then return plan end
end

function Plan.Runs()
    local mine = Mine()
    return mine and mine.runs or {}
end

local function Taker(quest)
    local npc = Market.ORDER_NPC[quest]
    if type(npc) == "table" then return npc[UnitFactionGroup("player")] end
    return npc
end

function Plan.Customer(writ)
    return Taker(Market.WRIT_QUEST[writ])
end

function Plan.Collector()
    local _, quest = next(Market.CRATE_QUEST)
    return Taker(quest)
end

function Plan.WritDone(writ)
    return C_QuestLog.IsQuestFlaggedCompleted(Market.WRIT_QUEST[writ]) == true
end

function Plan.WritMap(writ)
    local who = Plan.Customer(writ)
    local spot = who and Market.ORDER_NPCS[who]
    return spot and spot[1]
end

local function Have(pool, item, bank)
    if pool[item] == nil then pool[item] = GetItemCount(item, bank) end
    return pool[item]
end

local function Cost(id, bundles, pool)
    local cost = 0
    if Have(pool, id) == 0 then
        cost = Price(id)
        if not cost then return end
    end
    local best, goods, count
    for _, bundle in ipairs(bundles) do
        local item, need = bundle[1], bundle[2]
        local missing = math.max(0, need - Have(pool, item, true))
        local price = missing == 0 and 0 or Price(item)
        if price and (not best or price * missing < best) then best, goods, count = price * missing, item, need end
    end
    if not best then return end
    return cost + best, goods, count
end

local function Take(plan, pool, item, count)
    local held = math.min(Have(pool, item, true), count)
    pool[item] = pool[item] - held
    if count > held then
        plan.buy[item] = (plan.buy[item] or 0) + count - held
        plan.price[item] = Price(item)
    end
    return count - held
end

local function Add(plan, pool, order)
    order.buyID = Take(plan, pool, order.id, 1)
    order.buyGoods = Take(plan, pool, order.goods, order.count)
    plan.orders[#plan.orders + 1] = order
    plan.cost, plan.reward = plan.cost + order.cost, plan.reward + order.reward
end

function Plan.Skipped(writ)
    local skipped = ns.Shared.CharacterData(SKIP)
    return skipped ~= nil and skipped[writ] == true
end

function Plan.Skip(writ)
    local skipped = ns.Shared.CharacterData(SKIP, true)
    skipped[writ] = not skipped[writ] or nil
end

function Plan.WritOpen(writ)
    local side = Market.WRIT_SIDE[writ]
    return Market.WRIT_REP[writ] ~= nil and not (side and side ~= UnitFactionGroup("player"))
        and not Plan.WritDone(writ)
end

local function Candidates(kind, requests, crates, maps)
    local found = {}
    if kind == "writs" then
        for writ, item in pairs(requests) do
            local wanted = not Plan.Skipped(writ) and (not maps or maps[Plan.WritMap(writ) or Plan.UNKNOWN])
            if Plan.WritOpen(writ) and (wanted or GetItemCount(writ) > 0) then
                found[#found + 1] = { id = writ, bundles = { { item, 1 } }, reward = Market.WRIT_REP[writ],
                    quest = Market.WRIT_QUEST[writ], who = Plan.Customer(writ), key = writ }
            end
        end
    else
        for crate, bundles in pairs(crates) do
            if Market.CRATE_FAVOR[crate] then
                found[#found + 1] = { id = crate, bundles = bundles, reward = Market.CRATE_FAVOR[crate],
                    quest = Market.CRATE_QUEST[crate], repeats = true }
            end
        end
    end
    table.sort(found, function(a, b) return a.id < b.id end)
    return found
end

local function Map(order)
    local spot = order.who and Market.ORDER_NPCS[order.who]
    return spot and spot[1]
end

local function Order(candidate, cost, goods, count)
    return { id = candidate.id, quest = candidate.quest, reward = candidate.reward, cost = cost, goods = goods,
        count = count, who = candidate.who, key = candidate.key }
end

local function Pick(candidates, pool, used, maps, fastest)
    local low, near
    for _, c in ipairs(candidates) do
        if c.repeats or not used[c.key] then
            local cost, goods, count = Cost(c.id, c.bundles, pool)
            local each = cost and cost / c.reward
            if each then
                if not low or each < low.each then low = { c = c, each = each, cost = cost, goods = goods, count = count } end
                local map = fastest and Map(c)
                if map and maps[map] and (not near or each < near.each) then
                    near = { c = c, each = each, cost = cost, goods = goods, count = count }
                end
            end
        end
    end
    local pick = near and near.each <= low.each * FASTEST_LIMIT and near or low
    if pick then return Order(pick.c, pick.cost, pick.goods, pick.count) end
end

local function Use(plan, pool, used, maps, order)
    Add(plan, pool, order)
    if order.key then used[order.key] = true end
    local map = Map(order)
    if map then maps[map] = true end
end

local function Finish(mine)
    if not mine.plan then return end
    local plan = mine.plan
    mine.plan = nil
    if #plan.done == 0 then return end
    local reward, cost = 0, 0
    for _, done in ipairs(plan.done) do reward, cost = reward + done.reward, cost + done.cost end
    table.insert(mine.runs, 1, { kind = plan.kind, mode = plan.mode, target = plan.target, began = plan.began,
        ended = time(), reward = reward, cost = cost, spent = plan.spent, pouch = plan.pouch, done = plan.done })
    for i = #mine.runs, RUNS_KEPT + 1, -1 do mine.runs[i] = nil end
end

-- With picked zones (a table of world map IDs) the plan takes every open writ there it can price, whatever the amount.
function Plan.Make(kind, target, mode, picked)
    local requests = ns.WritRequests
    if not requests then return end
    local crates = ns.WaylaidCrates
    if not crates then return end
    local zones = mode == Plan.ZONES and picked or nil
    local plan = { kind = kind, mode = mode, target = target, orders = {}, buy = {}, price = {}, start = {},
        peak = {}, bought = {}, cost = 0, reward = 0, spent = 0, pouch = 0, done = {}, began = time() }
    local pool, used, maps = {}, {}, {}
    local candidates = Candidates(kind, requests, crates, zones)
    for _, c in ipairs(candidates) do
        while Have(pool, c.id) > 0 and (c.repeats or not used[c.key]) do
            local cost, goods, count = Cost(c.id, c.bundles, pool)
            if not cost then break end
            Use(plan, pool, used, maps, Order(c, cost, goods, count))
        end
    end
    while zones or (plan.reward < target and #plan.orders < MAX_ORDERS) do
        local order = Pick(candidates, pool, used, maps, mode == Plan.FASTEST)
        if not order then break end
        Use(plan, pool, used, maps, order)
    end
    if #plan.orders == 0 then return end
    if zones then plan.unpriced = #candidates - #plan.orders end
    for item in pairs(plan.buy) do
        plan.start[item] = GetItemCount(item, true)
        plan.peak[item] = plan.start[item]
    end
    local mine = Mine(true)
    Finish(mine)
    mine.plan = plan
    money = GetMoney()
    Plan.Apply()
    Changed()
    return plan
end

-- Bought at the auction house counts at once: the goods wait in the mailbox until you take them.
function Plan.Left(plan, item)
    local count = GetItemCount(item, true)
    if count > plan.peak[item] then plan.peak[item] = count end
    local bought = plan.bought and plan.bought[item] or 0
    return math.max(0, plan.buy[item] - math.max(plan.peak[item] - plan.start[item], bought))
end

function Plan.Wanted(item)
    local plan = Plan.Current()
    if plan and plan.buy[item] then return Plan.Left(plan, item) end
end

function Plan.Waiting(item)
    local plan = Plan.Current()
    local bought = plan and plan.bought and plan.bought[item]
    return bought ~= nil and bought > plan.peak[item] - plan.start[item]
end

function Plan.Bought(item, count)
    local plan = Plan.Current()
    if not (plan and plan.buy[item]) then return end
    plan.bought = plan.bought or {}
    plan.bought[item] = (plan.bought[item] or 0) + count
    Changed()
end

function Plan.ToBuy(plan, out)
    wipe(out)
    local total, unpriced = 0, false
    for item in pairs(plan.buy) do
        local left = Plan.Left(plan, item)
        if left > 0 then
            out[#out + 1] = item
            local price = Price(item)
            if price then total = total + price * left else unpriced = true end
        end
    end
    table.sort(out)
    return total, unpriced
end

function Plan.Against(plan, item)
    local now, planned = Price(item), plan.price[item]
    if not (now and planned) then return now end
    if now <= planned then return now, "under" end
    if now <= planned * PRICE_SLACK then return now, "near" end
    return now, "over"
end

local function PouchOf(writ)
    return Market.WRIT_POUCH[writ]
end

function Plan.PouchAverage(writ)
    local mine, pouch = Mine(), PouchOf(writ)
    local seen = mine and pouch and mine.pouches and mine.pouches[pouch]
    if seen and seen.n > 0 then return seen.total / seen.n end
end

function Plan.Pouches(plan)
    if plan.kind ~= "writs" then return end
    local paid, known = 0, false
    for _, list in ipairs({ plan.orders, plan.done }) do
        for _, order in ipairs(list) do
            local average = Plan.PouchAverage(order.id)
            if average then paid, known = paid + average, true end
        end
    end
    if known then return math.floor(paid) end
end

function Plan.Clear()
    local mine = Mine()
    if not (mine and mine.plan) then return end
    Finish(mine)
    Plan.Apply()
    Changed()
end

local function Used(plan, item, count)
    if not plan.buy[item] then return end
    plan.start[item], plan.peak[item] = plan.start[item] - count, plan.peak[item] - count
end

local function TurnedIn(quest)
    local mine = Mine()
    local plan = mine and mine.plan
    if not plan then return end
    for i, order in ipairs(plan.orders) do
        if order.quest == quest then
            table.remove(plan.orders, i)
            Used(plan, order.id, 1)
            Used(plan, order.goods, order.count)
            plan.done[#plan.done + 1] = { id = order.id, reward = order.reward, cost = order.cost, at = time(),
                pouch = PouchOf(order.id) }
            if #plan.orders == 0 then
                Finish(mine)
                Plan.Apply()
            end
            return Changed()
        end
    end
end

local function Paid(pouch, amount)
    local mine = Mine(true)
    mine.pouches = mine.pouches or {}
    local seen = mine.pouches[pouch] or { n = 0, total = 0 }
    mine.pouches[pouch] = seen
    seen.n, seen.total = seen.n + 1, seen.total + amount
    local plan = mine.plan
    local done = plan and plan.done or mine.runs[1] and mine.runs[1].done or {}
    for _, d in ipairs(done) do
        if d.pouch == pouch and not d.paid then
            d.paid = amount
            break
        end
    end
    if plan then plan.pouch = plan.pouch + amount end
    Changed()
end

local function OnMoney()
    local now = GetMoney()
    if pending and GetTime() - pending.at > POUCH_WAIT then pending = nil end
    if pending then
        if now > pending.money then
            Paid(pending.pouch, now - pending.money)
            pending = nil
        else
            pending.money = now
        end
    end
    local plan = Plan.Current()
    if plan and money and now < money and ns.AuctionHouseShown() then plan.spent = plan.spent + money - now end
    money = now
end

local function OnUse(bag, slot)
    if not Market.Orders.On() then return end
    local item = C_Container.GetContainerItemID(bag, slot)
    if item and pouches[item] then
        pending = { pouch = item, money = GetMoney(), at = GetTime() }
        events:RegisterEvent("PLAYER_MONEY")
    end
end

local function Held()
    local plan = Plan.Current()
    if not plan then return end
    for item in pairs(plan.buy) do Plan.Left(plan, item) end
end

events:SetScript("OnEvent", function(_, event, quest)
    if event == "QUEST_TURNED_IN" then return TurnedIn(quest) end
    if event == "BAG_UPDATE_DELAYED" then return Held() end
    OnMoney()
    if not Plan.Current() then events:UnregisterEvent("PLAYER_MONEY") end
end)

function Plan.Apply()
    events:UnregisterAllEvents()
    if not Market.Orders.On() then return end
    if not hooked then
        hooked = true
        pouches = {}
        for _, pouch in pairs(Market.WRIT_POUCH) do pouches[pouch] = true end
        hooksecurefunc(C_Container, "UseContainerItem", OnUse)
    end
    if Plan.Current() then
        money = GetMoney()
        events:RegisterEvent("QUEST_TURNED_IN")
        events:RegisterEvent("PLAYER_MONEY")
        events:RegisterEvent("BAG_UPDATE_DELAYED")
    end
end

Market.Purchase.OnBought(Plan.Bought)
Market.Settings.OnChange(function(key)
    if key == "enabled" or key == "cratesWrits" then Plan.Apply() end
end)
ns.OnApply(Plan.Apply)
