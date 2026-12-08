-- TaskList.lua: Task List, a small window of what waits on your characters: ready profession cooldowns, mail and your Shopping List.
local ns = _G.NaowhForever

local T = ns.THEME
local S = ns.QoLSettings
local UI = ns.UI
local Parts = ns.Shared.Parts
local St = ns.Shared.Style
local Characters = ns.Characters

local MAX_HEIGHT = 420
local WIDTH = St.TRACKER_W
local NEXT_FRAME = 0
local PLACE = { "RIGHT", "RIGHT", -260, 120 }
local SETTINGS_PAGE, SETTINGS_CARD = "QoL/Loot & Items", "taskList"
local REALM_JOIN = "-"
local REALM_OF_KEY = "^(.+)%-[^%-]*$"
local COOLDOWN, MAIL, SHOPPING = 1, 2, 3
local EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local EMPTY = {}
local LINE = "\n"
local TEXT_TITLE = ns.L("TASK LIST")
local TEXT_NAME = "Task List"
local TEXT_READY = ns.L("%s ready")
local TEXT_READY_MORE = ns.L("%s and %d more ready")
local TEXT_MAIL = ns.L("%d in the mailbox")
local TEXT_SHOPPING = ns.L("Shopping List: %d to buy")
local TEXT_EMPTY = ns.L("Nothing waiting on your characters.")
local TEXT_HINT_CHARACTERS = ns.L("Click to open the Characters window.")
local TEXT_HINT_FIND = ns.L("Click to find the nearest mailbox.")
local TEXT_HINT_SHOPPING = ns.L("Click to open the Shopping List.")
local TEXT_MAILBOX = ns.L("Mailbox")

local panel, events, timer, unlocked, closed, queued, fighting, listening
local entries, pool, ready, names = {}, {}, {}, {}

local function On()
    return S.Get("enabled") and S.Get("taskList")
end

local function Who(name, class, realm)
    local who = ns.ClassColoredName(name, class)
    if realm and realm ~= ns.RealmName() then who = who .. REALM_JOIN .. realm end
    return who
end

local function TaskTip(row)
    local entry = row.entry
    GameTooltip:SetText(entry.text, 1, 1, 1)
    if entry.sub then GameTooltip:AddLine(entry.sub) end
    if entry.detail then GameTooltip:AddLine(entry.detail, 1, 1, 1) end
    if entry.hint then GameTooltip:AddLine(entry.hint, T.muted.r, T.muted.g, T.muted.b, true) end
end

local function OpenCharacters()
    ns.OpenCharacters()
end

local function OpenFind()
    ns.OpenFind(TEXT_MAILBOX)
end

local function OpenShopping()
    if ns.OpenShoppingList then ns.OpenShoppingList() end
end

local function Entry(kind, text, sub, click, hint)
    local n = #entries + 1
    local entry = pool[n] or {}
    pool[n] = entry
    entries[n] = entry
    entry.kind, entry.text, entry.sub, entry.click, entry.hint = kind, text, sub, click, hint
    entry.tip = click and TaskTip or nil
    entry.detail, entry.color, entry.bar, entry.barColor, entry.waypoint, entry.done = nil, nil, nil, nil, nil, nil
    return entry
end

local function ByReadyThenName(a, b)
    if a.ready ~= b.ready then return a.ready < b.ready end
    return a.name < b.name
end

local function Timed(cd)
    return cd.read ~= nil and cd.ready > cd.read
end

local function SharedTimer(a, b)
    return b ~= nil and a.ready == b.ready and Timed(a) and Timed(b)
end

