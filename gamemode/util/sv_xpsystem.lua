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
local ROUND_XP_KILL = 25
local ROUND_XP_WIN = 100

local pendingLevelAnnouncements = setmetatable({}, {__mode = "k"})
local roundEarned = setmetatable({}, {__mode = "k"})

local function LevelAnnouncementTimerName(ply)
    return "XPLevelAnnouncement_" .. tostring(ply:UserID() or 0)
end

local function BroadcastLevelAnnouncement(ply, level)
    if not ValidXPPlayer(ply) then return false end

    net.Start("JB.XPLevelUpChat")
        net.WriteEntity(ply)
        net.WriteString(tostring(ply:Name() or "Player"))
        net.WriteUInt(math.Clamp(math.floor(tonumber(level) or 1), 1, JB.Util.XP.MaxLevel), 9)
    net.Broadcast()

    return true
end

local function QueueLevelAnnouncement(ply, beforeLevel, afterLevel)
    if not ValidXPPlayer(ply) then return end

    beforeLevel = math.Clamp(math.floor(tonumber(beforeLevel) or 1), 1, JB.Util.XP.MaxLevel)
    afterLevel = math.Clamp(math.floor(tonumber(afterLevel) or beforeLevel), 1, JB.Util.XP.MaxLevel)
    if afterLevel <= beforeLevel then return end

    local pending = pendingLevelAnnouncements[ ply ]
    if not pending then
        pending = {}
        pendingLevelAnnouncements[ ply ] = pending
    end

    table.insert(pending, {
        before = beforeLevel,
        after = afterLevel,
   })

    timer.Create(LevelAnnouncementTimerName(ply), 90, 1, function()
        if not ValidXPPlayer(ply) then return end

        local remaining = pendingLevelAnnouncements[ ply ]
        if not remaining or #remaining <= 0 then return end

        local final = remaining[ #remaining ]
        BroadcastLevelAnnouncement(ply, final.after)

        pendingLevelAnnouncements[ ply ] = nil
    end)
end

local function CompleteLevelAnnouncements(ply, displayedLevel)
    if not ValidXPPlayer(ply) then return end

    local pending = pendingLevelAnnouncements[ ply ]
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

    BroadcastLevelAnnouncement(ply, finalLevel)

    if #pending <= 0 then
        pendingLevelAnnouncements[ ply ] = nil
        timer.Remove(LevelAnnouncementTimerName(ply))
    end
end

net.Receive("JB.XPAnimationDone", function(_, ply)
    if not ValidXPPlayer(ply) then return end

    CompleteLevelAnnouncements(ply, net.ReadUInt(9))
end)

hook.Add("PlayerDisconnected", "JB.XP.Cleanup", function(ply)
    pendingLevelAnnouncements[ ply ] = nil
    roundEarned[ ply ] = nil
    timer.Remove(LevelAnnouncementTimerName(ply))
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

    local oldXP = self:NormalizeXP(ply:GetXP())
    local oldLevel = self:GetLevelFromXP(oldXP)
    local newXP = self:NormalizeXP(amount)
    local newLevel = self:GetLevelFromXP(newXP)

    ply._XP = newXP
    ply._XPLevel = newLevel

    ply:SetNWInt(self.XP_NW, newXP)
    ply:SetNWInt(self.LEVEL_NW, newLevel)

    if options.silent == true then
        return true, newXP, oldXP, newLevel, oldLevel
    end

    if newXP ~= oldXP then
        hook.Run("XPChanged", ply, oldXP, newXP, reason or "unknown", options)
    end

    if newLevel ~= oldLevel then
        hook.Run("XPLevelChanged", ply, oldLevel, newLevel, oldXP, newXP, reason or "unknown", options)

        if newLevel > oldLevel then
            hook.Run("XPLevelUp", ply, oldLevel, newLevel, oldXP, newXP, reason or "unknown", options)
        end
    end

    return true, newXP, oldXP, newLevel, oldLevel
end

function JB.Util.XP:SetXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    options = istable(options) and options or {}
    reason = tostring(reason or "set")

    local before = ply:GetXP()
    local beforeLevel = ply:GetXPLevel()
    local after = self:NormalizeXP(amount)

    if before == after then
        return true, 0, before, after, beforeLevel, beforeLevel
    end

    local success, appliedXP, _, afterLevel = self:ApplyXP(ply, after, reason, options)
    if success ~= true then return false, "apply_failed" end

    return true, appliedXP - before, before, appliedXP, beforeLevel, afterLevel
end

local function GetPopupLabel(options)
    options = istable(options) and options or {}

    local label = string.Trim(tostring(options.batch_label or options.batchLabel or ""))
    if label ~= "" then
        return string.sub(label, 1, 48)
    end

    return "XP EARNED"
end

local function SendGainPopup(ply, before, after, beforeLevel, afterLevel, options)
    if not ValidXPPlayer(ply) then return end
    if options and (options.no_popup == true or options.noPopup == true) then return end

    local gained = math.max(JB.Util.XP:NormalizeXP(after) - JB.Util.XP:NormalizeXP(before), 0)
    if gained <= 0 then return end

    net.Start("JB.XPGain")
        net.WriteUInt(JB.Util.XP:NormalizeXP(before), 24)
        net.WriteUInt(JB.Util.XP:NormalizeXP(after), 24)
        net.WriteUInt(math.Clamp(math.floor(tonumber(beforeLevel) or 1), 1, JB.Util.XP.MaxLevel), 9)
        net.WriteUInt(math.Clamp(math.floor(tonumber(afterLevel) or 1), 1, JB.Util.XP.MaxLevel), 9)
        net.WriteString(GetPopupLabel(options))
    net.Send(ply)
end

function JB.Util.XP:AddXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    options = istable(options) and options or {}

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
        ply:GetXP() + finalAmount,
        reason or "award",
        options
   )

    if success == true and (tonumber(delta) or 0) > 0 then
        if afterLevel > beforeLevel then
            QueueLevelAnnouncement(ply, beforeLevel, afterLevel)
        end

        SendGainPopup(ply, before, after, beforeLevel, afterLevel, options)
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

-- per-round xp accumulates during a round and pays out once when it ends

local function GetRoundEarned(ply)
    local state = roundEarned[ ply ]
    if not state then
        state = {
            xp = 0,
            bonusXP = 0,
       }

        roundEarned[ ply ] = state
    end

    return state
end

local function AddEarnedXP(ply, amount, key)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false, "invalid_amount" end

    local state = GetRoundEarned(ply)
    state[ key ] = JB.Util.XP:NormalizeXP((state[ key ] or 0) + amount)

    return true, state.xp, state.bonusXP
end

function JB.Util.XP:AddRoundXP(ply, amount)
    return AddEarnedXP(ply, amount, "xp")
end

function JB.Util.XP:AddRoundBonusXP(ply, amount)
    return AddEarnedXP(ply, amount, "bonusXP")
end

function JB.Util.XP:ResetRoundXP()
    for ply in pairs(roundEarned) do
        roundEarned[ ply ] = nil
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

    local normalXP = self:NormalizeXP(state.xp)
    local cap = tonumber(options.xp_cap)
    if cap ~= nil then
        normalXP = math.min(normalXP, self:NormalizeXP(cap))
    end

    local xp = normalXP + self:NormalizeXP(state.bonusXP)
    if xp <= 0 then return true, 0 end

    local localMultiplier = tonumber(options.multiplier) or 1
    if options.population_scale == true then
        localMultiplier = localMultiplier * GetPopulationMultiplier(GetRoundEligiblePlayers())
    end

    local success, delta = self:AddXP(ply, xp, "round_payout", {
        multiplier = localMultiplier,
        batch_label = options.batch_label or "ROUND XP",
   })

    return success, delta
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

hook.Add("PlayerInitialSpawn", "JB.XP.Initialize", function(ply)
    if not ValidXPPlayer(ply) then return end
    JB.Util.XP:ApplyXP(ply, 0, "initialize", {silent = true})
end)

hook.Add("JailBreakRoundStart", "JB.XP.RoundStart", function()
    JB.Util.XP:ResetRoundXP()

    for _, ply in ipairs(player.GetAll()) do
        ply._JBPassiveXPTime = nil
    end
end)

hook.Add("PlayerDeath", "JB.XP.RoundKill", function(victim, _, killer)
    if not IsRoundActiveState() then return end
    if not ValidXPPlayer(victim) or not ValidXPPlayer(killer) then return end
    if victim == killer then return end
    if not IsRoundTeam(killer:Team()) or not IsRoundTeam(victim:Team()) then return end
    if killer:Team() == victim:Team() then return end

    JB.Util.XP:AddRoundXP(killer, ROUND_XP_KILL)
end)

hook.Add("JailBreakRoundEnd", "JB.XP.RoundPayout", function()
    local winner = JB.ThisRound and JB.ThisRound.Winner
    if IsRoundTeam(winner) then
        for _, ply in ipairs(team.GetPlayers(winner)) do
            if ValidXPPlayer(ply) then
                JB.Util.XP:AddRoundXP(ply, ROUND_XP_WIN)
            end
        end
    end

    JB.Util.XP:PayoutAllRoundXP({
        batch_label = "ROUND XP",
        population_scale = true,
   })
end)

timer.Create("JB.XP.PassiveTimer", 1, 0, function()
    for _, ply in ipairs(player.GetHumans()) do
        if not ValidXPPlayer(ply) or ply.AFK or not IsRoundActiveState() or not IsRoundTeam(ply:Team()) then
            if IsValid(ply) then
                ply._JBPassiveXPTime = nil
            end

            continue
        end

        ply._JBPassiveXPTime = (ply._JBPassiveXPTime or 0) + 1

        if ply._JBPassiveXPTime >= PASSIVE_XP_INTERVAL then
            ply._JBPassiveXPTime = ply._JBPassiveXPTime - PASSIVE_XP_INTERVAL

            JB.Util.XP:AddXP(ply, PASSIVE_XP_AMOUNT, "round_passive", {
                batch_label = "PASSIVE XP",
           })
        end
    end
end)