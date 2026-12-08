-- Beasts.lua: the Beasts tab: the pet abilities beasts teach down the left, the picked one's ranks, and the beasts that teach the picked rank, with a waypoint to each.
local ns = _G.NaowhForever

local T = ns.THEME
local IsSpellKnown = C_SpellBook.IsSpellKnown

local Training = ns.Training
local S = Training.Settings
local Style = Training.Style
local Rows = Training.Rows
local V = Training.View
local Header, Take, Paint, Text, Icon = Rows.Header, Rows.Take, Rows.Paint, Rows.Text, Rows.Icon

local PET_BANK = Enum.SpellBookSpellBank.Pet
local SPELL, RANK, FIRST_BEAST = 1, 2, 3
local NAME, LOW, HIGH, MAP, X, Y = 2, 3, 4, 5, 6, 7
local LIST_W, LIST_ROW = 250, 44
local PANE_GAP = 20
local SELECTED_BAR, PICKED = 2, 0.10
local ICON_X, NAME_GAP, NAME_DROP, SUB_DROP, LINE_RIGHT = 10, 10, 8, 4, 8
local RANK_W, RANK_H, RANK_GAP = 76, 26, 6
local LEVEL_X, LEVEL_W, ZONE_RIGHT = 10, 90, 10
local FONT_SMALL, FONT, FONT_ROW = Style.FONT_SMALL, Style.FONT, Style.FONT_ROW
local TEXT_RANK = ns.L("Rank %d")
local TEXT_RANKS = ns.L("Ranks %d-%d")
local TEXT_PET_KNOWS = ns.L("Your pet knows Rank %d")
local TEXT_ABILITIES, TEXT_ABILITIES_NOTE = ns.L("PET ABILITIES"), ns.L("Taught by beasts you tame")
local TEXT_TEACHERS = ns.L("BEASTS THAT TEACH RANK %d")
local TEXT_TEACHERS_NOTE = ns.L("Click one for a waypoint")
local TEXT_NONE = ns.L("NO KNOWN BEAST TEACHES RANK %d")
local TEXT_LEVEL, TEXT_LEVELS = ns.L("Level %d"), ns.L("Level %d-%d")
local TEXT_UNKNOWN = ns.L("Where it lives is not known")
local TEXT_TOO_HIGH = ns.L("Above your level: you cannot tame it yet.")
local TEXT_WAYPOINT = ns.L("Click for a waypoint.")
local NOTE = " (%s)"

local BeastsView = {}
Training.BeastsView = BeastsView

function BeastsView.On()
    return Training.On() and S.Get("beastAbilities") and Training.PetAbilities.Hunter()
end

local function PetRank(ability)
    local known = 0
    for _, rank in ipairs(ability) do
        if IsSpellKnown(rank[SPELL], PET_BANK) then known = rank[RANK] end
    end
    return known
end

local function DefaultRank(ability)
    local level, pick = UnitLevel("player"), nil
    for i, rank in ipairs(ability) do
        for b = FIRST_BEAST, #rank do
            local low = rank[b][LOW]
            if low > 0 then
                if low <= level then pick = i end
                break
            end
        end
        if not pick and rank[FIRST_BEAST] then pick = i end
    end
    return pick or 1
end

local function Levels(beast)
    if beast[LOW] == 0 then return "" end
    if beast[LOW] == beast[HIGH] then return TEXT_LEVEL:format(beast[LOW]) end
    return TEXT_LEVELS:format(beast[LOW], beast[HIGH])
end

local function Zone(beast)
    local info = beast[MAP] > 0 and C_Map.GetMapInfo(beast[MAP])
    return info and info.name or TEXT_UNKNOWN
end

local function PaintRest(b, accent)
    b._rest = accent and T.accent or Style.BORDER_RGB
    b._border:SetColor(b._rest.r, b._rest.g, b._rest.b, 1)
end

local function Redraw()
    V.Render()
end

local function AbilityEnter(self)
    if not self.picked then self.band:SetAlpha(Style.HOVER) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spell)
    GameTooltip:Show()
end

local function AbilityLeave(self)
    if not self.picked then self.band:SetAlpha(0) end
    GameTooltip:Hide()
end

local function AbilityClick(self)
    V.beastAbility, V.beastRank = self.index, nil
    Redraw()
end

local function NewAbilityRow()
    local r = CreateFrame("Button", nil, V.body)
    r:SetSize(LIST_W, LIST_ROW)
    Rows.ListRow(r)
    r.bar = ns.Solid(r, "ARTWORK", T.accent, 1)
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(SELECTED_BAR)
    r.icon = Icon(r, Style.ROW_ICON)
    r.icon.edge:SetPoint("LEFT", ICON_X, 0)
    r.name = Text(r, FONT_ROW, nil)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", NAME_GAP, -NAME_DROP)
    r.sub = Text(r, FONT_SMALL, nil, T.muted)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -SUB_DROP)
    for _, line in ipairs({ r.name, r.sub }) do
        line:SetPoint("RIGHT", -LINE_RIGHT, 0)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
    end
    r:SetScript("OnEnter", AbilityEnter)
    r:SetScript("OnLeave", AbilityLeave)
    r:SetScript("OnClick", AbilityClick)
    return r
end

