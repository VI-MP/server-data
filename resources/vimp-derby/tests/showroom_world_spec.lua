local job, calls, live, serial = nil, {}, {}, 0
local groundOK, collisionOK = true, true
function CreateThread(fn) job = coroutine.create(fn); assert(coroutine.resume(job)) end
function Wait() coroutine.yield() end
function RequestCollisionAtCoord(x,y,z) assert(x==10 and y==20 and z==30) end
function GetGroundZFor_3dCoord(x,y,z) assert(z==33); return groundOK,29 end
function CreateVehicle(model,x,y,z,heading)
    assert(x==10 and y==20 and z==29.6 and heading==0)
    calls[#calls+1] = model
    Wait()
    serial = serial+1
    live[serial] = {model=model}
    return serial
end
function DoesEntityExist(e) return live[e] ~= nil end
function GetEntityModel(e) return assert(live[e]).model end
function GetEntityCoords(e) assert(live[e]); return {z=29.45} end
function DeleteEntity(e) assert(live[e]); live[e] = nil end
function FreezeEntityPosition(e,b) assert(b); live[e].frozen=true end
function SetEntityCollision(e,a,b,c) assert(not a and not b and not c); live[e].disabled=true end
function GetEntityCollisionDisabled(e) return live[e].disabled and collisionOK end
function SetVehicleDoorsLockedForAllPlayers(e,b) assert(b);live[e].locked=true end
function SetVehicleUndriveable(e,b) assert(b);live[e].undriveable=true end
function SetEntityInvincible(e,b) assert(b);live[e].invincible=true end
local function finish()
    for i=1,50 do
        if coroutine.status(job)=='dead' then return end
        assert(coroutine.resume(job))
    end
    error('showroom worker stuck')
end
dofile((arg[1] or '.')..'/showroom_world.lua')
local a=DerbyWorldShowroom.new()
local p={x=10,y=20,z=30,heading=0}
local first=assert(a.begin(100,p))
assert(a.poll(first)==nil and a.begin(101,p)==nil)
assert(a.cancel(first))
local second=assert(a.begin(102,p))
assert(coroutine.resume(job))
assert(not live[1] and a.poll(first)==false and a.poll(second)==nil)
finish()
local car=a.poll(second)
assert(car==2 and a.exists(car))
assert(live[car].frozen and live[car].disabled and live[car].locked and live[car].undriveable)
assert(a.destroy(car) and next(live)==nil)
local third=assert(a.begin(103,p))
assert(coroutine.resume(job) and live[3])
assert(a.cancel(third) and not live[3])
finish()
collisionOK=false
local fourth=a.begin(104,p)
finish()
assert(a.poll(fourth)==false and next(live)==nil)
groundOK=false
local fifth=a.begin(105,p)
finish()
assert(a.poll(fifth)==false and #calls==4)
groundOK,collisionOK=true,true
local last=a.begin(106,p)
finish()
local h=a.poll(last)
live[h].model=999
assert(not a.exists(h))
a.destroy(h)
assert(live[h].model==999)
print('PASS real showroom: ground, streaming cancellation, settling, cleanup, handle reuse')
