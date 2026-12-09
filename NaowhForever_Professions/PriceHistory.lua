-- PriceHistory.lua: an item's average price and how much it moved over the last days, from The Market's price history, and opening its Price Graph (P.PriceHistory).
local ns = _G.NaowhForever

local P = ns.Professions
local S = P.Settings

local PriceHistory = {}
P.PriceHistory = PriceHistory

local function Market()
    if S.Get("craftHistory") ~= true then return end
    local market = ns.Market
    if market and market.History and market.On() then return market end
end

function PriceHistory.On()
    return Market() ~= nil
end

function PriceHistory.Days()
    local market = Market()
    return market and market.C.CHANGE_DAYS
end

function PriceHistory.Change(itemID)
    local market = itemID and Market()
    if not market then return end
    return market.History.Change(itemID, market.C.CHANGE_DAYS)
end

function PriceHistory.Trend(itemID)
    local market = itemID and Market()
    if not market then return end
    local days = market.C.CHANGE_DAYS
    local change, back = market.History.Change(itemID, days)
    return market.History.Average(itemID, days), change, back
end

function PriceHistory.Spark()
    local market = Market()
    return market and market.Spark
end

function PriceHistory.Open(itemID)
    local show = ns.MarketShowPrices
    if not (show and itemID and Market()) then return false end
    return show(itemID)
end
