local path = assert(arg[1], 'usage: lua tests/client_spec.lua client.lua')
local here = arg[0]:match('^(.*[/\\])') or ''
local harness = dofile(here .. 'client_harness.lua')
local function runCase(...) return harness(path, ...) end

do
	local shown, closed = 0, 0
	DerbyShowroomCamera = {
		open = function(veh, grid)
			if veh == 100 and grid then shown = shown + 1 end
			return true
		end,
		close = function() closed = closed + 1 end,
	}
	for _, exit in ipairs({'countdown', 'cleanup', 'go', 'eliminated'}) do
		local t = runCase(false, true, true)
		t.prepare(1, 60)
		t.advance(3500)
		assert(t.count('derby:ready', 1) == 1)
		assert(shown == closed + 1)
		t.events['derby:countdown'](2, 1)
		t.events['derby:countdown'](1, 3)
		t.advance(950)
		assert(shown == closed + 1)
		if exit ~= 'countdown' then
			t.events['derby:' .. exit](1)
			assert(closed == shown)
		end
		t.advance(100)
		assert(closed == shown)
	end
	DerbyShowroomCamera = nil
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

print('Derby client lifecycle and grid camera exit cases passed')
