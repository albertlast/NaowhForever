-- MacroRanks.lua: the rank a macro casts each spell at, by lower-case name, read from its cast lines: Frostbolt(Rank 3) is 3, a plain Frostbolt the best rank (ns.Shared.MacroRanks).
local ns = _G.NaowhForever

local LINE = "[^\n]+"
local COMMAND = "^%s*(/%S+)%s+(.+)$"
local CONDITIONS = "%b[]"
local RESET = "reset=%S+"
local SPELLS = "[^;,]+"
local SPELL = "^%s*!?(.-)%s*$"
local RANKED = "^(.-)%s*%(([^%)]*)%)$"
local CAST_COMMANDS = { "CAST", "USE", "CASTSEQUENCE", "CASTRANDOM", "USERANDOM" }
local BEST = math.huge

local casts

local function Casts()
    if casts then return casts end
    casts = {}
    for _, command in ipairs(CAST_COMMANDS) do
        local i = 1
        while _G["SLASH_" .. command .. i] do
            casts[_G["SLASH_" .. command .. i]:lower()] = true
            i = i + 1
        end
    end
    return casts
end

local function Add(ranks, spell)
    local name, text = spell:match(RANKED)
    local rank = BEST
    if name then rank = tonumber(text:match("%d+")) else name = spell end
    if not rank or name == "" then return end
    name = name:lower()
    if rank > (ranks[name] or 0) then ranks[name] = rank end
end

function ns.Shared.MacroRanks(body)
    local ranks = {}
    for line in body:gmatch(LINE) do
        local command, args = line:match(COMMAND)
        if command and Casts()[command:lower()] then
            args = args:gsub(CONDITIONS, ""):gsub(RESET, "")
            for part in args:gmatch(SPELLS) do Add(ranks, part:match(SPELL)) end
        end
    end
    return ranks
end
