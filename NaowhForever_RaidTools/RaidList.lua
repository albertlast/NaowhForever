-- RaidList.lua: the raid shopping list: the consumables this character wants for raid night, counted in bags and bank, and when its window opens on its own.
local ns = _G.NaowhForever

local RT = ns.RaidTools
local S = RT.Settings

local FLASKS = { 13510, 13511, 13512, 13513, 274273, 274274, 274275, 274276 }
local FOOD = { 20452, 13928, 287974, 21023, 18254, 13931, 13810, 13813, 12218, 18045, 287973, 13934, 12216 }
local STONES = { 23122, 18262, 12404, 7964, 2871, 2863, 2862, 12643, 7965, 3241, 3240, 3239 }
local LINES = {
    flask = { name = "Flask", items = FLASKS },
    healing = { name = "Major Healing Potion", items = { 13446, 223913 } },
    mana = { name = "Major Mana Potion", items = { 13444, 282013 } },
    freeAction = { name = "Free Action Potion", items = { 5634, 287976 } },
    fireProtection = { item = 13457 },
    food = { name = "Buff Food", items = FOOD },
    agility = { name = "Agility Elixir", items = { 13452, 9187, 8949, 3390, 2457 } },
    strength = { name = "Strength Elixir", items = { 250351, 250349, 13453, 9206, 3391, 2454 } },
    attackPower = { name = "Attack Power Elixir", items = { 12820, 246948 } },
    health = { name = "Health Elixir", items = { 250335, 250334, 3825, 2458 } },
    armor = { name = "Armor Elixir", items = { 13445, 8951, 3389, 5997 } },
    spell = { name = "Spell Damage Elixir", items = { 13454, 9155, 217398, 250342, 247754 } },
    shadow = { name = "Shadow Power Elixir", items = { 9264 } },
    fire = { name = "Fire Power Elixir", items = { 6373 } },
    frost = { name = "Frost Power Elixir", items = { 17708 } },
    nature = { name = "Nature Power Elixir", items = { 250343 } },
    mageblood = { name = "Mageblood", items = { 250341, 20007, 250340, 250339 } },
    healingElixir = { name = "Healing Elixir", items = { 250333, 250332, 250331, 250330 } },
    intellect = { name = "Intellect Elixir", items = { 250337, 250354, 13447, 9179, 250353, 3383 } },
    agilityScroll = { name = "Scroll of Agility", items = { 3012, 1477, 4425, 10309 } },
    strengthScroll = { name = "Scroll of Strength", items = { 954, 2289, 4426, 10310 } },
    protectionScroll = { name = "Scroll of Protection", items = { 3013, 1478, 4421, 10305 } },
    intellectScroll = { name = "Scroll of Intellect", items = { 955, 2290, 4419, 10308 } },
    stones = { name = "Sharpening Stone or Weightstone", items = STONES },
    wizardOil = { name = "Wizard Oil", items = { 20749, 20750, 20746, 20744, 23123, 287979 } },
    manaOil = { name = "Mana Oil", items = { 20748, 20747, 20745 } },
}
local COMMON = { "flask", "healing", "mana", "freeAction", "fireProtection", "food" }
local BY_ROLE = {
    agility = { "agility", "attackPower", "agilityScroll", "stones" },
    strength = { "strength", "agility", "attackPower", "strengthScroll", "stones" },
    tank = { "health", "armor", "agility", "protectionScroll", "stones" },
    caster = { "spell", "intellectScroll", "wizardOil" },
    healer = { "mageblood", "healingElixir", "intellect", "intellectScroll", "manaOil" },
}
local SCHOOL = { MAGE = { [2] = "fire", [3] = "frost" }, WARLOCK = { "shadow", "shadow", "shadow" },
    PRIEST = { [3] = "shadow" }, DRUID = { "nature" }, SHAMAN = { "nature" } }
local CASTER_CLASS = { MAGE = true, WARLOCK = true }
local CASTER_SPEC = { DRUID = 1, SHAMAN = 1, PRIEST = 3 }
local AGILITY_CLASS = { ROGUE = true, HUNTER = true, DRUID = true }
local NO_WEAPON_BUFF = { HUNTER = true }
local ROLE_FIELD = 5
local CHECK_EVERY = 30
local MINUTES = 60
local WDAY = { sunday = 1, monday = 2, tuesday = 3, wednesday = 4, thursday = 5, friday = 6, saturday = 7 }
local SLOT = "%s %02d:%02d"

