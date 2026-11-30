local _, ns = ...

local last

local function overlaps(first, second)
    for guid in pairs(first or {}) do
        if second[guid] then
            return true
        end
    end
    return false
end

local function matchesRun(run, state)
    return run.owner == state.owner and state.owner ~= nil
        and run.instanceID == state.instanceID and run.difficulty == state.difficulty
end

local function saveRun(db, result, source)
    local run = db.activeRun
    if not run then return end
    run.result, run.resultSource = result, source
    run.endedAt = run.lastInsideAt
    run.roster, run.awaySince = nil, nil
    db.runs[run.id], db.activeRun = run, nil
    ns.pendingSummary = run.id
end

local function saveGroup(db)
    local group = db.activeGroupSession
    if not group then return end
    group.roster = nil
    db.groupSessions[#db.groupSessions + 1] = group
    db.activeGroupSession = nil
end

local function touchPlayer(db, guid, unit, now)
    local player = db.players[guid]
    if not player then
        player = { firstSeen = now }
        db.players[guid] = player
    end
    player.name = unit.name or player.name
    player.class = unit.class or player.class
    player.faction = unit.faction or player.faction
    player.level = unit.level or player.level
    player.lastSeen = now
    if unit.role and not player.roleManual then player.role = unit.role end
end

function ns.RememberUnit(unit)
    local db = ns.GetDatabase()
    if not db or not ns.ReadUnitPlayer then return false, nil end
    local guid, player = ns.ReadUnitPlayer(unit)
    if not guid or ns.IsOwnPlayerGUID(guid) then return false, nil end
    touchPlayer(db, guid, player, GetServerTime())
    return true, guid
end

function ns.RememberGroup()
    local db = ns.GetDatabase()
    local state = ns.ReadGameState and ns.ReadGameState()
    if not db or not state then return 0 end
    local count = 0
    for guid, player in pairs(state.members) do
        local existing = db.players[guid]
        touchPlayer(db, guid, player, state.now)
        db.players[guid].firstGroupedAt = db.players[guid].firstGroupedAt or state.now
        if not existing then count = count + 1 end
    end
    return count
end

local function remember(db, record, state)
    record.roster = {}
    for guid, unit in pairs(state.members) do
        touchPlayer(db, guid, unit, state.now)
        db.players[guid].firstGroupedAt = db.players[guid].firstGroupedAt or state.now
        local member = record.members[guid] or { seconds = 0, openWorldSeconds = 0 }
        member.name, member.class, member.level = unit.name, unit.class, unit.level
        member.faction = unit.faction or member.faction
        member.role = unit.role or member.role
        record.members[guid], record.roster[guid] = member, true
    end
end

local function addTime(record, from, untilTime, openWorld)
    local duration = math.max(0, untilTime - from)
    for guid in pairs(record.roster or {}) do
        local member = record.members[guid]
        member.seconds = member.seconds + duration
        if openWorld then
            member.openWorldSeconds = member.openWorldSeconds + duration
        end
    end
end

local function observeDeaths(record, previous, current)
    local seconds = current.now - previous.now
    if seconds < 0 or seconds > 6 or previous.instanceID ~= current.instanceID
        or previous.openWorld ~= current.openWorld then return end
    for guid in pairs(record.roster or {}) do
        local before, after = previous.members[guid], current.members[guid]
        if before and after and before.dead ~= nil and after.dead ~= nil then
            local member = record.members[guid]
            member.deathSeconds = (member.deathSeconds or 0) + seconds
            member.deaths = (member.deaths or 0) + (not before.dead and after.dead and 1 or 0)
        end
    end
end

local function beginGroup(db, state)
    local group = { owner = state.owner, startedAt = state.now, endedAt = state.now, members = {} }
    db.activeGroupSession = group
    remember(db, group, state)
end

function ns.UpdateRecordings(state)
    local db = ns.GetDatabase()
    if not db then return end
    if state.incomplete or not state.owner then
        last = nil
        return
    end
    -- Do not credit time across a suspended or unavailable client.
    if last and state.now - last.now > 20 then last = nil end
    local group, run = db.activeGroupSession, db.activeRun
    if group then
        if last and last.owner == group.owner and state.owner == group.owner then
            addTime(group, last.now, state.now, last.openWorld)
            observeDeaths(group, last, state)
            group.endedAt = state.now
        end
        if group.owner ~= state.owner or not overlaps(group.roster, state.members) then
            saveGroup(db)
            ns.Notify(ns.L.groupStopped)
        else
            remember(db, group, state)
            group.endedAt = state.now
        end
    end

    if run then
        if last and matchesRun(run, last) and state.owner == run.owner and not run.awaySince then
            addTime(run, last.now, state.now, false)
            if matchesRun(run, state) then observeDeaths(run, last, state) end
            run.lastInsideAt = state.now
        end
        if (run.completedAt and not matchesRun(run, state) and not state.ghost)
            or run.owner ~= state.owner or not overlaps(run.roster, state.members)
            or (state.instanceID and not matchesRun(run, state))
            or (run.awaySince and state.now - run.awaySince >= 900 and not state.ghost) then
            saveRun(db, run.completedAt and "success" or "abandoned", "auto")
        elseif matchesRun(run, state) then
            run.awaySince, run.lastInsideAt = nil, state.now
            remember(db, run, state)
        elseif state.ghost then
            run.awaySince = state.now
        else
            run.awaySince = run.awaySince or state.now
        end
    end
    last = state
end

function ns.TryAutoGroup(state)
    local db = ns.GetDatabase()
    if not db or state.incomplete or not state.owner then return end
    local pause = db.autoGroupPause
    if pause and pause.owner == state.owner and not overlaps(pause.members, state.members) then
        db.autoGroupPause, pause = nil, nil
    end
    if ns.IsEnabled("autogroup") and state.instanceID and not db.activeGroupSession and next(state.members)
        and not (pause and pause.owner == state.owner) then
        beginGroup(db, state)
        return true
    end
end

function ns.StartGroup(state)
    local db = ns.GetDatabase()
    if not db then return false, ns.L.databaseUnavailable end
    ns.UpdateRecordings(state)
    if db.activeGroupSession then return false, ns.L.groupAlready end
    if not state.owner or not next(state.members) then return false, ns.L.needGroup end
    db.autoGroupPause = nil
    beginGroup(db, state)
    return true, ns.L.groupStarted
end

function ns.StopGroup(state)
    local db = ns.GetDatabase()
    if not db then return false, ns.L.databaseUnavailable end
    local wasActive = db.activeGroupSession
    ns.UpdateRecordings(state)
    if not wasActive then return false, ns.L.noGroup end
    local members = {}
    for guid in pairs(state.members) do members[guid] = true end
    db.autoGroupPause = { owner = state.owner, members = members }
    saveGroup(db)
    return true, ns.L.groupStopped
end

function ns.StartRun(state)
    local db = ns.GetDatabase()
    if not db then return false, ns.L.databaseUnavailable end
    ns.UpdateRecordings(state)
    if db.activeRun then return false, ns.L.runAlready end
    if not state.instanceID then return false, ns.L.needDungeon end
    if not state.owner or not next(state.members) then return false, ns.L.needGroup end

    local key = state.instanceID .. ":" .. (state.difficulty or "?")
    local pause = db.autoRunPause
    local pausedRun = pause and pause.owner == state.owner and pause.key == key
        and db.runs[pause.runID] or nil
    if pausedRun and matchesRun(pausedRun, state) and overlaps(pausedRun.members, state.members) then
        db.runs[pausedRun.id] = nil
        pausedRun.result, pausedRun.resultSource, pausedRun.endedAt = nil, nil, nil
        pausedRun.roster, pausedRun.awaySince = nil, nil
        pausedRun.lastInsideAt = state.now
        db.activeRun, db.autoRunPause = pausedRun, nil
        remember(db, pausedRun, state)
        return true, ns.L.runResumed
    end

    local run = {
        id = db.nextRunID, owner = state.owner, instanceID = state.instanceID,
        difficulty = state.difficulty, instanceName = state.instanceName,
        startedAt = state.now, lastInsideAt = state.now, members = {},
    }
    if ns.GetJournalBosses then run.journalBosses = ns.GetJournalBosses(state) end
    local final = ns.GetFinalBoss(state)
    if final and run.journalBosses and run.journalBosses[final] then run.finalBoss = final end
    db.autoRunPause = nil
    db.nextRunID, db.activeRun = run.id + 1, run
    remember(db, run, state)
    return true, run.finalBoss and ns.L.finalTracking:format(run.finalBoss)
        or run.journalBosses and ns.L.journalTracking or ns.L.runStarted
end

function ns.ChangeFinalBoss(state, clear)
    if clear then
        local ok = ns.SetFinalBoss(state, nil)
        return ok, ok and ns.L.finalCleared or ns.L.needDungeon
    end
    local db = ns.GetDatabase()
    local run = db and db.activeRun
    local id = run and matchesRun(run, state) and run.lastBoss
    if not id or not ns.SetFinalBoss(state, id) then return false, ns.L.finalMissing end
    return true, ns.L.finalSaved:format(id)
end

function ns.RecordBoss(state, encounterID)
    local db = ns.GetDatabase()
    local run = db and db.activeRun
    if not run or not matchesRun(run, state) or not overlaps(run.roster, state.members) or not run.journalBosses
        or not run.journalBosses[encounterID] then return end
    run.bossesKilled = run.bossesKilled or {}
    if run.bossesKilled[encounterID] then return end
    run.bossesKilled[encounterID] = true
    run.lastBoss = encounterID
    if run.completedAt then return end
    if run.finalBoss then
        if encounterID ~= run.finalBoss then return end
    else
        for id in pairs(run.journalBosses) do
            if not run.bossesKilled[id] then return end
        end
    end
    run.completedAt = state.now
    return true
end

function ns.StopRun(state, result)
    local db = ns.GetDatabase()
    if not db then return false, ns.L.databaseUnavailable end
    local active = db.activeRun
    ns.UpdateRecordings(state)
    if not active then return false, ns.L.noRun end
    if db.activeRun then
        saveRun(db, result or (active.completedAt and "success" or "unknown"),
            result and "manual" or active.completedAt and "auto" or "manual")
    elseif result then
        ns.SetRunResult(active, result)
    end
    return true, ns.L.runStopped
end
