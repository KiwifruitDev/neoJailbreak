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

local function getJoinTeam()
    local guardCount = #team.GetPlayers(TEAM_GUARD)
    local prisonerCount = #team.GetPlayers(TEAM_PRISONER)
    if prisonerCount <= guardCount then return TEAM_PRISONER end
    return TEAM_GUARD
end

local function updateWaitingForPlayersMusic()
    local playersReady = #team.GetPlayers(TEAM_GUARD) > 0 and #team.GetPlayers(TEAM_PRISONER) > 0
    if JB.State == STATE_IDLE and not playersReady then
        JB:PlayBackgroundMusic("waitingforplayers")
        return
    end

    JB:StopBackgroundMusic("waitingforplayers")
end

local function stopPlayerDeathMusic(ply)
    if not ply.JBDeathMusicTrack then return end
    net.Start("JB.BackgroundMusic.Stop")
    net.WriteString(ply.JBDeathMusicTrack)
    net.Send(ply)
    ply.JBDeathMusicTrack = nil
end

local function playPlayerDeathMusic(ply)
    if not IsValid(ply) or (ply:Team() ~= TEAM_PRISONER and ply:Team() ~= TEAM_GUARD) then return end
    if JB.State ~= STATE_SETUP and JB.State ~= STATE_PLAYING and JB.State ~= STATE_LASTREQUEST then return end

    local trackID = table.Random({"dead01", "dead02", "dead03", "dead04"})
    ply.JBDeathMusicTrack = trackID
    net.Start("JB.BackgroundMusic.Play")
    net.WriteString(trackID)
    net.Send(ply)
end

JB.Gamemode.PlayerInitialSpawn = function(_, ply)
    ply:SetTeam(getJoinTeam())
    JB:DebugPrint(ply:Nick() .. " has successfully joined the server.")
    --ply:ConCommand("snd_restart") --if they join the server with the content addon, their sound may not work properly
    updateWaitingForPlayersMusic()
end

JB.Gamemode.PlayerSelectSpawn = function(gm, ply, transition)
    local spawnClass = ply:Team() == TEAM_GUARD and "info_player_counterterrorist" or ply:Team() == TEAM_PRISONER and "info_player_terrorist"
    local spawnPoints = spawnClass and ents.FindByClass(spawnClass) or {}

    if #spawnPoints > 0 then return table.Random(spawnPoints) end

    if ply:Team() == TEAM_GUARD or ply:Team() == TEAM_PRISONER then
        ErrorNoHalt("No " .. spawnClass .. " spawn points found for " .. team.GetName(ply:Team()) .. ".\n")
        return
    end

    return gm.BaseClass.PlayerSelectSpawn(gm, ply, transition)
end

function JB.Gamemode:OnPhysgunReload(_, ply)
    local ps = ply:GetEyeTrace()
    if IsValid(ps.Entity) then
        ply:ChatPrint(ps.Entity:GetClass() .. " (" .. ps.Entity:MapCreationID() .. ") position: " .. tostring(ps.Entity:GetPos()))
        ply:ChatPrint(ps.Entity:GetClass() .. " (" .. ps.Entity:MapCreationID() .. ") rotation: " .. tostring(ps.Entity:GetAngles()))
    else
        ply:ChatPrint("Crosshair position: " .. tostring(ps.HitPos))
    end
    return ply:IsSuperAdmin()
end

JB.Gamemode.PlayerSpawn = function(gm, ply)
    stopPlayerDeathMusic(ply)
    if ply:Team() == TEAM_UNASSIGNED then
        ply:SetTeam(getJoinTeam())
    end

    local spawnLocked = JB.State == STATE_PLAYING or JB.State == STATE_LASTREQUEST or JB.State == STATE_SETUP and CurTime() - JB.RoundStartTime > 10
    if ply:Team() ~= TEAM_PRISONER and ply:Team() ~= TEAM_GUARD or not ply._jb_forceRespawn and spawnLocked then
        ply:KillSilent()
        gm:PlayerSpawnAsSpectator(ply)
        return
    end

    ply._jb_forceRespawn = false
    ply:StripWeapons()
    ply:StripAmmo()
    ply:SetNWBool("jb_has_weapon", false)
    gm.BaseClass.PlayerSpawn(gm, ply)
    for _, weapon in ipairs(ply:GetWeapons()) do
        if IsValid(weapon) and weapon:GetClass() ~= "weapon_jb_fists" then
            ply:SetNWBool("jb_has_weapon", true)
            break
        end
    end

    ply:SetNWInt("killstreak", 0) --ffs get rid of your killstreak
    ply:SetNWBool("boughtweapon", false)
    ply.originalRunSpeed = ply:GetRunSpeed()
