local thread, unload, now, owner, entity, exists, writes, calls, destroyed, latest
local function reset()
    now, owner, entity, exists, writes, calls, destroyed = 0, 'game', true, false, 0, 0, 0
end
function CreateThread(fn) thread = coroutine.create(fn) end
function Wait(n) return coroutine.yield(n) end
function AddEventHandler(evt, cb) assert(evt == 'onClientResourceStop'); unload = cb end
function GetCurrentResourceName() return 'vimp-derby' end
function GetHashKey(s) assert(s == 'DEFAULT_SCRIPTED_CAMERA'); return 0x019286a9 end
function vector3(x,y,z) return {x=x,y=y,z=z} end
function CreateCamera(hash, active) assert(hash == 0x019286a9 and active == false); exists = true; return 3 end
function DoesCamExist(cam) return cam == 3 and exists end
function DoesEntityExist(veh) return veh == 7 and entity end
function GetEntityCoords(veh, b) assert(veh == 7 and b == false); return vector3(1,2,3) end
function GetGameTimer() return now end
function IsCamRendering(cam) return cam == 3 and owner == 'showroom' end
function IsGameplayCamRendering() return owner == 'game' end
function PointCamAtCoord(cam,v) assert(cam == 3 and v.x == 1 and v.y == 2 and v.z > 3) end
function RenderScriptCams(on,ease,ms,last,other,m)
    assert(ease == false and ms == 0 and last == true and other == false and m == 0)
    calls = calls + 1
    if not on then owner = 'game' end
end
function SetCamActive(cam, on) assert(cam == 3 and type(on) == 'boolean') end
function SetCamCoord(cam, v, b)
    assert(cam == 3 and b == false)
    assert(math.abs((v.x - 1)^2 + (v.y - 2)^2 - 6.2^2) < 0.001)
    writes = writes + 1
    latest = v
end
function SetCamFov(cam,fov) assert(cam == 3 and (fov == 40 or fov == 50)) end
function DestroyCam(cam,b) assert(cam == 3 and b == false); exists = false; destroyed = destroyed + 1 end
local function tick(t)
    now = t
    local ok, res = coroutine.resume(thread)
    assert(ok, res)
    return res
end
reset()
dofile('showroom_camera.lua')
local cam = DerbyShowroomCamera
assert(not cam.open(0/0))
owner = 'other'
assert(not cam.open(7) and calls == 0)
owner = 'game'
assert(cam.open(7))
assert(cam.active() and not cam.rendered() and calls == 1 and writes == 1)
owner = 'showroom'
assert(latest.z > 4 and latest.z < 5)
assert(tick(17) == 50 and cam.rendered() and writes == 1)
assert(tick(34) == 50 and writes == 1 and calls == 1)
local initial = latest
assert(not cam.nudge(2) and cam.nudge(1))
assert(tick(45) == 0 and latest.x > initial.x and calls == 1)
owner = 'other'
assert(tick(50) == 125 and not cam.active() and not cam.rendered() and calls == 1 and destroyed == 1 and owner == 'other')
cam.close()
assert(destroyed == 1)
reset()
assert(cam.open(7))
assert(tick(899) == 50 and cam.active())
assert(tick(900) == 125 and not cam.active() and destroyed == 1 and calls == 2)
reset()
assert(cam.open(7))
owner = 'showroom'
assert(tick(20) == 50)
entity = false
assert(tick(41) == 125 and not cam.active() and calls == 2 and destroyed == 1)
reset()
assert(cam.open(7))
owner = 'showroom'
unload('another-resource')
assert(cam.active())
unload('vimp-derby')
assert(not cam.active() and destroyed == 1)
reset()
assert(cam.open(7, true))
owner = 'showroom'
assert(tick(400) == 0 and not cam.nudge(1) and writes == 2)
assert(tick(3200) == 125 and owner == 'game' and destroyed == 1)
reset()
assert(cam.stage({x=1,y=2,z=3}))
owner = 'showroom'
tick(40)
assert(cam.open(7) and cam.stage({x=1,y=2,z=3}) and cam.open(7))
assert(calls == 1 and writes == 4 and cam.rendered())
cam.close()
assert(owner == 'game' and destroyed == 1)
reset()
dofile('config.lua')
local focus, fov
function SetFocusPosAndVel(pos,vel) focus=pos end
function ClearFocus() focus=nil end
function SetCamFov(cam,value) fov=value end
function SetCamCoord(cam,pos) latest=pos end
function PointCamAtCoord(cam,pos) assert(pos.x==-513 and pos.y==563.1) end
assert(cam.stage(Config.Garage.Showroom.Anchor))
assert(focus.x==-513 and focus.z==184.1 and fov==19)
assert(math.abs(latest.x+499.1)<0.001 and math.abs(latest.y-563.8)<0.001 and latest.z==186.3)
owner='showroom'
tick(30)
assert(cam.nudge(-1))
tick(90)
assert(latest.y<563.8 and latest.z==186.3)
cam.close()
assert(not focus and owner=='game')
print('showroom camera: native ABI mocks, startup timeout, orbit and grid shot, ownership, deletion and stop passed')
