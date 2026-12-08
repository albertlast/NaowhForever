-- Gains.lua: what your BiS gets you over what you wear: Gear Score and stats (B.Gains).
local ns = _G.NaowhForever

local GetItemInfo = C_Item.GetItemInfo
local GetItemInfoInstant = C_Item.GetItemInfoInstant

local B = ns.BiS
local Items = ns.Shared.Items
local NaowhScore = ns.NaowhScore
local Stats = ns.StatWeights.Stats

local OFF_HAND = B.C.OFF_HAND
local TWO_HAND = "INVTYPE_2HWEAPON"
local PER_PERCENT = ns.StatWeights.PER_PERCENT
local ENCHANT_KEYS = {
    str = "ITEM_MOD_STRENGTH_SHORT", agi = "ITEM_MOD_AGILITY_SHORT", sta = "ITEM_MOD_STAMINA_SHORT",
    int = "ITEM_MOD_INTELLECT_SHORT", spi = "ITEM_MOD_SPIRIT_SHORT", ap = "ITEM_MOD_ATTACK_POWER_SHORT",
    rap = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", spell = "ITEM_MOD_SPELL_POWER_SHORT",
    heal = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", mp5 = "ITEM_MOD_MANA_REGENERATION_SHORT",
    hit = "ITEM_MOD_HIT_RATING_SHORT", crit = "ITEM_MOD_CRIT_RATING_SHORT", scrit = "ITEM_MOD_SPELL_CRIT_RATING_SHORT",
    haste = "ITEM_MOD_HASTE_RATING_SHORT", def = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
    dodge = "ITEM_MOD_DODGE_RATING_SHORT", block = "ITEM_MOD_BLOCK_RATING_SHORT", armor = "RESISTANCE0_NAME",
    fire = "ITEM_MOD_FIRE_DAMAGE_DONE_SHORT", frost = "ITEM_MOD_FROST_DAMAGE_DONE_SHORT",
    shadow = "ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT", nature = "ITEM_MOD_NATURE_DAMAGE_DONE_SHORT",
    arcane = "ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT", holy = "ITEM_MOD_HOLY_DAMAGE_DONE_SHORT",
}

local readList

local function Add(into, stats, sign)
    if not stats then return end
    for key, value in pairs(stats) do into[key] = (into[key] or 0) + value * sign end
end

local function ReadBis(slot)
    local id = readList.slots[slot]
    if not id or (slot == OFF_HAND and B.OffHandIdle(readList)) then
        return NaowhScore.Link(Items.WornLink(slot))
    end
    local _, _, quality, level = GetItemInfo(id)
    level = level or B.Rankings.ItemLevel(id)
    local _, _, _, equipLoc = GetItemInfoInstant(id)
    return level or 0, level and quality, equipLoc == TWO_HAND
end

local function AddEnchant(into, spell, sign)
    local stats = spell and ns.BiSEnchants[spell].stats
    if not stats then return end
    for stat, value in pairs(stats) do
        local key = ENCHANT_KEYS[stat]
        if stat == "heal" and stats.spell then value = value - stats.spell end
        if key and value ~= 0 and not (stat == "scrit" and stats.crit) then
            into[key] = (into[key] or 0) + value * (PER_PERCENT[key] or 1) * sign
        end
    end
end

local function AddEnchants(stats, list, idle)
    local E = B.Enchants
    local waiting = false
    for slot in pairs(E.SLOTS) do
        if list.slots[slot] and not (slot == OFF_HAND and idle) then
            local spell, _, pending = E.Planned(list, slot)
            local link = Items.WornLink(slot)
            local worn = link and E.On(link)
            if pending then
                waiting = true
            elseif spell ~= worn then
                AddEnchant(stats, spell, 1)
                AddEnchant(stats, worn, -1)
            end
        end
    end
    return waiting
end

local function AddSlot(stats, slot, id)
    local gain = Stats(id)
    Add(stats, gain, 1)
    local link = Items.WornLink(slot)
    if link then Add(stats, Stats(link), -1) end
    return gain == nil
end

local G = {}
B.Gains = G

function G.Read(list, out)
    local stats = wipe(out.stats)
    local idle = B.OffHandIdle(list)
    local waiting = false
    for _, gear in ipairs(Items.GEAR_SLOTS) do
        local slot = gear[1]
        local id = list.slots[slot]
        if id and not (slot == OFF_HAND and idle) and not Items.Wearing(slot, id) then
            waiting = AddSlot(stats, slot, id) or waiting
        end
    end
    if B.Settings.Get("bisPlannedEnchants") then waiting = AddEnchants(stats, list, idle) or waiting end
    local planned = ns.StatWeights.Planned()
    local now, nowDone
    if planned then
        now, nowDone = NaowhScore.Links(planned.gear)
    else
        now, nowDone = NaowhScore.Unit("player")
    end
    readList = list
    local bis, bisDone = NaowhScore.Of(ReadBis)
    readList = nil
    out.now, out.bis, out.waiting = now, bis, waiting or not (nowDone and bisDone)
    return out
end
