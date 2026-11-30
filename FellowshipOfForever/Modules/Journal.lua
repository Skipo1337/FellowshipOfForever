local _, ns = ...

local function positiveID(value)
    return ns.IsReadable(value) and type(value) == "number" and value > 0
end

local function findDungeon(name)
    local match
    for tier = 1, EJ_GetNumTiers() do
        EJ_SelectTier(tier)
        for index = 1, EJ_GetNumInstances(false) do
            local id, label = EJ_GetInstanceByIndex(index, false)
            if positiveID(id) and ns.IsReadable(label) and label == name then
                if match and match ~= id then return end
                match = id
            end
        end
    end
    return match
end

local function readBosses(id)
    local bosses = {}
    for index = 1, 100 do
        local label, _, journalID = EJ_GetEncounterInfoByIndex(index, id)
        if not ns.IsReadable(label) then return end
        if label == nil or label == "" then return next(bosses) and bosses or nil end
        if not positiveID(journalID) then return end
        -- Journal encounter IDs and the IDs in ENCOUNTER_END are different.
        local _, _, _, _, _, _, encounterID = EJ_GetEncounterInfo(journalID)
        if not positiveID(encounterID) or bosses[encounterID] then return end
        bosses[encounterID] = true
    end
end

function ns.GetJournalBosses(state)
    if not InCombatLockdown or InCombatLockdown() or not positiveID(state.difficulty) then return end
    if not EJ_GetNumInstances and C_AddOns and C_AddOns.LoadAddOn then
        local loaded = C_AddOns.LoadAddOn("Blizzard_EncounterJournal")
        if not loaded then return end
    end
    if not EJ_GetNumInstances or not EJ_GetInstanceByIndex or not EJ_GetNumTiers
        or not EJ_GetCurrentTier or not EJ_SelectTier or not EJ_GetEncounterInfoByIndex
        or not EJ_GetEncounterInfo or not EJ_GetDifficulty or not EJ_SetDifficulty then return end
    local tier, difficulty = EJ_GetCurrentTier(), EJ_GetDifficulty()
    if not positiveID(tier) or not positiveID(difficulty) then return end

    local ok, bosses = pcall(function()
        EJ_SetDifficulty(state.difficulty)
        local current = EJ_GetDifficulty()
        if not positiveID(current) or current ~= state.difficulty then return end
        local id = findDungeon(state.instanceName)
        if id then return readBosses(id) end
    end)
    EJ_SelectTier(tier)
    EJ_SetDifficulty(difficulty)
    if ok then return bosses end
    ns.Notify(ns.L.journalError)
end
