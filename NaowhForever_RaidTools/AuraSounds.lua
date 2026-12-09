-- AuraSounds.lua: reminders set to sound when their debuff lands on you or fades, handed to the game's own aura sounds while you are in a raid (RT.AuraSounds).
local ns = _G.NaowhForever

local RT = ns.RaidTools
local UI = ns.UI

local CHANNEL = "Master"
local TRIGGER = { applied = "Added", removed = "Removed" }

local AuraSounds = {}
RT.AuraSounds = AuraSounds

local registered = {}
local events

local function Remove()
    for i = 1, #registered do C_UnitAuras.RemoveAuraSound(registered[i]) end
    wipe(registered)
end

local function Add(alert)
    local path = UI.SoundPathFor(alert.sound)
    if not path then return end
    local sound = { unitToken = "player", spellID = alert.spellID, outputChannel = CHANNEL }
    if type(path) == "number" then sound.soundFileID = path else sound.soundFileName = path end
    local id = C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger[TRIGGER[alert.auraSound]], sound)
    if id then registered[#registered + 1] = id end
end

function AuraSounds.Refresh()
    Remove()
    if not (RT.On() and RT.InRaidInstance()) then return end
    local me = RT.Engine.Me()
    for _, alert in ipairs(RT.Alerts.All()) do
        if alert.enabled and alert.auraSound ~= "" and alert.spellID and alert.sound ~= ""
            and RT.Alerts.Loads(alert, me) then
            Add(alert)
        end
    end
end

local function Apply()
    if not RT.On() then
        if events then events:UnregisterAllEvents() end
        Remove()
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", AuraSounds.Refresh)
    end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    AuraSounds.Refresh()
end

hooksecurefunc(RT.Settings, "Set", function(key)
    if key == "enabled" or key == "share" then Apply() end
end)
RT.Listen("SharedChanged", AuraSounds.Refresh)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)
