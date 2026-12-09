-- Run with Lua 5.1 from the repository root: where the game hides other players' auras
-- (battlegrounds and arenas) the bar remembers the blessings you cast and counts them down. A cast
-- counts once that cast lands, a Greater one for the whole class, a death forgets it, an aura has no end,
-- and elsewhere an unreadable aura stays unknown instead of missing. In combat it counts down what the last
-- refresh read and adds the blessings you cast since.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local now, kind, secret, combat = 1000, "pvp", true, false
local dead = {}
local classOf = { a = "MAGE", b = "MAGE", c = "WARRIOR", me = "PALADIN" }
local roster = {}
for _, unit in ipairs({ "a", "b", "c", "me" }) do
    roster[#roster + 1] = { unit = unit, guid = "G-" .. unit, class = classOf[unit], who = "P" .. unit,
        candidates = { "P" .. unit } }
end
local B = {
    Secret = function(v) return v == "SECRET" end,
    BY_KEY = { kings = { blessing = true }, might = { blessing = true }, devotion = {} },
    FAMILY = { [20217] = "kings", [25898] = "kings", [19740] = "might", [19834] = "might", [465] = "devotion" },
    GREATER = { [25898] = true },
    Roster = function() return roster end,
}
local env = setmetatable({
    NaowhForever = { Blessings = B },
    IsInInstance = function() return true, kind end,
    UnitGUID = function(unit) return "G-" .. unit end,
    UnitIsUnit = function(a, b) return a == b end,
    Ambiguate = function(name) return (name:gsub("%-.*", "")) end,
    UnitIsDeadOrGhost = function(unit) return dead[unit] or false end,
    GetTime = function() return now end,
    InCombatLockdown = function() return combat end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end end,
}, { __index = _G })
env._G = env
local chunk = assert(loadfile("NaowhForever_Combat/Blessings/Memory.lua"))
setfenv(chunk, env)
chunk("NaowhForever", env.NaowhForever)

check("battlegrounds and arenas hide auras", B.HiddenAuras())
kind = "party"
check("a dungeon does not", not B.HiddenAuras())
kind = "pvp"

-- A click's cast is sent in the same frame, before its PostClick; it lands with the same spell.
local function Click(unit, spell)
    B.CastSent(spell, "P" .. unit)
    B.NoteCast(unit, spell)
    return spell
end

check("nothing remembered at first", B.Remembered("a", "kings") == false)
local id = Click("a", 20217)
check("a cast that has not landed is not remembered", B.Remembered("a", "kings") == false)
B.CastDone(19740)
check("another cast landing does not count", B.Remembered("a", "kings") == false)
B.CastDone(id)
local has, left = B.Remembered("a", "kings")
check("a single blessing is remembered for an hour", has and left == 3600)
check("only the one who got it", B.Remembered("b", "kings") == false)
now = now + 600
has, left = B.Remembered("a", "kings")
check("and counts down", has and left == 3000)
now = now + 3000
check("then it runs out", B.Remembered("a", "kings") == false)

now = 1000
B.CastDone(Click("a", 25898))
check("a Greater blessing is remembered for the whole class", B.Remembered("a", "kings") and B.Remembered("b", "kings"))
check("and not for other classes", B.Remembered("c", "kings") == false)
dead.b = true
check("a death forgets it", B.Remembered("b", "kings") == false)
dead.b = false
check("and it stays forgotten", B.Remembered("b", "kings") == false)
B.ForgetIfDead("a")
check("a living player keeps it", B.Remembered("a", "kings") == true)
dead.a = true
B.ForgetIfDead("a")
dead.a = false
check("a death seen on a health update forgets it, though they are back up when asked",
    B.Remembered("a", "kings") == false)

B.CastDone(Click("c", 19740))
check("another blessing is remembered for an hour too", select(2, B.Remembered("c", "might")) == 3600)

B.CastDone(Click("me", 465))
has, left = B.Remembered("me", "devotion")
check("an aura has no end", has and left == nil)
now = now + 100000
check("and is still there", B.Remembered("me", "devotion") == true)

id = Click("a", 20217)
now = now + 6
B.CastDone(id)
check("a cast that lands long after the click is not matched", B.Remembered("a", "kings") == false)

id = Click("a", 20217)
now = now + 0.1
B.NoteCast("b", 20217)
B.CastDone(id)
check("a second click that cast nothing does not take over the first cast",
    B.Remembered("a", "kings") == true and B.Remembered("b", "kings") == false)
B.ForgetCasts()

B.CastSent(20217)
now = now + 1
B.NoteCast("b", 20217)
B.CastDone(20217)
check("a cast sent in an earlier frame is not this click's", B.Remembered("b", "kings") == false)

