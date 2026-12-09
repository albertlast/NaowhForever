-- FinderRoles.lua: Group Finder Roles, Groups / Players tabs on the Group Finder with role buttons for groups that need a role and players of a role, and class picks for players.
local ns = _G.NaowhForever

local S = ns.QoLSettings
local Parts = ns.Shared.Parts
local St = ns.Shared.Style

local BUTTON_SIZE = 22
local ICON_SIZE = 15
local BUTTON_GAP = 4
local LABEL_GAP = 8
local SET_GAP = 16
local ROW_DROP = 10
local OFF_ALPHA = 0.4
local HINT_WIDTH = 240
local TEXT_PLAYERS = ns.L("Players:")
local TEXT_NEEDS = ns.L("Groups need:")
local TEXT_PLAYER_TIP = ns.L("Show players who signed up as %s.")
local TEXT_NEED_TIP = ns.L("Show groups that still have room for a %s.")
local TEXT_ALL_HIDDEN = ns.L("Your Group Finder Roles picks hide every listing.")
local TEXT_CLASSES = ns.L("Classes")
local TEXT_CLASSES_TIP = ns.L("Show or hide players of a class.")
local TEXT_CLASS_TIP = ns.L("Click to show only %s, again to hide them, again to clear.")
local CLASS_ICON_SIZE = 18
local CLASS_PAD = 6
local CLASS_DROP = 4
local CROSS_SIZE = 16
local CROSS = "X"
local CLASS_OFF, CLASS_ONLY, CLASS_SKIP = 0, 1, 2
local CLASS_STATES = 3
local SKIP_RGB = { r = 0.9, g = 0.25, b = 0.2 }
local CLASS_ATLAS = "groupfinder-icon-class-%s"
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local TANK = { field = "tank", remaining = "TANK_REMAINING", atlas = "UI-LFG-RoleIcon-Tank-Micro-GroupFinder", name = "Tank" }
local HEALER = { field = "healer", remaining = "HEALER_REMAINING", atlas = "UI-LFG-RoleIcon-Healer-Micro-GroupFinder", name = "Healer" }
local DAMAGE = { field = "dps", remaining = "DAMAGER_REMAINING", atlas = "UI-LFG-RoleIcon-DPS-Micro-GroupFinder", name = "Damage" }

local PLAYERS = {
    label = TEXT_PLAYERS, tip = TEXT_PLAYER_TIP,
    { key = "finderRolesTank", role = TANK },
    { key = "finderRolesHealer", role = HEALER },
    { key = "finderRolesDps", role = DAMAGE },
}
local NEEDS = {
    label = TEXT_NEEDS, tip = TEXT_NEED_TIP,
    { key = "finderNeedTank", role = TANK },
    { key = "finderNeedHealer", role = HEALER },
    { key = "finderNeedDps", role = DAMAGE },
}

local pickKeys = {}
for _, pick in ipairs(PLAYERS) do pickKeys[pick.key] = true end
for _, pick in ipairs(NEEDS) do pickKeys[pick.key] = true end

local function ClassKey(class)
    return "finderClass" .. class
end
for _, class in ipairs(CLASSES) do pickKeys[ClassKey(class)] = true end

local finder, row
local events = CreateFrame("Frame")

local function On()
    return S.Get("enabled") and S.Get("finderRoles") and not ns.GamepadStandDown()
end

local function AnyPicked(set)
    for _, pick in ipairs(set) do
        if S.Get(pick.key) then return true end
    end
    return false
end

local COUNT_KEY = { tank = "TANK", healer = "HEALER", dps = "DAMAGER" }

local function Readable(t)
    if type(t) ~= "table" or issecretvalue(t) then return nil end
    if issecrettable and issecrettable(t) then return nil end
    return t
end

