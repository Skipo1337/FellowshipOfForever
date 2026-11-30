local _, ns = ...

local schemaVersion = 1
local database

function ns.InitializeDatabase()
    local saved = FellowshipOfForeverDB
    if saved == nil then
        saved = {
            global = {
                schemaVersion = schemaVersion,
                players = {},
                runs = {},
                groupSessions = {},
                nextRunID = 1,
            },
        }
        FellowshipOfForeverDB = saved
    end

    if type(saved) ~= "table" or type(saved.global) ~= "table" then
        return false, ns.L.invalidDatabase
    end

    local data = saved.global
    if data.schemaVersion ~= schemaVersion then
        return false, ns.L.unsupportedSchema
    end
    if type(data.players) ~= "table" or type(data.runs) ~= "table"
        or type(data.groupSessions) ~= "table"
        or type(data.nextRunID) ~= "number" or data.nextRunID < 1
        or data.nextRunID % 1 ~= 0 then
        return false, ns.L.invalidDatabase
    end

    database = data
    return true
end

function ns.GetDatabase()
    return database
end

function ns.IsEnabled(key)
    if key == "autogroup" then
        return database and database.options and database.options[key] == true or false
    end
    return not database or not database.options or database.options[key] ~= false
end

function ns.GetMinimapAngle()
    local options = database and database.options
    local angle = type(options) == "table" and options.minimapAngle
    if type(angle) ~= "number" or angle ~= angle or angle == math.huge or angle == -math.huge then
        return 45
    end
    return angle % 360
end

function ns.SetMinimapAngle(angle)
    if not database or type(angle) ~= "number" or angle ~= angle
        or angle == math.huge or angle == -math.huge then
        return false
    end
    database.options = type(database.options) == "table" and database.options or {}
    database.options.minimapAngle = angle % 360
    return true
end

local function dungeonKey(state)
    if state.instanceID and state.difficulty then
        return state.instanceID .. ":" .. state.difficulty
    end
end

function ns.GetFinalBoss(state)
    local key = dungeonKey(state)
    return key and database and database.finalBosses and database.finalBosses[key]
end

function ns.SetFinalBoss(state, id)
    local key = dungeonKey(state)
    if not key or not database then return false end
    database.finalBosses = database.finalBosses or {}
    database.finalBosses[key] = id
    return true
end

function ns.SetOption(key, enabled)
    if not database then return false end
    database.options = database.options or {}
    database.options[key] = enabled
    return true
end

function ns.SavePlayerFilter(query, roleIndex, minRuns, minSuccess, name, minHours, extra)
    if not database then return end
    local filter = { query = query, roleIndex = roleIndex,
        minRuns = minRuns, minSuccess = minSuccess, minHours = minHours, extra = extra }
    if name and name ~= "" then
        database.namedFilters = database.namedFilters or {}
        database.namedFilters[name] = filter
    else
        database.playerFilter = filter
    end
end

function ns.ListPlayerFilters()
    local names = {}
    for name in pairs(database and database.namedFilters or {}) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function ns.DeletePlayerFilter(name)
    if not database then return false end
    if not name or name == "" then
        if not database.playerFilter then return false end
        database.playerFilter = nil
        return true
    end
    if not database.namedFilters or not database.namedFilters[name] then return false end
    database.namedFilters[name] = nil
    return true
end

function ns.DeleteRun(id)
    if not database or not database.runs[id] then return false, ns.L.noEntries end
    database.runs[id] = nil
    return true, ns.L.deleted
end

function ns.DeletePlayer(guid)
    if not database or not database.players[guid] then return false, ns.L.noEntries end
    if (database.activeRun and database.activeRun.members[guid])
        or (database.activeGroupSession and database.activeGroupSession.members[guid]) then
        return false, ns.L.deleteActive
    end
    for _, run in pairs(database.runs) do run.members[guid] = nil end
    for _, session in pairs(database.groupSessions) do session.members[guid] = nil end
    database.players[guid] = nil
    return true, ns.L.deleted