Click("a", 20217)
kind = "party"
id = Click("b", 20217)
B.CastDone(id)
check("outside a battleground clicks are not noted", not B.Remembered("b", "kings"))
kind = "pvp"
B.CastDone(Click("c", 19740))
id = Click("a", 20217)
B.ForgetCasts()
B.CastDone(id)
check("leaving forgets everything", B.Remembered("a", "kings") == false and B.Remembered("c", "might") == false)
B.CastDone(Click("zzz", 20217))
check("a unit that is not in the group is ignored", B.Remembered("zzz", "kings") == false)

-- Buffs.lua asks the memory only where auras are hidden.
local f = assert(io.open("NaowhForever_Combat/Blessings/Buffs.lua", "rb"))
local source = f:read("*a"):gsub("\r\n", "\n")
f:close()
local first = assert(source:find("local function BuffState(unit, key)", 1, true))
local last = assert(source:find("local function InRange(member, spell)", first, true))
local state = setmetatable({
    B = B, Secret = B.Secret, FAMILY = B.FAMILY, MAX_AURAS = 40, memoAt = nil, memo = {}, scratch = {},
    Found = function(v) if v == true then return true end return true, v - now end,
    Track = function(...) return ... end,
    C_Secrets = { ShouldAurasBeSecret = function() return secret end },
    C_UnitAuras = { GetAuraDataByIndex = function() return nil end },
}, { __index = env })
local fn = assert(loadstring(source:sub(first, last - 1) .. "return BuffState"))
setfenv(fn, state)
local BuffState = fn()
now = 1000
B.CastDone(Click("a", 20217))
check("hidden auras in a battleground: what you cast", select(1, BuffState("a", "kings")) == true)
check("and what you did not is missing", BuffState("b", "kings") == false)
kind = "party"
check("hidden elsewhere: unknown, not missing", BuffState("b", "kings") == nil)
secret = false
check("readable auras are read", BuffState("b", "kings") == false)

-- In combat: what the last refresh read counts down, your own casts are added, and the next read replaces both.
B.ForgetCasts()
kind, now = "party", 1000
B.NoteState("G-a", "kings", true, 1200)
B.NoteState("G-b", "kings", false)
B.NoteState("G-me", "devotion", true, nil)
has, left = B.Remembered("a", "kings")
check("a blessing read before the pull is remembered with its time left", has and left == 1200)
check("one read missing stays missing", B.Remembered("b", "kings") == false)
check("one never read stays unknown", B.Remembered("c", "kings") == nil)
check("an aura read up has no end", B.Remembered("me", "devotion") == true)
now = now + 1200
check("a blessing that runs out mid-fight is missing", B.Remembered("a", "kings") == false)
combat = true
B.CastDone(Click("b", 25898))
has, left = B.Remembered("b", "kings")
check("a Greater blessing cast in combat covers the class", has and left == 3600
    and B.Remembered("a", "kings") == true)
dead.a = true
check("a death in combat loses it", B.Remembered("a", "kings") == false)
dead.a = false
check("and a rez does not bring it back", B.Remembered("a", "kings") == false)
combat = false
B.NoteState("G-b", "kings", false)
check("the next read replaces a cast", B.Remembered("b", "kings") == false)

-- The class button's combat survey counts from that memory alone.
local first2 = assert(source:find("local function CombatSurvey(members)", 1, true))
local last2 = assert(source:find("local function Due(member, key, spell)", first2, true))
local assigned = { ["G-a"] = "kings", ["G-b"] = "kings", ["G-c"] = "kings" }
local players = {}
local survey = setmetatable({
    B = B, EXPIRING = 300, Secret = B.Secret,
    Store = function() return { players = players } end,
    Assigned = function(member) return assigned[member.guid] end,
}, { __index = env })
fn = assert(loadstring(source:sub(first2, last2 - 1) .. "return CombatSurvey"))
setfenv(fn, survey)
local CombatSurvey = fn()
local mages = { { unit = "a", guid = "G-a", targetable = true }, { unit = "b", guid = "G-b", targetable = true },
    { unit = "c", guid = "G-c", targetable = true } }
B.ForgetCasts()
B.NoteState("G-a", "kings", true, 200)
B.NoteState("G-b", "kings", true, 2000)
local s = CombatSurvey(mages)
check("one expiring soon: due, nobody missing, unknown ones left out",
    s.missing == 0 and s.classDue == 1 and s.classMissing == 0 and s.shortest == 200)
now = now + 200
s = CombatSurvey(mages)
check("once it runs out it is missing", s.missing == 1 and s.classMissing == 1 and s.shortest == 0)
players["G-a"] = true
s = CombatSurvey(mages)
check("a player with their own assignment counts only as near", s.classMissing == 0 and s.near == 1 and s.missing == 1)
players["G-a"] = nil
combat = true
B.CastDone(Click("a", 20217))
combat = false
s = CombatSurvey(mages)
check("your cast on them clears it", s.missing == 0 and s.classDue == 0 and s.shortest == 1800)
B.NoteState("G-c", "kings", true, 2000)
dead.c = true
B.ForgetIfDead("c")
s = CombatSurvey(mages)
check("a dead member is left out of the count", s.missing == 0 and s.classDue == 0)
dead.c = false
s = CombatSurvey(mages)
check("rezzed, they need it again", s.missing == 1 and s.classMissing == 1)

