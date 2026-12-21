-- Mock VI:MP's registered Lua calls; no GPU/minimap/terrain is simulated.
local dir=arg[1] or '.'
dofile(dir..'/config.lua')
local net,evt,threads,ctx,removed,messages={},{},{},{},{},{}
local now,projections=0,0
local viewport={yaw=0,fov=70,aspect=16/9,offset=0}
local cmd,chat={},{}
local rejectRing=false
local actor={x=Config.Lobby.x,y=Config.Lobby.y,z=Config.Lobby.z}
function RegisterNetEvent(name,fn) net[name]=fn end
function AddEventHandler(name,fn) evt[name]=fn end
function GetCurrentResourceName() return 'vimp-derby' end
function CreateThread(fn) threads[#threads+1]=coroutine.create(fn) end
function Wait(ms) coroutine.yield(ms) end
function RegisterCommand(name,fn,restricted) assert(restricted==false);cmd[name]=fn end
function TriggerEvent(name,p) assert(name=='chat:addMessage');chat[#chat+1]=p end
function TriggerServerEvent() error('marker commands must never send server events') end
function GetGameTimer() return now end
function PlayerPedId() return 12 end
function GetEntityCoords() return actor end
function GetVehiclePedIsIn() return 0 end
function GetFinalRenderedCamCoord() return {x=actor.x+viewport.offset,y=actor.y,z=actor.z} end
function GetFinalRenderedCamRot(order) assert(order==2);return {x=0,y=0,z=viewport.yaw} end
function GetFinalRenderedCamFov() return viewport.fov end
function GetAspectRatio() return viewport.aspect end
function SendNUIMessage(p) messages[#messages+1]=p end
Citizen={PointerValueFloat=function() return {} end,PointerValueIntInitialized=function(h) return {h=h} end}
local tab, captions, parents, names = nil, {}, {}, {}
function CreateMapCategory(id,label) tab=id; return true end
function CreateMapGroup(parent,id,label) return parent==tab and id=='arenas' end
function SetBlipMapGroup(h,id) parents[h]=id;return true end
function SetBlipCustomName(h,name) names[h]=name;return true end
function SetBlipDescription(h,description) captions[h]=description;return true end
function RemoveMapCategory(id) if id==tab then tab=nil end end
function BlipAddForCoords(style,x,y,z) assert(style==0x811F9939 and type(z)=='number'); ctx[#ctx+1]={x=x,y=y,area=false};return #ctx end
function BlipAddForRadius(style,x,y,z,r,ground) assert(r>0 and ground==false);ctx[#ctx+1]={x=x,y=y,r=r,area=true};return #ctx end
function RemoveBlip(p) assert(not removed[p.h]);removed[p.h]=true end
function GetScreenCoordFromWorldCoord(x,y,z,p1,p2)
    assert(p1 and p2);projections=projections+1
    if rejectRing and math.abs(z-actor.z-0.06)<0.01 then return false, 0, 0 end
    return true, .5+(x-actor.x)*.003+viewport.yaw*.004-viewport.offset*.003, .4+(y-actor.y)*.003
end
dofile(dir..'/zones_client.lua')
local function tick(ms) now=now+(ms or 200);local ok,n=coroutine.resume(threads[1]);assert(ok,n);return n end
local function rows() return messages[#messages].zones end
local function find(kind) for _,r in ipairs(rows()) do if r.kind==kind then return r end end end
assert(tick()==125 and #ctx==4 and projections==15)
assert(tab=='derby' and names[2]=='Garaje' and parents[2]=='derby' and parents[3]=='arenas')
assert(captions[2]:find('/ddgarage') and not parents[4])
assert(find('lobby').inside and not find('garage').inside and not find('arena').inside)
local e=Config.Arenas[1].entry
actor={x=e.x,y=e.y,z=e.z}
tick(); assert(find('arena').inside and #find('arena').ring==12)
local sent,calls=#messages,projections
-- Stable camera and actor require zero additional projection calls/payloads before safety refresh.
for _=1,10 do assert(tick(160)==125) end
assert(#messages==sent and projections==calls)
viewport.offset=.001;tick(160)
assert(#messages==sent and projections==calls) -- sub-pixel jitter is suppressed.
tick(240)
assert(#messages==sent and projections==calls+15) -- watchdog refresh, still no unchanged payload.
calls=projections
viewport.yaw=1;tick()
assert(#messages==sent+1 and projections==calls+15 and #find('arena').ring==12)
sent,calls=#messages,projections
viewport.fov=90;tick();assert(#messages==sent and projections==calls+15)
calls=projections
viewport.aspect=4/3;tick();assert(#messages==sent and projections==calls+15)
calls=projections
cmd.ddring(0,{'off'});assert(#messages==sent+1 and #chat==1)
assert(find('arena').inside and find('arena').sx and not find('arena').ring and #ctx==4)
tick(160);assert(projections==calls and #messages==sent+1)
viewport.yaw=2;tick(160);assert(projections==calls+3 and not find('arena').ring)
calls=projections
cmd.ddring(0,{'on'});tick(160)
assert(projections==calls+12 and #find('arena').ring==12 and #ctx==4)
sent,calls=#messages,projections
rejectRing=true;viewport.yaw=3;tick(160)
assert(projections==calls+4 and #messages==sent+1 and not find('arena').ring)
calls=projections;tick(160);assert(projections==calls) -- negative results are cached.
rejectRing=false;viewport.yaw=4;tick(160);assert(#find('arena').ring==12)
cmd.ddringrate(0,{'15'})
assert(tick(67)==67 and #find('arena').ring==12)
local unchangedCalls, unchangedMessages=projections,#messages
assert(tick(67)==67 and projections==unchangedCalls and #messages==unchangedMessages)
cmd.ddringrate(0,{'999'})
assert(tick(67)==67)
cmd.ddringrate(0,{'8'})
assert(tick(125)==125)

local rotate=GetFinalRenderedCamRot
GetFinalRenderedCamRot=function() return nil end;calls=projections;sent=#messages
tick(160);tick(160);assert(projections==calls+30 and #messages==sent)
GetFinalRenderedCamRot=rotate
local count=#ctx
local garage={x=Config.Garage.Zone.x+1,y=Config.Garage.Zone.y,z=Config.Garage.Zone.z,radius=4,height=2}
local updated={arenas={{id='sahara',name='Sahara',queued=2,entry={x=e.x+14,y=e.y,z=e.z,radius=5,height=3}}},garage=garage}
net['derby:state'](updated);tick();assert(#ctx==count+3 and removed[2] and removed[3] and removed[4])
net['derby:state'](updated);tick();assert(#ctx==count+3)
assert(not find('arena').inside and find('arena').queued==2)
local markers, made, attempts = {}, 0, 0
function CreateWorldMarker(kind,x,y,z,rx,ry,rz,sx,sy,sz,color,alpha)
    attempts=attempts+1
    if attempts==1 then return false,'not ready' end
    assert(kind==0x0C5B4035 and alpha==220)
    made=made+1
    markers[made]=color
    return made
end
function DeleteWorldMarker(h) assert(markers[h]); markers[h]=nil; return true end
tick(); tick()
assert(attempts==2 and made==1 and not find('arena').ring)
tick(5100); tick()
assert(attempts==3 and made==2 and not find('arena').ring)
cmd.ddring(0,{'off'}); assert(next(markers)==nil)
cmd.ddring(0,{'on'}); tick(); assert(made==4)
GetScreenCoordFromWorldCoord=nil;tick()
assert(find('arena').label=='Sahara' and find('arena').sx==nil and find('arena').ring==nil)
actor.z=Config.Arenas[1].z; assert(tick()==750 and #rows()==0)
assert(next(markers)==nil)
local n=#messages;tick();assert(#messages==n)
net['derby:state']({arenas={}}); tick()
local arena = {x=10,y=20,z=42,radius=68}
local playing = {phase='running',arena=arena}
net['derby:state'](playing)
local ring=#ctx
assert(ctx[ring].area and ctx[ring].r==68)
arena.radius=67.8
net['derby:state'](playing)
assert(removed[ring] and ctx[ring+1].r==67)
arena.radius=67.4
net['derby:state'](playing)
assert(#ctx==ring+1)
arena.polygon={{x=1,y=2}}
net['derby:state'](playing)
assert(removed[ring+1] and #ctx==ring+1)
arena.polygon=nil
net['derby:state'](playing)
evt.onClientResourceStop('another');assert(not removed[1])
evt.onClientResourceStop('vimp-derby');for i=1,#ctx do assert(removed[i],i) end
assert(tab==nil)
print('Derby marker lifecycle, camera/dedupe, capped ring projection, local toggle, recalibration and fallback passed')
