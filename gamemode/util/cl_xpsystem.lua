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

local XP_TYPE_GUARD = "guard"
local XP_TYPE_PRISONER = "prisoner"

local XP_FRAME = {
    WIDTH = 400,
    HEIGHT = 140,
    BG_COLOR = Color(0, 0, 0, 150),
}

local gradient = surface.GetTextureID("VGUI/gradient_down")

local sounds = {
    start = "sourcekartsdeluxe/ui/xp/start.wav",
    blip = "sourcekartsdeluxe/ui/xp/blip.wav",
    levelup = "sourcekartsdeluxe/ui/xp/levelup.wav",
}

local TYPE_STYLES = {
    [XP_TYPE_GUARD] = {
        material = Material("materials/jailbreak_excl/logo_guard.png"),
        color = Color(0, 102, 255, 255),
   },
    [XP_TYPE_PRISONER] = {
        material = Material("materials/jailbreak_excl/logo_prisoner.png"),
        color = Color(227, 17, 0, 255),
   },
}

local queue = {}
local active = nil
local displayedType = XP_TYPE_PRISONER
local panelOpenStart = nil
local panelCloseStart = nil
local panelOpened = false

local XP_PANEL_OPEN_TIME = 0.5
local XP_FADE_TIME = 0.75
local XP_REASON_FADE_TIME = 0.35
local XP_COUNT_DELAY = 0.48
local XP_COUNT_DURATION_BASE = 2
local XP_COUNT_DURATION_PER_XP = 0.0035
local XP_COUNT_DURATION_MAX = 6
local XP_REASON_HOLD_TIME = 0.75

surface.CreateFont("XPFinal", {font = "Bebas Neue", size = 54, weight = 500})
surface.CreateFont("XPTitle", {font = "Bebas Neue", size = 27, weight = 100})
surface.CreateFont("XPDescription", {font = "verdana", size = 16, weight = 100})
surface.CreateFont("XPSmall", {font = "verdana", size = 13, weight = 100})

local function Ease(t, power)
    t = math.Clamp(tonumber(t) or 0, 0, 1)
    power = tonumber(power) or 4
    return 1 - math.pow(1 - t, power)
end

local function GetTypeStyle(xpType)
    return TYPE_STYLES[ xpType ] or TYPE_STYLES[ XP_TYPE_PRISONER ]
end

local function GetAccentColor(alpha, xpType)
    local color = GetTypeStyle(xpType).color
    return Color(color.r, color.g, color.b, alpha == nil and color.a or alpha)
end

local function GetFrameColor(alpha, xpType)
    local color = GetTypeStyle(xpType).color
    return Color(
        math.floor(color.r * 0.22),
        math.floor(color.g * 0.22),
        math.floor(color.b * 0.22),
        (XP_FRAME.BG_COLOR.a or 150) * alpha
   )
end

local function PlayUISound(path, pitch, volume)
    local ply = LocalPlayer()

    if IsValid(ply) then
        ply:EmitSound(
            path,
            0,
            math.Clamp(math.floor(tonumber(pitch) or 100), 1, 255),
            math.Clamp(tonumber(volume) or 0.85, 0, 1),
            CHAN_AUTO
       )
        return
    end

    surface.PlaySound(path)
end

local function GetCountDuration(gained)
    gained = math.max(math.floor(tonumber(gained) or 0), 0)
    return math.Clamp(
        XP_COUNT_DURATION_BASE + gained * XP_COUNT_DURATION_PER_XP,
        XP_COUNT_DURATION_BASE,
        XP_COUNT_DURATION_MAX
   )
end

local function GetItemCountDT(item, now)
    if not item then return 0 end
    return Ease(math.Clamp((now - item.start - XP_COUNT_DELAY) / item.countDuration, 0, 1), 3)
end

local function GetAnimatedTotal(item, now)
    if not item then return nil end

    local countDT = GetItemCountDT(item, now)
    return math.floor(item.before + (item.after - item.before) * countDT + 0.5)
end

local function GetReasonAlpha(item, now)
    if not item then return 0 end

    local elapsed = now - item.start
    local fadeIn = math.Clamp(elapsed / XP_REASON_FADE_TIME, 0, 1)
    local fadeOut = 1

    if now > item.fadeOutStart then
        fadeOut = 1 - math.Clamp((now - item.fadeOutStart) / XP_REASON_FADE_TIME, 0, 1)
    end

    return math.min(fadeIn, fadeOut)
end

function JB.Util.XP:GetDisplayXP(xpType)
    local now = CurTime()

    if active and (not xpType or active.xpType == xpType) then
        return self:NormalizeXP(GetAnimatedTotal(active, now))
    end

    for _, payload in ipairs(queue) do
        if not xpType or payload.xpType == xpType then
            return self:NormalizeXP(payload.before or 0)
        end
    end

    local ply = LocalPlayer()
    if IsValid(ply) and ply.GetXP then
        return self:NormalizeXP(ply:GetXP(xpType))
    end

    return 0
end

