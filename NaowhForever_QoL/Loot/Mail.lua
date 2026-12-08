-- Mail.lua: the mailbox additions: alts for the To box, quick attach, and the expiring mail warning.
local ns = _G.NaowhForever

local S = ns.QoLSettings

local SEND_SLOTS = 12
local DAY = ns.QoLConstants.SECONDS_PER_DAY
local EXPIRY_DAYS = 3
local EXPIRY_WARN = EXPIRY_DAYS * DAY
local WARN_DELAY = 5
local COIN_SIZE = 12
local BUTTON_W, BUTTON_H = 64, 22
local BUTTON_X, BUTTON_Y, BUTTON_GAP = 4, -30, 4
local NO_SUBCLASS = -1
local TRADE_GOODS = Enum.ItemClass.Tradegoods
local CONSUMABLE = Enum.ItemClass.Consumable
local GEAR = { [Enum.ItemClass.Weapon] = true, [Enum.ItemClass.Armor] = true }
local MARKS = "mailMarks"
local SEND_TAB = 2

local TEXT_GOLD = ns.L("Gold on this realm: ")
local TEXT_NO_ALTS = ns.L("Log in on your other characters once and they appear here.")
local TEXT_NO_SURNAME = ns.L("A name without its last name gets it the next time you log in on that character.")
local TEXT_ALT = "%s  |cff808080%d|r  %s"
local TEXT_OTHER_ALT = "%s  |cff808080%s|r"
local TEXT_OTHER_ACCOUNT = ns.L("other account")
local TEXT_ADD = ns.L("Add a character")
local TEXT_ADD_PROMPT = "Name of your character on another account, on this realm and faction:"
local TEXT_ADD_BUTTON = "Add"
local TEXT_FULL = ns.L("%s: %d %s didn't fit, all %d attachment slots are full. Send this one and attach again.")
local TEXT_STACK, TEXT_STACKS = ns.L("stack"), ns.L("stacks")
local TEXT_ALL_GOODS = ns.L("All trade goods")
local TEXT_OTHER_GOODS = ns.L("Other trade goods")
local TEXT_GEAR = ns.L("Unbound gear")
local TEXT_CONSUMABLES = ns.L("Consumables")
local TEXT_ATTACH_TITLE = ns.L("Attach from your bags")
local TEXT_NOTHING = ns.L("No trade goods, consumables or unbound gear in your bags.")
local TEXT_ATTACH_ROW = "%s (%d %s)"
local TEXT_MARKED_ROW = ns.L("Marked for the mail")
local TEXT_MARKED = ns.L(" marked for the mail.")
local TEXT_CLEARED = ns.L(" is no longer marked for the mail.")
local TEXT_BOUND = ns.L(" is soulbound, so it can't be mailed.")
local TEXT_EXPIRED = ns.L("may have expired")
local TEXT_UNDER_DAY = ns.L("less than a day")
local TEXT_DAYS = "d"
local TEXT_EXPIRING = ns.L(": mail expiring soon on ")
local TEXT_KEEP = ns.L(". Open the mailbox on those characters to keep it.")
local TEXT_ALTS = ns.L("Alts")
local TEXT_ALTS_TIP = ns.L("Your Characters")
local TEXT_ALTS_HELP = ns.L("Pick one of your characters on this realm and faction to fill the To box. Shows each "
    .. "one's level and gold.")
local TEXT_ATTACH = ns.L("Attach")
local TEXT_ATTACH_TIP = ns.L("Quick Attach")
local TEXT_ATTACH_HELP = ns.L("Attach every trade good, one type of trade good, your consumables or your unbound gear "
    .. "from your bags, up to the 12 attachment slots.")

local altsButton, attachButton
local qBag, qSlot, qItem = {}, {}, {}
local qHead, qCount = 1, 0
local pendingSlot, pendingItem, pendingBag, pendingBagSlot
local clicking = false
local onDone
local counts, labels, order = {}, {}, {}
local events = CreateFrame("Frame")

local Marker = {}
ns.MailMarker = Marker

local function Tag() return ns.Color("accent", "Naowh Mail") end

local function On(key)
    return S.Get("enabled") and S.Get(key)
end

function Marker.On()
    return On("mailMarker") and not ns.GamepadStandDown()
end

function Marker.HasMark(id)
    local marks = ns.Shared.CharacterData(MARKS)
    return marks ~= nil and marks[id] == true
end

function Marker.IsMarked(id)
    return Marker.On() and Marker.HasMark(id)
end

