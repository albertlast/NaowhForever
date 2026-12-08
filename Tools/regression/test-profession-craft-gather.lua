-- Crafting Queue gathering plan: where each missing material is, counted once across the queue.
local inventory = {}
local bank = {}
local bankSlots = {}
local used = {}
local account = {}
local settings = { enabled = true, shoppingList = true, craftQueue = true, craftGather = true, shoppingVendor = false }
local qol = { enabled = true, altCounts = true }
local atBank, inCombat = false, false
local auctionCheaper = {}

local function Wipe(t) for key in pairs(t) do t[key] = nil end return t end
local function Noop() end

local makes = {
    [1000] = { recipe = 100, made = 1, need = { [2000] = 1, [3000] = 2, [4000] = 1 } },
    [1001] = { recipe = 101, made = 1, need = { [3000] = 3 } },
    [2000] = { recipe = 200, made = 1, need = { [5000] = 2 } },
}
local reagents = {
    [100] = { { itemID = 2000, need = 1 }, { itemID = 3000, need = 2 }, { itemID = 4000, need = 1 } },
    [101] = { { itemID = 3000, need = 3 } },
    [200] = { { itemID = 5000, need = 2 } },
}
local outputs = { [100] = 1000, [101] = 1001, [200] = 2000 }

local ns = {
    L = function(text) return text end,
    Print = Noop,
    AccountSettings = function() return account end,
    CraftBagRoom = function(_, _, _, limit) return limit end,
    OnApply = Noop,
    QoLSettings = { Get = function(key) return qol[key] end },
    AltName = function() return "Me" end,
}
function ns.AltRealm()
    account.alts = account.alts or {}
    return account.alts
end
ns.Professions = {
    CharacterData = function(store)
        account[store] = account[store] or {}
        return account[store]
    end,
    Settings = { Get = function(key) return settings[key] end, OnChange = Noop },
    C = { MAX_CRAFTS = 999, QUEUE_DELAY = 0 },
    State = {},
    Recipes = {
        Profession = function() return { id = 1 } end,
        Reagents = function(id) return reagents[id] or {} end,
        OutputItem = function(id) return outputs[id], 1 end,
        ItemCount = function(id) return inventory[id] or 0 end,
        BankCount = function(id) return bank[id] or 0 end,
        ItemName = function(id) return "Item " .. id end,
        Owned = function() return {} end,
    },
    Shopping = {
        Makes = function() return makes end,
        Cheapest = function(item) return 1, item == 2000 end,
        List = function() return {} end,
        Have = function() return {} end,
        Trim = Noop,
        Redraw = Noop,
        Add = Noop,
        BuyFromVendor = function(id) return not auctionCheaper[id] end,
    },
    Vendors = {
        IsVendorItem = function(id) return id == 4000 end,
        Price = function() return 25 end,
    },
}

local env = setmetatable({
    NaowhForever = ns,
    C_Timer = { After = function(_, fn) fn() end },
    C_Spell = { GetSpellName = function(id) return "Recipe " .. id end, GetSpellTexture = function(id) return id end },
    C_TradeSkillUI = { GetRecipeInfo = function(id) return { recipeID = id, name = "Recipe " .. id, icon = id } end },
    C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind) return kind == "Banker" and atBank end },
    C_Container = {
        GetContainerNumSlots = function(bag) return bankSlots[bag] and #bankSlots[bag] or 0 end,
        GetContainerItemInfo = function(bag, slot) return bankSlots[bag] and bankSlots[bag][slot] or nil end,
        UseContainerItem = function(bag, slot) used[#used + 1] = bag .. ":" .. slot end,
    },
    Enum = { PlayerInteractionType = { Banker = "Banker" }, BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_9 = 14 } },
    ProfessionsFrame = { IsShown = function() return true end },
    CreateFrame = function() return { RegisterEvent = Noop, UnregisterAllEvents = Noop, SetScript = Noop } end,
    UnitGUID = function() return "Player-Me" end,
    InCombatLockdown = function() return inCombat end,
    hooksecurefunc = Noop,
    wipe = Wipe,
}, { __index = _G })
env._G = env
local Load = dofile("Tools/regression/load_files.lua")
Load({ "NaowhForever_Professions/CraftQueue.lua", "NaowhForever_Professions/Gather.lua" }, env)
local queue, gather = ns.Professions.CraftQueue, assert(ns.Professions.Gather)

