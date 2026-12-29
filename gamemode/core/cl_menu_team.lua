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
function JB.MENU_TEAM(lockClose)
    if IsValid(frame) then frame:Remove() end
    if timer.Exists("JB.MENU_TEAM.Update") then
        timer.Stop("JB.MENU_TEAM.Update")
        timer.Remove("JB.MENU_TEAM.Update")
    end

    frame = vgui.Create("JB.Frame")
    frame.CloseButton:SetVisible(not lockClose and not (JB.Cutscene and JB.Cutscene.Active))
    frame:SetTitle("Team selection")
    frame:SetSize(400, 50 + 15 + 128 + 15 + 32 + 15 + 32)
    local img = vgui.Create("DImage", frame)
    img:SetSize(128, 128)
    img:SetPos(frame:GetWide() / 4 * 3 - 128 / 2, 30 + 15)
    img:SetMaterial("materials/jailbreak_excl/logo_prisoner.png")
    local guardImage = vgui.Create("DImage", frame)
    guardImage:SetSize(128, 128)
    guardImage:SetPos(frame:GetWide() / 4 * 1 - 128 / 2, 30 + 15)
    guardImage:SetMaterial("materials/jailbreak_excl/logo_guard.png")
    local butGuard = vgui.Create("JB.Button", frame)
    butGuard:SetSize(math.Round(frame:GetWide() / 2 - 15 * 1.5), 32)
    butGuard:SetPos(15, frame:GetTall() - 15 - 32 - 15 - 32)
    butGuard:SetText("Guards (" .. #team.GetPlayers(TEAM_GUARD) .. " / " .. JB:GetGuardsAllowed() .. ")")
    butGuard.OnMouseReleased = function()
        if JB.Cutscene then JB.Cutscene.EndLocal() end
        if LocalPlayer():Team() == TEAM_GUARD then
            frame:Remove()
            return
        end

        if JB:GetGuardsAllowed() > #team.GetPlayers(TEAM_GUARD) then
            RunConsoleCommand("jb_team_select_guard")
            frame:Remove()
        end
    end

    local butPrisoner = vgui.Create("JB.Button", frame)
    butPrisoner:SetSize(math.Round(frame:GetWide() / 2 - 15 * 1.5), 32)
    butPrisoner:SetPos(butGuard.x + butGuard:GetWide() + 15, frame:GetTall() - 15 - 32 - 15 - 32)
    butPrisoner:SetText("Prisoners (" .. #team.GetPlayers(TEAM_PRISONER) .. ")")
    butPrisoner.OnMouseReleased = function()
        if JB.Cutscene then JB.Cutscene.EndLocal() end
        if LocalPlayer():Team() ~= TEAM_PRISONER then RunConsoleCommand("jb_team_select_prisoner") end
        frame:Remove()
    end

    local butSpec = vgui.Create("JB.Button", frame)
    butSpec:SetSize(frame:GetWide() - 15 - 15, 32)
    butSpec:SetPos(15, butPrisoner.y + butPrisoner:GetTall() + 15)
    butSpec:SetText("Spectate (" .. #team.GetPlayers(TEAM_SPECTATOR) .. ")")
    butSpec.OnMouseReleased = function()
        if JB.Cutscene then JB.Cutscene.EndLocal() end
        if LocalPlayer():Team() ~= TEAM_SPECTATOR then RunConsoleCommand("jb_team_select_spectator") end
        frame:Remove()
    end

    timer.Create("JB.MENU_TEAM.Update", .5, 0, function()
        if not IsValid(frame) or not IsValid(butGuard) or not IsValid(butPrisoner) or not IsValid(butSpec) then
            if timer.Exists("JB.MENU_TEAM.Update") then
                timer.Stop("JB.MENU_TEAM.Update")
                timer.Remove("JB.MENU_TEAM.Update")
            end
            return
        end

        butGuard:SetText("Guards (" .. #team.GetPlayers(TEAM_GUARD) .. " / " .. JB:GetGuardsAllowed() .. ")")
        butPrisoner:SetText("Prisoners (" .. #team.GetPlayers(TEAM_PRISONER) .. ")")
        butSpec:SetText("Spectate (" .. #team.GetPlayers(TEAM_SPECTATOR) .. ")")
    end)

    frame:Center()
    frame:MakePopup()
end
