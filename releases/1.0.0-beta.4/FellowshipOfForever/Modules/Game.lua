local _, ns = ...

local ignored
local lastWatchAlert, knownGroup = {}, {}

function ns.IsReadable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function safe(value, kind)
    if ns.IsReadable(value) and type(value) == kind then return value end
end

function ns.ReadPlayerGUID(unit)
    local guid = safe(UnitGUID(unit), "string")
    if guid and guid:match("^Player%-") then return guid end
end

function ns.IsOwnPlayerGUID(guid)
    return guid ~= nil and guid == ns.ReadPlayerGUID("player")
end

function ns.ReadUnitPlayer(unit)
    local guid = ns.ReadPlayerGUID(unit)
    local name = UnitName(unit)
    name = safe(name, "string")
    local displayName = GetUnitName and safe(GetUnitName(unit), "string")
    if UnitFullName then
        -- Forever returns the surname as UnitFullName's second value.
        local fullName, surname = UnitFullName(unit)
        if safe(fullName, "string") then
            name = fullName
            surname = safe(surname, "string")
            if surname and surname ~= "" and name:sub(-#surname) ~= surname then
                name = name .. " " .. surname
            end
        end
    end
    if displayName and displayName:find(" ", 1, true)
        and (not name or not name:find(" ", 1, true)) then
        name = displayName
    end
    if not guid or not name or name == UNKNOWNOBJECT then return end
    local _, class = UnitClass(unit)
    local faction = UnitFactionGroup and safe(UnitFactionGroup(unit), "string")
    if faction ~= "Alliance" and faction ~= "Horde" then faction = nil end
    local level = safe(UnitLevel(unit), "number")
    local role = safe(UnitGroupRolesAssigned(unit), "string")
    local dead
    if UnitIsConnected and UnitIsVisible and safe(UnitIsConnected(unit), "boolean")
        and safe(UnitIsVisible(unit), "boolean") then
        dead = safe(UnitIsDeadOrGhost(unit), "boolean")
    end
    return guid, {
        name = name, class = safe(class, "string"), faction = faction,
        level = level and level > 0 and level or nil,
        role = role ~= "NONE" and role or nil, dead = dead,
    }
end

function ns.CheckWatchedUnit(unit, source)
    local guid, player = ns.ReadUnitPlayer(unit)
    if not guid or not player or not ns.IsWatchedPlayer(guid, "encounter") then return false end
    local now = GetServerTime()
    local previous = lastWatchAlert[guid]
    if previous and now - previous < 60 then return false end
    lastWatchAlert[guid] = now
    local show = ns.ShowPlayerAlert
    if show then show(player.name, source) else ns.Notify(ns.L.watchAlert:format(player.name)) end
    return true
end

function ns.CheckGroupAlerts(state)
    local current = {}
    for guid, player in pairs(state and state.members or {}) do
        current[guid] = true
        if not knownGroup[guid] and ns.IsWatchedPlayer(guid, "group") then
            local show = ns.ShowPlayerAlert
            if show then show(player.name, "group") else ns.Notify(ns.L.watchAlert:format(player.name)) end
        end
    end
    knownGroup = current
end

function ns.ReadGameState()
    local name, instanceType, difficulty, _, _, _, _, instanceID = GetInstanceInfo()
    instanceType = safe(instanceType, "string")
    local state = {
        now = GetServerTime(), owner = ns.ReadPlayerGUID("player"),
        members = {}, openWorld = instanceType == "none",
        ghost = safe(UnitIsDeadOrGhost("player"), "boolean"),
    }
    local isInstance = instanceType == "party" or instanceType == "raid"
    if isInstance then
        state.instanceID = safe(instanceID, "number")
        state.instanceName = safe(name, "string") or ns.L.unknown
        state.difficulty = safe(difficulty, "number")
    end
    if not instanceType or (isInstance and not state.instanceID) then
        state.incomplete = true
    end
    local raid = safe(IsInRaid(), "boolean")
    local count = safe(raid and GetNumGroupMembers() or GetNumSubgroupMembers(), "number")
    if not count then state.incomplete = true end
    for i = 1, count or 0 do
        local guid, member = ns.ReadUnitPlayer((raid and "raid" or "party") .. i)
        if not guid then
            state.incomplete = true
        elseif guid ~= state.owner then
            state.members[guid] = member
        end
    end
    return state
end

local function instanceKey(state)
    if state.instanceID then return state.instanceID .. ":" .. (state.difficulty or "?") end
end

function ns.TryAutoRun(state)
    local db = ns.GetDatabase()
    if not db or db.activeRun or state.incomplete or not state.owner
        or not state.instanceID or not next(state.members) then return false end
    local key = instanceKey(state)
    local pause = db.autoRunPause
    if ignored == key or (pause and pause.owner == state.owner and pause.key == key) then return false end
    local ok, message = ns.StartRun(state)
    if ok then
        ns.Notify(message)
        ns.RefreshRunMeter(state)
    end
    return ok
end

local function prompt(state)
    local db = ns.GetDatabase()
    local key = instanceKey(state)
    if ignored and ignored ~= key then ignored = nil end
    if db and db.autoRunPause and (db.autoRunPause.key ~= key
        or db.autoRunPause.owner ~= state.owner) then
        db.autoRunPause = nil
    end
    ns.ShowDungeonPrompt(nil)
end

function ns.IgnoreDungeon()
    local state = ns.ReadGameState()
    local key = instanceKey(state)
    if key and state.owner then
        ignored = key
        local db = ns.GetDatabase()
        if db then
            db.autoRunPause = { owner = state.owner, key = key, runID = ns.pendingSummary }
        end
    end
    ns.ShowDungeonPrompt(nil)
end

local function refresh()
    local state = ns.ReadGameState()
    if not state.incomplete and not state.instanceID then ignored = nil end
    ns.RefreshRunMeter(state)
    ns.UpdateRecordings(state)
    ns.CheckGroupAlerts(state)
    ns.TryAutoRun(state)
    if ns.TryAutoGroup(state) then ns.Notify(ns.L.groupStarted) end
    prompt(state)
    ns.RefreshRecordingView()
    ns.ShowPendingSummary()
end

function ns.OnRecordingCommand(action, result)
    local state = ns.ReadGameState()
    if state.incomplete or not state.owner then ns.Notify(ns.L.incomplete); return end
    if action == ns.StopRun then ns.RefreshRunMeter(state) end
    local ok, message = action(state, result)
    if ok and action == ns.StopRun then ns.IgnoreDungeon() end
    if action == ns.StartRun or action == ns.StopRun then ns.RefreshRunMeter(state) end
    ns.Notify(message)
    prompt(state)
    ns.RefreshOverview()
    ns.ShowPendingSummary()
end

function ns.StartGameEvents()
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_ALIVE")
    events:RegisterEvent("PLAYER_UNGHOST")
    events:RegisterEvent("PLAYER_LOGOUT")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
    events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    events:RegisterEvent("ENCOUNTER_END")
    events:RegisterEvent("UNIT_FLAGS")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    if C_DamageMeter and C_DamageMeter.GetCombatSessionFromID then
        events:RegisterEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED")
        events:RegisterEvent("DAMAGE_METER_RESET")
    end
    events:SetScript("OnEvent", function(_, event, encounterID, sessionID, difficulty, _, success)
        if event == "PLAYER_LOGOUT" then
            local state = ns.ReadGameState()
            ns.RefreshRunMeter(state)
            ns.UpdateRecordings(state)
        elseif event == "PLAYER_TARGET_CHANGED" then
            local state = ns.ReadGameState()
            if state.openWorld then ns.CheckWatchedUnit("target", "world") end
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            local state = ns.ReadGameState()
            if state.openWorld then ns.CheckWatchedUnit("mouseover", "world") end
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            local state = ns.ReadGameState()
            if state.openWorld then ns.CheckWatchedUnit(encounterID, "world") end
        elseif event == "PLAYER_REGEN_DISABLED" then
            ns.BeginRunFight(ns.ReadGameState())
        elseif event == "PLAYER_REGEN_ENABLED" then
            ns.EndRunFight(ns.ReadGameState())
            C_Timer.After(2, refresh)
        elseif event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
            ns.RecordRunMeterUpdate(sessionID)
        elseif event == "DAMAGE_METER_RESET" then
            ns.ResetRunMeter()
            ns.RefreshRunMeter(ns.ReadGameState())
        elseif event == "PLAYER_ENTERING_WORLD" then
            ns.ResetRunMeter()
            refresh()
        elseif event == "ENCOUNTER_END" then
            if not ns.IsReadable(encounterID) or type(encounterID) ~= "number"
                or not ns.IsReadable(difficulty) or not ns.IsReadable(success) or success ~= 1 then return end
            local state = ns.ReadGameState()
            if state.difficulty == difficulty and ns.RecordBoss(state, encounterID) then
                local run = ns.GetDatabase().activeRun
                ns.Notify(run.finalBoss and ns.L.finalCompleted or ns.L.journalCompleted)
                ns.RefreshRecordingView()
            end
        elseif event == "UNIT_FLAGS" then
            if ns.IsReadable(encounterID) and type(encounterID) == "string"
                and (encounterID:match("^party%d+$") or encounterID:match("^raid%d+$")) then refresh() end
        else
            refresh()
        end
    end)
    C_Timer.NewTicker(5, refresh)
end
