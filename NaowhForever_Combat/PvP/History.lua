-- History.lua: Battleground History, a record of each battleground this character finishes: where, when, how long, the result and their final scores (P.History).
local ns = _G.NaowhForever

local P = ns.PvP
local S = P.Settings

local KEEP = 200
local HORDE, ALLIANCE = 0, 1
local KEYS = { enabled = true, bgHistory = true }
local SCORES = { kb = "killingBlows", hk = "honorableKills", deaths = "deaths", honor = "honorGained",
    damage = "damageDone", healing = "healingDone" }
local AFTER_EVENTS = { "UPDATE_BATTLEFIELD_SCORE", "ADDON_RESTRICTION_STATE_CHANGED" }

local Readable = P.Readable

local EMPTY = {}
local current, winner, saved
local events = CreateFrame("Frame")

local function Store(create)
    local account = ns.AccountSettings()
    if type(account.pvpHistory) ~= "table" then
        if not create then return nil end
        account.pvpHistory = {}
    end
    local all = account.pvpHistory
    local key = ns.CharKey(all)
    if type(all[key]) ~= "table" then
        if not create then return nil end
        all[key] = {}
    end
    return all[key]
end

local function Result(faction)
    if winner == faction then return "won" end
    if winner == (faction == ALLIANCE and HORDE or ALLIANCE) then return "lost" end
    return "draw"
end

local function ByOrder(a, b)
    return a.order < b.order
end

local function ReadStats(stats)
    if not Readable(stats) then return nil end
    local list = {}
    for _, stat in ipairs(stats) do
        local value = stat.pvpStatValue
        if not Readable(value) then return nil end
        if Readable(stat.name) and stat.name ~= "" then
            list[#list + 1] = { name = stat.name, value = value, order = stat.orderIndex }
        end
    end
    table.sort(list, ByOrder)
    for _, stat in ipairs(list) do stat.order = nil end
    return list
end

local function Fill()
    local score = C_PvP.GetScoreInfoByPlayerGuid(UnitGUID("player"))
    if not Readable(score) then return end
    local read = {}
    for key, field in pairs(SCORES) do
        local value = score[field]
        if not Readable(value) then return end
        read[key] = value
    end
    local stats = ReadStats(score.stats)
    if not stats then return end
    for key, value in pairs(read) do current[key] = value end
    current.stats = stats
    current.result = Result(score.faction)
    if not saved then
        saved = true
        local list = Store(true)
        table.insert(list, 1, current)
        for i = #list, KEEP + 1, -1 do list[i] = nil end
    end
    ns.UI:RefreshPage(true)
end

local function Finish()
    current, winner, saved = nil, nil, false
    for _, event in ipairs(AFTER_EVENTS) do events:UnregisterEvent(event) end
end

local function OnMatchComplete(side, duration)
    if not Readable(side) then return end
    if not current then
        local name, _, _, _, _, _, _, map = GetInstanceInfo()
        current = { map = map, name = name, at = time() }
        for _, event in ipairs(AFTER_EVENTS) do events:RegisterEvent(event) end
    end
    winner = side
    if Readable(duration) and duration > 0 then current.length = duration end
    Fill()
end

local function OnEvent(_, event, ...)
    if event == "PVP_MATCH_COMPLETE" then
        OnMatchComplete(...)
    elseif event == "PLAYER_ENTERING_WORLD" then
        Finish()
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        local kind, state = ...
        if kind == Enum.AddOnRestrictionType.PvPMatch and state == Enum.AddOnRestrictionState.Inactive then Fill() end
    else
        Fill()
    end
end

local History = {}
P.History = History

function History.List()
    return Store(false) or EMPTY
end

function History.Clear()
    local list = Store(false)
    if list then wipe(list) end
end

local function Apply()
    if not (P.Enabled() and S.Get("bgHistory") == true) then
        events:UnregisterAllEvents()
        Finish()
        return
    end
    events:RegisterEvent("PVP_MATCH_COMPLETE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
end

local function OnSettingChanged(key)
    if KEYS[key] then Apply() end
end

local function OnLogin(self)
    self:UnregisterAllEvents()
    Apply()
end

events:SetScript("OnEvent", OnEvent)
hooksecurefunc(S, "Set", OnSettingChanged)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", OnLogin)
