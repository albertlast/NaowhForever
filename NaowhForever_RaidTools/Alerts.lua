-- Alerts.lua: boss reminders: stored per boss (by encounter ID, or by boss name until the raid data has its encounter), turned into reminders for the players they load for, matched to the boss's casts and emotes, and read or written as text.
local ns = _G.NaowhForever

local RT = ns.RaidTools

local TYPES = { text = "Text", bar = "Bar", icon = "Icon", circle = "Circle" }
local TRIGGERS = { pull = true, cast = true, emote = true }
local AURA_SOUNDS = { applied = true, removed = true }
local TAUNTS = { 355, 6795, 31789, 62124 }
local ALERT_TAG = "alert"
local NEW_NAME = "New reminder"
local COPY_SUFFIX = " copy"

local encounterOf = {}
local upgraded = false
for _, raid in ipairs(RT.Raids) do
    for _, boss in ipairs(raid.bosses) do
        if boss.encounter > 0 then encounterOf[boss.name] = boss.encounter end
    end
end

local Alerts = {}
RT.Alerts = Alerts

local function Trim(s)
    return (s:match("^%s*(.-)%s*$"))
end

local function Clean(value)
    return Trim((tostring(value):gsub("[;\r\n]", " ")))
end

local function Set(text)
    local set = {}
    for word in (text or ""):gmatch("[^,%s]+") do set[word] = true end
    return set
end