local function StartNextItem()
    if active or #queue <= 0 then return end

    local payload = table.remove(queue, 1)
    local gained = math.max((payload.after or 0) - (payload.before or 0), 0)
    if gained <= 0 then return StartNextItem() end

    local now = CurTime()
    if panelCloseStart then
        panelCloseStart = nil
        panelOpenStart = now - XP_PANEL_OPEN_TIME
    elseif not panelOpenStart then
        panelOpenStart = now
    end

    local countDuration = GetCountDuration(gained)
    local countEnd = now + XP_COUNT_DELAY + countDuration
    local fadeOutStart = countEnd + XP_REASON_HOLD_TIME

    displayedType = payload.xpType or displayedType
    active = {
        start = now,
        before = payload.before,
        after = payload.after,
        gained = gained,
        levelBefore = payload.levelBefore,
        levelAfter = payload.levelAfter,
        label = payload.label,
        xpType = displayedType,
        countDuration = countDuration,
        fadeOutStart = fadeOutStart,
        endTime = fadeOutStart + XP_REASON_FADE_TIME,
        nextLevelSound = payload.levelBefore + 1,
   }
end

local function QueueGain(payload)
    table.insert(queue, payload)

    if not IsValid(XPPanel) then
        active = nil
        panelOpenStart = nil
        panelCloseStart = nil
        panelOpened = false
        XPPanel = vgui.Create("XPPanel")
    elseif panelCloseStart then
        panelCloseStart = nil
        panelOpenStart = panelOpenStart or CurTime() - XP_PANEL_OPEN_TIME
    end
end

local function GetPanelProgress(now)
    if panelCloseStart then
        return math.Clamp(1 - (now - panelCloseStart) / XP_FADE_TIME, 0, 1)
    end

    if panelOpenStart then
        return Ease(math.Clamp((now - panelOpenStart) / XP_PANEL_OPEN_TIME, 0, 1), 10)
    end

    return 0
end

local function AdvanceActive(now)
    if not active then return end
    if now < active.endTime then return end

    active = nil

    if #queue > 0 then
        StartNextItem()
    else
        panelCloseStart = now
    end
end

local function DrawXP()
    local now = CurTime()
    local openDT = GetPanelProgress(now)
    local alpha = math.Clamp(openDT, 0, 1)
    local frameWidth = XP_FRAME.WIDTH * openDT
    local frameHeight = XP_FRAME.HEIGHT
    local x = 0
    local y = ScrH() - frameHeight

    if frameWidth > 0 then
        local color = GetFrameColor(alpha, displayedType)
        surface.SetDrawColor(color.r, color.g, color.b, color.a)
        surface.SetTexture(gradient)
        surface.DrawTexturedRect(x, y, frameWidth, frameHeight)
        surface.DrawRect(x, y, frameWidth, frameHeight)
    end

    if not active or frameWidth < XP_FRAME.WIDTH * 0.6 then return end

    local innerAlpha = alpha * math.Clamp((openDT - 0.5) / 0.5, 0, 1)
    if innerAlpha <= 0 then return end

    if not panelOpened and openDT >= 0.85 then
        PlayUISound(sounds.start, 100, 0.72)
        panelOpened = true
    end

    local item = active
    local countDT = GetItemCountDT(item, now)
    local reasonAlpha = GetReasonAlpha(item, now)

    if countDT >= 1 and not item.levelAnnouncementSent then
        item.levelAnnouncementSent = true

        if item.levelAfter > item.levelBefore then
            net.Start("JB.XPAnimationDone")
                net.WriteString(item.xpType)
                net.WriteUInt(math.Clamp(item.levelAfter, 1, JB.Util.XP.MaxLevel), 9)
            net.SendToServer()
        end
    end

    local visibleGain = math.floor(item.gained * countDT + 0.5)
    local visibleTotal = GetAnimatedTotal(item, now) or item.before
    local progress = JB.Util.XP:GetLevelProgress(visibleTotal)

    if countDT > 0 and countDT < 1 and visibleGain > 0 then
        local changed = visibleGain ~= (item.lastBlipGain or -1)

        if changed and now >= (item.nextBlip or 0) then
            local pitch = 86 + 54 * Ease(countDT, 1.35)
            PlayUISound(sounds.blip, pitch, 0.43)

            item.lastBlipGain = visibleGain
            item.nextBlip = now + 0.06
        end
    end

    if item.levelAfter > item.levelBefore then
        local nextLevel = math.max(item.nextLevelSound or (item.levelBefore + 1), item.levelBefore + 1)

        if nextLevel <= item.levelAfter and visibleTotal >= JB.Util.XP:GetXPForLevel(nextLevel) then
            PlayUISound(sounds.levelup, 100, 0.86)
            item.nextLevelSound = nextLevel + 1
        end
    end

    local logoSize = 44
    local style = GetTypeStyle(item.xpType)
    surface.SetMaterial(style.material)
    surface.SetDrawColor(255, 255, 255, 255 * innerAlpha)
    surface.DrawTexturedRect(x + 14, y + 14, logoSize, logoSize)
    draw.NoTexture()

    local cx = x + frameWidth / 2
    local contentAlpha = innerAlpha * reasonAlpha
    local label = item.label or "XP EARNED"

    draw.SimpleTextOutlined(
        label,
        "XPTitle",
        cx,
        y + 20,
        Color(255, 255, 255, 255 * contentAlpha),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_CENTER,
        2,
        Color(0, 0, 0, 100 * contentAlpha)
   )

    draw.SimpleTextOutlined(
        "+" .. string.format("%0.0f", visibleGain) .. " XP",
        "XPFinal",
        cx,
        y + 58,
        Color(255, 255, 255, 255 * contentAlpha),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_CENTER,
        2,
        Color(0, 0, 0, 100 * contentAlpha)
   )

    local displayedLevel = countDT >= 1 and item.levelAfter or item.levelBefore
    local levelText = "LEVEL " .. tostring(displayedLevel)

    draw.SimpleTextOutlined(
        levelText,
        "XPDescription",
        x + 22,
        y + 91,
        GetAccentColor(255 * innerAlpha, item.xpType),
        TEXT_ALIGN_LEFT,
        TEXT_ALIGN_CENTER,
        1,
        Color(0, 0, 0, 100 * innerAlpha)
   )

    local barX = x + 22
    local barY = y + 105
    local barW = math.max(frameWidth - 44, 0)
    local barH = 9

    surface.SetDrawColor(0, 0, 0, 115 * innerAlpha)
    surface.DrawRect(barX, barY, barW, barH)

    surface.SetDrawColor(GetAccentColor(235 * innerAlpha, item.xpType))
    surface.DrawRect(barX, barY, barW * math.Clamp(progress.fraction or 0, 0, 1), barH)

    local progressText
    if progress.max_level then
        progressText = "MAX LEVEL"
    else
        progressText = string.format(
            "%d / %d to Level %d",
            math.floor(progress.progress or 0),
            math.floor(progress.needed or 0),
            progress.level + 1
       )
    end

    draw.SimpleTextOutlined(
        progressText,
        "XPSmall",
        x + 22,
        y + 127,
        Color(255, 255, 255, 225 * innerAlpha),
        TEXT_ALIGN_LEFT,
        TEXT_ALIGN_CENTER,
        1,
        Color(0, 0, 0, 100 * innerAlpha)
   )
