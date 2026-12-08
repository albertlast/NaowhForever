-- PvP Battleground History: each finished battleground and your final scores, and its card's win rates.
-- Loads NaowhForever_Combat/PvP/History.lua and its settings page on stub frames; does not emulate taint,
-- secret values (a stub marks one) or rendering.
-- From the repo root: lua5.1 Tools/regression/test-pvp-history.lua
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local HORDE, ALLIANCE = 0, 1
local PVP_MATCH = 3
local INACTIVE, ACTIVE = 0, 2
local SECRET = setmetatable({}, { __tostring = function() return "secret" end })

local function Frame()
    local f = { events = {} }
    function f:SetScript(k, fn) self[k] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    return f
end

local function Score(over)
    local score = { name = "Me", faction = ALLIANCE, killingBlows = 4, honorableKills = 12, deaths = 2,
        honorGained = 210, damageDone = 45210, healingDone = 3100,
        stats = { { pvpStatID = 2, pvpStatValue = 1, orderIndex = 2, name = "Flag Returns" },
                  { pvpStatID = 1, pvpStatValue = 2, orderIndex = 1, name = "Flag Captures" } } }
    for k, v in pairs(over or {}) do score[k] = v end
    return score
end

local function Load(opts)
    opts = opts or {}
    local settings = { enabled = false, bgHistory = false, bgTimers = false }
    local s = { built = {}, now = 1000, settings = settings, account = opts.account or {},
        char = opts.char or "Me-Realm", score = nil, map = 489, mapName = "Warsong Gulch",
        refreshed = 0, cards = {}, infos = {} }
    local S = { Get = function(k) return settings[k] end }
    function S.Set(k, v) settings[k] = v end
    local P = { Settings = S }
    function P.Enabled() return settings.enabled == true end
    function P.Readable(v) return v ~= nil and v ~= SECRET end
    function P.Needs(key) return function() return settings.enabled and settings[key] end end
    local ns = { L = dofile("Tools/regression/locale_stub.lua").L, PvP = P, PvPSettings = S,
        Apply = function() end,
        AccountSettings = function() return s.account end,
        CharKey = function(store) s.keyed = store; return s.char end,
        Confirm = function(text, onYes) s.asked = text; s.onYes = onYes end,
        UI = { RefreshPage = function() s.refreshed = s.refreshed + 1 end },
        Shared = {
            Ago = function(at) return (s.now - at) .. "s ago" end,
            Settings = { Page = function(key) return {
                Card = function(_, card) card.page = key; s.cards[card.id] = card end,
                Info = function(_, card) card.page = key; s.infos[card.id] = card end,
            } end },
        } }
    function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
    local env = setmetatable({ _G = { NaowhForever = ns },
        time = function() return s.now end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        UnitGUID = function(unit) return unit == "player" and "Player-1-0001" or nil end,
        GetInstanceInfo = function() return s.mapName, "pvp", 0, "", 40, 0, false, s.map end,
        BreakUpLargeNumbers = function(n) return tostring(n) end,
        C_PvP = { GetScoreInfoByPlayerGuid = function(guid)
            s.askedGuid = guid
            return s.score
        end },
        Enum = { AddOnRestrictionType = { PvPMatch = PVP_MATCH },
            AddOnRestrictionState = { Inactive = INACTIVE, Active = ACTIVE } },
        CreateFrame = function()
            local f = Frame()
            s.built[#s.built + 1] = f
            return f
        end,
        hooksecurefunc = function(t, k, fn)
            local old = t[k]
            t[k] = function(...) local r = old(...); fn(...); return r end
        end }, { __index = _G })
    for _, path in ipairs({ "NaowhForever_Combat/PvP/History.lua", "NaowhForever_Combat/PvP/UI/BattlegroundsPage.lua" }) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk()
    end
    s.events, s.boot = s.built[1], s.built[2]
    s.boot.OnEvent(s.boot, "PLAYER_LOGIN")
    s.S, s.P = S, P
    function s.Fire(event, ...)
        if s.events.events[event] then s.events.OnEvent(s.events, event, ...) end
    end
    function s.On()
        S.Set("enabled", true)
        S.Set("bgHistory", true)
    end
    function s.List() return P.History.List() end
    function s.Lines() return s.infos.historyList.lines() end
    return s
end

do -- off: nothing listened to or saved
    local s = Load()
    check("off: only the event and boot frames", #s.built == 2)
    check("off: no events", next(s.events.events) == nil)
    s.S.Set("enabled", true)
    check("PvP on, history off: still nothing", next(s.events.events) == nil)
    check("nothing saved, nothing made in the account settings", #s.List() == 0 and s.account.pvpHistory == nil)
end

do -- on: the match's end only, then the scores after it
    local s = Load()
    s.On()
    check("on: the end of a match and loading screens only", s.events.events.PVP_MATCH_COMPLETE
        and s.events.events.PLAYER_ENTERING_WORLD and not s.events.events.UPDATE_BATTLEFIELD_SCORE
        and not s.events.events.ADDON_RESTRICTION_STATE_CHANGED)

    s.score = Score({ killingBlows = SECRET })
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 842)
    check("a secret score: nothing saved yet", #s.List() == 0)
    check("your own row, by your GUID", s.askedGuid == "Player-1-0001")
    check("after the end: scoreboard updates and the restriction lifting", s.events.events.UPDATE_BATTLEFIELD_SCORE
        and s.events.events.ADDON_RESTRICTION_STATE_CHANGED)

    s.score = Score()
    s.Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, INACTIVE)
    check("another restriction lifting reads nothing", #s.List() == 0)
    s.Fire("ADDON_RESTRICTION_STATE_CHANGED", PVP_MATCH, ACTIVE)
    check("the PvP match restriction starting reads nothing", #s.List() == 0)
    s.Fire("ADDON_RESTRICTION_STATE_CHANGED", PVP_MATCH, INACTIVE)
    local list = s.List()
    check("the PvP match restriction gone: saved", #list == 1)
    local match = list[1]
    check("where, when and how long", match.map == 489 and match.name == "Warsong Gulch"
        and match.at == 1000 and match.length == 842)
    check("won: your side won", match.result == "won")
    check("your scores", match.kb == 4 and match.hk == 12 and match.deaths == 2 and match.honor == 210
        and match.damage == 45210 and match.healing == 3100)
    check("the battleground's stats, in the scoreboard's order", #match.stats == 2
        and match.stats[1].name == "Flag Captures" and match.stats[1].value == 2
        and match.stats[2].name == "Flag Returns" and match.stats[1].order == nil)
    check("saved per character in the account settings", s.account.pvpHistory["Me-Realm"] == list
        and s.keyed == s.account.pvpHistory)
    check("the open settings page is told", s.refreshed == 1)

    s.score = Score({ honorGained = 260 })
    s.Fire("UPDATE_BATTLEFIELD_SCORE")
    check("a later scoreboard update refreshes the same record", #s.List() == 1 and s.List()[1].honor == 260)
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 842)
    check("the end again saves nothing new", #s.List() == 1)

    s.Fire("PLAYER_ENTERING_WORLD")
    check("the loading screen ends it", not s.events.events.UPDATE_BATTLEFIELD_SCORE
        and not s.events.events.ADDON_RESTRICTION_STATE_CHANGED and s.events.events.PVP_MATCH_COMPLETE)
    s.score = Score({ honorGained = 999 })
    s.Fire("UPDATE_BATTLEFIELD_SCORE")
    check("and the record is closed", s.List()[1].honor == 260)
end

do -- results and lengths
    local s = Load()
    s.On()
    s.score = Score({ faction = HORDE })
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 600)
    check("the other side won: lost", s.List()[1].result == "lost")
    s.Fire("PLAYER_ENTERING_WORLD")
    s.Fire("PVP_MATCH_COMPLETE", HORDE, 600)
    check("Horde won as Horde: won", s.List()[1].result == "won")
    s.Fire("PLAYER_ENTERING_WORLD")
    s.Fire("PVP_MATCH_COMPLETE", 255, 0)
    check("neither side: a draw, newest first, no length", #s.List() == 3 and s.List()[1].result == "draw"
        and s.List()[1].length == nil)
    s.Fire("PLAYER_ENTERING_WORLD")
    s.Fire("PVP_MATCH_COMPLETE", SECRET, 600)
    check("a secret winner: nothing started", #s.List() == 3 and not s.events.events.UPDATE_BATTLEFIELD_SCORE)
    s.score = Score({ stats = { { pvpStatID = 1, pvpStatValue = SECRET, orderIndex = 1, name = "Flag Captures" } } })
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 600)
    check("a secret battleground stat: not saved half read", #s.List() == 3)
    s.score = Score({ stats = SECRET })
    s.Fire("UPDATE_BATTLEFIELD_SCORE")
    check("a secret stat list: not saved either", #s.List() == 3)
    s.score = nil
    s.Fire("UPDATE_BATTLEFIELD_SCORE")
    check("no row for you: not saved", #s.List() == 3)
end

do -- the cap, other characters and switching off mid-match
    local old = {}
    for i = 1, 200 do old[i] = { at = i } end
    local account = { pvpHistory = { ["Me-Realm"] = old, ["Alt-Realm"] = { { at = 5 } } } }
    local s = Load({ account = account })
    s.On()
    s.score = Score()
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 600)
    check("200 kept: the oldest goes", #s.List() == 200 and s.List()[1].at == 1000 and s.List()[200].at == 199)
    check("another character's matches are untouched", #account.pvpHistory["Alt-Realm"] == 1)

    s.Fire("PLAYER_ENTERING_WORLD")
    s.score = Score({ killingBlows = SECRET })
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 600)
    s.S.Set("bgHistory", false)
    check("off mid-match: every event dropped", next(s.events.events) == nil)
    s.S.Set("bgHistory", true)
    s.score = Score()
    s.Fire("UPDATE_BATTLEFIELD_SCORE")
    check("and the half-read match is forgotten", s.List()[1].at == 1000 and #s.List() == 200)
end

do -- the settings cards and the list
    local s = Load()
    local card, info = s.cards.history, s.infos.historyList
    check("the card's switch is bgHistory, on the Battlegrounds page", card.switch == "bgHistory"
        and card.page == "PvP/Battlegrounds" and info.page == "PvP/Battlegrounds")
    check("the list is a function, built when drawn", type(info.lines) == "function")
    local lines = s.Lines()
    check("empty: one line says so", #lines == 1 and lines[1].text:find("No battlegrounds recorded yet", 1, true))
    check("Clear needs something to clear", not card.rows[1].needs())
    check("Clear works with the feature off, so saved matches can be deleted", card.rows[1].always == true)

    s.On()
    s.score = Score()
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 1800)
    s.Fire("PLAYER_ENTERING_WORLD")
    s.now = 3000
    s.score = Score({ honorGained = 90 })
    s.Fire("PVP_MATCH_COMPLETE", HORDE, 1800)
    s.Fire("PLAYER_ENTERING_WORLD")
    s.map, s.mapName, s.now = 529, "Arathi Basin", 5000
    s.score = Score({ honorGained = 300 })
    s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 0)
    s.Fire("PLAYER_ENTERING_WORLD")

    lines = s.Lines()
    check("one line per battleground, the latest first", lines[1].title == "Arathi Basin"
        and lines[2].title == "Warsong Gulch")
    check("its win rate", lines[2].where == "1 won of 2 (50%)" and lines[1].where == "1 won of 1 (100%)")
    check("honor an hour from the matches with a length", lines[2].text == "300 honor an hour"
        and lines[1].text == nil)
    check("then all of them together", lines[3].title == "All Battlegrounds" and lines[3].where == "2 won of 3 (66%)")
    check("then the recent matches, newest first", lines[4].group == "Recent Matches" and #lines == 7
        and lines[5].title == "Arathi Basin" and lines[7].title == "Warsong Gulch")
    check("a match: result, when and how long", lines[6].where == "Lost, 2000s ago, 30:00"
        and lines[5].where == "Won, 0s ago")
    check("and its scores and stats", lines[6].text == "Killing Blows 4, Honorable Kills 12, Deaths 2, Honor 90, "
        .. "Damage 45210, Healing 3100, Flag Captures 2, Flag Returns 1")

    check("Clear is live once there is history", card.rows[1].needs())
    card.rows[1].button()
    check("it asks first", s.asked == "Forget the 3 battlegrounds this character has recorded?" and #s.List() == 3)
    local before = s.refreshed
    s.onYes()
    check("yes: forgotten, and the page redrawn", #s.List() == 0 and s.refreshed == before + 1)
end

do -- only ten recent matches, and one battleground has no total line
    local s = Load()
    s.On()
    s.score = Score()
    for i = 1, 12 do
        s.now = i
        s.Fire("PVP_MATCH_COMPLETE", ALLIANCE, 60)
        s.Fire("PLAYER_ENTERING_WORLD")
    end
    local lines = s.Lines()
    check("one battleground: no All line", lines[2].group == "Recent Matches")
    check("ten matches shown of twelve kept", #lines == 12 and #s.List() == 12)
end

print("PASS pvp history: " .. checks .. " checks")
