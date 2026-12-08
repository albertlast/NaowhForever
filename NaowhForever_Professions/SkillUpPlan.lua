-- SkillUpPlan.lua: the cheapest crafts from your skill to your cap, or through every rank to the last, step by step.
local ns = _G.NaowhForever

local P = ns.Professions
local S = P.Settings
local R = P.Recipes
local Prices = P.Prices
local SkillUps = P.SkillUps
local Entries = P.Entries
local Cooldowns = P.CooldownRecipes

local STICKY = 0.1
local READY, LATER, TRAINER, VENDOR, UNKNOWN = "ready", "later", "trainer", "vendor", "unknown"
local LEFT_OUT = "profSkillUpLeftOut"
local APPRENTICE_CAP = 75
local FIRST_SKILL = 1
local PROFESSION_SLOTS = 6
local SKILL_INDEX, CAP_INDEX, LINE_INDEX, MODIFIER_INDEX = 3, 4, 7, 8
local NPC_FACTION, NPC_PRICE = P.C.NPC_FACTION, P.C.NPC_PRICE
local SELLER_FACTION, SELLER_PRICE = 2, 4

local candidates = {}
local active = {}
local none = {}
local listed = {}
local last = {}
local gate = {}
local slots = {}
local cached

local Plan = {}
P.SkillUpPlan = Plan

local function Score(c, chance)
    return c.net and c.net / chance
end

local function Better(a, aScore, aChance, b, bScore, bChance)
    if aScore and bScore then
        if aScore ~= bScore then return aScore < bScore end
    elseif aScore or bScore then
        return aScore ~= nil
    elseif aChance ~= bChance then
        return aChance > bChance
    end
    return a.id < b.id
end

local function Keep(current, score, chance, best, bestScore, bestChance)
    if score and bestScore then return score - bestScore <= math.abs(bestScore) * STICKY end
    if not score and not bestScore then return chance >= bestChance * (1 - STICKY) end
    return Better(current, score, chance, best, bestScore, bestChance)
end