end

JB.Gamemode.PlayerDeathThink = function(_, ply)
    if CurTime() < (ply.JBSpectatorViewSwitchLockedUntil or 0) then return end

    if (ply:KeyPressed(IN_ATTACK) or ply:KeyPressed(IN_ATTACK2) or ply:KeyPressed(IN_JUMP)) and ply:GetObserverMode() == OBS_MODE_NONE then
        if JB.State == STATE_IDLE then
            ply:Spawn()
        else
            JB.Gamemode:PlayerSpawnAsSpectator(ply)
        end
    end
end

JB.Gamemode.PlayerCanPickupWeapon = function(_, ply, entity)
    if not ply:Alive() then return false end
    if entity:GetClass() == "weapon_physgun" or entity:GetClass() == "weapon_jb_deletionknife" then return ply:IsSuperAdmin() end
    if not ply:CanPickupWeapon(entity) then return false end
    if entity.IsDropped and (not entity.BeingPickedUp or entity.BeingPickedUp ~= ply) then return false end
    if JB:CheckWeaponReplacements(ply, entity) then
        entity:Remove()
        return false
    end
    return true
end

hook.Add("WeaponEquip", "JB.WeaponEquip.AutoSelect", function(weapon, ply)
    if not IsValid(weapon) or not IsValid(ply) or weapon:GetClass() == "weapon_jb_fists" then return end
    local class = weapon:GetClass()
    ply:SetNWBool("jb_has_weapon", true)
    timer.Simple(0, function()
        if IsValid(weapon) and IsValid(ply) and weapon:GetOwner() == ply then
            ply:SelectWeapon(class)
            ply:PlayClientSound("common/wpn_select.wav")
        end
    end)
end)

JB.Gamemode.PlayerShouldTakeDamage = function(_, a, b)
    if IsValid(a) and IsValid(b) and a:IsPlayer() and b:IsPlayer() then
        local aTeam = a:Team()
        local bTeam = b:Team()
        if aTeam == bTeam and (JB.State == STATE_SETUP or JB.State == STATE_PLAYING or JB.State == STATE_LASTREQUEST) then
            if aTeam == TEAM_PRISONER then
                return IsValid(JB.TRANSMITTER) and JB.TRANSMITTER:GetJBWarden_PVPDamage()
            elseif aTeam == TEAM_GUARD then
                return IsValid(JB.TRANSMITTER) and JB.TRANSMITTER:GetJBWarden_GuardDamage()
            end

            return false
        end
    end
    return true
end

