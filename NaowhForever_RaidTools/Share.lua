-- Share.lua: the raid leader's boss reminders sent to the raid on Send, a ready check or a pull timer, and asked for by raiders who join later (RT.Share).
local ns = _G.NaowhForever

local RT = ns.RaidTools
local S = RT.Settings
local Alerts = RT.Alerts

local PREFIX = "NaowhRaidTools"
local VERSION = "1"
local SEND, ASK = "S", "A"
local CHANNEL = "RAID"
local CHUNK = 200
local MAX_CHUNKS = 120
local MAX_TEXT = 200000
local GAP, RETRY = 0.2, 1
local MAX_TRIES = 5
local RESEND_AFTER = 300
local ANSWER_GAP, ASK_GAP = 10, 30
local ASK_DELAY = 3
local STALE = 60
local ASSIST = 1
local HEAD = "%s %s %d %d %d "
local PARSE = "^(%d+) (%a) (%d+) (%d+) (%d+) (.*)$"
local ASK_TEXT = VERSION .. " " .. ASK .. " 0 0 0 "

local TEXT_SENT = "Sending %d boss reminders to the raid."
local TEXT_NOTHING = "You have no boss reminders to send."
local TEXT_NOT_LEAD = "Only the raid leader or an assistant can send boss reminders."
local TEXT_NOT_RAID = "You are not in a raid."
local TEXT_LOCKED = "The game is not passing addon messages right now: send again after the fight."
local TEXT_GOT = "%d boss reminders from %s."
local TEXT_CLEARED = "Boss reminders from the raid leader cleared."
local TEXT_NONE = "No boss reminders received from a raid leader yet."
local TEXT_FROM = "From %s, %s, %d reminders:"

local Share = {}
RT.Share = Share

local events
local queue, sending = {}, false
local lastSent, lastSentAt = nil, 0
local lastAnswer, lastAsk = 0, 0
local partial = {}
local wasInRaid = false

local function Codec()
    return LibStub("LibDeflate")
end

local function First(name)
    return RT.BareName(name):match("^%S+")
end

local function Rank(sender)
    local who = First(sender)
    for _, member in ipairs(RT.Roster()) do
        if member.first == who then return member.rank end
    end
    return 0
end

local function Pack()
    local list = Alerts.List()
    if #list == 0 then return nil, 0 end
    local text = Alerts.Export(list)
    local LD = Codec()
    return LD:EncodeForWoWAddonChannel(LD:CompressDeflate(text)), #list, LD:Adler32(text)
end

local function Pump()
    local message = queue[1]
    if not message then
        sending = false
        return
    end
    local result = C_ChatInfo.SendAddonMessage(PREFIX, message.text, CHANNEL)
    if result == nil or result == Enum.SendAddonMessageResult.Success then
        table.remove(queue, 1)
        C_Timer.After(GAP, Pump)
    elseif message.tries < MAX_TRIES then
        message.tries = message.tries + 1
        C_Timer.After(RETRY, Pump)
    else
        wipe(queue)
        sending = false
    end
end