function Marker.Mark(id, link, bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info and info.isBound then
        ns.Print(link .. TEXT_BOUND)
        return false
    end
    ns.ScrapMarker.Unscrap(id)
    if ns.BankMarker.HasMark(id) then ns.BankMarker.Clear(id) end
    ns.Shared.CharacterData(MARKS, true)[id] = true
    ns.Print(link .. TEXT_MARKED)
    ns.ScrapMarker.Refresh()
    return true
end

function Marker.Clear(id, link)
    local marks = ns.Shared.CharacterData(MARKS)
    if marks then marks[id] = nil end
    if link then ns.Print(link .. TEXT_CLEARED) end
    ns.ScrapMarker.Refresh()
end

local function Coins(copper)
    return C_CurrencyInfo.GetCoinTextureString(copper, COIN_SIZE)
end

local function Stacks(n)
    return n == 1 and TEXT_STACK or TEXT_STACKS
end

local function MailTo(name)
    SendMailNameEditBox:SetText(name)
    SendMailSubjectEditBox:SetFocus()
end

local function AddAlt(name)
    local realm, lower = ns.AltRealm(), name:lower()
    for known in pairs(realm) do
        if known:lower() == lower then return MailTo(known) end
    end
    if lower ~= ns.AltName():lower() and lower ~= UnitName("player"):lower() then
        realm[name] = { other = true, full = true }
    end
    MailTo(name)
end

local function AskAlt()
    ns.PromptText(TEXT_ADD_PROMPT, SendMailNameEditBox:GetText(), nil, AddAlt, TEXT_ADD_BUTTON)
end

local function OpenAltsMenu(owner)
    local list = ns.AltList()
    local total = GetMoney()
    for _, alt in ipairs(list) do total = total + alt.money end
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle(TEXT_GOLD .. Coins(total))
        if #list == 0 then root:CreateTitle(TEXT_NO_ALTS, WHITE_FONT_COLOR) end
        local firstOnly = false
        for _, alt in ipairs(list) do
            local text
            if alt.other then
                text = TEXT_OTHER_ALT:format(alt.name, TEXT_OTHER_ACCOUNT)
            else
                text = TEXT_ALT:format(ns.ClassColoredName(alt.name, alt.class), alt.level, Coins(alt.money))
            end
            root:CreateButton(text, function() MailTo(alt.name) end)
            if not alt.full then firstOnly = true end
        end
        if firstOnly then root:CreateTitle(TEXT_NO_SURNAME, GRAY_FONT_COLOR) end
        root:CreateDivider()
        root:CreateButton(TEXT_ADD, AskAlt)
    end)
end

local function FreeSlot()
    for i = 1, SEND_SLOTS do
        if not HasSendMailItem(i) then return i end
    end
end

local function StopAttaching()
    qHead, qCount = 1, 0
    pendingSlot, pendingItem, pendingBag, pendingBagSlot = nil, nil, nil, nil
    clicking = false
    onDone = nil
    events:UnregisterEvent("MAIL_SEND_INFO_UPDATE")
    events:UnregisterEvent("MAIL_SEND_SUCCESS")
end

local function Mailable(bag, slot, marked)
    local itemID = C_Container.GetContainerItemID(bag, slot)
    if not itemID then return end
    local _, _, subType, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if marked then
        if not Marker.HasMark(itemID) then return end
    elseif classID ~= TRADE_GOODS and classID ~= CONSUMABLE and not GEAR[classID] then
        return
    end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or info.isBound or info.isLocked or info.itemID ~= itemID then return end
    if not marked and GEAR[classID] and (info.quality or 0) < Enum.ItemQuality.Uncommon then return end
    return itemID, classID, subClassID or NO_SUBCLASS, subType
end

local function Matches(key, classID, subClassID)
    if key == "marked" then return true end
    if key == "gear" then return GEAR[classID] end
    if key == "consumables" then return classID == CONSUMABLE end
    return classID == TRADE_GOODS and (key == "all" or key == subClassID)
end

local function Landed()
    if not HasSendMailItem(pendingSlot) then return false end
    local _, itemID = GetSendMailItem(pendingSlot)
    return itemID == pendingItem
end

local function StillPending()
    if Landed() then
        pendingSlot = nil
        return false
    end
    local info = C_Container.GetContainerItemInfo(pendingBag, pendingBagSlot)
    if not GetCursorInfo() and not (info and info.isLocked) then StopAttaching() end
    return true
end

local function ReportFull()
    local left = qCount - qHead + 1
    ns.Print(TEXT_FULL:format(Tag(), left, Stacks(left), SEND_SLOTS))
    StopAttaching()
end

local function OnCursor(itemID)
    local kind, cursorID = GetCursorInfo()
    return kind == "item" and cursorID == itemID, kind
end