JB.Gamemode.IsSpawnpointSuitable = function() return true end
JB.Gamemode.PlayerDeath = function(_, victim, weapon, killer)
    local roundActive = JB.State == STATE_SETUP or JB.State == STATE_PLAYING or JB.State == STATE_LASTREQUEST
    local combatTeam = victim:Team() == TEAM_PRISONER or victim:Team() == TEAM_GUARD
    if roundActive and combatTeam then
        local deathFadeDuration = 1
        local position = victim.JBDeathEyePosition or victim:EyePos()
        local angles = victim.JBDeathEyeAngles or victim:EyeAngles()
        victim.JBDeathEyePosition = nil
        victim.JBDeathEyeAngles = nil
        victim.JBSpectatorViewSwitchLockedUntil = CurTime() + deathFadeDuration * 2
        victim:ScreenFade(SCREENFADE.OUT, color_black, deathFadeDuration + 0.1, 0)
        timer.Simple(deathFadeDuration, function()
            if not IsValid(victim) or victim:Alive() then return end
            JB.Gamemode:EnterFlyingSpectator(victim, position, angles)
            victim:ScreenFade(SCREENFADE.IN, color_black, deathFadeDuration, 0)
        end)
    end

    timer.Simple(0.5, function()
        playPlayerDeathMusic(victim)
    end)
    local killerIsPlayer = IsValid(killer) and killer:IsPlayer()
    victim:StripWeapons()
    if victim == killer and victim:GetNWInt("killstreak") >= 4 then
        if victim:Team() == 1 then --accounce death sfx for those who have killstreaks
            for _, ply in ipairs(player.GetAll()) do
                ply:PlayClientSound("/misc/ks_tier_01_death.wav")
            end
        elseif victim.GetWarden and victim:GetWarden() then
            for _, ply in ipairs(player.GetAll()) do
                ply:PlayClientSound("/misc/ks_tier_04_death.wav")
            end
        else
            for _, ply in ipairs(player.GetAll()) do
                ply:PlayClientSound("/misc/ks_tier_03_death.wav")
            end
        end
    elseif victim:Team() == 1 then
        --death sfx
        victim:EmitSound("/misc/ks_tier_01_death.wav")
    elseif victim.GetWarden and victim:GetWarden() then
        victim:EmitSound("/misc/ks_tier_04_death.wav")
    else
        victim:EmitSound("/misc/ks_tier_03_death.wav")
    end

    if victim:GetNWInt("killstreak") >= 4 and killerIsPlayer and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " ENDED " .. string.upper(victim:Nick()) .. "'s KILLSTREAK OF " .. victim:GetNWInt("killstreak") .. "!")
    elseif victim:GetNWInt("killstreak") >= 4 and killerIsPlayer and killer == victim then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " HAS ENDED THEIR OWN KILLSTREAK OF " .. victim:GetNWInt("killstreak") .. "!")
    end

    if killerIsPlayer and killer ~= victim and killer:Alive() then --killstreaks
        killer:SetNWInt("killstreak", killer:GetNWInt("killstreak") + 1)
    end

    if killerIsPlayer and killer:GetNWInt("killstreak") == 2 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS ON A KILLING SPREE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --2
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_01.wav")
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") > 2 and killer:GetNWInt("killstreak") < 4 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS STILL ON A KILLING SPREE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --3
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_01_kill.wav")
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") == 4 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS UNSTOPPABLE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --4
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_02.wav")
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") > 4 and killer:GetNWInt("killstreak") < 7 and killer ~= victim and killer:Alive() then
        local ks = killer:GetNWInt("killstreak")
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS STILL UNSTOPPABLE! - " .. ks) --5 / 6
        for _, ply in ipairs(player.GetAll()) do
            if ks >= 6 then
                ply:PlayClientSound("/misc/ks_tier_02_kill_02.wav")
            else --5
                ply:PlayClientSound("/misc/ks_tier_02_kill_01.wav")
            end
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") == 7 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS ON A RAMPAGE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --7
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_03.wav")
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") > 7 and killer:GetNWInt("killstreak") < 9 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS STILL ON A RAMPAGE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --8
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_03_kill_01.wav")
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") == 9 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS GOD-LIKE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --9
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_04.wav")
        end
    elseif killerIsPlayer and killer:GetNWInt("killstreak") > 9 and killer ~= victim and killer:Alive() then
        JB:BroadcastNotification(string.upper(killer:Nick()) .. " IS STILL GOD-LIKE! - " .. killer:GetNWInt("killstreak") .. " KILLS") --10+
        for _, ply in ipairs(player.GetAll()) do
            ply:PlayClientSound("/misc/ks_tier_04_kill_01.wav")
        end
    end

    if killerIsPlayer then JB:DebugPrint(killer:Nick() .. " has a killstreak of " .. killer:GetNWInt("killstreak")) end
    victim:SendNotification("You are muted until the round ends")
    if victim.GetWarden and IsValid(JB.TRANSMITTER) and victim:GetWarden() then
        JB:BroadcastNotification("The warden has died")
        timer.Simple(.5, function()
            for _, v in pairs(team.GetPlayers(TEAM_GUARD)) do
                if v:Alive() and v ~= victim then
                    JB:BroadcastNotification("Prisoners get freeday")
                    break
                end
            end
        end)
    end

    if killerIsPlayer and killer:Team() == TEAM_PRISONER and victim:Team() == TEAM_GUARD and killer.AddRebelStatus and not killer:GetRebel() and tonumber(JB.Config.rebelSensitivity) >= 1 and JB.State ~= STATE_LASTREQUEST then
        JB:DebugPrint(killer:Nick() .. "  is now a rebelnot !")
        killer:AddRebelStatus()
    end

    if killerIsPlayer and (killer:Team() == TEAM_GUARD or killer:Team() == TEAM_PRISONER) and killer:Alive() then
        JB:BroadcastQuickNotification(victim:Nick() .. " was killed by " .. killer:Nick())
    else
        JB:BroadcastQuickNotification(victim:Nick() .. " has died")
    end

    if JB.State == STATE_PLAYING and victim:Team() == TEAM_GUARD and JB:AliveGuards() == 2 and JB:AlivePrisoners() > 3 and not IsValid(JB:GetWarden()) and not JB.ThisRound.notifiedLG and tobool(JB.Config.notifyLG) then
        JB.ThisRound.notifiedLG = true
        JB:BroadcastNotification("Last guard kills all")
    end

    if JB.State == STATE_PLAYING and victim:Team() == TEAM_PRISONER and JB:AlivePrisoners() == 2 and not JB.ThisRound.notifiedLR then
        JB.ThisRound.notifiedLR = true
        JB:BroadcastNotification("The last prisoner now select a last request from the menu (F4).")
        JB:BroadcastNotification("Custom last requests may only affect the current round!")
    end

    if JB.State == STATE_LASTREQUEST then
        local guard = unpack(JB.LastRequestPlayers)
        if IsValid(guard) and guard == victim then JB.LastRequest = "0" end
    end

    JB:DamageLog_AddPlayerDeath(victim, weapon, killer)
