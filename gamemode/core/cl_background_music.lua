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
local loopTimer = "JB.BackgroundMusic.Loop"
local initialLoopTimer = loopTimer .. ".Initial"
local music = {
    CurrentTrack = nil
}
local channel
local pendingTrack
local requestID = 0

local function getMusicVolume()
    local musicVolume = GetConVar("snd_musicvolume")
    return musicVolume and musicVolume:GetFloat() or 1
end

local function stopChannel()
    timer.Remove(loopTimer)
    timer.Remove(initialLoopTimer)
    if IsValid(channel) then channel:Stop() end
    channel = nil
end

cvars.AddChangeCallback("snd_musicvolume", function(_, _, newValue)
    if IsValid(channel) then
        channel:SetVolume(math.Clamp(tonumber(newValue) or 1, 0, 1))
    end
end, "JB.BackgroundMusic.Volume")

function music:Play(trackID)
    local track = tracks[trackID]
    if not track then
        pendingTrack = trackID
        return false
    end

    if self.CurrentTrack == trackID then return true end
    local currentTrack = tracks[self.CurrentTrack]
    if currentTrack and track.priority >= currentTrack.priority then return false end

    pendingTrack = nil
    requestID = requestID + 1
    local thisRequest = requestID
    stopChannel()
    self.CurrentTrack = trackID

    sound.PlayFile(track.path, "noplay", function(newChannel, errorID, errorName)
        if thisRequest ~= requestID then
            if IsValid(newChannel) then newChannel:Stop() end
            return
        end

        if not IsValid(newChannel) then
            ErrorNoHalt("[JB] Failed to load background music '" .. trackID .. "': " .. tostring(errorID) .. " (" .. tostring(errorName) .. ")\n")
            return
        end

        channel = newChannel
        local length = channel:GetLength()
        if not isnumber(length) or length <= 0 then length = track.length end
        if length <= 0 then
            ErrorNoHalt("[JB] Invalid background music length for '" .. trackID .. "'\n")
            stopChannel()
            self.CurrentTrack = nil
            return
        end
        local loopStart = track.loopStart or 0
        if not isnumber(loopStart) or loopStart < 0 or loopStart >= length then
            ErrorNoHalt("[JB] Invalid background music loop start for '" .. trackID .. "'\n")
            stopChannel()
            self.CurrentTrack = nil
            return
        end

        channel:SetVolume(getMusicVolume())
        channel:SetTime(0)
        channel:Play()

        local function startLoop()
            if thisRequest ~= requestID or self.CurrentTrack ~= trackID or not IsValid(channel) then
                timer.Remove(loopTimer)
                timer.Remove(initialLoopTimer)
                return false
            end

            channel:SetTime(loopStart)
            channel:Play()
            return true
        end

        timer.Create(initialLoopTimer, length, 1, function()
            if not startLoop() then return end
            timer.Create(loopTimer, length - loopStart, 0, startLoop)
        end)
    end)

    return true
end

function music:Stop(trackID)
    if trackID and trackID ~= "" then
        if pendingTrack == trackID then pendingTrack = nil end
        if self.CurrentTrack ~= trackID then return false end
    else
        pendingTrack = nil
    end

    requestID = requestID + 1
    stopChannel()
    self.CurrentTrack = nil
    return true
end

local function registerTrack(trackID, track)
    tracks[trackID] = track
    if pendingTrack == trackID then music:Play(trackID) end
end

JB.BackgroundMusic = music

net.Receive("JB.BackgroundMusic.Register", function()
    registerTrack(net.ReadString(), net.ReadTable())
end)

net.Receive("JB.BackgroundMusic.Sync", function()
    local registeredTracks = net.ReadTable() or {}
    local activeTrack = net.ReadString()

    for trackID, track in pairs(registeredTracks) do
        registerTrack(trackID, track)
    end

    if activeTrack ~= "" then
        music:Play(activeTrack)
    else
        music:Stop()
    end
end)

net.Receive("JB.BackgroundMusic.Play", function()
    music:Play(net.ReadString())
end)

net.Receive("JB.BackgroundMusic.Stop", function()
    music:Stop(net.ReadString())
end)

hook.Add("InitPostEntity", "JB.BackgroundMusic.RequestTracks", function()
    net.Start("JB.BackgroundMusic.RequestTracks")
    net.SendToServer()
    hook.Remove("InitPostEntity", "JB.BackgroundMusic.RequestTracks")
end)
