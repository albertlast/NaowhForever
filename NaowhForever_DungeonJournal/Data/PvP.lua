-- PvP.lua: the PvP Guide's Field of Honor and Gurubashi Arena quests, its Legacy challenge categories and each battleground's size and level brackets, by hand.
local J = _G.NaowhForever.Journal

J.PvP = {
    fieldOfHonor = { quests = {
        { 96912, "Field of Honor: Week 1", 60, "B", false, "Wizzik Dustfizz", 1446, 51.9, 27.2 },
        { 96913, "Field of Honor: Week 2", 60, "B", false, "Wizzik Dustfizz", 1446, 51.9, 27.2 },
        { 96914, "Field of Honor: Week 3", 60, "B", false, "Wizzik Dustfizz", 1446, 51.9, 27.2 },
        { 96915, "Field of Honor: Week 4", 60, "B", false, "Wizzik Dustfizz", 1446, 51.9, 27.2 },
        { 96916, "Field of Honor: Week 5", 60, "B", false, "Wizzik Dustfizz", 1446, 51.9, 27.2 },
    } },
    arena = { quests = {
        { 7810, "Arena Master", 55, "B", false, "Short John Mithril", 1434, 29.6, 47.4 },
        { 7838, "Arena Grandmaster", 55, "B", false, "Short John Mithril", 1434, 29.6, 47.4 },
    } },
    legacyCategories = { 15597, 15598, 15620 },
    battlegrounds = {
        { map = 489, mark = 20558, players = 10, brackets = { 10, 19, 20, 29, 30, 39, 40, 49, 50, 59, 60, 60 } },
        { map = 529, mark = 20559, players = 15, brackets = { 20, 29, 30, 39, 40, 49, 50, 59, 60, 60 } },
        { map = 2997, mark = 274895, players = 15, brackets = { 30, 39, 40, 49, 50, 59, 60, 60 } },
        { map = 30, mark = 20560, players = 40, brackets = { 51, 60 } },
    },
}
