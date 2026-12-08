-- RunShare.lua: Run Sharing: a run as a string to share and back, and the run each dungeon's splits are compared against (J.RunShare).
local ns = _G.NaowhForever

local J = ns.Journal
local S = J.Settings
local Runs = J.Runs
local Decode, Encode = ns.Shared.Decode, ns.Shared.Encode

local PREFIX = "!NRUN1!"
local VERSION = 1
local LIMITS = { maxChars = 4000, maxBytes = 4000, maxDepth = 3, maxValues = 200 }
local BODY_PATTERN = "^%s*!NRUN1!(%S+)%s*$"
local IMPORTED_KEY, COMPARE_KEY = "journalImported", "journalCompare"
local IMPORT_KEEP = 10
local LONGEST = 4 * 3600
local NAME_MAX = 40
local MAX_COUNT = 1000000000

local TEXT_NOT_A_RUN = ns.L("That is not a Naowh Forever run.")
local TEXT_IMPORTED = ns.L("Imported %s's run of %s: your Run Panel compares against it there now.")

local listeners = {}

local function On()
    return S.Get("enabled") == true and S.Get("runSharing") == true
end

local function Changed()
    for i = 1, #listeners do listeners[i]() end
end

local function Count(value, max)
    return type(value) == "number" and value >= 0 and value <= max and value == math.floor(value)
end

local function Encounters(dungeon)
    local ids = {}
    for _, wing in ipairs(dungeon.wings) do
        for _, boss in ipairs(wing.bosses) do
            if boss.encounters then ids[boss.encounters[1]] = true end
        end
    end
    return ids
end

local function ReadKills(kills, dungeon)
    if type(kills) ~= "table" then return end
    local known, out, any = Encounters(dungeon), {}, false
    for id, at in pairs(kills) do
        if not (known[id] and Count(at, LONGEST)) then return end
        out[id], any = at, true
    end
    return any and out or nil
end

local function Read(data)
    if type(data) ~= "table" or data.v ~= VERSION or type(data.d) ~= "string" then return end
    local dungeon = J.Get(data.d)
    if not dungeon then return end
    local kills = ReadKills(data.k, dungeon)
    if not kills or not Count(data.s, MAX_COUNT * 10) then return end
    if data.t ~= nil and not Count(data.t, LONGEST) then return end
    if data.w ~= nil and not (Count(data.w, #dungeon.wings) and data.w > 0) then return end
    for _, field in ipairs({ "g", "l", "x", "r", "e" }) do
        if not Count(data[field] or 0, MAX_COUNT) then return end
    end
    local name = Decode.Text(data.n, NAME_MAX)
    if not name or name == "" then return end
    return { dungeon = data.d, start = data.s, ended = data.s, done = data.t, wing = data.w, kills = kills,
        partial = data.p == true or nil, copper = data.g or 0, worth = data.l or 0, xp = data.x or 0, trash = data.r or 0,
        deaths = data.e or 0, out = 0, needWon = 0, needLost = 0, rolled = {}, loot = {}, from = name }
end

local function Imported(create)
    return J.CharacterData(IMPORTED_KEY, create)
end

local function Find(list, dungeonKey, start, from)
    for i = 1, list and #list or 0 do
        local run = list[i]
        if run.dungeon == dungeonKey and run.start == start and run.from == from then return run end
    end
end

local function SetComparison(dungeonKey, run)
    local picks = J.CharacterData(COMPARE_KEY, true)
    if not picks then return end
    picks[dungeonKey] = run and { start = run.start, from = run.from } or nil
    Changed()
end

local RunShare = {}
J.RunShare = RunShare

function RunShare.On()
    return On()
end

function RunShare.OnChange(fn)
    listeners[#listeners + 1] = fn
end

function RunShare.Export(run)
    local name = run.from or UnitName("player")
    return Encode.String(PREFIX, { v = VERSION, d = run.dungeon, s = run.start, t = run.done, w = run.wing,
        k = run.kills, p = run.partial and true or nil, g = run.copper, l = run.worth and math.min(run.worth, MAX_COUNT), x = run.xp, r = run.trash, e = run.deaths,
        n = name })
end

function RunShare.Decode(text)
    local body = type(text) == "string" and text:match(BODY_PATTERN)
    return Read(body and Decode.String(body, LIMITS))
end

function RunShare.Imported()
    return Imported(false)
end

function RunShare.Comparison(dungeonKey)
    if not On() then return end
    local picks = J.CharacterData(COMPARE_KEY)
    local pick = picks and picks[dungeonKey]
    if type(pick) ~= "table" then return end
    return Find(pick.from and Imported(false) or Runs.List(), dungeonKey, pick.start, pick.from)
end

function RunShare.Compare(run)
    SetComparison(run.dungeon, RunShare.Comparison(run.dungeon) ~= run and run or nil)
end

function RunShare.Import(text)
    local run = RunShare.Decode(text)
    local list = run and Imported(true)
    if not list then
        ns.Print(TEXT_NOT_A_RUN)
        return
    end
    local same = Find(list, run.dungeon, run.start, run.from)
    if same then run = same else list[#list + 1] = run end
    if #list > IMPORT_KEEP then table.remove(list, 1) end
    SetComparison(run.dungeon, run)
    ns.Print(TEXT_IMPORTED:format(run.from, J.Get(run.dungeon).name))
    return run
end

function RunShare.Delete(run)
    local list = Imported(false)
    for i = list and #list or 0, 1, -1 do
        if list[i] == run then
            table.remove(list, i)
            Changed()
            return true
        end
    end
    return false
end

function RunShare.Split(dungeonKey, boss, except)
    local pick = RunShare.Comparison(dungeonKey)
    if pick and pick ~= except then return Runs.Split(pick, boss) end
    return Runs.BestSplit(dungeonKey, boss, except)
end

function RunShare.Time(dungeonKey, wing, except)
    local pick = RunShare.Comparison(dungeonKey)
    if pick and pick ~= except then return pick.done end
    return Runs.BestTime(dungeonKey, wing, except)
end

function RunShare.Picked(run)
    local pick = RunShare.Comparison(run.dungeon)
    return pick ~= nil and pick ~= run
end
