-- Check.lua: what the bars could do better: spells below the best rank this character knows, on the bars or named in their macros, and class spells it knows that are on no bar, stance bar or flyout, told once a login when asked (ns.ActionBars.Check).
local ns = _G.NaowhForever

local A = ns.ActionBars
local S = A.Settings
local C = A.C
local Capture = A.Capture

local KEEP_STORE, HIDE_STORE = "barSetRankKeep", "barSetSpellsHidden"
local NOTICE_DELAY = 2
local NOTICE_NAMES = 5
local NOTICE_EVENTS = { "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED" }

local TEXT_IN_COMBAT = ns.L("Your bars can be changed out of combat.")
local TEXT_UPGRADED = ns.L("Upgraded %d spells on your bars to your best rank.")
local TEXT_UPGRADED_ONE = ns.L("Upgraded 1 spell on your bars to your best rank.")
local TEXT_EDIT_MACROS = ns.L("Macros keep the rank they name: edit them to cast your best rank.")
local TEXT_NOTICE = ns.L("Spells you know that are on no bar: %s. /nf bars lists them.")
local TEXT_MORE_NAMES = ns.L(", and %d more")

local notice, noticed, noticeTimer

local function AddMacro(slot, ranks, kept, seen, list)
    local macro = C_ActionBar.GetActionText(slot)
    if not macro or seen[macro] or kept[macro] then return end
    seen[macro] = true
    local _, _, body = GetMacroInfo(GetMacroIndexByName(macro))
    if not body then return end
    local named = ns.Shared.MacroRanks(body)
    for name, best in pairs(ranks.rank) do
        local rank = named[name:lower()]
        if rank and rank < best then list[#list + 1] = { id = macro, macro = macro, name = name } end
    end
end

local function Upgrades()
    local ranks, kept, list = Capture.Ranks(), ns.Shared.CharacterData(KEEP_STORE, true), {}
    local seen, macros = {}, {}
    for slot = 1, C.KEYBOARD_SLOTS do
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and not kept[id] then
            local best = Capture.Highest({ id = id }, ranks)
            if best and best ~= id then list[#list + 1] = { slot = slot, id = id, best = best } end
        elseif kind == "macro" then
            AddMacro(slot, ranks, kept, seen, macros)
        end
    end
    for _, row in ipairs(macros) do list[#list + 1] = row end
    return list
end

local function Upgrade(list)
    if InCombatLockdown() then ns.Print(TEXT_IN_COMBAT) return end
    local done, macros = 0, false
    for _, row in ipairs(list) do
        ClearCursor()
        if row.macro then
            macros = true
        else
            C_Spell.PickupSpell(row.best)
            if GetCursorInfo() then
                PlaceAction(row.slot)
                done = done + 1
            end
        end
        ClearCursor()
    end
    if done > 0 or not macros then ns.Print(done == 1 and TEXT_UPGRADED_ONE or TEXT_UPGRADED:format(done)) end
    if macros then ns.Print(TEXT_EDIT_MACROS) end
    A.Refresh()
end

local function Keep(list)
    local kept = ns.Shared.CharacterData(KEEP_STORE, true)
    for _, row in ipairs(list) do kept[row.id] = true end
    A.Refresh()
end

local function AddFlyout(id, names)
    local _, _, numSlots = GetFlyoutInfo(id)
    for i = 1, numSlots do
        local _, _, isKnown, name = GetFlyoutSlotInfo(id, i)
        if isKnown and name then names[name] = true end
    end
end

local function OnBars()
    local names, bodies = {}, {}
    for slot = 1, C.KEYBOARD_SLOTS do
        local kind, id, subType = GetActionInfo(slot)
        if kind == "spell" or (kind == "macro" and subType == "spell") then
            names[C_Spell.GetSpellName(id) or ""] = true
        end
        if kind == "flyout" then AddFlyout(id, names) end
        if kind == "macro" then
            local _, _, body = GetMacroInfo(GetMacroIndexByName(C_ActionBar.GetActionText(slot) or ""))
            if body then bodies[#bodies + 1] = body end
        end
    end
    for i = 1, GetNumShapeshiftForms() do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        if spellID then names[C_Spell.GetSpellName(spellID) or ""] = true end
    end
    return names, table.concat(bodies, "\n"):lower()
end

local function ByName(a, b) return a.name < b.name end

local function Missing()
    local catalog = A.Sharing.Catalog()
    if not catalog then return nil end
    local names, macros = OnBars()
    local hidden, list = ns.Shared.CharacterData(HIDE_STORE, true), {}
    for name, id in pairs(Capture.Ranks().best) do
        if catalog[id] and not names[name] and not hidden[name] and not macros:find(name:lower(), 1, true) then
            list[#list + 1] = { id = id, name = name }
        end
    end
    table.sort(list, ByName)
    return list
end

local function Hide(list)
    local hidden = ns.Shared.CharacterData(HIDE_STORE, true)
    for _, row in ipairs(list) do hidden[row.name] = true end
    A.Refresh()
end

local function NoticeOn()
    return A.On() and S.Get("barCheckNotice") == true and not noticed
end

local function Notice()
    noticeTimer = nil
    if not NoticeOn() then return end
    if InCombatLockdown() then
        notice:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    notice:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local list = Missing()
    if not (list and #list > 0) then return end
    noticed = true
    notice:UnregisterAllEvents()
    local names = {}
    for i = 1, math.min(#list, NOTICE_NAMES) do names[i] = list[i].name end
    local text = table.concat(names, ", ")
    if #list > NOTICE_NAMES then text = text .. TEXT_MORE_NAMES:format(#list - NOTICE_NAMES) end
    ns.Print(TEXT_NOTICE:format(text))
end

local function QueueNotice()
    if noticeTimer then noticeTimer:Cancel() end
    noticeTimer = C_Timer.NewTimer(NOTICE_DELAY, Notice)
end

local function Watch()
    local on = NoticeOn()
    if on and not notice then
        notice = CreateFrame("Frame")
        notice:SetScript("OnEvent", QueueNotice)
    end
    if not notice then return end
    notice:UnregisterAllEvents()
    if noticeTimer then
        noticeTimer:Cancel()
        noticeTimer = nil
    end
    if not on then return end
    for _, event in ipairs(NOTICE_EVENTS) do notice:RegisterEvent(event) end
end

S.OnChange(function(key)
    if key ~= "enabled" and key ~= "barCheckNotice" then return end
    Watch()
    if NoticeOn() then QueueNotice() end
end)

A.Check = { Upgrades = Upgrades, Upgrade = Upgrade, Keep = Keep, Missing = Missing, Hide = Hide, Watch = Watch }
