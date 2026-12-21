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
local countdownArenaId
local padSample, profile, selectAt, garageListAt = {}, {}, {}, {}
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

local arenaCache, savedGarage

local function loadSaved()
	local text = GetResourceKvpString('arenas')
	local ok, data = pcall(json.decode, text or '{}')
	local gok, g = pcall(json.decode, GetResourceKvpString('garage:zone') or 'null')
	if gok and type(g) == 'table' and finiteNumber(g.x) and finiteNumber(g.y) and finiteNumber(g.z) then
		savedGarage=g
	end
	savedArenas = (ok and type(data) == 'table') and data or {}
	arenaCache = nil
end

local function saveArenas()
	arenaCache = nil
	SetResourceKvp('arenas', json.encode(savedArenas))
end

local function arenaList()
	if arenaCache then return arenaCache end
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
	arenaCache = list
	return list
end

local function findArena(id)
	for _, a in ipairs(arenaList()) do
		if a.id == id then return a end
	end
	return nil
end

-- Garage keys are stable slugs. No uint64 hashes or private IDs go over NUI.
local function garageZone()
	return savedGarage or (Config.Garage and Config.Garage.Zone)
end

local function garageModels()
	return (Config.Garage and Config.Garage.Models) or {}
end

local function modelById(id)
	if type(id) ~= 'string' or #id == 0 or #id > 48 or not id:match('^[a-z0-9_%-]+$') then return end
	for _, v in ipairs(garageModels()) do
		if v.id == id and v.enabled ~= false and v.model then return v end
	end
end

local function profileKey(id)
	local stable = GetPlayerIdentifierByType(id, 'license') or GetPlayerIdentifierByType(id, 'vimp')
	return type(stable) == 'string' and stable ~= '' and ('garage:model:' .. stable) or nil
end

local function defaultModel()
	for _, v in ipairs(garageModels()) do if modelById(v.id) then return v.id end end
end

local function chosenModel(id)
	if profile[id] then return profile[id] end
	local key = profileKey(id)
	local choice = key and GetResourceKvpString(key)
	profile[id] = modelById(choice) and choice or defaultModel()
	return profile[id]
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

-- Physical arena queues: one FIFO per choice, one round at a time.
local function dequeue(id)
	if not queue[id] then return false end
	queue[id] = nil
	for i = #queueOrder, 1, -1 do
		if queueOrder[i] == id then table.remove(queueOrder, i) end
	end
	return true
end

