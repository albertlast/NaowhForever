-- DeclineRequests.lua: Decline Requests, duels and party invites turned down before their popup asks.
local ns = _G.NaowhForever

local S = ns.QoLSettings

local events = CreateFrame("Frame")

local function On()
    return S.Get("enabled") and S.Get("declineRequests") and not ns.GamepadStandDown()
end

local function BattleNetFriend(name)
    local short = name:match("^[^-]+")
    for i = 1, BNGetNumFriends() do
        for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) do
            local game = C_BattleNet.GetFriendGameAccountInfo(i, j)
            if game and game.isOnline and game.wowProjectID == WOW_PROJECT_ID and game.characterName == short then
                return true
            end
        end
    end
    return false
end

local function Allowed(name, guid)
    if not S.Get("declineAllowKnown") then return false end
    if type(guid) == "string" and guid ~= "" and not issecretvalue(guid)
        and (C_FriendList.IsFriend(guid) or C_BattleNet.GetGameAccountInfoByGUID(guid)) then
        return true
    end
    name = Ambiguate(name, "none")
    if C_FriendList.GetFriendInfo(name) or not guid and BattleNetFriend(name) then return true end
    return IsInGuild() and C_GuildInfo.MemberExistsByName(name)
end

local function OnEvent(_, event, name, isTank, isHealer, isDamage, _, _, _, guid)
    if event == "DUEL_REQUESTED" then
        if not S.Get("declineDuels") or Allowed(name) then return end
        CancelDuel()
        StaticPopup_Hide("DUEL_REQUESTED")
    else
        if not S.Get("declineInvites") or isTank or isHealer or isDamage or Allowed(name, guid) then return end
        DeclineGroup()
        StaticPopup_Hide("PARTY_INVITE")
    end
end

local function Apply()
    events:UnregisterAllEvents()
    if not On() then return end
    events:RegisterEvent("DUEL_REQUESTED")
    events:RegisterEvent("PARTY_INVITE_REQUEST")
end

events:SetScript("OnEvent", OnEvent)

hooksecurefunc(S, "Set", function(key)
    if key == "enabled" or key == "declineRequests" then Apply() end
end)
ns.OnApply(Apply)

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", Apply)

ns.Shared.Settings.Page("QoL/Questing & Group", S):Card({
    id = "declineRequests", name = "Decline Requests", order = 27, switch = "declineRequests",
    switchWhy = ns.GamepadWhy,
    help = "Turns down duels and party invites before their popup asks. Trades, guild invites and chat "
        .. "channel invites have the game's own Block options in Options > Social.",
    rows = {
        { key = "declineDuels", label = "Decline Duels", toggle = true },
        { key = "declineInvites", label = "Decline Party Invites", toggle = true,
          help = "Invites from a group you signed up to in the Group Finder still come through." },
        { key = "declineAllowKnown", label = "Allow Friends and Guild", toggle = true,
          help = "Duels and invites from your friends, Battle.net friends and guild still come through." },
    },
})
