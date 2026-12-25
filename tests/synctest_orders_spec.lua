-- synctest's server side with a server made of tables: `lua5.4 tests/synctest_orders_spec.lua` from the repository's folder.
-- No game: what is checked is which bot is told what, where it is put and which dimension it and its cars are in.
local files = 'resources/synctest/'
local checks = 0
local function check(ok, label) checks = checks + 1 assert(ok, label) end

local function server(opts)
    local S = { sent = {}, said = {}, people = {}, cars = {}, now = 0, timers = {}, threads = {}, ran = {}, exported = {}, spectate = {} }
    local env = setmetatable({}, { __index = _G })
    local function vec(x, y, z) return { x = x, y = y, z = z } end
    local function person(id) return S.people[tonumber(id)] end
    env.print = function(t) S.said[#S.said + 1] = tostring(t) end
    env.GetPlayers = function()
        local ids = {}
        for id in pairs(S.people) do ids[#ids + 1] = id end
        table.sort(ids)
        for i, id in ipairs(ids) do ids[i] = tostring(id) end
        return ids
    end
    env.GetPlayerName = function(id) return person(id) and person(id).name end
    env.GetPlayerPed = function(id) return tonumber(id) end
    env.GetEntityCoords = function(e)
        local t = S.people[e] or S.cars[e]
        return t and vec(t.x, t.y, t.z) or vec(0.0, 0.0, 0.0)
    end
    env.GetEntityHeading = function(e) return S.people[e] and S.people[e].heading or 0.0 end
    env.IsPedInAnyVehicle = function(e) return S.people[e] ~= nil and S.people[e].seated == true end
    env.GetPlayerRoutingBucket = function(id) return person(id).bucket end
    env.SetPlayerRoutingBucket = function(id, b) person(id).bucket = b S.sent[#S.sent + 1] = { 'bucket', tonumber(id), b } end
    env.SetEntityRoutingBucket = function(v, b) S.cars[v].bucket = b S.sent[#S.sent + 1] = { 'carbucket', v, b } end
    env.GetAllVehicles = function()
        local ids = {}
        for v in pairs(S.cars) do ids[#ids + 1] = v end
        table.sort(ids)
        return ids
    end
    env.NetworkGetEntityOwner = function(v) return S.cars[v] and S.cars[v].owner or 0 end
    env.GetCurrentResourceName = function() return 'synctest' end
    if not opts.old then env.VimpSpectate = function(...) S.spectate[#S.spectate + 1] = { ... } end end
    env.TriggerClientEvent = function(name, to, ...) S.sent[#S.sent + 1] = { name, to, ... } end
    env.RegisterNetEvent = function(name, fn) S.ran[name] = fn end
    env.AddEventHandler = function(name, fn)
        local before = S.ran[name]
        S.ran[name] = before and function(...) before(...) fn(...) end or fn
    end
    env.RegisterCommand = function(name, fn) S.command = fn end
    env.exports = function(name, fn) S.exported[name] = fn end
    env.GetGameTimer = function() return S.now end
    env.SetTimeout = function(ms, fn) S.timers[#S.timers + 1] = { S.now + ms, fn } end
    env.CreateThread = function(fn) S.threads[#S.threads + 1] = { co = coroutine.create(fn), at = 0 } end
    env.Wait = coroutine.yield
    for _, f in ipairs({ 'config.lua', opts.script or 'server.lua' }) do
        assert(loadfile(f:find('/') and f or files .. f, 't', env))()
    end
    if opts.config then opts.config(env.Config) end
    function S.join(id, name, x, y, z, heading)
        S.people[id] = { name = name, x = x or 0.0, y = y or 0.0, z = z or 0.0, heading = heading or 0.0, bucket = 0 }
    end
    function S.leave(id) env.source = id S.ran.playerDropped() S.people[id] = nil end
    function S.event(name, from, ...) env.source = from S.ran[name](...) end
    function S.type(src, line)
        local args = {}
        for w in line:gmatch('%S+') do args[#args + 1] = w end
        S.command(src, args)
    end
    -- The server's clock goes on by `ms`.
    function S.run(ms)
        local till = S.now + ms
        while S.now < till do
            S.now = S.now + 100
            for i = #S.timers, 1, -1 do
                if S.timers[i][1] <= S.now then table.remove(S.timers, i)[2]() end
            end
            for _, t in ipairs(S.threads) do
                if t.at <= S.now and coroutine.status(t.co) ~= 'dead' then
                    local ok, ms2 = coroutine.resume(t.co)
                    assert(ok, ms2)
                    t.at = S.now + (tonumber(ms2) or 0)
                end
            end
        end
    end
    -- What was sent since the last call: `name` to `to` (nil: anyone).
    function S.take() local t = S.sent S.sent = {} return t end
    return S
end
local function find(list, name, to)
    for i = #list, 1, -1 do
        if list[i][1] == name and (to == nil or list[i][2] == to) then return list[i] end
    end
end
local function near(a, b) return math.abs(a - b) < 0.01 end
if arg and arg[1] == '--harness' then return server end

local HUMAN = 1
local ROW = { 'walk', 'run', 'sprint', 'jump', 'runjump', 'crouch', 'aim', 'shoot', 'melee', 'rifle', 'car', 'carride',
    'steer', 'hazards', 'ambulance' }
-- 19 bots: `most` is how many there is room for in a row.
local function lab(most)
    local s = server({ config = function(c) c.autoStartAfter, c.row = nil, most end })
    s.join(HUMAN, 'Tester', 100.0, 200.0, 5.0, 0.0)
    for i, lane in ipairs(ROW) do s.join(10 + i, 'sync-' .. lane, 500.0, 500.0, 5.0) end
    s.join(40, 'sync-duel') s.join(41, 'sync-victim') s.join(42, 'sync-drift') s.join(43, 'sync-swim')
    s.run(4000)
    return s
end

-- As long as there is room every lane lines up.
local s = lab(19)
local first = s.take()
for _, id in ipairs({ 11, 25, 40, 41, 42, 43 }) do
    local go = find(first, 'synctest:go', id)
    check(go ~= nil, 'bot ' .. id .. ' lines up')
    check(go[10] == (id == 43 and 1 or 0), 'only the swimmer has a place of its own')
end
check(not find(first, 'bucket'), 'no one is hidden')

-- With it, the row lines up and the other lanes wait out of sight, each alone.
s = lab(18)
first = s.take()
check(find(first, 'synctest:go', 11) and find(first, 'synctest:go', 25), 'the row lines up')
-- Where the bots would put themselves (Field::lane_x in the bot) if the row were all there is: the ten people's lanes
-- centred and 3 m apart, the cars' after them, 6 m apart.
local SIDE = {}
for i in ipairs(ROW) do SIDE[i] = i <= 10 and (i - 5.5) * 3.0 or 13.5 + (i - 10) * 6.0 end
local function rowAt(list, x, y, label)
    for i, lane in ipairs(ROW) do
        local g = find(list, 'synctest:go', 10 + i)
        check(g and g[10] == 1 and near(g[4], x + SIDE[i]) and near(g[5], y), lane .. ' ' .. label)
    end
end
rowAt(first, -2860.3, -273.1, 'is in its place, as if no one waited')
check(not find(first, 'synctest:go', 40) and s.people[40].bucket == 7840 and s.people[41].bucket == 7841, 'the others wait')
local state = {}
for _, b in ipairs(s.exported.list()) do state[b.lane] = b.state end
check(state.walk == 'running' and state.duel == 'hidden' and state.swim == 'hidden', 'the list says so')

local function stateOf(lab, lane)
    for _, b in ipairs(lab.exported.list()) do if b.lane == lane then return b.state end end
end
local order = s.exported.order

-- Stop one: only that one, and it stays so when another bot comes in.
check(order(HUMAN, 'stop', 'walk') == true, 'stop is accepted')
local sent = s.take()
check(#sent == 1 and sent[1][1] == 'synctest:stop' and sent[1][2] == 11, 'only that bot is told')
check(stateOf(s, 'walk') == 'stopped' and stateOf(s, 'run') == 'running', 'and only its state changes')
s.join(60, 'sync-extra-row')
s.people[60].name = 'sync-3-walk' -- as --suite names them: it never waits
s.run(4000)
sent = s.take()
check(find(sent, 'synctest:go', 60) and find(sent, 'synctest:go', 12), 'the new one lines up with the others')
check(not find(sent, 'synctest:go', 11) and stateOf(s, 'walk') == 'stopped', 'the one stopped by hand stays stopped')
check(order(HUMAN, 'start', 'walk') == true, 'start is accepted')
sent = s.take()
check(#sent == 1 and near(find(sent, 'synctest:go', 11)[4], -2860.3 + SIDE[1]) and stateOf(s, 'walk') == 'running', 'it starts over in its lane of the row')
s.leave(60)

-- A lane that waits comes in front of the player, with its partner on its right.
check(order(HUMAN, 'start', 'victim') == true, 'either of a pair can be asked for')
sent = s.take()
local duel, victim = find(sent, 'synctest:go', 40), find(sent, 'synctest:go', 41)
check(duel and victim and #sent == 4, 'both start, no one else')
check(sent[1][1] == 'bucket' and sent[1][3] == 0 and sent[2][1] == 'synctest:go', 'in sight first, then it starts')
check(near(duel[4], 100.0) and near(duel[5], 200.0) and near(duel[6], 5.0) and near(duel[7], 0.0), 'straight ahead of the player')
check(near(victim[4], 103.0) and near(victim[5], 200.0) and duel[10] == 1 and victim[10] == 1, 'the partner one lane to the right')

-- Facing west: the server gives the player's heading in radians, a bot takes degrees.
s.people[HUMAN].heading = math.pi / 2
order(HUMAN, 'bring', 'duel')
sent = s.take()
check(near(find(sent, 'synctest:go', 40)[7], 90.0), 'the heading goes in degrees')
check(near(find(sent, 'synctest:go', 41)[4], 100.0) and near(find(sent, 'synctest:go', 41)[5], 203.0), 'the right of someone who faces west is north')
s.people[HUMAN].heading = 0.0

-- Somebody on the lane in front: the next one comes beside it. One out of sight is in nobody's way.
s.people[12].x, s.people[12].y = 100.0, 212.0
order(HUMAN, 'bring', 'jump')
check(near(find(s.take(), 'synctest:go', 14)[4], 103.0), 'the nearest free lane')
order(HUMAN, 'hide', 'run')
order(HUMAN, 'bring', 'jump')
check(near(find(s.take(), 'synctest:go', 14)[4], 100.0), 'the lane is free again')

-- What cannot be done says why, and does nothing.
local function refused(why, src, what, lane)
    s.take()
    local ok, reason = order(src, what, lane)
    check(ok == false and reason == why, what .. ' ' .. tostring(lane) .. ': ' .. tostring(reason))
    check(#s.take() == 0, 'nothing was sent')
end
refused('nobot', HUMAN, 'start', 'chute')
refused('nobot', HUMAN, 'start', nil)
refused('order', HUMAN, 'dance', 'walk')
refused('player', 0, 'bring', 'walk')
refused('player', 0, 'goto', 'walk')
refused('hidden', HUMAN, 'goto', 'drift')
s.people[HUMAN].seated = true
refused('incar', HUMAN, 'bring', 'walk')
refused('incar', HUMAN, 'goto', 'walk')
refused('incar', HUMAN, 'start', 'drift')
refused('incar', HUMAN, 'only', 'drift') -- (nor do the others go out of sight)
s.people[HUMAN].seated = false

-- To where a lane is seen from: 5 m into it from its place (its bot starts at 8), 2 m for one with a car.
s.people[11].x, s.people[11].y = -2881.3, -250.0
order(HUMAN, 'goto', 'walk')
local to = s.take()
check(#to == 1 and to[1][1] == 'synctest:beside' and to[1][2] == HUMAN, 'only the player is told')
check(near(to[1][3], -2881.3) and near(to[1][4], -268.1) and near(to[1][5], 4.7) and near(to[1][6], 0.0), 'in front of that lane')
s.people[21].x, s.people[21].y = -2840.0, -250.0
order(HUMAN, 'goto', 'car')
check(near(s.take()[1][4], -271.1), 'farther from a car')
order(HUMAN, 'start', 'swim')
local go = find(s.take(), 'synctest:go', 43)
check(go[10] == 1 and near(go[4], 3147.4), 'the swimmer starts in the water')
order(HUMAN, 'goto', 'swim')
check(find(s.take(), 'synctest:goto', HUMAN) ~= nil, 'and the player is taken there as /synctest water does')

-- Out of sight, its cars go with it; nobody else's.
s.cars[900] = { owner = 21, x = -2840.0, y = -250.0, z = 4.7, bucket = 0 }
s.cars[901] = { owner = 22, x = -2835.0, y = -250.0, z = 4.7, bucket = 0 }
order(HUMAN, 'hide', 'car')
check(s.people[21].bucket == 7821 and s.cars[900].bucket == 7821 and s.cars[901].bucket == 0, 'its car goes with it')
order(HUMAN, 'start', 'car')
check(s.people[21].bucket == 0 and stateOf(s, 'car') == 'running', 'and it is back')

-- The car of one that was stopped stays under it when the lanes are cleared for a new bot.
order(HUMAN, 'stop', 'carride')
s.cars[900].bucket = 0
s.join(61, 'sync-4-run')
s.run(4000)
check(s.cars[900].bucket == 7713 and s.cars[901].bucket == 0, 'only the cars of the ones that start over are cleared')

-- Only one: the others go out of sight, its partner does not.
s.take()
order(HUMAN, 'only', 'melee')
sent = s.take()
check(s.people[18].bucket == 0 and s.people[19].bucket == 0 and stateOf(s, 'shoot') == 'running', 'melee keeps shoot')
check(stateOf(s, 'walk') == 'hidden' and stateOf(s, 'duel') == 'hidden' and not find(sent, 'synctest:go'), 'the rest are out of sight')
order(HUMAN, 'only', 'drift')
check(stateOf(s, 'drift') == 'running' and stateOf(s, 'melee') == 'hidden', 'one that waited starts')

-- /synctest here: the row again, in front of the player, and nothing else.
s.type(HUMAN, 'here')
s.event('synctest:here', HUMAN, 100.0, 200.0, 5.0, 0.0)
s.run(4000)
sent = s.take()
rowAt(sent, 100.0, 200.0, 'is in the row')
for i, lane in ipairs(ROW) do check(s.people[10 + i].bucket == 0 and stateOf(s, lane) == 'running', lane .. ' is in sight') end
check(stateOf(s, 'drift') == 'hidden' and stateOf(s, 'duel') == 'hidden', 'the others wait again')

-- The same from the chat and from the console.
s.type(HUMAN, 'stop walk')
check(stateOf(s, 'walk') == 'stopped' and stateOf(s, 'run') == 'running', '/synctest stop walk')
s.take()
s.type(0, 'bring duel ' .. HUMAN)
check(find(s.take(), 'synctest:go', 40)[3] == HUMAN, 'synctest bring duel <player>')
s.type(0, 'start drift')
check(find(s.take(), 'synctest:go', 42)[10] == 0, 'from the console, in its lane of the row')
s.said = {}
s.type(HUMAN, 'start 100%')
check(s.said[1] and s.said[1]:find('100%%'), 'a name that no bot has is only said back')
s.type(HUMAN, 'stop')
for _, b in ipairs(s.exported.list()) do check(b.state ~= 'running', '/synctest stop stops them all') end
s.type(HUMAN, 'clear')
s.run(4000)
check(stateOf(s, 'walk') == 'running' and stateOf(s, 'drift') == 'hidden', 'after a clear they line up again')

-- All of them: what /synctest here and /synctest stop do, and out of sight.
refused('order', HUMAN, 'bring', 'all')
refused('player', 0, 'start', 'all')
order(HUMAN, 'hide', 'all')
for _, b in ipairs(s.exported.list()) do check(b.state == 'hidden', 'hide all') end
s.run(4000)
check(stateOf(s, 'walk') == 'hidden', 'they stay out of sight')
s.take()
order(HUMAN, 'start', 'all')
check(find(s.take(), 'synctest:where', HUMAN) ~= nil, 'the row, where the player stands')
s.event('synctest:here', HUMAN, 100.0, 200.0, 5.0, 0.0)
s.run(4000)
check(stateOf(s, 'walk') == 'running' and stateOf(s, 'duel') == 'hidden', 'the row is back')
order(HUMAN, 'stop', 'all')
check(stateOf(s, 'walk') == 'stopped' and stateOf(s, 'duel') == 'hidden', 'stop all')
s.type(HUMAN, 'clear')
s.run(4000)

-- One that waits and comes in while the row is about to start waits too: it does not start with the row.
s.type(HUMAN, 'clear')
s.run(500)
s.join(62, 'sync-fall')
s.run(1100)
check(stateOf(s, 'walk') == 'running' and stateOf(s, 'fall') == 'hidden' and s.people[62].bucket == 7862, 'late, it waits')
s.leave(62)
s.run(4000)

-- Who leaves is forgotten: another one with that id lines up.
order(HUMAN, 'stop', 'walk')
s.leave(11)
s.join(11, 'sync-walk')
s.run(4000)
check(stateOf(s, 'walk') == 'running', 'a new bot is not the old one')

-- Only some of the row's lanes are in: they close up. Facing east, its right is south.
s = server({ config = function(c) c.autoStartAfter, c.row = nil, 2 end })
s.join(HUMAN, 'Tester', 100.0, 200.0, 5.0)
s.join(11, 'sync-walk') s.join(12, 'sync-aim') s.join(13, 'sync-car') s.join(40, 'sync-duel')
s.run(4000)
s.type(HUMAN, 'here')
s.event('synctest:here', HUMAN, 100.0, 200.0, 5.0, 270.0)
s.take()
s.run(4000)
sent = s.take()
check(near(find(sent, 'synctest:go', 11)[5], 201.5) and near(find(sent, 'synctest:go', 12)[5], 198.5), 'two people, 3 m apart')
check(near(find(sent, 'synctest:go', 13)[5], 192.5) and near(find(sent, 'synctest:go', 13)[4], 100.0), 'the car after them')
s.leave(11) s.leave(12)
s.join(14, 'sync-steer')
s.type(HUMAN, 'clear')
s.run(4000)
sent = s.take()
check(near(find(sent, 'synctest:go', 13)[5], 203.0) and near(find(sent, 'synctest:go', 14)[5], 197.0), 'only cars: centred')

-- With none of the row's lanes in, nothing waits: those are what someone wants to see.
s = server({ config = function(c) c.autoStartAfter, c.row = nil, 1 end })
s.join(HUMAN, 'Tester', 100.0, 200.0, 5.0)
s.join(40, 'sync-duel') s.join(41, 'sync-victim')
s.run(4000)
check(stateOf(s, 'duel') == 'running' and stateOf(s, 'victim') == 'running', 'they line up')
s.type(HUMAN, 'here')
s.event('synctest:here', HUMAN, 100.0, 200.0, 5.0, 0.0)
s.run(4000)
check(stateOf(s, 'duel') == 'running' and s.people[40].bucket == 0, 'and again where the player stands')

-- They come in one after another: until they are too many no one waits; then all but the row do, except what someone
-- has already asked for. When most have left, the ones that waited line up; the one someone hid does not.
s = server({ config = function(c) c.autoStartAfter, c.row = nil, 5 end })
s.join(HUMAN, 'Tester', 100.0, 200.0, 5.0)
for id, lane in pairs({ [11] = 'walk', [30] = 'turn', [31] = 'fall', [32] = 'gait' }) do s.join(id, 'sync-' .. lane) end
s.run(4000)
check(stateOf(s, 'turn') == 'running' and stateOf(s, 'fall') == 'running', 'few: all of them')
s.exported.order(HUMAN, 'bring', 'gait')
s.exported.order(HUMAN, 'hide', 'fall')
s.join(12, 'sync-run')
s.run(4000)
for id, lane in pairs({ [33] = 'reload', [34] = 'swap' }) do s.join(id, 'sync-' .. lane) end
s.take()
s.run(4000)
for lane, state in pairs({ walk = 'running', run = 'running', gait = 'running', turn = 'hidden', fall = 'hidden', reload = 'hidden', swap = 'hidden' }) do
    check(stateOf(s, lane) == state, 'too many: ' .. lane .. ' is ' .. state)
end
check(near(find(s.take(), 'synctest:go', 11)[4], -2860.3 - 1.5), 'and the row closes up')
s.run(6000)
check(#s.take() == 0, 'once')
s.exported.order(HUMAN, 'hide', 'swap')
s.leave(12) s.leave(33)
s.run(4000)
for lane, state in pairs({ walk = 'running', gait = 'running', turn = 'running', swap = 'hidden', fall = 'hidden' }) do
    check(stateOf(s, lane) == state, 'few again: ' .. lane .. ' is ' .. state)
end

-- Config.autoStartAfter: by itself for the first player, unless they are already at it, one bot at a time.
for _, busy in ipairs({ false, true }) do
    s = server({ config = function(c) c.row = 2 end })
    s.join(HUMAN, 'Tester', 100.0, 200.0, 5.0)
    s.join(11, 'sync-walk') s.join(40, 'sync-duel') s.join(41, 'sync-victim')
    s.run(4000)
    if busy then s.exported.order(HUMAN, 'start', 'duel') end
    s.run(20000)
    check((find(s.take(), 'synctest:goto', HUMAN) == nil) == busy, busy and 'left where they are' or 'taken to the row')
end

-- What an assistant or a script asks from the console: which lanes there are, and the camera on one of them.
s = lab(18)
s.said, s.sent = {}, {}
s.type(0, 'list')
check(s.said[1] == 'player 1: Tester' and s.said[2]:find('^15 going: walk run ') and s.said[3] == '0 stopped: ' and s.said[4]:find('duel victim drift swim'), 'list')
s.type(0, 'watch duel ' .. HUMAN)
check(#s.sent == 1 and s.sent[1][1] == 'synctest:panel:watch' and s.sent[1][2] == HUMAN and s.sent[1][3] == 'duel', 'watch a lane')
s.take()
s.type(HUMAN, 'watch Walk')
check(find(s.take(), 'synctest:panel:watch', HUMAN)[3] == 'walk', 'also from the chat')
s.type(HUMAN, 'watch off')
local off = find(s.take(), 'synctest:panel:watch', HUMAN)
check(off and off[3] == nil, 'and no longer')
s.type(0, 'watch walk') s.type(HUMAN, 'watch nobody') s.type(HUMAN, 'watch')
check(not find(s.take(), 'synctest:panel:watch'), 'no one to show it to, or no such lane')
check(s.said[#s.said]:find('no bot'), 'it says so')

-- The panel: the list and the orders, over the network, and what is sent to someone whose camera is on a bot.
local P = 'synctest:panel:'
s.take() s.spectate = {}
s.event(P .. 'list', HUMAN)
sent = s.take()
check(#sent == 1 and sent[1][1] == P .. 'list' and sent[1][2] == HUMAN and #sent[1][3] == 19, 'the list, to who asked')
check(#s.spectate == 0, 'the camera is on no one')
s.event(P .. 'list', HUMAN, 11) s.event(P .. 'list', HUMAN, 11)
check(#s.spectate == 1 and s.spectate[1][1] == HUMAN and s.spectate[1][2] == 11, 'the player is sent what is around the bot, asked once')
s.event(P .. 'list', HUMAN, 40)
check(s.spectate[2][2] == 0, 'not around one out of sight')
s.event(P .. 'list', HUMAN, HUMAN) s.event(P .. 'list', HUMAN, 'x')
check(#s.spectate == 2, 'nor around a player who is not a bot')
s.event(P .. 'list', HUMAN, 11) s.event(P .. 'closed', HUMAN)
check(s.spectate[#s.spectate][2] == 0, 'closed: no more')
s.take()
s.event(P .. 'order', HUMAN, 'stop', 'walk')
sent = s.take()
check(sent[1][1] == 'synctest:stop' and sent[2][1] == P .. 'answer' and sent[2][5] == true and sent[3][1] == P .. 'list', 'an order, its answer and the new list')
s.event(P .. 'order', HUMAN, 'start', 'nobody')
check(find(s.take(), P .. 'answer')[6] == 'nobot', 'or why not')
for _, odd in ipairs({ {}, { {}, {} }, { 'stop', 7 }, { 7, 'walk' } }) do s.event(P .. 'order', HUMAN, odd[1], odd[2]) end
check(#s.take() == 8, 'whatever comes over the network is answered')
s.event(P .. 'list', HUMAN, 11)
local asked = #s.spectate
s.leave(HUMAN) s.join(HUMAN, 'Another', 100.0, 200.0, 5.0)
s.event(P .. 'list', HUMAN, 11)
check(#s.spectate == asked + 1, 'someone new with that id is not the one who left')
s.ran.onResourceStop('another')
check(s.spectate[#s.spectate][2] == 11, 'another resource stops: nothing')
s.ran.onResourceStop('synctest')
check(s.spectate[#s.spectate][2] == 0, 'synctest stops: no more')
s = server({ old = true })
s.join(HUMAN, 'Tester') s.join(11, 'sync-walk')
s.run(4000)
s.event(P .. 'list', HUMAN, 11)
check(find(s.take(), P .. 'list') ~= nil, 'a server without VimpSpectate')

print('synctest orders: ' .. checks .. ' checks ok')
