-- MinimapButtons.lua: Minimap Buttons, other addons' minimap buttons gathered into one flyout beside the minimap.
local ns = _G.NaowhForever

local S = ns.QoLSettings
local T = ns.THEME
local St = ns.Shared.Style
local Parts = ns.Shared.Parts

local ICON = LibStub("LibDBIcon-1.0")
local TOGGLE = 22
local SIZE, GAP, PAD = 28, 4, 4
local COLUMNS = 6
local CLOSE_RANGE = { 1, 30, 1 }
local CARD_ORDER = 27
local CREATED = "LibDBIcon_IconCreated"
local TIP_ANCHOR = "ANCHOR_BOTTOMLEFT"
local DEFAULT_COORDS = { 0, 1, 0, 1 }
local MIN_WIDTH = 20
local RINGS = { [136430] = true, [136467] = true }
local TEXT_TITLE = ns.L("Minimap Buttons")
local TEXT_TIP = ns.L("Your addons' minimap buttons.")

local toggle, bar, timer
local gathered
local Fill
local proxies, hooked, taken = {}, {}, {}
local loose, cells, sorted = {}, {}, {}
local listener = {}
local events = CreateFrame("Frame")

local function On()
    return S.Get("enabled") and S.Get("minimapButtons")
end

local function Collectable(name)
    local button = ICON:GetMinimapButton(name)
    return button and not button:IsProtected() and not (button.db and button.db.hide)
end

local function KeepHidden(button)
    if gathered then button:Hide() end
end

local function Take(name)
    local button = ICON:GetMinimapButton(name)
    if not (Collectable(name) and button:IsShown()) then return end
    if not hooked[button] then
        hooked[button] = true
        button:HookScript("OnShow", KeepHidden)
    end
    taken[name] = true
    ICON:Hide(name)
end

local function OnIconCreated(_, _, name)
    if gathered then Take(name) end
end

local function Stop()
    if not timer then return end
    timer:Cancel()
    timer = nil
end

local function Close()
    Stop()
    if bar then bar:Hide() end
end

local function Start()
    Stop()
    if bar and bar:IsShown() then timer = C_Timer.NewTimer(S.Get("minimapButtonsClose"), Close) end
end

local function Unlisted(frame)
    local name = frame:GetName()
    if not name or loose[frame] or name:find("^LibDBIcon10_") or name:find("%d$") then return false end
    if not frame:IsObjectType("Button") or frame:IsProtected() or not frame:IsShown() or frame:GetWidth() < MIN_WIDTH then
        return false
    end
    local secure, addon = issecurevariable(name)
    return not secure and not (addon and addon:find("^NaowhForever"))
end

local function Pin(button)
    if button:GetParent() ~= bar then return end
    local cell = cells[button]
    if not cell then
        if bar:IsShown() then Fill() end
        return
    end
    local scale = button:GetScale()
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", bar, "TOPLEFT", cell[1] / scale, cell[2] / scale)
end

