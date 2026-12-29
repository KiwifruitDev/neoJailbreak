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

local frame
local openMessage = "JB.WardenGun.Open"
local actionMessage = "JB.WardenGun.Action"

local function addActionButton(panel, label, action, y)
    local button = panel:Add("JB.Button")
    button:SetPos(15, y)
    button:SetSize(panel:GetWide() - 30, 32)
    button:SetText(label)
    button.OnMouseReleased = function()
        net.Start(actionMessage)
        net.WriteUInt(action, 2)
        net.SendToServer()
        if IsValid(frame) then frame:Remove() end
    end
    return button.y + button:GetTall()
end

function JB.MENU_WARDENGUN(target)
    if IsValid(frame) then frame:Remove() end
    if not IsValid(target) then return end

    surface.PlaySound("buttons/button14.wav")

    frame = vgui.Create("JB.Frame")
    frame:SetTitle(target == LocalPlayer() and "Warden controls" or target:Nick())
    frame:SetWide(320)

    local y = 45
    local role = team.GetName(target:Team()) or "Player"
    if target ~= LocalPlayer() and target:Team() == TEAM_PRISONER and target.GetRebel and target:GetRebel() then
        role = role .. " - KOS"
    end

    local status = Label(role .. " | " .. target:Health() .. "/" .. target:GetMaxHealth() .. " HP", frame)
    status:SetFont("JBNormal")
    status:SetColor(JB.Color["#EEE"])
    status:SizeToContents()
    status:SetPos(15, y)
    y = status.y + status:GetTall() + 10

    if target == LocalPlayer() then
        y = addActionButton(frame, "Resign as warden", 3, y)
    else
        if target:Health() < target:GetMaxHealth() then
            y = addActionButton(frame, "Restore health", 1, y)
        end

        if target:Team() == TEAM_PRISONER then
            local label = target.GetRebel and target:GetRebel() and "Pardon prisoner" or "Mark prisoner KOS"
            y = addActionButton(frame, label, 2, y)
        end
    end

    frame:SetTall(y + 15)
    frame:Center()
    frame:MakePopup()
end

net.Receive(openMessage, function()
    JB.MENU_WARDENGUN(net.ReadEntity())
end)
