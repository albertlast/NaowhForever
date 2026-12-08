-- PartyQuests.lua: Party Quest Grid's rules: where each group member stands on a dungeon's quests, from the game and from the members with Naowh Forever (J.PartyQuests).
local ns = _G.NaowhForever

local J = ns.Journal
local S = J.Settings
local Quests = J.Quests
local ID = J.C.QUEST.ID

local PREFIX = "NaowhJournal"
local VERSION = "P"
local ASK, STATE = "A", "S"
local ASK_FORMAT = "P A %s %s"
local STATE_FORMAT = "P S %s %s %d "
local STATE_PARTS = 6
local CODE_FORMAT = "%s%d"
local EACH_CODE = "^(%u)(%d+)$"
local EACH_PIECE = "([^,]*),"
local NONE_CODE = "-"
local CODE_JOIN = ","
local GUID_PATTERN = "^Player%-%d+%-%x+$"
local PART_PATTERN = "^%d+$"
local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local PARTY = { "party1", "party2", "party3", "party4" }
local CODE_OF = { active = "H", ready = "R", done = "D", pickup = "P", next = "P" }
local STATE_OF = { H = "active", R = "ready", D = "done", P = "pickup" }
local MESSAGE_MAX = 250
local MAX_CODES, MAX_PARTS = 200, 8
local ASK_DELAY = 1
local ANSWER_GAP = 2
local WATCH = 300
local REDRAW_DELAY = 0.2

local frame, prefixed
local wanted, wantedAt, asked
local askPending, redrawPending
local states, answered = {}, {}
local codes = {}

local function On()
    return S.Get("enabled") == true and S.Get("partyQuests") == true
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

local function Watching()
    return wanted ~= nil and GetTime() - wantedAt < WATCH
end

local function Ask()
    askPending = false
    if not (On() and Watching() and IsInGroup()) then return end
    local mine = UnitGUID("player")
    if mine and Send(ASK_FORMAT:format(mine, wanted.key)) then asked = wanted end
end

local function AskSoon()
    if askPending then return end
    askPending = true
    C_Timer.After(ASK_DELAY, Ask)
end

local function Redraw()
    redrawPending = false
    if ns.RedrawJournalWindow then ns.RedrawJournalWindow() end
end

local function RedrawSoon()
    if redrawPending then return end
    redrawPending = true
    C_Timer.After(REDRAW_DELAY, Redraw)
end

