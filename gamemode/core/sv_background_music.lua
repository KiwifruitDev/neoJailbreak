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

local tracks = {}
local activeTrack

util.AddNetworkString("JB.BackgroundMusic.Register")
util.AddNetworkString("JB.BackgroundMusic.Sync")
util.AddNetworkString("JB.BackgroundMusic.RequestTracks")
util.AddNetworkString("JB.BackgroundMusic.Play")
util.AddNetworkString("JB.BackgroundMusic.Stop")

function JB:RegisterBackgroundMusic(trackID, path, priority, length, loopStart)
    assert(isstring(trackID) and trackID ~= "", "Background music ID must be a non-empty string")
    assert(isstring(path) and path ~= "", "Background music path must be a non-empty string")
    assert(isnumber(priority) and priority >= 0, "Background music priority must be a non-negative number")
    assert(isnumber(length) and length > 0, "Background music length must be positive")
    if loopStart == nil then loopStart = 0 end
    assert(isnumber(loopStart) and loopStart >= 0 and loopStart < length, "Background music loop start must be non-negative and shorter than the track")
    assert(not tracks[trackID], "Duplicate background music ID: " .. trackID)

    local track = {
        path = path,
        priority = priority,
        length = length,
        loopStart = loopStart
    }
    tracks[trackID] = track

    net.Start("JB.BackgroundMusic.Register")
    net.WriteString(trackID)
    net.WriteTable(track)
    net.Broadcast()
end

function JB:PlayBackgroundMusic(trackID)
    local track = tracks[trackID]
    if not track then
        ErrorNoHalt("[JB] Unknown background music track: " .. tostring(trackID) .. "\n")
        return false
    end

    if activeTrack == trackID then return true end
    local currentTrack = tracks[activeTrack]
    if currentTrack and track.priority >= currentTrack.priority then return false end

    activeTrack = trackID
    net.Start("JB.BackgroundMusic.Play")
    net.WriteString(trackID)
    net.Broadcast()
    return true
end

function JB:StopBackgroundMusic(trackID)
    if trackID and trackID ~= "" and activeTrack ~= trackID then return false end

    activeTrack = nil
    net.Start("JB.BackgroundMusic.Stop")
    net.WriteString(trackID or "")
    net.Broadcast()
    return true
end

net.Receive("JB.BackgroundMusic.RequestTracks", function(_, ply)
    net.Start("JB.BackgroundMusic.Sync")
    net.WriteTable(tracks)
    net.WriteString(activeTrack or "")
    net.Send(ply)
end)

JB:RegisterBackgroundMusic("waitingforplayers", "sound/kiwifruitdev/neojailbreak/music/waitingforplayers.mp3", 2, 96)
JB:RegisterBackgroundMusic("dead01", "sound/kiwifruitdev/neojailbreak/music/dead01.mp3", 5, 46.333333, 1)
JB:RegisterBackgroundMusic("dead02", "sound/kiwifruitdev/neojailbreak/music/dead02.mp3", 5, 42, 5)
JB:RegisterBackgroundMusic("dead03", "sound/kiwifruitdev/neojailbreak/music/dead03.mp3", 5, 74.181837)
JB:RegisterBackgroundMusic("dead04", "sound/kiwifruitdev/neojailbreak/music/dead04.mp3", 5, 106.666667)
