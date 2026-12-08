-- Game Windows: the game's windows dragged by a strip over their title bar and sized with Ctrl and the wheel, kept per
-- account and put back after the game lays its panels out; off, protected windows, EllesmereUI's Shifter and the
-- Character Panel leave them alone. NaowhForever_QoL/Interface/MoveWindows.lua runs on stubs. Run from the repo root.
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local db = { enabled = true, moveWindows = false }
local listeners, applies = {}, {}
local S = {}
function S.Get(k) return db[k] end
function S.Set(k, v)
    db[k] = v
    for _, fn in ipairs(listeners) do fn(k, v) end
end
function S.OnChange(fn) listeners[#listeners + 1] = fn end

local account = {}
local hooks = {}
local created = {}
local printed
local ctrl, panelOn = false, false

local UIParent = {}

local function NewFrame(_, _, parent)
    local f = { scripts = {}, events = {}, shown = true, scale = 1, left = 100, top = 700, parent = parent }
    function f:SetPoint(point, rel, _, x, y)
        if rel == UIParent and point == "TOPLEFT" then self.left, self.top = x, y end
        if point == "TOPLEFT" and rel ~= UIParent then self.inset = rel end
    end
    function f:ClearAllPoints() end
    function f:SetHeight() end
    function f:SetFrameLevel() end
    function f:GetFrameLevel() return 1 end
    function f:EnableMouse() end
    function f:EnableMouseWheel(on) self.wheel = on end
    function f:RegisterForDrag() end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:SetShown(on) self.shown = on and true or false end
    function f:IsShown() return self.shown end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    function f:IsProtected() return self.protected == true end
    function f:SetScale(s) self.scale = s end
    function f:GetScale() return self.scale end
    function f:GetLeft() return self.left end
    function f:GetTop() return self.top end
    function f:SetMovable() end
    function f:StartMoving() self.dragging = true end
    function f:StopMovingOrSizing() self.dragging = false end
    function f:SetUserPlaced(v) self.userPlaced = v end
    return f
end

local env = setmetatable({}, { __index = _G })
env._G = env
env.UIParent = UIParent
env.CreateFrame = function(...)
    local f = NewFrame(...)
    created[#created + 1] = f
    return f
end
env.IsControlKeyDown = function() return ctrl end
env.hooksecurefunc = function(name, fn) hooks[name] = fn end
env.ShowUIPanel, env.HideUIPanel, env.UpdateUIPanelPositions, env.UpdateContainerFrameAnchors = true, true, true, true
env.C_AddOns = { IsAddOnLoaded = function() return false end }
for _, name in ipairs({ "CharacterFrame", "MerchantFrame", "MailFrame", "FriendsFrame", "ContainerFrameCombinedBags" }) do env[name] = NewFrame() end
env.FriendsFrame.protected = true
env.NaowhForever = {
    QoLSettings = S,
    QoLConstants = { ROUND = 0.5 },
    L = dofile("Tools/regression/locale_stub.lua").L,
    AccountSettings = function() return account end,
    GamepadOwnsPanels = function() return false end,
    Print = function(text) printed = text end,
    OnApply = function(fn) applies[#applies + 1] = fn end,
    CharacterPanel = { On = function() return panelOn end },
}
local chunk = assert(loadfile("NaowhForever_QoL/Interface/MoveWindows.lua"))
setfenv(chunk, env)
chunk()
local function Apply() for _, fn in ipairs(applies) do fn() end end

local function StripOf(frame)
    for _, f in ipairs(created) do if f.parent == frame then return f end end
end

Apply()
check("off: no frames made, no hooks", #created == 0 and next(hooks) == nil)

S.Set("moveWindows", true)
local merchant, character, mail = env.MerchantFrame, env.CharacterFrame, env.MailFrame
local events = created[1]
check("on: the game's panels are hooked", hooks.ShowUIPanel and hooks.HideUIPanel and hooks.UpdateUIPanelPositions
    and hooks.UpdateContainerFrameAnchors)
check("it listens for load-on-demand windows", events.events.ADDON_LOADED)
check("each window present gets a strip", StripOf(merchant) and StripOf(character) and StripOf(mail))
check("a protected window gets none", StripOf(env.FriendsFrame) == nil)
check("the game's frames get no scripts", next(merchant.scripts) == nil)

local strip = StripOf(merchant)
strip.scripts.OnDragStart(strip)
check("a drag moves the window itself", merchant.dragging)
merchant.left, merchant.top = 300, 500
strip.scripts.OnDragStop(strip)
check("the drop is kept per account, not user-placed",
    account.blizzardWindows.MerchantFrame.x == 300 and account.blizzardWindows.MerchantFrame.y == 500
    and merchant.userPlaced == false)

merchant.left, merchant.top = 10, 10
hooks.ShowUIPanel()
check("after the game lays its panels out, the spot comes back", merchant.left == 300 and merchant.top == 500)

strip.scripts.OnMouseWheel(strip, 1)
check("the wheel alone does nothing", merchant.scale == 1)
strip.scripts.OnEnter(strip)
check("without Ctrl the strip leaves the wheel to the window", not strip.wheel)
ctrl = true
strip.scripts.OnEvent(strip, "MODIFIER_STATE_CHANGED")
check("holding Ctrl over it takes the wheel", strip.wheel)
strip.scripts.OnLeave(strip)
check("leaving lets it go and stops listening", not strip.wheel and next(strip.events) == nil)
strip.scripts.OnMouseWheel(strip, 1)
check("Ctrl and the wheel size it", math.abs(merchant.scale - 1.05) < 1e-9)
check("keeping its top left corner on screen", math.abs(merchant.left * merchant.scale - 300) < 1e-6
    and math.abs(account.blizzardWindows.MerchantFrame.scale - 1.05) < 1e-9)
for _ = 1, 20 do strip.scripts.OnMouseWheel(strip, 1) end
check("up to its largest", math.abs(merchant.scale - 1.5) < 1e-9)
ctrl = false

env.MacroFrame = NewFrame()
events.scripts.OnEvent(events, "ADDON_LOADED", "Blizzard_MacroUI")
check("a load-on-demand window gets its strip when it loads", StripOf(env.MacroFrame) ~= nil)

panelOn = true
local cstrip = StripOf(character)
account.blizzardWindows.CharacterFrame = { x = 1, y = 2, scale = 1 }
hooks.ShowUIPanel()
check("the Character Panel's own mover has the character window", not cstrip.shown and character.left == 100)
cstrip.scripts.OnDragStart(cstrip)
check("and no drag of ours moves it", not character.dragging)
panelOn = false

env.EllesmereUIDB = { shifterEnabled = true }
Apply()
merchant.left = 5
hooks.ShowUIPanel()
check("with EllesmereUI's Shifter on, it stands down", not strip.shown and merchant.left == 5)
check("and puts back the size it gave", merchant.scale == 1)
env.EllesmereUIDB = nil
Apply()
check("Shifter off again: ours is back", strip.shown and merchant.scale == 1.5)

local bags = env.ContainerFrameCombinedBags
check("the bags strip starts after the portrait button", StripOf(bags).inset > 0)
bags.scale = 0.8
account.blizzardWindows.ContainerFrameCombinedBags = { x = 1, y = 2, scale = 0.8 }

S.Set("moveWindows", false)
check("off leaves the bags' size to the game", bags.scale == 0.8)
check("off: strips hide, sizes go back, nothing listens", not strip.shown and merchant.scale == 1
    and next(events.events) == nil)
merchant.left = 5
hooks.ShowUIPanel()
check("and the hooks do nothing", merchant.left == 5)

S.Set("moveWindows", true)
local ns = env.NaowhForever
ns.MoveWindowsCommand("")
check("/nf windows alone says how to reset", printed:find("/nf windows reset", 1, true) ~= nil)
ns.MoveWindowsCommand("reset")
check("/nf windows reset forgets every spot and size", account.blizzardWindows == nil and merchant.scale == 1)

print(("PASS move windows: %d checks"):format(checks))
