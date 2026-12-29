--[[
    neoJailbreak
    Copyright (c) 2026 KiwifruitDev
    https://github.com/KiwifruitDev/neoJailbreak
]]--

local cutscene = {
    active = false,
    receivedData = false,
    modeIndex = 1,
    phase = "in",
    phaseStart = 0,
    phaseDuration = 0.8,
    fadeAlpha = 255,
    modeStart = 0,
    lastCameraPosition = nil,
    nextPVSUpdate = 0,
    menuOpen = false,
    trackingPairs = nil
}

local doorClasses = {
    func_door = true,
    func_door_rotating = true,
    func_movelinear = true,
    prop_door_rotating = true
}
local doorFilter = {}

local function clampToBounds(position)
    local bounds = cutscene.data and cutscene.data.bounds
    if not bounds then return position end
    return Vector(
        math.Clamp(position.x, bounds.min[1] + 8, bounds.max[1] - 8),
        math.Clamp(position.y, bounds.min[2] + 8, bounds.max[2] - 8),
        math.Clamp(position.z, bounds.min[3] + 8, bounds.max[3] - 8)
    )
end

local function isWater(position)
    return bit.band(util.PointContents(position), CONTENTS_WATER) ~= 0
end

local function isCameraClear(position)
    local trace = util.TraceHull({
        start = position,
        endpos = position,
        mins = Vector(-8, -8, -8),
        maxs = Vector(8, 8, 8),
        mask = MASK_SOLID_BRUSHONLY,
        filter = doorFilter
    })
    return not trace.Hit and not trace.StartSolid and not trace.AllSolid
end

local function resolveCameraPosition(startPosition, desiredPosition)
    local position = clampToBounds(desiredPosition)
    local blocked = false
    if isWater(position) then
        for height = 32, 512, 32 do
            local aboveWater = clampToBounds(position + Vector(0, 0, height))
            if not isWater(aboveWater) and isCameraClear(aboveWater) then
                position = aboveWater
                break
            end
        end
    end

    local trace = util.TraceHull({
        start = startPosition or position,
        endpos = position,
        mins = Vector(-8, -8, -8),
        maxs = Vector(8, 8, 8),
        mask = MASK_SOLID_BRUSHONLY,
        filter = doorFilter
    })
    if trace.Hit and not trace.StartSolid and not trace.AllSolid then
        blocked = true
        local direction = position - (startPosition or position)
        if direction:LengthSqr() > 0 then
            position = clampToBounds(trace.HitPos - direction:GetNormalized() * 8)
        else
            for height = 32, 256, 32 do
                local aboveBlockedCamera = clampToBounds(position + Vector(0, 0, height))
                if not isWater(aboveBlockedCamera) and isCameraClear(aboveBlockedCamera) then
                    position = aboveBlockedCamera
                    break
                end
            end
        end
    elseif trace.StartSolid or trace.AllSolid then
        blocked = true
        for height = 32, 256, 32 do
            local aboveBlockedCamera = clampToBounds(position + Vector(0, 0, height))
            if not isWater(aboveBlockedCamera) and isCameraClear(aboveBlockedCamera) then
                position = aboveBlockedCamera
                break
            end
        end
    end

    return position, blocked
end

