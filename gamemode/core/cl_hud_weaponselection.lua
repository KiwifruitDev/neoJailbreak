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

local slotLabels = {"UNARMED", "PRIMARY", "SECONDARY", "MELEE", "UTILITY", "ROLE"}
local roleSlot = #slotLabels
local regularSlotCount = roleSlot - 1
local selectionTimeout = 5
local selectedTab = 0
local nextSlot = 1
local selectionExpiresAt = 0
local nextSlotRefresh = 0
local slots = {}
local tabX = {}
local openSpeeds = {0.20, 0.18, 0.16, 0.14, 0.12, 0.11}
local closeSpeeds = {0.40, 0.39, 0.38, 0.37, 0.36, 0.35}
local fastSwitch = GetConVar("hud_fastswitch")

timer.Remove("UpdateSWEPSelectthings")

for slot = 1, roleSlot do
    tabX[slot] = -256
end

surface.CreateFont("JBWeaponSelectionFont", {
    font = JB.Config.font,
    size = 28
})

surface.CreateFont("JBWeaponSelectionFontBlur", {
    font = JB.Config.font,
    size = 28,
    blursize = 2
})

local matTile = Material("materials/jailbreak_excl/weapon_selection_tile.png")

local function canSelectWeapons(ply)
    return IsValid(ply) and ply:Alive() and ply:Team() < 3
end

local function isWarden(ply)
    return ply.GetWarden and ply:GetWarden()
end

local function getAvailableSlotCount(ply)
    return isWarden(ply) and roleSlot or regularSlotCount
end