end

local PANEL = {}

function PANEL:Init()
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:SetZPos(-95)
end

function PANEL:Think()
    self:SetPos(ScrW() - XP_FRAME.WIDTH, 0)
    self:SetSize(XP_FRAME.WIDTH, ScrH())

    local now = CurTime()

    if not active and #queue > 0 and not panelCloseStart then
        StartNextItem()
    end

    AdvanceActive(now)

    if not active and #queue <= 0 then
        if panelCloseStart then
            if now - panelCloseStart >= XP_FADE_TIME then
                self:Remove()
                panelOpenStart = nil
                panelCloseStart = nil
                panelOpened = false
                return
            end
        elseif panelOpenStart then
            panelCloseStart = now
        else
            self:Remove()
        end
    end
end

function PANEL:Paint()
    DrawXP()
end

vgui.Register("XPPanel", PANEL)

net.Receive("JB.XPGain", function()
    local before = net.ReadUInt(24)
    local after = net.ReadUInt(24)
    local levelBefore = net.ReadUInt(9)
    local levelAfter = net.ReadUInt(9)
    local label = net.ReadString()
    local xpType = net.ReadString()

    QueueGain({
        before = before,
        after = after,
        levelBefore = levelBefore,
        levelAfter = levelAfter,
        label = label,
        xpType = xpType,
   })
end)

local levelUpWhite = Color(255, 255, 255, 255)
local levelUpGold = Color(255, 200, 0, 255)

local function AddLevelUpChatLine(leveledPlayer, fallbackName, level, xpType)
    local name = tostring(fallbackName or "Player")
    local nameColor = GetTypeStyle(xpType).color
    local xpTypeName = string.upper(string.sub(xpType, 1, 1)) .. string.sub(xpType, 2, #xpType)

    if IsValid(leveledPlayer) and leveledPlayer:IsPlayer() then
        name = tostring(leveledPlayer:Name() or fallbackName or "Player")
    end

    local levelText = xpTypeName .. " Level " .. tostring(math.Clamp(math.floor(tonumber(level) or 1), 1, JB.Util.XP.MaxLevel))

    if chat and chat.AddText then
        chat.AddText(nameColor, name, levelUpWhite, " reached ", levelUpGold, levelText, levelUpWhite, "!")
    else
        MsgN(name .. " reached " .. levelText .. "!")
    end
end

net.Receive("JB.XPLevelUpChat", function()
    local leveledPlayer = net.ReadEntity()
    local fallbackName = net.ReadString()
    local xpType = net.ReadString()
    local level = net.ReadUInt(9)

    AddLevelUpChatLine(leveledPlayer, fallbackName, level, xpType)
end)