end

function ns.GetPlayerFilter(name)
    if not database then return end
    if name and name ~= "" then
        return database.namedFilters and database.namedFilters[name]
    end
    return database.playerFilter
end

function ns.SaveNote(guid, text)
    if not database or not database.players[guid] then
        return false
    end
    database.players[guid].note = text
    return true
end

function ns.SetPlayerRole(guid, role)
    local player = database and database.players[guid]
    if not player then return false end
    player.role = role
    player.roleManual = true
    return true
end

function ns.SetRunResult(run, result)
    run.result = result
    run.resultSource = "manual"
end

function ns.SaveRunCombat(run, members)
    if not database or database.activeRun ~= run then return end
    run.combatSegments = (run.combatSegments or 0) + 1
    for guid, metrics in pairs(members) do
        local member = run.members[guid]
        if member then
            member.combat = member.combat or {}
            for key, segment in pairs(metrics) do
                local total = member.combat[key] or { amount = 0, seconds = 0 }
                total.amount = total.amount + segment.amount
                total.seconds = total.seconds + segment.seconds
                member.combat[key] = total
            end
        end
    end
end

ns.tagKeys = { "goodTank", "knowsTactics", "sometimesAFK" }

local function migrateWatch(player, key)
    if player[key] == nil and player.watched ~= nil then player[key] = player.watched == true end
end

function ns.IsWatchedPlayer(guid, kind)
    local player = database and database.players[guid]
    if not player then return false end
    local key = kind == "group" and "watchGroup" or "watchEncounter"
    migrateWatch(player, key)
    return player[key] == true
end

function ns.ToggleWatch(guid, kind)
    local player = database and database.players[guid]
    if not player or (ns.IsOwnPlayerGUID and ns.IsOwnPlayerGUID(guid)) then return false end
    local key = kind == "group" and "watchGroup" or "watchEncounter"
    migrateWatch(player, key)
    player[key] = not player[key]
    return player[key]
end

function ns.ToggleTag(guid, key)
    local player = database and database.players[guid]
    if not player then return end
    player.tags = player.tags or {}
    player.tags[key] = not player.tags[key]
end

function ns.SetMemberRole(runID, playerName, role)
    local run = database and database.runs[runID]
    if not run then return false end
    local match
    for _, member in pairs(run.members) do
        if member.name:lower() == playerName:lower() then
            if match then return false end
            match = member
        end
    end
    if not match then return false end
    match.role = role
    return true
end

local function countEntries(entries)
    local count = 0
    for _ in pairs(entries) do
        count = count + 1
    end
    return count
end

function ns.GetOverviewCounts()
    if database then
        return countEntries(database.players), countEntries(database.runs), countEntries(database.groupSessions)
    end
end

local function newestFirst(a, b)
    if a.startedAt == b.startedAt then return a.id > b.id end
    return a.startedAt > b.startedAt
end

function ns.GetRuns(guid)
    local runs = {}
    if database then
        for _, run in pairs(database.runs) do
            if not guid or run.members[guid] then runs[#runs + 1] = run end
        end
    end
    table.sort(runs, newestFirst)
    return runs
end

function ns.GetGroupTime(guid)
    local total, openWorld = 0, 0
    if not database then return total, openWorld end
    local function add(session)
        local member = session.members[guid]
        if member then
            total = total + member.seconds
            openWorld = openWorld + member.openWorldSeconds
        end
    end
    for _, session in pairs(database.groupSessions) do add(session) end
    if database.activeGroupSession then add(database.activeGroupSession) end
    return total, openWorld
end

function ns.FormatDuration(seconds)
    seconds = math.max(0, seconds)
    return ns.L.duration:format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

function ns.RunLabel(run)
    return date(ns.L.dateFormat, run.startedAt) .. "  " .. run.instanceName
end
