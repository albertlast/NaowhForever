-- Tooltip.lua: the upgrade line on gear tooltips, while Stat Weights is on.
local ns = _G.NaowhForever

local SW = ns.StatWeights
local S = SW.Settings
local Items = ns.Shared.Items
local UpgradeLine = ns.Shared.Parts.UpgradeLine

local TEXT_MANA = ns.L("% mana|r")
local TEXT_FOR = ns.L("%s for %s")
local TEXT_AGAINST = ns.L("%s against %s")

local installed = false
local setGear = {}

local function ManaLine(tooltip, id, link, spec)
    if not (spec.healer and S.Get("manaUpgrades")) or SW.Planned() then return end
    local mana = SW.ManaWeights()
    if not mana then return end
    local gain, partner, inBank = SW.BestGain(id, link, mana, SW.Power(mana))
    if gain then tooltip:AddLine(UpgradeLine(gain, spec.name, TEXT_MANA, partner, inBank)) end
end

local function TooltipLink(tooltip)
    if not tooltip.GetItem then return nil end
    local link = select(2, tooltip:GetItem())
    if link and issecretvalue(link) then return nil end
    return link
end

local function SpecName(spec, setName)
    local planned = SW.Planned()
    if planned then return TEXT_FOR:format(spec.name, planned.name) end
    return setName and TEXT_AGAINST:format(spec.name, setName) or spec.name
end

local function SetGear(key)
    local G = ns.GearSets
    if not (G and G.On()) or SW.Planned() then return nil end
    return G.SpecGear(key, setGear)
end

local function SpecLine(tooltip, id, link, spec, gear, setName)
    local weights = SW.For(spec.key)
    local power = SW.Power(weights)
    if gear then SW.WeighAgainst(gear) end
    local best, partner, inBank = SW.BestGain(id, link, weights, power)
    if gear then SW.WeighAgainst(nil) end
    if best then tooltip:AddLine(UpgradeLine(best, SpecName(spec, setName), nil, partner, inBank)) end
end

local function OnItem(tooltip, data)
    if not SW.On() or tooltip:IsForbidden() then return end
    local id = data and data.id
    if not id or issecretvalue(id) then return end
    local key = Items.SlotsFor(id) and SW.ActiveSpec()
    local spec = key and SW.Spec(key)
    if not spec then return end
    local link = TooltipLink(tooltip)
    SpecLine(tooltip, id, link, spec, SetGear(key))
    ManaLine(tooltip, id, link, spec)
    local all = S.Get("allSpecs")
    for _, other in ipairs(SW.ClassSpecs()) do
        if other.key ~= key then
            local gear, setName = SetGear(other.key)
            if all or gear then SpecLine(tooltip, id, link, other, gear, setName) end
        end
    end
end

local function Install()
    if installed or not SW.On() then return end
    installed = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
end

local function OnSetting(key)
    if key == "enabled" then Install() end
end

S.OnChange(OnSetting)
ns.OnApply(Install)
