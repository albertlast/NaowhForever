-- Shopping List vendor regression: merchant bundles, limited stock, click-driven buys, and purchases
-- counted only once they land in the bags (refused ones never), with Buy at Vendor left as it was.
local Load = dofile("Tools/regression/load_files.lua")

local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local settings, applyHooks = {}, {}
local merchantShown = false
local purchases, messages, drops = {}, {}, {}
local bags, freeSlots, money = {}, 10, 10000
local have, crafts, inFlight = {}, {}, {}
local shiftDown, itemData = false, true
local itemClasses = {}
local timers, now = {}, 0
local redraws, viewEvents = 0, 0
local vendorName, vendorMap, vendorX, vendorY = "Far Supplies", 10, 0.8, 0.8
local playerMap, playerX, playerY = 10, 0.1, 0.1
local playerFaction = "Alliance"
local waypoint
local registry = {}
local merchantItems = {
    { item = 111, price = 200, stack = 5, available = -1 },
    { item = 222, price = 100, stack = 5, available = 1 },
}
local materials = {
    { item = 111, qty = 7 },
    { item = 222, qty = 7 },
    { item = 333, qty = 4 },
}

local function Noop() end
local function Vector(x, y)
    return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end
local frameMethods = {}
function frameMethods.RegisterEvent(frame, event) registry[event] = frame end
function frameMethods.UnregisterEvent(frame, event)
    if registry[event] == frame then registry[event] = nil end
end
function frameMethods.UnregisterAllEvents(frame)
    for event, f in pairs(registry) do
        if f == frame then registry[event] = nil end
    end
end
function frameMethods.SetScript(frame, name, fn) frame.scripts[name] = fn end
local frameMeta = { __index = function(_, key) return frameMethods[key] or Noop end }

local function Fire(event, ...)
    local frame = registry[event]
    if frame then frame.scripts.OnEvent(frame, event, ...) end
end

