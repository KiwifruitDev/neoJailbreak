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

local pendingLevelAnnouncements = setmetatable({}, {__mode = "k"})
local SyncLevelAchievements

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

        if SyncLevelAchievements then
            SyncLevelAchievements(ply, final.after)
        end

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

    if SyncLevelAchievements then
        SyncLevelAchievements(ply, finalLevel)
    end

    if #pending <= 0 then
        pendingLevelAnnouncements[ ply ] = nil
        timer.Remove(LevelAnnouncementTimerName(ply))
    end
end

net.Receive("JB.XPAnimationDone", function(_, ply)
    if not ValidXPPlayer(ply) then return end

    CompleteLevelAnnouncements(ply, net.ReadUInt(9))
end)

hook.Add("PlayerDisconnected", "XPClearLevelAnnouncement", function(ply)
    pendingLevelAnnouncements[ ply ] = nil
    timer.Remove(LevelAnnouncementTimerName(ply))
end)

function JB.Util.XP:GetMultiplier(ply, reason, options)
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

    local oldXP = self:NormalizeXP(ply._XP or ply:GetNet("XP", 0))
    local oldLevel = self:GetLevelFromXP(oldXP)
    local newXP = self:NormalizeXP(amount)
    local newLevel = self:GetLevelFromXP(newXP)

    ply._XP = newXP
    ply._XPLevel = newLevel

    ply:SetNet("XP", newXP)
    ply:SetNet("Level", newLevel)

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

local function ScheduleSaveRetry(ply)
    if not ValidXPPlayer(ply) then return end
    if ply._XPSaveRetryScheduled then return end

    ply._XPSaveRetryScheduled = true

    timer.Simple(0.1, function()
        if not ValidXPPlayer(ply) then return end

        ply._XPSaveRetryScheduled = false
        JB.Util.XP:FlushSave(ply)
    end)
end

function JB.Util.XP:FlushSave(ply)
    if not ValidXPPlayer(ply) then return false end
    if not ply:ProfileLoaded() then return false end
    if not ply._XPSavePending then return true end

    -- if another profile save is already running, wait for it instead of fighting the save lock
    if ply._IsSaving or ply._XPSaveInFlight then
        ScheduleSaveRetry(ply)
        return true
    end

    ply._XPSavePending = false
    ply._XPSaveInFlight = true

    local snapshot = ply:GetXP()

    Database.SavePlayer(ply, {"xp"}, function(success)
        if not ValidXPPlayer(ply) then return end

        ply._XPSaveInFlight = false

        if success ~= true then
            -- leave it pending so the next xp change/autosave can try again
            ply._XPSavePending = true
            return
        end

        if ply._XPSavePending or ply:GetXP() ~= snapshot then
            ply._XPSavePending = true
            ScheduleSaveRetry(ply)
        end
    end)

    return true
end

function JB.Util.XP:QueueSave(ply)
    if not ValidXPPlayer(ply) then return false end
    if not ply:ProfileLoaded() then return false end

    ply._XPSavePending = true
    return self:FlushSave(ply)
end

local function LogXPChange(ply, before, after, reason, options)
    if not ValidXPPlayer(ply) then return end

    options = istable(options) and options or {}
    if options.log == false then return end
    if not SQLLog then return end

    local delta = after - before
    local sign = delta >= 0 and "+" or ""

    SQLLog("xp", ply, sign, delta, tostring(reason or "unknown"), before, after)
end

function JB.Util.XP:SetXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end
    if not ply:ProfileLoaded() then return false, "profile_not_loaded" end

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

    self:QueueSave(ply)
    LogXPChange(ply, before, appliedXP, reason, options)

    return true, appliedXP - before, before, appliedXP, beforeLevel, afterLevel
end

