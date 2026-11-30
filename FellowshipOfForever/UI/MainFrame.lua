local _, ns = ...
local L, UI = ns.L, ns.UI
local frame, prompt, minimapButton, summaryPopup, watchAlert
local tab, page, selected, historyGUID = "players", 1
local roleIndex, classIndex, sortIndex = 1, 1, 1
local roles = { "ALL", "TANK", "HEALER", "DAMAGER" }
local classes = { "ALL", "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
    "SHAMAN", "MAGE", "WARLOCK", "DRUID", "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }
local sorts = { "name", "runs", "lastSeen", "groupedTime", "trust" }
local rows = {}
local refreshing = false
local buildFrame

local function className(key)
    if key == "ALL" then return L.allClasses end
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[key] or key
end

local function resultLabel(result)
    if result == "success" then return L.runSuccess end
    if result == "abandoned" then return L.runAbandon end
    return L.unknown
end

local function append(lines, values)
    for _, value in ipairs(values) do lines[#lines + 1] = value end
end

local function playerDetails(guid, player)
    local total, openWorld = ns.GetGroupTime(guid)
    local stats = ns.GetRunStatistics(guid, ns.GetDatabase().runs)
    local lines = {
        UI.FactionIconText(UI.ClassColorText(player.name, player.class), player.faction),
        L.details:format(className(player.class or L.unknown), player.level or L.unknown),
        "",
    }
    if stats.total == 0 and total == 0 then lines[#lines + 1] = L.seenOnly end
    append(lines, {
        L.seen:format(date(L.dateTimeFormat, player.firstSeen), date(L.dateTimeFormat, player.lastSeen)),
        player.firstGroupedAt and L.firstGroup:format(date(L.dateTimeFormat, player.firstGroupedAt)) or L.firstGroup:format(L.unavailable),
        L.shared:format(ns.FormatDuration(total), ns.FormatDuration(openWorld)),
        L.runs:format(stats.total),
        ns.FormatRunStatistics(stats),
        ns.FormatTrust(stats),
        "",
        "|cffffd18a" .. L.profileTotals .. "|r",
        L.combatHeading,
    })
    append(lines, ns.CombatLines(stats.combat))
    if stats.deathSeconds > 0 then
        lines[#lines + 1] = L.observedDeaths:format(stats.deaths, ns.FormatDuration(stats.deathSeconds))
    end
    return table.concat(lines, "\n")
end

local function runDetails(run)
    local lines = {
        "|cffffd18a#" .. run.id .. "  " .. ns.RunLabel(run) .. "|r",
        ns.FormatDuration(math.max(0, (run.endedAt or run.lastInsideAt) - run.startedAt))
            .. " | " .. resultLabel(run.result),
        run.combatSegments and L.runCombatCoverage:format(run.combatSegments) or L.runCombatUnavailable,
    }
    if run.completedAt and not run.endedAt then
        lines[#lines + 1] = run.finalBoss and L.finalCompleted or L.journalCompleted
    end
    local members = {}
    for guid, member in pairs(run.members) do members[#members + 1] = { key = guid, value = member } end
    table.sort(members, function(a, b)
        if a.value.name == b.value.name then return a.key < b.key end
        return a.value.name < b.value.name
    end)
    for _, entry in ipairs(members) do
        local member = entry.value
        lines[#lines + 1] = ""
        lines[#lines + 1] = L.memberDetails:format(
            UI.FactionIconText(UI.ClassColorText(member.name, member.class), member.faction),
            className(member.class or L.unknown), member.level or L.unknown,
            L.roleNames[member.role] or L.unknown)
        if member.deathSeconds and member.deathSeconds > 0 then
            lines[#lines + 1] = L.observedDeaths:format(member.deaths, ns.FormatDuration(member.deathSeconds))
        end
        if member.combat then append(lines, ns.CombatLines(member.combat)) end
    end
    return table.concat(lines, "\n")
end

local function groupDetails(group)
    local mean, count, rate = ns.CompareDeaths(group, selected)
    local lines = { group and L.groupAlready or L.noGroup }
    if not group then
        local sessions = ns.GetDatabase().groupSessions
        local latest = sessions[#sessions]
        if latest then
            lines[#lines + 1] = ""
            lines[#lines + 1] = "|cffffd18a" .. L.lastGroup .. "|r"
            lines[#lines + 1] = date(L.dateFormat, latest.startedAt)
            lines[#lines + 1] = L.inSession:format(ns.FormatDuration(
                math.max(0, (latest.endedAt or latest.startedAt) - latest.startedAt)))
            local names = {}
            for _, member in pairs(latest.members) do
                names[#names + 1] = UI.FactionIconText(
                    UI.ClassColorText(member.name, member.class), member.faction)
            end
            table.sort(names)
            if #names > 0 then lines[#lines + 1] = L.participants:format(table.concat(names, ", ")) end
        end
    end
    if group then lines[#lines + 1] = mean and L.deathAverage:format(mean, count) or L.groupUnavailable end
    local member = group and group.members[selected]
    if member then
        lines[#lines + 1] = ""
        lines[#lines + 1] = UI.FactionIconText(
            UI.ClassColorText(member.name, member.class), member.faction)
        lines[#lines + 1] = L.inSession:format(ns.FormatDuration(member.seconds))
        lines[#lines + 1] = L.shared:format(ns.FormatDuration(member.seconds), ns.FormatDuration(member.openWorldSeconds))
        if member.deathSeconds and member.deathSeconds > 0 then
            lines[#lines + 1] = L.observedDeaths:format(member.deaths, ns.FormatDuration(member.deathSeconds))
        end
        if rate then lines[#lines + 1] = L.deathComparison:format(rate, rate - mean) end
        if group.roster and group.roster[selected] then
            local meter = ns.ReadLastFight(selected)
            local function metric(value) return value and ("%.0f"):format(value) or L.unavailable end
            lines[#lines + 1] = ""
            lines[#lines + 1] = L.fight
            if meter then
                lines[#lines + 1] = L.fightDamage:format(metric(meter.damage), metric(meter.dps))
                lines[#lines + 1] = L.fightHealing:format(metric(meter.healing), metric(meter.hps))
                lines[#lines + 1] = L.fightTaken:format(metric(meter.taken), metric(meter.interrupts))
            else
                lines[#lines + 1] = L.fightUnavailable
            end
        end
    end
    return table.concat(lines, "\n")
end

local function currentRun(db)
    if selected == "active" then return db.activeRun end
    return db.runs[selected]
end

local function showSelection(db)
    local player = tab == "players" and db.players[selected]
    local run = tab == "runs" and currentRun(db)
    local hasPlayer, hasRun = not not player, not not run
    frame.note:SetShown(hasPlayer)
    frame.noteLabel:SetShown(hasPlayer)
    frame.saveNote:SetShown(hasPlayer)
    frame.fullHistory:SetShown(hasPlayer)
    frame.watchEncounter:SetShown(hasPlayer)
    frame.watchGroup:SetShown(hasPlayer)
    frame.playerRole:SetShown(hasPlayer)
    if player then
        frame.playerRole:SetText(L.profileRole:format(player.role and L.roleNames[player.role] or L.unknown))
        frame.playerRole:SetClass(player.class)
        frame.watchEncounter:SetChecked(ns.IsWatchedPlayer(selected, "encounter"))
        frame.watchGroup:SetChecked(ns.IsWatchedPlayer(selected, "group"))
    end
    frame.delete:SetShown(hasPlayer or (hasRun and run ~= db.activeRun))
    frame.export:SetShown(tab == "players" or tab == "settings")
    for _, control in ipairs(frame.results) do control:SetShown(hasRun) end
    frame.participant:SetShown(hasRun)
    frame.openParticipant:SetShown(hasRun)
    if run then
        local names = {}
        for guid, member in pairs(run.members) do
            names[#names + 1] = { key = guid, label = UI.ClassColorText(member.name, member.class),
                name = member.name, class = member.class, faction = member.faction }
        end
        table.sort(names, function(a, b) return a.key < b.key end)
        frame.participant.entries = names
        local index = frame.participant.index or 1
        if frame.participant.runID ~= run.id or not names[index] then index = 1 end
        frame.participant.runID, frame.participant.index = run.id, index
        local selectedParticipant = names[index]
        frame.participant:SetClass(selectedParticipant and selectedParticipant.class)
        frame.participant:SetText(selectedParticipant
            and UI.FactionIconText(selectedParticipant.name, selectedParticipant.faction) or L.noEntries)
    end
    for i, control in ipairs(frame.tags) do
        control:SetShown(player ~= nil and player ~= false)
        if player then
            local checked = player.tags and player.tags[ns.tagKeys[i]]
            control:SetText((checked and "✓ " or "") .. L.tags[i])
        end
    end
    local body
    if player then
        body = playerDetails(selected, player)
        if frame.note.editor.player ~= selected then
            frame.note.editor:SetText(player.note or "")
            frame.note.editor.player = selected
        end
    elseif run then body = runDetails(run)
    elseif tab == "runs" then body = L.runHint
    elseif tab == "group" then body = groupDetails(db.activeGroupSession)
    elseif tab == "settings" then body = L.storageInfo .. "\n\n" .. L.privacyInfo
    else body = L.selectionHint end
    frame.detail:SetBody(body, tab .. ":" .. tostring(selected))
end

local function readFilters()
    local filter = { query = frame.search:GetText(), role = roles[roleIndex] ~= "ALL" and roles[roleIndex] or nil,
        class = classes[classIndex] ~= "ALL" and classes[classIndex] or nil, sort = sorts[sortIndex] }
    local valid = true
    for _, key in ipairs({ "minRuns", "minSuccess", "minHours", "minTrust", "maxDeaths" }) do
        local value = frame.fields[key]:GetText()
        if value ~= "" then
            local number = tonumber(value)
            if not number or number < 0 or number >= math.huge
                or ((key == "minSuccess" or key == "minTrust") and number > 100) then
                valid = false
            else filter[key] = number end
        end
    end
    return filter, valid
end

function ns.RefreshOverview()
    if not frame or not frame:IsShown() or not frame.ready or refreshing then return end
    refreshing = true
    local db = ns.GetDatabase()
    if not db then
        frame.summary:SetText(L.databaseUnavailable)
        refreshing = false
        return
    end
    local players, runs, sessions = ns.GetOverviewCounts()
    frame.summary:SetText(L.players:format(players) .. "  •  " .. L.runs:format(runs) .. "  •  " .. L.sessions:format(sessions))
    frame.group:SetText(db.activeGroupSession and L.groupStop or L.groupStart)
    for key, control in pairs(frame.tabs) do
        local label = L[key == "players" and "names" or key == "runs" and "history"
            or key == "help" and "helpTab" or key]
        control:SetActive(tab == key)
        control:SetText((tab == key and "|cffffd18a" or "") .. label .. (tab == key and "|r" or ""))
    end
    local entries, valid = {}, true
    if tab == "players" then
        local filter
        filter, valid = readFilters()
        if valid then
            entries = ns.FindPlayers(filter)
            for _, entry in ipairs(entries) do
                entry.class, entry.faction = entry.player.class, entry.player.faction
            end
        end
    elseif tab == "runs" then
        if db.activeRun and not historyGUID then
            entries[#entries + 1] = { key = "active", label = "● " .. db.activeRun.instanceName }
        end
        for _, run in ipairs(ns.GetRuns(historyGUID)) do
            entries[#entries + 1] = { key = run.id, label = "#" .. run.id .. "  " .. ns.RunLabel(run) }
        end
    elseif tab == "group" then
        local group = db.activeGroupSession
        for guid in pairs(group and group.roster or {}) do
            local member = group.members[guid]
            entries[#entries + 1] = {
                key = guid, label = member.name, class = member.class, faction = member.faction,
            }
        end
        table.sort(entries, function(a, b) return a.label == b.label and a.key < b.key or a.label < b.label end)
    end
    local pages = math.max(1, math.ceil(#entries / #rows))
    page = math.max(1, math.min(page, pages))
    local found = false
    for _, entry in ipairs(entries) do if entry.key == selected then found = true; break end end
    if not found then selected = nil end
    frame.page:SetText(not valid and L.filterInvalid or #entries == 0 and L.noEntries or L.page:format(page, pages))
    for i, row in ipairs(rows) do
        local entry = entries[(page - 1) * #rows + i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", tab == "players" and 274 or 18, -141 - (i - 1) * 34)
        row:SetWidth(tab == "players" and 238 or 494)
        row:SetShown(entry ~= nil)
        if entry then
            row.key = entry.key
            row:SetClass(entry.class)
            row:SetActive(entry.key == selected)
            row:SetText(UI.FactionIconText(entry.label, entry.faction))
        end
    end
    frame.filterPanel:SetShown(tab == "players")
    for _, control in ipairs(frame.listControls) do control:SetShown(tab ~= "settings" and tab ~= "help") end
    frame.historyReset:SetShown(tab == "runs" and historyGUID ~= nil)
    frame.listHeading:SetText(tab == "runs" and historyGUID and db.players[historyGUID]
        and L.historyFor:format(db.players[historyGUID].name)
        or tab == "runs" and L.history or tab == "group" and L.group or L.names)
    for key, control in pairs(frame.options) do
        control:SetText(L.optionLabels[key] .. ": " .. (ns.IsEnabled(key) and L.enabled or L.disabled))
        control:SetShown(tab == "settings")
    end
    showSelection(db)
    frame.help:SetShown(tab == "help")
    frame.detail:SetShown(tab ~= "help")
    refreshing = false
end

function ns.RefreshRecordingView()
    ns.RefreshOverview()
end

local function setTab(value)
    frame.note.editor:ClearFocus()
    tab, page, selected, historyGUID = value, 1, nil, nil
    frame.note.editor.player = nil
    ns.RefreshOverview()
end

local function presetName()
    return frame.preset:GetText():match("^%s*(.-)%s*$")
end

local function loadFilter(saved)
    refreshing = true
    local extra = saved and saved.extra or {}
    roleIndex = saved and roles[saved.roleIndex] and saved.roleIndex or 1
    classIndex = classes[extra.classIndex] and extra.classIndex or 1
    sortIndex = sorts[extra.sortIndex] and extra.sortIndex or 1
    frame.role:SetText(L.roleNames[roles[roleIndex]] or L.allRoles)
    frame.class:SetText(className(classes[classIndex]))
    frame.sort:SetText(L.sort .. ": " .. L.sortNames[sorts[sortIndex]])
    frame.search:SetText(saved and saved.query or "")
    for _, key in ipairs({ "minRuns", "minSuccess", "minHours" }) do
        frame.fields[key]:SetText(saved and saved[key] or "")
    end
    frame.fields.minTrust:SetText(extra.minTrust or "")
    frame.fields.maxDeaths:SetText(extra.maxDeaths or "")
    refreshing = false
    page = 1
    ns.RefreshOverview()
end

local function deleteSelection()
    local db, key = ns.GetDatabase(), selected
    if tab == "players" and db.players[key] then
        UI.Confirm(L.deletePlayerPrompt:format(db.players[key].name), function()
            local _, reason = ns.DeletePlayer(key)
            ns.Notify(reason)
            ns.RefreshOverview()
        end)
    elseif tab == "runs" and db.runs[key] then
        UI.Confirm(L.deleteRunPrompt:format(key), function()
            local _, reason = ns.DeleteRun(key)
            ns.Notify(reason)
            ns.RefreshOverview()
        end)
    end
end

local function buildFilters()
    local parent = UI.Panel(frame, 240, 570)
    parent:SetPoint("TOPLEFT", 16, -100)
    frame.filterPanel = parent
    UI.Text(parent, 12, 12, 212, L.find, "GameFontNormal")
    frame.search = UI.Edit(parent, 18, 35, 205, 80)
    frame.search:SetScript("OnTextChanged", function() page = 1; ns.RefreshOverview() end)
    UI.Text(parent, 12, 72, 210, L.class)
    frame.class = UI.Button(parent, 12, 93, 214, L.allClasses, function(control)
        classIndex = classIndex % #classes + 1
        control:SetText(className(classes[classIndex])); page = 1; ns.RefreshOverview()
    end)
    frame.role = UI.Button(parent, 12, 125, 214, L.allRoles, function(control)
        roleIndex = roleIndex % #roles + 1
        control:SetText(L.roleNames[roles[roleIndex]] or L.allRoles); page = 1; ns.RefreshOverview()
    end)
    frame.fields = {}
    for i, key in ipairs({ "minRuns", "minSuccess", "minHours", "minTrust", "maxDeaths" }) do
        local y = 164 + (i - 1) * 41
        UI.Text(parent, 12, y, 150, L[key])
        frame.fields[key] = UI.Edit(parent, 173, y - 3, 48, 6)
        frame.fields[key]:SetScript("OnTextChanged", function() page = 1; ns.RefreshOverview() end)
    end
    frame.sort = UI.Button(parent, 12, 373, 214, L.sort .. ": " .. L.sortNames.name, function(control)
        sortIndex = sortIndex % #sorts + 1
        control:SetText(L.sort .. ": " .. L.sortNames[sorts[sortIndex]]); page = 1; ns.RefreshOverview()
    end)
    UI.Button(parent, 12, 405, 214, L.filterReset, function() loadFilter(nil) end)
    UI.Text(parent, 12, 446, 212, L.filterName)
    frame.preset = UI.Edit(parent, 18, 468, 205, 40)
    UI.Button(parent, 12, 501, 104, L.saveFilter, function()
        local _, valid = readFilters()
        if not valid then ns.Notify(L.filterInvalid); return end
        ns.SavePlayerFilter(frame.search:GetText(), roleIndex, frame.fields.minRuns:GetText(),
            frame.fields.minSuccess:GetText(), presetName(), frame.fields.minHours:GetText(),
            { classIndex = classIndex, sortIndex = sortIndex,
                minTrust = frame.fields.minTrust:GetText(), maxDeaths = frame.fields.maxDeaths:GetText() })
        ns.Notify(L.filterSaved)
    end)
    UI.Button(parent, 122, 501, 104, L.loadFilter, function()
        local saved = ns.GetPlayerFilter(presetName())
        if saved then loadFilter(saved) else ns.Notify(L.noFilter) end
    end)
    UI.Button(parent, 12, 535, 104, L.filterNext, function()
        local names = ns.ListPlayerFilters()
        if #names == 0 then ns.Notify(L.noFilter); return end
        local index = 0
        for i, name in ipairs(names) do if name == presetName() then index = i; break end end
        local name = names[index % #names + 1]
        frame.preset:SetText(name); loadFilter(ns.GetPlayerFilter(name))
    end)
    UI.Button(parent, 122, 535, 104, L.filterDelete, function()
        local name = presetName()
        if not ns.GetPlayerFilter(name) then ns.Notify(L.noFilter); return end
        UI.Confirm(L.filterDeletePrompt, function()
            ns.Notify(ns.DeletePlayerFilter(name) and L.filterDeleted or L.noFilter)
        end)
    end)
end

buildFrame = function()
    frame = UI.Panel(UIParent, 1080, 700)
    frame:SetScale(math.min(1, UIParent:GetWidth() / 1100, UIParent:GetHeight() / 720))
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    UI.Close(frame)
    frame.headerAccent = UI.Panel(frame, 3, 37)
    frame.headerAccent:SetPoint("TOPLEFT", 18, -13)
    frame.headerAccent:SetBackdropColor(0.82, 0.63, 0.30, 1)
    frame.headerAccent:SetBackdropBorderColor(0.82, 0.63, 0.30, 1)
    UI.Title(frame, 30, 15, 850, "Fellowship of Forever")
    frame.summary = UI.Text(frame, 30, 43, 1008, "")
    frame.tabs = {}
    for i, key in ipairs({ "players", "runs", "group", "settings", "help" }) do
        frame.tabs[key] = UI.Button(frame, 18 + (i - 1) * 118, 68, 110,
            L[key == "players" and "names" or key == "runs" and "history" or key == "help" and "helpTab" or key], function() setTab(key) end)
    end
    frame.captureTarget = UI.Button(frame, 610, 68, 200, L.rememberTarget, function()
        local remembered, guid = ns.RememberUnit("target")
        if not remembered then ns.Notify(L.targetMissing); return end
        if ns.IsEnabled("openOnCapture") then ns.OpenPlayer(guid) end
        ns.Notify(L.playerRemembered)
        ns.RefreshOverview()
    end)
    frame.group = UI.Button(frame, 830, 68, 230, L.groupStart, function()
        local db = ns.GetDatabase()
        if db then ns.OnRecordingCommand(db.activeGroupSession and ns.StopGroup or ns.StartGroup) end
    end)
    if not ns.GetDatabase() then frame.ready = true; return end
    buildFilters()
    frame.listHeading = UI.Text(frame, 276, 110, 228, L.names, "GameFontNormal")
    frame.listControls = { frame.listHeading }
    for i = 1, 12 do
        rows[i] = UI.Button(frame, 274, 141 + (i - 1) * 34, 238, "", function(row)
            selected = row.key
            frame.note.editor.player = nil
            ns.RefreshOverview()
        end)
    end
    frame.page = UI.Text(frame, 276, 562, 232, "")
    frame.listControls[#frame.listControls + 1] = frame.page
    frame.listControls[#frame.listControls + 1] = UI.Button(frame, 274, 595, 113, L.previous, function()
        page = page - 1; ns.RefreshOverview()
    end)
    frame.listControls[#frame.listControls + 1] = UI.Button(frame, 399, 595, 113, L.next, function()
        page = page + 1; ns.RefreshOverview()
    end)
    frame.historyReset = UI.Button(frame, 274, 637, 238, L.allRuns, function()
        selected, historyGUID, page = nil, nil, 1; ns.RefreshOverview()
    end)
    frame.options = {}
    for i, key in ipairs(ns.optionKeys) do
        frame.options[key] = UI.Button(frame, 28, 122 + (i - 1) * 45, 468, "", function()
            ns.ApplyOption(key, not ns.IsEnabled(key))
        end)
    end
    frame.detail = UI.Scroll(frame, 540, 112, 490, 322)
    frame.help = UI.Scroll(frame, 18, 112, 1014, 520)
    frame.help:SetBody(L.helpBody, "help")
    frame.help:Hide()
    frame.playerRole = UI.Button(frame, 540, 410, 329, L.profileRole:format(L.unknown), function()
        local player = ns.GetDatabase().players[selected]
        if not player then return end
        local order = { false, "TANK", "HEALER", "DAMAGER" }
        local index = 1
        for i, role in ipairs(order) do if player.role == role then index = i end end
        ns.SetPlayerRole(selected, order[index % #order + 1])
        ns.RefreshOverview()
    end)
    frame.noteLabel = UI.Text(frame, 540, 478, 300, L.noteLabel, "GameFontNormal")
    frame.note = UI.Note(frame, 546, 505, 480, 65, 4000)
    frame.saveNote = UI.Button(frame, 540, 589, 158, L.note, function()
        ns.Notify(ns.SaveNote(selected, frame.note.editor:GetText()) and L.noteSaved or L.noteFailed)
        frame.note.editor:ClearFocus()
    end)
    frame.watchEncounter = UI.Toggle(frame, 540, 447, 244, L.watchEncounter, function()
        ns.ToggleWatch(selected, "encounter")
        ns.RefreshOverview()
    end)
    frame.watchGroup = UI.Toggle(frame, 795, 447, 244, L.watchGroup, function()
        ns.ToggleWatch(selected, "group")
        ns.RefreshOverview()
    end)
    frame.fullHistory = UI.Button(frame, 710, 589, 329, L.fullHistory, function()
        historyGUID = selected
        tab, page, selected = "runs", 1, nil
        ns.RefreshOverview()
    end)
    frame.tags = {}
    for i, key in ipairs(ns.tagKeys) do
        frame.tags[i] = UI.Button(frame, 540 + (i - 1) * 168, 630, 161, L.tags[i], function()
            ns.ToggleTag(selected, key); ns.RefreshOverview()
        end)
    end
    frame.results = {}
    for i, choice in ipairs({ { L.runSuccess, "success" }, { L.runAbandon, "abandoned" }, { L.runUnknown, "unknown" } }) do
        frame.results[i] = UI.Button(frame, 540 + (i - 1) * 168, 478, 161, choice[1], function()
            local db = ns.GetDatabase()
            local run = currentRun(db)
            if run and run ~= db.activeRun then
                ns.SetRunResult(run, choice[2]); ns.RefreshOverview()
            elseif run then
                UI.Confirm(L.stopRunPrompt:format(choice[1]), function()
                    ns.OnRecordingCommand(ns.StopRun, choice[2])
                end)
            end
        end)
    end
    frame.participant = UI.Button(frame, 540, 524, 245, L.noEntries, function(control)
        if #control.entries == 0 then return end
        control.index = control.index % #control.entries + 1
        local entry = control.entries[control.index]
        control:SetClass(entry.class)
        control:SetText(UI.FactionIconText(entry.name, entry.faction))
    end)
    frame.openParticipant = UI.Button(frame, 800, 524, 239, L.openProfile, function()
        local entry = frame.participant.entries[frame.participant.index]
        if not entry then return end
        loadFilter(nil)
        tab, page, selected, historyGUID = "players", 1, entry.key, nil
        frame.note.editor.player = nil
        ns.RefreshOverview()
    end)
    frame.delete = UI.Button(frame, 870, 665, 170, L.delete, deleteSelection)
    frame.export = UI.Button(frame, 540, 665, 170, L.export, function()
        ns.ShowExport(tab == "players" and selected or nil)
    end)
    frame.ready = true
end

function ns.ToggleOverview()
    if frame and frame:IsShown() then frame:Hide(); return end
    if not frame then buildFrame() end
    ns.RememberGroup()
    frame:Show()
    ns.RefreshOverview()
end

function ns.OpenPlayer(guid)
    if not frame then buildFrame() end
    loadFilter(nil)
    tab, page, selected, historyGUID = "players", 1, guid, nil
    frame.note.editor.player = nil
    frame:Show()
    ns.RefreshOverview()
end

function ns.OpenHelp()
    if not frame then buildFrame() end
    tab, page, selected, historyGUID = "help", 1, nil, nil
    frame:Show()
    ns.RefreshOverview()
end

function ns.OpenSavedRun(id)
    if not frame then buildFrame() end
    tab, selected, historyGUID = "runs", id, nil
    page = 1
    for index, run in ipairs(ns.GetRuns()) do
        if run.id == id then
            page = math.ceil((index + (ns.GetDatabase().activeRun and 1 or 0)) / #rows)
            break
        end
    end
    frame:Show()
    ns.RefreshOverview()
end

function ns.ShowPlayerAlert(name, source)
    if not watchAlert then
        watchAlert = UI.Panel(UIParent, 440, 72)
        watchAlert:SetPoint("TOP", UIParent, "TOP", 0, -110)
        watchAlert:SetFrameStrata("FULLSCREEN_DIALOG")
        watchAlert.title = UI.Title(watchAlert, 18, 12, 404, L.watchTitle)
        watchAlert.body = UI.Text(watchAlert, 18, 39, 404, "", "GameFontNormalLarge")
    end
    watchAlert.body:SetText((source == "group" and L.watchGroupAlert or L.watchWorld):format(name))
    watchAlert:Show()
    if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959) end
    C_Timer.After(6, function() watchAlert:Hide() end)
end

function ns.ShowPendingSummary()
    local id = ns.pendingSummary
    if not id or (InCombatLockdown and InCombatLockdown()) then return end
    local db = ns.GetDatabase()
    local run = db and db.runs[id]
    ns.pendingSummary = nil
    if not run then return end
    if not summaryPopup then
        summaryPopup = UI.Panel(UIParent, 520, 190)
        summaryPopup:SetPoint("CENTER", 0, 150)
        summaryPopup:SetFrameStrata("FULLSCREEN_DIALOG")
        summaryPopup.body = UI.Text(summaryPopup, 18, 18, 484, "", "GameFontNormal")
        UI.Button(summaryPopup, 16, 145, 160, L.reviewRun, function()
            local runID = summaryPopup.runID
            summaryPopup:Hide()
            ns.OpenSavedRun(runID)
        end)
        summaryPopup.resume = UI.Button(summaryPopup, 184, 145, 160, L.resumeRun, function()
            summaryPopup:Hide()
            ns.OnRecordingCommand(ns.StartRun)
        end)
        UI.Button(summaryPopup, 352, 145, 152, L.dismiss, function() summaryPopup:Hide() end)
    end
    summaryPopup.runID = id
    summaryPopup.resume:SetShown(db.autoRunPause and db.autoRunPause.runID == id or false)
    summaryPopup.body:SetText(L.runSummary .. "\n" .. ns.RunLabel(run) .. "\n" .. resultLabel(run.result))
    summaryPopup:Show()
end

local function setMinimapButtonPosition(angle)
    local radius = math.min(Minimap:GetWidth(), Minimap:GetHeight()) / 2 + 5
    local radians = math.rad(angle)
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(radians) * radius, math.sin(radians) * radius)
end

local function minimapAngleFromCursor(cursorX, cursorY)
    local scale = UIParent:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    local x, y = cursorX / scale - centerX, cursorY / scale - centerY
    if x == 0 and y == 0 then return end
    return math.deg(math.atan2(y, x))
end

local function moveMinimapButtonFromCursor(save)
    local angle = minimapAngleFromCursor(GetCursorPosition())
    if not angle then return false end
    if save and not ns.SetMinimapAngle(angle) then
        ns.Notify(ns.L.databaseUnavailable)
        return false
    end
    setMinimapButtonPosition(angle)
    return true
end

local function updateMinimapButtonDrag(self)
    if not self.pressX then return end
    local cursorX, cursorY = GetCursorPosition()
    local deltaX, deltaY = cursorX - self.pressX, cursorY - self.pressY
    if not self.dragging and deltaX * deltaX + deltaY * deltaY >= 64 then
        self.dragging = true
    end
    if self.dragging then moveMinimapButtonFromCursor(false) end
end

local function finishMinimapButtonDrag(self)
    if not self.pressX then return end
    updateMinimapButtonDrag(self)
    if self.dragging then
        if not moveMinimapButtonFromCursor(true) then
            setMinimapButtonPosition(ns.GetMinimapAngle())
        end
        self.moved = true
    end
    self.pressX, self.pressY, self.dragging = nil, nil, false
end

function ns.RefreshMinimapButton()
    if not Minimap then return end
    if not minimapButton then
        minimapButton = CreateFrame("Button", nil, Minimap)
        minimapButton:SetSize(36, 36)
        setMinimapButtonPosition(ns.GetMinimapAngle())
        minimapButton:EnableMouse(true)
        if minimapButton.SetNormalTexture then
            minimapButton:SetNormalTexture("Interface\\AddOns\\FellowshipOfForever\\Media\\FoFIcon.tga")
            minimapButton:SetPushedTexture("Interface\\AddOns\\FellowshipOfForever\\Media\\FoFIcon.tga")
            minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
        end
        minimapButton:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then
                self.pressX, self.pressY = GetCursorPosition()
                self.moved = false
            end
        end)
        minimapButton:SetScript("OnUpdate", function(self)
            if not self.pressX then return end
            if IsMouseButtonDown("LeftButton") then
                updateMinimapButtonDrag(self)
            else
                finishMinimapButtonDrag(self)
            end
        end)
        minimapButton:SetScript("OnMouseUp", function(self, button)
            if button == "LeftButton" then finishMinimapButtonDrag(self) end
        end)
        minimapButton:SetScript("OnClick", function(self)
            if self.moved then return end
            ns.ToggleOverview()
        end)
        minimapButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Fellowship of Forever", 1, 0.82, 0.35)
            GameTooltip:AddLine(ns.L.minimapHint, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        minimapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    minimapButton:SetShown(ns.IsEnabled("minimap"))
end

function ns.ShowDungeonPrompt(name)
    if not name then if prompt then prompt:Hide() end; return end
    if not prompt then
        prompt = UI.Panel(UIParent, 430, 135)
        prompt:SetPoint("CENTER", 0, 155)
        prompt:SetFrameStrata("DIALOG")
        prompt.label = UI.Text(prompt, 16, 16, 398, "", "GameFontNormal")
        UI.Button(prompt, 16, 88, 215, L.start, function() ns.OnRecordingCommand(ns.StartRun) end)
        UI.Button(prompt, 245, 88, 168, L.ignore, ns.IgnoreDungeon)
    end
    prompt.label:SetText(L.dungeonFound:format(name))
    prompt:Show()
end
