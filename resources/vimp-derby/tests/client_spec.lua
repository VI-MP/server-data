-- Tests the Derby client with simulated VI:MP native bindings. No GTA process needed.
local path = assert(arg[1], 'usage: lua client_lifecycle_test.lua path/to/client.lua')
local function runCase(autoJoin, canBeDamaged, useSeat)
	local e = setmetatable({}, { __index = _G })
	local events, threads, sent, hud, calls, deleted = {}, {}, {}, {}, {}, {}
	local now, nextCar, inCar, creationDelay = 0, 100, 0, 0
	local entities = { [1] = {x = 0, y = 0, z = 4, damageable = canBeDamaged}, [41] = {x = 0, y = 0, z = 1}, [42] = {x = 500, y = 0, z = 1} }
	e.Config = {AutoJoin = autoJoin, LobbyGodmode = true, TeleportToLobbyOnJoin = true,
		Lobby = {x = 111, y = 0, z = 3, heading = 0}, Vehicles = {0x11}, FallDepth = 3,
		ExitVehicleSeconds = 3, IdleSeconds = 0, OutsideZoneSeconds = 3}
	e.Zone = { inside = function() return true end }
	e.IsEntityDead = function() return false end
	e.PlayerPedId = function() return 1 end
	e.PlayerId = function() return 0 end
	e.GetPlayerServerId = function(pid) return pid == 11 and 18 or 17 end
	e.GetGameTimer = function() return now end
	e.GetCurrentResourceName = function() return 'derby' end
	e.DoesEntityExist = function(id) return entities[id] ~= nil end
	e.GetActivePlayers = function() return { 0, 11 } end
	e.GetPlayerPed = function(pid) return pid == 11 and 2 or 1 end
	e.GetVehiclePedIsIn = function(ped) return ped == 2 and 42 or inCar end
	e.GetPedInVehicleSeat = function(car) return car == 42 and 2 or (inCar == car and 1 or 0) end
	e.SetPedIntoVehicle = function(_, car) if useSeat then inCar = car end end
	e.GetEntityCoords = function(id) return entities[id] and not entities[id].missingPos and entities[id] or nil end
	e.GetEntityModel = function(id) return entities[id] and (id == 1 and 0x10 or 0x11) end
	e.SetEntityCoords = function(id, x, y, z)
		assert(entities[id])
		entities[id].x, entities[id].y, entities[id].z = x, y, z
	end
	e.FreezeEntityPosition = function(id, toggle) entities[id].frozen = toggle end
	e.GetEntityCanBeDamaged = function(id) return entities[id].damageable end
	e.SetEntityCanBeDamaged = function(id, value)
		assert(id == 1)
		entities[id].damageable = value
		calls[#calls + 1] = value
	end
	e.GetGroundZFor_3dCoord = function() return true, 0.0 end
	e.DeleteEntity = function(id)
		assert(id >= 100, 'deleted ambient or opponent vehicle')
		entities[id] = nil
		if inCar == id then inCar = 0 end
		deleted[id] = true
	end
	e.SendNUIMessage = function(msg) hud[#hud + 1] = msg end
	e.TriggerServerEvent = function(...) sent[#sent + 1] = {...} end
	e.RegisterNetEvent = function(name, fn) events[name] = fn end
	e.AddEventHandler = e.RegisterNetEvent
	e.RegisterNUICallback = e.RegisterNetEvent
	e.RegisterCommand = e.RegisterNetEvent
	e.Wait = function(ms) return coroutine.yield(ms) end
	local function resume(t)
		local ok, ms = coroutine.resume(t.co)
		assert(ok, debug.traceback(t.co, ms))
		if coroutine.status(t.co) == 'dead' then t.at = math.huge else t.at = now + math.max(ms, 1) end
	end
	e.CreateThread = function(fn)
		local t = {co = coroutine.create(fn)}
		threads[#threads + 1] = t
		resume(t)
	end
	e.CreateVehicle = function(_, x, y, z)
		local id = nextCar
		nextCar = nextCar + 1
		if creationDelay > 0 then e.Wait(creationDelay) end
		entities[id] = {x = x, y = y, z = z}
		return id
	end
	e.GetEntityVelocity = function(id, mode)
		assert(mode == 0)
		local entity = entities[id]
		if not entity or entity.missingVel then return nil end
		return {x = entity.vx or 0, y = 0, z = 0}
	end
	local function advance(ms)
		local untilAt = now + ms
		while true do
			local selected
			for _, t in ipairs(threads) do
				if t.at <= untilAt and (not selected or t.at < selected.at) then selected = t end
			end
			if not selected then now = untilAt; return end
			now = selected.at
			resume(selected)
		end
	end
	assert(loadfile(path, 't', e))()
	local function prepare(matchId, x)
		events['derby:prepare']({matchId = matchId, arena = {x = x, y = 0, z = 20, name = 'Arena'},
			slot = {x = x, y = 0, z = 20, heading = 0}, vehicle = 1})
	end
	local function count(event, id)
		local n = 0
		for _, args in ipairs(sent) do if args[1] == event and args[2] == id then n = n + 1 end end
		return n
	end
	local function gameState(list, matchId)
		events['derby:state']({queue = list and {{id = '17'}} or {}, matchId = matchId})
	end
	return {advance=advance, prepare=prepare, count=count, state=gameState, events=events,
		entities=entities, calls=calls, deleted=deleted, hud=hud,
		delay=function(ms) creationDelay = ms end, seat=function(id) inCar = id end}
end

do
	local t = runCase(false, true, true)
	t.state(false)
	t.events['derby:toLobby']()
	t.advance(2000)
	assert(t.entities[1].x == 0 and t.entities[1].damageable, 'unrelated player moved or protected')
	t.state(true)
	assert(not t.entities[1].damageable, 'queued player not protected')
	t.state(false)
	assert(t.entities[1].damageable, 'opt-out kept protection')
	t.seat(41)
	t.prepare(1, 25)
	t.advance(2000)
	assert(t.count('derby:failed', 1) == 1 and t.entities[41], 'preparing in ambient car should fail without deleting it')
end

do
	local t = runCase(true, true, true)
	t.state(true)
	t.events['derby:toLobby']()
	t.advance(200)
	assert(t.entities[1].x == 111 and t.entities[1].frozen and not t.entities[1].damageable)
	t.state(false)
	assert(not t.entities[1].frozen and t.entities[1].damageable, 'leaving while lobby movement in flight kept freeze or protection')
	t.advance(1800)
end

do
	local t = runCase(false, false, true)
	t.state(true)
	t.state(false)
	t.events.onClientResourceStop('derby')
	assert(#t.calls == 0 and t.entities[1].damageable == false, 'overrode externally protected player')
end

do
	local t = runCase(false, true, true)
	t.delay(2200)
	t.prepare(1, 50)
	t.advance(1600)
	t.events['derby:cleanup'](1)
	t.events['derby:sweep'](1)
	t.delay(0)
	t.prepare(2, 75)
	t.advance(2500)
	assert(t.deleted[100] and t.entities[101] and t.count('derby:ready', 1) == 0 and t.count('derby:ready', 2) == 1,
		'stale prepare deleted new car or reported old ready')
	t.events['derby:cleanup'](1)
	t.events['derby:sweep'](1)
	t.advance(6000)
	assert(t.entities[101] and t.entities[42] and t.entities[1].x == 75, 'old cleanup/sweep moved player or destroyed another car')
	t.events['derby:go'](2)
	t.events['derby:go'](2)
	t.advance(50)
	local go = 0
	for _, msg in ipairs(t.hud) do if msg.type == 'go' then go = go + 1 end end
	assert(go == 1, 'duplicate go started second monitor')
	t.events['derby:eliminated'](2, 'test', 2, 'wrecked')
	t.events['derby:cleanup'](2)
	t.advance(3200)
	assert(t.deleted[101] and t.entities[1].x == 111 and t.entities[1].damageable, 'eliminated/cleanup race did not return once')
end

do
	local t = runCase(false, true, false)
	t.prepare(1, 80)
	t.advance(4500)
	assert(t.count('derby:ready', 1) == 0 and t.count('derby:failed', 1) == 1 and t.deleted[100],
		'reported ready without real driver or did not clean its failed car')
end

do
	local t = runCase(false, true, true)
	t.prepare(1, 75)
	t.advance(1650)
	t.events['derby:go'](1)
	t.entities[2] = {}
	t.entities[42].x, t.entities[42].z = 80, 0.6
	t.events['derby:state']({queue = {}, matchId = 1, alive = {{id = 18}}})
	t.advance(3000)
	t.entities[100].missingPos = true
	t.entities[100].vx = 20
	t.advance(50)
	t.entities[100].missingPos = false
	t.entities[42].missingVel = true
	t.entities[100].vx = 0
	t.advance(50)
	assert(t.count('derby:hit', 1) == 0 and t.count('derby:out', 1) == 0, 'missing telemetry became a hit or elimination')
	t.entities[42].missingVel = false
	t.entities[100].vx = 20
	t.advance(50)
	t.entities[100].vx = 0
	t.advance(50)
	assert(t.count('derby:hit', 1) == 1, 'did not report a valid impact after telemetry returned')
	t.entities[100].z = -10
	t.advance(100)
	assert(t.count('derby:out', 1) == 1, 'did not report a fall after position returned')
end

print('6 Derby client lifecycle cases passed')
