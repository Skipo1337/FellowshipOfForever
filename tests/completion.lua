local widgets, events, ns, env = {}, {}, {}
local noop = function() end
local function widget(kind, name, parent)
    local w = {
        kind = kind, parent = parent, text = "", shown = true, scripts = {},
        SetSize = noop, SetPoint = function(self, ...) self.point = { ... } end,
        SetFrameStrata = noop, SetBackdrop = noop,
        SetBackdropColor = function(self, ...) self.backdropColor = { ... } end,
        SetBackdropBorderColor = function(self, ...) self.backdropBorderColor = { ... } end,
        EnableMouse = noop,
        SetMovable = noop, SetClampedToScreen = noop,
        RegisterForDrag = function(self, ...) self.dragButtons = { ... } end,
        StartMoving = function(self) self.moving = true end,
        StopMovingOrSizing = function(self) self.moving = false end,
        SetWidth = noop, SetHeight = noop, SetJustifyH = noop, SetJustifyV = noop,
        SetScale = noop, ClearAllPoints = function(self) self.point = nil end,
        GetWidth = function() return 1280 end, GetHeight = function() return 720 end,
        GetCenter = function() return 640, 360 end, GetEffectiveScale = function() return 1 end,
        SetAutoFocus = noop, SetFontObject = noop, SetMultiLine = noop,
        SetMaxLetters = function(self, value) self.limit = value end,
        SetScrollChild = function(self, child) self.scrollChild = child end,
        SetVerticalScroll = function(self, value) self.offset = value end,
        SetScript = function(self, key, handler) self.scripts[key] = handler end,
        RegisterEvent = function(self, key) events[key] = events[key] or {}; table.insert(events[key], self) end,
        UnregisterEvent = function() end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, shown) self.shown = not not shown end,
        IsShown = function(self) return self.shown and (not self.parent or self.parent:IsShown()) end,
        SetFocus = function(self) self.focus = true end,
        ClearFocus = function(self) self.focus = false end,
        HighlightText = noop,
        GetText = function(self) return self.text end,
        GetStringHeight = function(self) return 14 * (1 + select(2, self.text:gsub("\n", ""))) end,
        SetText = function(self, value)
            self.text = value
            if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
        end,
    }
    w.CreateFontString = function(self) return widget("FontString", nil, self) end
    widgets[#widgets + 1] = w
    return w
end

local playerA, playerB = "Player-Test-A", "Player-Test-B"
local menuModifiers = {}
local now = 1800000000
local cursorX, cursorY = 700, 600
local mouseDown = false
local saved = { global = { schemaVersion = 1, nextRunID = 16, players = {
    [playerA] = { name = "Anna", class = "PRIEST", faction = "Horde",
        level = 60, firstSeen = now - 86400, lastSeen = now,
        note = 'Good healer\n=SUM(1,2)\n"Hello"', tags = { knowsTactics = true } },
    [playerB] = { name = "Bert", class = "WARRIOR", faction = "Horde",
        level = 60, firstSeen = now - 86400, lastSeen = now },
}, runs = {}, groupSessions = {
    { startedAt = now - 3600, endedAt = now, members = {
        [playerA] = { name = "Anna", seconds = 3600, openWorldSeconds = 1200 },
        [playerB] = { name = "Bert", faction = "Horde", seconds = 1800, openWorldSeconds = 1200 },
    } },
} } }
for id = 1, 15 do
    saved.global.runs[id] = { id = id, instanceName = "Die Todesminen", instanceID = 36, difficulty = 1,
        startedAt = now - (16 - id) * 3600, endedAt = now - (16 - id) * 3600 + 1800,
        result = id == 1 and "unknown" or "success", members = {
            [playerA] = { name = "Anna", class = "PRIEST", level = 60, role = "HEALER",
                deaths = 1, deathSeconds = 3600, combat = {
                    healing = { amount = 1000, seconds = 10 }, interrupts = { amount = 0, seconds = 10 },
                } },
            [playerB] = { name = "Bert", class = "WARRIOR", level = 60, role = "TANK" },
        } }
end
env = setmetatable({
    FellowshipOfForeverDB = saved, CreateFrame = widget, UIParent = widget("Frame"), Minimap = widget("Frame"),
    RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 },
        WARRIOR = { r = 199 / 255, g = 156 / 255, b = 110 / 255 } },
    GetLocale = function() return "deDE" end, date = os.date, SlashCmdList = {}, print = noop,
    GetServerTime = function() return now end, GetInstanceInfo = function() return "Die Todesminen", "party", 1, nil, nil, nil, nil, 36 end,
    GetCursorPosition = function() return cursorX, cursorY end,
    IsMouseButtonDown = function(button) return button == "LeftButton" and mouseDown end,
    UnitGUID = function(unit)
        if unit == "player" then return "Player-Me" end
        if unit == "target" or unit == "party1" then return "Player-Target" end
    end,
    Menu = { ModifyMenu = function(tag, callback) menuModifiers[tag] = callback end },
    UnitName = function(unit)
        if unit == "target" then return "Clara" end
        if unit == "player" then return "Thomas" end
    end,
    UnitFullName = function(unit) if unit == "target" then return "Clara", "Müller" end end,
    UnitFactionGroup = function(unit)
        if unit == "target" or unit == "party1" then return "Alliance", "Allianz" end
    end,
    UnitClass = function(unit)
        if unit == "target" then return "Clara", "MAGE" end
        if unit == "player" then return "Thomas", "PALADIN" end
    end,
    UnitLevel = function(unit) if unit == "target" or unit == "player" then return 60 end end,
    UnitGroupRolesAssigned = function() return "DAMAGER" end,
    UnitIsConnected = function() return true end, UnitIsVisible = function() return true end,
    UnitIsDeadOrGhost = function() return false end, UnitAffectingCombat = function() return false end,
    IsInRaid = function() return false end, GetNumSubgroupMembers = function() return 0 end,
    InCombatLockdown = function() return false end,
    C_Timer = { NewTicker = noop, After = function(delay, callback) if delay == 0 then callback() end end },
}, { __index = _G })
for _, name in ipairs({ "Locales.lua", "Core\\Database.lua", "Modules\\Recorder.lua", "Modules\\Journal.lua",
    "Modules\\Game.lua", "Core\\Statistics.lua", "Core\\DataTools.lua", "Modules\\Meter.lua",
    "UI\\Widgets.lua", "UI\\MainFrame.lua", "UI\\PlayerCard.lua", "Core\\Init.lua" }) do
    setfenv(assert(loadfile(arg[1] .. "\\" .. name)), env)("FellowshipOfForever", ns)
