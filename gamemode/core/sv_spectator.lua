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

local function getAliveSpectatorTargets()
    local targets = {}
    for _, teamID in ipairs({TEAM_GUARD, TEAM_PRISONER}) do
        for _, target in ipairs(team.GetPlayers(teamID)) do
            if IsValid(target) and target:Alive() then
                targets[#targets + 1] = target
            end
        end
    end
    return targets
end

local function isAliveSpectatorTarget(target)
    return IsValid(target) and target:IsPlayer() and target:Alive() and (target:Team() == TEAM_GUARD or target:Team() == TEAM_PRISONER)
end

local function findTargetIndex(targets, target)
    for index, candidate in ipairs(targets) do
        if candidate == target then return index end
    end
end

local function setSpectatorTarget(ply, target, targets)
    if not isAliveSpectatorTarget(target) then return false end

    targets = targets or getAliveSpectatorTargets()
    ply.JBLastSpectatorTarget = target
    ply.spec = findTargetIndex(targets, target) or 1

    ply:Spectate(OBS_MODE_CHASE)
    ply:SpectateEntity(target)

    return true
end

local function enterFlyingView(ply, position, angles)
    local currentTarget = ply:GetObserverTarget()
    if isAliveSpectatorTarget(currentTarget) then
        ply.JBLastSpectatorTarget = currentTarget
    end

    if not position then position = ply:GetPos() end
    if not angles then angles = ply:EyeAngles() end

    if ply:GetObserverMode() ~= OBS_MODE_ROAMING then
        ply:Spectate(OBS_MODE_ROAMING)
    end

    ply:SetPos(position)
    ply:SetEyeAngles(angles)
end

JB.Gamemode.EnterFlyingSpectator = function(_, ply, position, angles)
    enterFlyingView(ply, position, angles)
end

local function toggleSpectatorView(ply, position, angles)
    if ply:GetObserverMode() ~= OBS_MODE_ROAMING then
        enterFlyingView(ply, position, angles)
        return
    end

    local targets = getAliveSpectatorTargets()
    local target = isAliveSpectatorTarget(ply.JBLastSpectatorTarget) and ply.JBLastSpectatorTarget or targets[1]
    if target then setSpectatorTarget(ply, target, targets) end
end

local function cycleSpectatorTarget(ply, direction)
    local targets = getAliveSpectatorTargets()
    if #targets == 0 then
        if ply:GetObserverMode() ~= OBS_MODE_ROAMING then enterFlyingView(ply) end
        return
    end

    local currentTarget = ply.JBLastSpectatorTarget
    if not isAliveSpectatorTarget(currentTarget) then currentTarget = ply:GetObserverTarget() end
    local currentIndex = findTargetIndex(targets, currentTarget)
    local targetIndex
    if currentIndex then
        targetIndex = (currentIndex - 1 + direction) % #targets + 1
    else
        targetIndex = direction > 0 and 1 or #targets
    end

    local target = targets[targetIndex]
    if ply:GetObserverMode() == OBS_MODE_ROAMING then
        ply.JBLastSpectatorTarget = target
        ply.spec = targetIndex
        ply:SetPos(target:EyePos())
        ply:SetEyeAngles(target:EyeAngles())
        return
    end

    setSpectatorTarget(ply, target, targets)
end

JB.Gamemode.PlayerSpawnAsSpectator = function(_, ply)
    ply:StripWeapons()
    if ply:Team() == TEAM_UNASSIGNED then
        ply:Spectate(OBS_MODE_FIXED)
        return
    end

    local targets = getAliveSpectatorTargets()
    local target = isAliveSpectatorTarget(ply.JBLastSpectatorTarget) and ply.JBLastSpectatorTarget or targets[ply.spec] or targets[1]
    if target then
        setSpectatorTarget(ply, target, targets)
    else
        enterFlyingView(ply)
    end
end

util.AddNetworkString("JB.SpectatorControl")
net.Receive("JB.SpectatorControl", function(_, ply)
    if not IsValid(ply) or ply:GetObserverMode() == OBS_MODE_NONE then return end

    local action = net.ReadUInt(3)
    local position = net.ReadVector()
    local angles = net.ReadAngle()
    local viewSwitchLocked = CurTime() < (ply.JBSpectatorViewSwitchLockedUntil or 0)
    if viewSwitchLocked and (action == 2 or action == 3 or action == 1 and ply:GetObserverMode() == OBS_MODE_ROAMING) then return end

    if action == 1 then
        toggleSpectatorView(ply, position, angles)
    elseif action == 2 then
        cycleSpectatorTarget(ply, 1)
    elseif action == 3 then
        cycleSpectatorTarget(ply, -1)
    elseif action == 4 and #getAliveSpectatorTargets() == 0 then
        enterFlyingView(ply, position, angles)
    end
end)

hook.Add("Think", "JB.Spectator.EnsureValidView", function()
    local targets = getAliveSpectatorTargets()
    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or ply:GetObserverMode() == OBS_MODE_NONE then continue end

        if #targets > 0 and ply:GetObserverMode() == OBS_MODE_CHASE and not isAliveSpectatorTarget(ply:GetObserverTarget()) then
            local target = isAliveSpectatorTarget(ply.JBLastSpectatorTarget) and ply.JBLastSpectatorTarget or targets[1]
            setSpectatorTarget(ply, target, targets)
        end
    end
end)
