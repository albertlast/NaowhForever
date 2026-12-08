-- RunSync.lua: Follow the Group Leader's Run: the leader's first pull and instance reset, sent to the group and taken by each member's run (J.RunSync).
local ns = _G.NaowhForever

local J = ns.Journal
local S = J.Settings
local Runs = J.Runs
local Kills = J.Kills

local PREFIX = "NaowhJournal"
local VERSION = "T"
local PULL, RESET = "S", "R"
local PULL_FORMAT = "T S %s %s %d"
local RESET_FORMAT = "T R %s"
local MESSAGE_PARTS = 5
local GUID_PATTERN = "^Player%-%d+%-%x+$"
local TIME_PATTERN = "^%d+$"
local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local PARTY = { "party1", "party2", "party3", "party4" }
local LONGEST = 4 * 3600
local CLOCK_SLACK = 5

local frame, prefixed
local sentPull

local function On()
    return S.Get("enabled") == true and S.Get("runSync") == true and Runs.On()
end

local function Channel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

local function Send(text)
    local channel = Channel()
    if not channel or C_ChatInfo.InChatMessagingLockdown() then return false end
    local result = C_ChatInfo.SendAddonMessage(PREFIX, text, channel)
    return result == nil or result == Enum.SendAddonMessageResult.Success
end

local function Leading()
    return IsInGroup() and UnitIsGroupLeader("player")
end

local function LeaderGUID()
    for i = 1, math.min(GetNumSubgroupMembers(), #PARTY) do
        local unit = PARTY[i]
        if UnitIsGroupLeader(unit) then
            local guid = UnitGUID(unit)
            if guid and not issecretvalue(guid) then return guid end
        end
    end
end

local function OnRuns()
    if not (On() and Leading()) then return end
    local run = Runs.Open()
    local pulled = run and not run.waiting and run.pulled
    if not pulled or pulled == sentPull then return end
    local mine = UnitGUID("player")
    if mine and Send(PULL_FORMAT:format(mine, run.dungeon, pulled - time() + GetServerTime())) then sentPull = pulled end
end

local function OnReset()
    if not (On() and Leading()) then return end
    local mine = UnitGUID("player")
    if mine then Send(RESET_FORMAT:format(mine)) end
end

local function OnPull(key, at)
    if not (key and at and at:find(TIME_PATTERN)) then return end
    local pulled = tonumber(at) - GetServerTime() + time()
    if pulled > time() + CLOCK_SLACK or time() - pulled > LONGEST then return end
    Runs.FollowPull(key, math.min(pulled, time()))
end

local function OnMessage(text, sender, channel)
    local version, kind, from, key, at = strsplit(" ", text, MESSAGE_PARTS)
    if version ~= VERSION or not (from and from:find(GUID_PATTERN)) then return end
    if from ~= LeaderGUID() or not ns.SenderIs(sender, channel, from) then return end
    if kind == PULL then
        OnPull(key, at)
    elseif kind == RESET then
        Kills.Reset()
    end
end

local function OnEvent(_, event, prefix, text, channel, sender)
    if event == "GROUP_ROSTER_UPDATE" then
        sentPull = nil
        if IsInGroup() then frame:RegisterEvent("CHAT_MSG_ADDON") else frame:UnregisterEvent("CHAT_MSG_ADDON") end
        return
    end
    if issecretvalue(prefix) or prefix ~= PREFIX then return end
    if issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender) then return end
    if GROUP_CHANNELS[channel] then OnMessage(text, sender, channel) end
end

local RunSync = {}
J.RunSync = RunSync

function RunSync.On()
    return On()
end

local function Sync()
    local on = On()
    if not (on or frame) then return end
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", OnEvent)
    end
    if not on then
        frame:UnregisterAllEvents()
        sentPull = nil
        return
    end
    if not prefixed then
        prefixed = true
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    if IsInGroup() then frame:RegisterEvent("CHAT_MSG_ADDON") end
end

local function OnSettingChanged(key)
    if key == "enabled" or key == "runSync" or key == "runPanel" then Sync() end
end

Runs.OnChange(OnRuns)
Kills.OnReset(OnReset)
S.OnChange(OnSettingChanged)
ns.OnApply(Sync)