end
local function fire(event, ...)
    for _, w in ipairs(events[event] or {}) do w.scripts.OnEvent(w, event, ...) end
end
fire("ADDON_LOADED", "FellowshipOfForever")
assert(env.SlashCmdList.FELLOWSHIPOFFOREVER)
assert(menuModifiers.MENU_UNIT_TARGET and menuModifiers.MENU_UNIT_PARTY
    and menuModifiers.MENU_UNIT_ENEMY_PLAYER)
local minimapButton
for _, control in ipairs(widgets) do
    if control.kind == "Button" and control.parent == env.Minimap then minimapButton = control end
end
assert(minimapButton and minimapButton.scripts.OnUpdate and minimapButton.scripts.OnMouseUp)
assert(ns.GetMinimapAngle() == 45 and minimapButton.point[1] == "CENTER")
local toggleCalls, originalToggle = 0, ns.ToggleOverview
ns.ToggleOverview = function() toggleCalls = toggleCalls + 1 end
cursorX, cursorY = 640, 360
mouseDown = true
minimapButton.scripts.OnMouseDown(minimapButton, "LeftButton")
cursorY = 370
minimapButton.scripts.OnUpdate(minimapButton)
assert(minimapButton.dragging)
cursorX, cursorY = 640, 500
minimapButton.scripts.OnUpdate(minimapButton)
mouseDown = false
minimapButton.scripts.OnMouseUp(minimapButton, "LeftButton")
assert(not minimapButton.dragging)
assert(math.abs(ns.GetMinimapAngle() - 90) < 0.001)
assert(math.abs(saved.global.options.minimapAngle - 90) < 0.001)
assert(math.abs(minimapButton.point[4]) < 0.001 and math.abs(minimapButton.point[5] - 365) < 0.001)
assert(ns.InitializeDatabase() and math.abs(ns.GetMinimapAngle() - 90) < 0.001)
minimapButton.scripts.OnClick(minimapButton)
assert(toggleCalls == 0)
cursorX, cursorY = 640, 360
mouseDown = true
minimapButton.scripts.OnMouseDown(minimapButton, "LeftButton")
mouseDown = false
minimapButton.scripts.OnMouseUp(minimapButton, "LeftButton")
minimapButton.scripts.OnClick(minimapButton)
assert(toggleCalls == 1)
ns.ToggleOverview = originalToggle
local menuButtons = {}
menuModifiers.MENU_UNIT_TARGET(nil, {
    CreateButton = function(_, caption, callback) menuButtons[#menuButtons + 1] = { caption, callback } end,
}, { unit = "target" })
assert(#menuButtons == 1 and menuButtons[1][1] == ns.L.rememberFromMenu)
menuModifiers.MENU_UNIT_TARGET(nil, {
    CreateButton = function() error("NPC menu entry should not be created") end,
}, { unit = "npc" })
menuModifiers.MENU_UNIT_PLAYER(nil, {
    CreateButton = function() error("Self menu entry should not be created") end,
}, { unit = "player" })
assert(not ns.RememberUnit("player"))
assert(not saved.global.players["Player-Me"])
env.InCombatLockdown = function() return true end
menuButtons[1][2]()
env.InCombatLockdown = function() return false end
assert(saved.global.players["Player-Target"].name == "Clara Müller")
assert(saved.global.players["Player-Target"].faction == "Alliance")
local factionLookup = env.UnitFactionGroup
env.UnitFactionGroup = function() return "Neutral", "Neutral" end
local _, neutralFaction = ns.ReadUnitPlayer("target")
assert(neutralFaction.faction == nil)
env.UnitFactionGroup = factionLookup
env.UnitFullName = function(unit)
    if unit == "target" then return "Clara Müller", "Müller" end
end
local _, repeatedSurname = ns.ReadUnitPlayer("target")
assert(repeatedSurname.name == "Clara Müller")
env.UnitFullName = function(unit) if unit == "target" then return "Clara" end end
env.GetUnitName = function(unit) if unit == "target" then return "Clara Müller" end end
local _, displayName = ns.ReadUnitPlayer("target")
assert(displayName.name == "Clara Müller")
local function clean(text)
    return text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        :match("^%s*(.-)%s*$")
end
local function button(text)
    for _, w in ipairs(widgets) do
        if w.kind == "Button" and w:IsShown() and clean(w.text) == text then return w end
    end
    error("Visible button missing: " .. text)
end
local function click(text) local w = button(text); w.scripts.OnClick(w) end
local function hasText(text)
    for _, w in ipairs(widgets) do if w:IsShown() and w.text:find(text, 1, true) then return true end end
end

-- A fresh database opens the integrated help only once.
assert(saved.global.helpSeen and hasText("Was das Addon kann"))

-- Real UI construction with synchronous text callbacks, then all profile history pages.
click(ns.L.helpTab)
assert(hasText("Was das Addon kann") and hasText("Nützliche Befehle"))
local helpTab = button(ns.L.helpTab)
assert(helpTab.active and helpTab.backdropBorderColor[1] > 0.8)
click(ns.L.names)
assert(button(ns.L.names).active and not helpTab.active)
local targetRow = button("Clara Müller")
assert(targetRow.text:find("UI-PVP-Alliance", 1, true))
click("Clara Müller")
assert(targetRow.active and not targetRow.text:find("›", 1, true))
click(ns.L.sort .. ": " .. ns.L.sortNames.name)
assert(hasText(ns.L.sort .. ": " .. ns.L.sortNames.runs))
assert(ns.UI.ClassColorText("Anna", "PRIEST") == "|cffffffffAnna|r")
assert(ns.UI.ClassColorText("Bert", "WARRIOR") == "|cffc79c6eBert|r")
assert(ns.UI.FactionIconText("Neutral", "Neutral") == "Neutral")
click("Anna")
assert(hasText("Statistik aller gemeinsamen Runs"))
assert(hasText("Anna"))
assert(hasText(env.date(ns.L.dateTimeFormat, now)))
local annaButton
for _, w in ipairs(widgets) do
    if w.kind == "Button" and w:IsShown() and clean(w.text):match("Anna$") then annaButton = w end
end
assert(annaButton and annaButton.active and math.abs(annaButton.classR - 0.34) < 0.001
    and math.abs(annaButton.classG - 0.34) < 0.001)
assert(annaButton.text:find("UI-PVP-Horde", 1, true))
assert(hasText("HPS: 100.0") and hasText("Beobachtete Tode: 15"))
local note
for _, w in ipairs(widgets) do if w.kind == "EditBox" and w.limit == 4000 then note = w end end
assert(note and note:GetText() == saved.global.players[playerA].note)
note:SetText("Several lines\nStill a great healer")
ns.RefreshOverview()
assert(note:GetText() == "Several lines\nStill a great healer")
click(ns.L.note)
assert(saved.global.players[playerA].note == note:GetText())
click(ns.L.fullHistory)
assert(hasText("Runs mit Anna") and hasText("Seite 1 / 2"))
click(ns.L.next)
assert(hasText("Seite 2 / 2"))
click("#1  " .. ns.RunLabel(saved.global.runs[1]))
click(ns.L.runAbandon)
assert(saved.global.runs[1].result == "abandoned")
click(ns.L.openProfile)
assert(hasText("Statistik aller gemeinsamen Runs"))

local stats = ns.GetRunStatistics(playerA, saved.global.runs)
saved.global.players["Player-Me"] = { name = "Thomas", firstSeen = now, lastSeen = now }
for _, player in ipairs(ns.FindPlayers({})) do assert(player.key ~= "Player-Me") end
assert(stats.total == 15 and stats.deathRate == 1 and stats.combat.healing.amount == 15000)
assert(stats.combat.healing.seconds == 150 and stats.combat.interrupts.amount == 0)
assert(#ns.FindPlayers({ class = "PRIEST", minTrust = 80, maxDeaths = 1, minHours = 1 }) == 1)
assert(#ns.FindPlayers({ class = "PRIEST", maxDeaths = 0.9 }) == 0)
assert(#ns.FindPlayers({ class = "WARRIOR", maxDeaths = 100 }) == 0)
assert(ns.FindPlayers({ sort = "trust" })[1].key == playerA)
assert(ns.FindPlayers({ sort = "lastSeen" })[1].key == playerA)
local partial = ns.GetRunStatistics(playerA, {
    { members = { [playerA] = { combat = { damage = { amount = 100, seconds = 10 } } } } },
    { members = { [playerA] = { combat = { damage = { amount = 400, seconds = 20 } } } } },
    { members = { [playerA] = {} } },
})
assert(partial.total == 3 and not partial.rate and not partial.deathRate)
assert(partial.combat.damage.amount == 500 and partial.combat.damage.seconds == 30)
assert(ns.CombatLines(partial.combat)[1]:find("DPS: 16.7", 1, true))
assert(ns.CombatLines(partial.combat)[2]:find(ns.L.unavailable, 1, true))
ns.SavePlayerFilter("", 1, "", "", "One", "", { minTrust = "50" })
ns.SavePlayerFilter("", 1, "", "", "Two", "")
assert(#ns.ListPlayerFilters() == 2 and ns.GetPlayerFilter("One").extra.minTrust == "50")
assert(ns.DeletePlayerFilter("Two") and #ns.ListPlayerFilters() == 1)
assert(ns.GetPlayerFilter("One") and not ns.GetPlayerFilter("Two"))
local exactTrust = ns.GetRunStatistics(playerA, saved.global.runs).trust
assert(#ns.FindPlayers({ minTrust = exactTrust, minSuccess = 14 / 15 * 100 }) == 2)
assert(#ns.FindPlayers({ minTrust = exactTrust + 1 }) == 0)
saved.global.activeRun = { members = { [playerA] = {} } }
local removed, reason = ns.DeletePlayer(playerA)
assert(not removed and reason == ns.L.deleteActive)
saved.global.activeRun = nil

-- UTF-8/quotes/newlines, spreadsheet safety and explicit zero vs. unavailable.
saved.global.players[playerA].note = '=SUM(1,2)\n"Äpfel"'
local csv = assert(ns.ExportCSV(playerA))
assert(csv:find("\"'=SUM(1,2)\n\"\"Äpfel\"\"\"", 1, true))
assert(not csv:find(playerB, 1, true) and csv:find("knowsTactics", 1, true))
assert(csv:find('"","","1000","10","","","0","10"', 1, true))
assert(ns.ExportCSV():find(playerB, 1, true))
local parsed, row, cell, quoted = {}, {}, "", false
local index = 1
while index <= #csv do
    local char = csv:sub(index, index)
    if char == '"' then
        if quoted and csv:sub(index + 1, index + 1) == '"' then cell = cell .. '"'; index = index + 1
        else quoted = not quoted end
    elseif not quoted and (char == "," or char == "\r") then
        row[#row + 1], cell = cell, ""
        if char == "\r" then parsed[#parsed + 1], row = row, {}; index = index + 1 end
    else cell = cell .. char end
    index = index + 1
end
row[#row + 1] = cell
parsed[#parsed + 1] = row
assert(not quoted and #parsed == 18)
for _, record in ipairs(parsed) do assert(#record == 25) end
assert(parsed[2][12] == "'=SUM(1,2)\n\"Äpfel\"")
assert(parsed[3][18] == "" and parsed[3][20] == "1000" and parsed[3][24] == "0")

-- Destructive actions need confirmation; cancelling does nothing.
click(ns.L.delete)
click(ns.L.cancel)
assert(saved.global.players[playerA])
click(ns.L.delete)
saved.global.activeGroupSession = { members = { [playerA] = { seconds = 0, openWorldSeconds = 0 } } }
click(ns.L.confirmDelete)
assert(saved.global.players[playerA] and saved.global.runs[1].members[playerA])
saved.global.activeGroupSession = nil
click(ns.L.delete)
click(ns.L.confirmDelete)
assert(not saved.global.players[playerA] and not saved.global.runs[1].members[playerA])
assert(saved.global.players[playerB] and saved.global.runs[1].members[playerB])
assert(not saved.global.groupSessions[1].members[playerA])
assert(#ns.GetRuns(playerA) == 0 and not ns.ExportCSV():find(playerA, 1, true))
ns.OpenSavedRun(1)
click(ns.L.delete)
click(ns.L.cancel)
assert(saved.global.runs[1])
click(ns.L.delete)
click(ns.L.confirmDelete)
assert(not saved.global.runs[1] and saved.global.runs[2])

-- Completion review opens a saved run and is deferred during combat.
ns.pendingSummary = 2
env.InCombatLockdown = function() return true end
ns.ShowPendingSummary()
assert(ns.pendingSummary == 2)
env.InCombatLockdown = function() return false end
ns.ShowPendingSummary()
click(ns.L.reviewRun)
assert(hasText("#2  " .. ns.RunLabel(saved.global.runs[2])))
assert(not ns.pendingSummary)
saved.global.players[playerB].name = "Bert Müller"
saved.global.runs[2].members[playerB].name = "Bert Müller"
env.SlashCmdList.FELLOWSHIPOFFOREVER('note Bert Müller A multiline\nnote')
assert(saved.global.players[playerB].note == "A multiline\nnote")
env.SlashCmdList.FELLOWSHIPOFFOREVER('run role 2 Bert Müller healer')
assert(saved.global.runs[2].members[playerB].role == "HEALER")

-- A player target can be added and edited without starting a group or run.
local runCount, sessionCount = 0, #saved.global.groupSessions
for _ in pairs(saved.global.runs) do runCount = runCount + 1 end
assert(events.PLAYER_TARGET_CHANGED and events.UPDATE_MOUSEOVER_UNIT and events.NAME_PLATE_UNIT_ADDED)
ns.SetOption("openOnCapture", false)
local openCalls, originalOpenPlayer = 0, ns.OpenPlayer
ns.OpenPlayer = function(...) openCalls = openCalls + 1; originalOpenPlayer(...) end
click(ns.L.rememberTarget)
assert(openCalls == 0)
ns.OpenPlayer = originalOpenPlayer
ns.SetOption("openOnCapture", true)
ns.OpenPlayer("Player-Target")
local targetGUID = "Player-Target"
assert(saved.global.players[targetGUID].name == "Clara Müller")
assert(events.PLAYER_TARGET_CHANGED and events.UPDATE_MOUSEOVER_UNIT and events.NAME_PLATE_UNIT_ADDED)
assert(hasText(ns.L.seenOnly))
assert(note:GetText() == "")
click("[ ]  " .. ns.L.watchEncounter)
assert(saved.global.players[targetGUID].watchEncounter)
assert(not saved.global.players[targetGUID].watchGroup)
assert(saved.global.players[targetGUID].level == 60)
env.UnitLevel = function(unit) if unit == "target" or unit == "player" then return 61 end end
assert(ns.RememberUnit("target"))
assert(saved.global.players[targetGUID].level == 61)
assert(ns.SetPlayerRole(targetGUID, "HEALER"))
assert(ns.RememberUnit("target"))
assert(saved.global.players[targetGUID].role == "HEALER" and saved.global.players[targetGUID].roleManual)
local healerMatch = false
for _, entry in ipairs(ns.FindPlayers({ role = "HEALER" })) do
    if entry.key == targetGUID then healerMatch = true end
end
assert(healerMatch)
local alerts = {}
local originalAlert = ns.ShowPlayerAlert
ns.ShowPlayerAlert = function(name, source) alerts[#alerts + 1] = { name = name, source = source } end
env.GetInstanceInfo = function() return "World", "none", 0 end
fire("PLAYER_TARGET_CHANGED")
fire("PLAYER_TARGET_CHANGED")
assert(#alerts == 1 and alerts[1].source == "world")
ns.CheckGroupAlerts({ members = { [targetGUID] = { name = "Clara" } } })
assert(#alerts == 1)
click("[ ]  " .. ns.L.watchGroup)
assert(saved.global.players[targetGUID].watchGroup)
ns.CheckGroupAlerts({ members = {} })
ns.CheckGroupAlerts({ members = { [targetGUID] = { name = "Clara" } } })
assert(#alerts == 2 and alerts[2].source == "group")
ns.CheckGroupAlerts({ members = {} })
ns.CheckGroupAlerts({ members = { [targetGUID] = { name = "Clara" } } })
assert(#alerts == 3 and alerts[3].source == "group")
ns.ShowPlayerAlert = originalAlert
env.GetInstanceInfo = function() return "Die Todesminen", "party", 1, nil, nil, nil, nil, 36 end
note:SetText("Quest together next week")
click(ns.L.note)
assert(saved.global.players[targetGUID].note == "Quest together next week")
local currentRuns = 0
for _ in pairs(saved.global.runs) do currentRuns = currentRuns + 1 end
assert(currentRuns == runCount and #saved.global.groupSessions == sessionCount)
env.SlashCmdList.FELLOWSHIPOFFOREVER('note target Changed by slash command')
assert(saved.global.players[targetGUID].note == "Changed by slash command")
local existingMenu = {}
menuModifiers.MENU_UNIT_TARGET(nil, {
    CreateButton = function(_, caption, callback) existingMenu[#existingMenu + 1] = { caption, callback } end,
    CreateDivider = noop,
}, { unit = "target" })
assert(#existingMenu == 2 and existingMenu[1][1] == ns.L.openFromMenu
    and existingMenu[2][1] == ns.L.deleteFromMenu)
existingMenu[2][2]()
click(ns.L.cancel)
assert(saved.global.players[targetGUID])

-- Dungeons and raids start once automatically; open world and manually stopped runs do not restart.
local outside = { now = now + 10, owner = "Player-Me", members = { [targetGUID] = { name = "Clara" } }, openWorld = true }
local inside = { now = now + 20, owner = "Player-Me", members = { [targetGUID] = { name = "Clara" } },
    openWorld = false, instanceID = 36, instanceName = "Die Todesminen", difficulty = 1 }
assert(not ns.TryAutoRun(outside))
assert(ns.TryAutoRun(inside) and saved.global.activeRun)
assert(not ns.TryAutoRun(inside))
assert(ns.StopRun(inside, "abandoned"))
ns.IgnoreDungeon()
assert(not ns.TryAutoRun(inside) and not saved.global.activeRun)
assert(saved.global.autoRunPause and saved.global.autoRunPause.key == "36:1")
local pausedID = saved.global.autoRunPause.runID
setfenv(assert(loadfile(arg[1] .. "\\Modules\\Game.lua")), env)("FellowshipOfForever", ns)
assert(not ns.TryAutoRun(inside))
assert(ns.StartRun(inside) and not saved.global.autoRunPause)
assert(saved.global.activeRun.id == pausedID and not saved.global.runs[pausedID])
assert(ns.StopRun(inside, "abandoned"))

env.GetInstanceInfo = function() return "Feuerlande", "raid", 4, nil, nil, nil, nil, 720 end
env.IsInRaid = function() return true end
env.GetNumGroupMembers = function() return 1 end
env.UnitGUID = function(unit)
    if unit == "player" then return "Player-Me" end
    if unit == "raid1" or unit == "target" or unit == "party1" then return targetGUID end
end
env.UnitName = function(unit) if unit == "raid1" then return "Clara" end end
env.UnitClass = function(unit) if unit == "raid1" then return "Clara", "MAGE" end end
local raid = ns.ReadGameState()
assert(raid.instanceID == 720 and raid.members[targetGUID])
assert(ns.TryAutoRun(raid) and saved.global.activeRun.instanceID == 720)
click(ns.L.history)
click("● " .. raid.instanceName)
click(ns.L.runAbandon)
assert(saved.global.activeRun)
click(ns.L.cancel)
assert(saved.global.activeRun)
click(ns.L.runAbandon)
click(ns.L.confirmDelete)
assert(not saved.global.activeRun)
click(ns.L.group)
assert(hasText(ns.L.lastGroup))
print("Completion workflows passed")
