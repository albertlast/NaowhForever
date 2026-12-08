-- Run with Lua 5.1 from the repository root: the Skill-up Plan to 300, worked out from the recipe data
-- alone. It goes past your cap through each rank, with a step to train the rank where the plan reaches
-- the cap, at the rank's cost (a trainer's price or its book's). Recipes you know cost nothing to use,
-- trainer recipes their training, and with Plan Recipes You Can Buy on, a vendor recipe of your faction
-- or a recipe item on the auction house its price. A profession you do not have starts at 1 with its
-- starting recipes known, and stops where nothing raises the skill.
local checks = 0
local function Check(label, condition) assert(condition, label); checks = checks + 1 end

local LINE = 197
local settings = {}
local known, prices, listed, net, leftOut = {}, {}, {}, {}, nil
local profession
local ns = {
    Professions = {
        Settings = { Get = function(key) return settings[key] end },
        C = { NPC_FACTION = 3, NPC_PRICE = 7 },
        Recipes = {},
        Entries = {},
        CooldownRecipes = { [99] = true },
        CharacterData = function(_, create)
            if create then leftOut = leftOut or {} end
            return leftOut
        end,
        Prices = {
            LISTED_ENOUGH = 10,
            DataNetCost = function(spell, item)
                if net[spell] == "wait" then return nil, item end
                return net[spell]
            end,
        },
    },
    RecipeFinder = {
        Learned = function(spell) return known[spell] == true end,
        Cost = function(r) return r.cost end,
        Skill = function(r) return r.skill end,
        ForMe = function(side) return side:find("A", 1, true) ~= nil end,
    },
    AuctionPrice = function(item) return prices[item] end,
    AuctionListed = function(item) return listed[item] end,
    RecipeData = {},
}
_G.NaowhForever = ns
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.C_SpellBook = { IsSpellKnown = function() return false end }
_G.GetProfessions = function() if profession then return 1 end end
_G.GetProfessionInfo = function()
    return "Tailoring", nil, profession.skill, profession.max, 0, 0, LINE, profession.modifier or 0
end
dofile("NaowhForever_Professions/SkillUps.lua")
dofile("NaowhForever_Professions/SkillUpPlan.lua")
local Plan = ns.Professions.SkillUpPlan

local RANKS = {
    { cap = 150, skill = 50, cost = 500, name = "Journeyman Tailoring" },
    { cap = 225, skill = 125, item = 900, vendors = { { 1, "Horde Seller", "H", 1, 0, 0, 7000 },
        { 2, "Alliance Seller", "A", 1, 0, 0, 9000 } }, name = "Expert Tailoring" },
    { cap = 300, skill = 200, level = 35, quest = { A = 1, H = 2 }, name = "Artisan Tailoring" },
}
local recipes = {}
ns.RecipeData[LINE] = { ranks = RANKS, recipes = recipes }