local events, ticker
local inRaid = false

local RaidList = {
    OPEN = { { raid = "When I Join a Raid", time = "At a Day and Time", command = "Only with /nf raidlist" },
        { "raid", "time", "command" } },
    DAYS = { { every = "Every Day", monday = "Monday", tuesday = "Tuesday", wednesday = "Wednesday",
        thursday = "Thursday", friday = "Friday", saturday = "Saturday", sunday = "Sunday" },
        { "every", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday" } },
}
RT.RaidList = RaidList

function RaidList.On()
    return RT.On() and S.Get("raidList") == true
end

local function Role(class, index)
    local role = index and select(ROLE_FIELD, C_SpecializationInfo.GetSpecializationInfo(index))
    if role == "TANK" or role == "HEALER" then return role:lower() end
    if CASTER_CLASS[class] or (index and CASTER_SPEC[class] == index) then return "caster" end
    if AGILITY_CLASS[class] then return "agility" end
    return "strength"
end

local function Preset()
    local _, class = UnitClass("player")
    local index = C_SpecializationInfo.GetSpecialization()
    local role = Role(class, index)
    local keys = {}
    for _, key in ipairs(COMMON) do keys[#keys + 1] = key end
    for _, key in ipairs(BY_ROLE[role]) do
        if not (NO_WEAPON_BUFF[class] and key == "stones") then keys[#keys + 1] = key end
    end
    local school = role == "caster" and index and SCHOOL[class] and SCHOOL[class][index]
    if school then table.insert(keys, #COMMON + 2, school) end
    local mana = ns.UsesMana()
    local list = {}
    for _, key in ipairs(keys) do
        local line = LINES[key]
        if key ~= "mana" or mana then
            list[#list + 1] = { name = line.name, item = line.item, items = line.items }
        end
    end
    return list
end

local function Char()
    local lists = RT.Data().raidLists
    local key = ns.CharKey(lists)
    lists[key] = lists[key] or { entries = Preset() }
    return lists[key]
end

function RaidList.Entries()
    return Char().entries
end

function RaidList.ResetToPreset()
    Char().entries = Preset()
    RT.Fire("RaidListChanged")
end

function RaidList.Items(entry)
    return entry.items or { entry.item }
end

function RaidList.Count(entry)
    local count = 0
    for _, id in ipairs(RaidList.Items(entry)) do count = count + C_Item.GetItemCount(id, true) end
    return count
end

function RaidList.Add(id)
    local list = RaidList.Entries()
    for _, entry in ipairs(list) do
        if entry.item == id then return end
    end
    list[#list + 1] = { item = id }
    RT.Fire("RaidListChanged")
end

function RaidList.Remove(index)
    table.remove(RaidList.Entries(), index)
    RT.Fire("RaidListChanged")
end

local function Slot()
    return SLOT:format(date("%Y-%m-%d"), S.Get("raidListHour"), S.Get("raidListMinute"))
end

local function TimeToOpen()
    if Char().shown == Slot() then return false end
    local now = date("*t")
    local day = S.Get("raidListDay")
    if day ~= "every" and WDAY[day] ~= now.wday then return false end
    return now.hour * MINUTES + now.min >= S.Get("raidListHour") * MINUTES + S.Get("raidListMinute")
end

local function Check()
    if not TimeToOpen() then return end
    Char().shown = Slot()
    RaidList.Show()
end

local function OnRoster()
    local now = IsInRaid()
    if now and not inRaid then RaidList.Show() end
    inRaid = now
end

local function Apply()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    if events then events:UnregisterAllEvents() end
    if not RaidList.On() then return end
    local open = S.Get("raidListOpen")
    if open == "raid" then
        if not events then
            events = CreateFrame("Frame")
            events:SetScript("OnEvent", OnRoster)
        end
        inRaid = IsInRaid()
        events:RegisterEvent("GROUP_ROSTER_UPDATE")
    elseif open == "time" then
        ticker = C_Timer.NewTicker(CHECK_EVERY, Check)
        Check()
    end
end

local function OnSet(key)
    if key == "enabled" or key:find("^raidList") then Apply() end
end

hooksecurefunc(S, "Set", OnSet)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)
