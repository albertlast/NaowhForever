-- GuildCrafters.lua: Guild Crafters, the recipes your guild's Naowh Forever players know, shared over guild addon messages and kept per guild (P.GuildCrafters).
local ns = _G.NaowhForever

local P = ns.Professions
local S = P.Settings
local SKILL_LINE_INDEX = P.C.SKILL_LINE_INDEX

local PREFIX = "NaowhCraft"
local STORE = "profGuildCrafters"
local GUILD, WHISPER = "GUILD", "WHISPER"
local CHANNELS = { GUILD = true, WHISPER = true }
local ASK_FORMAT = "1 ? %s"
local ASK_PATTERN = "^1 %? (Player%-%d+%-%x+)$"
local LIST_FORMAT = "1 L %s %s %d %d %s"
local LIST_PATTERN = "^1 L (Player%-%d+%-%x+) (%w+) (%d+) (%d+) ([%w,]*)$"
local EACH_ID = "[^,]+"
local ID_JOIN = ","
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local BASE = 36
local MAX_DIGITS = 6
local HASH_MUL, HASH_MOD = 31, 2147483647
local MESSAGE_MAX = 250
local MAX_TEXT, MAX_SENDER = 255, 64
local MAX_PARTS, MAX_IDS = 60, 2000
local QUEUE_MAX, PENDING_MAX, ASKERS_MAX = 200, 60, 200
local SEND_GAP, SETTLE_DELAY, LEARN_DELAY, ROSTER_DELAY = 1, 10, 5, 5
local ANSWER_GAP, ASK_GAP = 60, 60
local ANSWER_SPREAD, ANSWER_TENTHS = 30, 10
local NAME_PART = "^([^%-]+)"
local KEY_JOIN = "-"
local EVENTS = { "CHAT_MSG_ADDON", "NEW_RECIPE_LEARNED", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE",
    "PLAYER_REGEN_ENABLED" }

local events, prefixed, retry, listening, held, asked, lastAsk, pumpGen, learnGen, rosterGen
local gen = 0
local own, parts, queue, kept = {}, {}, {}, {}
local ownStamp, sentStamp
local pending, pendingCount, pendingSeq = {}, 0, 0
local answered, answeredCount = {}, 0
local online, classOf = {}, {}
local listeners = {}
local bySpell, madeBy, taughtBy, recipeOf, lineOf, sorting
local seen, EMPTY = {}, {}

local GuildCrafters = {}
P.GuildCrafters = GuildCrafters

local function Secret(v)
    return issecretvalue and issecretvalue(v)
end

local function Readable(v)
    return type(v) == "string" and v ~= "" and not Secret(v)
end

local function On()
    return P.On() and S.Get("guildCrafters") == true
end

local function MyGUID()
    local guid = UnitGUID("player")
    if Readable(guid) then return guid end
end

local function GuildKey()
    if not IsInGuild() then return end
    local name = GetGuildInfo("player")
    local realm = ns.RealmName()
    if not (Readable(name) and realm) then return end
    return name .. KEY_JOIN .. realm
end

local function Members(make)
    local key = GuildKey()
    if not key then return end
    local account = ns.AccountSettings()
    local all = account[STORE]
    if type(all) ~= "table" then
        if not make then return end
        all = {}
        account[STORE] = all
    end
    local members = all[key]
    if type(members) ~= "table" then
        if not make then return end
        members = {}
        all[key] = members
    end
    return members
end

local function Changed()
    bySpell = nil
    for i = 1, #listeners do listeners[i]() end
end

local function Base36(n)
    local s = ""
    repeat
        local d = n % BASE
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / BASE
    until n == 0
    return s
end

