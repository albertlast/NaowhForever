-- MailGroups.lua: Mail by Group: which alt each Market item group goes to, and the Send Groups button at the mailbox that mails one letter a press.
local ns = _G.NaowhForever

local S = ns.QoLSettings
local St = ns.Shared.Style

local BUTTON_W, BUTTON_H = 64, 22
local BUTTON_X, BUTTON_Y, BUTTON_GAP = 4, -30, 4
local SUMMARY_GAP = 4
local KEEP_LETTERS = 6
local RIGHT = "RightButton"
local NOT_SENT = ""

local TEXT_GROUPS = ns.L("Send Groups")
local TEXT_TIP = ns.L("Mail by Group")
local TEXT_HELP = ns.L("Sends the next letter of your group rules; right-click to set the rules.")
local TEXT_NEXT = ns.L("Next: %s, %d %s. Letters left: %d")
local TEXT_NOTHING = ns.L("Nothing in your bags to mail by group.")
local TEXT_NO_GROUPS = ns.L("Make item groups in The Market first.")
local TEXT_NO_ALTS = ns.L("Log in on your other characters once and they appear here.")
local TEXT_EMPTY_SLOTS = ns.L("Empty the attachment slots first, then press Send Groups again.")
local TEXT_RULES = ns.L("Group Rules")
local TEXT_RULE = "%s: %s"
local TEXT_RULE_KEEP = ns.L("%s: %s, keep %d")
local TEXT_NOT_SENT = ns.L("not mailed")
local TEXT_SEND_TO = ns.L("Send to")
local TEXT_DONT_SEND = ns.L("Don't mail this group")
local TEXT_KEEP = ns.L("Keep %d of each item")
local TEXT_KEEP_PROMPT = "How many of each item in this group to keep on the character mailing it:"
local TEXT_STACK, TEXT_STACKS = ns.L("stack"), ns.L("stacks")

local button, summary, events
local qBag, qSlot, qItem, qTo, qGroup = {}, {}, {}, {}, {}
local qCount = 0
local lBag, lSlot, lItem = {}, {}, {}
local kept, perTo = {}, {}
local target, subject, open, listening

local function On()
    return S.Get("enabled") and S.Get("mailGroups")
end

local function Groups()
    return ns.Market and ns.Market.Groups
end

local function Rules()
    local account = ns.AccountSettings()
    local _, key = ns.AltRealm()
    account.mailGroups = account.mailGroups or {}
    account.mailGroups[key] = account.mailGroups[key] or {}
    return account.mailGroups[key]
end

local function Stacks(n)
    return n == 1 and TEXT_STACK or TEXT_STACKS
end

local function Queue(bag, slot, itemID, rule, group)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or info.isBound or info.isLocked then return end
    local have = kept[itemID] or 0
    if have < (rule.keep or 0) then
        kept[itemID] = have + info.stackCount
        return
    end
    qCount = qCount + 1
    qBag[qCount], qSlot[qCount], qItem[qCount], qTo[qCount], qGroup[qCount] = bag, slot, itemID, rule.to, group
end

local function Scan()
    qCount = 0
    wipe(kept)
    local groups = Groups()
    if not groups then return end
    local rules, me = Rules(), ns.AltName():lower()
    for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            local group = itemID and groups.Of(itemID)
            local rule = group and rules[group]
            if rule and rule.to and rule.to:lower() ~= me then Queue(bag, slot, itemID, rule, group) end
        end
    end
end

local function Next()
    wipe(perTo)
    local first
    for i = 1, qCount do
        local to = qTo[i]
        perTo[to] = (perTo[to] or 0) + 1
        if not first or to < first then first = to end
    end
    if not first then return end
    local letters = 0
    for _, n in pairs(perTo) do letters = letters + math.ceil(n / ATTACHMENTS_MAX_SEND) end
    return first, math.min(perTo[first], ATTACHMENTS_MAX_SEND), letters
end

local function Refresh()
    if not summary then return end
    if not Groups() then return summary:SetText(TEXT_NO_GROUPS) end
    Scan()
    local to, n, letters = Next()
    if not to then return summary:SetText(TEXT_NOTHING) end
    summary:SetText(TEXT_NEXT:format(to, n, Stacks(n), letters))
end

local function SendLetter()
    if not target then return end
    SetSendMailCOD(0)
    SetSendMailMoney(0)
    SendMail(target, subject, "")
end

local function Send()
    if C_Mail.IsCommandPending() then return end
    for i = 1, ATTACHMENTS_MAX_SEND do
        if HasSendMailItem(i) then return ns.Print(TEXT_EMPTY_SLOTS) end
    end
    Scan()
    local to, n = Next()
    if not to then return Refresh() end
    local k = 0
    for i = 1, qCount do
        if k < n and qTo[i] == to then
            k = k + 1
            lBag[k], lSlot[k], lItem[k] = qBag[i], qSlot[i], qItem[i]
            if k == 1 then subject = qGroup[i] end
        end
    end
    target = to
    ns.MailAttach(lBag, lSlot, lItem, k, SendLetter)
