-- Run with Lua 5.1 from the repository root: with the Professions window closed, the events that
-- fire while levelling (skill-ups, leaving combat, trade skill updates) do no work. The events that
-- open it still queue an update, and leaving combat still finishes a book undock that waited for it.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local f = assert(io.open("NaowhForever_Professions/UI/Takeover.lua", "rb"))
local source = f:read("*a"):gsub("\r\n", "\n")
f:close()
local function Slice(a, b)
    local first = assert(source:find(a, 1, true), a)
    local last = assert(source:find(b, first, true), b)
    return source:sub(first, last - 1)
end

local chunk = Slice("local QUIET = ", "local EVENTS = ")
    .. "local win, hooked, bookDocked, bookPending\n"
    .. Slice("local function OnEvent(", "local function OnTsmCrafting()")
    .. "return OnEvent, function(w, h, p) win, hooked, bookPending = w, h, p end"

local queued, docked = 0, {}
local function Frame(shown)
    local frame = { shown = shown }
    function frame:IsShown() return self.shown end
    return frame
end
local env = {
    ns = { ProfBagChanges = 0 },
    waiting = {},
    W = {},
    Drag = {},
    PROFESSIONS_ADDON = "Blizzard_Professions",
    events = { UnregisterEvent = function() end },
    ProfessionsFrame = Frame(false),
    HookBlizzard = function() end,
    DockBook = function(on) docked[#docked + 1] = on end,
    Queue = function() queued = queued + 1 end,
    Soon = function() queued = queued + 1 end,
}
local fn = assert(loadstring(chunk))
setfenv(fn, setmetatable(env, { __index = _G }))
local OnEvent, Set = fn()

Set(Frame(false), true)
for _, event in ipairs({ "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED", "TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_CLOSE", "NEW_RECIPE_LEARNED", "BAG_UPDATE_DELAYED" }) do
    OnEvent(nil, event)
end
check("closed: skill-ups, leaving combat and list updates queue nothing", queued == 0)
check("but a reread is still marked for the next open", env.W.stale and env.W.listChanged)
check("and bag changes are still counted", env.ns.ProfBagChanges == 1)

OnEvent(nil, "TRADE_SKILL_SHOW")
check("the event that opens it queues an update", queued == 1)
OnEvent(nil, "APPLY")
check("so does applying the settings", queued == 2)
OnEvent(nil, "ADDON_LOADED", "Blizzard_Professions")
check("and Blizzard's window loading", queued == 3)

Set(Frame(false), true, false)
OnEvent(nil, "PLAYER_REGEN_ENABLED")
check("closed in combat: the book undock still runs when combat ends", docked[1] == false and queued == 3)

env.ProfessionsFrame.shown = true
OnEvent(nil, "SKILL_LINES_CHANGED")
check("Blizzard's window open: a skill-up queues an update", queued == 4)
env.ProfessionsFrame.shown = false
Set(Frame(true), true)
OnEvent(nil, "PLAYER_REGEN_ENABLED")
check("our window still up (transparent after a combat close): leaving combat queues the hide", queued == 5)

print(checks .. " profession closed event checks passed")
