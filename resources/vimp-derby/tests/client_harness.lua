-- Tests the Derby client with simulated VI:MP native bindings. No GTA process needed.
return function(path, autoJoin, canBeDamaged, useSeat, arcade)
	local e = setmetatable({}, { __index = _G })
	local events, threads, sent, hud, calls, deleted = {}, {}, {}, {}, {}, {}
	local now, nextCar, inCar, creationDelay = 0, 100, 0, 0
	local entities = { [1] = {x = 0, y = 0, z = 4, damageable = canBeDamaged}, [41] = {x = 0, y = 0, z = 1}, [42] = {x = 500, y = 0, z = 1} }
	e.Config = {AutoJoin = autoJoin, LobbyGodmode = true, TeleportToLobbyOnJoin = true,
		Lobby = {x = 111, y = 0, z = 3, heading = 0}, Vehicles = {0x11}, FallDepth = 3,
		ExitVehicleSeconds = 3, IdleSeconds = 0, OutsideZoneSeconds = 3}
	local focus, models, broken = false, {}, {}
	e.SetNuiFocus=function(k,c) focus=k or c end
	e.IsNuiFocused=function() return focus end
	e.TriggerEvent=function() end
	e.RegisterKeyMapping=function() end
	if arcade then
		e.Config.Entry={radius=4,height=1}
		e.Config.Garage={Zone={x=0,y=0,z=4,radius=4,height=1}, Models={{id="buggy",label="Buggy",model=0x11},{id="second",label="Second",model=0x12}}}
		e.Config.Power={Enabled=true}
	end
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
	e.CreateVehicle = function(model, x, y, z)
		models[#models+1]=model
		if broken[model] then return 0 end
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
	return {models=models, broken=broken, focused=function() return focus end,advance=advance, prepare=prepare, count=count, state=gameState, events=events,
		entities=entities, calls=calls, deleted=deleted, hud=hud,
		delay=function(ms) creationDelay = ms end, seat=function(id) inCar = id end}
end