local function AttachOne(slot, bag, bagSlot, itemID)
    local info = C_Container.GetContainerItemInfo(bag, bagSlot)
    if not (info and info.itemID == itemID and not info.isLocked and not info.isBound) then return true end
    C_Container.PickupContainerItem(bag, bagSlot)
    local held, kind = OnCursor(itemID)
    if not held then
        if kind then ClearCursor() end
        StopAttaching()
        return false
    end
    pendingSlot, pendingItem, pendingBag, pendingBagSlot = slot, itemID, bag, bagSlot
    clicking = true
    ClickSendMailItemButton(slot)
    clicking = false
    if OnCursor(itemID) then
        ClearCursor()
        StopAttaching()
        return false
    end
    return true
end

local function AttachNext()
    if clicking then return end
    while true do
        if pendingSlot and StillPending() then return end
        if qHead > qCount or GetCursorInfo() then
            local done = qHead > qCount and not GetCursorInfo() and onDone
            StopAttaching()
            if done then done() end
            return
        end
        local slot = FreeSlot()
        if not slot then
            ReportFull()
            return
        end
        local bag, bagSlot, itemID = qBag[qHead], qSlot[qHead], qItem[qHead]
        qHead = qHead + 1
        if not AttachOne(slot, bag, bagSlot, itemID) then return end
    end
end

local function Attach(key)
    StopAttaching()
    local n = 0
    for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local itemID, classID, subClassID = Mailable(bag, slot, key == "marked")
            if itemID and Matches(key, classID, subClassID) then
                n = n + 1
                qBag[n], qSlot[n], qItem[n] = bag, slot, itemID
            end
        end
    end
    if n == 0 then return end
    qHead, qCount = 1, n
    events:RegisterEvent("MAIL_SEND_INFO_UPDATE")
    events:RegisterEvent("MAIL_SEND_SUCCESS")
    AttachNext()
end

function ns.MailAttach(bags, slots, items, n, done)
    StopAttaching()
    for i = 1, n do qBag[i], qSlot[i], qItem[i] = bags[i], slots[i], items[i] end
    qHead, qCount, onDone = 1, n, done
    events:RegisterEvent("MAIL_SEND_INFO_UPDATE")
    events:RegisterEvent("MAIL_SEND_SUCCESS")
    AttachNext()
end

local function Tally(key, label)
    if not counts[key] then
        counts[key] = 0
        labels[key] = label
        order[#order + 1] = key
    end
    counts[key] = counts[key] + 1
end

local function Count()
    wipe(counts)
    wipe(labels)
    wipe(order)
    for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local itemID, classID, subClassID, subType = Mailable(bag, slot)
            if itemID then
                if classID == TRADE_GOODS then
                    Tally("all", TEXT_ALL_GOODS)
                    Tally(subClassID, subType or TEXT_OTHER_GOODS)
                elseif classID == CONSUMABLE then
                    Tally("consumables", TEXT_CONSUMABLES)
                else
                    Tally("gear", TEXT_GEAR)
                end
            end
            if Marker.On() and Mailable(bag, slot, true) then Tally("marked", TEXT_MARKED_ROW) end
        end
    end
end

local function OpenAttachMenu(owner)
    Count()
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle(TEXT_ATTACH_TITLE)
        if #order == 0 then
            root:CreateTitle(TEXT_NOTHING, WHITE_FONT_COLOR)
            return
        end
        for _, key in ipairs(order) do
            local n = counts[key]
            root:CreateButton(TEXT_ATTACH_ROW:format(labels[key], n, Stacks(n)), function()
                Attach(key)
            end)
        end
    end)
end

local function TimeLeft(left)
    if left <= 0 then return TEXT_EXPIRED end
    if left < DAY then return TEXT_UNDER_DAY end
    return math.floor(left / DAY) .. TEXT_DAYS
end

