local _, ns = ...

local function csv(value)
    local text = value == nil and "" or tostring(value)
    -- Neutralize spreadsheet formulas, including after whitespace.
    if text:match("^%s*[=+@%-]") or text:match("^[\t\r\n]") then text = "'" .. text end
    return '"' .. text:gsub('"', '""') .. '"'
end

function ns.ExportCSV(guid)
    local db = ns.GetDatabase()
    if not db then return nil, ns.L.databaseUnavailable end
    local lines = {}
    local columns = { "type", "id", "guid", "name", "class", "level", "startedAt", "endedAt",
        "result", "groupedSeconds", "openWorldSeconds", "note", "tags", "instance", "role",
        "deaths", "deathSeconds", "damage", "damageSeconds", "healing", "healingSeconds",
        "taken", "takenSeconds", "interrupts", "interruptSeconds" }
    local function row(values)
        local cells = {}
        for i, key in ipairs(columns) do cells[i] = csv(values[key]) end
        lines[#lines + 1] = table.concat(cells, ",")
    end
    local header = {}
    for _, key in ipairs(columns) do header[key] = key end
    row(header)
    local guids = {}
    for key in pairs(db.players) do if not guid or key == guid then guids[#guids + 1] = key end end
    table.sort(guids)
    for _, key in ipairs(guids) do
        local player = db.players[key]
        local total, openWorld = ns.GetGroupTime(key)
        local tags = {}
        for _, tag in ipairs(ns.tagKeys) do
            if player.tags and player.tags[tag] then tags[#tags + 1] = tag end
        end
        row({ type = "player", guid = key, name = player.name, class = player.class,
            level = player.level, startedAt = player.firstSeen, endedAt = player.lastSeen,
            groupedSeconds = total, openWorldSeconds = openWorld, note = player.note,
            tags = table.concat(tags, ";") })
    end
    for _, run in ipairs(ns.GetRuns(guid)) do
        local members = {}
        for key in pairs(run.members) do if not guid or key == guid then members[#members + 1] = key end end
        table.sort(members)
        for _, key in ipairs(members) do
            local member = run.members[key]
            local values = { type = "run", id = run.id, guid = key, name = member.name,
                class = member.class, level = member.level, startedAt = run.startedAt,
                endedAt = run.endedAt, result = run.result, instance = run.instanceName,
                role = member.role, deaths = member.deaths, deathSeconds = member.deathSeconds }
            for metric, total in pairs(member.combat or {}) do
                values[metric] = total.amount
                values[metric == "interrupts" and "interruptSeconds" or metric .. "Seconds"] = total.seconds
            end
            row(values)
        end
    end
    for id, session in ipairs(db.groupSessions) do
        for _, key in ipairs(guids) do
            local member = session.members[key]
            if member then
                row({ type = "group", id = id, guid = key, name = member.name,
                    startedAt = session.startedAt, endedAt = session.endedAt,
                    groupedSeconds = member.seconds, openWorldSeconds = member.openWorldSeconds,
                    deaths = member.deaths, deathSeconds = member.deathSeconds })
            end
        end
    end
    return table.concat(lines, "\r\n")
end
