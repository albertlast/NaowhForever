-- Run with Lua 5.1 from the repository root: Guild Crafters. Your recipes shared over the guild
-- addon channel in paced, versioned parts, a guildmate's list kept per guild once every part is in,
-- answers to an ask, throttles and combat, pruning members who left, and the tooltip line.
local Load = dofile("Tools/regression/load_files.lua")

local checks = 0
local function Check(label, value) assert(value, label); checks = checks + 1 end

local ME, BOB, EVE = "Player-11-000A", "Player-11-000B", "Player-11-000E"
local ALCHEMY, HEALING, MANA, RECIPE_MANA = 171, 118, 2455, 3393
local PREFIX = "NaowhCraft"

local s = { now = 0, timers = {}, sent = {}, prefixes = {}, learned = { [2330] = true }, inGuild = true,
    combat = false, roster = {}, result = 0, events = {}, posts = {} }

local recipes = {
    { spell = 2330, item = HEALING, skill = 1 },
    { spell = 2331, item = MANA, skill = 25, recipe = RECIPE_MANA },
}
for i = 1, 120 do recipes[#recipes + 1] = { spell = 1300000 + i, item = 200000 + i, skill = 100 } end

local account = {}
local db = { enabled = true, guildCrafters = false }
local listeners = {}
local S = {
    Get = function(k) return db[k] end,
    Set = function(k, v)
        db[k] = v
        for _, fn in ipairs(listeners) do fn(k, v) end
    end,
    OnChange = function(fn) listeners[#listeners + 1] = fn end,
}
local applied = {}
local ns = {
    RecipeData = { [ALCHEMY] = { skillSpell = 2259, recipes = recipes } },
    RecipeFinder = { Learned = function(spell) return s.learned[spell] == true end },
    AccountSettings = function() return account end,
    RealmName = function() return "Forever" end,
    OnApply = function(fn) applied[#applied + 1] = fn end,
    SenderIs = function(sender, channel, guid)
        if channel == "WHISPER" and s.friends[sender] == guid then return true end
        return (channel == "GUILD" or channel == "WHISPER") and s.senders[sender] == guid
    end,
    L = function(text) return text end,
    THEME = { muted = { r = 0.5, g = 0.5, b = 0.5 }, accent = { r = 0, g = 0.57, b = 0.93 }, fg = { r = 1, g = 1, b = 1 } },
    Shared = { Parts = {}, View = {} },
}
s.senders = { Bob = BOB, ["Eve-Forever"] = EVE }
s.friends = {}
ns.Professions = {
    Settings = S,
    State = {},
    C = { SKILL_LINE_INDEX = 7 },
    On = function() return db.enabled end,
    Style = {},
    Text = { Hex = function() return "|cff808080" end },
    TitleButtons = { Add = function() end },
    Window = { Render = function() end },
    Book = { Render = function() end },
}

local function NewFrame()
    local f = { registered = {} }
    function f:SetScript(_, fn) self.onEvent = fn end
    function f:RegisterEvent(e) self.registered[e] = true end
    function f:UnregisterAllEvents() self.registered = {} end
    s.events[#s.events + 1] = f
    return f
end

local env = setmetatable({
    NaowhForever = ns,
    Enum = {
        SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8, AddOnMessageLockdown = 11 },
        TooltipDataType = { Item = 0 },
    },
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    issecretvalue = function() return false end,
    UnitGUID = function() return ME end,
    IsInGuild = function() return s.inGuild end,
    GetGuildInfo = function() return s.inGuild and "Naowh" or nil end,
    GetProfessions = function() return 1 end,
    GetProfessionInfo = function() return "Alchemy", nil, 100, 150, nil, nil, ALCHEMY end,
    GetNumGuildMembers = function() return #s.roster end,
    GetGuildRosterInfo = function(i)
        local m = s.roster[i]
        return m.name, nil, nil, nil, nil, nil, nil, nil, m.online, nil, m.class, nil, nil, nil, nil, nil, m.guid
    end,
    GetTime = function() return s.now end,
    time = function() return 1700000000 + s.now end,
    InCombatLockdown = function() return s.combat end,
    CreateFrame = NewFrame,
    C_GuildInfo = { GuildRoster = function() s.rosterAsked = true end },
    C_ChatInfo = {
        RegisterAddonMessagePrefix = function(p) s.prefixes[#s.prefixes + 1] = p end,
        InChatMessagingLockdown = function() return false end,
        SendAddonMessage = function(p, text, channel, target)
            local result = s.result
            if result == 0 then s.sent[#s.sent + 1] = { prefix = p, text = text, channel = channel, target = target } end
            s.result = 0
            return result
        end,
    },
    C_Timer = { After = function(delay, fn) s.timers[#s.timers + 1] = { at = s.now + delay, fn = fn } end },
    C_ClassColor = { GetClassColor = function() return { WrapTextInColorCode = function(_, t) return t end } end },
    TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) s.posts[#s.posts + 1] = fn end },
    hooksecurefunc = function() end,
}, { __index = _G })
env._G = env

Load({ "NaowhForever_Professions/GuildCrafters.lua", "NaowhForever_Professions/UI/GuildCrafters.lua" }, env)
local GC = ns.Professions.GuildCrafters

local function Run(seconds)
    for _ = 1, seconds * 10 do
        s.now = s.now + 0.1
        local due = {}
        for i = #s.timers, 1, -1 do
            if s.timers[i].at <= s.now + 1e-9 then due[#due + 1] = table.remove(s.timers, i) end
        end
        for i = #due, 1, -1 do due[i].fn() end
    end
end

local function Fire(event, ...)
    local f = s.events[1]
    if f.registered[event] then f.onEvent(f, event, ...) end
end

local function Message(text, channel, sender)
    Fire("CHAT_MSG_ADDON", PREFIX, text, channel, sender)
end

local function Tooltip(item)
    local lines = {}
    local tip = { IsForbidden = function() return false end, AddLine = function(_, text) lines[#lines + 1] = text end }
    for _, fn in ipairs(s.posts) do fn(tip, { id = item }) end
    return table.concat(lines, "|")
end

local function Decode(sent)
    local ids, total = {}, nil
    for _, m in ipairs(sent) do
        local _, _, n, of, body = m.text:match("^1 L (%S+) (%w+) (%d+) (%d+) ([%w,]*)$")
        if n then
            total = tonumber(of)
            for id in body:gmatch("[^,]+") do ids[#ids + 1] = tonumber(id, 36) end
        end
    end
    return ids, total
end

for _, fn in ipairs(applied) do fn() end
Run(20)
Check("off: no prefix, no events, nothing sent", #s.prefixes == 0 and #s.events == 0 and #s.sent == 0)
Check("off: no tooltip hook", #s.posts == 0)

for i = 3, #recipes do s.learned[recipes[i].spell] = true end
S.Set("guildCrafters", true)
Check("on: the prefix is registered once and the roster asked for", #s.prefixes == 1 and s.rosterAsked)
Check("on: the tooltip hook is installed", #s.posts == 1)
Run(9)
Check("nothing is said before the login settles", #s.sent == 0)
Run(2)
Check("then one message a second, not a burst", #s.sent == 1)
Run(30)
local ids, total = Decode(s.sent)
Check("your list goes to the guild in several parts", total and total > 1)
local longest = 0
for _, m in ipairs(s.sent) do longest = math.max(longest, #m.text) end
Check("every part fits a message", longest <= 250)
Check("every known recipe is in it, and only those", #ids == 121 and ids[1] == 2330)
Check("all on the guild channel", s.sent[1].channel == "GUILD" and s.sent[#s.sent].channel == "GUILD")
Check("followed by an ask", s.sent[#s.sent].text == "1 ? " .. ME)

local MANA_ID = "1sr"
Message("1 L " .. BOB .. " abc 2 2 " .. MANA_ID, "GUILD", "Bob")
Check("half a list is not kept", GC.ForItem(MANA, {})[1] == nil)
Message("1 L " .. BOB .. " abc 1 2 1sq", "GUILD", "Bob")
local crafters = GC.ForItem(MANA, {})
Check("once every part is in, the guildmate is kept", crafters[1] == BOB and #crafters == 1)
Check("a recipe item names who knows it", GC.ForItem(RECIPE_MANA, {})[1] == BOB)
Check("kept per guild", account.profGuildCrafters["Naowh-Forever"][BOB].name == "Bob")
Check("the tooltip says who", Tooltip(MANA) == "Guild crafters: Bob")
Check("and nothing for an item nobody makes", Tooltip(999) == "")

Message("1 L " .. EVE .. " x1 1 1 1sr", "GUILD", "Mallory")
Check("a sender whose name and GUID do not match is ignored", account.profGuildCrafters["Naowh-Forever"][EVE] == nil)
Message("1 L " .. EVE .. " x1 1 61 1sr", "GUILD", "Eve-Forever")
Check("a list of too many parts is ignored", account.profGuildCrafters["Naowh-Forever"][EVE] == nil)
Message("1 L " .. EVE .. " x1 1 1 1sr,zzzzzzz", "GUILD", "Eve-Forever")
Check("an ID too long drops the whole list", account.profGuildCrafters["Naowh-Forever"][EVE] == nil)
Message("2 L " .. EVE .. " x1 1 1 1sr", "GUILD", "Eve-Forever")
Check("another version is ignored", account.profGuildCrafters["Naowh-Forever"][EVE] == nil)
Message("1 L " .. EVE .. " x1 1 1 1sr", "GUILD", "Eve-Forever")
Check("a realm-named sender is kept under the short name",
    account.profGuildCrafters["Naowh-Forever"][EVE].name == "Eve")
Check("two crafters, by name", Tooltip(MANA) == "Guild crafters: Bob, Eve")

local FRED, CAT = "Player-11-000F", "Player-11-000C"
s.friends.Fred = FRED
Message("1 L " .. FRED .. " f1 1 1 1sr", "WHISPER", "Fred")
Check("a friend outside the guild cannot whisper a list into it",
    account.profGuildCrafters["Naowh-Forever"][FRED] == nil)
s.senders.Cat = CAT
Message("1 L " .. CAT .. " c1 1 1 1sq", "WHISPER", "Cat")
Check("a guildmate's whispered answer is kept", account.profGuildCrafters["Naowh-Forever"][CAT].name == "Cat")

local DAN = "Player-11-000D"
s.senders.Dan = DAN
Message("1 L " .. DAN .. " d1 1 2 1sq", "GUILD", "Dan")
local fillers = {}
for i = 1, 60 do
    fillers[i] = ("Player-11-1%03X"):format(i)
    s.senders["F" .. i] = fillers[i]
    Message("1 L " .. fillers[i] .. " f1 1 2 1sq", "GUILD", "F" .. i)
end
Message("1 L " .. DAN .. " d1 2 2 1sr", "GUILD", "Dan")
Check("past 60 half-received lists, the oldest is dropped", account.profGuildCrafters["Naowh-Forever"][DAN] == nil)
Message("1 L " .. fillers[2] .. " f1 2 2 1sr", "GUILD", "F2")
Check("and only the oldest: the rest still complete",
    account.profGuildCrafters["Naowh-Forever"][fillers[2]] ~= nil)

s.sent = {}
Message("1 ? " .. BOB, "GUILD", "Bob")
Run(5)
Check("an ask is answered by whisper to the asker", #s.sent > 0 and s.sent[1].channel == "WHISPER"
    and s.sent[1].target == "Bob")
Run(30)
local answered = #s.sent
Message("1 ? " .. BOB, "GUILD", "Bob")
Run(10)
Check("a second ask within a minute gets nothing more", #s.sent == answered)
Message("1 ? " .. ME, "GUILD", "Me")
Run(10)
Check("your own ask echoed back is not answered", #s.sent == answered)

s.sent = {}
s.learned[2331] = true
Fire("NEW_RECIPE_LEARNED", 2331)
Fire("NEW_RECIPE_LEARNED", 2331)
s.result = 3
Run(7)
Check("a learned recipe is sent again after a pause, a throttled part retried", #s.sent == 1)
s.combat = true
Run(3)
Check("nothing is sent in combat", #s.sent == 1)
s.combat = false
Fire("PLAYER_REGEN_ENABLED")
Run(30)
ids = Decode(s.sent)
Check("after combat the rest goes, with the new recipe", #ids == 122)
s.sent = {}
Fire("NEW_RECIPE_LEARNED", 2331)
Run(10)
Check("an unchanged list is not sent again", #s.sent == 0)

Fire("GUILD_ROSTER_UPDATE")
Run(6)
Check("an empty roster prunes nobody", account.profGuildCrafters["Naowh-Forever"][BOB] ~= nil)
s.roster = { { name = "Bob", guid = BOB, online = false, class = "MAGE" },
    { name = "Me", guid = ME, online = true, class = "PRIEST" } }
Fire("GUILD_ROSTER_UPDATE")
Run(6)
Check("a member who left the guild is forgotten", account.profGuildCrafters["Naowh-Forever"][EVE] == nil)
Check("one still in it is kept, with their class", account.profGuildCrafters["Naowh-Forever"][BOB].class == "MAGE")
Check("an offline crafter is greyed", Tooltip(MANA) == "Guild crafters: |cff808080Bob|r")

s.sent = {}
S.Set("guildCrafters", false)
Run(30)
Check("off again: events dropped, nothing more sent", next(s.events[1].registered) == nil and #s.sent == 0)
Check("and no tooltip line", Tooltip(MANA) == "")
Check("the guild's lists stay saved", account.profGuildCrafters["Naowh-Forever"][BOB] ~= nil)

print(("test-profession-guild-crafters: %d checks passed"):format(checks))
