-- vimp-derby, servidor: lobby, cola, partida, vida/choques de autos, eliminaciones, puntos y comandos.
--
-- Fases: waiting (faltan jugadores) -> lobby (cuenta regresiva) -> preparing (cada uno aparece en su auto)
-- -> countdown (autos congelados, 5..1) -> running -> ended (ganador en pantalla) -> lobby/waiting.

local phase = 'waiting'
local phaseEndsAt = 0        -- GetGameTimer() en que termina la fase actual (0 = no tiene fin)
local queue = {}             -- id -> true: quieren jugar
local queueOrder = {}        -- ids en orden de llegada
local optedOut = {}          -- id -> true: dijeron /dd salir
local match = nil            -- la partida en curso
local matchCounter = 0
local arenaIndex = 0
local forcedArena = nil      -- id de arena elegida por un admin para la próxima
local captures = {}          -- id -> { kind, arenaId, radius }: un admin pidió guardar su posición
local lastBroadcastAt = 0
local helloAt, lobbyRequestAt, posLogAt = {}, {}, {}
local ramApiWarning = false
local RAM_RETRY_MS = 200
local SPAWN_BIND_RADIUS = 18.0

local function finiteNumber(value)
	if type(value) ~= 'number' and type(value) ~= 'string' then return nil end
	local n = tonumber(value)
	return n and n == n and n > -math.huge and n < math.huge and n or nil
end

local function positiveInteger(value)
	local n = finiteNumber(value)
	return n and n > 0 and math.tointeger(n) or nil
end

local function normalizedSource(value)
	if value == 0 or value == '0' then return 0 end
	return positiveInteger(value)
end

local function now() return GetGameTimer() end
local function secondsLeft() return phaseEndsAt > 0 and math.max(0, math.ceil((phaseEndsAt - now()) / 1000)) or 0 end
local function nameOf(id) return GetPlayerName(id) or ('#' .. tostring(id)) end

local function chat(target, text)
	TriggerClientEvent('chat:addMessage', target, { args = { 'DERBY', text } })
end

local function log(fmt, ...) print(fmt:format(...)) end

local function logField(value, maxLen)
	local s = type(value) == 'string' and value or '?'
	return (s:sub(1, maxLen):gsub('%c', ' '))
end

local function allowInterval(history, id, interval)
	local t = now()
	if history[id] and t - history[id] < interval then return false end
	history[id] = t
	return true
end

local function connected(value)
	local id = positiveInteger(value)
	if id and GetPlayerName(id) then return id end
end

local function participant(id)
	local p = id and match and match.players[id]
	if p and not p.detached then return p end
end

local function runningPlayer(id, matchId)
	if phase ~= 'running' or not match or match.id ~= positiveInteger(matchId) then return nil end
	local p = participant(id)
	if p and p.alive and p.ready then return p end
end

local function acceptsDamage()
	return now() - match.goAt >= math.max(0, Config.StartGraceSeconds or 0) * 1000
end

local function allowMove(id)
	if type(VimpAllowTeleport) == 'function' then VimpAllowTeleport(id, 15000) end
end

local function vehicleReadsAvailable()
	return type(GetPlayerPed) == 'function' and type(GetVehiclePedIsIn) == 'function'
		and type(GetPedInVehicleSeat) == 'function' and type(GetEntityCoords) == 'function'
end

local function occupiedDriver(id)
	local ped = positiveInteger(GetPlayerPed(id))
	local vehicle = ped and positiveInteger(GetVehiclePedIsIn(ped, false))
	if not vehicle then return nil, true end
	local driver = positiveInteger(GetPedInVehicleSeat(vehicle, -1))
	if not driver then return nil, true end
	if driver ~= ped then return nil, false end
	return vehicle, false
end

local function validPosition(entity)
	local pos = GetEntityCoords(entity)
	if not pos then return nil end
	local x, y, z = finiteNumber(pos.x), finiteNumber(pos.y), finiteNumber(pos.z)
	if not x or not y or not z or (x == 0 and y == 0 and z == 0) then return nil end
	return x, y, z
end

local function bindVehicle(id, p)
	if p.vehicle or not p.alive or not p.ready or not vehicleReadsAvailable() then return end
	-- Client handles are not network IDs. Bind only an accepted driver seat
	-- observed near the assigned spawn; no client-supplied vehicle identifier.
	local vehicle = occupiedDriver(id)
	if not vehicle then return end
	local x, y, z = validPosition(vehicle)
	if not x then return end
	local slot = p.slot
	if (x - slot.x)^2 + (y - slot.y)^2 + (z - (slot.z or match.arena.z))^2 <= SPAWN_BIND_RADIUS^2 then
		p.vehicle = vehicle
	end
