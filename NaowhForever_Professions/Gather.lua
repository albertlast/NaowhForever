-- Gather.lua: where each material the Crafting Queue still needs is, and what to do to get it (P.Gather).
local ns = _G.NaowhForever

local P = ns.Professions
local S = P.Settings
local R = P.Recipes
local V = P.Vendors
local Shopping = P.Shopping
local Queue = P.CraftQueue

local KIND_ORDER = { bags = 1, bank = 2, alt = 3, vendor = 4, auction = 5 }
local EMPTY = {}

local need, made = {}, {}
local steps, stepPool = {}, {}
local owners, ownerPool = {}, {}

local Gather = {}
P.Gather = Gather

local function AddStep(kind, itemID, count)
    local n = #steps + 1
    local step = stepPool[n] or {}
    stepPool[n] = step
    step.kind, step.itemID, step.count, step.name = kind, itemID, count, R.ItemName(itemID) or ""
    step.who, step.class, step.mine, step.bags, step.bank, step.mail = nil, nil, nil, 0, 0, 0
    steps[n] = step
    return step
end

local function ByKind(a, b)
    if a.kind ~= b.kind then return KIND_ORDER[a.kind] < KIND_ORDER[b.kind] end
    if a.name ~= b.name then return a.name < b.name end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    return a.count > b.count
end

local function MostFirst(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return a.name < b.name
end

local function AltsKnown()
    local qol = ns.QoLSettings
    return ns.AltRealm ~= nil and qol ~= nil and qol.Get("enabled") and qol.Get("altCounts") and true or false
end

local function Owners(itemID)
    wipe(owners)
    local realm, me = ns.AltRealm and ns.AltRealm(), ns.AltName and ns.AltName()
    for name, c in pairs(realm or EMPTY) do
        local mine = name == me
        local bags = not mine and c.bags and c.bags[itemID] or 0
        local bank = not mine and c.bank and c.bank[itemID] or 0
        local mail = c.mail and c.mail[itemID] or 0
        if bags + bank + mail > 0 then
            local n = #owners + 1
            local owner = ownerPool[n] or {}
            ownerPool[n] = owner
            owner.name, owner.class, owner.mine = name, c.class, mine
            owner.bags, owner.bank, owner.mail, owner.total = bags, bank, mail, bags + bank + mail
            owners[n] = owner
        end
    end
    table.sort(owners, MostFirst)
    return owners
end

local function FromAlts(itemID, rest)
    for _, owner in ipairs(Owners(itemID)) do
        if rest <= 0 then break end
        local take = math.min(rest, owner.total)
        local step = AddStep("alt", itemID, take)
        step.who, step.class, step.mine = owner.name, owner.class, owner.mine
        step.bags = math.min(take, owner.bags)
        step.bank = math.min(take - step.bags, owner.bank)
        step.mail = take - step.bags - step.bank
        rest = rest - take
    end
    return rest
end

local function FromVendor(itemID)
    if not V.IsVendorItem(itemID) then return false end
    return not S.Get("shoppingVendor") or Shopping.BuyFromVendor(itemID)
end

local function Allocate(itemID, rest, alts)
    local bags = math.min(rest, R.ItemCount(itemID))
    if bags > 0 then AddStep("bags", itemID, bags) end
    rest = rest - bags
    if rest <= 0 then return end
    local bank = math.min(rest, R.BankCount(itemID))
    if bank > 0 then AddStep("bank", itemID, bank) end
    rest = rest - bank
    if rest > 0 and alts then rest = FromAlts(itemID, rest) end
    if rest > 0 then AddStep(FromVendor(itemID) and "vendor" or "auction", itemID, rest) end
end

function Gather.Plan()
    wipe(need)
    wipe(made)
    wipe(steps)
    for _, entry in ipairs(Queue.Ordered()) do
        local count = tonumber(entry.count) or 1
        for itemID, per in pairs(entry.need or EMPTY) do need[itemID] = (need[itemID] or 0) + per * count end
        if entry.output then made[entry.output] = (made[entry.output] or 0) + count * (entry.made or 1) end
    end
    local alts = AltsKnown()
    for itemID, want in pairs(need) do
        local rest = want - (made[itemID] or 0)
        if rest > 0 then Allocate(itemID, rest, alts) end
    end
    table.sort(steps, ByKind)
    return steps, alts
end

function Gather.AtBank()
    return C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Banker)
        and not InCombatLockdown()
end

function Gather.Take(itemID, count)
    if not Gather.AtBank() then return end
    for bag = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if count <= 0 then return end
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID and not info.isLocked then
                C_Container.UseContainerItem(bag, slot)
                count = count - (info.stackCount or 1)
            end
        end
    end
end
