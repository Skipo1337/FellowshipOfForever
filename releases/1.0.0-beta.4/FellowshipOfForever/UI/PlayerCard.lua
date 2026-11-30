local _, ns = ...
local L, UI = ns.L, ns.UI

local function playerLines(guid)
    local db = ns.GetDatabase()
    local player = db and db.players[guid]
    if not player then return end
    local total, openWorld = ns.GetGroupTime(guid)
    local runs = ns.GetRuns(guid)
    local stats = ns.GetRunStatistics(guid, runs)
    local lines = {}
    if stats.total == 0 and total == 0 then lines[#lines + 1] = L.seenOnly end
    local values = {
        L.runs:format(#runs),
        ns.FormatRunStatistics(stats),
        ns.FormatTrust(stats),
        L.seen:format(date(L.dateTimeFormat, player.firstSeen), date(L.dateTimeFormat, player.lastSeen)),
        L.shared:format(ns.FormatDuration(total), ns.FormatDuration(openWorld)),
    }
    for _, value in ipairs(values) do lines[#lines + 1] = value end
    if player.note and player.note ~= "" then
        lines[#lines + 1] = player.note:match("([^\r\n]*)")
    end
    return player.name, lines
end

local function installUnitMenu()
    if not Menu or type(Menu.ModifyMenu) ~= "function" then return end
    local function modify(_, rootDescription, contextData)
        local unit = contextData and contextData.unit
        if type(unit) ~= "string" then return end
        local guid = ns.ReadPlayerGUID(unit)
        if not guid or ns.IsOwnPlayerGUID(guid) then return end
        local db = ns.GetDatabase()
        local existing = db and db.players[guid]
        rootDescription:CreateButton(existing and L.openFromMenu or L.rememberFromMenu, function()
            local remembered, playerGUID = ns.RememberUnit(unit)
            if not remembered then ns.Notify(L.targetMissing); return end
            ns.Notify(existing and L.playerOpened or L.playerRemembered)
            if ns.IsEnabled("openOnCapture") and (not InCombatLockdown or not InCombatLockdown()) then
                ns.OpenPlayer(playerGUID)
            end
        end)
        if existing then
            rootDescription:CreateDivider()
            rootDescription:CreateButton(L.deleteFromMenu, function()
                if InCombatLockdown and InCombatLockdown() then ns.Notify(L.combatAction); return end
                UI.Confirm(L.deletePlayerPrompt:format(existing.name), function()
                    local _, reason = ns.DeletePlayer(guid)
                    ns.Notify(reason)
                    ns.RefreshOverview()
                end)
            end)
        end
    end
    for _, tag in ipairs({ "MENU_UNIT_TARGET", "MENU_UNIT_PLAYER", "MENU_UNIT_ENEMY_PLAYER",
        "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER" }) do
        Menu.ModifyMenu(tag, modify)
    end
end

function ns.StartPlayerCard()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
            if tooltip ~= GameTooltip or not ns.IsEnabled("tooltip") then return end
            local _, unit = tooltip:GetUnit()
            if not ns.IsReadable(unit) or not unit then return end
            local _, lines = playerLines(ns.ReadPlayerGUID(unit))
            if not lines then return end
            tooltip:AddLine(ns.title, 1, 0.82, 0)
            for _, line in ipairs(lines) do tooltip:AddLine(line, 1, 1, 1, true) end
        end)
    end
    installUnitMenu()
end