local function InParty(guid)
    for i = 1, math.min(GetNumSubgroupMembers(), #PARTY) do
        local unit = UnitGUID(PARTY[i])
        if unit and not issecretvalue(unit) and unit == guid then return true end
    end
    return false
end

local function MyCodes(dungeon)
    wipe(codes)
    for _, quest in ipairs(dungeon.quests.quests) do
        local code = Quests.ForMe(quest) and CODE_OF[Quests.Kind(quest)]
        if code then codes[#codes + 1] = CODE_FORMAT:format(code, quest[ID]) end
    end
    return codes
end

local function Answer(dungeon)
    local mine = UnitGUID("player")
    if not mine then return end
    local list = MyCodes(dungeon)
    local part, body = 1, ""
    local room = MESSAGE_MAX - #STATE_FORMAT:format(mine, dungeon.key, MAX_PARTS)
    for i = 1, #list do
        if body ~= "" and #body + #list[i] + 1 > room then
            if not Send(STATE_FORMAT:format(mine, dungeon.key, part) .. body) then return end
            part, body = part + 1, ""
        end
        body = body == "" and list[i] or body .. CODE_JOIN .. list[i]
    end
    Send(STATE_FORMAT:format(mine, dungeon.key, part) .. (body == "" and NONE_CODE or body))
end

local function OnAsk(from, key)
    local dungeon = J.Get(key)
    if not (dungeon and dungeon.quests) then return end
    local now = GetTime()
    local last = answered[from]
    if last and last.key == key and now - last.at < ANSWER_GAP then return end
    answered[from] = { key = key, at = now }
    Answer(dungeon)
end

local function Read(state, body)
    if body == NONE_CODE then return true end
    local n = 0
    for _ in pairs(state.codes) do n = n + 1 end
    for piece in (body .. CODE_JOIN):gmatch(EACH_PIECE) do
        local code, id = piece:match(EACH_CODE)
        if not STATE_OF[code] then return false end
        id = tonumber(id)
        if not state.codes[id] then n = n + 1 end
        if n > MAX_CODES then return false end
        state.codes[id] = STATE_OF[code]
    end
    return true
end

local function OnState(from, key, part, body)
    if not (part and part:find(PART_PATTERN) and J.Get(key)) then return end
    part = tonumber(part)
    if part < 1 or part > MAX_PARTS then return end
    local state = states[from]
    if part == 1 then
        state = state or { codes = {} }
        state.key = key
        wipe(state.codes)
        states[from] = state
    elseif not (state and state.key == key) then
        return
    end
    if not Read(state, body) then
        states[from] = nil
        return
    end
    if wanted and wanted.key == key then RedrawSoon() end
end

local function OnMessage(text, sender, channel)
    local version, kind, from, key, part, body = strsplit(" ", text, STATE_PARTS)
    if version ~= VERSION or not key then return end
    if from == UnitGUID("player") or not from:find(GUID_PATTERN) then return end
    if not (ns.SenderIs(sender, channel, from) and InParty(from)) then return end
    if kind == ASK then
        OnAsk(from, key)
    elseif kind == STATE and body then
        OnState(from, key, part, body)
    end
end

local function Prune()
    local joined = false
    for guid in pairs(states) do
        if not InParty(guid) then states[guid], answered[guid] = nil, nil end
    end
    for i = 1, math.min(GetNumSubgroupMembers(), #PARTY) do
        local guid = UnitGUID(PARTY[i])
        if guid and not issecretvalue(guid) and not states[guid] then joined = true end
    end
    return joined
end

local function Listen()
    if IsInGroup() then
        frame:RegisterEvent("CHAT_MSG_ADDON")
        frame:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
        return
    end
    frame:UnregisterEvent("CHAT_MSG_ADDON")
    frame:UnregisterEvent("UNIT_QUEST_LOG_CHANGED")
    wipe(states)
    wipe(answered)
    asked = nil
end

local function OnEvent(_, event, prefix, text, channel, sender)
    if event == "GROUP_ROSTER_UPDATE" then
        Listen()
        if Prune() and Watching() then AskSoon() end
        return
    end
    if event == "UNIT_QUEST_LOG_CHANGED" then
        if prefix ~= "player" and Watching() then AskSoon() end
        return
    end
    if issecretvalue(prefix) or prefix ~= PREFIX then return end
    if issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender) then return end
    if GROUP_CHANNELS[channel] then OnMessage(text, sender, channel) end
end

local PartyQuests = {}
J.PartyQuests = PartyQuests

function PartyQuests.On()
    return On()
end

function PartyQuests.Want(dungeon)
    if not (On() and dungeon.quests and IsInGroup()) then return end
    wantedAt = GetTime()
    if dungeon == wanted and asked == wanted then return end
    wanted = dungeon
    AskSoon()
end

function PartyQuests.Cell(unit, quest, dungeon)
    if unit == "player" then
        local state = Quests.ForMe(quest) and STATE_OF[CODE_OF[Quests.Kind(quest)]]
        return state or "none"
    end
    local guid = UnitGUID(unit)
    if not guid or issecretvalue(guid) then return "unknown" end
    local onIt = Quests.UnitOnQuest(unit, quest, Quests.LoggedID(quest))
    local state = states[guid]
    if not (state and state.key == dungeon.key) then return onIt and "active" or "unknown" end
    local code = state.codes[quest[ID]]
    if onIt and (code == nil or code == "pickup") then return "active" end
    return code or "none"
end

function PartyQuests.Synced(unit, dungeon)
    local guid = UnitGUID(unit)
    local state = guid and not issecretvalue(guid) and states[guid]
    return state and state.key == dungeon.key or false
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
        wipe(states)
        wipe(answered)
        wanted, asked = nil, nil
        return
    end
    if not prefixed then
        prefixed = true
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    Listen()
end

local function OnSettingChanged(key)
    if key == "enabled" or key == "partyQuests" then Sync() end
end

S.OnChange(OnSettingChanged)
ns.OnApply(Sync)
