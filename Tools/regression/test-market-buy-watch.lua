-- Run with Lua 5.1 from the repository root: the panel's Buy page and The Market's Prices page share one search
-- list and Watch box. Buy lists only the Watch List, under your price first; typing searches your scans; Watch,
-- a row's x and Stop Watching change the list. Prices lists your bags, and your bank when it is kept, or the Watch List, and keeps the
-- Watch box, and its filter lists only the Craftsman's Writs in your scans, all of them or one profession's. Cheap Upgrades adds an Upgrades view
-- while on: its gear biggest gain first or by required level, each row's level, gain and price, its own price box,
-- and a click to search it. Crates & Writs adds an Orders view: crates or writs, a goal, and a plan to earn it that
-- lists what is left to buy, priced against the plan, then who to hand each in to, marked on the map by a click; and
-- the runs you finished.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local function Frame(kind, parent)
    local f = { kind = kind, parent = parent, shown = true, scripts = {}, children = {} }
    if parent then parent.children[#parent.children + 1] = f end
    return setmetatable(f, { __index = function(_, k)
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
        if k == "GetParent" then return function(self) return self.parent end end
        if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn end end
        if k == "SetText" then return function(self, text)
            self.text = text
            if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, true) end
        end end
        if k == "GetText" then return function(self) return self.text end end
        if k == "SetTextColor" then return function(self, r) self.r = r end end
        if k == "SetHeight" then return function(self, height) self.height = height end end
        if k == "HasFocus" then return function() return false end end
        if type(k) == "string" and k:find("^%u") then return function() end end
    end })
end

local function Text(parent) return Frame("FontString", parent) end

local asked, uncached = {}, {}
local modified, linked = false, nil
local prices = { [101] = 500, [102] = 2000, [103] = 90, [104] = 70, [201] = 300, [202] = 400, [203] = 250 }
local itemNames = { [101] = "Black Lotus", [102] = "Arcanite Bar", [103] = "Blue Lotus Petal", [104] = "Peacebloom",
    [201] = "Writ: Mana Potion", [202] = "Writ: Runecloth Bag", [203] = "Writ: Ogre Suit", [204] = "Writ: Elixir" }
local ALCHEMY, TAILORING = 171, 197
local professionNames = { [ALCHEMY] = "Alchemy", [TAILORING] = "Tailoring" }
local menu, lastChart
local bags = { { itemID = 104, worth = 700 }, { itemID = 102, worth = 600 } }
local bank
local account = {}
local refreshed, buttons, moneyBoxes = 0, {}, {}
local GREEN, WHITE = { r = 0, g = 1, b = 0 }, { r = 1, g = 1, b = 1 }
local others, NOW = {}, 100000
local houseKnown = true
local tabBars, movers = {}, nil
local upgradesOn, upgradeGains, upgradesWhy, finds, ran = false, {}, nil, 0, nil
local upgradeLevels, sortPicks = {}, {}
local ordersOn, orderKinds, orderList = false, {}, nil
local orderCosts, orderGoods, orderHave, orderNeed, orderRewards, orderEach = {}, {}, {}, {}, {}, {}
local orderBest, orderSort
local planState, placed = { runs = {}, cleared = 0 }, nil
local stored = {}
local RED = { r = 1, g = 0, b = 0 }

