-- Run with Lua 5.1 from the repository root: the Dungeon Journal's Run Sharing and Follow the Group Leader's Run
-- (NaowhForever_DungeonJournal/RunShare.lua and RunSync.lua, on the real Kills.lua and Runs.lua). A run read back
-- from its string keeps its splits and time and becomes the dungeon's comparison without touching your bests;
-- a damaged or foreign string is refused; the Run Panel's split is the picked run's while one is picked, and
-- your best otherwise. The group leader's first pull starts a member's run that has not pulled, and their
-- reset ends it; no one else's does.
rawset(_G, "C_AddOns", { DoesAddOnExist = function() return false end, GetAddOnEnableState = function() return 0 end })
strmatch = string.match
dofile("Libs/LibStub/LibStub.lua")
dofile("Libs/LibDeflate/LibDeflate.lua")
dofile("Libs/LibSerialize/LibSerialize.lua")
local count = 0
local function Case(name, fn) fn(); count = count + 1; print("PASS " .. name) end

local ME, LEADER, OTHER = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C"
local SERVER_AHEAD = 7
local SECRET = {}
local DEADMINES_MAP = 36

local Frame = {}
local methods = {}
Frame.__index = function(_, key) return methods[key] or function() end end

function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end

local function Dungeons()
    return { { key = "Deadmines", name = "The Deadmines", instance = DEADMINES_MAP, wings = { { bosses = {
        { npc = 1, name = "Rhahk'Zor", encounters = { 1 } },
        { npc = 20, name = "Sneed's Shredder", encounters = { 2 }, with = "Sneed" },
        { npc = 2, name = "Sneed", encounters = { 2 } },
        { npc = 9, name = "Miner Johnson", rare = true, encounters = { 9 } },
        { npc = 3, name = "Edwin VanCleef", encounters = { 3 } },
        { name = "Trash", trash = true },
    } } } }, { key = "Library", name = "Library", instance = DEADMINES_MAP, wings = { { bosses = {
        { npc = 30, name = "Houndmaster Loksey", encounters = { 30 } },
        { npc = 31, name = "Arcanist Doan", encounters = { 31 } },
    } } } } }
end

