-- ProfitLines.lua: lines of amounts under a recipe, lined up, and the crafting profit drawn with them, with the item's average price over the last days and a line of its price and craft cost.
local ns = _G.NaowhForever

local T = ns.THEME

local P = ns.Professions
local S = P.Settings
local Prices = P.Prices
local PriceHistory = P.PriceHistory
local Text = P.Text
local Style = P.Style

local LABEL_W, VALUE_W, GAP = 58, 96, 8
local NOTE_GAP = Style.NOTE_GAP
local BASE_PROFIT_LINES, ROI_PROFIT_LINES = 3, 4
local SPARK_W, SPARK_INSET = 64, 2
local PART_GAP = "  "
local TEXT_NONE = "-|r"
local TEXT_BUY, TEXT_SELL, TEXT_PROFIT = ns.L("Buy for:"), ns.L("Sell for:"), ns.L("Profit:")
local TEXT_UNPRICED = ns.L("+ %d unpriced")
local TEXT_NOT_LISTED = ns.L("not listed at the last scan")
local TEXT_FOR = ns.L("for %d")
local TEXT_NO_PRICES = ns.L("some reagents have no price")
local TEXT_AFTER_CUT = ns.L("after the 5% cut")
local TEXT_NO_VENDOR = ns.L("vendors do not buy it")
local TEXT_AT_VENDOR = ns.L("sold to a vendor")
local TEXT_AVERAGE = ns.L("Average:")
local TEXT_CHANGE = "%+.0f%%"
local TEXT_OVER_DAYS = ns.L("%s over %d days")
local TEXT_SINCE_YESTERDAY = ns.L("%s since yesterday")
local TIP_TITLE = ns.L("Crafting Profit")
local TIP_PART = "%s x%d"
local TIP_HAVE = ns.L("you have it")
local TIP_VENDOR, TIP_AH, TIP_MADE = ns.L("  (vendor)"), "  (AH)", ns.L("  (made)")
local TIP_NO_PRICE = ns.L("no price")
local TIP_TO_BUY, TIP_MATERIALS = ns.L("Materials to buy"), ns.L("Materials")
local TIP_SELLS = ns.L("Sells for, less 5% cut")
local TIP_VENDOR_SELLS = ns.L("Sells to a vendor for")
local TIP_HELP = ns.L("Vendor prices are the ones last seen at a merchant; the rest are the "
    .. "lowest buyouts at your last auction house scan. Uncheck a reagent you already have "
    .. "to leave it out of the cost.")
local TIP_HELP_VENDOR = ns.L("Vendor Prices Only is on: reagents cost what merchants charge, and the craft "
    .. "sells for what a vendor pays. Uncheck a reagent you already have to leave it out of the cost.")
local TEXT_ITEM = ns.L("Item ")
local TIP_HISTORY = ns.L("Average is the item's price over the last %d days of your scans, and how much it moved in them.")
local TIP_SPARK = ns.L("Beside it, the last two weeks: the item's price in gold, what it cost to craft in blue.")
local TIP_PRICE_GRAPH = ns.L("Alt-click the recipe's icon or a reagent to see its Price Graph.")
local ROI_COLORS = {
    negative = Style.RED_RGB,
    muted = T.muted,
    yellow = Style.GOLD_RGB,
    green = Style.PROFIT_RGB,
}

local Lines = {}
P.Lines = Lines

function Lines.ROIColor(roi)
    return ROI_COLORS[Prices.ROIBand(roi)]
end

local function ChangeText(change)
    return Text.Hex(change >= 0 and Style.PROFIT_RGB or Style.RED_RGB) .. TEXT_CHANGE:format(change) .. "|r"
end

local function AddLine(block, key)
    local i = #block.lines + 1
    local line = CreateFrame("Frame", nil, block)
    line:SetPoint("TOPLEFT", 0, -(i - 1) * Style.PROFIT_LINE)
    line:SetPoint("RIGHT")
    line:SetHeight(Style.PROFIT_LINE)
    line.label = ns.Font(line, Style.FONT, nil, Style.GOLD_RGB)
    line.label:SetPoint("LEFT")
    line.value = ns.Font(line, Style.FONT, nil)
    line.value:SetPoint("LEFT", LABEL_W, 0)
    line.value:SetWidth(VALUE_W)
    line.value:SetJustifyH("RIGHT")
    line.value:SetWordWrap(false)
    line.note = ns.Font(line, Style.FONT, nil, T.muted)
    line.note:SetPoint("LEFT", line.value, "RIGHT", NOTE_GAP, 0)
    line.note:SetPoint("RIGHT")
    line.note:SetJustifyH("LEFT")
    line.note:SetWordWrap(false)
    block[key] = line
    block.lines[i] = line
    block:SetHeight(i * Style.PROFIT_LINE)
    return line