local function arrangeSlots()
    slots = {}
    local ply = LocalPlayer()
    if not IsValid(ply) then return end

    local warden = isWarden(ply)
    for _, weapon in ipairs(ply:GetWeapons()) do
        if IsValid(weapon) and weapon.Slot ~= nil then
            local slot = weapon.Slot + 1
            if slot >= 1 and slot <= roleSlot and (slot ~= roleSlot or warden) then
                slots[slot] = slots[slot] or {}
                slots[slot][#slots[slot] + 1] = weapon
            end
        end
    end
end

local function closeSelection()
    selectedTab = 0
    selectionExpiresAt = 0
end

local function selectSlot(slot, allowToggle)
    if selectedTab == slot and allowToggle then
        closeSelection()
        return
    end

    if selectedTab ~= slot then
        surface.PlaySound("common/wpn_moveselect.wav")
    end

    selectedTab = slot
    selectionExpiresAt = CurTime() + selectionTimeout
    arrangeSlots()
end

local function selectWeaponFromSlot(ply, slot)
    local weapon = slots[slot] and slots[slot][1]
    if not IsValid(weapon) then
        surface.PlaySound("common/wpn_denyselect.wav")
        return false
    end

    if ply:GetActiveWeapon() ~= weapon then
        RunConsoleCommand("use", weapon:GetClass())
        surface.PlaySound("common/wpn_hudoff.wav")
    end

    nextSlot = slot
    closeSelection()
    return true
end

local function canHandleWeaponCycle(ply)
    local weapon = ply:GetActiveWeapon()
    return not IsValid(weapon) or weapon:GetClass() ~= "weapon_physgun"
end

local function cycleSlots(ply, direction)
    local availableSlots = getAvailableSlotCount(ply)
    if nextSlot > availableSlots then nextSlot = 1 end
    nextSlot = (nextSlot - 1 + direction) % availableSlots + 1
    selectSlot(nextSlot, false)
end

local function selectAdjacentWeapon(ply, direction)
    if not canHandleWeaponCycle(ply) then return false end
    if not canSelectWeapons(ply) then return true end

    arrangeSlots()
    local availableSlots = getAvailableSlotCount(ply)
    local activeWeapon = ply:GetActiveWeapon()
    local startSlot = IsValid(activeWeapon) and activeWeapon.Slot ~= nil and activeWeapon.Slot + 1 or nextSlot
    if startSlot < 1 or startSlot > availableSlots then startSlot = nextSlot end

    for offset = 1, availableSlots do
        local slot = (startSlot - 1 + direction * offset) % availableSlots + 1
        if slots[slot] and IsValid(slots[slot][1]) then
            nextSlot = slot
            selectWeaponFromSlot(ply, slot)
            return true
        end
    end

    return true
end

hook.Add("Think", "JB.Think.WeaponSelection.Animate", function()
    local ply = LocalPlayer()
    local canShow = canSelectWeapons(ply)
    local availableSlots = IsValid(ply) and getAvailableSlotCount(ply) or regularSlotCount

    if selectedTab > 0 then
        if not canShow or selectedTab > availableSlots or CurTime() >= selectionExpiresAt then
            closeSelection()
        elseif CurTime() >= nextSlotRefresh then
            arrangeSlots()
            nextSlotRefresh = CurTime() + 0.5
        end
    end

    local warden = canShow and isWarden(ply)
    local showSelection = selectedTab > 0 and canShow
    local frameTime = FrameTime() * 40
    for slot = 1, roleSlot do
        local visible = showSelection and (slot ~= roleSlot or warden)
        local targetX = visible and 1 or -256
        local speed = visible and openSpeeds[slot] or closeSpeeds[slot]
        tabX[slot] = math.Clamp(Lerp(math.min(speed * frameTime, 1), tabX[slot], targetX), -256, 0)
    end
end)

hook.Add("HUDPaint", "JB.HUDPaint.WeaponSelection", function()
    local ply = LocalPlayer()
    if not canSelectWeapons(ply) or tabX[1] <= -256 then return end

    local visibleSlots = getAvailableSlotCount(ply)
    for slot = 1, visibleSlots do
        local y = 250 + (slot - 1) * 54
        local x = math.Round(tabX[slot])
        local selected = selectedTab == slot
        local color = selected and JB.Color.white or JB.Color["#888"]

        surface.SetDrawColor(color)
        surface.SetMaterial(matTile)
        surface.DrawTexturedRect(x, y, 256, 64)

        local weapon = slots[slot] and slots[slot][1]
        if IsValid(weapon) then
            local name = weapon.PrintName or "Invalid"
            local textY = y + 32
            draw.SimpleText(name, "JBWeaponSelectionFontBlur", x + 210, textY, JB.Color.black, 2, 1)
            draw.SimpleText(name, "JBWeaponSelectionFont", x + 210, textY, color, 2, 1)
        end

        draw.SimpleText(slotLabels[slot], "JBNormal", x + 4, y + 15, JB.Color["#EEE"])
    end
end)

function JB.Gamemode:PlayerBindPress(_, bind, pressed)
    if not pressed then return false end

    local ply = LocalPlayer()
    if not IsValid(ply) then return false end

    local useFastSwitch = fastSwitch and fastSwitch:GetBool()
    local isNext = string.find(bind, "invnext", 1, true) ~= nil
    local isPrevious = string.find(bind, "invprev", 1, true) ~= nil

    if isNext or isPrevious then
        if useFastSwitch then return selectAdjacentWeapon(ply, isNext and 1 or -1) end
        if not canHandleWeaponCycle(ply) then return false end
        if not canSelectWeapons(ply) then return true end
        cycleSlots(ply, isNext and 1 or -1)
        return true
    end

    if string.find(bind, "slot0", 1, true) then
        closeSelection()
        return true
    end

    local requestedSlot = tonumber(string.match(bind, "slot(%d+)"))
    if requestedSlot then
        if requestedSlot < 1 or requestedSlot > getAvailableSlotCount(ply) then
            closeSelection()
            return true
        end
        if not canSelectWeapons(ply) then return true end

        if useFastSwitch then
            arrangeSlots()
            selectWeaponFromSlot(ply, requestedSlot)
        else
            selectSlot(requestedSlot, true)
        end
        return true
    end

    if bind == "+attack" and selectedTab > 0 then
        if not canSelectWeapons(ply) then
            closeSelection()
            return true
        end
        selectWeaponFromSlot(ply, selectedTab)
        return true
    end

    return false
end
