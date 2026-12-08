-- PartyGrid.lua: Party Quest Grid: a dungeon's quests down the side, your group across the top, and where each member stands on each.
local ns = _G.NaowhForever

local T = ns.THEME
local J = ns.Journal
local S = J.Settings
local Quests = J.Quests
local View = J.View
local Kinds, Parts = View.Kinds, View.Parts
local St = J.Style
local QUEST_CODE, HAVE_RGB, BANG, QUESTION, CHECK = St.QUEST_CODE, St.HAVE_RGB, St.BANG, St.QUESTION, St.CHECK
local TEXT_SIZE, SMALL_SIZE, ROW_LEFT, MARK = St.TEXT_SIZE, St.SMALL_SIZE, St.ROW_LEFT, St.MARK

local HEAD_H, ROW_H = 20, 22
local CELL_W, CELL_GAP = 64, 4
local NAME_GAP = 8
local STRIPE = 0.04
local PARTY = { "party1", "party2", "party3", "party4" }

local TEXT_SECTION = ns.L("Party Quests")
local TEXT_UNKNOWN_MARK = "?"
local TEXT_CODE_END = "|r"
local WORDS = {
    pickup = ns.L("To pick up"), active = ns.L("In log"), ready = ns.L("Complete"), done = ns.L("Handed in"),
    none = ns.L("Cannot take it"), unknown = ns.L("Not known: they need Naowh Forever"),
}
local WORD_COLOR = {
    pickup = QUEST_CODE.pickup, active = QUEST_CODE.active, ready = QUEST_CODE.ready, done = QUEST_CODE.done,
}
local MARKS = {
    pickup = { BANG }, active = { QUESTION, T.muted }, ready = { QUESTION }, done = { CHECK, HAVE_RGB },
}

local units = {}

local function Units()
    wipe(units)
    units[1] = "player"
    for i = 1, math.min(GetNumSubgroupMembers(), #PARTY) do units[#units + 1] = PARTY[i] end
    return units
end

local function ShortName(unit)
    local name = UnitName(unit)
    if not name or issecretvalue(name) then return unit end
    return name
end

local function CellX(row, i)
    return row:GetWidth() - (#row.units - i + 1) * (CELL_W + CELL_GAP)
end

local function NewCell(row)
    local cell = {}
    cell.mark = row:CreateTexture(nil, "ARTWORK")
    cell.mark:SetSize(MARK, MARK)
    cell.text = ns.Font(row, SMALL_SIZE, nil, T.muted)
    cell.text:SetJustifyH("CENTER")
    cell.text:SetWordWrap(false)
    cell.text:SetWidth(CELL_W)
    row.cells[#row.cells + 1] = cell
    return cell
end

local function PaintMark(cell, state)
    local look = MARKS[state]
    cell.mark:SetShown(look ~= nil)
    cell.text:SetText(state == "unknown" and TEXT_UNKNOWN_MARK or "")
    if not look then return end
    local tint = look[2]
    cell.mark:SetTexture(look[1])
    cell.mark:SetDesaturated(tint ~= nil)
    if tint then cell.mark:SetVertexColor(tint.r, tint.g, tint.b) else cell.mark:SetVertexColor(1, 1, 1) end
end

local function HideCells(row, from)
    for i = from, #row.cells do
        row.cells[i].mark:Hide()
        row.cells[i].text:Hide()
    end
end

local function NewRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.cells = {}
    row.name = ns.Font(row, TEXT_SIZE, nil, T.fg)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetPoint("LEFT", ROW_LEFT, 0)
    return row
end

local function SetHead(row, list)
    row.units = list
    row.name:SetText("")
    for i, unit in ipairs(list) do
        local cell = row.cells[i] or NewCell(row)
        cell.mark:Hide()
        local color = Parts.ClassColor(select(2, UnitClass(unit)))
        cell.text:SetTextColor(color.r, color.g, color.b)
        cell.text:SetText(ShortName(unit))
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT", CellX(row, i), 0)
        cell.text:Show()
    end
    HideCells(row, #list + 1)
    return HEAD_H
end

local function RowEnter(row)
    row.hover:Show()
    if not Parts.Tip(row, "ANCHOR_RIGHT") then return end
    GameTooltip:SetText(Quests.Name(row.quest), 1, 1, 1)
    for i, unit in ipairs(row.units) do
        local state = row.states[i]
        local code = WORD_COLOR[state]
        GameTooltip:AddDoubleLine(ShortName(unit), (code or "") .. WORDS[state] .. (code and TEXT_CODE_END or ""),
            T.fg.r, T.fg.g, T.fg.b, T.muted.r, T.muted.g, T.muted.b)
    end
    GameTooltip:Show()
end

local function RowLeave(row)
    row.hover:Hide()
    GameTooltip:Hide()
end

local function NewQuestRow(parent)
    local row = NewRow(parent)
    row.states = {}
    row.hover = ns.Solid(row, "BACKGROUND", T.fg, St.HOVER)
    row.hover:SetAllPoints()
    row.hover:Hide()
    row.stripe = ns.Solid(row, "BACKGROUND", T.fg, STRIPE)
    row.stripe:SetAllPoints()
    row:EnableMouse(true)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", RowLeave)
    return row
end

local function SetQuestRow(row, quest, list, states, striped)
    row.quest, row.units = quest, list
    row.stripe:SetShown(striped)
    row.name:SetText(Quests.Name(quest))
    row.name:SetPoint("RIGHT", row, "LEFT", CellX(row, 1) - NAME_GAP, 0)
    for i = 1, #list do
        local cell = row.cells[i] or NewCell(row)
        row.states[i] = states[i]
        cell.text:SetTextColor(T.muted.r, T.muted.g, T.muted.b)
        PaintMark(cell, states[i])
        local x = CellX(row, i)
        cell.mark:ClearAllPoints()
        cell.mark:SetPoint("LEFT", x + (CELL_W - MARK) / 2, 0)
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT", x, 0)
        cell.text:Show()
    end
    HideCells(row, #list + 1)
    return ROW_H
end

Kinds.partyHead = { New = NewRow, Set = SetHead }
Kinds.partyQuest = { New = NewQuestRow, Set = SetQuestRow }

local function OpenGrid()
    S.Set("partyOpen", not S.Get("partyOpen"))
end

local function Fill(states, list, quest, dungeon)
    local any = false
    for i, unit in ipairs(list) do
        local state = J.PartyQuests.Cell(unit, quest, dungeon)
        states[i] = state
        if state ~= "none" and state ~= "unknown" then any = true end
    end
    return any
end

function View.Mixin:DrawPartyGrid(dungeon, before)
    if not (J.PartyQuests.On() and IsInGroup() and dungeon.quests) then return end
    J.PartyQuests.Want(dungeon)
    if before then self:Space(before) end
    local list = Units()
    local open = S.Get("partyOpen")
    self:Add("section", TEXT_SECTION, nil, open, OpenGrid)
    if not open then return end
    self:Add("partyHead", list)
    self.partyStates = self.partyStates or {}
    local n = 0
    for _, quest in ipairs(dungeon.quests.quests) do
        local states = self.partyStates[n + 1]
        if not states then
            states = {}
            self.partyStates[n + 1] = states
        end
        if Fill(states, list, quest, dungeon) then
            n = n + 1
            self:Add("partyQuest", quest, list, states, n % 2 == 0)
        end
    end
    self:Space(St.SECTION_SPACE)
end
