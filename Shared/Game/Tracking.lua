-- Tracking.lua: the gathering and class tracking spells, of which Forever lets one be on at a time; Find Treasure runs alongside them (Shared.Tracking).
local ns = _G.NaowhForever

local SPELLS = {
    [2383] = true, -- Find Herbs
    [2580] = true, -- Find Minerals
    [43308] = true, -- Find Fish
    [1494] = true, -- Track Beasts
    [19883] = true, -- Track Humanoids
    [19884] = true, -- Track Undead
    [19885] = true, -- Track Hidden
    [19880] = true, -- Track Elementals
    [19878] = true, -- Track Demons
    [19882] = true, -- Track Giants
    [19879] = true, -- Track Dragonkin
    [5225] = true, -- Track Humanoids (Druid)
    [5502] = true, -- Sense Undead
    [5500] = true, -- Sense Demons
}

local Tracking = {}
ns.Shared.Tracking = Tracking

function Tracking.On()
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local info, _, active, _, _, id = C_Minimap.GetTrackingInfo(i)
        if type(info) == "table" then
            if SPELLS[info.spellID] and info.active then return true end
        elseif SPELLS[id] and active then
            return true
        end
    end
    return false
end
