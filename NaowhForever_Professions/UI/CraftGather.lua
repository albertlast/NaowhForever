-- CraftGather.lua: the Crafting Queue's Gather tab, each missing material as a step to take (P.CraftGatherView).
local ns = _G.NaowhForever

local T = ns.THEME
local St = ns.Shared.Style
local Parts = ns.Shared.Parts

local P = ns.Professions
local Gather = P.Gather
local V = P.Vendors
local Style = P.Style
local Widgets = P.Widgets

local ROW_H = 20
local ROW_SHRINK = 2
local ICON_SHRINK = Style.ROW_ICON_SHRINK
local NAME_GAP = Style.ICON_NAME_GAP
local HEAD_X, HEAD_STEP = 4, 18
local SECTION_GAP = 8
local ROW_X = 2
local TOP_Y = -2
local NOTE_GAP = 6
local BUTTON_GAP = 6
local TAKE_W, SHOPPING_W, BUTTON_H = 50, 96, 16
local LABEL_PAD = 8

local TEXT_HEADS = {
    bags = ns.L("In Your Bags"),
    bank = ns.L("In Your Bank"),
    alt = ns.L("On Your Characters"),
    vendor = ns.L("Buy from a Vendor"),
    auction = ns.L("Buy on the Auction House"),
}
local TEXT_BAGS = ns.L("%d x %s, nothing to do")
local TEXT_BANK = ns.L("Take %d x %s from your bank")
local TEXT_ALT = ns.L("%d x %s on %s (%s)")
local TEXT_MAILBOX = ns.L("%d x %s in your mailbox")
local TEXT_VENDOR = ns.L("Buy %d x %s from a vendor")
local TEXT_AUCTION = ns.L("Buy %d x %s on the auction house")
local TEXT_PLACE_BAGS, TEXT_PLACE_BANK, TEXT_PLACE_MAIL = ns.L("bags"), ns.L("bank"), ns.L("mail")
local TEXT_ITEM = ns.L("Item ")
local TEXT_TAKE = ns.L("Take")
local TIP_TAKE = ns.L("Moves the stacks you need from your bank to your bags.")
local TEXT_SHOPPING = ns.L("Shopping List")
local TIP_SHOPPING = ns.L("Opens the Shopping List, which buys these at the auction house.")
local TEXT_SHOPPING_BAGS = ns.L("The Shopping List counts only your bags: take the items above first or it buys more.")
local TIP_WAYPOINT = ns.L("Sets a waypoint to the nearest known vendor for this material.")
local TEXT_EMPTY = ns.L("Queue crafts to see where their materials are.")
local TEXT_DONE = ns.L("Your bags hold every material the queue needs.")
local TEXT_NO_ALTS = ns.L("Turn on Alt Item Counts in Quality of Life to include your other characters.")
local LIST_JOIN = ", "

local View = {}
P.CraftGatherView = View

local content, note, shopping, shoppingNote
local heads, rows = {}, {}
local places = {}

local function Fit(button)
    local need = math.ceil(button.label:GetStringWidth()) + LABEL_PAD * 2
    if need > button:GetWidth() then button:SetWidth(need) end
end

local function OnRowEnter(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
end

local function OnTake(button)
    local step = button:GetParent().step
    if step then Gather.Take(step.itemID, step.count) end
end

local function OnWaypoint(button)
    local step = button:GetParent().step
    if step then V.VendorWaypoint(step.itemID) end
end

local function NewRow(index)
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROW_H - ROW_SHRINK)
    row:EnableMouse(true)
    row.icon = Widgets.Crop(row:CreateTexture(nil, "ARTWORK"))
    row.icon:SetSize(ROW_H - ICON_SHRINK, ROW_H - ICON_SHRINK)
    row.icon:SetPoint("LEFT")
    row.name = ns.Font(row, Style.FONT, nil)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", NAME_GAP, 0)
    row.take = ns.Button(row, TEXT_TAKE, TAKE_W, BUTTON_H, OnTake)
    row.take:SetPoint("RIGHT")
    ns.Tooltip(row.take, TEXT_TAKE, TIP_TAKE)
    row.pin = Parts.IconButton(row, OnWaypoint, St.PIN, 0, TIP_WAYPOINT)
    row.pin:SetPoint("RIGHT")
    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    rows[index] = row
    return row
end

