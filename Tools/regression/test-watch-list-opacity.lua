-- Run with Lua 5.1 from the repository root: the Watch List's Opacity and Solid on Hover (issue #134).
-- The window's background is painted at Opacity; with Solid on Hover it is solid while the mouse is
-- over the window or one of its rows, and back to Opacity once the mouse leaves.
local checks = 0
local function check(label, ok) assert(ok, label); checks = checks + 1 end

local function Noop() end
local function Frame()
    local f = { scripts = {}, hooks = {} }
    setmetatable(f, { __index = function() return Noop end })
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:HookScript(k, fn) self.hooks[k] = fn end
    return f
end

local settings = { enabled = true, watchList = true, watchListItems = { "f:72" }, watchListScale = 1,
    watchListBars = false, watchListAlpha = 1, watchListHoverSolid = false }
local S = { Get = function(k) return settings[k] end }
function S.Set(k, v) settings[k] = v end

local panel, card
local mouseOver = false
local painted = {}
local function NewPanel(_, opts)
    panel = Frame()
    panel.opts, panel.rows = opts, {}
    panel.titleButton = Frame()
    panel.close = Frame()
    panel.mover = Frame()
    function panel:Paint() painted[#painted + 1] = opts.opacity() end
    function panel:IsMouseOver() return mouseOver end
    function panel:SetRows(entries)
        for i = #self.rows + 1, #entries do self.rows[i] = Frame() end
        return 0
    end
    return panel
end

local ns = { L = dofile("Tools/regression/locale_stub.lua").L, THEME = { muted = {} }, QoLSettings = S,
    UI = { AttachMover = function() return Frame() end },
    Shared = { Style = dofile("Tools/regression/shared_style.lua"),
        Parts = { TrackerPanel = NewPanel },
        Items = { OnLoaded = Noop },
        Settings = { Page = function() return { Card = function(_, c) card = c end } end } },
    OnApply = Noop, ShowUnlockMode = Noop, HideUnlockMode = Noop }
local boot
local env = setmetatable({ _G = { NaowhForever = ns },
    C_Reputation = { GetFactionDataByID = function() return { name = "Stormwind", reaction = 5, currentStanding = 100,
        currentReactionThreshold = 0, nextReactionThreshold = 6000 } end },
    C_CurrencyInfo = {}, C_Item = {},
    C_Timer = { After = Noop },
    CreateFrame = function()
        local f = Frame()
        boot = boot or f
        return f
    end,
    hooksecurefunc = function(t, key, fn)
        local was = t[key]
        t[key] = function(...) was(...) fn(...) end
    end,
    GetText = function() return "Friendly" end, UnitSex = function() return 2 end,
    BreakUpLargeNumbers = tostring,
}, { __index = _G })
local chunk = assert(loadfile("NaowhForever_QoL/XP/WatchList.lua"))
setfenv(chunk, env)
chunk()

local function Has(key)
    for _, row in ipairs(card.rows) do if row.key == key then return row end end
end
check("the card has Opacity and Solid on Hover", Has("watchListAlpha") and Has("watchListHoverSolid").toggle)

boot.scripts.OnEvent()
check("the window is built and painted solid by default", panel and painted[#painted] == 1)

S.Set("watchListAlpha", 0.4)
check("Opacity repaints the background", painted[#painted] == 0.4)

panel.hooks.OnEnter(panel)
check("without Solid on Hover, hovering changes nothing", painted[#painted] == 0.4 and not panel.scripts.OnUpdate)

S.Set("watchListHoverSolid", true)
mouseOver = true
panel.rows[1].hooks.OnEnter(panel.rows[1])
check("hovering a row paints the background solid", painted[#painted] == 1 and panel.scripts.OnUpdate)
local count = #painted
panel.scripts.OnUpdate(panel)
check("it stays solid while the mouse is over the window", #painted == count and panel.scripts.OnUpdate)
mouseOver = false
panel.scripts.OnUpdate(panel)
check("leaving goes back to Opacity and stops watching", painted[#painted] == 0.4 and not panel.scripts.OnUpdate)

mouseOver = true
panel.hooks.OnEnter(panel)
check("hovering the window itself paints it solid", painted[#painted] == 1)
S.Set("watchListHoverSolid", false)
check("turning Solid on Hover off goes back to Opacity at once", painted[#painted] == 0.4)
S.Set("watchListHoverSolid", true)
mouseOver = false
panel.scripts.OnUpdate(panel)
mouseOver = true
panel.titleButton.hooks.OnEnter(panel.titleButton)
check("hovering the title paints it solid", painted[#painted] == 1)
mouseOver = false
panel.scripts.OnUpdate(panel)
mouseOver = true
panel.close.hooks.OnEnter(panel.close)
check("hovering the close button paints it solid", painted[#painted] == 1)

print(("test-watch-list-opacity: %d checks passed"):format(checks))
