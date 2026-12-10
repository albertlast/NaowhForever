-- Run with Lua 5.1 from the repository root: the Restock Reminder away from towns. Hunter ammo shows there
-- only with Also Outside Towns on, a warlock's Soul Shards anywhere while their reminder is on, and nothing
-- in combat.
local f = assert(io.open("NaowhForever_QoL/Loot/Restock.lua", "rb"))
local source = f:read("*a"):gsub("\r\n", "\n"); f:close()
local function Slice(a, b)
    local first = assert(source:find(a, 1, true))
    return source:sub(first, assert(source:find(b, first + #a, true)) - 1)
end

local ARROWS, SHARD = 2512, 6265
local state, shown
local function Fixture(class, settings)
    state = { resting = false, instance = false, combat = false, counts = {} }
    shown = nil
    local env = setmetatable({
        PLAYER_CLASS = class, AMMO_SLOT = 0, SOUL_SHARD = SHARD, TEXT_SHORT = "%s  %d / %d",
        S = { Get = function(key) return settings[key] end },
        ItemName = function(id) return "item" .. id end,
        GetInventoryItemID = function() return ARROWS end,
        C_Item = { GetItemCount = function(id) return state.counts[id] or 0 end },
        On = function() return true end,
        IsResting = function() return state.resting end,
        IsInInstance = function() return state.instance end,
        InCombatLockdown = function() return state.combat end,
        Lines = function() return { "town" } end,
        ShowAlert = function(lines) shown = table.concat(lines, "|") end,
        HideAlert = function() shown = nil end,
        atAuctionHouse = false,
    }, { __index = _G })
    local code = Slice("local function HunterAmmoOn()", "\nlocal function ItemName(")
        .. Slice("local function HunterAmmoLines(", "\nlocal function BagLines(")
        .. Slice("local function FieldLines(", "\nlocal function OnFlashLoop(")
        .. Slice("local function Check()", "\nlocal function Repair(")
        .. Slice("local function OnRestingChanged()", "\nlocal function OnEvent(")
        .. "\nreturn Check, SoulShardLines, OnRestingChanged, function() return snoozed end"
    local chunk = assert(loadstring(code)); setfenv(chunk, env)
    return chunk()
end

local count = 0
local function Case(name, fn) fn(); count = count + 1; print("PASS " .. name) end

Case("in town the usual list shows, as before", function()
    local Check = Fixture("HUNTER", { restockHunterAmmo = true, restockHunterAmmoBelow = 500 })
    state.resting = true
    Check()
    assert(shown == "town")
end)
Case("out of town, hunter ammo shows only with Also Outside Towns on", function()
    local settings = { restockHunterAmmo = true, restockHunterAmmoBelow = 500 }
    local Check = Fixture("HUNTER", settings)
    state.counts[ARROWS] = 120
    Check()
    assert(shown == nil)
    settings.restockHunterAmmoAnywhere = true
    Check()
    assert(shown == "item2512  120 / 500")
    state.instance = true
    Check()
    assert(shown == "item2512  120 / 500", "a dungeon is away from town")
    state.counts[ARROWS] = 900
    Check()
    assert(shown == nil)
end)
Case("nothing shows in combat", function()
    local Check = Fixture("HUNTER", { restockHunterAmmo = true, restockHunterAmmoBelow = 500,
        restockHunterAmmoAnywhere = true })
    state.combat = true
    Check()
    assert(shown == nil)
end)
Case("Soul Shards remind a warlock at or below their amount, in town and out", function()
    local settings = { restockSoulShards = true, restockSoulShardsBelow = 3 }
    local Check, Shards = Fixture("WARLOCK", settings)
    state.counts[SHARD] = 3
    Check()
    assert(shown == "item6265  3 / 3")
    local lines = {}
    Shards(lines)
    assert(lines[1] == "item6265  3 / 3", "and in the town list")
    state.counts[SHARD] = 4
    Check()
    assert(shown == nil)
    state.counts[SHARD] = 0
    settings.restockSoulShards = false
    Check()
    assert(shown == nil, "off, nothing")
end)
Case("Soul Shards never remind another class", function()
    local Check = Fixture("PRIEST", { restockSoulShards = true, restockSoulShardsBelow = 3 })
    Check()
    assert(shown == nil)
end)
Case("a right-click snooze holds until you next enter or leave a town", function()
    local Check, _, RestingChanged, Snoozed = Fixture("WARLOCK", { restockSoulShards = true, restockSoulShardsBelow = 3 })
    state.resting = true
    RestingChanged()
    assert(shown == "town")
    getfenv(Check).snoozed = true
    Check()
    assert(shown == nil and Snoozed(), "snoozed, nothing in town")
    RestingChanged()
    assert(shown == nil, "still in town, still snoozed")
    state.resting = false
    RestingChanged()
    assert(not Snoozed() and shown == "item6265  0 / 3", "leaving town ends it")
end)
assert(source:find("local SOUL_SHARD = 6265", 1, true), "Soul Shard is item 6265")
assert(Slice("local function Apply()", "\nlocal function ShowSample("):find("RequestItem(SOUL_SHARD)", 1, true),
    "the Soul Shard's name is asked for while its reminder is on, so the first line is not item 6265")
print(count .. " total restock field regressions passed")
