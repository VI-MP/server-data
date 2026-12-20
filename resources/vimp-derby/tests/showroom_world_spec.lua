local job, calls, live, noCollision, serial = nil, {}, {}, false, 0
local lease, t = nil, 0
function GetGameTimer() return t end
function RegisterNetEvent(name, fn) assert(name=='derby:showroomTrial'); lease=fn end
Config = { Garage = { Showroom = {} } }
function CreateThread(fn) job = coroutine.create(fn); assert(coroutine.resume(job)) end
function CreateVehicle(model, x, y, z, heading)
    assert(x == 10 and y == 20 and z == 30 and heading == 0)
    calls[#calls+1] = model
    coroutine.yield()
    serial = serial+1
    live[serial] = {model=model}
    return serial
end
function DoesEntityExist(e) return live[e] ~= nil end
function GetEntityModel(e) return assert(live[e]).model end
function DeleteEntity(e) assert(live[e]); live[e] = nil end
function FreezeEntityPosition(e,b) assert(b==true);live[e].frozen=true end
function SetEntityCollision(e,a,b,c) assert(a==false and b==false and c==false);live[e].noCollision=true end
function GetEntityCollisionDisabled(e) return live[e].noCollision and not noCollision end
function SetVehicleDoorsLockedForAllPlayers(e,b) assert(b==true);live[e].locked=true end
function SetVehicleUndriveable(e,b) assert(b==true);live[e].undriveable=true end
local path = arg[1] or '.'
dofile(path .. '/showroom_world_test.lua')
assert(DerbyWorldShowroomTest.new() == nil, 'must stay off by default')
Config.Garage.Showroom.AllowWorldSpawnForTest = true
local a=assert(DerbyWorldShowroomTest.new())
local p={x=10,y=20,z=30,heading=0}
assert(a.begin(100,p)==nil,'no lease, no spawn')
lease(true)
local first=assert(a.begin(100,p))
assert(a.poll(first)==nil and a.begin(101,p)==nil)
assert(a.cancel(first))
local second=assert(a.begin(102,p))
assert(coroutine.resume(job))
assert(not live[1] and a.poll(first)==false and a.poll(second)==nil)
assert(coroutine.resume(job))
local car = a.poll(second)
assert(car==2 and a.exists(car))
assert(live[car].frozen and live[car].noCollision and live[car].locked and live[car].undriveable)
assert(a.destroy(car) and not a.exists(car) and next(live)==nil)
assert(not a.destroy(999))
noCollision=true
local third=assert(a.begin(103,p))
assert(coroutine.resume(job))
assert(a.poll(third)==false and next(live)==nil)
assert(#calls==3)
noCollision=false
lease(true)
local fourth=assert(a.begin(104,p))
t=2501
assert(coroutine.resume(job))
assert(a.poll(fourth)==false and next(live)==nil)
assert(a.begin(200,p)==nil,'expired lease cannot spawn')
lease(true)
assert(a.begin(200,p))
lease(false)
assert(coroutine.resume(job))
assert(next(live)==nil,'revocation leaked late car')
print('PASS test world stand: serialized spawn, late cancellation, frozen/locked car, cleanup, unsafe setup rejected')
