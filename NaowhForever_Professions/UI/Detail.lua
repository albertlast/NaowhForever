-- Detail.lua: the window's middle column for one of your recipes: what it needs, its profit, and the craft buttons.
local ns = _G.NaowhForever

local T = ns.THEME

local P = ns.Professions
local S = P.Settings
local C = P.C
local W = P.State
local R = P.Recipes
local V = P.Vendors
local Favorites = P.Favorites
local PriceHistory = P.PriceHistory
local Text = P.Text
local Style = P.Style
local Widgets = P.Widgets
local CancelForm = P.CancelForm
local SetColor = Widgets.SetColor
local EnableButton = Widgets.EnableButton

local ICON = 44
local MADE_INSET = 2
local STAR_GAP = 10
local NAME_GAP = Style.ICON_NAME_GAP
local SEARCH_W, SEARCH_H = 84, 22
local SEARCH_DROP = 36
local DESC_GAP = 12
local RIGHT_EDGE = 12
local DESC_SPACING = 2
local REAGENTS_GAP = 14
local SOLD_GAP = 8
local TRACK_TEXT_GAP = 6
local PROFIT_BOTTOM = 44
local SCROLL_GAP = -8
local EDGE = Style.PANEL_EDGE
local CREATE_W, CREATE_ALL_W = 90, 120
local USABLE_DELAY = 0.5
local STOP_GRACE = 1
local CASTING_SPELL = 9
local TEXT_REQUIRES = ns.L("Requires: ")
local TEXT_COOLDOWN = ns.L("Cooldown: ")
local TEXT_ONE_CLICK = ns.L("One per click: the game makes one at a time when a recipe has no reagents.")
local TEXT_BAG_ROOM = ns.L("Bags: room for %d of %d.|r")
local TEXT_CREATE, TEXT_CREATE_ALL = ns.L("Create"), ns.L("Create All")
local TEXT_CREATE_ALL_COUNT = ns.L("Create All (%d)")
local TEXT_SEARCH = ns.L("Search AH")
local TEXT_TRACK = _G.PROFESSIONS_TRACK_RECIPE or ns.L("Track Recipe")
local TIP_FAVORITE = ns.L("Favorite")
local TIP_FAVORITE_HELP = ns.L("Makes this recipe a favourite, or no longer one. Favourites "
    .. "get a star in the list, and the Filter menu's Favorites shows only them. Right-click "
    .. "a recipe in the list does the same.")
local TIP_SEARCH_HELP = ns.L("Searches the auction house for the item this recipe makes.")
local TIP_TRACK_HELP = ns.L("Shows this recipe's reagents in your objective tracker, with how many "
    .. "you have of each.")

local EMPTY = {}
local lines, parts = {}, {}
local requestedText = {}
local requestedItem = {}
local CHARGES_FORMAT = type(ITEM_SPELL_CHARGES) == "string" and ITEM_SPELL_CHARGES or "%d |4Charge:Charges;"
local CHARGES_LINE = "^" .. CHARGES_FORMAT:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
    :gsub("|4[^;]*;", ".+"):gsub("%%d", "([%%d,%%.]+)") .. "$"
