local addon = "FellowshipOfForever"
local root = (arg and arg[1] or addon) .. "\\"
local files = {
    "Locales.lua", "Core\\Database.lua", "Modules\\Recorder.lua", "Modules\\Game.lua",
    "Core\\Statistics.lua", "UI\\MainFrame.lua", "UI\\PlayerCard.lua", "Core\\Init.lua",
}
local withCompletion = arg and arg[2] == "completion"
local withCombat = withCompletion or (arg and arg[2] == "combat")
local withPresets = withCombat or (arg and arg[2] == "presets")
local withObservations = withPresets or (arg and arg[2] == "observations")
local withJournal = withObservations or (arg and (arg[2] == "journal" or arg[2] == "settings"))
local release3 = withJournal or (arg and arg[2] == "full")
if release3 then table.insert(files, 6, "Modules\\Meter.lua") end
if withJournal then table.insert(files, 4, "Modules\\Journal.lua") end
if withCompletion then
    table.insert(files, 7, "Core\\DataTools.lua")
    table.insert(files, 9, "UI\\Widgets.lua")
end

local ns, env
local function boot(saved)
    ns = {}
    env = setmetatable({
        FellowshipOfForeverDB = saved,
        GetLocale = function() return "deDE" end,
        date = os.date,
        CreateFrame = function()
            return { RegisterEvent = function() end, SetScript = function() end }
        end,
    }, { __index = _G })
    for _, name in ipairs(files) do
        if name ~= "Core\\Statistics.lua" or release3 or (arg and arg[2] == "statistics") then
            setfenv(assert(loadfile(root .. name)), env)(addon, ns)
        end
    end
    assert(ns.InitializeDatabase())
    return ns.GetDatabase()
end

local a = { name = "Anna", class = "PRIEST", level = 30, role = "HEALER" }
local b = { name = "Bert", class = "WARRIOR", level = 31, role = "TANK" }
local function state(now, members, instance, ghost)
    return {
        now = now, owner = "Player-me", members = members, openWorld = not instance,
        instanceID = instance, instanceName = instance and "Die Todesminen",
        difficulty = instance and 1, ghost = ghost,
    }
end