local ns = {
    THEME = { fg = WHITE, muted = WHITE, accent = WHITE },
    FEATURES = { market = { enabled = true } },
    AccountSettings = function() return account end,
    AuctionPrice = function(id) return prices[id] end,
    AuctionPriceList = function() return prices end,
    AuctionOtherPrice = function(id) return others[id], NOW - 3600, houseKnown end,
    AuctionOtherHouse = function() return "Blackwater" end,
    AuctionAge = function(seconds) return math.floor(seconds / 3600) .. "h" end,
    AuctionHouseShown = function() return true end,
    L = function(text, ...) if select("#", ...) > 0 then return text:format(...) end return text end,
    Lower = string.lower,
    Color = function(token, text) return (token == RED and "<red>" or token == GREEN and "<green>" or "") .. text end,
    Font = function(parent) return Text(parent) end,
    NewEditBox = function(parent)
        local box = Frame("EditBox", parent)
        box.SetText = function(self, text) self.text = text end
        return box
    end,
    Solid = function(parent) return Frame("Texture", parent) end,
    Border = function() end,
    Tooltip = function() end,
    Print = function() end,
    PlaceWaypoint = function(title, map, x, y) placed = { title, map, x, y } end,
    SetButtonText = function(button, text) button.label = text end,
    PrimaryButton = function(button) return button end,
    Button = function(parent, text, _, _, onClick)
        local b = Frame("Button", parent)
        b.label, b.click = text, onClick
        buttons[#buttons + 1] = b
        return b
    end,
    UI = { SlimScroll = function(parent) return Frame("ScrollFrame", parent) end },
    ContextMenu = function(owner, generator)
        menu = { owner = owner, radios = {} }
        function menu.CreateRadio(_, text, isSelected, setSelected, data)
            menu.radios[#menu.radios + 1] = { text = text, isSelected = isSelected, setSelected = setSelected, data = data }
        end
        function menu.CreateTitle() end
        function menu.CreateDivider() end
        generator(owner, menu)
    end,
}
ns.Shared = {
    Items = { Name = function(id) return itemNames[id] end, QualityColor = function() return nil end,
        OnLoaded = function(ids, fn) asked[#asked + 1] = { ids = ids, fn = fn } end },
    Parts = {
        SearchBox = function(parent, _, onChange)
            local box = Frame("EditBox", parent)
            box.text = ""
            box.hint = Text(box)
            box:SetScript("OnTextChanged", function() onChange() end)
            return box
        end,
        RowBands = function(row)
            row.stripe, row.hover = Frame("Texture", row), Frame("Texture", row)
        end,
        ItemIcon = function(parent)
            local icon = Frame("Frame", parent)
            icon.texture = Frame("Texture", icon)
            return icon
        end,
        Coins = function(copper) return tostring(copper) end,
        Tabs = function(parent, _, items, onPick)
            local bar = Frame("Frame", parent)
            bar.items, bar.onPick = items, onPick
            tabBars[#tabBars + 1] = bar
            return bar
        end,
        PaintTabs = function(bar, key) bar.painted = key end,
        SetTabs = function(bar, items) bar.items = items end,
        MoneyBox = function(parent, onChange)
            local money = Frame("Frame", parent)
            money.onChange = onChange
            money.boxes = {}
            function money.SetAmount(_, v) money.amount = v end
            function money.GetAmount() return money.amount end
            function money.HasFocus() return false end
            moneyBoxes[#moneyBoxes + 1] = money
            return money
        end,
    },
}
local browse = {}
local money = 1000
local shop = { states = {}, step = "check", a = 2, totals = { 0, 0 }, bought = 0, stopped = 0 }
ns.Market = {
    C = { SILVER = 100 },
    AfterCut = function(price) return math.floor(price * 0.95) end,
    Style = { TEXT_SIZE = 12, SMALL_SIZE = 11, SEARCH_H = 24, SCROLLBAR = 6, PANEL_FILL = 0.1, PICKED_FILL = 0.2,
        BORDER_RGB = WHITE, HAVE_RGB = GREEN, RED_RGB = RED, DOCK_W = 380, DOCK_PAD = 10,
        HAVE_CODE = "<have>", WARN_CODE = "<warn>", RED_CODE = "<over>",
        Enable = function(button, on) button.enabled = on end },
    History = { Movers = function() return movers end },
    Settings = { Get = function(key) if stored[key] ~= nil then return stored[key] end return true end,
        Set = function(key, value) stored[key] = value end },
    Upgrades = { gains = upgradeGains, levels = upgradeLevels, On = function() return upgradesOn end,
        Order = function(a, b) return upgradeGains[a] > upgradeGains[b] end,
        ByLevel = function(a, b) return upgradeLevels[a] > upgradeLevels[b] end,
        Price = function(id) return prices[id] end,
        Variant = function() end,
        Find = function() finds = finds + 1 return upgradesWhy end },
    Sniper = { On = function() return false end },
    Orders = { costs = orderCosts, goods = orderGoods, have = orderHave, need = orderNeed, rewards = orderRewards,
        each = orderEach,
        On = function() return ordersOn end,
        Favor = function() return 45 end,
        Best = function() return orderBest end,
        Find = function(kind, found, _, text, key, up)
            orderKinds[#orderKinds + 1] = kind .. ":" .. (text or "")
            orderSort = key .. ":" .. tostring(up)
            for k in pairs(found) do found[k] = nil end
            if not orderList then return nil end
            for i, id in ipairs(orderList) do found[i] = id end
            return found
        end },
    Plan = {
        Current = function(kind)
            local plan = planState.current
            if plan and (not kind or plan.kind == kind) then return plan end
        end,
        Make = function(kind, target, mode)
            planState.made = kind .. ":" .. tostring(target) .. ":" .. tostring(mode)
            planState.current = planState.next
            if planState.current then planState.current.kind = kind end
            return planState.current
        end,
        Clear = function() planState.current, planState.cleared = nil, planState.cleared + 1 end,
        Runs = function() return planState.runs end,
        ToBuy = function(plan, out)
            for k in pairs(out) do out[k] = nil end
            for i, item in ipairs(plan.toBuy) do out[i] = item end
            return plan.total, plan.unpriced
        end,
        Left = function(plan, item) return plan.left[item] end,
        Against = function(plan, item) return plan.now[item], plan.against[item] end,
        Pouches = function(plan) return plan.pouches end,
        Collector = function() return 900 end,
        OnChange = function(fn) planState.onChange = fn end,
    },
    Route = { Start = function(plan) planState.routed = plan end },
    Shopper = {
        OnChange = function(fn) shop.onChange = fn end,
        State = function(item)
            local state = shop.states[item]
            if state then return unpack(state) end
            return "unknown"
        end,
        Risk = function(item)
            local risk = shop.risk and shop.risk[item]
            if risk then return risk[1], risk[2] end
        end,
        Armed = function(item) return shop.armed == item end,
        Held = function(_, item) return shop.held and shop.held[item] or 0 end,
        Ready = function() return shop.ready end,
        Step = function() return shop.step, shop.a, shop.b, shop.c end,
        Totals = function() return shop.totals[1], shop.totals[2] end,
        Quoted = function() return shop.quoted end,
        Buy = function(plan) shop.bought, shop.boughtPlan = shop.bought + 1, plan end,
        Recheck = function(item) shop.rechecked = item end,
        Stop = function() shop.stopped = shop.stopped + 1 end,
    },
    ORDER_NPCS = { [800] = { 1442, 59, 62.4, "Ziz Fizziks" }, [900] = { 1411, 50, 50, "Dokimi" } },
    Columns = {
        New = function(_, settings, setting, default, onSort)
            return { settings = settings, setting = setting, default = default, onSort = onSort, keys = {} }
        end,
        Add = function(header, spec) header.keys[#header.keys + 1] = spec.key; sortPicks.header = header end,
        Current = function(header)
            local key, way = (header.settings.Get(header.setting) or ""):match("^(%w+):(%a+)$")
            if key then return key, way == "up" end
            return header.default, false
        end,
        SetText = function(header, key, text) header.texts = header.texts or {}; header.texts[key] = text end,
    },
    Pages = {},
    WRITS = { [ALCHEMY] = { 201, 203, 204 }, [TAILORING] = { 202, 203 } },
    WRIT_REP = { [201] = 100 },
    Dock = { Refresh = function() refreshed = refreshed + 1 end },
    Window = { Covering = function() return browse.covering end },
    Browse = {
        Attach = function(page, column, onBought) browse.page, browse.column, browse.bought = page, column, onBought end,
        Detach = function() browse.page = nil end,
        PickItem = function(itemID, owner, who) browse.item, browse.owner, browse.who = itemID, owner, who end,
    },
    Searches = { Watch = function() end, Stop = function() end, Run = function(search) ran = search end },
    Worth = { Read = function() return bags end, Each = function(id) return prices[id] end },
    Bank = { Items = function() return bank end },
    Chart = { New = function(parent)
        local chart = Frame("Frame", parent)
        lastChart = chart
        function chart.Paint(_, id) chart.painted = id end
        return chart
    end },
}

local env = setmetatable({
    _G = { NaowhForever = ns },
    CreateFrame = function(kind, _, parent) return Frame(kind, parent) end,
    C_Item = { GetItemNameByID = function(id) return itemNames[id] end, IsItemDataCachedByID = function(id) return not uncached[id] end,
        GetItemIconByID = function() return 1 end, GetItemInfo = function() return nil end },
    C_TradeSkillUI = { GetTradeSkillDisplayName = function(id) return professionNames[id] end },
    GameTooltip = Frame("GameTooltip"),
    IsModifiedClick = function() return modified end,
    HandleModifiedItemClick = function(link) linked = link end,
    GetServerTime = function() return NOW end,
    GetMoney = function() return money end,
    UnitFactionGroup = function() return "Horde", "Horde" end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
}, { __index = _G })
for _, path in ipairs({ "NaowhForever_Market/Houses.lua", "NaowhForever_Market/Watch.lua", "NaowhForever_Market/View/Finder.lua",
    "NaowhForever_Market/UI/Buy.lua", "NaowhForever_Market/UI/Prices.lua" }) do
    local fn = assert(loadfile(path))
    setfenv(fn, env)
    fn()
end
local Market, Watch = ns.Market, ns.Market.Watch
local Buy, Prices = Market.Pages.buy, Market.Pages.prices

local function RowsOf(page)
    local found = {}
    local function Walk(f)
        if f.kind == "Button" and f.itemID and f.shown then found[#found + 1] = f end
        for _, child in ipairs(f.children) do Walk(child) end
    end
    Walk(page)
    table.sort(found, function(a, b) return a.order < b.order end)
    return found
end

local root = Frame("Frame")
local function RowPoint(row, point, _, y)
    if point == "TOPLEFT" and type(y) == "number" then row.order = -y end
end
env.CreateFrame = function(kind, _, parent)
    local f = Frame(kind, parent)
    if kind == "Button" then rawset(f, "SetPoint", RowPoint) end
    return f
end

Buy.Build(root)
Buy.Show()
local buyMoney = moneyBoxes[1]
local search
for _, child in ipairs(root.children[1].children[1].children) do
    for _, c in ipairs(child.children) do if c.kind == "EditBox" then search = c end end
end
check("Buy has a search box", search ~= nil)
check("with nothing watched, Buy's list is empty", #RowsOf(root) == 0)

search:SetText("lotus")
local rows = RowsOf(root)
check("typing searches your scans by name", #rows == 2 and rows[1].itemID == 101 and rows[2].itemID == 103)
check("and the first is picked into the Watch box, a silver under its price", buyMoney.amount == 400)

local function Click(label, from)
    for i = #buttons, 1, -1 do
        local b = buttons[i]
        if b.label == label and b.shown and (not from or b.parent == from) then return b.click() end
    end
    error("no button " .. label)
end

buyMoney.amount = 600
Click("Watch")
check("Watch adds the picked item at your price", Watch.Target(101) == 600)
check("and redraws the panel", refreshed > 0)
modified = true
env.C_Item.GetItemInfo = function(id) return itemNames[id], "link:" .. id end
rows[2].scripts.OnClick(rows[2])
check("a modified click links the row's item instead of picking it", linked == "link:103" and not rows[2].picked.shown)
modified = false
env.C_Item.GetItemInfo = function() return nil end
rows[2].scripts.OnClick(rows[2])
buyMoney.amount = 50
Click("Watch")
check("a second item joins it", Watch.Target(103) == 50)
check("beside the auction house, a picked row's listings are left to Blizzard's window", browse.item == nil
    and browse.page == nil)
browse.covering = true
Buy.Show()
local buyPage = root.children[1]
check("in the full window, Buy shows the auction house's own search beside its views", browse.page == buyPage
    and browse.column == buyPage.children[1] and browse.bought == nil)
rows = RowsOf(root)
rows[1].scripts.OnClick(rows[1])
check("and a row picked there shows its listings", browse.item == rows[1].itemID)
browse.covering = nil
Buy.Show()
check("beside the auction house again, the search goes", browse.page == nil)

search:SetText("")
rows = RowsOf(root)
check("cleared, Buy lists only the Watch List", #rows == 2)
check("under your price first", rows[1].itemID == 101 and rows[2].itemID == 103)
check("its price in green when at or under yours", rows[1].price.r == GREEN.r and rows[2].price.r == WHITE.r)
local stop
for _, c in ipairs(rows[2].children) do if c.kind == "Button" and c.label == "x" then stop = c end end
check("a watched row has an x", stop and stop.shown)
stop.click()
rows = RowsOf(root)
check("which takes it off the list", Watch.Target(103) == nil and #rows == 1 and rows[1].itemID == 101)

uncached[101] = true
Buy.Draw()
check("a listed item whose data the client has not loaded is asked for once",
    #asked == 1 and #asked[1].ids == 1 and asked[1].ids[1] == 101)
Buy.Draw()
check("and not again on the next draw", #asked == 1)
uncached[101] = nil
asked[1].fn()
check("its arrival draws the page again, with its name", RowsOf(root)[1].name.text == "Black Lotus")

rows[1].scripts.OnClick(rows[1])
local watchBox
for _, b in ipairs(buttons) do if b.label == "Update" and b.shown then watchBox = b.parent end end
Click("x", watchBox)
check("the Watch box's x stops watching the picked item", Watch.Target(101) == nil and #RowsOf(root) == 0)

local window = Frame("Frame")
Prices.Build(window)
Prices.Show()
rows = RowsOf(window)
check("Prices lists your bags with a scan price, not the Watch List", #rows == 2 and rows[1].itemID == 104
    and rows[2].itemID == 102)
local pricesMoney = moneyBoxes[#moneyBoxes]
pricesMoney.amount = 65
Click("Watch")
check("Prices keeps the Watch box for the item it shows", Watch.Target(104) == 65)
Buy.Draw()
rows = RowsOf(root)
check("and what it watches shows on Buy", #rows == 1 and rows[1].itemID == 104)

local filter
for _, b in ipairs(buttons) do if b.label == "All Items" then filter = b end end
check("Prices has a filter beside its search, on All Items", filter ~= nil)
local function Pick(text)
    filter.click()
    for _, radio in ipairs(menu.radios) do
        if radio.text == text then return radio.setSelected(radio.data) end
    end
    error("no filter " .. text)
end
filter.click()
local names = {}
for _, radio in ipairs(menu.radios) do names[#names + 1] = radio.text end
check("the filter offers all items, all writs, then each profession by its client name",
    table.concat(names, ",") == "All Items,All Writs,Alchemy,Tailoring")
check("All Items is the one picked at first", menu.radios[1].isSelected(menu.radios[1].data)
    and not menu.radios[2].isSelected(menu.radios[2].data))

local function IDs()
    local ids = {}
    for _, row in ipairs(RowsOf(window)) do ids[#ids + 1] = row.itemID end
    return table.concat(ids, ",")
end
Pick("All Writs")
check("All Writs lists every writ in your scans by name, each once", IDs() == "201,203,202")
check("the button names the filter", filter.label == "All Writs")
Pick("Tailoring")
check("a profession lists only the writs it fills, a shared one too", IDs() == "203,202")
check("and the button names the profession", filter.label == "Tailoring")
check("the first of them is picked for the chart", lastChart.painted == 203)
Pick("Alchemy")
check("a writ that is not in your scans is left out", IDs() == "201,203")
local pricesSearch
for _, child in ipairs(window.children[1].children) do
    for _, c in ipairs(child.children) do if c.kind == "EditBox" then pricesSearch = c end end
end
pricesSearch:SetText("mana")
check("typing searches within the filter", IDs() == "201")
pricesSearch:SetText("lotus")
check("so an item outside it is not found", IDs() == "")
pricesSearch:SetText("")
Pick("All Items")
check("All Items goes back to your bags", IDs() == "104,102" and filter.label == "All Items")
bank = { [101] = 2, [102] = 1, [105] = 9 }
Prices.Draw()
check("with the bank kept, its items with a scan price join the list, most valuable first", IDs() == "102,101,104")
bank = nil
Prices.Draw()
check("and without it, the list is your bags alone", IDs() == "104,102")

local views = tabBars[#tabBars]
local labels = {}
for i, item in ipairs(views.items) do labels[i] = item.label end
check("Price Graph's list has a switch over it: Items, Dropped, Rose and Watch List, on Items",
    table.concat(labels, ",") == "Items,Dropped (price),Rose (price),Watch List" and views.painted == "items")
local function Notes()
    local notes = {}
    for _, row in ipairs(RowsOf(window)) do notes[#notes + 1] = row.itemID .. "=" .. row.price.text end
    return table.concat(notes, ";")
end
local note = pricesSearch.parent.children[2]
views.onPick("dropped")
check("with one day of prices, Dropped lists nothing and says what it needs", IDs() == ""
    and note.text == "Needs prices on two days." and views.painted == "dropped")
check("and the filter, which is for Items, is put away", not filter.shown)
movers = { dropped = { 102, 101 }, rose = { 103 }, price = { [101] = 450, [102] = 1000, [103] = 180 },
    change = { [101] = -10, [102] = -50, [103] = 100 } }
Prices.Draw()
check("Dropped lists the biggest drops first, each with today's price and its change in red",
    Notes() == "102=1000  <red>-50%;101=450  <red>-10%" and note.text == "Biggest drops, last two days")
check("the first is picked for the chart, as on any list", lastChart.painted == 102)
local dropped = RowsOf(window)
dropped[2].scripts.OnClick(dropped[2])
check("and picking a row draws its chart", lastChart.painted == 101)
views.onPick("rose")
check("Rose lists the rises, in green", Notes() == "103=180  <green>+100%" and lastChart.painted == 103
    and note.text == "Biggest rises, last two days")
movers.rose = {}
Prices.Draw()
check("a day when nothing rose says so", IDs() == "" and note.text == "No item's price moved.")
pricesSearch:SetText("lotus")
check("typing still searches your scans by name", IDs() == "101,103")
pricesSearch:SetText("")
views.onPick("items")
check("Items is your bags again, with the filter back and scan prices on its rows", IDs() == "104,102"
    and filter.shown and Notes() == "104=70;102=2000")

Watch.Set(103, 100)
views.onPick("watch")
check("Watch List lists what you watch, under your price first, away from the auction house",
    IDs() == "103,104" and views.painted == "watch" and note.text == "Watch List: 2, 1 at or under your price")
check("with scan prices, green when at or under yours, and no filter", Notes() == "103=90;104=70"
    and RowsOf(window)[1].price.r == GREEN.r and not filter.shown)
check("the first is picked for the chart", lastChart.painted == 103)
local watchStop
for _, c in ipairs(RowsOf(window)[1].children) do if c.kind == "Button" and c.label == "x" then watchStop = c end end
check("a row's x is there", watchStop and watchStop.shown)
watchStop.click()
check("and takes it off the list", Watch.Target(103) == nil and IDs() == "104")
Watch.Remove(104)
Prices.Draw()
check("an empty watch list says how to add to it", IDs() == ""
    and note.text == "Nothing on your watch list. Search an item to watch it.")
views.onPick("items")

local function Line(start)
    local found
    local function Walk(f)
        if f.kind == "FontString" and f.shown and type(f.text) == "string" and f.text:find(start, 1, true) == 1 then
            found = f
        end
        for _, child in ipairs(f.children) do Walk(child) end
    end
    Walk(window)
    return found
end
local HEAD_H, LINE_H = 48, 15
local sub = Line("Your last scan:")
local head = sub.parent
check("with no price at the other house, the picked item's header is as it was", Line("Blackwater:") == nil
    and head.height == HEAD_H)
others[104] = 73
Prices.Draw()
check("with one, a line under the header gives the other house's price to the copper and its age",
    Line("Blackwater:").text == "Blackwater: 73 each, 1h ago" and head.height == HEAD_H + LINE_H)
check("prices within a tenth of each other after the cut say no more", Line("After the cut") == nil)
others[104] = 80
Prices.Draw()
check("clearly more there says how much one makes after the cut each way",
    Line("After the cut").text == "After the cut, one sells for 10 more at Blackwater."
    and head.height == HEAD_H + 2 * LINE_H)
others[104] = 40
Prices.Draw()
check("and clearly less says that", Line("After the cut").text == "After the cut, one sells for 28 less at Blackwater.")
houseKnown = false
Prices.Draw()
check("until the house is known to be this realm's, the price shows with no word on which sells for more",
    Line("Blackwater:").text == "Blackwater: 40 each, 1h ago" and Line("After the cut") == nil
    and head.height == HEAD_H + LINE_H)
houseKnown = true
others[104] = nil
Prices.Draw()
check("the lines go when the price does", Line("Blackwater:") == nil and Line("After the cut") == nil
    and head.height == HEAD_H)

local opened, marketOn = nil, false
ns.Market.On = function() return marketOn end
ns.Market.Window.Open = function(page) opened = page end
check("the Price Graph opens on an item from elsewhere only with The Market on",
    ns.MarketShowPrices(101) == false and opened == nil)
marketOn = true
Pick("Tailoring")
views.onPick("rose")
check("with The Market on it opens the window on Price Graph", ns.MarketShowPrices(101) == true and opened == "prices")
check("back on Items and All Items, whatever list and filter were showing", views.painted == "items"
    and filter.label == "All Items" and filter.shown)
local picked
for _, row in ipairs(RowsOf(window)) do if row.itemID == 101 and row.picked.shown then picked = row end end
check("searched by the item's name, with the item picked and its chart drawn", pricesSearch.text == "Black Lotus"
    and picked ~= nil and lastChart.painted == 101)
pricesSearch:SetText("")
Prices.Draw()
ns.Market.On, ns.Market.Window.Open = nil, nil

local buyViews = tabBars[1]
local function Labels(bar)
    local list = {}
    for i, item in ipairs(bar.items) do list[i] = item.label end
    return table.concat(list, ",")
end
check("with Cheap Upgrades off, Buy has no Upgrades view", Labels(buyViews) == "Watch List,Searches")
upgradesOn = true
stored.upgradesMax = 5000
Buy.Show()
check("turned on, an Upgrades view joins Buy's", Labels(buyViews) == "Watch List,Searches,Upgrades")
upgradeGains[102], upgradeGains[104] = 2.5, 6
upgradeLevels[102], upgradeLevels[104] = 24, 12
stored.sortUpgrades = ""
buyViews.onPick("upgrades")
local upMoney = moneyBoxes[#moneyBoxes]
local upBox = upMoney.parent
local upList
for i, child in ipairs(upBox.parent.children) do
    if child == upBox then upList = upBox.parent.children[i + 1] end
end
local function UpRows() return RowsOf(upList) end
rows = UpRows()
check("Upgrades lists its gear, the biggest gain first", #rows == 2 and rows[1].itemID == 104 and rows[2].itemID == 102)
check("each row with its level, gain and price", rows[1].price.text == "Level 12  +6.0%  70"
    and rows[2].price.text == "Level 24  +2.5%  2000")
local sorts = sortPicks.header
check("sorts by Gain or Level, kept in sortUpgrades, Gain by default", sorts.setting == "sortUpgrades"
    and sorts.default == "gain" and table.concat(sorts.keys, ",") == "gain,level")
stored.sortUpgrades = "level:down"
sorts.onSort()
rows = UpRows()
check("by level, the highest required level first", rows[1].itemID == 102 and rows[2].itemID == 104)
stored.sortUpgrades = "level:up"
sorts.onSort()
rows = UpRows()
check("turned round, the lowest first", rows[1].itemID == 104 and rows[2].itemID == 102)
stored.sortUpgrades = ""
sorts.onSort()
rows = UpRows()
check("worked out once on showing", finds == 1)
check("its price box shows your price", upMoney.amount == 5000)
Buy.Draw()
check("a plain redraw uses the last result", finds == 1)
upMoney.onChange(upMoney, 3000)
check("a new price is kept and works the list out again", stored.upgradesMax == 3000 and finds == 2)
upMoney.onChange(upMoney, 0)
check("an empty price is not kept", stored.upgradesMax == 3000 and finds == 2)
rows[2].scripts.OnClick(rows[2])
check("beside the auction house, a click searches Blizzard's Buy tab by its name", ran and ran.text == "Arcanite Bar"
    and not ran.exact)
browse.covering = true
Buy.Show()
rows = UpRows()
rows[1].scripts.OnClick(rows[1])
check("in the full window, a click shows its listings", browse.item == 104)
browse.covering = nil
check("showing the page again works the list out again", finds == 3)
for id in pairs(upgradeGains) do upgradeGains[id] = nil end
upgradesWhy = "weights"
Buy.Refresh()
check("with no weights the view says so", #UpRows() == 0
    and upList.children[2].text == "Turn on the BiS List to weigh gear for upgrades.")
upgradesOn = false
Buy.Show()
check("turned off, the view goes and Buy is back on the Watch List", Labels(buyViews) == "Watch List,Searches"
    and buyViews.painted == "watch")

ordersOn = true
stored.sortOrders, stored.goalCrates, stored.goalWrits, stored.planMode = "", 0, 0, "cheapest"
Buy.Show()
check("Crates & Writs on, an Orders view joins Buy's", Labels(buyViews) == "Watch List,Searches,Orders")
orderList = { 301, 302, 303 }
itemNames[301], itemNames[302], itemNames[303] = "Waylaid Crate: Herbs", "Waylaid Crate: Ore", "Waylaid Crate: Gems"
orderCosts[301], orderGoods[301], orderHave[301], orderNeed[301] = 70, 104, 3, 10
orderCosts[302], orderGoods[302] = 0, 102
orderGoods[303] = 101
buyViews.onPick("orders")
local kindBar, modeBar
for _, bar in ipairs(tabBars) do
    if bar.items[1].key == "crates" then kindBar = bar end
    if bar.items[1].key == "cheapest" then modeBar = bar end
end
check("its own tabs pick crates or writs, crates first", kindBar.items[1].key == "crates"
    and kindBar.items[2].key == "writs" and kindBar.painted == "crates")
local orderFrame
for _, child in ipairs(kindBar.parent.children) do
    local first = child.children[1]
    if first and first.kind == "EditBox" and first.hint then orderFrame = child end
end
check("its search is its own", orderFrame.children[1].hint.text == "Search by name")
rows = RowsOf(orderFrame)
check("lists crates in the order given", #rows == 3 and rows[1].itemID == 301 and rows[3].itemID == 303
    and orderKinds[#orderKinds] == "crates:")
check("sorted by gold per Favor by default", orderSort == "each:false")
orderEach[301], orderRewards[301] = 14, 5
Buy.Draw()
rows = RowsOf(orderFrame)
check("each with its Favor and gold per Favor", rows[1].price.text == "5 Favor  14 each")
stored.sortOrders = "cost:up"
Buy.Draw()
rows = RowsOf(orderFrame)
check("by cost, each with what you hold, what it needs and what the rest costs", orderSort == "cost:true"
    and rows[1].price.text == "3/10  70")
check("held in full says Ready, unpriced says so", rows[2].price.text == "Ready"
    and rows[3].price.text == "Not in your scans yet")
rows[1].scripts.OnClick(rows[1])
check("a click searches for the goods that fill it", ran and ran.text == "Peacebloom")
local goalBox
for _, child in ipairs(orderFrame.parent.children) do
    for _, inner in ipairs(child.children) do
        if inner.kind == "EditBox" and inner.estimate then goalBox = inner end
    end
end
check("the goal says how much Favor you have", goalBox and goalBox.label.text == "Favor to Earn (you have 45)")
orderBest = 14
goalBox.text = "100"
goalBox.scripts.OnTextChanged(goalBox, true)
check("a goal is kept and priced at the best rate", stored.goalCrates == 100 and goalBox.estimate.text == "about 1400")
goalBox.text = ""
goalBox.scripts.OnTextChanged(goalBox, true)
check("an empty goal prices nothing", stored.goalCrates == 0 and goalBox.estimate.text == "")
orderFrame.children[1].text = "o"
Buy.Draw()
check("typing goes to its own list, not your scans", orderKinds[#orderKinds] == "crates:o" and #RowsOf(orderFrame) == 3)
orderFrame.children[1].text = ""
kindBar.onPick("writs")
check("the writs tab lists writs", orderKinds[#orderKinds] == "writs:" and kindBar.painted == "writs")
check("with its goal in reputation", goalBox.label.text == "Reputation to Earn")
check("writs pick Cheapest or Fastest", modeBar.shown and modeBar.painted == "cheapest")
modeBar.onPick("fastest")
check("and keep the pick", stored.planMode == "fastest" and modeBar.painted == "fastest")
kindBar.onPick("crates")
check("crates have only the cheapest", not modeBar.shown)
local planButton, runsButton, routeButton
for _, b in ipairs(buttons) do
    if b.label == "Plan" then planButton = b end
    if b.label == "Runs" then runsButton = b end
    if b.label == "Route" then routeButton = b end
end
check("no Route without a plan", not routeButton.shown)
stored.goalCrates = 60
planButton.click()
check("Plan asks for the goal with the pick", planState.made == "crates:60:fastest")
check("and says when there is nothing to plan", orderFrame.children[2].text
    == "Nothing to plan: scan the auction house or set an amount to earn.")
planState.next = { orders = { { id = 301, reward = 40 } }, toBuy = { 104, 102 }, total = 500,
    left = { [104] = 7, [102] = 1 }, now = { [104] = 30, [102] = 90 }, against = { [104] = "over" } }
planButton.click()
rows = RowsOf(orderFrame)
check("a plan lists what is left to buy, then what to hand in", #rows == 3 and rows[1].itemID == 104
    and rows[2].itemID == 102 and rows[3].itemID == 301)
check("with how many and the price against the plan's", rows[1].price.text == "x7  <over>30|r"
    and rows[2].price.text == "x1  90")
check("and who takes it", rows[3].price.text == "Dokimi")
check("its note counts the orders, the reward and what is left to buy", orderFrame.children[2].text
    == "1 crates for 40 Favor; 500 left to buy")
check("Plan becomes Clear Plan", planButton.text == "Clear Plan")
routeButton.click()
check("Route sets off round the plan", routeButton.shown and planState.routed == planState.current)
local shopButton
for _, b in ipairs(buttons) do
    if b.label == "" then shopButton = b end
end
local shopNote = shopButton.parent.children[2]
check("a plan shows its Buy button, which first checks every price", shopButton.parent.shown
    and shopButton.text == "Check Prices (2)" and shopButton.enabled)
shopButton.click()
check("and runs the plan's buying", shop.bought == 1 and shop.boughtPlan == planState.current)
shop.states[104] = { "ready", 7, 210, 7, 210, 20 }
shop.states[102] = { "none", 0, 0, 0, 0, 0 }
shop.step, shop.a, shop.b, shop.c = "buy", 104, 7, 210
shop.totals = { 210, 1 }
Buy.Draw()
rows = RowsOf(orderFrame)
check("live prices take the scan's place on the shopping list", rows[1].price.text == "x7  210"
    and rows[2].price.text == "x1  none listed")
check("the button names the next buy", shopButton.text == "Buy Peacebloom x7 for 210" and shopButton.enabled)
check("the note totals the rest and counts what is not listed",
    shopNote.text == "210 for the rest at today's prices; 1 not listed")
shop.states[104] = { "ready", 5, 150, 5, 150, 5 }
shop.states[102] = { "stacks", 0, 0, 0, 0, 3 }
money = 100
Buy.Draw()
rows = RowsOf(orderFrame)
check("fewer listed than needed, or more than your gold, says so", rows[1].price.text == "x5/7  <over>150|r"
    and rows[2].price.text == "x1  only in bigger stacks" and shopNote.text:find("110 short", 1, true))
shop.held = { [104] = 7 }
Buy.Draw()
rows = RowsOf(orderFrame)
check("goods held back for their writ say so", rows[1].price.text == "x7  waits for its writ")
shop.held = nil
money = 1000
shop.risk, shop.armed, shop.ready = { [104] = { "usual", 20 } }, 104, false
Buy.Draw()
check("over its usual price, a second click buys, after a moment",
    shopButton.text == "Confirm: Peacebloom x7 for 210" and not shopButton.enabled
    and shopNote.text == "Over its usual 20: click again to buy")
rows = RowsOf(orderFrame)
check("and its row warns", rows[1].price.text == "x5/7  <warn>150|r")
shop.risk[104], shop.ready = { "raised", 25 }, true
Buy.Draw()
check("as does a price that went up here", shopButton.enabled
    and shopNote.text == "Up from 25 when you first saw it: click again to buy")
shop.risk[104] = { "missed", 22 }
Buy.Draw()
check("or one that rose after a buy failed", shopNote.text == "Up from 22, the price you clicked: click again to buy")
shop.risk[104] = { "raised", 25 }
shop.step, shop.c, shop.quoted = "quoted", 260, { total = 260, cost = 210 }
Buy.Draw()
check("a quote over the price asks again", shopButton.text == "Confirm: Peacebloom x7 for 260"
    and shopNote.text == "The game asks 260, more than 210: click again to buy")
shop.risk, shop.quoted.item, shop.quoted.count = nil, 104, 5
Buy.Draw()
rows = RowsOf(orderFrame)
check("and the quote takes the row's price, warned", rows[1].price.text == "x5/7  <warn>260|r")
shop.quoted.item = 102
Buy.Draw()
rows = RowsOf(orderFrame)
check("a quote for another item leaves the row as listed", rows[1].price.text == "x5/7  150")
shop.risk = { [104] = { "raised", 25 } }
shop.step = "busy"
Buy.Draw()
check("while buying the button waits", shopButton.text == "Buying" and not shopButton.enabled)
shop.step = "done"
Buy.Draw()
check("with only unlisted goods left it is done", shopButton.text == "Bought all that is listed at a good price")
rows[1].scripts.OnClick(rows[1], "RightButton")
check("a right click on an item checks its price again", shop.rechecked == 104)
shop.rechecked = nil
rows[3].scripts.OnClick(rows[3], "RightButton")
check("but not on an order", shop.rechecked == nil)
shop.states, shop.risk, shop.armed, shop.quoted, shop.step, shop.a = {}, nil, nil, nil, "check", 2
Buy.Draw()
planState.current.unpriced = true
Buy.Draw()
check("a total missing some prices says so", orderFrame.children[2].text == "1 crates for 40 Favor; 500+ left to buy")
rows[3].scripts.OnClick(rows[3])
check("a click on an order marks who takes it", placed and placed[1] == "Dokimi" and placed[2] == 1411)
rows[1].scripts.OnClick(rows[1])
check("a click on an item searches for it", ran and ran.text == "Peacebloom")
planState.current.toBuy, planState.current.pouches = {}, 250
Buy.Draw()
check("all bought, it says what is left to hand in, with the pouches", orderFrame.children[2].text
    == "1 left to hand in; a click marks where on your map; Coin Pouches about 250")
planState.runs[1] = { kind = "crates", began = 0, ended = 1800, reward = 40, spent = 900, pouch = 0,
    done = { { id = 302, reward = 40, cost = 800 } } }
runsButton.click()
rows = RowsOf(orderFrame)
check("Runs lists what each run handed in and its cost", #rows == 1 and rows[1].itemID == 302
    and rows[1].price.text == "40 Favor  800")
check("with the last run's summary", orderFrame.children[2].text == "Last run: 40 Favor in 30 min, spent 900")
check("Runs becomes Back", runsButton.text == "Back")
check("the Buy button hides with the runs", not shopButton.parent.shown)
check("Route hides with the runs", not routeButton.shown)
runsButton.click()
check("Back shows the plan again", #RowsOf(orderFrame) == 1 and runsButton.text == "Runs")
planButton.click()
check("Clear Plan clears it and the orders come back", planState.cleared == 1 and #RowsOf(orderFrame) == 3
    and planButton.text == "Plan" and not routeButton.shown)
kindBar.onPick("writs")
orderList = nil
Buy.Draw()
check("without QoL's data the view says so", #RowsOf(orderFrame) == 0
    and orderFrame.children[2].text == "Turn on Quality of Life")
local stops = shop.stopped
Buy.Hide()
check("leaving Buy stops checking prices", shop.stopped == stops + 1)
ordersOn = false
Buy.Show()
check("turned off, the view goes and Buy is back on the Watch List", Labels(buyViews) == "Watch List,Searches"
    and buyViews.painted == "watch")

print(("test-market-buy-watch: %d checks passed"):format(checks))
