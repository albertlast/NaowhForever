-- PvP Battleground Timers: the spirit healer, flags, enter, start, capture and win bars. Loads
-- NaowhForever_Combat/PvP/Timers.lua, its battleground data and its settings card on stub frames; does not emulate taint, secret values or rendering.
-- From the repo root: lua5.1 Tools/regression/test-pvp-timers.lua
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local function Region()
    local r = { points = {}, shown = true }
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:SetAllPoints() end
    function r:SetSize(w, h) self.w, self.h = w, h end
    function r:SetWidth(w) self.w = w end
    function r:SetHeight(h) self.h = h end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(v) self.shown = v and true or false end
    function r:IsShown() return self.shown end
    function r:SetTexture(t) self.texture = t end
    function r:SetTexCoord(...) self.coords = { ... } end
    function r:SetText(t) self.text = t end
    function r:SetJustifyH() end
    function r:SetWordWrap() end
    return r
end

local function Frame()
    local f = Region()
    f.events = {}
    function f:SetScript(k, fn) self[k] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    function f:CreateTexture()
        local t = Region()
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = t
        return t
    end
    function f:SetFrameLevel(n) self.level = n end
    function f:GetFrameLevel() return self.level or 1 end
    return f
end

local PVP_BEGIN = 0

local function Load(opts)
    opts = opts or {}
    local settings = { enabled = false, bgTimers = false, bgTimersPos = false,
        bgTimerRez = true, bgTimerFlags = true, bgTimerQueue = true, bgTimerStart = true,
        bgTimerCaptures = false, bgTimerWin = false }
    local s = { built = {}, timers = {}, lines = {}, now = 100, settings = settings,
        instance = opts.instance or "none", instanceID = opts.instanceID or 0, rezTime = 0, queues = {},
        widgets = {}, pois = opts.pois or {}, bars = {}, account = {}, barReads = 0 }
    local S = { Get = function(k) return settings[k] end }
    function S.Set(k, v) settings[k] = v end
    local P = { Settings = S, Style = { BORDER = 1, OUTLINE = "OUTLINE", HUD_CARD_ALPHA = 0.85,
        BORDER_RGB = {}, ICON_CROP = 0.08, ICON_CROP_HIGH = 0.92 } }
    function P.Enabled() return settings.enabled == true end
    function P.Readable(v) return v ~= nil end
    function P.Needs(key) return function() return settings.enabled and settings[key] end end
    local ns = { L = dofile("Tools/regression/locale_stub.lua").L, PvP = P, PvPSettings = S, THEME = { bg = {} },
        Apply = function() end, AccountSettings = function() return s.account end, ShowUnlockMode = function() end, HideUnlockMode = function() end,
        Solid = function() return Region() end, Border = function() end,
        PixelInset = function(f) return f end, Font = function() return Region() end,
        UI = { AttachMover = function(holder, label, save, page, feature)
            local m = Frame()
            m.shown = false
            m.label, m.save, m.page, m.feature = label, save, page, feature
            s.mover = m
            return m
        end },
        Shared = {
            Parts = { TimerLine = function(parent)
                local line = Frame()
                line.parent = parent
                function line.Run(self, from, duration) self.from, self.duration = from, duration end
                function line.Stop(self) self.from, self.duration = nil, nil end
                s.lines[#s.lines + 1] = line
                return line
            end },
            Settings = { Page = function() return { Card = function(_, card)
                s.cards = s.cards or {}
                s.cards[card.id] = card
            end, Info = function() end } end },
        } }
    function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
    local env = setmetatable({ _G = { NaowhForever = ns }, UIParent = Frame(),
        GetTime = function() return s.now end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        IsInInstance = function() return s.instance ~= "none", s.instance end,
        GetAreaSpiritHealerTime = function() return s.rezTime end,
        GetMaxBattlefieldID = function() return #s.queues end,
        GetBattlefieldStatus = function(i) return s.queues[i].status, s.queues[i].name end,
        GetBattlefieldPortExpiration = function(i) return s.queues[i].left end,
        GetInstanceInfo = function() return "", s.instance, 0, "", 0, 0, false, s.instanceID end,
        C_UIWidgetManager = { GetIconAndTextWidgetVisualizationInfo = function(id)
            return s.widgets[id] and { text = s.widgets[id] }
        end, GetDoubleStatusBarWidgetVisualizationInfo = function(id)
            s.barReads = s.barReads + 1
            return s.bars[id]
        end },
        C_AreaPoiInfo = {
            GetAreaPOIForMap = function(uiMap)
                s.poiMap = uiMap
                local ids = {}
                for id in pairs(s.pois) do ids[#ids + 1] = id end
                table.sort(ids)
                return ids
            end,
            GetAreaPOIInfo = function(_, id) return s.pois[id] end,
        },
        C_Minimap = { GetPOITextureCoords = function(index) return index, 0, 0, 1 end },
        Enum = { StartTimerType = { PvPBeginTimer = PVP_BEGIN, PlayerCountdown = 2 } },
        C_Timer = { NewTimer = function(after, fn)
            local t = { after = after, fn = fn }
            function t.Cancel() t.cancelled = true end
            s.timers[#s.timers + 1] = t
            return t
        end },
        CreateFrame = function(_, _, parent)
            local f = Frame()
            f.parent = parent
            s.built[#s.built + 1] = f
            return f
        end,
        hooksecurefunc = function(t, k, fn)
            local old = t[k]
            t[k] = function(...) local r = old(...); fn(...); return r end
        end }, { __index = _G })
    for _, path in ipairs({ "NaowhForever_Combat/PvP/Data/Battlegrounds.lua", "NaowhForever_Combat/PvP/Timers.lua", "NaowhForever_Combat/PvP/UI/BattlegroundsPage.lua" }) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk()
    end
    s.events, s.boot = s.built[1], s.built[2]
    s.boot.OnEvent(s.boot, "PLAYER_LOGIN")
    s.S, s.ns = S, ns
    function s.Fire(event, ...) s.events.OnEvent(s.events, event, ...) end
    function s.On()
        S.Set("enabled", true)
        S.Set("bgTimers", true)
        s.rez, s.flags, s.queue, s.start, s.win = s.lines[1], s.lines[2], s.lines[3], s.lines[4], s.lines[5]
    end
    return s
end

local function Row(line) return line.parent.parent end

local function LastTimer(s) return s.timers[#s.timers] end

do -- off: nothing built or listened to
    local s = Load()
    check("off: only the event and boot frames", #s.built == 2 and s.mover == nil)
    check("off: no events", next(s.events.events) == nil)
    s.S.Set("enabled", true)
    check("PvP on, timers off: still nothing", #s.built == 2 and next(s.events.events) == nil)
end

do -- on outside a battleground: the queue only
    local s = Load()
    s.On()
    check("on: five bars and a mover on the Battlegrounds page", #s.lines == 5
        and s.mover.page == "PvP/Battlegrounds" and s.mover.feature == "PvP/Battlegrounds:timers")
    check("outside: the queue and loading screens only", s.events.events.UPDATE_BATTLEFIELD_STATUS
        and s.events.events.PLAYER_ENTERING_WORLD and not s.events.events.START_TIMER
        and not s.events.events.UPDATE_UI_WIDGET and not s.events.events.AREA_SPIRIT_HEALER_IN_RANGE)
    check("no bar shown", not Row(s.rez):IsShown() and not Row(s.queue):IsShown())

    s.queues[1] = { status = "queued", name = "Warsong Gulch", left = 0 }
    s.Fire("UPDATE_BATTLEFIELD_STATUS", 1)
    check("queued: no enter bar", not Row(s.queue):IsShown())
    s.queues[1] = { status = "confirm", name = "Warsong Gulch", left = 80 }
    s.Fire("UPDATE_BATTLEFIELD_STATUS", 1)
    check("ready: the enter bar runs its seconds", Row(s.queue):IsShown() and s.queue.from == 100
        and s.queue.duration == 80 and LastTimer(s).after == 80)
    local timer = LastTimer(s)
    s.now = 110
    s.queues[1].left = 70
    s.Fire("UPDATE_BATTLEFIELD_STATUS", 1)
    check("a second update keeps the same bar", s.queue.from == 100 and LastTimer(s) == timer)
    s.queues[1] = { status = "active", name = "Warsong Gulch", left = 0 }
    s.Fire("UPDATE_BATTLEFIELD_STATUS", 1)
    check("entered: the enter bar goes", not Row(s.queue):IsShown() and timer.cancelled)

    s.ns.ShowUnlockMode()
    check("the mover shows in the HUD Editor", s.mover.shown)
    s.ns.HideUnlockMode()
    s.mover.save({ point = "CENTER", relPoint = "CENTER", x = 10, y = 20 })
    check("dragged: saved", s.settings.bgTimersPos.x == 10)
end

do -- in a battleground
    local s = Load({ instance = "pvp" })
    s.On()
    check("inside: the battleground events", s.events.events.START_TIMER and s.events.events.STOP_TIMER_OF_TYPE
        and s.events.events.AREA_SPIRIT_HEALER_IN_RANGE and s.events.events.UPDATE_UI_WIDGET
        and s.events.events.AREA_POIS_UPDATED)

    s.Fire("START_TIMER", 2, 10, 10)
    check("a player countdown is not the battle's start", not Row(s.start):IsShown())
    s.Fire("START_TIMER", PVP_BEGIN, 90, 120)
    check("the start bar: two minutes, ninety seconds left", Row(s.start):IsShown()
        and s.start.from == 70 and s.start.duration == 120)
    s.Fire("STOP_TIMER_OF_TYPE", PVP_BEGIN)
    check("stopped by the game", not Row(s.start):IsShown())

    s.rezTime = 12
    s.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    check("the spirit healer: a 30 second wave, 12 seconds left", Row(s.rez):IsShown()
        and s.rez.from == 82 and s.rez.duration == 30 and LastTimer(s).after == 12)
    check("bars stack from the top", Row(s.rez).points[1][5] == 0)
    s.Fire("START_TIMER", PVP_BEGIN, 30, 30)
    check("the start bar sits under the spirit healer", Row(s.start).points[1][5] == -22)
    LastTimer(s).fn()
    check("a bar hides at its end", not Row(s.start):IsShown())
    check("releasing spirit (PLAYER_ALIVE) is not listened to, so it cannot end the bar",
        not s.events.events.PLAYER_ALIVE and Row(s.rez):IsShown())
    s.Fire("PLAYER_UNGHOST")
    check("back to life: the spirit healer bar goes", not Row(s.rez):IsShown())
    s.rezTime = 12
    s.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    s.Fire("AREA_SPIRIT_HEALER_OUT_OF_RANGE")
    check("leaving range ends it too", not Row(s.rez):IsShown())
    s.rezTime = 0
    s.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    check("no wave queued: no bar", not Row(s.rez):IsShown())

    s.widgets[1891] = "0/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1891 })
    check("the first count starts nothing", not Row(s.flags):IsShown())
    s.widgets[1891] = "1/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1891 })
    check("an Alliance capture: the flags bar", Row(s.flags):IsShown()
        and s.flags.duration == 23 and s.flags.from == 100)
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1891 })
    check("the same count again restarts nothing", s.flags.from == 100)
    s.widgets[1892] = "2/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1892 })
    s.widgets[1893] = "1/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1893 })
    s.widgets[1892] = "nothing"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1892 })
    check("other widgets and unreadable text are passed over", s.flags.from == 100)

    s.instance = "none"
    s.Fire("PLAYER_ENTERING_WORLD")
    check("leaving: the battleground bars go and its events stop", not Row(s.flags):IsShown()
        and not s.events.events.START_TIMER and not s.events.events.UPDATE_UI_WIDGET
        and s.events.events.UPDATE_BATTLEFIELD_STATUS)
end

do -- the capture counts are read on entering, so each side's first capture counts
    local s = Load({ instance = "pvp" })
    s.widgets[1891], s.widgets[1892] = "0/3", "0/3"
    s.On()
    s.widgets[1892] = "1/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1892 })
    check("the Horde's first capture: the flags bar", Row(s.flags):IsShown() and s.flags.from == 100)
    s.now = 130
    s.widgets[1891] = "1/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1891 })
    check("and the Alliance's", s.flags.from == 130)
    s.instance = "none"
    s.Fire("PLAYER_ENTERING_WORLD")
    s.widgets[1891], s.widgets[1892] = "2/3", "0/3"
    s.instance = "pvp"
    s.Fire("PLAYER_ENTERING_WORLD")
    s.widgets[1891] = "2/3"
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 1891 })
    check("joining mid-match: the count already there starts nothing", not Row(s.flags):IsShown())
end

do -- a bar switched off, and the feature off while running
    local s = Load({ instance = "pvp" })
    s.On()
    s.S.Set("bgTimerStart", false)
    s.Fire("START_TIMER", PVP_BEGIN, 60, 120)
    check("Battle Begins off: no start bar", not Row(s.start):IsShown())
    s.rezTime = 20
    s.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    s.S.Set("bgTimerRez", false)
    check("Spirit Healer switched off while running: it goes", not Row(s.rez):IsShown())
    s.S.Set("bgTimerRez", true)
    s.Fire("AREA_SPIRIT_HEALER_IN_RANGE")
    local timer = LastTimer(s)
    s.S.Set("bgTimers", false)
    check("off while running: every event dropped, bars hidden, timers cancelled",
        next(s.events.events) == nil and not Row(s.rez):IsShown() and timer.cancelled)
end

local function Poi(name, index) return { name = name, textureIndex = index } end

local function CaptureLine(s, n) return s.lines[5 + n] end

do -- captures: a full capture teaches the battleground its time, then attacks count down
    local s = Load({ instance = "pvp", instanceID = 529,
        pois = { [1609] = Poi("Stables", 36), [1630] = Poi("Farm", 33) } })
    s.S.Set("bgTimerCaptures", true)
    s.On()
    check("Arathi Basin's map is read", s.poiMap == 1461)
    s.Fire("AREA_POIS_UPDATED")
    s.pois[1609], s.pois[1612] = nil, Poi("Stables", 37)
    s.Fire("AREA_POIS_UPDATED")
    check("no time known yet: no capture bar", #s.lines == 5)
    s.now = 161
    s.pois[1612], s.pois[1610] = nil, Poi("Stables", 38)
    s.Fire("AREA_POIS_UPDATED")
    check("the attacker took it: its time is saved account-wide, rounded",
        s.account.pvpCaptureTimes[529].base == 61 and #s.lines == 5)

    s.now = 200
    s.pois[1610], s.pois[1613] = nil, Poi("Stables", 39)
    s.Fire("AREA_POIS_UPDATED")
    local line = CaptureLine(s, 1)
    check("the next attack: a bar named for the base, over the saved time", line and Row(line):IsShown()
        and line.from == 200 and line.duration == 61 and LastTimer(s).after == 61)
    local icon = line.parent.textures[1]
    check("its icon is the map's own", icon.texture == "Interface/Minimap/POIIcons" and icon.coords[1] == 39)
    check("capture bars stack under the others", Row(line).points[1][5] == 0)

    s.now = 230
    s.pois[1613], s.pois[1610] = nil, Poi("Stables", 38)
    s.Fire("AREA_POIS_UPDATED")
    check("defended: the bar goes and the time is not relearned", not Row(line):IsShown()
        and s.account.pvpCaptureTimes[529].base == 61)

    s.pois[1630], s.pois[1634] = nil, Poi("Farm", 34)
    s.Fire("AREA_POIS_UPDATED")
    check("one bar per base", Row(CaptureLine(s, 2)):IsShown() and #s.lines == 7)
    s.now = 240
    s.pois[1634] = Poi("Farm", 32)
    s.Fire("AREA_POIS_UPDATED")
    check("attacked again by the other side: the bar starts over", CaptureLine(s, 2).from == 240)
    s.Fire("AREA_POIS_UPDATED")
    check("an unchanged map restarts nothing", CaptureLine(s, 2).from == 240)

    s.S.Set("bgTimerCaptures", false)
    check("Captures off: the bar goes", not Row(CaptureLine(s, 2)):IsShown())
    s.S.Set("bgTimerCaptures", true)

    s.instance = "none"
    s.Fire("PLAYER_ENTERING_WORLD")
    check("leaving: no map events", not s.events.events.AREA_POIS_UPDATED)
end

do -- joining mid-attack starts nothing, and towers and graveyards keep their own times
    local s = Load({ instance = "pvp", instanceID = 30,
        pois = { [1252] = Poi("Iceblood Tower", 10), [1375] = Poi("Iceblood Graveyard", 4) } })
    s.account.pvpCaptureTimes = { [30] = { tower = 240 } }
    s.S.Set("bgTimerCaptures", true)
    s.On()
    check("Alterac Valley's map is read", s.poiMap == 1459)
    s.now = 400
    s.pois[1375], s.pois[1349] = nil, Poi("Iceblood Graveyard", 13)
    s.Fire("AREA_POIS_UPDATED")
    check("an attack already running when we came: nothing learned",
        s.account.pvpCaptureTimes[30].graveyard == nil and #s.lines == 5)
    s.pois[1349], s.pois[1376] = nil, Poi("Iceblood Graveyard", 14)
    s.Fire("AREA_POIS_UPDATED")
    check("a graveyard has no time yet: no bar", #s.lines == 5)
    s.pois[1252], s.pois[1378] = nil, Poi("Iceblood Tower", 12)
    s.Fire("AREA_POIS_UPDATED")
    check("a tower uses the tower time", CaptureLine(s, 1).duration == 240)
    s.now = 640
    s.pois[1378], s.pois[1377] = nil, Poi("Iceblood Tower", 55)
    s.Fire("AREA_POIS_UPDATED")
    check("destroyed: the bar goes and the tower time holds", not Row(CaptureLine(s, 1)):IsShown()
        and s.account.pvpCaptureTimes[30].tower == 240)
    s.pois[1376].name = nil
    s.Fire("AREA_POIS_UPDATED")
    check("an unreadable objective is passed over", #s.lines == 6)
end

do -- the first look at the map is not an attack's start, so a running attack teaches nothing
    local s = Load({ instance = "pvp", instanceID = 529, pois = { [1609] = Poi("Stables", 36) } })
    s.S.Set("bgTimerCaptures", true)
    s.On()
    s.pois[1609], s.pois[1612] = nil, Poi("Stables", 37)
    s.Fire("AREA_POIS_UPDATED")
    s.now = 120
    s.pois[1612], s.pois[1610] = nil, Poi("Stables", 38)
    s.Fire("AREA_POIS_UPDATED")
    check("an attack seen from the first look on: no time learned", s.account.pvpCaptureTimes == nil
        or s.account.pvpCaptureTimes[529].base == nil)
end

do -- an attack's start goes stale while both rows are off, and an impossible time is not kept
    local s = Load({ instance = "pvp", instanceID = 529, pois = { [1609] = Poi("Stables", 36) } })
    s.S.Set("bgTimerCaptures", true)
    s.On()
    s.Fire("AREA_POIS_UPDATED")
    s.pois[1609], s.pois[1612] = nil, Poi("Stables", 37)
    s.Fire("AREA_POIS_UPDATED")
    s.S.Set("bgTimerCaptures", false)
    s.now = 400
    s.pois[1612], s.pois[1610] = nil, Poi("Stables", 38)
    s.Fire("AREA_POIS_UPDATED")
    s.S.Set("bgTimerCaptures", true)
    s.Fire("AREA_POIS_UPDATED")
    check("both rows off mid-attack: its start is forgotten, nothing learned", s.account.pvpCaptureTimes == nil
        or s.account.pvpCaptureTimes[529].base == nil)

    s.Fire("AREA_POIS_UPDATED")
    s.pois[1610], s.pois[1613] = nil, Poi("Stables", 39)
    s.Fire("AREA_POIS_UPDATED")
    s.now = 700
    s.pois[1613], s.pois[1611] = nil, Poi("Stables", 40)
    s.Fire("AREA_POIS_UPDATED")
    check("a base taking five minutes is out of range: not saved", s.account.pvpCaptureTimes == nil
        or s.account.pvpCaptureTimes[529].base == nil)
end

do -- the win estimate: the pace each number of bases scores at, learned from the score
    local s = Load({ instance = "pvp", instanceID = 529,
        pois = { [1630] = Poi("Farm", 33), [1610] = Poi("Stables", 38), [1626] = Poi("Gold Mine", 20) } })
    s.bars[7467] = { leftBarValue = 100, rightBarValue = 1900, leftBarMax = 2000 }
    s.S.Set("bgTimerWin", true)
    s.On()
    check("no pace known yet: no win bar", not Row(s.win):IsShown())
    s.now = 103
    s.bars[7467].leftBarValue = 110
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    s.now = 106
    s.bars[7467].leftBarValue = 120
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("a gap is kept only once the next tick shows the bases held still", not Row(s.win):IsShown())
    s.now = 109
    s.bars[7467].leftBarValue = 130
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("the Alliance's pace is known, but the Horde holds a base at no known pace: no bar",
        not Row(s.win):IsShown())

    s.now = 110
    s.bars[7467].rightBarValue = 1910
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    s.now = 122
    s.bars[7467].rightBarValue = 1920
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    s.now = 134
    s.bars[7467].rightBarValue = 1930
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("one base at 10 every 12 seconds, 70 short: the Horde wins in 84 seconds", Row(s.win):IsShown()
        and s.win.from == 134 and math.abs(s.win.duration - 84) < 0.01)
    check("flagged for the Horde", s.win.parent.textures[1].texture == 132485)
    s.now = 137
    s.bars[7467].leftBarValue = 140
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("the winner stays: the bar keeps its start", s.win.from == 134
        and math.abs(s.win.duration - 84) < 0.01)

    s.now = 140
    s.pois[1630], s.pois[1610] = Poi("Farm", 35), Poi("Stables", 40)
    s.Fire("AREA_POIS_UPDATED")
    check("the Horde now holds three bases at no known pace: no bar", not Row(s.win):IsShown())
    s.now = 141
    s.bars[7467].rightBarValue = 1940
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    s.now = 142
    s.bars[7467].rightBarValue = 1950
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    s.now = 143
    s.bars[7467].rightBarValue = 1960
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("the Alliance holds nothing, so the Horde wins at three bases' pace", Row(s.win):IsShown()
        and s.win.from == 143 and math.abs(s.win.duration - 4) < 0.01)

    s.bars[7467].rightBarValue = nil
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("an unreadable score is passed over", s.win.from == 143)
    s.S.Set("bgTimerWin", false)
    check("Win Estimate off: the bar goes", not Row(s.win):IsShown())
    local reads = s.barReads
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("and the score is not read", s.barReads == reads)
end

do -- a tick at a new pace that comes before the map shows the new base is not kept as the old pace
    local s = Load({ instance = "pvp", instanceID = 529, pois = { [1630] = Poi("Farm", 33) } })
    s.bars[7467] = { leftBarValue = 100, rightBarValue = 0, leftBarMax = 2000 }
    s.S.Set("bgTimerWin", true)
    s.On()
    local function Tick(at, value)
        s.now = at
        s.bars[7467].leftBarValue = value
        s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    end
    Tick(112, 110)
    Tick(124, 120)
    Tick(136, 130)
    check("one base at 10 every 12 seconds", Row(s.win):IsShown()
        and math.abs(s.win.from + s.win.duration - (136 + 1870 * 1.2)) < 0.01)
    Tick(139, 140)
    s.pois[1610] = Poi("Stables", 38)
    s.Fire("AREA_POIS_UPDATED")
    check("two bases at no known pace: no bar", not Row(s.win):IsShown())
    Tick(142, 150)
    Tick(145, 160)
    Tick(148, 170)
    s.now = 150
    s.pois[1610] = nil
    s.Fire("AREA_POIS_UPDATED")
    check("back to one base: its pace is still 10 every 12 seconds", Row(s.win):IsShown()
        and math.abs(s.win.from + s.win.duration - (150 + 1830 * 1.2)) < 0.01)
end

do -- the win estimate is Arathi Basin's only, and nothing is scanned while both are off
    local s = Load({ instance = "pvp", instanceID = 2997, pois = { [8768] = Poi("Camp", 31) } })
    s.S.Set("bgTimerWin", true)
    s.On()
    s.Fire("UPDATE_UI_WIDGET", { widgetID = 7467 })
    check("the Darkspear Islands: no score read", s.barReads == 0 and s.poiMap == 2524)
    local t = Load({ instance = "pvp", instanceID = 529, pois = { [1630] = Poi("Farm", 33) } })
    t.On()
    t.Fire("AREA_POIS_UPDATED")
    check("captures and win off: the map is not read", t.poiMap == nil)
    t.account.pvpCaptureTimes = { [529] = { base = 60 } }
    t.S.Set("bgTimerWin", true)
    t.Fire("AREA_POIS_UPDATED")
    t.pois[1630] = Poi("Farm", 34)
    t.Fire("AREA_POIS_UPDATED")
    check("Win Estimate on, Captures off: the map is read but no capture bar is built", t.poiMap == 1461
        and #t.lines == 5)
end

do -- the settings card
    local s = Load()
    local card = s.cards.timers
    check("the card's switch is bgTimers", card.switch == "bgTimers" and #card.rows == 6)
    check("the capture and win rows", card.rows[5].key == "bgTimerCaptures" and card.rows[6].key == "bgTimerWin")
    check("both start off", s.settings.bgTimerCaptures == false and s.settings.bgTimerWin == false)
    check("its rows need the timers on", not card.rows[1].needs())
    s.On()
    check("and are live once on", card.rows[1].needs())
end

print("PASS pvp timers: " .. checks .. " checks")
