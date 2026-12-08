-- Run with Lua 5.1 from the repository root: The Market's groups. A group keeps its items and rules for the account and
-- tells its listeners when it changes; Sell prices a grouped item by its rules (undercut, held at the floor, clamped
-- to the ceiling, its normal price with nobody selling), posts no more than they allow, and Post Group puts the
-- group first in Up Next; My Auctions offers a grouped auction for cancel only when its repost stays at the floor.

local checks = 0
local function Check(label, value) assert(value, label); checks = checks + 1 end

local Page = dofile("Tools/regression/market_sell_page.lua")
local World = dofile("Tools/regression/market_world.lua")
local Stack, COMMODITY = Page.Stack, Page.COMMODITY

local ORE, HERB, CLOTH = 2770, 765, 2589

local t = Page.Setup({ bags = { [0] = { Stack(CLOTH, 40), Stack(ORE, 20), Stack(HERB, 10) } },
    status = { [ORE] = COMMODITY, [HERB] = COMMODITY, [CLOTH] = COMMODITY },
    scan = { [ORE] = 10000, [HERB] = 200, [CLOTH] = 50000 } })
local M, Sell = t.M, t.M.Sell
local G = M.Groups

local changes = 0
G.OnChange(function() changes = changes + 1 end)
Check("there are no groups to begin with", #G.List() == 0 and G.Of(ORE) == nil and #G.Items("Metal") == 0)
Check("a group is made once", G.Create("Metal") and not G.Create("Metal") and changes == 1)
G.Create("Herbs")
G.Add(ORE, "Metal")
G.Add(HERB, "Herbs")
Check("groups list by name", G.List()[1] == "Herbs" and G.List()[2] == "Metal")
Check("an item knows its group", G.Of(ORE) == "Metal" and G.Items("Metal")[1] == ORE and changes == 4)
G.Add(HERB, "Metal")
Check("an item is in one group at a time", G.Of(HERB) == "Metal" and #G.Items("Herbs") == 0 and #G.Items("Metal") == 2)
Check("a rename keeps the items", G.Rename("Metal", "Ores") and G.Of(ORE) == "Ores" and G.Get("Metal") == nil
    and not G.Rename("Ores", "Herbs"))
G.Delete("Herbs")
G.Remove(HERB)
Check("removing and deleting tell the listeners", G.Of(HERB) == nil and #G.List() == 1 and changes == 8)
Check("they are saved for the account", t.account.marketGroups.Ores ~= nil and t.account.marketGroupItems[ORE] == "Ores")

Check("a new group's prices are a share of the market value", G.Price("Ores", "floor", ORE) == 5000
    and G.Price("Ores", "normal", ORE) == 10000 and G.Price("Ores", "ceiling", ORE) == 20000)
G.SetFrom("Ores", "floor", "gold")
Check("in gold a price starts unset", G.Price("Ores", "floor", ORE) == nil)
G.Set("Ores", "floor", 4000)
G.SetFrom("Ores", "normal", "gold")
G.Set("Ores", "normal", 4500)
G.SetFrom("Ores", "ceiling", "gold")
G.Set("Ores", "ceiling", 6000)

local function Ore(rows)
    t.results.commodity[ORE] = rows
    t.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", ORE)
end
local function Theirs(price, quantity) return { unitPrice = price, quantity = quantity or 5, numOwnerItems = 0 } end

t.page.Show()
Sell.Pick(ORE)
local ore = Sell.Focus()
Ore({ Theirs(5000) })
local price, why = Sell.Price(ore)
Check("between the floor and ceiling the usual undercut stands", price == 5000 and why == "match")
Ore({ Theirs(9000) })
price, why = Sell.Price(ore)
Check("over the ceiling it posts at the normal price", price == 4500 and why == "overCeiling")
G.Set("Ores", "normal", 0)
Check("or at the ceiling with no normal price", (Sell.Price(ore)) == 6000)
G.Set("Ores", "normal", 4500)
G.Set("Ores", "under", "floor")
Ore({ Theirs(3000) })
price, why = Sell.Price(ore)
Check("under the floor it can post at the floor", price == 4000 and why == "floor")
G.Set("Ores", "under", "normal")
price, why = Sell.Price(ore)
Check("or at the normal price", price == 4500 and why == "belowNormal")
Ore({})
price, why = Sell.Price(ore)
Check("with nobody selling it is the normal price", price == 4500 and why == "normal")

G.Set("Ores", "keep", 5)
Check("Keep in Bags leaves that many unposted", Sell.Quantity(ore) == 15)
G.Set("Ores", "most", 10)
Check("Post at Most caps the post", Sell.Quantity(ore) == 10)
G.Set("Ores", "keep", 20)
t.Fire("BAG_UPDATE_DELAYED")
t.RunTimers()
Check("with nothing to spare it is held, not posted", Sell.Held(M.Bags.Get(ORE)) == "keep" and Sell.Left() == 2)
G.Set("Ores", "keep", 0)
G.Set("Ores", "most", 0)

Sell.PostGroup("Ores")
t.Fire("BAG_UPDATE_DELAYED")
t.RunTimers()
ore = Sell.Focus()
Check("Post Group puts its items first and picks the first", t.Rows()[1].entry.itemID == ORE and ore.itemID == ORE)
G.Set("Ores", "under", "skip")
Ore({ Theirs(3000) })
Check("an item under the floor that does not post is moved on from", Sell.Focus() == nil or Sell.Focus().itemID ~= ORE)
Check("and listed as held by its group", Sell.Held(ore) == "floor" and t.Rows()[#t.Rows()].entry == ore)
Sell.Pick(ORE)
Ore({ Theirs(3000) })
t.page.Draw()
Check("picked again it stays, with Post off", Sell.Focus() == ore and select(2, Sell.Price(ore)) == "held"
    and not t.post.enabled)
Sell.SetPrice(ORE, 3500)
t.page.Draw()
Check("until a price is typed by hand", t.post.enabled)

local function Key(itemID) return { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
local w = World.Setup({
    owned = { { auctionID = 1, itemKey = Key(ORE), quantity = 5, buyoutAmount = 5000, status = 0 },
        { auctionID = 2, itemKey = Key(CLOTH), quantity = 5, buyoutAmount = 5000, status = 0 } },
    keyInfo = { [ORE] = { isCommodity = true }, [CLOTH] = { isCommodity = true } },
})
local A, WG = w.M.Auctions, w.M.Groups
WG.Create("Ores")
WG.Add(ORE, "Ores")
WG.SetFrom("Ores", "floor", "gold")
WG.Set("Ores", "floor", 4500)
A.Start()
w.Fire("OWNED_AUCTIONS_UPDATED")
w.results.commodity[ORE] = { Theirs(4000), { unitPrice = 5000, quantity = 5, numOwnerItems = 5 } }
w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", ORE)
w.results.commodity[CLOTH] = { Theirs(4000), { unitPrice = 5000, quantity = 5, numOwnerItems = 5 } }
w.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", CLOTH)
Check("a grouped auction whose repost would go under its floor is not offered for cancel",
    A.Status(A.list[1]) == "floor" and not A.ToCancel(A.list[1]))
Check("an auction in no group still is", A.Status(A.list[2]) == "undercut" and A.NextUndercut() == A.list[2])
WG.Set("Ores", "floor", 3000)
Check("but one whose repost stays at or over the floor is", A.Status(A.list[1]) == "undercut")

print("market groups: " .. checks .. " checks passed")
