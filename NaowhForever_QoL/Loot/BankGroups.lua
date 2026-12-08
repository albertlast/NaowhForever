-- BankGroups.lua: Bank by Group, restocking and emptying your bags at the bank by The Market's item groups (ns.BankGroups).
local ns = _G.NaowhForever

local GetContainerItemInfo = C_Container.GetContainerItemInfo
local GetContainerNumSlots = C_Container.GetContainerNumSlots
local GetItemInfo = C_Item.GetItemInfo
local GetItemInfoInstant = C_Item.GetItemInfoInstant

local S = ns.QoLSettings
local Parts, View = ns.Shared.Parts, ns.Shared.View
local Move = ns.BankMove

local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS
local KEEP_LETTERS = 4
local EMPTY = {}
local CLASS_INDEX = 6
local TOOLS = { [Enum.ItemWeaponSubclass.Generic] = true, [Enum.ItemWeaponSubclass.Fishingpole] = true }
local SCOPE = { { char = "This Character", account = "Every Character" }, { "char", "account" } }
local LIST_JOIN = ", "
local TEXT_TITLE = ns.L("Bank by Group")
local TEXT_RESTOCK, TEXT_EMPTY, TEXT_RESTORE = ns.L("Restock Bags"), ns.L("Empty Bags"), ns.L("Restore Bags")
local TEXT_NO_GROUPS = ns.L("Make item groups in The Market to give them bank rules.")
local TEXT_KEEP, TEXT_STORE_ON, TEXT_STORE_OFF = ns.L("Keep %d"), ns.L("Store: On"), ns.L("Store: Off")
local TEXT_KEEP_STORE = ns.L("Keeps %d of each in your bags and stores the rest.")
local TEXT_KEEP_ONLY = ns.L("Keeps %d of each in your bags.")
local TEXT_STORE_ONLY = ns.L("Stores all of it in the bank.")
local TEXT_NO_RULE = ns.L("No rule.")
local TEXT_KEEP_ASK = ns.L("How many of each item to keep in your bags? 0 for none.")
local TEXT_RESTOCKED = ns.L("Restocked: withdrew %d items and deposited %d.")
local TEXT_EMPTIED = ns.L("Deposited %d items. Restore Bags brings them back.")
local TEXT_RESTORED = ns.L("Withdrew %d items.")
local TEXT_MISSING = ns.L("Not in your bank: %s")
local TEXT_NOTHING = ns.L("Nothing to restore.")
local TEXT_BANK_FULL = ns.L("Your character bank is full; the rest stayed in your bags.")
local TEXT_BAGS_FULL = ns.L("Your bags are full; the rest stayed in the bank.")
local TEXT_HELP = ns.L("Restock, empty and restore your bags at the bank by item group.")

local events, panel, open, guid, watching
local toBank, toBags, planned, missing, list = {}, {}, {}, {}, {}
local wantBank, wantBags = 0, 0

local BankGroups = {}
ns.BankGroups = BankGroups

function BankGroups.On()
    return S.Get("enabled") and S.Get("bankGroups") == true and not ns.GamepadStandDown()
end

local function Me()
    guid = guid or UnitGUID("player")
    return guid
end

local function ItemGroups()
    return ns.Market and ns.Market.Groups
end

local function Rule(name)
    local account = ns.AccountSettings()
    local mine = account.bankGroupChars and account.bankGroupChars[Me()]
    local rule = mine and mine[name]
    if rule then return rule end
    return account.bankGroupRules and account.bankGroupRules[name] or EMPTY
end

local function EditRule(name)
    local account = ns.AccountSettings()
    local base = Rule(name)
    local rules
    if S.Get("bankGroupsScope") == "char" then
        account.bankGroupChars = account.bankGroupChars or {}
        account.bankGroupChars[Me()] = account.bankGroupChars[Me()] or {}
        rules = account.bankGroupChars[Me()]
    else
        local mine = account.bankGroupChars and account.bankGroupChars[Me()]
        if mine then mine[name] = nil end
        account.bankGroupRules = account.bankGroupRules or {}
        rules = account.bankGroupRules
    end
    if not rules[name] then rules[name] = { keep = base.keep, store = base.store } end
    return rules[name]
