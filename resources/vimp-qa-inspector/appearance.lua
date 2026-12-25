-- VI:MP QA appearance adapters. All entity effects are local and confined to
-- entities created by this module (or the inspector-owned fixture passed in ctx).
-- Reference: project's CLIENT-API.md, native name/signature table; no invented model hashes.
QAAppearance = {}
QAAppearanceAdapters = {}
local A=QAAppearance
local PED={kind='ped', model='0x09F52475B7518AE5', key=0x09F52475B7518AE5}
local PROP={kind='prop', model='prop_bench_01a'} -- documented SDK example; resolved/validated at runtime.
local PROP_SMALL={kind='prop',model='prop_barrier_windsock_01a'} -- owned mapdemo default; strict runtime dimensions below.
local routes={
 ['QA.MODEL.PED.LOAD']={'load',PED},
 ['QA.MODEL.PROP.LOAD']={'load',PROP},
 ['QA.MODEL.INVALID']={'wrong-type',PED},
 ['QA.MODEL.COLD']={'cold',PED},
 ['QA.MODEL.WARM']={'warm',PED},
 ['QA.PED.LOCAL.SPAWN']={'spawn',PED},
 ['QA.PED.LOCAL.DELETE']={'delete',PED},
 ['QA.PROP.LOCAL.SPAWN']={'spawn',PROP},
 ['QA.CLIENT.MAP.PLACEMENT']={'map-placement',PROP},
 ['QA.CLIENT.COLLISION.DYNAMIC']={'dynamic-drop',PROP},
 ['QA.PERF.PED.BATCH']={'batch',PED},
 ['QA.PERF.PROP.BATCH']={'batch',PROP},
 ['QA.CLIENT.MODEL64']={'model64',PED},
 ['QA.EXT.VISE.PROP.INSPECTOR']={'inspect-prop',PROP},
 ['QA.EXT.ENTITY.PRESENTATION.ISOLATION']={'presentation',PROP},
 ['QA.EXT.TRAINER.SCENE.ROUNDTRIP']={'scene-roundtrip',PROP},
 ['QA.EXT.TRAINER.SCENE.INVALID']={'scene-invalid',PROP},
 ['QA.EXT.TRAINER.SCENE.REPLAY']={'scene-replay',PROP},
 ['QA.EXT.VISE.PROP.SET']={'scene-set',PROP},
 ['QA.EXTRA.PROP.COMPOUND']={'prop-compound',PROP_SMALL},
 ['QA.EXTRA.PROP.DYNAMIC']={'prop-dynamic',PROP_SMALL},
 ['QA.EXTRA.PROP.LIFECYCLE']={'prop-lifecycle',PROP_SMALL},
}
local epoch, active=0,nil
local function elapsed(a,b) return (a-b)&0xffffffff end
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<1000000 end
local function keyValid(x) return math.type(x)=='integer' and x~=0 end
local function names(...)
 local out={} for _,v in ipairs({...}) do
   if type(v)=='table' then for _,n in ipairs(v) do out[#out+1]=n end
   else out[#out+1]=v end
 end return out
end
local function check(required)
 for _,n in ipairs(required) do if type(_ENV[n])~='function' then return false,'Missing capability: '..n end end
 return true
end
local function current(s)
 local ok,result=pcall(s.ctx.current)
 return active==s and s.epoch==epoch and ok and result==true
end
local function addmetrics(s,label,v,unit)
 if #s.metrics<8 then s.metrics[#s.metrics+1]={label=label,value=v,unit=unit or ''} end
end
local function report(s,stage,status,message)
 if current(s) then
   local m={} for i,v in ipairs(s.metrics) do m[i]={label=v.label,value=v.value,unit=v.unit} end
   pcall(s.ctx.report,stage,status,message,m)
 end
end
local function own(e)
 if not e or not keyValid(e.key) or math.type(e.handle)~='integer' or e.handle<=0 or e.handle>2147483647 then return false end
 local ok,res=pcall(function()
   if not DoesEntityExist(e.handle) or NetworkGetEntityIsNetworked(e.handle)~=false or GetEntityModel(e.handle)~=e.key then return false end
   if e.kind=='ped' then return IsEntityAPed(e.handle)==true and IsPedAPlayer(e.handle)==false and e.handle~=PlayerPedId() end
   return IsEntityAnObject(e.handle)==true
 end)
 return ok and res==true
end
local function release(e)
 if not e then return true end
 if not own(e) then return false end
 local fn=e.kind=='ped' and DeletePed or DeleteObject
 local ok=pcall(fn,e.handle); if not ok then return false end
 local checked,exists=pcall(DoesEntityExist,e.handle)
 return checked and exists==false
end
local function releaseClaim(s)
 local claim=s.claim
 if not claim then return true end
 s.claim=nil
 return pcall(SetModelAsNoLongerNeeded,claim.key)
end
local function untrack(s,e)
 if e and s.tracked==e then
   s.tracked=nil
   if type(s.ctx.untrack)=='function' then pcall(s.ctx.untrack,e.handle,e.kind) end
 end
end
local function cleanup(s)
 local ok=releaseClaim(s)
 for i=#s.entities,1,-1 do
   local e=s.entities[i]
   untrack(s,e)
   if not release(e) then ok=false end
   s.entities[i]=nil
 end
 return ok
end
function A.cancel()
 local s=active;active=nil;epoch=epoch+1
 if s then cleanup(s) end
end
function A.supports(id) return routes[id]~=nil end
function A.isOwned(handle,kind)
 if not active or not current(active) then return false end
 for _,e in ipairs(active.entities) do
   if e.handle==handle and (kind==nil or e.kind==kind) then return own(e) end
 end
 return false
end
local function fail(s,reason)
 if not current(s) then return end
 local clean=cleanup(s)
 report(s,'BLOCKED','BLOCKED',reason..(clean and '' or ' Cleanup not fully verified.'))
 if active==s then active=nil end
end
local function resolve(s,spec)
 local k=spec.key
 if not k then
   local ok,res=pcall(GetModelKey,spec.model)
   if not ok then return nil,'Model lookup failed.' end
   k=res
 end
 if not keyValid(k) or IsModelValid(k)~=true then return nil,'Documented model unavailable on this build.' end
 if (spec.kind=='ped' and IsModelAPed(k)~=true) or (spec.kind=='prop' and IsModelAnObject(k)~=true) then
   return nil,'Model type incompatible.'
 end
 return k
end
-- A documentation example is not evidence that the model exists in this build.
-- For explicitly enabled *private* QA only, find one actual nearby, harmless
-- static object by read-only inspection of the engine's local object pool.
-- The source entity is never moved, deleted, attached, or owned by this worker.
local function discoverProp(s,excluded,quiet,maxDimension)
 if s.ctx.mode~='local-visual' or s.ctx.allowAmbientPropDiscovery~=true then
   return nil,'Ambient model discovery not explicitly enabled for private QA.'
 end
 local needed={'GetCurrentServerEndpoint','GetGamePool','GetEntityCoords','PlayerPedId','DoesEntityExist',
   'IsEntityAnObject','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity','IsEntityAttached',
   'IsEntityAMissionEntity','IsEntityStatic','GetEntitySpeed','GetEntityModel','GetModelDimensions'}
 local ok,why=check(needed);if not ok then return nil,why end
 if type(Citizen)~='table' or type(Citizen.PointerValueVector)~='function' then return nil,'Model dimensions pointer API unavailable.' end
 local function loopback()
   local ep=GetCurrentServerEndpoint()
   return type(ep)=='string' and (ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$'))~=nil
 end
 if not loopback() then return nil,'Model discovery is loopback-only.' end
 local function vec(p)
   return p and finite(p.x) and finite(p.y) and finite(p.z)
 end
 local origin=GetEntityCoords(PlayerPedId(),false)
 if not vec(origin) then return nil,'Discovery viewer location unavailable.' end
 local pool=GetGamePool('CObject')
 if type(pool)~='table' then return nil,'Local object pool unavailable.' end
 local function inspect(h)
   if math.type(h)~='integer' or h<=0 or h>2147483647 or not DoesEntityExist(h) or
      IsEntityAnObject(h)~=true or NetworkGetEntityIsNetworked(h)~=false or NetworkGetNetworkIdFromEntity(h)~=0 or
      IsEntityAttached(h)~=false or IsEntityAMissionEntity(h)~=false or IsEntityStatic(h)~=true then return nil end
   local speed=GetEntitySpeed(h)
   if not finite(speed) or math.abs(speed)>0.05 then return nil end
   local q=GetEntityCoords(h,false);if not vec(q) then return nil end
   local d=(q.x-origin.x)^2+(q.y-origin.y)^2+(q.z-origin.z)^2
   if d>144 then return nil end
   local k=GetEntityModel(h)
   if not keyValid(k) or k==excluded or IsModelValid(k)~=true or IsModelAnObject(k)~=true then return nil end
   local lo,hi=GetModelDimensions(k,Citizen.PointerValueVector(),Citizen.PointerValueVector())
   if not vec(lo) or not vec(hi) then return nil end
   local x,y,z=hi.x-lo.x,hi.y-lo.y,hi.z-lo.z
   -- Strict small geometry only, no unknown bounds/oversize map pieces.
   local upper=maxDimension or 2
   if x<0.05 or y<0.05 or z<0.05 or x>upper or y>upper or z>upper then return nil end
   if not DoesEntityExist(h) or GetEntityModel(h)~=k then return nil end
   return {kind='prop',model=k,key=k},d
 end
 local best,bestD,bestHandle
 local t=GetGameTimer()
 for i=1,math.min(#pool,128) do
   if not current(s) or not loopback() or elapsed(GetGameTimer(),t)>1000 then return nil,'Discovery cancelled or timed out.' end
   local h=pool[i]
   local good,spec,d=pcall(inspect,h)
   if good and spec and (not bestD or d<bestD or (d==bestD and spec.key<best.key)) then
     best,bestD,bestHandle=spec,d,h
   end
   -- Bounded pool traversal; avoid scanning many entities in one game frame.
   if i%16==0 then Wait(0) end
 end
 if not current(s) or not loopback() then return nil,'Discovery cancelled or session changed.' end
 -- Revalidate after traversal, before using only its exact model key.
 if best then
    local good,final=pcall(inspect,bestHandle)
    if not good or not final or final.key~=best.key then return nil,'Discovery candidate changed or streamed out.' end
    if not quiet then addmetrics(s,'Model source','nearby static local object');addmetrics(s,'Model key',('0x%016X'):format(best.key)) end
    return best
 end
 return nil,'No small, static, local, unattached, non-mission object with verified model bounds near viewer.'
end
local function load(s,key,mode)
 local t=GetGameTimer()
 local loaded=HasModelLoaded(key)
 if type(loaded)~='boolean' then return nil,'Model residency probe unavailable.' end
 if mode~='scene' then addmetrics(s,'Initially resident',loaded and 'yes' or 'no') end
 if mode=='cold' and loaded then return nil,'Model already resident; not a cold sample. Select a fresh QA scene; we will not unload another owner.' end
 if not loaded then
   s.claim={key=key}
   local ok=pcall(RequestModel,key)
   if not ok then return nil,'Model request failed.' end
   while current(s) and elapsed(GetGameTimer(),t)<6000 and HasModelLoaded(key)~=true do Wait(50) end
 end
 if not current(s) then return nil,'Cancelled' end
 if HasModelLoaded(key)~=true then return nil,'Model load timed out.' end
 if mode~='scene' then addmetrics(s,'Resident after',elapsed(GetGameTimer(),t),'ms') end
 if mode=='warm' then
   local tt=GetGameTimer()
   if HasModelLoaded(key)~=true then return nil,'Model no longer resident.' end
   addmetrics(s,'Warm recheck',elapsed(GetGameTimer(),tt),'ms')
 end
 return true
end
local function createAt(s,spec,key,origin,offset)
 if not current(s) then return nil,'Cancelled' end
 local x,y=origin.x+offset.x,origin.y+offset.y
 local found,z=GetGroundZFor_3dCoord(x,y,origin.z+1.5)
 if found~=true or not finite(z) or math.abs(z-origin.z)>1.5 then return nil,'Clear, flat loaded ground required.' end
 local started=GetGameTimer()
 local ok,h
 if spec.kind=='ped' then ok,h=pcall(CreatePed,4,spec.model,x,y,z,0.0,false,false)
 else ok,h=pcall(CreateObject,spec.model,x,y,z,false,false,spec.dynamic==true) end
 if not ok or math.type(h)~='integer' or h<=0 then return nil,'Entity creation failed.' end
 local e={handle=h,key=key,kind=spec.kind}
 -- A native can yield across navigation. Never leak its completed old-generation result.
 if not own(e) then return nil,'New entity local/model/type identity could not be confirmed; refusing mutation.' end
 if not current(s) then release(e);return nil,'Cancelled' end
 s.entities[#s.entities+1]=e
 if spec.kind=='ped' then
   SetBlockingOfNonTemporaryEvents(h,true)
   SetEntityInvincible(h,true)
 end
 FreezeEntityPosition(h,true)
 -- The prop/ped is local QA only. Disable collisions on our newly confirmed fixture.
 SetEntityCollision(h,false,false,false)
 return e,elapsed(GetGameTimer(),started)
end
local function origin()
 if IsPedInAnyVehicle(PlayerPedId(),false)~=false then return nil,'Exit vehicle first.' end
 local p=GetEntityCoords(PlayerPedId(),false)
 if not p or not finite(p.x) or not finite(p.y) or not finite(p.z) then return nil,'Viewer location unavailable.' end
 return p
end
local function visible(s,e)
 local t=GetGameTimer()
 while current(s) and own(e) and elapsed(GetGameTimer(),t)<4000 do
   if IsEntityVisible(e.handle)==true and GetEntityAlpha(e.handle)==255 and IsEntityOnScreen(e.handle)==true then
     return elapsed(GetGameTimer(),t)
   end
   Wait(50)
 end
 return nil
end
local function hold(s,e)
 -- Auto-reclaim if the player goes away; no movement or unrelated peds touched.
 while current(s) and own(e) do
   local p=GetEntityCoords(PlayerPedId(),false);local q=GetEntityCoords(e.handle,false)
   if not p or not q or not finite(p.x) or not finite(q.x) or not finite(p.y) or not finite(q.y) or not finite(p.z) or not finite(q.z) or (p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2>100 then
      fail(s,'Local fixture left 10 m range. Select a new clear location.');return
   end
   Wait(250)
 end
 if current(s) then fail(s,'Fixture no longer exists; cleanup identity not assumed.') else cleanup(s) end
end
-- Scene descriptors are in-memory, resource-owned local fixtures only.
-- Whole descriptor is checked before *any* creation, exact integer model keys,
-- bounded root objects, no implicit parent or external handle references.
local function validateScene(scene,approved)
 if type(scene)~='table' or #scene<1 or #scene>4 then return false,'Scene size outside 1..4' end
 local ids,count={},0
 for k in pairs(scene) do if math.type(k)~='integer' or k<1 or k>#scene then return false,'Sparse or unexpected scene index' end;count=count+1 end
 if count~=#scene then return false,'Incomplete scene descriptor' end
 for _,v in ipairs(scene) do
   if type(v)~='table' or math.type(v.id)~='integer' or v.id<1 or ids[v.id] then return false,'Duplicate or invalid scene ID' end
   if not keyValid(v.key) or not approved[v.key] then return false,'Unapproved scene model' end
   if not finite(v.x) or not finite(v.y) or not finite(v.z) or v.x<2.5 or v.x>6 or math.abs(v.y)>4 or math.abs(v.z)>2 then return false,'Scene transform out of bounded area' end
   if v.rot~=nil and (type(v.rot)~='table' or not finite(v.rot.x) or not finite(v.rot.y) or not finite(v.rot.z)) then return false,'Non-finite scene rotation' end
   ids[v.id]=v
 end
 -- Validate parent graph before rejecting unsupported attachment replay.
 for _,v in ipairs(scene) do
   local p,seen=v,{}
   while p.parent~=nil do
     if math.type(p.parent)~='integer' or not ids[p.parent] then return false,'Unknown scene parent' end
     if seen[p.id] then return false,'Cyclic scene parent' end
     seen[p.id]=true;p=ids[p.parent]
   end
   if v.parent~=nil then return false,'Attachment replay requires separate validated rig adapter' end
 end
 return true
end
local function nearVec(a,b,tol)
 return a and b and finite(a.x) and finite(a.y) and finite(a.z) and finite(b.x) and finite(b.y) and finite(b.z)
   and (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2<=tol*tol
end
local function sameAngle(a,b)
 return finite(a) and finite(b) and math.abs((a-b+math.pi)%(2*math.pi)-math.pi)<=0.10
end
local function sceneScope(s,p)
 if not current(s) then return false end
 local ep=GetCurrentServerEndpoint()
 return type(ep)=='string' and (ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$'))~=nil
     and IsPedInAnyVehicle(PlayerPedId(),false)==false and nearVec(GetEntityCoords(PlayerPedId(),false),p,1.0)
end
local function runScene(s,mode)
 local ok,why=check({'GetCurrentServerEndpoint','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetEntityRotation',
   'GetGroundZFor_3dCoord','DoesEntityExist','GetEntityModel','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity',
   'FreezeEntityPosition','SetEntityCollision','IsEntityVisible','IsEntityOnScreen','GetEntityAlpha','CreateObject','DeleteObject','IsEntityAnObject'})
 if not ok then fail(s,why);return end
 if s.ctx.mode~='local-visual' or s.ctx.allowAmbientPropDiscovery~=true then fail(s,'Scene fixture needs private loopback discovery grant and safe verified model.');return end
 local p,err=origin();if not p then fail(s,err);return end
 if not sceneScope(s,p) then fail(s,'Private scene scope unavailable.');return end
 local first,why=discoverProp(s,nil,true);if not first then fail(s,why);return end
 local second=first
 if mode=='scene-set' then
   second,why=discoverProp(s,first.key,true)
   if not second then fail(s,'Heterogeneous scene requires two distinct verified small local model keys. '..why);return end
 end
 local approved={[first.key]=first,[second.key]=second}
 local template={{id=1,key=first.key,x=3,y=-1.5,z=0},{id=2,key=second.key,x=3,y=1.5,z=0}}
 -- Validation is also the actual preflight used by every scene build below.
 if mode=='scene-invalid' then
   local wrongKey=first.key==1 and 2 or 1
   local bads={
    {{id=1,key=first.key,x=3,y=0,z=0},{id=1,key=first.key,x=4,y=0,z=0}},
    {{id=1,key=first.key,x=0/0,y=0,z=0}},
    {{id=1,key=wrongKey,x=3,y=0,z=0}},
    {{id=1,key=first.key,x=3,y=0,z=0,parent=1}},
    {{id=1,key=first.key,x=3,y=0,z=0,parent=2},{id=2,key=first.key,x=4,y=0,z=0,parent=1}},
    {{id=1,key=first.key,x=3,y=0,z=0,parent=999}},
    {{id=1,key=first.key,x=3,y=0,z=0,rot=17}},
   }
   if not validateScene(template,approved) then fail(s,'Valid scene descriptor rejected.');return end
   for _,d in ipairs(bads) do if validateScene(d,approved) then fail(s,'Invalid scene descriptor accepted.');return end end
   addmetrics(s,'Rejected descriptors',#bads);addmetrics(s,'Entities created',0)
   report(s,'LOCAL_DONE','INCONCLUSIVE','Actual scene preflight rejects duplicates, nonfinite transform, unapproved key, self/cycle, missing parent and malformed rotation before any creation. Attachment graph playback is separate; no visual or network claim.')
   active=nil;return
 end
 local function build(desc)
   local pass,reason=validateScene(desc,approved)
   if not pass then return nil,reason end
   local out={}
   for _,v in ipairs(desc)do
     if not sceneScope(s,p) then return nil,'Scene scope changed' end
     local spec=approved[v.key]
     local loaded,why=load(s,v.key,'scene');if not loaded then return nil,why end
     local e,why=createAt(s,spec,v.key,p,{x=v.x,y=v.y})
     if not e then return nil,why end
     if not releaseClaim(s) then return nil,'Scene model release failed' end
     if not current(s) or not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 then return nil,'Scene fixture identity lost' end
     local q=GetEntityCoords(e.handle,false);local r=GetEntityRotation(e.handle,2)
     if not q or not r or not finite(q.x) or not finite(q.y) or not finite(q.z) or not finite(r.x) or not finite(r.y) or not finite(r.z) then return nil,'Scene transform readback unavailable' end
     if math.abs(q.x-(p.x+v.x))>0.50 or math.abs(q.y-(p.y+v.y))>0.50 then return nil,'Scene fixture position outside expected placement' end
     if v.rot and (math.abs(q.z-(p.z+v.z))>0.50 or not sameAngle(r.x,v.rot.x) or not sameAngle(r.y,v.rot.y) or not sameAngle(r.z,v.rot.z)) then return nil,'Scene reconstructed transform mismatch' end
     out[#out+1]={id=v.id,key=v.key,x=q.x-p.x,y=q.y-p.y,z=q.z-p.z,rot={x=r.x,y=r.y,z=r.z}}
   end
   return out
 end
 local function clear()
   local clean=true
   for i=#s.entities,1,-1 do local e=s.entities[i];untrack(s,e);if not release(e) then clean=false end;s.entities[i]=nil end
   return clean
 end
 local function trackFirst()
   local e=s.entities[1]
   if e and type(s.ctx.track)=='function' then local good,result=pcall(s.ctx.track,e.handle,e.kind);if good and result==true then s.tracked=e end end
 end
 local desc,reason=build(template)
 if not desc then if current(s) then fail(s,reason) end;return end
 trackFirst();report(s,'PLAYBACK','RUNNING','Local scene created; capturing exact model/position/rotation descriptor in memory. No file or remote transfer.')
 Wait(900);if not sceneScope(s,p) then if current(s) then fail(s,'Scene scope changed') end;return end
 if not clear() then fail(s,'Scene cleanup before replay not verified.');return end
 if mode=='scene-set' then
   local omitted,reason=build({desc[1]})
   if not omitted or #s.entities~=1 or not clear() then fail(s,reason or 'Omitted-object control failed.');return end
 end
 local n=mode=='scene-replay' and 2 or 1
 for i=1,n do
   local rebuilt,reason=build(desc)
   if not rebuilt then if current(s) then fail(s,reason) end;return end
   if #rebuilt~=#desc then fail(s,'Scene count mismatch.');return end
   if i<n and not clear() then fail(s,'Scene replay generation cleanup failed.');return end
 end
 addmetrics(s,'Recreated objects',#desc);addmetrics(s,'Replayed generations',n)
 if mode=='scene-set' then addmetrics(s,'Distinct models',2);addmetrics(s,'Omitted control','verified') end
 trackFirst()
 report(s,'PLAYBACK','INCONCLUSIVE','Local same-session descriptor replay verified: exact model and bounded transform, own cleanup/recreate. No cross-session persistence, attachment, remote or pixel certification.')
 while sceneScope(s,p) do
   for _,e in ipairs(s.entities) do if not own(e) then fail(s,'Recreated scene identity lost.');return end end
   Wait(250)
 end
 if current(s) then fail(s,'Scene scope expired.') else cleanup(s) end
end
-- Script-created prop mechanics, not natural pickup/equip/hand or bag animation.
-- Local only, no world collision, verified identity, bounded extent/time and own cleanup.
local function runPropMechanics(s,mode,spec)
 local required={'GetCurrentServerEndpoint','GetGameTimer','Wait','GetGamePool','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetGroundZFor_3dCoord',
  'GetModelKey','IsModelValid','IsModelAPed','IsModelAnObject','GetModelDimensions','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded',
  'DoesEntityExist','GetEntityModel','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity','IsEntityAnObject','CreateObject','DeleteObject',
  'FreezeEntityPosition','SetEntityCollision','GetEntityCollisionDisabled','IsEntityAttached','GetEntitySpeed','GetEntityRotation'}
 if mode=='prop-compound' then required=names(required,{'CreatePed','DeletePed','IsEntityAPed','IsPedAPlayer','SetBlockingOfNonTemporaryEvents','SetEntityInvincible',
  'AttachEntityToEntity','DetachEntity','GetEntityAttachedTo','IsEntityAttachedToEntity','SetEntityCoordsNoOffset','vector3'}) end
 if mode=='prop-dynamic' then required=names(required,{'SetEntityVelocity','vector3','IsEntityStatic'}) end
 local ok,why=check(required);if not ok then fail(s,why);return end
 if s.ctx.mode~='local-visual' or type(Citizen)~='table' or type(Citizen.PointerValueVector)~='function' then
  fail(s,'Prop mechanics requires private loopback local-visual and model bounds.');return end
 local p,why=origin();if not p or not sceneScope(s,p) then fail(s,why or 'Private prop scene scope unavailable.');return end
 local k=resolve(s,spec)
 local function small(model)
  if not model then return false end
  local good,lo,hi=pcall(GetModelDimensions,model,Citizen.PointerValueVector(),Citizen.PointerValueVector())
  if not good or not lo or not hi then return false end
  for _,axis in ipairs({'x','y','z'}) do
   if not finite(lo[axis]) or not finite(hi[axis]) or hi[axis]-lo[axis]<0.05 or hi[axis]-lo[axis]>2.0 then return false end
  end
  return true
 end
 if not small(k) then
  local found,why=discoverProp(s,nil,true)
  if not found or not small(found.key) then fail(s,'No verified bounded prop model for local mechanics. '..(why or ''));return end
  spec,k=found,found.key
 end
 local points={{x=3,y=-1.5},{x=3,y=1.5}}
 if mode=='prop-compound' then points[#points+1]={x=4.3,y=-1.5};points[#points+1]={x=5.3,y=-1.5} end
 if mode=='prop-dynamic' then points[#points+1]={x=4.5,y=-1.5} end
 local function pointClear(v)
  local x,y=p.x+v.x,p.y+v.y
  local yes,z=GetGroundZFor_3dCoord(x,y,p.z+1.5)
  if yes~=true or not finite(z) or math.abs(z-p.z)>1.5 then return false end
  for _,class in ipairs({'CPed','CVehicle','CObject'}) do
   local pool=GetGamePool(class)
   if type(pool)~='table' or #pool>512 then return false end
   for _,h in ipairs(pool)do
    if DoesEntityExist(h) then
     local ours=false
     for _,e in ipairs(s.entities)do if e.handle==h and own(e) then ours=true;break end end
     if not ours then
      local at=GetEntityCoords(h,false)
      if not at or not finite(at.x) or not finite(at.y) or not finite(at.z) then return false end
      local radius=class=='CVehicle' and 3 or 1.5
      if (at.x-x)^2+(at.y-y)^2+(at.z-z)^2<radius*radius then return false end
     end
    end
   end
  end
  return true,z
 end
 for _,v in ipairs(points) do if not pointClear(v) then fail(s,'Private prop mechanics needs clear, flat scene and readable bounded entity pools.');return end end
 local function new(model,key,where,dynamic)
  if not sceneScope(s,p) or not pointClear(where) then return nil,'Scene scope or clearance changed' end
  local loaded,why=load(s,key,'scene');if not loaded then return nil,why end
  if not sceneScope(s,p) or not pointClear(where) then return nil,'Scene scope changed during model load' end
  local clone={kind=model.kind,model=model.model,key=key,dynamic=dynamic==true}
  local e,why=createAt(s,clone,key,p,where);if not e then return nil,why end
  if not releaseClaim(s) then return nil,'Model release unverified' end
  if not sceneScope(s,p) or not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 or GetEntityCollisionDisabled(e.handle)~=true then return nil,'Local identity/collision-disabled control unverified' end
  return e
 end
 local function scope()
  if not sceneScope(s,p) then return false end
  for _,e in ipairs(s.entities)do
   if not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 or GetEntityCollisionDisabled(e.handle)~=true then return false end
   local q=GetEntityCoords(e.handle,false);if not nearVec(q,p,8) then return false end
  end
  return true
 end
 local function waitFor(pred,ms)
  local t=GetGameTimer()
  repeat
   if not scope() then return false,'Fixture identity or private scope changed' end
   if pred() then return true end
   Wait(50)
  until elapsed(GetGameTimer(),t)>=ms
  return false,'Native readback not confirmed within deadline'
 end
 local function stopWhy(why)
  if current(s) then fail(s,why) elseif active==s then cleanup(s);active=nil end
 end
 local function finish(msg)
  if not current(s) then return end
  local clean=cleanup(s)
  if clean then
   addmetrics(s,'Owned cleanup','verified');report(s,'LOCAL_DONE','INCONCLUSIVE',msg..' All own local fixtures removed. No visual or network synchronization claim.')
  else report(s,'BLOCKED','BLOCKED','Own fixture cleanup not fully verified.') end
  if active==s then active=nil end
 end
 local function track(e)
  if type(s.ctx.track)=='function' then local good,res=pcall(s.ctx.track,e.handle,e.kind);if good and res==true then s.tracked=e end end
 end
 report(s,'PREPARING','RUNNING','Creating verified bounded local prop fixtures with collision disabled.')
 if mode=='prop-lifecycle' then
  for i=1,2 do
   local e,why=new(spec,k,points[1],false);if not e then stopWhy(why);return end
   if not scope() or IsEntityAttached(e.handle)~=false then stopWhy('Local lifecycle initial state unavailable');return end
   track(e);Wait(200);if not scope() then stopWhy('Local lifecycle scope expired');return end
   untrack(s,e)
   if not release(e) then stopWhy('Local lifecycle removal not confirmed');return end
   s.entities[#s.entities]=nil
  end
  addmetrics(s,'Local generations',2);addmetrics(s,'Network IDs','0 (both)');finish('Local-only control created/deleted twice; no proof that another client did not see it or shared/late-join lifecycle.')
  return
 end
 if mode=='prop-compound' then
  local pedKey=resolve(s,PED);if not pedKey then stopWhy('Known QA ped model unavailable');return end
  local carrier,why=new(PED,pedKey,points[1],false);if not carrier then stopWhy(why);return end
  local independent,why=new(spec,k,points[2],false);if not independent then stopWhy(why);return end
  local child,why=new(spec,k,points[3],false);if not child then stopWhy(why);return end
  local a,b,c=carrier.handle,independent.handle,child.handle
  if not scope() or IsEntityAttached(c)~=false or IsEntityAttached(b)~=false then stopWhy('Initial unattached control failed');return end
  track(carrier)
  local independentAt=GetEntityCoords(b,false)
  local function attached()return IsEntityAttached(c)==true and IsEntityAttachedToEntity(c,a)==true and GetEntityAttachedTo(c)==a end
  local function detachOwned()
   if not scope() or not attached() then return false end
   DetachEntity(c,true,true);FreezeEntityPosition(c,true)
   return waitFor(function()return IsEntityAttached(c)==false and GetEntityAttachedTo(c)==0 end,1200)
  end
  local function attachOwned()
   if not scope() or IsEntityAttached(c)~=false then return false end
   FreezeEntityPosition(c,false)
   -- Ped root bone = 0, exact own carry.h flags and typed two-vector ABI from scripts_test.cpp.
   AttachEntityToEntity(c,a,0,vector3(0.7,0,0.1),vector3(0,0,0),false,false,false,true,2)
   return waitFor(attached,1200)
  end
  if not attachOwned() then stopWhy('Owned root attachment readback failed');return end
  local beforeA,beforeC=GetEntityCoords(a,false),GetEntityCoords(c,false)
  local r=GetEntityRotation(a,2)
  if not nearVec(beforeC,beforeA,2) or not r or not finite(r.x) or not finite(r.y) or not finite(r.z) then stopWhy('Root-relative initial transform unavailable');return end
  local dest=points[4];local clear,z=pointClear(dest)
  if not scope() or not clear then stopWhy('Carrier destination no longer safe');return end
  report(s,'PLAYBACK','RUNNING','Script-owned root attached; apply one bounded parent translation and compare independent child control.')
  SetEntityCoordsNoOffset(a,vector3(p.x+dest.x,p.y+dest.y,z),false,false,false,-1.0)
  local followed=waitFor(function()
   local ca,cc,cb=GetEntityCoords(a,false),GetEntityCoords(c,false),GetEntityCoords(b,false)
   local rr=GetEntityRotation(a,2)
   if not ca or not cc or not rr or not nearVec(ca,{x=p.x+dest.x,y=p.y+dest.y,z=z},.35) or nearVec(ca,beforeA,.8) then return false end
   if not attached() or not nearVec(cb,independentAt,.15) or IsEntityAttached(b)~=false or not sameAngle(r.x,rr.x) or not sameAngle(r.y,rr.y) or not sameAngle(r.z,rr.z) then return false end
   return nearVec({x=cc.x-ca.x,y=cc.y-ca.y,z=cc.z-ca.z},{x=beforeC.x-beforeA.x,y=beforeC.y-beforeA.y,z=beforeC.z-beforeA.z},.3)
  end,1500)
  if not followed then stopWhy('Actual child-relative movement or independent control not observed');return end
  if not detachOwned() then stopWhy('Owned detach not observed');return end
  if not attachOwned() or not detachOwned() then stopWhy('Owned reattach/final detach not observed');return end
  addmetrics(s,'Root attach/detach cycles',2);addmetrics(s,'Parent translation','child followed');addmetrics(s,'Independent prop','unchanged')
  finish('Scripted ped-root attachment, bounded parent translation, detach/reattach; no hand bone, natural pickup, locomotion, or remote observation.')
  return
 end
 -- Dynamic vs frozen local object, low-speed horizontal stimulus in a clear area.
 -- Collision is disabled throughout intentionally: physical contact remains a separate game test.
 local dyn,why=new(spec,k,points[1],true);if not dyn then stopWhy(why);return end
 local still,why=new(spec,k,points[2],false);if not still then stopWhy(why);return end
 local a,b=dyn.handle,still.handle
 if not scope() or IsEntityAttached(a)~=false or IsEntityAttached(b)~=false then stopWhy('Dynamic prop initial state unavailable');return end
 local posA,posB=GetEntityCoords(a,false),GetEntityCoords(b,false)
 track(dyn)
 if not pointClear(points[3]) then stopWhy('Dynamic travel area not clear');return end
 report(s,'PLAYBACK','RUNNING','Collision-disabled dynamic and frozen controls; bounded low-speed velocity stimulus.')
 FreezeEntityPosition(a,false);SetEntityVelocity(a,vector3(.8,0,0))
 local t=GetGameTimer();local samples,seen,maxDist=0,false,0
 repeat
  if not scope() then stopWhy('Dynamic fixture identity or scope changed');return end
  local cur,other=GetEntityCoords(a,false),GetEntityCoords(b,false)
  if not nearVec(cur,posA,1.5) or not nearVec(other,posB,.15) then stopWhy('Dynamic scene exceeded travel or frozen-control bound');return end
  local speed=GetEntitySpeed(a)
  if not finite(speed) or speed>2.5 then stopWhy('Dynamic speed exceeded local bound');return end
  local dx=cur.x-posA.x;maxDist=math.max(maxDist,dx);samples=samples+1
  if dx>=.10 and speed>.10 and IsEntityStatic(a)==false then seen=true end
  if seen then break end
  Wait(50)
 until elapsed(GetGameTimer(),t)>=500
 if not scope() then stopWhy('Dynamic scope expired before freeze');return end
 SetEntityVelocity(a,vector3(0,0,0));FreezeEntityPosition(a,true)
 local settled=GetEntityCoords(a,false)
 local stableSamples=0
 local stable=waitFor(function()
  local speed=GetEntitySpeed(a)
  if nearVec(GetEntityCoords(a,false),settled,.15) and nearVec(GetEntityCoords(b,false),posB,.15) and finite(speed) and speed<=.10 then
   stableSamples=stableSamples+1
  else stableSamples=0 end
  return stableSamples>=4
 end,1000)
 if not seen or not stable then stopWhy('Dynamic movement or final local freeze was not observed');return end
 addmetrics(s,'Motion samples',samples);addmetrics(s,'Observed x travel',math.floor(maxDist*1000)/1000,'m');addmetrics(s,'Frozen control','unchanged')
 finish('Dynamic vs frozen local prop, bounded observed translation and final freeze. Collision disabled: contact, natural interaction, ground settling and remote physics not tested.')
end

-- Scoped fixture placement and a small physical drop. No world/ambient object
-- moves, shared entity mutation, player warp, arbitrary model hash or force ABI.
local function clearPoint(p,radius,except)
 for _,kind in ipairs({'CPed','CVehicle','CObject'}) do
   local pool=GetGamePool(kind)
   if type(pool)~='table' or #pool>1024 then return false end
   for _,h in ipairs(pool)do
     if h~=except and math.type(h)=='integer' and h>0 and DoesEntityExist(h)==true then
       local q=GetEntityCoords(h,false)
       if not q or not finite(q.x) or not finite(q.y) or not finite(q.z) then return false end
       if (q.x-p.x)^2+(q.y-p.y)^2+(q.z-p.z)^2<radius*radius then return false end
     end
   end
 end
 return true
end
local function flatPoint(p,x,y)
 local good,z=GetGroundZFor_3dCoord(x,y,p.z+1.5)
 if not good or not finite(z) or math.abs(z-p.z)>1.5 then return nil end
 return {x=x,y=y,z=z}
end
local function smallBounds(key)
 if type(Citizen)~='table' or type(Citizen.PointerValueVector)~='function' then return nil end
 local lo,hi=GetModelDimensions(key,Citizen.PointerValueVector(),Citizen.PointerValueVector())
 if not lo or not hi then return nil end
 if not finite(lo.x) or not finite(lo.y) or not finite(lo.z) or not finite(hi.x) or not finite(hi.y) or not finite(hi.z) then return nil end
 local dx,dy,dz=hi.x-lo.x,hi.y-lo.y,hi.z-lo.z
 if dx<.05 or dy<.05 or dz<.05 or dx>.8 or dy>.8 or dz>.8 or math.abs(lo.z)>.8 or math.abs(hi.z)>.8 then return nil end
 return {bottom=lo.z,top=hi.z}
end
local function runPlacement(s,spec,k)
 local p,why=origin();if not p then fail(s,why);return end
 if not sceneScope(s,p) then fail(s,'Private local placement scope unavailable');return end
 local offsets={{x=3,y=0},{x=5.5,y=1.5},{x=3,y=0}}
 local confirmed=0
 for _,offset in ipairs(offsets)do
   local point=flatPoint(p,p.x+offset.x,p.y+offset.y)
   if not sceneScope(s,p) or not point or not clearPoint(point,1.5) then fail(s,'Clear flat placement point unavailable');return end
   local e,why=createAt(s,spec,k,p,offset)
   if not e then if current(s) then fail(s,why)end;return end
   if not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 or GetEntityCollisionDisabled(e.handle)~=true then fail(s,'Local prop identity/collision guard unavailable');return end
   local q=GetEntityCoords(e.handle,false)
   if not q or not finite(q.x) or not finite(q.y) or not finite(q.z) or math.abs(q.x-point.x)>.5 or math.abs(q.y-point.y)>.5 or math.abs(q.z-point.z)>1.0 then fail(s,'Local placement coordinate readback differs');return end
   confirmed=confirmed+1
   if type(s.ctx.track)=='function' then local ok,v=pcall(s.ctx.track,e.handle,e.kind);if ok and v==true then s.tracked=e end end
   report(s,'WAITING_RENDER','RUNNING','Local placement generation '..confirmed..' created; waiting for native visibility flags...')
   local seen=visible(s,e);if not current(s) then return end
   if not seen then fail(s,'Prop visibility flags unverified');return end
   untrack(s,e)
   if not release(e) then fail(s,'Own placement generation deletion unverified');return end
   s.entities={}
 end
 addmetrics(s,'Placement generations',confirmed);addmetrics(s,'Local net-id zero',confirmed);addmetrics(s,'Reentry recreation',1);addmetrics(s,'Cleanup verified',confirmed)
 if not releaseClaim(s) then fail(s,'Model release call failed');return end
 report(s,'LOCAL_DONE','INCONCLUSIVE','Three native local prop placement generations (near, alternate, recreated near), exact model, bounded position, visibility flags, net-id zero and deletion observed. No maps-file streaming boundary or second-client proof.')
 if active==s then active=nil end
end
local function runDynamicDrop(s,spec,k,bounds)
 local p,why=origin();if not p then fail(s,why);return end
 local point=flatPoint(p,p.x+4,p.y)
 if not sceneScope(s,p) or not point or not clearPoint(point,2.5) then fail(s,'Clear private physical fixture area unavailable');return end
 -- Dynamic flag is documented by CLIENT-API.md; this is an owned, local,
 -- measured small prop. Gravity is the stimulus, not an unverified force.
 local h=CreateObjectNoOffset(spec.model,point.x,point.y,point.z-bounds.bottom+.1,false,false,true)
 if math.type(h)~='integer' or h<=0 then fail(s,'Dynamic local prop creation refused');return end
 local e={handle=h,key=k,kind='prop'}
 if not own(e) or NetworkGetNetworkIdFromEntity(h)~=0 then fail(s,'New dynamic prop identity/locality not verified');return end
 if not current(s) then release(e);return end
 s.entities[#s.entities+1]=e
 FreezeEntityPosition(h,true)
 local function safe()
   if not sceneScope(s,p) or not own(e) then return false end
   local q=GetEntityCoords(h,false)
   return q and finite(q.x) and finite(q.y) and finite(q.z) and math.abs(q.x-point.x)<1.2 and math.abs(q.y-point.y)<1.2
      and math.abs(q.z-point.z)<2.5 and clearPoint(point,2.5,h)
 end
 if not safe() or GetEntityCollisionDisabled(h)~=false then fail(s,'Dynamic prop collision or isolated scene unavailable');return end
 if HasCollisionLoadedAroundEntity(h)~=true then fail(s,'Collision not loaded around own prop');return end
 local startZ=point.z-bounds.bottom+.65
 -- Same exact SetEntityCoordsNoOffset signature already exercised by the
 -- inspector locomotion adapter on owned entities; move only this frozen prop.
 SetEntityCoordsNoOffset(h,vector3(point.x,point.y,startZ),false,false,false,-1.0)
 local ready=false
 for _=1,10 do
   if not safe() then fail(s,'Physical scene changed before drop');return end
   local q=GetEntityCoords(h,false)
   if math.abs(q.z-startZ)<.12 and math.abs(q.x-point.x)<.12 and math.abs(q.y-point.y)<.12 then ready=true;break end
   Wait(50)
 end
 if not ready then fail(s,'Elevated start position not verified');return end
 if GetEntityCollisionDisabled(h)~=false or HasCollisionLoadedAroundEntity(h)~=true then fail(s,'Collision flags changed before drop');return end
 if type(s.ctx.track)=='function' then local ok,v=pcall(s.ctx.track,h,'prop');if ok and v==true then s.tracked=e end end
 report(s,'PLAYBACK','RUNNING','Releasing our small elevated dynamic prop; observing gravity, collision flags and settling...')
 FreezeEntityPosition(h,false)
 local minZ,peak,settled=startZ,0,0
 local terminal=false
 for _=1,80 do
   if not safe() then if own(e) then FreezeEntityPosition(h,true)end;fail(s,'Drop area changed; reclaimed owned prop');return end
   local q=GetEntityCoords(h,false);local speed=GetEntitySpeed(h)
   if not finite(speed) or speed<0 or GetEntityCollisionDisabled(h)~=false or HasCollisionLoadedAroundEntity(h)~=true then
     FreezeEntityPosition(h,true);fail(s,'Dynamic collision/speed observation unavailable');return
   end
   minZ=math.min(minZ,q.z);peak=math.max(peak,speed)
   if startZ-minZ>.2 and peak>.1 and speed<.12 then settled=settled+1 else settled=0 end
   if settled>=5 then terminal=true;break end
   Wait(50)
 end
 if not current(s) then return end
 if own(e) then FreezeEntityPosition(h,true)end
 addmetrics(s,'Drop displacement',startZ-minZ,'m');addmetrics(s,'Peak speed',peak,'m/s');addmetrics(s,'Collision enabled','observed');addmetrics(s,'Settled samples',settled)
 untrack(s,e)
 if not release(e) then fail(s,'Dynamic prop cleanup unverified');return end
 s.entities={}
 if not releaseClaim(s) then fail(s,'Model release call failed');return end
 if not terminal then
   report(s,'LOCAL_DONE','FAIL','Collision-enabled dynamic prop did not show the required downward motion, velocity and settled samples within four seconds. Own fixture removed.')
 else
   report(s,'LOCAL_DONE','INCONCLUSIVE','Real dynamic prop dropped under gravity, with collision flags, vertical displacement, peak speed and five settled samples. Own fixture removed; no remote physics or physical contact/support proof.')
 end
 if active==s then active=nil end
end
local function run(s)
 local mode,spec=s.route[1],s.route[2]
 if mode:match('^prop%-') then runPropMechanics(s,mode,spec);return end
 if mode:match('^scene%-') then
   local ok,why=check({'GetGameTimer','Wait','IsModelValid','IsModelAnObject','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded'})
   if not ok then fail(s,why);return end
   runScene(s,mode);return
 end
 local required={'GetGameTimer','Wait','IsModelValid','IsModelAPed','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded'}
 if spec.kind=='prop' then required=names(required,'GetModelKey','IsModelAnObject') end
 if mode=='wrong-type' then required=names(required,'IsModelAnObject') end
 local entityMode=mode=='spawn' or mode=='delete' or mode=='batch' or mode=='model64' or mode=='inspect-prop' or mode=='presentation' or mode=='map-placement' or mode=='dynamic-drop'
 if mode=='model64' then required=names(required,'GetEntityModelNameHash') end
 if mode=='inspect-prop' then required=names(required,{'GetEntityCollisionDisabled','IsEntityStatic','IsEntityAttached','NetworkGetNetworkIdFromEntity'}) end
 if mode=='presentation' then required=names(required,{'SetEntityAlpha','ResetEntityAlpha','GetEntityCollisionDisabled','GetCurrentServerEndpoint'}) end
 if mode=='map-placement' or mode=='dynamic-drop' then
   required=names(required,{'GetCurrentServerEndpoint','GetGamePool','NetworkGetNetworkIdFromEntity','GetEntityCollisionDisabled'})
 end
 if mode=='dynamic-drop' then
   required=names(required,{'GetModelDimensions','CreateObjectNoOffset','HasCollisionLoadedAroundEntity','SetEntityCoordsNoOffset','vector3','GetEntitySpeed'})
 end
 if entityMode then
   required=names(required,{'PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetGroundZFor_3dCoord','DoesEntityExist','GetEntityModel',
     'NetworkGetEntityIsNetworked','FreezeEntityPosition','SetEntityCollision','IsEntityVisible','IsEntityOnScreen','GetEntityAlpha'})
   if spec.kind=='ped' then required=names(required,{'CreatePed','DeletePed','IsEntityAPed','IsPedAPlayer','SetBlockingOfNonTemporaryEvents','SetEntityInvincible'})
   else required=names(required,{'CreateObject','DeleteObject','IsEntityAnObject'}) end
 end
 local available,why=check(required);if not available then fail(s,why);return end
 if (mode=='batch' or mode=='presentation' or mode=='map-placement' or mode=='dynamic-drop') and s.ctx.mode~='local-visual' then fail(s,'This fixture requires the private loopback local-visual profile.');return end
 if mode=='presentation' then
   local ep=GetCurrentServerEndpoint()
   if type(ep)~='string' or not (ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$')) then fail(s,'Presentation fixture requires literal loopback endpoint.');return end
 end
 report(s,'PREPARING','NOT_RUN','Checking documented model and capabilities...')
 local k,err=resolve(s,spec)
 if not k and spec.kind=='prop' then
   local replacement,why=discoverProp(s,nil,false,mode=='dynamic-drop' and .8 or nil)
   if not replacement then fail(s,err..' '..why);return end
   spec=replacement;k=spec.key
 end
 if not k then fail(s,err);return end
 local bounds
 if mode=='dynamic-drop' then
   bounds=smallBounds(k)
   if not bounds then
     local replacement,why=discoverProp(s,k,false,.8)
     if replacement then spec=replacement;k=spec.key;bounds=smallBounds(k)end
     if not bounds then fail(s,'No reviewed small dynamic fixture with valid model bounds. '..tostring(why or 'Model too large or geometry unavailable.'));return end
   end
 end
 if mode=='wrong-type' then
   if IsModelAnObject(k)~=false then fail(s,'Wrong-type probe did not reject known ped as a prop.');return end
   addmetrics(s,'Known ped as prop','rejected')
   report(s,'LOCAL_DONE','INCONCLUSIVE','Local API assertion verified: incompatible model type rejected before request or creation. No sync result.')
   active=nil;return
 end
 report(s,'LOADING_MODEL','NOT_RUN','Requesting documented model (bounded timeout)...')
 local loaded,reason=load(s,k,mode)
 if not loaded then if current(s) then fail(s,reason) end; return end
 if mode=='map-placement' then runPlacement(s,spec,k);return end
 if mode=='dynamic-drop' then runDynamicDrop(s,spec,k,bounds);return end
 if not entityMode then
   if not releaseClaim(s) then fail(s,'Model release call failed.');return end
   report(s,'LOCAL_DONE','INCONCLUSIVE','Local residency and request-release calls verified. No visual or network assertion.')
   if active==s then active=nil end
   return
 end
 local p,problem=origin();if not p then fail(s,problem);return end
 if mode=='batch' then
   for _,count in ipairs({1,2,4,8}) do
     if not current(s) then return end
     local start=GetGameTimer()
     for i=1,count do
       local e,why=createAt(s,spec,k,p,{x=3+(i-1)%2*2.0,y=(math.floor((i-1)/2)-1.5)*2})
       if not e then if current(s) then fail(s,why) end;return end
     end
     addmetrics(s,'Create '..count,elapsed(GetGameTimer(),start),'ms')
     local good=true
     for i=#s.entities,1,-1 do if not release(s.entities[i]) then good=false end;s.entities[i]=nil end
     if not good then fail(s,'Batch cleanup not verified.');return end
   end
   if not releaseClaim(s) then fail(s,'Model release call failed.');return end
   report(s,'LOCAL_DONE','INCONCLUSIVE','Local API batch 1/2/4/8 created and removed; not an FPS or synchronization benchmark.')
   if active==s then active=nil end
   return
 end
 report(s,'CREATING_ACTOR','NOT_RUN','Creating one QA-local '..spec.kind..'...')
 local e,spent=createAt(s,spec,k,p,{x=3,y=0})
 if not e then if current(s) then fail(s,spent) end;return end
 addmetrics(s,'Create '..spec.kind,spent,'ms')
 if not releaseClaim(s) then fail(s,'Model release call failed.');return end
 if mode=='model64' then
   local actual=GetEntityModel(e.handle)
   local nameHash=GetEntityModelNameHash(e.handle)
   if math.type(actual)~='integer' or actual~=k or actual<=0x20000000000000 or math.type(nameHash)~='integer' or nameHash< -0x80000000 or nameHash>0xffffffff or nameHash==actual then fail(s,'Exact Lua 64-bit key vs 32-bit name hash not confirmed.');return end
   local encoded=('0x%016X'):format(actual)
   if tonumber(encoded)~=actual then fail(s,'Lua model key roundtrip failed.');return end
   addmetrics(s,'Lua uint64',encoded)
   addmetrics(s,'32-bit name hash',('0x%08X'):format(nameHash & 0xffffffff))
 end
 if mode=='inspect-prop' then
   local q=GetEntityCoords(e.handle,false)
   local coll=GetEntityCollisionDisabled(e.handle);local static=IsEntityStatic(e.handle);local attached=IsEntityAttached(e.handle)
   if not q or not finite(q.x) or not finite(q.y) or not finite(q.z) or type(coll)~='boolean' or type(static)~='boolean' or type(attached)~='boolean' or NetworkGetNetworkIdFromEntity(e.handle)~=0 then
      fail(s,'Own prop inspector field readback incomplete.');return
   end
   addmetrics(s,'Prop model key',('0x%016X'):format(k))
   addmetrics(s,'Collision disabled',coll and 'yes' or 'no')
   addmetrics(s,'Static',static and 'yes' or 'no')
   addmetrics(s,'Attached',attached and 'yes' or 'no')
 end
 if type(s.ctx.track)=='function' then
   local success,tracked=pcall(s.ctx.track,e.handle,e.kind)
   if success and tracked==true then s.tracked=e end
 end
 report(s,'WAITING_RENDER','NOT_RUN','Entity identity confirmed; checking render visibility flags...')
 local showed=visible(s,e)
 if not current(s) then return end
 if showed then addmetrics(s,'Visible flags',showed,'ms')
 else addmetrics(s,'Visible flags','not verified') end
 if mode=='presentation' then
   -- No collider enabled, no touching world objects: this is only the
   -- presentation-isolation subcase, not a physical collision/contact test.
   if not own(e) or not showed or GetEntityCollisionDisabled(e.handle)~=true then
     fail(s,'Owned prop visibility/collision-disabled baseline not confirmed.');return
   end
   local function valid() return current(s) and own(e) end
   report(s,'PLAYBACK','RUNNING','Partial local presentation test: changing alpha only; collider stays disabled. Not a contact or sync test.')
   SetEntityAlpha(e.handle,128,false)
   local t=GetGameTimer();local observed=false
   while valid() and elapsed(GetGameTimer(),t)<1500 do
     local a=GetEntityAlpha(e.handle)
     if type(a)=='number' and a>0 and a<255 and GetEntityCollisionDisabled(e.handle)==true then observed=true;break end
     Wait(50)
   end
   if not valid() then return end
   if not observed then fail(s,'Independent alpha/collision readback not confirmed.');return end
   addmetrics(s,'Partial alpha','confirmed')
   Wait(1200);if not valid() then return end
   ResetEntityAlpha(e.handle)
   t=GetGameTimer();local reset=false
   while valid() and elapsed(GetGameTimer(),t)<1500 do
     if GetEntityAlpha(e.handle)==255 and GetEntityCollisionDisabled(e.handle)==true then reset=true;break end
     Wait(50)
   end
   if not valid() then return end
   if not reset then fail(s,'Final alpha/collision restore not confirmed.');return end
   addmetrics(s,'Alpha reset','confirmed')
   report(s,'PLAYBACK','INCONCLUSIVE','Partial local presentation readback: alpha changed and reset, collision stayed disabled. Physical contact, collider-enable and network visuals remain untested.')
   hold(s,e);return
 end
 if mode=='delete' then
   Wait(800);if not current(s) then return end
   untrack(s,e)
   local removed=release(e);s.entities={}
   if not removed then fail(s,'Fixture deletion not verified.');return end
   addmetrics(s,'Fixture deleted','verified')
   report(s,'LOCAL_DONE','INCONCLUSIVE','Local fixture deletion verified. Entity no longer exists; no second-client claim.')
   if active==s then active=nil end
   return
 end
 local context=mode=='model64' and 'Lua exact model key/name hash readback (JS/C# not tested). ' or
    (mode=='inspect-prop' and 'Own prop physics/attachment/network-local flags read independently. ' or '')
 report(s,'PLAYBACK','INCONCLUSIVE',context..'Local '..spec.kind..' model/identity confirmed; '..(showed and 'visibility flags confirmed; ' or 'visibility flags not confirmed; ')..'awaiting visual review. Not synchronization validation.')
 hold(s,e)
end
function A.run(id,ctx)
 if not routes[id] then return false end
 assert(type(ctx)=='table' and type(ctx.current)=='function' and type(ctx.report)=='function','QA appearance ctx required')
 A.cancel()
 local s={route=routes[id],ctx=ctx,epoch=epoch,entities={},metrics={}}
 active=s
 if type(CreateThread)~='function' then fail(s,'Thread capability unavailable.');return true end
 CreateThread(function()
   local ok,err=pcall(run,s)
   if not ok and current(s) then fail(s,'Appearance native failed; see QA log.') print('[qa-appearance] '..tostring(err)) end
 end)
 return true
end

-- Existing inspector ped fixture actions; semantic scope partial, local only.
-- ctx.own() must identify the actor created by current selection, never a player.
local function owned(ctx)
 return type(ctx)=='table' and type(ctx.own)=='function' and ctx.own()==true and math.type(ctx.handle)=='integer'
   and ctx.handle>0 and ctx.handle~=PlayerPedId()
end
QAAppearanceAdapters.L4={
 required={'PlayerPedId','GetPedBodyControls','GetPedBodyShape','SetPedBodyShape','ResetPedBody'},
 description='Body-shape control on owned ped (partial L4; tattoos, face and hair not tested)',
 action=function(ctx)
   if not owned(ctx) then return false,'Fixture ownership missing.' end
   local controls=GetPedBodyControls(ctx.handle)
   if type(controls)~='table' then return false,'Body controls unavailable.' end
   local id
   for _,v in ipairs(controls) do if type(v)=='table' and type(v.id)=='string' and v.id:match('^[0-9a-fA-F]+$') and #v.id<=8 and v.less~=true then id=v.id:lower();break end end
   if not id then return false,'No verified compatible body control.' end
   local ok=SetPedBodyShape(ctx.handle,{[id]=0.15})
   if ok~=true then return false,'Body shape request rejected.' end
   ctx.f.appearance={id=id,at=ctx.now(),phase='requested'}
   return true
 end,
 tick=function(ctx)
   if not owned(ctx) then return false,'Fixture ownership lost.' end
   local state=ctx.f.appearance;if not state then return false,'Missing appearance state.' end
   if state.phase=='requested' then
     local shape=GetPedBodyShape(ctx.handle);local v=type(shape)=='table' and shape[state.id]
     if type(v)=='number' and math.abs(v-0.15)<0.02 then state.phase='observed';state.at=ctx.now()
     elseif elapsed(ctx.now(),state.at)>2000 then ResetPedBody(ctx.handle);return false,'Requested body control not confirmed.' end
   elseif state.phase=='observed' and elapsed(ctx.now(),state.at)>3500 then
     if ResetPedBody(ctx.handle)~=true then return false,'Body shape reset rejected.' end
     state.phase='reset';state.at=ctx.now()
   elseif state.phase=='reset' then
     local shape=GetPedBodyShape(ctx.handle)
     if type(shape)=='table' and shape[state.id]~=nil and math.abs(shape[state.id])>0.001 then
       if elapsed(ctx.now(),state.at)>2000 then return false,'Body shape reset did not settle.' end
     elseif elapsed(ctx.now(),state.at)>1800 then
       if SetPedBodyShape(ctx.handle,{[state.id]=0.15})~=true then return false,'Body shape replay rejected.' end
       state.phase='requested';state.at=ctx.now()
     end
   end
   return true
 end
}
QAAppearanceAdapters.L14={
 required={'PlayerPedId','SetPedWetnessAmount','ClearPedWetness'},
 description='Wetness toggle on owned ped (partial L14; dirty/bloody clothes not tested)',
 action=function(ctx)
   if not owned(ctx) then return false,'Fixture ownership missing.' end
   SetPedWetnessAmount(ctx.handle,0.6)
   ctx.f.appearance={wet=true,at=ctx.now()}
   return true
 end,
 tick=function(ctx)
   if not owned(ctx) then return false,'Fixture ownership lost.' end
   local state=ctx.f.appearance;if not state then return false,'Missing wetness state.' end
   if elapsed(ctx.now(),state.at)>3500 then
     if state.wet then ClearPedWetness(ctx.handle) else SetPedWetnessAmount(ctx.handle,0.6) end
     state.wet=not state.wet;state.at=ctx.now()
   end
   return true
 end
}

-- Body SDK extension case: shape + scale request on fixture only. There is no
-- documented scale readback, so visual verification remains mandatory.
QAAppearanceAdapters['QA.CLIENT.APPEARANCE.BODY']={
 required={'PlayerPedId','GetPedBodyControls','GetPedBodyShape','SetPedBodyShape','SetPedBodyScale','ResetPedBody'},
 description='Owned QA ped shape readback + scale change/reset request (partial; actual scale/render and reconnect need observers)',
 action=function(ctx)
   if not QAAppearanceAdapters.L4.action(ctx) then return false,'Compatible body fixture required.' end
   if SetPedBodyScale(ctx.handle,1.04)~=true then ResetPedBody(ctx.handle);return false,'Scale request rejected.' end
   return true
 end,
 tick=function(ctx)
   if not owned(ctx) then return false,'Fixture ownership lost.' end
   local previous=ctx.f.appearance and ctx.f.appearance.phase
   local ok,why=QAAppearanceAdapters.L4.tick(ctx)
   if ok~=true then return false,why end
   local after=ctx.f.appearance and ctx.f.appearance.phase
   if previous=='reset' and after=='requested' and SetPedBodyScale(ctx.handle,1.04)~=true then ResetPedBody(ctx.handle);return false,'Scale replay rejected.' end
   return true
 end
}
