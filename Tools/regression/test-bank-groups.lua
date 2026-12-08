-- Bank by Group against a simulated asynchronous character bank: rules, Restock, Empty and Restore.
local settings = { enabled = true, bankGroups = false, bankGroupsScope = "char" }
local listeners, frames, timers, account, messages = {}, {}, {}, {}, {}
local BAG_SLOTS, TAB = 4, 6
local containers = { [0] = {}, [1] = {}, [TAB] = {} }
local slotCount = { [0] = BAG_SLOTS, [1] = BAG_SLOTS, [TAB] = 6 }
local requests, now, combat, cursor, usable = {}, 0, false, nil, true
local pending, made, rows, prompt = nil, 0, {}, nil
local MAX_STACK = 20
local GEAR = 401
local HEARTH, PICK, POLE, ARROWS, MARKED = 6948, 2901, 6256, 2512, 501
local CLASSES = { [HEARTH] = { 15, 0 }, [PICK] = { 2, 14 }, [POLE] = { 2, 20 }, [ARROWS] = { 6, 2 }, [GEAR] = { 4, 1 } }
local function Nothing() end
local function Wipe(t) for k in pairs(t) do t[k] = nil end return t end
local function Frame()
    made = made + 1
    local f = { events = {}, shown = false }
    function f:SetScript(_, fn) self.handler = fn end
    function f:RegisterEvent(event) self.events[event] = true end
    function f:UnregisterAllEvents() Wipe(self.events) end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:HookScript() end
    frames[#frames + 1] = f
    return f
end
local bankFrame = Frame()
local S = { Get = function(key) return settings[key] end, OnChange = function(fn) listeners[#listeners + 1] = fn end }
local panel, card, panelOwner
local ns = { QoLSettings = S, GamepadStandDown = function() return false end, Apply = Nothing,
    L = function(text) return text end, Print = function(text) messages[#messages + 1] = text end,
    AccountSettings = function() return account end,
    ScrapMarker = { Unscrap = Nothing, Refresh = Nothing },
    PromptText = function(_, text, _, onAccept) prompt = { text = text, accept = onAccept } end,
    Shared = { Parts = {}, Settings = {}, View = {} } }
function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
function ns.Shared.Settings.Page()
    return { Card = function(_, value) card = value end }
end
function ns.Shared.Parts.SidePanel(actions, newView)
    panel = Frame()
    panel.actions, panel.title = actions, { SetText = Nothing }
    panel.view = newView(panel)
    return panel
end
ns.Shared.Parts.ShowBeside = function(p, owner) p.shown = true; panelOwner = owner end
ns.Shared.View.NewKinds = function() return {} end
ns.Shared.View.New = function(_, _, mixin)
    return setmetatable({ Clear = function() Wipe(rows) end, Fit = Nothing,
        Add = function(_, kind, ...) rows[#rows + 1] = { kind = kind, ... } end }, { __index = mixin })
end

local function Info(bag, slot)
    local item = containers[bag][slot]
    if not item then return nil end
    return { itemID = item.id, stackCount = item.count, isLocked = item.locked, isBound = item.bound,
        hyperlink = "item:" .. item.id }
end
local function Place(bag, id, count, bound)
    for slot = 1, slotCount[bag] do
        if not containers[bag][slot] then
            containers[bag][slot] = { id = id, count = count, bound = bound }
            return slot
        end
    end
    error("no room in " .. bag)
end
local function Total(first, last, id)
    local total = 0
    for bag = first, last do
        for slot = 1, slotCount[bag] do
            local item = containers[bag][slot]
            if item and item.id == id then total = total + item.count end
        end
    end
    return total
end
local function Carried(id) return Total(0, 1, id) end
local function Banked(id) return Total(TAB, TAB, id) end

local env = setmetatable({ _G = { NaowhForever = ns }, wipe = Wipe, CreateFrame = Frame,
    UnitGUID = function() return "Player-1" end, InCombatLockdown = function() return combat end,
    GetCursorInfo = function() return cursor and "item" or nil end, GetTime = function() return now end,
    ClearCursor = function() cursor = nil end,
    BankFrame = bankFrame, BACKPACK_CONTAINER = 0, NUM_BAG_SLOTS = 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS = 1,
    Enum = { BankType = { Character = 0 }, BagIndex = { CharacterBankTab_1 = TAB, CharacterBankTab_9 = TAB },
        ItemClass = { Weapon = 2, Projectile = 6 }, ItemWeaponSubclass = { Generic = 14, Fishingpole = 20 } },
    C_Bank = { CanUseBank = function(kind) assert(kind == 0); return usable end },
    C_Container = {
        GetContainerNumSlots = function(bag) return slotCount[bag] or 0 end,
        GetContainerNumFreeSlots = function() return 0, 0 end,
        GetContainerItemInfo = Info,
        UseContainerItem = function(bag, slot, unit, kind)
            assert(not combat and not cursor and unit == nil and not pending)
            local item = containers[bag][slot]
            if bag == TAB then
                assert(kind == nil, "a withdrawal passes no bank type")
            else
                assert(kind == 0, "a deposit names the character bank")
            end
            item.locked = true
            requests[#requests + 1] = { bag = bag, id = item.id, count = item.count }
            pending = { from = bag, slot = slot, count = item.count }
        end,
        SplitContainerItem = function(bag, slot, count)
            assert(not cursor and not pending)
            local item = containers[bag][slot]
            assert(item.count > count, "a split leaves part of the stack behind")
            cursor = { bag = bag, slot = slot, count = count }
        end,
        PickupContainerItem = function(bag, slot)
            assert(cursor, "a pickup follows a split")
            assert(not containers[bag][slot] or containers[bag][slot].id == containers[cursor.bag][cursor.slot].id)
            local source = containers[cursor.bag][cursor.slot]
            source.locked = true
            requests[#requests + 1] = { bag = cursor.bag, id = source.id, count = cursor.count, split = true }
            pending = { from = cursor.bag, slot = cursor.slot, count = cursor.count, to = bag, toSlot = slot }
            cursor = nil
        end },
    C_Item = { GetItemInfo = function(id) return nil, "[" .. tostring(id) .. "]", 1, nil, nil, nil, nil, MAX_STACK end,
        GetItemFamily = function() return 0 end,
        GetItemInfoInstant = function(id)
            local class = CLASSES[id] or { 7, 0 }
            return id, nil, nil, nil, nil, class[1], class[2]
        end,
        IsEquippableItem = function(id) return id == GEAR end },
    bit = { band = function(a, b) return a == b and a or 0 end },
    C_Timer = { After = function(delay, fn) timers[#timers + 1] = { now + delay, fn } end },
}, { __index = _G })
local function Load(path) local chunk = assert(loadfile(path)); setfenv(chunk, env); chunk() end
local function Fire(event)
    for _, f in ipairs(frames) do if f.events[event] then f.handler(f, event) end end
end
local function Set(key, value)
    settings[key] = value
    for _, fn in ipairs(listeners) do fn(key) end
end
local function Settle()
    local move = pending
    pending = nil
    local source = containers[move.from][move.slot]
    source.locked = nil
    local id = source.id
    local to = move.to or (move.from == TAB and 0 or TAB)
    source.count = source.count - move.count
    if source.count == 0 then containers[move.from][move.slot] = nil end
    if move.toSlot then
        local target = containers[to][move.toSlot]
        if target then target.count = target.count + move.count
        else containers[to][move.toSlot] = { id = id, count = move.count } end
    else
        Place(to, id, move.count)
    end
    Fire("ITEM_LOCK_CHANGED")
    Fire("BAG_UPDATE_DELAYED")
end
local function Clear() for _, bag in pairs(containers) do Wipe(bag) end end
local function Advance(seconds)
    now = now + seconds
    local due = {}
    for i = #timers, 1, -1 do
        if timers[i][1] <= now then table.insert(due, 1, table.remove(timers, i)[2]) end
    end
    for _, fn in ipairs(due) do fn() end
end
local function Button(index) panel.actions[index][2]() end
local function Said(text) return table.concat(messages, "\n"):find(text, 1, true) ~= nil end
local function Row(title)
    for _, row in ipairs(rows) do
        if row.kind == "section" and row[1] == title then return row end
    end
end

local before = made
Load("NaowhForever_QoL/Loot/BankMove.lua")
Load("NaowhForever_QoL/Loot/BankGroups.lua")
ns.Apply()
assert(made == before, "a disabled feature makes no frames")
assert(card.switch == "bankGroups" and card.id == "bankGroups")
for _, f in ipairs(frames) do assert(next(f.events) == nil, "a disabled feature registers no events") end

Set("bankGroups", true)
Fire("BANKFRAME_OPENED")
assert(panel and panel.shown and panelOwner == bankFrame, "the panel opens beside the bank")
assert(rows[1].kind == "note" and #rows == 1, "without The Market there are no groups, only a note")

ns.Market = { C = {} }
Load("NaowhForever_Market/Groups.lua")
local Groups = ns.Market.Groups
Fire("BANKFRAME_CLOSED")
Fire("BANKFRAME_OPENED")
Groups.Create("Potions")
Groups.Create("Herbs")
Groups.Add(101, "Potions")
Groups.Add(201, "Herbs")
assert(Row("Potions") and Row("Herbs"), "the panel follows The Market's group changes")
local potions = assert(Row("Potions"), "each group has a row")
assert(potions[10] == "Keep 0" and potions[5] == "Store: Off", "a group starts with no rule")
potions[11](potions[7])
prompt.accept("5")
assert(account.bankGroupChars["Player-1"].Potions.keep == 5, "a rule is saved for this character by default")
local herbs = Row("Herbs")
herbs[6](herbs[7])
assert(account.bankGroupChars["Player-1"].Herbs.store == true, "Store toggles on")
assert(Row("Herbs")[5] == "Store: On", "the row redraws with the new rule")

Place(0, 201, 12)
Place(0, 101, 2)
Place(TAB, 101, 20)
Button(1)
assert(#requests == 1 and requests[1].bag == 0 and requests[1].id == 201, "deposits go first, freeing bag space")
Fire("ITEM_LOCK_CHANGED")
assert(#requests == 1, "an unsettled move is not repeated")
Settle()
assert(#requests == 2 and requests[2].split and requests[2].count == 3, "a withdrawal splits only what is needed")
Settle()
assert(Carried(101) == 5 and Banked(101) == 17 and Banked(201) == 12, "bags end with the kept amount")
assert(Said("Restocked: withdrew 3 items and deposited 12."), "the report says what moved")
for _, f in ipairs(frames) do
    if f ~= panel and f ~= bankFrame and f.events.BAG_UPDATE_DELAYED then error("a finished move releases its events") end
end

potions[11](potions[7])
assert(prompt.text == "5", "the prompt starts at the current amount")
prompt.accept("30")
Wipe(messages)
Button(1)
assert(requests[#requests].bag == TAB and not requests[#requests].split, "a whole stack is withdrawn with a use")
Settle()
assert(Carried(101) == 22 and Banked(101) == 0, "everything the bank had came out")
assert(Said("Not in your bank: [101] x8"), "what the bank lacked is reported")

Clear()
Wipe(messages)
for slot = 1, BAG_SLOTS do containers[0][slot] = { id = 900 + slot, count = 1 } end
for slot = 1, BAG_SLOTS do containers[1][slot] = { id = 910 + slot, count = 1 } end
Place(TAB, 101, 10)
local count = #requests
Button(1)
assert(#requests == count and Said("Your bags are full"), "full bags stop before any move")

Clear()
Wipe(messages)
Place(0, 301, 5)
Place(0, GEAR, 1, true)
Place(0, PICK, 1)
Place(1, 302, 20)
Place(1, HEARTH, 1, true)
Place(1, POLE, 1)
Place(1, ARROWS, 200)
Button(2)
Settle()
Settle()
assert(not pending, "only the two loose stacks are deposited")
assert(Carried(GEAR) == 1 and Carried(301) == 0 and Carried(302) == 0, "Empty Bags keeps soulbound gear")
assert(Carried(HEARTH) == 1, "Empty Bags keeps the soulbound Hearthstone")
assert(Carried(PICK) == 1 and Carried(POLE) == 1, "Empty Bags keeps unbound profession tools")
assert(Carried(ARROWS) == 200, "Empty Bags keeps ammo")
assert(account.bankEmptied["Player-1"][301] == 5 and account.bankEmptied["Player-1"][302] == 20,
    "what was emptied is remembered for this character")
assert(Said("Deposited 25 items."), "the empty is reported")
Place(TAB, 301, 7)
Button(3)
Settle()
Settle()
assert(Carried(301) == 5 and Carried(302) == 20 and Banked(301) == 7, "Restore Bags brings back exactly what left")
assert(next(account.bankEmptied["Player-1"]) == nil, "a finished restore forgets the list")
Wipe(messages)
Button(3)
assert(Said("Nothing to restore."), "nothing left to restore says so")

Clear()
for slot = 1, slotCount[TAB] do containers[TAB][slot] = { id = 950 + slot, count = 1 } end
Place(0, 303, 4)
Place(0, 304, 4)
Wipe(messages)
count = #requests
Button(2)
assert(#requests == count and Said("Your character bank is full"), "a full bank stops the empty")
assert(account.bankEmptied["Player-1"][303] == nil, "nothing unmoved is remembered")

Clear()
account.bankEmptied = nil
Place(0, 305, 3)
Place(0, 306, 3)
Button(2)
Fire("BANKFRAME_CLOSED")
assert(not panel.shown, "closing the bank hides the panel")
Settle()
assert(account.bankEmptied["Player-1"][305] == nil and #requests == count + 1, "closing the bank ends the move")

Fire("BANKFRAME_OPENED")
combat = true
count = #requests
Button(2)
assert(#requests == count, "nothing moves in combat")
assert(Said("You can't move bank items in combat."), "a refused start says why")
combat = false
Wipe(messages)
cursor = {}
Button(1)
assert(#requests == count and Said("Put down the item on your cursor first."), "an item on the cursor refuses the start")
cursor = nil

Clear()
account.bankEmptied = nil
Wipe(messages)
Place(0, 701, 2)
Button(2)
Button(3)
Button(3)
assert(#requests == count + 1, "a press while another run moves waits")
assert(#messages == 1 and Said("Another bank move is running"), "a waiting press says so once")
Settle()
assert(requests[#requests].bag == TAB and requests[#requests].id == 701, "the waiting Restore starts when Empty ends")
Settle()
assert(Carried(701) == 2 and next(account.bankEmptied["Player-1"]) == nil, "the queued Restore planned after Empty")

Clear()
Wipe(messages)
Place(0, 702, 2)
containers[0][1].locked = true
count = #requests
Button(2)
assert(#requests == count and Said("Deposited 0 items."), "a locked stack is left alone")
assert(account.bankEmptied["Player-1"][702] == nil, "a locked stack is not remembered")

Clear()
Wipe(messages)
Place(0, 703, 2)
Button(2)
assert(pending and #requests == count + 1, "the move is requested")
Advance(2)
assert(Said("Deposited 0 items."), "a move the server never answers stops after the timeout")
for _, f in ipairs(frames) do
    if f ~= panel and f ~= bankFrame and f.events.BAG_UPDATE_DELAYED then error("a timed-out move releases its events") end
end
pending = nil
containers[0][1].locked = nil

Clear()
Wipe(messages)
Fire("BANKFRAME_CLOSED")
Load("NaowhForever_QoL/Loot/BankMarker.lua")
settings.bankMarkerMode = "move"
Set("bankMarker", true)
Place(0, MARKED, 4)
ns.BankMarker.Mark(MARKED)
Place(TAB, 101, 3)
Fire("BANKFRAME_OPENED")
Button(1)
local restock = #requests
assert(requests[restock].id == 101, "Restock starts first")
Advance(1)
assert(#requests == restock, "Bank Marker's deposit waits for Restock")
assert(not Said("Another bank move is running"), "an automatic deposit waits without a chat line")
Place(0, MARKED, 2)
Settle()
assert(requests[#requests].id == MARKED and requests[#requests].bag == 0, "Bank Marker deposits once Restock ends")
Settle()
assert(pending, "the waiting deposit counts what you hold when it runs")
Settle()
assert(Banked(MARKED) == 6 and Carried(MARKED) == 0, "the waiting deposit counts what you hold when it runs")
assert(Carried(101) == 3, "both runs finished in one bank visit")

local groupsPanel = panel
Set("bankMarkerMode", "ask")
Fire("BANKFRAME_CLOSED")
Fire("BANKFRAME_OPENED")
Place(0, MARKED, 3)
ns.BankMarker.Mark(MARKED)
Place(TAB, 101, 2)
Advance(1)
local ask = panel
assert(ask ~= groupsPanel and ask.shown, "Ask First offers the marked items")
panel = groupsPanel
Wipe(messages)
Button(1)
restock = #requests
ask.actions[1][2]()
assert(#requests == restock and Said("Another bank move is running"), "a confirmed deposit waits and says so")
Place(0, MARKED, 2)
Settle()
assert(requests[#requests].id == MARKED, "the confirmed deposit runs once Restock ends")
Settle()
assert(not pending and Banked(MARKED) == 9 and Carried(MARKED) == 2,
    "a confirmation that waits deposits only the count it showed")
Set("bankMarker", false)
Fire("BANKFRAME_CLOSED")
Fire("BANKFRAME_OPENED")

Wipe(messages)
Place(TAB, 101, 3)
Button(1)
Button(2)
assert(Said("Another bank move is running"), "Empty waits for Restock")
usable = false
Fire("ITEM_LOCK_CHANGED")
assert(not Said("Your character bank can't be used right now."), "a bank lost mid-run drops what waits")
usable = true
pending = nil
for _, item in pairs(containers[TAB]) do item.locked = nil end

Set("bankGroupsScope", "account")
potions = Row("Potions")
potions[11](potions[7])
prompt.accept("2")
assert(account.bankGroupRules.Potions.keep == 2 and account.bankGroupChars["Player-1"].Potions == nil,
    "an Every Character change becomes the default and drops this character's own rule")
herbs = Row("Herbs")
assert(herbs[5] == "Store: On", "this character's own rules still win over the default")
potions = Row("Potions")
potions[11](potions[7])
prompt.accept("0")
assert(account.bankGroupRules.Potions.keep == nil, "0 keeps none")

Set("bankGroups", false)
for _, f in ipairs(frames) do assert(next(f.events) == nil, "turning it off releases every event") end
assert(not panel.shown, "turning it off hides the panel")
print("test-bank-groups: passed")
