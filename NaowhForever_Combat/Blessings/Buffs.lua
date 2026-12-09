-- Buffs.lua: who has which blessing and for how long, who is in range, and who a class button blesses next.
local ns = _G.NaowhForever

local B = ns.Blessings
local Secret, Store, Assigned, HighestKnown, CanCastGreater = B.Secret, B.Store, B.Assigned, B.HighestKnown, B.CanCastGreater
local BY_KEY, FAMILY, GREATER = B.BY_KEY, B.FAMILY, B.GREATER

local EXPIRING = 300
local MAX_AURAS = 40
local MINUTE = 60

local function CastSpell(key, members)
    local entry = BY_KEY[key]
    local greater = CanCastGreater() and HighestKnown(entry.greater)
    if greater then
        for _, member in ipairs(members) do
            if Assigned(member) ~= key then greater = nil break end
        end
    end
    return greater or HighestKnown(entry.ranks)
end

local memoAt, soonest
local memo, scratch = {}, {}

local function BeginAuraMemo()
    memoAt, soonest = GetTime(), math.huge
    for _, seen in pairs(memo) do seen.stale = true end
end

local function EndAuraMemo()
    memoAt = nil
    return soonest
end

local function Track(has, left)
    if memoAt and left and left > 0 then soonest = math.min(soonest, memoAt + left % MINUTE) end
    return has, left
end

local function Found(v)
    if v == true then return true end
    return Track(true, v - GetTime())
end

local function BuffState(unit, key)
    if C_Secrets.ShouldAurasBeSecret() then
        if B.HiddenAuras() then return Track(B.Remembered(unit, key)) end
        return nil
    end
    local seen
    if memoAt and memoAt == GetTime() then
        seen = memo[unit]
        if not seen then seen = {}; memo[unit] = seen end
        if seen.stale then wipe(seen) end
    else
        wipe(scratch)
        seen = scratch
    end
    local v = seen[key]
    if v then return Found(v) end
    if seen.ended == "none" then return false end
    if seen.ended then return nil end
    for i = seen.next or 1, MAX_AURAS do
        local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
        if not aura then seen.ended = "none" return false end
        local id = aura.spellId
        if Secret(id) then seen.ended = "secret" return nil end
        local family = FAMILY[id]
        if family and seen[family] == nil then
            local expires = aura.expirationTime
            seen[family] = (Secret(expires) or not expires or expires == 0) and true or expires
        end
        if family and family == key then
            seen.next = i + 1
            return Found(seen[family])
        end
    end
    seen.ended = "none"
    return false
end

local function InRange(member, spell)
    if member.guid == UnitGUID("player") then return true end
    local inRange = C_Spell.IsSpellInRange(spell, member.unit)
    if Secret(inRange) then return nil end
    return inRange
end

local function WaitedFor(members, spell)
    if not B.Settings.Get("blessWait") then return true end
    for _, member in ipairs(members) do
        if UnitIsConnected(member.unit) and not UnitIsDeadOrGhost(member.unit) and InRange(member, spell) == false then
            return false
        end
    end
    return true
end

