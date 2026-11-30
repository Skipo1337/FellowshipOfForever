local _, ns = ...

local baseline, fight
local metrics = {
    damage = "DamageDone", healing = "HealingDone",
    taken = "DamageTaken", interrupts = "Interrupts",
}

local function number(value)
    if ns.IsReadable(value) and type(value) == "number"
        and value >= 0 and value < math.huge then
        return value
    end
end

local function readableTable(value)
    return ns.IsReadable(value) and type(value) == "table"
        and (not canaccesstable or canaccesstable(value))
end

local function meterOutsideCombat()
    local api = C_DamageMeter
    if not api or not api.IsDamageMeterAvailable or not InCombatLockdown
        or InCombatLockdown() or not UnitAffectingCombat then return end
    local fighting = UnitAffectingCombat("player")
    if not ns.IsReadable(fighting) or fighting ~= false then return end
    local available = api.IsDamageMeterAvailable()
    if ns.IsReadable(available) and available == true then return api end
end

local function readSource(api, scope, kind, guid)
    if kind == nil then return end
    local data = api.GetCombatSessionFromType(scope, kind)
    if not readableTable(data) then return end
    local sources = data.combatSources
    if not readableTable(sources) then return end
    for _, source in ipairs(sources) do
        if readableTable(source) then
            local sourceGUID = source.sourceGUID
            if ns.IsReadable(sourceGUID) and sourceGUID == guid then
                return number(source.totalAmount), number(source.amountPerSecond)
            end
        end
    end
end

function ns.ReadLastFight(guid)
    local api = meterOutsideCombat()
    local scopes = Enum and Enum.DamageMeterSessionType
    local kinds = Enum and Enum.DamageMeterType
    if not guid or not api or not api.GetCombatSessionFromType
        or not scopes or scopes.Expired == nil or not kinds then return end
    local damage, dps = readSource(api, scopes.Expired, kinds.DamageDone, guid)
    local healing, hps = readSource(api, scopes.Expired, kinds.HealingDone, guid)
    local taken = readSource(api, scopes.Expired, kinds.DamageTaken, guid)
    local interrupts = readSource(api, scopes.Expired, kinds.Interrupts, guid)
    if damage or dps or healing or hps or taken or interrupts then
        return { damage = damage, dps = dps, healing = healing, hps = hps,
            taken = taken, interrupts = interrupts }
    end
end

local function currentRun(state)
    local db = ns.GetDatabase()
    local run = db and db.activeRun
    if run and not state.incomplete and state.instanceID and not run.awaySince
        and state.owner == run.owner and state.instanceID == run.instanceID
        and state.difficulty == run.difficulty then
        return run
    end
end

local function sameRoster(a, b)
    for guid in pairs(a) do if not b[guid] then return false end end
    for guid in pairs(b) do if not a[guid] then return false end end
    return true
end

local function readSessions(api)
    if not api.GetAvailableCombatSessions or not api.GetCombatSessionFromID then return end
    local sessions = api.GetAvailableCombatSessions()
    if not readableTable(sessions) then return end
    local ids = {}
    for _, session in ipairs(sessions) do
        if not readableTable(session) then return end
        local id = number(session.sessionID)
        if not id or id == 0 then return end
        ids[id] = number(session.durationSeconds) or false
    end
    return ids
end

local function collect(api, id, duration, roster)
    local kinds = Enum and Enum.DamageMeterType
    local members = {}
    if not kinds then return members end
    for key, name in pairs(metrics) do
        local kind = kinds[name]
        if kind ~= nil then
            local data = api.GetCombatSessionFromID(id, kind)
            local sources = readableTable(data) and data.combatSources
            if readableTable(sources) then
                local values, seen = {}, {}
                for _, source in ipairs(sources) do
                    if readableTable(source) then
                        local guid = source.sourceGUID
                        if ns.IsReadable(guid) and type(guid) == "string" and roster[guid] then
                            if seen[guid] then
                                values[guid] = nil
                            else
                                values[guid] = number(source.totalAmount)
                            end
                            seen[guid] = true
                        end
                    end
                end
                for guid, amount in pairs(values) do
                    members[guid] = members[guid] or {}
                    members[guid][key] = { amount = amount, seconds = duration }
                end
            end
        end
    end
    return members
end

function ns.ResetRunMeter()
    baseline, fight = nil, nil
end

function ns.BeginRunFight(state)
    local run = currentRun(state)
    fight = nil
    if run and baseline and baseline.run == run and state.now >= baseline.now and state.now - baseline.now <= 6
        and sameRoster(baseline.roster, state.members) then
        fight = { run = run, before = baseline.ids, roster = state.members, start = state.now, updates = {} }
    end
    baseline = nil
end

function ns.RecordRunMeterUpdate(id)
    -- The overall meter also emits updates, without a usable segment ID.
    id = number(id)
    if fight and id and id > 0 and not fight.before[id] then fight.updates[id] = true end
end

function ns.EndRunFight(state)
    if fight and not fight.finish and currentRun(state) == fight.run
        and sameRoster(fight.roster, state.members) then
        fight.finish = state.now
    else
        ns.ResetRunMeter()
    end
end

function ns.RefreshRunMeter(state)
    local run = currentRun(state)
    if not run then ns.ResetRunMeter(); return end
    if fight and (fight.run ~= run or not sameRoster(fight.roster, state.members)) then
        ns.ResetRunMeter()
    end
    if fight and not fight.finish then return end
    local api = meterOutsideCombat()
    if not api then return end
    local ids = readSessions(api)
    if not ids then ns.ResetRunMeter(); return end
    if fight then
        local elapsed = state.now - fight.finish
        if elapsed < 2 then return end
        local id, duration
        for candidate, seconds in pairs(ids) do
            if not fight.before[candidate] then
                if id then ns.ResetRunMeter(); return end
                id, duration = candidate, seconds
            end
        end
        -- Only associate a new, observed segment matching this combat window.
        local members
        if id and duration and duration > 0 and fight.updates[id]
            and math.abs(duration - (fight.finish - fight.start)) <= 2 then
            members = collect(api, id, duration, fight.roster)
        end
        if members and next(members) then
            ns.SaveRunCombat(run, members)
        elseif elapsed < 10 then
            return
        end
        fight = nil
    end
    baseline = { run = run, roster = state.members, ids = ids, now = state.now }
end
