-- Run with Lua 5.1 from the repository root: Quick Attach on the Send Mail tab attaches every stack
-- of the clicked category and nothing else, up to the 12 attachment slots. A tester's "Cloth" click
-- attached two stacks and stopped: MAIL_SEND_INFO_UPDATE is a synchronous, unique event on
-- Forever, so it fires inside ClickSendMailItemButton and not again for an attach made from its
-- own handler. The mail here works the same way, or lands each attachment later (async).
local path = arg and arg[1] or "NaowhForever_QoL/Loot/Mail.lua"

local CLOTH, METAL, OTHER = 5, 7, 11
local ITEMS = {
    [2592] = { 7, CLOTH, "Cloth" }, [2589] = { 7, CLOTH, "Cloth" }, [4306] = { 7, CLOTH, "Cloth" },
    [5498] = { 7, OTHER, "Other" }, [5500] = { 7, OTHER, "Other" },
    [2770] = { 7, METAL, "Metal & Stone" }, [2835] = { 7, METAL, "Metal & Stone" },
    [6060] = { 4, 2, "Leather" }, [6061] = { 4, 2, "Leather" },
    [7005] = { 2, 0, "One-Handed Axes" },
    [13446] = { 0, 1, "Potion" }, [8079] = { 0, 5, "Food & Drink" },
}

local bags = { [0] = {}, [1] = {} }
local function Put(bag, slot, itemID, extra)
    local info = bags[bag][slot] or {}
    bags[bag][slot] = info
    info.itemID, info.isLocked, info.isBound, info.quality = itemID, false, false, 1
    if extra then
        info.isBound, info.quality = extra.isBound or false, extra.quality or 1
    end
    return info
end

local mail, mode, lastAttached = {}, "sync", 0
local cursorItem, cursorBag, cursorSlot
local landSlot, landItem
local swaps, printed = 0, {}
local frames, dispatching, buttons, menu = {}, {}, {}, {}
local settings = { enabled = true, mailQuickAttach = true }
local marks, refreshed, hooks = {}, 0, {}

local function Fire(event, ...)
    if dispatching[event] then return end
    dispatching[event] = true
    for _, f in ipairs(frames) do
        if f.events[event] and f.handler then f.handler(f, event, ...) end
    end
    dispatching[event] = false
end

local function Reset()
    for b = 0, 1 do for s in pairs(bags[b]) do bags[b][s] = nil end end
    for i = 1, 12 do mail[i] = nil end
    Put(0, 1, 2592); Put(0, 2, 5498); Put(0, 3, 2589); Put(0, 4, 2770)
    Put(0, 5, 4306); Put(0, 6, 5500); Put(0, 7, 2835)
    Put(0, 8, 6060, { isBound = true, quality = 2 }); Put(0, 9, 6061, { quality = 2 })
    Put(1, 2, 2592)
    for k in pairs(marks) do marks[k] = nil end
    Put(1, 5, 7005)
    settings.mailMarker = nil
    Put(1, 1, 13446); Put(1, 3, 8079, { isBound = true }); Put(1, 4, 13446)
    cursorItem, cursorBag, cursorSlot, landSlot, landItem = nil, nil, nil, nil, nil
    swaps, lastAttached, mode = 0, 0, "sync"
    for k in pairs(printed) do printed[k] = nil end
    for k in pairs(dispatching) do dispatching[k] = nil end
end

local function Land()
    local slot, item = landSlot, landItem
    landSlot, landItem = nil, nil
    mail[slot] = item
    Fire("MAIL_SEND_INFO_UPDATE")
end

local env = {}
local function NS() return env.NaowhForever end
local function Frame()
    local f = { events = {}, shown = true }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetScript(_, fn) self.handler = fn end
    function f:SetPoint() end
    function f:ClearAllPoints() end
    function f:SetShown(on) self.shown = on end
    function f:IsShown() return self.shown end
    function f:HookScript(script, fn) self[script] = fn end
    return f
end