-- With spell casts restricted the cast events' payload is secret: the click's cast counts once the next of
-- your casts lands, unless another cast is sent first.
B.ForgetCasts()
combat = true
local function HiddenClick(unit, spell)
    B.CastSent()
    B.NoteCast(unit, spell)
end
HiddenClick("me", 20217)
check("a hidden cast does not count before it lands", B.Remembered("me", "kings") == nil)
check("then lands", B.CastDone() == true)
has, left = B.Remembered("me", "kings")
check("a blessing cast with a secret payload is remembered", has and left == 3600)
check("and is not landed twice", B.CastDone() == nil)
HiddenClick("a", 20217)
B.CastSent()
B.CastDone()
check("a hidden cast that never landed is not credited to the next cast sent", B.Remembered("a", "kings") == nil)
HiddenClick("b", 20217)
B.CastSent(635)
B.CastDone()
check("nor to a readable cast sent after it", B.Remembered("b", "kings") == nil)
HiddenClick("a", 20217)
B.CastDone(20217)
check("a hidden cast that lands readable still counts", B.Remembered("a", "kings") == true)
B.CastSent()
now = now + 1
B.NoteCast("b", 20217)
B.CastDone()
check("a hidden cast sent in an earlier frame is not this click's", B.Remembered("b", "kings") == nil)
HiddenClick("c", 20217)
now = now + 6
B.CastDone()
check("a hidden cast landing long after the click is not matched", B.Remembered("c", "kings") == nil)
combat = false
HiddenClick("c", 20217)
B.CastDone()
check("out of combat outside a battleground it is not noted", B.Remembered("c", "kings") == nil)

-- The send may come after the click's PostClick; a blessing from an action bar or macro counts by its target's name.
B.ForgetCasts()
combat = true
B.NoteCast("a", 20217)
now = now + 0.05
B.CastSent()
check("a send just after the click claims it", B.CastDone() == true and B.Remembered("a", "kings") == true)
B.NoteCast("b", 20217)
now = now + 1
B.CastSent()
B.CastDone()
check("a send long after the click does not", B.Remembered("b", "kings") == nil)
B.NoteCast("c", 19834)
now = now + 0.05
B.CastSent(19740, "Pc")
B.CastDone(19740)
check("another rank of the same blessing counts", B.Remembered("c", "might") == true)
B.CastSent(20217, "Pb-Realm")
B.CastDone(20217)
check("a readable send from an action bar counts for the player it names", B.Remembered("b", "kings") == true)
B.CastSent(19740, "Pnobody")
check("one naming nobody in the group does not", B.CastDone(19740) == nil)
B.CastSent()
check("and a secret one from an action bar is not seen", B.CastDone() == nil)
B.ForgetCasts()
B.CastSent(20217, "Pa")
B.NoteCast("a", 20217)
now = now + 0.1
B.NoteCast("b", 19740)
check("a click rejected on the global cooldown does not take over the cast in flight",
    B.CastDone(20217) == true and B.Remembered("a", "kings") == true and B.Remembered("b", "might") == nil)
B.NoteCast("c", 20217)
now = now + 0.5
B.CastSent()
check("nor is it claimed by a send after the spell queue window", B.CastDone() == nil
    and B.Remembered("c", "kings") == nil)
B.ForgetCasts()
B.CastSent()
B.NoteCast("a", 20217)
check("the press's cast lands", B.CastDone() == true)
now = now + 0.1
B.NoteCast("a", 20217)
now = now + 0.1
B.CastSent()
check("the release that follows leaves no click for the next send to claim", B.CastDone() == nil)
B.ForgetCasts()
B.NoteCast("a", 20217)
now = now + 0.05
B.CastSent(20217, "Pb")
B.CastDone(20217)
check("a readable send's target decides who a claimed click blessed",
    B.Remembered("b", "kings") == true and B.Remembered("a", "kings") == nil)
roster[#roster + 1] = { unit = "x", guid = "G-x", class = "MAGE", who = "Bob", candidates = { "Bob" } }
roster[#roster + 1] = { unit = "y", guid = "G-y", class = "MAGE", who = "Bob-Away", candidates = { "Bob-Away" } }
B.CastSent(19740, "Bob-Away")
B.CastDone(19740)
check("a full name picks its own player over one sharing the first name",
    B.Remembered("y", "might") == true and B.Remembered("x", "might") == nil)
roster[#roster], roster[#roster - 1] = nil, nil
combat = false

print(("test-blessing-memory: %d checks passed"):format(checks))
