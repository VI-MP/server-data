-- Usage: lua tests/showroom_bridge_spec.lua client.lua tests/client_harness.lua
-- Test actual game-side NUI handlers plus the existing client lifecycle fixture.
local path, harnessPath = assert(arg[1]), assert(arg[2])
local function instantiate(withBackend)
    local found={starts={},rotations={},clears=0,nextStatus='ready'}
    local function spyLoad(pathArg, mode, env)
        env.Config.Garage.Showroom={Anchor={x=8,y=4,z=2,heading=20}}
        if withBackend then
            env.GarageShowroom={
                open=function(model,anchor) found.starts[#found.starts+1]={model,anchor};return true end,
                close=function() found.clears=found.clears+1 end,
                rotate=function(direction) found.rotations[#found.rotations+1]=direction;return true end,
                step=function() return found.nextStatus end,
            }
        end
        return loadfile(pathArg,mode,env)
    end
    local fixtureEnv=setmetatable({loadfile=spyLoad},{__index=_G})
    local h=assert(loadfile(harnessPath,'t',fixtureEnv))()
    local t=h(path,false,true,true,true)
    t.events.ddgarage()
    assert(not t.focused(),'invisible NUI held focus')
    t.events.ready({},function() end)
    return t,found
end
local function latest(t)
    for i=#t.hud,1,-1 do if t.hud[i].type=='garage' then return t.hud[i] end end
    error('missing garage UI message')
end
local function action(t,name,data)
    local reply
    assert(t.events[name], 'missing callback '..name)(data or {},function(v) reply=v end)
    assert(type(reply)=='table','callback did not reply '..name)
    return reply.ok
end

do
    local t,m=instantiate(true)
    t.events['derby:profile']({modelId='buggy',accepted=true})
    t.events.ddgarage()
    assert(t.focused() and latest(t).preview=='buggy')
    assert(#m.starts==1 and m.starts[1][1]==0x11 and m.starts[1][2].heading==20)
    assert(not action(t,'garageRotate',{direction=1}), 'must wait for renderer')
    assert(action(t,'garagePreview',{id='second',request=2}))
    assert(not action(t,'garagePreview',{id='buggy',request=1}), 'stale request accepted')
    assert(not action(t,'garagePreview',{id='invalid',request=3}), 'model not allowlisted')
    assert(#m.starts==2 and m.starts[2][1]==0x12)
    assert(latest(t).selected=='buggy' and latest(t).preview=='second' and latest(t).pending==nil)
    assert(t.count('derby:garageSelect','second')==0,'browsing equipped a car')
    t.advance(300)
    assert(latest(t).previewStatus=='ready' and action(t,'garageRotate',{direction=-1}))
    assert(not action(t,'garageRotate',{direction=3}) and #m.rotations==1)
    assert(action(t,'garageSelect',{id='second'}))
    assert(t.count('derby:garageSelect','second')==1 and latest(t).pending=='second')
    assert(latest(t).selected=='buggy','selection changed before confirmation')
    t.events['derby:profile']({modelId='buggy',accepted=false})
    assert(latest(t).selected=='buggy' and latest(t).pending==nil)
    assert(action(t,'garageSelect',{id='second'}))
    t.events['derby:profile']({modelId='second',accepted=true})
    assert(latest(t).selected=='second' and latest(t).pending==nil)
    assert(action(t,'garageClose') and not t.focused() and not latest(t).open)
    assert(m.clears==1)
    assert(not action(t,'garagePreview',{id='buggy',request=99}) and #m.starts==2)
    assert(#t.models==0,'playable vehicle API was used to preview')
    t.events.ddgarage()
    t.events.onClientResourceStop('another-resource')
    assert(t.focused(),'foreign resource stop released focus')
    t.events.onClientResourceStop('derby')
    assert(not t.focused() and m.clears==2)
end

do
    local t,m=instantiate(true)
    t.events.ddgarage()
    t.entities[1].x=100
    t.advance(300)
    assert(not t.focused() and m.clears==1)
end

do
    local t=instantiate(false)
    t.events.ddgarage()
    assert(latest(t).previewStatus=='unavailable','unsupported preview not indicated')
    assert(not action(t,'garageRotate',{direction=-1}))
    assert(action(t,'garageSelect',{id='second'}) and t.count('derby:garageSelect','second')==1,
        'legacy garage blocked when showroom is not available')
    assert(action(t,'garageClose') and not t.focused())
end

print('PASS showroom game-side bridge: preview/equip split, stale requests, cleanup, legacy fallback')

