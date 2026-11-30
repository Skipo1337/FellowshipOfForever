local _, ns = ...

function ns.GetRunStatistics(guid, runs)
    local stats = { total = 0, success = 0, abandoned = 0, roles = {}, combat = {},
        deaths = 0, deathSeconds = 0 }
    for _, run in pairs(runs) do
        local member = run.members[guid]
        if member then
            stats.total = stats.total + 1
            if run.result == "success" or run.result == "abandoned" then
                stats[run.result] = stats[run.result] + 1
            end
            if member.role then stats.roles[member.role] = true end
            if member.deathSeconds and member.deathSeconds > 0 and member.deaths ~= nil then
                stats.deaths = stats.deaths + member.deaths
                stats.deathSeconds = stats.deathSeconds + member.deathSeconds
            end
            for key, metric in pairs(member.combat or {}) do
                local total = stats.combat[key] or { amount = 0, seconds = 0 }
                total.amount = total.amount + metric.amount
                total.seconds = total.seconds + metric.seconds
                stats.combat[key] = total
            end
        end
    end
    local known = stats.success + stats.abandoned
    if known >= 3 then
        stats.rate = stats.success / known
        -- Three neutral prior results keep small samples closer to 50.
        stats.trust = math.floor(100 * (stats.success + 1.5) / (known + 3) + 0.5)
    end
    if stats.deathSeconds >= 60 then stats.deathRate = 3600 * stats.deaths / stats.deathSeconds end
    return stats
end

function ns.CombatLines(combat)
    local function metric(key, rate)
        local value = combat and combat[key]
        if not value or value.seconds <= 0 then return ns.L.unavailable end
        return rate and ("%.1f"):format(value.amount / value.seconds) or ("%.0f"):format(value.amount)
    end
    local lines = {
        ns.L.fightDamage:format(metric("damage"), metric("damage", true)),
        ns.L.fightHealing:format(metric("healing"), metric("healing", true)),
        ns.L.fightTaken:format(metric("taken"), metric("interrupts")),
    }
    for _, key in ipairs({ "damage", "healing", "taken", "interrupts" }) do
        local value = combat and combat[key]
        if value then
            lines[#lines + 1] = ns.L.metricCoverage:format(ns.L.metricNames[key], ns.FormatDuration(value.seconds))
        end
    end
    return lines
end

function ns.FindPlayers(filter)
    local db = ns.GetDatabase()
    local result = {}
    if not db then return result end
    local query = (filter.query or ""):lower()
    for guid, player in pairs(db.players) do
        if not ns.IsOwnPlayerGUID or not ns.IsOwnPlayerGUID(guid) then
            local stats = ns.GetRunStatistics(guid, db.runs)
            local seconds = ns.GetGroupTime(guid)
            if player.name:lower():find(query, 1, true)
                and (not filter.class or player.class == filter.class)
                and (not filter.role or stats.roles[filter.role] or player.role == filter.role)
            and ns.MatchesRunFilters(stats, nil, filter.minRuns or 0, filter.minSuccess)
                and seconds >= (filter.minHours or 0) * 3600
                and (not filter.minTrust or (stats.trust and stats.trust >= filter.minTrust))
                and (not filter.maxDeaths or (stats.deathRate and stats.deathRate <= filter.maxDeaths)) then
                result[#result + 1] = { key = guid, label = player.name, player = player,
                    stats = stats, groupedTime = seconds }
            end
        end
    end
    local sort = filter.sort or "name"
    table.sort(result, function(a, b)
        local av, bv
        if sort == "runs" then av, bv = a.stats.total, b.stats.total
        elseif sort == "lastSeen" then av, bv = a.player.lastSeen, b.player.lastSeen
        elseif sort == "groupedTime" then av, bv = a.groupedTime, b.groupedTime
        elseif sort == "trust" then av, bv = a.stats.trust, b.stats.trust end
        if av ~= bv then
            if av == nil then return false end
            if bv == nil then return true end
            return av > bv
        end
        if a.label == b.label then return a.key < b.key end
        return a.label < b.label
    end)
    return result
end

function ns.MatchesRunFilters(stats, role, minRuns, minPercent)
    return (not role or stats.roles[role])
        and stats.total >= minRuns
        and (not minPercent or (stats.rate and stats.rate * 100 >= minPercent))
end

function ns.FormatRunStatistics(stats)
    local percent = stats.rate and ("%.0f%%"):format(stats.rate * 100) or ns.L.noRate
    return ns.L.successRate:format(percent, stats.success + stats.abandoned)
end

function ns.FormatTrust(stats)
    return ns.L.trust:format(stats.trust and (stats.trust .. "/100") or ns.L.noRate)
end

local function comparable(member)
    return member and member.deathSeconds and member.deathSeconds >= 60
        and member.deaths ~= nil
end

function ns.CompareDeaths(group, guid)
    if not group or not group.roster then return end
    local deaths, seconds, count = 0, 0, 0
    for memberGUID in pairs(group.roster) do
        local member = group.members[memberGUID]
        if comparable(member) then
            deaths = deaths + member.deaths
            seconds = seconds + member.deathSeconds
            count = count + 1
        end
    end
    if count < 2 then return end
    local mean = 3600 * deaths / seconds
    local member = group.roster[guid] and group.members[guid]
    return mean, count, comparable(member) and 3600 * member.deaths / member.deathSeconds or nil
end
