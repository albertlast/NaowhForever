-- Run with Lua 5.1 from the repository root: Decline Requests turns down duels and party invites
-- (NaowhForever-data #816), lets friends, guild and Group Finder invites through, and is idle while off.
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local function Noop() end
local function Frame()
    local f = { scripts = {}, events = {} }
    setmetatable(f, { __index = function() return Noop end })
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterAllEvents() self.events = {} end
    return f
end

local settings = { enabled = true, declineRequests = false, declineDuels = true, declineInvites = true,
    declineAllowKnown = true }
local S = { Get = function(k) return settings[k] end }
function S.Set(k, v) settings[k] = v end

local created, calls = {}, {}
local friends = { ["Player-1-FRIEND"] = true }
local guild = { Guildie = true }
local gamepad = false
local secret = {}
local ns = { QoLSettings = S, OnApply = Noop, GamepadStandDown = function() return gamepad end,
    Shared = { Settings = { Page = function() return { Card = Noop } end } } }
local env = setmetatable({ _G = { NaowhForever = ns },
    CreateFrame = function()
        local f = Frame()
        created[#created + 1] = f
        return f
    end,
    hooksecurefunc = function(t, key, fn)
        local was = t[key]
        t[key] = function(...) was(...) fn(...) end
    end,
    CancelDuel = function() calls[#calls + 1] = "CancelDuel" end,
    DeclineGroup = function() calls[#calls + 1] = "DeclineGroup" end,
    StaticPopup_Hide = function(which) calls[#calls + 1] = "hide " .. which end,
    C_FriendList = { IsFriend = function(guid) return friends[guid] == true end,
        GetFriendInfo = function(name) return name == "Pal" and {} or nil end },
    C_BattleNet = { GetGameAccountInfoByGUID = function() return nil end,
        GetFriendNumGameAccounts = function() return 2 end,
        GetFriendGameAccountInfo = function(_, j)
            if j == 1 then return { isOnline = true, wowProjectID = 1, characterName = "Elsewhere" } end
            return { isOnline = true, wowProjectID = 99, characterName = "Bnetpal" }
        end },
    BNGetNumFriends = function() return 1 end, WOW_PROJECT_ID = 99,
    IsInGuild = function() return true end,
    Ambiguate = function(name) return (name:gsub("%-Home$", "")) end,
    issecretvalue = function(v) return secret[v] == true end,
    C_GuildInfo = { MemberExistsByName = function(name) return guild[name] == true end },
}, { __index = _G })
local chunk = assert(loadfile("NaowhForever_QoL/Questing/DeclineRequests.lua"))
setfenv(chunk, env)
chunk()

local events, boot = created[1], created[2]
boot.scripts.OnEvent()
check("off, it listens to nothing", next(events.events) == nil)
S.Set("declineRequests", true)
check("on, it listens for duels and party invites", events.events.DUEL_REQUESTED and events.events.PARTY_INVITE_REQUEST)

local function Fire(...)
    calls = {}
    events.scripts.OnEvent(events, ...)
    return table.concat(calls, ",")
end

check("a stranger's duel is declined and its popup closed", Fire("DUEL_REQUESTED", "Stranger") == "CancelDuel,hide DUEL_REQUESTED")
check("a stranger's invite is declined and its popup closed",
    Fire("PARTY_INVITE_REQUEST", "Stranger", false, false, false, true, false, false, "Player-1-X") == "DeclineGroup,hide PARTY_INVITE")
check("a friend's invite comes through", Fire("PARTY_INVITE_REQUEST", "Friend", false, false, false, true, false, false,
    "Player-1-FRIEND") == "")
check("a friend's duel comes through", Fire("DUEL_REQUESTED", "Pal") == "")
check("a guild member's duel comes through", Fire("DUEL_REQUESTED", "Guildie") == "")
check("a guild member named with your realm comes through", Fire("PARTY_INVITE_REQUEST", "Guildie-Home", false, false,
    false, true, false, false, "Player-1-G") == "")
secret["Player-1-FRIEND"] = true
check("a secret inviter GUID is not read", Fire("PARTY_INVITE_REQUEST", "Friend", false, false, false, true, false, false,
    "Player-1-FRIEND") == "DeclineGroup,hide PARTY_INVITE")
secret["Player-1-FRIEND"] = nil
check("a Battle.net friend's duel comes through, by their Forever character's name",
    Fire("DUEL_REQUESTED", "Bnetpal-Realm") == "")
check("a name only on another game's account is no Battle.net friend here",
    Fire("DUEL_REQUESTED", "Elsewhere") ~= "")
check("a Group Finder invite with roles comes through",
    Fire("PARTY_INVITE_REQUEST", "Leader", true, false, true, true, false, false, "Player-1-Y") == "")
S.Set("declineAllowKnown", false)
check("with Allow Friends and Guild off, a friend's invite is declined too",
    Fire("PARTY_INVITE_REQUEST", "Friend", false, false, false, true, false, false, "Player-1-FRIEND") ~= "")
S.Set("declineDuels", false)
check("Decline Duels off lets duels through", Fire("DUEL_REQUESTED", "Stranger") == "")
S.Set("declineInvites", false)
check("Decline Party Invites off lets invites through",
    Fire("PARTY_INVITE_REQUEST", "Stranger", false, false, false, true, false, false, "Player-1-X") == "")
S.Set("declineRequests", false)
check("turned off, it stops listening", next(events.events) == nil)
gamepad = true
S.Set("declineRequests", true)
check("under the Gamepad interface style it stays off", next(events.events) == nil)

print(("test-decline-requests: %d checks passed"):format(checks))