local function ReadOwn()
    wipe(own)
    for _, index in pairs({ GetProfessions() }) do
        local line = select(SKILL_LINE_INDEX, GetProfessionInfo(index))
        local data = line and ns.RecipeData[line]
        if data then
            for _, r in ipairs(data.recipes) do
                if ns.RecipeFinder.Learned(r.spell) then own[#own + 1] = r.spell end
            end
        end
    end
    table.sort(own)
    local hash, n = 0, 0
    for i = 1, #own do
        if own[i] ~= own[n] then
            n = n + 1
            own[n] = own[i]
            hash = (hash * HASH_MUL + own[n]) % HASH_MOD
        end
    end
    for i = #own, n + 1, -1 do own[i] = nil end
    ownStamp = Base36(hash)
end

local SendNext

local function Pump()
    if pumpGen == gen or not queue[1] then return end
    pumpGen = gen
    C_Timer.After(SEND_GAP, SendNext)
end

function SendNext()
    if pumpGen ~= gen then return end
    pumpGen = nil
    local m = queue[1]
    if not m then return end
    if InCombatLockdown() then
        held = true
        return
    end
    if not C_ChatInfo.InChatMessagingLockdown() then
        local result = C_ChatInfo.SendAddonMessage(PREFIX, m.text, m.channel, m.target)
        if not retry[result] then table.remove(queue, 1) end
    end
    Pump()
end

local function Push(channel, target, text)
    if #queue >= QUEUE_MAX then return false end
    queue[#queue + 1] = { channel = channel, target = target, text = text }
    return true
end

local function Enqueue(channel, target)
    local guid = MyGUID()
    if not (guid and ownStamp) then return end
    wipe(parts)
    local room = MESSAGE_MAX - #LIST_FORMAT:format(guid, ownStamp, MAX_PARTS, MAX_PARTS, "")
    local body = ""
    for i = 1, #own do
        local id = Base36(own[i])
        if #body + #id + 1 > room then
            parts[#parts + 1] = body
            body = ""
        end
        body = body == "" and id or body .. ID_JOIN .. id
    end
    parts[#parts + 1] = body
    if #parts > MAX_PARTS or #queue + #parts > QUEUE_MAX then return end
    for i = 1, #parts do Push(channel, target, LIST_FORMAT:format(guid, ownStamp, i, #parts, parts[i])) end
    Pump()
end

local function Broadcast()
    if not IsInGuild() then return end
    wipe(kept)
    for _, m in ipairs(queue) do
        if m.channel ~= GUILD or m.text:match(ASK_PATTERN) then kept[#kept + 1] = m end
    end
    wipe(queue)
    for i = 1, #kept do queue[i] = kept[i] end
    sentStamp = ownStamp
    Enqueue(GUILD)
end

local function Ask()
    local guid = MyGUID()
    local now = GetTime()
    if not (guid and IsInGuild()) or (lastAsk and now - lastAsk < ASK_GAP) then return false end
    if not Push(GUILD, nil, ASK_FORMAT:format(guid)) then return false end
    lastAsk = now
    Pump()
    return true
end

local function Start()
    if not (listening and IsInGuild()) then return end
    asked = true
    ReadOwn()
    Broadcast()
    Ask()
end

local function Settled(sent)
    if sent ~= gen then return end
    Start()
end

local function Learned(sent)
    if sent ~= learnGen then return end
    learnGen = nil
    ReadOwn()
    if ownStamp ~= sentStamp then Broadcast() end
end

local function ReadRoster(sent)
    if sent ~= rosterGen then return end
    rosterGen = nil
    wipe(online)
    wipe(classOf)
    local total = GetNumGuildMembers()
    local read = 0
    for i = 1, total do
        local _, _, _, _, _, _, _, _, isOnline, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if Readable(guid) then
            read = read + 1
            online[guid] = isOnline and true or false
            classOf[guid] = Readable(class) and class or nil
        end
    end
    local members = Members()
    if members and total > 0 and read == total then
        for guid, m in pairs(members) do
            if online[guid] == nil then
                members[guid] = nil
            elseif type(m) == "table" and not m.class then
                m.class = classOf[guid]
            end
        end
    end
    Changed()
end

local function RosterSoon()
    if rosterGen then return end
    rosterGen = gen
    local sent = gen
    C_Timer.After(ROSTER_DELAY, function() ReadRoster(sent) end)
end

local function Answer(asker, sender)
    local now = GetTime()
    local last = answered[asker]
    if last and now - last < ANSWER_GAP then return end
    if not last then
        if answeredCount >= ASKERS_MAX then
            wipe(answered)
            answeredCount = 0
        end
        answeredCount = answeredCount + 1
    end
    answered[asker] = now
    local sent = gen
    C_Timer.After(math.random(1, ANSWER_SPREAD) / ANSWER_TENTHS, function()
        if sent == gen then Enqueue(WHISPER, sender) end
    end)
end

local function Decode(p)
    local spells = {}
    for i = 1, p.total do
        for id in p.parts[i]:gmatch(EACH_ID) do
            local n = #id <= MAX_DIGITS and tonumber(id, BASE)
            if not n or #spells >= MAX_IDS then return end
            spells[#spells + 1] = n
        end
    end
    return spells
end

local function OnList(guid, stamp, index, total, ids, sender)
    index, total = tonumber(index), tonumber(total)
    if index < 1 or index > total or total > MAX_PARTS then return end
    if not ns.SenderIs(sender, GUILD, guid) then return end
    local members = Members(true)
    if not members then return end
    local known = members[guid]
    if type(known) == "table" and known.stamp == stamp then return end
    local p = pending[guid]
    if not p or p.stamp ~= stamp or p.total ~= total then
        if not p then
            if pendingCount >= PENDING_MAX then
                local oldest
                for g, q in pairs(pending) do
                    if not oldest or q.seq < pending[oldest].seq then oldest = g end
                end
                pending[oldest] = nil
            else
                pendingCount = pendingCount + 1
            end
        end
        pendingSeq = pendingSeq + 1
        p = { stamp = stamp, total = total, got = 0, parts = {}, seq = pendingSeq }
        pending[guid] = p
    end
    if p.parts[index] then return end
    p.parts[index], p.got = ids, p.got + 1
    if p.got < total then return end
    pending[guid], pendingCount = nil, pendingCount - 1
    local spells = Decode(p)
    if not spells then return end
    members[guid] = { name = sender:match(NAME_PART) or sender, class = classOf[guid], stamp = stamp,
        spells = spells }
    Changed()
end

local function OnMessage(text, channel, sender)
    if #text > MAX_TEXT or #sender > MAX_SENDER then return end
    local me = MyGUID()
    local asker = text:match(ASK_PATTERN)
    if asker then
        if channel == GUILD and asker ~= me and ownStamp and ns.SenderIs(sender, channel, asker) then
            Answer(asker, sender)
        end
        return
    end
    local guid, stamp, index, total, ids = text:match(LIST_PATTERN)
    if guid and guid ~= me then OnList(guid, stamp, index, total, ids, sender) end
end

local function OnEvent(_, event, prefix, text, channel, sender)
    if event == "CHAT_MSG_ADDON" then
        if Secret(prefix) or prefix ~= PREFIX then return end
        if not (Readable(text) and Readable(channel) and Readable(sender)) or not CHANNELS[channel] then return end
        OnMessage(text, channel, sender)
    elseif event == "NEW_RECIPE_LEARNED" then
        if learnGen == gen then return end
        learnGen = gen
        local sent = gen
        C_Timer.After(LEARN_DELAY, function() Learned(sent) end)
    elseif event == "GUILD_ROSTER_UPDATE" then
        RosterSoon()
    elseif event == "PLAYER_GUILD_UPDATE" then
        Changed()
        if not asked then Start() end
    elseif held then
        held = false
        Pump()
    end
end

local function Sync()
    local want = On() and true or false
    if want == (listening == true) then return end
    listening = want
    gen = gen + 1
    held, asked, learnGen, rosterGen = false, false, nil, nil
    wipe(queue)
    wipe(pending)
    pendingCount = 0
    if not want then
        if events then events:UnregisterAllEvents() end
        Changed()
        return
    end
    if not events then
        local result = Enum.SendAddonMessageResult
        retry = { [result.AddonMessageThrottle] = true, [result.ChannelThrottle] = true,
            [result.AddOnMessageLockdown] = true }
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    if not prefixed then
        prefixed = true
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    for i = 1, #EVENTS do events:RegisterEvent(EVENTS[i]) end
    if IsInGuild() then C_GuildInfo.GuildRoster() end
    local sent = gen
    C_Timer.After(SETTLE_DELAY, function() Settled(sent) end)
    Changed()
end

local function IndexData()
    madeBy, taughtBy, recipeOf, lineOf = {}, {}, {}, {}
    for line, data in pairs(ns.RecipeData) do
        for _, r in ipairs(data.recipes) do
            recipeOf[r.spell], lineOf[r.spell] = r, line
            if r.item then
                local list = madeBy[r.item] or {}
                madeBy[r.item] = list
                list[#list + 1] = r.spell
            end
            if r.recipe then taughtBy[r.recipe] = r.spell end
        end
    end
end

local function Index()
    if bySpell then return bySpell end
    bySpell = {}
    local members = Members()
    if not members then return bySpell end
    local me = MyGUID()
    for guid, m in pairs(members) do
        if guid ~= me and type(m) == "table" and type(m.spells) == "table" then
            for _, spell in ipairs(m.spells) do
                local list = bySpell[spell]
                if not list then
                    list = {}
                    bySpell[spell] = list
                end
                list[#list + 1] = guid
            end
        end
    end
    return bySpell
end

local function Before(a, b)
    local x, y = online[a] == true, online[b] == true
    if x ~= y then return x end
    return sorting[a].name < sorting[b].name
end

local function Sort(out)
    sorting = Members()
    if sorting then table.sort(out, Before) end
    sorting = nil
    return out
end

local function Add(out, spell)
    local list = spell and Index()[spell]
    if not list then return end
    for _, guid in ipairs(list) do
        if not seen[guid] then
            seen[guid] = true
            out[#out + 1] = guid
        end
    end
end

function GuildCrafters.On()
    return On()
end

function GuildCrafters.OnChange(fn)
    listeners[#listeners + 1] = fn
end

function GuildCrafters.Member(guid)
    local members = Members()
    return members and members[guid]
end

function GuildCrafters.Class(guid)
    local m = GuildCrafters.Member(guid)
    return classOf[guid] or (m and m.class)
end

function GuildCrafters.Online(guid)
    return online[guid]
end

function GuildCrafters.ForSpell(spell, out)
    wipe(out)
    wipe(seen)
    Add(out, spell)
    return Sort(out)
end

function GuildCrafters.ForItem(item, out)
    wipe(out)
    wipe(seen)
    if not madeBy then IndexData() end
    for _, spell in ipairs(madeBy[item] or EMPTY) do Add(out, spell) end
    Add(out, taughtBy[item])
    return Sort(out)
end

function GuildCrafters.Recipes(out)
    wipe(out)
    if not madeBy then IndexData() end
    for spell in pairs(Index()) do
        local r = recipeOf[spell]
        if r then out[#out + 1] = { spell = spell, r = r, line = lineOf[spell] } end
    end
    return out
end

function GuildCrafters.Refresh()
    if not listening then return false end
    if IsInGuild() then C_GuildInfo.GuildRoster() end
    return Ask()
end

S.OnChange(function(key)
    if key == "enabled" or key == "guildCrafters" then Sync() end
end)
ns.OnApply(Sync)