local function SetText(set)
    local words = {}
    for word in pairs(set) do words[#words + 1] = word end
    table.sort(words)
    return table.concat(words, ",")
end

local function Colour(text)
    local parts = {}
    for n in (text or ""):gmatch("%S+") do parts[#parts + 1] = tonumber(n) end
    if #parts < 3 then return nil end
    return { r = parts[1], g = parts[2], b = parts[3] }
end

function Alerts.Times(text)
    local times = {}
    for n in (text or ""):gmatch("[^,%s]+") do
        local m, s = n:match("^(%d+):(%d+%.?%d*)$")
        local time = m and m * 60 + s or tonumber(n)
        if time and time >= 0 then times[#times + 1] = time end
    end
    table.sort(times)
    return times
end

function Alerts.TimesText(times)
    return table.concat(times, ", ")
end

local function PhaseTimesText(phaseTimes)
    local parts = {}
    for phase, times in pairs(phaseTimes) do
        if #times > 0 then parts[#parts + 1] = phase .. "=" .. table.concat(times, ",") end
    end
    table.sort(parts)
    return table.concat(parts, "/")
end

local function PhaseTimes(text)
    local out = {}
    for phase, times in (text or ""):gmatch("(%d+)=([^/]*)") do out[tonumber(phase)] = Alerts.Times(times) end
    return out
end

function Alerts.Phases(text)
    local phases, seen = {}, {}
    for _, n in ipairs(Alerts.Times(text)) do
        if n >= 1 and n == math.floor(n) and not seen[n] then
            seen[n] = true
            phases[#phases + 1] = n
        end
    end
    if #phases == 0 then phases[1] = 1 end
    return phases
end

function Alerts.New()
    return {
        name = NEW_NAME, group = "", enabled = true, encounterID = 0, boss = "",
        type = "Text", text = "", lead = 8, sticky = 0, hideTimer = false, hideSwipe = false, ticks = {},
        taunt = false, glow = "",
        phases = { 1 }, times = {}, ownTimes = false, phaseTimes = {},
        tts = true, say = "", ttsTimer = 5, countdown = 0, sound = "",
        roles = {}, classes = {}, specs = {}, names = "",
        trigger = "pull", castID = 0, emote = "", casts = "", auraSound = "",
    }
end

function Alerts.Upgrade(alert)
    if alert.phase then
        alert.phases = { alert.phase }
        alert.phase = nil
    end
    for key, value in pairs(Alerts.New()) do
        if alert[key] == nil then alert[key] = value end
    end
end

function Alerts.TimesFor(alert, phase)
    if alert.ownTimes then return alert.phaseTimes[phase] or {} end
    return alert.times
end

function Alerts.SetPhases(alert, phases)
    if alert.ownTimes then
        local times = Alerts.TimesFor(alert, alert.phases[1])
        for _, phase in ipairs(phases) do
            if not alert.phaseTimes[phase] then alert.phaseTimes[phase] = { unpack(times) } end
        end
    end
    alert.phases = phases
end

function Alerts.SetTimes(alert, times)
    if alert.ownTimes then
        alert.phaseTimes[alert.phases[1]] = times
    else
        alert.times = times
    end
end

local function ColourText(c)
    return c and ("%s %s %s"):format(c.r, c.g, c.b) or ""
end

function Alerts.Line(alert)
    local parts = {
        "alert:" .. Clean(alert.name),
        "enc:" .. alert.encounterID,
        "boss:" .. Clean(alert.boss or ""),
        "on:" .. (alert.enabled and 1 or 0),
        "group:" .. Clean(alert.group),
        "type:" .. alert.type,
        "text:" .. Clean(alert.text),
        "spell:" .. (alert.spellID or ""),
        "lead:" .. alert.lead,
        "colour:" .. ColourText(alert.colour),
        "ink:" .. ColourText(alert.ink),
        "sticky:" .. alert.sticky,
        "notimer:" .. (alert.hideTimer and 1 or 0),
        "noswipe:" .. (alert.hideSwipe and 1 or 0),
        "ticks:" .. table.concat(alert.ticks, ","),
        "listicon:" .. (alert.listIcon or ""),
        "taunt:" .. (alert.taunt and 1 or 0),
        "glow:" .. Clean(alert.glow),
        "glowcolour:" .. ColourText(alert.glowColour),
        "ph:" .. table.concat(alert.phases, ","),
        "times:" .. table.concat(alert.times, ","),
        "own:" .. (alert.ownTimes and 1 or 0),
        "ptimes:" .. PhaseTimesText(alert.phaseTimes),
        "tts:" .. (alert.tts and 1 or 0),
        "say:" .. Clean(alert.say),
        "ttsat:" .. alert.ttsTimer,
        "count:" .. alert.countdown,
        "sound:" .. Clean(alert.sound),
        "roles:" .. SetText(alert.roles),
        "classes:" .. SetText(alert.classes),
        "specs:" .. SetText(alert.specs),
        "names:" .. Clean(alert.names),
        "when:" .. alert.trigger,
        "castid:" .. alert.castID,
        "emote:" .. Clean(alert.emote),
        "casts:" .. Clean(alert.casts),
        "dsound:" .. alert.auraSound,
    }
    return table.concat(parts, ";") .. ";"
end

function Alerts.Parse(line)
    if not line:find("^%s*alert:") then return nil end
    local fields = {}
    for part in line:gmatch("[^;]+") do
        local key, value = part:match("^%s*(%a+)%s*:%s*(.-)%s*$")
        if key then fields[key] = value end
    end
    local alert = Alerts.New()
    alert.name = fields.alert ~= "" and fields.alert or NEW_NAME
    alert.group = fields.group or ""
    alert.enabled = fields.on ~= "0"
    alert.encounterID = tonumber(fields.enc) or 0
    alert.boss = fields.boss or ""
    alert.type = TYPES[(fields.type or ""):lower()] or "Text"
    alert.text = fields.text or ""
    alert.spellID = tonumber(fields.spell)
    alert.lead = tonumber(fields.lead) or alert.lead
    alert.colour = Colour(fields.colour)
    alert.ink = Colour(fields.ink)
    alert.sticky = tonumber(fields.sticky) or 0
    alert.hideTimer = fields.notimer == "1"
    alert.hideSwipe = fields.noswipe == "1"
    alert.ticks = Alerts.Times(fields.ticks)
    alert.listIcon = tonumber(fields.listicon)
    alert.taunt = fields.taunt == "1"
    alert.glow = fields.glow or ""
    alert.glowColour = Colour(fields.glowcolour)
    alert.phases = Alerts.Phases(fields.ph)
    alert.times = Alerts.Times(fields.times)
    alert.ownTimes = fields.own == "1"
    alert.phaseTimes = PhaseTimes(fields.ptimes)
    alert.sound = fields.sound or ""
    alert.specs = Set(fields.specs)
    alert.tts = fields.tts ~= "0"
    alert.say = fields.say or ""
    alert.ttsTimer = tonumber(fields.ttsat) or alert.ttsTimer
    alert.countdown = tonumber(fields.count) or 0
    alert.roles = Set(fields.roles)
    alert.classes = Set(fields.classes)
    alert.names = fields.names or ""
    alert.trigger = TRIGGERS[fields.when or ""] and fields.when or "pull"
    alert.castID = tonumber(fields.castid) or 0
    alert.emote = fields.emote or ""
    alert.casts = fields.casts or ""
    alert.auraSound = AURA_SOUNDS[fields.dsound or ""] and fields.dsound or ""
    return alert
end

function Alerts.Loads(alert, me)
    if next(alert.roles) then
        local role = me.role == "damager" and "dps" or me.role
        if not (alert.roles[role or ""] or alert.roles[me.range or ""]) then return false end
    end
    if next(alert.classes) and not alert.classes[me.class or ""] then return false end
    if next(alert.specs) and not alert.specs[me.specID or ""] then return false end
    if alert.names:find("%S") then
        local found = false
        for name in alert.names:gmatch("[^,%s]+") do
            if name:lower() == me.name then found = true end
        end
        if not found then return false end
    end
    return true
end

function Alerts.Encounter(alert)
    if alert.encounterID ~= 0 then return alert.encounterID end
    return encounterOf[alert.boss or ""] or 0
end

function Alerts.IsFor(alert, boss)
    if alert.boss ~= nil and alert.boss ~= "" then return alert.boss == boss.name end
    return boss.encounter > 0 and alert.encounterID == boss.encounter
end

local function Taunt()
    for _, id in ipairs(TAUNTS) do
        if C_SpellBook.IsSpellKnown(id) then return id end
    end
end

local function Words(text)
    local words = {}
    for word in text:gmatch("[^,%s]+") do words[#words + 1] = word end
    return #words > 0 and words or nil
end

function Alerts.Reminder(alert, time, phase)
    local text = alert.text ~= "" and alert.text or nil
    if not (text or alert.spellID) then text = alert.name end
    return {
        encounterID = Alerts.Encounter(alert),
        time = time,
        phase = phase or alert.phases[1],
        tag = ALERT_TAG,
        text = text,
        spellID = alert.taunt and Taunt() or alert.spellID,
        dur = alert.lead,
        sticky = alert.sticky,
        hideTimer = alert.hideTimer,
        hideSwipe = alert.hideSwipe,
        ticks = alert.type == "Bar" and #alert.ticks > 0 and alert.ticks or nil,
        tts = alert.tts and (alert.say ~= "" and alert.say or true) or false,
        ttsTimer = alert.ttsTimer,
        countdown = alert.countdown,
        sound = alert.sound ~= "" and alert.sound or nil,
        glowUnits = Words(alert.glow),
        glowColour = alert.glowColour,
        colour = alert.colour,
        ink = alert.ink,
        display = alert.type,
    }
end

function Alerts.List()
    local list = RT.Data().alerts
    if not upgraded then
        upgraded = true
        for _, alert in ipairs(list) do Alerts.Upgrade(alert) end
    end
    return list
end

function Alerts.Add(alert)
    local db = RT.Data()
    alert.id = db.nextID
    db.nextID = db.nextID + 1
    table.insert(db.alerts, alert)
    return alert
end

function Alerts.Duplicate(alert)
    local copy = Alerts.Parse(Alerts.Line(alert))
    copy.name = alert.name .. COPY_SUFFIX
    return Alerts.Add(copy)
end

function Alerts.Remove(alert)
    local list = Alerts.List()
    for i = 1, #list do
        if list[i] == alert then
            table.remove(list, i)
            return
        end
    end
end

function Alerts.Received()
    local shared = RT.Data().shared
    if not (RT.Settings.Get("share") and shared) then return nil end
    return shared
end

function Alerts.All()
    local list, shared = Alerts.List(), Alerts.Received()
    if not shared or #shared.alerts == 0 then return list end
    local all, seen = {}, {}
    for i = 1, #list do
        all[i] = list[i]
        seen[Alerts.Line(list[i])] = true
    end
    for _, alert in ipairs(shared.alerts) do
        if not seen[Alerts.Line(alert)] then all[#all + 1] = alert end
    end
    return all
end

local function Fights(alert, encounterID, name, me)
    local match = encounterID ~= 0 and Alerts.Encounter(alert) == encounterID or alert.boss == name
    return alert.enabled and match and Alerts.Loads(alert, me)
end

function Alerts.For(encounterID, name, me)
    local reminders = {}
    local list = Alerts.All()
    for i = 1, #list do
        local alert = list[i]
        if alert.trigger == "pull" and Fights(alert, encounterID, name, me) then
            for _, phase in ipairs(alert.phases) do
                local times = Alerts.TimesFor(alert, phase)
                for t = 1, #times do reminders[#reminders + 1] = Alerts.Reminder(alert, times[t], phase) end
            end
        end
    end
    return reminders
end

function Alerts.Watches(encounterID, name, me)
    local casts, emotes = {}, {}
    local list = Alerts.All()
    for i = 1, #list do
        local alert = list[i]
        if alert.trigger ~= "pull" and Fights(alert, encounterID, name, me) then
            if alert.trigger == "cast" and alert.castID > 0 then
                casts[alert.castID] = casts[alert.castID] or {}
                table.insert(casts[alert.castID], alert)
            elseif alert.trigger == "emote" and alert.emote:find("%S") then
                emotes[#emotes + 1] = alert
            end
        end
    end
    return casts, emotes
end

function Alerts.CastMatches(rule, n)
    rule = Trim(rule or ""):lower()
    if rule == "" then return true end
    if rule == "odd" then return n % 2 == 1 end
    if rule == "even" then return n % 2 == 0 end
    for item in rule:gmatch("[^,%s]+") do
        local from = tonumber(item:match("^(%d+)%+$"))
        local low, high = item:match("^(%d+)%-(%d+)$")
        if from and n >= from then return true end
        if low and n >= tonumber(low) and n <= tonumber(high) then return true end
        if tonumber(item) == n then return true end
    end
    return false
end

function Alerts.Export(list)
    local lines = {}
    for i = 1, #list do lines[i] = Alerts.Line(list[i]) end
    return table.concat(lines, "\n")
end

function Alerts.Import(text)
    local count, last = 0, nil
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        local alert = Alerts.Parse(line)
        if alert then
            last = Alerts.Add(alert)
            count = count + 1
        end
    end
    return count, last
end
