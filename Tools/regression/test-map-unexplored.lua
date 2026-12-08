-- Run with Lua 5.1 from the repository root: the world map's unexplored areas. The overlay data
-- has a tile for every 256px of each area on every zone, and the pin draws the areas the game
-- does not report as explored, tile by tile in the art's pixels (the last row and column cut
-- from a power-of-two file), in full and darkened by the Darkness setting, tinted by its Color and
-- Opacity, and nothing while the setting is off.
local function Read(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a"):gsub("\r\n", "\n"); f:close()
    return s
end

local checks = 0
local function Check(ok, label) assert(ok, label); checks = checks + 1 end

local ns = { L = dofile("Tools/regression/locale_stub.lua").L, Upper = string.upper, Lower = string.lower,}
local chunk = assert(loadstring(Read("NaowhForever_QoL/Interface/MapOverlays.lua")))
setfenv(chunk, { _G = { NaowhForever = ns } })
chunk()

local maps, areas = 0, 0
for map, list in pairs(ns.MapOverlays) do
    maps = maps + 1
    for _, area in ipairs(list) do
        local tiles = math.ceil(area[1] / 256) * math.ceil(area[2] / 256)
        Check(#area == 4 + tiles, "a tile for every 256px: " .. map)
        areas = areas + 1
    end
end
Check(maps >= 40 and areas >= 500, ("every zone (%d maps, %d areas)"):format(maps, areas))
Check(#ns.MapOverlays[1413] == 25, "the Barrens has its 25 areas")
Check(ns.MapOverlays[1454] == nil, "a capital has none")

-- The pin, against stubs.
local settings = { enabled = true, mapUnexplored = false, mapUnexploredDark = 0.6,
    mapUnexploredColor = { r = 1, g = 1, b = 1 }, mapUnexploredAlpha = 1 }
local S = { Get = function(key) return settings[key] end, Set = function() end }
ns.QoLSettings = S
ns.QoLConstants = dofile("Tools/regression/qol_constants.lua")
ns.Shared = { Style = dofile("Tools/regression/shared_style.lua"), MapPins = {}, OpenMap = dofile("Tools/regression/shared_openmap.lua") }
ns.Apply = function() end
function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
ns.MapOverlays = { [1] = { { 300, 100, 10, 20, 11, 12 }, { 64, 64, 500, 400, 13 } } }

local explored = {}
local textures = {}
local function NewTexture()
    local t = { shown = false }
    function t:SetSize(w, h) self.w, self.h = w, h end
    function t:SetTexCoord(l, r, top, b) self.coords = { l, r, top, b } end
    function t:SetPoint(_, x, y) self.x, self.y = x, y end
    function t:SetTexture(file) self.file = file end
    function t:SetDesaturated(d) self.desaturated = d end
    function t:SetVertexColor(r, g, b, a) self.grey, self.green, self.blue, self.alpha = r, g, b, a end
    function t:Show() self.shown = true end
    return t
end
local pool = {
    ReleaseAll = function() for i = #textures, 1, -1 do textures[i] = nil end end,
    Acquire = function() local t = NewTexture(); textures[#textures + 1] = t; return t end,
}
local map = {
    GetMapID = function() return 1 end,
    DenormalizeHorizontalSize = function() return 1002 end,
    DenormalizeVerticalSize = function() return 668 end,
    GetGlobalAlpha = function() return 1 end,
}
local function Mixin(...)
    local t = {}
    for i = 1, select("#", ...) do for k, v in pairs(select(i, ...)) do t[k] = v end end
    return t
end
local env = setmetatable({
    _G = { NaowhForever = ns },
    CreateFromMixins = Mixin,
    MapCanvasPinMixin = {}, MapCanvasDataProviderMixin = { OnAdded = function() end },
    CreateTexturePool = function() return pool end,
    C_MapExplorationInfo = { GetExploredMapTextures = function() return explored end },
    CreateFrame = function()
        return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end }
    end,
    hooksecurefunc = function() end,
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
    WorldMapFrame = { IsShown = function() return false end },
}, { __index = _G })
chunk = assert(loadstring(Read("NaowhForever_QoL/Interface/Unexplored.lua")))
setfenv(chunk, env)
chunk()

local pin = Mixin(env.NaowhForeverUnexploredPinMixin, {
    SetIgnoreGlobalPinScale = function() end, UseFrameLevelType = function() end,
    GetMap = function() return map end,
    SetSize = function(self, w, h) self.w, self.h = w, h end,
    SetAlpha = function(self, a) self.alpha = a end,
})
pin:OnLoad()

pin:Refresh()
Check(#textures == 0, "nothing drawn while off")

settings.mapUnexplored = true
pin:Refresh()
Check(#textures == 3, "both areas drawn, the wide one in two tiles")
Check(pin.w == 1002 and pin.h == 668 and pin.alpha == 1, "the pin covers the map, drawn in full")
local first, second = textures[1], textures[2]
Check(first.file == 11 and first.w == 256 and first.h == 100 and first.x == 10 and first.y == -20,
    "the first tile at the area's offset")
Check(first.coords[2] == 1 and first.coords[4] == 100 / 128, "a full-width tile, cut to 100 of a 128px file")
Check(second.file == 12 and second.w == 44 and second.x == 266 and second.coords[2] == 44 / 64,
    "the last column holds what is left, from a 64px file")
Check(first.desaturated and math.abs(first.grey - 0.4) < 1e-9 and first.shown, "darkened by the Darkness setting")
Check(first.green == first.grey and first.blue == first.grey and first.alpha == 1, "grey and solid on the default color")
settings.mapUnexploredDark = 0.3
pin:Refresh()
Check(math.abs(textures[1].grey - 0.7) < 1e-9, "less dark when it is lowered")
settings.mapUnexploredDark = 0.6
settings.mapUnexploredColor = { r = 0, g = 0.5, b = 1 }
settings.mapUnexploredAlpha = 0.25
pin:Refresh()
Check(textures[1].grey == 0 and math.abs(textures[1].green - 0.2) < 1e-9 and math.abs(textures[1].blue - 0.4) < 1e-9
    and textures[1].alpha == 0.25, "tinted by the Color, darkened, at the Opacity")
settings.mapUnexploredFullColor = true
pin:Refresh()
Check(not textures[1].desaturated and textures[1].grey == 1 and textures[1].green == 1 and textures[1].blue == 1
    and textures[1].alpha == 1, "Full Color Map draws them in the art's own colors, as if explored")
settings.mapUnexploredFullColor = false
settings.mapUnexploredColor = { r = 1, g = 1, b = 1 }
settings.mapUnexploredAlpha = 1

explored = { { textureWidth = 300, textureHeight = 100, offsetX = 10, offsetY = 20 } }
pin:Refresh()
Check(#textures == 1 and textures[1].file == 13, "an explored area is left to the game")

local section = ns.Shared.MapPins[1]
Check(section and section.switch == "mapUnexplored" and section.store == S, "its section on Map & Pins switches the setting")
Check(section.rows[1].key == "mapUnexplored" and section.rows[1].toggle, "with its own switch row")
Check(Read("Core/Settings.lua"):find("mapUnexploredColor = { r = 1, g = 1, b = 1 }, mapUnexploredAlpha = 1,", 1, true),
    "the default color and opacity keep the plain grey look")
Check(section.rows[2].key == "mapUnexploredFullColor" and section.rows[2].toggle and section.rows[2].needs == "mapUnexplored"
    and Read("Core/Settings.lua"):find("mapUnexploredFullColor = false,", 1, true), "Full Color Map, off until chosen, waits for the switch")
local tint = section.rows[3].needs
Check(section.rows[4].key == "mapUnexploredColor" and section.rows[4].colour and section.rows[4].needs == tint
    and section.rows[5].key == "mapUnexploredAlpha" and section.rows[5].slider[1] == 10 and section.rows[5].slider[2] == 100
    and section.rows[5].needs == tint,
    "a color swatch and an opacity slider, never fully clear, that wait for the switch")
settings.mapUnexplored = false
Check(not tint() and section.rows[3].why() == "Unexplored Areas off", "off with the switch")
settings.mapUnexplored, settings.mapUnexploredFullColor = true, true
Check(not tint() and section.rows[3].why() == "Full Color Map on", "and with Full Color Map, which they no longer change")
settings.mapUnexploredFullColor = false
Check(tint(), "on otherwise")
Check(Read("Core/Settings.lua"):find("mapUnexplored = F.mapUnexplored, mapUnexploredDark = 0.5", 1, true)
    and Read("Core/Features.lua"):find("mapUnexplored = true,", 1, true),
    "Unexplored Areas starts on, half dark")
Check(section.rows[3].key == "mapUnexploredDark" and section.rows[3].slider[2] == 90 and section.rows[3].needs == tint,
    "the slider sets the darkness, never to black, and waits for the switch")

print(("test-map-unexplored: %d checks passed"):format(checks))