local function AbilityList(y)
    for i, ability in ipairs(ns.TrainingBeastAbilities) do
        local first, last = ability[1], ability[#ability]
        local r = Take("beastAbility", NewAbilityRow)
        r:SetPoint("TOPLEFT", V.body, "TOPLEFT", 0, y)
        r.index, r.spell = i, last[SPELL]
        r.picked = i == V.beastAbility
        r.bar:SetShown(r.picked)
        r.band:SetAlpha(r.picked and PICKED or 0)
        r.icon:SetTexture(C_Spell.GetSpellTexture(last[SPELL]))
        r.name:SetText(C_Spell.GetSpellName(last[SPELL]) or "")
        local known = PetRank(ability)
        r.sub:SetText(known > 0 and TEXT_PET_KNOWS:format(known)
            or first == last and TEXT_RANK:format(first[RANK]) or TEXT_RANKS:format(first[RANK], last[RANK]))
        Rows.Stripe(r)
        y = y - LIST_ROW
    end
    return y
end

local function NewRankButton()
    return ns.Button(V.body, "", RANK_W, RANK_H)
end

local function RankRow(ability, y)
    local w = math.min(RANK_W, math.floor((V.body:GetWidth() - V.paneX - (#ability - 1) * RANK_GAP) / #ability))
    for i, rank in ipairs(ability) do
        local b = Take("beastRank", NewRankButton)
        b:SetPoint("TOPLEFT", V.body, "TOPLEFT", V.paneX + (i - 1) * (w + RANK_GAP), y)
        b:SetWidth(w)
        b.label:SetText(TEXT_RANK:format(rank[RANK]))
        PaintRest(b, i == V.beastRank)
        b:SetAlpha(rank[FIRST_BEAST] and 1 or Style.UNPICKED_ALPHA)
        b._onClick = function()
            V.beastRank = i
            Redraw()
        end
    end
    return y - RANK_H - Style.SECTION_GAP
end

local function BeastEnter(self)
    self.band:SetAlpha(Style.HOVER)
    local beast = self.beast
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(beast[NAME], 1, 1, 1)
    local where = beast[LOW] > 0 and Levels(beast) .. Style.PLACE_DOT .. Zone(beast) or Zone(beast)
    GameTooltip:AddLine(where, T.muted.r, T.muted.g, T.muted.b)
    if beast[LOW] > UnitLevel("player") then
        local c = Style.WARN_RGB
        GameTooltip:AddLine(TEXT_TOO_HIGH, c.r, c.g, c.b, true)
    end
    if beast[MAP] > 0 then GameTooltip:AddLine(TEXT_WAYPOINT, T.muted.r, T.muted.g, T.muted.b) end
    GameTooltip:Show()
end

local function BeastLeave(self)
    self.band:SetAlpha(0)
    GameTooltip:Hide()
end

local function BeastClick(self)
    local beast = self.beast
    if beast[MAP] == 0 then return end
    ns.PlaceWaypoint(beast[NAME], beast[MAP], beast[X], beast[Y], NOTE:format(Levels(beast)),
        C_Spell.GetSpellTexture(self.spell))
end

local function NewBeastRow()
    local r = CreateFrame("Button", nil, V.body)
    r:SetHeight(Style.ROW_H)
    Rows.ListRow(r)
    r.level = Text(r, FONT_ROW, nil)
    r.level:SetPoint("LEFT", LEVEL_X, 0)
    r.level:SetWidth(LEVEL_W)
    r.level:SetJustifyH("LEFT")
    r.zone = Text(r, FONT, nil, T.muted)
    r.zone:SetPoint("RIGHT", -ZONE_RIGHT, 0)
    r.name = Text(r, FONT_ROW, nil)
    r.name:SetPoint("LEFT", r.level, "RIGHT", 0, 0)
    r.name:SetPoint("RIGHT", r.zone, "LEFT", -LEVEL_X, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:SetScript("OnEnter", BeastEnter)
    r:SetScript("OnLeave", BeastLeave)
    r:SetScript("OnClick", BeastClick)
    return r
end

local function BeastRows(rank, y)
    local level = UnitLevel("player")
    for i = FIRST_BEAST, #rank do
        local beast = rank[i]
        local r = Take("beast", NewBeastRow)
        r:SetPoint("TOPLEFT", V.body, "TOPLEFT", V.paneX, y)
        r:SetPoint("TOPRIGHT", V.body, "TOPRIGHT", 0, y)
        r.beast, r.spell = beast, rank[SPELL]
        r.level:SetText(Levels(beast))
        Paint(r.level, beast[LOW] > level and Style.WARN_RGB or T.fg)
        r.name:SetText(beast[NAME])
        r.zone:SetText(Zone(beast))
        Rows.Stripe(r)
        y = y - Style.ROW_H
    end
    return y
end

local function DrawPicked(ability, y)
    local rank = ability[V.beastRank]
    local known = PetRank(ability)
    y = Header(y, ns.Upper(C_Spell.GetSpellName(rank[SPELL]) or ""), nil,
        known > 0 and TEXT_PET_KNOWS:format(known) or nil)
    y = RankRow(ability, y)
    if not rank[FIRST_BEAST] then
        return Header(y, TEXT_NONE:format(rank[RANK]))
    end
    y = Header(y, TEXT_TEACHERS:format(rank[RANK]), #rank - FIRST_BEAST + 1, TEXT_TEACHERS_NOTE)
    return BeastRows(rank, y)
end

function BeastsView.Draw(y)
    local abilities = ns.TrainingBeastAbilities
    if not abilities[V.beastAbility] then V.beastAbility = 1 end
    local ability = abilities[V.beastAbility]
    if not ability[V.beastRank] then V.beastRank = DefaultRank(ability) end
    y = Header(y, TEXT_ABILITIES, #abilities, TEXT_ABILITIES_NOTE)
    local listBottom = AbilityList(y)
    V.paneX = LIST_W + PANE_GAP
    local bottom = DrawPicked(ability, y)
    V.paneX = 0
    return math.min(listBottom, bottom)
end
