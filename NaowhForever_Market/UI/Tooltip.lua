-- Tooltip.lua: The Market's lines on item tooltips: what your stack fetches, how its price moved, what disenchanting it gives, the best way to sell it, what crafting it costs, the crates and writs it fills, and what you paid for it and how well it sells for you.
local ns = _G.NaowhForever

local T = ns.THEME
local Market = ns.Market
local S = Market.Settings
local St = Market.Style
local C = Market.C
local History = Market.History
local Worth = Market.Worth
local Houses = Market.Houses

local COIN_SIZE = 12
local MAX_FILLS = 3
local VENDOR_PRICE = 11
local COMPACT, EACH, STACK = "compact", "each", "stack"
local SWAPPED = { [EACH] = STACK, [STACK] = EACH }
local TEXT_HEAD = "The Market"
local TEXT_STACK = ns.L("Stack of %d")
local TEXT_DAYS = ns.L("Over %d days")
local TEXT_DAY = ns.L("Since yesterday")
local TEXT_CHANGE = "%+.0f%%"
local TEXT_AVERAGE = ns.L("%d-day average")
local TEXT_DISENCHANT = ns.L("Disenchant")
local TEXT_ABOUT = ns.L("about %s")
local TEXT_AUCTION = ns.L("Auction")
local TEXT_VENDOR = ns.L("Vendor")
local TEXT_EACH = ns.L("%s each")
local TEXT_EACH_STACK = ns.L("%s each, %s (stack)")
local TEXT_COUNT = ns.L("%s x%d")
local TEXT_BEST = { vendor = ns.L("Best: Vendor"), auction = ns.L("Best: Auction"),
    disenchant = ns.L("Best: Disenchant") }
local TEXT_BETTER = { vendor = ns.L("Better: Vendor"), auction = ns.L("Better: Auction"),
    disenchant = ns.L("Better: Disenchant") }
local TEXT_MARGIN = { vendor = ns.L("+%s over Vendor"), auction = ns.L("+%s over Auction"),
    disenchant = ns.L("+%s over Disenchant") }
local TEXT_UNDER_MARGIN = ns.L("Auction only +%s")
local TEXT_MADE_BY = ns.L("Made by")
local TEXT_YOU = ns.L("You")
local TEXT_WHO = "%s, %s"
local TEXT_MATS = ns.L("Materials %s")
local TEXT_MATS_MADE = ns.L("Materials %s, makes %d")
local TEXT_PROFIT = ns.L("profit %s")
local TEXT_LOSS = ns.L("loss %s")
local TEXT_UNPRICED = ns.L("Materials not all scanned")
local TEXT_INTO = ns.L("Crafts into")
local TEXT_OVER = ns.L("+%s a craft over selling it")
local TEXT_VIA = "%s (%s)"
local OUTLETS = { disenchant = TEXT_DISENCHANT, vendor = ns.L("Vendor") }
local TEXT_SOLD = ns.L("You sold %d")
local TEXT_SOLD_AT = ns.L("%s each, %s")
local TEXT_PAID = ns.L("You paid")
local TEXT_SELL_RATE = ns.L("Your sell rate")
local TEXT_AUCTIONS = ns.L("Your auctions")
local TEXT_SOLD_EXPIRED = ns.L("%d sold, %d expired")
local TEXT_PERCENT = "%d%%"
local PERCENT, HALF = 100, 0.5
local TEXT_FILLS = ns.L("Fills")
local TEXT_MORE = ns.L("%d more")

local hooked, fills
local lines = {}
local count = 0

local function On()
    return Market.On() and S.Get("tooltip")
end

local function Coins(copper)
    return C_CurrencyInfo.GetCoinTextureString(copper, COIN_SIZE)
end

local function StackPrices()
    local how = S.Get("tooltipStack")
    if S.Get("tooltipShift") and IsShiftKeyDown() then return SWAPPED[how] or how end
    return how
end

local function Add(left, right, color, leftColor)
    count = count + 1
    local line = lines[count] or {}
    lines[count] = line
    line[1], line[2], line[3], line[4] = left, right, color, leftColor
end

local function BagSlot(tooltip, itemID)
    local owner = tooltip:GetOwner()
    local bag = owner and owner.GetBagID and owner:GetBagID()
    local info = bag and C_Container.GetContainerItemInfo(bag, owner:GetID())
    if info and info.itemID == itemID then return info end
end

local function StackSize(tooltip, itemID)
    local info = BagSlot(tooltip, itemID)
    return info and info.stackCount or 1
end

local function Disenchant(link, itemID)
    local values = ns.Professions and ns.Professions.DisenchantValues
    if not values then return end
    local _, _, quality, baseLevel, _, _, _, _, equip, _, _, classID = C_Item.GetItemInfo(link)
    if not (quality and values.ItemTakes(itemID, classID, quality, equip)) then return end
    local level = C_Item.GetDetailedItemLevelInfo(link) or baseLevel
    local required = values.RequiredSkill(level, quality)
    local prices = ns.AuctionPriceList and ns.AuctionPriceList()
    local gross = prices and values.Expected(classID, quality, level, prices)
    return gross and values.AfterCut(gross), required
