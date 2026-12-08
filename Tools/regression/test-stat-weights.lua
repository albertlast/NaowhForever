-- Stat Weights: every spec's own defaults (anchored at 1, in range, a caster's spell hit read off
-- Forever's shared hit rating), your changes kept apart from them and through new ones, sharing
-- them as a line, how much stronger an item makes you over what you wear (rings against the
-- weaker one, a two-hander against both hands), the tooltip line (installed only once the
-- module is on), and its window.
local Load = dofile("Tools/regression/load_files.lua")
local TocFiles = dofile("Tools/regression/toc_files.lua")

local checks = 0
local function check(label, value) assert(value, label); checks = checks + 1 end
local NOTHING = function() end

-- Items by ID: where they go and their stats.
local ITEMS = {
    [1] = { "INVTYPE_HAND", { ITEM_MOD_AGILITY_SHORT = 10 } },
    [2] = { "INVTYPE_HAND", { ITEM_MOD_ATTACK_POWER_SHORT = 10 } },
    [3] = { "INVTYPE_FINGER", { ITEM_MOD_AGILITY_SHORT = 5 } },
    [4] = { "INVTYPE_FINGER", { ITEM_MOD_AGILITY_SHORT = 8 } },
    [5] = { "INVTYPE_FINGER", { ITEM_MOD_AGILITY_SHORT = 2 } },
    [6] = { "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 } },
    [7] = { "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 } },
    [8] = { "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 15 } },
    [9] = { "INVTYPE_HAND", { ITEM_MOD_STAMINA_SHORT = 1 } },
    [10] = { "INVTYPE_HAND", { ITEM_MOD_MANA_REGENERATION_SHORT = 5 } },
    [11] = { "INVTYPE_HOLDABLE", { ITEM_MOD_AGILITY_SHORT = 5 } },
    [12] = { "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 39 } },
    [13] = { "INVTYPE_HOLDABLE", { ITEM_MOD_AGILITY_SHORT = 100 } },
    [14] = { "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30 } },
    [15] = { "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 28 } },
    [16] = { "INVTYPE_HOLDABLE", { ITEM_MOD_AGILITY_SHORT = 100 } },
    [17] = { "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 } },
    [30] = { "INVTYPE_HAND", { ITEM_MOD_HIT_RATING_SHORT = 30 } },
    [31] = { "INVTYPE_HAND", { ITEM_MOD_HIT_RATING_SHORT = 10 } },
    [32] = { "INVTYPE_WAIST", { ITEM_MOD_HIT_RATING_SHORT = 40 } },
    [33] = { "INVTYPE_WAIST", {} },
    [34] = { "INVTYPE_2HWEAPON", { ITEM_MOD_HIT_RATING_SHORT = 10 } },
    [35] = { "INVTYPE_2HWEAPON", {} },
    [36] = { "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_HIT_RATING_SHORT = 30 } },
    [37] = { "INVTYPE_HOLDABLE", { ITEM_MOD_HIT_RATING_SHORT = 30, ITEM_MOD_AGILITY_SHORT = 10 } },
    [38] = { "INVTYPE_HOLDABLE", { ITEM_MOD_HIT_RATING_SHORT = 50 } },
}

-- A secret number: any arithmetic or comparison on it fails, as in the game.
local SECRET = {}

local function Fixture(class)
    local state = { worn = {}, bags = {}, scans = 0, account = {}, printed = {}, postCalls = {}, watchers = {} }
    local ns = { GamepadStandDown = function() return false end, L = dofile("Tools/regression/locale_stub.lua").L, Upper = string.upper, Lower = string.lower, Shared = {}, QoLSettings = {} }
    local db, listeners = {}, {}
    ns.UI = {
        ModuleSettings = function(_, defaults)
            return {
                Get = function(k) if db[k] == nil then return defaults[k] end return db[k] end,
                Set = function(k, v)
                    db[k] = v
                    for i = 1, #listeners do listeners[i](k, v) end
                end,
                OnChange = function(fn) listeners[#listeners + 1] = fn end,
                Toggle = function(k, text) return { type = "toggle", key = k, text = text } end,
            }
        end,
        RefreshPage = NOTHING,
        STATUS = { untested = "" },
    }
    ns.AccountSettings = function() return state.account end
    ns.CharKey = function() return state.char or "Neo-Realm" end
    ns.Color = function(_, text) return text end
    ns.Print = function(text) state.printed[#state.printed + 1] = text end
    ns.Apply = NOTHING
    function ns.OnApply(fn) local was = ns.Apply ns.Apply = function(...) was(...) fn(...) end end
    local env = setmetatable({
        _G = { NaowhForever = ns },
        UnitClass = function() return class, class end,
        UnitLevel = function() return 60 end,
        -- While state.secret, your stats come back secret, as the game hands them out then.
        UnitStat = function() if state.secret then return SECRET, SECRET end return 50, 50 end,
        UnitAttackSpeed = function()
            if state.secret then return SECRET, SECRET end
            return state.speed or 2, state.offSpeed
        end,
        C_Secrets = { ShouldUnitStatsBeSecret = function() return state.secret == true end },
        -- Hit from talents and race, as the character sheet adds it to your gear's.
        GetHitModifier = function() return state.talentHit or 0 end,
        GetRangedHitModifier = function() return state.talentHit or 0 end,
        GetSpellHitModifier = function() return state.talentSpellHit or 0 end,
        -- Hit rating's percent as the character sheet reads it: your gear's, plus state.setHit
        -- (a set bonus or enchant no item's stats carry).
        CR_HIT_MELEE = "melee", CR_HIT_RANGED = "ranged", CR_HIT_SPELL = "spell",
        GetCombatRatingBonus = function(rating)
            local hit = state.setHit or 0
            for _, id in pairs(state.worn) do
                local stats = ITEMS[id] and ITEMS[id][2] or {}
                hit = hit + (stats.ITEM_MOD_HIT_RATING_SHORT or 0) / 10
                if rating == "spell" then hit = hit + (stats.ITEM_MOD_HIT_SPELL_RATING_SHORT or 0) / 10 end
            end
            return hit
        end,
        -- A frame that keeps its events and its handler, for the talent watcher.
        CreateFrame = function()
            local f = { events = {} }
            function f.RegisterEvent(self, event) self.events[event] = true end
            function f.RegisterUnitEvent(self, event) self.events[event] = true end
            function f.UnregisterAllEvents(self) self.events = {} end
            function f.UnregisterEvent(self, event) self.events[event] = nil end
            function f.SetScript(self, _, fn) self.onEvent = fn end
            state.watchers[#state.watchers + 1] = f
            return f
        end,
        -- Forever's talents: one trait tree, its three groups the classic trees, points spent
        -- in each (state.spent, by tree).
        C_ClassTalents = { GetActiveConfigID = function() return state.spent and 7 end },
        C_Traits = {
            GetConfigInfo = function() return { treeIDs = { 70 } } end,
            GetGroupDisplayInfoByTreeID = function()
                return { { groupID = 101 }, { groupID = 102 }, { groupID = 103 } }
            end,
            GetGroupCurrencyInfo = function()
                local infos = {}
                for i, spent in ipairs(state.spent) do
                    infos[i] = { traitNodeGroupID = 100 + i, currencyInfos = { { spent = spent } } }
                end
                return infos
            end,
        },
        issecretvalue = function() return false end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        CreateAtlasMarkup = function() return "^" end,
        ITEM_QUALITY_COLORS = { [3] = { hex = "|cff0070dd" } },
        Enum = { TooltipDataType = { Item = 0 } },
        TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) state.postCalls[#state.postCalls + 1] = fn end },
        hooksecurefunc = function(t, key, fn)
            local original = t[key]
            t[key] = function(...) original(...); fn(...) end
        end,
        GetInventoryItemLink = function(_, slot) return state.worn[slot] and "item:" .. state.worn[slot] end,
        GetInventoryItemID = function(_, slot) return state.worn[slot] end,
        -- Your bags: state.bags, all in the backpack. state.scans counts each read of it.
        NUM_BAG_SLOTS = 4,
        CanDualWield = function() return state.dualWield == true end,
        C_Container = {
            GetContainerNumSlots = function(bag)
                if bag ~= 0 then return 0 end
                state.scans = state.scans + 1
                return #state.bags
            end,
            GetContainerItemID = function(_, slot) return state.bags[slot] end,
            GetContainerItemLink = function(_, slot) return "item:" .. state.bags[slot] end,
        },
        C_Item = {
            -- Every item armour (class 4, subclass 2); none needs a level.
            GetItemInfoInstant = function(id)
                id = tonumber(id) or tonumber(id:match("item:(%d+)"))
                return id, "", "", ITEMS[id] and ITEMS[id][1], 0, 4, 2
            end,
            GetItemInfo = function() return "name", "link", 3, 10, 0 end,
            GetItemStats = function(link)
                local item = ITEMS[tonumber(link:match("item:(%d+)"))]
                return item and item[2]
            end,
            IsItemDataCachedByID = function(id)
                id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))
                return not (state.uncached and state.uncached[id])
            end,
            GetItemNameByID = function(id) return "Item " .. id end,
            GetItemIconByID = function() return 134400 end,
            GetItemQualityByID = function() return 3 end,
            GetItemCount = function() return 0 end,
        },
    }, { __index = _G })
    local files = { "Core/Features.lua", "Shared/Shared.lua", "Shared/Data/Replaced.lua", "Shared/Data/Forever.lua", "Shared/Style.lua", "Shared/Game/Items.lua", "Shared/Game/Gear.lua",
        "Shared/UI/Parts.lua", "Shared/UI/Menus.lua", "Shared/UI/Marks.lua", "Shared/UI/Text.lua", "Shared/UI/Hud.lua", "Shared/UI/Timer.lua", "Shared/UI/Share.lua", "Shared/UI/Panels.lua" }
    for _, path in ipairs(TocFiles("^NaowhForever_BiS/StatWeights/.*%.lua$")) do files[#files + 1] = path end
    Load(files, env)
    ns.Shared.Decode = dofile("Tools/regression/load_decode.lua")(env)
    return ns, state, env
end

-------------------------------------------------------------------------------
--  The defaults
-------------------------------------------------------------------------------
do
    local ns = Fixture("ROGUE")
    local SW = ns.StatWeights
    local known = {}
    for _, stat in ipairs(SW.STATS) do known[stat[1]] = true end
    local classes = {}
    for _, spec in ipairs(ns.StatWeightDefaults) do
        classes[spec.class] = (classes[spec.class] or 0) + 1
        check("a spec has a name and weights: " .. spec.key, type(spec.name) == "string" and next(spec.weights))
        for stat in pairs(spec.weights) do check("its weights are stats the editor shows: " .. stat, known[stat]) end
    end
    for _, class in ipairs({ "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }) do
        check("every class has its specs: " .. class, (classes[class] or 0) >= 3)
    end
    -- Every spec the BiS List ranks has weights.
    local bis = { L = dofile("Tools/regression/locale_stub.lua").L, Upper = string.upper, Lower = string.lower, QoLSettings = {} }
    Load({ "NaowhForever_BiSData/BiS.lua" }, setmetatable({ _G = { NaowhForever = bis } }, { __index = _G }))
    for _, spec in ipairs(bis.BiSData.specs) do
        check("the BiS List's spec has weights: " .. spec.key, SW.Spec(spec.key) ~= nil)
    end
    check("a rogue's specs are a rogue's", #SW.ClassSpecs() == 3 and SW.ClassSpecs()[1].class == "ROGUE")
    check("with no talents nor pick, the first is yours", SW.ActiveSpec() == "assassination-rogue")
    SW.PickSpec("combat-rogue")
    check("the one picked on the page is", SW.ActiveSpec() == "combat-rogue")
    SW.PickSpec("fire-mage")
    check("never another class's", SW.ActiveSpec() == "assassination-rogue")
end

-------------------------------------------------------------------------------
--  Each spec's own weights: all 28, measured in their anchor, within the editor's ranges, and
--  the specs that play differently weighed differently
-------------------------------------------------------------------------------
do
    local ns = Fixture("MAGE")
    local SW = ns.StatWeights
    -- Every spec, by its anchor: a fighter's main stat, a caster's spell damage, a healer's
    -- healing, a tank's Stamina.
    local ANCHOR = {
        ["balance-druid"] = "spell", ["feral-dps-druid"] = "agi", ["feral-tank-druid"] = "sta",
        ["restoration-druid"] = "heal", ["beast-mastery-hunter"] = "agi", ["marksmanship-hunter"] = "agi",
        ["survival-hunter"] = "agi", ["arcane-mage"] = "spell", ["fire-mage"] = "spell", ["frost-mage"] = "spell",
        ["holy-paladin"] = "heal", ["protection-paladin"] = "sta", ["retribution-paladin"] = "str",
        ["discipline-priest"] = "heal", ["holy-priest"] = "heal", ["shadow-priest"] = "spell",
        ["assassination-rogue"] = "agi", ["combat-rogue"] = "agi", ["subtlety-rogue"] = "agi",
        ["elemental-shaman"] = "spell", ["enhancement-shaman"] = "str", ["restoration-shaman"] = "heal",
        ["affliction-warlock"] = "spell", ["demonology-warlock"] = "spell", ["destruction-warlock"] = "spell",
        ["arms-warrior"] = "str", ["fury-warrior"] = "str", ["protection-warrior"] = "sta",
    }
    local CASTERS = { "balance-druid", "arcane-mage", "fire-mage", "frost-mage", "shadow-priest",
        "elemental-shaman", "affliction-warlock", "demonology-warlock", "destruction-warlock" }
    local range = {}
    for _, stat in ipairs(SW.STATS) do range[stat[1]] = stat end
    local count = 0
    for _, spec in ipairs(ns.StatWeightDefaults) do
        count = count + 1
        local anchor = ANCHOR[spec.key]
        check("a spec we know: " .. spec.key, anchor ~= nil)
        check("its anchor is 1: " .. spec.key, spec.weights[anchor] == 1)
        for stat, worth in pairs(spec.weights) do
            check("no negative weight: " .. spec.key .. " " .. stat, worth >= 0)
            check("within the editor's range: " .. spec.key .. " " .. stat,
                worth >= range[stat][3] and worth <= range[stat][4])
        end
        -- Warriors never value Agility over Strength; MythicSim measures a Paladin's Agility (its crit) above it.
        if spec.class == "WARRIOR" and (spec.weights.str or 0) > 0 then
            check("plate: Strength over Agility: " .. spec.key, spec.weights.str > (spec.weights.agi or 0))
        end
    end
    check("28 specs: three a class, and a druid's Feral Tank", count == 28 and SW.Spec("feral-tank-druid") ~= nil)
    -- A druid picks between all four, the bear by hand.
    local druid = Fixture("DRUID").StatWeights.ClassSpecs()
    check("a druid has four, Feral Tank one of them", #druid == 4 and druid[3].key == "feral-tank-druid")
    -- A caster's hit: Forever's items carry one hit rating for weapons and spells alike (10 a 1%).
    for _, key in ipairs(CASTERS) do
        local weights = SW.For(key)
        check("a caster weighs spell hit: " .. key, (weights.shit or 0) > 0 and (weights.hit or 0) == 0)
        check("and reads it off a hit item: " .. key,
            math.abs(SW.Worth({ ITEM_MOD_HIT_RATING_SHORT = 10 }, weights) - weights.shit) < 1e-9)
        check("and its crit off a crit item: " .. key, (weights.scrit or 0) > 0
            and math.abs(SW.Worth({ ITEM_MOD_CRIT_RATING_SHORT = 14 }, weights) - weights.scrit) < 1e-9)
    end
    -- A fighter's hit and crit off the same ratings; a percent from its rating.
    local fury = SW.For("fury-warrior")
    check("a fighter's hit item: its hit", math.abs(SW.Worth({ ITEM_MOD_HIT_RATING_SHORT = 20 }, fury)
        - 2 * fury.hit) < 1e-9)
    check("a rating in percents", SW.KeyAmount("ITEM_MOD_CRIT_RATING_SHORT", 28) == 2
        and SW.KeyAmount("ITEM_MOD_DODGE_RATING_SHORT", 12) == 1 and SW.KeyAmount("ITEM_MOD_BLOCK_RATING_SHORT", 5) == 1
        and SW.KeyAmount("ITEM_MOD_AGILITY_SHORT", 7) == 7)
    check("KeyWorth reads the rating too", math.abs(SW.KeyWorth("ITEM_MOD_HIT_RATING_SHORT", 10, fury) - fury.hit) < 1e-9)
    -- One school's damage is a stat of its own: Umbral Crystal against Skullspell Orb for a Demonology warlock.
    local demo = { sta = 0.1, int = 0.158, shadow = 0.82 }
    local crystal = SW.Worth({ ITEM_MOD_STAMINA_SHORT = 5, ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 17 }, demo)
    check("shadow damage is worth its weight", math.abs(crystal - 14.44) < 1e-9
        and crystal > SW.Worth({ ITEM_MOD_INTELLECT_SHORT = 12 }, demo))
    check("and KeyWorth reads it", math.abs(SW.KeyWorth("ITEM_MOD_FIRE_DAMAGE_DONE_SHORT", 10, { fire = 0.5 }) - 5) < 1e-9)
    -- Specs that play differently are weighed differently.
    local function Differ(a, b)
        local x, y = SW.Spec(a).weights, SW.Spec(b).weights
        for stat in pairs(range) do
            if (x[stat] or 0) ~= (y[stat] or 0) then return true end
        end
        return false
    end
    for _, pair in ipairs({ { "assassination-rogue", "combat-rogue" }, { "combat-rogue", "subtlety-rogue" },
        { "assassination-rogue", "subtlety-rogue" }, { "arms-warrior", "fury-warrior" },
        { "beast-mastery-hunter", "marksmanship-hunter" }, { "marksmanship-hunter", "survival-hunter" },
        { "discipline-priest", "holy-priest" }, { "affliction-warlock", "demonology-warlock" } }) do
        check("its own weights: " .. pair[1] .. " and " .. pair[2], Differ(pair[1], pair[2]))
    end
    check("Fury's hit over Arms' (two weapons miss more)", fury.hit > SW.For("arms-warrior").hit)
    for _, key in ipairs({ "beast-mastery-hunter", "marksmanship-hunter", "survival-hunter" }) do
        check("a hunter's ranged power over melee: " .. key, SW.For(key).rap > SW.For(key).ap)
    end
    check("a simulator's spell hit is spell hit", SW.Import('( Pawn: v1: "x": Class=Mage, SpellHitRating=12.5, '
        .. 'SpellDamage=1 )', "frost-mage") and SW.For("frost-mage").shit == 12.5 and (SW.For("frost-mage").hit or 0) == 0)
    SW.Reset("frost-mage")
    check("a fire mage weighs no frost", (SW.For("fire-mage").frost or 0) == 0
        and (SW.For("frost-mage").fire or 0) == 0 and (SW.For("shadow-priest").holy or 0) == 0)
end

-------------------------------------------------------------------------------
--  A pasted export cannot save a weight that breaks the saved data, or print escape codes
-------------------------------------------------------------------------------
do
    local ns = Fixture("MAGE")
    local SW = ns.StatWeights
    local before = SW.For("fire-mage").int
    local ok = SW.Import('( Pawn: v1: "x": Class=Mage, Intellect=1e999, Spirit=5000 )', "fire-mage")
    check("an infinite or huge weight is not read", not ok and SW.For("fire-mage").int == before)
    local message
    ok, message = SW.Import('( Pawn: v1: "|cffe6cc80Naowh|r|n|Hurl:x|h": Class=Mage, Intellect=2 )', "fire-mage")
    check("the export's name prints as plain text", ok and not message:find("|", 1, true))
    ok, message = SW.Import('( Pawn: v1: "x": Class=|TBadge:0|tRogue, Agility=2 )', "fire-mage")
    check("so does a class it names", not ok and not message:find("|", 1, true))
    SW.Reset("fire-mage")
end

-------------------------------------------------------------------------------
--  New defaults keep your changes: only what you changed is yours, the rest follows ours
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("MAGE")
    local SW = ns.StatWeights
    local key = "fire-mage"
    -- Saved before these defaults: a Spirit of your own, and a Fire Damage at what is now ours.
    state.account.statWeights = { [key] = { spi = 0.75, fire = SW.Default(key, "fire") } }
    local weights = SW.For(key)
    check("your own weight stays", weights.spi == 0.75 and SW.Changed(key, "spi"))
    check("one the new default caught up with stays yours", weights.fire == SW.Default(key, "fire")
        and SW.Changed(key, "fire"))
    check("what you never changed is the new default", weights.int == SW.Default(key, "int")
        and weights.shit == SW.Default(key, "shit") and not SW.Changed(key, "int"))
    check("another spec untouched", SW.For("frost-mage").spi == SW.Default("frost-mage", "spi")
        and state.account.statWeights["frost-mage"] == nil)
end

-------------------------------------------------------------------------------
--  Automatic: your talents say your spec
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("ROGUE")
    local SW = ns.StatWeights
    state.spent = { 3, 8, 0 }
    check("the tree with the most points is your spec", SW.ActiveSpec() == "combat-rogue")
    state.spent = { 0, 2, 9 }
    check("read once until your talents change", SW.ActiveSpec() == "combat-rogue")
    local watcher = state.watchers[1]
    check("watching the game's talent change", watcher and watcher.events.TRAIT_CONFIG_UPDATED)
    check("and a dual spec switch", watcher.events.ACTIVE_TALENT_GROUP_CHANGED)
    check("and the active talent config changing", watcher.events.ACTIVE_COMBAT_CONFIG_CHANGED)
    local told = 0
    SW.OnChange(function() told = told + 1 end)
    watcher.onEvent()
    check("then read again", SW.ActiveSpec() == "subtlety-rogue")
    check("and everything weighed by spec is told", told == 1)
    watcher.onEvent()
    check("the same spec again tells no one", told == 1)
    SW.PickSpec("assassination-rogue")
    check("a spec picked by hand wins", SW.ActiveSpec() == "assassination-rogue")
    SW.PickSpec(nil)
    state.spent = { 0, 0, 0 }
    watcher.onEvent()
    check("no points yet: the first", SW.ActiveSpec() == "assassination-rogue")
end

-------------------------------------------------------------------------------
--  Your spec is picked per character
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("DRUID")
    local SW = ns.StatWeights
    ns.StatWeightSettings.Set("spec", "feral-tank-druid")
    check("a pick from before is kept", SW.ActiveSpec() == "feral-tank-druid")
    SW.PickSpec(nil)
    check("and Automatic can replace it", SW.PickedSpec() == nil and SW.ActiveSpec() == "balance-druid")
    SW.PickSpec("feral-tank-druid")
    state.char = "Bear-Realm"
    SW.PickSpec("restoration-druid")
    check("another character's pick is its own", SW.ActiveSpec() == "restoration-druid")
    state.char = nil
    check("and leaves yours alone", SW.ActiveSpec() == "feral-tank-druid")
    local told = 0
    SW.OnChange(function() told = told + 1 end)
    SW.PickSpec("balance-druid")
    check("a pick redraws what uses the weights", told == 1)
end

-------------------------------------------------------------------------------
--  Automatic upgrades: the spec your talents picked, not one you chose on the page. A piece
--  that spec wants is an upgrade; one only another spec would take is not.
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("WARRIOR")
    local SW = ns.StatWeights
    -- Weigh the stats. Whether a warrior can wear the piece is its own check.
    ns.ClassCanWear = nil
    -- No spec on the page. Gloves in the bag against the pair equipped.
    ITEMS[20] = { "INVTYPE_HAND", { ITEM_MOD_STRENGTH_SHORT = 10 } }
    ITEMS[21] = { "INVTYPE_HAND", { ITEM_MOD_STAMINA_SHORT = 40 } }
    local function Gain(id, worn)
        state.worn = { [10] = worn }
        local weights = SW.For(SW.ActiveSpec())
        return SW.BestGain(id, "item:" .. id, weights, SW.Power(weights))
    end
    state.spent = { 0, 0, 0 }
    check("no points yet: Arms, the first", SW.ActiveSpec() == "arms-warrior")
    check("automatic, no points: Strength over Stamina is an upgrade", Gain(20, 21) ~= nil)
    check("and Stamina over Strength is not, Arms barely weighs it", Gain(21, 20) == nil)
    state.spent = { 0, 0, 5 }
    state.watchers[1].onEvent()
    check("points in Protection: automatic is Protection", SW.ActiveSpec() == "protection-warrior")
    check("automatic: Stamina over Strength is an upgrade", Gain(21, 20) ~= nil)
    check("and Strength over that Stamina is not", Gain(20, 21) == nil)
    ns.StatWeightSettings.Set("enabled", true)
    local function Line(id)
        local tip = { lines = {} }
        function tip.AddLine(self, text) self.lines[#self.lines + 1] = text end
        function tip.IsForbidden() return false end
        function tip.GetItem() return "x", "item:" .. id end
        state.postCalls[1](tip, { id = id })
        return tip.lines[1]
    end
    state.worn = { [10] = 20 }
    local line = Line(21)
    check("the tooltip names that spec and the upgrade", line and line:find("Protection", 1, true)
        and line:find("upgrade", 1, true))
    state.worn = { [10] = 21 }
    check("the tooltip stays quiet on what is not", Line(20) == nil)
    ITEMS[20], ITEMS[21] = nil, nil
end

-------------------------------------------------------------------------------
--  Your changes
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("ROGUE")
    local SW = ns.StatWeights
    local key = "combat-rogue"
    local heard = 0
    SW.OnChange(function() heard = heard + 1 end)
    check("the defaults to start", SW.For(key).agi == 1 and not SW.Changed(key, "agi"))
    SW.Set(key, "agi", 1.5)
    check("a change counts", SW.For(key).agi == 1.5 and SW.Changed(key, "agi") and heard == 1)
    check("and is kept for the account, only it", state.account.statWeights[key].agi == 1.5
        and next(state.account.statWeights[key], "agi") == nil)
    SW.Set(key, "agi", 1)
    check("back to the default, nothing is kept", state.account.statWeights[key] == nil and SW.For(key).agi == 1)
    SW.Set(key, "fire", 2)
    SW.Set(key, "nonsense", 2)
    check("a stat it has none of can be given one; one that is no stat cannot",
        SW.For(key).fire == 2 and SW.For(key).nonsense == nil)
    SW.Reset(key)
    check("Reset puts the defaults back", SW.For(key).fire == nil and state.account.statWeights[key] == nil)

    -- Sharing a spec's weights as a line.
    check("with no changes, the line is the spec alone", SW.Export(key) == "NFSW1:combat-rogue:")
    SW.Set(key, "agi", 1.25)
    SW.Set(key, "spi", 0.5)
    local line = SW.Export(key)
    check("Export writes only your changes", line == "NFSW1:combat-rogue:agi=1.25,spi=0.5")
    SW.Reset(key)
    SW.Set(key, "fire", 3)
    local ok = SW.Import(line, "arcane-mage")
    check("Import puts Naowh's back, then the line's changes on top", ok and SW.For(key).agi == 1.25
        and SW.For(key).spi == 0.5 and SW.For(key).str == SW.Default(key, "str") and SW.For(key).fire == nil)
    -- A simulator's export: its stats for the spec on the page, the rest to 0.
    ok = SW.Import('( Pawn: v1: "Combat WoWSims Weights": Class=Rogue,Agility=2.100,Ap=1.000,'
        .. 'HitRating=13.200,MeleeDps=3.000,RangedDps=9.000,SpellPen=1.000 )', key)
    local weights = SW.For(key)
    check("a WoWSims export: its stats", ok and weights.agi == 2.1 and weights.ap == 1 and weights.hit == 13.2
        and weights.dps == 3)
    check("what it does not name goes to 0, what we have no stat for is left out", weights.str == 0
        and weights.crit == 0 and weights.sta == 0)
    check("another class's export is refused", not SW.Import('( Pawn: v1: "x": Class=Mage, Intellect=1 )', key))
    check("one with no stat we read is refused", not SW.Import('( Pawn: v1: "x": SpellPen=1 )', key))
    check("a line that is not ours is refused", not SW.Import("hello") and not SW.Import("NFSW1:nobody:agi=1")
        and not SW.Import("NFSW1:combat-rogue:agi=x"))
end

-------------------------------------------------------------------------------
--  How much stronger an item makes you
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("ROGUE")
    local SW = ns.StatWeights
    local weights = SW.For("combat-rogue")
    state.worn = { [10] = 2, [11] = 4, [12] = 5, [16] = 7, [17] = 8 }
    -- Your five stats at 50 each; then the 10 Attack Power on your gloves and your weapons'
    -- damage per second (20 and 15, the off hand's half).
    local w = weights
    local power = SW.Power(weights)
    check("your stats' worth: yours, then what you wear adds", math.abs(power - (50 * (w.str + w.agi + w.sta)
        + 10 * w.ap + 20 * w.dps + 7.5 * w.dps)) < 1e-6)
    local gloves = SW.Gain(1, 10, weights, power)
    check("10 Agility over 10 Attack Power", math.abs(gloves - 100 * 10 * (w.agi - w.ap) / power) < 1e-6)
    check("a ring over the weaker one you wear", SW.Gain(3, 12, weights, power) > 0 and SW.Gain(3, 11, weights, power) < 0)
    local twoHand = SW.Gain(6, 16, weights, power, 17)
    check("a two-hander against both hands", math.abs(twoHand - 100 * (40 - 20 - 7.5) * w.dps / power) < 1e-6)
    local notified = 0
    SW.OnChange(function() notified = notified + 1 end)
    ns.StatWeightSettings.Set("itemPercent", true)
    check("Percent of Item Replaced tells every upgrade list", notified == 1)
    check("Percent of Item Replaced: over the gloves you wear",
        math.abs(SW.Gain(1, 10, weights, power) - 100 * (10 * w.agi - 10 * w.ap) / (10 * w.ap)) < 1e-6)
    check("and a two-hander over both hands", math.abs(SW.Gain(6, 16, weights, power, 17)
        - 100 * (40 - 20 - 7.5) / (20 + 7.5)) < 1e-6)
    check("over nothing worn: your whole character", math.abs(SW.Gain(9, 1, weights, power)
        - 100 * w.sta / power) < 1e-6)
    local worn = state.worn
    state.worn, state.dualWield = { [16] = 7 }, true
    power = SW.Power(weights)
    check("the slot it gains most in, not the bigger percent of a smaller base",
        math.abs(SW.BestGain(14, "item:14", weights, power) - 100 * 15 * w.dps / power) < 1e-6)
    state.worn, state.dualWield = worn, nil
    power = SW.Power(weights)
    ns.StatWeightSettings.Set("itemPercent", false)
    state.worn[17] = nil
    check("an off-hand item beside a one-hander adds its worth", SW.BestGain(11, "item:11", weights, power) ~= nil)
    check("no two-hander held: your bags are not read", state.scans == 0)
    check("no dual wield: a weaker one-hander is no upgrade for the empty off hand",
        SW.BestGain(8, "item:8", weights, power) == nil)
    check("nor for a BiS list's off hand", SW.Gain(8, 17, weights, power) == nil)
    state.dualWield = true
    check("with dual wield it is", SW.BestGain(8, "item:8", weights, power) ~= nil)
    check("and so is the BiS list's", SW.Gain(8, 17, weights, power) > 0)
    state.dualWield = nil
    state.worn[16] = 6
    check("but costs you the two-hander you hold", SW.BestGain(11, "item:11", weights, power) == nil)
    state.worn[16], state.uncached = 17, { [17] = true }
    check("and is no upgrade while the two-hander's stats are not in yet", SW.BestGain(11, "item:11", weights, power) == nil)
    state.worn[16], state.uncached = 6, nil
    -- A one-hander and an off-hand item in your bags, against the two-hander: each with the other.
    local function Fire(event)
        for _, watcher in ipairs(state.watchers) do
            if watcher.events[event] then watcher.onEvent(watcher, event) end
        end
    end
    local function BagsChanged() Fire("BAG_UPDATE") end
    state.bags = { 11, 12, 13 }
    BagsChanged()
    power = SW.Power(weights)
    local scans = state.scans
    local pair = 100 * ((39 - 40) * w.dps + 100 * w.agi) / power
    local gain, partner = SW.BestGain(12, "item:12", weights, power)
    check("a one-hander with the best off-hand item in your bags", math.abs(gain - pair) < 1e-6 and partner == "item:13")
    gain, partner = SW.BestGain(13, "item:13", weights, power)
    check("and that item with the one-hander", math.abs(gain - pair) < 1e-6 and partner == "item:12")
    check("your bags are read once for all of it", state.scans == scans + 1)
    check("your worth while secret outlives a bag change", (function()
        BagsChanged()
        state.secret = true
        local kept = SW.Power(weights) == power
        state.secret = false
        return kept
    end)())
    state.bags = { 13, 14 }
    partner = select(2, SW.BestGain(13, "item:13", weights, power))
    check("after your bags change, the best that is left", partner == "item:14" and state.scans == scans + 2)
    -- An item in your bags whose data is not in yet: your bags are read again when it comes.
    state.bags, state.uncached = { 12, 16 }, { [16] = true }
    BagsChanged()
    check("a partner the game has no data for yet is none", SW.BestGain(12, "item:12", weights, power) == nil)
    state.uncached = nil
    Fire("GET_ITEM_INFO_RECEIVED")
    check("once its data is in, it pairs", select(2, SW.BestGain(12, "item:12", weights, power)) == "item:16")
    Fire("GET_ITEM_INFO_RECEIVED")
    check("and item data is no longer listened for", state.scans == scans + 4)
    -- Two one-handers pair only for a class that can hold a weapon in each hand.
    state.bags = { 14, 15 }
    BagsChanged()
    check("no dual wield: two weapons are no pair", SW.BestGain(14, "item:14", weights, power) == nil)
    state.dualWield = true
    gain, partner = SW.BestGain(14, "item:14", weights, power)
    check("dual wield: the better in the main hand, the other at half", partner == "item:15"
        and math.abs(gain - 100 * (30 + 14 - 40) * w.dps / power) < 1e-6)
    state.bags, state.dualWield = {}, nil
    BagsChanged()
    -- The Market's last look at your bank is searched for a partner too, and the line says so.
    local seen = 1
    local bank = { [13] = 1 }
    ns.Market = { Bank = { Items = function() return bank, {}, seen end } }
    local inBank
    gain, partner, inBank = SW.BestGain(12, "item:12", weights, power)
    check("a partner in your bank pairs", math.abs(gain - pair) < 1e-6 and partner == 13 and inBank == true)
    state.bags = { 13 }
    BagsChanged()
    partner, inBank = select(2, SW.BestGain(12, "item:12", weights, power))
    check("the same item in your bags is named there", partner == "item:13" and inBank == nil)
    state.bags = {}
    BagsChanged()
    check("an off-hand item finds no partner in a bank of off-hand items", SW.BestGain(13, "item:13", weights, power) == nil)
    bank = { [12] = 1 }
    check("the bank is not read again until the Market looks again", SW.BestGain(13, "item:13", weights, power) == nil)
    seen = 2
    check("then it is", select(2, SW.BestGain(13, "item:13", weights, power)) == 12)
    ns.Market = nil
    check("without the Market, only your bags", SW.BestGain(13, "item:13", weights, power) == nil)
    state.worn[16], state.worn[17] = 7, 8
    state.speed, state.offSpeed = 2, 1.5
    check("an enchant's point of weapon damage: a point of dps over the weapon's speed",
        SW.SwingDamage(weights, 16) == w.dps / 2 and SW.SwingDamage(weights, 17) == w.dps * 0.5 / 1.5)
    state.worn[10] = nil
    check("over nothing worn, its whole worth", math.abs(SW.Gain(1, 10, weights, SW.Power(weights)) - 100 * 10 / SW.Power(weights)) < 1e-6)
    -- Stats the game keeps secret (reported on Forever, every item hovered): no error, and gains
    -- against your stats as last read.
    local before = SW.Power(weights)
    state.secret = true
    check("secret stats: the worth last read", SW.Power(weights) == before)
    check("secret stats: gains go on", math.abs(SW.Gain(1, 10, weights, SW.Power(weights)) - 100 * 10 / before) < 1e-6)
    check("secret stats: a swing at the speed last read", SW.SwingDamage(weights, 16) == w.dps / 2)
    check("secret stats, weights never read: no worth", SW.Power({ agi = 1 }) == nil)
    -- Your gear changes while they are secret: the worth last read no longer holds.
    for _, watcher in ipairs(state.watchers) do
        if watcher.events.PLAYER_EQUIPMENT_CHANGED then watcher.onEvent(watcher, "PLAYER_EQUIPMENT_CHANGED") end
    end
    check("secret stats after a gear change: no worth", SW.Power(weights) == nil)
    check("secret stats after a gear change: a swing at the usual speed", SW.SwingDamage(weights, 16) == w.dps / 2.6)
    state.secret = false
end

-------------------------------------------------------------------------------
--  Hit counts only up to the cap: 8% for attacks, 27% with a weapon in each hand, 17% for
--  spells, your talents' hit included
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("ROGUE")
    local SW = ns.StatWeights
    local w = SW.For("combat-rogue")
    local function Gain(id, slot) return SW.Gain(id, slot, w, SW.Power(w)) end
    local function Expect(id, slot, hit)
        return math.abs(Gain(id, slot) - 100 * hit * w.hit / SW.Power(w)) < 1e-6
    end
    check("no hit yet: 3% is all worth", Expect(30, 10, 3))
    state.talentHit = 6
    check("6% from talents: only 2% of 3% counts", Expect(30, 10, 2))
    state.setHit = 2
    check("hit no item's stats carry (a set bonus) fills the cap too", Expect(30, 10, 0))
    state.setHit = nil
    check("the power counts your talents, not just your gear",
        math.abs(SW.Power(w) - 50 * (w.str + w.agi + w.sta)) < 1e-6)
    state.worn[6] = 32
    check("at the cap already: hit is worth nothing", Expect(31, 10, 0))
    check("over the cap: swapping hit away costs only what drops under", Expect(33, 6, -2))
    check("your worth counts your gear's hit up to the cap", math.abs(SW.Power(w)
        - (50 * (w.str + w.agi + w.sta) + 2 * w.hit)) < 1e-6)
    state.worn[16], state.worn[17] = 7, 8
    check("a weapon in each hand: white swings still miss, up to 27%", Expect(30, 10, 3))
    local power = SW.Power(w)
    check("a two-hander drops you back to the 8% cap: its hit past it is worth nothing",
        math.abs(SW.Gain(34, 16, w, power, 17) - SW.Gain(35, 16, w, power, 17)) < 1e-6)
    state.worn[17], state.talentHit, state.worn[6] = nil, 6, nil
    local before = SW.Power(w)
    state.secret = true
    state.talentHit = 0
    check("secret stats: hit as last read", math.abs(SW.Gain(30, 10, w, SW.Power(w)) - 100 * 2 * w.hit / before) < 1e-6)
    state.secret = false
    state.talentHit = 6
    local card = { ITEM_MOD_HIT_RATING_SHORT = 30, ITEM_MOD_AGILITY_SHORT = 30 }
    SW.CountHit(card, w)
    check("the Gear Score card's hit: only what counts", card.ITEM_MOD_HIT_RATING_SHORT == 20
        and card.ITEM_MOD_AGILITY_SHORT == 30)
    local mage = SW.For("frost-mage")
    state.talentSpellHit = 6
    card = { ITEM_MOD_HIT_RATING_SHORT = 150 }
    SW.CountHit(card, mage)
    check("a caster's hit against the 17% spell cap", card.ITEM_MOD_HIT_RATING_SHORT == 110)
    card = { ITEM_MOD_HIT_RATING_SHORT = 100, ITEM_MOD_HIT_SPELL_RATING_SHORT = 50 }
    SW.CountHit(card, mage)
    check("a caster's hit and spell hit share what is left under the cap",
        card.ITEM_MOD_HIT_RATING_SHORT == 100 and math.abs(card.ITEM_MOD_HIT_SPELL_RATING_SHORT - 10) < 1e-9)
    state.talentSpellHit = nil
    -- A gear set standing in for what you wear: hit counts from the set's, not yours.
    state.worn = { [6] = 32 }
    power = SW.Power(w)
    check("4% hit worn and 6% from talents: more hit is worth nothing", Expect(30, 10, 0))
    SW.WeighAgainst({ [6] = "item:33" })
    local against = SW.Gain(30, 10, w, power)
    SW.WeighAgainst(nil)
    check("against a set without that hit: 2% of 3% counts", math.abs(against - 100 * 2 * w.hit / power) < 1e-6)
    check("then hit counts from what you wear again", math.abs(SW.Gain(30, 10, w, power)) < 1e-6)
    -- Holding a two-hander, a one-hander and the bag partner beside it fill one hit cap.
    state.worn = { [16] = 35 }
    state.bags = { 37 }
    power = SW.Power(w)
    local gain, partner = SW.BestGain(36, "item:36", w, power)
    check("a partner's hit past the cap is worth nothing", partner == "item:37"
        and math.abs(gain - 100 * (2 * w.hit + 10 * w.agi) / power) < 1e-6)
    local function BagsChanged()
        for _, watcher in ipairs(state.watchers) do
            if watcher.events.BAG_UPDATE then watcher.onEvent(watcher, "BAG_UPDATE") end
        end
    end
    state.bags = { 38, 11 }
    BagsChanged()
    gain, partner = SW.BestGain(36, "item:36", w, power)
    check("the best partner adds nothing past the cap: the next one", partner == "item:11"
        and math.abs(gain - 100 * (2 * w.hit + 5 * w.agi) / power) < 1e-6)
    state.bags = {}
    BagsChanged()
    gain, partner = SW.BestGain(36, "item:36", w, power)
    check("no partner: the one-hander alone", partner == nil and math.abs(gain - 100 * 2 * w.hit / power) < 1e-6)
    local view = io.open("NaowhForever_BiS/BiS/View/View.lua"):read("*a")
    check("the BiS List and its Gear Score card redraw on a talent change",
        view:match("local EVENTS = {[^}]-\"TRAIT_CONFIG_UPDATED\"") ~= nil)
    check("and on a dual spec switch", view:match("local EVENTS = {[^}]-\"ACTIVE_TALENT_GROUP_CHANGED\"") ~= nil)
end
do
    local ns, state = Fixture("HUNTER")
    local SW = ns.StatWeights
    local w = SW.For("marksmanship-hunter")
    state.worn[6], state.worn[16], state.worn[17], state.talentHit = 32, 7, 8, 6
    check("a hunter's two melee weapons leave the cap at 8%", math.abs(SW.Gain(30, 10, w, SW.Power(w))) < 1e-6)
end

-------------------------------------------------------------------------------
--  The tooltip line
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("ROGUE")
    local S = ns.StatWeightSettings
    ns.Apply()
    check("off, no hook on tooltips", #state.postCalls == 0)
    S.Set("enabled", true)
    check("on, its hook goes in", #state.postCalls == 1)
    ns.Apply()
    S.Set("enabled", true)
    check("once", #state.postCalls == 1)
    local OnItem = state.postCalls[1]
    local function Lines(id)
        local tip = { lines = {} }
        function tip.AddLine(self, text) self.lines[#self.lines + 1] = text end
        function tip.IsForbidden() return false end
        function tip.GetItem() return "x", "item:" .. id end
        OnItem(tip, { id = id })
        return tip.lines
    end
    state.worn = { [10] = 2, [11] = 4, [12] = 5 }
    local lines = Lines(1)
    check("an upgrade: one line, the arrow, how much, then the spec", #lines == 1
        and lines[1]:find("^|A:bags%-greenarrow") and lines[1]:find("+5% upgrade|r", 1, true)
        and lines[1]:find("Assassination", 1, true))
    check("nothing on what is worse", #Lines(9) == 0)
    check("nor on what you wear", #Lines(2) == 0)
    state.worn[16], state.bags = 6, { 12, 13 }
    lines = Lines(12)
    check("against a two-hander, the line names what it pairs with", #lines == 1 and lines[1]:find("with name", 1, true))
    state.worn[16], state.bags = nil, {}
    lines = Lines(3)
    check("a ring is weighed against the weaker you wear", lines[1] and lines[1]:find("+", 1, true))
    check("not gear, no line", #Lines(999) == 0)
    -- A comparison tooltip (what you wear, beside the item's) has no GetItem on Forever.
    local shopping = { lines = {} }
    function shopping.AddLine(self, text) self.lines[#self.lines + 1] = text end
    function shopping.IsForbidden() return false end
    OnItem(shopping, { id = 1 })
    check("a comparison tooltip, which has no GetItem: no error, weighed by its ID", #shopping.lines == 1)
    -- The BiS List's class rules: what your class does not wear is no upgrade.
    local asked
    ns.ClassCanWear = function(class, item, level) asked = class .. " " .. item[1] .. " " .. item[2] .. " " .. level; return false end
    check("nor on gear your class cannot wear", #Lines(1) == 0 and asked:find("^ROGUE 4 2 %d+$"))
    ITEMS[1][1] = "INVTYPE_CLOAK"
    Lines(1)
    check("a cloak asked as anyone's, not as cloth", asked:find("^ROGUE 4 0 "))
    ITEMS[1][1] = "INVTYPE_HAND"
    ns.ClassCanWear = nil
    check("only your spec's line by default", #Lines(1) == 1)
    S.Set("allSpecs", true)
    lines = Lines(1)
    check("All Specs: your spec's line first, then the class's others", #lines == 3
        and lines[1]:find("Assassination", 1, true) and lines[2]:find("Combat", 1, true)
        and lines[3]:find("Subtlety", 1, true))
    ns.StatWeights.PickSpec("combat-rogue")
    lines = Lines(1)
    check("All Specs: a later spec of yours still comes first", #lines == 3
        and lines[1]:find("Combat", 1, true) and lines[2]:find("Assassination", 1, true)
        and lines[3]:find("Subtlety", 1, true))
    ns.StatWeights.PickSpec(nil)
    check("All Specs: still nothing on what is worse", #Lines(9) == 0)
    S.Set("allSpecs", false)
    S.Set("enabled", false)
    check("the module off, no line", #Lines(1) == 0)
end

do
    local ns, state = Fixture("ROGUE")
    local S = ns.StatWeightSettings
    S.Set("enabled", true)
    local OnItem = state.postCalls[1]
    local function Lines(id)
        local tip = { lines = {} }
        function tip.AddLine(self, text) self.lines[#self.lines + 1] = text end
        function tip.IsForbidden() return false end
        function tip.GetItem() return "x", "item:" .. id end
        OnItem(tip, { id = id })
        return tip.lines
    end
    local sets = { ["combat-rogue"] = { [10] = "item:9" } }
    ns.GearSets = {
        On = function() return state.gearOn end,
        SpecGear = function(key, gear)
            if not sets[key] then return nil end
            for slot, link in pairs(sets[key]) do gear[slot] = link end
            return gear, "Swords"
        end,
    }
    state.worn = { [10] = 2, [11] = 4, [12] = 5 }
    check("Gear & Trinkets off, a set's spec is not looked at", #Lines(1) == 1)
    state.gearOn = true
    local lines = Lines(1)
    check("a spec with a set gets its line even with All Specs off, weighed against the set", #lines == 2
        and lines[1]:find("Assassination", 1, true) and lines[2]:find("Combat against Swords", 1, true))
    check("against the set's weaker gloves the gain is bigger", tonumber(lines[2]:match("%+(%d+)%%"))
        > tonumber(lines[1]:match("%+(%d+)%%")))
    lines = Lines(2)
    check("what you wear can be an upgrade for the set's spec", #lines == 1 and lines[1]:find("against Swords", 1, true))
    check("after the line, what is worn is yours again", ns.Shared.Items.WornID(10) == 2)
    ns.StatWeights.PickSpec("combat-rogue")
    lines = Lines(1)
    check("your own spec's line is weighed against its set too", lines[1]:find("Combat against Swords", 1, true))
end

-------------------------------------------------------------------------------
--  The window: your class's specs, then on the left only the stats the spec uses, a bar and a
--  number each, points and percents apart, a stat at 0 drops off and Add a stat brings it back;
--  on the right your best upgrades by these weights; Import, Export and Reset on its title bar
-------------------------------------------------------------------------------
do
    local ns, state, env = Fixture("ROGUE")
    local SW = ns.StatWeights
    -- Frames that keep what is set on them; any other method does nothing.
    local made = {}
    local METHODS = {
        SetScript = function(f, k, fn) f.scripts[k] = fn end,
        SetText = function(f, text) f.text = text end,
        GetText = function(f) return f.text end,
        Show = function(f) f.shown = true end,
        Hide = function(f) f.shown = false end,
        SetShown = function(f, on) f.shown = on and true or false end,
        IsShown = function(f) return f.shown end,
        SetWidth = function(f, w) f.width = w end,
        GetWidth = function(f) return f.width or 0 end,
        SetHeight = function(f, h) f.height = h end,
        SetAlpha = function(f, a) f.alpha = a end,
        EnableMouse = function(f, on) f.mouse = on end,
        GetStringWidth = function() return 40 end,
        ClearFocus = function(f) if f.scripts.OnEditFocusLost then f.scripts.OnEditFocusLost(f) end end,
        SetFocus = function(f) f.focused = true end,
        GetParent = function(f) return f.parent end,
    }
    local Frame
    METHODS.CreateTexture = function(f) return Frame(f) end
    function Frame(parent)
        -- A method (capitalised) it does not keep does nothing; a field it was not given is nil.
        local f = setmetatable({ scripts = {}, shown = true, parent = parent }, { __index = function(_, k)
            return METHODS[k] or (k:find("^%u") and NOTHING or nil)
        end })
        made[#made + 1] = f
        return f
    end
    local timers = {}
    env.CreateFrame = function(_, _, parent) return Frame(parent) end
    env.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    local function Flush()
        local run = timers
        timers = {}
        for _, fn in ipairs(run) do fn() end
    end
    env.GameTooltip_Hide = NOTHING
    env.IsModifiedClick = function() return state.modified end
    env.HandleModifiedItemClick = function(link) state.linked = link end
    local menu
    function ns.ContextMenu(_, fill)
        menu = {}
        fill(nil, { CreateTitle = NOTHING, CreateButton = function(_, text, fn) menu[#menu + 1] = { text = text, fn = fn } end })
    end
    ns.Font = function(parent) return Frame(parent) end
    ns.Solid = function(parent) return Frame(parent) end
    ns.Border = function() return { SetColor = NOTHING } end
    ns.NewEditBox = function(parent) return Frame(parent) end
    ns.THEME = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
    ns.UIScale = function() return 1 end
    ns.L = function(text) return text end
    local qol = { bisWindowAlpha = 0.8 }
    ns.QoLSettings = { Get = function(k) return qol[k] end, Set = function(k, v) qol[k] = v end, OnChange = NOTHING }
    ns.UI.SlimScroll = function(parent) return Frame(parent) end
    local Parts = ns.Shared.Parts
    local bar = {}
    Parts.Window = function()
        local window = Frame()
        window.backdrop = { Card = NOTHING, Paint = function(_, alpha) state.painted = alpha end }
        return window
    end
    Parts.TitleBar = function(window) return Frame(window) end
    Parts.BarButton = function(parent, _, tip, _, onClick)
        local button = Frame(parent)
        button.onClick = onClick
        bar[tip] = button
        return button
    end
    Parts.FooterBrand = NOTHING
    Parts.LabelBar = NOTHING
    Parts.FooterNote = function(window) local note = Frame(window); note.text = Frame(note); return note end
    Parts.Tabs = function(parent, _, items, onPick)
        local tabs = Frame(parent)
        tabs.items, tabs.onPick = items, onPick
        return tabs
    end
    Parts.FitTabs = NOTHING
    Parts.PaintTabs = function(tabs, shown) tabs.picked = shown end
    Parts.Link = function(parent, onClick) local link = Frame(parent); link.onClick = onClick; return link end
    Parts.SetLink = function(link, text) link.text = text end
    Parts.IconButton = function(parent, onClick)
        local button = Frame(parent)
        button.onClick, button.icon = onClick, Frame(button)
        return button
    end
    Parts.ItemIcon = function(parent) local icon = Frame(parent); icon.texture = Frame(icon); return icon end
    Parts.MarkForever = NOTHING
    Parts.Tip = function() return true end
    -- The window's file again, against these frames (it reads them when it builds).
    Load({ "NaowhForever_BiS/StatWeights/UI/Window.lua" }, env)
    ns.OpenStatWeightsWindow()
    local window
    for _, f in ipairs(made) do
        if rawget(f, "backdrop") then window = f end
    end
    check("it opens solid, even with an old lowered opacity saved", window and window.shown and state.painted == 1)
    check("a switch with your class's specs, on yours", #window.specs.items == 3 and window.specs.picked == SW.ActiveSpec()
        and window.specs.items[1].label == "Assassination")
    local weights = window.weights
    local function Shown(group)
        local names, i = {}, 0
        for _, row in ipairs(weights.rows) do
            if row.shown and (group == 1) == not ({ hit = 1, crit = 1, haste = 1, exp = 1, dps = 1, dmg = 1 })[row.stat] then
                i = i + 1
                names[i] = row.name.text
            end
        end
        return table.concat(names, ",")
    end
    check("points: only the stats Assassination uses", Shown(1) == "Strength,Agility,Stamina,Attack Power,Armor Penetration,Armor")
    check("percents and weapon dps apart; an enchant's weapon damage is worked out",
        Shown(2) == "Weapon DPS,Hit %,Crit %,Haste %,Expertise %")
    check("each list under its title", weights.groups[1].text == "PER POINT" and weights.groups[2].text == "PER 1% OR WEAPON DPS")
    check("the footer says whose weights", window.note.text.text == "Default weights  \194\183  2 Dec 2026"
        and window.reset.alpha == 0.35 and window.reset.mouse == false)
    check("what the tooltip line looks like", window.sample.text:find("Assassination", 1, true)
        and window.sample.text:find("+9% upgrade", 1, true))
    check("without a BiS list, how to see your best upgrades", window.upgrades.note.shown
        and window.upgrades.note.text:find("BiS List", 1, true))
    check("as tall as what it shows, not a screenful of nothing", window.height and window.height < 760
        and window.height >= 440)
    local function Row(stat)
        for _, row in ipairs(weights.rows) do
            if row.shown and row.stat == stat then return row end
        end
    end
    local agility = Row("agi")
    check("the bar is longest for what counts most", agility.bar.width > Row("str").bar.width)
    check("no mark on a default", not agility.dot.shown and not agility.reset.shown)
    agility.box.text = "1,5"
    agility.box:ClearFocus()
    Flush()
    agility = Row("agi")
    check("typing a number sets it (a comma counts as the point)", SW.For("assassination-rogue").agi == 1.5)
    check("the window shows it changed", window.note.text.text:find("1 changed", 1, true) and window.reset.alpha == 1
        and agility.dot.shown and agility.reset.shown)
    agility.reset.onClick(agility.reset)
    Flush()
    check("its own reset puts it back", SW.For("assassination-rogue").agi ~= 1.5 and not Row("agi").dot.shown)
    agility = Row("agi")
    agility.box.text = "1.5"
    agility.box:ClearFocus()
    Flush()
    local stamina = Row("sta")
    stamina.box.text = "0"
    stamina.box:ClearFocus()
    Flush()
    check("0 takes it off the list", not Shown(1):find("Stamina", 1, true))
    agility = Row("agi")
    agility.box.text = "lots"
    agility.box:ClearFocus()
    check("what is no number is put back", agility.box.text == "1.5" and SW.For("assassination-rogue").agi == 1.5)
    weights.add.onClick(weights.add)
    local intellect
    for _, item in ipairs(menu) do
        if item.text == "Intellect" then intellect = item end
    end
    check("Add a stat lists the stats not on it", weights.add.shown and intellect ~= nil)
    intellect.fn()
    local row = Row("int")
    check("Add a stat puts it on at 0, its box ready, no made-up weight", row and row.box.text == "0" and row.box.focused
        and SW.For("assassination-rogue").int == nil)
    row.box:ClearFocus()
    Flush()
    check("left at 0, it drops off again", not Shown(1):find("Intellect", 1, true))
    check("on your own spec, no link to switch", not window.use.shown)
    window.specs.onPick("combat-rogue")
    check("another spec's weights a click away", window.specs.picked == "combat-rogue"
        and window.note.text.text:find("^Default"))
    check("and it says the tooltips still use yours, with a link to use this one",
        window.sample.text:find("Tooltips use Assassination", 1, true) and window.use.shown
        and window.use.text == "Use Combat")
    window.use.onClick()
    Flush()
    check("the link makes it your spec, and the tooltip line comes back", SW.ActiveSpec() == "combat-rogue"
        and not window.use.shown and window.sample.text:find("+9% upgrade", 1, true))
    SW.PickSpec(nil)
    Flush()
    window.specs.onPick("assassination-rogue")
    -- With a BiS list: its best upgrades by these weights, and the sample line on the best.
    ns.BiS = { On = function() return true end, Lists = {
        List = function() return { slots = { [10] = 1, [11] = 4 } } end,
        CurrentSpec = function() return { key = "assassination-rogue" } end,
    } }
    state.worn = { [10] = 2, [11] = 4 }
    window.specs.onPick("assassination-rogue")
    local first = window.upgrades.rows[1]
    check("your best upgrade, its slot, by how much", first and first.shown and first.name.text:find("Item 1", 1, true)
        and first.slot.text == "Hands" and first.gain.text:find("^%+%d+%%") and not window.upgrades.note.shown)
    check("not what you wear", not (window.upgrades.rows[2] and window.upgrades.rows[2].shown))
    check("the sample line on it", window.sample.text:find(first.gain.text:match("%+%d+%%"), 1, true))
    state.modified = true
    first.scripts.OnClick(first)
    check("a shift-click links it, as items do elsewhere", state.linked == "link")
    -- Import, Export and Reset on the title bar, said plainly.
    local prompt, copied, confirmed
    ns.PromptText = function(title, _, _, onAccept) prompt = { title = title, accept = onAccept } end
    ns.ShowCopyLine = function(_, text) copied = text end
    ns.Confirm = function(_, yes) confirmed = yes end
    bar["Import weights"].onClick()
    check("Import says what it takes, and where WoWSims has it", prompt and prompt.title:find("WoWSims EP export", 1, true))
    prompt.accept('( Pawn: v1: "Sim": Class=Rogue, Agility=2, Ap=1 )')
    check("and takes a WoWSims export for the spec shown", SW.For("assassination-rogue").agi == 2
        and SW.For("assassination-rogue").str == 0)
    bar["Export these weights"].onClick()
    check("Export copies your weights as a line", copied and copied:find("^NFSW1:assassination%-rogue:"))
    bar["Reset to Default"].onClick()
    confirmed()
    Flush()
    check("Reset asks, then puts them all back", SW.For("assassination-rogue").agi ~= 2
        and window.note.text.text:find("^Default"))
    -- The profile link over the weights: which profile, and its menu.
    check("the profile link names the default", window.weights.profile.text == "Profile: Default")
    local items, enabled = {}, {}
    function ns.ContextMenu(_, fill)
        for i = #items, 1, -1 do items[i] = nil end
        local function Element()
            local e = {}
            function e.CreateTitle() end
            function e.CreateDivider() end
            function e.CreateRadio(_, text, isSelected, setSelected, data)
                items[#items + 1] = { text = text, selected = isSelected(data), pick = function() setSelected(data) end }
            end
            function e.CreateButton(_, text, fn, data)
                local item = Element()
                items[#items + 1] = { text = text, fn = fn and function() fn(data) end, sub = item }
                function item.SetEnabled(_, on) enabled[text] = on end
                return item
            end
            return e
        end
        fill(nil, Element())
    end
    local function Item(text)
        for _, item in ipairs(items) do if item.text == text then return item end end
    end
    env.C_AddOns = { IsAddOnLoaded = function() return false end }
    env.strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
    ns.PlainText = function(text) return text end
    window.weights.profile.onClick(window.weights.profile)
    check("its menu: Default picked, New Profile, Delete off, Export as a Pawn Scale, no Pawn without Pawn",
        Item("Default").selected and Item("New Profile") and enabled["Delete This Profile"] == false
        and Item("Export as a Pawn Scale") and not Item("Use a Pawn Scale"))
    Item("New Profile").fn()
    prompt.accept("  Raid  ")
    Flush()
    check("New Profile asks a name, and the link shows it", SW.Profile("assassination-rogue") == "Raid"
        and window.weights.profile.text == "Profile: Raid")
    window.weights.profile.onClick(window.weights.profile)
    check("the new profile picked in the menu, Delete on", Item("Raid").selected and not Item("Default").selected
        and enabled["Delete This Profile"] == true)
    Item("Export as a Pawn Scale").fn()
    check("Export as a Pawn Scale copies a Pawn scale named for the profile",
        copied:find('^%( Pawn: v1: "Raid": Class=Rogue, '))
    Item("Default").pick()
    Flush()
    check("picking Default goes back to it", SW.Profile("assassination-rogue") == nil
        and window.weights.profile.text == "Profile: Default")
    SW.UseProfile("assassination-rogue", "Raid")
    window.weights.profile.onClick(window.weights.profile)
    Item("Delete This Profile").fn()
    confirmed()
    Flush()
    check("Delete This Profile asks, then drops it and goes back to Default", SW.Profile("assassination-rogue") == nil
        and #SW.Profiles("assassination-rogue") == 0 and window.weights.profile.text == "Profile: Default")
    env.C_AddOns = { IsAddOnLoaded = function(name) return name == "Pawn" end }
    env._G.PawnIsReady = function() return true end
    env._G.PawnGetAllScalesEx = function()
        return { { Name = "a", LocalizedName = "Mine", IsVisible = true }, { Name = "b", LocalizedName = "Hidden" } }
    end
    env._G.PawnGetAllStatValues = function() return { Agility = 3 } end
    window.weights.profile.onClick(window.weights.profile)
    local from = Item("Use a Pawn Scale")
    check("with Pawn loaded, its shown scales under Use a Pawn Scale", from and #items > 0)
    local pick
    for _, item in ipairs(items) do if item.text == "Mine" then pick = item end end
    check("one entry a scale, the hidden left out", pick ~= nil and not Item("Hidden"))
    pick.fn()
    Flush()
    check("picking one makes it a profile and uses it", SW.Profile("assassination-rogue") == "Pawn: Mine"
        and SW.For("assassination-rogue").agi == 3 and window.weights.profile.text == "Profile: Pawn: Mine")
    env.C_AddOns, env._G.PawnIsReady, env._G.PawnGetAllScalesEx, env._G.PawnGetAllStatValues = nil, nil, nil, nil
end

-------------------------------------------------------------------------------
--  Weight profiles: several per spec, one in use; the rest kept aside, the default among them
-------------------------------------------------------------------------------
do
    local ns, state = Fixture("ROGUE")
    local SW = ns.StatWeights
    local key = "combat-rogue"
    local heard = 0
    SW.OnChange(function() heard = heard + 1 end)
    check("no profile to start: the default", SW.Profile(key) == nil and #SW.Profiles(key) == 0)
    SW.Set(key, "agi", 1.5)
    heard = 0
    check("a new profile starts from the weights shown and is the one in use", SW.NewProfile(key, "Raid")
        and SW.Profile(key) == "Raid" and SW.For(key).agi == 1.5 and heard == 1)
    SW.Set(key, "agi", 2)
    SW.Set(key, "str", 3)
    check("its changes are its own", SW.For(key).agi == 2 and SW.For(key).str == 3)
    SW.UseProfile(key, nil)
    check("the default keeps its own", SW.Profile(key) == nil and SW.For(key).agi == 1.5
        and SW.For(key).str == SW.Default(key, "str"))
    SW.UseProfile(key, "Raid")
    check("and back", SW.For(key).agi == 2 and SW.For(key).str == 3)
    check("a name taken, or no name, is refused", not SW.NewProfile(key, "Raid") and not SW.NewProfile(key, "")
        and not SW.NewProfile(key, nil))
    check("an unknown profile is not used", (SW.UseProfile(key, "Nope") or true) and SW.Profile(key) == "Raid")
    SW.NewProfile(key, "Arena")
    local names = SW.Profiles(key)
    check("the profiles, sorted", #names == 2 and names[1] == "Arena" and names[2] == "Raid")
    SW.Reset(key)
    check("Reset puts this profile back to the defaults", SW.For(key).agi == SW.Default(key, "agi")
        and SW.Profile(key) == "Arena")
    SW.UseProfile(key, "Raid")
    check("the others keep theirs", SW.For(key).agi == 2)
    SW.DeleteProfile(key, "Raid")
    check("deleting the one in use goes back to the default", SW.Profile(key) == nil and SW.For(key).agi == 1.5
        and #SW.Profiles(key) == 1)
    SW.DeleteProfile(key, "Arena")
    check("deleting another drops only it", #SW.Profiles(key) == 0 and SW.For(key).agi == 1.5)
    check("another spec untouched", SW.Profile("assassination-rogue") == nil
        and SW.For("assassination-rogue").agi == SW.Default("assassination-rogue", "agi"))
    SW.NewProfile(key, "Empty")
    SW.Reset(key)
    SW.UseProfile(key, nil)
    SW.UseProfile(key, "Empty")
    check("a profile with no changes keeps nothing in the live changes", state.account.statWeights[key] == nil
        and SW.Profile(key) == "Empty")
    check("profiles are kept for the account, per spec", type(state.account.statWeightProfiles[key].saved) == "table")
    state.account.statWeightProfiles[key] = "broken"
    check("a broken saved entry reads as no profiles", SW.Profile(key) == nil and #SW.Profiles(key) == 0)
end

-------------------------------------------------------------------------------
--  Pawn: your weights as a Pawn scale, and Pawn's scales read through its API as a profile
-------------------------------------------------------------------------------
do
    local ns, _, env = Fixture("ROGUE")
    local SW = ns.StatWeights
    local key = "combat-rogue"
    SW.Set(key, "agi", 1.25)
    local tag = SW.ExportPawn(key)
    check("a Pawn scale tag named for the spec, for the class", tag:find('^%( Pawn: v1: "Combat": Class=Rogue, ')
        and tag:find(" %)$"))
    check("its stats in Pawn's names, a melee weapon's dps as MeleeDps", tag:find("Agility=1.25", 1, true)
        and tag:find("MeleeDps=", 1, true) and not tag:find("RangedDps", 1, true))
    check("no stat at 0, no number Pawn cannot read", not tag:find("=0[,%s]") and not tag:find("e%-"))
    local before = {}
    for stat, worth in pairs(SW.For(key)) do before[stat] = worth end
    SW.Reset(key)
    check("our own Import reads it back", SW.Import(tag, key))
    local same = true
    for stat, worth in pairs(before) do
        if math.abs((SW.For(key)[stat] or 0) - worth) > 0.001 then same = false end
    end
    check("to the same weights", same)
    check("a hunter's weapon is its ranged one", SW.ExportPawn("marksmanship-hunter"):find("RangedDps=", 1, true)
        and not SW.ExportPawn("marksmanship-hunter"):find("MeleeDps", 1, true))
    check("nothing for a spec that is not there", SW.ExportPawn("nobody") == "")
    local enh = SW.ExportPawn("enhancement-shaman")
    check("spell hit and crit go out summed into Pawn's one hit and one crit", enh:find("HitRating=34.1,", 1, true)
        and enh:find("CritRating=24.8,", 1, true) and not enh:find("SpellHitRating", 1, true)
        and not enh:find("SpellCritRating", 1, true))
    SW.NewProfile(key, 'My "best"')
    check("a profile's name, without quotes", SW.ExportPawn(key):find('^%( Pawn: v1: "My best": '))
    SW.UseProfile(key, nil)

    env.C_AddOns = { IsAddOnLoaded = function() return false end }
    check("without Pawn, no scales", SW.PawnScales() == nil)
    env.C_AddOns = { IsAddOnLoaded = function(name) return name == "Pawn" end }
    local ready = false
    env._G.PawnIsReady = function() return ready end
    check("Pawn loading, not ready yet: no scales", SW.PawnScales() == nil)
    ready = true
    local VALUES = {
        a = { Agility = 2, HitRating = 9, MeleeDps = 3, Dps = 1, Mana = 0.5, IsSword = -1000000, FeralAp = 1 },
        b = { Mana = 1, IsMace = -1000000 },
        h = { Agility = 1, RangedDps = 6, MeleeDps = 2, Dps = 1 },
        m = { Intellect = 1, HitRating = 10, CritRating = 8 },
    }
    env._G.PawnGetAllScalesEx = function()
        return { { Name = "a", LocalizedName = "Mine", IsVisible = true },
            { Name = "b", LocalizedName = "Junk", IsVisible = true }, { Name = "c", LocalizedName = "Off" } }
    end
    env._G.PawnGetAllStatValues = function(name) return VALUES[name] end
    local scales = SW.PawnScales()
    check("Pawn's shown scales", #scales == 2 and scales[1].Name == "a" and scales[2].Name == "b")
    local ok, message = SW.UsePawnScale(scales[1], key)
    local w = SW.For(key)
    check("a scale becomes a profile, in use, named for it", ok and SW.Profile(key) == "Pawn: Mine"
        and message:find("Pawn: Mine", 1, true))
    check("its stats ours: dps summed, what we have no stat for and Pawn's unusable marks left out", w.agi == 2
        and w.hit == 9 and w.dps == 4 and (w.str or 0) == 0 and (w.sta or 0) == 0)
    VALUES.a.Agility = 5
    SW.UsePawnScale(scales[1], key)
    local names = SW.Profiles(key)
    check("read again, the same profile takes the new weights", SW.For(key).agi == 5 and #names == 2)
    ok = SW.UsePawnScale(scales[2], key)
    check("a scale with no stat we read is refused and makes no profile", not ok and #SW.Profiles(key) == 2)
    SW.UsePawnScale({ Name = "h", LocalizedName = "Hunt" }, "marksmanship-hunter")
    check("a hunter's scale leaves its melee weapon dps out", SW.For("marksmanship-hunter").dps == 7)
    SW.UsePawnScale({ Name = "m", LocalizedName = "Fire" }, "fire-mage")
    local mage = SW.For("fire-mage")
    check("a caster's scale reads hit and crit as spell hit and spell crit", mage.shit == 10 and mage.scrit == 8
        and (mage.hit or 0) == 0 and (mage.crit or 0) == 0)
    ok = SW.UsePawnScale({ Name = "a", LocalizedName = "|cffff0000Red|r|Hurl:x|h" }, key)
    check("a scale's name with escape codes is kept as plain text", ok and not SW.Profile(key):find("|", 1, true))
end

do
    local ns = Fixture("MAGE")
    local SW = ns.StatWeights
    local key = "frost-mage"
    local before = {}
    for stat, worth in pairs(SW.For(key)) do before[stat] = worth end
    local tag = SW.ExportPawn(key)
    SW.Set(key, "shit", 1)
    local same = SW.Import(tag, key)
    for stat, worth in pairs(before) do
        if math.abs((SW.For(key)[stat] or 0) - worth) > 0.001 then same = false end
    end
    check("a caster's Pawn scale reads back to the same spell hit and crit", same)
end

-------------------------------------------------------------------------------
--  Healer Mana: a healer's Intellect and Spirit from its own regen, pool and crit; a measured
--  healer export read in Naowh's units
-------------------------------------------------------------------------------
do
    local ns, _, env = Fixture("PRIEST")
    local SW = ns.StatWeights
    local S = ns.StatWeightSettings
    env.LE_UNIT_STAT_INTELLECT, env.LE_UNIT_STAT_SPIRIT = 4, 5
    env.MANA_PER_INTELLECT = 15
    env.UnitLevel = function() return 60 end
    -- 10 mana a second from Spirit, 1.5 of it while casting.
    env.GetManaRegenFromSpirit = function() return 10, 1.5 end
    local key = "holy-priest"
    check("off by default: your weights as they are", SW.For(key).int == SW.Default(key, "int")
        and not SW.Derived(key, "int"))
    S.Set("healerMana", true)
    local w = SW.For(key)
    -- 50 Spirit is past the knee: 0.125 a second a point, 15% of it while casting.
    check("Spirit from your regen while casting", math.abs(w.spi - w.mp5 * 5 * 0.125 * 0.15) < 1e-9)
    check("Intellect from its mana over two minutes, and its crit at 60",
        math.abs(w.int - (w.mp5 * 5 * 15 / 120 + w.scrit / 59.5)) < 1e-9)
    check("both shown as worked out", SW.Derived(key, "int") and SW.Derived(key, "spi") and not SW.Derived(key, "mp5"))
    S.Set("fightLength", 300)
    check("a longer fight: the pool counts for less", SW.For(key).int < w.int)
    check("not a healer: untouched", SW.For("shadow-priest").int == SW.Default("shadow-priest", "int"))
    SW.Set(key, "spi", 0.9)
    check("a Spirit of your own stays yours", SW.For(key).spi == 0.9 and not SW.Derived(key, "spi"))
    check("Export shares your own weights, not the worked-out ones", not SW.Export(key):find("int=", 1, true))
    SW.Reset(key)
    local ok = SW.Import('( Pawn: v1: "Total (3 fights)": Class=Priest, Spec=1, Healing=1.00, SpellCritRating=0.50, '
        .. 'SpellHaste=3.00, Intellect=0.40, Spirit=0.30, Mp5=1.20)', key)
    w = SW.For(key)
    check("a measured healer export: crit rating per point read per 1%", ok and w.heal == 1 and w.scrit == 7
        and w.haste == 3 and w.mp5 == 1.2)
    check("and its Intellect and Spirit are yours, not worked out", w.int == 0.4 and w.spi == 0.3)
    SW.Reset(key)
    ok = SW.Import('( Pawn: v1: "Total (3 fights)": Class=Priest, Spec=1, Healing=1.00, CritRating=7.00, '
        .. 'HasteRating=3.00, Intellect=0.40, Spirit=0.30, Mp5=1.20)', key)
    w = SW.For(key)
    check("its newer export: crit and haste per 1%, crit as spell crit", ok and w.scrit == 7 and (w.crit or 0) == 0
        and w.haste == 3)
    S.Set("healerMana", false)
    check("off again: your weights as they are", SW.For(key).int == 0.4)
end

-------------------------------------------------------------------------------
--  Mana Upgrades: a healer's second tooltip line, how much more mana an item gives over a fight
-------------------------------------------------------------------------------
do
    local ns, state, env = Fixture("PRIEST")
    local SW = ns.StatWeights
    local S = ns.StatWeightSettings
    env.LE_UNIT_STAT_INTELLECT, env.LE_UNIT_STAT_SPIRIT = 4, 5
    env.MANA_PER_INTELLECT = 15
    env.UnitLevel = function() return 60 end
    env.GetManaRegenFromSpirit = function() return 10, 1.5 end
    -- Every item here is leather; whether a priest can wear it is its own check.
    ns.ClassCanWear = nil
    SW.PickSpec("holy-priest")
    S.Set("enabled", true)
    local OnItem = state.postCalls[1]
    local function Lines(id)
        local tip = { lines = {} }
        function tip.AddLine(self, text) self.lines[#self.lines + 1] = text end
        function tip.IsForbidden() return false end
        function tip.GetItem() return "x", "item:" .. id end
        OnItem(tip, { id = id })
        return tip.lines
    end
    check("off by default: no mana line", not table.concat(Lines(10), " "):find("mana", 1, true))
    S.Set("manaUpgrades", true)
    local mana = SW.ManaWeights()
    check("mana in Mana every 5 sec: Spirit's regen while casting, Intellect's 15 over two minutes",
        mana.mp5 == 1 and math.abs(mana.spi - 5 * 0.125 * 0.15) < 1e-9 and math.abs(mana.int - 5 * 15 / 120) < 1e-9)
    -- 50 Intellect and 50 Spirit, nothing worn: 5 Mana every 5 sec over what they give.
    local power = 50 * mana.int + 50 * mana.spi
    check("an item's mana gain over your mana now", math.abs(SW.BestGain(10, "item:10", mana, SW.Power(mana))
        - 100 * 5 / power) < 1e-9)
    local lines = table.concat(Lines(10), " ")
    check("its own line, beside the healing one", lines:find("% mana|r", 1, true) and lines:find("Holy", 1, true))
    check("nothing for an item with no mana", not table.concat(Lines(1), " "):find("mana", 1, true))
    SW.PickSpec("shadow-priest")
    check("not for a damage spec", not table.concat(Lines(10), " "):find("mana", 1, true))
end

-------------------------------------------------------------------------------
--  What a class can wear, for upgrades: any armor up to its heaviest at its level, not only the
--  armor the BiS List keeps it to (a druid healing in cloth still sees its upgrades)
-------------------------------------------------------------------------------
do
    local ns = Fixture("DRUID")
    local Wear = ns.Shared.Items.ClassCanWear
    local function Armor(sub) return { 4, sub, nil, 1 } end
    check("a druid can wear cloth and leather", Wear("DRUID", Armor(1), 30) and Wear("DRUID", Armor(2), 30))
    check("but not mail", not Wear("DRUID", Armor(3), 60))
    check("a hunter wears mail from 40, not before", not Wear("HUNTER", Armor(3), 39) and Wear("HUNTER", Armor(3), 40)
        and Wear("HUNTER", Armor(1), 39))
    check("a warrior wears plate from 40", not Wear("WARRIOR", Armor(4), 39) and Wear("WARRIOR", Armor(4), 40))
    check("a mage only cloth", Wear("MAGE", Armor(1), 60) and not Wear("MAGE", Armor(2), 60))
    check("shields and relics keep the class rules", not Wear("DRUID", Armor(6), 60) and Wear("DRUID", Armor(8), 60)
        and not Wear("PALADIN", Armor(8), 60) and Wear("PALADIN", Armor(6), 60))
    check("a cloak or necklace is anyone's", Wear("WARRIOR", Armor(0), 10))
    check("weapons as before", Wear("DRUID", { 2, 10, nil, 1 }, 10) and not Wear("DRUID", { 2, 7, nil, 1 }, 60))
    check("polearms from 20, druids too", not Wear("HUNTER", { 2, 6, nil, 1 }, 19) and Wear("HUNTER", { 2, 6, nil, 1 }, 20)
        and Wear("DRUID", { 2, 6, nil, 1 }, 20))
end

-------------------------------------------------------------------------------
--  Plan for Other Characters: a character kept when played, then weighed in place of you
-------------------------------------------------------------------------------
do
    local ns, state, env = Fixture("ROGUE")
    local SW, Items = ns.StatWeights, ns.Shared.Items
    local timers = {}
    env.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    env.IsLoggedIn = function() return true end
    env.UnitGUID = function() return state.guid or "Player-Rogue" end
    env.GetUnitName = function() return "Neo" end
    env.UnitFactionGroup = function() return "Alliance" end
    env.UnitRace = function() return "Human", "Human", 1 end
    env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    ns.RealmName = function() return "Realm" end
    state.worn = { [10] = 1 }
    state.spent = { 0, 31, 0 }

    ns.Apply()
    check("off: nothing is kept", state.account.characters == nil and #timers == 0)
    check("and there is no one to plan for", not SW.CanPlan())
    SW.Settings.Set("planAlts", true)
    check("on: a reading waits for the login burst", #timers == 1)
    timers[1]()
    local me = state.account.characters["Player-Rogue"]
    check("you are kept with your gear, class and level", me.gear[10] == "item:1" and me.class == "ROGUE"
        and me.level == 60 and me.faction == "Alliance")
    check("and what weighing needs", me.plan.classID == 4 and me.plan.raceID == 1 and me.plan.charKey == "Neo-Realm"
        and me.plan.talentSpec == "combat-rogue" and me.plan.stats[2] == 50 and me.plan.hit == 0)
    check("you are not a choice for yourself", not SW.CanPlan())

    state.account.characters["Player-Mage"] = { guid = "Player-Mage", name = "Alt", realm = "Realm",
        faction = "Horde", class = "MAGE", level = 40, gear = { [10] = "item:9" },
        plan = { classID = 8, raceID = 5, charKey = "Alt-Realm", talentSpec = "fire-mage", dualWield = false,
            stats = { 20, 20, 20, 100, 20 }, hit = 0, spellHit = 0, mainSpeed = 2 } }
    state.account.alts = { ["Realm-Horde"] = { Alt = { bags = { [2] = 1 }, bank = { [3] = 1 } } } }
    check("another kept character is a choice", SW.CanPlan() and SW.PlanChoices()[1].name == "Alt")

    local fired = 0
    SW.OnPlan(function() fired = fired + 1 end)
    SW.PlanFor(state.account.characters["Player-Mage"])
    check("picking it tells the listeners", fired == 1)
    check("the class, level, faction and race are its", SW.Class() == "MAGE" and SW.Level() == 40
        and SW.Faction() == "Horde" and SW.ClassID() == 8 and SW.RaceID() == 5 and not SW.CanDualWield())
    check("its specs are its class's", SW.ClassSpecs()[1].class == "MAGE" and SW.ActiveSpec() == "fire-mage")
    SW.PickSpec("frost-mage")
    check("a spec picked for it is kept under its own key", state.account.statWeightSpec["Alt-Realm"] == "frost-mage"
        and SW.PickedSpec() == "frost-mage" and state.account.statWeightSpec["Neo-Realm"] == nil)
    check("what is worn is its", Items.WornID(10) == 9 and Items.WornLink(10) == "item:9" and Items.Wearing(10, 9))
    check("what it owns is its gear, bags and bank", Items.Owned(9) and Items.Owned(2) and Items.Owned(3)
        and not Items.Owned(1))
    local weights = SW.For("frost-mage")
    local expected = 0
    for i, key in ipairs({ "str", "agi", "sta", "int", "spi" }) do
        expected = expected + (weights[key] or 0) * ({ 20, 20, 20, 100, 20 })[i]
    end
    expected = expected + SW.Worth(ITEMS[9][2], weights, 0, true)
    check("its power is its kept stats and gear", math.abs(SW.Power(weights) - expected) < 1e-6)
    state.secret = true
    check("and needs none of your stats, even while they are secret", math.abs(SW.Power(weights) - expected) < 1e-6)
    state.secret = false
    check("an item is weighed against its gear, not yours", SW.Gain(10, 10, weights, SW.Power(weights)) ~= nil)
    check("Healer Mana reads your mana, so not for it", not SW.HealerOn("holy-priest"))

    SW.PlanFor(nil)
    check("picking yourself puts everything back", SW.Class() == "ROGUE" and Items.WornID(10) == 1
        and Items.WornLink(10) == "item:1" and fired == 2)
    SW.PlanFor(state.account.characters["Player-Mage"])
    SW.Settings.Set("planAlts", false)
    check("turning it off plans for you again", SW.Planned() == nil and not SW.CanPlan())
end

print(("test-stat-weights: %d checks passed"):format(checks))
