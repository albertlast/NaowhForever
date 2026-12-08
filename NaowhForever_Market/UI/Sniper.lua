-- Sniper.lua: the Buy page's Sniper view: Start and Stop, the cheap listings found, and Buy for the picked one (Market.SniperView).
local ns = _G.NaowhForever

local Market = ns.Market
local St = Market.Style
local Items = ns.Shared.Items
local Parts = ns.Shared.Parts
local Finder, Sniper, Purchase = Market.Finder, Market.Sniper, Market.Purchase

local GAP, BUTTON_W, BUTTON_H = 10, 86, 24
local TEXT_START = ns.L("Start")
local TEXT_STOP = ns.L("Stop")
local TEXT_START_TIP = ns.L("Reads the auction house again and again for listings under your price.")
local TEXT_FILTER = ns.L("Filter by name")
local TEXT_STOPPED = ns.L("Press Start to look for cheap listings.")
local TEXT_REPLACED = ns.L("Stopped: another search took its place.")
local TEXT_READING = ns.L("Reading the auction house: %d items")
local TEXT_CHECKING = ns.L("Checking %d cheap listings")
local TEXT_RESTING = ns.L("Read %d items; looking again")
local TEXT_BUYING = ns.L("Buying")
local TEXT_FOUND = "%s; %d found"
local TEXT_PERCENT = "%d%%  %s"
local TEXT_PROFIT = ns.L("vendor +%s  %s")
local TEXT_BUY = ns.L("Buy %s x%d for %s")
local TEXT_POOR = ns.L("Not enough gold for the next buy")
local TEXT_NOTHING = ns.L("Nothing to buy yet")

local view, toggle, finder, buy
local shown = {}

local View = {}
Market.SniperView = View

local function StateText()
    local state, n = Sniper.State()
    if state == "replaced" then return TEXT_REPLACED end
    if state == "buying" then return TEXT_BUYING end
    if state == "reading" then return TEXT_READING:format(n) end
    if state == "checking" then return TEXT_CHECKING:format(n) end
    if state == "resting" then return TEXT_RESTING:format(n) end
    return TEXT_STOPPED
end

local function FromHits(found, text)
    wipe(found)
    wipe(shown)
    local want = text ~= "" and ns.Lower(text)
    for _, hit in ipairs(Sniper.hits) do
        local name = Items.Name(hit.itemID)
        if not want or name and ns.Lower(name):find(want, 1, true) then
            found[#found + 1] = hit.itemID
            shown[#found] = hit
        end
    end
    if finder.picked and found[finder.at] ~= finder.picked then finder.picked, finder.at = nil, nil end
    return TEXT_FOUND:format(StateText(), #found)
end

local function HitNote(i)
    local hit = shown[i]
    local each = Parts.Coins(math.ceil(hit.unit))
    local profit = Sniper.Profit(hit)
    if profit then return TEXT_PROFIT:format(Parts.Coins(profit), each) end
    local percent = Sniper.Percent(hit)
    return percent and TEXT_PERCENT:format(percent, each) or each
end

local function Picked()
    local at = finder.at
    local hit = at and shown[at]
    if hit and finder.found[at] == finder.picked then return hit end
    return shown[1]
end

local function DrawBuy()
    local hit = Picked()
    if Sniper.State() == "buying" or Purchase.Busy() then
        ns.SetButtonText(buy, TEXT_BUYING)
        return St.Enable(buy, false)
    end
    if not hit then
        ns.SetButtonText(buy, TEXT_NOTHING)
        return St.Enable(buy, false)
    end
    if hit.cost > GetMoney() then
        ns.SetButtonText(buy, TEXT_POOR)
        return St.Enable(buy, false)
    end
    ns.SetButtonText(buy, TEXT_BUY:format(Items.Name(hit.itemID) or "", hit.count, Parts.Coins(hit.cost)))
    St.Enable(buy, true)
end

function View.Draw()
    ns.SetButtonText(toggle, Sniper.Running() and TEXT_STOP or TEXT_START)
    Finder.Draw(finder)
    DrawBuy()
end

local function ToggleClicked()
    if Sniper.Running() then Sniper.Stop() else Sniper.Start() end
end

local function BuyClicked()
    local hit = Picked()
    if hit then Sniper.Buy(hit) end
end

local function Redraw()
    if view:IsVisible() then View.Draw() end
end

local function Hidden()
    Sniper.Stop(true)
end

function View.Build(parent, width)
    view = CreateFrame("Frame", nil, parent)
    toggle = ns.Button(view, TEXT_START, BUTTON_W, BUTTON_H, ToggleClicked)
    toggle:SetPoint("TOPLEFT")
    ns.Tooltip(toggle, TEXT_START, TEXT_START_TIP)
    buy = ns.PrimaryButton(ns.Button(view, "", width, BUTTON_H, BuyClicked))
    buy:SetPoint("BOTTOMLEFT")
    finder = Finder.New(view, width, FromHits, Redraw)
    finder.own, finder.side = true, HitNote
    finder.search.hint:SetText(TEXT_FILTER)
    finder.frame:SetPoint("TOPLEFT", toggle, "BOTTOMLEFT", 0, -GAP)
    finder.frame:SetPoint("BOTTOMRIGHT", buy, "TOPRIGHT", 0, GAP)
    Sniper.OnChange(Redraw)
    view:SetScript("OnHide", Hidden)
    return view
end
