local path = assert(arg[1], 'usage: lua tests/arcade_client_spec.lua client.lua')
local here = arg[0]:match('^(.*[/\\])') or ''
local harness = dofile(here .. 'client_harness.lua')
local function runCase(...) return harness(path, ...) end

local function callback(t, name, input)
	local reply
	t.events[name](input or {}, function(data) reply=data end)
	assert(type(reply)=='table', 'NUI callback has to reply')
	return reply
end
local function latest(t, kind)
	for i=#t.hud,1,-1 do if t.hud[i].type==kind then return t.hud[i] end end
end
do
	local t=runCase(false,true,true,true)
	t.events.ddgarage() -- no UI handshake yet
	assert(not t.focused(), 'invisible NUI held focus')
	callback(t,'ready')
	t.events.ddgarage() -- inside configured zone
	local g=latest(t,'garage')
	assert(g.open and #g.models==2 and g.models[1].model==nil and t.focused())
	assert(not callback(t,'garageSelect',{id='arbitrary-model'}).ok)
	assert(callback(t,'garageSelect',{id='second'}).ok)
	assert(t.count('derby:garageSelect','second')==1)
	assert(not callback(t,'garageSelect',{id='buggy'}).ok)
	g=latest(t,'garage');assert(g.selected==nil and g.pending=='second')
	t.events['derby:profile']({modelId='second'})
	g=latest(t,'garage');assert(g.open and g.pending==nil and g.selected=='second')
	assert(callback(t,'ready').ok==nil and latest(t,'garage').selected=='second')
	assert(callback(t,'garageClose').ok and not t.focused())
	t.entities[1].z=15 -- floor above: callback cannot choose even if open is emulated
	t.events.ddgarage_use();assert(not t.focused())
	assert(not callback(t,'garageSelect',{id='buggy'}).ok)
	t.entities[1].z=4
	t.events.ddgarage_use(); assert(t.focused())
	t.entities[1].x=100
	t.advance(250)
	assert(not latest(t,'garage').open and not t.focused())
	t.entities[1].x=0
	t.events['derby:state']({queue={},garage={x=100,y=0,z=4,radius=3,height=1}})
	t.events.ddgarage_use(); assert(not t.focused(), 'stale config must not override calibrated garage')
	t.entities[1].x=100
	t.events.ddgarage_use();assert(t.focused())
	t.events['derby:prepare']({matchId=3,arena={x=0,y=0,z=4,name='Test'},slot={x=0,y=0,z=4},modelId='second',vehicle=1})
	assert(not t.focused(),'arena preparation retained focus')
	t.advance(1800)
	assert(t.models[1]==0x12 and t.count('derby:ready',3)==1, 'server-selected model not used')
	assert(not callback(t,'powerActivate').ok,'could arm in staging')
	t.events['derby:go'](3)
	assert(latest(t,'power').enabled)
	t.seat(0)
	assert(not callback(t,'powerActivate').ok, 'power requested on foot')
	t.seat(100)
	assert(callback(t,'powerActivate').ok)
	assert(not callback(t,'powerActivate').ok and t.count('derby:power',3)==1)
	assert(latest(t,'power').armedMs==0,'request must not arm locally')
	t.events['derby:powerState']({matchId=2,armedMs=5000,cooldownMs=20000})
	assert(latest(t,'power').armedMs==0,'wrong match updated power state')
	t.events['derby:powerState']({matchId=3,armedMs=2500,cooldownMs=18000})
	t.advance(700)
	callback(t,'ready')
	assert(latest(t,'power').armedMs==1800 and latest(t,'power').cooldownMs==17300)
	assert(not callback(t,'powerActivate').ok)
	t.events['derby:eliminated'](3,'fall',2,'fell')
	assert(not latest(t,'power').enabled and not callback(t,'powerActivate').ok)
end
do
	local t=runCase(false,true,true,true)
	callback(t,'ready')
	t.events['derby:state']({queue={}})
	t.entities[1].damageable = true
	t.events['derby:toLobby']()
	t.advance(2000)
	assert(t.entities[1].x==0 and t.entities[1].damageable, 'visitor was moved or protected')
	t.seat(41)
	t.events.ddgarage_use()
	assert(not t.focused(), 'parked vehicle should not open garage')
	t.seat(0)
	t.events.ddgarage_use()
	assert(t.focused())
	t.events.onClientResourceStop('derby')
	assert(not t.focused(), 'resource stop retained mouse or keyboard')
end
do
	local t=runCase(false,true,true,true)
	t.broken[0x12]=true
	t.events['derby:prepare']({matchId=1,arena={x=0,y=0,z=4,name='Test'},slot={x=0,y=0,z=4},modelId='second'})
	t.advance(1800)
	assert(t.models[1]==0x12 and t.models[2]==0x11 and t.count('derby:ready',1)==1,'lost known fallback')
	assert(latest(t,'toast').text:match('respaldo'),'fallback not explained')
end
print('PASS arcade bridge: physical zone, private preference, scoped focus, assigned spawn, confirmed charge, reload clocks and stale events')
