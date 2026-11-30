local addonName, ns = ...

ns.title = "Fellowship of Forever"

function ns.Notify(message)
    print(ns.title .. ": " .. message)
end

ns.optionKeys = { "tooltip", "minimap", "autogroup", "openOnCapture" }

function ns.ApplyOption(key, enabled)
    if not ns.SetOption(key, enabled) then
        ns.Notify(ns.L.databaseUnavailable)
        return
    end
    if key == "minimap" then ns.RefreshMinimapButton() end
    ns.RefreshOverview()
end

local function parseNote(message, players)
    local payload = message:match("^%s*[Nn][Oo][Tt][Ee]%s+(.+)$")
    if not payload then return end
    local targetNote = payload:match("^[Tt][Aa][Rr][Gg][Ee][Tt]%s+(.+)$")
    if targetNote then return "target", targetNote end
    local bestGUID, bestLength, bestNote, ambiguous
    local lower = payload:lower()
    for guid, player in pairs(players or {}) do
        if not ns.IsOwnPlayerGUID or not ns.IsOwnPlayerGUID(guid) then
            local name = player.name
            local length = name and #name or 0
            if length > 0 and lower:sub(1, length) == name:lower() then
                local note = payload:sub(length + 1):match("^%s+(.+)$")
                if note then
                    if length > (bestLength or 0) then
                        bestGUID, bestLength, bestNote, ambiguous = guid, length, note, false
                    elseif length == bestLength then
                        ambiguous = true
                    end
                end
            end
        end
    end
    if ambiguous then return nil end
    return bestGUID, bestNote
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    local ok, reason = ns.InitializeDatabase()
    if not ok then
        ns.Notify(reason .. " " .. ns.L.databaseUnavailable)
    else
        ns.StartGameEvents()
        ns.StartPlayerCard()
        ns.RefreshMinimapButton()
        local db = ns.GetDatabase()
        if not db.helpSeen then
            db.helpSeen = true
            C_Timer.After(0, ns.OpenHelp)
        end
    end

    SLASH_FELLOWSHIPOFFOREVER1 = "/fof"
    SlashCmdList.FELLOWSHIPOFFOREVER = function(message)
        local command = message:match("^%s*(.-)%s*$"):lower()
        local db = ns.GetDatabase()
        local noteTarget, note = parseNote(message, db and db.players)
        local isNote = message:match("^%s*[Nn][Oo][Tt][Ee]%s+(.+)$")
        local id, rolePayload = command:match("^run%s+role%s+(%d+)%s+(.+)$")
        local role = rolePayload and rolePayload:match("%s+(%a+)$")
        local name = role and rolePayload:sub(1, #rolePayload - #role):match("^%s*(.-)%s*$")
        local option, value = command:match("^options%s+(%a+)%s+(%a+)$")
        if option == "openoncapture" then option = "openOnCapture" end
        if command == "" then
            ns.ToggleOverview()
        elseif isNote then
            local match = noteTarget
            if noteTarget == "target" then
                local remembered
                remembered, match = ns.RememberUnit("target")
                if not remembered then match = nil end
            end
            if match then ns.Notify(ns.SaveNote(match, note) and ns.L.noteSaved or ns.L.noteFailed)
            else ns.Notify(ns.L.noteMissing) end
            ns.RefreshOverview()
        elseif command == "export" then
            ns.ShowExport()
        elseif command == "rebuild" then
            ns.Notify(ns.L.rebuildInfo)
            ns.RefreshOverview()
        elseif command == "group start" then
            ns.OnRecordingCommand(ns.StartGroup)
        elseif command == "group stop" then
            ns.OnRecordingCommand(ns.StopGroup)
        elseif command == "group status" then
            local db = ns.GetDatabase()
            ns.Notify(not db and ns.L.databaseUnavailable or db.activeGroupSession and ns.L.groupAlready or ns.L.noGroup)
        elseif command == "run start" then
            ns.OnRecordingCommand(ns.StartRun)
        elseif command == "run stop" then
            ns.OnRecordingCommand(ns.StopRun)
        elseif command == "run success" then
            ns.OnRecordingCommand(ns.StopRun, "success")
        elseif command == "run abandon" then
            ns.OnRecordingCommand(ns.StopRun, "abandoned")
        elseif command == "run final set" or command == "run final clear" then
            ns.OnRecordingCommand(ns.ChangeFinalBoss, command == "run final clear")
        elseif option and ns.L.optionLabels[option]
            and (value == "on" or value == "off") then
            ns.ApplyOption(option, value == "on")
        elseif id then
            local roles = { tank = "TANK", healer = "HEALER", dps = "DAMAGER", none = false }
            if roles[role] ~= nil and ns.SetMemberRole(tonumber(id), name, roles[role] or nil) then
                ns.Notify(ns.L.roleSaved)
                ns.RefreshOverview()
            else
                ns.Notify(ns.L.roleFailed)
            end
        else
            ns.Notify(ns.L.help)
            ns.Notify(ns.L.roleHelp)
            ns.Notify(ns.L.optionHelp)
            ns.Notify(ns.L.finalHelp)
            ns.Notify(ns.L.noteHelp)
        end
    end
end)
