-- Run with Lua 5.1 from the repository root: the Pet Tracker's Warn While Unhappy option warns only
-- for a hunter's unhappy pet, only while it is on, and a passive pet's warning still comes first.
local file = assert(io.open("NaowhForever_QoL/Combat/PetTracker.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n"); file:close()
local first = assert(source:find("local function ShouldHavePet()", 1, true))
local last = assert(source:find("local function Update()", first, true))
local settings = { petUnhappy = true }
local happiness, passive, class = 1, false, "HUNTER"
local env = {
    CALL_PET = 883, SUMMON_IMP = 688, UNHAPPY = 1,
    S = { Get = function(key) return settings[key] end },
    C_SpellBook = { IsSpellKnown = function(id) return id == 883 or id == 688 end },
    C_PetInfo = { GetPetHappiness = function() return happiness end },
    UnitIsDeadOrGhost = function() return false end,
    UnitOnTaxi = function() return false end,
    UnitExists = function() return true end,
    PetHasActionBar = function() return true end,
    NUM_PET_ACTION_SLOTS = 1,
    GetPetActionInfo = function() return "PET_MODE_PASSIVE", nil, nil, passive end,
}
local chunk = assert(loadstring(source:sub(first, last - 1) .. "return Warning"))
setfenv(chunk, setmetatable(env, { __index = function(_, k) if k == "class" then return class end end }))
local warning = chunk()
assert(source:find('local UNHAPPY = 1', 1, true), "unhappy is the game's first happiness level")
assert(warning() == "petUnhappyText", "an unhappy hunter pet warns")
happiness = 2
assert(warning() == nil, "a content pet does not")
happiness = nil
assert(warning() == nil, "no happiness read does not")
happiness = 1
settings.petUnhappy = false
assert(warning() == nil, "off, nothing")
settings.petUnhappy, settings.petPassive, passive = true, true, true
assert(warning() == "petPassiveText", "a passive pet's warning comes first")
passive, class = false, "WARLOCK"
assert(warning() == nil, "a warlock's demon has no happiness")
print("6 pet tracker unhappy checks passed")