end

local function Price(each, stack, how)
    if stack == 1 then return Coins(each) end
    if how == EACH then return TEXT_EACH:format(Coins(each)) end
    if how == STACK then return Coins(each * stack) end
    return TEXT_EACH_STACK:format(Coins(each), Coins(each * stack))
end

local function Counted(text, stack, how)
    if stack == 1 or how == EACH then return text end
    return TEXT_COUNT:format(text, stack)
end

local function AddBest(info, each, vendor, disenchant, required, stack)
    local auction = each and Market.AfterCut(each)
    if info and info.isBound then auction = false end
    local P = ns.Professions
    local yours = false
    if P and required then yours = P.DisenchantDeals.MeetsSkill(required) and disenchant end
    local best, margin, second, complete = Worth.Best(vendor, auction, yours)
    if not best then return end
    if stack > 1 and StackPrices() ~= EACH then margin = margin * stack end
    local right = margin < 0 and TEXT_UNDER_MARGIN:format(Coins(-margin)) or TEXT_MARGIN[second]:format(Coins(margin))
    Add((complete and TEXT_BEST or TEXT_BETTER)[best], right, St.HAVE_RGB, T.accent)
end

local function ProfessionName(id)
    local info = id and C_TradeSkillUI.GetProfessionInfoBySkillLineID(id)
    return info and info.professionName or ""
end

local function Who(row)
    return TEXT_WHO:format(row.who or TEXT_YOU, ProfessionName(row.prof))
end

local function Via(text, row)
    local outlet = OUTLETS[row.outlet]
    if not outlet then return text end
    return TEXT_VIA:format(text, outlet)
end

local function Mats(cost, made)
    if made and made > 1 then return TEXT_MATS_MADE:format(Coins(cost), made) end
    return TEXT_MATS:format(Coins(cost))
end

local function ProfitLine(row, made)
    local up = row.profit >= 0
    Add(Mats(row.cost, made),
        Via((up and TEXT_PROFIT or TEXT_LOSS):format(Coins(math.abs(row.profit))), row),
        up and St.HAVE_RGB or St.RED_RGB)
end

local function QuoteLines(quote, made)
    if quote.profit then return ProfitLine(quote, made) end
    if quote.cost then return Add(Mats(quote.cost, made), "") end
    Add(TEXT_UNPRICED, "")
end

local function CostLines(itemID, known)
    if not S.Get("tooltipCrafts") then return end
    local Crafts = Market.Crafts
    local quote = Crafts.Teaches(itemID)
    if quote then
        local name = C_Item.GetItemNameByID(quote.output) or ""
        Add(quote.made > 1 and TEXT_COUNT:format(name, quote.made) or name,
            quote.sale and Via(Coins(quote.sale), quote) or "")
        return QuoteLines(quote)
    end
    if known then return end
    quote = Crafts.Cost(itemID)
    if not quote then return end
    Add(TEXT_MADE_BY, quote.skill and C_Spell.GetSpellName(quote.skill) or "")
    QuoteLines(quote, quote.made)
end

local function CraftLines(itemID)
    local Crafts = Market.Crafts
    local made = Crafts.Made(itemID)
    if made then
        Add(TEXT_MADE_BY, Who(made))
        if made.profit then ProfitLine(made, made.made) end
    end
    CostLines(itemID, made ~= nil)
    local into = Crafts.Into(itemID)
    if into and into ~= made then
        Add(TEXT_INTO, Via(C_Item.GetItemNameByID(into.output) or "", into))
        Add(Who(into), TEXT_OVER:format(Coins(into.gain)), St.HAVE_RGB)
    end
end

local function OtherLine(itemID, stack)
    if not S.Get("tooltipOther") then return end
    local price = Houses.Price(itemID)
    if price then Add(Houses.Name(), Price(price, stack, StackPrices())) end
end

local function AverageLine(itemID)
    if not S.Get("tooltipAverage") then return end
    local average = History.Average(itemID, C.CHANGE_DAYS)
    if average then Add(TEXT_AVERAGE:format(C.CHANGE_DAYS), Coins(average)) end
end

local function LedgerLines(itemID)
    local paid, rate, auctions = S.Get("tooltipBought"), S.Get("tooltipSellRate"), S.Get("tooltipAuctions")
    if not (paid or rate or auctions) then return end
    local Resale = Market.Resale
    local entry = Resale.Of(itemID)
    if not entry then return end
    local price = paid and Resale.BuyPrice(entry)
    if price then Add(TEXT_PAID, TEXT_EACH:format(Coins(price))) end
    local sold = rate and Resale.Rate(entry)
    if sold then Add(TEXT_SELL_RATE, TEXT_PERCENT:format(math.floor(sold * PERCENT + HALF))) end
    if auctions and entry.sold + entry.expired > 0 then
        Add(TEXT_AUCTIONS, TEXT_SOLD_EXPIRED:format(entry.sold, entry.expired))
    end
end

