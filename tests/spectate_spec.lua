-- admin's /spectate on a pretend server and game: `lua5.4 tests/spectate_spec.lua` from the repository's folder.
-- It says what is asked of the server and of the game, not how the real game takes the natives.
local failures = 0
local function check(ok, what)
    print((ok and 'ok   ' or 'FAIL ') .. what)
    if not ok then failures = failures + 1 end
end

local w -- the world both sides share
local function threads(env)
    env.CreateThread = function(f) w.threads[#w.threads + 1] = { co = coroutine.create(f), at = w.now } end
    env.Wait = function(ms) coroutine.yield(ms) end
end

local function load(files, env)
    setmetatable(env, { __index = _G })
    for _, f in ipairs(files) do assert(loadfile(f, 't', env))() end
end

local function advance(ms)
    local stop = w.now + ms
    while w.now < stop do
        w.now = w.now + 10
        for i = #w.threads, 1, -1 do
            local t = w.threads[i]
            if t.at <= w.now then
                local ok, wait = coroutine.resume(t.co)
                assert(ok, wait)
                if coroutine.status(t.co) == 'dead' then table.remove(w.threads, i) else t.at = w.now + wait end
            end
        end
    end
end

local ADMIN, OTHER, THIRD = 1, 2, 3
local HOME, FAR = { x = 0.0, y = 0.0, z = 5.0 }, { x = 4000.0, y = 100.0, z = 5.0 }

local function world()
    w = { now = 0, threads = {}, watches = {}, said = {}, commands = {}, server = {}, client = {}, bucket = {},
        at = { [ADMIN] = HOME, [OTHER] = FAR, [THIRD] = { x = -900.0, y = 0.0, z = 5.0 } },
        names = { [ADMIN] = 'Ana', [OTHER] = 'Bo', [THIRD] = 'Cy' }, copies = {}, frozen = false, focus = nil,
        cams = 0, on = nil, mute = false }

    local s = { source = 0 }
    threads(s)
    s.print = function() end
    s.RegisterCommand = function(name, f) w.commands[name] = f end
    s.GetRegisteredCommands = function() return {} end
    s.RegisterNetEvent = function(name, f) w.server[name] = f end
    s.AddEventHandler = s.RegisterNetEvent
    s.GetPlayers = function()
        local t = {}
        for id in pairs(w.names) do t[#t + 1] = tostring(id) end
        return t
    end
    s.GetPlayerName = function(id) return w.names[tonumber(id)] end
    s.DoesEntityExist = function(id) return w.at[id] ~= nil end
    s.GetPlayerPed = function(id) return id end
    s.GetEntityCoords = function(id) return w.at[id] end
    s.GetPlayerRoutingBucket = function(id) return w.bucket[id] or 0 end
    s.VimpSpectate = function(id, target) w.watches[id] = target end
    s.TriggerClientEvent = function(name, to, ...)
        if name == 'chat:addMessage' then w.said[#w.said + 1] = (...).args[2] return end
        if to == ADMIN and not w.mute then w.client[name](...) end
    end
    load({ 'resources/admin/server.lua' }, s)
    w.serverEnv = s

    local c = {}
    threads(c)
    c.print = function() end
    c.RegisterNetEvent = function(name, f) w.client[name] = f end
    c.AddEventHandler = c.RegisterNetEvent
    c.GetCurrentResourceName = function() return 'admin' end
    c.TriggerServerEvent = function(name, ...) s.source = ADMIN; w.server[name](...) end
    c.GetGameTimer = function() return w.now end
    c.vector3 = function(x, y, z) return { x = x, y = y, z = z } end
    c.PlayerPedId = function() return 100 end
    c.GetPlayerFromServerId = function(id) return w.copies[id] and id or -1 end
    c.GetPlayerPed = function(id) return id end
    c.DoesEntityExist = function() return true end
    c.GetEntityCoords = function(ped) return ped == 100 and HOME or w.at[ped] end
    c.GetEntityHeading = function() return 0.0 end
    c.IsPedInAnyVehicle = function(ped) return ped == 100 and w.driving or false end
    c.IsEntityDead = function() return w.dead or false end
    c.IsGameplayCamRendering = function() return w.on == nil end
    c.IsCamRendering = function(cam) return w.on == cam end
    c.GetHashKey = function() return 1 end
    c.CreateCamera = function() w.cams = w.cams + 1 return 9 end
    c.DoesCamExist = function() return w.cams > 0 end
    c.DestroyCam = function() w.cams = w.cams - 1 end
    c.SetCamActive = function() end
    c.SetCamFov = function() end
    c.SetCamCoord = function(_, v) w.cam = v end
    c.PointCamAtCoord = function(_, v) w.look = v end
    c.RenderScriptCams = function(on) w.on = on and 9 or nil end
    c.SetFocusPosAndVel = function(v) w.focus = v end
    c.ClearFocus = function() w.focus = nil end
    c.FreezeEntityPosition = function(_, on) w.frozen = on end
    c.RequestCollisionAtCoord = function() end
    load({ 'resources/admin/spectate.lua' }, c)
end

local function spectate(...) w.commands.spectate(ADMIN, { ... }) end
local function over() return w.watches[ADMIN] == nil and w.cams == 0 and w.on == nil and w.focus == nil end

world()
spectate('Bo')
advance(1000)
check(w.watches[ADMIN] == OTHER, 'the server is asked to show that player')
check(w.on == 9 and w.look.x == FAR.x, 'the camera looks where the server says while there is no copy')
check(w.focus and w.focus.x == FAR.x and w.frozen, 'the world loads there and our own player is held')
w.copies[OTHER] = true
w.at[OTHER] = { x = 4050.0, y = 100.0, z = 5.0 }
advance(20)
check(w.look.x == 4050.0 and w.cam.y < 100.0, 'then it is behind the copy')
spectate('Cy')
advance(20)
check(w.watches[ADMIN] == THIRD and w.look.x == -900.0 and w.cams == 1, 'another name moves the same camera')
spectate()
check(over(), '/spectate alone ends it')
check(w.frozen, 'our player is held while the ground loads')
advance(1600)
check(not w.frozen, 'and is free after it')

world()
spectate('Bo')
advance(500)
w.names[OTHER], w.at[OTHER] = nil, nil
w.serverEnv.source = OTHER
w.server.playerDropped()
check(over(), 'it ends when that player leaves')

world()
spectate('Bo')
advance(500)
w.bucket[OTHER] = 4
advance(600)
check(over(), 'and when they go to another routing bucket')

world()
spectate('Bo')
advance(500)
w.mute = true
advance(5200)
check(w.on == nil and w.cams == 0, 'and when the server says no more')

world()
spectate('Bo')
advance(500)
w.on = 77
advance(50)
check(w.on == 77 and w.cams == 0 and w.watches[ADMIN] == nil, "another resource's camera is left alone")

world()
w.driving = true
spectate('Bo')
check(over() and not w.frozen and table.concat(w.said, '\n'):find('vehicle'), 'not from a vehicle, and it says so')

world()
spectate('Ana')
check(over(), 'not oneself')
w.server['admin:spectateEnd']('x')
check(over(), 'a game that watches no one ends nothing')

print(failures == 0 and 'spectate: all passed' or ('spectate: %d failed'):format(failures))
os.exit(failures == 0)
