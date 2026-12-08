-- Loads TaskList.lua against a stubbed client and checks the Task List: nothing listened to or built while it
-- is off, ready cooldowns from Characters (shared timers as one row), mail from the alts roster, the optional
-- Shopping List, what each row opens, hidden when empty unless pinned, never in combat, and the timer to the
-- next cooldown. Also that Characters and the mail roster record while it is on.
-- Run from the repo root: lua Tools/regression/test-task-list.lua
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local function Read(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a"):gsub("\r\n", "\n"); f:close()
    return s
end

local values = { enabled = true, taskList = false, taskListShopping = false, taskListPin = false, taskListScale = 1,
    taskListLock = false }
local S = {}
function S.Get(key) return values[key] end
function S.Set(key, value) values[key] = value end

local function Hook(owner, name, after)
    local before = owner[name]
    owner[name] = function(...)
        before(...)
        after(...)
    end
end

local clock = 1000000
local frames, nextFrame, newTimers = {}, {}, {}
local panel, card
local opened = {}

local function Panel(title, opts)
    panel = { title = title, opts = opts, shown = false, rows = {} }
    function panel:SetScale() end
    function panel:Place() end
    function panel:Paint() end
    function panel:Show() self.shown = true end
    function panel:Hide() self.shown = false end
    function panel:SetRows(entries)
        self.rows = {}
        for i, e in ipairs(entries) do self.rows[i] = { text = e.text, sub = e.sub, click = e.click, tip = e.tip,
            detail = e.detail } end
        return #entries
    end
    function panel:Fit() return false end
    function panel:SetTrackerWidth() end
    panel.mover = { SetShown = function() end }
    return panel
end

local characters = {}
local account = { alts = {} }
local shoppingCount, shoppingListeners = 0, {}
local ns = {
    QoLSettings = S,
    L = function(text) return text end,
    THEME = { muted = { r = 0.5, g = 0.5, b = 0.5 } },
    UI = { AttachMover = function() return { SetShown = function() end } end },
    Shared = {
        Parts = { TrackerPanel = Panel },
        Style = { TRACKER_W = 320, SCALE_RANGE = {}, PERCENT_SCALE = 0.01 },
        Settings = { Page = function() return { Card = function(_, c) card = c end } end },
    },
    Characters = { List = function() return characters end },
    AccountSettings = function() return account end,
    RealmName = function() return "Home" end,
    AltName = function() return "Me" end,
    ClassColoredName = function(name) return name end,
    OpenCharacters = function() opened.characters = (opened.characters or 0) + 1 end,
    OpenFind = function(text)
        opened.find = (opened.find or 0) + 1
        opened.findText = text
    end,
    OpenShoppingList = function() opened.shopping = (opened.shopping or 0) + 1 end,
    Apply = function() end,
    ShowUnlockMode = function() end,
    HideUnlockMode = function() end,
}
function ns.OnApply(fn) Hook(ns, "Apply", fn) end
function ns.AltRealm()
    account.alts["Home-Alliance"] = account.alts["Home-Alliance"] or {}
    return account.alts["Home-Alliance"]
end

local professionsOn, shoppingOn = true, true
ns.Professions = {
    On = function() return professionsOn end,
    Settings = { Get = function(key) return key == "shoppingList" and shoppingOn end },
    Shopping = {
        OnChange = function(fn) shoppingListeners[#shoppingListeners + 1] = fn end,
        Materials = function()
            local list = {}
            for i = 1, shoppingCount do list[i] = { item = i } end
            return list, {}, {}, {}
        end,
    },
}

local combat = false
local env = setmetatable({
    NaowhForever = ns,
    CreateFrame = function()
        local f = { events = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:UnregisterAllEvents() self.events = {} end
        function f:SetScript(_, fn) self.onEvent = fn end
        frames[#frames + 1] = f
        return f
    end,
    hooksecurefunc = Hook,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    time = function() return clock end,
    InCombatLockdown = function() return combat end,
    UnitClass = function() return "Mage", "MAGE" end,
    C_Timer = {
        After = function(_, fn) nextFrame[#nextFrame + 1] = fn end,
        NewTimer = function(seconds, fn)
            local t = { seconds = seconds, fn = fn }
            function t:Cancel() self.cancelled = true end
            newTimers[#newTimers + 1] = t
            return t
        end,
    },
}, { __index = _G })
env._G = env
local fn = assert(loadstring(Read("NaowhForever_QoL/Loot/TaskList.lua"), "TaskList"))
setfenv(fn, env)
fn()

local boot, events = frames[1], nil
local function Flush()
    while #nextFrame > 0 do table.remove(nextFrame, 1)() end
end
local function Set(key, value)
    S.Set(key, value)
    Flush()
end
local function Fire(event) events.onEvent(events, event) end
local function Texts()
    local out = {}
    for i, row in ipairs(panel and panel.rows or {}) do out[i] = row.text .. "|" .. (row.sub or "") end
    return table.concat(out, ";")
end
local function LiveTimer()
    local t = newTimers[#newTimers]
    return t and not t.cancelled and t or nil
end

check("the card lives on Loot & Items with its switch", card.id == "taskList" and card.switch == "taskList"
    and #card.rows == 4)
boot.onEvent(boot, "PLAYER_LOGIN")
check("off, nothing is listened to and nothing is built", #frames == 1 and panel == nil)
ns.TaskListRefresh()
check("and a data change asks for nothing", #nextFrame == 0)

Set("taskList", true)
events = frames[2]
local listened = 0
for _ in pairs(events.events) do listened = listened + 1 end
check("on, it listens to combat only", events.events.PLAYER_REGEN_DISABLED and events.events.PLAYER_REGEN_ENABLED
    and listened == 2)
check("with nothing waiting and no pin, no window is built", panel == nil)
check("it follows the Shopping List's changes", #shoppingListeners == 1)

characters[1] = { name = "Alch", class = "PRIEST", realm = "Home", cooldowns = {
    [11479] = { name = "Transmute: Iron to Gold", ready = clock - 50, read = clock - 3600 },
    [17187] = { name = "Transmute: Arcanite", ready = clock - 50, read = clock - 3600 },
    [17559] = { name = "Transmute: Air to Fire", ready = clock - 50, read = clock - 3600 },
    [18560] = { name = "Mooncloth", ready = clock - 10, read = clock - 3600 },
} }
characters[2] = { name = "Far", class = "MAGE", realm = "Away", cooldowns = {
    [18560] = { name = "Mooncloth", ready = clock + 600, read = clock - 3600 },
} }
ns.TaskListRefresh()
Flush()
check("ready cooldowns are listed, shared timers as one row with the first name and how many more",
    Texts() == "Mooncloth ready|Alch;Transmute: Air to Fire and 2 more ready|Alch")
check("the shared row's tooltip names every recipe",
    panel.rows[2].detail == "Transmute: Air to Fire\nTransmute: Arcanite\nTransmute: Iron to Gold")
check("one timer runs to the next cooldown due", LiveTimer() and LiveTimer().seconds == 600)
panel.rows[1].click()
check("a cooldown row opens the Characters window", opened.characters == 1)

characters[3] = { name = "Idle", class = "DRUID", realm = "Home", cooldowns = {
    [17187] = { name = "Transmute: Arcanite", ready = clock - 900, read = clock - 900 },
    [18560] = { name = "Mooncloth", ready = clock - 900, read = clock - 900 },
    [11479] = { name = "Transmute: Iron to Gold", ready = clock - 900 },
} }
ns.TaskListRefresh()
Flush()
check("cooldowns already ready when read, or saved before the read time was kept, are a row each",
    Texts():find("Mooncloth ready|Idle;Transmute: Arcanite ready|Idle;Transmute: Iron to Gold ready|Idle", 1, true)
    and not Texts():find("more ready|Idle", 1, true))
characters[3] = nil

account.alts["Home-Alliance"] = { Me = { class = "MAGE", mailCount = 5, mailWaiting = 3 },
    Empty = { mailCount = 0, mailWaiting = 0 }, Read = { mailCount = 4, mailWaiting = 0 } }
account.alts["Away-Horde"] = { Other = { class = "ROGUE", mailCount = 1, mailWaiting = 1 } }
ns.TaskListRefresh()
Flush()
check("mail waiting is listed per character, another realm's with its realm", Texts():find("3 in the mailbox|Me", 1, true)
    and Texts():find("1 in the mailbox|Other-Away", 1, true) and not Texts():find("Empty", 1, true))
check("letters already read with nothing attached are not waiting", not Texts():find("|Read", 1, true))
for _, row in ipairs(panel.rows) do
    if row.sub == "Me" then row.click() end
end
check("your own mail opens Find searching for mailboxes", opened.find == 1 and opened.findText == "Mailbox")

shoppingCount = 4
ns.TaskListRefresh()
Flush()
check("the Shopping List is left out until its row is on", not Texts():find("to buy", 1, true))
Set("taskListShopping", true)
check("on, it lists how many items are still needed", Texts():find("Shopping List: 4 to buy|Me", 1, true))
shoppingOn = false
shoppingListeners[1]()
Flush()
check("and nothing with the Professions Shopping List off", not Texts():find("to buy", 1, true))
shoppingOn = true

clock = clock + 600
LiveTimer().fn()
Flush()
check("the timer lists the cooldown that came due", Texts():find("Mooncloth ready|Far-Away", 1, true))
check("with no cooldown left to wait for, no timer runs", LiveTimer() == nil)

Fire("PLAYER_REGEN_DISABLED")
check("the window hides in combat", not panel.shown)
ns.TaskListRefresh()
Flush()
check("and stays hidden through data changes in combat", not panel.shown)
Fire("PLAYER_REGEN_ENABLED")
check("and comes back after", panel.shown)

characters[1].cooldowns, characters[2].cooldowns = {}, {}
account.alts = {}
shoppingCount = 0
ns.TaskListRefresh()
Flush()
check("with nothing waiting it hides", not panel.shown)
Set("taskListPin", true)
check("unless Show When Empty is on, with a note", panel.shown and Texts() == "Nothing waiting on your characters.|"
    and panel.rows[1].click == nil)

panel.opts.onClose()
ns.TaskListRefresh()
Flush()
check("closed, it stays closed", not panel.shown)
Set("taskList", false)
Set("taskList", true)
check("until it is switched on again", panel.shown)
Set("taskList", false)
check("off, it hides and stops listening", not panel.shown and next(events.events) == nil)

local characterSource = Read("NaowhForever_QoL/Loot/Characters.lua")
check("Characters records while the Task List is on",
    characterSource:find('S.Get("characters") or S.Get("taskList")', 1, true) ~= nil)
local altsSource = Read("NaowhForever_QoL/Loot/Alts.lua")
check("the mail roster records while the Task List is on", altsSource:find('or S.Get("taskList")', 1, true) ~= nil
    and altsSource:find("taskList = true", 1, true) ~= nil)

print("test-task-list: " .. checks .. " checks passed")
