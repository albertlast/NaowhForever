-- Run with Lua 5.1 from the repository root: The Market's Writs page. It lists the writ zones with what is open and
-- its price, opens on your own continent with a marker for each zone there, and a click on a row or a marker picks a
-- zone with open writs. A zone's arrow opens it to its writs, each priced with a switch to leave it out. Plan Zones makes a plan of the picked zones, says when there is nothing to plan, and once
-- there is a plan its way round is drawn on the map with Route and Clear Plan beside it.
local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end

local Methods = {}
local Frame
function Methods:Show() self.shown = true end
function Methods:Hide() self.shown = false end
function Methods:IsShown() return self.shown end
function Methods:SetShown(on) self.shown = on and true or false end
function Methods:SetScript(name, fn) self.scripts[name] = fn end
function Methods:SetText(text) self.text = text end
function Methods:GetWidth() return 600 end
function Methods:GetHeight() return 500 end
function Methods:SetSize(w, h) self.w, self.h = w, h end
function Methods:GetSize() return self.w or 600, self.h or 400 end
function Methods:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
function Methods:SetAlpha(a) self.alpha = a end
function Methods:SetRotation(r) self.rotation = r end
function Methods:SetPoint(...) self.point = { ... } end
function Methods:GetFrameLevel() return 1 end
function Methods:RegisterEvent(e) self.events[e] = true end
function Methods:UnregisterAllEvents() self.events = {} end
function Methods:CreateTexture() return Frame() end
local routeLines = {}
function Methods:CreateLine() local l = Frame() routeLines[#routeLines + 1] = l return l end

function Frame()
    return setmetatable({ shown = true, scripts = {}, events = {} },
        { __index = function(_, key) return Methods[key] or function() end end })
end

local picked, made, plan, started, cleared = {}, nil, nil, nil, 0
local changeListeners = {}
local zones
local buttons, tabs = {}, nil
local created, fonts = {}, {}

local skipped, loaded = {}, nil

local function Zone(map, open, rep, cost, continent, cx, list)
    return { map = map, name = "Zone " .. map, open = open, done = 0, skipped = 0, rep = rep, cost = cost, unpriced = 0,
        takers = { Ada = open }, continent = continent, cx = cx, cy = 0.5, list = list or {},
        costs = { [501] = 100, [502] = 0, [503] = 0 }, unpricedBy = { [501] = 0, [502] = 1, [503] = 0 } }
end

local ns = {
    THEME = { accent = { r = 0, g = 0, b = 1 }, fg = { r = 1, g = 1, b = 1 }, muted = { r = 0.5, g = 0.5, b = 0.5 } },
    L = function(text) return text end,
    Solid = function() return Frame() end,
    Border = function() end,
    Font = function() local f = Frame() fonts[#fonts + 1] = f return f end,
    Button = function(_, text, _, _, onClick)
        local b = Frame()
        b.label, b.click = text, onClick
        buttons[text] = b
        return b
    end,
    PrimaryButton = function() end,
    UI = {
        SlimScroll = function() return Frame() end,
        BuildToggleControl = function(_, _, get, set)
            local t = Frame()
            t.set = set
            t._refreshValue = function() t.on = get() end
            return t
        end,
    },
    Shared = { Parts = {
        RowBands = function(row) row.stripe, row.hover = Frame(), Frame() end,
        Tabs = function(_, _, _, onPick) tabs = Frame() tabs.pick = onPick return tabs end,
        SetTabs = function(bar, items) bar.items = items end,
        PaintTabs = function(bar, key) bar.painted = key end,
        Coins = function(copper) return copper .. "c" end,
        Arrow = function() return Frame() end,
    },
        Items = { Name = function(id) return "Item " .. id end, OnLoaded = function(ids) loaded = #ids end } },
    WritRequests = { [501] = 51, [502] = 52, [503] = 53 },
    Market = {
        Pages = {},
        WRIT_REP = { [501] = 75, [502] = 125, [503] = 200 },
        ORDER_NPCS = { [801] = { 10, 20, 40, "Ada" } },
        Style = { TEXT_SIZE = 13, SMALL_SIZE = 11, BUTTON_H = 24, WINDOW_PAD = 10, TITLE_SIZE = 16, TAB_H = 26,
            SCROLLBAR = 6, OPEN_TURN = -1, PANEL_FILL = 0.025, PICKED_FILL = 0.16, BORDER_RGB = {}, ROUND = "round",
            GOLD_RGB = { r = 1, g = 0.8, b = 0 }, Enable = function(b, on) b.enabled = on end },
        Writs = {
            Zones = function() return zones end,
            Picked = function() return picked end,
            IsPicked = function(map) return picked[map] == true end,
            Toggle = function(map) picked[map] = not picked[map] or nil end,
            Clear = function() for k in pairs(picked) do picked[k] = nil end end,
            Continent = function(map) return map < 100 and 1 or 2 end,
            MapName = function(map) return map == 1 and "Kalimdor" or map == 2 and "Eastern Kingdoms" or "Zone " .. map end,
        },
        Plan = {
            ZONES = "zones",
            Skipped = function(writ) return skipped[writ] == true end,
            Skip = function(writ) skipped[writ] = not skipped[writ] or nil end,
            Customer = function() return 801 end,
            Current = function() return plan end,
            Make = function(kind, target, mode, maps)
                made = { kind = kind, target = target, mode = mode, maps = maps }
                return plan
            end,
            Clear = function() plan, cleared = nil, cleared + 1 end,
            OnChange = function(fn) changeListeners[#changeListeners + 1] = fn end,
        },
        Route = {
            Path = function()
                return { { "A", 10, 20, 40 }, { "B", 20, 50, 50 }, { "C", 150, 10, 10 }, { "D", 10, 70, 70 } }
            end,
            Start = function(p) started = p end,
        },
    },
}

local env = setmetatable({
    _G = { NaowhForever = ns },
    CreateFrame = function() local f = Frame() created[#created + 1] = f return f end,
    C_Map = {
        GetMapArtLayers = function() return { { layerWidth = 1000, layerHeight = 600, tileWidth = 500, tileHeight = 300 } } end,
        GetMapArtLayerTextures = function() return { 1, 2, 3, 4 } end,
        GetBestMapForUnit = function() return 150 end,
        GetMapRectOnMap = function() return 0, 1, 0, 1 end,
    },
    GameTooltip = setmetatable({}, { __index = function() return function() end end }),
    GameTooltip_Hide = function() end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
}, { __index = _G })
local fn = assert(loadfile("NaowhForever_Market/UI/Writs.lua"))
setfenv(fn, env)
fn()
local Page = ns.Market.Pages.writs

zones = { Zone(10, 3, 400, 410, 1, 0.3, { 501, 502, 503 }), Zone(20, 1, 75, 500, 1, 0.6), Zone(150, 2, 150, 90, 2, 0.4),
    Zone(30, 0, 0, 0, 1, 0.8) }
Page.Build(Frame())
Page.Show()

local list = buttons["Plan Zones"]
check("a page as wide as Farm's", Page.WIDTH == 250 + 12 + 680 + 20)
check("opens on your own continent", tabs.painted == 2 and #tabs.items == 2 and tabs.items[1].label == "Eastern Kingdoms")
check("nothing to plan until a zone is picked", list.enabled == false and buttons["Clear"].enabled == false)
check("no plan, no Route", not buttons["Route"].shown and not buttons["Clear Plan"].shown)

tabs.pick(1)
check("a continent tab shows its zones", tabs.painted == 1)

local function Shown(kind)
    local out = {}
    for _, f in ipairs(created) do
        if rawget(f, "zone") and f.shown and (kind == "marker") == (rawget(f, "count") ~= nil) then out[#out + 1] = f end
    end
    return out
end

local function Writs()
    local out = {}
    for _, f in ipairs(created) do
        if rawget(f, "writ") and f.shown then out[#out + 1] = f end
    end
    return out
end

local function Said(text)
    for _, f in ipairs(fonts) do
        if f.text and f.text:find(text, 1, true) then return f.text end
    end
end

local rows = Shown("row")
check("every zone listed in the order given", #rows == 4 and rows[1].zone.map == 10 and rows[4].zone.map == 30)
check("with what is open and its price", rows[1].sub.text == "3 open  +400 rep" and rows[1].cost.text == "about 410c")
check("and one handed in, faded", rows[4].sub.text == "All handed in today" and rows[4].alpha == 0.4)
local markers = Shown("marker")
check("a marker for each zone on the continent shown", #markers == 3 and markers[1].count.text == 3)

check("a zone with writs has an arrow, closed; one with none has none", rows[1].fold.shown and not rows[4].fold.shown
    and #Writs() == 0)
rows[1].fold.scripts.OnClick(rows[1].fold)
local writs = Writs()
check("its arrow opens a zone to its writs without picking it", #writs == 3 and next(picked) == nil
    and rows[1].fold.arrow.rotation == -1)
check("each with what it costs, not scanned, or ready when you hold it all", writs[1].cost.text == "about 100c"
    and writs[2].cost.text == "Not in your scans yet" and writs[3].cost.text == "Ready" and writs[1].toggle.on == true)
writs[3].toggle.set(false)
check("its switch leaves a writ out", skipped[503] and writs[3].toggle.on == false and writs[3].state.text == "Left out"
    and writs[3].name.alpha == 0.4 and writs[3].toggle.shown)
writs[3].toggle.set(true)
check("and puts it back", not skipped[503] and writs[3].toggle.on == true)
rows[1].fold.scripts.OnClick(rows[1].fold)
check("the arrow closes it again", #Writs() == 0 and rows[1].fold.arrow.rotation == 0)
rows[4].scripts.OnClick(rows[4])
check("a zone with nothing open cannot be picked", next(picked) == nil)
rows[1].scripts.OnClick(rows[1])
check("a click on a row picks its zone", picked[10] and rows[1].picked.shown)
check("the picks add up", Said("1 picked: 3 writs for 400 rep, about 410c") ~= nil)
writs = Writs()
check("a picked zone opens to its open writs by what they ask for", #writs == 3 and writs[1].name.text == "Item 51"
    and writs[3].state.text == "+200" and writs[1].name.alpha == 1)
check("asking for the names it has not loaded", loaded == 3)
writs[2].scripts.OnClick(writs[2])
check("a click leaves a writ out of plans", skipped[502] and writs[2].state.text == "Left out" and writs[2].name.alpha == 0.4)
writs[2].scripts.OnClick(writs[2])
check("and a second click puts it back", not skipped[502] and writs[2].state.text == "+125")
zones[1].open, zones[1].rep, zones[1].skipped = 2, 275, 1
Page.Draw()
check("the zone counts what is left out", rows[1].sub.text == "2 open  +275 rep  1 left out")
zones[1].open, zones[1].rep, zones[1].skipped = 3, 400, 0
Page.Draw()
check("Plan Zones and Clear wake", list.enabled and buttons["Clear"].enabled)
markers = Shown("marker")
markers[2].scripts.OnClick(markers[2])
check("a click on a marker picks its zone too", picked[20])
check("picked markers turn the accent colour", markers[1].dot.color[3] == 1 and markers[1].dot.color[4] == 1)

list.click()
check("Plan Zones plans every open writ in the picked zones", made.kind == "writs" and made.target == 0
    and made.mode == "zones" and made.maps[10] and made.maps[20])
check("and says when there is nothing to plan", Said("Nothing to plan") ~= nil and not buttons["Route"].shown)

plan = { orders = { { reward = 75 }, { reward = 200 } }, unpriced = 1 }
list.click()
check("a plan says what it holds and what it left out", Said("2 writs for 275 rep") ~= nil
    and Said("1 not in your scans left out.") ~= nil)
check("with Route and Clear Plan beside it", buttons["Route"].shown and buttons["Clear Plan"].shown)
local shownLines = 0
for _, l in ipairs(routeLines) do if l.shown then shownLines = shownLines + 1 end end
check("its way round is drawn, broken where it leaves the continent", shownLines == 1)
buttons["Route"].click()
check("Route sets off round it", started == plan)
buttons["Clear Plan"].click()
check("Clear Plan clears it", cleared == 1 and plan == nil and not buttons["Route"].shown)

buttons["Clear"].click()
check("Clear drops every picked zone", next(picked) == nil and list.enabled == false)

picked[30] = true
Page.Draw()
rows = Shown("row")
rows[4].scripts.OnClick(rows[4])
check("a picked zone with nothing open left can still be dropped", picked[30] == nil)
check("an unpicked zone lists no writs", #Writs() == 0)
zones[4].skipped = 2
Page.Draw()
check("a zone whose open writs are all left out says so", rows[4].sub.text == "2 left out" and rows[4].alpha == 1)
rows[4].scripts.OnClick(rows[4])
check("and can be picked to put them back", picked[30])

Page.Hide()
print(("test-market-writs-page: %d checks passed"):format(checks))
