-- Run with Lua 5.1 from the repository root: Mail by Group, the Send Groups button at the mailbox. A press fills one
-- letter for the first recipient from the bags by the group rules and sends it: whole stacks, at most the
-- attachment limit, never bound items, never to the character you are on, at least Keep of each item left
-- behind, no gold and no C.O.D.
local MAIL_PATH = "NaowhForever_QoL/Loot/Mail.lua"
local GROUPS_PATH = "NaowhForever_QoL/Loot/MailGroups.lua"
local MARKET_GROUPS_PATH = "NaowhForever_Market/Groups.lua"

local HERB, ORE, CLOTH, POTION = 765, 2770, 2589, 13446
local GROUP_OF = { [HERB] = "Herbs", [ORE] = "Ore", [CLOTH] = "Cloth" }
local ME, REALM = "You Surname", "Realm-Alliance"

local bags = { [0] = {}, [1] = {} }
local mail, mailFrom, sent, printed, menu = {}, {}, {}, {}, {}
local cursorItem, cursorBag, cursorSlot, landSlot, landItem
local mode, pending, cod, money = "sync", false, nil, nil
local frames, buttons, fonts = {}, {}, {}
local settings = {}
local account = {}
local prompt = {}
local groupsOn = true
local alts = {
    { name = "Alt Ann", class = "MAGE", level = 60, money = 0, full = true },
    { name = "Alt Bee", class = "ROGUE", level = 40, money = 0, full = true },
}

local function Put(bag, slot, itemID, count, bound)
    bags[bag][slot] = { itemID = itemID, stackCount = count or 1, isBound = bound or false, isLocked = false, quality = 1 }
end

local function Fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.handler then f.handler(f, event, ...) end
    end
end

local function Reset()
    for b = 0, 1 do for s in pairs(bags[b]) do bags[b][s] = nil end end
    for i = 1, 12 do mail[i], mailFrom[i] = nil, nil end
    for k in pairs(sent) do sent[k] = nil end
    for k in pairs(printed) do printed[k] = nil end
    for k in pairs(account) do account[k] = nil end
    for k in pairs(settings) do settings[k] = nil end
    settings.enabled, settings.mailGroups = true, true
    for slot = 1, 14 do Put(0, slot, HERB, 20) end
    Put(0, 15, HERB, 20, true)
    Put(0, 16, POTION, 5)
    Put(1, 1, ORE, 20); Put(1, 2, ORE, 20); Put(1, 3, ORE, 5)
    Put(1, 4, CLOTH, 20)
    cursorItem, cursorBag, cursorSlot, landSlot, landItem = nil, nil, nil, nil, nil
    mode, pending, cod, money, groupsOn = "sync", false, nil, nil, true
end