local function Advance(seconds)
    now = now + seconds
    local due = {}
    for i = #timers, 1, -1 do
        if timers[i].at <= now then
            due[#due + 1] = timers[i].fn
            table.remove(timers, i)
        end
    end
    for i = #due, 1, -1 do due[i]() end
end

local ns = { LoadOnFirstUse = function() end,
    L = dofile("Tools/regression/locale_stub.lua").L,
    Upper = string.upper,
    Lower = string.lower,
    UI = {
        ModuleSettings = function(_, defaults)
            local store, listeners = {}, {}
            function store.Get(key)
                if settings[key] == nil then return defaults[key] end
                return settings[key]
            end
            function store.Set(key, value)
                settings[key] = value
                for index = 1, #listeners do listeners[index](key, value) end
            end
            function store.OnChange(fn) listeners[#listeners + 1] = fn end
            return store
        end,
    },
    ProfWindowAPI = {},
    AccountSettings = function() return settings.account end,
    Print = function(message) messages[#messages + 1] = message end,
    PlaceWaypoint = function(name, map, x, y)
        waypoint = { name = name, map = map, x = x, y = y }
        return true
    end,
    TownNPCs = {
        [10] = {
            { 30, 30, "trade", "Catalog Supplies", "Trade Supplies", nil, "A" },
            { 5, 5, "trade", "Horde Catalog", "Trade Supplies", nil, "H" },
        },
    },
}
settings.account = {}

local env = setmetatable({
    NaowhForever = ns,
    CreateFrame = function() return setmetatable({ scripts = {} }, frameMeta) end,
    hooksecurefunc = function(target, name, fn)
        if target == ns and name == "Apply" then applyHooks[#applyHooks + 1] = fn end
    end,
    wipe = function(list) for key in pairs(list) do list[key] = nil end end,
    C_MerchantFrame = {
        GetItemInfo = function(index)
            local item = merchantItems[index]
            return item and { price = item.price, stackCount = item.stack,
                numAvailable = item.available, hasExtendedCost = false }
        end,
    },
    C_Item = {
        GetItemInfo = function(itemID)
            local class = itemClasses[itemID] or { 7, 11 }
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, class[1], class[2]
        end,
    },
    C_Container = { CalculateTotalNumberOfFreeBagSlots = function() return freeSlots end },
    C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end },
    C_Map = {
        GetBestMapForUnit = function(unit) return unit == "player" and playerMap end,
        GetPlayerMapPosition = function(map, unit)
            if unit == "npc" then return end
            if map == vendorMap and unit == "player" and merchantShown then return Vector(vendorX, vendorY) end
            if map == playerMap and unit == "player" then return Vector(playerX, playerY) end
        end,
        GetWorldPosFromMapPos = function(map, position) return map, position end,
    },
    CreateVector2D = Vector,
    ERR_INV_FULL = "Inventory is full.",
    ERR_BAG_FULL = "That bag is full.",
    ERR_NOT_ENOUGH_MONEY = "You don't have enough money.",
    MERCHANT_HIGH_PRICE_COST = 1500000,
    Enum = { ItemClass = { Consumable = 0, Tradegoods = 7, Miscellaneous = 15 }, ItemMiscellaneousSubclass = { Reagent = 1 } },
    MerchantFrame = { IsShown = function() return merchantShown end },
    UnitName = function(unit) return unit == "npc" and vendorName or "Player" end,
    UnitFactionGroup = function() return playerFaction end,
    issecretvalue = function() return false end,
    GetMerchantNumItems = function() return #merchantItems end,
    GetMerchantItemID = function(index)
        return itemData and merchantItems[index] and merchantItems[index].item or nil
    end,
    GetMerchantItemMaxStack = function(index) return merchantItems[index].stack end,
    GetMoney = function() return money end,
    IsShiftKeyDown = function() return shiftDown end,
    BuyMerchantItem = function(index, count)
        purchases[#purchases + 1] = { index = index, count = count }
        local item = merchantItems[index].item
        inFlight[item] = (inFlight[item] or 0) + count
    end,
}, { __index = _G })
function ns.OnApply(fn) env.hooksecurefunc(ns, "Apply", fn) end
env._G = env

Load({ "Core/Features.lua", "NaowhForever_Professions/Professions.lua" }, env)
local P = ns.Professions
P.VendorSellerNames = { "Catalog Supplies", "Horde Catalog" }
P.VendorSellers = { [333] = { 1, 2 } }
P.Recipes = {
    Link = function(itemID) return "item:" .. itemID end,
    Owned = function() return {} end,
    Reagents = function() return { { itemID = 111, need = 5 } } end,
    ItemCount = function(itemID) return bags[itemID] or 0 end,
}
P.Text = { Money = tostring }
P.Shopping = {
    VendorMaterials = function() return materials end,
    Bought = function(itemID, count)
        drops[itemID] = (drops[itemID] or 0) + count
        have[itemID] = (have[itemID] or 0) + count
    end,
    Have = function() return have end,
    List = function() return crafts end,
    Uncounted = function(itemID)
        local credited = have[itemID] or 0
        for _, craft in pairs(crafts) do credited = credited + (craft.got and craft.got[itemID] or 0) end
        return math.max(0, (bags[itemID] or 0) - credited)
    end,
    Redraw = function() redraws = redraws + 1 end,
}
P.ShoppingVendorView = { Hide = Noop, OnMerchantEvent = function() viewEvents = viewEvents + 1 end }
Load({ "NaowhForever_Professions/Vendors.lua" }, env)
local V = P.Vendors

P.VendorPrices = { [111] = 99, [333] = 7 }
check("a built-in vendor price is known before any merchant visit", V.Price(333) == 7)
check("the Shopping List reads the same vendor price", ns.ProfWindowAPI.VendorPrice == V.Price)
check("an item with no built-in or seen price has none", V.Price(444) == nil)

check("a built-in vendor waypoint works before any merchant visit", V.VendorWaypoint(333) == true
    and waypoint.name == "Catalog Supplies" and waypoint.map == 10 and waypoint.x == 30 and waypoint.y == 30)
check("a built-in vendor waypoint ignores the other faction even when it is nearer",
    waypoint.name ~= "Horde Catalog")

local list, total = V.ShoppingNeeds()
check("only Shopping List materials sold by this merchant are listed", #list == 2)
check("unlimited stock rounds seven items to two five-item bundles",
    list[1].itemID == 111 and list[1].want == 7 and list[1].count == 10 and list[1].cost == 400)
check("limited stock marks the unmet remainder",
    list[2].itemID == 222 and list[2].count == 5 and list[2].short == true)
check("the total uses whole merchant purchases", total == 500)
check("listing materials never buys anything", #purchases == 0)

merchantShown = true
P.Settings.Set("shoppingList", true)
check("Shopping List alone learns nothing at a merchant", settings.account.profVendorItems == nil)
P.Settings.Set("shoppingVendor", true)
check("Vendor Items on Shopping List learns vendor trade goods", settings.account.profVendorItems[111] == true)
check("and records the vendor unit price", settings.account.profVendorPrices[111] == 40)
check("a price seen at a merchant wins over the built-in one", V.Price(111) == 40)
check("and remembers which merchant sold each item",
    settings.account.profVendorSpots[111][1][1] == "Far Supplies")

vendorName, vendorX, vendorY = "Near Supplies", 0.2, 0.2
Fire("MERCHANT_SHOW")
check("seeing another seller keeps both locations", #settings.account.profVendorSpots[111] == 2)
playerFaction, vendorName, vendorX, vendorY = "Horde", "Horde Supplies", 0.1, 0.1
Fire("MERCHANT_SHOW")
check("a merchant visit remembers the visiting faction", settings.account.profVendorSpots[111][3][5] == "Horde")
merchantShown = false
playerFaction = "Alliance"
check("a vendor waypoint picks the nearest learned seller", V.VendorWaypoint(111) == true
    and waypoint.name == "Near Supplies" and waypoint.map == 10 and waypoint.x == 20 and waypoint.y == 20)
check("a vendor waypoint ignores sellers learned by the other faction", waypoint.name ~= "Horde Supplies")
playerX, playerY = 0.9, 0.9
check("the same item can route to a different seller from another position", V.VendorWaypoint(111) == true
    and waypoint.name == "Far Supplies")
check("an item with no known seller does not guess a location", V.VendorWaypoint(444) == false)
check("and explains how to teach it a vendor", messages[#messages]:find("Visit a vendor", 1, true) ~= nil)
messages = {}
merchantShown = true

check("buying one shortage succeeds", V.BuyShoppingItem(111) == true)
check("a click buys the rounded item count in merchant-sized chunks",
    #purchases == 2 and purchases[1].count == 5 and purchases[2].count == 5)
check("the purchase reports what was bought", #messages == 1)
check("nothing is counted before it lands", drops[111] == nil)
check("Buy waits for the purchase", V.Waiting() and registry.BAG_UPDATE_DELAYED ~= nil)
Fire("BAG_UPDATE_DELAYED")
check("a bag update without the item counts nothing and keeps waiting", drops[111] == nil and V.Waiting())
bags[111] = 10
redraws = 0
Fire("BAG_UPDATE_DELAYED")
check("once it lands, the Shopping List records the bundle", drops[111] == 10 and redraws == 1)
check("and stops waiting and listening to bags", not V.Waiting() and registry.BAG_UPDATE_DELAYED == nil)
bags[111] = 20
Fire("BAG_UPDATE_DELAYED")
check("later bag changes are not purchases", drops[111] == 10)

drops[111], drops[222] = nil, nil
check("Buy All succeeds", V.BuyShoppingAll() == true)
bags[111] = 30
Fire("BAG_UPDATE_DELAYED")
check("each item counts as it lands", drops[111] == 10 and drops[222] == nil and V.Waiting())
bags[222] = 5
Fire("BAG_UPDATE_DELAYED")
check("and Buy All is done when the last one lands", drops[222] == 5 and not V.Waiting())

drops[111] = nil
check("a purchase the merchant refuses is still asked for", V.BuyShoppingItem(111) == true)
viewEvents = 0
Fire("UI_ERROR_MESSAGE", 0, "Not enough mana")
check("an error that is not about the purchase keeps the wait, so Buy All cannot buy it twice",
    V.Waiting() and viewEvents == 0)
Fire("UI_ERROR_MESSAGE", 0, env.ERR_BAG_FULL)
check("a refusal stops the wait so Buy can be clicked again", not V.Waiting() and viewEvents == 1)
Fire("BAG_UPDATE_DELAYED")
check("a refused purchase is never counted", drops[111] == nil)
bags[111] = 40
Fire("BAG_UPDATE_DELAYED")
check("but one that lands after the error still counts", drops[111] == 10)

drops[111] = nil
V.BuyShoppingItem(111)
viewEvents = 0
Fire("UI_ERROR_MESSAGE", 0, "That item is sold out.")
check("an error it does not know keeps the wait at first", V.Waiting() and viewEvents == 0)
Advance(2)
check("but when nothing lands soon after, it ends the wait, so Buy and Buy All work again",
    not V.Waiting() and viewEvents == 1)
bags[111] = 50
Fire("BAG_UPDATE_DELAYED")
check("and a late landing still counts", drops[111] == 10)

drops[111], drops[222] = nil, nil
V.BuyShoppingAll()
viewEvents = 0
Fire("UI_ERROR_MESSAGE", 0, "Not enough mana")
Advance(1)
bags[111] = 60
Fire("BAG_UPDATE_DELAYED")
Advance(1.5)
check("an error while the purchase is landing keeps the wait for the rest, so Buy All cannot buy it twice",
    V.Waiting() and viewEvents == 0 and drops[111] == 10)
bags[222] = 10
Fire("BAG_UPDATE_DELAYED")
check("until the rest lands", drops[222] == 5 and not V.Waiting())

drops[111], drops[222] = nil, nil
V.BuyShoppingAll()
viewEvents = 0
Fire("UI_ERROR_MESSAGE", 0, "You can only have one of those.")
bags[111] = 70
Fire("BAG_UPDATE_DELAYED")
Advance(2)
check("when one item of a Buy All lands and the other fails, the wait still ends, so Buy and Buy All work again",
    not V.Waiting() and viewEvents == 1 and drops[111] == 10 and drops[222] == nil)
bags[222] = 15
Fire("BAG_UPDATE_DELAYED")
check("and the other still counts if it lands after all", drops[222] == 5)

drops[111] = nil
V.BuyShoppingItem(111)
merchantShown = false
Fire("MERCHANT_CLOSED")
check("closing the merchant right after buying keeps counting what is on its way",
    V.Waiting() and registry.BAG_UPDATE_DELAYED ~= nil)
bags[111] = bags[111] + 10
Fire("BAG_UPDATE_DELAYED")
check("so a purchase that lands after the close still counts", drops[111] == 10 and not V.Waiting())
drops[111] = nil
merchantShown = true
V.BuyShoppingItem(111)
merchantShown = false
Fire("MERCHANT_CLOSED")
Advance(5)
check("one that never lands stops being waited for shortly after the close",
    not V.Waiting() and registry.BAG_UPDATE_DELAYED == nil)
bags[111] = bags[111] + 10
Fire("BAG_UPDATE_DELAYED")
check("and a bag change after that is not a purchase", drops[111] == nil)
merchantShown = true

local bought = #purchases
freeSlots = 0
messages = {}
check("with full bags nothing is bought", V.BuyShoppingItem(111) == false and #purchases == bought)
check("and the game's full-bags message is shown", messages[1] == env.ERR_INV_FULL and not V.Waiting())

check("Buy at Vendor still buys with full bags, as before", V.Buy(1, 2) == true and #purchases == bought + 2)
check("and never counts on the Shopping List", drops[111] == nil and not V.Waiting())
freeSlots = 10

V.BuyShoppingItem(111)
P.Settings.Set("shoppingVendor", false)
check("turning the setting off drops a pending purchase", not V.Waiting() and registry.BAG_UPDATE_DELAYED == nil)

-- Buy Vendor Items Automatically: one Buy All when a merchant opens, once per visit, for what the list
-- still needs less what you already carry. Like the Shopping List, the list below takes off what was
-- bought through it.
local need = {}
P.Shopping.VendorMaterials = function()
    local out = {}
    for _, item in ipairs({ 111, 222, 333 }) do
        local qty = (need[item] or 0) - (have[item] or 0)
        if qty > 0 then out[#out + 1] = { item = item, qty = qty } end
    end
    return out
end
local INDEX = { [111] = 1, [222] = 2 }
local function Clear(t) for key in pairs(t) do t[key] = nil end end
local function Fresh(n111, n222)
    Advance(5)
    need[111], need[222], need[333] = n111, n222, 4
    Clear(have); Clear(bags); Clear(inFlight); Clear(crafts)
    drops, messages, bought = {}, {}, #purchases
end
local function Visit()
    merchantShown = true
    Fire("MERCHANT_SHOW")
end
local function Leave()
    merchantShown = false
    Fire("MERCHANT_CLOSED")
end
local function Land()
    for item, count in pairs(inFlight) do
        bags[item] = (bags[item] or 0) + count
        inFlight[item] = nil
    end
    Fire("BAG_UPDATE_DELAYED")
end
local function BoughtOf(item)
    local n = 0
    for i = bought + 1, #purchases do
        if purchases[i].index == INDEX[item] then n = n + purchases[i].count end
    end
    return n
end

merchantShown = false
P.Settings.Set("shoppingVendor", true)
Fresh(7, 7)
Visit()
check("with it off, opening a merchant buys nothing", #purchases == bought and #messages == 0)
P.Settings.Set("shoppingVendorAuto", true)
Fire("MERCHANT_UPDATE")
check("turned on beside an open merchant, it waits for the next visit, even on a merchant update",
    #purchases == bought)
Leave()

Visit()
check("on, opening a merchant buys what the list needs from it, in merchant-sized chunks",
    BoughtOf(111) == 10 and BoughtOf(222) == 5 and #purchases == bought + 3)
check("and says what it bought, as Buy All does", #messages == 1 and messages[1]:find("Bought", 1, true) ~= nil)
check("and counts it on the Shopping List only once it lands", V.Waiting() and drops[111] == nil)
Land()
check("where it lands like a Buy All", drops[111] == 10 and drops[222] == 5 and not V.Waiting())
Fire("MERCHANT_UPDATE")
check("a merchant update in the same visit never buys again", #purchases == bought + 3)
Leave()
bought = #purchases
Visit()
check("the next visit buys only what is still missing", BoughtOf(111) == 0 and BoughtOf(222) == 5)
Land()
Leave()

Fresh(7, 7)
Fire("MERCHANT_SHOW")
check("it buys even when MERCHANT_SHOW reaches it before the game shows MerchantFrame", BoughtOf(111) == 10)
Land()
Leave()

Fresh(7, 7)
shiftDown = true
Visit()
shiftDown = false
check("holding Shift as the merchant opens skips the buy", #purchases == bought and #messages == 0)
Fire("MERCHANT_UPDATE")
check("for the whole visit, after Shift is let go too", #purchases == bought)
Leave()
Visit()
check("and the next visit without Shift buys again", BoughtOf(111) == 10)
Land()
Leave()

Fresh(7, 7)
bags[111], bags[222] = 40, 3
Visit()
check("it never buys what you already carry", BoughtOf(111) == 0)
check("and buys only what you are still short of", BoughtOf(222) == 5 and #purchases == bought + 1)
Land()
Leave()

Fresh(7, 0)
have[111], bags[111] = 5, 5
Visit()
check("what the list bought earlier is not taken off a second time", BoughtOf(111) == 5)
Land()
Leave()

Fresh(2, 0)
bags[111] = 5
crafts[1] = { got = { [111] = 5 } }
Visit()
check("nor is what the Crafting Queue already counted from your bags", BoughtOf(111) == 5)
Land()
Leave()

Fresh(7, 7)
Visit()
Leave()
check("closing at once keeps counting the purchase on its way", V.Waiting())
Land()
check("so it lands on the list after the close", drops[111] == 10 and drops[222] == 5)
check("and nothing more is bought at the closed merchant", #purchases == bought + 3)
bought = #purchases
Visit()
check("so the next merchant buys only what is still missing", BoughtOf(111) == 0 and BoughtOf(222) == 5)
Land()
Leave()

Fresh(7, 7)
Visit()
Leave()
bought = #purchases
Visit()
check("opening a merchant again while a purchase is on its way buys nothing more", #purchases == bought)
Advance(5)
check("and the close's timer does not stop the wait at the merchant opened again", V.Waiting())
Land()
check("once it lands, it buys what is still missing", BoughtOf(111) == 0 and BoughtOf(222) == 5)
Land()
Leave()

Fresh(7, 7)
Visit()
Leave()
Visit()
Leave()
bought = #purchases
Land()
check("a purchase landing after the merchant closed never starts another", #purchases == bought)

Fresh(7, 7)
merchantShown = true
P.Settings.Set("vendorMaterials", true)
check("a setting change beside an open merchant, which re-reads it, never buys", #purchases == bought)
P.Settings.Set("vendorMaterials", false)
Leave()

Fresh(7, 7)
money = 100
Visit()
check("short of gold for all of it, it buys nothing", #purchases == bought)
check("and says so once", #messages == 1 and messages[1]:find("more than you have", 1, true) ~= nil)
Fire("MERCHANT_UPDATE")
check("not again on every merchant update", #messages == 1 and #purchases == bought)
Leave()
money = 10000

Fresh(7, 7)
freeSlots = 0
Visit()
check("with full bags it buys nothing and shows the game's message once",
    #purchases == bought and #messages == 1 and messages[1] == env.ERR_INV_FULL)
Fire("MERCHANT_UPDATE")
check("and does not repeat it", #messages == 1)
Leave()
freeSlots = 10

Fresh(0, 0)
Visit()
check("a merchant that sells nothing on the list buys nothing", #purchases == bought)
need[111], need[222] = 7, 7
Fire("MERCHANT_UPDATE")
check("and a craft queued later in the visit is never bought on a merchant update", #purchases == bought)
Leave()

Fresh(7, 7)
itemData = false
Visit()
check("a merchant whose items have not loaded yet buys nothing", #purchases == bought)
itemData = true
Fire("MERCHANT_UPDATE")
check("but buys on the update that brings them", #purchases == bought + 3)
Land()
Leave()

Fresh(7, 5)
Visit()
Leave()
Visit()
Land()
check("a merchant opened again while a purchase lands buys nothing once nothing is missing",
    #purchases == bought + 3 and not V.Waiting())
need[111] = 20
Fire("MERCHANT_UPDATE")
check("and nothing later in that visit either", #purchases == bought + 3)
Leave()

Fresh(7, 7)
env.MERCHANT_HIGH_PRICE_COST = 501
Visit()
check("just under the game's high-price mark it buys", #purchases == bought + 3)
Land()
Leave()

Fresh(7, 7)
env.MERCHANT_HIGH_PRICE_COST = 500
Visit()
check("at the game's high-price mark it buys nothing, as the game's merchant asks there", #purchases == bought)
check("and says to use Buy All, once", #messages == 1 and messages[1]:find("Buy All", 1, true) ~= nil)
Fire("MERCHANT_UPDATE")
check("not again on a merchant update", #messages == 1 and #purchases == bought)
check("Buy All still buys it", V.BuyShoppingAll() == true and #purchases == bought + 3)
Land()
Leave()
env.MERCHANT_HIGH_PRICE_COST = 1500000

Fresh(0, 0)
Visit()
P.Settings.Set("shoppingVendor", false)
need[111], need[222] = 7, 7
P.Settings.Set("shoppingVendor", true)
check("turning Vendor Items on Shopping List off spends the visit", #purchases == bought)
Fire("MERCHANT_UPDATE")
check("even when it is turned back on", #purchases == bought)
Leave()
P.Settings.Set("shoppingVendorAuto", false)
Visit()
check("turned off again, a merchant visit buys nothing", #purchases == bought)
Leave()

-- Poison reagents such as Dust of Decay are Miscellaneous, subclass Reagent, not Trade Goods. A merchant
-- teaches them like any vendor reagent, and the first visit buys them already.
merchantItems[3] = { item = 555, price = 20, stack = 1, available = -1 }
merchantItems[4] = { item = 666, price = 30, stack = 1, available = -1 }
merchantItems[5] = { item = 777, price = 40, stack = 1, available = -1 }
itemClasses[555], itemClasses[666], itemClasses[777] = { 15, 1 }, { 0, 0 }, { 15, 0 }
P.VendorReagents = {}
local listed = P.Shopping.VendorMaterials
P.Shopping.VendorMaterials = function()
    local out = listed()
    if ns.ProfWindowAPI.IsVendorItem(555) then out[#out + 1] = { item = 555, qty = 3 } end
    return out
end
P.Settings.Set("shoppingVendorAuto", true)
Fresh(0, 0)
check("a poison reagent is not a vendor item before a merchant sells it", not ns.ProfWindowAPI.IsVendorItem(555))
Visit()
check("a merchant teaches a Miscellaneous reagent it sells", settings.account.profVendorItems[555] == true
    and settings.account.profVendorPrices[555] == 20)
check("but not a consumable", settings.account.profVendorItems[666] == nil)
check("nor another Miscellaneous item", settings.account.profVendorItems[777] == nil)
INDEX[555] = 3
check("and the same visit buys the poison reagent", BoughtOf(555) == 3 and #purchases == bought + 3)
Land()
Leave()
P.Shopping.VendorMaterials, P.VendorReagents = listed, nil
merchantItems[3], merchantItems[4], merchantItems[5] = nil, nil, nil
P.Settings.Set("shoppingVendorAuto", false)

-- A material the last scan has cheaper on the auction house goes on the list's auction side, but a merchant
-- that sells it still offers it: Deathweed at 72c listed against 95c at the poison vendor was never offered
-- at the vendor. A click buys it there; Buy Vendor Items Automatically does not.
local vendorSide, auctionSide = {}, { { item = 111, qty = 3 } }
P.Shopping.VendorMaterials = function() return vendorSide, auctionSide end
P.Settings.Set("shoppingVendorAuto", true)
Fresh(0, 0)
Visit()
list = V.ShoppingNeeds()
check("an open merchant offers a Shopping List material routed to the auction house",
    #list == 1 and list[1].itemID == 111 and list[1].auction == true and list[1].count == 5)
check("Buy Vendor Items Automatically buys nothing that the list routed to the auction house",
    #purchases == bought)
check("but a click on Buy buys it at the merchant", V.BuyShoppingItem(111) == true and BoughtOf(111) == 5)
Land()
check("and it counts on the Shopping List once it lands", drops[111] == 5)
Leave()

vendorSide = { { item = 222, qty = 2 } }
Fresh(0, 0)
Visit()
check("beside a vendor-routed material, the automatic buy takes only that one",
    BoughtOf(222) == 5 and BoughtOf(111) == 0)
Land()
list = V.ShoppingNeeds()
check("the merchant lists the vendor-routed ones first, then the auction-routed ones",
    list[1].itemID == 222 and not list[1].auction and list[2].itemID == 111 and list[2].auction)
Leave()
P.Settings.Set("shoppingVendorAuto", false)
P.Shopping.VendorMaterials = listed

local file = assert(io.open("NaowhForever_Professions/UI/ShoppingWindow.lua", "rb"))
local source = file:read("*a")
file:close()
check("vendor rows build their pin from the shared icon button", source:find("Parts.IconButton", 1, true) ~= nil)
check("the vendor-row pin calls the vendor waypoint model", source:find("V.VendorWaypoint", 1, true) ~= nil)

print(("test-profession-shopping-vendor: %d checks passed"):format(checks))
