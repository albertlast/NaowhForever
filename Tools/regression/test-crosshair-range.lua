-- Run with Lua 5.1 from the repository root: the Crosshair's Only Out of Melee Range and its Show in
-- the World / Dungeons and Raids / Battlegrounds switches (NaowhForever-data #586).
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local function Noop() end
local function Frame()
    local f = { scripts = {}, events = {}, shown = true }
    setmetatable(f, { __index = function() return Noop end })
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetShown(v) self.shown = v and true or false end
    function f:Hide() self.shown = false end
    function f:CreateTexture() return Frame() end
    return f
end

local settings = { enabled = true, crosshair = true, crossSize = 20, crossThickness = 2, crossGap = 6,
    crossColor = { r = 0, g = 1, b = 0 }, crossClassColor = false, crossOpacity = 0.8, crossX = 0, crossY = 0,
    crossCombatOnly = false, crossHideMounted = false, crossOutOfRangeOnly = false,
    crossInWorld = true, crossInDungeons = true, crossInPvP = true,
    crossTop = true, crossRight = true, crossBottom = true, crossLeft = true, crossDot = false, crossDotSize = 2,
    crossOutline = false, crossOutlineWeight = 1, crossOutlineColor = { r = 0, g = 0, b = 0 },
    crossCircle = false, crossCircleSize = 40, crossCircleColor = { r = 1, g = 1, b = 1 },
    crossMelee = false, crossMeleeColor = { r = 1, g = 0, b = 0 }, crossMeleeBorder = true,
    crossMeleeArms = false, crossMeleeDot = false, crossMeleeCircle = false,
    crossMeleeSound = false, crossMeleeSoundKey = "none", crossMeleeSoundInterval = 3, crossMeleeSpell = 0 }
local S = { Get = function(k) return settings[k] end }
function S.Set(k, v) settings[k] = v end

local created = {}
local sounds, card = 0, nil
local instance, inRange, target = "none", true, true
local ns = { L = dofile("Tools/regression/locale_stub.lua").L, QoLSettings = S, THEME = { muted = {} },
    UI = { _PlayLSMSound = function() sounds = sounds + 1 end, SoundPathFor = Noop },
    QoLConstants = dofile("Tools/regression/qol_constants.lua"), OnApply = Noop,
    Shared = { Style = dofile("Tools/regression/shared_style.lua"),
        Settings = { Group = Noop, Page = function() return { Card = function(_, spec) card = spec end } end } } }
local env = setmetatable({ _G = { NaowhForever = ns },
    CreateFrame = function(_, name)
        local f = Frame()
        created[#created + 1] = f
        if name then created[name] = f end
        return f
    end,
    hooksecurefunc = function(t, key, fn)
        local was = t[key]
        t[key] = function(...) was(...) fn(...) end
    end,
    C_Timer = { NewTicker = function() return { Cancel = Noop } end },
    UIParent = setmetatable({ GetEffectiveScale = function() return 1 end }, { __index = function() return Noop end }),
    UnitClass = function() return "Rogue", "ROGUE" end,
    C_SpellBook = { IsSpellKnown = function() return true end },
    C_Spell = { IsSpellInRange = function() return inRange end },
    UnitExists = function() return target end, UnitCanAttack = function() return true end,
    UnitIsDeadOrGhost = function() return false end, UnitAffectingCombat = function() return false end,
    IsMounted = function() return false end, IsInInstance = function() return instance ~= "none", instance end,
}, { __index = _G })
local chunk = assert(loadfile("NaowhForever_QoL/Cursor/Crosshair.lua"))
setfenv(chunk, env)
chunk()

local ticker, events, boot = created[1], created[2], created[3]
boot.scripts.OnEvent()
local cross = created.NaowhForeverCrosshair
check("the crosshair shows in the world by default", cross and cross.shown)
check("nothing checks range while both melee options are off", not ticker.scripts.OnUpdate)

local outTab = card.studio.states[2]
check("no Out of Range preview while both melee options are off", not outTab.needs())
S.Set("crossOutOfRangeOnly", true)
check("Only Out of Melee Range checks range and hides while the target is in range",
    ticker.scripts.OnUpdate and not cross.shown)
check("and offers the Out of Range preview", outTab.needs())
inRange = false
ticker.scripts.OnUpdate(ticker, 1)
check("the target leaving melee range shows it", cross.shown)
inRange = true
ticker.scripts.OnUpdate(ticker, 1)
check("back in range hides it", not cross.shown)
S.Set("crossMeleeSound", true)
inRange = false
ticker.scripts.OnUpdate(ticker, 1)
check("a saved Play a Sound stays silent while Recolour Out of Melee Range is off", cross.shown and sounds == 0)
inRange = true
ticker.scripts.OnUpdate(ticker, 1)
S.Set("crossMelee", true)
inRange = false
ticker.scripts.OnUpdate(ticker, 1)
check("with Recolour Out of Melee Range on, leaving range plays it", sounds == 1)
inRange = true
ticker.scripts.OnUpdate(ticker, 1)
S.Set("crossMelee", false)
S.Set("crossMeleeSound", false)
target = false
events.scripts.OnEvent(events, "PLAYER_TARGET_CHANGED")
check("no target hides it and stops the range check", not cross.shown and not ticker.scripts.OnUpdate)

S.Set("crossOutOfRangeOnly", false)
instance = "party"
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
check("shown in a dungeon by default", cross.shown)
S.Set("crossInDungeons", false)
check("Show in Dungeons and Raids off hides it in a dungeon", not cross.shown)
instance = "raid"
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
check("and in a raid", not cross.shown)
instance = "pvp"
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
check("a battleground follows Show in Battlegrounds", cross.shown)
S.Set("crossInPvP", false)
check("Show in Battlegrounds off hides it there", not cross.shown)
instance = "none"
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
check("the world follows Show in the World", cross.shown)
S.Set("crossInWorld", false)
check("Show in the World off hides it in the world", not cross.shown)

print(("test-crosshair-range: %d checks passed"):format(checks))
