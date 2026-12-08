-- PvPGuide.lua: the PvP Guide on the PvP Rank page: Premier gear with its costs and upgrades, Field of Honor, Legacy Points, Gurubashi Arena and each battleground's levels.
local ns = _G.NaowhForever

local GetItemIconByID, GetItemInfoInstant = C_Item.GetItemIconByID, C_Item.GetItemInfoInstant

local J = ns.Journal
local S = J.Settings
local Quests = J.Quests
local Rep = J.Reputation
local ViewMixin = J.View.Mixin
local St = J.Style
local ClassCanUse = ns.Shared.Items.ClassCanUse
local SECTION_SPACE, PLACE_DOT = St.SECTION_SPACE, St.PLACE_DOT
local DONE_CODE = St.QUEST_CODE.done
local PvP, Gear = J.PvP, J.PremierGear
local FACT = J.FACT

local CARD_GAP = 4
local PRICE_COLUMN = "price"
local PRICE_ROOM = 50
local PREMIER_LEVEL = 60
local CLOAK, ANY_ARMOR = "INVTYPE_CLOAK", 0
local SLOT_NAMES = { [1] = "INVTYPE_HEAD", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST", [6] = "INVTYPE_WAIST",
    [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND" }
local SLOT_ORDER = { 1, 3, 5, 6, 7, 8, 9, 10 }
local ICON_TEXT = "|T%d:0|t"
local CODE_END = "|r"

local TEXT_PREMIER = ns.L("Premier PvP Gear")
local TEXT_PREMIER_NOTE = ns.L("Buy a rare piece with Honor and Marks, then make it epic with its slot's seal.")
local TEXT_SEAL_RANK = ns.L("Seal at rank %d")
local TEXT_WITH_SEAL = ns.L("+ seal")
local TEXT_SEAL_TIP = ns.L("Made from the rare piece above with its slot's seal; not sold on its own.")
local TEXT_RANK_CARD = ns.L("Rank %d")
local TEXT_COST = "%s %s"
local TEXT_FIELD = ns.L("Field of Honor")
local TEXT_FIELD_NOTE = ns.L("A weekly challenge from Wizzik Dustfizz in Gadgetzan, for Honor and Rank Points.")
local TEXT_LEGACY = ns.L("Legacy Points from PvP")
local TEXT_POINTS = ns.L("+%d Legacy Points")
local TEXT_DONE = ns.L("Done")
local TEXT_ARENA = ns.L("Gurubashi Arena")
local TEXT_ARENA_NOTE = ns.L("Free-for-all PvP in Stranglethorn Vale; Short John Mithril takes the arena's quests.")
local TEXT_BRACKETS = ns.L("Battleground Levels")
local TEXT_PLAYERS = ns.L("%d players")
local TEXT_BRACKET = ns.L("your bracket %d-%d")
local TEXT_FROM = ns.L("from level %d")

local cards
local probe = {}

local function Cost(honor, mark, marks)
    local _, _, icon = Rep.Currency(Rep.HONOR)
    local text = TEXT_COST:format(BreakUpLargeNumbers(honor), ICON_TEXT:format(icon or 0))
    if not mark then return text end
    return text .. " " .. TEXT_COST:format(marks, ICON_TEXT:format(GetItemIconByID(mark)))
end

local function Usable(piece, class)
    if piece.classes then return (" " .. piece.classes .. " "):find(" " .. class .. " ", 1, true) ~= nil end
    local _, _, _, equipLoc, _, classID, subclassID = GetItemInfoInstant(piece.item)
    if not classID then return true end
    if equipLoc == CLOAK then subclassID = ANY_ARMOR end
    probe[FACT.CLASS], probe[FACT.SUBCLASS], probe[FACT.REQUIRED] = classID, subclassID, PREMIER_LEVEL
    return ClassCanUse(class, probe)
end

local function ByRank(a, b)
    return a.rank < b.rank
end

local function Card(byKey, list, key, title, seal, rank)
    local card = byKey[key]
    if card then return card end
    card = { premier = true, title = title, seal = seal, rank = rank, all = {}, pieces = {} }
    byKey[key] = card
    list[#list + 1] = card
    return card
end

local function BuildCards()
    cards = {}
    local byKey = {}
    for _, slot in ipairs(SLOT_ORDER) do
        Card(byKey, cards, slot, _G[SLOT_NAMES[slot]], Gear.seals[slot])
    end
    local others = {}
    for _, piece in ipairs(Gear[UnitFactionGroup("player")]) do
        local card = byKey[piece.slot]
        if not (card and piece.epic) then
            local rank = piece.rank or 0
            card = Card(byKey, others, "rank" .. rank, TEXT_RANK_CARD:format(rank), nil, rank)
        end
        card.all[#card.all + 1] = piece
    end
    table.sort(others, ByRank)
    for _, card in ipairs(others) do cards[#cards + 1] = card end
end

function ViewMixin:AddPremier(itemID, price, tip)
    local item = self:Add("item", itemID, nil, self:ItemRank(itemID), self:ItemUpgrade(itemID), price)
    item.boss, item.priceTip = nil, tip
end

function ViewMixin:DrawPremierCard(card, x, w)
    local top = self.cursor
    local box = self:OpenCard(x, w)
    local rank = self.rankInfo and self.rankInfo.renownLevel or 0
    local seal, need = card.seal, card.rank
    local right
    if seal then need, right = seal.rank, TEXT_SEAL_RANK:format(seal.rank) end
    self:Add("tier", card.title, ns.THEME.fg, rank >= (need or 0), right, #card.pieces)
    self:Space(CARD_GAP)
    self.column, self.itemRoom = PRICE_COLUMN, PRICE_ROOM
    if seal then self:AddPremier(seal.item, Cost(seal.honor)) end
    for _, piece in ipairs(card.pieces) do
        self:AddPremier(piece.item, Cost(piece.honor, piece.mark, piece.marks))
        if piece.epic then self:AddPremier(piece.epic, TEXT_WITH_SEAL, TEXT_SEAL_TIP) end
    end
    self.column, self.itemRoom = nil, nil
    return self:CloseCard(box, top)
end

function ViewMixin:DrawPremier(width)
    if not cards then BuildCards() end
    local _, class = UnitClass("player")
    local mine = self.filters.usableOnly
    local count = 0
    for _, card in ipairs(cards) do
        wipe(card.pieces)
        for _, piece in ipairs(card.all) do
            if not mine or Usable(piece, class) then card.pieces[#card.pieces + 1] = piece end
        end
        if #card.pieces > 0 then
            count = count + 1
            self:Gather(card)
        end
    end
    self:Section(TEXT_PREMIER, count)
    self:Space(SECTION_SPACE)
    self:Note(TEXT_PREMIER_NOTE)
    if width then self:DrawSplitGrid(width) else self:DrawGrid() end
end

function ViewMixin:DrawPvPQuests(title, note, data, out, pool)
    local list = Quests.List(data, out, pool, true, true)
    if #list == 0 then return end
    self:Section(title, #list)
    self:Space(SECTION_SPACE)
    self:Note(note)
    for i = 1, #list do self:Add("quest", list[i], i) end
    self.questsDrawn = true
    self:Space(SECTION_SPACE)
end

local function LegacyPoints(category, index)
    local id, name, _, _, _, _, _, _, _, icon, _, _, earned = GetAchievementInfo(category, index)
    return C_Traits.GetTraitCurrencyForAchievement(Constants.LegacyConsts.LEGACY_POINTS_TRAIT_CURRENCY_ID, id),
        name, icon, earned
end

function ViewMixin:DrawLegacy()
    local categories, count = PvP.legacyCategories, 0
    for _, category in ipairs(categories) do
        for index = 1, (GetCategoryNumAchievements(category)) do
            if LegacyPoints(category, index) > 0 then count = count + 1 end
        end
    end
    if count == 0 then return end
    self:Section(TEXT_LEGACY, count)
    self:Space(SECTION_SPACE)
    for _, category in ipairs(categories) do
        for index = 1, (GetCategoryNumAchievements(category)) do
            local points, name, icon, earned = LegacyPoints(category, index)
            if points > 0 then
                self:Add("line", icon, name, earned and DONE_CODE .. TEXT_DONE .. CODE_END or TEXT_POINTS:format(points))
            end
        end
    end
    self:Space(SECTION_SPACE)
end

local function Bracket(brackets, level)
    if level < brackets[1] then return nil, TEXT_FROM:format(brackets[1]) end
    for i = 1, #brackets, 2 do
        if level <= brackets[i + 1] then return true, TEXT_BRACKET:format(brackets[i], brackets[i + 1]) end
    end
    return true, nil
end

function ViewMixin:DrawBrackets()
    local list = PvP.battlegrounds
    self:Section(TEXT_BRACKETS, #list)
    self:Space(SECTION_SPACE)
    for _, bg in ipairs(list) do
        local open, right = Bracket(bg.brackets, self.playerLevel)
        local text = GetRealZoneText(bg.map) .. PLACE_DOT .. TEXT_PLAYERS:format(bg.players)
        self:Add("line", GetItemIconByID(bg.mark), open and text or ns.Color("muted", text), right, bg.mark)
    end
    self:Space(SECTION_SPACE)
end

function ViewMixin:DrawPvPGuide(width)
    if not S.Get("pvpGuide") then return end
    self:DrawPremier(width)
    self:DrawPvPQuests(TEXT_FIELD, TEXT_FIELD_NOTE, PvP.fieldOfHonor, self.fieldList, self.fieldPool)
    self:DrawLegacy()
    self:DrawPvPQuests(TEXT_ARENA, TEXT_ARENA_NOTE, PvP.arena, self.arenaList, self.arenaPool)
    self:DrawBrackets()
end