local function TakeLoose(button)
    local saved = { parent = button:GetParent(), scale = button:GetScale(), points = {}, rings = {} }
    for i = 1, button:GetNumPoints() do saved.points[i] = { button:GetPoint(i) } end
    for _, region in ipairs({ button:GetRegions() }) do
        if region:IsObjectType("Texture") and RINGS[region:GetTextureFileID()] and region:IsShown() then
            saved.rings[#saved.rings + 1] = region
            region:Hide()
        end
    end
    loose[button] = saved
    if not hooked[button] then
        hooked[button] = true
        button:HookScript("OnShow", Pin)
        button:HookScript("OnDragStop", Pin)
        button:HookScript("OnEnter", Stop)
        button:HookScript("OnLeave", Start)
    end
    button:SetParent(bar)
    button:SetScale(SIZE / button:GetWidth())
end

local function Sweep(parent)
    for _, child in ipairs({ parent:GetChildren() }) do
        if Unlisted(child) then TakeLoose(child) end
    end
end

local function Gather()
    gathered = true
    for _, name in ipairs(ICON:GetButtonList()) do Take(name) end
    Sweep(Minimap)
    Sweep(MinimapBackdrop)
    if bar:IsShown() then Fill() end
end

local function Release()
    gathered = false
    for name in pairs(taken) do
        if Collectable(name) then ICON:Show(name) end
    end
    wipe(taken)
    for button, saved in pairs(loose) do
        button:SetParent(saved.parent)
        button:SetScale(saved.scale)
        button:ClearAllPoints()
        for _, point in ipairs(saved.points) do button:SetPoint(unpack(point)) end
        for _, ring in ipairs(saved.rings) do ring:Show() end
    end
    wipe(loose)
    wipe(cells)
end

local function ProxyClick(self, mouse)
    if self.object.OnClick then self.object.OnClick(self, mouse) end
end

local function ProxyEnter(self)
    Stop()
    local object = self.object
    if object.OnTooltipShow then
        ICON.tooltip:SetOwner(self, TIP_ANCHOR)
        object.OnTooltipShow(ICON.tooltip)
        ICON.tooltip:Show()
    elseif object.OnEnter then
        object.OnEnter(self)
    end
end

local function ProxyLeave(self)
    Start()
    ICON.tooltip:Hide()
    if self.object.OnLeave then self.object.OnLeave(self) end
end

local function Proxy(i)
    local proxy = proxies[i]
    if proxy then return proxy end
    proxy = CreateFrame("Button", nil, bar)
    proxy:SetSize(SIZE, SIZE)
    proxy:RegisterForClicks("AnyUp")
    proxy.icon = proxy:CreateTexture(nil, "ARTWORK")
    proxy.icon:SetAllPoints()
    ns.Border(proxy, St.BORDER_RGB)
    proxy:SetScript("OnClick", ProxyClick)
    proxy:SetScript("OnEnter", ProxyEnter)
    proxy:SetScript("OnLeave", ProxyLeave)
    proxies[i] = proxy
    return proxy
end

local function Paint(proxy, object)
    proxy.object = object
    proxy.icon:SetTexture(object.icon)
    proxy.icon:SetTexCoord(unpack(object.iconCoords or DEFAULT_COORDS))
    proxy.icon:SetVertexColor(object.iconR or 1, object.iconG or 1, object.iconB or 1)
end

local function ByName(a, b)
    return a.name < b.name
end

function Fill()
    wipe(sorted)
    wipe(cells)
    for name in pairs(taken) do
        if Collectable(name) then
            sorted[#sorted + 1] = { name = name:lower(), object = ICON:GetMinimapButton(name).dataObject }
        end
    end
    for button in pairs(loose) do
        if button:IsShown() and button:GetParent() == bar then sorted[#sorted + 1] = { name = button:GetName():lower(), button = button } end
    end
    if #sorted == 0 then return end
    table.sort(sorted, ByName)
    local used = 0
    for i, entry in ipairs(sorted) do
        local col, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
        local x, y = PAD + col * (SIZE + GAP), -(PAD + row * (SIZE + GAP))
        if entry.button then
            cells[entry.button] = { x, y }
            Pin(entry.button)
        else
            used = used + 1
            local proxy = Proxy(used)
            Paint(proxy, entry.object)
            proxy:ClearAllPoints()
            proxy:SetPoint("TOPLEFT", x, y)
            proxy:Show()
        end
    end
    for i = used + 1, #proxies do proxies[i]:Hide() end
    local cols, rows = math.min(#sorted, COLUMNS), math.ceil(#sorted / COLUMNS)
    bar:SetSize(2 * PAD + cols * SIZE + (cols - 1) * GAP, 2 * PAD + rows * SIZE + (rows - 1) * GAP)
end

local function OnToggleClick()
    if bar:IsShown() then return Close() end
    if not InCombatLockdown() then Gather() end
    Fill()
    if sorted[1] then bar:Show() end
end

local function Build()
    toggle = Parts.LogoButton(UIParent, OnToggleClick)
    toggle:SetSize(TOGGLE, TOGGLE)
    toggle:SetFrameStrata("MEDIUM")
    toggle:SetPoint("BOTTOMLEFT", Minimap, "BOTTOMLEFT")
    toggle:HookScript("OnEnter", Stop)
    toggle:HookScript("OnLeave", Start)
    ns.Tooltip(toggle, TEXT_TITLE, TEXT_TIP)
    bar = CreateFrame("Frame", nil, toggle)
    bar:SetPoint("BOTTOMRIGHT", toggle, "BOTTOMLEFT", -GAP, 0)
    bar:SetClampedToScreen(true)
    bar:EnableMouse(true)
    ns.Solid(bar, "BACKGROUND", T.bg, St.BACKDROP_ALPHA):SetAllPoints()
    ns.Border(bar, St.BORDER_RGB)
    bar:SetScript("OnEnter", Stop)
    bar:SetScript("OnLeave", Start)
    bar:Hide()
    ICON.RegisterCallback(listener, CREATED, OnIconCreated)
end

local function Apply()
    if InCombatLockdown() then return events:RegisterEvent("PLAYER_REGEN_ENABLED") end
    events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if On() then
        if not toggle then Build() end
        Gather()
        toggle:Show()
    elseif gathered then
        Release()
        Close()
        toggle:Hide()
    end
end

events:SetScript("OnEvent", Apply)

hooksecurefunc(S, "Set", function(key)
    if key == "enabled" or key:find("^minimapButtons") then Apply() end
end)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_ENTERING_WORLD")
boot:SetScript("OnEvent", Apply)

ns.Shared.Settings.Page("QoL/Interface", S):Card({
    id = "minimapButtons", name = "Minimap Buttons", order = CARD_ORDER, switch = "minimapButtons",
    help = "Gathers your addons' minimap buttons into one button beside the minimap.",
    rows = {
        { key = "minimapButtonsClose", label = "Close After", slider = CLOSE_RANGE, unit = "s",
          help = "How long the buttons stay open after your mouse leaves them." },
    },
})
