-- Run with Lua 5.1 from the repository root: the Dungeon Journal's PvP Guide: the Premier gear data and its
-- upgrades, which pieces a class sees, Legacy Points from PvP, battleground brackets, and the switch that keeps it off.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local saved = {}
local ns = { FEATURES = {}, THEME = { fg = {} } }
local Mixin = {}
local J = {
    Settings = { Get = function(key) return saved[key] end },
    Quests = { List = function(data, out) for i, q in ipairs(data.quests) do out[i] = q end return out end },
    Reputation = { HONOR = 1792, Currency = function() return 0, "Honor", 1 end },
    View = { Mixin = Mixin },
    Style = { SECTION_SPACE = 4, PLACE_DOT = " - ", QUEST_CODE = { done = "|cff00ff00" } },
    FACT = { CLASS = 1, SUBCLASS = 2, ITEM_LEVEL = 3, REQUIRED = 4 },
}
ns.Journal = J
ns.L = function(s) return s end
ns.Color = function(_, text) return "muted:" .. text end
local ARMOR_OF = { MAGE = 1, WARRIOR = 4 }
ns.Shared = { Items = { ClassCanUse = function(class, facts)
    if facts[1] == 2 then return class == "WARRIOR" end
    return facts[2] == 0 or facts[2] == ARMOR_OF[class]
end } }
local slotOf = {}

local achievements = {
    [15597] = { { 1, "Rank 3", 25, false }, { 2, "Hidden: Rank 1", 0, false } },
    [15598] = { { 3, "Master of Warsong Gulch", 50, true } },
    [15620] = {},
}

local env = setmetatable({
    _G = { NaowhForever = ns, INVTYPE_HEAD = "Head" },
    UnitFactionGroup = function() return "Horde" end,
    UnitClass = function() return "Mage", saved.class or "MAGE" end,
    BreakUpLargeNumbers = tostring,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    GetRealZoneText = function(map) return "map" .. map end,
    Constants = { LegacyConsts = { LEGACY_POINTS_TRAIT_CURRENCY_ID = 4225 } },
    C_Item = { GetItemIconByID = function() return 7 end,
        GetItemInfoInstant = function(id)
            local slot = slotOf[id]
            if slot == 16 then return nil, nil, nil, "INVTYPE_CLOAK", nil, 4, 1 end
            if slot == 2 then return nil, nil, nil, "INVTYPE_NECK", nil, 4, 0 end
            return nil, nil, nil, "INVTYPE_WEAPON", nil, 2, 7
        end },
    C_Traits = { GetTraitCurrencyForAchievement = function(currency, id)
        for _, list in pairs(achievements) do
            for _, a in ipairs(list) do if a[1] == id and currency == 4225 then return a[3] end end
        end
        return 0
    end },
    GetCategoryNumAchievements = function(category) return #achievements[category] end,
    GetAchievementInfo = function(category, index)
        local a = achievements[category][index]
        return a[1], a[2], 0, a[4], nil, nil, nil, "", 0, 100 + a[1], "", false, a[4]
    end,
}, { __index = _G })

local function Load(path)
    local fn = assert(loadfile(path))
    setfenv(fn, env)
    fn()
end

Load("Core/Features.lua")
check("the PvP Guide starts off", ns.FEATURES.journal.pvpGuide == false)

Load("NaowhForever_DungeonJournal/Data/PremierGear.lua")
local Gear = J.PremierGear
for _, side in ipairs({ "Alliance", "Horde" }) do
    for _, piece in ipairs(Gear[side]) do slotOf[piece.item] = piece.slot end
end
local ARMOR = { 1, 3, 5, 6, 7, 8, 9, 10 }
for _, slot in ipairs(ARMOR) do
    local seal = Gear.seals[slot]
    check("slot " .. slot .. " has a seal with an Honor price and a rank",
        seal and seal.honor > 0 and seal.rank >= 1 and seal.rank <= 14)
end
for _, side in ipairs({ "Alliance", "Horde" }) do
    local perClass, epics = {}, {}
    for _, piece in ipairs(Gear[side]) do
        check(side .. " item " .. piece.item .. " costs Honor", piece.honor > 0)
        check(side .. " item " .. piece.item .. " names its marks with their count", (piece.mark == nil) == (piece.marks == nil))
        if piece.epic then
            check(piece.item .. " upgrades with its slot's seal", Gear.seals[piece.slot].item == piece.seal)
            check(piece.item .. " is one class's", piece.classes and not piece.classes:find(" "))
            check(piece.epic .. " is the upgrade of one piece only", not epics[piece.epic])
            epics[piece.epic] = true
            perClass[piece.classes] = perClass[piece.classes] or {}
            perClass[piece.classes][piece.slot] = true
        end
    end
    for class, slots in pairs(perClass) do
        for _, slot in ipairs(ARMOR) do check(side .. " " .. class .. " has a piece for slot " .. slot, slots[slot]) end
    end
