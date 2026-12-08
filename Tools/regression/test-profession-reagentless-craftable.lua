-- A recipe with no reagents (Reagent Economy poisons) counts one craft, not 0: the game makes one per
-- CraftRecipe call however many are asked for, so Create All and the craft timer stay at one.
local POISON, POISON_ITEM, DYNAMITE, DYNAMITE_ITEM, POWDER = 8681, 8928, 3946, 4378, 4359
local schematics = {
    [POISON] = { outputItemID = POISON_ITEM, quantityMin = 1, reagentSlotSchematics = {} },
    [DYNAMITE] = { outputItemID = DYNAMITE_ITEM, quantityMin = 2, reagentSlotSchematics = {
        { reagents = { { itemID = POWDER } }, quantityRequired = 2 },
    } },
}

rawset(_G, "wipe", function(t) for key in pairs(t) do t[key] = nil end return t end)
rawset(_G, "C_Item", {
    GetItemCount = function(itemID) return itemID == POWDER and 7 or 0 end,
})
rawset(_G, "C_TradeSkillUI", {
    GetRecipeSchematic = function(recipeID) return schematics[recipeID] end,
})

local ns = {
    L = function(text) return text end,
    Professions = {
        Settings = {},
        State = {},
        Links = {},
    },
}
_G.NaowhForever = ns

dofile("NaowhForever_Professions/Recipes.lua")
local recipes = ns.Professions.Recipes

assert(recipes.Craftable({ recipeID = POISON, numAvailable = 0 }) == 1,
    "a recipe with no reagents should count one craft")
assert(recipes.Craftable({ recipeID = DYNAMITE, numAvailable = 0 }) == 3,
    "a recipe with reagents should still count what the bags pay for")

print("Reagent-free craftable regression test: PASS")