local function Queue(packed, id)
    local count = math.ceil(#packed / CHUNK)
    if count > MAX_CHUNKS then return false end
    wipe(queue)
    for i = 1, count do
        local head = HEAD:format(VERSION, SEND, id, i, count)
        queue[i] = { text = head .. packed:sub((i - 1) * CHUNK + 1, i * CHUNK), tries = 0 }
    end
    if not sending then
        sending = true
        Pump()
    end
    return true
end

local function Ready(loud)
    local why
    if not IsInRaid() then
        why = TEXT_NOT_RAID
    elseif not RT.CanLead() then
        why = TEXT_NOT_LEAD
    elseif C_ChatInfo.InChatMessagingLockdown() then
        why = TEXT_LOCKED
    end
    if why and loud then RT.Print(why) end
    return why == nil
end

function Share.Send(loud)
    if not Ready(loud) then return end
    local packed, count, id = Pack()
    if not packed then
        if loud then RT.Print(TEXT_NOTHING) end
        return
    end
    if not loud and id == lastSent and GetTime() - lastSentAt < RESEND_AFTER then return end
    if not Queue(packed, id) then return end
    lastSent, lastSentAt = id, GetTime()
    if loud then RT.Print(TEXT_SENT:format(count)) end
end

local function Store(text, id, sender)
    local alerts = {}
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        local alert = Alerts.Parse(line)
        if alert then alerts[#alerts + 1] = alert end
    end
    RT.Data().shared = { from = sender:match("^[^%-]+") or sender, at = time(), id = id, alerts = alerts }
    RT.Print(TEXT_GOT:format(#alerts, RT.Data().shared.from))
    RT.Fire("SharedChanged")
end

local function Finish(sender, part)
    partial[sender] = nil
    local LD = Codec()
    local compressed = LD:DecodeForWoWAddonChannel(table.concat(part.chunks))
    local text = compressed and LD:DecompressDeflate(compressed)
    if type(text) ~= "string" or #text > MAX_TEXT or LD:Adler32(text) ~= part.id then return end
    Store(text, part.id, sender)
end

local function OnChunk(sender, id, index, count, data)
    if count < 1 or count > MAX_CHUNKS or index < 1 or index > count then return end
    local shared = RT.Data().shared
    if shared and shared.id == id then return end
    local part = partial[sender]
    if not part or part.id ~= id or GetTime() - part.at > STALE then
        part = { id = id, count = count, got = 0, chunks = {}, at = GetTime() }
        partial[sender] = part
    end
    if part.count ~= count or part.chunks[index] then return end
    part.chunks[index] = data
    part.got = part.got + 1
    if part.got == count then Finish(sender, part) end
end

local function OnAsk()
    if not UnitIsGroupLeader("player") or GetTime() - lastAnswer < ANSWER_GAP then return end
    lastAnswer = GetTime()
    lastSent = nil
    Share.Send(false)
end

local function Ask()
    if not IsInRaid() or GetTime() - lastAsk < ASK_GAP or C_ChatInfo.InChatMessagingLockdown() then return end
    lastAsk = GetTime()
    C_ChatInfo.SendAddonMessage(PREFIX, ASK_TEXT, CHANNEL)
end

local function OnMessage(text, channel, sender)
    if channel ~= CHANNEL or issecretvalue(sender) or issecretvalue(text) then return end
    if First(sender) == First(UnitName("player")) then return end
    local version, kind, id, index, count, data = text:match(PARSE)
    if version ~= VERSION then return end
    if kind == ASK then return OnAsk() end
    if kind ~= SEND or Rank(sender) < ASSIST then return end
    OnChunk(sender, tonumber(id), tonumber(index), tonumber(count), data)
end

local function OnRoster()
    local inRaid = IsInRaid()
    if inRaid and not wasInRaid then C_Timer.After(ASK_DELAY, Ask) end
    wasInRaid = inRaid
end

local function OnEvent(_, event, ...)
    if event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if prefix == PREFIX then OnMessage(text, channel, sender) end
    elseif event == "READY_CHECK" or event == "START_PLAYER_COUNTDOWN" then
        if UnitIsGroupLeader("player") then Share.Send(false) end
    else
        OnRoster()
    end
end

function Share.Clear()
    RT.Data().shared = nil
    RT.Print(TEXT_CLEARED)
    RT.Fire("SharedChanged")
end

function Share.Text()
    local shared = RT.Data().shared
    if not shared then return TEXT_NONE end
    return TEXT_FROM:format(shared.from, date("%Y-%m-%d %H:%M", shared.at), #shared.alerts) .. "\n"
        .. Alerts.Export(shared.alerts)
end

local function Apply()
    if not (RT.On() and S.Get("share")) then
        if events then events:UnregisterAllEvents() end
        wipe(queue)
        wipe(partial)
        wasInRaid = false
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    events:RegisterEvent("CHAT_MSG_ADDON")
    events:RegisterEvent("READY_CHECK")
    events:RegisterEvent("START_PLAYER_COUNTDOWN")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    OnRoster()
end

hooksecurefunc(S, "Set", function(key)
    if key == "enabled" or key == "share" then Apply() end
end)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)
