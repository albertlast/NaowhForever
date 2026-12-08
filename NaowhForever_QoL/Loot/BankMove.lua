-- BankMove.lua: moving items between your bags and the character bank, one move at a time (ns.BankMove).
local ns = _G.NaowhForever

local GetContainerItemInfo = C_Container.GetContainerItemInfo
local GetContainerNumSlots = C_Container.GetContainerNumSlots
local GetItemInfo = C_Item.GetItemInfo

local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS
local FIRST_TAB, LAST_TAB = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9
local MOVE_TIMEOUT = 2
local STACK_SIZE = 8
local EMPTY = {}
local EVENTS = { "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BANKFRAME_CLOSED", "PLAYER_REGEN_DISABLED" }
local TEXT_WAIT = ns.L("Another bank move is running; this one starts when it finishes.")
local TEXT_COMBAT = ns.L("You can't move bank items in combat.")
local TEXT_CURSOR = ns.L("Put down the item on your cursor first.")
local TEXT_NO_BANK = ns.L("Your character bank can't be used right now.")

local events, running, timeoutPending, deadline
local deposit, withdraw, allow, done, split
local waitingID, waitingOut, beforeBags, beforeBank
local stacks, waitingBag, waitingSlot, waitingSize, partialBag, partialSlot
local Step, CheckTimeout
local queue = {}

local Move = {}
ns.BankMove = Move

local function Count(id, first, last)
    local count = 0
    for bag = first, last do
        for slot = 1, GetContainerNumSlots(bag) do
            local info = GetContainerItemInfo(bag, slot)
            if info and info.itemID == id then count = count + (info.stackCount or 1) end
        end
    end
    return count
end

function Move.Carried(id)
    return Count(id, BACKPACK_CONTAINER, LAST_BAG)
end

function Move.BankCount(id)
    return Count(id, FIRST_TAB, LAST_TAB)
end

local function Accepts(bag, family)
    local _, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
    return not bagFamily or bagFamily == 0 or bit.band(family, bagFamily) ~= 0
end

local function Fits(info, first, last)
    local needed = info.stackCount or 1
    local maximum = select(STACK_SIZE, GetItemInfo(info.hyperlink or info.itemID))
    local family = C_Item.GetItemFamily(info.hyperlink or info.itemID) or 0
    for bag = first, last do
        if Accepts(bag, family) then
            for slot = 1, GetContainerNumSlots(bag) do
                local target = GetContainerItemInfo(bag, slot)
                if not target then return true end
                if maximum and target.itemID == info.itemID and target.hyperlink == info.hyperlink
                    and not target.isLocked then
                    needed = needed - math.max(0, maximum - (target.stackCount or 1))
                    if needed <= 0 then return true end
                end
            end
        end
    end
    return false
end

local function Target(info, size, first, last)
    local maximum = select(STACK_SIZE, GetItemInfo(info.hyperlink or info.itemID))
    local family = C_Item.GetItemFamily(info.hyperlink or info.itemID) or 0
    for bag = first, last do
        if Accepts(bag, family) then
            for slot = 1, GetContainerNumSlots(bag) do
                local target = GetContainerItemInfo(bag, slot)
                if not target then return bag, slot end
                if maximum and target.itemID == info.itemID and target.hyperlink == info.hyperlink
                    and not target.isLocked and maximum - (target.stackCount or 1) >= size then
                    return bag, slot
                end
            end
        end
    end
end

local function AtBank()
    return not InCombatLockdown() and not GetCursorInfo() and C_Bank.CanUseBank(Enum.BankType.Character)
end

local function Finish(full)
    if not running then return end
    running, waitingID = false, nil
    events:UnregisterAllEvents()
    local callback = done
    done = nil
    callback(full, stacks)
    if not C_Bank.CanUseBank(Enum.BankType.Character) then wipe(queue) end
    while not running and #queue > 0 do table.remove(queue, 1)() end
end

function CheckTimeout()
    timeoutPending = false
    if not running or not waitingID then return end
    if GetTime() >= deadline then return Finish() end
    timeoutPending = true
    C_Timer.After(deadline - GetTime(), CheckTimeout)
