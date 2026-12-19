-- Execute the Derby server scripts with a deterministic FiveM/VI:MP host double.
-- Run from the resource directory: lua5.4 tests/server_spec.lua
local function copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, item in pairs(v) do out[k] = copy(item) end
    return out
end

local function equal(actual, expected, label)
    if actual ~= expected then
        error(('%s: expected %s, got %s'):format(label, tostring(expected), tostring(actual)), 2)
    end
end

local function contains(rows, id)
    for _, r in ipairs(rows or {}) do if r.id == id then return r end end
end

local function host()
    local h = { now = 10000, serial = 0, jobs = {}, events = {}, commands = {}, output = {},
        players = {}, peds = {}, vehicles = {}, kvp = {}, json = {}, logs = {} }
    local env = setmetatable({ math = setmetatable({ randomseed = function() end,
        random = function(first) return first end }, { __index = math }) }, { __index = _G })
    local function addJob(ms, thread)
        h.serial = h.serial + 1
        h.jobs[#h.jobs + 1] = { at = h.now + ms, n = h.serial, thread = thread }
    end
    env.CreateThread = function(fn) addJob(0, coroutine.create(fn)) end
    env.Wait = coroutine.yield
    env.SetTimeout = function(ms, fn) addJob(ms, coroutine.create(fn)) end
    env.GetGameTimer = function() return h.now end
    env.GetCurrentResourceName = function() return 'vimp-derby' end
    function h:advance(ms)
        local finish = self.now + ms
        local runs = 0
        while true do
            table.sort(self.jobs, function(a, b) return a.at < b.at or a.at == b.at and a.n < b.n end)
            if not self.jobs[1] or self.jobs[1].at > finish then break end
            runs = runs + 1
            assert(runs < 10000, 'scheduler did not advance')
            local job = table.remove(self.jobs, 1)
            self.now = job.at
            local ok, wait = coroutine.resume(job.thread)
            assert(ok, debug.traceback(job.thread, tostring(wait)))
            if coroutine.status(job.thread) ~= 'dead' then addJob(math.max(wait or 0, 1), job.thread) end
        end
        self.now = finish
    end
    env.RegisterNetEvent = function(name, fn) h.events[name] = fn end
    env.AddEventHandler = env.RegisterNetEvent
    env.RegisterCommand = function(name, fn, restricted)
        h.commands[name] = { fn = fn, restricted = restricted }
    end
    env.TriggerClientEvent = function(name, target, ...)
        h.output[#h.output + 1] = { name = name, target = target, args = copy(table.pack(...)) }
    end
    env.print = function(...) h.logs[#h.logs + 1] = string.format('%s', (...)) end
    env.GetPlayerName = function(id) local p = h.players[tonumber(id)]; return p and p.name end
    env.GetPlayerIdentifierByType = function(id, kind)
        local p = h.players[tonumber(id)]
        if p and kind == 'license' then return p.license end
    end
    env.GetPlayerPed = function(id) return h.players[tonumber(id)] and 100 + tonumber(id) or 0 end
    env.GetVehiclePedIsIn = function(ped) return h.peds[ped] or 0 end
    env.GetPedInVehicleSeat = function(veh, seat) return seat == -1 and (h.vehicles[veh] or {}).seat or 0 end
    local vector = {
        __sub = function(a, b) return setmetatable({ x = a.x-b.x, y = a.y-b.y, z = a.z-b.z }, getmetatable(a)) end,
        __len = function(v) return math.sqrt(v.x^2 + v.y^2 + v.z^2) end,
    }
    env.GetEntityCoords = function(entity)
        return setmetatable(copy(h.vehicles[entity] and h.vehicles[entity].pos or
               (h.players[entity - 100] and h.players[entity - 100].pos) or { x = 0, y = 0, z = 0 }), vector)
    end
    env.GetResourceKvpString = function(k) return h.kvp[k] end
    env.SetResourceKvp = function(k, v) h.kvp[k] = v end
    env.StartFindKvp = function(prefix)
        local keys = {}
        for name in pairs(h.kvp) do
            if name:sub(1, #prefix) == prefix then keys[#keys + 1] = name end
        end
        table.sort(keys)
        return { keys = keys, index = 0 }
    end
    env.FindKvp = function(handle) handle.index = handle.index + 1; return handle.keys[handle.index] end
    env.EndFindKvp = function() end
    -- KVP persistence is observable, but these cases are not JSON codec tests.
    env.json = {
        encode = function(value)
            local key = 'json:' .. (#h.json + 1)
            h.json[#h.json + 1] = copy(value)
            return key
        end,
        decode = function(str)
            if str == '{}' then return {} end
            if str == 'null' then return nil end
            return copy(h.json[assert(tonumber(str:match('^json:(%d+)$')), 'invalid JSON test token')])
        end,
    }
    function h:emit(src, event, ...)
        env.source = src
        assert(self.events[event], 'missing event: ' .. event)(...)
        env.source = nil
    end
    function h:command(src, cmd, ...)
        local spec = assert(self.commands[cmd], 'missing command: ' .. cmd)
        spec.fn(src, {...})
    end
    function h:add(id, name, license)
        self.players[id] = { name = name, license = license or 'license:' .. name,
            pos = { x = -301, y = 454, z = 41 } }
        self.peds[100 + id] = 1000 + id
        self.vehicles[1000 + id] = { seat = 100 + id, pos = copy(self.players[id].pos) }
        self:emit(id, 'derby:hello')
    end
    function h:drop(id)
        self.players[id] = nil
        self.vehicles[1000 + id] = nil
        self.peds[100 + id] = nil
        self:emit(id, 'playerDropped')
    end
    function h:messages(name, target)
        local out = {}
        for _, e in ipairs(self.output) do
            if e.name == name and (target == nil or target == e.target) then out[#out + 1] = e end
        end
        return out
    end
    function h:state()
        local out = self:messages('derby:state', -1)
        return assert(out[#out], 'no broadcast state').args[1]
    end
    function h:stats(name)
        return env.json.decode(self.kvp['stats:license:' .. name] or '{}')
    end
    assert(loadfile('config.lua', 't', env))()
    assert(loadfile('zone.lua', 't', env))()
    assert(loadfile('server.lua', 't', env))()
    h.config = env.Config
    h.zone = env.Zone
    h:advance(0)
    return h
end

local function start(h, ...)
    for i, name in ipairs({...}) do h:add(i, name) end
    h:command(0, 'ddadmin', 'start')
    local state = h:state()
    equal(state.phase, 'preparing', 'phase after console start')
    return state.matchId
end

local function seatAtSlot(h, id)
    local out = h:messages('derby:prepare', id)
    local prep = assert(out[#out], 'missing prepare for driver').args[1]
    h.vehicles[1000 + id].pos = copy(prep.slot)
end

local function ready(h, match, ...)
    local ids = {...}
    for _, id in ipairs(ids) do
        seatAtSlot(h, id)
        h:emit(id, 'derby:ready', match)
    end
    h:advance(1000)
    equal(h:state().phase, 'countdown', 'phase after ready')
    h:advance(1000 * h.config.StartCountdown)
    equal(h:state().phase, 'running', 'phase after countdown')
    for _, id in ipairs(ids) do
        h.vehicles[1000 + id].pos = copy(h.players[id].pos)
    end
end

local function damagesTo(h, id) return #h:messages('derby:damaged', id) end

local cases = {
    {'lobby starts when full enough; opt-out and late join are queue-only', function()
        local h = host()
        equal(h.commands.dd.restricted, false, '/dd is public')
        equal(h.commands.ddadmin.restricted, true, '/ddadmin requires ACE')
        h:add(1, 'A')
        h:advance(1000)
        equal(h:state().phase, 'waiting', 'one player cannot autostart')
        h:add(2, 'B')
        h:advance(1000)
        equal(h:state().phase, 'lobby', 'enough players')
        h:command(2, 'dd', 'salir')
        h:advance(1000)
        equal(h:state().phase, 'waiting', 'opt-out ends lobby countdown')
        h:command(2, 'dd', 'entrar')
        h:advance(1000)
        h:advance(1000 * h.config.LobbyCountdown)
        local match = h:state().matchId
        ready(h, match, 1, 2)
        h:add(3, 'C')
        h:advance(1000)
        equal(h:state().phase, 'running', 'late join does not change phase')
        equal(#h:messages('derby:prepare', 3), 0, 'late join does not spawn')
        equal(contains(h:state().queue, 3).name, 'C', 'late join queues for next match')
        h:emit(3, 'derby:ready', match)
        equal(contains(h:state().alive, 3), nil, 'late join is not an active racer')
    end},
    {'prep timeout cleans up and does not award a default winner', function()
        local h = host()
        local match = start(h, 'A', 'B')
        h:emit(1, 'derby:ready', match + 1)
        h:emit(1, 'derby:ready', match)
        h:advance(h.config.PrepareTimeout * 1000)
        equal(h:state().phase, 'lobby', 'unready match is cancelled')
        equal(#h:state().queue, 2, 'both connected players are requeued')
        equal(h:stats('A').wins, nil, 'cancelled match awards no win')
        equal(#h:messages('derby:cleanup', 1), 1, 'cleanup sent once')
        equal(h:messages('derby:sweep')[1].args[1], match, 'sweep is scoped to cancelled match')
    end},
    {'ticks, per-match telemetry and duplicate readiness do not regress phase', function()
        local h = host()
        local match = start(h, 'A', 'B')
        h:emit(1, 'derby:ready', match)
        h:emit(1, 'derby:ready', match)
        h:emit(1, 'derby:failed', match, 'late spawn result')
        h:emit(2, 'derby:failed', match + 1, 'stale from another round')
        h:emit(2, 'derby:ready', match)
        h:advance(1000)
        equal(h:state().phase, 'countdown', 'accepted ready supersedes late failure')
        equal(#h:state().alive, 2, 'late failure during prepare leaves everyone alive')
        h:emit(1, 'derby:failed', match, 'out of phase')
        h:advance(h.config.StartCountdown * 1000)
        equal(h:state().phase, 'running', 'late failure during countdown ignored')
        h:emit(1, 'derby:failed', match, 'out of phase')
        equal(#h:state().alive, 2, 'late failure during running ignored')
        equal(#h:messages('derby:go', 1), 1, 'one GO packet')
    end},
    {'timeout rewards surviving players once and cleans two consecutive rounds', function()
        local h = host()
        local first = start(h, 'A', 'B')
        ready(h, first, 1, 2)
        h:advance(h.config.MatchDuration * 1000)
        equal(h:state().phase, 'ended', 'timeout phase')
        equal(h:state().winner.draw, true, 'timeout with two survivors is a draw')
        for _, name in ipairs({'A', 'B'}) do
            equal(h:stats(name).played, 1, 'earned one played round')
            equal(h:stats(name).points, h.config.Points.survivedTimeout, 'earned timeout reward')
        end
        h:advance(h.config.EndScreen * 1000)
        equal(h:state().phase, 'lobby', 'return to lobby')
        equal(#h:messages('derby:cleanup', 1), 1, 'first cleanup')
        h:command(0, 'ddadmin', 'start')
        local second = h:state().matchId
        assert(second ~= first, 'round IDs must differ')
        ready(h, second, 1, 2)
        h:emit(1, 'derby:out', first, 'fell')
        equal(#h:state().alive, 2, 'old round does not alter new one')
        h:command(0, 'ddadmin', 'stop')
        h:advance(3000)
        equal(h:messages('derby:cleanup', 1)[2].args[1], second, 'second cleanup has second ID')
        equal(h:stats('A').played, 1, 'admin cancellation is not scored')
    end},
    {'only the current driver with nearby synchronized vehicles can damage an opponent', function()
        local h = host()
        local match = start(h, 'A', 'B', 'C')
        local cfg = h.config
        ready(h, match, 1, 2, 3)
        local function hit(speed) h:emit(1, 'derby:hit', match, 2, speed) end
        hit(20)
        equal(damagesTo(h, 2), 0, 'starting grace suppresses hits')
        h:advance(cfg.StartGraceSeconds * 1000 + 1)
        local upper = math.huge
        for _, speed in ipairs({0/0, upper, -upper, -10, 0, cfg.RamMinDeltaV / 2, {}, 'invalid'}) do hit(speed) end
        equal(damagesTo(h, 2), 0, 'non-finite, malformed, or implausibly weak impact')
        h.vehicles[1002].pos.x = -355
        hit(20)
        h:advance(300)
        equal(damagesTo(h, 2), 0, 'distant vehicles')
        h.vehicles[1002].pos.x = -301
        h.vehicles[1002].seat = 0
        hit(20)
        h:advance(300)
        equal(damagesTo(h, 2), 0, 'target not seated at the wheel')
        h.vehicles[1002].seat = 102
        hit(20)
        h:advance(300)
        equal(damagesTo(h, 2), 1, 'confirmed nearby vehicle damage')
        local damage = h:messages('derby:damaged', 2)[1].args[2]
        assert(damage >= cfg.RamMinDamage and damage <= cfg.RamMaxDamage, 'damage must respect the configured cap')
        hit(20)
        h:advance(300)
        equal(damagesTo(h, 2), 1, 'one hit per cooldown window')
        h:advance(cfg.RamCooldownMs + 1)
        hit(20)
        h:advance(300)
        equal(damagesTo(h, 2), 2, 'next cooldown window can accept another valid hit')
        h:advance(cfg.RamCooldownMs + 1)
        h.peds[101] = 2001
        h.vehicles[2001] = { seat = 101, pos = copy(h.vehicles[1001].pos) }
        hit(20)
        h:advance(300)
        equal(damagesTo(h, 2), 2, 'substitute vehicle cannot deal round-car damage')
    end},
    {'validated ram is the only kill credit, no duplicate result after disconnect', function()
        local h = host()
        local match = start(h, 'A', 'B', 'C')
        ready(h, match, 1, 2, 3)
        h:advance(h.config.StartGraceSeconds * 1000 + 1)
        h:emit(2, 'derby:hp', match, 0/0)
        h:emit(2, 'derby:hp', match, -math.huge)
        h:advance(1000)
        equal(#h:state().alive, 3, 'bad telemetry cannot eliminate the participant')
        equal(contains(h:state().alive, 2).hp, h.config.MaxHealth, 'bad telemetry does not change health')
        h:emit(1, 'derby:hit', match, 2, 20)
        h:advance(300)
        equal(damagesTo(h, 2), 1, 'first ram confirmed')
        h:emit(2, 'derby:out', match, 'fell', 3)
        equal(h:stats('A').kills, 1, 'accepted collision gets credit')
        equal(h:stats('C').kills, nil, 'unsupported client attribution ignored')
        h:emit(2, 'derby:out', match, 'fell', 3)
        equal(h:stats('A').kills, 1, 'duplicate exit not counted')
        h:drop(2)
        h:add(2, 'Replacement')
        h:emit(2, 'derby:out', match, 'fell', 1)
        h:drop(3)
        equal(h:state().winner.name, 'A', 'one survivor wins')
        equal(h:stats('A').wins, 1, 'win awarded once')
        equal(h:stats('Replacement').played, nil, 'old round not credited to reused ID')
        equal(h:stats('B').played, 1, 'played round stays with original license')
        equal(h:stats('C').played, 1, 'disconnect preserves original stats')
        h:emit(1, 'derby:out', match, 'fell')
        equal(h:stats('A').wins, 1, 'ending is idempotent')
    end},
    {'delayed seat updates corroborate only the same live entrants', function()
        local h = host()
        local match = start(h, 'A', 'B', 'C')
        ready(h, match, 1, 2, 3)
        h:advance(h.config.StartGraceSeconds * 1000 + 1)
        h.vehicles[1002].seat = 0
        h:emit(1, 'derby:hit', match, 2, 20)
        equal(damagesTo(h, 2), 0, 'missing seat cannot apply damage immediately')
        h:advance(100)
        h.vehicles[1002].seat = 102
        h:advance(200)
        equal(damagesTo(h, 2), 1, 'one retry corroborated')
        h:advance(h.config.RamCooldownMs + 1)
        h.vehicles[1002].seat = 0
        h:emit(1, 'derby:hit', match, 2, 20)
        h:drop(2)
        h:add(2, 'Replacement')
        h:advance(300)
        equal(damagesTo(h, 2), 1, 'old delayed hit not applied to reused ID')
    end},
    {'admin position capture expires and rejects non-finite values', function()
        local h = host()
        h:add(1, 'A')
        h:emit(1, 'derby:captured', -300, 450, 40, 0.0)
        equal(h.kvp.lobby, nil, 'unsolicited capture is ignored')
        h:command(1, 'ddadmin', 'setlobby')
        h:emit(1, 'derby:captured', 0/0, 450, 40, 0.0)
        equal(h.kvp.lobby, nil, 'non-finite coordinate is ignored')
        h:command(1, 'ddadmin', 'setlobby')
        h:advance(11000)
        h:emit(1, 'derby:captured', -300, 450, 40, 0.0)
        equal(h.kvp.lobby, nil, 'old capture is ignored')
        h:command(1, 'ddadmin', 'setlobby')
        h:emit(1, 'derby:captured', -301, 450, 40, 0.0)
        assert(h.kvp.lobby, 'finite live capture is saved')
        equal(#h:messages('derby:lobbyPoint'), 1, 'one broadcast for valid save')
        h:emit(1, 'derby:captured', -302, 450, 40, 0.0)
        equal(#h:messages('derby:lobbyPoint'), 1, 'capture intent is single use')
    end},
    {'a different resource stop does not clean the active match', function()
        local h = host()
        local match = start(h, 'A', 'B')
        ready(h, match, 1, 2)
        h:emit(0, 'onResourceStop', 'another-resource')
        equal(#h:messages('derby:cleanup'), 0, 'unrelated resource stop')
        h:emit(0, 'onResourceStop', 'vimp-derby')
        equal(#h:messages('derby:cleanup'), 2, 'cleanup for two participants')
        equal(h:messages('derby:sweep')[1].args[1], match, 'stop sweep only matches this round')
    end},
    {'circle shrink and polygon containment use the actual shared geometry', function()
        local h = host()
        local match = start(h, 'A', 'B')
        ready(h, match, 1, 2)
        local a = h:state().arena
        equal(h.zone.inside(a, a.x + a.radius * 0.9, a.y), true, 'point begins inside')
        h:advance((h.config.ShrinkAfter + h.config.ShrinkDuration) * 1000)
        local b = h:state().arena
        equal(b.radius, math.min(h.config.ShrinkMinRadius, a.radius), 'shrink reaches minimum radius')
        equal(h.zone.inside(b, a.x + a.radius * 0.9, a.y), false, 'same point ends outside')
        local p = h.zone.prepare({ polygon = {{0,0},{6,0},{6,4},{0,4}} })
        equal(p.x, 3, 'polygon centroid X')
        equal(p.y, 2, 'polygon centroid Y')
        equal(h.zone.inside(p, 5.5, 2), true, 'full polygon contains point')
        p.scale = 0.5
        equal(h.zone.inside(p, 5.5, 2), false, 'scaled polygon excludes point')
    end},
}

local passed, failed = 0, 0
for _, c in ipairs(cases) do
    local ok, err = xpcall(c[2], debug.traceback)
    if ok then
        passed = passed + 1
        print('PASS ' .. c[1])
    else
        failed = failed + 1
        io.stderr:write('FAIL ' .. c[1] .. '\n' .. err .. '\n')
    end
end
print(('%d passed, %d failed'):format(passed, failed))
if failed > 0 then os.exit(1) end