local function Steps()
    local steps, alts = gather.Plan()
    local out = {}
    for _, step in ipairs(steps) do
        out[#out + 1] = step.kind .. ":" .. step.itemID .. "x" .. step.count .. (step.who and ("@" .. step.who) or "")
    end
    return table.concat(out, " "), alts, steps
end

inventory[5000], inventory[3000] = 1, 4
bank[5000] = 1
account.alts = {
    Me = { mail = { [5000] = 1 }, bags = { [5000] = 50 }, bank = { [5000] = 50 } },
    Alt = { class = "MAGE", bags = { [5000] = 1 }, mail = { [5000] = 5 } },
}
queue.Add({ recipeID = 100 }, 2)
queue.Add({ recipeID = 101 }, 1)
assert(queue.List().prerequisites[200] and queue.List().prerequisites[200].count == 2,
    "the queue did not plan the intermediate craft this test relies on")

local plan, alts, steps = Steps()
assert(alts, "alt data was not used with Alt Item Counts on")
assert(not plan:find(":2000x"), "an intermediate the queue crafts was listed as a material to gather: " .. plan)
assert(plan:find("bags:3000x4", 1, true) and plan:find("auction:3000x3", 1, true),
    "a material two queued crafts use was not counted once across both: " .. plan)
assert(plan:find("bags:5000x1", 1, true) and plan:find("bank:5000x1", 1, true),
    "the intermediate's own material was not taken from the bags, then the bank: " .. plan)
assert(plan:find("alt:5000x2@Alt", 1, true) and not plan:find("@Me", 1, true),
    "the rest did not come from the alt with the most before your own mailbox: " .. plan)
for _, step in ipairs(steps) do
    if step.who == "Alt" then
        assert(step.bags == 1 and step.bank == 0 and step.mail == 1, "an alt's step did not say where its items are")
    end
end
assert(plan:find("vendor:4000x2", 1, true), "a vendor material was not sent to a vendor: " .. plan)
local first, last = plan:match("^(%a+):"), plan:match("(%a+):%d+x%d+$")
assert(first == "bags" and last == "auction", "the steps were not ordered bags, bank, alts, vendor, auction: " .. plan)

account.alts.Alt.mail[5000] = 0
account.alts.Alt.bags[5000] = 0
plan = Steps()
assert(plan:find("alt:5000x1@Me", 1, true) and plan:find("auction:5000x1", 1, true),
    "your own mailbox did not cover what no alt had, with the rest on the auction house: " .. plan)

qol.altCounts = false
plan, alts = Steps()
assert(not alts and not plan:find("alt:", 1, true) and plan:find("auction:5000x2", 1, true),
    "alt data was read with Alt Item Counts off: " .. plan)
qol.altCounts = true

settings.shoppingVendor = true
auctionCheaper[4000] = true
plan = Steps()
assert(plan:find("auction:4000x2", 1, true), "a vendor material the Shopping List buys on the auction house was sent to a vendor")
auctionCheaper[4000] = nil

inventory[3000], inventory[4000], inventory[5000] = 9, 2, 4
local bagSteps
plan, alts, bagSteps = Steps()
assert(alts)
for _, step in ipairs(bagSteps) do
    assert(step.kind == "bags", "materials already in the bags still asked for a step: " .. plan)
end

bankSlots[6] = { { itemID = 5000, stackCount = 2 }, { itemID = 9999, stackCount = 5 } }
bankSlots[7] = { { itemID = 5000, stackCount = 3, isLocked = true }, { itemID = 5000, stackCount = 4 },
    { itemID = 5000, stackCount = 6 } }
gather.Take(5000, 5)
assert(#used == 0, "Take moved items while the bank was closed")
atBank, inCombat = true, true
gather.Take(5000, 5)
assert(#used == 0, "Take moved items in combat")
inCombat = false
gather.Take(5000, 5)
assert(table.concat(used, ",") == "6:1,7:2", "Take did not move whole unlocked stacks until the count was covered: "
    .. table.concat(used, ","))

queue.Clear()
assert(#gather.Plan() == 0, "an empty queue still had gathering steps")

print("Crafting queue gathering plan regression test: PASS")