end

local function Observe()
    if not waitingID then return true end
    local id, count = waitingID
    if waitingOut then
        count = math.min(Move.Carried(id) - beforeBags, beforeBank - Move.BankCount(id))
    else
        count = math.min(beforeBags - Move.Carried(id), Move.BankCount(id) - beforeBank)
    end
    if count <= 0 then return false end
    local list = waitingOut and withdraw or deposit
    count = math.min(count, list[id])
    list[id] = list[id] - count
    if partialBag ~= waitingBag or partialSlot ~= waitingSlot then stacks = stacks + 1 end
    if count < waitingSize then
        partialBag, partialSlot = waitingBag, waitingSlot
    else
        partialBag, partialSlot = nil, nil
    end
    waitingID = nil
    return true
end

local function Send(bag, slot, info, out)
    local id = info.itemID
    local size, want = info.stackCount or 1, out and withdraw[id] or deposit[id]
    local first, last = FIRST_TAB, LAST_TAB
    if out then first, last = BACKPACK_CONTAINER, NUM_BAG_SLOTS end
    local full = out and "bags" or "bank"
    local toBag, toSlot
    if size > want then
        if not split then return Finish() end
        size = want
        toBag, toSlot = Target(info, size, first, last)
        if not toBag then return Finish(full) end
    elseif not Fits(info, first, last) then
        return Finish(full)
    end
    waitingID, waitingOut, beforeBags, beforeBank = id, out, Move.Carried(id), Move.BankCount(id)
    waitingBag, waitingSlot, waitingSize = bag, slot, size
    deadline = GetTime() + MOVE_TIMEOUT
    if not timeoutPending then
        timeoutPending = true
        C_Timer.After(MOVE_TIMEOUT, CheckTimeout)
    end
    if not AtBank() or InCombatLockdown() then return Finish() end
    if toBag then
        C_Container.SplitContainerItem(bag, slot, size)
        C_Container.PickupContainerItem(toBag, toSlot)
        if GetCursorInfo() then
            ClearCursor()
            return Finish(full)
        end
    elseif out then
        C_Container.UseContainerItem(bag, slot)
    else
        C_Container.UseContainerItem(bag, slot, nil, Enum.BankType.Character)
    end
end

local function Next(list, first, last, out)
    for bag = first, last do
        for slot = 1, GetContainerNumSlots(bag) do
            local info = GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and (list[id] or 0) > 0 and allow(id) and not info.isLocked then
                Send(bag, slot, info, out)
                return true
            end
        end
    end
    return false
end

function Step()
    if not running then return end
    if not AtBank() then return Finish() end
    if not Observe() then return end
    if Next(deposit, BACKPACK_CONTAINER, LAST_BAG, false) then return end
    if Next(withdraw, FIRST_TAB, LAST_TAB, true) then return end
    Finish()
end

local function OnEvent(_, event)
    if event == "BANKFRAME_CLOSED" or event == "PLAYER_REGEN_DISABLED" then
        wipe(queue)
        return Finish()
    end
    Step()
end

function Move.Busy()
    return running == true
end

function Move.Wait(start, quiet)
    for i = 1, #queue do
        if queue[i] == start then return end
    end
    queue[#queue + 1] = start
    if not quiet then ns.Print(TEXT_WAIT) end
end

local function Refusal()
    if InCombatLockdown() then return TEXT_COMBAT end
    if GetCursorInfo() then return TEXT_CURSOR end
    return TEXT_NO_BANK
end

function Move.Run(toBank, toBags, allowed, onDone, canSplit)
    if running then return false end
    if not AtBank() then return false, Refusal() end
    deposit, withdraw, allow, done, split = toBank or EMPTY, toBags or EMPTY, allowed, onDone, canSplit
    running, stacks, waitingID, partialBag, partialSlot = true, 0, nil, nil, nil
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    for _, name in ipairs(EVENTS) do events:RegisterEvent(name) end
    Step()
    return true
end