local function Places(step)
    wipe(places)
    if step.bags > 0 then places[#places + 1] = TEXT_PLACE_BAGS end
    if step.bank > 0 then places[#places + 1] = TEXT_PLACE_BANK end
    if step.mail > 0 then places[#places + 1] = TEXT_PLACE_MAIL end
    return table.concat(places, LIST_JOIN)
end

local function Label(step)
    local name = step.name ~= "" and step.name or (TEXT_ITEM .. step.itemID)
    local kind = step.kind
    if kind == "bags" then return TEXT_BAGS:format(step.count, name) end
    if kind == "bank" then return TEXT_BANK:format(step.count, name) end
    if kind == "vendor" then return TEXT_VENDOR:format(step.count, name) end
    if kind == "auction" then return TEXT_AUCTION:format(step.count, name) end
    if step.mine then return TEXT_MAILBOX:format(step.count, name) end
    local who = ns.ClassColoredName and ns.ClassColoredName(step.who, step.class) or step.who
    return TEXT_ALT:format(step.count, name, who, Places(step))
end

local function Fill(row, step, atBank)
    row.step, row.itemID = step, step.itemID
    row.icon:SetTexture(C_Item.GetItemIconByID(step.itemID))
    row.name:SetText(Label(step))
    local color = step.kind == "bags" and T.muted or T.fg
    row.name:SetTextColor(color.r, color.g, color.b)
    local take, pin = step.kind == "bank" and atBank, step.kind == "vendor"
    row.take:SetShown(take)
    if take then Fit(row.take) end
    row.pin:SetShown(pin)
    local right = take and row.take or pin and row.pin
    row.name:SetPoint("RIGHT", right or row, right and "LEFT" or "RIGHT", right and -BUTTON_GAP or 0, 0)
end

local function PlaceHead(kind, y, stocked)
    if y < TOP_Y then y = y - SECTION_GAP end
    local head = heads[kind]
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", HEAD_X, y)
    head:Show()
    if kind == "auction" then
        shopping:ClearAllPoints()
        shopping:SetPoint("TOPRIGHT", -ROW_X, y)
        shopping:Show()
        Fit(shopping)
        if stocked then
            y = y - HEAD_STEP
            shoppingNote:ClearAllPoints()
            shoppingNote:SetPoint("TOPLEFT", HEAD_X, y)
            shoppingNote:SetPoint("TOPRIGHT", -HEAD_X, y)
            shoppingNote:Show()
            return y - shoppingNote:GetStringHeight() - NOTE_GAP
        end
    end
    return y - HEAD_STEP
end

local function NoteText(steps, alts)
    if #steps == 0 then
        return #P.CraftQueue.Ordered() > 0 and TEXT_DONE or TEXT_EMPTY
    end
    local last = steps[#steps].kind
    if last == "bags" then return TEXT_DONE end
    if not alts and (last == "vendor" or last == "auction") then return TEXT_NO_ALTS end
end

function View.Render()
    if not content then return end
    local steps, alts = Gather.Plan()
    for _, head in pairs(heads) do head:Hide() end
    shopping:Hide()
    shoppingNote:Hide()
    local atBank = Gather.AtBank()
    local y, kind, stocked = TOP_Y, nil, false
    for index, step in ipairs(steps) do
        if step.kind ~= kind then
            kind = step.kind
            y = PlaceHead(kind, y, stocked)
        end
        stocked = stocked or kind == "bank" or kind == "alt"
        local row = rows[index] or NewRow(index)
        Fill(row, step, atBank)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ROW_X, y)
        row:SetPoint("TOPRIGHT", -ROW_X, y)
        row:Show()
        y = y - ROW_H
    end
    for index = #steps + 1, #rows do rows[index]:Hide() end
    local text = NoteText(steps, alts)
    note:SetShown(text ~= nil)
    if text then
        note:SetText(text)
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", HEAD_X, y - NOTE_GAP)
        note:SetPoint("TOPRIGHT", -HEAD_X, y - NOTE_GAP)
        y = y - NOTE_GAP - note:GetStringHeight()
    end
    content:SetHeight(math.max(1, -y + SECTION_GAP))
end

function View.Build(scroll, width)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    for key, text in pairs(TEXT_HEADS) do
        heads[key] = ns.Font(content, Style.FONT, nil, Style.GOLD_RGB)
        heads[key]:SetText(text)
    end
    shopping = ns.Button(content, TEXT_SHOPPING, SHOPPING_W, BUTTON_H, ns.OpenShoppingList)
    ns.Tooltip(shopping, TEXT_SHOPPING, TIP_SHOPPING)
    shoppingNote = ns.Font(content, Style.FONT, nil, T.muted)
    shoppingNote:SetJustifyH("LEFT")
    shoppingNote:SetWordWrap(true)
    shoppingNote:SetText(TEXT_SHOPPING_BAGS)
    note = ns.Font(content, Style.FONT, nil, T.muted)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    return content
end

function View.SetWidth(width)
    if content then content:SetWidth(width) end
end