end

function Lines.Build(parent, keys)
    local block = CreateFrame("Frame", nil, parent)
    block:SetSize(Style.PANE_INNER_W, Style.PROFIT_LINE)
    block:EnableMouse(true)
    block.lines = {}
    for _, key in ipairs(keys) do AddLine(block, key) end
    block:SetScript("OnLeave", GameTooltip_Hide)
    block:Hide()
    return block
end

function Lines.Set(line, label, value, note)
    line.label:SetText(label or "")
    line.value:SetText(value or "")
    line.note:SetText(note or "")
    line:SetShown(value ~= nil)
end

function Lines.Fit(lines)
    local labelW, valueW = 0, 0
    for _, line in ipairs(lines) do
        if line:IsShown() then
            labelW = math.max(labelW, line.label:GetStringWidth())
            valueW = math.max(valueW, line.value:GetStringWidth())
        end
    end
    for _, line in ipairs(lines) do
        line.value:ClearAllPoints()
        line.value:SetPoint("LEFT", math.ceil(labelW) + GAP, 0)
        line.value:SetWidth(math.ceil(valueW) + 1)
    end
end

function Lines.None()
    return Text.Hex(T.muted) .. TEXT_NONE
end

local function PartChange(p)
    if p.from == Prices.FROM_MADE or p.from == Prices.FROM_VENDOR then return "" end
    local change = PriceHistory.Change(p.itemID)
    return change and PART_GAP .. ChangeText(change) or ""
end

local function PartPrice(p)
    if p.owned then return ns.Color("muted", TIP_HAVE) end
    if p.each then
        local from = p.from == Prices.FROM_MADE and TIP_MADE or p.from == Prices.FROM_VENDOR and TIP_VENDOR or TIP_AH
        return Text.Money(p.each * p.need) .. from .. PartChange(p)
    end
    return TIP_NO_PRICE
end

local function AddHistoryHelp()
    if not PriceHistory.On() then return end
    GameTooltip:AddLine(TIP_HISTORY:format(PriceHistory.Days()), T.muted.r, T.muted.g, T.muted.b, true)
    GameTooltip:AddLine(TIP_SPARK, T.muted.r, T.muted.g, T.muted.b, true)
    GameTooltip:AddLine(TIP_PRICE_GRAPH, T.muted.r, T.muted.g, T.muted.b, true)
end

