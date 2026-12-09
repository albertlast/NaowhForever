-- Engine.lua: schedules a boss's reminders from the encounter start, later phases from BigWigs' stage changes when it is loaded, and reminders set off by the boss's casts and emotes; cancels them when the fight ends, and plays them through as a test pull.
local ns = _G.NaowhForever

local RT = ns.RaidTools
local S = RT.Settings

local RANGED_CLASS = { HUNTER = true, MAGE = true, WARLOCK = true, PRIEST = true }
local RANGED_SPEC = { DRUID = 1, SHAMAN = 1 }
local TEST_TAIL = 1
local MIN_SHOW = 1
local BOSS_UNIT = "^boss%d$"
local CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_SUCCEEDED" }
local EMOTE_EVENTS = { "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE" }
local CAST_START = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }

local timers, stageTimers = {}, {}
local testing = false
local fight, fightID, stage
local casts, emotes
local castCount, castSeen, startSeen = {}, {}, {}
local events

local Engine = {}
RT.Engine = Engine

function Engine.Me()
    local _, classFile = UnitClass("player")
    local role = UnitGroupRolesAssigned("player")
    local spec = C_SpecializationInfo.GetSpecialization()
    local specID = spec and C_SpecializationInfo.GetSpecializationInfo(spec)
    local range = "melee"
    if role == "HEALER" or RANGED_CLASS[classFile] or (role ~= "TANK" and RANGED_SPEC[classFile] == spec) then
        range = "ranged"
    end
    return {
        name = UnitName("player"):lower(),
        role = role and role ~= "NONE" and role:lower() or nil,
        range = range,
        specID = specID and tostring(specID) or nil,
        class = classFile,
    }
end

local function Cancel(list)
    for i = 1, #list do list[i]:Cancel() end
    wipe(list)
end

local function After(list, delay, reminder, duration)
    if duration <= 0 then return end
    if delay <= 0 then
        RT.Display.Show(reminder, duration)
        return
    end
    list[#list + 1] = C_Timer.NewTimer(delay, function() RT.Display.Show(reminder, duration) end)
end

local function Schedule(reminders, phase, list, start)
    local count, last = 0, start
    for i = 1, #reminders do
        local r = reminders[i]
        if r.phase == phase and r.time >= 0 then
            local lead = math.min(r.dur, r.time)
            After(list, start + r.time - lead, r, lead)
            count, last = count + 1, math.max(last, start + r.time)
        end
    end
    return count, last
end

local function Watch(on)
    for _, event in ipairs(CAST_EVENTS) do
        if on and casts and next(casts) then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
    for _, event in ipairs(EMOTE_EVENTS) do
        if on and emotes and #emotes > 0 then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
end

local function Fire(alert)
    local times = RT.Alerts.TimesFor(alert, alert.phases[1])
    if #times == 0 then times = { 0 } end
    for _, time in ipairs(times) do
        local reminder = RT.Alerts.Reminder(alert, time)
        local duration = math.max(MIN_SHOW, reminder.dur)
        if time <= 0 then
            RT.Display.Show(reminder, duration)
        else
            timers[#timers + 1] = C_Timer.NewTimer(time, function() RT.Display.Show(reminder, duration) end)
        end
    end
end

local function Counted(event, spellID, castGUID)
    local readable = castGUID and not issecretvalue(castGUID)
    if CAST_START[event] then
        if readable then castSeen[castGUID] = true end
        startSeen[spellID] = true
        return true
    end
    if readable then return not castSeen[castGUID] end
    return not startSeen[spellID]
end

local function OnCast(event, unit, castGUID, spellID)
    if issecretvalue(unit) or issecretvalue(spellID) or not unit:match(BOSS_UNIT) then return end
    local list = casts[spellID]
    if not list or not Counted(event, spellID, castGUID) then return end
    local n = (castCount[spellID] or 0) + 1
    castCount[spellID] = n
    for _, alert in ipairs(list) do
        if RT.Alerts.CastMatches(alert.casts, n) then Fire(alert) end
    end
end

local function OnEmote(text)
    if issecretvalue(text) then return end
    text = text:lower()
    for _, alert in ipairs(emotes) do
        if text:find(alert.emote:lower(), 1, true) then Fire(alert) end
    end
end

function Engine.Stop()
    Cancel(timers)
    Cancel(stageTimers)
    fight, casts, emotes = nil, nil, nil
    wipe(castCount)
    wipe(castSeen)
    wipe(startSeen)
    if events then Watch(false) end
    local wasTesting = testing
    testing = false
    RT.Display.Clear()
    if wasTesting then RT.Fire("TestEnded") end
end

function Engine.IsTesting()
    return testing
end

function Engine.TestPull(boss)
    Engine.Stop()
    local reminders = RT.Alerts.For(boss.encounter, boss.name, Engine.Me())
    local phases, seen = {}, {}
    for i = 1, #reminders do
        local phase = reminders[i].phase
        if not seen[phase] then
            seen[phase] = true
            phases[#phases + 1] = phase
        end
    end
    table.sort(phases)
    local count, start = 0, 0
    for _, phase in ipairs(phases) do
        local n, last = Schedule(reminders, phase, timers, start)
        if n > 0 then count, start = count + n, last + TEST_TAIL end
    end
    if count == 0 then return false end
    timers[#timers + 1] = C_Timer.NewTimer(start, Engine.Stop)
    testing = true
    RT.Fire("TestStarted")
    return true
end

local function OnEvent(_, event, ...)
    if event == "ENCOUNTER_START" then
        local encounterID, encounterName = ...
        RT.Display.Lock(true)
        Engine.Stop()
        if RT.InRaidInstance() then
            local me = Engine.Me()
            fight, fightID, stage = RT.Alerts.For(encounterID, encounterName, me), encounterID, 1
            casts, emotes = RT.Alerts.Watches(encounterID, encounterName, me)
            Schedule(fight, 1, timers, 0)
            Watch(true)
        end
    elseif event == "ENCOUNTER_END" then
        Engine.Stop()
    elseif CAST_START[event] or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if casts then OnCast(event, ...) end
    elseif emotes then
        OnEmote((...))
    end
end

local function OnStage(_, module, newStage)
    if not fight or newStage == stage then return end
    if fightID ~= 0 and not module:IsEncounterID(fightID) then return end
    stage = newStage
    Cancel(stageTimers)
    if stage > 1 then Schedule(fight, stage, stageTimers, 0) end
end

local function Apply()
    if not RT.On() then
        if events then
            events:UnregisterAllEvents()
            Engine.Stop()
        end
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    events:RegisterEvent("ENCOUNTER_START")
    events:RegisterEvent("ENCOUNTER_END")
end

local function OnSet(key)
    if key == "enabled" then Apply() end
end

hooksecurefunc(S, "Set", OnSet)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if BigWigsLoader then BigWigsLoader.RegisterMessage(Engine, "BigWigs_SetStage", OnStage) end
    Apply()
end)