local function Frame()
    local f = { events = {}, shown = true, scripts = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() for e in pairs(self.events) do self.events[e] = nil end end
    function f:SetScript(name, fn) self.scripts[name] = fn if name == "OnEvent" then self.handler = fn end end
    function f:SetPoint(...) self.point = { ... } end
    function f:ClearAllPoints() end
    function f:SetShown(on) self.shown = on end
    function f:IsShown() return self.shown end
    function f:RegisterForClicks(...) self.clicks = { ... } end
    return f
end

local function Element(list)
    local e = { list = list }
    function e:CreateTitle(text) list[#list + 1] = { title = text } end
    function e:CreateDivider() list[#list + 1] = { divider = true } end
    function e:CreateButton(text, fn)
        local sub = {}
        list[#list + 1] = { text = text, fn = fn, sub = sub }
        return Element(sub)
    end
    function e:CreateRadio(text, isSelected, setSelected, data)
        list[#list + 1] = { text = text, radio = true, selected = isSelected(data), set = function() setSelected(data) end }
    end
    return e
end

local env = {}
local function Load()
    for k in pairs(frames) do frames[k] = nil end
    local ns = { GamepadStandDown = function() return false end, L = dofile("Tools/regression/locale_stub.lua").L,
        QoLSettings = { Get = function(key) return settings[key] end, Set = function() end },
        QoLConstants = dofile("Tools/regression/qol_constants.lua"),
        Color = function(_, text) return text end,
        Print = function(msg) printed[#printed + 1] = msg end,
        Button = function(_, text)
            local b = Frame()
            buttons[text] = b
            return b
        end,
        Font = function()
            local fs = Frame()
            function fs:SetText(text) self.text = text end
            fonts[#fonts + 1] = fs
            return fs
        end,
        Tooltip = function() end,
        Apply = function() end,
        Shared = { Settings = { Page = function() return { Card = function() end } end }, Style = { SMALL_SIZE = 11 } },
        AccountSettings = function() return account end,
        AltList = function() return alts end,
        AltRealm = function() return {}, REALM end,
        AltName = function() return ME end,
        PromptText = function(_, text, _, onAccept) prompt.text, prompt.accept = text, onAccept end,
        ClassColoredName = function(name) return name end,
        Market = { C = {} },
    }
    function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
    for k in pairs(env) do env[k] = nil end
    setmetatable(env, { __index = _G })
    env._G = env
    env.NaowhForever = ns
    env.Enum = { ItemClass = { Consumable = 0, Tradegoods = 7, Weapon = 2, Armor = 4 }, ItemQuality = { Uncommon = 2 } }
    env.CreateFrame = function()
        local f = Frame()
        frames[#frames + 1] = f
        return f
    end
    env.hooksecurefunc = function() end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.BACKPACK_CONTAINER, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0, 1
    env.ATTACHMENTS_MAX_SEND = 12
    env.WHITE_FONT_COLOR, env.GRAY_FONT_COLOR = {}, {}
    env.UIParent = Frame()
    env.SendMailFrame, env.MailFrame = Frame(), Frame()
    env.MailFrame.shown = false
    env.C_Mail = { IsCommandPending = function() return pending end }
    env.C_Item = { GetItemInfoInstant = function(itemID) return itemID, "", "", "", 0, 7, 0 end }
    env.C_Container = {
        GetContainerNumSlots = function() return 16 end,
        GetContainerItemID = function(bag, slot)
            local info = bags[bag][slot]
            return info and info.itemID or nil
        end,
        GetContainerItemInfo = function(bag, slot) return bags[bag][slot] end,
        PickupContainerItem = function(bag, slot)
            local info = bags[bag][slot]
            if cursorItem or not info or info.isLocked then return end
            info.isLocked = true
            cursorItem, cursorBag, cursorSlot = info.itemID, bag, slot
        end,
    }
    env.GetCursorInfo = function() if cursorItem then return "item", cursorItem, "link" end end
    env.ClearCursor = function()
        if cursorBag then bags[cursorBag][cursorSlot].isLocked = false end
        cursorItem, cursorBag, cursorSlot = nil, nil, nil
    end
    env.HasSendMailItem = function(i) return mail[i] ~= nil end
    env.GetSendMailItem = function(i) return "item", mail[i], 0, 1, 1 end
    env.ClickSendMailItemButton = function(i)
        if not cursorItem or mail[i] or landSlot == i then return end
        local item = cursorItem
        mailFrom[i] = { cursorBag, cursorSlot }
        cursorItem, cursorBag, cursorSlot = nil, nil, nil
        if mode == "sync" then
            mail[i] = item
            Fire("MAIL_SEND_INFO_UPDATE")
        else
            landSlot, landItem = i, item
        end
    end
    env.SetSendMailCOD = function(c) cod = c end
    env.SetSendMailMoney = function(c) money = c end
    env.SendMail = function(to, subject)
        local items = {}
        for i = 1, 12 do
            if mail[i] then
                items[#items + 1] = mail[i]
                bags[mailFrom[i][1]][mailFrom[i][2]] = nil
                mail[i], mailFrom[i] = nil, nil
            end
        end
        sent[#sent + 1] = { to = to, subject = subject, items = items, cod = cod, money = money }
        pending = true
    end
    function ns.ContextMenu(owner, gen)
        for k in pairs(menu) do menu[k] = nil end
        gen(owner, Element(menu))
    end
    for _, path in ipairs({ MARKET_GROUPS_PATH, MAIL_PATH, GROUPS_PATH }) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk()
    end
    for itemID, group in pairs(GROUP_OF) do
        ns.Market.Groups.Create(group)
        ns.Market.Groups.Add(itemID, group)
    end
    if not groupsOn then ns.Market = nil end
    for _, f in ipairs(frames) do
        if f.events.PLAYER_LOGIN then f.handler(f, "PLAYER_LOGIN") end
    end
    return ns
end

local function Land()
    local slot, item = landSlot, landItem
    landSlot, landItem = nil, nil
    mail[slot] = item
    Fire("MAIL_SEND_INFO_UPDATE")
end

local function Delivered()
    pending = false
    Fire("MAIL_SEND_SUCCESS")
    Fire("BAG_UPDATE_DELAYED")
end

local function Open()
    env.MailFrame.shown = true
    Fire("MAIL_SHOW")
end

local function Press(mouse)
    local b = buttons["Send Groups"]
    b.scripts.OnClick(b, mouse or "LeftButton")
end

local function Summary() return fonts[#fonts].text end

local function Rules(ns)
    ns.OpenMailGroupRules(env.UIParent)
    return menu
end

local function Find(list, prefix)
    for _, e in ipairs(list) do
        local text = e.title or e.text
        if text and text:find(prefix, 1, true) == 1 then return e end
    end
end

local function SetRule(ns, group, to, keep)
    local row = Find(Rules(ns), group .. ":")
    assert(row, "no rule row for " .. group)
    Find(row.sub, to).set()
    if keep then
        row = Find(Rules(ns), group .. ":")
        Find(row.sub, "Keep").fn()
        prompt.accept(tostring(keep))
    end
end

local function Count(items, id)
    local n = 0
    for _, v in ipairs(items) do if v == id then n = n + 1 end end
    return n
end

local count, failed = 0, 0
local function Case(name, fn)
    Reset()
    local ns = Load()
    local ok, err = pcall(fn, ns)
    if ok then
        count = count + 1
        print("PASS " .. name)
    else
        failed = failed + 1
        print("FAIL " .. name .. ": " .. tostring(err))
    end
end

local function Standard(ns)
    SetRule(ns, "Herbs", "Alt Bee")
    SetRule(ns, "Ore", "Alt Ann", 20)
    account.mailGroups[REALM].Cloth = { to = ME }
end

Case("off by default: no frame and no event until Mail by Group is on", function()
    settings.mailGroups = false
    Load()
    for _, f in ipairs(frames) do assert(not f.events.MAIL_SHOW, "no mailbox event while off") end
    Open()
    assert(not buttons["Send Groups"], "no Send Groups button while off")
end)

Case("rules are saved account-wide under this realm and faction, and listed in the menu", function(ns)
    Standard(ns)
    local rules = account.mailGroups[REALM]
    assert(rules.Herbs.to == "Alt Bee" and not rules.Herbs.keep, "Herbs to Alt Bee")
    assert(rules.Ore.to == "Alt Ann" and rules.Ore.keep == 20, "Ore to Alt Ann keeping 20")
    local list = Rules(ns)
    assert(Find(list, "Ore: Alt Ann, keep 20"), "the menu shows the keep")
    assert(Find(list, "Herbs: Alt Bee"), "and the recipient")
    local herbs = Find(list, "Herbs:")
    assert(Find(herbs.sub, "Alt Bee").selected and not Find(herbs.sub, "Alt Ann").selected, "the radio follows the rule")
    Find(herbs.sub, "Don't mail").set()
    assert(not rules.Herbs, "Don't mail drops a rule with no keep")
end)

Case("the summary names the next letter and how many are left", function(ns)
    Standard(ns)
    Open()
    assert(buttons["Send Groups"] and buttons["Send Groups"].shown, "the Send Groups button shows")
    local text = Summary()
    assert(text == "Next: Alt Ann, 2 stacks. Letters left: 3", tostring(text))
end)

Case("a press sends one letter: the first recipient's stacks, keeping at least Keep, no gold or C.O.D.", function(ns)
    Standard(ns)
    Open()
    Press()
    assert(#sent == 1, "one letter, got " .. #sent)
    local letter = sent[1]
    assert(letter.to == "Alt Ann" and letter.subject == "Ore", letter.to .. " / " .. tostring(letter.subject))
    assert(#letter.items == 2 and Count(letter.items, ORE) == 2, "two ore stacks, got " .. #letter.items)
    assert(bags[1][1] and bags[1][1].itemID == ORE, "the first 20 ore stay behind")
    assert(letter.cod == 0 and letter.money == 0, "no C.O.D. and no gold")
end)

Case("each press is one letter, at most 12 stacks, never bound, never ungrouped, never to yourself", function(ns)
    Standard(ns)
    Open()
    Press()
    Press()
    assert(#sent == 1, "a second press while the first is pending does nothing")
    Delivered()
    assert(Summary() == "Next: Alt Bee, 12 stacks. Letters left: 2", tostring(Summary()))
    Press()
    Delivered()
    Press()
    Delivered()
    Press()
    assert(#sent == 3, "three letters in all, got " .. #sent)
    assert(sent[2].to == "Alt Bee" and #sent[2].items == 12, "12 herbs first")
    assert(sent[3].to == "Alt Bee" and #sent[3].items == 2, "then the last 2")
    for _, letter in ipairs(sent) do
        assert(letter.to ~= ME, "never to the character you are on")
        assert(Count(letter.items, POTION) == 0 and Count(letter.items, CLOTH) == 0, "nothing ungrouped or ruled to yourself")
    end
    assert(bags[0][15] and bags[0][15].isBound, "the bound herb stays")
    assert(Summary() == "Nothing in your bags to mail by group.", tostring(Summary()))
end)

Case("async landing: the letter is sent only once its last stack has landed", function(ns)
    Standard(ns)
    Open()
    mode = "async"
    Press()
    assert(#sent == 0 and landSlot, "first stack on its way, nothing sent")
    Land()
    assert(#sent == 0 and landSlot, "second stack on its way")
    Land()
    assert(#sent == 1 and #sent[1].items == 2, "sent after the last landing")
end)

Case("closing the mailbox mid-letter sends nothing", function(ns)
    Standard(ns)
    Open()
    mode = "async"
    Press()
    Fire("MAIL_CLOSED")
    env.MailFrame.shown = false
    Land()
    Land()
    assert(#sent == 0, "no letter after the mailbox closed")
end)

Case("attachments already in the letter: says so and attaches nothing", function(ns)
    Standard(ns)
    Open()
    mail[3] = POTION
    Press()
    assert(#sent == 0 and #printed == 1 and printed[1]:find("Empty the attachment slots", 1, true), printed[1] or "no message")
end)

Case("right-click opens the rules", function(ns)
    Standard(ns)
    Open()
    for k in pairs(menu) do menu[k] = nil end
    Press("RightButton")
    assert(Find(menu, "Group Rules"), "the rules menu opens")
    assert(#sent == 0, "and nothing is sent")
end)

Case("a change to the groups redraws the summary while the mailbox is open", function(ns)
    Standard(ns)
    Open()
    ns.Market.Groups.Remove(ORE)
    assert(Summary() == "Next: Alt Bee, 12 stacks. Letters left: 2", tostring(Summary()))
end)

Case("without The Market's groups the rules say so and nothing is sent", function()
    groupsOn = false
    local ns = Load()
    Open()
    assert(Summary() == "Make item groups in The Market first.", tostring(Summary()))
    Press()
    assert(#sent == 0, "nothing sent")
    assert(Find(Rules(ns), "Make item groups"), "the rules menu says so")
end)

if failed > 0 then error(failed .. " mail by group regressions failed") end
print(count .. " mail by group regressions passed")