local function Activate(base, skill, excluded, n)
    local c = candidates[n]
    while c and (c.trainAt or 0) <= base do
        if not excluded[c] then active[#active + 1] = c end
        n = n + 1
        c = candidates[n]
    end
    local i = 1
    while active[i] do
        if active[i].grey <= skill then
            active[i] = active[#active]
            active[#active] = nil
        else
            i = i + 1
        end
    end
    return n
end

local function Pick(skill, excluded, current)
    local best, bestScore, bestChance
    for _, c in ipairs(active) do
        local chance = SkillUps.Chance(skill, c.yellow, c.grey)
        local score = Score(c, chance)
        if not best or Better(c, score, chance, best, bestScore, bestChance) then
            best, bestScore, bestChance = c, score, chance
        end
    end
    if current and current ~= best and not excluded[current] then
        local chance = SkillUps.Chance(skill, current.yellow, current.grey)
        if chance > 0 and Keep(current, Score(current, chance), chance, best, bestScore, bestChance) then
            return current, chance
        end
    end
    return best, bestChance
end

local function NextRank(cap)
    for _, rank in ipairs(gate.ranks or none) do
        if rank.cap > cap then return rank end
    end
end

local function RankCost(rank)
    if rank.cost then return rank.cost end
    for _, v in ipairs(rank.vendors or none) do
        if ns.RecipeFinder.ForMe(v[NPC_FACTION]) and v[NPC_PRICE] then return v[NPC_PRICE] end
    end
    return 0
end

local function Steps(run, count)
    count = count + 1
    local step = run.steps[count] or {}
    run.steps[count] = step
    return step, count
end

local function Run(from, to, modifier, excluded, run)
    run = run or { steps = {}, trained = {} }
    run.reach, run.crafts, run.total, run.priced = from, 0, 0, true
    wipe(run.trained)
    local step, count, cap, n = nil, 0, gate.cap or to, 1
    wipe(active)
    for skill = from, to - 1 do
        if skill >= cap then
            local rank = NextRank(cap)
            if not rank then break end
            step, count = Steps(run, count)
            step.c, step.rank, step.from, step.to, step.expected, step.band = nil, rank, skill, skill, 0, nil
            step = nil
            cap = rank.cap
        end
        n = Activate(skill, skill + modifier, excluded, n)
        local c, chance = Pick(skill + modifier, excluded, step and step.c)
        if not c then break end
        if not step or step.c ~= c then
            local _, band = SkillUps.Chance(skill + modifier, c.yellow, c.grey)
            step, count = Steps(run, count)
            step.c, step.rank, step.from, step.expected, step.band = c, nil, skill, 0, band
        end
        step.expected = step.expected + 1 / chance
        step.to = skill + 1
        run.reach = skill + 1
    end
    if count > 0 and run.steps[count].rank then count = count - 1 end
    for i = #run.steps, count + 1, -1 do run.steps[i] = nil end
    for _, s in ipairs(run.steps) do
        if s.rank then
            s.count, s.info, s.r, s.trainAt = 0, nil, nil, nil
            s.cost = RankCost(s.rank)
            run.total = run.total + s.cost
        else
            s.count = math.ceil(s.expected)
            s.info, s.r, s.trainAt = s.c.info, s.c.r, s.c.trainAt
            s.cost = s.c.net and s.c.net * s.count
            run.crafts = run.crafts + s.count
            if s.cost then run.total = run.total + s.cost else run.priced = false end
            if s.c.r and not s.c.known and not run.trained[s.c] then
                run.trained[s.c] = true
                run.total = run.total + s.c.train
            end
        end
    end
    if not run.priced then run.total = nil end
    return run
end

local function Beats(a, b)
    if a.reach ~= b.reach then return a.reach > b.reach end
    if a.total and b.total then return a.total < b.total end
    return a.crafts < b.crafts
end

local function ByStart(a, b)
    local x, y = a.trainAt or 0, b.trainAt or 0
    if x ~= y then return x < y end
    return a.id < b.id
end

local function Optimise(from, to, modifier)
    table.sort(candidates, ByStart)
    local excluded = {}
    local best = Run(from, to, modifier, excluded)
    local scratch
    local changed = true
    while changed do
        changed = false
        for c in pairs(best.trained) do
            excluded[c] = true
            local without = Run(from, to, modifier, excluded, scratch)
            if Beats(without, best) then
                scratch, best, changed = best, without, true
                break
            end
            scratch = without
            excluded[c] = nil
        end
    end
    return best
end

local function Add(enchanting, id, yellow, grey, info, r, train, trainAt)
    candidates[#candidates + 1] = { id = id, yellow = yellow, grey = grey, net = Prices.NetCost(id, enchanting),
        info = info, r = r, train = train, trainAt = trainAt }
end

local function SellerPrice(r)
    local best
    for _, v in ipairs(r.vendors or none) do
        local price = v[NPC_PRICE]
        if price and ns.RecipeFinder.ForMe(v[NPC_FACTION]) and (not best or price < best) then best = price end
    end
    for _, v in ipairs(r.sellers or none) do
        local price = v[SELLER_PRICE]
        if price and ns.RecipeFinder.ForMe(v[SELLER_FACTION]) and (not best or price < best) then best = price end
    end
    return best
end

local function AuctionPrice(item)
    local price = item and ns.AuctionPrice and ns.AuctionPrice(item)
    local count = price and ns.AuctionListed and ns.AuctionListed(item)
    if count and count >= Prices.LISTED_ENOUGH then return price end
end

local function BuyPrice(r)
    local vendor = r.source == VENDOR and not r.rep and SellerPrice(r)
    local auction = AuctionPrice(r.recipe)
    if vendor and auction then return math.min(vendor, auction), auction < vendor end
    if vendor then return vendor, false end
    if auction then return auction, true end
end

local function AddData(r, base, train, known, pending)
    local need = ns.RecipeFinder.Skill(r)
    local net, waiting = Prices.DataNetCost(r.spell, r.item)
    if waiting then pending[#pending + 1] = waiting end
    candidates[#candidates + 1] = { id = r.spell, yellow = r.yellow, grey = r.grey, net = net, r = r, train = train,
        trainAt = not known and need > base and need or nil, known = known }
    return candidates[#candidates]
end

local function Starter(r, has)
    return not has and r.source == UNKNOWN and r.skill == FIRST_SKILL
end

local function CollectData(data, base, skill, has, buy, pending)
    wipe(candidates)
    local out = P.CharacterData(LEFT_OUT) or none
    local finder = ns.RecipeFinder
    local leftOut = {}
    for _, r in ipairs(data.recipes) do
        if out[r.spell] then
            leftOut[#leftOut + 1] = r.spell
        elseif r.yellow and r.yellow <= r.grey and r.grey > skill and not Cooldowns[r.spell]
            and (not r.spec or C_SpellBook.IsSpellKnown(r.spec)) then
            if Starter(r, has) or finder.Learned(r.spell) then
                AddData(r, base, 0, true, pending)
            elseif r.source == TRAINER then
                AddData(r, base, finder.Cost(r) or 0, false, pending)
            elseif buy then
                local price, auction = BuyPrice(r)
                if price then AddData(r, base, price, false, pending).bought = auction and "ah" or "vendor" end
            end
        end
    end
    return leftOut
end

local function Collect(profID, skill, later, enchanting, skipped)
    wipe(candidates)
    wipe(listed)
    local out = P.CharacterData(LEFT_OUT) or none
    for _, cat in ipairs(Entries.Learned()) do
        for _, info in ipairs(cat.recipes) do
            local id = info.recipeID
            local _, yellow, grey = SkillUps.Range(id, info.maxTrivialLevel)
            if out[id] then
                skipped[#skipped + 1] = id
                listed[id] = true
            elseif yellow and grey > skill and not Cooldowns[id] then
                Add(enchanting, id, yellow, grey, info)
            end
        end
    end
    local finder = ns.RecipeFinder
    for _, r in ipairs(Entries.Unlearned()) do
        if r.source == TRAINER and not out[r.spell] and r.yellow and r.yellow <= r.grey and r.grey > skill
            and not Cooldowns[r.spell] then
            local status = finder.Status(r)
            if status == READY then
                Add(enchanting, r.spell, r.yellow, r.grey, nil, r, finder.Cost(r) or 0)
            elseif status == LATER and later then
                Add(enchanting, r.spell, r.yellow, r.grey, nil, r, finder.Cost(r) or 0, finder.Skill(r))
            end
        end
    end
    local data = ns.RecipeData[profID]
    for _, r in ipairs(data and data.recipes or none) do
        if out[r.spell] and not listed[r.spell] then
            skipped[#skipped + 1] = r.spell
            listed[r.spell] = true
        end
    end
end

local function Changed(prof, later, enchanting)
    local scan = ns.AuctionScanTime and ns.AuctionScanTime() or 0
    local recipes, unlearned = Entries.Count(), #Entries.Unlearned()
    if cached and last.id == prof.id and last.skill == prof.skill and last.max == prof.max
        and last.modifier == prof.modifier and last.recipes == recipes and last.unlearned == unlearned
        and last.scan == scan and last.later == later and last.enchanting == enchanting then
        return false
    end
    last.id, last.skill, last.max, last.modifier = prof.id, prof.skill, prof.max, prof.modifier
    last.recipes, last.unlearned, last.scan, last.later = recipes, unlearned, scan, later
    last.enchanting = enchanting
    return true
end

function Plan.Get()
    local prof = R.Profession()
    if not prof then return nil end
    local later = S.Get("skillUpPlanLater")
    local enchanting = S.Get("skillUpPlanBest") and (P.DisenchantDeals.Skill() or 0) or nil
    if not Changed(prof, later, enchanting) then return cached end
    local plan
    if prof.skill >= prof.max then
        plan = { from = prof.skill, to = prof.max, steps = {}, reach = prof.skill, crafts = 0, total = 0,
            priced = true, trained = {}, atCap = true, leftOut = {} }
    else
        local skipped = {}
        Collect(prof.id, prof.skill + prof.modifier, later, enchanting, skipped)
        plan = Optimise(prof.skill, prof.max, prof.modifier)
        plan.from, plan.to, plan.leftOut = prof.skill, prof.max, skipped
        wipe(candidates)
    end
    cached = plan
    return plan
end

local function Yours(line)
    slots[1], slots[2], slots[3], slots[4], slots[5], slots[6] = GetProfessions()
    for i = 1, PROFESSION_SLOTS do
        if slots[i] then
            local info = { GetProfessionInfo(slots[i]) }
            if info[LINE_INDEX] == line then
                return info[SKILL_INDEX] or FIRST_SKILL, info[CAP_INDEX] or APPRENTICE_CAP, info[MODIFIER_INDEX] or 0
            end
        end
    end
end

function Plan.Full(line)
    local data = ns.RecipeData[line]
    if not (data and #data.ranks > 0) then return nil end
    local skill, max, modifier = Yours(line)
    local has = skill ~= nil
    if not has then skill, max, modifier = FIRST_SKILL, APPRENTICE_CAP, 0 end
    local top = data.ranks[#data.ranks].cap
    local pending = {}
    local leftOut = CollectData(data, skill, skill + modifier, has, S.Get("skillUpPlanBuy"), pending)
    gate.cap, gate.ranks = max, data.ranks
    local plan = Optimise(skill, top, modifier)
    gate.cap, gate.ranks = nil, nil
    wipe(candidates)
    plan.from, plan.to, plan.max, plan.line, plan.has = skill, top, max, line, has
    plan.leftOut, plan.pending, plan.atCap = leftOut, pending, skill >= top
    return plan
end

function Plan.Invalidate()
    cached = nil
end

function Plan.LeaveOut(id)
    P.CharacterData(LEFT_OUT, true)[id] = true
    cached = nil
end

function Plan.PutBack(id)
    local out = P.CharacterData(LEFT_OUT)
    if out then out[id] = nil end
    cached = nil
end

function Plan.Doable(plan)
    for i, step in ipairs(plan.steps) do
        if step.trainAt then return i - 1 end
    end
    return #plan.steps
end

function Plan.NeedsTraining(plan)
    for i = 1, Plan.Doable(plan) do
        if plan.steps[i].r then return true end
    end
    return false
end