local db = boot()
assert(not ns.StartRun(state(100, { a = a })))
ns.UpdateRecordings(state(100, { a = a }, 36))
assert(next(db.players) == nil and db.activeRun == nil)
assert(ns.StartGroup(state(100, { a = a })))
ns.UpdateRecordings(state(110, { a = a, b = b }))
assert(ns.StartRun(state(120, { a = a, b = b }, 36)))
assert(ns.StopRun(state(130, { a = a }, 36), "success"))
assert(db.runs[1].members.b.seconds == 10 and db.runs[1].members.b.role == "TANK")
ns.UpdateRecordings(state(135, { a = a }))
assert(ns.StopGroup(state(140, { a = a })))
local anna, annaWorld = ns.GetGroupTime("a")
local bert, bertWorld = ns.GetGroupTime("b")
assert(anna == 40 and annaWorld == 25)
assert(bert == 20 and bertWorld == 10)
assert(#ns.GetRuns("a") == 1 and ns.SaveNote("a", "Great healer"))
ns.SetRunResult(db.runs[1], "unknown")
assert(db.runs[1].result == "unknown")

assert(ns.StartGroup(state(200, { a = a })))
assert(ns.StartRun(state(200, { a = a }, 36)))
ns.UpdateRecordings(state(210, { a = a }, 36))
db = boot(env.FellowshipOfForeverDB)
ns.UpdateRecordings(state(300, { a = a }, 36))
assert(db.activeRun and db.activeGroupSession)
assert(db.activeRun.members.a.seconds == 10)
assert(ns.GetGroupTime("a") == 50)
ns.UpdateRecordings(state(305, { a = a }, nil, true))
ns.UpdateRecordings(state(1300, { a = a }, nil, true))
assert(db.activeRun)
ns.UpdateRecordings(state(1310, { a = a }, 36))
assert(db.activeRun and not db.activeRun.awaySince)
ns.UpdateRecordings(state(1315, { a = a }))
ns.UpdateRecordings(state(2215, { a = a }))
assert(db.runs[2].result == "abandoned" and db.runs[2].endedAt == 1315)
ns.UpdateRecordings(state(2220, {}))
assert(not db.activeGroupSession and #db.groupSessions == 2)
assert(db.players.a.note == "Great healer")

if ns.GetRunStatistics then
    local runs = {
        { result = "success", members = { a = a, b = b } },
        { result = "success", members = { a = a } },
        { result = "abandoned", members = { a = a } },
        { result = "unknown", members = { a = a, b = b } },
    }
    local stats = ns.GetRunStatistics("a", runs)
    assert(stats.total == 4 and stats.rate == 2 / 3)
    assert(ns.FormatRunStatistics(stats) == "Erfolgsquote: 67% (3 bekannte Ergebnisse)")
    assert(ns.MatchesRunFilters(stats, "HEALER", 4, 66))
    assert(not ns.MatchesRunFilters(stats, "HEALER", 4, 67))
    assert(not ns.MatchesRunFilters(stats, "TANK", 4, 66))
    assert(not ns.MatchesRunFilters(stats, "HEALER", 5, 66))
    local fewer = ns.GetRunStatistics("b", runs)
    assert(fewer.total == 2 and not fewer.rate)
    assert(not ns.MatchesRunFilters(fewer, nil, 0, 0))
end

if release3 then
    local stats3 = ns.GetRunStatistics("a", {
        { result = "success", members = { a = a } },
        { result = "success", members = { a = a } },
        { result = "success", members = { a = a } },
    })
    assert(stats3.rate == 1 and stats3.trust == 75)
    assert(ns.GetRunStatistics("b", db.runs).trust == nil)
    ns.ToggleTag("a", "goodTank")
    assert(db.players.a.tags.goodTank)
    ns.ToggleTag("a", "goodTank")
    assert(not db.players.a.tags.goodTank)
    assert(ns.SetMemberRole(1, "bert", "DAMAGER"))
    assert(db.runs[1].members.b.role == "DAMAGER")
    assert(not ns.SetMemberRole(999, "bert", "TANK"))
    assert(ns.IsEnabled("tooltip") and ns.SetOption("tooltip", false))
    assert(not ns.IsEnabled("tooltip"))

    local secret = {}
    env.issecretvalue = function(value) return value == secret end
    env.InCombatLockdown = function() return false end
    env.UnitAffectingCombat = function() return false end
    env.Enum = {
        DamageMeterSessionType = { Expired = 2 },
        DamageMeterType = { DamageDone = 0, HealingDone = 2, DamageTaken = 4, Interrupts = 6 },
    }
    env.C_DamageMeter = {
        IsDamageMeterAvailable = function() return true end,
        GetCombatSessionFromType = function(scope, kind)
            assert(scope == 2)
            if kind == 2 then return secret end
            return { combatSources = {
                { sourceGUID = secret, totalAmount = 999 },
                { sourceGUID = "a", totalAmount = kind == 0 and 900 or secret, amountPerSecond = 15 },
            } }
        end,
    }
    local meter = assert(ns.ReadLastFight("a"))
    assert(meter.damage == 900 and meter.dps == 15 and meter.healing == nil and meter.interrupts == nil)
    assert(ns.ReadLastFight("b") == nil)
    env.InCombatLockdown = function() return true end
    env.C_DamageMeter.GetCombatSessionFromType = function() error("Must not query the meter in combat") end
    assert(ns.ReadLastFight("a") == nil)
end
if withJournal then
    db = boot()
    local tier, difficulty = 1, 2
    env.InCombatLockdown = function() return false end
    env.EJ_GetNumTiers = function() return 2 end
    env.EJ_GetNumInstances = function() return tier == 2 and 1 or 0 end
    env.EJ_GetCurrentTier = function() return tier end
    env.EJ_SelectTier = function(value) tier = value end
    env.EJ_GetDifficulty = function() return difficulty end
    env.EJ_SetDifficulty = function(value) difficulty = value end
    env.EJ_GetInstanceByIndex = function() return 42, "Die Todesminen" end
    env.EJ_GetEncounterInfoByIndex = function(index, id)
        assert(id == 42 and difficulty == 1)
        if index <= 2 then return "Boss", nil, 100 + index end
    end
    env.EJ_GetEncounterInfo = function(id)
        return "Boss", nil, id, nil, nil, 42, id + 1000
    end
    assert(ns.StartRun(state(100, { a = a }, 36)))
    assert(tier == 1 and difficulty == 2)
    assert(not ns.RecordBoss(state(101, { a = a }, 36), 101))
    assert(not ns.RecordBoss(state(102, { a = a }, 36), 1102))
    assert(not ns.RecordBoss(state(103, { a = a }, 36), 1102))
    assert(not ns.RecordBoss(state(104, { a = a }, 37), 1101))
    assert(ns.RecordBoss(state(105, { a = a }, 36), 1101))
    ns.UpdateRecordings(state(106, { a = a }))
    assert(db.runs[1].result == "success" and db.runs[1].resultSource == "auto")
    ns.SetRunResult(db.runs[1], "abandoned")
    assert(db.runs[1].resultSource == "manual")

    env.EJ_GetNumInstances = function() return 1 end
    env.EJ_GetInstanceByIndex = function() return 40 + tier, "Die Todesminen" end
    assert(ns.StartRun(state(110, { a = a }, 36)))
    assert(not db.activeRun.journalBosses and tier == 1 and difficulty == 2)
    assert(ns.StopRun(state(115, { a = a }, 36), "success"))
    assert(db.runs[2].resultSource == "manual")
end
if withObservations then
    local function members(aDead, bDead)
        return { a = { name = a.name, dead = aDead }, b = { name = b.name, dead = bDead } }
    end
    assert(ns.SetOption("autogroup", true))
    local openWorld = state(199, members(false, true))
    assert(not ns.TryAutoGroup(openWorld))
    local first = state(200, members(false, true), 36)
    ns.UpdateRecordings(first)
    assert(ns.TryAutoGroup(first))
    for now = 205, 260, 5 do
        ns.UpdateRecordings(state(now, members(true, true), 36))
    end
    local session = db.activeGroupSession
    assert(session.members.a.deaths == 1 and session.members.b.deaths == 0)
    local average, count, rate = ns.CompareDeaths(session, "a")
    assert(average == 30 and count == 2 and rate == 60)
    ns.UpdateRecordings(state(265, members(nil, true), 36))
    ns.UpdateRecordings(state(270, members(false, true), 36))
    assert(session.members.a.deathSeconds == 60)
    assert(ns.StopGroup(state(270, members(false, true), 36)))
    assert(not ns.TryAutoGroup(state(275, members(false, true), 36)))
    assert(not ns.TryAutoGroup(state(280, {}, 36)))
    local newGroup = state(285, { b = b }, 36)
    ns.UpdateRecordings(newGroup)
    assert(ns.TryAutoGroup(newGroup))

    env.EJ_GetNumInstances = function() return 1 end
    env.EJ_GetInstanceByIndex = function() return 42, "Die Todesminen" end
    local inside = state(300, members(false, false), 36)
    assert(ns.StartRun(inside))
    assert(not ns.ChangeFinalBoss(inside, false))
    assert(not ns.RecordBoss(inside, 1102))
    assert(ns.ChangeFinalBoss(inside, false) and ns.GetFinalBoss(inside) == 1102)
    assert(not db.activeRun.finalBoss)
    assert(ns.StopRun(inside, "success"))
    assert(ns.StartRun(inside) and db.activeRun.finalBoss == 1102)
    assert(ns.RecordBoss(inside, 1102) and ns.StopRun(inside))
    assert(db.runs[4].result == "success" and db.runs[4].resultSource == "auto")
    assert(ns.ChangeFinalBoss(inside, true) and not ns.GetFinalBoss(inside))
end
if withCombat then
    local secret = {}
    env.issecretvalue = function(value) return value == secret end
    local inCombat, ids, queries = false, { { sessionID = 10, durationSeconds = 12 } }, 0
    env.InCombatLockdown = function() return inCombat end
    env.UnitAffectingCombat = function() return inCombat end
    env.Enum = { DamageMeterType = { DamageDone = 0, HealingDone = 2, DamageTaken = 4, Interrupts = 6 } }
    env.C_DamageMeter = {
        IsDamageMeterAvailable = function() return true end,
        GetAvailableCombatSessions = function() assert(not inCombat); return ids end,
        GetCombatSessionFromID = function(id, kind)
            assert(not inCombat and (id == 11 or id == 12))
            queries = queries + 1
            return { combatSources = {
                { sourceGUID = "a", totalAmount = ({ [0] = id == 11 and 1200 or 1000,
                    [2] = id == 11 and 480 or secret, [4] = 50, [6] = 0 })[kind] },
                { sourceGUID = "b", totalAmount = secret },
                { sourceGUID = secret, totalAmount = 9999 },
                { sourceGUID = "not-in-group", totalAmount = 9999 },
            } }
        end,
    }
    local function inside(now, roster) return state(now, roster or { a = a, b = b }, 36) end
    assert(ns.StartRun(inside(400)))
    local run = db.activeRun
    ns.RefreshRunMeter(inside(400))
    inCombat = true
    ns.BeginRunFight(inside(401))
    ns.RecordRunMeterUpdate(10)
    ns.RecordRunMeterUpdate(secret)
    ns.RefreshRunMeter(inside(405))
    assert(queries == 0)
    inCombat = false
    ns.EndRunFight(inside(413))
    ns.RefreshRunMeter(inside(415))
    assert(not run.combatSegments)
    ids[2] = { sessionID = 11, durationSeconds = 12 }
    ns.RecordRunMeterUpdate(11)
    ns.RefreshRunMeter(inside(417))
    ns.RefreshRunMeter(inside(418))
    assert(run.combatSegments == 1 and queries == 4 and not run.members.b.combat)
    assert(run.members.a.combat.interrupts.amount == 0)

    ns.BeginRunFight(inside(419))
    ns.RecordRunMeterUpdate(12)
    ns.EndRunFight(inside(429))
    ids[3] = { sessionID = 12, durationSeconds = 10 }
    ns.RefreshRunMeter(inside(431))
    local totals = run.members.a.combat
    assert(run.combatSegments == 2 and totals.damage.amount == 2200 and totals.damage.seconds == 22)
    assert(totals.healing.amount == 480 and totals.healing.seconds == 12)

    ns.BeginRunFight(inside(432))
    ns.RecordRunMeterUpdate(13)
    ns.EndRunFight(inside(442, { a = a }))
    ids[4] = { sessionID = 13, durationSeconds = 10 }
    ns.RefreshRunMeter(inside(445))
    assert(run.combatSegments == 2 and queries == 8)
    assert(ns.StopRun(inside(446), "success"))
    assert(boot(env.FellowshipOfForeverDB).runs[run.id].members.a.combat.taken.amount == 100)
end
if not withCompletion and (withObservations or (arg and arg[2] == "settings")) then
    local widgets = {}
    local function noOp() end
    local function widget()
        local w = {
            shown = true, text = "",
            SetSize = noOp, SetPoint = noOp, SetFrameStrata = noOp,
            SetScrollChild = noOp, SetVerticalScroll = noOp, SetHeight = noOp,
            GetStringHeight = function() return 220 end,
            SetBackdrop = noOp, SetBackdropColor = noOp, EnableMouse = noOp,
            SetWidth = noOp, SetJustifyH = noOp, SetAutoFocus = noOp,
            SetMaxLetters = function(self, value) self.limit = value end,
            SetNumeric = noOp, ClearFocus = noOp,
            SetText = function(self, value) self.text = value end,
            GetText = function(self) return self.text end,
            SetShown = function(self, value) self.shown = value end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            IsShown = function(self) return self.shown end,
            SetScript = function(self, event, handler) self[event] = handler end,
        }
        w.CreateFontString = widget
        widgets[#widgets + 1] = w
        return w
    end
    local function find(text)
        for _, w in ipairs(widgets) do
            if w.text == text and w.OnClick then return w end
        end
        error("Missing control: " .. text)
    end
    env.CreateFrame = widget
    env.Minimap = {}
    env.print = noOp
    ns.RefreshMinimapButton()
    local launcher = find("FoF")
    launcher:OnClick()
    find(ns.L.saveFilter):OnClick()
    assert(ns.GetPlayerFilter().roleIndex == 1)
    ns.SavePlayerFilter("Anna", 3, "5", "90")
    find(ns.L.loadFilter):OnClick()
    assert(find(ns.L.roleNames.HEALER))
    if withPresets then
        local presetField
        for _, w in ipairs(widgets) do
            if w.limit == 40 then presetField = w end
        end
        assert(presetField)
        presetField:SetText("  Tanks  ")
        ns.SavePlayerFilter("Bert", 2, "0", "", "Tanks", "2")
        ns.SavePlayerFilter("Anna", 3, "5", "95", "Heiler", "3")
        find(ns.L.loadFilter):OnClick()
        assert(find(ns.L.roleNames.TANK))
        assert(not find("Bert"):IsShown())
        find(ns.L.saveFilter):OnClick()
        assert(ns.GetPlayerFilter("Tanks").minHours == "2")
        assert(ns.GetPlayerFilter("Heiler").minHours == "3")
        assert(ns.GetPlayerFilter().minSuccess == "90")
    end
    find(ns.L.settings):OnClick()
    local option = find(ns.L.optionLabels.minimap .. ": " .. ns.L.enabled)
    assert(option:IsShown())
    option:OnClick()
    assert(not launcher:IsShown() and not ns.IsEnabled("minimap"))
    assert(find(ns.L.optionLabels.minimap .. ": " .. ns.L.disabled))
end
print("Journal smoke test passed")
