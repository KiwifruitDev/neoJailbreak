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

local queue = {}
local active = nil
local nextTry = 0

local XP_COUNT_DELAY = 0.48
local XP_COUNT_DURATION_BASE = 2
local XP_COUNT_DURATION_PER_XP = 0.0035
local XP_COUNT_DURATION_MAX = 6
local XP_HOLD_TIME = 2.2
local XP_FADE_TIME = 0.75
local XP_MERGE_WINDOW = 0.5
local XP_QUEUE_DELAY = 0.1

surface.CreateFont("XPFinal", {font = "Bebas Neue", size = 54, weight = 500})
surface.CreateFont("XPTitle", {font = "Bebas Neue", size = 27, weight = 100})
surface.CreateFont("XPDescription", {font = "verdana", size = 16, weight = 100})
surface.CreateFont("XPSmall", {font = "verdana", size = 13, weight = 100})

local function Ease(t, power)
    t = math.Clamp(tonumber(t) or 0, 0, 1)
    power = tonumber(power) or 4
    return 1 - math.pow(1 - t, power)
end

local function PayoutActive()
    return payout and payout.IsActive and payout.IsActive() == true
end

local function GetFrameColor()
    if PAYOUT_COLOR and PAYOUT_COLOR[1] then
        local color = PAYOUT_COLOR[1]
        local alpha = 150

        if Scoreboard and Scoreboard.Customization and Scoreboard.Customization.ColorTabInnerActive then
            alpha = Scoreboard.Customization.ColorTabInnerActive.a
        end

        return Color(color.r, color.g, color.b, alpha)
    end

    if Scoreboard and Scoreboard.Customization and Scoreboard.Customization.ColorTabInnerActive then
        local color = Scoreboard.Customization.ColorTabInnerActive
        return Color(color.r, color.g, color.b, color.a)
    end

    return Color(XP_FRAME.BG_COLOR.r, XP_FRAME.BG_COLOR.g, XP_FRAME.BG_COLOR.b, XP_FRAME.BG_COLOR.a)
end

local function GetAccentColor(alpha)
    local color = nil

    if PAYOUT_COLOR and PAYOUT_COLOR[2] then
        color = PAYOUT_COLOR[2]
    elseif Scoreboard and Scoreboard.Customization and Scoreboard.Customization.ColorTabHighlight then
        color = Scoreboard.Customization.ColorTabHighlight
    else
        color = Color(253, 200, 40, 255)
    end

    return Color(color.r, color.g, color.b, alpha == nil and color.a or alpha)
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

local function GetAnimatedTotal(state)
    if not state then return nil end

    local now = state.pausedAt or CurTime()
    local dt = math.max(now - state.start, 0)
    local countDT = Ease(math.Clamp((dt - XP_COUNT_DELAY) / state.countDuration, 0, 1), 3)

    return math.floor(state.before + (state.after - state.before) * countDT + 0.5)
end

function JB.Util.XP:GetDisplayXP()
    if active then
        return self:NormalizeXP(GetAnimatedTotal(active) or active.before or 0)
    end

    if queue[1] then
        return self:NormalizeXP(queue[1].before or 0)
    end

    local ply = LocalPlayer()
    if IsValid(ply) and ply.GetXP then
        return self:NormalizeXP(ply:GetXP())
    end

    return 0
end

local function StartNext()
    if active or #queue <= 0 or PayoutActive() then return end
    if (queue[1].readyAt or 0) > CurTime() then return end

    local payload = table.remove(queue, 1)
    local gained = math.max((payload.after or 0) - (payload.before or 0), 0)
    if gained <= 0 then return StartNext() end

    active = {
        start = CurTime(),
        before = payload.before,
        after = payload.after,
        gained = gained,
        levelBefore = payload.levelBefore,
        levelAfter = payload.levelAfter,
        label = payload.label,
        countDuration = GetCountDuration(gained),
        nextLevelSound = payload.levelBefore + 1,
        opened = false,
   }

    active.duration = XP_COUNT_DELAY + active.countDuration + XP_HOLD_TIME
end