end

Load("NaowhForever_DungeonJournal/Data/PvP.lua")
for _, bg in ipairs(J.PvP.battlegrounds) do
    local b = bg.brackets
    check("map " .. bg.map .. " has its brackets in pairs", #b % 2 == 0)
    for i = 1, #b, 2 do
        check("map " .. bg.map .. " bracket " .. i .. " runs low to high", b[i] <= b[i + 1])
        if i > 1 then check("map " .. bg.map .. " brackets follow each other", b[i] == b[i - 1] + 1) end
    end
end

Load("NaowhForever_DungeonJournal/View/PvPGuide.lua")

local function NewView()
    local view = { rows = {}, gathered = {}, filters = { usableOnly = true }, playerLevel = 25,
        rankInfo = { renownLevel = 10 }, fieldList = {}, fieldPool = {}, arenaList = {}, arenaPool = {} }
    function view:Add(kind, a, b, c, d, e) local row = { kind = kind, a, b, c, d, e } self.rows[#self.rows + 1] = row return row end
    function view:Section(title, count) self:Add("section", title, count) end
    function view:Note(text) self:Add("note", text) end
    function view:Space() end
    function view:Gather(card) self.gathered[#self.gathered + 1] = card end
    function view:DrawGrid() end
    function view:ItemRank() end
    function view:ItemUpgrade() end
    return setmetatable(view, { __index = Mixin })
end

local function Rows(view, kind)
    local out = {}
    for _, row in ipairs(view.rows) do if row.kind == kind then out[#out + 1] = row end end
    return out
end

local view = NewView()
view:DrawPvPGuide()
check("off, the page gets nothing", #view.rows == 0)

saved.pvpGuide = true
view:DrawPvPGuide()
local mage = {}
for _, card in ipairs(view.gathered) do
    for _, piece in ipairs(card.pieces) do
        mage[#mage + 1] = piece
        check("a mage sees no other class's armor", piece.classes == nil or piece.classes == "MAGE")
        check("nor weapons it cannot use", piece.classes ~= nil or piece.slot == 16 or piece.slot == 2)
    end
end
check("a mage sees its eight armor slots and the cloaks and insignia", #view.gathered > #ARMOR and #mage >= #ARMOR)

local legacy = {}
for _, row in ipairs(Rows(view, "line")) do legacy[row[2]] = row[3] end
check("a challenge worth points lists them", legacy["Rank 3"] == "+25 Legacy Points")
check("one worth none is left out", legacy["Hidden: Rank 1"] == nil)
check("one already earned shows as done", legacy["Master of Warsong Gulch"]:find("Done"))

check("level 25 is in Warsong Gulch's 20-29 bracket", legacy["map489 - 10 players"] == "your bracket 20-29")
check("Alterac Valley is greyed below 51", legacy["muted:map30 - 40 players"] == "from level 51")

local quests = Rows(view, "quest")
check("Field of Honor and the arena list their quests", #quests == #J.PvP.fieldOfHonor.quests + #J.PvP.arena.quests)

local cards = view.gathered
local head = cards[1]
local drawn = NewView()
function drawn:OpenCard() return {} end
function drawn:CloseCard(card) return card, 1 end
drawn.cursor = 0
drawn:DrawPremierCard(head, 0, 100)
local items = Rows(drawn, "item")
check("a slot's card starts with its seal at its Honor price", items[1][1] == Gear.seals[1].item)
check("then each piece with its cost, then its epic", items[3][1] == head.pieces[1].epic and items[3][5] == "+ seal")
local tier = Rows(drawn, "tier")[1]
check("its header is unticked below the seal's rank", tier[3] == false and Gear.seals[1].rank > 10)

saved.class = "WARRIOR"
local warrior = NewView()
warrior:DrawPvPGuide()
local cloaks, weapons = 0, 0
for _, card in ipairs(warrior.gathered) do
    for _, piece in ipairs(card.pieces) do
        if piece.slot == 16 then cloaks = cloaks + 1 end
        if piece.slot == 13 then weapons = weapons + 1 end
        check("a warrior sees no cloth armor", piece.classes == nil or piece.classes == "WARRIOR")
    end
end
check("a warrior still sees the cloaks, which the game files under cloth", cloaks > 0)
check("and the weapons it can use", weapons > 0)
check("an epic row's price tooltip says it is made, not sold", items[3].priceTip ~= nil and items[2].priceTip == nil)

print(("test-journal-pvp-guide: %d checks passed"):format(checks))