local function ByUrgency(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.left < b.left
end

local function CountDue(list)
    local due = 0
    for _, entry in ipairs(list) do if entry.rank < 2 then due = due + 1 end end
    return due
end

local function Survey(members)
    local s = { missing = 0, reachable = false, missingNear = 0, expiringNear = 0, classDue = 0,
        classMissing = 0, queue = {}, singles = {} }
    local rank, left
    local queue = s.queue
    local players = Store().players
    local spells, singles = {}, {}
    local live = not C_Secrets.ShouldAurasBeSecret()
    for _, member in ipairs(members) do
        local key = Assigned(member)
        if key and spells[key] == nil then
            local cast = CastSpell(key, members)
            singles[key] = HighestKnown(BY_KEY[key].ranks)
            if cast and GREATER[cast] and not WaitedFor(members, cast) then cast = singles[key] end
            spells[key] = cast or false
        end
        local spell = key and spells[key]
        if spell and UnitIsConnected(member.unit) and not UnitIsDeadOrGhost(member.unit) then
            local has, remaining = BuffState(member.unit, key)
            if live and has ~= nil then B.NoteState(member.guid, key, has, remaining) end
            if has == false then
                s.missing = s.missing + 1
                s.shortest = 0
            elseif remaining and (not s.shortest or remaining < s.shortest) then
                s.shortest = remaining
            end
            local range = UnitIsVisible(member.unit) and InRange(member, spell)
            local r = not has and 0 or (remaining and remaining < EXPIRING and 1 or 2)
            local l = remaining or math.huge
            if has ~= nil and range ~= false then
                s.reachable = true
                if range == true and r < 2 and member.targetable then
                    if r == 0 then s.missingNear = s.missingNear + 1 else s.expiringNear = s.expiringNear + 1 end
                    if not players[member.guid] then
                        s.classDue = s.classDue + 1
                        if r == 0 then s.classMissing = s.classMissing + 1 end
                    end
                end
                if member.targetable then
                    queue[#queue + 1] = { names = member.names, spell = spell, rank = r, left = l }
                    if not s.target or r < rank or (r == rank and l < left) then
                        s.target, s.spell, rank, left = member, spell, r, l
                    end
                end
            end
            local single = singles[key]
            if single and has ~= nil and member.targetable then
                local near = range
                if single ~= spell then near = UnitIsVisible(member.unit) and InRange(member, single) end
                if near ~= false then s.singles[#s.singles + 1] = { names = member.names, spell = single, rank = r, left = l } end
            end
        end
    end
    local keep = B.Settings.Get("blessRespect") and 0 or 1
    table.sort(s.singles, ByUrgency)
    for i = #s.singles, math.max(CountDue(s.singles), keep) + 1, -1 do s.singles[i] = nil end
    table.sort(queue, ByUrgency)
    local due = CountDue(queue)
    if GREATER[queue[1] and queue[1].spell] then due = math.min(due, 1) end
    for i = #queue, math.max(due, keep) + 1, -1 do queue[i] = nil end
    if due == 0 and keep == 0 then s.target = nil end
    s.rank, s.left = rank, left
    s.blessed = s.missing == 0 and s.shortest ~= nil and s.shortest >= EXPIRING
    return s
end

local function CombatSurvey(members)
    local s = { missing = 0, classDue = 0, classMissing = 0, near = 0 }
    local players = Store().players
    for _, member in ipairs(members) do
        local key = Assigned(member)
        local has, remaining, dead = nil, nil, UnitIsDeadOrGhost(member.unit)
        if key and member.targetable and (Secret(dead) or not dead) then has, remaining = B.Remembered(member.unit, key) end
        if has == false then
            s.missing = s.missing + 1
            s.shortest = 0
        elseif remaining and (not s.shortest or remaining < s.shortest) then
            s.shortest = remaining
        end
        local due = has == false or (remaining and remaining < EXPIRING)
        if due then
            s.near = s.near + 1
            if not players[member.guid] then
                s.classDue = s.classDue + 1
                if has == false then s.classMissing = s.classMissing + 1 end
            end
        end
    end
    return s
end

local function Due(member, key, spell)
    if not (spell and UnitIsConnected(member.unit) and not UnitIsDeadOrGhost(member.unit)
        and UnitIsVisible(member.unit) and InRange(member, spell) ~= false) then return end
    local has, remaining = BuffState(member.unit, key)
    if has == false then return 0, 0 end
    if has and remaining and remaining < EXPIRING then return 1, remaining end
end

B.CastSpell = CastSpell
B.BeginAuraMemo, B.EndAuraMemo = BeginAuraMemo, EndAuraMemo
B.BuffState = BuffState
B.ByUrgency = ByUrgency
B.Survey = Survey
B.CombatSurvey = CombatSurvey
B.WaitedFor = WaitedFor
B.Due = Due