local function CompactLines(itemID, each, vendor, disenchant, stack)
    local how = StackPrices()
    if each then Add(Counted(TEXT_AUCTION, stack, how), Price(each, stack, how)) end
    OtherLine(itemID, stack)
    AverageLine(itemID)
    if vendor and vendor > 0 then Add(Counted(TEXT_VENDOR, stack, how), Price(vendor, stack, how)) end
    if disenchant then Add(TEXT_DISENCHANT, TEXT_ABOUT:format(Coins(disenchant))) end
    CostLines(itemID, false)
    LedgerLines(itemID)
end

local function DetailedLines(itemID, each, disenchant, stack)
    if each and stack > 1 and StackPrices() ~= EACH then Add(TEXT_STACK:format(stack), Coins(each * stack)) end
    OtherLine(itemID, stack)
    local change, days = History.Change(itemID, C.CHANGE_DAYS)
    if change then
        Add(days == 1 and TEXT_DAY or TEXT_DAYS:format(days), TEXT_CHANGE:format(change),
            change >= 0 and St.HAVE_RGB or St.RED_RGB)
    end
    AverageLine(itemID)
    if disenchant then Add(TEXT_DISENCHANT, TEXT_ABOUT:format(Coins(disenchant))) end
    CraftLines(itemID)
    local sale = Market.Sales.Last(itemID)
    if sale then
        Add(TEXT_SOLD:format(sale.qty), TEXT_SOLD_AT:format(Coins(math.floor(sale.price / sale.qty)), ns.Shared.Ago(sale.at)))
    end
    LedgerLines(itemID)
end

local function Fill(item, order, need)
    local list = fills[item]
    if not list then
        list = {}
        fills[item] = list
    end
    list[#list + 1] = { order = order, need = need }
end

local function ByOrder(a, b)
    return a.order < b.order
end

local function Fills()
    if fills then return fills end
    local crates = ns.WaylaidCrates
    if not crates then return end
    local requests = ns.WritRequests
    if not requests then return end
    fills = {}
    for crate, bundles in pairs(crates) do
        for _, bundle in ipairs(bundles) do Fill(bundle[1], crate, bundle[2]) end
    end
    local side = UnitFactionGroup("player")
    for writ, item in pairs(requests) do
        local only = Market.WRIT_SIDE[writ]
        if not (only and only ~= side) then Fill(item, writ, 1) end
    end
    for _, list in pairs(fills) do table.sort(list, ByOrder) end
    return fills
end

local function FillLines(itemID)
    if not S.Get("tooltipOrders") then return end
    local list = Fills()
    list = list and list[itemID]
    if not list then return end
    for i = 1, math.min(#list, MAX_FILLS) do
        local fill = list[i]
        local name = C_Item.GetItemNameByID(fill.order) or ""
        Add(i == 1 and TEXT_FILLS or "", fill.need > 1 and TEXT_COUNT:format(name, fill.need) or name)
    end
    if #list > MAX_FILLS then Add("", TEXT_MORE:format(#list - MAX_FILLS)) end
end

local function Collect(tooltip, itemID, link)
    count = 0
    local each = ns.AuctionPrice and ns.AuctionPrice(itemID, link)
    local info = BagSlot(tooltip, itemID)
    local stack = info and info.stackCount or 1
    local disenchant, required = Disenchant(link, itemID)
    local compact, best = S.Get("tooltipStyle") == COMPACT, S.Get("tooltipBest")
    local vendor = (compact or best) and select(VENDOR_PRICE, C_Item.GetItemInfo(link))
    if best then AddBest(info, each, vendor, disenchant, required, stack) end
    if compact then
        CompactLines(itemID, each, vendor, disenchant, stack)
    else
        DetailedLines(itemID, each, disenchant, stack)
    end
    FillLines(itemID)
end

local function OnItem(tooltip, data)
    if not On() then return end
    local id = data and data.id
    if not id or (issecretvalue and issecretvalue(id)) then return end
    -- Comparison tooltips have no GetItem: it is GameTooltipDataMixin's, not TooltipDataHandlerMixin's.
    local _, link = TooltipUtil.GetDisplayedItem(tooltip)
    if not link then return end
    Collect(tooltip, id, link)
    if count == 0 then return end
    local w, m = T.fg, T.muted
    if S.Get("tooltipStyle") ~= COMPACT then
        local head = T.accent
        tooltip:AddLine(TEXT_HEAD, head.r, head.g, head.b)
    end
    for i = 1, count do
        local line = lines[i]
        local c, l = line[3] or w, line[4] or m
        tooltip:AddDoubleLine(line[1], line[2], l.r, l.g, l.b, c.r, c.g, c.b)
    end
end

function Market.ShowsPrice(tooltip, itemID)
    if not (hooked and On() and select(2, TooltipUtil.GetDisplayedItem(tooltip))) then return false end
    if S.Get("tooltipStyle") == COMPACT then return true end
    return StackPrices() == STACK and StackSize(tooltip, itemID) > 1
end

local function Apply()
    if hooked or not On() then return end
    hooked = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
end

S.OnChange(function(key)
    if key == "enabled" or key == "tooltip" then Apply() end
end)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    ns.OnApply(Apply)
    Apply()
end)
