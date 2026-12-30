--[[
    neoJailbreak
    Copyright (c) 2026 KiwifruitDev
    https://github.com/KiwifruitDev/neoJailbreak
    
    Jailbreak 7
    Copyright (c) 2014 Casual Bananas
    https://github.com/casualbananas/jailbreak-game

    This gamemode is derived from the original Jailbreak 7.
    See LICENSE for copyright attribution and licensing information.
]]--

-- This XP system was written by muffin :3 for Source Karts: Deluxe
-- They gave me permision to include it as a neoJailbreak component
-- ^ Ask for permission before using in any other projects ^
-- https://www.ashiibox.space/

JB.Util.XP = JB.Util.XP or {}

util.AddNetworkString("JB.XPGain")
util.AddNetworkString("JB.XPAnimationDone")
util.AddNetworkString("JB.XPLevelUpChat")

for _, path in ipairs({
    "sound/sourcekartsdeluxe/ui/xp/start.wav",
    "sound/sourcekartsdeluxe/ui/xp/blip.wav",
    "sound/sourcekartsdeluxe/ui/xp/levelup.wav",
}) do
    if file.Exists(path, "GAME") then
        resource.AddFile(path)
    end
end

local XP_MULTIPLIER = CreateConVar(
    "jb_xp_multiplier",
    "1",
    {FCVAR_ARCHIVE},
    "Global multiplier applied to XP awards.",
    0,
    100
)

local function ValidXPPlayer(ply)
    return IsValid(ply) and ply:IsPlayer() and not ply:IsBot()
end

local function IsRoundActiveState()
    return JB.State == STATE_SETUP or JB.State == STATE_PLAYING or JB.State == STATE_LASTREQUEST
end

local function IsRoundTeam(teamID)
    return teamID == TEAM_GUARD or teamID == TEAM_PRISONER
end

local PASSIVE_XP_INTERVAL = 10 * 60
local PASSIVE_XP_AMOUNT = 100
local ROUND_XP_PARTICIPATION = 50
local ROUND_XP_KILL = 25
local ROUND_XP_WIN = 100
local ROUND_XP_WARDEN = 50

local pendingLevelAnnouncements = setmetatable({}, {__mode = "k"})
local roundEarned = setmetatable({}, {__mode = "k"})
local passiveEarned = setmetatable({}, {__mode = "k"})

local function GetXPTypeOrder()
    return {JB.Util.XP.Types.GUARD, JB.Util.XP.Types.PRISONER}
end

local function LevelAnnouncementTimerName(ply, xpType)
    return "XPLevelAnnouncement_" .. tostring(ply:UserID() or 0) .. "_" .. tostring(xpType)
end

local function GetPendingLevelAnnouncements(ply, xpType)
    local playerPending = pendingLevelAnnouncements[ ply ]
    if not playerPending then
        playerPending = {}
        pendingLevelAnnouncements[ ply ] = playerPending
    end

    local pending = playerPending[ xpType ]
    if not pending then
        pending = {}
        playerPending[ xpType ] = pending
    end

    return pending
end

local function BroadcastLevelAnnouncement(ply, xpType, level)
    if not ValidXPPlayer(ply) then return false end

    net.Start("JB.XPLevelUpChat")
        net.WriteEntity(ply)
        net.WriteString(tostring(ply:Name() or "Player"))
        net.WriteString(xpType)
        net.WriteUInt(math.Clamp(math.floor(tonumber(level) or 1), 1, JB.Util.XP.MaxLevel), 9)
    net.Broadcast()

    return true
end

