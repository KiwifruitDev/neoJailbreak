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

AddCSLuaFile()

SWEP.Base = "weapon_base"
SWEP.PrintName = "Warden Gun"
SWEP.Author = "neoJailbreak"
SWEP.Instructions = "Primary fire: manage the player under your aim. Secondary fire: warden controls."
SWEP.Spawnable = false
SWEP.AdminSpawnable = false
SWEP.Droppable = false
SWEP.UseHands = true
SWEP.ViewModel = "models/weapons/c_toolgun.mdl"
SWEP.WorldModel = "models/weapons/w_toolgun.mdl"
SWEP.ViewModelFOV = 60
SWEP.HoldType = "pistol"
SWEP.Slot = 5
SWEP.SlotPos = 1
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"


local fireSounds = {
    Sound("weapons/airboat/airboat_gun_lastshot1.wav"),
    Sound("weapons/airboat/airboat_gun_lastshot2.wav")
}

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:ShouldDropOnDie()
    return false
end

local function canOpenMenu(weapon)
    local owner = weapon:GetOwner()
    return IsValid(owner) and owner:IsPlayer() and owner.GetWarden and owner:GetWarden() and tobool(JB.Config.wardenControl)
end

local function fireSelectionBullet(owner)
    owner:FireBullets({
        Num = 1,
        Src = owner:GetShootPos(),
        Dir = owner:GetAimVector(),
        Spread = Vector(0, 0, 0),
        TracerName = "ToolTracer",
        Tracer = 1,
        Force = 0,
        Damage = 0,
        AmmoType = "none",
        Callback = function(_, trace)
            if SERVER then
                local allotherplayers = player.GetAll()
                for _, ply in ipairs(allotherplayers) do
                    if ply ~= owner and ply:IsPlayer() and ply:Alive() and ply:GetPos():Distance(trace.HitPos) <= 100 then
                        owner:EmitSound(fireSounds[math.random(#fireSounds)], SNDLVL_75dB, 100, 1, CHAN_WEAPON)
                        break
                    end
                end
            else
                owner:EmitSound(fireSounds[math.random(#fireSounds)], SNDLVL_75dB, 100, 1, CHAN_WEAPON)
            end

            if IsValid(trace.Entity) and trace.Entity:IsPlayer() then
                return { effects = false, damage = false }
            end

            return { damage = false }
        end
    })
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.5)
    self:SetNextSecondaryFire(CurTime() + 0.5)
    if CLIENT and not IsFirstTimePredicted() then return end
    if not canOpenMenu(self) then return end

    local owner = self:GetOwner()
    local trace = owner:GetEyeTrace()
    local target = IsValid(trace.Entity) and trace.Entity:IsPlayer() and trace.Entity or NULL
    if SERVER then JB:OpenWardenGun(owner, target) end
    self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
    owner:SetAnimation(PLAYER_ATTACK1)
    fireSelectionBullet(owner)
end

function SWEP:SecondaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.5)
    self:SetNextSecondaryFire(CurTime() + 0.5)
    if CLIENT and not IsFirstTimePredicted() then return end
    if not canOpenMenu(self) then return end

    local owner = self:GetOwner()
    if SERVER then JB:OpenWardenGun(owner, owner) end
end

function SWEP:DoImpactEffect(trace)
    if trace.HitSky then return true end

    local effectData = EffectData()
    effectData:SetOrigin(trace.HitPos + trace.HitNormal)
    effectData:SetNormal(trace.HitNormal)
    util.Effect("AR2Impact", effectData)
    return true
end
