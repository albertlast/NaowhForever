-- Run with Lua 5.1 from the repository root: what the Ledger counts of your posts, each item's resale and sell
-- rate from its rows (Market.Resale), and the tooltip lines that show them.
local World = dofile("Tools/regression/market_world.lua")
local Load = dofile("Tools/regression/load_files.lua")

local checks = 0
local function Check(label, value) assert(value, label); checks = checks + 1 end

local CLOTH, SWORD, ORE = 2589, 7000, 2770
local t = World.Setup({ money = 100000 })
local ns, env, S = t.ns, t.env, t.ns.MarketSettings
local post

ns.Shared.CharacterData = function(key, create)
    local all = t.account[key]
    if not all and create then
        all = {}
        t.account[key] = all
    end
    if all and not all["Player-1"] and create then all["Player-1"] = {} end
    return all and all["Player-1"]
end
ns.THEME = { accent = { r = 0, g = 0.57, b = 0.93 }, fg = { r = 1, g = 1, b = 1 }, muted = { r = 0.5, g = 0.5, b = 0.5 } }
ns.Market.Style = { HAVE_RGB = { r = 0.3, g = 0.82, b = 0.48 }, RED_RGB = { r = 0.97, g = 0.44, b = 0.44 } }
env.Enum.TooltipDataType = { Item = 0 }
env.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end }
env.TooltipUtil = { GetDisplayedItem = function(tooltip) return nil, tooltip.link end }
env.C_CurrencyInfo = { GetCoinTextureString = function(copper) return copper .. "c" end }
env.C_Item.DoesItemExist = function(loc) return loc.IsValid and loc:IsValid() or false end
env.GetTime = function() return 0 end
env.IsLoggedIn = function() return true end
env.IsShiftKeyDown = function() return false end
env.C_MerchantFrame = {}
env.C_AuctionHouse.GetAuctionInfoByID = function() end
for _, name in ipairs({ "BuyMerchantItem", "BuybackItem", "TakeInboxMoney", "TakeInboxItem", "AutoLootMailItem",
    "SendMail" }) do
    env[name] = function() end
end
env.C_Container.UseContainerItem = function() end
env.C_MerchantFrame.SellAllJunkItems = function() end
Load({ "NaowhForever_Market/Ledger.lua", "NaowhForever_Market/Resale.lua", "NaowhForever_Market/UI/Tooltip.lua" }, env)

local M = t.M
local Ledger, Resale = M.Ledger, M.Resale
local function Data() return t.account.marketLedger["Player-1"] end
local function Slot(bag, slot) return env.ItemLocation:CreateFromBagAndSlot(bag, slot) end
local function Row(kind, item, qty, amount)
    local d = Data()
    local n = #d.at + 1
    d.at[n], d.kind[n], d.item[n], d.qty[n], d.amount[n], d.who[n] = t.now, kind, item, qty, amount, ""
    Ledger.version = Ledger.version + 1
end

t.now = 1000
t.bags[0] = { World.Stack(CLOTH, 20), World.Stack(SWORD, 1), World.Stack(ORE, 40), World.Stack(SWORD, 3) }
ns.Apply()
env.C_AuctionHouse.PostCommodity(Slot(0, 3), 2, 40, 10)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 1)
Check("with Record Gold off no post is counted", t.account.marketLedger == nil)

S.Set("enabled", true)
S.Set("ledger", true)
t.Fire("PLAYER_LOGIN")
ns.Apply()
Check("the post calls are hooked with the rest", #t.hooks == 14)

env.C_AuctionHouse.PostCommodity(Slot(0, 3), 2, 40, 10)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 2)
Check("a commodity posted counts its quantity once made", Data().posted[ORE] == 40)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 3)
Check("and only once", Data().posted[ORE] == 40)

t.now = 1100
env.C_AuctionHouse.PostItem(Slot(0, 2), 2, 1, nil, 5000)
Check("an item waiting on its warning is not counted yet", Data().posted[SWORD] == nil)
env.C_AuctionHouse.ConfirmPostItem(Slot(0, 2), 2, 1, nil, 5000)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 4)
Check("confirmed and made, it counts one", Data().posted[SWORD] == 1)

env.C_AuctionHouse.PostItem(Slot(0, 4), 2, 3, nil, 5000)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 5)
t.Fire("AUCTION_MULTISELL_UPDATE", 1, 3)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 6)
t.Fire("AUCTION_MULTISELL_UPDATE", 2, 3)
t.Fire("AUCTION_MULTISELL_FAILURE")
t.Fire("AUCTION_MULTISELL_UPDATE", 3, 3)
Check("a multisell counts each auction it made, and stops when it fails", Data().posted[SWORD] == 3)