local function Fixture(opts)
    opts = opts or {}
    local seen = { frames = {}, now = 1000, inside = false, account = {}, settings = {}, xp = 100, xpMax = 1000,
        drops = {}, auction = {}, vendor = {},
        sent = {}, printed = {}, me = ME, names = { [LEADER] = "Lead", [OTHER] = "Other" } }
    local values = { enabled = true, runPanel = true, runSharing = opts.sharing ~= false, runSync = opts.sync ~= false }
    local listeners, applied, lootListeners = {}, {}, {}
    local S = {
        Get = function(key) return values[key] end,
        Set = function(key, value)
            values[key] = value
            for _, fn in ipairs(listeners) do fn(key, value) end
        end,
        OnChange = function(fn) listeners[#listeners + 1] = fn end,
    }
    local dungeons = Dungeons()
    local byNpc = {}
    for _, boss in ipairs(dungeons[1].wings[1].bosses) do
        if boss.npc then byNpc[boss.npc] = boss end
    end
    local function Split(sep, text)
        local out = {}
        for part in (text .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
        return unpack(out)
    end
    local ns = { L = dofile("Tools/regression/locale_stub.lua").L,
        Print = function(text) seen.printed[#seen.printed + 1] = text end,
        SenderIs = function(sender, _, guid) return seen.names[guid] == sender end,
        AccountSettings = function() return seen.settings end,
        Shared = { LayerOf = function(guid)
            if type(guid) ~= "string" then return end
            local kind, _, server, _, zone = Split("-", guid)
            if kind ~= "Creature" then return end
            return server .. "-" .. zone, tonumber(zone)
        end, Items = { YourLoot = function(text)
            if text == SECRET or not text:find("You receive loot: ", 1, true) then return end
            local link, id = text:match("(|c[^|]*|Hitem:(%d+).-|h|r)")
            return link, tonumber(id)
        end } },
        AuctionPrice = function(id) return seen.auction[id] end,
        Journal = {
            Settings = S,
            C = { SECONDS_PER_MINUTE = 60, ROUND_HALF = 0.5 },
            View = { Parts = { FightLength = function(s) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end } },
            Looted = { OnAdd = function(fn) lootListeners[#lootListeners + 1] = fn end },
            Dungeons = function() return dungeons end,
            Get = function(key) return key == "Deadmines" and dungeons[1] or key == "Library" and dungeons[2] or nil end,
            Current = function() if seen.inside then return { dungeons[seen.here or 1] } end end,
            Boss = function(npc) return byNpc[npc] end,
            NpcID = function(guid)
                local kind, _, _, _, _, id = Split("-", guid)
                if kind == "Creature" then return tonumber(id) end
            end,
            RedrawDungeonMaps = function() end,
            CharacterData = function(key, create)
                local mine = seen.account[key]
                if mine == nil and create then
                    mine = {}
                    seen.account[key] = mine
                end
                return mine
            end,
        },
    }
    local J = ns.Journal
    function J.Numbered(boss)
        return not (boss.rare or boss.optional or boss.quest or boss.chest or boss.trash)
    end
    local env = setmetatable({
        _G = { NaowhForever = ns },
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        CreateFrame = function()
            local f = setmetatable({ scripts = {}, events = {} }, Frame)
            seen.frames[#seen.frames + 1] = f
            return f
        end,
        issecretvalue = function(v) return v == SECRET end,
        time = function() return seen.now end,
        GetTime = function() return seen.now end,
        IsLoggedIn = function() return true end,
        GetInstanceInfo = function() return "", "party", 1, "", 5, 0, false, DEADMINES_MAP end,
        UnitXP = function() return seen.xp end,
        UnitXPMax = function() return seen.xpMax end,
        UnitName = function() return "Glyadin" end,
        UnitGUID = function(unit)
            if unit == "player" then return seen.me end
            return seen.guids and seen.guids[unit]
        end,
        IsInGroup = function() return seen.grouped == true end,
        UnitIsGroupLeader = function(unit) return unit == seen.leader end,
        GetServerTime = function() return seen.now + SERVER_AHEAD end,
        LE_PARTY_CATEGORY_INSTANCE = 2,
        C_ChatInfo = {
            RegisterAddonMessagePrefix = function() end,
            InChatMessagingLockdown = function() return false end,
            SendAddonMessage = function(_, text) seen.sent[#seen.sent + 1] = text end,
        },
        UnitClass = function() return "Paladin", "PALADIN" end,
        UnitGroupRolesAssigned = function() return "NONE" end,
        IsInRaid = function() return false end,
        GetNumSubgroupMembers = function() return seen.grouped and 1 or 0 end,
        GOLD_AMOUNT = "%d Gold", SILVER_AMOUNT = "%d Silver", COPPER_AMOUNT = "%d Copper",
        INSTANCE_RESET_SUCCESS = "%s has been reset.",
        Enum = { EncounterLootDropRollState = { NeedMainSpec = 0, NeedOffSpec = 1 }, SendAddonMessageResult = { Success = 0 } },
        C_Item = { GetItemInfo = function(link)
            local id = tonumber(link:match("item:(%d+)"))
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, seen.vendor[id]
        end },
        Item = { CreateFromItemLink = function()
            return { ContinueOnItemLoad = function(_, fn) fn() end }
        end },
        C_LootHistory = { GetSortedInfoForDrop = function(enc, key) return seen.drops[enc .. ":" .. key] end },
        strsplit = Split,
    }, { __index = _G })
    function ns.OnApply(fn) applied[#applied + 1] = fn end
    for _, path in ipairs({ "Shared/Decode.lua", "Shared/Encode.lua" }) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk()
    end
    for _, path in ipairs({ "Team.lua", "Kills.lua", "Runs.lua", "RunShare.lua", "RunSync.lua" }) do
        local chunk = assert(loadfile("NaowhForever_DungeonJournal/" .. path))
        setfenv(chunk, env)
        chunk()
    end
    for _, fn in ipairs(applied) do fn() end

    function seen.Fire(event, ...)
        for _, f in ipairs(seen.frames) do
            if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    function seen.Listening(event)
        for _, f in ipairs(seen.frames) do
            if f.events[event] then return true end
        end
        return false
    end
    function seen.Enter(login)
        seen.inside = true
        seen.Fire("PLAYER_ENTERING_WORLD", login == true, false)
    end
    function seen.Leave(login)
        seen.inside = false
        seen.Fire("PLAYER_ENTERING_WORLD", login == true, false)
    end
    function seen.Kill(encounterID, after)
        seen.Fire("PLAYER_REGEN_DISABLED")
        seen.now = seen.now + (after or 0)
        seen.Fire("ENCOUNTER_START", encounterID)
        seen.Fire("ENCOUNTER_END", encounterID, "", 1, 5, 1)
    end
    function seen.Loot(item)
        item.at = item.at or seen.now
        for _, fn in ipairs(lootListeners) do fn(item) end
    end
    function seen.Hear(text, sender)
        seen.Fire("CHAT_MSG_ADDON", "NaowhJournal", text, "PARTY", sender)
    end
    seen.S, seen.J, seen.Runs, seen.Share, seen.dungeon = S, J, J.Runs, J.RunShare, dungeons[1]
    seen.boss = function(npc) return byNpc[npc] end
    return seen
end


local function Finished(w, first, second, last)
    w.Enter()
    w.Kill(1, first)
    w.Kill(2, second)
    w.Kill(3, last)
    local run = w.Runs.Open() or w.Runs.List()[#w.Runs.List()]
    assert(run.done, "finished")
    return run
end

Case("a run read back from its string keeps its splits and time, and becomes the comparison", function()
    local w = Fixture()
    local run = Finished(w, 60, 60, 60)
    local text = w.Share.Export(run)
    assert(text:sub(1, 7) == "!NRUN1!", text)
    local back = w.Share.Decode(text)
    assert(back.dungeon == "Deadmines" and back.done == 180 and back.from == "Glyadin")
    assert(back.kills[1] == 60 and back.kills[2] == 120 and back.kills[3] == 180)
    run.worth = 1400
    assert(w.Share.Decode(w.Share.Export(run)).worth == 1400, "its loot value")
    run.worth = 2000000000
    assert(w.Share.Decode(w.Share.Export(run)), "a loot value past the limit still reads back")
    run.worth = 1400
    local mine = #w.Runs.List()
    local imported = w.Share.Import("  " .. text .. "  ")
    assert(imported and #w.Runs.List() == mine, "not one of your runs: bests and totals stay yours")
    assert(w.Share.Comparison("Deadmines") == imported)
    assert(w.Share.Import(text) == imported and #w.Share.Imported() == 1, "the same run once")
end)

Case("a damaged or foreign string is refused", function()
    local w = Fixture()
    local run = Finished(w, 60, 60, 60)
    local text = w.Share.Export(run)
    assert(not w.Share.Import("hello"))
    assert(not w.Share.Import(text:sub(1, #text - 6)))
    run.kills[99] = 10
    assert(not w.Share.Decode(w.Share.Export(run)), "a boss not in the dungeon")
    run.kills[99] = nil
    run.done = -5
    assert(not w.Share.Decode(w.Share.Export(run)), "a time below zero")
    run.done, run.dungeon = 180, "Nowhere"
    assert(not w.Share.Decode(w.Share.Export(run)), "a dungeon not in the Journal")
    assert(#w.printed >= 2 and w.printed[1]:find("not a Naowh Forever run"), w.printed[1])
end)

Case("the panel's split is the picked run's while one is picked, and the best otherwise", function()
    local w = Fixture()
    local slow = Finished(w, 100, 100, 100)
    w.Leave()
    w.now = w.now + 5000
    local fast = Finished(w, 50, 50, 50)
    w.Leave()
    w.now = w.now + 5000
    w.Enter()
    local now = w.Runs.Open()
    local boss = w.boss(2)
    assert(w.Share.Split("Deadmines", boss, now) == 100, "best: the fast run's 100")
    w.Share.Compare(slow)
    assert(w.Share.Comparison("Deadmines") == slow and w.Share.Picked(now))
    assert(w.Share.Split("Deadmines", boss, now) == 200 and w.Share.Time("Deadmines", 1, now) == 300)
    assert(w.Share.Split("Deadmines", boss, slow) == 100, "a run is never compared with itself")
    w.Share.Compare(slow)
    assert(w.Share.Comparison("Deadmines") == nil, "picking it again stops comparing")
    w.Share.Compare(fast)
    w.S.Set("runSharing", false)
    assert(w.Share.Comparison("Deadmines") == nil and w.Share.Split("Deadmines", boss, now) == 100, "off: the best")
end)

Case("the leader's first pull starts a member's run that has not pulled", function()
    local w = Fixture()
    w.grouped, w.leader, w.guids = true, "party1", { party1 = LEADER }
    w.Fire("GROUP_ROSTER_UPDATE")
    w.Enter()
    local run = w.Runs.Open()
    assert(run.waiting)
    w.Hear("T S " .. OTHER .. " Deadmines " .. (w.now - 30 + SERVER_AHEAD), "Other")
    assert(run.waiting, "only the leader's pull")
    w.Hear("T S " .. LEADER .. " Deadmines " .. (w.now - 30 + SERVER_AHEAD), "Lead")
    assert(not run.waiting and run.pulled == w.now - 30, "the leader's pull, on your clock")
    w.Hear("T S " .. LEADER .. " Deadmines " .. (w.now - 60 + SERVER_AHEAD), "Lead")
    assert(run.pulled == w.now - 60, "an earlier pull of theirs wins")
    w.Kill(1, 10)
    w.Hear("T S " .. LEADER .. " Deadmines " .. (w.now - 500 + SERVER_AHEAD), "Lead")
    assert(run.pulled == 940, "a run with a kill keeps its pull")
end)

Case("a leader's pull a few seconds ahead of your clock is taken as now", function()
    local w = Fixture()
    w.grouped, w.leader, w.guids = true, "party1", { party1 = LEADER }
    w.Fire("GROUP_ROSTER_UPDATE")
    w.Enter()
    local run = w.Runs.Open()
    w.Hear("T S " .. LEADER .. " Deadmines " .. (w.now + 30 + SERVER_AHEAD), "Lead")
    assert(run.waiting, "a pull far in the future is dropped")
    w.Hear("T S " .. LEADER .. " Deadmines " .. (w.now + 2 + SERVER_AHEAD), "Lead")
    assert(not run.waiting and run.pulled == w.now, "clamped to now: " .. tostring(run.pulled))
end)

Case("the leader sends their pull once, and their reset", function()
    local w = Fixture()
    w.grouped, w.leader = true, "player"
    w.Fire("GROUP_ROSTER_UPDATE")
    w.Enter()
    w.Fire("PLAYER_REGEN_DISABLED")
    w.Fire("PLAYER_REGEN_DISABLED")
    w.Kill(1, 10)
    assert(#w.sent == 1 and w.sent[1] == "T S " .. ME .. " Deadmines " .. (1000 + SERVER_AHEAD), w.sent[1])
    w.Leave()
    w.Fire("CHAT_MSG_SYSTEM", "The Deadmines has been reset.")
    assert(w.sent[2] == "T R " .. ME, tostring(w.sent[2]))
end)

Case("the leader's reset ends a member's run outside, like their own reset line", function()
    local w = Fixture()
    w.grouped, w.leader, w.guids = true, "party1", { party1 = LEADER }
    w.Fire("GROUP_ROSTER_UPDATE")
    w.Enter()
    w.Kill(1, 10)
    w.Leave()
    w.Hear("T R " .. OTHER, "Other")
    assert(w.account.journalRun.at ~= nil, "not from someone else")
    w.Hear("T R " .. LEADER, "Lead")
    assert(w.account.journalRun.at == nil, "the run is over")
end)

Case("turned off, nothing is sent or taken", function()
    local w = Fixture({ sync = false })
    w.grouped, w.leader = true, "player"
    w.Fire("GROUP_ROSTER_UPDATE")
    w.Enter()
    w.Kill(1, 10)
    assert(#w.sent == 0 and not w.Listening("CHAT_MSG_ADDON"))
end)

print(count .. " cases passed")
