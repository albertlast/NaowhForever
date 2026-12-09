-- Run with Lua 5.1 from the repository root: Group Finder Roles.
-- Off it builds and hooks nothing. On, the Group Finder gets a Groups and a Players tab: the open tab's
-- rows move out from under the game's headers, the headers go, and listings that miss the role picks
-- or are delisted leave the list. Players match any role they signed up with; groups are counted
-- against what their size holds (UBRS: 2 tanks). Only the row under the mouse keeps its hover wash.
-- On the Players tab each class can be shown only or hidden. In chat messaging lockdown the game's list
-- is left untouched. The add-on never calls the Group Finder's own refresh nor sets the view's extent
-- calculator: whatever those write from add-on code is tainted, and the game's own list code then
-- errors on secret results or blocks the Group Finder's search.
local NOTHING = function() end
local frames = {}
local lockdown = false
local timers = {}

local function Region()
    local r = { shown = true }
    function r:SetPoint() end
    function r:ClearAllPoints() end
    function r:SetSize() end
    function r:SetWidth(w) self.width = w end
    function r:SetHeight(h) self.height = h end
    function r:SetText(t) self.text = t end
    function r:GetText() return self.text end
    function r:GetStringWidth() return 40 end
    function r:GetUnboundedStringWidth() return self.full or 40 end
    function r:SetAllPoints() end
    function r:SetAtlas(a) self.atlas = a end
    function r:SetDesaturated(d) self.desaturated = d end
    function r:SetAlpha(a) self.alpha = a end
    function r:SetJustifyH(j) self.justify = j end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(s) self.shown = s and true or false end
    function r:IsShown() return self.shown end
    function r:IsVisible() return self.shown end
    function r:GetEffectiveScale() return 1 end
    function r:GetScale() return 1 end
    return r
end

