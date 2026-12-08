-- BattlegroundsPage.lua: the Battleground Displays and Battleground Timers cards on the PvP/Battlegrounds settings page.
local ns = _G.NaowhForever

local S = ns.PvPSettings
local Settings = ns.Shared.Settings

local NEEDS_TIMERS = ns.L("Needs Battleground Timers")
local timersOn = ns.PvP.Needs("bgTimers")

local function Reset()
    S.Set("scoresPos", false)
    S.Set("timerPos", false)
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
    help = "Bars counting down the spirit healer, the flags, entering a battleground and the battle's start.",
    rows = {
        { key = "bgTimerRez", label = "Spirit Healer", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "While you wait as a spirit, the time to the spirit healer's next resurrection." },
        { key = "bgTimerFlags", label = "Flags Return", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "In Warsong Gulch, the time until the flags are back after a capture." },
        { key = "bgTimerQueue", label = "Enter Battleground", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "When your battleground is ready, the time left to enter it." },
        { key = "bgTimerStart", label = "Battle Begins", toggle = true, needs = timersOn, why = NEEDS_TIMERS,
          help = "The time until the gates open." },
    },
})
