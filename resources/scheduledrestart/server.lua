-- scheduledrestart: restarts at set times of day, or in N minutes, the way txAdmin's scheduler does. Players are
-- warned in the chat (30, 15, 10, 5, 3 and 1 minutes, 30 and 10 seconds before), nobody new gets in during the last
-- minute, then the server runs `quit <message>`: every player is put out with that message, the resources stop
-- (onResourceStop: they save) and the process exits. A service manager brings it back up (systemd with
-- Restart=always, Docker's restart policy, Pterodactyl).
--
--   add_ace resource.scheduledrestart command.quit allow   needed: this resource runs `quit`
--   set restart_times "05:00 17:00"   times of day, the server's local clock (empty: none)
--   set restart_message "..."         what players read when they are put out
--   restart_in <minutes | 90s> [reason]   from the server window, or a player with ACE command.restart_in
--   restart_cancel                        stops the countdown (ACE command.restart_cancel)
--   restart_status                        when the next restart is
--
-- For resources written for FiveM, it sends txAdmin's events with the same data: txAdmin:events:scheduledRestart at
-- each warning, txAdmin:events:serverShuttingDown before `quit`.

local WARN = { 1800, 900, 600, 300, 180, 60, 30, 10 }
local CLOSED = 60   -- nobody new gets in this many seconds before
local DEFAULT_MESSAGE = 'The server is restarting. Come back in a few minutes.'

local endsAt, reason, run = nil, '', 0
local lastScheduled   -- "HH:MM" of the last time that started a countdown, so it starts once

local function message() return GetConvar('restart_message', DEFAULT_MESSAGE) end

local function reply(src, text)
    if src == 0 then print(text) else TriggerClientEvent('chat:addMessage', src, { args = { 'restart', text } }) end
end

local function inWords(secs)
    if secs >= 60 then
        local m = (secs + 30) // 60
        return m == 1 and 'in 1 minute' or ('in %d minutes'):format(m)
    end
    return ('in %d seconds'):format(secs)
end

local function warn(secs)
    local text = 'The server restarts ' .. inWords(secs) .. (reason ~= '' and (' (' .. reason .. ')') or '') .. '.'
    TriggerClientEvent('chat:addMessage', -1, { args = { 'RESTART', text } })
    TriggerEvent('txAdmin:events:scheduledRestart', { secondsRemaining = secs, translatedMessage = text })
    print('scheduledrestart: ' .. text)
end

local function finish(id)
    if run ~= id then return end
    local text = message()
    TriggerEvent('txAdmin:events:serverShuttingDown', { delay = 1000, author = 'scheduledrestart', message = text })
    print('scheduledrestart: restarting now')
    -- the others' handlers of serverShuttingDown run first (a save), then quit
    SetTimeout(1000, function()
        if run ~= id then return end
        ExecuteCommand('quit ' .. text)
        -- A server without `quit` (before VI:MP 0.3.8): the players are put out, the process keeps running.
        SetTimeout(5000, function()
            if run ~= id then return end
            for _, p in ipairs(GetPlayers()) do DropPlayer(p, text) end
            print('scheduledrestart: this server has no quit command; the players were put out, stop it yourself')
        end)
    end)
end

local function start(secs, why)
    secs = math.floor(secs)
    run = run + 1
    local id = run
    endsAt, reason = os.time() + secs, why or ''
    warn(secs)
    for _, at in ipairs(WARN) do
        if at < secs then SetTimeout((secs - at) * 1000, function() if run == id then warn(at) end end) end
    end
    SetTimeout(secs * 1000, function() finish(id) end)
end

local function cancel()
    if not endsAt then return false end
    run = run + 1
    endsAt, reason = nil, ''
    TriggerClientEvent('chat:addMessage', -1, { args = { 'RESTART', 'The restart was called off.' } })
    print('scheduledrestart: called off')
    return true
end

-- "15", "15m" -> 900; "90s" -> 90
local function parse(s)
    local n, unit = tostring(s or ''):lower():match('^(%d+)([ms]?)$')
    if not n then return nil end
    return tonumber(n) * (unit == 's' and 1 or 60)
end

-- The times in restart_times, as minutes of the day.
local function times()
    local out = {}
    for h, m in GetConvar('restart_times', ''):gmatch('(%d%d?):(%d%d)') do
        h, m = tonumber(h), tonumber(m)
        if h < 24 and m < 60 then out[#out + 1] = { at = h * 60 + m, name = ('%02d:%02d'):format(h, m) } end
    end
    return out
end

-- Every 10 s: a set time less than 30 minutes away starts the countdown, once.
CreateThread(function()
    while true do
        if not endsAt then
            local t = os.date('*t')
            local now = t.hour * 60 + t.min + t.sec / 60
            for _, s in ipairs(times()) do
                local ahead = (s.at - now) % 1440
                if ahead > 0 and ahead <= WARN[1] / 60 and lastScheduled ~= s.name then
                    lastScheduled = s.name
                    start(ahead * 60, 'scheduled, ' .. s.name)
                    break
                end
            end
        end
        Wait(10000)
    end
end)

AddEventHandler('playerConnecting', function(_, setKickReason)
    if endsAt and endsAt - os.time() <= CLOSED then
        setKickReason(message())
        CancelEvent()
    end
end)

RegisterCommand('restart_in', function(src, args)
    local secs = parse(args[1])
    if not secs or secs < 10 or secs > 24 * 3600 then return reply(src, 'usage: restart_in <minutes | seconds with s, such as 90s> [reason]') end
    if endsAt then return reply(src, 'a restart is already coming: restart_cancel first') end
    start(secs, table.concat(args, ' ', 2))
end, true)

RegisterCommand('restart_cancel', function(src)
    if not cancel() then reply(src, 'no restart is coming') end
end, true)

RegisterCommand('restart_status', function(src)
    local list = {}
    for _, s in ipairs(times()) do list[#list + 1] = s.name end
    local set = #list > 0 and (' Set times: ' .. table.concat(list, ', ') .. '.') or ' No set times (restart_times).'
    if endsAt then reply(src, 'The server restarts ' .. inWords(math.max(0, endsAt - os.time())) .. '.' .. set)
    else reply(src, 'No restart is coming.' .. set) end
end, true)
