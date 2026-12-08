-- Groups.lua: your named groups of items, each with its posting rules, saved for the account (ns.Market.Groups).
local ns = _G.NaowhForever

local Market = ns.Market
local C = Market.C

local GROUPS, ITEMS = "marketGroups", "marketGroupItems"
local PERCENT = 100
local STALE_DAYS = 7
local PRICES = { "floor", "normal", "ceiling" }
local NONE = {}
local NEW_RULE = { floor = 50, floorFrom = "market", normal = 100, normalFrom = "market", ceiling = 200,
    ceilingFrom = "market", keep = 0, most = 0, under = "skip" }

local listeners = {}

local Groups = {}
Market.Groups = Groups

local function Changed(old, new)
    for _, fn in ipairs(listeners) do fn(old, new) end
end

local function Store(key, create)
    local account = ns.AccountSettings()
    if not account[key] and create then account[key] = {} end
    return account[key]
end

local function Source(from, itemID)
    if from == "market" then
        local medians = ns.AuctionMedianList and ns.AuctionMedianList()
        return medians and medians[itemID]
    end
    if from == "average" then return Market.History.Average(itemID, C.HISTORY_DAYS) end
end

function Groups.OnChange(fn)
    listeners[#listeners + 1] = fn
end

function Groups.List()
    local names = {}
    for name in pairs(Store(GROUPS) or NONE) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function Groups.Get(name)
    local groups = Store(GROUPS)
    return groups and name and groups[name]
end

function Groups.Of(itemID)
    local items = Store(ITEMS)
    return items and items[itemID]
end

function Groups.Items(name, out)
    out = out and wipe(out) or {}
    for itemID, group in pairs(Store(ITEMS) or NONE) do
        if group == name then out[#out + 1] = itemID end
    end
    table.sort(out)
    return out
end

function Groups.Create(name)
    local groups = Store(GROUPS, true)
    if groups[name] then return false end
    local rule = {}
    for key, value in pairs(NEW_RULE) do rule[key] = value end
    groups[name] = rule
    Changed()
    return true
end

function Groups.Rename(old, new)
    local groups = Store(GROUPS)
    if not groups[old] or groups[new] then return false end
    groups[new], groups[old] = groups[old], nil
    local items = Store(ITEMS) or NONE
    for itemID, group in pairs(items) do
        if group == old then items[itemID] = new end
    end
    Changed(old, new)
    return true
end

function Groups.Delete(name)
    Store(GROUPS)[name] = nil
    local items = Store(ITEMS) or NONE
    for itemID, group in pairs(items) do
        if group == name then items[itemID] = nil end
    end
    Changed(name)
end

function Groups.Add(itemID, name)
    Store(ITEMS, true)[itemID] = name
    Changed()
end

function Groups.Remove(itemID)
    local items = Store(ITEMS)
    if items then items[itemID] = nil end
    Changed()
end

function Groups.Set(name, key, value)
    Groups.Get(name)[key] = value
end

function Groups.SetFrom(name, price, from)
    local rule = Groups.Get(name)
    rule[price .. "From"] = from
    rule[price] = from == "gold" and 0 or NEW_RULE[price]
end

function Groups.Price(name, key, itemID)
    local rule = Groups.Get(name)
    local value = rule and rule[key]
    if not value or value <= 0 then return end
    local from = rule[key .. "From"]
    if from == "gold" then return value end
    local base = Source(from, itemID)
    if not base then return nil, true end
    return math.floor(base * value / PERCENT)
end

function Groups.MarketAge(name, itemID)
    local rule = Groups.Get(name)
    if not rule then return end
    if not ns.AuctionMedianList then return end
    for _, key in ipairs(PRICES) do
        if rule[key .. "From"] == "market" and rule[key] > 0 then
            local medians, at = ns.AuctionMedianList()
            if medians and (not itemID or medians[itemID]) then return GetServerTime() - at end
            return
        end
    end
end

function Groups.Stale(name, itemID)
    local age = Groups.MarketAge(name, itemID)
    if age and age > STALE_DAYS * C.SECONDS_PER_DAY then return math.floor(age / C.SECONDS_PER_DAY) end
end

function Groups.Limit(name, count, posted)
    local rule = Groups.Get(name)
    if not rule or rule.keep == 0 and rule.most == 0 then return end
    local limit = count - rule.keep
    if rule.most > 0 then limit = math.min(limit, rule.most - posted) end
    return math.max(0, limit)
end
