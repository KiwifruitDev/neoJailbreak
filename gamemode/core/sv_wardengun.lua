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

local openMessage = "JB.WardenGun.Open"
local actionMessage = "JB.WardenGun.Action"
local maxTargetDistance = 1024
local targetSelections = setmetatable({}, {__mode = "k"})

util.AddNetworkString(openMessage)
util.AddNetworkString(actionMessage)

local function canUseWardenGun(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive()
        or not ply.GetWarden or not ply:GetWarden()
        or not tobool(JB.Config.wardenControl) then
        return false
    end

    local weapon = ply:GetActiveWeapon()
    return IsValid(weapon) and weapon:GetClass() == "weapon_jb_warden"
end

local function isValidTarget(ply, target)
    return IsValid(target) and target:IsPlayer() and target:Alive()
        and (target == ply or target:Team() == TEAM_PRISONER or target:Team() == TEAM_GUARD)
        and (target == ply or ply:GetPos():DistToSqr(target:GetPos()) <= maxTargetDistance * maxTargetDistance)
end

function JB:OpenWardenGun(ply, target)
    if not canUseWardenGun(ply) then return false end
    if not isValidTarget(ply, target) then target = NULL end

    targetSelections[ply] = IsValid(target) and {
        entity = target,
        expires = CurTime() + 15
    } or nil

    net.Start(openMessage)
    net.WriteEntity(target)
    net.Send(ply)
    return IsValid(target)
end

net.Receive(actionMessage, function(_, ply)
    local action = net.ReadUInt(2)
    local selection = targetSelections[ply]
    targetSelections[ply] = nil

    if not canUseWardenGun(ply) or not selection or selection.expires < CurTime() then return end
    local target = selection.entity
    if not isValidTarget(ply, target) then return end

    if action == 1 then
        if target == ply or target:Health() < target:GetMaxHealth() then
            target:SetHealth(target:GetMaxHealth())
            ply:SendQuickNotification(target:Nick() .. " has been healed.")
        end
    elseif action == 2 and target ~= ply and target:Team() == TEAM_PRISONER then
        if target:GetRebel() then
            target:RemoveRebelStatus()
            target:SendQuickNotification("The warden has pardoned you.")
            ply:SendQuickNotification(target:Nick() .. " is no longer marked KOS.")
        else
            target:AddRebelStatus()
        end
    elseif action == 3 and target == ply then
        ply:RemoveWardenStatus()
        ply:StripWeapon("weapon_jb_warden")
        JB:BroadcastNotification(ply:Nick() .. " has resigned as warden!")
    end
end)
