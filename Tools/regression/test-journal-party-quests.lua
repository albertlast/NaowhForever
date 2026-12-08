-- Run with Lua 5.1 from the repository root: the Dungeon Journal's Party Quest Grid (DungeonJournal/
-- PartyQuests.lua) and Pick Up All (Quests.lua). A member's ask is answered with where you stand on
-- each of the dungeon's quests, split over messages that fit; a member's answer fills their cells
-- only from someone in your party, whole or not at all; a member without the addon shows what the
-- game says. Pick Up All goes to each quest giver once, nearest first, and leaves out quests in your
-- log, done, or with no known giver.
local count = 0
local function Case(name, fn) fn(); count = count + 1; print("PASS " .. name) end

local function Starts(text, head)
    return text:sub(1, #head) == head
end

local function Set(t)
    local out = {}
    for _, id in ipairs(t or {}) do out[id] = true end
    return out
end

local ME, EMMY, TIIF, STRANGER = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C", "Player-1-0000000D"

local function Quests(extra)
    local list = {
        { 600, "Plain", 30, "B", true, "Westfall", 1411, 20, 20 },
        { 610, "Same Giver", 30, "B", true, "Westfall", 1411, 20, 20 },
        { 620, "Far Giver", 30, "B", true, "Westfall", 1411, 80, 80 },
        { 630, "In Log", 30, "B", true, "Westfall", 1411, 50, 50 },
        { 640, "Done", 30, "B", true, "Westfall", 1411, 60, 60 },
        { 650, "No Giver", 30, "B", true, "Inside" },
    }
    for _, quest in ipairs(extra or {}) do list[#list + 1] = quest end
    return list
end

-- opts.party: { guid, name, on = { IDs } } per member, party1 first.
local function Fixture(opts)
    opts = opts or {}
    local on, done, complete = Set(opts.on or { 630 }), Set(opts.done or { 640 }), Set(opts.complete)
    local party = opts.party or {}
    local seen = { sent = {}, printed = {}, timers = {}, routes = {}, redraws = 0 }
    local data = { quests = Quests(opts.extra) }
    local dungeon = { key = "Deadmines", quests = data }
    local J = {
        QuestData = { data }, QuestPrereqs = {}, QuestChains = {}, QuestMinLevel = {}, QuestWhere = {},
        QuestChainNames = {}, QuestChainStarts = {}, QuestTurnIns = {}, QuestClosedBy = {},
        QuestClosedByNames = {}, QuestUnavailable = {}, QuestBreadcrumbs = {}, QuestTips = {},
        Get = function(key) return key == "Deadmines" and dungeon or nil end,
    }
    local stored = { enabled = true, partyQuests = true, hiddenQuests = {} }
    local changed = {}
    J.Settings = {
        Get = function(key) return stored[key] end,
        Raw = function(key) return stored[key] end,
        Set = function(key, value)
            stored[key] = value
            for _, fn in ipairs(changed) do fn(key) end
        end,
        OnChange = function(fn) changed[#changed + 1] = fn end,
    }
    local ns = { L = dofile("Tools/regression/locale_stub.lua").L, Upper = string.upper, Lower = string.lower,
        Journal = J, Shared = {},
        Print = function(text) seen.printed[#seen.printed + 1] = text end,
        CanPlaceWaypoint = function(map) return map ~= nil end,
        PlaceWaypointRoute = function(title, stops) seen.routes[#seen.routes + 1] = { title = title, stops = stops } return true end,
        OnApply = function(fn) fn() end,
        SenderIs = function(sender, _, guid)
            for _, member in ipairs(party) do
                if member.guid == guid then return member.name == sender end
            end
            return false
        end,
        RedrawJournalWindow = function() seen.redraws = seen.redraws + 1 end,
    }
    local function Member(unit)
        return party[tonumber(unit:match("%d+$") or 0)] or {}
    end
    local frames = {}
    local env = setmetatable({
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        issecretvalue = function() return false end,
        strsplit = function(delim, text, pieces)
            local out, start = {}, 1
            while true do
                if pieces and #out == pieces - 1 then out[#out + 1] = text:sub(start) break end
                local at = text:find(delim, start, true)
                if not at then out[#out + 1] = text:sub(start) break end
                out[#out + 1] = text:sub(start, at - 1)
                start = at + 1
            end
            return unpack(out)
        end,
        GetTime = function() return seen.now or 100 end,
        C_Timer = { After = function(_, fn) seen.timers[#seen.timers + 1] = fn end },
        C_ChatInfo = {
            RegisterAddonMessagePrefix = function() end,
            InChatMessagingLockdown = function() return false end,
            SendAddonMessage = function(prefix, text, channel)
                assert(#text <= 255, "an addon message holds 255 bytes")
                seen.sent[#seen.sent + 1] = { prefix = prefix, text = text, channel = channel }
            end,
        },
        Enum = { SendAddonMessageResult = { Success = 0 } },
        LE_PARTY_CATEGORY_INSTANCE = 2,
        C_QuestLog = {
            IsOnQuest = function(id) return on[id] == true end,
            IsComplete = function(id) return complete[id] == true end,
            IsQuestFlaggedCompleted = function(id) return done[id] == true end,
            GetTitleForQuestID = function() return nil end,
            GetQuestDifficultyLevel = function() return 30 end,
            IsUnitOnQuest = function(unit, id) return Set(Member(unit).on)[id] == true end,
        },
        C_Map = {
            GetMapInfo = function() return nil end,
            GetWorldPosFromMapPos = function(_, v) return 1, { x = v.x * 1000, y = v.y * 1000 } end,
        },
        CreateVector2D = function(x, y) return { x = x, y = y } end,
        UnitPosition = function() return opts.x or 0, opts.y or 0, 0, 1 end,
        CreateFrame = function()
            local f = { events = {} }
            function f:SetScript(_, fn) self.script = fn end
            function f:RegisterEvent(e) self.events[e] = true end
            function f:UnregisterEvent(e) self.events[e] = nil end
            function f:UnregisterAllEvents() self.events = {} end
            frames[#frames + 1] = f
            return f
        end,
        IsInGroup = function() return #party > 0 end,
        IsInRaid = function() return false end,
        GetNumSubgroupMembers = function() return #party end,
        UnitGUID = function(unit) if unit == "player" then return ME end return Member(unit).guid end,
        UnitLevel = function() return 30 end,
        UnitClass = function() return "Mage", "MAGE" end,
        UnitRace = function() return "Human", "Human", 1 end,
        UnitFactionGroup = function() return "Alliance" end,
        QuestDifficultyColors = { trivial = {} },
        GetQuestDifficultyColor = function() return {} end,
    }, { __index = _G })
    env._G, env.NaowhForever = env, ns
    for _, path in ipairs({ "Shared/Data/SameMaps.lua", "Shared/Game/Places.lua",
            "NaowhForever_DungeonJournal/Constants.lua", "NaowhForever_DungeonJournal/Quests.lua",
            "NaowhForever_DungeonJournal/PartyQuests.lua" }) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk()
    end
    seen.Fire = function(event, ...)
        for _, f in ipairs(frames) do
            if f.events[event] then f.script(f, event, ...) end
        end
    end
    seen.Hear = function(text, sender) seen.Fire("CHAT_MSG_ADDON", "NaowhJournal", text, "PARTY", sender) end
    seen.RunTimers = function()
        local timers = seen.timers
        seen.timers = {}
        for _, fn in ipairs(timers) do fn() end
    end
    return J, dungeon, seen
end

local EMMY_MEMBER = { guid = EMMY, name = "Emmy", on = { 600 } }
local TIIF_MEMBER = { guid = TIIF, name = "Tiif", on = { 620 } }

Case("an ask is answered with where you stand on each quest of that dungeon", function()
    local _, _, seen = Fixture({ party = { EMMY_MEMBER }, complete = {} })
    seen.Hear("P A " .. EMMY .. " Deadmines", "Emmy")
    assert(#seen.sent == 1, "one answer")
    local text = seen.sent[1].text
    assert(Starts(text, "P S " .. ME .. " Deadmines 1 "), text)
    for _, code in ipairs({ "P600", "P610", "P620", "H630", "D640", "P650" }) do
        assert(text:find(code, 1, true), code .. " in " .. text)
    end
end)

Case("an ask from outside your party, or from someone posing as a member, is not answered", function()
    local _, _, seen = Fixture({ party = { EMMY_MEMBER } })
    seen.Hear("P A " .. STRANGER .. " Deadmines", "Stranger")
    seen.Hear("P A " .. EMMY .. " Deadmines", "Stranger")
    seen.Hear("P A " .. EMMY .. " Nowhere", "Emmy")
    assert(#seen.sent == 0)
end)

Case("a long answer is split over messages that each fit, the first naming its part 1", function()
    local extra = {}
    for i = 1, 60 do extra[#extra + 1] = { 100000 + i, "Many", 30, "B", true, "Westfall", 1411, 1, 1 } end
    local _, _, seen = Fixture({ party = { EMMY_MEMBER }, extra = extra })
    seen.Hear("P A " .. EMMY .. " Deadmines", "Emmy")
    assert(#seen.sent > 1, "split")
    for i, message in ipairs(seen.sent) do
        assert(Starts(message.text, "P S " .. ME .. " Deadmines " .. i .. " "), message.text)
    end
end)

Case("a member's answer fills their cells, and a member without the addon shows what the game says", function()
    local J, dungeon, seen = Fixture({ party = { EMMY_MEMBER, TIIF_MEMBER } })
    local P, byID = J.PartyQuests, {}
    for _, quest in ipairs(dungeon.quests.quests) do byID[quest[1]] = quest end
    P.Want(dungeon)
    seen.RunTimers()
    assert(seen.sent[1].text == "P A " .. ME .. " Deadmines", "asks the group")
    seen.Hear("P S " .. EMMY .. " Deadmines 1 R600,D610,P620", "Emmy")
    assert(P.Synced("party1", dungeon) and not P.Synced("party2", dungeon))
    assert(P.Cell("party1", byID[600], dungeon) == "ready")
    assert(P.Cell("party1", byID[610], dungeon) == "done")
    assert(P.Cell("party1", byID[620], dungeon) == "pickup")
    assert(P.Cell("party1", byID[630], dungeon) == "none")
    assert(P.Cell("party2", byID[620], dungeon) == "active", "the game says Tiif is on it")
    assert(P.Cell("party2", byID[600], dungeon) == "unknown")
    assert(P.Cell("player", byID[630], dungeon) == "active" and P.Cell("player", byID[640], dungeon) == "done")
    seen.RunTimers()
    assert(seen.redraws == 1, "the window redraws once")
end)

Case("a part 2 adds to part 1, and a new part 1 starts over", function()
    local J, dungeon, seen = Fixture({ party = { EMMY_MEMBER } })
    local P, byID = J.PartyQuests, {}
    for _, quest in ipairs(dungeon.quests.quests) do byID[quest[1]] = quest end
    seen.Hear("P S " .. EMMY .. " Deadmines 1 D610", "Emmy")
    seen.Hear("P S " .. EMMY .. " Deadmines 2 D620", "Emmy")
    assert(P.Cell("party1", byID[610], dungeon) == "done" and P.Cell("party1", byID[620], dungeon) == "done")
    seen.Hear("P S " .. EMMY .. " Deadmines 1 -", "Emmy")
    assert(P.Cell("party1", byID[610], dungeon) == "none")
    assert(P.Cell("party1", byID[600], dungeon) == "active", "the game still says Emmy is on it")
end)

Case("a damaged answer, or one posing as a member, is dropped", function()
    local J, dungeon, seen = Fixture({ party = { EMMY_MEMBER } })
    local P = J.PartyQuests
    seen.Hear("P S " .. EMMY .. " Deadmines 1 D610", "Stranger")
    assert(not P.Synced("party1", dungeon))
    seen.Hear("P S " .. EMMY .. " Deadmines 1 D610,X620", "Emmy")
    assert(not P.Synced("party1", dungeon), "an unknown code drops the answer")
    seen.Hear("P S " .. EMMY .. " Deadmines 1 D610,xxH620", "Emmy")
    assert(not P.Synced("party1", dungeon), "junk around a code drops the answer")
    seen.Hear("P S " .. EMMY .. " Deadmines 1 D610,", "Emmy")
    assert(not P.Synced("party1", dungeon), "an empty piece drops the answer")
    seen.Hear("P S " .. EMMY .. " Deadmines 99 D610", "Emmy")
    assert(not P.Synced("party1", dungeon))
end)

Case("turned off, nothing listens", function()
    local J, _, seen = Fixture({ party = { EMMY_MEMBER } })
    J.Settings.Set("partyQuests", false)
    seen.Hear("P A " .. EMMY .. " Deadmines", "Emmy")
    assert(#seen.sent == 0)
end)

Case("Pick Up All goes to each giver once, nearest first, and leaves out the rest", function()
    local J, dungeon, seen = Fixture({ x = 790, y = 790 })
    assert(J.Quests.PickUpAll(dungeon.quests))
    local stops = seen.routes[1].stops
    assert(#stops == 2, "two givers: " .. #stops)
    assert(stops[1][1] == "Far Giver", "the nearest first: " .. stops[1][1])
    assert(stops[2][1] == "Plain, Same Giver", stops[2][1])
end)

Case("Pick Up All with no giver known says so and places nothing", function()
    local J, dungeon, seen = Fixture({ on = { 600, 610, 620, 630 } })
    assert(not J.Quests.PickUpAll(dungeon.quests))
    assert(#seen.routes == 0 and seen.printed[1]:find("known quest giver"), seen.printed[1])
end)

print(count .. " cases passed")