local function GetPopupLabel(reason, options)
    options = istable(options) and options or {}

    local label = string.Trim(tostring(options.batch_label or options.batchLabel or ""))
    if label ~= "" then
        return string.sub(label, 1, 48)
    end

    local gamemodeName = engine.ActiveGamemode and engine.ActiveGamemode() or ""
    if gamemodeName ~= "" and gamemodeName ~= "gmtlobby" and gamemodeName ~= "gmodtower" then
        return "ROUND XP"
    end

    return "XP EARNED"
end

local function SendGainPopup(ply, before, after, beforeLevel, afterLevel, reason, options)
    if not ValidXPPlayer(ply) then return end
    if options and (options.no_popup == true or options.noPopup == true) then return end

    local gained = math.max(JB.Util.XP:NormalizeXP(after) - JB.Util.XP:NormalizeXP(before), 0)
    if gained <= 0 then return end

    net.Start("JB.XPGain")
        net.WriteUInt(JB.Util.XP:NormalizeXP(before), 24)
        net.WriteUInt(JB.Util.XP:NormalizeXP(after), 24)
        net.WriteUInt(math.Clamp(math.floor(tonumber(beforeLevel) or 1), 1, JB.Util.XP.MaxLevel), 9)
        net.WriteUInt(math.Clamp(math.floor(tonumber(afterLevel) or 1), 1, JB.Util.XP.MaxLevel), 9)
        net.WriteString(GetPopupLabel(reason, options))
    net.Send(ply)
end

