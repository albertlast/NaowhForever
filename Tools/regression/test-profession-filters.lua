-- Run with Lua 5.1 from the repository root: the profession window's Filter choices and sort are kept per profession.
local Load = dofile("Tools/regression/load_files.lua")

local checks = 0
local function Check(label, value) assert(value, label); checks = checks + 1 end
local function Noop() end

local BLACKSMITHING, COOKING = 164, 185
local TRIVIAL, EASY = 3, 2
local db = {}
local defaults = { recipeFinder = true, sortSkillUps = false, sortProfit = false, sortROI = false, filterSkillUp = false,
    filterFavorite = false }

local S = {}
function S.DB() return db end
function S.Get(key)
    if db[key] == nil then return defaults[key] end
    return db[key]
end
function S.Set(key, value) db[key] = value end

local W = {}
local P = {
    Settings = S,
    State = W,
    Recipes = { OutputItem = function() return 1 end, Craftable = function() return 1 end, Request = Noop },
    Prices = { ProfitShown = function() return true end, RecipeProfit = function() return 1 end },
    Favorites = { Is = function() return false end },
    Auctions = { Ready = function() return true end, Count = function() return 0 end },
}
local env = setmetatable({
    NaowhForever = { L = function(text) return text end, Professions = P,
        RecipeFinder = { FavorOnly = function(r) return r.favor == true end } },
    C_Item = { GetItemInfo = Noop },
}, { __index = _G })
env._G = env
Load({ "NaowhForever_Professions/Filters.lua" }, env)
local F = P.Filters
local trivial = { recipeID = 1, relativeDifficulty = TRIVIAL }
local easy = { recipeID = 2, relativeDifficulty = EASY }

F.Set("filterSkillUp", true)
Check("with no profession open a filter is the shared setting", db.filterSkillUp == true and F.Get("filterSkillUp"))

W.profID = BLACKSMITHING
Check("a profession's first read starts from the shared filters", F.Get("filterSkillUp") and F.Active() == 1)
Check("and hides a recipe that gives no skill-up", not F.Passes(trivial) and F.Passes(easy))
F.Set("filterSkillUp", false)
F.Set("filterFavorite", true)
F.Set("sortSkillUps", true)

W.profID = COOKING
Check("another profession keeps its own filters", F.Get("filterSkillUp") and not F.Get("filterFavorite"))
Check("and its own sort", not F.Get("sortSkillUps"))
Check("so Cooking still hides what gives no skill-up", not F.Passes(trivial))
F.Set("sortProfit", true)
Check("Highest Profit is kept for the open profession", F.Get("sortProfit") and db.sortProfit == nil)
F.Set("sortROI", true)
Check("Highest ROI is kept for the open profession", F.Get("sortROI") and db.sortROI == nil)
for _, f in ipairs(F.LIST) do F.Set(f.key, false) end
Check("Reset clears only the open profession's filters", F.Active() == 0 and F.Passes(trivial))

W.profID = BLACKSMITHING
Check("switching back finds Blacksmithing as it was left",
    not F.Get("filterSkillUp") and F.Get("filterFavorite") and F.Get("sortSkillUps") and F.Active() == 1)
Check("the shared settings are left alone", db.filterSkillUp == true and db.filterFavorite == nil)
Check("Blacksmithing keeps its own sort, not Cooking's Highest Profit", not F.Get("sortProfit"))
Check("nor Cooking's Highest ROI", not F.Get("sortROI"))

local ALCHEMY = 171
db.professionFilters[ALCHEMY] = { sortSkillUps = true, filterFavorite = false }
W.profID = ALCHEMY
Check("a profession saved before Highest Profit existed reads it as off",
    not F.Get("sortProfit") and F.Get("sortSkillUps"))

W.profID = COOKING
local favor = { spell = 3, source = "vendor", favor = true }
local gold = { spell = 4, source = "vendor" }
Check("an unlearned Merchant's Favor recipe shows by default", F.Passes(nil, favor) and F.Passes(nil, gold))
F.Set("filterNoFavor", true)
Check("Hide Merchant's Favor leaves out only the recipes the Favor vendors sell",
    not F.Passes(nil, favor) and F.Passes(nil, gold) and F.Active() == 1)
defaults.recipeFinder = false
Check("with Unlearned Recipes off it neither filters nor counts", F.Passes(nil, favor) and F.Active() == 0)
defaults.recipeFinder = true

local data = { Professions = {} }
setfenv(assert(loadfile("NaowhForever_ProfessionsData/RecipeData.lua")), { _G = { NaowhForever = data } })()
setfenv(assert(loadfile("NaowhForever_Professions/Data/FavorRecipes.lua")), { _G = { NaowhForever = data } })()
local vendorRecipes = {}
for _, prof in pairs(data.RecipeData) do
    for _, r in ipairs(prof.recipes) do
        if r.source == "vendor" and r.recipe then vendorRecipes[r.recipe] = true end
    end
end
local stale
for item in pairs(data.Professions.FavorRecipes) do
    if not vendorRecipes[item] then stale = item end
end
Check("every Merchant's Favor item is a vendor recipe in the recipe data", stale == nil)

print("profession filters: " .. checks .. " checks passed")
