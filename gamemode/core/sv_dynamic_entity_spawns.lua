if SERVER then
    JB.DynamicEntitySpawns = JB.DynamicEntitySpawns or {}

    function JB:RegisterDynamicEntitySpawn(class, count, mins, maxs, idealAngles)
        self.DynamicEntitySpawns[class] = {
            count = count,
            mins = mins,
            maxs = maxs,
            idealAngles = idealAngles
        }
    end

    JB:RegisterDynamicEntitySpawn("jb_detective", 1, Vector(-16, -16, 0), Vector(16, 16, 72), Angle(0, 0, 0))

    local spawnFile = "neojailbreak/maps/randent_" .. game.GetMap() .. ".txt"
    local spotBounds = 40
    local wallCheckDistance = 96
    local cornerNormalTolerance = 10
    local playerSpawnDistance = 256
    local dangerousTriggerDistance = 128
    local teleportClearanceDistance = 256
    local doorClearanceDistance = 256
    local trainClearanceDistance = 512
    local spotSpacingDistance = 256
    local spawnCacheVersion = 5
    local generatedSpots = {}

    local function traceFloor(position)
        local trace = util.TraceLine({
            start = position + Vector(0, 0, 96),
            endpos = position - Vector(0, 0, 64),
            mask = MASK_SOLID,
            filter = function(entity) return entity:IsPlayer() end
        })

        if not trace.Hit or trace.HitNormal.z < .95 then return nil end
        return trace.HitPos
    end

    local function isTransparentTrace(trace)
        if trace.MatType == MAT_GLASS or trace.MatType == MAT_GRATE then return true end

        local hitTexture = string.lower(trace.HitTexture or "")
        local surfaceName = string.lower(util.GetSurfacePropName(trace.SurfaceProps) or "")
        if string.find(hitTexture, "glass", 1, true) or string.find(hitTexture, "window", 1, true)
            or string.find(surfaceName, "glass", 1, true) then
            return true
        end

        if IsValid(trace.Entity) and not trace.HitWorld then
            local entity = trace.Entity
            local material = string.lower(entity:GetMaterial() or "")
            local color = entity:GetColor()
            return entity:GetRenderMode() ~= RENDERMODE_NORMAL or color.a < 255
                or string.find(material, "glass", 1, true) ~= nil
                or string.find(material, "translucent", 1, true) ~= nil
        end

        return false
    end

    local function hasLineOfSight(startPosition, endPosition)
        local direction = (endPosition - startPosition):GetNormalized()
        local traceStart = startPosition
        local ignoredEntities = {}
        for _ = 1, 32 do
            local trace = util.TraceLine({
                start = traceStart,
                endpos = endPosition,
                mask = MASK_VISIBLE,
                filter = ignoredEntities
            })
            if not trace.Hit then return true end
            if not isTransparentTrace(trace) then return false end

            if IsValid(trace.Entity) and not trace.HitWorld then
                ignoredEntities[#ignoredEntities + 1] = trace.Entity
            end

            local nextStart = trace.HitPos + direction * 4
            if trace.StartSolid and trace.HitWorld and trace.FractionLeftSolid > 0 then
                nextStart = traceStart + direction * ((endPosition - traceStart):Length() * trace.FractionLeftSolid + 1)
            end
            if (endPosition - nextStart):Dot(direction) <= 0 then return true end
            traceStart = nextStart
        end

        return true
    end

    local function isVisibleFromPlayerSpawn(position, spawnPoints)
        local target = position + Vector(0, 0, 36)
        for _, spawn in ipairs(spawnPoints) do
            if hasLineOfSight(spawn + Vector(0, 0, 64), target) then return true end
        end
        return false
    end

    local function isSpotClear(position, registration)
        local filter = function(entity)
            return entity:IsPlayer() or string.StartWith(entity:GetClass(), "trigger_")
        end
        local trace = util.TraceHull({
            start = position,
            endpos = position,
            mins = registration.mins,
            maxs = registration.maxs,
            mask = MASK_PLAYERSOLID,
            filter = filter
        })

        return not trace.Hit and not trace.StartSolid
    end

    local function isUnderwater(position, registration)
        local heights = {
            registration.mins.z + 1,
            (registration.mins.z + registration.maxs.z) / 2,
            registration.maxs.z - 1
        }
        for _, height in ipairs(heights) do
            local contents = util.PointContents(position + Vector(0, 0, height))
            if bit.band(contents, CONTENTS_WATER) ~= 0 then return true end
        end
        return false
    end

    local function isNearPlayerSpawn(position, spawnPoints)
        for _, spawn in ipairs(spawnPoints) do
            if position:DistToSqr(spawn) < playerSpawnDistance * playerSpawnDistance then return true end
        end
        return false
    end

    local function isInsideBounds(position, mins, maxs)
        return position.x >= mins.x and position.x <= maxs.x
            and position.y >= mins.y and position.y <= maxs.y
            and position.z >= mins.z and position.z <= maxs.z
    end

    local function distanceToBounds(position, mins, maxs)
        local x = math.max(mins.x - position.x, 0, position.x - maxs.x)
        local y = math.max(mins.y - position.y, 0, position.y - maxs.y)
        local z = math.max(mins.z - position.z, 0, position.z - maxs.z)
        return math.sqrt(x * x + y * y + z * z)
    end

    local function isCardinalYaw(yaw)
        local remainder = math.abs(yaw) % 180 % 90
        return math.min(remainder, 90 - remainder) <= cornerNormalTolerance
    end

    local function hasNonCardinalCornerNormal(position, areas)
        local floorPosition = position - Vector(0, 0, 1)
        for _, area in ipairs(areas) do
            local center = area:GetCenter()
            for cornerID = 0, 3 do
                local corner = area:GetCorner(cornerID)
                if math.abs(corner.x - floorPosition.x) <= 1
                    and math.abs(corner.y - floorPosition.y) <= 1
                    and math.abs(corner.z - floorPosition.z) <= 8 then
                    local inwardX = center.x >= corner.x and 1 or -1
                    local inwardY = center.y >= corner.y and 1 or -1
                    local wallStart = corner + Vector(inwardX * spotBounds, inwardY * spotBounds, 36)
                    local xWall = util.TraceLine({
                        start = wallStart,
                        endpos = wallStart - Vector(inwardX * wallCheckDistance, 0, 0),
                        mask = MASK_SOLID,
                        filter = function(entity) return entity:IsPlayer() end
                    })
                    local yWall = util.TraceLine({
                        start = wallStart,
                        endpos = wallStart - Vector(0, inwardY * wallCheckDistance, 0),
                        mask = MASK_SOLID,
                        filter = function(entity) return entity:IsPlayer() end
                    })

                    if xWall.Hit and math.abs(xWall.HitNormal.z) < .3
                        and not isCardinalYaw(xWall.HitNormal:Angle().y) then
                        return true
                    end
                    if yWall.Hit and math.abs(yWall.HitNormal.z) < .3
                        and not isCardinalYaw(yWall.HitNormal:Angle().y) then
                        return true
                    end
                end
            end
        end
        return false
    end

    local function movingObstacleDistance(class)
        if string.StartWith(class, "func_door") or string.StartWith(class, "prop_door")
            or class == "func_movelinear" or class == "func_rotating"
            or class == "func_plat" or class == "func_platrot"
            or class == "func_button" or class == "func_physbox"
            or class == "prop_dynamic" or class == "path_track" then
            return doorClearanceDistance
        end
        if string.find(class, "train", 1, true) or class == "func_trackchange" then
            return trainClearanceDistance
        end
        return nil
    end

    local function getTeleportObstacles()
        local obstacles = {}
        local targetNames = {}
        local teleportDestinationNames = {}
        local allEntities = ents.GetAll()

        for _, entity in ipairs(allEntities) do
            local class = entity:GetClass()
            if class == "trigger_teleport" then
                local mins, maxs = entity:WorldSpaceAABB()
                obstacles[#obstacles + 1] = {mins = mins, maxs = maxs, distance = teleportClearanceDistance}
                local targetName = entity:GetInternalVariable("target")
                if isstring(targetName) and targetName ~= "" then targetNames[targetName] = true end
            elseif class == "info_teleport_destination" then
                local position = entity:GetPos()
                obstacles[#obstacles + 1] = {mins = position, maxs = position, distance = teleportClearanceDistance}
                local name = entity:GetName()
                if name ~= "" then teleportDestinationNames[name] = true end
            end
        end

        for _, entity in ipairs(allEntities) do
            local name = entity:GetName()
            if targetNames[name] and not teleportDestinationNames[name] and entity:GetClass() ~= "trigger_teleport" then
                local position = entity:GetPos()
                obstacles[#obstacles + 1] = {mins = position, maxs = position, distance = teleportClearanceDistance}
            end
        end

        return obstacles
    end

    local function getMovingObstacles()
        local obstacles = {}
        for _, entity in ipairs(ents.GetAll()) do
            local distance = movingObstacleDistance(entity:GetClass())
            if distance then
                local mins, maxs = entity:WorldSpaceAABB()
                obstacles[#obstacles + 1] = {mins = mins, maxs = maxs, distance = distance}
            end
        end
        return obstacles
    end

    local function isNearMovingObstacle(position, obstacles)
        for _, obstacle in ipairs(obstacles) do
            if distanceToBounds(position, obstacle.mins, obstacle.maxs) < obstacle.distance then return true end
        end
        return false
    end

    local function removeNearMovingObstacles(spots, obstacles)
        local validSpots = {}
        for _, spot in ipairs(spots) do
            if not isNearMovingObstacle(spot.position, obstacles) then
                validSpots[#validSpots + 1] = spot
            end
        end

        if #validSpots < #spots then
            print("[JB] Removed " .. (#spots - #validSpots) .. " dynamic spawn spots that were too close to doors or moving entities.")
        end
        return validSpots
    end

    local function areSpotsTooClose(first, second)
        return first.position:DistToSqr(second.position) < spotSpacingDistance * spotSpacingDistance
    end

    local function removeCloseSpots(spots)
        local prioritized = {}
        for index, spot in ipairs(spots) do
            local minHorizontalDistance = math.huge
            local totalHorizontalDistance = 0
            for otherIndex, other in ipairs(spots) do
                if index ~= otherIndex and areSpotsTooClose(spot, other) then
                    local x = spot.position.x - other.position.x
                    local y = spot.position.y - other.position.y
                    local horizontalDistance = x * x + y * y
                    minHorizontalDistance = math.min(minHorizontalDistance, horizontalDistance)
                    totalHorizontalDistance = totalHorizontalDistance + horizontalDistance
                end
            end

            prioritized[#prioritized + 1] = {
                spot = spot,
                index = index,
                minHorizontalDistance = minHorizontalDistance,
                totalHorizontalDistance = totalHorizontalDistance
            }
        end

        table.sort(prioritized, function(first, second)
            if first.minHorizontalDistance ~= second.minHorizontalDistance then
                return first.minHorizontalDistance > second.minHorizontalDistance
            end
            if first.totalHorizontalDistance ~= second.totalHorizontalDistance then
                return first.totalHorizontalDistance > second.totalHorizontalDistance
            end
            return first.index < second.index
        end)

        local spacedSpots = {}
        for _, candidate in ipairs(prioritized) do
            local isTooClose = false
            for _, spacedSpot in ipairs(spacedSpots) do
                if areSpotsTooClose(candidate.spot, spacedSpot) then
                    isTooClose = true
                    break
                end
            end

            if not isTooClose then spacedSpots[#spacedSpots + 1] = candidate.spot end
        end

        if #spacedSpots < #spots then
            print("[JB] Removed " .. (#spots - #spacedSpots) .. " dynamic spawn spots that were too close together.")
        end
        return spacedSpots
    end

    local function findPotentialSpots()
        local areas = navmesh.GetAllNavAreas()
        if #areas == 0 then
            print("[JB] Cannot find dynamic entity spawn spots: this map has no navigation mesh.")
            return nil
        end

        local registrations = JB.DynamicEntitySpawns
        local spawnPoints = {}
        local triggers = {}
        local movingObstacles = getMovingObstacles()
        local teleportObstacles = getTeleportObstacles()
        for _, entity in ipairs(ents.GetAll()) do
            local class = entity:GetClass()
            if string.StartWith(class, "info_player_") or class == "gmod_player_start" then
                spawnPoints[#spawnPoints + 1] = entity:GetPos()
            elseif class ~= "trigger_teleport" and string.StartWith(class, "trigger_") then
                local mins, maxs = entity:WorldSpaceAABB()
                triggers[#triggers + 1] = {entity = entity, mins = mins, maxs = maxs}
            end
        end

        local candidates = {}
        local candidateKeys = {}
        local function addCandidate(position, angles)
            local floorPosition = traceFloor(position)
            if not floorPosition then return end

            local spawnPosition = floorPosition + Vector(0, 0, 1)
            for _, registration in pairs(registrations) do
                if isUnderwater(spawnPosition, registration) then return end

                local floorCorners = {
                    Vector(registration.mins.x, registration.mins.y, 0),
                    Vector(registration.mins.x, registration.maxs.y, 0),
                    Vector(registration.maxs.x, registration.mins.y, 0),
                    Vector(registration.maxs.x, registration.maxs.y, 0)
                }
                for _, offset in ipairs(floorCorners) do
                    local cornerFloor = traceFloor(position + offset)
                    if not cornerFloor or math.abs(cornerFloor.z - floorPosition.z) > 8 then return end
                end

                if not isSpotClear(spawnPosition, registration) then return end
            end

            if isNearPlayerSpawn(spawnPosition, spawnPoints) then return end
            if isNearMovingObstacle(spawnPosition, movingObstacles) then return end
            if isNearMovingObstacle(spawnPosition, teleportObstacles) then return end
            if isVisibleFromPlayerSpawn(spawnPosition, spawnPoints) then return end

            local key = math.floor(spawnPosition.x / 32 + .5) .. ":"
                .. math.floor(spawnPosition.y / 32 + .5) .. ":"
                .. math.floor(spawnPosition.z / 32 + .5)
            if candidateKeys[key] then return end
            candidateKeys[key] = true
            candidates[#candidates + 1] = {position = spawnPosition, angles = angles}
        end

        for _, area in ipairs(areas) do
            local center = area:GetCenter()
            for cornerID = 0, 3 do
                local corner = area:GetCorner(cornerID)
                local inwardX = center.x >= corner.x and 1 or -1
                local inwardY = center.y >= corner.y and 1 or -1
                local wallPosition = corner + Vector(inwardX * spotBounds, inwardY * spotBounds, 0)
                local wallStart = wallPosition + Vector(0, 0, 36)
                local xWall = util.TraceLine({
                    start = wallStart,
                    endpos = wallStart - Vector(inwardX * wallCheckDistance, 0, 0),
                    mask = MASK_SOLID,
                    filter = function(entity) return entity:IsPlayer() end
                })
                local yWall = util.TraceLine({
                    start = wallStart,
                    endpos = wallStart - Vector(0, inwardY * wallCheckDistance, 0),
                    mask = MASK_SOLID,
                    filter = function(entity) return entity:IsPlayer() end
                })

                if xWall.Hit and yWall.Hit
                    and math.abs(xWall.HitNormal.z) < .3
                    and math.abs(yWall.HitNormal.z) < .3
                    and isCardinalYaw(xWall.HitNormal:Angle().y)
                    and isCardinalYaw(yWall.HitNormal:Angle().y) then
                    local facing = Vector(inwardX, inwardY, 0):Angle()
                    addCandidate(corner, Angle(0, facing.y, 0))
                end
            end
        end

        local cardinalCandidates = {}
        for _, candidate in ipairs(candidates) do
            if not hasNonCardinalCornerNormal(candidate.position, areas) then
                cardinalCandidates[#cardinalCandidates + 1] = candidate
            end
        end
        candidates = cardinalCandidates

        local potentialCandidates = candidates
        for _, trigger in ipairs(triggers) do
            local allInside = #candidates > 0
            for _, candidate in ipairs(potentialCandidates) do
                local center = candidate.position + Vector(0, 0, 36)
                if not isInsideBounds(center, trigger.mins, trigger.maxs) then
                    allInside = false
                    break
                end
            end

            if allInside then
                print("[JB] Ignoring " .. trigger.entity:GetClass() .. " for dynamic spawn checks because it contains every candidate.")
            else
                local validCandidates = {}
                for _, candidate in ipairs(candidates) do
                    local center = candidate.position + Vector(0, 0, 36)
                    if distanceToBounds(center, trigger.mins, trigger.maxs) > dangerousTriggerDistance then
                        validCandidates[#validCandidates + 1] = candidate
                    end
                end
                candidates = validCandidates
            end
        end

        candidates = removeCloseSpots(candidates)
        for id, candidate in ipairs(candidates) do
            candidate.id = id
        end
        return candidates
    end

    local function saveSpots(spots)
        file.CreateDir("neojailbreak")
        file.CreateDir("neojailbreak/maps")
        local serialized = {}
        for _, spot in ipairs(spots) do
            serialized[#serialized + 1] = {
                id = spot.id,
                position = {spot.position.x, spot.position.y, spot.position.z},
                angles = {spot.angles.p, spot.angles.y, spot.angles.r}
            }
        end

        file.Write(spawnFile, util.TableToJSON({version = spawnCacheVersion, spots = serialized}, true))
        if not file.Exists(spawnFile, "DATA") then
            print("[JB] Failed to save dynamic entity spawn spots to data/" .. spawnFile .. ".")
        end
    end

    local function loadSpots()
        local decoded = util.JSONToTable(file.Read(spawnFile, "DATA") or "")
        if not istable(decoded) or decoded.version ~= spawnCacheVersion or not istable(decoded.spots) then return nil end

        local spots = {}
        for index, spot in ipairs(decoded.spots) do
            if istable(spot.position) and isnumber(spot.position[1]) and isnumber(spot.position[2]) and isnumber(spot.position[3])
                and istable(spot.angles) and isnumber(spot.angles[1]) and isnumber(spot.angles[2]) and isnumber(spot.angles[3]) then
                spots[#spots + 1] = {
                    id = isnumber(spot.id) and spot.id or index,
                    position = Vector(spot.position[1], spot.position[2], spot.position[3]),
                    angles = Angle(spot.angles[1], spot.angles[2], spot.angles[3])
                }
            else
                print("[JB] Skipping malformed dynamic entity spawn spot " .. index .. " in data/" .. spawnFile .. ".")
            end
        end

        return spots
    end

    local function spawnRegisteredEntities(spots)
        generatedSpots = spots
        local availableSpots = table.Copy(spots)
        for class, registration in pairs(JB.DynamicEntitySpawns) do
            for _ = 1, registration.count do
                if #availableSpots == 0 then availableSpots = table.Copy(spots) end
                if #availableSpots == 0 then
                    print("[JB] Cannot spawn " .. class .. ": no valid dynamic spawn spots were found.")
                    break
                end

                local spot = table.remove(availableSpots, math.random(#availableSpots))
                local entity = ents.Create(class)
                if not IsValid(entity) then
                    print("[JB] Failed to create registered dynamic entity " .. class .. ".")
                else
                    entity.JB_DynamicSpawn = true
                    entity:SetPos(spot.position)
                    entity:SetAngles(Angle(
                        spot.angles.p + registration.idealAngles.p,
                        spot.angles.y + registration.idealAngles.y,
                        spot.angles.r + registration.idealAngles.r
                    ))
                    entity:Spawn()
                    entity:Activate()
                    entity:DropToFloor()
                    print("[JB] Spawned " .. class .. " at dynamic spot " .. spot.id .. " (" .. tostring(entity:GetPos()) .. ").")
                end
            end
        end
    end

    local function removeDynamicEntities()
        for _, entity in ipairs(ents.GetAll()) do
            if entity.JB_DynamicSpawn then entity:Remove() end
        end
    end

    local function refreshDynamicSpawns(force)
        if force then
            removeDynamicEntities()
            file.Delete(spawnFile)
        end

        timer.Simple(0, function()
            local startedAt = SysTime()
            local spots
            if file.Exists(spawnFile, "DATA") then
                spots = loadSpots()
                if not spots then print("[JB] Missing, outdated, or invalid dynamic spawn cache at data/" .. spawnFile .. "; regenerating it.") end
            end

            if not spots then
                spots = findPotentialSpots()
                if not spots then return end
                saveSpots(spots)
            else
                local originalCount = #spots
                spots = removeNearMovingObstacles(spots, getMovingObstacles())
                spots = removeCloseSpots(spots)
                if #spots < originalCount then saveSpots(spots) end
            end

            print(string.format("[JB] Dynamic entity spawn spots loaded or generated in %.3f seconds.", SysTime() - startedAt))
            print("[JB] Valid dynamic entity spawn spots: " .. #spots .. ".")
            spawnRegisteredEntities(spots)
        end)
    end

    hook.Add("InitPostEntity", "JB.DynamicEntitySpawns.Initialize", function()
        refreshDynamicSpawns(false)
    end)

    local oldCleanUpMap = game.CleanUpMap
    function game.CleanUpMap(send, filters)
        filters = filters or {}
        for class in pairs(JB.DynamicEntitySpawns) do
            filters[#filters + 1] = class
        end
        return oldCleanUpMap(send, filters)
    end

    concommand.Add("jb_respawn_dynamic_entities", function(ply)
        if IsValid(ply) and not ply:IsSuperAdmin() then return end
        print("[JB] Rebuilding dynamic entity spawn spots and respawning registered entities.")
        refreshDynamicSpawns(true)
    end)

    concommand.Add("jb_dynamic_spawn_teleport", function(ply, _, args)
        if not IsValid(ply) or not ply:IsListenServerHost() then return end

        local spotID = tonumber(args[1] or "")
        if not spotID then
            ply:ChatPrint("Usage: jb_dynamic_spawn_teleport <spot id>")
            return
        end

        for _, spot in ipairs(generatedSpots) do
            if spot.id == spotID then
                ply:SetPos(spot.position)
                ply:SetEyeAngles(spot.angles)
                return
            end
        end

        ply:ChatPrint("Dynamic spawn spot " .. spotID .. " was not found.")
    end)

    concommand.Add("jb_remove_dynamic_spawn_spot", function(ply, _, args)
        if IsValid(ply) and not ply:IsListenServerHost() and not ply:IsSuperAdmin() then return end

        local spotID = tonumber(args[1] or "")
        if not spotID then
            print("Usage: jb_remove_dynamic_spawn_spot <spot id>")
            return
        end

        for index, spot in ipairs(generatedSpots) do
            if spot.id == spotID then
                table.remove(generatedSpots, index)
                saveSpots(generatedSpots)
                print("[JB] Removed dynamic spawn spot " .. spotID .. " and saved the updated spot list.")
                return
            end
        end

        print("[JB] Dynamic spawn spot " .. spotID .. " was not found.")
    end)

    local randomizeEachRound = CreateConVar(
        "jb_dynamic_entity_spawns_per_round",
        "0",
        {FCVAR_ARCHIVE},
        "Randomize registered dynamic entity spawns each round"
    )
    hook.Add("JailBreakRoundStart", "JB.DynamicEntitySpawns.RandomizeEachRound", function()
        if not randomizeEachRound:GetBool() then return end
        removeDynamicEntities()
        spawnRegisteredEntities(generatedSpots)
    end)

    timer.Create("JB.DynamicEntitySpawns.DebugOverlay", 1, 0, function()
        local developer = GetConVar("developer")
        if not developer or not developer:GetBool() then return end

        local registration = JB.DynamicEntitySpawns.jb_detective
        if not registration then return end
        for _, spot in ipairs(generatedSpots) do
            debugoverlay.Box(spot.position, registration.mins, registration.maxs, 1.1, Color(40, 220, 255, 35))
            debugoverlay.Text(spot.position + Vector(0, 0, 80), tostring(spot.id), 1.1, false)
        end
    end)

    return
end