local function WarnExpiring()
    local now, soon = time(), {}
    for _, realm in pairs(ns.AccountSettings().alts or {}) do
        for name, c in pairs(realm) do
            if c.mailExpires and (c.mailCount or 0) > 0 and c.mailExpires - now < EXPIRY_WARN then
                soon[#soon + 1] = ns.ClassColoredName(name, c.class) .. " (" .. TimeLeft(c.mailExpires - now) .. ")"
            end
        end
    end
    if #soon > 0 then
        ns.Print(Tag() .. TEXT_EXPIRING .. table.concat(soon, ", ") .. TEXT_KEEP)
    end
end

local function OnAltsClick()
    OpenAltsMenu(altsButton)
end

local function OnAttachClick()
    OpenAttachMenu(attachButton)
end

-- A real tab click passes the tab; Reply and reopening the mailbox on the Send tab show it without one.
local function OnTabClick(tab, tabID)
    if tab and tabID == SEND_TAB and Marker.On() then Attach("marked") end
end

local function Build()
    if altsButton or ns.GamepadStandDown() or not (SendMailFrame and MailFrame) then return end
    altsButton = ns.Button(SendMailFrame, TEXT_ALTS, BUTTON_W, BUTTON_H, OnAltsClick)
    altsButton:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", BUTTON_X, BUTTON_Y)
    ns.Tooltip(altsButton, TEXT_ALTS_TIP, TEXT_ALTS_HELP)
    attachButton = ns.Button(SendMailFrame, TEXT_ATTACH, BUTTON_W, BUTTON_H, OnAttachClick)
    ns.Tooltip(attachButton, TEXT_ATTACH_TIP, TEXT_ATTACH_HELP)
    hooksecurefunc("MailFrameTab_OnClick", OnTabClick)
end

local function Place()
    if not altsButton then return end
    altsButton:SetShown(On("mailAlts"))
    attachButton:ClearAllPoints()
    if altsButton:IsShown() then
        attachButton:SetPoint("TOPLEFT", altsButton, "BOTTOMLEFT", 0, -BUTTON_GAP)
    else
        attachButton:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", BUTTON_X, BUTTON_Y)
    end
    attachButton:SetShown(On("mailQuickAttach"))
end

local function OnEvent(_, event, isLogin)
    if event == "MAIL_SEND_INFO_UPDATE" then
        AttachNext()
    elseif event == "MAIL_SHOW" then
        Build()
        Place()
    elseif event == "MAIL_CLOSED" or event == "MAIL_SEND_SUCCESS" then
        StopAttaching()
    elseif event == "PLAYER_ENTERING_WORLD" then
        events:UnregisterEvent("PLAYER_ENTERING_WORLD")
        if isLogin then C_Timer.After(WARN_DELAY, WarnExpiring) end
    end
end

local function Apply()
    if On("mailAlts") or On("mailQuickAttach") or On("mailMarker") then
        Build()
        events:RegisterEvent("MAIL_SHOW")
        events:RegisterEvent("MAIL_CLOSED")
    else
        StopAttaching()
        events:UnregisterEvent("MAIL_SHOW")
        events:UnregisterEvent("MAIL_CLOSED")
    end
    Place()
end

local function OnLogin()
    Apply()
    if On("mailExpiry") then events:RegisterEvent("PLAYER_ENTERING_WORLD") end
end

local function OpenGroupRules()
    ns.OpenMailGroupRules(UIParent)
end

local function ForgetCharacter()
    ns.OpenForgetAltMenu(UIParent)
end

events:SetScript("OnEvent", OnEvent)

hooksecurefunc(S, "Set", function(key)
    if key == "enabled" or key == "mailAlts" or key == "mailQuickAttach" or key == "mailMarker" then Apply() end
end)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", OnLogin)

ns.Shared.Settings.Page("QoL/Loot & Items", S):Card({
    id = "mailAlts", name = "Mail & Alts", order = 40, into = "lootTrade",
    rows = {
        { key = "altCounts", label = "Alt Item Counts", toggle = true,
          help = "Item tooltips show how many your characters on this realm and faction hold in "
              .. "their bags, bank and mailbox. Each character is counted once you log in on it, "
              .. "and its bank once you open it." },
        { key = "mailAlts", label = "Alts Button on Mail", toggle = true,
          needs = ns.GamepadFree, why = ns.GamepadWhy,
          help = "An Alts button beside the mailbox's Send tab lists your characters on this realm "
              .. "and faction with their level and gold. Pick one to fill the To box." },
        { key = "mailQuickAttach", label = "Quick Attach", toggle = true,
          needs = ns.GamepadFree, why = ns.GamepadWhy,
          help = "An Attach button beside the mailbox's Send tab: attach every trade good, one type "
              .. "of trade good, your consumables or your unbound gear in one click." },
        { key = "mailMarker", label = "Mark Items for the Mail", toggle = true,
          needs = ns.GamepadFree, why = ns.GamepadWhy,
          help = "The Junk Marker's modifier-click on a bag item also cycles through Mail, after Junk and Bank. "
              .. "Items marked for the mail are attached when you open the mailbox's Send tab. Marks are kept "
              .. "for this character until you clear them." },
        { key = "mailGroups", label = "Mail by Group", toggle = true,
          needs = ns.GamepadFree, why = ns.GamepadWhy,
          help = "A Send Groups button beside the mailbox's Send tab mails your Market item groups to your alts." },
        { label = "Group Rules", button = OpenGroupRules, buttonText = "Rules", needs = "mailGroups",
          help = "Pick which alt each item group goes to and how many of each item to keep." },
        { key = "mailExpiry", label = "Mail Expiry Warning", toggle = true,
          help = "At login, names any of your characters with mail that expires within three days. "
              .. "It knows each character's mail from the last time it opened a mailbox." },
        { label = "Forget a Character", button = ForgetCharacter, buttonText = "Forget",
          help = "Removes a deleted or transferred character from the counts and the Alts list." },
    },
})
