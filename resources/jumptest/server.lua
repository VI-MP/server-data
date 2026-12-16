-- jumptest: /jumptest [styles...]. Needs one bot started with `vimp-bot --jumptest` (it joins as "jumpbot").
-- For each style (vimp_jump_style, one of the client's jump ways) the bot does a round of 3 standing, 3 walking
-- and 3 running jumps in front of the player who typed it; that player's game measures each jump of the bot's
-- copy (client.lua) and prints PASS/FAIL per jump and a summary per style.

-- The ways compared by default (client/vimp.cpp kJumpWays): 18 the default now, TASK_JUMP and, when no jump
-- animation comes in 400 ms, the sender's height; 5 only the height (before); 15 only TASK_JUMP. Others: 16 as 18
-- after 150 ms, 17 clearing a standing copy first, 6 TASK_CLIMB, 9 TASK_CLIMB and the height, 8 _TASK_JUMP_2 and
-- the height (jumptest 12-15: none better).
local DEFAULT_STYLES = { 18, 5, 15 }

local run = nil -- { tester, bot, styles, i }

-- What the bot does each round (`set jumptest_plan walk`, read at each round): its number goes to the bot with
-- jumptest:go (bot/src/jumptest.rs plan()).
local PLANS = { jumps = 0, walk = 1, stand = 2, run = 3, runjump = 4, aim = 5, aimrun = 6, walkjump = 7 }
local function planNow()
    local p = GetConvar('jumptest_plan', 'jumps')
    return PLANS[p] or tonumber(p) or 0, p
end
local lastTester = nil -- the summary comes after the run ends

local function say(target, text)
    print(text) -- the server log names the resource
    if target and target > 0 then
        TriggerClientEvent('chat:addMessage', target, '[jumptest] ' .. text)
    end
end

local function findBot()
    for _, p in ipairs(GetPlayers()) do
        local n = GetPlayerName(p)
        if n and n:lower():find('^jumpbot') then return tonumber(p) end
    end
end

local function finish(why)
    if not run then return end
    SetConvarReplicated('vimp_jump_style', '')
    lastTester = run.tester
    TriggerClientEvent('jumptest:done', run.tester, why)
    say(run.tester, 'over (' .. why .. '); jumps are played your own way again')
    run = nil
end

local function nextRound()
    if not run then return end
    run.i = run.i + 1
    local style = run.styles[run.i]
    if not style then return finish('all styles done') end
    SetConvarReplicated('vimp_jump_style', tostring(style))
    local planN, planName = planNow()
    TriggerClientEvent('jumptest:round', run.tester, run.bot, style, run.i, #run.styles, planName)
    -- A moment for the style to reach the player's game, then the bot goes.
    SetTimeout(1500, function()
        if not run then return end
        -- Where the player is: from their game (jumptest:here), else the server's last position of them.
        local h = run.here
        if not h then
            local c = GetEntityCoords(GetPlayerPed(run.tester))
            if c.x ~= 0.0 or c.y ~= 0.0 then h = { c.x, c.y, c.z } end
        end
        if h then
            TriggerClientEvent('jumptest:go', run.bot, run.tester, h[1] + 0.0, h[2] + 0.0, h[3] + 0.0, (h[4] or -1.0) + 0.0, planN)
        else
            TriggerClientEvent('jumptest:go', run.bot, run.tester)
        end
    end)
end

local function start(tester, args)
    local bot = findBot()
    if not bot then
        return say(tester, 'no bot: start `vimp-bot --jumptest --server <this server>` first (it joins as jumpbot)')
    end
    local styles = {}
    for _, a in ipairs(args) do
        local n = tonumber(a)
        if n and n >= 0 and n <= 30 then styles[#styles + 1] = math.floor(n) end
    end
    if #styles == 0 then styles = DEFAULT_STYLES end
    if run then finish('started again') end
    run = { tester = tester, bot = bot, styles = styles, i = 0 }
    say(tester, ('%d style(s): %s. Stand still and look at the bot (5 m in front of you).'):format(#styles, table.concat(styles, ', ')))
    nextRound()
end

-- For unattended runs: `set jumptest_auto "5 15"` starts the test by itself once a player (not a bot) and the bot
-- have both been in for jumptest_auto_wait seconds (default 30), once per server start.
CreateThread(function()
    local styles = GetConvar('jumptest_auto', '')
    if styles == '' then return end
    local wait = tonumber(GetConvar('jumptest_auto_wait', '30')) or 30
    local since = nil
    while true do
        Wait(1000)
        local tester
        for _, p in ipairs(GetPlayers()) do
            local n = GetPlayerName(p)
            if n and not n:lower():find('^jumpbot') then tester = tonumber(p) break end
        end
        if tester and findBot() then
            since = since or GetGameTimer()
            if GetGameTimer() - since >= wait * 1000 then
                print('jumptest_auto: starting for player ' .. tester)
                local args = {}
                for a in styles:gmatch('%S+') do args[#args + 1] = a end
                start(tester, args)
                return
            end
        else
            since = nil
        end
    end
end)

RegisterCommand('jumptest', function(src, args)
    local tester = src
    if src == 0 then
        local who = table.remove(args, 1) or ''
        tester = tonumber(who)
        if who == 'any' then
            for _, p in ipairs(GetPlayers()) do
                local n = GetPlayerName(p)
                if n and not n:lower():find('^jumpbot') then tester = tonumber(p) break end
            end
        end
        if not tester or not GetPlayerName(tester) then
            return print('from the console: jumptest <player id | any> [styles...]')
        end
    end
    if args[1] == 'stop' then return finish('stopped') end
    start(tester, args)
end, false)

RegisterNetEvent('jumptest:jump', function(kind, n, height)
    if run and source == run.bot then
        TriggerClientEvent('jumptest:jump', run.tester, kind, n, height)
    end
end)

RegisterNetEvent('jumptest:seg', function(...)
    if run and source == run.bot then
        TriggerClientEvent('jumptest:seg', run.tester, ...)
    end
end)

RegisterNetEvent('jumptest:here', function(x, y, z, heading)
    if run and source == run.tester and tonumber(x) and tonumber(y) and tonumber(z) then
        run.here = { tonumber(x), tonumber(y), tonumber(z), tonumber(heading) }
    end
end)

RegisterNetEvent('jumptest:roundend', function()
    -- After the client's last measurement (1.8 s).
    if run and source == run.bot then SetTimeout(2500, nextRound) end
end)

RegisterNetEvent('jumptest:result', function(line)
    local src = source
    if type(line) == 'string' and (run and src == run.tester or src == lastTester) then say(src, line:sub(1, 300)) end
end)

AddEventHandler('playerDropped', function()
    if run and (source == run.tester or source == run.bot) then finish('a player left') end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then SetConvarReplicated('vimp_jump_style', '') end
end)

-- From the server console, for A/B runs: `jt_setr <convar> <value>` sets a replicated convar now (the console has no
-- `setr` once the server runs), e.g. `jt_setr jumptest_plan stand` or `jt_setr vimp_stop_slide 0.6`.
RegisterCommand('jt_setr', function(src, args)
    if src ~= 0 or not args[1] then return end
    local v = table.concat(args, ' ', 2)
    SetConvarReplicated(args[1], v)
    print(('jt_setr: %s = "%s"'):format(args[1], v))
end, true)

-- From the server console: `jt_probe <self|copy> [variant]` makes the tester's own ped or the bot's copy jump with
-- TASK_JUMP from the tester's client and logs which tasks come and go (GET_IS_TASK_ACTIVE 0-599) for 1.5 s.
-- Variants (what comes first): 0 nothing, 1 CLEAR_PED_TASKS, 2 move rate 1, 3 FORCE_PED_MOTION_STATE idle,
-- 4 a small push forward, 5 TASK_STAND_STILL(1) then the jump a frame later, 6 just watch (no jump).
RegisterCommand('jt_probe', function(src, args)
    if src ~= 0 then return end
    local tester, bot
    for _, p in ipairs(GetPlayers()) do
        local n = GetPlayerName(p)
        if n and n:lower():find('^jumpbot') then bot = tonumber(p) elseif n then tester = tonumber(p) end
    end
    if not tester then return print('jt_probe: no player') end
    lastTester = tester
    TriggerClientEvent('jumptest:probe', tester, bot or -1, args[1] or 'self', tonumber(args[2] or '0') or 0)
    print(('jt_probe: %s variant %s sent to %d'):format(args[1] or 'self', args[2] or '0', tester))
end, true)
