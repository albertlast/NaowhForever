-- Wings.lua: which wing of a shared instance you are in, from the mobs you meet there and the rooms you walk into.
local ns = _G.NaowhForever

local J = ns.Journal
local S = J.Settings
local Kills = J.Kills

local ZONE_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }
local UNIT_EVENTS = { "PARTY_KILL", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED" }
-- Dire Maul's wings join up inside one instance, so a later mob can mean you walked into another wing.
local JOINED = { [429] = true }
local INSTANCE_ID = 8

local frame
local shown
local sure

local function Listen(on)
    for _, event in ipairs(UNIT_EVENTS) do
        if on then frame:RegisterEvent(event) else frame:UnregisterEvent(event) end
    end
end

local function Check(event)
    local here = J.Current()
    if event == "PLAYER_ENTERING_WORLD" then sure = false end
    Listen(here ~= nil and here[2] ~= nil and not sure)
    local key = here and here[1].key
    if key == shown then return end
    shown = key
    if event ~= "PLAYER_ENTERING_WORLD" then Kills.NoteRun(here, false) end
end

local function Saw(guid)
    if not guid or issecretvalue(guid) then return end
    local npc = J.NpcID(guid)
    if not (npc and J.SawNpc(npc)) then return end
    sure = not JOINED[select(INSTANCE_ID, GetInstanceInfo())]
    Check()
end

local function OnEvent(_, event, arg1, arg2)
    if event == "PARTY_KILL" then
        Saw(arg2)
    elseif event == "PLAYER_TARGET_CHANGED" then
        Saw(UnitGUID("target"))
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        Saw(UnitGUID(arg1))
    else
        Check(event)
    end
end

local function Sync()
    local on = S.Get("enabled")
    if not (on or frame) then return end
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", OnEvent)
    end
    if not on then
        frame:UnregisterAllEvents()
        shown, sure = nil, false
        return
    end
    for _, event in ipairs(ZONE_EVENTS) do frame:RegisterEvent(event) end
end

local function OnSettingChanged(key)
    if key == "enabled" then Sync() end
end

S.OnChange(OnSettingChanged)
ns.OnApply(Sync)
