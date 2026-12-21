-- vimp-derby, cliente: spawn del auto, vida, choques/explosiones, limpieza de autos y reglas de ronda.
-- Los nombres sobre los jugadores los pone VI:MP; el recurso ya no dibuja barras propias.
--
-- Todos los natives van por try(): un fallo de native no debe tumbar la partida.

local lobbyPoint = Config.Lobby
local state = nil        -- lo último que mandó el servidor
local cur = nil          -- mi partida: { matchId, veh, groundZ, arena, alive, phase, hp, exploded, lastHitSent }
local lastHit = nil      -- { id = server id, at = GetGameTimer() }
local myCars = {}         -- handle -> record of an explicit Derby spawn; never infer ownership from a seat.
local movement, frozen, protectedPed
local lobbyEligible = false
local lastPrepareId, stateAt = 0, 0

local function try(fn, ...)
	if type(fn) ~= 'function' then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
	return nil
end

local function myServerId() return tonumber(try(GetPlayerServerId, PlayerId())) or 0 end

local function xyz(v)
	if not v then return 0.0, 0.0, 0.0 end
	return v.x or v[1] or 0.0, v.y or v[2] or 0.0, v.z or v[3] or 0.0
end

local function exists(e)
	if not e or e == 0 then return false end
	return try(DoesEntityExist, e)
end

local function hud(msg) SendNUIMessage(msg) end

-- Garage state is private and confirmed by the server. Never send model keys to JS:
-- the game's 64-bit keys are not exactly representable as JavaScript numbers.
local garageOpen, selectedModel, pendingModel = false, nil, nil
local pendingAt = 0
local garageNuiReady = false
local previewModel, previewStatus, previewRequest = nil, nil, 0
local power, lastPowerRequest = nil, nil

local function garageConfig() return Config.Garage or {} end
local function knownModel(id)
	if type(id) ~= 'string' or #id > 40 or not id:match('^[a-z0-9_-]+$') then return nil end
	for _, model in ipairs(garageConfig().Models or {}) do
		if model.id == id and model.model then return model end
	end
end

local function finite(n)
	return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

local function inGarage()
	local z, ped = (state and state.garage) or garageConfig().Zone, PlayerPedId()
	if cur or type(z) ~= 'table' or not exists(ped) or try(IsEntityDead, ped) ~= false
		or try(GetVehiclePedIsIn, ped, false) ~= 0 then return false end
	local pos = try(GetEntityCoords, ped, false)
	if not pos then return false end
	local x, y, h = pos.x or pos[1], pos.y or pos[2], pos.z or pos[3]
	local radius, height = z.radius or 5.0, z.height or 3.0
	if not (finite(x) and finite(y) and finite(h) and finite(z.x) and finite(z.y) and finite(z.z)
		and finite(radius) and radius > 0 and finite(height) and height > 0) then return false end
	return not (x == 0 and y == 0 and h == 0) and math.abs(h - z.z) <= height
		and (x - z.x)^2 + (y - z.y)^2 <= radius^2
end

