-- Sets.lua: the Item Sets page's rules: Forever's item sets, its picks, which sets fit them, your pieces and where each comes from (J.Sets).
local ns = _G.NaowhForever

local GetItemSetInfo = C_Item.GetItemSetInfo
local GetAreaInfo = C_Map.GetAreaInfo
local Owned = ns.Shared.Items.Owned

local J = ns.Journal
local PLACE_DOT = ns.Shared.Style.PLACE_DOT

local ALL_CLASSES = 0
local KIND_PICK = { vendor = "other", world = "other" }
local TEXT_COUNT = "%d/%d"
local TEXT_BONUS = "(%d) "
local TEXT_ROLE = "%s (%s)"
local ROLE_NAME = { tank = ns.L("Tank"), healer = ns.L("Healer"), caster = ns.L("Caster"), melee = ns.L("Melee") }
local TEXT_SOURCE = { dungeon = ns.L("Drop"), raid = ns.L("Drop"), world = ns.L("Drop"), vendor = ns.L("Vendor"),
    quest = ns.L("Quest"), crafted = ns.L("Crafted"), pvp = ns.L("PvP") }
local TEXT_TRASH = ns.L("Trash")

local GROUPS = {
    { title = ns.L("Kind"), hint = ns.L("Lists the sets of any kind you pick."), picks = {
        { label = ns.L("Dungeon"), kind = "dungeon" },
        { label = ns.L("Raid"), kind = "raid" },
        { label = ns.L("PvP"), kind = "pvp" },
        { label = ns.L("Crafted"), kind = "crafted" },
        { label = ns.L("Quest"), kind = "quest" },
        { label = ns.L("Other"), kind = "other" },
    } },
    { title = ns.L("Show"), hint = ns.L("Lists only the sets that fit every one you pick."), picks = {
        { label = ns.L("Your Class") },
        { label = ns.L("Started") },
    } },
}
local KIND, SHOW = GROUPS[1], GROUPS[2]
local MINE, STARTED = SHOW.picks[1], SHOW.picks[2]

local CLASS_BITS = 2
local classBit
local picked = { [MINE] = true }
local open = {}
local togglers = {}
local places
local owned = {}
local shownView
local pruned = false

local function Choose(group)
    wipe(group.chosen)
    for _, pick in ipairs(group.picks) do
        if picked[pick] then group.chosen[#group.chosen + 1] = pick end
    end
end

local function OwnedCount(set)
    local n = 0
    for _, id in ipairs(set.items) do
        if Owned(id) then n = n + 1 end
    end
    owned[set] = n
    return n
end

local function KindFits(set)
    local chosen = KIND.chosen
    if #chosen == 0 then return true end
    local kind = KIND_PICK[set.kind] or set.kind
    for i = 1, #chosen do
        if chosen[i].kind == kind then return true end
    end
    return false
end

local function ShowFits(set)
    if not classBit then classBit = CLASS_BITS ^ (select(3, UnitClass("player")) - 1) end
    if picked[MINE] and set.classes ~= ALL_CLASSES
        and math.floor(set.classes / classBit) % CLASS_BITS == 0 then return false end
    if picked[STARTED] and owned[set] == 0 then return false end
    return true
end

local function PruneKinds()
    pruned = true
    local listed = {}
    for _, set in ipairs(J.ItemSets) do listed[KIND_PICK[set.kind] or set.kind] = true end
    for i = #KIND.picks, 1, -1 do
        if not listed[KIND.picks[i].kind] then table.remove(KIND.picks, i) end
    end
end

local function IndexPlaces()
    places = {}
    local wanted = {}
    for _, set in ipairs(J.ItemSets) do
        for _, id in ipairs(set.items) do wanted[id] = true end
    end
    for _, dungeon in ipairs(J.Dungeons()) do
        for _, wing in ipairs(dungeon.wings) do
            for _, boss in ipairs(wing.bosses) do
                for _, id in ipairs(boss.loot or {}) do
                    if wanted[id] and not places[id] then
                        places[id] = { boss = boss, dungeon = dungeon,
                            text = (boss.trash and TEXT_TRASH or boss.name) .. PLACE_DOT .. dungeon.name }
                    end
                end
            end
        end
    end
end

local function SourceText(itemID)
    local source = J.SetSources[itemID]
    if not source then return nil end
    local text = TEXT_SOURCE[source[1]]
    if source[2] then text = text .. PLACE_DOT .. source[2] end
    local zone = source[3] and GetAreaInfo(source[3])
    if zone and zone ~= "" then text = text .. PLACE_DOT .. zone end
    return text
end

for _, group in ipairs(GROUPS) do
    group.chosen = {}
    for _, pick in ipairs(group.picks) do pick.group = group end
end
Choose(SHOW)

local Sets = {}
J.Sets = Sets
for _, group in ipairs(GROUPS) do group.rules = Sets end

function Sets.Groups()
    if not pruned then PruneKinds() end
    return GROUPS
end

function Sets.Label(pick)
    return pick.label
end

function Sets.Picked(pick)
    return picked[pick] == true
end

function Sets.Toggle(pick)
    picked[pick] = not picked[pick] or nil
    Choose(pick.group)
end

function Sets.Collect(out)
    wipe(out)
    local n = 0
    for _, set in ipairs(J.ItemSets) do
        OwnedCount(set)
        if KindFits(set) and ShowFits(set) then
            n = n + 1
            out[n] = set
        end
    end
    return n
end

function Sets.Name(set)
    local name = GetItemSetInfo(set.id)
    name = name and name ~= "" and name or set.name
    if set.role then return TEXT_ROLE:format(name, ROLE_NAME[set.role]) end
    return name
end

function Sets.Count(set)
    return TEXT_COUNT:format(owned[set] or OwnedCount(set), #set.items)
end

function Sets.IsOpen(set)
    return open[set] == true
end

function Sets.Toggler(set, view)
    shownView = view
    local toggle = togglers[set]
    if not toggle then
        toggle = function()
            open[set] = not open[set] or nil
            shownView:Redraw()
        end
        togglers[set] = toggle
    end
    return toggle
end

function Sets.Where(itemID)
    if not places then IndexPlaces() end
    local place = places[itemID]
    if place then return place.text, place.boss, place.dungeon end
    return SourceText(itemID)
end

function Sets.BonusPrefix(pieces, set)
    local text = TEXT_BONUS:format(pieces)
    return (owned[set] or 0) >= pieces and ns.Color("accent", text) or ns.Color("muted", text)
end
