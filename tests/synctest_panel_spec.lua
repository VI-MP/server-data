-- synctest's panel (panel.lua) with natives made of tables: `lua5.4 tests/synctest_panel_spec.lua` from the repository's
-- folder. No game: what is checked is
-- when the camera is taken and given back, where it is, and what goes to the server and to the page.
local checks = 0
local function check(ok, label) checks = checks + 1 assert(ok, label) end
local function near(a, b) return math.abs(a - b) < 0.01 end

local function game()
    local G = { log = {}, now = 0, sent = {}, page = {}, callbacks = {}, events = {}, handlers = {}, threads = {}, cams = {}, made = 0,
        focus = false, paused = false, gameplay = true, scripted = false, stolen = false, copies = {}, me = { x = 0.0, y = 0.0, z = 5.0 } }
    local env = setmetatable({}, { __index = _G })
    env.vector3 = function(x, y, z) return { x = x, y = y, z = z } end
    env.GetGameTimer = function() return G.now end
    env.GetHashKey = function() return 1 end
    env.PlayerPedId = function() return 1 end
    env.GetPlayerFromServerId = function(id) return G.copies[id] and id or -1 end
    env.GetPlayerPed = function(player) return G.copies[player] and player + 1000 or 0 end
    env.DoesEntityExist = function(e) return G.copies[e - 1000] ~= nil end
    env.GetEntityCoords = function(e)
        local at = e == 1 and G.me or G.copies[e - 1000]
        return { x = at.x, y = at.y, z = at.z }
    end
    env.GetEntityHeading = function(e) return G.copies[e - 1000].heading or 0.0 end
    env.IsPauseMenuActive = function() return G.paused end
    env.VimpIsLoadingScreenShown = function() return false end
    env.IsNuiFocused = function() return G.focus end
    env.SetNuiFocus = function(on) G.focus = on end
    env.SetNuiFocusKeepInput = function() end
    env.SendNUIMessage = function(m) G.page[#G.page + 1] = m end
    env.TriggerServerEvent = function(...) G.sent[#G.sent + 1] = { ... } end
    env.RegisterNetEvent = function(name, fn) G.events[name] = fn end
    env.AddEventHandler = function(name, fn) G.handlers[name] = fn end
    env.RegisterNUICallback = function(name, fn) G.callbacks[name] = fn end
    env.RegisterCommand = function(name, fn) G.command = fn end
    env.RegisterKeyMapping = function(name, _, _, key) G.key = { name, key } end
    env.GetCurrentResourceName = function() return 'synctest' end
    env.CreateThread = function(fn) G.threads[#G.threads + 1] = coroutine.create(fn) end
    env.Wait = coroutine.yield
    -- One script camera at a time, as in the game; `stolen`: another resource's camera is the one on screen.
    env.IsGameplayCamRendering = function() return G.gameplay and not G.scripted end
    env.CreateCamera = function() G.made = G.made + 1 G.cams[G.made] = {} return G.made end
    env.DoesCamExist = function(c) return G.cams[c] ~= nil end
    env.IsCamRendering = function(c) return G.scripted and not G.stolen and G.cams[c] ~= nil and G.cams[c].active == true end
    env.SetCamCoord = function(c, at) G.cams[c].at = at end
    env.PointCamAtCoord = function(c, to) G.cams[c].to = to end
    env.SetCamFov = function() end
    env.SetCamActive = function(c, on) G.cams[c].active = on end
    env.DestroyCam = function(c) G.cams[c] = nil end
    env.RenderScriptCams = function(on) G.scripted = on end
    env.print = function(t) G.log[#G.log + 1] = t end
    env.GetPlayerLanguage = function() return 'es' end
    assert(loadfile('resources/synctest/panel.lua', 't', env))()
    function G.run(ms)
        for _ = 1, math.floor(ms / 50) do
            G.now = G.now + 50
            for _, co in ipairs(G.threads) do
                if coroutine.status(co) ~= 'dead' then
                    local ok, why = coroutine.resume(co)
                    assert(ok, why)
                end
            end
        end
    end
    function G.ui(name, data)
        local answered = false
        G.callbacks[name](data or {}, function() answered = true end)
        check(answered, name .. ' always answers')
    end
    function G.last(type)
        for i = #G.page, 1, -1 do if G.page[i].type == type then return G.page[i] end end
    end
    function G.cam() local _, c = next(G.cams) return c end
    function G.count(name) local n = 0 for _, e in ipairs(G.sent) do if e[1] == name then n = n + 1 end end return n end
    return G
end
local E = 'synctest:panel:'

-- It opens with the keyboard and the mouse, and asks for the list each second.
local g = game()
check(g.key[1] == 'bots' and g.key[2] == 'HOME', 'a key opens it')
g.command()
check(g.focus and g.last('bots:open').lang == 'es' and g.last('bots:open').lane == nil, 'open, in the player\'s language')
g.run(3000)
check(g.count(E .. 'list') == 3, 'the list once a second, not each frame')
check(g.last('bots:seen').state == 'none' and not g.scripted, 'with no bot the view stays the player\'s')
g.events[E .. 'list']({ { id = 7, lane = 'walk', state = 'running' } })
check(g.last('bots:list').bots[1].lane == 'walk', 'the list goes to the page')
g.events[E .. 'answer']('start', 'walk', false, 'incar')
check(g.last('bots:answer').why == 'incar', 'and so does the answer to an order')

-- The camera goes to the bot picked, and along with it.
g.copies[7] = { x = 0.0, y = 20.0, z = 5.0 }
g.ui('botsPick', { bot = 7, kind = 'foot' })
g.run(300)
check(g.scripted and g.cam().active, 'the camera is on')
check(near(g.cam().to.x, 0.0) and near(g.cam().to.y, 20.0) and near(g.cam().to.z, 5.1), 'at its chest, not over its head')
local function radius() local c = g.cam() return math.sqrt((c.at.x - c.to.x) ^ 2 + (c.at.y - c.to.y) ^ 2 + (c.at.z - c.to.z) ^ 2) end
check(near(radius(), 3.4), 'near someone on foot')
check(g.last('bots:seen').state == 'seen' and near(g.last('bots:seen').away, 20.0), 'the page knows how far it is')
local before = g.cam().at.y
g.copies[7].y = 21.0
g.run(50)
check(near(g.cam().at.y, before + 1.0), 'it goes along with the bot')
for _ = 1, 20 do g.copies[7].y = g.copies[7].y + 0.25 g.run(50) end
check(near(g.last('bots:seen').speed, 5.0), 'the speed is that of the copy')
check(g.sent[#g.sent][1] == E .. 'list' and g.sent[#g.sent][2] == 7, 'the server is told whom the camera is on')

-- Presets, from where the bot faces: heading 0 is north, +y.
g.ui('botsSide', { side = 'front' }) g.run(50)
check(near(g.cam().at.x, 0.0) and g.cam().at.y > g.cam().to.y, 'in front of it')
g.ui('botsSide', { side = 'back' }) g.run(50)
check(near(g.cam().at.x, 0.0) and g.cam().at.y < g.cam().to.y, 'behind it')
g.copies[7].heading = math.pi / 2 -- west
g.ui('botsSide', { side = 'front' }) g.run(50)
check(g.cam().at.x < -3.0 and near(g.cam().at.y, g.cam().to.y), 'in front of it, wherever it faces')
g.ui('botsSide', { side = 'top' }) g.run(50)
check(g.cam().at.z - g.cam().to.z > 3.0, 'from above')
g.ui('botsSide', { side = 'nowhere' })

-- The mouse turns it and brings it closer or farther, enough for a car.
local yaw = g.cam().at.x
g.ui('botsTurn', { dx = 100, dy = 0, dz = 0 }) g.run(50)
check(not near(g.cam().at.x, yaw), 'it turns')
for _ = 1, 40 do g.ui('botsTurn', { dx = 0, dy = 0, dz = 180 }) end g.run(50)
check(near(radius(), 25.0), 'as far as 25 m')
for _ = 1, 40 do g.ui('botsTurn', { dx = 0, dy = -150, dz = -180 }) end g.run(50)
check(near(radius(), 1.45) and g.cam().at.z > g.cam().to.z - 0.3, 'as near as 1.45 m, and not under the ground')
g.ui('botsTurn', { dx = 'x' })
g.ui('botsPick', { bot = 7, kind = 'car' }) g.run(50)
check(near(radius(), 8.0), 'and farther from a car to start with')

-- Still: it stays where it is and turns towards the bot, until the bot goes to another lane.
g.ui('botsStill', { still = true }) g.run(50)
local spot = g.cam().at
g.copies[7].y = g.copies[7].y + 10.0 g.run(300)
check(near(g.cam().at.y, spot.y) and near(g.cam().to.y, g.copies[7].y), 'only the look moves')
check(g.last('bots:seen').still == true, 'the page knows')
g.copies[7].y = g.copies[7].y + 60.0 g.run(50)
check(near(g.cam().at.y - spot.y, 70.0), 'it goes after a bot that changed place')
g.ui('botsStill', { still = false }) g.run(300)
check(g.last('bots:seen').still == false, 'with it again')

-- Out of sight for a moment (it is changing place): the camera waits. For longer: the view is the player's.
local made = g.made
local at = g.copies[7]
g.copies[7] = nil g.run(500)
check(g.scripted, 'it waits a moment')
g.copies[7] = at g.run(200)
check(g.scripted and g.made == made, 'the same camera goes on')
g.copies[7] = nil g.run(1500)
check(not g.scripted and next(g.cams) == nil and g.focus, 'then the view is the player\'s, with the panel open')
check(g.last('bots:seen').state == 'none', 'and the page says why')
g.copies[7] = at g.run(100)
check(g.scripted, 'back when the bot is')
-- Too far for the ground around it to be loaded.
g.me = { x = 2000.0, y = 0.0, z = 5.0 } g.run(1500)
check(not g.scripted and g.last('bots:seen').state == 'far' and g.last('bots:seen').away > 1900.0, 'too far: go to it')
g.me = { x = 0.0, y = 0.0, z = 5.0 } g.run(100)

-- Orders go to the server as they are.
g.ui('botsOrder', { what = 'bring', lane = 'walk' })
local o = g.sent[#g.sent]
check(o[1] == E .. 'order' and o[2] == 'bring' and o[3] == 'walk', 'an order')

-- Closing gives everything back, also from the pause menu and when another camera takes over.
local function given(label)
    check(not g.focus and next(g.cams) == nil and g.last('bots:close') ~= nil, label)
    check(g.sent[#g.sent][1] == E .. 'closed', label .. ': the server stops sending what is around the bot')
end
g.ui('botsClose')
given('closed') check(not g.scripted, 'the player\'s view')
local n = #g.sent
g.run(3000)
g.events[E .. 'list']({})
g.ui('botsOrder', { what = 'stop', lane = 'walk' })
check(#g.sent == n and g.page[#g.page].type == 'bots:close', 'nothing goes on once closed')
g.command() g.ui('botsPick', { bot = 7, kind = 'foot' }) g.run(200)
check(g.scripted, 'open again')
g.paused = true g.run(100)
given('paused') g.command() check(not g.focus, 'not over the pause menu') g.paused = false
g.command() g.ui('botsPick', { bot = 7, kind = 'foot' }) g.run(200)
g.stolen = true g.run(100)
given('another camera') check(g.scripted, 'which is left on') g.scripted, g.stolen = false, false
g.command() g.ui('botsPick', { bot = 7, kind = 'foot' }) g.run(200)
g.handlers.onClientResourceStop('another')
check(g.focus, 'another resource stops: nothing')
g.handlers.onClientResourceStop('synctest')
given('the resource stops') check(not g.scripted, 'the player\'s view')
-- Closed before the camera was ever on screen: it is not left on.
g.command() g.ui('botsPick', { bot = 7, kind = 'foot' }) g.run(50)
g.command()
given('at once') check(not g.scripted, 'the player\'s view')
-- With another camera or another page on, it is left alone.
g.gameplay = false g.command() g.ui('botsPick', { bot = 7, kind = 'foot' }) g.run(400)
check(not g.scripted and g.last('bots:seen').state == 'camera', 'no camera over another one')
g.gameplay = true g.ui('botsClose')
g.focus = true g.command() check(#g.threads > 0 and g.last('bots:close') == g.page[#g.page], 'no panel over another page')

-- What the player says of a lane is in the log too.
g.focus = false g.command() g.log = {}
g.ui('botsMark', { mark = 'BAD', lane = 'jump', ids = 'F7' })
check(g.log[1] == '[synctest] BAD jump F7', 'a mark')

-- /synctest watch: it opens on a lane, goes to another one while it is open, and closes.
g.ui('botsClose')
g.events[E .. 'watch']('jump')
check(g.focus and g.last('bots:open').lane == 'jump', 'open on a lane')
g.events[E .. 'watch']('walk')
check(g.last('bots:pick').lane == 'walk', 'another one')
g.events[E .. 'watch']()
given('watch off')
g.events[E .. 'watch']()
g.paused, g.log = true, {}
g.events[E .. 'watch']('jump')
check(not g.focus and #g.log == 1, 'not over a menu, and it says so')

print('synctest panel: ' .. checks .. ' checks ok')
