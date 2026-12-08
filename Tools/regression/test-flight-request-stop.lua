-- Offline behavior checks for the Flight Timer's Request Stop fade, its display, and Flight Games
-- (what opens on a flight, and the one-time move from the old toggles), its look, and the flight
-- time on the flight master's map; these do not emulate client taint or rendering.
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end
local function fixture(settings, extra)
    local s = { now = 0, frames = {}, tickers = {}, taxi = false, combat = false, settings = settings or {},
        offers = {}, dismissed = {} }
    local any = setmetatable({}, { __index = function(t) return function() return t end end })
    local function frame()
        local f = { events = {}, scripts = {}, shown = false }
        setmetatable(f, { __index = function() return function() return any end end })
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:RegisterEvent(k) self.events[k] = true end
        function f:UnregisterEvent(k) self.events[k] = nil end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:SetShown(v) self.shown = v and true or false end
        function f:IsShown() return self.shown end
        function f:GetScale() return 1 end
        function f:GetFrameLevel() return 1 end
        function f:CreateTexture() return frame() end
        function f:SetText(v) self.text = v end
        function f:GetStringWidth() return 40 end
        function f:SetAlpha(a) self.alpha = a end
        function f:SetFont(path, size, flags) self.font = path .. " " .. size .. " " .. flags end
        function f:SetTexture(path) self.texture = path end
        function f:SetTextColor(r) self.red = r end
        function f:SetEnabled(v) self.enabled = v end
        s.frames[#s.frames + 1] = f
        return f
    end
    local leave = frame()
    leave.alpha, leave.mouse, leave.mouseCalls = 1, true, 0
    function leave:SetAlpha(a) self.alpha = a end
    function leave:EnableMouse(v) self.mouse = v; self.mouseCalls = self.mouseCalls + 1 end
    s.leave = leave
    local defaults = { enabled = true, flightTimer = true, flightEarlyLanding = false, flightTimerScale = 1,
        flightTimerAlpha = 1, flightTimerMapTime = false, flightGame = 'aim', flightTimerFont = '', flightTimerOutline = 'NONE', flightTimerTexture = '' }
    local S = { Get = function(k) if s.settings[k] ~= nil then return s.settings[k] end return defaults[k] end,
        Set = function(k, v) s.settings[k] = v end, DB = function() return s.settings end,
        Raw = function(k) return s.settings[k] end }
    local ns = { GamepadStandDown = function() return false end, L = dofile("Tools/regression/locale_stub.lua").L, Upper = string.upper, Lower = string.lower, QoLConstants = dofile("Tools/regression/qol_constants.lua"), QoLSettings = S, THEME = { accent = {}, bg = {}, muted = { r = 0.5 }, accentSoft = {}, fg = { r = 1 },
            line = {} },
        Font = function() return frame() end, Solid = function() return frame() end,
        Border = function() return { _frame = frame() } end,
        Button = function(_, text, w)
            local b = frame()
            b.name, b.label, b.width, b.shown = text, frame(), w, true
            b._bg, b._border, b._art = frame(), { _frame = frame() }, false
            return b
        end,
        AccentBorder = function(f) return f end, PixelInset = function() end,
        Tooltip = function(f, title, body) f.tipTitle, f.tipBody = title, body end, AccountSettings = function() return {} end, FLIGHT_ROUTES = {},
        CharKey = function() return 'Glyadin-Forever' end,
        Apply = function() end, ShowUnlockMode = function() end, HideUnlockMode = function() end,
        UI = { AttachMover = function() return frame() end, FontPath = function(name) return 'font:' .. name end,
            TexturePath = function(name, own) if name == '' then return own end return 'lsm:' .. name end },
        Shared = { Style = setmetatable({ ROUND = 'round', BORDER_RGB = { r = 0, g = 0, b = 0 }, PLACE_DOT = ' . ' },
                { __index = dofile('Tools/regression/shared_style.lua') }),
            Parts = { Arrow = function() return frame() end, HudText = function(fs, shadow) fs.shadow = shadow end,
                HudFlags = function(o) return (o == "NONE" or type(o) ~= "string") and "" or o end } },
        Print = function(msg) s.printed = msg end,
        QuizOffer = function(reason) s.offers[#s.offers + 1] = 'quiz:' .. reason end,
        AimOffer = function(reason) s.offers[#s.offers + 1] = 'aim:' .. reason end,
        DailyWordOffer = function(reason) s.offers[#s.offers + 1] = 'word:' .. reason; return s.wordWaiting end,
        QuizPlay = function(reason) s.played = 'quiz:' .. reason end,
        AimPlay = function(m, reason) s.played = 'aim:' .. m .. ':' .. reason end,
        DailyWordPlay = function(reason) s.played = 'word:' .. reason end,
        BlockDropPlay = function(reason) s.played = 'blocks:' .. reason end,
        AimTrainerOn = function() return s.aimOn end,
        DailyWordOn = function() return s.wordOn end,
        BlockDropOn = function() return s.blocksOn end,
        QuizDismiss = function(reason) s.dismissed.quiz = reason or true end,
        AimDismiss = function(reason) s.dismissed.aim = reason or true end,
        DailyWordDismiss = function(reason) s.dismissed.word = reason or true end,
        BlockDropDismiss = function(reason) s.dismissed.blocks = reason or true end }
    function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
    local env = { _G = { NaowhForever = ns }, UIParent = frame(), CreateFrame = frame,
        MainMenuBarVehicleLeaveButton = leave,
        GetTime = function() return s.now end, GetServerTime = function() return 1000 + s.now end,
        UnitOnTaxi = function() return s.taxi end,
        InCombatLockdown = function() return s.combat end,
        TakeTaxiNode = function() end, TaxiRequestEarlyLanding = function() s.landRequests = (s.landRequests or 0) + 1 end,
        CreateColor = function() return {} end, UnitFactionGroup = function() return 'Alliance' end,
        GetFileIDFromPath = function() return 1 end,
        C_Timer = { NewTicker = function(_, fn) local t = { fn = fn }; function t:Cancel() self.cancelled = true end
            s.tickers[#s.tickers + 1] = t; return t end },
    }
    env.hooksecurefunc = function(t, k, fn)
        if type(t) == 'string' then t, k, fn = env, t, k end
        local old = t[k]; t[k] = function(...) old(...); fn(...) end
    end
    for k, v in pairs(extra or {}) do env[k], env._G[k] = v, v end
    setmetatable(env, { __index = _G })
    local chunk = assert(loadfile('NaowhForever_QoL/Travel/Flight.lua')); setfenv(chunk, env); chunk()
    function s.fire(event)
        local all = {}; for i, f in ipairs(s.frames) do all[i] = f end
        for _, f in ipairs(all) do if f.events[event] then f.scripts.OnEvent(f, event) end end
    end
    s.ns, s.env = ns, env
    function s.set(k, v) S.Set(k, v) end
    function s.board() s.taxi = true; s.fire('PLAYER_ENTERING_WORLD') end
    function s.land()
        s.taxi = false
        for _, t in ipairs(s.tickers) do if not t.cancelled then t.fn() end end
    end
    function s.find(pred)
        for _, f in ipairs(s.frames) do if pred(f) then return f end end
    end
    function s.text(v) return s.find(function(f) return rawget(f, 'text') == v end) end
    function s.button(kind) return s.find(function(f) return rawget(f, 'kind') == kind end) end
    function s.tick()
        local bar = s.find(function(f) return f.scripts.OnUpdate end)
        bar.scripts.OnUpdate(bar)
    end
    s.fire('PLAYER_LOGIN'); s.fire('PLAYER_ENTERING_WORLD')
    return s
end

do
    local s = fixture()
    check('login leaves the button alone', s.leave.alpha == 1 and s.leave.mouseCalls == 0)
    s.board()
    check('without Land Early the button stays', s.leave.alpha == 1 and s.leave.mouse)
    s.land()
    check('landing without Land Early touches nothing', s.leave.mouseCalls == 0)
end
do
    local s = fixture({ flightEarlyLanding = true })
    check('no flight, no fade', s.leave.alpha == 1)
    s.board()
    check('flying with Land Early fades the button', s.leave.alpha == 0 and not s.leave.mouse)
    s.land()
    check('landing restores the button', s.leave.alpha == 1 and s.leave.mouse)
end
do
    local s = fixture({ flightEarlyLanding = true })
    s.board()
    s.set('flightEarlyLanding', false)
    check('turning Land Early off mid-flight restores', s.leave.alpha == 1 and s.leave.mouse)
    s.set('flightEarlyLanding', true)
    check('turning it back on fades again', s.leave.alpha == 0)
    s.set('flightTimer', false)
    check('turning the timer off restores', s.leave.alpha == 1 and s.leave.mouse)
end
do
    local s = fixture({ flightEarlyLanding = true })
    s.board()
    s.combat = true
    s.land()
    check('a combat landing leaves the protected button alone', s.leave.alpha == 0 and not s.leave.mouse)
    s.combat = false
    s.fire('PLAYER_REGEN_ENABLED')
    check('combat end restores the button', s.leave.alpha == 1 and s.leave.mouse)
    s.fire('PLAYER_REGEN_ENABLED')
    check('the combat-end listener is one-shot', s.leave.mouseCalls == 2)
end
do
    local s = fixture({ flightEarlyLanding = true })
    s.ns.ShowUnlockMode()
    check('the Unlock Mode sample flight does not fade', s.leave.alpha == 1 and s.leave.mouseCalls == 0)
    s.ns.HideUnlockMode()
    check('leaving Unlock Mode touches nothing', s.leave.mouseCalls == 0)
end
-- Landing early on a timed route: the flight now ends at the first stop still ahead.
do
    local s = fixture({ flightEarlyLanding = true })
    local env = s.env
    local NAMES = { 'Southshore', 'Refuge Pointe', 'Menethil Harbor' }
    env.GetTaxiMapID = function() return 1415 end
    env.C_TaxiMap = { GetAllTaxiNodes = function()
        return { { slotIndex = 1, nodeID = 1 }, { slotIndex = 2, nodeID = 2 }, { slotIndex = 3, nodeID = 3 } }
    end }
    env.C_Traits = { GetConfigIDByTreeID = function() return nil end }
    env.GetNumRoutes = function() return 2 end
    env.TaxiGetNodeSlot = function(_, hop, from) return from and hop or hop + 1 end
    env.TaxiNodeName = function(slot) return NAMES[slot] end
    env.NumTaxiNodes = function() return 3 end
    env.TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
    s.ns.FLIGHT_ROUTES[10002] = 30.4 * 50
    s.ns.FLIGHT_ROUTES[20003] = 30.4 * 50
    env.TakeTaxiNode(3)
    s.taxi = true
    for _, t in ipairs(s.tickers) do if not t.cancelled then t.fn() end end
    local to = s.text('Menethil Harbor')
    check('a timed three-stop flight runs to its end', to ~= nil and s.text('1:40') ~= nil)
    s.now = 20
    env.TaxiRequestEarlyLanding()
    check('landing early ends the flight at the next stop', to.text == 'Refuge Pointe' and s.text('0:30') ~= nil)
end
-- A landed flight's time is learned without Frequent Flier, and beats the route data next time.
do
    local s = fixture()
    local env = s.env
    local NAMES = { 'Southshore', 'Refuge Pointe', 'Menethil Harbor' }
    local account = { flightTimes = { ['Southshore|Menethil Harbor'] = 90 } }
    local rank = 0
    s.ns.AccountSettings = function() return account end
    env.GetTaxiMapID = function() return 1415 end
    env.C_TaxiMap = { GetAllTaxiNodes = function()
        return { { slotIndex = 1, nodeID = 1 }, { slotIndex = 2, nodeID = 2 }, { slotIndex = 3, nodeID = 3 } }
    end }
    env.C_Traits = { GetConfigIDByTreeID = function() return 1 end,
        GetNodeInfo = function() return { activeRank = rank } end }
    env.GetNumRoutes = function() return 2 end
    env.TaxiGetNodeSlot = function(_, hop, from) return from and hop or hop + 1 end
    env.TaxiNodeName = function(slot) return NAMES[slot] end
    env.NumTaxiNodes = function() return 3 end
    env.TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
    s.ns.FLIGHT_ROUTES[10002] = 30.4 * 50
    s.ns.FLIGHT_ROUTES[20003] = 30.4 * 50
    local function board()
        s.now = 0
        env.TakeTaxiNode(3)
        s.taxi = true
        for _, t in ipairs(s.tickers) do if not t.cancelled then t.fn() end end
    end
    board()
    check('the old learned times, Frequent Flier mixed in, are dropped', account.flightTimes == nil
        and s.text('1:40') ~= nil)
    s.now = 120
    s.land()
    check('a landed flight is learned', account.flightBaseTimes['Southshore|Menethil Harbor'] == 120)
    board()
    check('the learned time beats the route data', s.text('2:00') ~= nil)
    check('and stretches the stops to fit', s.text('Refuge Pointe') and s.text('1:00') ~= nil)
    s.now = 120
    s.land()
    rank = 1
    board()
    check('Frequent Flier shortens the learned time', s.text('1:40') ~= nil)
    s.now = 100
    s.land()
    check('and it is saved without it',
        account.flightBaseTimes['Southshore|Menethil Harbor'] == 120)
    check('under its flight points too, whatever the client calls them', account.flightBaseTimes[10003] == 120)
    account.flightBaseTimes['Southshore|Menethil Harbor'] = nil
    rank = 0
    local learned, version = s.ns.FlightLearnedTimes()
    check('the flight points find it first', learned('Southshore', 'Menethil Harbor', 100, 10003) == 120
        and learned('Elsewhere', 'Menethil Harbor', 100, 10003) == 120)
    check('Journeys can tell a new time was learned', version == 3)
end
-- A reload or relog mid-flight picks the route back up where it is, and does not learn the rest of it.
do
    local s = fixture()
    local env = s.env
    local NAMES = { 'Southshore', 'Refuge Pointe', 'Menethil Harbor' }
    local account = {}
    s.ns.AccountSettings = function() return account end
    env.GetTaxiMapID = function() return 1415 end
    env.C_TaxiMap = { GetAllTaxiNodes = function()
        return { { slotIndex = 1, nodeID = 1 }, { slotIndex = 2, nodeID = 2 }, { slotIndex = 3, nodeID = 3 } }
    end }
    env.C_Traits = { GetConfigIDByTreeID = function() return nil end }
    env.GetNumRoutes = function() return 2 end
    env.TaxiGetNodeSlot = function(_, hop, from) return from and hop or hop + 1 end
    env.TaxiNodeName = function(slot) return NAMES[slot] end
    env.NumTaxiNodes = function() return 3 end
    env.TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
    s.ns.FLIGHT_ROUTES[10002] = 30.4 * 50
    s.ns.FLIGHT_ROUTES[20003] = 30.4 * 50
    env.TakeTaxiNode(3)
    s.taxi = true
    for _, t in ipairs(s.tickers) do if not t.cancelled then t.fn() end end
    local saved = account.flightNow and account.flightNow['Glyadin-Forever']
    check('boarding keeps the flight for this character', saved and saved.to == 'Menethil Harbor' and saved.at == 1000)

    local after = fixture()
    after.ns.AccountSettings = function() return account end
    after.ns.CharKey = s.ns.CharKey
    after.now = 30
    after.board()
    check('after a reload the route is back, 30 seconds in', after.text('Menethil Harbor') ~= nil
        and after.text('1:10') ~= nil)
    after.now = 100
    after.land()
    check('landing forgets it', account.flightNow['Glyadin-Forever'] == nil)
    check('and a resumed flight is not learned', account.flightBaseTimes == nil or account.flightBaseTimes[10003] == nil)

    account.flightNow['Glyadin-Forever'] = saved
    local late = fixture()
    late.ns.AccountSettings = function() return account end
    late.now = 500
    late.board()
    check('a saved flight older than its time is not resumed', late.text('Menethil Harbor') == nil)

    local ground = fixture()
    ground.ns.AccountSettings = function() return account end
    ground.fire('PLAYER_ENTERING_WORLD')
    check('logging in on the ground forgets it', account.flightNow['Glyadin-Forever'] == nil)

    s.taxi = false
    local early = fixture()
    early.ns.AccountSettings = function() return account end
    early.ns.CharKey = s.ns.CharKey
    for k, v in pairs({ GetTaxiMapID = env.GetTaxiMapID, C_TaxiMap = env.C_TaxiMap, C_Traits = env.C_Traits,
        GetNumRoutes = env.GetNumRoutes, TaxiGetNodeSlot = env.TaxiGetNodeSlot, TaxiNodeName = env.TaxiNodeName,
        NumTaxiNodes = env.NumTaxiNodes, TaxiNodeGetType = env.TaxiNodeGetType }) do early.env[k] = v end
    early.ns.FLIGHT_ROUTES[10002] = 30.4 * 50
    early.ns.FLIGHT_ROUTES[20003] = 30.4 * 50
    early.env.TakeTaxiNode(3)
    early.taxi = true
    for _, t in ipairs(early.tickers) do if not t.cancelled then t.fn() end end
    early.now = 20
    early.env.TaxiRequestEarlyLanding()
    local kept = account.flightNow['Glyadin-Forever']
    check('Request Stop keeps the nearer stop for a reload', kept and kept.known == 50 and kept.early
        and kept.points[#kept.points].name == 'Refuge Pointe')

    local reloaded = fixture()
    reloaded.ns.AccountSettings = function() return account end
    reloaded.ns.CharKey = s.ns.CharKey
    reloaded.now = 30
    reloaded.board()
    check('after a reload the flight still ends at the stop asked for', reloaded.text('Refuge Pointe') ~= nil
        and reloaded.text('0:20') ~= nil and reloaded.text('Menethil Harbor') == nil)
end
-- Hyjal's paths fly faster, for the whole flight; a learned time far under the route data is junk.
local function route(nodes, names, account)
    local s = fixture()
    local env = s.env
    s.ns.AccountSettings = function() return account end
    env.GetTaxiMapID = function() return 1414 end
    env.C_TaxiMap = { GetAllTaxiNodes = function()
        local all = {}
        for i, id in ipairs(nodes) do all[i] = { slotIndex = i, nodeID = id } end
        return all
    end }
    env.C_Traits = { GetConfigIDByTreeID = function() return nil end }
    env.GetNumRoutes = function() return #nodes - 1 end
    env.TaxiGetNodeSlot = function(_, hop, from) return from and hop or hop + 1 end
    env.TaxiNodeName = function(slot) return names[slot] end
    env.NumTaxiNodes = function() return #nodes end
    env.TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
    function s.fly(at)
        s.now = 0
        env.TakeTaxiNode(#nodes)
        s.taxi = true
        for _, t in ipairs(s.tickers) do if not t.cancelled then t.fn() end end
        s.now = at
    end
    return s
end
do
    local s = route({ 559, 3242, 64 }, { 'Summit of Eternity', 'Tainted Foothills', 'Talrendis Point' }, {})
    s.ns.FLIGHT_ROUTES[5593242] = 50 * 40
    s.ns.FLIGHT_ROUTES[32420064] = 50 * 60
    s.fly(0)
    check('a flight that starts on a Hyjal path flies every hop at its speed', s.text('1:40') ~= nil
        and s.text('Tainted Foothills') and s.text('0:40') ~= nil)
end
do
    local s = route({ 52, 64 }, { 'Everlook', 'Talrendis Point' }, {})
    s.ns.FLIGHT_ROUTES[520064] = 30.4 * 100
    s.fly(0)
    check('other paths keep the usual speed', s.text('1:40') ~= nil)
end
do
    local s = route({ 10, 13 }, { 'The Sepulcher', 'Tarren Mill' }, {})
    s.ns.FLIGHT_ROUTES[100013] = 30.4 * 95
    s.fly(0)
    check('Sepulcher to Tarren Mill takes its timed 1:14, not the route data', s.text('1:14') ~= nil)
end
do
    local account = { flightBaseTimes = { ['Ironforge|Southshore'] = 22 } }
    local s = route({ 6, 14 }, { 'Ironforge', 'Southshore' }, account)
    s.ns.FLIGHT_ROUTES[60014] = 30.4 * 240
    s.fly(30)
    check('a learned time under half the route data is ignored', s.text('4:00') ~= nil)
    s.land()
    check('and a landing that short is not learned', account.flightBaseTimes['Ironforge|Southshore'] == 22)
    s.fly(236)
    s.land()
    check('a real flight replaces it', account.flightBaseTimes['Ironforge|Southshore'] == 236)
end
do
    local s = fixture({ flightEarlyLanding = true })
    s.ns.ShowUnlockMode()
    local key, name = s.text('Next'), s.text('Refuge Pointe')
    check('the sample flight names its next stop', key and key.shown and name and name.shown)
    check('with the time to it', s.text('0:50') and s.text('2:30'))
    check('the sample has no Land or game buttons', not s.button('land').shown and not s.button('quiz').shown)
    s.now = 60
    s.tick()
    check('a passed stop hands over to the next one', s.text('Menethil Harbor').shown and s.text('0:35'))
    check('the time left counts down', s.text('1:30'))
    s.now = 160
    s.tick()
    check('the looping sample starts its stops again', s.text('Refuge Pointe') and s.text('0:40'))
end
do
    local s = fixture({ flightEarlyLanding = true })
    s.board()
    local land = s.button('land')
    check('each icon is a real file path', land.icon.texture == 'Interface\\AddOns\\NaowhForever_QoL\\Media\\Flight\\land'
        and s.button('word').icon.texture == 'Interface\\AddOns\\NaowhForever_QoL\\Media\\Flight\\word')
    check('a flight shows the Land button and one button per game', land.shown and s.button('quiz').shown
        and s.button('gridshot').shown and s.button('reflex').shown and s.button('blocks').shown and s.button('word').shown)
    check('Hexakill has no button of its own', s.button('hexakill') == nil)
    land._onClick()
    check('Land asks to land early', s.landRequests == 1)
    check('an unknown route is just in flight', s.text('In flight'))
    s.now = 5
    s.tick()
    check('an unknown route counts up', s.text('0:05'))
    check('with no next stop', not s.text('Next') or not s.text('Next').shown)
end
do
    local s = fixture()
    s.board()
    check('by default a flight offers the Aim Trainer, once', #s.offers == 1 and s.offers[1] == 'aim:flight')
    s.land()
    check('landing closes what a flight opened', s.dismissed.quiz == 'flight' and s.dismissed.aim == 'flight'
        and s.dismissed.word == 'flight' and s.dismissed.blocks == 'flight')
end
do
    local s = fixture()
    s.aimOn = true
    s.board()
    check('the Aim Trainer on: its three buttons work', s.button('gridshot').enabled and s.button('reflex').enabled)
    check('the Daily Word off: its button is greyed out', s.button('word').enabled == false
        and s.button('word').icon.alpha < 1)
    s.button('reflex')._onClick()
    check('a mode button plays that mode, closing the other games', s.played == 'aim:reflex:flight'
        and s.dismissed.quiz and s.dismissed.word and not s.dismissed.aim)
    s.button('quiz')._onClick()
    check('the Quiz button plays the Quiz', s.played == 'quiz:flight')
    s.wordOn = true
    s.set('dailyWord', true)
    check('turning the Daily Word on lights its button', s.button('word').enabled)
    s.button('word')._onClick()
    check('and it opens the Daily Word', s.played == 'word:flight')
    check('Block Drop off: its button is greyed out, saying where to turn it on', s.button('blocks').enabled == false
        and s.button('blocks').tipBody:find('Block Drop', 1, true))
    s.blocksOn = true
    s.set('blockDrop', true)
    check('turning Block Drop on lights its button', s.button('blocks').enabled)
    s.dismissed = {}
    s.button('blocks')._onClick()
    check('and it opens Block Drop, closing the other games', s.played == 'blocks:flight'
        and s.dismissed.quiz and s.dismissed.aim and s.dismissed.word and not s.dismissed.blocks)
    s.button('quiz')._onClick()
    check('another game closes Block Drop', s.dismissed.blocks == true)
    s.combat = true
    s.played = nil
    s.button('quiz')._onClick()
    check('no game opens in combat', s.played == nil)
end
do
    local s = fixture()
    local eye = s.ns.FlightGameHideButton(s.env.UIParent, 24)
    check("Don't Show on Flights is a hidden eye in a box the size of the close button", not eye.shown
        and eye.name == '' and eye.width == 24 and eye.icon.texture == s.ns.Shared.Style.EYE_OFF
        and eye.tipTitle == "Don't Show on Flights" and eye.tipBody)
    check('the eye is offered only for a game a flight opened by itself', s.ns.FlightGameOffered('flight')
        and not s.ns.FlightGameOffered(nil) and not s.ns.FlightGameOffered('camp'))
    for _, game in ipairs({ 'quiz', 'word' }) do
        s.set('flightGame', game)
        check('the eye is offered for ' .. game, s.ns.FlightGameOffered('flight'))
    end
    s.board()
    eye._onClick()
    check('the eye leaves the game buttons and opens nothing by itself', s.settings.flightGame == 'none')
    check('it closes what the flight opened', s.dismissed.quiz == 'flight' and s.dismissed.aim == 'flight'
        and s.dismissed.word == 'flight' and s.dismissed.blocks == 'flight')
    check('and says so in chat', s.printed and s.printed:find('game buttons', 1, true))
    check('with nothing opening by itself, no eye', not s.ns.FlightGameOffered('flight'))
    check('the game buttons stay', s.button('quiz').shown)
    s.set('flightGame', 'off')
    check('Off shows no eye either', not s.ns.FlightGameOffered('flight'))
end
do
    local s = fixture({ flightGame = 'word' })
    s.board()
    check('Daily Word: a flight offers the Daily Word', #s.offers == 1 and s.offers[1] == 'word:flight')
end
do
    local s = fixture({ flightGame = 'quiz' })
    s.board()
    check('Quiz: a flight offers only the Quiz', #s.offers == 1 and s.offers[1] == 'quiz:flight')
end
do
    local s = fixture({ flightGame = 'quiz', flightWordFirst = true })
    s.wordWaiting = true
    s.board()
    check('Daily Word First: a flight opens the waiting word, not the Quiz', #s.offers == 1 and s.offers[1] == 'word:flight')
    s.ns.FlightWordClosed()
    check('closing the word opens the Quiz', #s.offers == 2 and s.offers[2] == 'quiz:flight')
    s.ns.FlightWordClosed()
    check('the handover happens once a flight', #s.offers == 2)
    s.land()
    s.ns.FlightWordClosed()
    check('closing it after landing opens nothing', #s.offers == 2)
end
do
    local s = fixture({ flightGame = 'quiz', flightWordFirst = true })
    s.wordWaiting = true
    s.board()
    s.button('word')._onClick()
    s.ns.FlightWordClosed()
    check('after a game button, closing the word opens nothing more', #s.offers == 1)
end
do
    local s = fixture({ flightGame = 'aim', flightWordFirst = true })
    s.board()
    check("today's word done: the Aim Trainer opens straight away", #s.offers == 2
        and s.offers[1] == 'word:flight' and s.offers[2] == 'aim:flight')
end
do
    local s = fixture({ flightGame = 'none', flightWordFirst = true })
    s.wordWaiting = true
    s.board()
    s.ns.FlightWordClosed()
    check('Daily Word First with Buttons only opens nothing', #s.offers == 0)
end
do
    local s = fixture({ flightGame = 'word', flightWordFirst = true })
    s.wordWaiting = true
    s.board()
    s.ns.FlightWordClosed()
    check('Daily Word First with the Daily Word chosen offers it once', #s.offers == 1 and s.offers[1] == 'word:flight')
end
do
    local s = fixture({ flightGame = 'none' })
    s.board()
    check('Nothing: a flight offers no game', #s.offers == 0)
    check('Buttons only: the game buttons still show', s.button('quiz').shown)
end
do
    local s = fixture({ flightGame = 'bogus' })
    s.board()
    check('an unknown choice falls back to the Aim Trainer', #s.offers == 1 and s.offers[1] == 'aim:flight')
end
do
    local s = fixture({ quizFlight = false, aimAutoFlight = true })
    check('Quiz While Flying off and Open on Flights on become Aim Trainer', s.settings.flightGame == 'aim'
        and s.settings.flightGameMigrated == true and s.settings.quizFlight == nil and s.settings.aimAutoFlight == nil)
    s.board()
    check('and a flight offers the Aim Trainer', #s.offers == 1 and s.offers[1] == 'aim:flight')
end
do
    local s = fixture({ quizFlight = false, aimAutoFlight = false })
    check('Quiz While Flying off alone becomes Nothing', s.settings.flightGame == 'none')
end
do
    local s = fixture({ quizFlight = true, aimAutoFlight = true })
    check('Quiz While Flying on keeps the default', s.settings.flightGame == nil
        and s.settings.quizFlight == nil and s.settings.aimAutoFlight == nil)
end
do
    local s = fixture()
    check('a fresh profile is only marked as migrated', s.settings.flightGame == nil
        and s.settings.flightGameMigrated == true)
end
do
    local s = fixture({ flightGameMigrated = true, quizFlight = false })
    check('the migration runs once', s.settings.flightGame == nil and s.settings.quizFlight == false)
    s.ns.Apply()
    check('and not again on Apply', s.settings.flightGame == nil)
end
do
    local s = fixture({ flightGame = 'quiz', quizFlight = false })
    check('a choice already made is kept', s.settings.flightGame == 'quiz' and s.settings.quizFlight == nil)
end
do
    local function read(path)
        local f = assert(io.open(path, 'rb'))
        local text = f:read('*a')
        f:close()
        return text
    end
    local qol, quiz = read('Core/Settings.lua'), read('NaowhForever_QoL/Travel/Quiz.lua')
    check('Flight Games defaults to the Aim Trainer', qol:find('flightGame = "aim"', 1, true) ~= nil)
    check('Daily Word First defaults off', qol:find('flightWordFirst = false', 1, true) ~= nil)
    check('the old flight toggles are gone', not qol:find('quizFlight', 1, true) and not qol:find('aimAutoFlight', 1, true)
        and not quiz:find('quizFlight', 1, true))
    check('the quiz card puts its position back to the default', quiz:find('label = "Quiz Position", buttonText = "Reset"', 1, true)
        and quiz:find('S.Set("quizPos", nil)', 1, true))
end
do -- the look: today's card by default, then Font, Outline, Bar Texture and Background Opacity
    local s = fixture({ flightEarlyLanding = true })
    s.board()
    local bar = s.find(function(f) return f.scripts.OnUpdate end)
    local land = s.button('land')
    check('default: the Addon Font, no outline or shadow', bar.time.font == 'font: 20 ' and bar.time.shadow == false
        and bar.to.font == 'font: 14 ')
    check('default: the flat fill and a solid card', bar.fill.texture == 'Interface\\Buttons\\WHITE8X8'
        and bar.bg.alpha == 1 and land._bg.alpha == 1 and bar.from.red == 0.5)
    s.set('flightTimerFont', 'Arial')
    s.set('flightTimerOutline', 'OUTLINE')
    s.set('flightTimerTexture', 'Smooth')
    check('Font, Outline and Bar Texture apply', bar.time.font == 'font:Arial 20 OUTLINE'
        and bar.nextKey.font == 'font:Arial 12 OUTLINE' and bar.fill.texture == 'lsm:Smooth')
    s.set('flightTimerAlpha', 0.3)
    check('Background Opacity fades the card and its buttons', bar.bg.alpha == 0.3 and bar.border._frame.alpha == 0.3
        and land._bg.alpha == 0.3 and land._border._frame.alpha == 0.3)
    check('an outline needs no shadow; muted labels go bright', bar.time.shadow == false and bar.from.red == 1)
    s.set('flightTimerOutline', 'NONE')
    check('plain text over a faded card gets a shadow', bar.time.shadow == 'none' and bar.time.font == 'font:Arial 20 ')
    s.set('flightTimerAlpha', 1)
    check('and loses it on a solid card', bar.time.shadow == false and bar.from.red == 0.5)
    s.set('flightTimerOutline', '')
    check('Shadow keeps one on a solid card', bar.time.shadow == 'card')
end
do -- Flight Time on Map: a destination's time joins its tooltip on the flight master's map
    local tip = { lines = {} }
    function tip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = left .. ' ' .. right end
    function tip:Show() self.shown = true end
    local types = { 'CURRENT', 'REACHABLE', 'REACHABLE', 'UNREACHABLE' }
    local names = { 'Ironforge', 'Thelsamar', 'Menethil Harbor', 'Far Away' }
    local entered = 0
    local s = fixture({}, { GameTooltip = tip, TaxiNodeOnButtonEnter = function() entered = entered + 1 end,
        NumTaxiNodes = function() return #types end, TaxiNodeGetType = function(i) return types[i] end,
        TaxiNodeName = function(i) return names[i] end, GetTaxiMapID = function() return 1 end,
        C_TaxiMap = { GetAllTaxiNodes = function()
            return { { slotIndex = 1, nodeID = 6 }, { slotIndex = 2, nodeID = 8 }, { slotIndex = 3, nodeID = 7 } }
        end },
        C_Traits = { GetConfigIDByTreeID = function() end }, GetNumRoutes = function() return 1 end,
        TaxiGetNodeSlot = function(slot, _, source) return source and 1 or slot end })
    local account = { flightBaseTimes = { ['Ironforge|Menethil Harbor'] = 75 } }
    s.ns.AccountSettings = function() return account end
    s.ns.FLIGHT_ROUTES = { [60008] = 3040 }
    local function hover(slot)
        tip.lines, tip.shown = {}, false
        s.env.TaxiNodeOnButtonEnter({ GetID = function() return slot end })
        return tip.lines[1]
    end
    check('off by default: no line, and the map is not even hooked', hover(2) == nil and entered == 1
        and s.env.TaxiNodeOnButtonEnter ~= nil and not tip.shown)
    s.set('flightTimerMapTime', true)
    check('a destination with route data shows its estimate', hover(2) == 'Flight Time 1:40' and tip.shown)
    check('one without falls back to the learned time', hover(3) == 'Flight Time 1:15')
    check('where you stand and what you cannot reach get none', hover(1) == nil and hover(4) == nil)
    account.flightBaseTimes['Ironforge|Thelsamar'] = 72
    check('a learned time beats the route data', hover(2) == 'Flight Time 1:12')
    s.env.C_Traits = { GetConfigIDByTreeID = function() return 1 end,
        GetNodeInfo = function() return { activeRank = 1 } end }
    check('and is shortened by Frequent Flier', hover(2) == 'Flight Time 1:00')
    s.env.C_Traits = { GetConfigIDByTreeID = function() end }
    account.flightBaseTimes = {}
    check('no route data and nothing learned: no line', hover(3) == nil)
    s.set('flightTimerMapTime', false)
    check('Flight Time on Map off: no line', hover(2) == nil)
    s.set('flightTimerMapTime', true)
    s.set('flightTimer', false)
    check('the Flight Timer off: no line', hover(2) == nil)
end

local function settingsPanel()
    local panel = { shown = false, hooks = {} }
    function panel:HookScript(k, fn) self.hooks[k] = fn end
    function panel:IsShown() return self.shown end
    function panel:Open() self.shown = true; self.hooks.OnShow(self) end
    function panel:Close() self.shown = false; self.hooks.OnHide(self) end
    return panel
end
local function timer(s) return s.find(function(f) return f.scripts.OnUpdate end) end
do
    local panel = settingsPanel()
    fixture({ flightTimer = false }, { SettingsPanel = panel })
    check('with the Flight Timer off, the Settings window is not hooked', next(panel.hooks) == nil)
end
do
    local panel = settingsPanel()
    local s = fixture(nil, { SettingsPanel = panel })
    check('with the Flight Timer on, the Settings window is hooked', panel.hooks.OnShow and panel.hooks.OnHide)
    s.board()
    check('a flight shows the timer', timer(s).shown)
    panel:Open()
    check("opening the game's Settings hides the timer", not timer(s).shown)
    s.set('flightTimerScale', 1.1)
    check('a setting change does not bring it back over Settings', not timer(s).shown)
    panel:Close()
    check('closing Settings mid-flight brings it back', timer(s).shown)
    panel:Open()
    s.land()
    panel:Close()
    check('closing Settings after landing leaves it hidden', not timer(s).shown)
end
do
    local panel = settingsPanel()
    local s = fixture({ flightTimer = false }, { SettingsPanel = panel })
    panel.shown = true
    s.set('flightTimer', true)
    s.board()
    check('turning the timer on with Settings already open keeps it under Settings', not timer(s).shown)
    panel:Close()
    check('until Settings closes', timer(s).shown)
end

print(checks .. ' flight request-stop checks passed')