local function showGarage()
	local models = {}
	if garageOpen then
		for _, model in ipairs(garageConfig().Models or {}) do
			if knownModel(model.id) then
				models[#models + 1] = { id = model.id, label = tostring(model.label or model.id) }
			end
		end
	end
	hud({ type = 'garage', open = garageOpen, models = models, selected = selectedModel,
		pending = pendingModel, preview = previewModel, previewStatus = previewStatus,
		previewRequest = previewRequest, key = garageConfig().Key ~= false and (garageConfig().Key or 'J') or '' })
end

-- Preview cars are managed separately from the round and never receive a driver.
local function showroom(method, ...)
	if type(GarageShowroom) ~= 'table' then return nil end
	return try(GarageShowroom[method], ...)
end

local function validPreviewStatus(status)
	return status == 'loading' or status == 'ready' or status == 'unavailable'
end

local function startPreview(model, request)
	previewModel = model and model.id or nil
	previewRequest = request
	local config = garageConfig().Showroom
	local anchor = type(config) == 'table' and config.Anchor
	local zone = (state and state.garage) or garageConfig().Zone
	if not anchor and zone then
		-- Follow garage recalibration. Keep the car outside the pedestrian pad.
		anchor = {x = zone.x - math.max(9.0, (zone.radius or 4.5) + 4.5), y = zone.y, z = zone.z, heading = 0}
	end
	local started = model and type(anchor) == 'table' and showroom('open', model.model, anchor) == true
	previewStatus = started and 'loading' or 'unavailable'
	if not started then showroom('close') end
	showGarage()
end

local function closeGarage()
	if not garageOpen then return end
	garageOpen = false
	showroom('close')
	previewModel, previewStatus, previewRequest = nil, nil, 0
	try(SetNuiFocus, false, false)
	showGarage()
end

local function openGarage(quiet)
	if garageOpen then closeGarage(); return end
	if not inGarage() then
		if not quiet then TriggerEvent('chat:addMessage', {args = {'[Derby]', 'Acércate a pie a la zona de garaje.'}}) end
		return
	end
	if not garageNuiReady then
		if not quiet then TriggerEvent('chat:addMessage', {args = {'[Derby]', 'El garaje visual no está listo. Usa /dd autos y /dd auto <id>.'}}) end
		return
	end
	if try(IsNuiFocused) == true or type(SetNuiFocus) ~= 'function' then return end
	garageOpen = true
	if not pcall(SetNuiFocus, true, true) then closeGarage(); return end
	local model = knownModel(selectedModel)
	if not model then
		for _, candidate in ipairs(garageConfig().Models or {}) do
			model = knownModel(candidate.id)
			if model then break end
		end
	end
	startPreview(model, 0)
end

local function powerAvailable()
	return Config.Power and Config.Power.Enabled == true and cur and cur.alive and not cur.reported
		and cur.phase == 'running'
end

local function remaining(untilMs)
	return math.max(0, (untilMs or 0) - GetGameTimer())
end

local function showPower()
	local on = powerAvailable() and true or false
	local p = on and power and power.matchId == cur.matchId and power or nil
	hud({ type = 'power', enabled = on, matchId = on and cur.matchId or nil,
		armedMs = p and remaining(p.armedUntil) or 0, cooldownMs = p and remaining(p.coolUntil) or 0,
		key = (Config.Power or {}).Key ~= false and ((Config.Power or {}).Key or 'H') or '' })
end

local function requestPower()
	if not powerAvailable() then return false end
	local ped, veh = PlayerPedId(), cur.veh
	if not exists(ped) or not exists(veh) or try(GetVehiclePedIsIn, ped, false) ~= veh
		or try(GetPedInVehicleSeat, veh, -1) ~= ped then return false end
	local t = GetGameTimer()
	if (lastPowerRequest and t - lastPowerRequest < 500)
		or (power and power.matchId == cur.matchId and (remaining(power.armedUntil) > 0 or remaining(power.coolUntil) > 0))
		then return false end
	lastPowerRequest = t
	TriggerServerEvent('derby:power', cur.matchId)
	return true -- sent, not granted; only derby:powerState can show an armed charge
end

RegisterNetEvent('derby:profile', function(p)
	local m = type(p) == 'table' and knownModel(p.modelId)
	if not m then return end
	selectedModel, pendingModel = m.id, nil
	if garageOpen then showGarage() end
end)

RegisterNetEvent('derby:powerState', function(p)
	if type(p) ~= 'table' or not cur or p.matchId ~= cur.matchId or not cur.alive or cur.phase == 'over'
		or not finite(p.armedMs) or not finite(p.cooldownMs) then return end
	local t = GetGameTimer()
	power = {matchId = cur.matchId, armedUntil = t + math.max(0, p.armedMs), coolUntil = t + math.max(0, p.cooldownMs)}
	showPower()
end)

RegisterNUICallback('garagePreview', function(data, cb)
	if not garageOpen or not inGarage() then closeGarage(); cb({ok = false}); return end
	local model = type(data) == 'table' and knownModel(data.id)
	local request = type(data) == 'table' and data.request
	if not model or not finite(request) or request % 1 ~= 0 or request <= previewRequest or request > 2147483647 then
		cb({ok = false}); return
	end
	startPreview(model, request)
	cb({ok = true})
end)
RegisterNUICallback('garageRotate', function(data, cb)
	if not garageOpen or not inGarage() then closeGarage(); cb({ok = false}); return end
	local direction = type(data) == 'table' and data.direction
	if previewStatus ~= 'ready' or (direction ~= -1 and direction ~= 1) then cb({ok = false}); return end
	cb({ok = showroom('rotate', direction) == true})
end)
RegisterNUICallback('garageSelect', function(data, cb)
	local m = type(data) == 'table' and knownModel(data.id)
	if not garageOpen or not inGarage() then closeGarage(); cb({ok = false}); return end
	if not m or pendingModel then cb({ok = false}); return end
	pendingModel, pendingAt = m.id, GetGameTimer()
	TriggerServerEvent('derby:garageSelect', m.id)
	showGarage()
	cb({ok = true})
end)
RegisterNUICallback('garageClose', function(_, cb) closeGarage(); cb({ok = true}) end)
RegisterNUICallback('powerActivate', function(_, cb) cb({ok = requestPower()}) end)
RegisterCommand('ddgarage', function() openGarage(false) end, false)
RegisterCommand('ddgarage_use', function() openGarage(true) end, false)
RegisterCommand('ddpower', function() requestPower() end, false)
if type(RegisterKeyMapping) == 'function' then
	if garageConfig().Key ~= false then
		RegisterKeyMapping('ddgarage_use', 'Derby: abrir garaje', 'keyboard', garageConfig().Key or 'J')
	end
	if Config.Power and Config.Power.Enabled and Config.Power.Key ~= false then
		RegisterKeyMapping('ddpower', 'Derby: activar ariete', 'keyboard', Config.Power.Key or 'H')
	end
end

local function setCoords(ent, x, y, z)
	try(SetEntityCoords, ent, x + 0.0, y + 0.0, z + 0.0, false, false, false, false, -1.0)
end

-- Movement (including collision streaming and spawning a vehicle) can yield between events.
-- Only the current job may move/freeze the player; cancellation releases its freeze once.
local function releaseFreeze(job)
	if not frozen or frozen.job ~= job then return end
	local ped = frozen.ped
	frozen = nil
	if exists(ped) then try(FreezeEntityPosition, ped, false) end
end

local function cancelMovement()
	if movement then releaseFreeze(movement) end
	movement = nil
end

local function startMovement(kind)
	cancelMovement()
	local job = { kind = kind }
	movement = job
	return job
end

local function finishMovement(job)
	if movement == job then cancelMovement() end
end

local function moveWithFreeze(job, ped, x, y, z, heading)
	if movement ~= job or ped ~= PlayerPedId() or not exists(ped) then return false end
	frozen = { job = job, ped = ped }
	try(FreezeEntityPosition, ped, true)
	setCoords(ped, x, y, z)
	if heading then try(SetEntityHeading, ped, heading + 0.0) end
	return true
end

local function waitAlive(job, maxMs)
	local untilT = GetGameTimer() + maxMs
	while movement == job and GetGameTimer() < untilT do
		local ped = PlayerPedId()
		if exists(ped) and try(IsEntityDead, ped) == false then return ped end
		Wait(250)
	end
end

local function loadAround(job, x, y, z, ms)
	local untilT = GetGameTimer() + (ms or 1500)
	while movement == job and GetGameTimer() < untilT do
		try(RequestCollisionAtCoord, x + 0.0, y + 0.0, z + 0.0)
		Wait(100)
	end
	return movement == job
end

local function releaseProtection()
	local ped = protectedPed
	protectedPed = nil
	if exists(ped) then try(SetEntityCanBeDamaged, ped, true) end
end

local function updateProtection()
	local inRound = cur and not cur.returned
	local inLobby = Config.LobbyGodmode and lobbyEligible
	local ped = PlayerPedId()
	if protectedPed and (ped ~= protectedPed or not (inRound or inLobby)) then releaseProtection() end
	if (inRound or inLobby) and exists(ped) then
		-- Only claim a change we can later undo. The GTA VI proofs native uses a mask, not GTA V's eight flags.
		-- A ped already protected by a different resource is not ours to restore.
		if try(GetEntityCanBeDamaged, ped) == true and type(SetEntityCanBeDamaged) == 'function'
			and pcall(SetEntityCanBeDamaged, ped, false) and try(GetEntityCanBeDamaged, ped) == false then
			protectedPed = ped
		end
	end
end

local function deleteOwnedCar(record, moveDriver)
	local veh = record and record.handle
	if not veh or myCars[veh] ~= record then return end
	if not exists(veh) or (record.model and try(GetEntityModel, veh) ~= record.model) then
		myCars[veh] = nil
		return
	end
	if moveDriver then
		local ped = PlayerPedId()
		if exists(ped) and try(GetVehiclePedIsIn, ped, false) == veh then
			local p = try(GetEntityCoords, veh, false)
			if p then
				local x, y, z = xyz(p)
				setCoords(ped, x, y, z + 2.0)
			end
		end
	end
	try(FreezeEntityPosition, veh, false)
	try(DeleteEntity, veh)
	-- The typed handle must still match its known model if this job retries. When identity cannot be read,
	-- don't make a later attempt that could accidentally target a different entity.
	if not exists(veh) or not record.model then myCars[veh] = nil end
end

local function endGridShot(round)
	if not round or not round.gridShot then return end
	round.gridShot = nil
	try(DerbyShowroomCamera.close)
end

local function deleteRoundCars(round, moveDriver)
	endGridShot(round)
	for _, record in pairs(myCars) do
		if record.owner == round then deleteOwnedCar(record, moveDriver) end
	end
end

local function toLobby(job)
	local ped = waitAlive(job, 15000)
	if ped and try(GetVehiclePedIsIn, ped, false) == 0 then
		local l = lobbyPoint
		if moveWithFreeze(job, ped, l.x, l.y, l.z, l.heading) then loadAround(job, l.x, l.y, l.z) end
	end
	finishMovement(job)
end

-- ---- Aparecer en la arena -----------------------------------------------------------------------------------------
local function findGround(job, x, y, hintZ)
	for _ = 1, 25 do
		if movement ~= job then return nil end
		try(RequestCollisionAtCoord, x, y, (hintZ or 100.0))
		local found, gz = try(GetGroundZFor_3dCoord, x, y, hintZ and (hintZ + 3.0) or 1000.0)
		if found and gz then return gz end
		Wait(200)
	end
	if movement == job then return hintZ end
end

local function spawnCar(job, owner, models, first, x, y, z, heading)
	local order = { first }
	for i = 1, #models do if i ~= first then order[#order + 1] = i end end
	for _, i in ipairs(order) do
		if movement ~= job then return nil end
		local veh = try(CreateVehicle, models[i], x, y, z, heading)
		if exists(veh) and not myCars[veh] then
			local model = try(GetEntityModel, veh)
			local record = { handle = veh, model = model ~= 0 and model or nil, owner = owner }
			myCars[veh] = record
			if movement ~= job then
				-- The game completed its async request after cancellation. Clean this result only.
				deleteOwnedCar(record, false)
				return nil
			end
			record.fallback = i ~= first
			return record
		end
	end
end

local function driverOf(ped, veh)
	if try(GetVehiclePedIsIn, ped, false) ~= veh then return false end
	local driver = try(GetPedInVehicleSeat, veh, -1)
	return driver == nil or driver == ped
end

RegisterNetEvent('derby:prepare', function(data)
	if type(data) ~= 'table' or type(data.matchId) ~= 'number' or data.matchId <= lastPrepareId
		or (state and state.matchId and data.matchId < state.matchId) then return end
	lastPrepareId = data.matchId
	closeGarage()
	power, lastPowerRequest = nil, nil
	local job = startMovement()
	local old = cur
	if old then deleteRoundCars(old, true) end
	local maxHp = Config.MaxHealth or 100
	local round = {
		matchId = data.matchId, arena = data.arena, alive = true, phase = 'preparing',
		hp = maxHp, exploded = false, lastHitSent = {},
	}
	cur = round
	lastHit = nil
	updateProtection()
	hud({ type = 'personal', mode = 'loading', arena = data.arena.name })
	hud({ type = 'myhp', hp = maxHp })

	CreateThread(function()
		local function fail(reason)
			if movement ~= job or cur ~= round or round.phase ~= 'preparing' then return end
			finishMovement(job)
			deleteRoundCars(round, true)
			round.veh = nil
			TriggerServerEvent('derby:failed', data.matchId, reason)
		end

		local ped = waitAlive(job, 10000)
		if not ped then fail('player not alive'); return end
		if try(GetVehiclePedIsIn, ped, false) ~= 0 then fail('leave your current vehicle'); return end
		local s = data.slot
		local hint = s.z or data.arena.z
		local x, y = s.x + 0.0, s.y + 0.0
		if not moveWithFreeze(job, ped, x, y, (hint or 150.0) + 2.0) then fail('player unavailable'); return end
		if not loadAround(job, x, y, hint or 150.0) then return end
		local gz = findGround(job, x, y, hint)
		if not gz then fail('no ground'); return end
		if not moveWithFreeze(job, ped, x, y, gz + 1.0) then fail('player unavailable'); return end

		local m = knownModel(data.modelId)
		local models, first = Config.Vehicles, data.vehicle or 1
		if m then
			models, first = {m.model}, 1
			local fallback = Config.Vehicles and Config.Vehicles[1]
			if fallback and fallback ~= m.model then models[2] = fallback end
		end
		local record = spawnCar(job, round, models, first, x, y, gz + 0.6, (s.heading or 0.0) + 0.0)
		if not record then fail('vehicle'); return end
		local veh = record.handle
		if m and record.fallback then
			hud({ type = 'toast', text = 'Tu auto favorito no cargó. Usarás el de respaldo esta ronda.', cls = 'info' })
		end
		if ped ~= PlayerPedId() or not exists(ped) or try(IsEntityDead, ped) ~= false then
			fail('player unavailable')
			return
		end
		round.veh, round.groundZ = veh, gz
		try(SetEntityAsMissionEntity, veh, true, true)
		try(SetEntityInvincible, veh, false)
		try(SetVehicleFixed, veh)
		try(SetVehicleEngineHealth, veh, 1.0)
		try(SetVehicleBodyHealth, veh, 1.0)
		releaseFreeze(job)
		try(FreezeEntityPosition, veh, true)
		try(SetVehicleEngineOn, veh, true, true, false)

		-- Do not tell the server the slot is ready before the real driver's seat has been applied.
		local seatBy = GetGameTimer() + 2000
		while movement == job and GetGameTimer() < seatBy and not driverOf(ped, veh) do
			try(SetPedIntoVehicle, ped, veh, -1)
			Wait(100)
			if ped ~= PlayerPedId() or not exists(ped) or not exists(veh) then fail('driver seat'); return end
		end
		if movement ~= job then return end
		if not driverOf(ped, veh) then fail('driver seat'); return end
		if Config.LockDoors then try(SetVehicleDoorsLocked, veh, 4) end
		finishMovement(job)
		round.phase = 'frozen'
		-- Only film the seated driver's real car, never a spare network vehicle.
		if Config.GridCamera ~= false and DerbyShowroomCamera and not try(IsNuiFocused) then
			round.gridShot = try(DerbyShowroomCamera.open, veh, true) == true
		end
		TriggerServerEvent('derby:ready', data.matchId)
		hud({ type = 'personal', mode = 'ready', arena = data.arena.name })

		while cur == round and round.alive and round.phase == 'frozen' do
			local p = PlayerPedId()
			if exists(veh) and exists(p) and try(IsEntityDead, p) == false and not driverOf(p, veh) then
				try(SetPedIntoVehicle, p, veh, -1)
			end
			Wait(250)
		end
	end)
end)

RegisterNetEvent('derby:countdown', function(matchId, seconds)
	local round = cur
	if round and round.matchId == matchId and round.gridShot and finite(seconds) then
		-- The server announces the countdown once, not on every second.
		if seconds <= 2 then endGridShot(round)
		else
			CreateThread(function()
				Wait(math.floor((seconds - 2) * 1000))
				if cur == round then endGridShot(round) end
			end)
		end
	end
	hud({ type = 'countdown', seconds = seconds, playing = cur ~= nil and cur.matchId == matchId and cur.alive })
end)

-- ---- La ronda -----------------------------------------------------------------------------------------------------
local function explodeMyCar(veh)
	if not cur or cur.exploded or not exists(veh) then return end
	cur.exploded = true
	updateProtection()
	try(SetEntityInvincible, veh, false)
	try(SetVehicleEngineHealth, veh, 0.0)
	try(ExplodeVehicle, veh, true, false, 0)
end

local function report(reason, byOverride)
	if not cur or cur.reported then return end
	cur.reported = true
	local by = byOverride
	if not by and lastHit and GetGameTimer() - lastHit.at <= (Config.ContactMemory or 5.0) * 1000 then by = lastHit.id end
	TriggerServerEvent('derby:out', cur.matchId, reason, by)
end

local function aliveSet()
	local set = {}
	if state and cur and state.matchId == cur.matchId and state.alive then
		for _, p in ipairs(state.alive) do set[p.id] = p end
	end
	return set
end

-- Choques contra rivales. Antes contaba como choque ir a más de RamMinDeltaV cerca de un rival mientras el auto
-- "tocaba algo" (HasEntityCollidedWithAnything es verdadero solo por ir sobre el suelo), con tu propia velocidad como
-- impacto: pasar al lado de alguien le quitaba hasta 45 HP cada 650 ms y explotaba casi al primer roce.
-- Ahora hace falta un cambio brusco real de tu velocidad (dv) y que te estuvieras acercando al rival; el impacto es la
-- velocidad de acercamiento entre los dos, y solo lo informa quien embiste (o los dos si chocan de frente parejo).
local function trackContacts(matchId, myVeh, prevVel, dv)
	local myPos = try(GetEntityCoords, myVeh, false)
	if not myPos then return end
	local mx, my, mz = xyz(myPos)
	local me = PlayerId()
	local t = GetGameTimer()
	local range = Config.ContactRange or 6.5
	local alive = aliveSet()
	local minDv = Config.RamMinDeltaV or 5.0
	if not prevVel or dv < minDv then return end
	local best = nil

	for _, pid in ipairs(try(GetActivePlayers) or {}) do
		if pid ~= me then
			local sid = tonumber(try(GetPlayerServerId, pid))
			if sid and alive[sid] then
				local ped = try(GetPlayerPed, pid)
				if exists(ped) then
					local oVeh = try(GetVehiclePedIsIn, ped, false)
					local target = (exists(oVeh) and oVeh ~= myVeh and driverOf(ped, oVeh)) and oVeh or nil
					local pos = target and try(GetEntityCoords, target, false)
					local vel = target and try(GetEntityVelocity, target, 0)
					if pos and vel then
						local ox, oy, oz = xyz(pos)
						local dx, dy, dz = ox - mx, oy - my, oz - mz
						local d = math.sqrt(dx * dx + dy * dy + dz * dz)
						if d <= range and d > 0.01 then
							local ux, uy, uz = dx / d, dy / d, dz / d
							local ovx, ovy, ovz = xyz(vel)
							local mine = prevVel[1] * ux + prevVel[2] * uy + prevVel[3] * uz   -- yo hacia él
							local theirs = -(ovx * ux + ovy * uy + ovz * uz)                    -- él hacia mí
							local closing = mine + theirs
							if closing >= minDv and mine >= 1.0 and mine + 0.5 >= theirs and (not best or d < best.d) then
								best = { id = sid, d = d, mine = mine, theirs = theirs, closing = closing }
							end
						end
					end
				end
			end
		end
	end

	if not best then return end
	local lastSent = cur.lastHitSent[best.id]
	if lastSent and t - lastSent < (Config.RamCooldownMs or 900) then return end
	cur.lastHitSent[best.id] = t
	TriggerServerEvent('derby:hit', matchId, best.id, math.min(best.closing, dv * 2.0))
end

-- Salud del motor: lo que baja cuenta como daño del derby y se repone hasta el piso, para que el juego nunca
-- incendie ni explote el auto por su cuenta.
local function engineFloor() return Config.EngineHealthFloor or 0.45 end

local function holdEngine(veh)
	local floor = engineFloor()
	local eh = try(GetVehicleEngineHealth, veh)
	if type(eh) ~= 'number' or not (eh >= 0 and eh <= 1) then return 0 end
	local lost = 0
	if cur.lastEh and eh < cur.lastEh - 0.005 then
		lost = (cur.lastEh - eh) * (Config.MaxHealth or 100) * (Config.NativeDamageScale or 0.5)
	end
	if eh < floor then
		try(SetVehicleEngineHealth, veh, floor + 0.0)
		eh = floor
	end
	cur.lastEh = eh
	-- La carrocería también tiene piso: con la carrocería muy baja el juego puede destruir el auto por su cuenta.
	local bodyFloor = Config.BodyHealthFloor or 0.5
	local bh = try(GetVehicleBodyHealth, veh)
	if type(bh) == 'number' and bh >= 0 and bh < bodyFloor then try(SetVehicleBodyHealth, veh, bodyFloor + 0.0) end
	return lost
end

local function monitor(round)
	local matchId = round.matchId
	local outsideSince, exitedSince, idleSince = nil, nil, nil
	local warned = nil
	local prevVx, prevVy, prevVz, prevSpeed = nil, nil, nil, 0.0
	local lastHpSent, lastHpSentAt = Config.MaxHealth or 100, 0
	local graceUntil = GetGameTimer() + (Config.StartGraceSeconds or 3.0) * 1000
	local nativeLost = 0.0
	cur.lastEh = nil

	local function warn(kind, text, left)
		if warned ~= kind or left then
			warned = kind
			hud({ type = 'warn', kind = kind, text = text, left = left })
		end
	end
	local function clearWarn()
		if warned then warned = nil; hud({ type = 'warn' }) end
	end

	local function stillRunning()
		return cur == round and round.phase == 'running' and round.alive and not round.reported
	end
	while stillRunning() do
		Wait(50)
		if not stillRunning() then break end
		local t = GetGameTimer()
		local ped = PlayerPedId()
		local veh = cur.veh
		if try(IsEntityDead, ped) then report('dead'); break end
		if exists(veh) == false or try(IsEntityDead, veh) then
			cur.hp = 0
			hud({ type = 'myhp', hp = 0 })
			report('wrecked')
			break
		end

		-- Vida del derby: solo explota al llegar a 0. El daño del propio juego entra por holdEngine (escalado).
		local lost = holdEngine(veh)
		if t < graceUntil then lost = 0 end
		nativeLost = nativeLost + lost
		if nativeLost >= 1 then
			local whole = math.floor(nativeLost)
			nativeLost = nativeLost - whole
			cur.hp = math.max(0, (cur.hp or 100) - whole)
		end
		if (cur.hp or 100) <= 0 then
			cur.hp = 0
			hud({ type = 'myhp', hp = 0 })
			explodeMyCar(veh)
			report('wrecked')
			break
		end

		if cur.hp ~= lastHpSent and t - lastHpSentAt >= 250 then
			lastHpSent = cur.hp
			lastHpSentAt = t
			TriggerServerEvent('derby:hp', matchId, cur.hp)
		end
		hud({ type = 'myhp', hp = cur.hp })

		local currentVehicle = try(GetVehiclePedIsIn, ped, false)
		local inCar = currentVehicle == veh and driverOf(ped, veh)
		local pos = try(GetEntityCoords, inCar and veh or ped, false)
		local x, y, z = xyz(pos)

		if Config.WaterIsDeath and (try(IsEntityInWater, veh) or try(IsEntityInWater, ped)) then report('water'); break end
		local minZ = cur.arena and cur.arena.minZ or Config.MinZ
		local fell = pos and ((minZ and z < minZ) or (not minZ and cur.groundZ and z < cur.groundZ - Config.FallDepth))
		if fell then
			cur.hp = 0
			hud({ type = 'myhp', hp = 0 })
			explodeMyCar(veh)
			report('fell')
			break
		end

		local vel = try(GetEntityVelocity, veh, 0)
		local vx, vy, vz = xyz(vel)
		local dv = prevVx and math.sqrt((vx - prevVx) ^ 2 + (vy - prevVy) ^ 2 + (vz - prevVz) ^ 2) or 0.0
		if vel and t >= graceUntil then
			trackContacts(matchId, veh, prevVx and { prevVx, prevVy, prevVz } or nil, dv)
		end
		prevVx, prevVy, prevVz = vel and vx, vel and vy, vel and vz
		prevSpeed = try(GetEntitySpeed, veh) or math.sqrt(vx * vx + vy * vy + vz * vz)

		local warning = false
		if currentVehicle ~= nil and not inCar and Config.ExitVehicleSeconds > 0 then
			exitedSince = exitedSince or t
			local left = Config.ExitVehicleSeconds - (t - exitedSince) / 1000
			if left <= 0 then report('exited'); break end
			warn('exit', '¡VUELVE AL AUTO!', left)
			warning = true
		else
			exitedSince = nil
		end
		local zone = state and state.arena
		if pos and state and state.matchId == matchId and zone and zone.radius and zone.radius > 0 and not Zone.inside(zone, x, y) then
			outsideSince = outsideSince or t
			local left = Config.OutsideZoneSeconds - (t - outsideSince) / 1000
			if left <= 0 then report('zone'); break end
			if not warning then warn('zone', '¡VUELVE A LA ZONA!', left) end
			warning = true
		else
			outsideSince = nil
		end
		if Config.IdleSeconds > 0 and inCar and vel then
			if prevSpeed < Config.IdleSpeed then
				idleSince = idleSince or t
				local left = Config.IdleSeconds - (t - idleSince) / 1000
				if left <= 0 then report('idle'); break end
				if left <= 8 and not warning then warn('idle', '¡MUÉVETE!', left); warning = true end
			else
				idleSince = nil
			end
		end
		if not warning then clearWarn() end
	end
	if cur == round then hud({ type = 'warn' }) end
end

RegisterNetEvent('derby:damaged', function(matchId, dmg, newHp, byId, byName)
	if not cur or cur.matchId ~= matchId or not cur.alive then return end
	local maxHp = Config.MaxHealth or 100
	cur.hp = math.max(0, math.min(cur.hp or maxHp, tonumber(newHp) or 0))
	if byId and byId ~= myServerId() then
		lastHit = { id = byId, at = GetGameTimer() }
	end
	if exists(cur.veh) then
		if cur.hp <= 0 then
			explodeMyCar(cur.veh)
			report('wrecked', byId)
		else
			-- Solo lo visual (carrocería). El motor no se baja: con poca salud el juego lo incendia y explota solo.
			local frac = math.max(Config.BodyHealthFloor or 0.5, cur.hp / maxHp)
			try(SetVehicleBodyHealth, cur.veh, frac)
		end
	end
	hud({ type = 'myhp', hp = cur.hp })
	if byName then
		hud({ type = 'damage', dmg = dmg, hp = cur.hp, by = byName })
	end
end)

RegisterNetEvent('derby:hitConfirm', function(matchId, _, targetName, dmg, targetHp)
	if not cur or cur.matchId ~= matchId then return end
	hud({ type = 'hit', dmg = dmg, target = targetName, hp = targetHp })
end)

RegisterNetEvent('derby:go', function(matchId)
	if not cur or cur.matchId ~= matchId or not cur.alive or cur.phase ~= 'frozen' then return end
	local round = cur
	endGridShot(cur)
	cur.phase = 'running'
	showPower()
	updateProtection()
	if exists(cur.veh) then
		try(FreezeEntityPosition, cur.veh, false)
		try(SetEntityInvincible, cur.veh, false)
		try(SetVehicleEngineOn, cur.veh, true, true, false)
	end
	hud({ type = 'go' })
	CreateThread(function() monitor(round) end)
end)

local function returnFromRound(round, job)
	if cur ~= round or movement ~= job then return end
	deleteRoundCars(round, true)
	round.veh, round.returned = nil, true
	updateProtection()
	toLobby(job)
end

RegisterNetEvent('derby:eliminated', function(matchId, reason, place, reasonCode)
	if not cur or cur.matchId ~= matchId or not cur.alive or cur.phase == 'over' then return end
	local round = cur
	local job = startMovement()
	if reasonCode == 'wrecked' and exists(round.veh) then explodeMyCar(round.veh) end
	endGridShot(round)
	round.alive, round.reported, round.phase = false, true, 'eliminated'
	showPower()
	hud({ type = 'personal', mode = 'eliminated', reason = reason, place = place })
	CreateThread(function()
		Wait(3000)
		returnFromRound(round, job)
	end)
end)

RegisterNetEvent('derby:cleanup', function(matchId)
	if not cur or cur.matchId ~= matchId or cur.phase == 'over' then return end
	local round = cur
	local wasAlive = round.alive
	endGridShot(round)
	round.phase = 'over'
	showPower()
	-- Preserve a return already in flight. Otherwise replace the eliminated/prepare job, so only this one moves.
	local alreadyReturning = round.returned
	local job = alreadyReturning and movement or startMovement()
	CreateThread(function()
		if wasAlive then Wait(1500) end
		if cur ~= round then return end
		if not alreadyReturning then
			if movement ~= job then return end
			returnFromRound(round, job)
		end
		if cur ~= round then return end
		cur = nil
		updateProtection()
		hud({ type = 'personal', mode = 'none' })
	end)
end)

RegisterNetEvent('derby:toLobby', function()
	if Config.Entry or cur or not Config.AutoJoin or not Config.TeleportToLobbyOnJoin or not lobbyEligible then return end
	local job = startMovement('join-lobby')
	CreateThread(function() toLobby(job) end)
end)

-- The sweep is a retry for our own finished round only. Never promote an observed opponent/ambient vehicle
-- into an owned handle, and never move the player or modify the active match when the retry wakes.
RegisterNetEvent('derby:sweep', function(matchId)
	local pending = {}
	for _, record in pairs(myCars) do
		if record.owner.matchId == matchId then pending[#pending + 1] = record end
	end
	if #pending == 0 then return end
	CreateThread(function()
		Wait(2500)
		for _ = 1, 2 do
			for _, record in ipairs(pending) do
				if cur ~= record.owner or cur.returned then deleteOwnedCar(record, false) end
			end
			Wait(3000)
		end
	end)
end)

-- ---- Estado e interfaz --------------------------------------------------------------------------------------------
RegisterNetEvent('derby:state', function(s)
	state, stateAt = s, GetGameTimer()
	local me = myServerId()
	lobbyEligible = false
	for _, p in ipairs(s.queue or {}) do
		if tonumber(p.id) == me then lobbyEligible = true; break end
	end
	if not lobbyEligible and movement and movement.kind == 'join-lobby' then cancelMovement() end
	updateProtection()
	hud({ type = 'state', state = s, me = me })
end)

RegisterNetEvent('derby:feed', function(text, kind)
	hud({ type = 'feed', text = text, kind = kind })
end)

RegisterNetEvent('derby:lobbyPoint', function(l)
	if type(l) == 'table' and l.x then lobbyPoint = l end
end)

RegisterNetEvent('derby:capture', function()
	local ped = PlayerPedId()
	local veh = try(GetVehiclePedIsIn, ped, false)
	local e = (veh and veh ~= 0) and veh or ped
	local x, y, z = xyz(try(GetEntityCoords, e, false))
	TriggerServerEvent('derby:captured', x, y, z, try(GetEntityHeading, e) or 0.0)
end)

RegisterNUICallback('ready', function(_, cb)
	garageNuiReady = true
	if garageOpen and not inGarage() then closeGarage() else showGarage() end
	showPower()
	if state then
		local latest = {}
		for k, v in pairs(state) do latest[k] = v end
		latest.timeLeft = math.max(0, (tonumber(state.timeLeft) or 0) - math.floor((GetGameTimer() - stateAt) / 1000))
		hud({ type = 'state', state = latest, me = myServerId() })
	end
	if cur and cur.alive then hud({ type = 'myhp', hp = cur.hp }) end
	cb({})
end)

-- ---- Herramienta temporal para capturar spawns (/pos) -------------------------------------------------------------
local posList = {}
local pendingCopy = nil
local copySeq = 0

do
	local raw = try(GetResourceKvpString, 'derby_pos_list')
	if raw and raw ~= '' then
		local ok, decoded = pcall(json.decode, raw)
		if ok and type(decoded) == 'table' then posList = decoded end
	end
end

local function savePosList()
	local ok, encoded = pcall(json.encode, posList)
	if ok and encoded then try(SetResourceKvp, 'derby_pos_list', encoded) end
end

local function formatPosBlock()
	if #posList == 0 then return '' end
	return table.concat(posList, '\n')
end

local function posMsg(text, kind)
	hud({ type = 'feed', text = text, kind = kind or 'info' })
	TriggerEvent('chat:addMessage', { args = { '^3[POS]', text } })
end

local function copyPosText(text, label)
	if not text or text == '' then
		posMsg('La lista está vacía', 'out')
		return
	end
	copySeq = copySeq + 1
	pendingCopy = { seq = copySeq, text = text, label = label or ('#' .. #posList), retried = false }
	hud({ type = 'copy', text = text, seq = copySeq })
end

RegisterNUICallback('copyResult', function(data, cb)
	cb({})
	if not pendingCopy or (data and data.seq and data.seq ~= pendingCopy.seq) then return end
	local req = pendingCopy
	if data and data.ok then
		pendingCopy = nil
		hud({ type = 'toast', text = req.label .. ' copiado al clipboard', cls = 'hit' })
		posMsg(('%s copiado al clipboard (%d total)'):format(req.label, #posList), 'go')
		return
	end
	if not req.retried then
		req.retried = true
		CreateThread(function()
			if garageOpen or try(IsNuiFocused) == true then pendingCopy = nil; return end
			SetNuiFocus(true, false)
			Wait(80)
			hud({ type = 'copy', text = req.text, seq = req.seq })
			Wait(120)
			if not garageOpen then SetNuiFocus(false, false) end
		end)
	else
		pendingCopy = nil
		posMsg('No se pudo copiar al clipboard; mira F8/servidor', 'out')
	end
end)

local calibration = {}

local function spawnCalibBuggy()
	if cur then return posMsg('Espera a que termine tu partida para calibrar.', 'out') end
	local job = startMovement()
	CreateThread(function()
		local arena = (Config.Arenas and Config.Arenas[1]) or { x = -309.0, y = 453.6, z = 41.9 }
		local ped = waitAlive(job, 5000)
		if not ped then finishMovement(job); return end
		deleteRoundCars(calibration, true)
		if try(GetVehiclePedIsIn, ped, false) ~= 0 then
			finishMovement(job)
			return posMsg('Baja de tu vehículo para calibrar.', 'out')
		end
		if not moveWithFreeze(job, ped, arena.x, arena.y, (arena.z or 41.9) + 1.5) then
			finishMovement(job)
			return
		end
		if not loadAround(job, arena.x, arena.y, arena.z or 41.9) then return end
		local gz = findGround(job, arena.x, arena.y, arena.z or 41.9)
		if not gz then finishMovement(job); return end
		local record = spawnCar(job, calibration, Config.Vehicles, 1, arena.x, arena.y, gz + 0.6, 0.0)
		if movement ~= job then return end
		finishMovement(job)
		if record and ped == PlayerPedId() and exists(ped) then
			try(SetEntityAsMissionEntity, record.handle, true, true)
			try(SetPedIntoVehicle, ped, record.handle, -1)
			try(SetVehicleEngineOn, record.handle, true, true, false)
			posMsg('Dominator Buggy listo en Sahara Arena. Usa /pos en cada spawn.', 'go')
		else
			deleteOwnedCar(record, false)
			posMsg('No se pudo crear el dominatorbuggy', 'out')
		end
	end)
end

RegisterCommand('pos', function(_, args)
	local sub = (args[1] or ''):lower()
	if sub == 'clear' or sub == 'reset' then
		posList = {}
		savePosList()
		posMsg('Lista de spawns limpiada (0)', 'info')
		return
	elseif sub == 'undo' or sub == 'pop' then
		if #posList == 0 then return posMsg('No hay nada que deshacer', 'out') end
		table.remove(posList)
		savePosList()
		if #posList == 0 then return posMsg('Último eliminado (lista vacía)', 'info') end
		copyPosText(formatPosBlock(), ('Lista (%d)'):format(#posList))
		return
	elseif sub == 'copy' then
		copyPosText(formatPosBlock(), ('Lista (%d)'):format(#posList))
		return
	elseif sub == 'list' then
		posMsg(('Llevas %d punto(s) guardado(s):'):format(#posList), 'info')
		for i, line in ipairs(posList) do
			print(('[POS #%d] %s'):format(i, line))
			TriggerEvent('chat:addMessage', { args = { ('#%d'):format(i), line } })
		end
		return
	elseif sub == 'arena' or sub == 'car' then
		if cur then return posMsg('Espera a que termine tu partida para calibrar.', 'out') end
		ExecuteCommand('dd salir')
		spawnCalibBuggy()
		return
	end

	local ped = PlayerPedId()
	local veh = try(GetVehiclePedIsIn, ped, false)
	local e = (veh and veh ~= 0 and exists(veh)) and veh or ped
	local x, y, z = xyz(try(GetEntityCoords, e, false))
	local h = try(GetEntityHeading, e) or 0.0
	local entry = ('\t\t\t{ x = %.2f, y = %.2f, z = %.2f, heading = %.4f },'):format(x, y, z, h)
	posList[#posList + 1] = entry
	savePosList()
	print(('[POS #%d] %s'):format(#posList, entry))
	TriggerServerEvent('derby:posLog', #posList, entry)
	copyPosText(formatPosBlock(), ('Spawn #%d'):format(#posList))
end, false)

AddEventHandler('onClientResourceStop', function(res)
	if res == GetCurrentResourceName() then
		closeGarage()
		cancelMovement()
		releaseProtection()
		for _, record in pairs(myCars) do deleteOwnedCar(record, true) end
	end
end)

-- Reapply Derby protection on a replacement ped. Unqueued and returned players are not granted godmode.
CreateThread(function()
	while true do
		Wait(250)
		if garageOpen then
			if not inGarage() then closeGarage()
			else
				local status = showroom('step')
				if validPreviewStatus(status) and status ~= previewStatus then
					previewStatus = status
					showGarage()
				end
			end
		end
		if pendingModel and GetGameTimer() - pendingAt >= 4000 then
			pendingModel = nil
			if garageOpen then
				showGarage()
				hud({type = 'toast', text = 'El servidor no confirmó la selección. Vuelve a intentarlo.', cls = 'info'})
			end
		end
		updateProtection()
	end
end)

CreateThread(function()
	Wait(1500)
	TriggerServerEvent('derby:askLobby')
	TriggerServerEvent('derby:hello')
end)