local function OnProfitEnter(self)
    local v = self.value
    if not v then return end
    local gold = Style.GOLD_RGB
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(TIP_TITLE, gold.r, gold.g, gold.b)
    for _, p in ipairs(v.parts) do
        local name = C_Item.GetItemNameByID(p.itemID) or (TEXT_ITEM .. p.itemID)
        GameTooltip:AddDoubleLine(TIP_PART:format(name, p.need), PartPrice(p), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine(v.owned > 0 and TIP_TO_BUY or TIP_MATERIALS, Text.Money(v.cost),
        gold.r, gold.g, gold.b, 1, 1, 1)
    local vendorOnly = Prices.VendorOnly()
    if v.sale and not vendorOnly then
        GameTooltip:AddDoubleLine(TIP_SELLS, Text.Money(v.sale), gold.r, gold.g, gold.b, 1, 1, 1)
    end
    if v.vendor and v.vendor > 0 then
        GameTooltip:AddDoubleLine(TIP_VENDOR_SELLS, Text.Money(v.vendor), gold.r, gold.g, gold.b, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(vendorOnly and TIP_HELP_VENDOR or TIP_HELP, T.muted.r, T.muted.g, T.muted.b, true)
    if ns.AuctionScanSummary and not vendorOnly then
        GameTooltip:AddLine(ns.AuctionScanSummary(), T.muted.r, T.muted.g, T.muted.b, true)
    end
    if not vendorOnly then AddHistoryHelp() end
    GameTooltip:Show()
end

function Lines.BuildProfit(parent)
    local block = Lines.Build(parent, { "buy", "sell", "profit" })
    block.calc = { parts = {} }
    block:SetScript("OnEnter", OnProfitEnter)
    return block
end

local function TrendShown()
    return PriceHistory.On() and not Prices.VendorOnly()
end

local function LastRow()
    return S.Get("craftROI") and ROI_PROFIT_LINES or BASE_PROFIT_LINES
end

function Lines.ProfitHeight()
    return (LastRow() + (TrendShown() and 1 or 0)) * Style.PROFIT_LINE
end

local function Place(line, row)
    line:SetPoint("TOPLEFT", 0, -(row - 1) * Style.PROFIT_LINE)
end

local function AddTrend(block)
    local line = AddLine(block, "trend")
    local spark = PriceHistory.Spark()
    if not spark then return line end
    line.spark = spark.New(line, SPARK_W, Style.PROFIT_LINE - 2 * SPARK_INSET, true, true)
    line.spark:SetPoint("RIGHT")
    line.note:SetPoint("RIGHT", line.spark, "LEFT", -NOTE_GAP, 0)
    return line
end

local function TrendNote(change, days)
    if not change then return end
    if days == 1 then return TEXT_SINCE_YESTERDAY:format(ChangeText(change)) end
    return TEXT_OVER_DAYS:format(ChangeText(change), days)
end

local function RenderTrend(block, recipeID, output, made)
    local line = block.trend
    if not (output and TrendShown()) then
        if line then line:Hide() end
        return
    end
    line = line or AddTrend(block)
    Place(line, LastRow() + 1)
    local average, change, days = PriceHistory.Trend(output)
    local note = TrendNote(change, days)
    local drawn, costDrawn = 0, 0
    if line.spark then drawn, costDrawn = line.spark:Paint(output, recipeID) end
    local lined = drawn > 1 or costDrawn > 1
    if line.spark then line.spark:SetShown(lined) end
    local value = average and Text.Money(average * made) or (note or lined) and Lines.None() or nil
    Lines.Set(line, TEXT_AVERAGE, value, note)
end

local function SellLines(v, output)
    if not output then return end
    local vendorOnly = Prices.VendorOnly()
    local sell = v.each and Text.Money(v.each * v.made) or Lines.None()
    local sellNote = not v.each and (vendorOnly and TEXT_NO_VENDOR or TEXT_NOT_LISTED)
        or v.made > 1 and TEXT_FOR:format(v.made) or nil
    if not v.sale then return sell, sellNote, Lines.None() end
    if v.missing > 0 then return sell, sellNote, Lines.None(), TEXT_NO_PRICES end
    local p = v.sale - v.cost
    local profit = Text.Hex(p >= 0 and Style.PROFIT_RGB or Style.RED_RGB) .. Text.Money(p, true) .. "|r"
    return sell, sellNote, profit, vendorOnly and TEXT_AT_VENDOR or TEXT_AFTER_CUT, p
end

function Lines.RenderProfit(block, recipeID, output, made)
    if not Prices.ProfitShown() then
        block.value = nil
        return block:Hide()
    end
    local v = Prices.CraftValue(recipeID, output, made, block.calc)
    block.value = v
    if #v.parts == 0 then
        block.value = nil
        return block:Hide()
    end
    Lines.Set(block.buy, TEXT_BUY, Text.Money(v.cost), v.missing > 0 and TEXT_UNPRICED:format(v.missing) or nil)
    local sell, sellNote, profit, profitNote, rawProfit = SellLines(v, output)
    Lines.Set(block.sell, TEXT_SELL, sell, sellNote)
    Lines.Set(block.profit, TEXT_PROFIT, profit, profitNote)
    if S.Get("craftROI") then
        local line = block.roi or AddLine(block, "roi")
        Place(line, ROI_PROFIT_LINES)
        local roi = Prices.ROI(rawProfit, v.cost)
        local color = roi and Lines.ROIColor(roi)
        Lines.Set(line, nil, color and (Text.Hex(color) .. Prices.ROIText(roi) .. "|r") or nil)
    elseif block.roi then
        block.roi:Hide()
    end
    RenderTrend(block, recipeID, output, v.made)
    block:SetHeight(Lines.ProfitHeight())
    Lines.Fit(block.lines)
    block:Show()
end