local function refreshDoorFilter()
    doorFilter = {}
    for _, entity in ipairs(ents.GetAll()) do
        if doorClasses[entity:GetClass()] then
            doorFilter[#doorFilter + 1] = entity
        end
    end
end

local function getLivingTeamPlayers(teamID)
    local players = {}
    for _, target in ipairs(team.GetPlayers(teamID)) do
        if IsValid(target) and target:Alive() then
            players[#players + 1] = target
        end
    end
    return players
end

local function getNearestPlayerPairs()
    local guards = getLivingTeamPlayers(TEAM_GUARD)
    local prisoners = getLivingTeamPlayers(TEAM_PRISONER)
    local candidates = {}

    for _, guard in ipairs(guards) do
        for _, prisoner in ipairs(prisoners) do
            candidates[#candidates + 1] = {
                guard = guard,
                prisoner = prisoner,
                distance = guard:GetPos():DistToSqr(prisoner:GetPos())
            }
        end
    end
    table.sort(candidates, function(first, second) return first.distance < second.distance end)

    local pairs = {}
    local usedGuards = {}
    local usedPrisoners = {}
    for _, candidate in ipairs(candidates) do
        if usedGuards[candidate.guard] or usedPrisoners[candidate.prisoner] then continue end
        usedGuards[candidate.guard] = true
        usedPrisoners[candidate.prisoner] = true
        pairs[#pairs + 1] = {candidate.guard, candidate.prisoner}
        if #pairs == math.min(#guards, #prisoners) then break end
    end
    return pairs
end

local function getTrackingPairs()
    if cutscene.trackingPairs and #cutscene.trackingPairs > 0 then
        local validPairs = true
        for _, pair in ipairs(cutscene.trackingPairs) do
            if not IsValid(pair[1]) or not IsValid(pair[2])
                or not pair[1]:Alive() or not pair[2]:Alive()
                or pair[1]:Team() ~= TEAM_GUARD or pair[2]:Team() ~= TEAM_PRISONER then
                validPairs = false
                break
            end
        end
        if validPairs then return cutscene.trackingPairs end
    end

    cutscene.trackingPairs = getNearestPlayerPairs()
    return cutscene.trackingPairs
end

local function catmullRom(t, first, second, third, fourth)
    local squared = t * t
    local cubed = squared * t
    return 0.5 * (
        2 * second +
        (-first + third) * t +
        (2 * first - 5 * second + 4 * third - fourth) * squared +
        (-first + 3 * second - 3 * third + fourth) * cubed
    )
end

local function getStaticCamera(mode, progress)
    local frames = mode.frames
    local segmentProgress = math.Clamp(progress, 0, 1) * (#frames - 1)
    local segment = math.min(math.floor(segmentProgress) + 1, #frames - 1)
    local t = segmentProgress - (segment - 1)
    local first = frames[math.max(segment - 1, 1)]
    local second = frames[segment]
    local third = frames[segment + 1]
    local fourth = frames[math.min(segment + 2, #frames)]

    local function interpolate(key)
        return Vector(
            math.Clamp(catmullRom(t, first[key][1], second[key][1], third[key][1], fourth[key][1]), -16384, 16384),
            math.Clamp(catmullRom(t, first[key][2], second[key][2], third[key][2], fourth[key][2]), -16384, 16384),
            math.Clamp(catmullRom(t, first[key][3], second[key][3], third[key][3], fourth[key][3]), -16384, 16384)
        )
    end

    local position = clampToBounds(interpolate("position"))
    local target = interpolate("target")
    local linearPosition = clampToBounds(Vector(
        second.position[1] + (third.position[1] - second.position[1]) * t,
        second.position[2] + (third.position[2] - second.position[2]) * t,
        second.position[3] + (third.position[3] - second.position[3]) * t
    ))
    return position, (target - position):Angle(), linearPosition
end

local function getTrackingCamera(mode)
    local targets = mode.targets
    if not targets or not IsValid(targets[1]) or not IsValid(targets[2]) then return end

    local first = targets[1]:WorldSpaceCenter()
    local second = targets[2]:WorldSpaceCenter()
    local center = (first + second) / 2
    local span = first:Distance(second)
    local distance = math.Clamp(span * 0.65 + 300, 360, 900)
    local orbit = CurTime() * 0.08
    local desired = center + Vector(math.cos(orbit) * distance, math.sin(orbit) * distance, math.max(220, span * 0.45 + 120))
    local position = clampToBounds(desired)
    local trace = util.TraceHull({
        start = center,
        endpos = position,
        mins = Vector(-8, -8, -8),
        maxs = Vector(8, 8, 8),
        mask = MASK_SOLID_BRUSHONLY,
        filter = doorFilter
    })
    if trace.Hit then position = trace.HitPos - (position - center):GetNormalized() * 24 end
    position = clampToBounds(position)
    return position, (center - position):Angle()
end

local function getModeList()
    local staticModes = {}
    for _, mode in ipairs(cutscene.data and cutscene.data.modes or {}) do
        if #mode.frames >= 2 then staticModes[#staticModes + 1] = mode end
    end

    local trackingModes = {}
    local pairs = getTrackingPairs()
    if #pairs > 0 then
        local pairDuration = math.max(3, 20 / #pairs)
        for index, pair in ipairs(pairs) do
            trackingModes[#trackingModes + 1] = {
                name = "tracking_" .. index,
                duration = pairDuration,
                frames = {},
                targets = pair
            }
        end
    end

    local modes = {}
    local nextTrackingMode = 1
    for index, mode in ipairs(staticModes) do
        modes[#modes + 1] = mode
        if index % 3 == 0 and trackingModes[nextTrackingMode] then
            modes[#modes + 1] = trackingModes[nextTrackingMode]
            nextTrackingMode = nextTrackingMode + 1
        end
    end
    while trackingModes[nextTrackingMode] do
        modes[#modes + 1] = trackingModes[nextTrackingMode]
        nextTrackingMode = nextTrackingMode + 1
    end
    return modes
end

local function startFadeIn()
    cutscene.phase = "in"
    cutscene.phaseStart = CurTime()
    cutscene.fadeAlpha = 255
    cutscene.modeStart = CurTime()
    cutscene.lastCameraPosition = nil
end

local function startNextMode()
    local modes = getModeList()
    if #modes == 0 then
        cutscene.phase = "waiting"
        cutscene.fadeAlpha = 255
        return
    end
    cutscene.modeIndex = cutscene.modeIndex % #modes + 1
    startFadeIn()
end

local function openTeamMenu()
    if cutscene.menuOpen then return end
    JB.MENU_TEAM(true)
    cutscene.menuOpen = true
end

local function requestCameraData()
    cutscene.active = true
    JB.Cutscene.Active = true
    cutscene.receivedData = false
    cutscene.fadeAlpha = 255
    cutscene.phase = "waiting"
    openTeamMenu()
    net.Start("JB.Cutscene.Request")
    net.SendToServer()
end

JB.Cutscene = {}
function JB.Cutscene.EndLocal()
    cutscene.active = false
    JB.Cutscene.Active = false
    cutscene.phase = "waiting"
    cutscene.fadeAlpha = 0
    cutscene.lastCameraPosition = nil
    cutscene.nextPVSUpdate = 0
    cutscene.trackingPairs = nil
    cutscene.menuOpen = false
end

net.Receive("JB.Cutscene.Begin", requestCameraData)
net.Receive("JB.Cutscene.End", JB.Cutscene.EndLocal)
net.Receive("JB.Cutscene.Sync", function()
    refreshDoorFilter()
    cutscene.data = net.ReadTable() or {}
    local shouldStart = net.ReadBool()
    cutscene.receivedData = true
    if shouldStart then
        cutscene.active = true
        JB.Cutscene.Active = true
        cutscene.lastCameraPosition = nil
        cutscene.nextPVSUpdate = 0
        cutscene.trackingPairs = nil
        cutscene.modeIndex = 0
        startNextMode()
        openTeamMenu()
        if JB.BackgroundMusic then JB.BackgroundMusic:Play("waitingforplayers") end
    else
        cutscene.active = false
        JB.Cutscene.Active = false
        cutscene.fadeAlpha = 0
    end
end)

hook.Add("CalcView", "JB.Cutscene.CalcView", function(_, origin, angles, fov)
    if not cutscene.active then return end
    if not cutscene.receivedData then
        return {origin = origin, angles = angles, fov = fov, drawviewer = true}
    end

    local modes = getModeList()
    local mode = modes[cutscene.modeIndex]
    if not mode then return end

    local position, viewAngles, linearPosition
    if string.StartWith(mode.name, "tracking_") then
        position, viewAngles = getTrackingCamera(mode)
    else
        local progress = (CurTime() - cutscene.modeStart) / mode.duration
        position, viewAngles, linearPosition = getStaticCamera(mode, progress)
    end
    if not position then return end
    local blocked
    position, blocked = resolveCameraPosition(cutscene.lastCameraPosition, position)
    if blocked and linearPosition then
        local linearPositionSafe, linearBlocked = resolveCameraPosition(cutscene.lastCameraPosition, linearPosition)
        if not linearBlocked then position = linearPositionSafe end
    end
    cutscene.lastCameraPosition = position
    if cutscene.active and LocalPlayer():Team() == TEAM_SPECTATOR and CurTime() >= cutscene.nextPVSUpdate then
        cutscene.nextPVSUpdate = CurTime() + 0.15
        net.Start("JB.Cutscene.PVS")
        net.WriteVector(position)
        net.SendToServer()
    end
    viewAngles = Angle(0, viewAngles.y, 0)

    return {
        origin = position,
        angles = viewAngles,
        fov = 75,
        drawviewer = true
    }
end)

hook.Add("Think", "JB.Cutscene.Advance", function()
    if not cutscene.active or not cutscene.receivedData then return end

    if cutscene.phase == "in" then
        local progress = math.Clamp((CurTime() - cutscene.phaseStart) / cutscene.phaseDuration, 0, 1)
        cutscene.fadeAlpha = 255 * (1 - progress)
        if progress >= 1 then cutscene.phase = "playing" end
    elseif cutscene.phase == "playing" then
        local modes = getModeList()
        local mode = modes[cutscene.modeIndex]
        local fadeStart = mode and cutscene.modeStart + math.max(0, mode.duration - cutscene.phaseDuration)
        if mode and CurTime() >= fadeStart then
            cutscene.phase = "out"
            cutscene.phaseStart = fadeStart
        elseif not mode and #modes > 0 then
            cutscene.modeIndex = 1
            startFadeIn()
        end
    elseif cutscene.phase == "out" then
        local progress = math.Clamp((CurTime() - cutscene.phaseStart) / cutscene.phaseDuration, 0, 1)
        cutscene.fadeAlpha = 255 * progress
        if progress >= 1 then startNextMode() end
    end
end)

hook.Add("HUDPaint", "JB.Cutscene.Curtain", function()
    if not cutscene.active then return end
    if not cutscene.receivedData then cutscene.fadeAlpha = 255 end
    if cutscene.fadeAlpha > 0 then
        surface.SetDrawColor(0, 0, 0, cutscene.fadeAlpha)
        surface.DrawRect(0, 0, ScrW(), ScrH())
    end
    local headerY = ScrH() / 2 - (ScrH() - 200) / 2 + 28
    draw.SimpleText(GetHostName(), "JBExtraExtraLarge", ScrW() / 2 + 2, headerY + 2, Color(0, 0, 0, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(GetHostName(), "JBExtraExtraLarge", ScrW() / 2, headerY, JB.Color.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Jail Break gamemode by Excl", "JBNormal", ScrW() / 2 + 1, headerY + 39, Color(0, 0, 0, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Jail Break gamemode by Excl", "JBNormal", ScrW() / 2, headerY + 37, JB.Color.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("CreateMove", "JB.Cutscene.LockControls", function(command)
    if not cutscene.active then return end
    command:ClearMovement()
    command:ClearButtons()
    return true
end)

hook.Add("InitPostEntity", "JB.Cutscene.RequestCameraData", function()
    timer.Simple(0.5, function()
        if not cutscene.active then
            net.Start("JB.Cutscene.Request")
            net.SendToServer()
        end
    end)
end)