local root = {}
function root:CreateTitle(text) menu[#menu + 1] = { title = text } end
function root:CreateButton(text, fn) menu[#menu + 1] = { text = text, fn = fn } end
function root:CreateDivider() menu[#menu + 1] = { divider = true } end

local alts, toBox, realm, prompt = {}, {}, {}, {}

local function Load()
    for k in pairs(frames) do frames[k] = nil end
    local ns = { GamepadStandDown = function() return false end, L = dofile("Tools/regression/locale_stub.lua").L, Upper = string.upper, Lower = string.lower,
        QoLSettings = { Get = function(key) return settings[key] end, Set = function() end },
        QoLConstants = dofile("Tools/regression/qol_constants.lua"),
        Color = function(_, text) return text end,
        Print = function(msg) printed[#printed + 1] = msg end,
        Button = function(_, text, _, _, onClick)
            local b = Frame()
            buttons[text] = onClick
            return b
        end,
        Tooltip = function() end,
        Apply = function() end,
        Shared = { Settings = { Page = function() return { Card = function() end } end },
            CharacterData = function(key, create) assert(key == "mailMarks"); return (create or next(marks)) and marks or nil end },
        ScrapMarker = { Unscrap = function() end, Refresh = function() refreshed = refreshed + 1 end },
        BankMarker = { HasMark = function() return false end },
        AltList = function() return alts end,
        AltRealm = function() return realm end,
        AltName = function() return "You Surname" end,
        PromptText = function(_, text, _, onAccept) prompt.text, prompt.accept = text, onAccept end,
        ClassColoredName = function(name) return name end,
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
    env.hooksecurefunc = function(name, fn) if type(name) == "string" then hooks[name] = fn end end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.BACKPACK_CONTAINER, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0, 1
    env.WHITE_FONT_COLOR, env.GRAY_FONT_COLOR = {}, {}
    env.GetMoney = function() return 0 end
    env.UnitName = function() return "You" end
    env.C_CurrencyInfo = { GetCoinTextureString = function(copper) return tostring(copper) end }
    env.SendMailNameEditBox = {
        SetText = function(_, text) toBox.text = text end,
        GetText = function() return toBox.text or "" end,
    }
    env.SendMailSubjectEditBox = { SetFocus = function() end }
    env.SendMailFrame, env.MailFrame = Frame(), Frame()
    env.C_Item = { GetItemInfoInstant = function(itemID)
        local d = ITEMS[itemID]
        return itemID, "Trade Goods", d[3], "", 0, d[1], d[2]
    end }
    env.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 9 or 5 end,
        GetContainerItemID = function(bag, slot)
            local info = bags[bag][slot]
            return info and info.itemID or nil
        end,
        GetContainerItemInfo = function(bag, slot) return bags[bag][slot] end,
        PickupContainerItem = function(bag, slot)
            local info = bags[bag][slot]
            if cursorItem then swaps = swaps + 1 return end
            if not info or info.isLocked then return end
            info.isLocked = true
            cursorItem, cursorBag, cursorSlot = info.itemID, bag, slot
        end,
    }
    env.GetCursorInfo = function()
        if cursorItem then return "item", cursorItem, "link" end
    end
    env.ClearCursor = function()
        if cursorBag then bags[cursorBag][cursorSlot].isLocked = false end
        cursorItem, cursorBag, cursorSlot = nil, nil, nil
    end
    env.HasSendMailItem = function(i) return mail[i] ~= nil end
    env.GetSendMailItem = function(i) return "item", mail[i], 0, 1, 1 end
    env.ClickSendMailItemButton = function(i)
        if not cursorItem then return end
        if mail[i] or landSlot == i then swaps = swaps + 1 return end
        local item = cursorItem
        cursorItem, cursorBag, cursorSlot = nil, nil, nil
        lastAttached = item
        if mode == "sync" then
            mail[i] = item
            Fire("MAIL_SEND_INFO_UPDATE")
        else
            landSlot, landItem = i, item
        end
    end
    dofile("Tools/regression/menus.lua")(ns, env)
    function ns.ContextMenu(owner, gen)
        for k in pairs(menu) do menu[k] = nil end
        gen(owner, root)
    end
    local chunk = assert(loadfile(path))
    setfenv(chunk, env)
    chunk()
    frames[2].handler(frames[2], "PLAYER_LOGIN")
end

local function OpenMenu()
    buttons.Attach()
    return menu
end

local function Click(label)
    for _, e in ipairs(OpenMenu()) do
        if e.text and e.text:find(label, 1, true) == 1 then
            e.fn()
            return
        end
    end
    error("no menu entry " .. label)
end

local function Attached()
    local n, cloth = 0, 0
    for i = 1, 12 do
        if mail[i] then
            n = n + 1
            if ITEMS[mail[i]][2] == CLOTH and ITEMS[mail[i]][1] == 7 then cloth = cloth + 1 end
        end
    end
    return n, cloth
end

local count, failed = 0, 0
local function Case(name, fn)
    Reset()
    Load()
    local ok, err = pcall(fn)
    if ok then
        count = count + 1
        print("PASS " .. name)
    else
        failed = failed + 1
        print("FAIL " .. name .. ": " .. tostring(err))
    end
end

Case("menu counts stacks, says so, and leaves out bound and locked items", function()
    local texts = {}
    for _, e in ipairs(OpenMenu()) do if e.text then texts[#texts + 1] = e.text end end
    local all = table.concat(texts, " | ")
    assert(all:find("All trade goods (8 stacks)", 1, true), all)
    assert(all:find("Cloth (4 stacks)", 1, true), all)
    assert(all:find("Other (2 stacks)", 1, true), all)
    assert(all:find("Metal & Stone (2 stacks)", 1, true), all)
    assert(all:find("Unbound gear (1 stack)", 1, true), all)
    assert(all:find("Consumables (2 stacks)", 1, true), all)
end)

Case("Consumables attaches the unbound consumables and nothing else", function()
    Click("Consumables")
    local n = Attached()
    assert(n == 2 and mail[1] == 13446 and mail[2] == 13446, "attached " .. n)
end)

Case("synchronous event: a Cloth click attaches all 4 cloth stacks and nothing else", function()
    Click("Cloth")
    local n, cloth = Attached()
    assert(n == 4 and cloth == 4, ("attached %d, cloth %d"):format(n, cloth))
    assert(swaps == 0 and not cursorItem, "no swaps, cursor left empty")
end)

Case("after attaching, the menu shows only what is left", function()
    Click("Cloth")
    local texts = {}
    for _, e in ipairs(OpenMenu()) do if e.text then texts[#texts + 1] = e.text end end
    local all = table.concat(texts, " | ")
    assert(not all:find("Cloth", 1, true), all)
    assert(all:find("All trade goods (4 stacks)", 1, true), all)
end)

Case("async landing: one stack at a time, the next once the last has landed", function()
    mode = "async"
    Click("Cloth")
    for _ = 1, 4 do
        assert(landSlot, "an attachment is on its way")
        Land()
    end
    assert(not landSlot, "nothing more after the last cloth stack")
    local n, cloth = Attached()
    assert(n == 4 and cloth == 4, ("attached %d, cloth %d"):format(n, cloth))
    assert(swaps == 0, "never clicked a busy slot")
end)

Case("bags that change while waiting: a non-cloth item moved into a queued slot is skipped", function()
    mode = "async"
    Click("Cloth")
    Put(0, 3, 5498)
    while landSlot do Land() end
    local n, cloth = Attached()
    assert(n == 3 and cloth == 3, ("attached %d, cloth %d"):format(n, cloth))
end)

Case("12 slots: stops when full and says how many did not fit", function()
    for i = 1, 10 do mail[i] = 2770 end
    Click("All trade goods")
    local n = Attached()
    assert(n == 12, "filled to 12, got " .. n)
    assert(#printed == 1 and printed[1]:find("6 stacks didn't fit", 1, true), printed[1] or "no message")
end)

Case("closing the mailbox cancels the queue", function()
    mode = "async"
    Click("Cloth")
    Fire("MAIL_CLOSED")
    Land()
    assert(not landSlot and (Attached()) == 1, "only the stack already on its way")
end)

Case("sending the mail cancels the queue", function()
    mode = "async"
    Click("Cloth")
    Fire("MAIL_SEND_SUCCESS")
    Land()
    assert(not landSlot and (Attached()) == 1, "only the stack already on its way")
end)

Case("an item the player picks up meanwhile is left on the cursor", function()
    mode = "async"
    Click("Cloth")
    bags[0][9].isLocked = true
    cursorItem, cursorBag, cursorSlot = 6061, 0, 9
    Land()
    assert(cursorItem == 6061 and (Attached()) == 1 and not landSlot, "stopped, cursor untouched")
end)

Case("no garbage per attach step", function()
    mode = "async"
    Click("Cloth")
    while landSlot do Land() end
    Reset()
    mode = "async"
    Click("Cloth")
    collectgarbage("stop")
    local before = collectgarbage("count")
    Land()
    Land()
    local after = collectgarbage("count")
    collectgarbage("restart")
    assert(landSlot and lastAttached ~= 0, "still attaching")
    assert(after - before <= 0, ("%.3f KB per two steps"):format(after - before))
end)

local function Row(find)
    for _, row in ipairs(menu) do
        local text = row.title or row.text
        if text and text:find(find, 1, true) then return row end
    end
end

Case("the Alts menu fills the whole name, and says when one still lacks its last name", function()
    alts[1] = { name = "Kre Stonehand", class = "WARRIOR", level = 30, money = 0, full = true }
    alts[2] = nil
    buttons.Alts()
    assert(not Row("last name"), "no hint while every name is whole")
    menu[2].fn()
    assert(toBox.text == "Kre Stonehand", "the To box gets " .. tostring(toBox.text))
    alts[2] = { name = "Kreyn", class = "MAGE", level = 8, money = 0, full = true }
    buttons.Alts()
    assert(not Row("last name"), "a name saved since the fix has no hint, surname or not")
    alts[2].full = nil
    buttons.Alts()
    assert(Row("last name"), "a first name alone gets the hint")
end)

Case("a character on another account can be added to the Alts menu", function()
    for k in pairs(alts) do alts[k] = nil end
    buttons.Alts()
    assert(Row("Log in on your other"), "an empty list still says how characters appear")
    toBox.text = "Bank Alt"
    Row("Add a character").fn()
    assert(prompt.text == "Bank Alt", "the prompt starts with the To box's name")
    toBox.text = nil
    prompt.accept("Bank Alt")
    assert(realm["Bank Alt"] and realm["Bank Alt"].other and realm["Bank Alt"].full, "saved as another account's")
    assert(toBox.text == "Bank Alt", "the To box gets the added name")
    realm["Bank Alt"].class = "MAGE"
    prompt.accept("Bank Alt")
    assert(realm["Bank Alt"].class == "MAGE", "adding a known name keeps what is saved for it")
    prompt.accept("bank alt")
    assert(not realm["bank alt"] and toBox.text == "Bank Alt", "a known name typed in another case is not added twice")
    prompt.accept("You Surname")
    assert(not realm["You Surname"], "the character you are on is not added")
    prompt.accept("you")
    assert(not realm.you, "nor by its first name alone")
    alts[1] = { name = "Bank Alt", level = 0, money = 0, full = true, other = true }
    buttons.Alts()
    assert(Row("Bank Alt  |cff808080other account|r"), "an added name shows as another account's")
end)

local function TabClick(tab, tabID) hooks.MailFrameTab_OnClick(tab, tabID) end

Case("Mail marks: marked stacks of any kind attach when the Send tab is clicked", function()
    settings.mailMarker = true
    NS().MailMarker.Mark(6060, "[Leather]", 0, 8)
    assert(not marks[6060] and printed[1] == "[Leather] is soulbound, so it can't be mailed.", "a bound item is refused")
    NS().MailMarker.Mark(7005, "[Hatchet]", 1, 5)
    assert(marks[7005] and printed[2] == "[Hatchet] marked for the mail.", "marked and said so")
    assert(NS().MailMarker.IsMarked(7005) and not NS().MailMarker.IsMarked(2592), "only the marked item")
    OpenMenu()
    assert(Row("Marked for the mail (1 stack)"), "the Attach menu offers the marked stacks")
    TabClick({}, 1)
    assert((Attached()) == 0, "the Inbox tab attaches nothing")
    TabClick({}, 2)
    local n = Attached()
    assert(n == 1 and mail[1] == 7005, "the marked white axe, which Attach never offers, and nothing else: " .. n)
    NS().MailMarker.Clear(7005, "[Hatchet]")
    assert(not marks[7005] and printed[3] == "[Hatchet] is no longer marked for the mail.", "cleared")
end)

Case("Mail marks do nothing while the option is off", function()
    marks[2592] = true
    TabClick({}, 2)
    assert((Attached()) == 0, "nothing attached")
    assert(not NS().MailMarker.IsMarked(2592), "an off option marks nothing")
end)

Case("Mail marks: the Send tab shown without a click attaches nothing", function()
    settings.mailMarker = true
    marks[7005] = true
    assert(not env.SendMailFrame.OnShow, "nothing hooks the Send frame's OnShow")
    TabClick(nil, 1)
    assert((Attached()) == 0, "the mailbox reopening (on the Send tab, then switched to Inbox) attaches nothing")
    TabClick(nil, 2)
    assert((Attached()) == 0, "Reply opening the Send tab attaches nothing")
end)

collectgarbage("restart")
if failed > 0 then error(failed .. " mail attach regressions failed") end
print(count .. " mail attach regressions passed")
