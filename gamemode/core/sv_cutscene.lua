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

-- Generates and sends background camera movement data to new players
-- This is handled serverside because it relies on all entities (outside PVS)

local cameraData
local cameraDataReady = false
local pendingRequests = {}
local sendCameraData
local maxKeyframeDistance = 1200
local minKeyframeSeparation = 96
local doorClasses = {
    func_door = true,
    func_door_rotating = true,
    func_movelinear = true,
    prop_door_rotating = true
}
local doorFilter = {}

util.AddNetworkString("JB.Cutscene.Begin")
util.AddNetworkString("JB.Cutscene.End")
util.AddNetworkString("JB.Cutscene.Request")
util.AddNetworkString("JB.Cutscene.Sync")
util.AddNetworkString("JB.Cutscene.PVS")

local function vectorData(vector)
    return {vector.x, vector.y, vector.z}
end

local function refreshDoorFilter()
    doorFilter = {}
    for _, entity in ipairs(ents.GetAll()) do
        if doorClasses[entity:GetClass()] then
            doorFilter[#doorFilter + 1] = entity
        end
    end
end

local function isWater(position)
    return bit.band(util.PointContents(position), CONTENTS_WATER) ~= 0
end

local function isWithinBounds(position, bounds)
    return position.x >= bounds.min[1] and position.x <= bounds.max[1]
        and position.y >= bounds.min[2] and position.y <= bounds.max[2]
        and position.z >= bounds.min[3] and position.z <= bounds.max[3]
end

local function findNearestNavPoint(position, areas)
    local nearestPoint
    local nearestDistance = 1024 * 1024
    for _, area in ipairs(areas) do
        local point = area:GetClosestPointOnArea(position)
        local distance = point:DistToSqr(position)
        if distance < nearestDistance and not isWater(point + Vector(0, 0, 8)) then
            nearestPoint = point
            nearestDistance = distance
        end
    end
    return nearestPoint
end

local function getNavigationBounds(areas)
    local bounds = {
        min = {math.huge, math.huge, math.huge},
        max = {-math.huge, -math.huge, -math.huge}
    }

    for _, area in ipairs(areas) do
        local center = area:GetCenter()
        local halfX = area:GetSizeX() / 2
        local halfY = area:GetSizeY() / 2
        bounds.min[1] = math.min(bounds.min[1], center.x - halfX)
        bounds.max[1] = math.max(bounds.max[1], center.x + halfX)
        bounds.min[2] = math.min(bounds.min[2], center.y - halfY)
        bounds.max[2] = math.max(bounds.max[2], center.y + halfY)
        bounds.min[3] = math.min(bounds.min[3], center.z - 128)
        bounds.max[3] = math.max(bounds.max[3], center.z + 768)
    end

    if #areas == 0 then
        bounds.min = {-16384, -16384, -16384}
        bounds.max = {16384, 16384, 16384}
    end

    return bounds
end

local function canConnectFrames(first, second)
    if first:DistToSqr(second) > maxKeyframeDistance * maxKeyframeDistance then return false end
    local trace = util.TraceHull({
        start = first,
        endpos = second,
        mins = Vector(-8, -8, -8),
        maxs = Vector(8, 8, 8),
        mask = MASK_SOLID_BRUSHONLY,
        filter = doorFilter
    })
    return not trace.Hit and not trace.StartSolid and not trace.AllSolid
end

local function prepareCameraFrame(point, bounds, areas)
    if not isWithinBounds(point.target, bounds) then return end
    local ground = point.ground or findNearestNavPoint(point.position, areas)
    if not ground then return end

    local desiredHeight = point.cameraHeight or math.max(math.abs(point.position.z - point.target.z), 64)
    for _, heightOffset in ipairs({0, 32, 64, 128, 256}) do
        local height = desiredHeight + heightOffset
        local position = ground + Vector(0, 0, height)
        if not isWithinBounds(position, bounds) or isWater(position) then continue end

        local clearance = util.TraceHull({
            start = position,
            endpos = position,
            mins = Vector(-8, -8, -8),
            maxs = Vector(8, 8, 8),
            mask = MASK_SOLID_BRUSHONLY,
            filter = doorFilter
        })
        if clearance.Hit or clearance.StartSolid or clearance.AllSolid then continue end

        local sight = util.TraceLine({
            start = position,
            endpos = point.target,
            mask = MASK_SOLID_BRUSHONLY,
            filter = doorFilter
        })
        if sight.Hit or sight.StartSolid then continue end

        return {
            position = position,
            target = point.target,
            ground = ground
        }
    end
end

local function createModes(name, duration, points, bounds, areas, usedPositions)
    usedPositions = usedPositions or {}
    local paths = {}
    local currentPath = {}
    local function finishPath()
        if #currentPath >= 2 then
            paths[#paths + 1] = currentPath
            for _, frame in ipairs(currentPath) do
                usedPositions[#usedPositions + 1] = frame.position
            end
        end
        currentPath = {}
    end

    for _, point in ipairs(points) do
        local frame = prepareCameraFrame(point, bounds, areas)
        if not frame then
            finishPath()
            continue
        end

        local separated = true
        for _, previous in ipairs(currentPath) do
            if previous.position:DistToSqr(frame.position) < minKeyframeSeparation * minKeyframeSeparation then
                separated = false
                break
            end
        end
        if separated then
            for _, previous in ipairs(usedPositions) do
                if previous:DistToSqr(frame.position) < minKeyframeSeparation * minKeyframeSeparation then
                    separated = false
                    break
                end
            end
        end
        if not separated then continue end

        local connected = true
        for _, previous in ipairs(currentPath) do
            if not canConnectFrames(previous.position, frame.position) then
                connected = false
                break
            end
        end
        if not connected then
            finishPath()
            local overlapsUsedFrame = false
            for _, previous in ipairs(usedPositions) do
                if previous:DistToSqr(frame.position) < minKeyframeSeparation * minKeyframeSeparation then
                    overlapsUsedFrame = true
                    break
                end
            end
            if overlapsUsedFrame then continue end
        end
        currentPath[#currentPath + 1] = frame
    end

    finishPath()

    local modes = {}
    for index, path in ipairs(paths) do
        local frames = {}
        for _, frame in ipairs(path) do
            frames[#frames + 1] = {
                position = vectorData(frame.position),
                target = vectorData(frame.target),
                ground = vectorData(frame.ground)
            }
        end
        modes[#modes + 1] = {
            name = #paths > 1 and name .. "_" .. index or name,
            duration = duration,
            frames = frames
        }
    end
    return modes
end

local function appendModes(destination, additions)
    for _, mode in ipairs(additions or {}) do
        destination[#destination + 1] = mode
    end
end

local function getSpawnClusters(spawns)
    local clusters = {}
    local visited = {}

    for startIndex in ipairs(spawns) do
        if visited[startIndex] then continue end

        local cluster = {}
        local pending = {startIndex}
        visited[startIndex] = true

        while #pending > 0 do
            local index = table.remove(pending)
            local member = spawns[index]
            cluster[#cluster + 1] = member

            for candidateIndex, candidate in ipairs(spawns) do
                if visited[candidateIndex] then continue end
                local delta = candidate:GetPos() - member:GetPos()
                if delta.x * delta.x + delta.y * delta.y <= 256 * 256 then
                    visited[candidateIndex] = true
                    pending[#pending + 1] = candidateIndex
                end
            end
        end

        clusters[#clusters + 1] = cluster
    end

    table.sort(clusters, function(first, second) return #first > #second end)
    return clusters
end

local function buildCellMode(cluster, name, areas, bounds, usedPositions)
    if not cluster or #cluster < 2 then return end

    local spawnCenter = Vector(0, 0, 0)
    for _, spawn in ipairs(cluster) do
        spawnCenter = spawnCenter + spawn:GetPos()
    end
    spawnCenter = spawnCenter / #cluster

    local covarianceXX, covarianceYY, covarianceXY = 0, 0, 0
    for _, spawn in ipairs(cluster) do
        local delta = spawn:GetPos() - spawnCenter
        covarianceXX = covarianceXX + delta.x * delta.x
        covarianceYY = covarianceYY + delta.y * delta.y
        covarianceXY = covarianceXY + delta.x * delta.y
    end

    local axisAngle = math.atan2(2 * covarianceXY, covarianceXX - covarianceYY) / 2
    local axis = Vector(math.cos(axisAngle), math.sin(axisAngle), 0)
    local selectedDoors = {}
    local selectedDoorSet = {}
    for _, spawn in ipairs(cluster) do
        local nearestDoor
        local nearestDistance = 384 * 384
        for _, door in ipairs(doorFilter) do
            if not IsValid(door) or door:MapCreationID() < 0 then continue end
            local distance = door:WorldSpaceCenter():DistToSqr(spawn:GetPos())
            if distance < nearestDistance then
                nearestDoor = door
                nearestDistance = distance
            end
        end
        if nearestDoor and not selectedDoorSet[nearestDoor] then
            selectedDoorSet[nearestDoor] = true
            selectedDoors[#selectedDoors + 1] = nearestDoor
        end
    end
    if #selectedDoors < 2 then return end

    local normal = Vector(0, 0, 0)
    for _, door in ipairs(selectedDoors) do
        local forward = door:GetForward()
        forward.z = 0
        if forward:LengthSqr() > 0 then normal = normal + forward:GetNormalized() end
    end
    if normal:LengthSqr() < 0.01 then normal = Vector(-axis.y, axis.x, 0) end
    normal:Normalize()

    local doorDirection = Vector(0, 0, 0)
    for _, door in ipairs(selectedDoors) do
        local doorCenter = door:WorldSpaceCenter()
        doorDirection = doorDirection + doorCenter - spawnCenter
    end
    if normal:Dot(doorDirection) < 0 then normal = -normal end

    local candidates = {}
    for _, area in ipairs(areas) do
        local ground = area:GetClosestPointOnArea(area:GetCenter())
        local delta = ground - spawnCenter
        if delta:Dot(normal) < -128 or delta:LengthSqr() > 900 * 900 then continue end

        local nearestDoor
        local nearestDistance = math.huge
        for _, door in ipairs(selectedDoors) do
            local distance = door:WorldSpaceCenter():DistToSqr(ground)
            if distance < nearestDistance then
                nearestDoor = door
                nearestDistance = distance
            end
        end

        local target = nearestDoor:WorldSpaceCenter() + normal * 16 + Vector(0, 0, 48)
        if not isWithinBounds(target, bounds) then continue end
        for _, height in ipairs({64, 96, 128, 160, 192, 32, 48}) do
            local position = ground + Vector(0, 0, height)
            if not isWithinBounds(position, bounds) or isWater(position) then continue end
            local hull = util.TraceHull({
                start = position,
                endpos = position,
                mins = Vector(-8, -8, -8),
                maxs = Vector(8, 8, 8),
                mask = MASK_SOLID_BRUSHONLY,
                filter = doorFilter
            })
            if hull.Hit or hull.StartSolid or hull.AllSolid then continue end

            local sight = util.TraceLine({
                start = position,
                endpos = target,
                mask = MASK_SOLID_BRUSHONLY,
                filter = doorFilter
            })
            if sight.Hit or sight.StartSolid then continue end

            candidates[#candidates + 1] = {
                position = position,
                target = target,
                ground = ground,
                cameraHeight = height,
                along = delta:Dot(axis)
            }
            break
        end
    end

    table.sort(candidates, function(first, second) return first.along < second.along end)

    local bestPath = {}
    for startIndex = 1, #candidates do
        local path = {}
        for candidateIndex = startIndex, #candidates do
            local candidate = candidates[candidateIndex]
            local connected = true
            for _, previous in ipairs(path) do
                if not canConnectFrames(previous.position, candidate.position) then
                    connected = false
                    break
                end
            end
            if connected then
                path[#path + 1] = candidate
            end
            if #path == 8 then break end
        end
        if #path > #bestPath then bestPath = path end
    end
    if #bestPath < 2 then return end

    local points = {}
    for _, frame in ipairs(bestPath) do
        points[#points + 1] = {
            position = frame.position,
            target = frame.target,
            ground = frame.ground,
            cameraHeight = frame.cameraHeight
        }
    end
    return createModes(name, 16, points, bounds, areas, usedPositions)
end

local function buildCellModes(areas, bounds, usedPositions)
    local modes = {}
    local clusters = getSpawnClusters(ents.FindByClass("info_player_terrorist"))
    for index, cluster in ipairs(clusters) do
        appendModes(modes, buildCellMode(cluster, "cells_" .. index, areas, bounds, usedPositions))
    end
    return modes
end

local function buildInterestModes(name, target, areas, bounds, duration, usedPositions)
    if isWater(target) then return {} end

    local candidates = {}
    for _, area in ipairs(areas) do
        local center = area:GetCenter()
        local distance = center:DistToSqr(target)
        if distance <= 700 * 700 and not isWater(center + Vector(0, 0, 8)) then
            local ground = area:GetClosestPointOnArea(center)
            local frame = prepareCameraFrame({
                position = center + Vector(0, 0, 256),
                target = target,
                ground = ground
            }, bounds, areas)
            if frame then
                local separated = true
                for _, usedPosition in ipairs(usedPositions or {}) do
                    if usedPosition:DistToSqr(frame.position) < minKeyframeSeparation * minKeyframeSeparation then
                        separated = false
                        break
                    end
                end
                for _, candidate in ipairs(candidates) do
                    if not separated then break end
                    if candidate.ground:DistToSqr(frame.ground) < 128 * 128 then
                        separated = false
                        break
                    end
                end
                if separated then
                    candidates[#candidates + 1] = frame
                end
            end
        end
    end
    table.sort(candidates, function(first, second)
        return first.ground:DistToSqr(target) > second.ground:DistToSqr(target)
    end)

    local bestPath = {}
    for startIndex = 1, #candidates do
        local path = {}
        for candidateIndex = startIndex, #candidates do
            local candidate = candidates[candidateIndex]
            local connected = true
            for _, previous in ipairs(path) do
                if not canConnectFrames(previous.position, candidate.position) then
                    connected = false
                    break
                end
            end
            if connected then
                path[#path + 1] = candidate
            end
            if #path == 4 then break end
        end
        if #path > #bestPath then bestPath = path end
    end
    if #bestPath < 2 then return {} end

    local points = {}
    for _, frame in ipairs(bestPath) do
        points[#points + 1] = {
            position = frame.position,
            target = target,
            ground = frame.ground,
            cameraHeight = frame.position.z - frame.ground.z
        }
    end
    return createModes(name, duration, points, bounds, areas, usedPositions)
end

local function buildArmoryModes(areas, bounds, usedPositions)
    local positions = {guards = {}, guns = {}}
    local seen = {guards = {}, guns = {}}

    for _, entity in ipairs(ents.GetAll()) do
        local class = entity:GetClass()
        local isGuardSpawn = class == "info_player_counterterrorist"
        if isGuardSpawn or entity:IsWeapon() and entity:MapCreationID() >= 0 then
            local group = isGuardSpawn and "guards" or "guns"
            local position = isGuardSpawn and entity:GetPos() + Vector(0, 0, 48) or entity:WorldSpaceCenter()
            local key = math.floor(position.x / 512) .. ":" .. math.floor(position.y / 512)
            if not seen[group][key] and #positions[group] < 40 then
                seen[group][key] = true
                positions[group][#positions[group] + 1] = position
            end
        end
    end

    local modes = {}
    for _, group in ipairs({{name = "guard", positions = positions.guards}, {name = "gun", positions = positions.guns}}) do
        local addedScenes = 0
        for index, target in ipairs(group.positions) do
            local sceneModes = buildInterestModes("armory_" .. group.name .. "_" .. index, target, areas, bounds, 14, usedPositions)
            if #sceneModes > 0 then
                appendModes(modes, sceneModes)
                addedScenes = addedScenes + 1
            end
            if addedScenes == 4 then break end
        end
    end

    return modes
end

local function buildDetectiveModes(areas, bounds, usedPositions)
    local modes = {}
    local detectives = ents.FindByClass("jb_detective")
    for index, detective in ipairs(detectives) do
        if IsValid(detective) then
            appendModes(modes, buildInterestModes(
                #detectives == 1 and "detective" or "detective_" .. index,
                detective:WorldSpaceCenter(),
                areas,
                bounds,
                16,
                usedPositions
            ))
        end
    end
    return modes
end

local function buildShowcaseMode(areas, bounds, usedPositions)
    local candidates = {}
    for _, area in ipairs(areas) do
        local sizeX = area:GetSizeX()
        local sizeY = area:GetSizeY()
        local areaSize = sizeX * sizeY
        if sizeX >= 512 and sizeY >= 512 then
            candidates[#candidates + 1] = {area = area, size = areaSize}
        end
    end
    table.sort(candidates, function(first, second) return first.size > second.size end)

    local modes = {}
    local selectedCenters = {}
    local testedCandidates = 0
    for _, candidate in ipairs(candidates) do
        testedCandidates = testedCandidates + 1
        local center = candidate.area:GetCenter()
        local separated = true
        for _, selectedCenter in ipairs(selectedCenters) do
            if selectedCenter:DistToSqr(center) < 700 * 700 then
                separated = false
                break
            end
        end
        if separated then
            local sceneModes
            for _, radius in ipairs({160, 96, 48}) do
                local points = {}
                for _, angle in ipairs({0, 90, 180, 270}) do
                    local radians = math.rad(angle)
                    points[#points + 1] = {
                        position = center + Vector(math.cos(radians) * radius, math.sin(radians) * radius, 150),
                        target = center + Vector(0, 0, 24)
                    }
                end
                sceneModes = createModes("showcase_" .. (#modes + 1), 16, points, bounds, areas, usedPositions)
                if #sceneModes > 0 then break end
            end
            if #sceneModes > 0 then
                appendModes(modes, sceneModes)
                selectedCenters[#selectedCenters + 1] = center
            end
        end
        if #selectedCenters == 4 or testedCandidates == 64 then break end
    end

    return modes
end

local function generateCameraData()
    refreshDoorFilter()
    local areas = navmesh.GetAllNavAreas()
    local bounds = getNavigationBounds(areas)
    local modes = {}
    local usedPositions = {}
    local cellModes = buildCellModes(areas, bounds, usedPositions)
    local armoryModes = buildArmoryModes(areas, bounds, usedPositions)
    local detectiveModes = buildDetectiveModes(areas, bounds, usedPositions)
    local showcaseModes = buildShowcaseMode(areas, bounds, usedPositions)

    appendModes(modes, cellModes)
    appendModes(modes, armoryModes)
    appendModes(modes, detectiveModes)
    appendModes(modes, showcaseModes)

    if #modes == 0 and #areas > 0 then
        local center = areas[1]:GetCenter()
        local fallbackPoints = {
            {position = center + Vector(240, -240, 180), target = center},
            {position = center + Vector(-240, -240, 180), target = center},
            {position = center + Vector(-240, 240, 180), target = center},
            {position = center + Vector(240, 240, 180), target = center}
        }
        appendModes(modes, createModes("showcase", 16, fallbackPoints, bounds, areas, usedPositions))
    end

    cameraData = {bounds = bounds, modes = modes}
    cameraDataReady = true
    print("[JB] Generated " .. #modes .. " cutscene camera modes for " .. game.GetMap() .. ".")

    for ply in pairs(pendingRequests) do
        pendingRequests[ply] = nil
        if IsValid(ply) then
            sendCameraData(ply, ply.JBCutsceneJoinPending or ply.JBCutsceneRequested or ply.JBCutsceneActive or false)
        end
    end
end

hook.Add("InitPostEntity", "JB.Cutscene.GenerateMapCameras", function()
    cameraData = nil
    cameraDataReady = false
    pendingRequests = {}
    timer.Remove("JB.Cutscene.GenerateMapCameras.Delay")
    timer.Create("JB.Cutscene.GenerateMapCameras.Delay", 2, 1, generateCameraData)
end)

sendCameraData = function(ply, shouldStart)
    if not cameraDataReady then
        pendingRequests[ply] = true
        return
    end
    net.Start("JB.Cutscene.Sync")
    net.WriteTable(cameraData)
    net.WriteBool(shouldStart)
    net.Send(ply)
end

net.Receive("JB.Cutscene.Request", function(_, ply)
    if not IsValid(ply) then return end
    sendCameraData(ply, ply.JBCutsceneJoinPending or ply.JBCutsceneRequested or ply.JBCutsceneActive or false)
end)

net.Receive("JB.Cutscene.PVS", function(_, ply)
    if not IsValid(ply) or not ply.JBCutsceneActive or ply:Team() ~= TEAM_SPECTATOR then return end
    if not cameraDataReady or not cameraData then return end
    if (ply.JBCutsceneNextPVSTeleport or 0) > CurTime() then return end
    ply.JBCutsceneNextPVSTeleport = CurTime() + 0.12

    local position = net.ReadVector()
    if position.x ~= position.x or position.y ~= position.y or position.z ~= position.z then return end
    if math.abs(position.x) > 16384 or math.abs(position.y) > 16384 or math.abs(position.z) > 16384 then return end
    if not isWithinBounds(position, cameraData.bounds) or isWater(position) then return end

    local clearance = util.TraceHull({
        start = position,
        endpos = position,
        mins = Vector(-8, -8, -8),
        maxs = Vector(8, 8, 8),
        mask = MASK_SOLID_BRUSHONLY,
        filter = doorFilter
    })
    if clearance.Hit or clearance.StartSolid or clearance.AllSolid then return end
    if ply:GetPos():DistToSqr(position) > 32 * 32 then
        ply:SetPos(position)
    end
end)

local function beginCutscene(ply)
    ply.JBCutsceneActive = true
    net.Start("JB.Cutscene.Begin")
    net.Send(ply)
end

local function endCutscene(ply)
    if not ply.JBCutsceneActive and not ply.JBCutsceneRequested then return end
    ply.JBCutsceneActive = false
    ply.JBCutsceneRequested = false
    net.Start("JB.Cutscene.End")
    net.Send(ply)
end

hook.Add("PlayerInitialSpawn", "JB.Cutscene.InitialSpawn", function(ply)
    if not IsValid(ply) then return end
    if ply:IsBot() then return end
    ply.JBCutsceneJoinPending = true
    ply:SetTeam(TEAM_SPECTATOR)
    beginCutscene(ply)
end)

hook.Add("PlayerSpawn", "JB.Cutscene.PlayerSpawn", function(ply)
    if ply.JBCutsceneJoinPending then
        ply.JBCutsceneJoinPending = false
        return
    end

    if JB.RoundStartSpawning then return end
    endCutscene(ply)
end)

hook.Add("PlayerChangedTeam", "JB.Cutscene.TeamChanged", function(ply)
    if ply.JBCutsceneJoinPending then return end
    endCutscene(ply)
end)

concommand.Add("jb_cutscene", function(ply)
    if not IsValid(ply) or ply:Team() ~= TEAM_SPECTATOR then
        if IsValid(ply) then ply:ChatPrint("You must be spectating to start the cutscene.") end
        return
    end

    ply.JBCutsceneRequested = true
    beginCutscene(ply)
end)

concommand.Add("jb_cutscene_regenerate", function(ply)
    if IsValid(ply) and not ply:IsSuperAdmin() then
        ply:ChatPrint("Only superadmins can regenerate cutscene camera data.")
        return
    end

    local awaitingData = {}
    for target in pairs(pendingRequests) do
        awaitingData[target] = true
    end
    generateCameraData()
    if IsValid(ply) then
        ply:ChatPrint("Cutscene camera data regenerated for " .. game.GetMap() .. ".")
    end
    for _, target in ipairs(player.GetAll()) do
        if target.JBCutsceneActive and not awaitingData[target] then
            sendCameraData(target, true)
        end
    end
end)