local function Frame()
    local f = Region()
    f.scripts, f.events = {}, {}
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    function f:RegisterForClicks() end
    function f:SetFrameLevel() end
    function f:GetFrameLevel() return 1 end
    function f:CreateTexture() return Region() end
    function f:GetRegions() end
    function f:GetChildren() end
    function f:SetFrameStrata() end
    function f:HookScript(name, fn) self.hooked = self.hooked or {} self.hooked[name] = fn end
    frames[#frames + 1] = f
    return f
end

local listings = {
    [1] = { hasSelf = true, numMembers = 1, roles = { tank = true } },
    [2] = { numMembers = 1, roles = { healer = true, dps = true }, class = "PRIEST" },
    [3] = { numMembers = 1, roles = { dps = true }, class = "MAGE" },
    [4] = { numMembers = 9, act = 1, counts = { TANK = 2, HEALER = 1, DAMAGER = 6, TANK_REMAINING = 1 } },
    [5] = { numMembers = 9, act = 1, counts = { TANK = 1, HEALER = 2, DAMAGER = 6, HEALER_REMAINING = 1 } },
    [6] = { numMembers = 3, act = 3, counts = { TANK = 1, HEALER = 0, DAMAGER = 2 } },
    [7] = { numMembers = 2, act = 2, isDelisted = true, counts = { TANK = 0, HEALER = 0, DAMAGER = 2 } },
}
local activities = {
    [1] = { fullName = "Upper Blackrock Spire", maxNumPlayers = 10, mapID = 229 },
    [2] = { fullName = "Scholomance", maxNumPlayers = 5, mapID = 289 },
    [3] = { fullName = "Lower Blackrock Spire", maxNumPlayers = 5, mapID = 229 },
}

local view = { attached = true }
local layouts = 0

local function Changed()
    if view.attached then layouts = layouts + 1 end
end

local function Node(data, parent)
    local n = { data = data, nodes = {}, parent = parent }
    function n:GetData() return self.data end
    function n:GetNodes() return self.nodes end
    function n:Insert(d)
        Changed()
        return Node(d, self)
    end
    if parent then parent.nodes[#parent.nodes + 1] = n end
    return n
end

local root
local provider = {}
function provider:GetRootNode() return root end
function provider:UncollapseAll() self.opened = true end
function provider:Insert(data)
    Changed()
    return Node(data, root)
end
function provider:Invalidate() Changed() end
function provider:Remove(node)
    Changed()
    local list = node.parent.nodes
    for i, n in ipairs(list) do
        if n == node then table.remove(list, i) return end
    end
end

local function BuildTree()
    root = Node({})
    Node({ resultID = 1 }, root)
    local groups = Node({ header = "Groups" }, root)
    for _, id in ipairs({ 4, 5, 6, 7 }) do Node({ resultID = id }, groups) end
    local players = Node({ header = "Players" }, root)
    for _, id in ipairs({ 2, 3 }) do Node({ resultID = id }, players) end
end

local function Shown()
    local ids = {}
    for _, n in ipairs(root.nodes) do ids[#ids + 1] = n.data.resultID or n.data.header end
    return table.concat(ids, " ")
end

function view:DetachDataProviderCallbacks() self.attached = false end
function view:AttachDataProviderCallbacks() self.attached = true end
function view:SetElementExtentCalculator(fn) self.calc = fn end
function view:GetTemplateExtentFromElementData() return 30 end

local rowFrames = {}
local resultHooks, listHooks, rowHooks = {}, {}, {}
local blizzardRefreshes = 0
local finder = Frame()
finder.results, finder.totalResults, finder.searching, finder.searchFailed = { 1, 2, 3, 4, 5, 6, 7 }, 7, false, false
finder.CategoryDropdown, finder.NoResultsFound = Frame(), Region()
finder.ScrollBox = {
    GetDataProvider = function() return provider end,
    GetView = function() return view end,
    EnumerateFrames = function() return ipairs(rowFrames) end,
    IsMouseOver = function() return true end,
}
local fromGame = false
function finder.UpdateResults()
    assert(fromGame, "the add-on called the Group Finder's refresh")
    blizzardRefreshes = blizzardRefreshes + 1
    BuildTree()
    for _, fn in ipairs(resultHooks) do fn(finder) end
end
function finder.UpdateResultList()
    assert(fromGame, "the add-on called the Group Finder's list refresh")
    BuildTree()
    for _, fn in ipairs(listHooks) do fn(finder) end
end

local settings = { enabled = true }
local setHooks, applyHooks = {}, {}
local S = { Get = function(k) return settings[k] end }
function S.Set(k, v)
    settings[k] = v
    for _, fn in ipairs(setHooks) do fn(k, v) end
end
local card
local tips = {}
local tabBar
local ns = { GamepadStandDown = function() return false end,
    QoLSettings = S,
    Apply = NOTHING,
    THEME = { muted = {}, accent = { r = 1, g = 1, b = 1 }, line = { r = 0, g = 0, b = 0 } },
    L = function(key, ...) if select("#", ...) > 0 then return key:format(...) end return key end,
    Font = function() return Region() end,
    Solid = function() return Region() end,
    Border = function() return { SetColor = NOTHING } end,
    Tooltip = function(frame, title, body) tips[#tips + 1] = { frame = frame, title = title, body = body } end,
    Shared = {
        Parts = {
            Press = NOTHING,
            Tabs = function(_, _, items, onPick)
                tabBar = Frame()
                tabBar.items, tabBar.onPick = items, onPick
                return tabBar
            end,
            SetTabs = NOTHING,
            PaintTabs = function(bar, shown) bar.shownTab = shown end,
        },
        Style = { SMALL_SIZE = 11, TEXT_SIZE = 12, TAB_H = 22 },
        Settings = { Page = function() return { Card = function(_, c) card = c end } end },
    },
}
function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
local env = setmetatable({
    NaowhForever = ns,
    CreateFrame = Frame,
    UnitClass = function() return "Warrior", "WARRIOR" end,
    issecretvalue = function() return false end,
    issecrettable = function() return false end,
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end },
    C_ChatInfo = { InChatMessagingLockdown = function() return lockdown end },
    C_LFGList = {
        GetSearchResultInfo = function(id)
            local l = listings[id]
            return l and { numMembers = l.numMembers, hasSelf = l.hasSelf, isDelisted = l.isDelisted,
                activityIDs = { l.act or 1 } }
        end,
        GetSearchResultLeaderInfo = function(id) return { lfgRoles = listings[id].roles, classFilename = listings[id].class } end,
        GetSearchResultPlayerInfo = function() return nil end,
        GetSearchResultMemberCounts = function(id) return listings[id].counts or {} end,
        GetActivityInfoTable = function(act) return activities[act] end,
    },
    LFGBrowseSearchEntry_Update = NOTHING,
    hooksecurefunc = function(t, name, fn)
        if t == S then setHooks[#setHooks + 1] = fn
        elseif t == ns then applyHooks[#applyHooks + 1] = fn
        elseif t == "LFGBrowseSearchEntry_Update" then rowHooks[#rowHooks + 1] = name
        elseif t == finder and name == "UpdateResults" then resultHooks[#resultHooks + 1] = fn
        elseif t == finder and name == "UpdateResultList" then listHooks[#listHooks + 1] = fn
        else error("unexpected hook " .. tostring(name)) end
    end,
}, { __index = _G })
env._G = env
env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local function Game(name)
    fromGame = true
    finder[name](finder)
    fromGame = false
end
local chunk = assert(loadfile("NaowhForever_QoL/Questing/FinderRoles.lua"))
local first = #frames
setfenv(chunk, env)
chunk()
local events, boot = frames[first + 1], frames[first + 2]

local function RunTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end

local function Row(id, over)
    local entry = Region()
    entry.resultID = id
    entry.Name, entry.PartyIcon, entry.PlaystyleLabel, entry.Highlight = Region(), Region(), Region(), Region()
    entry.PartyIcon.GetPoint = function() return "TOPLEFT", entry, "TOPLEFT", 8, -14 end
    entry.Highlight.shown = not over
    entry.IsMouseOver = function() return over end
    entry.GetLeft = function() return 0 end
    entry.GetRight = function() return 445 end
    entry.GetWidth = function() return 445 end
    entry.Name.GetLeft = function() return 27 end
    entry.Name.full = 500
    return entry
end

local count = 0
local function Case(name, fn) fn(); count = count + 1; print("PASS " .. name) end

Case("the card is on Questing & Group, one short sentence", function()
    assert(card and card.switch == "finderRoles")
    assert(#card.help < 100 and not card.help:find("%. "), "help is one sentence under 100 characters")
end)

Case("off by default: nothing built, hooked or listened to", function()
    boot.scripts.OnEvent(boot, "PLAYER_LOGIN")
    assert(next(events.events) == nil)
    assert(#rowHooks == 0 and #resultHooks == 0 and #listHooks == 0)
    assert(blizzardRefreshes == 0)
end)

Case("on before the Group Finder loads: waits for it", function()
    S.Set("finderRoles", true)
    assert(events.events.ADDON_LOADED and #rowHooks == 0)
end)

Case("the Group Finder loads: hooks results, the list and rows; tabs open on Groups", function()
    env.LFGBrowseFrame = finder
    events.scripts.OnEvent(events, "ADDON_LOADED")
    assert(not events.events.ADDON_LOADED)
    assert(#rowHooks == 1 and #resultHooks == 1 and #listHooks == 1)
    assert(#tips == 16 and tips[1].title == "Tank" and tips[1].body == "Show players who signed up as Tank.")
    assert(tabBar and #tabBar.items == 2 and tabBar.shownTab == "groups")
end)

Case("Groups tab: headers go, groups move up, players and delisted groups leave", function()
    layouts = 0
    Game("UpdateResults")
    assert(Shown() == "1 4 5 6", "got " .. Shown())
    assert(layouts == 1, "a rebuild laid the list out " .. layouts .. " times")
end)

Case("Groups need Tank: UBRS holds 2 tanks, a 5-player dungeon 1, LBRS on the same map 1", function()
    S.Set("finderNeedTank", true)
    assert(Shown() == "1 5", "got " .. Shown())
    S.Set("finderNeedTank", false)
end)

Case("Groups need Healer: UBRS holds 2 healers", function()
    S.Set("finderNeedHealer", true)
    assert(Shown() == "1 4 6", "got " .. Shown())
    S.Set("finderNeedHealer", false)
end)

Case("Players tab: players only, your own listing stays", function()
    tabBar.onPick("players")
    assert(tabBar.shownTab == "players")
    assert(Shown() == "1 2 3", "got " .. Shown())
end)

Case("a player listed as Healer and Damage shows under both, not under Tank", function()
    S.Set("finderRolesHealer", true)
    assert(Shown() == "1 2", "got " .. Shown())
    S.Set("finderRolesHealer", false)
    S.Set("finderRolesDps", true)
    assert(Shown() == "1 2 3", "got " .. Shown())
    S.Set("finderRolesDps", false)
    S.Set("finderRolesTank", true)
    assert(Shown() == "1", "got " .. Shown())
end)

local function ClassButton(class)
    local classes
    for _, f in ipairs(frames) do
        if f.buttons and f.classes then classes = f.classes end
    end
    for _, button in ipairs(classes.buttons) do
        if button.class == class then return button, classes end
    end
end

Case("classes: one click shows only that class, the next hides it, the next clears it", function()
    S.Set("finderRolesTank", false)
    local mage, popup = ClassButton("MAGE")
    assert(#popup.buttons == 9 and #tips == 16, "9 class buttons and a Classes button, each with a tooltip")
    mage.scripts.OnClick(mage)
    assert(Shown() == "1 3", "got " .. Shown())
    mage.scripts.OnClick(mage)
    assert(Shown() == "1 2", "got " .. Shown())
    assert(mage.cross.shown, "a hidden class is crossed out")
    mage.scripts.OnClick(mage)
    assert(Shown() == "1 2 3", "got " .. Shown())
end)

Case("classes and roles both have to match; a player of unknown class stays", function()
    S.Set("finderClassPRIEST", 1)
    S.Set("finderRolesDps", true)
    assert(Shown() == "1 2", "got " .. Shown())
    listings[3].class = nil
    Game("UpdateResults")
    assert(Shown() == "1 2 3", "got " .. Shown())
    listings[3].class = "MAGE"
    S.Set("finderRolesDps", false)
    S.Set("finderClassPRIEST", 0)
    S.Set("finderRolesTank", true)
end)

Case("every listing filtered: the hint says the picks did it", function()
    listings[1].hasSelf, listings[1].roles = false, { dps = true }
    Game("UpdateResults")
    local hint
    for _, f in ipairs(frames) do
        if f.buttons and f.hint then hint = f.hint end
    end
    assert(hint and hint.shown and hint.text == "Your Group Finder Roles picks hide every listing.")
    listings[1].hasSelf, listings[1].roles = true, { tank = true }
    S.Set("finderRolesTank", false)
    local _, popup = ClassButton("MAGE")
    popup:Show()
    tabBar.onPick("groups")
    assert(not popup.shown, "the class picker closes on the Groups tab")
    S.Set("finderClassMAGE", 1)
    assert(Shown() == "1 4 5 6", "class picks leave groups alone")
    S.Set("finderClassMAGE", 0)
end)

Case("a redraw of the list alone is filtered too", function()
    Game("UpdateResultList")
    assert(Shown() == "1 4 5 6", "got " .. Shown())
end)

Case("rows keep the game's layout: no extent calculator, row frames left alone", function()
    assert(view.calc == nil, "no extent calculator is set")
    local entry = Row(4, false)
    for _, fn in ipairs(rowHooks) do fn(entry) end
    assert(entry.height == nil and entry.Name.width == nil, "the row frame is not resized")
end)

Case("after a redraw only the row under the mouse keeps its hover wash", function()
    rowFrames = { Row(4, false), Row(5, true) }
    Game("UpdateResultList")
    RunTimers()
    assert(not rowFrames[1].Highlight.shown, "a stale wash goes")
    assert(rowFrames[2].Highlight.shown, "the hovered row keeps its wash")
    rowFrames = {}
end)

Case("a group that delists while shown leaves the list without the game's refresh", function()
    RunTimers()
    local before = blizzardRefreshes
    listings[5].isDelisted = true
    local entry = Row(5, false)
    for _, fn in ipairs(rowHooks) do fn(entry) end
    RunTimers()
    assert(Shown() == "1 4 6", "got " .. Shown())
    assert(blizzardRefreshes == before)
    listings[5].isDelisted = nil
    Game("UpdateResults")
end)

Case("chat messaging lockdown: the game's list is left untouched", function()
    S.Set("finderNeedTank", true)
    lockdown = true
    layouts = 0
    Game("UpdateResults")
    assert(Shown() == "1 Groups Players", "got " .. Shown())
    assert(layouts == 0, "nothing was removed or inserted")
    local entry = Row(5, false)
    listings[5].isDelisted = true
    for _, fn in ipairs(rowHooks) do fn(entry) end
    RunTimers()
    assert(Shown() == "1 Groups Players", "a delisting does not rebuild either, got " .. Shown())
    listings[5].isDelisted = nil
    lockdown = false
    Game("UpdateResults")
    assert(Shown() == "1 5", "filters again once lockdown ends")
    S.Set("finderNeedTank", false)
end)

Case("switched off: the list is left as the game builds it, events dropped", function()
    S.Set("finderRoles", false)
    assert(Shown() == "1 Groups Players", "the game's headers come back, got " .. Shown())
    assert(#root.nodes[2].nodes == 4 and #root.nodes[3].nodes == 2, "with every listing under them")
    assert(view.calc == nil, "the extent calculator is removed")
    assert(next(events.events) == nil)
    for _, fn in ipairs(applyHooks) do fn() end
end)

print(count .. " finder-roles checks passed")