end

local function bindReadyVehicles()
	for _, id in ipairs(match.order) do bindVehicle(id, match.players[id]) end
end

-- ---- Arenas: las de config.lua, con lo que los admins guardaron encima -----------------------------------------
local savedArenas = {}  -- id -> arena guardada en KVP

local function loadSaved()
	local text = GetResourceKvpString('arenas')
	local ok, data = pcall(json.decode, text or '{}')
	savedArenas = (ok and type(data) == 'table') and data or {}
end

local function saveArenas()
	SetResourceKvp('arenas', json.encode(savedArenas))
end

local function arenaList()
	local list, seen = {}, {}
	for _, a in ipairs(Config.Arenas) do
		local s = savedArenas[a.id]
		local merged = {}
		for k, v in pairs(a) do merged[k] = v end
		if s then for k, v in pairs(s) do merged[k] = v end end
		list[#list + 1] = Zone.prepare(merged)
		seen[a.id] = true
	end
	local extra = {}
	for id, s in pairs(savedArenas) do
		if not seen[id] and s.x and s.y then extra[#extra + 1] = s end
	end
	table.sort(extra, function(a, b) return a.id < b.id end)
	for _, a in ipairs(extra) do list[#list + 1] = Zone.prepare(a) end
	return list
end

local function findArena(id)
	for _, a in ipairs(arenaList()) do
		if a.id == id then return a end
	end
	return nil
end

local function pickArena()
	local list = arenaList()
	if forcedArena then
		local a = findArena(forcedArena)
		forcedArena = nil
		if a then return a end
	end
	if #list == 0 then return nil end
	if Config.ArenaRotation == 'order' then
		arenaIndex = arenaIndex % #list + 1
		return list[arenaIndex]
	end
	local i = math.random(1, #list)
	if #list > 1 and i == arenaIndex then i = i % #list + 1 end  -- no repetir la última
	arenaIndex = i
	return list[i]
end

-- ---- Estadísticas por licencia ------------------------------------------------------------------------------------
local function licenseOf(id)
	return GetPlayerIdentifierByType(id, 'license') or GetPlayerIdentifierByType(id, 'vimp') or ('name:' .. nameOf(id))
end

local function addStats(player, delta)
	-- The display ID can be reused after disconnecting. Always keep the original identity.
	local key = 'stats:' .. player.license
	local ok, s = pcall(json.decode, GetResourceKvpString(key) or '{}')
	if not ok or type(s) ~= 'table' then s = {} end
	s.name = player.name
	for k, v in pairs(delta) do s[k] = (finiteNumber(s[k]) or 0) + v end
	SetResourceKvp(key, json.encode(s))
end

local function topStats(n)
	local rows = {}
	local handle = StartFindKvp('stats:')
	if handle and handle ~= -1 then
		while true do
			local key = FindKvp(handle)
			if not key then break end
			local ok, s = pcall(json.decode, GetResourceKvpString(key) or '{}')
			if ok and type(s) == 'table' then rows[#rows + 1] = s end
		end
		EndFindKvp(handle)
	end
	table.sort(rows, function(a, b) return (a.points or 0) > (b.points or 0) end)
	local out = {}
	for i = 1, math.min(n, #rows) do out[i] = rows[i] end
	return out
end

-- ---- Cola ---------------------------------------------------------------------------------------------------------
local function enqueue(id)
	if queue[id] then return false end
	queue[id] = true
	queueOrder[#queueOrder + 1] = id
	return true
end

local function dequeue(id)
	if not queue[id] then return false end
	queue[id] = nil
	for i = #queueOrder, 1, -1 do
		if queueOrder[i] == id then table.remove(queueOrder, i) end
	end
	return true
end

local function queueCount() return #queueOrder end

local function queueNames()
	local out = {}
	for _, id in ipairs(queueOrder) do out[#out + 1] = { id = id, name = nameOf(id) } end
	return out
end

-- ---- Lo que ven los clientes ---------------------------------------------------------------------------------------
local function currentRadius()
	if not match then return 0 end
	if not match.goAt then return match.arena.radius end
	local t = (now() - match.goAt) / 1000 - Config.ShrinkAfter
	if t <= 0 then return match.arena.radius end
	local f = math.min(1, t / math.max(1, Config.ShrinkDuration))
	local minRadius = math.min(Config.ShrinkMinRadius, match.arena.radius)
	return match.arena.radius + (minRadius - match.arena.radius) * f
end

local function snapshot()
	local s = {
		phase = phase,
		timeLeft = secondsLeft(),
		queue = queueNames(),
		minPlayers = Config.MinPlayers,
		maxPlayers = Config.MaxPlayers,
		maxHealth = Config.MaxHealth or 100,
	}
	if match then
		s.matchId = match.id
		local r = currentRadius()
		s.arena = { name = match.arena.name, x = match.arena.x, y = match.arena.y, radius = r,
			polygon = match.arena.polygon, scale = r / math.max(0.1, match.arena.radius) }
		s.shrinking = match.goAt and (now() - match.goAt) / 1000 >= Config.ShrinkAfter or false
		local alive, out = {}, {}
		for _, id in ipairs(match.order) do
			local p = match.players[id]
			local row = { id = id, name = p.name, kills = p.kills, hp = p.hp }
			if p.alive then alive[#alive + 1] = row else row.reason = p.reason; out[#out + 1] = row end
		end
		s.alive, s.out = alive, out
		s.winner = match.winner
	end
	return s
end

local function broadcast(force)
	local t = now()
	if not force and t - lastBroadcastAt < 150 then return end
	lastBroadcastAt = t
	TriggerClientEvent('derby:state', -1, snapshot())
end

local function feed(text, kind)
	TriggerClientEvent('derby:feed', -1, text, kind or 'info')
end

local function setPhase(p, seconds)
	phase = p
	phaseEndsAt = seconds and seconds > 0 and (now() + seconds * 1000) or 0
	broadcast(true)
end

-- ---- Partida ------------------------------------------------------------------------------------------------------
local function aliveIds()
	local out = {}
	if not match then return out end
	for _, id in ipairs(match.order) do
		if match.players[id].alive then out[#out + 1] = id end
	end
	return out
end

local REASONS = {
	fell = 'se cayó', water = 'cayó al agua', zone = 'salió de la zona', wrecked = 'auto explotó',
	dead = 'murió', exited = 'se bajó del auto', idle = 'por campear', left = 'se desconectó',
	notready = 'no alcanzó a aparecer',
}

local finishMatch -- forward

local function recentAttacker(p)
	if not p or not p.lastHitBy then return nil end
	if now() - (p.lastHitAt or 0) <= (Config.ContactMemory or 5.0) * 1000 then
		return p.lastHitBy
	end
	return nil
end

local function eliminate(id, reason, by, noCredit)
	if not match or (phase ~= 'preparing' and phase ~= 'countdown' and phase ~= 'running') then return end
	local p = match.players[id]
	if not p or not p.alive then return end
	p.alive = false
	p.hp = 0
	p.reason = REASONS[reason] or reason
	p.place = #aliveIds() + 1
	if not by and not noCredit then by = recentAttacker(p) end
	local killer = not noCredit and by ~= id and participant(by)
	if killer and killer.alive and phase == 'running' then
		killer.kills = killer.kills + 1
		addStats(killer, { kills = 1, points = Config.Points.elimination })
		feed(('%s eliminó a %s (%s)'):format(killer.name, p.name, p.reason), 'kill')
	else
		feed(('%s %s'):format(p.name, p.reason), 'out')
	end
	if not p.detached then
		allowMove(id)
		TriggerClientEvent('derby:eliminated', id, match.id, p.reason, p.place, reason)
	end
	log('%s out (%s)%s', p.name, reason, killer and (' by ' .. killer.name) or '')
	broadcast(true)
	local alive = aliveIds()
	if phase == 'running' and (#alive == 0 or (#alive == 1 and not match.solo)) then
		finishMatch(alive[1])
	end
end

local function cleanupParticipants()
	if not match then return end
	for _, id in ipairs(match.order) do
		if participant(id) and connected(id) then
			allowMove(id)
			TriggerClientEvent('derby:cleanup', id, match.id)
		end
	end
	-- A todos: cada cliente borra los autos del derby que haya dejado y limpia la arena.
	local a = match.arena or {}
	TriggerClientEvent('derby:sweep', -1, match.id, a.x, a.y, a.z, a.radius)
end

finishMatch = function(winnerId, timeout)
	if not match or phase ~= 'running' then return end
	local w = participant(winnerId)
	if w and w.alive then
		match.winner = { id = winnerId, name = w.name, kills = w.kills }
		addStats(w, { wins = 1, points = Config.Points.win })
		feed(('¡%s gana el derby en %s!'):format(w.name, match.arena.name), 'win')
		chat(-1, ('%s gana en %s con %d eliminación(es)'):format(w.name, match.arena.name, w.kills))
	elseif timeout then
		local names = {}
		for _, id in ipairs(aliveIds()) do
			names[#names + 1] = match.players[id].name
			addStats(match.players[id], { points = Config.Points.survivedTimeout })
		end
		match.winner = { name = #names > 0 and table.concat(names, ', ') or 'nadie', draw = true }
		feed('¡Se acabó el tiempo! Sobreviven: ' .. match.winner.name, 'win')
	else
		match.winner = { name = 'nadie', draw = true }
		feed('Empate: no quedó nadie', 'win')
	end
	for _, id in ipairs(match.order) do
		local p = match.players[id]
		if p.started then addStats(p, { played = 1 }) end
	end
	log('match %d over: %s', match.id, match.winner.name)
	setPhase('ended', Config.EndScreen)
end

local function spawnSlots(arena, count)
	if type(arena.spawns) ~= 'table' or #arena.spawns == 0 then return nil end
	local slots = {}
	local n = #arena.spawns
	for i = 1, count do
		local idx = count < n and (math.floor((i - 1) * n / count) % n + 1) or ((i - 1) % n + 1)
		local s = arena.spawns[idx]
		slots[i] = { x = s.x, y = s.y, z = s.z, heading = s.heading }
	end
	return slots
end

local function startMatch(force)
	if match then return false, 'ya hay una partida' end
	for i = #queueOrder, 1, -1 do
		if not connected(queueOrder[i]) then dequeue(queueOrder[i]) end
	end
	if queueCount() == 0 then return false, 'no hay nadie en la cola' end
	if queueCount() < Config.MinPlayers and not force then return false, 'faltan jugadores' end
	local arena = pickArena()
	if not arena then return false, 'no hay arenas configuradas' end
	local slotsAvailable = type(arena.spawns) == 'table' and #arena.spawns or 0
	local count = math.min(queueCount(), Config.MaxPlayers, slotsAvailable)
	if count < 1 then return false, ('la arena %s no tiene zonas de spawn pre-definidas'):format(arena.id or '?') end
	if count < Config.MinPlayers and not force then return false, 'no hay suficientes salidas únicas' end
	if type(Config.Vehicles) ~= 'table' or #Config.Vehicles == 0 then return false, 'no hay autos configurados' end
	local slots = spawnSlots(arena, count)

	matchCounter = matchCounter + 1
	match = { id = matchCounter, arena = arena, players = {}, order = {}, startedAt = now() }
	local sameCar = Config.SameCarForAll and math.random(1, #Config.Vehicles) or nil
	local maxHp = Config.MaxHealth or 100
	for i = 1, count do
		local id = queueOrder[i]
		match.players[id] = {
			name = nameOf(id), license = licenseOf(id), slot = slots[i], alive = true, ready = false, kills = 0, hp = maxHp,
			lastHitBy = nil, lastHitAt = 0, lastHitSent = {}, hitAttempts = {},
		}
		match.order[#match.order + 1] = id
	end
	match.solo = #match.order == 1
	for _, id in ipairs(match.order) do dequeue(id) end

	log('match %d: %s with %d player(s)', match.id, arena.name, #match.order)
	feed(('Partida en %s: %d jugador(es)'):format(arena.name, #match.order), 'info')
	setPhase('preparing', Config.PrepareTimeout)
	for i, id in ipairs(match.order) do
		allowMove(id)
		TriggerClientEvent('derby:prepare', id, {
			matchId = match.id,
			arena = {
				id = arena.id, name = arena.name, x = arena.x, y = arena.y, z = arena.z,
				radius = arena.radius, minZ = arena.minZ or Config.MinZ,
			},
			slot = slots[i],
			vehicle = sameCar or math.random(1, #Config.Vehicles),
		})
	end
	return true
end

local function returnToLobby()
	cleanupParticipants()
	for _, id in ipairs(match.order) do
		if participant(id) and connected(id) and not optedOut[id] then enqueue(id) end
	end
	match = nil
	if queueCount() >= Config.MinPlayers then setPhase('lobby', Config.LobbyCountdown) else setPhase('waiting') end
end

local function enoughPlayers(alive)
	return #alive > 0 and (#alive > 1 or match.solo)
end

local function cancelBeforeStart()
	feed('No hay suficientes jugadores listos: partida cancelada', 'out')
	returnToLobby()
end

local function beginCountdown()
	for _, id in ipairs(match.order) do
		local p = match.players[id]
		if p.alive and not p.ready then eliminate(id, 'notready') end
	end
	if not enoughPlayers(aliveIds()) then return cancelBeforeStart() end
	setPhase('countdown', Config.StartCountdown)
	TriggerClientEvent('derby:countdown', -1, match.id, Config.StartCountdown)
end

local function go()
	local alive = aliveIds()
	if not enoughPlayers(alive) then return cancelBeforeStart() end
	match.goAt = now()
	for _, id in ipairs(alive) do match.players[id].started = true end
	setPhase('running', Config.MatchDuration)
	for _, id in ipairs(alive) do TriggerClientEvent('derby:go', id, match.id) end
	feed('¡YA!', 'go')
end

-- ---- El reloj -----------------------------------------------------------------------------------------------------
CreateThread(function()
	math.randomseed(os.time())
	loadSaved()
	while true do
		Wait(1000)
		local expired = phaseEndsAt > 0 and now() >= phaseEndsAt
		if phase == 'waiting' then
			if queueCount() >= Config.MinPlayers then setPhase('lobby', Config.LobbyCountdown) end
		elseif phase == 'lobby' then
			if queueCount() < Config.MinPlayers then
				setPhase('waiting')
			elseif queueCount() >= Config.MaxPlayers and secondsLeft() > Config.FullLobbyCountdown then
				setPhase('lobby', Config.FullLobbyCountdown)
			elseif expired then
				local ok, why = startMatch(false)
				if not ok then log('could not start: %s', why); setPhase('lobby', Config.LobbyCountdown) end
			else
				broadcast(true)
			end
		elseif phase == 'preparing' then
			bindReadyVehicles()
			local allReady = true
			for _, id in ipairs(match.order) do
				local p = match.players[id]
				if p.alive and not p.ready then allReady = false end
			end
			if allReady or expired then beginCountdown() end
		elseif phase == 'countdown' then
			bindReadyVehicles()
			if expired then go() end
		elseif phase == 'running' then
			if not acceptsDamage() then bindReadyVehicles() end
			if expired then finishMatch(nil, true) else broadcast(true) end
		elseif phase == 'ended' then
			if expired then returnToLobby() end
		end
	end
end)

-- ---- Eventos de los clientes --------------------------------------------------------------------------------------
RegisterNetEvent('derby:hello', function()
	local src = connected(source)
	if not src then return end
	local first = helloAt[src] == nil
	if not allowInterval(helloAt, src, 2000) then return end
	local p = participant(src)
	local added = Config.AutoJoin and not optedOut[src] and not p and enqueue(src)
	TriggerClientEvent('derby:state', src, snapshot())
	if first and Config.TeleportToLobbyOnJoin and not p then
		allowMove(src)
		TriggerClientEvent('derby:toLobby', src)
	end
	if added then broadcast(false) end
end)

RegisterNetEvent('derby:ready', function(matchId)
	local src = connected(source)
	if not match or match.id ~= positiveInteger(matchId) or phase ~= 'preparing' then return end
	local p = participant(src)
	if p and p.alive and not p.ready then
		p.ready = true
		bindVehicle(src, p)
		broadcast(true)
	end
end)

RegisterNetEvent('derby:failed', function(matchId, why)
	local src = connected(source)
	if not match or match.id ~= positiveInteger(matchId) or phase ~= 'preparing' then return end
	local p = participant(src)
	if not p or not p.alive or p.ready then return end
	log('%s could not spawn: %s', p.name, logField(why, 96))
	eliminate(src, 'notready', nil, true)
end)

-- Vida reportada por el dueño del auto (daño por choques locales, caídas, etc.)
RegisterNetEvent('derby:hp', function(matchId, hp)
	local src = connected(source)
	local p = runningPlayer(src, matchId)
	hp = finiteNumber(hp)
	if not p or not hp or not acceptsDamage() then return end
	hp = math.floor(hp)
	hp = math.max(0, math.min(Config.MaxHealth or 100, hp))
	if hp >= p.hp then return end
	p.hp = hp
	if p.hp <= 0 then
		eliminate(src, 'wrecked')
	else
		broadcast(false)
	end
end)

-- Filter a client-reported ram against two distinct drivers/vehicles and fresh-enough
-- replicated context. This corroborates a report; it does not simulate the collision.
local function checkRamContext(src, targetId, attacker, victim)
	if not vehicleReadsAvailable() then
		if not ramApiWarning then
			ramApiWarning = true
			log('Derby vehicle/seat server reads are unavailable; ram damage is disabled.')
		end
		return false, false
	end
	if not attacker.vehicle then bindVehicle(src, attacker) end
	if not victim.vehicle then bindVehicle(targetId, victim) end
	local aVeh, aMissing = occupiedDriver(src)
	local vVeh, vMissing = occupiedDriver(targetId)
	if (not aVeh and not aMissing) or (not vVeh and not vMissing) then return false, false end
	if not aVeh or not vVeh then return false, true end
	if aVeh == vVeh then return false, false end
	if not attacker.vehicle or not victim.vehicle then return false, true end
	if attacker.vehicle ~= aVeh or victim.vehicle ~= vVeh then return false, false end
	local ax, ay, az = validPosition(aVeh)
	local vx, vy, vz = validPosition(vVeh)
	if not ax or not vx then return false, true end
	local limit = (Config.ContactRange or 6.5) * 4.0 -- keep the latency allowance
	return (ax - vx)^2 + (ay - vy)^2 + (az - vz)^2 <= limit^2, false
end

local function applyRam(src, matchId, targetId, impactSpeed, mayRetry)
	local attacker = runningPlayer(src, matchId)
	local victim = runningPlayer(targetId, matchId)
	if not attacker or not victim or not acceptsDamage() then return end
	local t = now()
	local cd = Config.RamCooldownMs or 650
	if attacker.lastHitSent[targetId] and t - attacker.lastHitSent[targetId] < cd then return end

	local valid, missing = checkRamContext(src, targetId, attacker, victim)
	if not valid then
		if mayRetry and missing then
			-- A seat/first pose may trail the script event. At most one short retry,
			-- with the same participants and round, not a proximity-only fallback.
			SetTimeout(RAM_RETRY_MS, function()
				if runningPlayer(src, matchId) == attacker and runningPlayer(targetId, matchId) == victim then
					applyRam(src, matchId, targetId, impactSpeed, false)
				end
			end)
		end
		return
	end

	attacker.lastHitSent[targetId] = t
	local raw = impactSpeed * (Config.RamDamageScale or 2.6)
	local dmg = math.floor(math.max(Config.RamMinDamage or 6, math.min(Config.RamMaxDamage or 45, raw)) + 0.5)

	victim.lastHitBy = src
	victim.lastHitAt = t
	victim.hp = math.max(0, victim.hp - dmg)

	local selfDmg = math.floor(dmg * (Config.RamSelfRatio or 0.20) + 0.5)
	if selfDmg > 0 and attacker.hp > 1 then
		attacker.hp = math.max(1, attacker.hp - selfDmg)
	end

	TriggerClientEvent('derby:damaged', targetId, match.id, dmg, victim.hp, src, attacker.name)
	TriggerClientEvent('derby:hitConfirm', src, match.id, targetId, victim.name, dmg, victim.hp)
	if selfDmg > 0 then
		TriggerClientEvent('derby:damaged', src, match.id, selfDmg, attacker.hp, src, nil)
	end

	if victim.hp <= 0 then
		eliminate(targetId, 'wrecked', src)
	else
		broadcast(false)
	end
end

RegisterNetEvent('derby:hit', function(matchId, targetId, impactSpeed)
	local src = connected(source)
	targetId = positiveInteger(targetId)
	impactSpeed = finiteNumber(impactSpeed)
	if not src or not targetId or src == targetId or not impactSpeed
		or impactSpeed < (Config.RamMinDeltaV or 5.0) then return end
	local attacker = runningPlayer(src, matchId)
	if not attacker or not runningPlayer(targetId, matchId) or not acceptsDamage() then return end
	if not allowInterval(attacker.hitAttempts, targetId, RAM_RETRY_MS + 1) then return end
	applyRam(src, matchId, targetId, impactSpeed, true)
end)

RegisterNetEvent('derby:out', function(matchId, reason)
	local src = connected(source)
	if not runningPlayer(src, matchId) then return end
	if type(reason) ~= 'string' or not REASONS[reason] or reason == 'left' or reason == 'notready' then return end
	eliminate(src, reason) -- credit only the server's accepted recent hit, never a client-supplied ID
end)

-- Respuesta a /ddadmin setarena | addspawn | setlobby
RegisterNetEvent('derby:captured', function(x, y, z, heading)
	local src = connected(source)
	if not src then return end
	local c = captures[src]
	captures[src] = nil
	x, y, z, heading = finiteNumber(x), finiteNumber(y), finiteNumber(z), finiteNumber(heading)
	if not c or now() >= c.expiresAt or not x or not y or not z or not heading then return end
	if c.kind == 'lobby' then
		SetResourceKvp('lobby', json.encode({ x = x, y = y, z = z, heading = heading }))
		TriggerClientEvent('derby:lobbyPoint', -1, { x = x, y = y, z = z, heading = heading })
		return chat(src, ('lobby guardado en %.1f, %.1f, %.1f'):format(x, y, z))
	end
	local base = findArena(c.arenaId) or {}
	local a = savedArenas[c.arenaId] or {}
	a.id = c.arenaId
	a.name = a.name or base.name or c.arenaId
	if c.kind == 'arena' then
		a.x, a.y, a.z = x, y, z
		a.radius = c.radius or a.radius or base.radius or 20.0
		chat(src, ('arena %s: centro %.1f, %.1f, %.1f, radio %.0f m'):format(a.id, x, y, z, a.radius))
	elseif c.kind == 'spawn' then
		if a.x == nil and base.x == nil then a.x, a.y, a.z, a.radius = x, y, z, base.radius or 20.0 end
		a.spawns = a.spawns or {}
		a.spawns[#a.spawns + 1] = { x = x, y = y, z = z, heading = heading }
		chat(src, ('arena %s: salida %d guardada (%.1f, %.1f, %.1f)'):format(a.id, #a.spawns, x, y, z))
	end
	savedArenas[c.arenaId] = a
	saveArenas()
end)

AddEventHandler('playerDropped', function()
	local src = positiveInteger(source)
	if not src then return end
	local p = participant(src)
	local wasQueued = dequeue(src)
	optedOut[src], captures[src] = nil, nil
	helloAt[src], lobbyRequestAt[src], posLogAt[src] = nil, nil, nil
	if p then
		p.detached = true
		eliminate(src, 'left', nil, true)
	end
	if wasQueued then broadcast(false) end
end)

AddEventHandler('onResourceStop', function(res)
	if res ~= GetCurrentResourceName() then return end
	if match then cleanupParticipants() end
end)

-- ---- Comandos -----------------------------------------------------------------------------------------------------
local function help(src)
	chat(src, '/dd entrar | /dd salir | /dd estado | /dd top')
end

RegisterCommand('dd', function(src, args)
	src = normalizedSource(src)
	if not src or (src ~= 0 and not connected(src)) then return end
	local sub = (args[1] or ''):lower()
	if src == 0 then
		if sub == 'estado' or sub == '' then
			print(('phase %s, %ds, %d in queue, match %s'):format(phase, secondsLeft(), queueCount(),
				match and (match.arena.name .. ', ' .. #aliveIds() .. ' alive') or 'none'))
		end
		return
	end
	if sub == 'entrar' or sub == 'join' then
		optedOut[src] = nil
		if participant(src) then return chat(src, 'ya estás en la partida') end
		if enqueue(src) then
			chat(src, ('estás en la cola (%d/%d)'):format(queueCount(), Config.MinPlayers))
			broadcast(true)
		else
			chat(src, 'ya estabas en la cola')
		end
	elseif sub == 'salir' or sub == 'leave' then
		optedOut[src] = true
		local was = dequeue(src)
		local p = participant(src)
		if p and p.alive then eliminate(src, 'exited', nil, true) end
		chat(src, was and 'saliste de la cola (/dd entrar para volver)' or 'no jugarás la próxima (/dd entrar para volver)')
		broadcast(true)
	elseif sub == 'estado' or sub == 'status' then
		if match then
			chat(src, ('%s en %s: %d vivos, %ds'):format(phase, match.arena.name, #aliveIds(), secondsLeft()))
		else
			chat(src, ('%s: %d en cola (mínimo %d)%s'):format(phase, queueCount(), Config.MinPlayers,
				phase == 'lobby' and (', empieza en ' .. secondsLeft() .. 's') or ''))
		end
	elseif sub == 'top' then
		local rows = topStats(5)
		if #rows == 0 then return chat(src, 'aún no hay puntajes') end
		for i, r in ipairs(rows) do
			chat(src, ('%d. %s  %d pts  %d victorias  %d elim.'):format(i, r.name or '?', r.points or 0, r.wins or 0, r.kills or 0))
		end
	else
		help(src)
	end
end, false)

local function adminReply(src, text)
	if src == 0 then print(text) else chat(src, text) end
end

local function needPlayer(src)
	if src == 0 then print('eso hay que hacerlo desde el juego'); return false end
	return true
end

RegisterCommand('ddadmin', function(src, args)
	src = normalizedSource(src)
	if not src or (src ~= 0 and not connected(src)) then return end
	local sub = (args[1] or ''):lower()
	if sub == 'start' then
		if match then return adminReply(src, 'ya hay una partida') end
		if src ~= 0 and not queue[src] then optedOut[src] = nil; enqueue(src) end
		local ok, why = startMatch(true)
		adminReply(src, ok and 'partida iniciada' or ('no se pudo: ' .. why))
	elseif sub == 'stop' then
		if not match then return adminReply(src, 'no hay partida') end
		feed('Un admin detuvo la partida', 'out')
		match.winner = { name = 'nadie', draw = true }
		setPhase('ended', 3)
		adminReply(src, 'partida detenida')
	elseif sub == 'skip' then
		if phase == 'lobby' or phase == 'waiting' then
			local ok, why = startMatch(true)
			adminReply(src, ok and 'partida iniciada' or ('no se pudo: ' .. why))
		end
	elseif sub == 'arenas' then
		for _, a in ipairs(arenaList()) do
			adminReply(src, ('%s: %s (%.0f, %.0f%s) r=%.0f%s'):format(a.id, a.name, a.x or 0, a.y or 0,
				a.z and (', ' .. math.floor(a.z)) or '', a.radius or 0,
				a.spawns and (' ' .. #a.spawns .. ' salidas') or ''))
		end
	elseif sub == 'arena' then
		local id = args[2]
		if not id or not findArena(id) then return adminReply(src, 'uso: /ddadmin arena <id> (ver /ddadmin arenas)') end
		forcedArena = id
		adminReply(src, ('la próxima partida será en %s'):format(findArena(id).name))
	elseif sub == 'setarena' then
		if not needPlayer(src) then return end
		local id = args[2]
		if not id then return adminReply(src, 'uso: /ddadmin setarena <id> [radio] [nombre...]') end
		local radius = finiteNumber(args[3])
		if args[3] and (not radius or radius <= 0) then return adminReply(src, 'radio inválido') end
		if args[4] then
			savedArenas[id] = savedArenas[id] or { id = id }
			savedArenas[id].name = table.concat(args, ' ', 4)
		end
		captures[src] = { kind = 'arena', arenaId = id, radius = radius, expiresAt = now() + 10000 }
		TriggerClientEvent('derby:capture', src)
	elseif sub == 'addspawn' then
		if not needPlayer(src) then return end
		local id = args[2]
		if not id then return adminReply(src, 'uso: /ddadmin addspawn <id> (párate donde va un auto, mirando al centro)') end
		captures[src] = { kind = 'spawn', arenaId = id, expiresAt = now() + 10000 }
		TriggerClientEvent('derby:capture', src)
	elseif sub == 'clearspawns' then
		local id = args[2]
		if not id or not savedArenas[id] then return adminReply(src, 'esa arena no tiene salidas guardadas') end
		savedArenas[id].spawns = nil
		saveArenas()
		adminReply(src, ('salidas de %s borradas'):format(id))
	elseif sub == 'reset' then
		local id = args[2]
		if not id or not savedArenas[id] then return adminReply(src, 'uso: /ddadmin reset <id> (vuelve a config.lua)') end
		savedArenas[id] = nil
		saveArenas()
		adminReply(src, ('%s vuelve a lo de config.lua'):format(id))
	elseif sub == 'setlobby' then
		if not needPlayer(src) then return end
		captures[src] = { kind = 'lobby', expiresAt = now() + 10000 }
		TriggerClientEvent('derby:capture', src)
	else
		adminReply(src, '/ddadmin start | stop | skip | arenas | arena <id> | setarena <id> [radio] [nombre] | addspawn <id> | clearspawns <id> | reset <id> | setlobby')
	end
end, true)

RegisterNetEvent('derby:posLog', function(index, entry)
	local src = connected(source)
	index = positiveInteger(index)
	if not src or not index or index > 10000 or type(entry) ~= 'string' or #entry > 160
		or not allowInterval(posLogAt, src, 1000) then return end
	log('POS #%d (%s): %s', index, logField(nameOf(src), 64), logField(entry, 160))
end)

-- El lobby guardado con /ddadmin setlobby, para los clientes que preguntan.
RegisterNetEvent('derby:askLobby', function()
	local src = connected(source)
	if not src or not allowInterval(lobbyRequestAt, src, 2000) then return end
	local ok, l = pcall(json.decode, GetResourceKvpString('lobby') or 'null')
	if ok and type(l) == 'table' and finiteNumber(l.x) and finiteNumber(l.y) and finiteNumber(l.z) then
		TriggerClientEvent('derby:lobbyPoint', src, l)
	end
end)