local function Recipe(r)
    recipes[#recipes + 1] = r
    net[r.spell] = r.net or 10
    return r
end

local function Reset()
    for i = #recipes, 1, -1 do recipes[i] = nil end
    for _, t in ipairs({ known, prices, listed, net }) do wipe(t) end
    leftOut, profession, settings.skillUpPlanBuy = nil, nil, nil
end

local function Kinds(plan)
    local out = {}
    for i, s in ipairs(plan.steps) do
        out[i] = s.rank and ("R" .. s.rank.cap) or tostring(s.c.id)
    end
    return table.concat(out, ",")
end

-- A ladder of trainer recipes from 1 to 300.
local function Ladder()
    Recipe({ spell = 1, skill = 1, yellow = 50, grey = 100, source = "unknown" })
    Recipe({ spell = 2, skill = 50, yellow = 100, grey = 160, source = "trainer", cost = 100 })
    Recipe({ spell = 3, skill = 125, yellow = 160, grey = 230, source = "trainer", cost = 1000 })
    Recipe({ spell = 4, skill = 200, yellow = 260, grey = 320, source = "trainer", cost = 5000 })
end

Ladder()
local plan = Plan.Full(LINE)
Check("a profession you do not have starts at 1 under the Apprentice cap", plan.from == 1 and plan.max == 75
    and not plan.has)
Check("it plans to the last rank's cap", plan.to == 300 and plan.reach == 300)
Check("its starting recipe is known and needs no training", plan.steps[1].c.id == 1 and plan.steps[1].c.known
    and not plan.trained[plan.steps[1].c])
Check("each rank is trained where the plan reaches the cap before it, a recipe going on across it",
    Kinds(plan) == "1,2,R150,2,3,R225,3,4,R300,4")
local ranks = {}
for _, s in ipairs(plan.steps) do
    if s.rank then ranks[#ranks + 1] = s end
end
Check("three rank steps, at 75, 150 and 225", #ranks == 3 and ranks[1].from == 75 and ranks[2].from == 150
    and ranks[3].from == 225)
Check("a rank step crafts nothing", ranks[1].count == 0 and ranks[1].to == ranks[1].from)
Check("a trained rank costs the trainer's price", ranks[1].cost == 500)
Check("a book rank costs its seller of your faction", ranks[2].cost == 9000)
Check("a quest rank costs nothing", ranks[3].cost == 0)
local crafts = 0
for _, s in ipairs(plan.steps) do crafts = crafts + s.count * 10 end
Check("the total counts crafts, trainer recipes and ranks", plan.total == crafts + 100 + 1000 + 5000 + 500 + 9000)
for _, s in ipairs(plan.steps) do
    if s.c and s.c.id == 3 then Check("a trainer recipe waits for its skill", s.trainAt == 125 and s.from >= 125) end
end

-- Your own profession starts at your skill and cap.
profession = { skill = 120, max = 150 }
plan = Plan.Full(LINE)
Check("your own profession starts at your skill and cap", plan.from == 120 and plan.max == 150 and plan.has)
Check("its first rank step is at your cap", plan.steps[1].c and Kinds(plan):find("R225") and not Kinds(plan):find("R150"))
Check("a starting recipe you never learned is not known on your own profession", not plan.steps[1].c.known
    or plan.steps[1].c.id ~= 1)
profession = { skill = 300, max = 300 }
plan = Plan.Full(LINE)
Check("at 300 there is nothing to plan", plan.atCap and #plan.steps == 0)

-- A gap in the recipes stops the plan, after the rank that caused it.
Reset()
Recipe({ spell = 1, skill = 1, yellow = 50, grey = 100, source = "unknown" })
plan = Plan.Full(LINE)
Check("with nothing past 100 the plan stops there", plan.reach == 100 and Kinds(plan) == "1,R150,1")
recipes[1].grey = 75
plan = Plan.Full(LINE)
Check("with nothing past the cap, no rank is trained for nothing", plan.reach == 75 and Kinds(plan) == "1"
    and plan.total == plan.steps[1].count * 10)

-- Vendor and auction recipes, with Plan Recipes You Can Buy.
Reset()
Ladder()
local vendor = Recipe({ spell = 20, skill = 120, yellow = 140, grey = 260, recipe = 820, source = "vendor", net = 1,
    vendors = { { 1, "Horde Seller", "H", 1, 0, 0, 100 }, { 2, "Alliance Seller", "A", 1, 0, 0, 400 } } })
plan = Plan.Full(LINE)
Check("off, a vendor recipe is not planned", not Kinds(plan):find("20"))
settings.skillUpPlanBuy = true
plan = Plan.Full(LINE)
Check("on, a cheap vendor recipe is planned", Kinds(plan):find("20") ~= nil)
local bought
for _, s in ipairs(plan.steps) do if s.c and s.c.id == 20 then bought = s.c end end
Check("at your faction's seller's price", bought.train == 400 and bought.bought == "vendor")
prices[820], listed[820] = 50, 3
plan = Plan.Full(LINE)
for _, s in ipairs(plan.steps) do if s.c and s.c.id == 20 then bought = s.c end end
Check("an auction price from too few auctions is not used", bought.train == 400)
listed[820] = 20
plan = Plan.Full(LINE)
for _, s in ipairs(plan.steps) do if s.c and s.c.id == 20 then bought = s.c end end
Check("a cheaper auction price with enough auctions is", bought.train == 50 and bought.bought == "ah")
vendor.vendors = { { 1, "Horde Seller", "H", 1, 0, 0, 100 } }
prices[820] = nil
plan = Plan.Full(LINE)
Check("a recipe only the other faction sells is not planned", not Kinds(plan):find("20"))
vendor.vendors = { { 2, "Alliance Seller", "A", 1, 0, 0, 400 } }
vendor.rep = "Argent Dawn - Honored"
plan = Plan.Full(LINE)
Check("nor one that needs reputation", not Kinds(plan):find("20"))
vendor.rep = nil
Recipe({ spell = 21, skill = 120, yellow = 140, grey = 260, recipe = 821, source = "drop", net = 1 })
prices[821], listed[821] = 30, 20
plan = Plan.Full(LINE)
Check("a dropped recipe on the auction house is planned at its price", Kinds(plan):find("21") ~= nil)
prices[821] = nil
plan = Plan.Full(LINE)
Check("and without an auction price it is not", not Kinds(plan):find("21"))

-- Recipes on a cooldown, a specialisation's and left out ones stay out; a learned one is free.
Reset()
Ladder()
Recipe({ spell = 99, skill = 1, yellow = 250, grey = 320, source = "trainer", cost = 1, net = 0 })
Recipe({ spell = 31, skill = 1, yellow = 250, grey = 320, source = "trainer", cost = 1, net = 0, spec = 77 })
plan = Plan.Full(LINE)
Check("cooldown and specialisation recipes are never planned", not Kinds(plan):find("99") and not Kinds(plan):find("31"))
known[3] = true
plan = Plan.Full(LINE)
for _, s in ipairs(plan.steps) do
    if s.c and s.c.id == 3 then Check("a learned trainer recipe has no training", s.c.known and not s.trainAt) end
end
Plan.LeaveOut(3)
plan = Plan.Full(LINE)
Check("a left-out recipe is not planned and is listed", not Kinds(plan):find(",3,") and plan.leftOut[1] == 3)
Plan.PutBack(3)

-- An unloaded sale price is reported so the window can wait for it.
recipes[2].item, net[2] = 502, "wait"
plan = Plan.Full(LINE)
Check("an output not loaded yet is listed as pending", #plan.pending == 1 and plan.pending[1] == 502)

Check("a line without data has no plan", Plan.Full(12345) == nil)

print(("test-profession-skill-up-plan-full: %d checks passed"):format(checks))