local function SoloRoles(resultID)
    local sources = {
        C_LFGList.GetSearchResultLeaderInfo and C_LFGList.GetSearchResultLeaderInfo(resultID),
        C_LFGList.GetSearchResultPlayerInfo(resultID, 1),
    }
    for i = 1, 2 do
        local roles = Readable(Readable(sources[i]) and sources[i].lfgRoles)
        if roles then
            local out, any = {}, false
            for field in pairs(COUNT_KEY) do
                local v = roles[field]
                if not issecretvalue(v) and v then out[field], any = true, true end
            end
            if any then return out end
        end
    end
    local counts = Readable(C_LFGList.GetSearchResultMemberCounts(resultID))
    if counts then
        local out, any = {}, false
        for field, key in pairs(COUNT_KEY) do
            local n = counts[key]
            if type(n) == "number" and not issecretvalue(n) and n > 0 then out[field], any = true, true end
        end
        if any then return out end
    end
end

local function PlayerWanted(resultID)
    local roles = SoloRoles(resultID)
    if not roles then return true end
    for _, pick in ipairs(PLAYERS) do
        if S.Get(pick.key) and roles[pick.role.field] then return true end
    end
    return false
end

local FIVE_PLAYERS, TEN_PLAYERS = 5, 10
local FIVE = { TANK = 1, HEALER = 1, DAMAGER = 3 }
local TEN = { TANK = 2, HEALER = 2, DAMAGER = 6 }
local COUNT_OF = { TANK_REMAINING = "TANK", HEALER_REMAINING = "HEALER", DAMAGER_REMAINING = "DAMAGER" }

local function Plain(v)
    if v == nil or issecretvalue(v) then return nil end
    return v
end

local function Caps(info)
    local acts = Plain(info.activityIDs)
    local act = type(acts) == "table" and Plain(acts[1])
    local a = act and Readable(C_LFGList.GetActivityInfoTable(act))
    local size = a and Plain(a.maxNumPlayers)
    if size == FIVE_PLAYERS then return FIVE end
    if size == TEN_PLAYERS then return TEN end
end

local function Remaining(counts, caps, key)
    local role = COUNT_OF[key]
    local cap = caps and caps[role]
    local have = Plain(counts[role])
    if cap and type(have) == "number" then return cap - have end
    local left = Plain(counts[key])
    return type(left) == "number" and left or 0
end

local function GroupWanted(resultID, info)
    local counts = Readable(C_LFGList.GetSearchResultMemberCounts(resultID))
    if not counts then return false end
    local caps = Caps(info)
    for _, pick in ipairs(NEEDS) do
        if S.Get(pick.key) and Remaining(counts, caps, pick.role.remaining) > 0 then return true end
    end
    return false
end

local function SoloClass(resultID)
    local sources = {
        C_LFGList.GetSearchResultLeaderInfo and C_LFGList.GetSearchResultLeaderInfo(resultID),
        C_LFGList.GetSearchResultPlayerInfo(resultID, 1),
    }
    for i = 1, 2 do
        local player = Readable(sources[i])
        local class = player and Plain(player.classFilename)
        if type(class) == "string" and class ~= "" then return class end
    end
end

local function ClassState(class)
    return S.Get(ClassKey(class)) or CLASS_OFF
end

local function AnyClassOnly()
    for _, class in ipairs(CLASSES) do
        if ClassState(class) == CLASS_ONLY then return true end
    end
    return false
end

local function ClassWanted(resultID)
    local class = SoloClass(resultID)
    if not class then return true end
    local state = ClassState(class)
    if state == CLASS_SKIP then return false end
    return state == CLASS_ONLY or not AnyClassOnly()
end

local GROUPS, SOLO = "groups", "players"
local TABS = {
    { key = GROUPS, label = "Groups", tip = ns.L("Groups you can join.") },
    { key = SOLO, label = "Players", tip = ns.L("Players looking for a group, to invite to yours.") },
}
local TAB_W = 190
local tab = GROUPS

local function Solo(info)
    local n = info.numMembers
    if type(n) ~= "number" or issecretvalue(n) then return nil end
    return n == 1
