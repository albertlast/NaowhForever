-- BattlegroundsPage.lua: the Battleground Displays, Battleground Timers, Battleground History, Flag Carriers and Enemy Team cards on the PvP/Battlegrounds settings page.
local ns = _G.NaowhForever

local S = ns.PvPSettings
local History = ns.PvP.History
local Settings = ns.Shared.Settings

local SHOWN = 10
local MINUTE, HOUR, PERCENT = 60, 3600, 100
local LENGTH = "%d:%02d"
local JOIN = ", "

local NEEDS_TIMERS = ns.L("Needs Battleground Timers")
local TEXT_NO_HISTORY = ns.L("No battlegrounds recorded")
local TEXT_CLEAR_ASK = ns.L("Forget the %d battlegrounds this character has recorded?")
local TEXT_EMPTY = ns.L("No battlegrounds recorded yet. Turn on Battleground History and finish one.")
local TEXT_ALL = ns.L("All Battlegrounds")
local TEXT_RECORD = ns.L("%d won of %d (%d%%)")
local TEXT_HONOR_RATE = ns.L("%s honor an hour")
local TEXT_RECENT = ns.L("Recent Matches")
local RESULTS = { won = ns.L("Won"), lost = ns.L("Lost"), draw = ns.L("Draw") }
local SCORES = {
    { key = "kb", label = ns.L("Killing Blows") },
    { key = "hk", label = ns.L("Honorable Kills") },
    { key = "deaths", label = ns.L("Deaths") },
    { key = "honor", label = ns.L("Honor") },
    { key = "damage", label = ns.L("Damage") },
    { key = "healing", label = ns.L("Healing") },
}

local timersOn = ns.PvP.Needs("bgTimers")

local function Reset()
    S.Set("scoresPos", false)
    S.Set("timerPos", false)
end

local function HasHistory()
    return #History.List() > 0
end

local function Clear()
    History.Clear()
    ns.UI:RefreshPage(true)
end

local function AskClear()
    ns.Confirm(TEXT_CLEAR_ASK:format(#History.List()), Clear)
end

local function Add(tally, match)
    tally.played = tally.played + 1
    if match.result == "won" then tally.won = tally.won + 1 end
    if match.length then
        tally.honor = tally.honor + match.honor
        tally.seconds = tally.seconds + match.length
    end
end

local function NewTally(name)
    return { name = name, played = 0, won = 0, honor = 0, seconds = 0 }
end

local function TallyLine(tally)
    local rate = tally.seconds > 0 and TEXT_HONOR_RATE:format(BreakUpLargeNumbers(
        math.floor(tally.honor * HOUR / tally.seconds))) or nil
    return { title = tally.name, text = rate,
        where = TEXT_RECORD:format(tally.won, tally.played, math.floor(tally.won * PERCENT / tally.played)) }
end

local function MatchLine(match)
    local where = RESULTS[match.result] .. JOIN .. ns.Shared.Ago(match.at)
    if match.length then
        where = where .. JOIN .. LENGTH:format(math.floor(match.length / MINUTE), match.length % MINUTE)
    end
    local parts = {}
    for _, score in ipairs(SCORES) do
        parts[#parts + 1] = score.label .. " " .. BreakUpLargeNumbers(match[score.key])
    end
    for _, stat in ipairs(match.stats) do
        parts[#parts + 1] = stat.name .. " " .. BreakUpLargeNumbers(stat.value)
    end
    return { title = match.name, where = where, text = table.concat(parts, JOIN) }
end

local function HistoryLines()
    local list = History.List()
    if #list == 0 then return { { text = TEXT_EMPTY } } end
    local lines, byMap, maps = {}, {}, {}
    local all = NewTally(TEXT_ALL)
    for _, match in ipairs(list) do
        local tally = byMap[match.map]
        if not tally then
            tally = NewTally(match.name)
            byMap[match.map] = tally
            maps[#maps + 1] = tally
        end
        Add(tally, match)
        Add(all, match)
    end
    for _, tally in ipairs(maps) do lines[#lines + 1] = TallyLine(tally) end
    if #maps > 1 then lines[#lines + 1] = TallyLine(all) end
    lines[#lines + 1] = { group = TEXT_RECENT }
    for i = 1, math.min(SHOWN, #list) do lines[#lines + 1] = MatchLine(list[i]) end
    return lines
end

local function ResetFlags()
    S.Set("bgFlagsPos", false)
end

local function ResetEnemies()
    S.Set("bgEnemiesPos", false)
end

if ns.PvP.OLD_COPY then return end

Settings.Page("PvP/Battlegrounds", S):Card({
    id = "displays", name = "Battleground Displays", order = 10,
    help = "Move the battleground scores and the start countdown in the HUD Editor, under PvP.",
    rows = {
        { key = "scoresPos", label = "Reset Positions", buttonText = "Reset", button = Reset,
          help = "Puts both back where the game shows them." },
    },
})

Settings.Page("PvP/Battlegrounds", S):Card({
    id = "timers", name = "Battleground Timers", order = 20, switch = "bgTimers",
    help = "Bars counting down the spirit healer, flags, captures, entering a battleground and the start.",
    rows = {
        { key = "bgTimerRez", label = "Spirit Healer", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "While you wait as a spirit, the time to the spirit healer's next resurrection." },
        { key = "bgTimerFlags", label = "Flags Return", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "In Warsong Gulch, the time until the flags are back after a capture." },
        { key = "bgTimerQueue", label = "Enter Battleground", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "When your battleground is ready, the time left to enter it." },
        { key = "bgTimerStart", label = "Battle Begins", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "The time until the gates open." },
        { key = "bgTimerCaptures", label = "Captures", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "The time until a base, tower or graveyard under attack is taken." },
        { key = "bgTimerWin", label = "Win Estimate", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "In Arathi Basin, which side wins and how soon at the current pace." },
    },
})

Settings.Page("PvP/Battlegrounds", S):Card({
    id = "history", name = "Battleground History", order = 30, switch = "bgHistory",
    help = "Keeps each battleground you finish, with your scores and your win rate in each.",
    rows = {
        { label = "Clear History", buttonText = "Clear", button = AskClear, always = true, needs = HasHistory, why = TEXT_NO_HISTORY,
          help = "Forgets every battleground this character has recorded." },
    },
})

Settings.Page("PvP/Battlegrounds", S):Info({
    id = "historyList", name = "Your Battlegrounds", order = 40, lines = HistoryLines,
})

Settings.Page("PvP/Battlegrounds", S):Card({
    id = "flagCarriers", name = "Flag Carriers", order = 50, switch = "bgFlags",
    help = "Who carries each flag in Warsong Gulch; click a name to target them.",
    rows = {
        { key = "bgFlagsPos", label = "Reset Position", buttonText = "Reset", button = ResetFlags,
          help = "Puts the flag carriers back in their first spot." },
    },
})

Settings.Page("PvP/Battlegrounds", S):Card({
    id = "enemyTeam", name = "Enemy Team", order = 60, switch = "bgEnemies",
    help = "The enemy team from the battleground scoreboard; click a name to target them.",
    rows = {
        { key = "bgEnemiesPos", label = "Reset Position", buttonText = "Reset", button = ResetEnemies,
          help = "Puts the enemy team list back in its first spot." },
    },
})
