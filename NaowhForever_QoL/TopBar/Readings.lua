-- Readings.lua: the Top Bar's own data texts: gold across your characters, free bag slots, durability and XP per hour.
local ns = _G.NaowhForever

local GetContainerNumFreeSlots = C_Container.GetContainerNumFreeSlots
local GetContainerNumSlots = C_Container.GetContainerNumSlots
local GetCoinTextureString = C_CurrencyInfo.GetCoinTextureString

local Q = ns.QoLConstants
local WHITE = Q.WHITE_RGB

local COPPER_PER_GOLD = 10000
local PERCENT, PLAIN_BAG, ROUND = Q.PERCENT, Q.PLAIN_BAG, Q.ROUND
local MINUTE, HOUR = Q.SECONDS_PER_MINUTE, Q.SECONDS_PER_HOUR
local THOUSAND, MILLION = Q.THOUSAND, Q.MILLION
local XP_EVERY = 5
local ICON = {
    gold = "Interface\\Icons\\INV_Misc_Coin_01",
    bags = "Interface\\Icons\\INV_Misc_Bag_08",
    durability = "Interface\\Icons\\INV_Hammer_20",
    xp = "Interface\\Icons\\INV_Misc_Book_11",
}
local FORMAT_MILLIONS, FORMAT_THOUSANDS = "%.1fm", "%.1fk"
local NONE = "--"
local TEXT_PERCENT = "%d%%"
local TEXT_OF = ns.L("%d of %d")
local TEXT_TOTAL = ns.L("Total")
local TEXT_FREE = ns.L("Free Slots")
local TEXT_LOWEST = ns.L("Lowest Item")
local TEXT_XP_HOUR = ns.L("%s xp/hr")
local TEXT_GAINED = ns.L("Gained")
local TEXT_SESSION = ns.L("Session")
local TEXT_TO_LEVEL = ns.L("Time to Level")
local TEXT_MINUTES = ns.L("%d min")
local TEXT_HOURS = ns.L("%.1f h")

local characters = {}
local me = {}
local sessionStart, gained, lastXP, lastXPMax = 0, 0, nil, nil

local function Line(tooltip, left, right)
    tooltip:AddDoubleLine(left, right, WHITE.r, WHITE.g, WHITE.b, WHITE.r, WHITE.g, WHITE.b)
end

local function Short(n)
    if n >= MILLION then return FORMAT_MILLIONS:format(n / MILLION) end
    if n >= THOUSAND then return FORMAT_THOUSANDS:format(n / THOUSAND) end
    return tostring(math.floor(n))
end

local function Coins(copper)
    if copper >= COPPER_PER_GOLD then copper = copper - copper % COPPER_PER_GOLD end
    if copper == 0 then return "0" end
    return GetCoinTextureString(copper)
end

local function Characters()
    wipe(characters)
    me.name, me.money = UnitName("player"), GetMoney()
    characters[1] = me
    local list = ns.Characters and ns.Characters.List()
    if not list then return characters end
    local guid, realm, faction = UnitGUID("player"), ns.RealmName(), UnitFactionGroup("player")
    for _, c in ipairs(list) do
        if c.guid ~= guid and c.money and c.realm == realm and c.faction == faction then
            characters[#characters + 1] = c
        end
    end
    return characters
end

local function AllGold()
    local total = 0
    for _, c in ipairs(Characters()) do total = total + c.money end
    return total
end

local function ByMoney(a, b)
    return a.money > b.money
end

local function GoldText()
    return Coins(AllGold())
end

local function GoldLines(tooltip)
    local total = AllGold()
    table.sort(characters, ByMoney)
    for _, c in ipairs(characters) do Line(tooltip, c.name, GetCoinTextureString(c.money)) end
    Line(tooltip, TEXT_TOTAL, GetCoinTextureString(total))
end

local function BagSlots()
    local free, total = 0, 0
    for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
        local count, family = GetContainerNumFreeSlots(bag)
        if family == PLAIN_BAG then
            free = free + count
            total = total + GetContainerNumSlots(bag)
        end
    end
    return free, total
end

local function BagsText()
    return tostring((BagSlots()))
end

local function BagsLines(tooltip)
    Line(tooltip, TEXT_FREE, TEXT_OF:format(BagSlots()))
end

local function Lowest()
    local lowest, slotName
    for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 and (not lowest or cur / max < lowest) then
            lowest, slotName = cur / max, GetInventoryItemLink("player", slot)
        end
    end
    return lowest, slotName
end

local function DurabilityText()
    local lowest = Lowest()
    if not lowest then return NONE end
    return TEXT_PERCENT:format(math.floor(lowest * PERCENT + ROUND))
end

local function DurabilityLines(tooltip)
    local _, link = Lowest()
    if link then Line(tooltip, TEXT_LOWEST, link) end
end

local function MaxLevel()
    return UnitLevel("player") >= GetMaxPlayerLevel()
end

local function TrackXP()
    local xp, max = UnitXP("player"), UnitXPMax("player")
    if lastXP then
        gained = gained + (xp >= lastXP and xp - lastXP or lastXPMax - lastXP + xp)
    end
    lastXP, lastXPMax = xp, max
end

local function Rate()
    return gained / (math.max(GetTime() - sessionStart, MINUTE) / HOUR)
end

local function Duration(seconds)
    if seconds >= HOUR then return TEXT_HOURS:format(seconds / HOUR) end
    return TEXT_MINUTES:format(math.max(1, math.floor(seconds / MINUTE)))
end

local function StartXP()
    sessionStart, gained, lastXP = GetTime(), 0, nil
    TrackXP()
end

local function XPText()
    if MaxLevel() then return NONE end
    TrackXP()
    return TEXT_XP_HOUR:format(Short(Rate()))
end

local function XPLines(tooltip)
    if MaxLevel() then return end
    TrackXP()
    Line(tooltip, TEXT_GAINED, BreakUpLargeNumbers(gained))
    Line(tooltip, TEXT_SESSION, Duration(GetTime() - sessionStart))
    local rate = Rate()
    if rate > 0 then
        Line(tooltip, TEXT_TO_LEVEL, Duration((UnitXPMax("player") - UnitXP("player")) / rate * HOUR))
    end
end

ns.RegisterDataText({ id = "Gold", name = "Gold", icon = ICON.gold, events = { "PLAYER_MONEY" },
    text = GoldText, lines = GoldLines, help = "The gold on your characters on this realm and faction added up." })
ns.RegisterDataText({ id = "Bags", name = "Bag Slots", icon = ICON.bags, events = { "BAG_UPDATE_DELAYED" },
    text = BagsText, lines = BagsLines, help = "How many free slots are left in your bags." })
ns.RegisterDataText({ id = "Durability", name = "Durability", icon = ICON.durability,
    events = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" },
    text = DurabilityText, lines = DurabilityLines, help = "Your most worn item's durability." })
ns.RegisterDataText({ id = "XP", name = "XP per Hour", icon = ICON.xp, events = { "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP" },
    every = XP_EVERY, idle = MaxLevel, start = StartXP, text = XPText, lines = XPLines,
    help = "Experience per hour since you turned it on or logged in." })