end

local function Visible(resultID)
    local info = Readable(C_LFGList.GetSearchResultInfo(resultID))
    if not info then return false end
    local mine = info.hasSelf
    if not issecretvalue(mine) and mine then return true end
    local delisted = info.isDelisted
    if not issecretvalue(delisted) and delisted then return false end
    local solo = Solo(info)
    if solo == nil then return true end
    if solo ~= (tab == SOLO) then return false end
    if C_ChatInfo.InChatMessagingLockdown() then return true end
    if solo then return ClassWanted(resultID) and (not AnyPicked(PLAYERS) or PlayerWanted(resultID)) end
    return not AnyPicked(NEEDS) or GroupWanted(resultID, info)
end

local built = {}
local builtRoot

local function Stash(root)
    if root == builtRoot then return end
    builtRoot = root
    wipe(built)
    for _, node in ipairs(root:GetNodes()) do
        local entry = { data = node:GetData(), children = {} }
        for _, child in ipairs(node:GetNodes()) do entry.children[#entry.children + 1] = child:GetData() end
        built[#built + 1] = entry
    end
end

local function Wanted(data)
    return type(data) == "table" and data.resultID and Visible(data.resultID)
end

local rebuilding = false

local function Rebuild()
    if rebuilding or not finder then return end
    local provider = finder.ScrollBox:GetDataProvider()
    local root = provider and provider.GetRootNode and provider:GetRootNode()
    if not (root and root == builtRoot and provider.Insert and provider.Remove) then return end
    rebuilding = true
    local view = finder.ScrollBox:GetView()
    view:DetachDataProviderCallbacks()
    local nodes = root:GetNodes()
    for i = #nodes, 1, -1 do provider:Remove(nodes[i]) end
    local on = On()
    for _, entry in ipairs(built) do
        if entry.data.resultID then
            if not on or Wanted(entry.data) then provider:Insert(entry.data) end
        elseif on then
            for _, data in ipairs(entry.children) do
                if Wanted(data) then provider:Insert(data) end
            end
        else
            local header = provider:Insert(entry.data)
            for _, data in ipairs(entry.children) do header:Insert(data) end
        end
    end
    view:AttachDataProviderCallbacks()
    provider:Invalidate()
    rebuilding = false
end

local function Prune()
    if not finder then return end
    local provider = finder.ScrollBox:GetDataProvider()
    local root = provider and provider.GetRootNode and provider:GetRootNode()
    if not (root and root.GetNodes) then return end
    Stash(root)
    if On() then Rebuild() end
end

local COMPACT_H = 42
local TOP_Y = -4
local NAME_MID = -10
local ACTIVITY_MID = -30
local EDGE_X = -26
local COUNTS_EDGE = -2
local NAME_END_GAP = 6
local NAME_LINE = { { key = "Level", gap = 4, text = true }, { key = "ClassIcon", gap = 3 },
    { key = "DiscordIcon", gap = 4 }, { key = "NewPlayerFriendlyIcon", gap = 2 } }

local function NameTail(entry)
    local tail = NAME_END_GAP
    for _, part in ipairs(NAME_LINE) do
        local piece = entry[part.key]
        if piece and piece:IsShown() then
            local w = Plain(part.text and piece:GetStringWidth() or piece:GetWidth()) or 0
            tail = tail + part.gap + w
        end
    end
    return tail
end
local PLAYSTYLE_GAP = 16
local compactOn = false

local function RowExtent(_, node)
    local data = node and node.GetData and node:GetData()
    if type(data) == "table" and data.resultID then return COMPACT_H end
    local view = finder.ScrollBox:GetView()
    local ok, extent = pcall(view.GetTemplateExtentFromElementData, view, node)
    return ok and type(extent) == "number" and extent or COMPACT_H
end

local function SetCompact(on)
    local view = finder and finder.ScrollBox.GetView and finder.ScrollBox:GetView()
    if not (view and view.SetElementExtentCalculator) or on == compactOn then return end
    compactOn = on
    view:SetElementExtentCalculator(on and RowExtent or nil)
end

local INSET_MAX = 60
local iconInset

local function RightmostShown(frame, best)
    for _, list in ipairs({ { frame:GetRegions() }, { frame:GetChildren() } }) do
        for _, part in ipairs(list) do
            if part:IsVisible() then
                if part.GetChildren then
                    best = RightmostShown(part, best)
                else
                    local right = Plain(part:GetRight())
                    if right then
                        right = right * part:GetEffectiveScale()
                        if not best or right > best then best = right end
                    end
                end
            end
        end
    end
    return best
end

local function FirstText(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" and region:IsShown() then
            local text = Plain(region:GetText())
            if text and text ~= "" then return region end
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsShown() then
            local found = FirstText(child)
            if found then return found end
        end
    end
end

local function LeftmostGlyph(frame, best)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" and region:IsVisible() then
            local text = Plain(region:GetText())
            local left, width, used = Plain(region:GetLeft()), Plain(region:GetWidth()), Plain(region:GetStringWidth())
            if text and text ~= "" and left and width and used then
                local justify = region:GetJustifyH()
                if justify == "RIGHT" then left = left + width - used
                elseif justify == "CENTER" then left = left + (width - used) / 2 end
                left = left * region:GetEffectiveScale()
                if not best or left < best then best = left end
            end
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsVisible() then best = LeftmostGlyph(child, best) end
    end
    return best
end

local function RolesLabel(display)
    local solo = display and display.Solo
    if not (solo and solo:IsShown()) then return nil end
    return FirstText(solo)
end

local rebuildQueued = false
local QueueRebuild

local sweepQueued = false

local function SweepHighlights()
    sweepQueued = false
    if not (finder and finder:IsShown()) then return end
    local inList = finder.ScrollBox:IsMouseOver()
    for _, entry in finder.ScrollBox:EnumerateFrames() do
        local wash = entry.Highlight
        if wash and entry.resultID then
            local over = inList and entry:IsShown() and entry:IsMouseOver()
            if wash:IsShown() ~= over then wash:SetShown(over) end
        end
    end
end

local function QueueSweep()
    if sweepQueued then return end
    sweepQueued = true
    C_Timer.After(0, SweepHighlights)
end

local function CompactRow(entry)
    if On() then QueueSweep() end
    if entry and entry.resultID and On() and not rebuildQueued then
        local info = Readable(C_LFGList.GetSearchResultInfo(entry.resultID))
        local delisted = info and info.isDelisted
        local mine = info and info.hasSelf
        if delisted and not issecretvalue(delisted) and not (mine and not issecretvalue(mine)) then QueueRebuild() end
    end
    if not (compactOn and entry and entry.resultID and entry.Name and entry.PartyIcon) then return end
    entry:SetHeight(COMPACT_H)
    local point, rel, relPoint, x = entry.PartyIcon:GetPoint(1)
    if point then
        entry.PartyIcon:ClearAllPoints()
        entry.PartyIcon:SetPoint(point, rel, relPoint, x, TOP_Y)
    end
    local display = entry.DataDisplay
    if display then
        local scale = Plain(display:GetScale()) or 1
        display:ClearAllPoints()
        display:SetPoint("RIGHT", entry, "TOPRIGHT", COUNTS_EDGE / scale, ACTIVITY_MID / scale)
    end
    local style = entry.PlaystyleLabel
    local styleW = 0
    local counts = display and display.RoleCount
    if style then
        local rowScale = entry:GetEffectiveScale()
        if not iconInset and counts and counts:IsVisible() then
            local blockRight, iconRight = Plain(counts:GetRight()), RightmostShown(counts)
            if blockRight and iconRight then
                local inset = blockRight * counts:GetEffectiveScale() - iconRight
                if inset >= 0 and inset < INSET_MAX * rowScale then iconInset = inset end
            end
        end
        local inset = (iconInset or 0) / rowScale
        local anchor, dx = RolesLabel(display), 0
        if not anchor and counts and counts:IsVisible() then
            local glyph, blockLeft = LeftmostGlyph(counts), Plain(counts:GetLeft())
            if glyph and blockLeft then
                anchor, dx = counts, (glyph - blockLeft * counts:GetEffectiveScale()) / rowScale
            end
        end
        local label = anchor
        style:ClearAllPoints()
        if anchor then
            style:SetPoint("LEFT", anchor, "LEFT", dx, NAME_MID - ACTIVITY_MID)
            style:SetJustifyH("LEFT")
            local text = Plain(style:GetText())
            local anchorLeft, rowRight = Plain(anchor:GetLeft()), Plain(entry:GetRight())
            if style:IsShown() and text and text ~= "" and anchorLeft and rowRight then
                local fromRight = rowRight - anchorLeft * anchor:GetEffectiveScale() / rowScale - dx
                styleW = math.max(fromRight, Plain(style:GetStringWidth()) or 0) + PLAYSTYLE_GAP
            end
        elseif counts then
            style:SetPoint("RIGHT", counts, "RIGHT", -inset, NAME_MID - ACTIVITY_MID)
        else
            style:SetPoint("RIGHT", entry, "TOPRIGHT", EDGE_X, NAME_MID)
        end
        if not label then
            style:SetJustifyH("RIGHT")
            local text = Plain(style:GetText())
            if style:IsShown() and text and text ~= "" then
                styleW = (Plain(style:GetStringWidth()) or 0) + PLAYSTYLE_GAP - EDGE_X - inset
            end
        end
    end
    if ns.ChatZonesFinderRow then ns.ChatZonesFinderRow(entry) end
    local full = Plain(entry.Name:GetUnboundedStringWidth())
    local left, rowLeft, rowW = Plain(entry.Name:GetLeft()), Plain(entry:GetLeft()), Plain(entry:GetWidth())
    if full and left and rowLeft and rowW then
        local room = rowW - (left - rowLeft) - styleW - NameTail(entry)
        entry.Name:SetWidth(math.max(1, math.min(full + 1, room)))
    end
end

local function CompactAll()
    if On() then QueueSweep() end
    if not compactOn then return end
    for _, entry in finder.ScrollBox:EnumerateFrames() do CompactRow(entry) end
end

local function AllHidden()
    local results = finder.results
    if finder.searching or finder.searchFailed or not results or #results == 0 then return false end
    for i = 1, #results do
        if Visible(results[i]) then return false end
    end
    return true
end

local function UpdateHint()
    row.hint:SetShown(AllHidden())
end

local function Paint(button)
    local picked = S.Get(button.pick.key)
    local edge = picked and ns.THEME.accent or ns.THEME.line
    button.edge:SetColor(edge.r, edge.g, edge.b, 1)
    button.icon:SetDesaturated(not picked)
    button.icon:SetAlpha(picked and 1 or OFF_ALPHA)
end

local function PaintEdge(button, color, lit)
    button.edge:SetColor(color.r, color.g, color.b, 1)
    button.icon:SetDesaturated(not lit)
end

local function PaintClasses()
    local any = false
    for _, button in ipairs(row.classes.buttons) do
        local state = ClassState(button.class)
        any = any or state ~= CLASS_OFF
        local edge = state == CLASS_ONLY and ns.THEME.accent or state == CLASS_SKIP and SKIP_RGB or ns.THEME.line
        PaintEdge(button, edge, state == CLASS_ONLY)
        button.icon:SetAlpha(state == CLASS_OFF and OFF_ALPHA or 1)
        button.cross:SetShown(state == CLASS_SKIP)
    end
    local toggle = row.classToggle
    PaintEdge(toggle, any and ns.THEME.accent or ns.THEME.line, any)
    toggle.icon:SetAlpha(any and 1 or OFF_ALPHA)
end

local function PaintRow()
    for _, button in ipairs(row.buttons) do Paint(button) end
    PaintClasses()
    if tab ~= SOLO then row.classes:Hide() end
    for _, part in ipairs(PLAYERS.parts) do part:SetShown(tab == SOLO) end
    for _, part in ipairs(NEEDS.parts) do part:SetShown(tab == GROUPS) end
    Parts.PaintTabs(row.tabs, tab)
end

local function Refresh()
    PaintRow()
    SetCompact(On())
    if not finder:IsShown() or finder.searching then return end
    Rebuild()
    UpdateHint()
    CompactAll()
    if On() then QueueSweep() end
end

function QueueRebuild()
    rebuildQueued = true
    C_Timer.After(0, function()
        rebuildQueued = false
        Refresh()
    end)
end

local function AfterUpdate()
    Prune()
    UpdateHint()
    CompactAll()
    if On() then SweepHighlights() end
end

local function AfterListUpdate()
    Prune()
    if On() then
        SweepHighlights()
        QueueSweep()
    end
end

local function OnClick(button)
    S.Set(button.pick.key, not S.Get(button.pick.key))
end

local function OnClassClick(button)
    S.Set(ClassKey(button.class), (ClassState(button.class) + 1) % CLASS_STATES)
end

local function ToggleClasses()
    row.classes:SetShown(not row.classes:IsShown())
end

local function PickTab(key)
    tab = key
    Refresh()
end

local function AddSet(set, after, gap)
    set.parts = {}
    local label = ns.Font(row, St.SMALL_SIZE)
    label:SetPoint("LEFT", after, "RIGHT", gap, 0)
    label:SetText(set.label)
    set.parts[1] = label
    local last = label
    for i, pick in ipairs(set) do
        local button = CreateFrame("Button", nil, row)
        button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
        button:RegisterForClicks("LeftButtonUp")
        button:SetPoint("LEFT", last, "RIGHT", i == 1 and LABEL_GAP or BUTTON_GAP, 0)
        button.edge = ns.Border(button)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(ICON_SIZE, ICON_SIZE)
        button.icon:SetPoint("CENTER")
        button.icon:SetAtlas(pick.role.atlas)
        Parts.Press(button)
        button.pick = pick
        button:SetScript("OnClick", OnClick)
        ns.Tooltip(button, pick.role.name, set.tip:format(ns.L(pick.role.name)))
        row.buttons[#row.buttons + 1] = button
        set.parts[#set.parts + 1] = button
        last = button
    end
    return label:GetStringWidth() + LABEL_GAP + #set * BUTTON_SIZE + (#set - 1) * BUTTON_GAP
end

local function IconButton(parent, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:RegisterForClicks("LeftButtonUp")
    button.edge = ns.Border(button)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(size, size)
    button.icon:SetPoint("CENTER")
    Parts.Press(button)
    return button
end

local function AddClasses(after)
    local toggle = IconButton(row, CLASS_ICON_SIZE)
    toggle:SetPoint("LEFT", after, "RIGHT", BUTTON_GAP, 0)
    local _, own = UnitClass("player")
    toggle.icon:SetAtlas(CLASS_ATLAS:format((own or CLASSES[1]):lower()))
    toggle:SetScript("OnClick", ToggleClasses)
    ns.Tooltip(toggle, TEXT_CLASSES, TEXT_CLASSES_TIP)
    PLAYERS.parts[#PLAYERS.parts + 1] = toggle
    local popup = CreateFrame("Frame", nil, row)
    popup:SetFrameStrata("DIALOG")
    popup:SetSize(CLASS_PAD * 2 + #CLASSES * BUTTON_SIZE + (#CLASSES - 1) * BUTTON_GAP, BUTTON_SIZE + CLASS_PAD * 2)
    popup:SetPoint("TOPRIGHT", toggle, "BOTTOMRIGHT", 0, -CLASS_DROP)
    ns.Solid(popup, "BACKGROUND", ns.THEME.panel, 1):SetAllPoints()
    ns.Border(popup)
    popup.buttons = {}
    for i, class in ipairs(CLASSES) do
        local button = IconButton(popup, CLASS_ICON_SIZE)
        button:SetPoint("LEFT", popup, "LEFT", CLASS_PAD + (i - 1) * (BUTTON_SIZE + BUTTON_GAP), 0)
        button.icon:SetAtlas(CLASS_ATLAS:format(class:lower()))
        button.cross = ns.Font(button, CROSS_SIZE, "OUTLINE", SKIP_RGB)
        button.cross:SetPoint("CENTER")
        button.cross:SetText(CROSS)
        button.class = class
        button:SetScript("OnClick", OnClassClick)
        local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
        ns.Tooltip(button, name, TEXT_CLASS_TIP:format(name))
        popup.buttons[i] = button
    end
    popup:Hide()
    row.classToggle, row.classes = toggle, popup
    return BUTTON_GAP + BUTTON_SIZE
end

local function MakeRow()
    row = CreateFrame("Frame", nil, finder)
    row:SetHeight(math.max(BUTTON_SIZE, St.TAB_H or BUTTON_SIZE))
    row:SetPoint("TOPLEFT", finder.CategoryDropdown, "BOTTOMLEFT", 0, -ROW_DROP)
    row:SetFrameLevel(finder.CategoryDropdown:GetFrameLevel() + 1)
    row.buttons = {}
    row.tabs = Parts.Tabs(row, TAB_W, TABS, PickTab, true)
    row.tabs.equal = true
    Parts.SetTabs(row.tabs, TABS)
    row.tabs:SetPoint("LEFT")
    local players = AddSet(PLAYERS, row.tabs, SET_GAP)
    players = players + AddClasses(PLAYERS.parts[#PLAYERS.parts])
    local needs = AddSet(NEEDS, row.tabs, SET_GAP)
    row:SetWidth(TAB_W + SET_GAP + math.max(players, needs))
    row.hint = ns.Font(row, St.TEXT_SIZE, nil, ns.THEME.muted)
    row.hint:SetWidth(HINT_WIDTH)
    row.hint:SetPoint("TOP", finder.NoResultsFound, "TOP")
    row.hint:SetText(TEXT_ALL_HIDDEN)
    row.hint:Hide()
end

local function HookFinder()
    if finder then return end
    local frame = _G.LFGBrowseFrame
    if not frame then return end
    finder = frame
    hooksecurefunc(finder, "UpdateResults", AfterUpdate)
    if finder.UpdateResultList then hooksecurefunc(finder, "UpdateResultList", AfterListUpdate) end
    if _G.LFGBrowseSearchEntry_Update then hooksecurefunc("LFGBrowseSearchEntry_Update", CompactRow) end
    MakeRow()
    finder:HookScript("OnHide", function() row.classes:Hide() end)
end

local function OnEvent()
    HookFinder()
    if finder then
        events:UnregisterEvent("ADDON_LOADED")
        Refresh()
    end
end

events:SetScript("OnEvent", OnEvent)

local function Apply()
    if not On() then
        events:UnregisterAllEvents()
        if row then
            row:Hide()
            Refresh()
        end
        return
    end
    HookFinder()
    if not finder then
        events:RegisterEvent("ADDON_LOADED")
        return
    end
    row:Show()
    Refresh()
end

local function OnSettingChanged(key)
    if key == "enabled" or key == "finderRoles" then
        Apply()
    elseif row and pickKeys[key] then
        Refresh()
    end
end

hooksecurefunc(S, "Set", OnSettingChanged)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)

ns.Shared.Settings.Page("QoL/Questing & Group", S):Card({
    id = "finderRoles", name = "Group Finder Roles", order = 45, switch = "finderRoles", switchWhy = ns.GamepadWhy,
    help = "Groups and Players tabs on the Group Finder, with role and class buttons to show only who you want.",
})