local function AddCooldownRun(c, first, last)
    local name = ready[first].name
    local text = last > first and TEXT_READY_MORE:format(name, last - first) or TEXT_READY:format(name)
    local entry = Entry(COOLDOWN, text, Who(c.name, c.class, c.realm), OpenCharacters, TEXT_HINT_CHARACTERS)
    if last > first then
        wipe(names)
        for i = first, last do names[#names + 1] = ready[i].name end
        entry.detail = table.concat(names, LINE)
    end
end

local function AddCooldowns(now)
    local soonest
    for _, c in ipairs(Characters.List()) do
        wipe(ready)
        for _, cd in pairs(type(c.cooldowns) == "table" and c.cooldowns or EMPTY) do
            if cd.ready <= now then
                ready[#ready + 1] = cd
            elseif not soonest or cd.ready < soonest then
                soonest = cd.ready
            end
        end
        table.sort(ready, ByReadyThenName)
        local first = 1
        for i = 1, #ready do
            if not SharedTimer(ready[first], ready[i + 1]) then
                AddCooldownRun(c, first, i)
                first = i + 1
            end
        end
    end
    return soonest
end

local function AddMail()
    local here, me = ns.AltRealm(), ns.AltName()
    for key, chars in pairs(ns.AccountSettings().alts or EMPTY) do
        local realm = key:match(REALM_OF_KEY)
        for name, c in pairs(chars) do
            if (c.mailWaiting or 0) > 0 then
                local mine = chars == here and name == me
                Entry(MAIL, TEXT_MAIL:format(c.mailWaiting), Who(name, c.class, realm), mine and OpenFind or OpenCharacters,
                    mine and TEXT_HINT_FIND or TEXT_HINT_CHARACTERS)
            end
        end
    end
end

local function Shopping()
    local P = ns.Professions
    if not (S.Get("taskListShopping") and P and P.Shopping and P.On() and P.Settings.Get("shoppingList")) then return end
    return P.Shopping
end

local function AddShopping()
    local shopping = Shopping()
    if not shopping then return end
    local materials, _, _, vendor = shopping.Materials()
    local count = #materials + #vendor
    if count > 0 then
        Entry(SHOPPING, TEXT_SHOPPING:format(count), Who(ns.AltName(), select(2, UnitClass("player"))), OpenShopping,
            TEXT_HINT_SHOPPING)
    end
end

local function ByKindThenText(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    if a.sub ~= b.sub then return a.sub < b.sub end
    return a.text < b.text
end

local function Gather()
    wipe(entries)
    local soonest = AddCooldowns(time())
    AddMail()
    AddShopping()
    table.sort(entries, ByKindThenText)
    return soonest
end

local Refresh

local function QueuedRefresh()
    queued = false
    Refresh()
end

local function Queue()
    if queued or not On() then return end
    queued = true
    C_Timer.After(NEXT_FRAME, QueuedRefresh)
end

local function Schedule(soonest)
    if timer then
        timer:Cancel()
        timer = nil
    end
    if soonest then timer = C_Timer.NewTimer(soonest - time(), Queue) end
end

local function Render()
    if #entries == 0 then Entry(nil, TEXT_EMPTY, nil, nil, nil).color = T.muted end
    if panel:Fit(panel:SetRows(entries)) then
        panel:SetTrackerWidth(WIDTH)
        C_Timer.After(NEXT_FRAME, Queue)
    end
end

local function LoadPosition()
    local pos = S.Get("taskListPos")
    if type(pos) == "table" then return pos.point, pos.relPoint, pos.x, pos.y end
end

local function SavePosition(point, relPoint, x, y)
    S.Set("taskListPos", { point = point, relPoint = relPoint, x = x, y = y })
end

local function Mover(frame, onMoved)
    return UI.AttachMover(frame, TEXT_NAME, onMoved, SETTINGS_PAGE, SETTINGS_PAGE .. ":" .. SETTINGS_CARD)
end

local function Locked()
    return S.Get("taskListLock")
end

local function Close()
    closed = true
    panel:Hide()
end

local function Build()
    panel = Parts.TrackerPanel(TEXT_TITLE, {
        titleTip = TEXT_NAME,
        onClose = Close,
        load = LoadPosition, save = SavePosition, place = PLACE,
        mover = Mover, locked = Locked,
        maxHeight = function() return MAX_HEIGHT end,
    })
    panel:SetScale(S.Get("taskListScale"))
    panel:Place()
    panel:Paint()
    panel:Hide()
end

function Refresh()
    if not On() or fighting or closed and not unlocked then
        Schedule(nil)
        if panel then panel:Hide() end
        return
    end
    Schedule(Gather())
    if #entries == 0 and not (S.Get("taskListPin") or unlocked) then
        if panel then panel:Hide() end
        return
    end
    if not panel then Build() end
    Render()
    panel.mover:SetShown(unlocked == true)
    panel:Show()
end

function ns.TaskListRefresh()
    Queue()
end

local function OnEvent(_, event)
    fighting = event == "PLAYER_REGEN_DISABLED"
    Refresh()
end

local function Apply()
    if not On() then
        if events then events:UnregisterAllEvents() end
        return Refresh()
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    for _, event in ipairs(EVENTS) do events:RegisterEvent(event) end
    fighting = InCombatLockdown()
    local P = ns.Professions
    if not listening and P and P.Shopping then
        listening = true
        P.Shopping.OnChange(Queue)
    end
    if panel then
        panel:SetScale(S.Get("taskListScale"))
        panel:Place()
    end
    Refresh()
end

local function OnSettingChanged(key, value)
    if key == "taskListScale" and panel then panel:SetScale(value) end
    if key == "taskList" then closed = nil end
    if key == "taskListPin" then Queue() end
    if key == "enabled" or key == "taskList" or key == "taskListShopping" then Apply() end
end

hooksecurefunc(S, "Set", OnSettingChanged)
ns.OnApply(Apply)
hooksecurefunc(ns, "ShowUnlockMode", function()
    unlocked = On() == true
    Refresh()
end)
hooksecurefunc(ns, "HideUnlockMode", function()
    unlocked = false
    Refresh()
end)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)

ns.Shared.Settings.Page(SETTINGS_PAGE, S):Card({
    id = "taskList", name = "Task List", order = 47, switch = "taskList",
    help = "A small window of what waits on your characters: ready cooldowns and mail.",
    rows = {
        { key = "taskListShopping", label = "Shopping List", toggle = true,
          help = "Also lists how many items your Shopping List still needs." },
        { key = "taskListPin", label = "Show When Empty", toggle = true,
          help = "Keeps the window up when nothing is waiting." },
        { key = "taskListScale", label = "Scale", slider = St.SCALE_RANGE, unit = "%", scale = St.PERCENT_SCALE,
          help = "How big the window is." },
        { key = "taskListLock", label = "Lock Window", toggle = true,
          help = "The window cannot be dragged. The HUD Editor still moves it." },
    },
})
