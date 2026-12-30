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

JB.Util.XP = JB.Util.XP or {}

JB.Util.XP.MaxLevel = 500

local function NormalizeLevel(level)
    return math.Clamp(math.floor(tonumber(level) or 1), 1, JB.Util.XP.MaxLevel)
end

function JB.Util.XP:GetXPForLevel(level)
    level = NormalizeLevel(level)

    if level <= 1 then
        return 0
    end

    local n = level - 1
    return math.floor(35 * n * n + 465 * n)
end

JB.Util.XP.MaxXP = JB.Util.XP:GetXPForLevel(JB.Util.XP.MaxLevel)

function JB.Util.XP:NormalizeXP(xp)
    return math.Clamp(math.floor(tonumber(xp) or 0), 0, self.MaxXP)
end

function JB.Util.XP:GetLevelFromXP(xp)
    xp = self:NormalizeXP(xp)

    -- Binary search keeps this constant-time-ish even at level 500.
    local low = 1
    local high = self.MaxLevel

    while low < high do
        local middle = math.floor((low + high + 1) / 2)

        if xp >= self:GetXPForLevel(middle) then
            low = middle
        else
            high = middle - 1
        end
    end

    return low
end

function JB.Util.XP:GetXPForNextLevel(level)
    level = NormalizeLevel(level)

    if level >= self.MaxLevel then
        return 0
    end

    return self:GetXPForLevel(level + 1) - self.GetXPForLevel(level)
end

function JB.Util.XP:GetLevelProgress(xp)
    xp = self:NormalizeXP(xp)

    local level = self:GetLevelFromXP(xp)
    local levelXP = self:GetXPForLevel(level)

    if level >= self.MaxLevel then
        return {
            total = xp,
            total_xp = xp,
            level = level,
            current_level_xp = levelXP,
            next_level_xp = levelXP,
            progress = 0,
            needed = 0,
            remaining = 0,
            fraction = 1,
            max_level = true,
       }
    end

    local nextLevelXP = self:GetXPForLevel(level + 1)
    local needed = nextLevelXP - levelXP
    local progress = math.Clamp(xp - levelXP, 0, needed)

    return {
        total = xp,
        total_xp = xp,
        level = level,
        current_level_xp = levelXP,
        next_level_xp = nextLevelXP,
        progress = progress,
        needed = needed,
        remaining = math.max(needed - progress, 0),
        fraction = needed > 0 and math.Clamp(progress / needed, 0, 1) or 1,
        max_level = false,
   }
end

-- The XP module owns these instead of putting progression vars in core player-net code.
plynet.Register("Int", "XP", {default = 0})
plynet.Register("Int", "Level", {default = 1})

local meta = FindMetaTable("Player")
if not meta then return end

function meta:GetXP()
    if SERVER and self._XP ~= nil then
        return self._XP
    end

    return self:GetNet("XP", 0) or 0
end

function meta:GetXPLevel()
    if SERVER and self._XPLevel ~= nil then
        return self._XPLevel
    end

    return self:GetNet("Level", 1) or 1
end

function meta:GetXPProgress()
    return JB.Util.XP:GetLevelProgress(self:GetXP())
end

if SERVER then
    function meta:SetXP(amount, reason, options)
        return JB.Util.XP:SetXP(self, amount, reason, options)
    end

    function meta:AddXP(amount, reason, options)
        return JB.Util.XP:AddXP(self, amount, reason, options)
    end
end