local function QueueLevelAnnouncement(ply, xpType, beforeLevel, afterLevel)
    if not ValidXPPlayer(ply) then return end

    xpType = JB.Util.XP:NormalizeType(xpType, ply)
    beforeLevel = math.Clamp(math.floor(tonumber(beforeLevel) or 1), 1, JB.Util.XP.MaxLevel)
    afterLevel = math.Clamp(math.floor(tonumber(afterLevel) or beforeLevel), 1, JB.Util.XP.MaxLevel)
    if afterLevel <= beforeLevel then return end

    local pending = GetPendingLevelAnnouncements(ply, xpType)
    table.insert(pending, {
        before = beforeLevel,
        after = afterLevel,
   })

    timer.Create(LevelAnnouncementTimerName(ply, xpType), 90, 1, function()
        if not ValidXPPlayer(ply) then return end

        local playerPending = pendingLevelAnnouncements[ ply ]
        local remaining = playerPending and playerPending[ xpType ]
        if not remaining or #remaining <= 0 then return end

        local final = remaining[ #remaining ]
        BroadcastLevelAnnouncement(ply, xpType, final.after)

        playerPending[ xpType ] = nil
        if next(playerPending) == nil then
            pendingLevelAnnouncements[ ply ] = nil
        end
    end)
end

local function CompleteLevelAnnouncements(ply, xpType, displayedLevel)
    if not ValidXPPlayer(ply) then return end

    local playerPending = pendingLevelAnnouncements[ ply ]
    local pending = playerPending and playerPending[ xpType ]
    if not pending or #pending <= 0 then return end

    displayedLevel = math.Clamp(math.floor(tonumber(displayedLevel) or 1), 1, JB.Util.XP.MaxLevel)

    local finalLevel = nil
    local removeCount = 0

    for _, record in ipairs(pending) do
        if record.after > displayedLevel then break end

        removeCount = removeCount + 1
        finalLevel = record.after
    end

    if not finalLevel then return end

    for _ = 1, removeCount do
        table.remove(pending, 1)
    end

    BroadcastLevelAnnouncement(ply, xpType, finalLevel)

    if #pending <= 0 then
        playerPending[ xpType ] = nil
        timer.Remove(LevelAnnouncementTimerName(ply, xpType))

        if next(playerPending) == nil then
            pendingLevelAnnouncements[ ply ] = nil
        end
    end
end

net.Receive("JB.XPAnimationDone", function(_, ply)
    if not ValidXPPlayer(ply) then return end

    local xpType = net.ReadString()
    local displayedLevel = net.ReadUInt(9)
    CompleteLevelAnnouncements(ply, JB.Util.XP:NormalizeType(xpType, ply), displayedLevel)
end)

hook.Add("PlayerDisconnected", "JB.XP.Cleanup", function(ply)
    pendingLevelAnnouncements[ ply ] = nil
    roundEarned[ ply ] = nil
    passiveEarned[ ply ] = nil

    for _, xpType in ipairs(GetXPTypeOrder()) do
        timer.Remove(LevelAnnouncementTimerName(ply, xpType))
    end
end)

function JB.Util.XP:GetMultiplier(options)
    options = istable(options) and options or {}

    if options.ignore_multiplier == true or options.ignoreMultiplier == true then
        return 1
    end

    local multiplier = math.max(tonumber(XP_MULTIPLIER:GetFloat()) or 1, 0)
    local localMultiplier = tonumber(options.multiplier) or 1

    return math.max(multiplier * localMultiplier, 0)
end

function JB.Util.XP:ApplyXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false end

    options = istable(options) and options or {}
    local xpType = self:NormalizeType(options.xp_type or options.xpType, ply)
    options.xp_type = xpType

    local xpState = ply._XP
    if not istable(xpState) then
        xpState = {}
        ply._XP = xpState
    end

    local levelState = ply._XPLevel
    if not istable(levelState) then
        levelState = {}
        ply._XPLevel = levelState
    end

    local oldXP = self:NormalizeXP(ply:GetXP(xpType))
    local oldLevel = self:GetLevelFromXP(oldXP)
    local newXP = self:NormalizeXP(amount)
    local newLevel = self:GetLevelFromXP(newXP)

    xpState[ xpType ] = newXP
    levelState[ xpType ] = newLevel

    ply:SetNWInt(self.XP_NW[ xpType ], newXP)
    ply:SetNWInt(self.LEVEL_NW[ xpType ], newLevel)

    if options.silent == true then
        return true, newXP, oldXP, newLevel, oldLevel
    end

    if newXP ~= oldXP then
        hook.Run("XPChanged", ply, oldXP, newXP, reason or "unknown", options, xpType)
    end

    if newLevel ~= oldLevel then
        hook.Run("XPLevelChanged", ply, oldLevel, newLevel, oldXP, newXP, reason or "unknown", options, xpType)

        if newLevel > oldLevel then
            hook.Run("XPLevelUp", ply, oldLevel, newLevel, oldXP, newXP, reason or "unknown", options, xpType)
        end
    end

    return true, newXP, oldXP, newLevel, oldLevel
end

function JB.Util.XP:SetXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    options = istable(options) and options or {}
    local xpType = self:NormalizeType(options.xp_type or options.xpType, ply)
    options.xp_type = xpType
    reason = tostring(reason or "set")

    local before = ply:GetXP(xpType)
    local beforeLevel = ply:GetXPLevel(xpType)
    local after = self:NormalizeXP(amount)

    if before == after then
        return true, 0, before, after, beforeLevel, beforeLevel
    end

    local success, appliedXP, _, afterLevel = self:ApplyXP(ply, after, reason, options)
    if success ~= true then return false, "apply_failed" end

    return true, appliedXP - before, before, appliedXP, beforeLevel, afterLevel
end

local function GetPopupLabel(reason, options)
    options = istable(options) and options or {}

    local label = string.Trim(tostring(options.batch_label or options.batchLabel or ""))
    if label ~= "" then
        return string.sub(label, 1, 48)
    end

    return string.sub(string.gsub(tostring(reason or "XP EARNED"), "_", " "), 1, 48)
end

local function SendGainPopup(ply, before, after, beforeLevel, afterLevel, reason, options)
    if not ValidXPPlayer(ply) then return end
    if options and (options.no_popup == true or options.noPopup == true) then return end

    local gained = math.max(JB.Util.XP:NormalizeXP(after) - JB.Util.XP:NormalizeXP(before), 0)
    if gained <= 0 then return end

    local xpType = JB.Util.XP:NormalizeType(options and (options.xp_type or options.xpType), ply)

    net.Start("JB.XPGain")
        net.WriteUInt(JB.Util.XP:NormalizeXP(before), 24)
        net.WriteUInt(JB.Util.XP:NormalizeXP(after), 24)
        net.WriteUInt(math.Clamp(math.floor(tonumber(beforeLevel) or 1), 1, JB.Util.XP.MaxLevel), 9)
        net.WriteUInt(math.Clamp(math.floor(tonumber(afterLevel) or 1), 1, JB.Util.XP.MaxLevel), 9)
        net.WriteString(GetPopupLabel(reason, options))
        net.WriteString(xpType)
    net.Send(ply)
end

function JB.Util.XP:AddXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    options = istable(options) and options or {}
    local xpType = self:NormalizeType(options.xp_type or options.xpType, ply)
    options.xp_type = xpType

    if ply.AFK and options.allow_afk ~= true then
        return false, "afk"
    end

    local baseAmount = math.floor(tonumber(amount) or 0)
    if baseAmount <= 0 then return false, "invalid_amount" end

    local multiplier = self:GetMultiplier(options)
    local finalAmount = math.floor(baseAmount * multiplier + 0.5)
    if finalAmount <= 0 then return false, "zero_after_multiplier" end

    options.base_xp = baseAmount
    options.final_xp = finalAmount
    options.applied_multiplier = multiplier

    local success, delta, before, after, beforeLevel, afterLevel = self:SetXP(
        ply,
        ply:GetXP(xpType) + finalAmount,
        reason or "award",
        options
   )

    if success == true and (tonumber(delta) or 0) > 0 then
        if afterLevel > beforeLevel then
            QueueLevelAnnouncement(ply, xpType, beforeLevel, afterLevel)
        end

        SendGainPopup(ply, before, after, beforeLevel, afterLevel, reason or "award", options)
    end

    return success, delta, before, after, beforeLevel, afterLevel
end


-- hidden anti-farm stuff

local rollingBuckets = setmetatable({}, {__mode = "k"})

local function GetRollingBucket(ply, key)
    local playerBuckets = rollingBuckets[ ply ]
    if not playerBuckets then
        playerBuckets = {}
        rollingBuckets[ ply ] = playerBuckets
    end

    key = tostring(key or "default")
    playerBuckets[ key ] = playerBuckets[ key ] or {}
    return playerBuckets[ key ]
end

local function GetWindowedGrant(ply, amount, bucketKey, cap, windowSeconds, now)
    local bucket = GetRollingBucket(ply, bucketKey)
    local used = 0

    now = tonumber(now) or CurTime()

    for i = #bucket, 1, -1 do
        local entry = bucket[i]
        if not entry or (now - (entry.time or 0)) >= windowSeconds then
            table.remove(bucket, i)
        else
            used = used + math.max(math.floor(tonumber(entry.amount) or 0), 0)
        end
    end

    return math.min(amount, math.max(cap - used, 0)), bucket, now
end

-- caps base xp inside a real rolling window, the global multiplier gets applied after this
function JB.Util.XP:AddWindowedXP(ply, amount, bucketKey, cap, windowSeconds, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    amount = math.max(math.floor(tonumber(amount) or 0), 0)
    cap = math.max(math.floor(tonumber(cap) or 0), 0)
    windowSeconds = math.max(tonumber(windowSeconds) or 0, 0)

    if amount <= 0 or cap <= 0 or windowSeconds <= 0 then
        return false, "invalid_limit"
    end

    local grant, bucket, now = GetWindowedGrant(ply, amount, bucketKey, cap, windowSeconds)
    if grant <= 0 then return false, "window_cap" end

    local success, delta = self:AddXP(ply, grant, reason, options)
    if success == true then
        table.insert(bucket, {time = now, amount = grant})
    end

    return success, delta, grant
end

function JB.Util.XP:AddOpponentLimitedXP(ply, opponent, amount, category, cap, windowSeconds, reason, options)
    if not ValidXPPlayer(opponent) then return false, "invalid_opponent" end

    local opponentID = opponent:SteamID64()
    if not opponentID or opponentID == "" then
        opponentID = opponent:SteamID() or tostring(opponent:EntIndex())
    end

    local key = "opponent:" .. tostring(category or "activity") .. ":" .. tostring(opponentID)
    return self:AddWindowedXP(ply, amount, key, cap, windowSeconds, reason, options)
end

-- per-round xp accumulates by reason and pays out separately when the round ends

local function GetRoundEarned(ply)
    local state = roundEarned[ ply ]
    if not state then
        state = {}
        roundEarned[ ply ] = state
    end

    return state
end

local function GetRoundTypeEntries(ply, xpType)
    local state = GetRoundEarned(ply)
    local entries = state[ xpType ]
    if not entries then
        entries = {}
        state[ xpType ] = entries
    end

    return entries
end

function JB.Util.XP:AddRoundXP(ply, amount, xpType, reason, label)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false, "invalid_amount" end

    xpType = self:NormalizeType(xpType, ply)
    reason = tostring(reason or "round")

    local entries = GetRoundTypeEntries(ply, xpType)
    local entry = nil

    for _, candidate in ipairs(entries) do
        if candidate.reason == reason then
            entry = candidate
            break
        end
    end

    if not entry then
        entry = {
            reason = reason,
            amount = 0,
            label = label or reason,
       }
        entries[#entries + 1] = entry
    elseif label then
        entry.label = label
    end

    entry.amount = self:NormalizeXP(entry.amount + amount)

    return true, entry.amount
end

function JB.Util.XP:ResetRoundXP()
    for ply in pairs(roundEarned) do
        roundEarned[ ply ] = nil
    end

    for ply in pairs(passiveEarned) do
        passiveEarned[ ply ] = nil
    end

    for _, ply in ipairs(player.GetAll()) do
        ply._JBPassiveXPTime = nil
        ply._JBPassiveXPType = nil
    end
end

local function GetRoundEligiblePlayers()
    local count = 0

    for _, ply in ipairs(player.GetHumans()) do
        if ValidXPPlayer(ply) and IsRoundTeam(ply:Team()) then
            count = count + 1
        end
    end

    return count
end

local function GetPopulationMultiplier(playerCount)
    -- more players in the round means a higher multiplier
    playerCount = math.max(math.floor(tonumber(playerCount) or 1), 1)
    return math.Clamp(1 + (playerCount - 1) * 0.05, 1, 2)
end

function JB.Util.XP:PayoutRoundXP(ply, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    local state = roundEarned[ ply ]
    if not state then return false, "nothing_pending" end

    roundEarned[ ply ] = nil
    options = istable(options) and options or {}

    local roundMultiplier = tonumber(options.multiplier) or 1
    if options.population_scale == true then
        roundMultiplier = roundMultiplier * GetPopulationMultiplier(GetRoundEligiblePlayers())
    end

    local awarded = 0

    for _, xpType in ipairs(GetXPTypeOrder()) do
        local entries = state[ xpType ]
        if entries then
            for _, entry in ipairs(entries) do
                local amount = self:NormalizeXP(entry.amount)
                local cap = tonumber(options.xp_cap)
                if cap ~= nil then
                    amount = math.min(amount, self:NormalizeXP(cap))
                end

                if amount > 0 then
                    self:AddXP(ply, amount, entry.reason, {
                        xp_type = xpType,
                        multiplier = roundMultiplier,
                        batch_label = entry.label,
                   })
                    awarded = awarded + 1
                end
            end
        end
    end

    return true, awarded
end

function JB.Util.XP:PayoutAllRoundXP(options)
    local players = {}

    for ply in pairs(roundEarned) do
        if ValidXPPlayer(ply) then
            players[#players + 1] = ply
        end
    end

    for _, ply in ipairs(players) do
        self:PayoutRoundXP(ply, options)
    end
end

local function SetLastRequestWinner(lrState, winner, winnerType)
    if not lrState or lrState.Winner then return end
    lrState.Winner = winner
    lrState.WinnerType = winnerType
end

local function GetLastRequestWinner(lrState)
    if not lrState then return nil end
    return lrState.Winner, lrState.WinnerType
end

local function TrackLastRequestDeath(victim)
    local lrState = JB.ThisRound and JB.ThisRound.LastRequest
    if not lrState or lrState.Winner then return end

    if victim == lrState.prisoner and ValidXPPlayer(lrState.guard) then
        SetLastRequestWinner(lrState, lrState.guard, JB.Util.XP.Types.GUARD)
    elseif victim == lrState.guard and ValidXPPlayer(lrState.prisoner) then
        SetLastRequestWinner(lrState, lrState.prisoner, JB.Util.XP.Types.PRISONER)
    end
end

local function AddPassiveXP(ply, xpType, amount)
    if not ValidXPPlayer(ply) or not JB.Util.XP:IsValidType(xpType) then return false end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false end

    local types = passiveEarned[ ply ]
    if not types then
        types = {}
        passiveEarned[ ply ] = types
    end

    types[ xpType ] = (types[ xpType ] or 0) + amount
    return true
end

hook.Add("PlayerInitialSpawn", "JB.XP.Initialize", function(ply)
    if not ValidXPPlayer(ply) then return end

    for _, xpType in ipairs(GetXPTypeOrder()) do
        JB.Util.XP:ApplyXP(ply, 0, "initialize", {silent = true, xp_type = xpType})
    end
end)

hook.Add("JailBreakRoundStart", "JB.XP.RoundStart", function()
    JB.Util.XP:ResetRoundXP()
end)

hook.Add("JailBreakClaimWarden", "JB.XP.TrackWarden", function(warden)
    if JB.ThisRound then
        JB.ThisRound.LastWarden = warden
    end
end)

hook.Add("PlayerDeath", "JB.XP.TrackLastRequestWinner", function(victim)
    if JB.State ~= STATE_LASTREQUEST then return end
    TrackLastRequestDeath(victim)
end)

hook.Add("PlayerDisconnected", "JB.XP.TrackLastRequestDisconnect", function(ply)
    if JB.State ~= STATE_LASTREQUEST then return end
    TrackLastRequestDeath(ply)
end)

hook.Add("PlayerDeath", "JB.XP.RoundKill", function(victim, _, killer)
    if not IsRoundActiveState() then return end
    if not ValidXPPlayer(victim) or not ValidXPPlayer(killer) then return end
    if victim == killer then return end
    if not IsRoundTeam(killer:Team()) or not IsRoundTeam(victim:Team()) then return end
    if killer:Team() == victim:Team() then return end

    local xpType = JB.Util.XP:GetTeamType(killer:Team())
    if not xpType then return end

    JB.Util.XP:AddRoundXP(killer, ROUND_XP_KILL, xpType, "round_kills", "KILLS")
end)

hook.Add("JailBreakRoundEnd", "JB.XP.RoundPayout", function()
    local winner = JB.ThisRound and JB.ThisRound.Winner
    local scriptday = JB:GetActiveScriptday()
    local scriptdayXP = scriptday and math.max(math.floor(tonumber(scriptday.XP) or 0), 0) or 0

    for _, teamID in ipairs({TEAM_PRISONER, TEAM_GUARD}) do
        local xpType = JB.Util.XP:GetTeamType(teamID)
        if xpType then
            for _, ply in ipairs(team.GetPlayers(teamID)) do
                if ValidXPPlayer(ply) then
                    JB.Util.XP:AddRoundXP(ply, ROUND_XP_PARTICIPATION, xpType, "round_participation", "ROUND FINISHED")

                    if scriptday or teamID == winner then
                        JB.Util.XP:AddRoundXP(ply, ROUND_XP_WIN, xpType, "round_win", "WIN BONUS")
                    end

                    if scriptday and scriptdayXP > 0 then
                        JB.Util.XP:AddRoundXP(ply, scriptdayXP, xpType, "scriptday", string.upper(scriptday.Name or "SCRIPTDAY"))
                    end
                end
            end
        end
    end

    local warden = JB.ThisRound and JB.ThisRound.LastWarden
    if ValidXPPlayer(warden) then
        JB.Util.XP:AddRoundXP(warden, ROUND_XP_WARDEN, JB.Util.XP.Types.GUARD, "warden_bonus", "WARDEN BONUS")
    end

    local lrState = JB.ThisRound and JB.ThisRound.LastRequest
    if lrState then
        local lrDef = JB.LastRequestTypes and JB.LastRequestTypes[ lrState.type ]
        if lrDef then
            local participationXP = math.max(math.floor(tonumber(lrDef:GetParticipationXP()) or 0), 0)
            local winningXP = math.max(math.floor(tonumber(lrDef:GetWinningXP()) or 0), 0)
            local lrPlayers = {
                {ply = lrState.prisoner, xpType = JB.Util.XP.Types.PRISONER},
                {ply = lrState.guard, xpType = JB.Util.XP.Types.GUARD},
           }

            for _, lrPlayer in ipairs(lrPlayers) do
                if ValidXPPlayer(lrPlayer.ply) and participationXP > 0 then
                    JB.Util.XP:AddRoundXP(lrPlayer.ply, participationXP, lrPlayer.xpType, "last_request", "LAST REQUEST")
                end
            end

            local winnerPly, winnerType = GetLastRequestWinner(lrState)
            if ValidXPPlayer(winnerPly) and winningXP > 0 then
                JB.Util.XP:AddRoundXP(winnerPly, winningXP, winnerType, "last_request_win", "LAST REQUEST WIN")
            end
        end
    end

    for ply, types in pairs(passiveEarned) do
        if ValidXPPlayer(ply) then
            for _, xpType in ipairs(GetXPTypeOrder()) do
                local amount = math.floor(tonumber(types[ xpType ]) or 0)
                if amount > 0 then
                    JB.Util.XP:AddRoundXP(ply, amount, xpType, "round_passive", "PASSIVE XP")
                end
            end
        end
    end

    for ply in pairs(passiveEarned) do
        passiveEarned[ ply ] = nil
    end

    JB.Util.XP:PayoutAllRoundXP({
        population_scale = true,
   })
end)

timer.Create("JB.XP.PassiveTimer", 1, 0, function()
    local roundActive = IsRoundActiveState() and #JB:GetTeamPlayers(TEAM_GUARD) >= 1 and #JB:GetTeamPlayers(TEAM_PRISONER) >= 1

    for _, ply in ipairs(player.GetHumans()) do
        local xpType = nil
        if roundActive and ValidXPPlayer(ply) and not ply.AFK then
            xpType = JB.Util.XP:GetTeamType(ply:Team())
        end

        if not xpType then
            if IsValid(ply) then
                ply._JBPassiveXPTime = nil
                ply._JBPassiveXPType = nil
            end

            continue
        end

        if ply._JBPassiveXPType ~= xpType then
            ply._JBPassiveXPType = xpType
            ply._JBPassiveXPTime = 0
        end

        ply._JBPassiveXPTime = (ply._JBPassiveXPTime or 0) + 1

        if ply._JBPassiveXPTime >= PASSIVE_XP_INTERVAL then
            ply._JBPassiveXPTime = ply._JBPassiveXPTime - PASSIVE_XP_INTERVAL
            AddPassiveXP(ply, xpType, PASSIVE_XP_AMOUNT)
        end
    end
end)