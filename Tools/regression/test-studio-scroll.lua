-- Run with Lua 5.1 from the repository root: a settings card's preview scrolls with its card like
-- any other row. It used to stay pinned to the window's top and covered the settings scrolling
-- under it (issue #400).
local function Read(path)
    local f = assert(io.open(path, "rb")); local s = f:read("*a"); f:close(); return s
end
local harness = Read("Tools/regression/test-forever-skin.lua")
local head = assert(harness:match("^(.-)%-%- Naowh: nothing"))
local Load, New = assert(loadstring(head .. "\nreturn Load, New"))()
local ns = Load({}, {}, {}, { "Shared/Settings/Studio.lua" })
local Settings = ns.Shared.Settings
local checks = 0
local function Check(ok, text) assert(ok, text); checks = checks + 1 end

local scroll = New("ScrollFrame")
local view = New("Frame", scroll)
local card = { uid = "card", store = { Get = function() return true end }, studio = { height = 120,
    states = { { key = "normal" } }, new = function(stage) return New("Frame", stage) end, paint = function() end } }
local studio = Settings.kinds.studio
local row = studio.New(view)
local height = studio.Set(row, card)
local point = row.stage.points[1]

Check(Settings.PinStudio == nil and Settings.StudioCover == nil, "nothing pins the preview")
Check(#row.stage.points == 2 and point[1] == "BOTTOMLEFT" and row.stage.points[2][1] == "BOTTOMRIGHT",
    "the stage is anchored in its own row, so it moves with the card")
Check(scroll.scripts.OnVerticalScroll == nil, "scrolling the page runs nothing for the preview")
Check(height == 12 + 120 + 14, "the row is as tall as its stage and padding")

print(("test-studio-scroll: %d checks passed"):format(checks))