end

local function RuleText(group, rule)
    if not (rule and rule.to) then return TEXT_RULE:format(group, TEXT_NOT_SENT) end
    if (rule.keep or 0) > 0 then return TEXT_RULE_KEEP:format(group, rule.to, rule.keep) end
    return TEXT_RULE:format(group, rule.to)
end

local function FillRule(desc, group, rules, alts)
    local function IsTo(name)
        local rule = rules[group]
        return (rule and rule.to or NOT_SENT) == name
    end
    local function SetTo(name)
        local rule = rules[group] or {}
        rule.to = name ~= NOT_SENT and name or nil
        rules[group] = (rule.to or rule.keep) and rule or nil
        Refresh()
    end
    local function SetKeep(text)
        local n = tonumber(text)
        if not n or n < 0 then return end
        local rule = rules[group] or {}
        rule.keep = n >= 1 and math.floor(n) or nil
        rules[group] = (rule.to or rule.keep) and rule or nil
        Refresh()
    end
    local function AskKeep()
        local rule = rules[group]
        ns.PromptText(TEXT_KEEP_PROMPT, tostring(rule and rule.keep or 0), KEEP_LETTERS, SetKeep)
    end
    desc:CreateTitle(TEXT_SEND_TO)
    for _, alt in ipairs(alts) do
        desc:CreateRadio(ns.ClassColoredName(alt.name, alt.class), IsTo, SetTo, alt.name)
    end
    desc:CreateRadio(TEXT_DONT_SEND, IsTo, SetTo, NOT_SENT)
    desc:CreateDivider()
    local rule = rules[group]
    desc:CreateButton(TEXT_KEEP:format(rule and rule.keep or 0), AskKeep)
end

function ns.OpenMailGroupRules(owner)
    local groups = Groups()
    local names = groups and groups.List() or {}
    local alts, rules = ns.AltList(), Rules()
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle(TEXT_RULES)
        if #names == 0 then
            root:CreateTitle(TEXT_NO_GROUPS, WHITE_FONT_COLOR)
            return
        end
        if #alts == 0 then root:CreateTitle(TEXT_NO_ALTS, WHITE_FONT_COLOR) end
        for _, group in ipairs(names) do
            FillRule(root:CreateButton(RuleText(group, rules[group])), group, rules, alts)
        end
    end)
end

local function OnClick(self, mouse)
    if mouse == RIGHT then return ns.OpenMailGroupRules(self) end
    Send()
end

local function Build()
    if button or ns.GamepadStandDown() or not (SendMailFrame and MailFrame) then return end
    button = ns.Button(SendMailFrame, TEXT_GROUPS, BUTTON_W, BUTTON_H)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", OnClick)
    ns.Tooltip(button, TEXT_TIP, TEXT_HELP)
    summary = ns.Font(button, St.SMALL_SIZE, "OUTLINE")
    summary:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -SUMMARY_GAP)
end

local function Place()
    if not button then return end
    local above = (S.Get("mailAlts") and 1 or 0) + (S.Get("mailQuickAttach") and 1 or 0)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", BUTTON_X, BUTTON_Y - above * (BUTTON_H + BUTTON_GAP))
    button:SetShown(On())
end

local function OnGroupsChanged()
    if open then Refresh() end
end

local function OnEvent(_, event)
    if event == "MAIL_SHOW" then
        open = true
        Build()
        Place()
        events:RegisterEvent("BAG_UPDATE_DELAYED")
        events:RegisterEvent("MAIL_SEND_SUCCESS")
        events:RegisterEvent("MAIL_FAILED")
        Refresh()
    elseif event == "MAIL_CLOSED" then
        target, open = nil, nil
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
        events:UnregisterEvent("MAIL_SEND_SUCCESS")
        events:UnregisterEvent("MAIL_FAILED")
    else
        Refresh()
    end
end

local function Apply()
    if On() then
        if not events then
            events = CreateFrame("Frame")
            events:SetScript("OnEvent", OnEvent)
        end
        if not listening and Groups() then
            listening = true
            Groups().OnChange(OnGroupsChanged)
        end
        events:RegisterEvent("MAIL_SHOW")
        events:RegisterEvent("MAIL_CLOSED")
        if MailFrame and MailFrame:IsShown() then OnEvent(nil, "MAIL_SHOW") end
    elseif events then
        target, open = nil, nil
        events:UnregisterAllEvents()
    end
    Place()
end

hooksecurefunc(S, "Set", function(key)
    if key == "enabled" or key == "mailGroups" or key == "mailAlts" or key == "mailQuickAttach" then Apply() end
end)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)