function JB.Util.XP:AddXP(ply, amount, reason, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end
    if not ply:ProfileLoaded() then return false, "profile_not_loaded" end

    options = istable(options) and options or {}

    if ply.AFK and options.allow_afk ~= true then
        return false, "afk"
    end

    local baseAmount = math.floor(tonumber(amount) or 0)
    if baseAmount <= 0 then return false, "invalid_amount" end

    local multiplier = self:GetMultiplier(ply, reason, options)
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

-- normal casino xp shares one 250 xp / 30 minute budget, rare stuff can bypass it
function JB.Util.XP:AddCasinoXP(ply, amount, reason, rare, options)
    amount = math.max(math.floor(tonumber(amount) or 0), 0)
    if amount <= 0 then return false, "invalid_amount" end

    if rare == true then
        return self:AddXP(ply, amount, reason or "casino_rare", options)
    end

    return self:AddWindowedXP(
        ply,
        amount,
        "casino:regular",
        250,
        30 * 60,
        reason or "casino",
        options
   )
end

local pendingCasinoSeatXP = setmetatable({}, {__mode = "k"})

-- seated machines save up their xp and actually award it when you get out
function JB.Util.XP:QueueCasinoSeatXP(ply, amount, reason, rare, options)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end
    if not ply:ProfileLoaded() then return false, "profile_not_loaded" end
    if ply.AFK then return false, "afk" end

    options = istable(options) and options or {}
    amount = math.max(math.floor(tonumber(amount) or 0), 0)

    if amount <= 0 then return false, "invalid_amount" end

    local multiplier = self:GetMultiplier(ply, reason, options)
    if multiplier <= 0 then return false, "zero_after_multiplier" end

    local grant = amount

    if rare ~= true then
        local bucket
        local now

        grant, bucket, now = GetWindowedGrant(
            ply,
            amount,
            "casino:regular",
            250,
            30 * 60
       )

        if grant <= 0 then return false, "window_cap" end

        -- reserve the regular casino budget now so changing machines can't dodge the cap
        table.insert(bucket, {time = now, amount = grant})
    end

    local finalAmount = math.floor(grant * multiplier + 0.5)
    if finalAmount <= 0 then return false, "zero_after_multiplier" end

    local pending = pendingCasinoSeatXP[ ply ]
    if not pending then
        pending = {
            amount = 0,
            label = string.Trim(tostring(options.batch_label or options.batchLabel or "CASINO XP")),
       }

        pendingCasinoSeatXP[ ply ] = pending
    end

    pending.amount = pending.amount + finalAmount

    return true, finalAmount, grant
end

function JB.Util.XP:FlushCasinoSeatXP(ply)
    if not ValidXPPlayer(ply) then return false, "invalid_player" end

    local pending = pendingCasinoSeatXP[ ply ]
    if not pending then return false, "nothing_pending" end

    pendingCasinoSeatXP[ ply ] = nil

    local amount = math.max(math.floor(tonumber(pending.amount) or 0), 0)
    if amount <= 0 then return false, "nothing_pending" end

    return self:AddXP(
        ply,
        amount,
        "casino_seat_session",
        {
            allow_afk = true,
            ignore_multiplier = true,
            batch_label = pending.label ~= "" and pending.label or "CASINO XP",
       }
   )
end

local function RegisterXPColumn()
    Database.Columns.Add("xp", {
        default = function(ply)
            JB.Util.XP:ApplyXP(ply, 0, "database_default", {silent = true})
        end,

        set = function(ply, value)
            JB.Util.XP:ApplyXP(ply, value, "database_load", {silent = true})
        end,

        get = function(ply)
            return JB.Util.XP:NormalizeXP(ply:GetXP())
        end,
   })
end

hook.Add("DatabaseColumns", "XPRegisterColumn", RegisterXPColumn)

hook.Add("PostPlayerDataLoaded", "XPProfileLoaded", function(ply)
    if not ValidXPPlayer(ply) then return end

    -- reapply the cached xp after the rest of the profile is ready without firing award/level hooks
    JB.Util.XP:ApplyXP(ply, ply._XP or 0, "database_loaded", {silent = true})
    hook.Run("XPLoaded", ply, ply:GetXP(), ply:GetXPLevel())
end)

hook.Add("PlayerNetInitalized", "XPResyncNet", function(ply)
    if not ValidXPPlayer(ply) then return end
    if ply._XP == nil then return end

    -- player net init writes defaults, so restore xp if the db loaded before first spawn
    ply:SetNet("XP", ply._XP)
    ply:SetNet("Level", ply._XPLevel or JB.Util.XP:GetLevelFromXP(ply._XP))
end)

-- old level reward achievements, kept separate from the xp math itself
local LevelAchievements = {
    {level = 10, key = "XPMILESTONE1"},
    {level = 25, key = "XPMILESTONE2"},
    {level = 50, key = "XPMILESTONE3"},
    {level = 75, key = "XPMILESTONE4"},
    {level = 100, key = "XPMILESTONE5"},
    {level = 125, key = "XPMILESTONE6"},
    {level = 150, key = "XPMILESTONE7"},
    {level = 175, key = "XPMILESTONE8"},
    {level = 200, key = "XPMILESTONE9"},
}

SyncLevelAchievements = function(ply, displayedLevel)
    if not ValidXPPlayer(ply) then return end
    if not ply.AchievementLoaded or not ply:AchievementLoaded() then return end
    if not ACHIEVEMENTS then return end

    local level = ply:GetXPLevel()

    if displayedLevel ~= nil then
        level = math.min(
            level,
            math.Clamp(math.floor(tonumber(displayedLevel) or level), 1, JB.Util.XP.MaxLevel)
       )
    end

    for _, milestone in ipairs(LevelAchievements) do
        if level < milestone.level then break end

        local achievementID = ACHIEVEMENTS[ milestone.key ]
        if achievementID and not ply:Achived(achievementID) then
            ply:AddAchievement(achievementID, 1)
        end
    end
end

local function QueueLoadedLevelAchievementSync(ply)
    if not ValidXPPlayer(ply) or ply._XPLevelAchievementSync then return end

    ply._XPLevelAchievementSync = true

    -- wait a tick so the xp gain that caused the level-up gets sent to the client first
    timer.Simple(0, function()
        if not ValidXPPlayer(ply) then return end

        ply._XPLevelAchievementSync = nil
        SyncLevelAchievements(ply)
    end)
end

hook.Add("XPLoaded", "XPSyncLevelAchievements", function(ply)
    QueueLoadedLevelAchievementSync(ply)
end)