-- AltRecipeTooltip.lua: Alts on Recipe Tooltips: which of your alts know a recipe item's recipe, or can learn it.
local ns = _G.NaowhForever

local GetItemInfoInstant = C_Item.GetItemInfoInstant

local T = ns.THEME
local P = ns.Professions
local S = P.Settings
local Alts = P.Alts
local Style = P.Style

local CLASS_INDEX = 6
local WHITE = 1
local TEXT_TITLE = ns.L("Your alts")
local STATUS_TEXT = {
    known = ns.L("Known"),
    ready = ns.L("Can learn"),
    later = ns.L("At skill %d (has %d)"),
    rank = ns.L("Next rank, skill %d (has %d)"),
}
local STATUS_RGB = { ready = Style.READY_RGB, later = Style.GOLD_RGB, rank = Style.RANK_RGB }

local hooked

local function On()
    return Alts.On() and S.Get("altRecipeTooltip")
end

local function Who(row)
    if ns.ClassColoredName then return ns.ClassColoredName(row.who, row.class) end
    return row.who
end

local function OnItemTooltip(tooltip, data)
    if not On() or tooltip:IsForbidden() then return end
    local id = data and data.id
    if not id or (issecretvalue and issecretvalue(id)) then return end
    if select(CLASS_INDEX, GetItemInfoInstant(id)) ~= Enum.ItemClass.Recipe then return end
    local rows = Alts.ForRecipe(id)
    if #rows == 0 then return end
    tooltip:AddLine(TEXT_TITLE, T.accent.r, T.accent.g, T.accent.b)
    for _, row in ipairs(rows) do
        local color = STATUS_RGB[row.status] or T.muted
        tooltip:AddDoubleLine(Who(row), STATUS_TEXT[row.status]:format(row.need, row.skill), WHITE, WHITE, WHITE,
            color.r, color.g, color.b)
    end
end

local function Apply()
    if hooked or not On() then return end
    hooked = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
end

S.OnChange(function(key)
    if key == "enabled" or key == "altProfessions" or key == "altRecipeTooltip" then Apply() end
end)
ns.OnApply(Apply)
