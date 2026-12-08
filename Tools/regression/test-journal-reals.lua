-- Run with Lua 5.1 from the repository root: Undermine Reals in the Dungeon Journal: which bosses still
-- drop a Real today, the Undermine Trader's prices by cost, and the switch that keeps it all off.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local saved = {}
local ns = { FEATURES = {} }
local J = { Settings = { Get = function(key) return saved[key] end } }
ns.Journal = J

local now, untilReset, DAY = 100000, 3600, 86400
local records = {}
J.Kills = { Record = function(boss) return records[boss] end }
local urKilled = {}
ns.UndermineReal = { BOSSES = { [234] = 9056, [232] = 9017 },
    KilledToday = function(id) return urKilled[id] == true end }

local env = setmetatable({
    _G = { NaowhForever = ns },
    time = function() return now end,
    C_DateAndTime = { GetSecondsUntilDailyReset = function() return untilReset end },
    C_CurrencyInfo = { GetCurrencyInfo = function(id)
        if id == 3469 then return { quantity = 42, maxQuantity = 165, iconFileID = 133799 } end
    end },
}, { __index = _G })

local function Load(path)
    local fn = assert(loadfile(path))
    setfenv(fn, env)
    fn()
end

Load("Core/Features.lua")
check("Undermine Reals starts off", ns.FEATURES.journal.undermineReals == false)

Load("NaowhForever_DungeonJournal/Data/Reals.lua")
local data = J.REALS
check("the currency is the Tarnished Undermine Real", data.currency == 3469)
check("the trader is shown on Booty Bay's page", data.faction == "BootyBay")
local n = 0
for item, cost in pairs(data.costs) do
    n = n + 1
    check("item " .. item .. " has a price in Reals", type(item) == "number" and type(cost) == "number" and cost > 0)
end
check("the trader sells something", n > 0)

Load("NaowhForever_DungeonJournal/Reals.lua")
local Reals = J.Reals

local fineous = { encounters = { 234 } }
local incendius = { encounters = { 232 } }
local roccor = { encounters = { 228 } }

check("off, no boss is marked", Reals.Today(fineous) == false)
saved.enabled, saved.undermineReals = true, true
check("on, a listed boss not killed today is marked", Reals.Today(fineous) == true)
check("a boss with no Real is not", Reals.Today(roccor) == false)

local resetAt = now + untilReset - DAY
records[fineous] = { at = { resetAt - 10 } }
check("a kill before the last reset leaves it marked", Reals.Today(fineous) == true)
records[fineous].at[2] = resetAt + 10
check("a kill since the reset clears it", Reals.Today(fineous) == false)
urKilled[232] = true
check("the reminder's own kill record clears it too", Reals.Today(incendius) == false)

ns.UndermineReal = nil
check("without the reminder's boss list nothing is marked", Reals.Today(fineous) == false)

saved.undermineReals = false
check("the switch off hides it again", Reals.On() == false)
saved.undermineReals = true
saved.enabled = false
check("and so does the Journal off", Reals.On() == false)

check("a price is read by item", Reals.Cost(272393) == data.costs[272393])
local have, cap, icon = Reals.Count()
check("the count and cap come from the currency", have == 42 and cap == 165 and icon == 133799)

local tiers, items, last = Reals.Stock().tiers, 0, 0
for _, tier in ipairs(tiers) do
    check("tiers run from cheapest up", tier.reals > last)
    last = tier.reals
    for _, item in ipairs(tier.items) do
        items = items + 1
        check("item " .. item .. " sits under its price", data.costs[item] == tier.reals)
    end
end
check("every item is in one tier", items == n)
check("the tiers are made once", Reals.Stock().tiers == tiers)

print(("test-journal-reals: %d checks passed"):format(checks))