local CHARGE_WORDS = {}
for word in (CHARGES_FORMAT:match("|4([^;]*);") or ""):gmatch("[^:]+") do
    CHARGE_WORDS[#CHARGE_WORDS + 1] = word:lower()
end
local drawnRecipe, drawnUnmet, drawnCooldown
local fitRecipe
local usablePending = false
local usable = CreateFrame("Frame")
local win

local Detail = {}
P.Detail = Detail

local function Cooldown(recipeID)
    local ok, cooldown = pcall(C_TradeSkillUI.GetRecipeCooldown, recipeID)
    return ok and cooldown and cooldown > 0 and cooldown or nil
end

local function Unmet(recipeID)
    local okReq, reqs = pcall(C_TradeSkillUI.GetRecipeRequirements, recipeID)
    if not (okReq and reqs) then return false end
    for i = 1, #reqs do
        if reqs[i].met == false then return true end
    end
    return false
end

local function UsableChanged()
    if W.linked or W.selectedUnlearned then return true end
    local info = R.SelectedInfo()
    if not info or info.recipeID ~= drawnRecipe then return true end
    local cooldown = Cooldown(info.recipeID)
    local cd = cooldown and math.floor(cooldown) or 0
    return Unmet(info.recipeID) ~= drawnUnmet or cd ~= drawnCooldown
end

local function OnUsableSettled()
    usablePending = false
    if win:IsShown() and win.detail:IsShown() and UsableChanged() then Detail.Render() end
end

local function OnUsable()
    if usablePending then return end
    usablePending = true
    C_Timer.After(USABLE_DELAY, OnUsableSettled)
end

local function AddRequirements(recipeID)
    local okReq, reqs = pcall(C_TradeSkillUI.GetRecipeRequirements, recipeID)
    if W.linked then okReq = false end
    local unmet = false
    if not (okReq and reqs and #reqs > 0) then return unmet end
    wipe(parts)
    for _, req in ipairs(reqs) do
        if req.met == false then unmet = true end
        local c = req.met and T.fg or Style.RED_RGB
        parts[#parts + 1] = Text.Hex(c) .. req.name .. "|r"
    end
    lines[#lines + 1] = TEXT_REQUIRES .. table.concat(parts, ", ")
    return unmet
end

-- The made item's Use: text, as its own tooltip shows it. The recipe's text can be wrong where the
-- item's is right: Instant Poison IV's recipe says 1,800 charges (its 30 minutes in seconds), the item 130.
-- GetSpellDescription is empty until the spell's text is loaded, and nothing else loads it.
local function UseText(output)
    if not output then return nil end
    local okSpell, _, spellID = pcall(C_Item.GetItemSpell, output)
    if not (okSpell and spellID) then return nil end
    local okDesc, text = pcall(C_Spell.GetSpellDescription, spellID)
    if okDesc and text and text ~= "" then return text end
    if not requestedText[spellID] and C_Spell.DoesSpellExist(spellID) then
        requestedText[spellID] = true
        Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
            if win:IsShown() then Detail.Render() end
        end)
    end
end

local function ChargesIn(text)
    local lower = text:lower()
    for _, word in ipairs(CHARGE_WORDS) do
        local from, to = lower:find("%d[%d,%.]*%s+" .. word:gsub("%p", "%%%0") .. "%f[%A]")
        if from then return from, text:sub(from, to):match("^[%d,%.]+") end
    end
end

local function ItemCharges(output)
    if not output then return nil end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, output)
    if not ok then return nil end
    local tipLines = data and data.lines
    if not (tipLines and #tipLines > 0) then
        if not requestedItem[output] then
            requestedItem[output] = true
            Item:CreateFromItemID(output):ContinueOnItemLoad(function()
                if win:IsShown() then Detail.Render() end
            end)
        end
        return nil
    end
    local inline
    for _, line in ipairs(tipLines) do
        local text = line.leftText
        if type(text) == "string" and not issecretvalue(text) then
            local n = text:match(CHARGES_LINE)
            if n then return n, text end
            inline = inline or select(2, ChargesIn(text))
        end
    end
    return inline
end

local function Charged(desc, output)
    local n, line = ItemCharges(output)
    if not n or desc == "" then return desc end
    local from, number = ChargesIn(desc)
    if from then return desc:sub(1, from - 1) .. n .. desc:sub(from + #number) end
    return line and desc .. "\n" .. line or desc
end

local function Describe(info, output, made)
    local d = win.detail
    local ok, desc = pcall(C_TradeSkillUI.GetRecipeDescription, info.recipeID, EMPTY)
    desc = ok and desc or ""
    wipe(lines)
    lines[1] = Charged(desc ~= "" and UseText(output) or desc, output)
    local unmet = AddRequirements(info.recipeID)
    local cooldown = Cooldown(info.recipeID)
    if not W.linked and cooldown then
        lines[#lines + 1] = Style.ALERT_CODE .. TEXT_COOLDOWN .. SecondsToTime(cooldown) .. "|r"
    end
    if not W.linked and #R.Reagents(info.recipeID) == 0 then lines[#lines + 1] = ns.Color("muted", TEXT_ONE_CLICK) end
    drawnRecipe, drawnUnmet = info.recipeID, unmet
    drawnCooldown = cooldown and math.floor(cooldown) or 0
    local can = R.Craftable(info)
    local room = not W.linked and ns.CraftBagRoom and ns.CraftBagRoom(output, made, R.Reagents(info.recipeID), can)
    if room and can > room then
        lines[#lines + 1] = Style.ALERT_CODE .. TEXT_BAG_ROOM:format(room, can)
    end
    win.createAll.count = room and math.min(can, room) or can
    d.desc:SetText(table.concat(lines, "\n"))
    return unmet
end

local function ShowCraftOrOrder(info, output, made)
    local d = win.detail
    for _, control in ipairs(win.craftControls) do control:SetShown(not W.linked) end
    if not W.orders then
        d.orderRow:Hide()
        d.bringHead:Hide()
        d.orderValue.value = nil
        d.orderValue:Hide()
    end
    if W.linked then
        d.profit.value = nil
        d.profit:Hide()
        return
    end
    P.Lines.RenderProfit(d.profit, info.recipeID, output, made)
end

local function FillHeader(info, output, made, most)
    local d = win.detail
    d.icon:SetTexture(info.icon)
    if most and most > made then
        d.made:SetText(made .. "-" .. most)
    else
        d.made:SetText(made and made > 1 and made or "")
    end
    d.name:SetText(info.name)
    d.fav:SetShown(not W.linked)
    Widgets.Star(d.fav.tex, Favorites.Is(info))
    SetColor(d.name, Style.DIFFICULTY_RGB[info.relativeDifficulty] or T.fg)
    Widgets.ShowSearch(d.search, not W.linked and output and (R.ItemName(output) or info.name) or nil, d.name, d.body)
    if S.Get("skillThresholds") or d.skillThresholdAnchor then
        local range = P.SkillThresholds.Render(d.body, info)
        if range ~= d.skillThresholdAnchor then
            d.desc:ClearAllPoints()
            d.desc:SetPoint("TOPLEFT", range or d.icon, "BOTTOMLEFT", 0, -DESC_GAP)
            d.skillThresholdAnchor = range
        end
    end
end

local function FillReagents(info)
    local d = win.detail
    local reagents = R.Reagents(info.recipeID)
    local target = S.Get("vendorMaterials") and V.CraftableWithVendor(info)
    if target and target <= R.Craftable(info) then target = nil end
    P.Reagents.Fill(d.reagents, reagents, target, Style.MAX_REAGENTS)
    return d.reagents[math.min(#reagents, Style.MAX_REAGENTS)]
end

local function FillTrack(info)
    local d = win.detail
    local okTrack, tracked = pcall(C_TradeSkillUI.IsRecipeTracked, info.recipeID, false)
    d.track:SetShown(not W.linked and okTrack and C_TradeSkillUI.SetRecipeTracked ~= nil)
    d.track:SetChecked(okTrack and tracked == true)
end

local function FillSold(info)
    local d = win.detail
    local sold = W.linked and EMPTY or ns.RecipeFinder.SoldBy(info.recipeID)
    if #sold == 0 then
        if d.sold then d.sold:Hide() end
        return 0
    end
    if not d.sold then
        d.sold = CreateFrame("Frame", nil, d.body)
        d.sold:SetPoint("TOPLEFT", d.desc, "BOTTOMLEFT", -Style.PANE_EDGE, 0)
        d.sold:SetWidth(Style.MID_W)
        P.Learn.BuildLines(d.sold)
    end
    local height = -P.Learn.ShowLines(d.sold, sold, -SOLD_GAP)
    d.sold:SetHeight(height)
    d.sold:Show()
    return height
end

local function Lowest(d)
    local low = d.reagentsLabel:GetBottom()
    if not low then return nil end
    for _, r in ipairs(d.reagents) do
        if r:IsShown() then low = math.min(low, r:GetBottom()) end
    end
    if d.buyRow:IsShown() then low = math.min(low, d.buyRow:GetBottom()) end
    if d.addRow and d.addRow:IsShown() then low = math.min(low, d.addRow:GetBottom()) end
    return low
end

local function Fit(recipeID)
    local d = win.detail
    local fixed = d.profit:IsShown() and d.profit or d.orderValue:IsShown() and d.orderValue
    d.scroll:SetPoint("BOTTOMRIGHT", 0, PROFIT_BOTTOM + (fixed and fixed:GetHeight() or 0))
    if not d:IsVisible() then return end
    local low = Lowest(d)
    if not low then
        d.iconBtn:ClearAllPoints()
        d.iconBtn:SetPoint("TOPLEFT", Style.PANE_EDGE, -Style.PANE_EDGE)
        low = Lowest(d)
        if not low then return end
    end
    d.body:SetHeight(d.body:GetTop() - low + Style.PANE_EDGE)
    if recipeID ~= fitRecipe then
        fitRecipe = recipeID
        d.scroll:SetVerticalScroll(0)
    end
end

local function ShowLearn()
    win.detail:Hide()
    win.empty:Hide()
    win.learn:Show()
    return P.Learn.Render(W.selectedUnlearned)
end

function Detail.Render()
    local d = win.detail
    if ns.ShoppingListRender then ns.ShoppingListRender(nil) end
    if W.trainersOpen and P.TrainersView.Render() then return end
    if win.trainers then win.trainers:Hide() end
    if W.planOpen and P.SkillUpPlanView.Render() then return end
    if win.plan then win.plan:Hide() end
    if W.selectedUnlearned then return ShowLearn() end
    win.learn:Hide()
    local info = R.SelectedInfo()
    d:SetShown(info ~= nil)
    win.empty:SetShown(info == nil)
    if not info then return end
    local output, made, most = R.OutputItem(info.recipeID)
    FillHeader(info, output, made, most)
    ShowCraftOrOrder(info, output, made)
    local unmet = Describe(info, output, made)
    local sold = FillSold(info)
    local slot = P.EnchantSlot.Render(info, sold)
    if P.EnchantSlot.Enchanted(info.recipeID) then
        win.createAll.count = math.min(win.createAll.count, 1)
        win.qty:SetText("1")
    end
    if P.SyncBlizzardCreate then P.SyncBlizzardCreate() end
    d.reagentsLabel:ClearAllPoints()
    d.reagentsLabel:SetPoint("TOPLEFT", d.desc, "BOTTOMLEFT", 0, -REAGENTS_GAP - sold - slot)
    if W.orders then
        P.OrderPanel.RenderDetail(info)
        return Fit(info.recipeID)
    end
    local last = FillReagents(info)
    P.BuyRow.Render(info, last)
    if ns.ShoppingListRender then ns.ShoppingListRender(info, last) end
    FillTrack(info)
    ns.SetButtonText(win.createAll, TEXT_CREATE_ALL_COUNT:format(win.createAll.count))
    EnableButton(win.create, not unmet)
    EnableButton(win.createAll, not unmet)
    Fit(info.recipeID)
end

function Detail.Listen(on)
    if on then
        usable:RegisterEvent("SPELL_UPDATE_USABLE")
    else
        usable:UnregisterAllEvents()
    end
end

local function OnIconEnter(self)
    local info = R.SelectedInfo()
    if not info then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetRecipeResultItem, GameTooltip, info.recipeID) then
        GameTooltip:SetSpellByID(info.recipeID)
    end
    GameTooltip:Show()
end

local function OnIconClick()
    local info = R.SelectedInfo()
    if not info then return end
    local item = R.OutputItem(info.recipeID)
    if IsAltKeyDown() and PriceHistory.Open(item) then return end
    local link = item and select(2, C_Item.GetItemInfo(item)) or C_TradeSkillUI.GetRecipeLink(info.recipeID)
    P.AH.ModifiedClick(item, link)
end

local function OnFavorite()
    local info = R.SelectedInfo()
    if not info then return end
    Favorites.Toggle(info)
    P.List.RedrawAll()
end

local function OnTrack(self)
    local info = R.SelectedInfo()
    local on = self:GetChecked()
    if not (info and pcall(C_TradeSkillUI.SetRecipeTracked, info.recipeID, on, false)) then
        self:SetChecked(not on)
    end
end

local function OnTrackEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.text:GetText(), 1, 1, 1)
    GameTooltip:AddLine(TIP_TRACK_HELP, T.muted.r, T.muted.g, T.muted.b, true)
    GameTooltip:Show()
end

local function QtyValue()
    return tonumber(win.qty:GetText()) or 1
end

local batch, batchEvents

local function EndBatch()
    batch = nil
    if batchEvents then batchEvents:UnregisterAllEvents() end
end

local function BatchStopped()
    local stopped = batch
    C_Timer.After(STOP_GRACE, function()
        if batch == stopped and select(CASTING_SPELL, UnitCastingInfo("player")) ~= stopped.recipeID then
            EndBatch()
        end
    end)
end

local function OnBatchEvent(_, event, _, _, spellID)
    if not batch then return end
    if event == "UPDATE_TRADESKILL_CAST_STOPPED" then return BatchStopped() end
    if spellID ~= batch.recipeID then return end
    if event == "UNIT_SPELLCAST_INTERRUPTED" then return EndBatch() end
    if win.qty:HasFocus() or win.qty:GetText() ~= tostring(batch.left) then return EndBatch() end
    batch.left = batch.left - 1
    if batch.left < 1 then
        win.qty:SetText("1")
        return EndBatch()
    end
    win.qty:SetText(tostring(batch.left))
end

local function StartBatch(info, count)
    if not batchEvents then
        batchEvents = CreateFrame("Frame")
        batchEvents:SetScript("OnEvent", OnBatchEvent)
    end
    batch = { recipeID = info.recipeID, left = count }
    win.qty:SetText(tostring(count))
    batchEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    batchEvents:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    batchEvents:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
end

local function OnCreate()
    local count, info = QtyValue(), R.SelectedInfo()
    EndBatch()
    if not R.Craft(count) or P.EnchantSlot.Location(info.recipeID) then return end
    count = math.min(count, R.Craftable(info))
    if count > 1 then StartBatch(info, count) end
end

local function OnCreateAll()
    local info = R.SelectedInfo()
    if info then R.Craft(win.createAll.count or R.Craftable(info)) end
end

local function BuildHeader(d)
    local body = d.body
    local iconBtn = CreateFrame("Button", nil, body)
    iconBtn:SetSize(ICON, ICON)
    iconBtn:SetPoint("TOPLEFT", Style.PANE_EDGE, -Style.PANE_EDGE)
    d.iconBtn = iconBtn
    d.icon = Widgets.Crop(iconBtn:CreateTexture(nil, "ARTWORK"))
    d.icon:SetAllPoints()
    body.icon = d.icon
    d.made = ns.Font(iconBtn, Style.FONT_HEAD, "OUTLINE")
    d.made:SetPoint("BOTTOMRIGHT", -MADE_INSET, MADE_INSET)
    iconBtn:SetScript("OnClick", OnIconClick)
    iconBtn:SetScript("OnEnter", OnIconEnter)
    iconBtn:SetScript("OnLeave", GameTooltip_Hide)
    d.fav = Widgets.StarButton(body)
    d.fav:SetPoint("LEFT", iconBtn, "RIGHT", STAR_GAP, 0)
    d.fav:SetScript("OnClick", OnFavorite)
    ns.Tooltip(d.fav, TIP_FAVORITE, TIP_FAVORITE_HELP)
    d.name = ns.Font(body, Style.FONT_NAME, nil)
    d.name:SetPoint("LEFT", d.fav, "RIGHT", NAME_GAP, 0)
    d.name:SetPoint("RIGHT", -RIGHT_EDGE, 0)
    d.name:SetJustifyH("LEFT")
    d.search = ns.Button(body, TEXT_SEARCH, SEARCH_W, SEARCH_H, function() P.AH.Search(d.search.itemName) end)
    d.search:SetPoint("RIGHT", body, "TOPRIGHT", -RIGHT_EDGE, -SEARCH_DROP)
    ns.Tooltip(d.search, TEXT_SEARCH, TIP_SEARCH_HELP)
    d.search:Hide()
    d.desc = ns.Font(body, Style.FONT, nil)
    d.desc:SetPoint("TOPLEFT", iconBtn, "BOTTOMLEFT", 0, -DESC_GAP)
    d.desc:SetWidth(Style.PANE_INNER_W)
    d.desc:SetJustifyH("LEFT")
    d.desc:SetSpacing(DESC_SPACING)
end

local function BuildTrack(d)
    d.track = Widgets.CheckBox(d.body)
    d.track:SetPoint("RIGHT", d.reagentsLabel, "LEFT", Style.PANE_INNER_W, 0)
    d.track.text = ns.Font(d.track, Style.FONT, nil)
    d.track.text:SetPoint("RIGHT", d.track, "LEFT", -TRACK_TEXT_GAP, 0)
    d.track.text:SetText(TEXT_TRACK)
    d.track:SetScript("OnClick", OnTrack)
    d.track:HookScript("OnEnter", OnTrackEnter)
    d.track:HookScript("OnLeave", GameTooltip_Hide)
end

local function QtyMore()
    local info = R.SelectedInfo()
    local most = info and P.EnchantSlot.Enchanted(info.recipeID) and 1 or C.MAX_CRAFTS
    win.qty:SetText(tostring(math.min(most, QtyValue() + 1)))
end

local function QtyFewer()
    win.qty:SetText(tostring(math.max(1, QtyValue() - 1)))
end

local function BuildCraftControls(d)
    local create = ns.Button(d, TEXT_CREATE, CREATE_W, Style.BUTTON_H, OnCreate)
    create:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    CancelForm.Cover(create, OnCreate)
    P.CreateKey.Build(create, OnCreate)
    win.create = create
    local qty = Widgets.QtyBox(d)
    win.qty = qty
    local plus = ns.Button(d, "+", Style.STEP_W, Style.BUTTON_H, QtyMore)
    plus:SetPoint("RIGHT", create, "LEFT", -Style.QTY_GAP, 0)
    qty:SetPoint("RIGHT", plus, "LEFT", -Style.STEP_GAP, 0)
    local minus = ns.Button(d, "-", Style.STEP_W, Style.BUTTON_H, QtyFewer)
    minus:SetPoint("RIGHT", qty, "LEFT", -Style.STEP_GAP, 0)
    win.createAll = ns.Button(d, TEXT_CREATE_ALL, CREATE_ALL_W, Style.BUTTON_H, OnCreateAll)
    win.createAll:SetPoint("BOTTOMLEFT", EDGE, EDGE)
    CancelForm.Cover(win.createAll, OnCreateAll)
    win.craftControls = { create, qty, plus, minus, win.createAll }
end

function Detail.Build(frame, mid)
    win = frame
    local d = CreateFrame("Frame", nil, mid)
    d:SetAllPoints()
    win.detail = d
    d.scroll = ns.UI.SlimScroll(d, nil, SCROLL_GAP)
    d.scroll:SetPoint("TOPLEFT")
    d.body = CreateFrame("Frame", nil, d.scroll)
    d.body:SetSize(Style.MID_W, 1)
    d.scroll:SetScrollChild(d.body)
    BuildHeader(d)
    P.EnchantSlot.Build(win, d)
    d.reagentsLabel, d.reagents = P.Reagents.Build(d.body)
    BuildTrack(d)
    d.profit = P.Lines.BuildProfit(d)
    d.profit:SetPoint("BOTTOMLEFT", Style.PANE_EDGE, PROFIT_BOTTOM)
    P.BuyRow.Build(win, d)
    BuildCraftControls(d)
    P.OrderPanel.BuildControls(d)
end

usable:SetScript("OnEvent", OnUsable)