local function enqueue(id, arenaId)
	if not arenaId or queue[id] == arenaId then return false end
	dequeue(id)
	queue[id] = arenaId
	queueOrder[#queueOrder + 1] = id
	return true
end

local function queueCount(arenaId)
	if not arenaId then return #queueOrder end
	local n = 0
	for _, id in ipairs(queueOrder) do if queue[id] == arenaId then n = n + 1 end end
	return n
end

local function queueNames()
	local out = {}
	for _, id in ipairs(queueOrder) do out[#out + 1] = {id=id, name=nameOf(id), arenaId=queue[id]} end
	return out
end

local function inFootPose(id)
	if not GetPlayerPed or not GetEntityCoords or not GetVehiclePedIsIn then return end
	local ped = positiveInteger(GetPlayerPed(id))
	if not ped or GetVehiclePedIsIn(ped, false) ~= 0 then return end
	return validPosition(ped)
end

local function padDistance(z, x, y, h, margin)
	if type(z) ~= 'table' or not x then return end
	local a,b,c = finiteNumber(z.x),finiteNumber(z.y),finiteNumber(z.z)
	local cfg = Config.Entry or {}
	local r = finiteNumber(z.radius) or finiteNumber(cfg.radius) or 5
	local v = finiteNumber(z.height) or finiteNumber(cfg.height) or 3
	if not a or not b or not c or r <= 0 or v <= 0 then return end
	if math.abs(h-c) > v+(margin or 0) then return end
	local dist = (x-a)^2+(y-b)^2
	if dist <= (r+(margin or 0))^2 then return dist end
end

local function atPad(id)
	if not connected(id) or participant(id) then return end
	local x,y,z = inFootPose(id)
	if not x then return end
	local current = padSample[id]
	local m = math.max(0,finiteNumber((Config.Entry or {}).leaveMargin) or 1)
	local best, nearest
	for _, a in ipairs(arenaList()) do
		-- Only keep an already-inside player across the small exit margin.
		local keepMargin = current and current.id == a.id and (queue[id] or optedOut[id])
		local d = padDistance(a.entry,x,y,z,keepMargin and m or 0)
		if d and (not nearest or d < nearest) then best,nearest=a.id,d end
	end
	return best
end

local function samplePad(id, t)
	local arenaId = atPad(id)
	local prev = padSample[id]
	if not arenaId then
		padSample[id], optedOut[id] = nil,nil
		return dequeue(id)
	end
	if not prev or prev.id ~= arenaId then
		padSample[id],optedOut[id] = {id=arenaId, since=t},nil
		return dequeue(id)
	end
	local dwell = math.max(0,finiteNumber((Config.Entry or {}).dwellMs) or 750)
	return not optedOut[id] and t-prev.since >= dwell and enqueue(id,arenaId) or false
end

-- A world-spawn trial is granted only by the server console, for one connected player.
-- Any additional player or round revokes it; the client also expires silent grants.
local trialPlayer, trialUntil, trialNext
RegisterCommand('ddshowroomtrial', function(src, args)
	if src ~= 0 then return end
	local cfg = (Config.Garage or {}).Showroom
	local players = GetPlayers()
	local listed = #players == 1 and positiveInteger(players[1])
	local request = table.concat(args or {}, ' ')
	local wants = positiveInteger(request)
	if not wants and listed and request ~= '' and nameOf(listed):lower() == request:lower() then wants = listed end
	if trialPlayer then TriggerClientEvent('derby:showroomTrial', trialPlayer, false) end
	trialPlayer, trialUntil, trialNext = nil, nil, nil
	if not (type(cfg) == 'table' and cfg.AllowWorldSpawnForTest == true
		and phase == 'waiting' and not match and wants and listed == wants) then
		log('showroom trial not started; needs the id of the only connected player and an idle Derby')
		return
	end
	trialPlayer, trialUntil, trialNext = listed, now()+600000, 0
	log('showroom trial enabled for one player (%d), max 10 minutes', listed)
end, false)

local function showroomTrial(players)
	if not trialPlayer then return end
	local t = now()
	if phase ~= 'waiting' or match or t >= trialUntil or #players ~= 1 or positiveInteger(players[1]) ~= trialPlayer then
		TriggerClientEvent('derby:showroomTrial',trialPlayer,false)
		trialPlayer,trialUntil,trialNext=nil,nil,nil
	elseif t >= trialNext then
		trialNext=t+1000
		TriggerClientEvent('derby:showroomTrial',trialPlayer,true)
	end
end

local function pollPads()
	local changed, seen = false,{}
	local players = GetPlayers()
	showroomTrial(players)
	for _, v in ipairs(players) do
		local id = positiveInteger(v)
		if id then seen[id]=true; if samplePad(id,now()) then changed=true end end
	end
	for i = #queueOrder,1,-1 do
		local id=queueOrder[i]
		if not seen[id] then dequeue(id); padSample[id],optedOut[id]=nil,nil; changed=true end
	end
	return changed
end

local function raceCapacity(arena)
	return math.min(Config.MaxPlayers, type(arena.spawns) == 'table' and #arena.spawns or 0)
end

local function eligible(id, least)
	local a = id and findArena(id)
	if a and a.entry and raceCapacity(a) >= least and queueCount(id) >= least then return a end
end

local function chooseArena(least)
	local a=eligible(countdownArenaId,least) or eligible(forcedArena,least)
	if a then return a end
	-- First waiting entrant whose arena has enough players wins the next slot.
	local checked={}
	for _, id in ipairs(queueOrder) do
		local k=queue[id]
		if not checked[k] then
			a=eligible(k,least)
			if a then return a end
			checked[k]=true
		end
	end
end

local function powerState(id,p)
	local t=now()
	TriggerClientEvent('derby:powerState', id, {matchId=match and match.id or 0,
		armedMs=math.max(0,(p and p.armedUntil or 0)-t),
		cooldownMs=math.max(0,(p and p.cooldownUntil or 0)-t)})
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
		queue = queueNames(), arenas = {}, garage=garageZone(), countdownArenaId = countdownArenaId,
		minPlayers = Config.MinPlayers,
		maxPlayers = Config.MaxPlayers,
		maxHealth = Config.MaxHealth or 100,
	}
	for _, a in ipairs(arenaList()) do
		if a.entry then s.arenas[#s.arenas+1] = {id=a.id, name=a.name, queued=queueCount(a.id), entry=a.entry} end
	end
	if match then
		s.matchId = match.id
		local r = currentRadius()
		s.arena = { id = match.arena.id, name = match.arena.name, x = match.arena.x, y = match.arena.y, z = match.arena.z, radius = r,
			polygon = match.arena.polygon, scale = r / math.max(0.1, match.arena.radius) }
		s.shrinking = match.goAt and (now() - match.goAt) / 1000 >= Config.ShrinkAfter or false
		local alive, out = {}, {}
		for _, id in ipairs(match.order) do
			local p = match.players[id]
			local row = { id = id, name = p.name, kills = p.kills, hp = p.hp, detached = p.detached or nil, armedMs = math.max(0,(p.armedUntil or 0)-now()) }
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

-- The public snapshots power map directory signs; optional gameplay announcements
-- are only for the current round and those waiting at its entry, not all free roam.
local function toAudience(fn)
	if not match then return end
	local sent={}
	for _, id in ipairs(match.order) do
		if participant(id) and connected(id) then sent[id]=true; fn(id) end
	end
	for _, id in ipairs(queueOrder) do
		if not sent[id] and queue[id] == match.arena.id then fn(id) end
	end
end

local function feed(text, kind)
	toAudience(function(id) TriggerClientEvent('derby:feed',id,text,kind or 'info') end)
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
	p.armedUntil = nil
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
		local msg=('%s gana en %s con %d eliminación(es)'):format(w.name,match.arena.name,w.kills)
		toAudience(function(id) chat(id,msg) end)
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
	pollPads() -- re-check location at lock-in; console commands cannot bypass this.
	if queueCount() == 0 then return false, 'no hay nadie en la cola' end
	local arena = chooseArena(force and 1 or Config.MinPlayers)
	if not arena then return false, 'faltan jugadores en la misma zona de entrada' end
	local entrants={}
	for _, id in ipairs(queueOrder) do if queue[id] == arena.id then entrants[#entrants+1]=id end end

	local count = math.min(#entrants, raceCapacity(arena))
	if count < 1 then return false, ('la arena %s no tiene zonas de spawn pre-definidas'):format(arena.id or '?') end
	if count < Config.MinPlayers and not force then return false, 'no hay suficientes salidas únicas' end
	if type(Config.Vehicles) ~= 'table' or #Config.Vehicles == 0 then return false, 'no hay autos configurados' end
	local slots = spawnSlots(arena, count)

	countdownArenaId = nil
	if forcedArena == arena.id then forcedArena=nil end
	matchCounter = matchCounter + 1
	match = { id = matchCounter, arena = arena, players = {}, order = {}, startedAt = now() }
	local sameCar = Config.SameCarForAll and math.random(1, #Config.Vehicles) or nil
	local maxHp = Config.MaxHealth or 100
	for i = 1, count do
		local id = entrants[i]
		match.players[id] = {
			modelId = chosenModel(id),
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
			vehicle = sameCar or math.random(1, #Config.Vehicles), modelId = match.players[id].modelId,
		})
	end
	return true
end

local function returnToLobby()
	cleanupParticipants()
	-- Returning racers go back to free roam, not straight into another match.
	for _, id in ipairs(match.order) do
		if participant(id) then padSample[id],optedOut[id] = nil,nil end
	end
	match, countdownArenaId = nil,nil
	setPhase('waiting')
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
		Wait(250)
		local changed = pollPads()
		if changed then broadcast(true) end
		local expired = phaseEndsAt > 0 and now() >= phaseEndsAt
		if phase == 'waiting' then
			local a = chooseArena(Config.MinPlayers)
			if a then countdownArenaId=a.id; setPhase('lobby', Config.LobbyCountdown) end
		elseif phase == 'lobby' then
			local arena = eligible(countdownArenaId,Config.MinPlayers)
			if not arena then
				countdownArenaId=nil
				setPhase('waiting')
			elseif queueCount(countdownArenaId) >= raceCapacity(arena) and secondsLeft() > Config.FullLobbyCountdown then
				setPhase('lobby', Config.FullLobbyCountdown)
			elseif expired then
				local ok, why = startMatch(false)
				if not ok then log('could not start: %s', why); countdownArenaId=nil; setPhase('waiting') end
			elseif now()-lastBroadcastAt >= 1000 then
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
			if expired then finishMatch(nil, true) elseif now()-lastBroadcastAt >= 1000 then broadcast(true) end
		elseif phase == 'ended' then
			if expired then returnToLobby() end
		end
	end
end)

-- ---- Eventos de los clientes --------------------------------------------------------------------------------------
RegisterNetEvent('derby:hello', function()
	local src = connected(source)
	if not src then return end
	if not allowInterval(helloAt, src, 2000) then return end
	TriggerClientEvent('derby:state', src, snapshot())
	TriggerClientEvent('derby:profile', src, {modelId=chosenModel(src)})
	if participant(src) then powerState(src,participant(src)) end
end)

local function selectGarageModel(src, slug)
	if not src or not allowInterval(selectAt,src,300) then return end
	local x,y,z=inFootPose(src)
	local valid = not participant(src) and modelById(slug) and Config.Garage
		and padDistance(garageZone(),x,y,z,0)
	if valid then
		local before=chosenModel(src)
		profile[src]=slug
		local key=profileKey(src)
		if key and before ~= slug then SetResourceKvp(key,slug) end
	end
	local accepted=not not valid
	TriggerClientEvent('derby:profile',src,{modelId=chosenModel(src),accepted=accepted})
	return accepted
end

RegisterNetEvent('derby:garageSelect', function(slug)
	selectGarageModel(connected(source), slug)
end)

RegisterNetEvent('derby:power', function(matchId)
	local src=connected(source)
	local p=src and runningPlayer(src,matchId)
	local cfg=Config.Power
	if not p or not cfg or cfg.Enabled ~= true or not acceptsDamage() or not vehicleReadsAvailable() then return end
	local t=now()
	if (p.cooldownUntil or 0)>t or (p.armedUntil or 0)>t then return end
	if not p.vehicle then bindVehicle(src,p) end
	if not p.vehicle or occupiedDriver(src)~=p.vehicle then return end
	local window=math.max(1, math.min(10000,finiteNumber(cfg.WindowMs) or 2500))
	p.armedUntil=t+window
	p.cooldownUntil=t+math.max(window,finiteNumber(cfg.CooldownMs) or 18000)
	powerState(src,p)
	broadcast(true)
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

local function applyRam(src, matchId, targetId, impactSpeed, mayRetry, chargeAtReport)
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
					applyRam(src, matchId, targetId, impactSpeed, false, chargeAtReport)
				end
			end)
		end
		return
	end

	attacker.lastHitSent[targetId] = t
	local raw = impactSpeed * (Config.RamDamageScale or 2.6)
	local dmg = math.floor(math.max(Config.RamMinDamage or 6, math.min(Config.RamMaxDamage or 45, raw)) + 0.5)

	local baseDamage=dmg
	if Config.Power and Config.Power.Enabled == true and chargeAtReport and attacker.armedUntil == chargeAtReport
		and chargeAtReport > t then
		attacker.armedUntil=nil
		dmg=dmg+math.floor(math.max(0,math.min(Config.MaxHealth or 100,finiteNumber(Config.Power.Bonus) or 40)))
		powerState(src,attacker)
	end

	victim.lastHitBy = src
	victim.lastHitAt = t
	victim.hp = math.max(0, victim.hp - dmg)

	local selfDmg = math.floor(baseDamage * (Config.RamSelfRatio or 0.20) + 0.5)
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
	applyRam(src, matchId, targetId, impactSpeed, true, attacker.armedUntil)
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
	if c.kind == 'garage' then
		local base=garageZone() or {}
		savedGarage={x=x,y=y,z=z,radius=c.radius or base.radius or 5,height=base.height or 3}
		SetResourceKvp('garage:zone',json.encode(savedGarage))
		broadcast(true)
		return chat(src,'zona del garaje guardada')
	end
	if c.kind == 'lobby' then
		SetResourceKvp('lobby', json.encode({ x = x, y = y, z = z, heading = heading }))
		TriggerClientEvent('derby:lobbyPoint', -1, { x = x, y = y, z = z, heading = heading })
		return chat(src, ('lobby guardado en %.1f, %.1f, %.1f'):format(x, y, z))
	end
	local base = findArena(c.arenaId) or {}
	local a = savedArenas[c.arenaId] or {}
	a.id = c.arenaId
	a.name = a.name or base.name or c.arenaId
	if c.kind == 'entry' then
		a.entry = {x=x,y=y,z=z,radius=c.radius or (Config.Entry or {}).radius or 5,
			height=(Config.Entry or {}).height or 3}
		chat(src, ('zona de entrada %s guardada'):format(a.id))
	elseif c.kind == 'arena' then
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
	broadcast(true)
end)

AddEventHandler('playerDropped', function()
	local src = positiveInteger(source)
	if not src then return end
	if src == trialPlayer then trialPlayer,trialUntil,trialNext=nil,nil,nil end
	local p = participant(src)
	local wasQueued = dequeue(src)
	optedOut[src], captures[src], padSample[src], profile[src], selectAt[src], garageListAt[src] = nil,nil,nil,nil,nil,nil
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
	chat(src, '/dd entrar | /dd salir | /dd estado | /dd top | /dd autos | /dd auto <id>')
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
		if participant(src) then return chat(src, 'ya estás en la partida') end
		local arenaId=atPad(src)
		if not arenaId then return chat(src,'párate a pie en la entrada marcada de tu arena') end
		optedOut[src]=nil
		samplePad(src,now())
		chat(src, queue[src] and ('en cola: '..arenaId) or 'permanece un momento sobre la entrada')
		broadcast(false)

	elseif sub == 'salir' or sub == 'leave' then
		local present=atPad(src)
		if present then padSample[src]={id=present,since=now()} end
		optedOut[src] = present ~= nil
		local was = dequeue(src)
		local p = participant(src)
		if p and p.alive then eliminate(src, 'exited', nil, true) end
		chat(src, was and 'saliste de la cola; sal y vuelve a pisar la zona para regresar' or 'estás fuera de la cola')
		broadcast(true)
	elseif sub == 'estado' or sub == 'status' then
		if match then
			chat(src, ('%s en %s: %d vivos, %ds'):format(phase, match.arena.name, #aliveIds(), secondsLeft()))
		else
			chat(src, ('%s: %d en cola (mínimo %d)%s'):format(phase, queueCount(), Config.MinPlayers,
				phase == 'lobby' and (', empieza en ' .. secondsLeft() .. 's') or ''))
		end
	elseif sub == 'autos' then
		if not allowInterval(garageListAt,src,1000) then return end
		local ids = {}
		for _, model in ipairs(garageModels()) do
			if modelById(model.id) then ids[#ids+1]=model.id end
		end
		if #ids == 0 then return chat(src,'no hay autos disponibles') end
		chat(src, ('Autos: %s. Seleccionado: %s. En el garaje, a pie: /dd auto <id>')
			:format(table.concat(ids, ', '), chosenModel(src) or 'ninguno'))
	elseif sub == 'auto' then
		local accepted=selectGarageModel(src, (#args == 2) and args[2] or nil)
		if accepted == true then
			chat(src, 'Auto para la próxima ronda: '..chosenModel(src))
		elseif accepted == false then
			chat(src, 'No se cambió el auto. Usa /dd auto <id> en el garaje, a pie y fuera de la partida. Opciones: /dd autos')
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
		-- Admins can shorten the timer, but must also stand on the correct entry to participate.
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
	elseif sub == 'setgarage' then
		if not needPlayer(src) then return end
		local radius=finiteNumber(args[2])
		if args[2] and (not radius or radius < 0.5 or radius > 30) then return adminReply(src,'radio del garaje inválido') end
		captures[src]={kind='garage',radius=radius,expiresAt=now()+10000}
		TriggerClientEvent('derby:capture',src)
	elseif sub == 'setentry' then
		if not needPlayer(src) then return end
		local id=args[2]
		if not id or not findArena(id) then return adminReply(src,'uso: /ddadmin setentry <arena> [radio]') end
		local radius=finiteNumber(args[3])
		if args[3] and (not radius or radius < 0.5 or radius > 30) then return adminReply(src,'radio de entrada inválido') end
		captures[src]={kind='entry',arenaId=id,radius=radius,expiresAt=now()+10000}
		TriggerClientEvent('derby:capture',src)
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
		adminReply(src, '/ddadmin start | stop | skip | arenas | arena <id> | setarena <id> [radio] [nombre] | addspawn <id> | clearspawns <id> | reset <id> | setlobby | setentry <id> [radio] | setgarage [radio]')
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
