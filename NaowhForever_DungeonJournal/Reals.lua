-- Reals.lua: Undermine Reals in the Dungeon Journal: which bosses still drop one today, the trader's prices and your count (J.Reals).
local ns = _G.NaowhForever

local J = ns.Journal
local S = J.Settings
local Kills = J.Kills
local DATA = J.REALS

local SECONDS_PER_DAY = 86400

local stock

local function ByCost(a, b)
    return a.reals < b.reals
end

local function MakeStock()
    local tiers = {}
    stock = { tiers = tiers }
    local byCost = {}
    for itemID, cost in pairs(DATA.costs) do
        local tier = byCost[cost]
        if not tier then
            tier = { reals = cost, items = {} }
            byCost[cost] = tier
            tiers[#tiers + 1] = tier
        end
        tier.items[#tier.items + 1] = itemID
    end
    for _, tier in ipairs(tiers) do table.sort(tier.items) end
    table.sort(tiers, ByCost)
end

local Reals = {}
J.Reals = Reals

function Reals.On()
    return S.Get("enabled") and S.Get("undermineReals") and true or false
end

function Reals.Today(boss)
    local UR = ns.UndermineReal
    local id = boss.encounters and boss.encounters[1]
    if not (UR and id and UR.BOSSES[id] and Reals.On()) or UR.KilledToday(id) then return false end
    local record = Kills.Record(boss)
    local last = record and record.at[#record.at]
    local resetAt = time() + C_DateAndTime.GetSecondsUntilDailyReset() - SECONDS_PER_DAY
    return not (type(last) == "number" and last > resetAt)
end

function Reals.Cost(itemID)
    return DATA.costs[itemID]
end

function Reals.Stock()
    if not stock then MakeStock() end
    return stock
end

function Reals.Faction()
    return DATA.faction
end

function Reals.Count()
    local info = C_CurrencyInfo.GetCurrencyInfo(DATA.currency)
    if not info then return 0, 0, nil end
    return info.quantity or 0, info.maxQuantity or 0, info.iconFileID
end
