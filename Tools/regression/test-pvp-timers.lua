-- PvP Battleground Timers: the spirit healer, flags, enter and start bars. Loads
-- NaowhForever_Combat/PvP/Timers.lua and its settings card on stub frames; does not emulate taint, secret values or rendering.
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
    function r:SetTexCoord() end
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
    function f:CreateTexture() return Region() end
    function f:SetFrameLevel(n) self.level = n end
    function f:GetFrameLevel() return self.level or 1 end
    return f
end

local PVP_BEGIN = 0

local function Load(opts)
    opts = opts or {}
    local settings = { enabled = false, bgTimers = false, bgTimersPos = false,
        bgTimerRez = true, bgTimerFlags = true, bgTimerQueue = true, bgTimerStart = true }
    local s = { built = {}, timers = {}, lines = {}, now = 100, settings = settings,
        instance = opts.instance or "none", rezTime = 0, queues = {}, widgets = {} }
    local S = { Get = function(k) return settings[k] end }
    function S.Set(k, v) settings[k] = v end
    local P = { Settings = S, Style = { BORDER = 1, OUTLINE = "OUTLINE", HUD_CARD_ALPHA = 0.85,
        BORDER_RGB = {}, ICON_CROP = 0.08, ICON_CROP_HIGH = 0.92 } }
    function P.Enabled() return settings.enabled == true end
    function P.Readable(v) return v ~= nil end
    function P.Needs(key) return function() return settings.enabled and settings[key] end end
    local ns = { L = dofile("Tools/regression/locale_stub.lua").L, PvP = P, PvPSettings = S, THEME = { bg = {} },
        Apply = function() end, ShowUnlockMode = function() end, HideUnlockMode = function() end,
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
        C_UIWidgetManager = { GetIconAndTextWidgetVisualizationInfo = function(id)
            return s.widgets[id] and { text = s.widgets[id] }
        end },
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
    for _, path in ipairs({ "NaowhForever_Combat/PvP/Timers.lua", "NaowhForever_Combat/PvP/UI/BattlegroundsPage.lua" }) do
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
        s.rez, s.flags, s.queue, s.start = s.lines[1], s.lines[2], s.lines[3], s.lines[4]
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
    check("on: four bars and a mover on the Battlegrounds page", #s.lines == 4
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
        and s.events.events.AREA_SPIRIT_HEALER_IN_RANGE and s.events.events.UPDATE_UI_WIDGET)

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

do -- the settings card
    local s = Load()
    local card = s.cards.timers
    check("the card's switch is bgTimers", card.switch == "bgTimers" and #card.rows == 4)
    check("its rows need the timers on", not card.rows[1].needs())
    s.On()
    check("and are live once on", card.rows[1].needs())
end

print("PASS pvp timers: " .. checks .. " checks")