env.C_AuctionHouse.PostCommodity(Slot(0, 1), 2, 20, 10)
t.Fire("AUCTION_HOUSE_POST_ERROR")
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 7)
Check("a refused post counts nothing", Data().posted[CLOTH] == nil)
env.C_AuctionHouse.PostCommodity(Slot(5, 1), 2, 20, 10)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 8)
Check("nor does a post of an empty slot", Data().posted[CLOTH] == nil)

Row("auction", CLOTH, 10, -1000)
Row("auction", CLOTH, 10, -3000)
Row("auction", CLOTH, 5, 1900)
Row("auction", CLOTH, 5, 2100)
Row("expired", CLOTH, 4, 0)
Row("cancelled", CLOTH, 6, 0)
Row("vendor", CLOTH, 20, -500)
Row("auction", SWORD, 1, 9500)
Row("expired", SWORD, 2, 0)
Row("auction", "Item " .. ORE, 40, -400)
local cloth = Resale.Of(CLOTH)
Check("only auction house purchases count as bought", cloth.bought == 20 and cloth.paid == 4000)
Check("sales are what came after the cut", cloth.sold == 10 and cloth.got == 4000)
Check("the average prices are per item", Resale.BuyPrice(cloth) == 200 and Resale.SellPrice(cloth) == 400)
Check("profit is what sold times the gap between them", Resale.Profit(cloth) == 10 * (400 - 200))
Check("the sell rate is sold over sold, expired and cancelled", Resale.Rate(cloth) == 0.5)
local sword = Resale.Of(SWORD)
Check("an item never bought has no buy price and no profit", Resale.BuyPrice(sword) == nil
    and Resale.Profit(sword) == nil and sword.posted == 3 and Resale.Rate(sword) == 1 / 3)
Check("a row kept by name counts for its item once the name is known", Resale.Of(ORE).bought == 40
    and Resale.Of(ORE).posted == 40)
Check("an item with no auction rows has nothing", Resale.Of(12345) == nil)
Row("auction", 4306, 1, -100)
Row("auction", 4306, 50, 50000)
Check("profit counts only as many sold as were bought", Resale.Profit(Resale.Of(4306)) == 1 * (1000 - 100))

local list, out = {}, {}
Resale.Items(Ledger.Characters({}), t.now + 101, out, list)
Check("rows before the range are left out, posts are not", #list == 2 and out[CLOTH] == nil and out[SWORD].posted == 3)

M.C.LEDGER_POSTED_ITEMS = 2
t.now = 2000
t.bags[1] = { World.Stack(9001, 1) }
env.C_AuctionHouse.PostCommodity(Slot(1, 1), 2, 1, 10)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 9)
Check("past the cap the item posted longest ago is dropped", Data().posted[ORE] == nil and Data().posted[9001] == 1
    and Data().postedAt[ORE] == nil and Data().posted[SWORD] == 3)

local function Hover(itemID)
    local tooltip = { link = "item:" .. itemID, lines = {} }
    function tooltip:GetOwner() end
    function tooltip:AddLine(text) self.lines[#self.lines + 1] = text end
    function tooltip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = left .. " | " .. right end
    post(tooltip, { id = itemID })
    return table.concat(tooltip.lines, "\n")
end

local text = Hover(CLOTH)
Check("the Ledger's tooltip lines start off", not text:find("You paid") and not text:find("Your sell rate"))
S.Set("tooltipBought", true)
S.Set("tooltipSellRate", true)
S.Set("tooltipAuctions", true)
text = Hover(CLOTH)
Check("on, the tooltip shows what you paid each", text:find("You paid | 200c each", 1, true))
Check("your sell rate", text:find("Your sell rate | 50%", 1, true))
Check("and how many sold and expired", text:find("Your auctions | 10 sold, 4 expired", 1, true))
text = Hover(SWORD)
Check("an item never bought shows no price paid", not text:find("You paid") and text:find("Your sell rate | 33%", 1, true))
text = Hover(12345)
Check("an item with no record shows none of them", not text:find("Your"))
S.Set("tooltipStyle", "compact")
Check("Compact shows them too", Hover(CLOTH):find("You paid | 200c each", 1, true))
S.Set("tooltipStyle", "detailed")

Row("auction", CLOTH, 10, 6000)
Check("a new row is in the next tooltip", Hover(CLOTH):find("Your auctions | 20 sold, 4 expired", 1, true))

S.Set("ledger", false)
ns.Apply()
local before = Data().posted[SWORD]
env.C_AuctionHouse.PostItem(Slot(0, 2), 2, 1, nil, 5000)
t.Fire("AUCTION_HOUSE_AUCTION_CREATED", 10)
Check("turned off, posts are not counted", Data().posted[SWORD] == before)
Check("and the tooltip still shows what was kept", Hover(CLOTH):find("You paid", 1, true))

print("market resale: " .. checks .. " checks passed")