end

local function Emptied(create)
    local account = ns.AccountSettings()
    if create then
        account.bankEmptied = account.bankEmptied or {}
        account.bankEmptied[Me()] = account.bankEmptied[Me()] or {}
    end
    return account.bankEmptied and account.bankEmptied[Me()]
end

local function Sum(counts)
    local total = 0
    for _, count in pairs(counts) do total = total + count end
    return total
end

local function Allowed()
    return BankGroups.On()
end

local function Report(text, full)
    if full then ns.Print(full == "bank" and TEXT_BANK_FULL or TEXT_BAGS_FULL) end
    ns.Print(text)
    if not next(missing) then return end
    wipe(list)
    for id, count in pairs(missing) do
        list[#list + 1] = (select(2, GetItemInfo(id)) or id) .. " x" .. count
    end
    ns.Print(TEXT_MISSING:format(table.concat(list, LIST_JOIN)))
end

local function Begin(onDone)
    wantBank, wantBags = Sum(toBank), Sum(toBags)
    local started, reason = Move.Run(toBank, toBags, Allowed, onDone, true)
    if started then return end
    wipe(missing)
    if reason then ns.Print(reason) end
end

local function Restocked(full)
    Report(TEXT_RESTOCKED:format(wantBags - Sum(toBags), wantBank - Sum(toBank)), full)
end

local function Restock()
    if Move.Busy() then return Move.Wait(Restock) end
    wipe(toBank)
    wipe(toBags)
    wipe(missing)
    local groups = ItemGroups()
    local names = groups and groups.List() or EMPTY
    for i = 1, #names do
        local rule = Rule(names[i])
        local keep = rule.keep or 0
        if rule.keep or rule.store then
            local items = groups.Items(names[i])
            for j = 1, #items do
                local id = items[j]
                local carried = Move.Carried(id)
                if carried < keep then
                    local take = math.min(keep - carried, Move.BankCount(id))
                    if take > 0 then toBags[id] = take end
                    if keep - carried > take then missing[id] = keep - carried - take end
                elseif rule.store and carried > keep then
                    toBank[id] = carried - keep
                end
            end
        end
    end
    Begin(Restocked)
end

local function EmptyDone(full)
    local record = Emptied(true)
    for id, count in pairs(planned) do
        local moved = count - (toBank[id] or 0)
        if moved > 0 then record[id] = (record[id] or 0) + moved end
    end
    Report(TEXT_EMPTIED:format(wantBank - Sum(toBank)), full)
end

local function Kept(info)
    if info.isBound then return true end
    local classID, subclassID = select(CLASS_INDEX, GetItemInfoInstant(info.itemID))
    return classID == Enum.ItemClass.Projectile or classID == Enum.ItemClass.Weapon and TOOLS[subclassID]
end

local function Empty()
    if Move.Busy() then return Move.Wait(Empty) end
    wipe(toBank)
    wipe(toBags)
    wipe(missing)
    for bag = BACKPACK_CONTAINER, LAST_BAG do
        for slot = 1, GetContainerNumSlots(bag) do
            local info = GetContainerItemInfo(bag, slot)
            if info and not Kept(info) then
                toBank[info.itemID] = (toBank[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    wipe(planned)
    for id, count in pairs(toBank) do planned[id] = count end
    Begin(EmptyDone)
end

local function Restored(full)
    local record = Emptied()
    for id, count in pairs(planned) do
        local left = record[id] - (count - (toBags[id] or 0)) - (missing[id] or 0)
        record[id] = left > 0 and left or nil
    end
    Report(TEXT_RESTORED:format(wantBags - Sum(toBags)), full)
end

local function Restore()
    if Move.Busy() then return Move.Wait(Restore) end
    local record = Emptied()
    if not (record and next(record)) then return ns.Print(TEXT_NOTHING) end
    wipe(toBank)
    wipe(toBags)
    wipe(missing)
    wipe(planned)
    for id, count in pairs(record) do
        local take = math.min(count, Move.BankCount(id))
        planned[id] = take
        if take > 0 then toBags[id] = take end
        if count > take then missing[id] = count - take end
    end
    Begin(Restored)
end

local function Redraw()
    if panel and panel:IsShown() then panel.view:Redraw() end
end

local function SetKeep(name, value)
    local keep = tonumber(value)
    if not keep then return end
    keep = math.floor(keep)
    EditRule(name).keep = keep > 0 and keep or nil
    Redraw()
end

local function AskKeep(name)
    ns.PromptText(TEXT_KEEP_ASK, tostring(Rule(name).keep or 0), KEEP_LETTERS, function(value) SetKeep(name, value) end)
end

local function ToggleStore(name)
    local rule = EditRule(name)
    rule.store = not rule.store or nil
    Redraw()
end

local function Summary(rule)
    if rule.keep and rule.store then return TEXT_KEEP_STORE:format(rule.keep) end
    if rule.keep then return TEXT_KEEP_ONLY:format(rule.keep) end
    if rule.store then return TEXT_STORE_ONLY end
    return TEXT_NO_RULE
end

local Draw = {}

function Draw:Redraw()
    self:Clear()
    local groups = ItemGroups()
    local names = groups and groups.List() or EMPTY
    if #names == 0 then self:Add("note", TEXT_NO_GROUPS) end
    for i = 1, #names do
        local name = names[i]
        local rule = Rule(name)
        self:Add("section", name, nil, nil, nil, rule.store and TEXT_STORE_ON or TEXT_STORE_OFF, ToggleStore, name,
            nil, nil, TEXT_KEEP:format(rule.keep or 0), AskKeep)
        self:Add("note", Summary(rule))
    end
    self:Fit(EMPTY)
end

local function NewView(scroll)
    return View.New(scroll, View.NewKinds(), Draw)
end

local function One() return 1 end

function BankGroups.Show()
    if not open or not BankGroups.On() then return end
    if not panel then
        panel = Parts.SidePanel({ { TEXT_RESTOCK, Restock }, { TEXT_EMPTY, Empty }, { TEXT_RESTORE, Restore } },
            NewView, One)
        panel.title:SetText(TEXT_TITLE)
    end
    local groups = ItemGroups()
    if groups and not watching then
        watching = true
        groups.OnChange(Redraw)
    end
    local owner = _G.EUI_BankFrame
    if not (owner and owner:IsShown()) then owner = BankFrame end
    Parts.ShowBeside(panel, owner)
    panel.view:Redraw()
end

local function OnEvent(_, event)
    open = event == "BANKFRAME_OPENED"
    if open then return BankGroups.Show() end
    if panel then panel:Hide() end
end

local function Apply()
    if events then events:UnregisterAllEvents() end
    open = false
    if panel then panel:Hide() end
    if not BankGroups.On() then return end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    events:RegisterEvent("BANKFRAME_OPENED")
    events:RegisterEvent("BANKFRAME_CLOSED")
end

S.OnChange(function(key)
    if key == "enabled" or key == "bankGroups" then Apply() end
end)
ns.OnApply(Apply)

ns.Shared.Settings.Page("QoL/Loot & Items", S):Card({
    id = "bankGroups", name = "Bank by Group", order = 67, switch = "bankGroups", help = TEXT_HELP,
    rows = {
        { key = "bankGroupsScope", label = "Rule Changes", choice = SCOPE,
          help = "Choose whether rule changes apply to this character or every character." },
    },
})
