-- Mock VI:MP's registered Lua calls; no GPU/minimap/terrain is simulated.
local dir=arg[1] or '.'
dofile(dir..'/config.lua')
local net,evt,threads,ctx,removed,messages={},{},{},{},{},{}
local now=0
local actor={x=Config.Lobby.x,y=Config.Lobby.y,z=Config.Lobby.z}
function RegisterNetEvent(name,fn) net[name]=fn end
function AddEventHandler(name,fn) evt[name]=fn end
function GetCurrentResourceName() return 'vimp-derby' end
function CreateThread(fn) threads[#threads+1]=coroutine.create(fn) end
function Wait(ms) coroutine.yield(ms) end
function GetGameTimer() return now end
function PlayerPedId() return 12 end
function GetEntityCoords() return actor end
function GetVehiclePedIsIn() return 0 end
function SendNUIMessage(p) messages[#messages+1]=p end
Citizen={PointerValueFloat=function() return {} end,PointerValueIntInitialized=function(h) return {h=h} end}
function BlipAddForCoords(style,x,y,z) assert(style==0x811F9939 and type(z)=='number'); ctx[#ctx+1]={x=x,y=y,area=false};return #ctx end
function BlipAddForRadius(style,x,y,z,r,ground) assert(r>0 and ground==false);ctx[#ctx+1]={x=x,y=y,r=r,area=true};return #ctx end
function RemoveBlip(p) assert(not removed[p.h]);removed[p.h]=true end
function GetScreenCoordFromWorldCoord(x,y,z,p1,p2) assert(p1 and p2);return true, .5+(x-actor.x)*.003, .4+(y-actor.y)*.003 end
dofile(dir..'/zones_client.lua')
local function tick(ms) now=now+(ms or 200);local ok,n=coroutine.resume(threads[1]);assert(ok,n);return n end
local function rows() return messages[#messages].zones end
local function find(kind) for _,r in ipairs(rows()) do if r.kind==kind then return r end end end
assert(tick()==125 and #ctx==4)
assert(find('lobby').inside and not find('garage').inside and not find('arena').inside)
local e=Config.Arenas[1].entry
actor={x=e.x,y=e.y,z=e.z}
tick(); assert(find('arena').inside and #find('arena').ring==12)
local count=#ctx
local garage={x=Config.Garage.Zone.x+1,y=Config.Garage.Zone.y,z=Config.Garage.Zone.z,radius=4,height=2}
local updated={arenas={{id='sahara',name='Sahara',queued=2,entry={x=e.x+14,y=e.y,z=e.z,radius=5,height=3}}},garage=garage}
net['derby:state'](updated);tick();assert(#ctx==count+3 and removed[2] and removed[3] and removed[4])
net['derby:state'](updated);tick();assert(#ctx==count+3)
assert(not find('arena').inside and find('arena').queued==2)
GetScreenCoordFromWorldCoord=nil;tick()
assert(find('arena').label=='Sahara' and find('arena').sx==nil and find('arena').ring==nil)
actor.z=Config.Arenas[1].z; assert(tick()==750 and #rows()==0)
local n=#messages;tick();assert(#messages==n)
net['derby:state']({arenas={}}); tick()
evt.onClientResourceStop('another');assert(not removed[1])
evt.onClientResourceStop('vimp-derby');for i=1,#ctx do assert(removed[i],i) end
print('Derby marker lifecycle, projection fallback, recalibration, no duplicate handles, vertical filtering passed')