local function QueueGain(payload)
    payload.received = CurTime()
    payload.readyAt = payload.received + XP_QUEUE_DELAY

    local previous = queue[#queue]
    if previous
        and previous.label == payload.label
        and previous.after == payload.before
        and payload.received - (previous.received or 0) <= XP_MERGE_WINDOW then

        previous.after = payload.after
        previous.levelAfter = payload.levelAfter
        previous.received = payload.received
        previous.readyAt = payload.readyAt
    else
        table.insert(queue, payload)
    end

    if not IsValid(XPPanel) then
        XPPanel = vgui.Create("XPPanel")
    end

end

local function DrawXP()
    if not active then return end

    local now = CurTime()
    local dt = now - active.start
    local openDT = Ease(dt / 0.5, 10)
    local alpha = math.Clamp(openDT, 0, 1)

    if dt > active.duration then
        active.fadeout = active.fadeout or now
    end

    if active.fadeout then
        alpha = math.Clamp(1 - (now - active.fadeout) / XP_FADE_TIME, 0, 1)

        if alpha <= 0 then
            active = nil
            StartNext()
            return
        end
    elseif not active.opened and openDT >= 0.85 then
        PlayUISound(sounds.start, 100, 0.72)
        active.opened = true
    end

    local frameWidth = XP_FRAME.WIDTH * openDT
    local frameHeight = XP_FRAME.HEIGHT
    local x = 0
    local y = ScrH() - frameHeight
    local brt = 255 * (1 - alpha)
    local color = GetFrameColor()

    surface.SetDrawColor(
        math.min(color.r + brt, 255),
        math.min(color.g + brt, 255),
        math.min(color.b + brt, 255),
        color.a * alpha
   )

    surface.SetTexture(gradient)
    surface.DrawTexturedRect(x, y, frameWidth, frameHeight)
    surface.DrawRect(x, y, frameWidth, frameHeight)

    if frameWidth < XP_FRAME.WIDTH * 0.6 then return end

    local innerAlpha = alpha * math.Clamp((openDT - 0.5) / 0.5, 0, 1)
    local countDT = Ease(math.Clamp((dt - XP_COUNT_DELAY) / active.countDuration, 0, 1), 3)

    if countDT >= 1 and active.levelAfter > active.levelBefore and not active.levelAnnouncementSent then
        active.levelAnnouncementSent = true

        net.Start("JB.XPAnimationDone")
            net.WriteUInt(math.Clamp(active.levelAfter, 1, JB.Util.XP.MaxLevel), 9)
        net.SendToServer()
    end

    local visibleGain = math.floor(active.gained * countDT + 0.5)
    local visibleTotal = GetAnimatedTotal(active) or active.before
    local progress = JB.Util.XP:GetLevelProgress(visibleTotal)

    if countDT > 0 and countDT < 1 and visibleGain > 0 and not active.fadeout then
        local changed = visibleGain ~= (active.lastBlipGain or -1)

        if changed and now >= (active.nextBlip or 0) then
            local pitch = 86 + 54 * Ease(countDT, 1.35)
            PlayUISound(sounds.blip, pitch, 0.43)

            active.lastBlipGain = visibleGain
            active.nextBlip = now + 0.06
        end
    end

    if active.levelAfter > active.levelBefore then
        local nextLevel = math.max(active.nextLevelSound or (active.levelBefore + 1), active.levelBefore + 1)

        if nextLevel <= active.levelAfter and visibleTotal >= JB.Util.XP:GetXPForLevel(nextLevel) then
            PlayUISound(sounds.levelup, 100, 0.86)
            active.nextLevelSound = nextLevel + 1
        end
    end

    local cx = x + frameWidth / 2
    local label = active.label or "XP EARNED"

    draw.SimpleTextOutlined(
        label,
        "XPTitle",
        cx,
        y + 20,
        Color(255, 255, 255, 255 * innerAlpha),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_CENTER,
        2,
        Color(0, 0, 0, 100 * innerAlpha)
   )

    draw.SimpleTextOutlined(
        "+" .. string.format("%0.0f", visibleGain) .. " XP",
        "XPFinal",
        cx,
        y + 58,
        Color(255, 255, 255, 255 * innerAlpha),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_CENTER,
        2,
        Color(0, 0, 0, 100 * innerAlpha)
   )

    local levelText = "LEVEL " .. tostring(progress.level)
    if active.levelAfter > active.levelBefore and countDT < 1 then
        levelText = "LEVEL " .. tostring(active.levelBefore) .. " -> " .. tostring(active.levelAfter)
    end

    draw.SimpleTextOutlined(
        levelText,
        "XPDescription",
        x + 22,
        y + 91,
        GetAccentColor(255 * innerAlpha),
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

    surface.SetDrawColor(GetAccentColor(235 * innerAlpha))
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

    if active and PayoutActive() then
        active.pausedAt = active.pausedAt or CurTime()
    elseif active and active.pausedAt then
        local pauseTime = CurTime() - active.pausedAt
        active.start = active.start + pauseTime

        if active.fadeout then
            active.fadeout = active.fadeout + pauseTime
        end

        if active.nextBlip then
            active.nextBlip = active.nextBlip + pauseTime
        end

        active.pausedAt = nil
    end

    if not active and #queue > 0 and CurTime() >= nextTry then
        nextTry = CurTime() + 0.05
        StartNext()
    end

    if not active and #queue <= 0 then
        self:Remove()
    end
end

function PANEL:Paint()
    if active and active.pausedAt then return end
    DrawXP()
end

vgui.Register("XPPanel", PANEL)

net.Receive("JB.XPGain", function()
    local before = net.ReadUInt(24)
    local after = net.ReadUInt(24)
    local levelBefore = net.ReadUInt(9)
    local levelAfter = net.ReadUInt(9)
    local label = net.ReadString()

    QueueGain({
        before = before,
        after = after,
        levelBefore = levelBefore,
        levelAfter = levelAfter,
        label = label,
   })
end)

local levelUpWhite = Color(255, 255, 255, 255)
local levelUpGold = Color(255, 200, 0, 255)
local levelUpFallbackName = Color(255, 255, 100, 255)

local function AddLevelUpChatLine(leveledPlayer, fallbackName, level)
    local name = tostring(fallbackName or "Player")
    local nameColor = levelUpFallbackName

    if IsValid(leveledPlayer) and leveledPlayer:IsPlayer() then
        name = tostring(leveledPlayer:Name() or fallbackName or "Player")

        if GTowerChat and GTowerChat.Color and GTowerChat.Color:GetBool() and leveledPlayer.GetDisplayTextColor then
            nameColor = leveledPlayer:GetDisplayTextColor()
        end
    end

    local levelText = "Level " .. tostring(math.Clamp(math.floor(tonumber(level) or 1), 1, JB.Util.XP.MaxLevel)) .. "!"
    local addedToTowerChat = false

    if GTowerChat and not IsValid(GTowerChat.Chat) and CreateGChat then
        CreateGChat(true)
    end

    if GTowerChat and IsValid(GTowerChat.Chat) and GTowerChat.Chat.textpanel and GTowerChat.Chat.textpanel.Text then
        local chatPanel = GTowerChat.Chat
        local richText = chatPanel.textpanel.Text
        local filter = chatPanel.GetFilterForType and chatPanel:GetFilterForType("Server") or 0
        local font = GTowerChat.ChatFont or "ChatVerdana16"

        richText:Add(name, nameColor, font, nil, nil, nil, filter)
        richText:Add(" reached ", levelUpWhite, font, nil, nil, nil, filter)
        richText:Add(levelText .. "\n", levelUpGold, font, nil, nil, nil, filter, true)
        chatPanel.textpanel:InvalidateLayout()
        addedToTowerChat = true
    end

    if chat and chat.AddText then
        chat.AddText(nameColor, name, levelUpWhite, " reached ", levelUpGold, levelText)
    elseif not addedToTowerChat then
        MsgN(name .. " reached " .. levelText)
    end
end

net.Receive("JB.XPLevelUpChat", function()
    local leveledPlayer = net.ReadEntity()
    local fallbackName = net.ReadString()
    local level = net.ReadUInt(9)

    AddLevelUpChatLine(leveledPlayer, fallbackName, level)
end)
