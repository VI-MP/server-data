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

local function host(configure)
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
    env.GetPlayers = function()
        local ids = {}
        for id in pairs(h.players) do ids[#ids+1] = tostring(id) end
        table.sort(ids, function(a,b) return tonumber(a) < tonumber(b) end)
        return ids
    end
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
            pos = copy(self.config.Lobby) }
        self:emit(id, 'derby:hello')
    end
    function h:walk(id, point)
        self.players[id].pos = copy(point)
        self.peds[100+id] = nil
    end
    function h:pad(id, index)
        self:walk(id, assert(self.config.Arenas[index or 1].entry, 'missing configured entry pad'))
    end
    function h:seat(id, point)
        self.peds[100+id] = 1000+id
        self.vehicles[1000+id] = {seat=100+id, pos=copy(point)}
        self.players[id].pos = copy(point)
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
        local out = self:messages('derby:state')
        return assert(out[#out], 'no broadcast state').args[1]
    end
    function h:stats(name)
        return env.json.decode(self.kvp['stats:license:' .. name] or '{}')
    end
    assert(loadfile('config.lua', 't', env))()
    if configure then configure(env.Config) end
    h.config = env.Config
    assert(loadfile('zone.lua', 't', env))()
    assert(loadfile('server.lua', 't', env))()
    h.config = env.Config
    h.zone = env.Zone
    h:advance(0)
    return h
end

local function start(h, ...)
    for i, name in ipairs({...}) do h:add(i, name); h:pad(i) end
    h:advance(math.ceil((h.config.Entry.dwellMs + 1000)/250)*250)
    h:command(0, 'ddadmin', 'start')
    local state = h:state()
    equal(state.phase, 'preparing', 'phase after console start')
    return state.matchId
end

local function seatAtSlot(h, id)
    local out = h:messages('derby:prepare', id)
    local prep = assert(out[#out], 'missing prepare for driver').args[1]
    h:seat(id, prep.slot)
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
        h:seat(id, { x = -301, y = 454, z = 41 })
    end
end

local function damagesTo(h, id) return #h:messages('derby:damaged', id) end

return { copy=copy, equal=equal, contains=contains, host=host, start=start,
         ready=ready, seatAtSlot=seatAtSlot, damagesTo=damagesTo }