end

JB.Gamemode.ScalePlayerDamage = function(_, _, hitgroup, dmginfo)
    local inflictor = dmginfo:GetInflictor()
    if IsValid(inflictor) and inflictor.IsSniper and hitgroup == HITGROUP_HEAD then
        dmginfo:ScaleDamage(3)
    end
end

JB.Gamemode.GetFallDamage = function() return 0 end
local painSounds = {"vo/npc/male01/ow01.wav", "vo/npc/male01/ow02.wav"}
local femalePainSounds = {"vo/npc/female01/ow01.wav", "vo/npc/female01/ow02.wav"}
local guardPainSounds = {"npc/metropolice/pain1.wav", "npc/metropolice/pain2.wav", "npc/metropolice/pain3.wav", "npc/metropolice/pain4.wav"}
local function playPlayerPainSound(ply)
    local sounds = painSounds
    if ply:GetModel():find("/female") then
        sounds = femalePainSounds
    elseif ply:Team() == TEAM_GUARD then
        sounds = guardPainSounds
    end
    ply:EmitSound(sounds[math.random(#sounds)], math.random(100, 140), math.random(90, 110))
end

JB.Gamemode.OnPlayerHitGround = function(_, ply, in_water, on_floater, speed)
    if in_water or speed < 460 or not IsValid(ply) then return end
    local damage = math.pow(0.05 * (speed - 420), 1.30)
    if on_floater then damage = damage / 2 end
    if math.floor(damage) > 0 then
        local dmg = DamageInfo()
        dmg:SetDamageType(DMG_FALL)
        dmg:SetAttacker(game.GetWorld())
        dmg:SetInflictor(game.GetWorld())
        dmg:SetDamageForce(Vector(0, 0, 1))
        dmg:SetDamage(damage)
        ply:TakeDamageInfo(dmg)
        ply:EmitSound("player/pl_fallpain.wav")
        if damage > 5 then
            -- only play pain sound if the player is still alive
            local plyhealth = ply:Health()
            if plyhealth > 0 then
                playPlayerPainSound(ply)
            end
        end
    end
end

JB.Gamemode.PlayerCanHearPlayersVoice = function(_, _, talker)
    if not talker:Alive() or talker:Team() == TEAM_PRISONER and CurTime() - JB.RoundStartTime < 30 then return false, false end
    if talker.GetWarden and talker:GetWarden() then return true, false end
    return true, false
end

JB.Gamemode.EntityTakeDamage = function(_, ent, dmg) JB:DamageLog_AddEntityTakeDamage(ent, dmg) end
hook.Add("PlayerDisconnected", "JB.PlayerDisconnected.CheckDisconnect", function(p)
    timer.Simple(0, updateWaitingForPlayersMusic)
    if JB.State == STATE_LASTREQUEST then
        local guard = unpack(JB.LastRequestPlayers)
        if IsValid(guard) and guard == p then JB.LastRequest = "0" end
    end
end)

local deathSounds = {"vo/npc/male01/pain01.wav", "vo/npc/male01/pain02.wav", "vo/npc/male01/pain03.wav", "vo/npc/male01/pain04.wav", "vo/npc/male01/pain05.wav", "vo/npc/male01/pain06.wav", "vo/npc/male01/pain07.wav", "vo/npc/male01/pain08.wav", "vo/npc/male01/pain09.wav"}
local femaleDeathSounds = {"vo/npc/female01/pain01.wav", "vo/npc/female01/pain02.wav", "vo/npc/female01/pain03.wav", "vo/npc/female01/pain04.wav", "vo/npc/female01/pain05.wav", "vo/npc/female01/pain06.wav", "vo/npc/female01/pain07.wav", "vo/npc/female01/pain08.wav", "vo/npc/female01/pain09.wav"}
local guardDeathSounds = {"npc/metropolice/die1.wav", "npc/metropolice/die2.wav", "npc/metropolice/die3.wav", "npc/metropolice/die4.wav"}
local function playPlayerDeathSound(ply)
    local sounds = deathSounds
    if ply:GetModel():find("/female") then
        sounds = femaleDeathSounds
    elseif ply:Team() == TEAM_GUARD then
        sounds = guardDeathSounds
    end
    ply:EmitSound(sounds[math.random(#sounds)], math.random(100, 140), math.random(90, 110))
end

hook.Add("DoPlayerDeath", "JB.DoPlayerDeath.DropWeapon", function(ply)
    if not IsValid(ply) then return end
    ply.JBDeathEyePosition = ply:EyePos()
    ply.JBDeathEyeAngles = ply:EyeAngles()
    playPlayerDeathSound(ply)
    if IsValid(ply:GetActiveWeapon()) and ply:GetActiveWeapon():GetClass() ~= "jb_fists" then
        local wep = ply:GetActiveWeapon()
        wep.IsDropped = true
        wep.BeingPickedUp = false
        ply:DropWeapon(wep)
    end
end)

hook.Add("EntityTakeDamage", "JB.EntityTakeDamage.WeaponScale", function(ent, d)
    local att = d:GetInflictor()
    if att:IsPlayer() then
        local wep = att:GetActiveWeapon()
        if IsValid(wep) and not wep.NoDistance and wep.EffectiveRange then
            local dist = ent:GetPos():Distance(att:GetPos())
            if dist >= wep.EffectiveRange * 0.5 then
                dist = dist - wep.EffectiveRange * 0.5
                local mul = math.Clamp(dist / wep.EffectiveRange, 0, 1)
                d:ScaleDamage(1 - wep.DamageFallOff * mul)
            end
        end
    end
end)

hook.Add("PlayerHurt", "JB.PlayerHurt.MakeRebel", function(victim, attacker)
    if not IsValid(attacker) or not IsValid(victim) or not attacker:IsPlayer() or not victim:IsPlayer() or tonumber(JB.Config.rebelSensitivity) ~= 2 then return end
    if attacker:Team() == TEAM_PRISONER and victim:Team() == TEAM_GUARD and attacker.SetRebel and not attacker:GetRebel() and JB.State ~= STATE_LASTREQUEST then attacker:AddRebelStatus() end
end)

hook.Add("EntityTakeDamage", "JB.EntityTakeDamage.SayOuch", function(victim, dmginfo)
    local dothemath = math.random(1, 6)
    if IsValid(victim) and victim:IsPlayer() and not dmginfo:IsDamageType(DMG_FALL) and (victim:GetModel():find("/male") or victim:GetModel():find("/female")) and dothemath == 1 then playPlayerPainSound(victim) end
end)

concommand.Remove("changeteam")
function JB:BroadcastNotification(text, omit)
    net.Start("JB.SendNotification")
    net.WriteString(text)
    if omit then
        local excluded = {}
        if istable(omit) then
            for _, ply in ipairs(omit) do
                if IsValid(ply) and ply:IsPlayer() then excluded[#excluded + 1] = ply end
            end
        elseif IsValid(omit) and omit:IsPlayer() then
            excluded[1] = omit
        end

        if #excluded > 0 then
            net.SendOmit(excluded)
        else
            net.Broadcast()
        end
        return
    end

    net.Broadcast()
end

function JB:BroadcastQuickNotification(text)
    net.Start("JB.SendQuickNotification")
    net.WriteString(text)
    net.Broadcast()
end

function JB.Gamemode:AllowPlayerPickup(ply)
    return ply:Alive() and (JB.State == STATE_PLAYING or JB.State == STATE_SETUP or JB.State == STATE_LASTREQUEST) and IsValid(JB.TRANSMITTER) and JB.TRANSMITTER:GetJBWarden_ItemPickup()
end

function JB.Gamemode:PlayerUse(ply)
    if not ply:Alive() or not (ply:Team() == TEAM_GUARD or ply:Team() == TEAM_PRISONER) then return false end
    return true
end

JB.Gamemode.ShowHelp = function() end
JB.Gamemode.ShowTeam = function() end
JB.Gamemode.ShowSpare1 = function() end
JB.Gamemode.ShowSpare2 = function() end
