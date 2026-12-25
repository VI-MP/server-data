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
 ['QA.CLIENT.BLIP.ENTITY']={'entity-blip',PED},
 ['VIS.ANIM.RETARG']={'retarget-turn',PED},
 ['QA.CLIENT.COLLISION.DYNAMIC']={'dynamic-drop',PROP},
 ['QA.CLIENT.COLLISION.SUPPORT']={'prop-support',PROP_SMALL},
 ['QA.PERF.PED.BATCH']={'batch',PED},
 ['QA.PERF.PROP.BATCH']={'batch',PROP},
 ['QA.CLIENT.MODEL64']={'model64',PED},
 ['QA.EXT.VISE.PROP.INSPECTOR']={'inspect-prop',PROP},
 ['QA.EXT.ENTITY.PRESENTATION.ISOLATION']={'presentation',PROP},
 ['QA.EXT.TRAINER.SCENE.ROUNDTRIP']={'scene-roundtrip',PROP},
 ['QA.EXT.TRAINER.SCENE.INVALID']={'scene-invalid',PROP},
 ['QA.EXT.TRAINER.SCENE.REPLAY']={'scene-replay',PROP},
 ['QA.EXT.TRAINER.STREAM.RECREATE']={'stream-recreate',PROP},
 ['QA.EXT.VISE.PROP.SET']={'scene-set',PROP},
 ['QA.EXTRA.PROP.COMPOUND']={'prop-compound',PROP_SMALL},
 ['QA.CLIENT.MAP.COMPOSITE']={'prop-compound',PROP_SMALL},
 ['QA.EXT.ATTACH.REPARENT']={'prop-reparent',PROP_SMALL},
 ['QA.EXTRA.PROP.DYNAMIC']={'prop-dynamic',PROP_SMALL},
 ['QA.EXTRA.PROP.LIFECYCLE']={'prop-lifecycle',PROP_SMALL},
 ['QA.EXTRA.NPC.GROUP']={'npc-group',PED},
 ['W6']={'prop-contact',PROP_SMALL},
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
 local ok,result=pcall(SetModelAsNoLongerNeeded,claim.key);return ok and result~=false
end
local function untrack(s,e)
 if e and s.tracked==e then
   s.tracked=nil
   if type(s.ctx.untrack)=='function' then pcall(s.ctx.untrack,e.handle,e.kind) end
 end
end
-- Entity blips are resource-owned. SetBlipCustomName is also the documented
-- ownership check: another resource's recycled handle returns not_owned.
local function cleanupBlip(s)
 local h=s.blip;if not h then return true end
 local ok,v=pcall(function()
   local exists=DoesBlipExist(h)
   if exists==false then return true end
   if exists~=true or SetBlipCustomName(h,'QA entity blip')~=true then return false end
   ClearBlip(h)
   return DoesBlipExist(h)==false
 end)
 if ok and v==true then s.blip=nil;return true end
 return false
end
local function cleanup(s)
 local ok=cleanupBlip(s)
 if not releaseClaim(s) then ok=false end
 for i=#s.entities,1,-1 do
   local e=s.entities[i]
   untrack(s,e)
   if e.contactActive and own(e) then
    -- Stop contact stimulus on cancellation before deleting this owned prop.
    local a=pcall(FreezeEntityPosition,e.handle,true);local b=pcall(SetEntityCollision,e.handle,false,false,false)
    if not a or not b then ok=false end
   end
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
   -- Keep any claim this case issued until the warm observations complete.
   -- Separate the initial warm/cold status from eight actual later cache hits
   -- across script ticks; never unload a model another owner had resident.
   local total=0
   addmetrics(s,'Warm prefill',loaded and 'already resident' or 'case requested')
   for _=1,8 do
     Wait(50);if not current(s) then return nil,'Cancelled' end
     local tt=GetGameTimer()
     if HasModelLoaded(key)~=true then return nil,'Warm residency lost during cache observations.' end
     total=total+elapsed(GetGameTimer(),tt)
   end
   addmetrics(s,'Warm hits',8);addmetrics(s,'Warm lookup total',total,'ms')
 end
 return true
end
local function createAt(s,spec,key,origin,offset)
 if not current(s) then return nil,'Cancelled' end
 local x,y=origin.x+offset.x,origin.y+offset.y
 local found,z=GetGroundZFor_3dCoord(x,y,origin.z+1.5)
 if found~=true or not finite(z) or math.abs(z-origin.z)>1.5 then return nil,'Clear, flat loaded ground required.' end
 local before={}
 if spec.requireFresh then
  -- A returned handle that existed before this creation is not an owned fixture.
  local pool=GetGamePool(spec.kind=='ped' and 'CPed' or 'CObject')
  if type(pool)~='table' or #pool>512 then return nil,'Fresh entity pool unavailable.' end
  for _,existing in ipairs(pool) do before[existing]=true end
  for _,existing in ipairs(s.entities) do before[existing.handle]=true end
 end
 local started=GetGameTimer()
 local ok,h
 if spec.kind=='ped' then ok,h=pcall(CreatePed,4,spec.model,x,y,z,0.0,false,false)
 else ok,h=pcall(CreateObject,spec.model,x,y,z,false,false,spec.dynamic==true) end
 if not ok or math.type(h)~='integer' or h<=0 then return nil,'Entity creation failed.' end
 if spec.requireFresh and before[h] then return nil,'Creation returned a pre-existing handle; refusing mutation.' end
 local e={handle=h,key=key,kind=spec.kind}
 -- A native can yield across navigation. Never leak its completed old-generation result.
 if not own(e) then return nil,'New entity local/model/type identity could not be confirmed; refusing mutation.' end
 if not current(s) then release(e);return nil,'Cancelled' end
 s.entities[#s.entities+1]=e
 if spec.kind=='ped' then
   SetBlockingOfNonTemporaryEvents(h,true)
   SetEntityInvincible(h,true)
 end
 -- Ordinary owned QA ped tasks use the game's default ground collision, as
 -- client.lua's single-ped fixture does. Other appearance fixtures stay frozen.
 if not (spec.kind=='ped' and spec.taskMotion==true) then
  FreezeEntityPosition(h,true)
  SetEntityCollision(h,false,false,false)
 end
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
 if mode=='prop-compound' or mode=='prop-reparent' then required=names(required,{'CreatePed','DeletePed','IsEntityAPed','IsPedAPlayer','SetBlockingOfNonTemporaryEvents','SetEntityInvincible',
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
 if mode=='prop-reparent' then points={{x=3,y=-2},{x=3,y=2},{x=4.3,y=-2},{x=5,y=-2},{x=5,y=2}} end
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
  local clone={kind=model.kind,model=model.model,key=key,dynamic=dynamic==true,requireFresh=mode=='prop-reparent' or mode=='prop-compound'}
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
 if mode=='prop-reparent' then
  local pedKey=resolve(s,PED);if not pedKey then stopWhy('Known QA ped model unavailable');return end
  local parentA,why=new(PED,pedKey,points[1],false);if not parentA then stopWhy(why);return end
  local parentB,why=new(PED,pedKey,points[2],false);if not parentB then stopWhy(why);return end
  local child,why=new(spec,k,points[3],false);if not child then stopWhy(why);return end
  local a,b,c=parentA.handle,parentB.handle,child.handle
  -- Never build a graph with foreign handles, duplicate parents, cycles, or a ped as child.
  if a==b or a==c or b==c or not scope() or IsEntityAttached(a)~=false or IsEntityAttached(b)~=false then
   stopWhy('Distinct unattached local parent/child fixtures required');return end
  local function unattached()
   return IsEntityAttached(c)==false and GetEntityAttachedTo(c)==0 and
      IsEntityAttachedToEntity(c,a)==false and IsEntityAttachedToEntity(c,b)==false
  end
  local function attached(parent,other)
   if not scope() or not own(parent) or IsEntityAttached(parent.handle)~=false then return false end
   return IsEntityAttached(c)==true and IsEntityAttachedToEntity(c,parent.handle)==true and
      GetEntityAttachedTo(c)==parent.handle and (not other or
       (own(other) and IsEntityAttached(other.handle)==false and IsEntityAttachedToEntity(c,other.handle)==false))
  end
  local function attach(parent,other)
   if not scope() or not own(parent) or not own(other) or parent==other or parent.kind~='ped' or child.kind~='prop' or not unattached() then return false end
   FreezeEntityPosition(c,false)
   AttachEntityToEntity(c,parent.handle,0,vector3(.7,0,.1),vector3(0,0,0),false,false,false,true,2)
   return waitFor(function()return attached(parent,other) and nearVec(GetEntityCoords(c,false),GetEntityCoords(parent.handle,false),2) end,1200)
  end
  local function detach(parent,other)
   if not attached(parent,other) then return false end
   DetachEntity(c,true,true);FreezeEntityPosition(c,true)
   return waitFor(unattached,1200)
  end
  local function stableReadback(pred,ms)
   local consecutive=0
   return waitFor(function()
    if pred() then consecutive=consecutive+1 else consecutive=0 end
    return consecutive>=4
   end,ms)
  end
  local function move(parent,dest,childParent,other)
   if not attached(childParent,childParent==parentA and parentB or parentA) or not own(parent) or not own(other) then return false end
   local old,oldChild,oldOther=GetEntityCoords(parent.handle,false),GetEntityCoords(c,false),GetEntityCoords(other.handle,false)
   local rot=GetEntityRotation(parent.handle,2)
   if not old or not oldChild or not oldOther or not rot or not finite(rot.x) or not finite(rot.y) or not finite(rot.z) then return false end
   local clear,z=pointClear(dest);if not clear then return false end
   local target=vector3(p.x+dest.x,p.y+dest.y,z)
   if nearVec(old,target,.8) then return false end
   SetEntityCoordsNoOffset(parent.handle,target,false,false,false,-1.0)
   return stableReadback(function()
    local now,cc,oo=GetEntityCoords(parent.handle,false),GetEntityCoords(c,false),GetEntityCoords(other.handle,false)
    local rr=GetEntityRotation(parent.handle,2)
    if not attached(childParent,childParent==parentA and parentB or parentA) or not now or not cc or not rr or
       not nearVec(now,target,.35) or not nearVec(oo,oldOther,.15) or
       not sameAngle(rot.x,rr.x) or not sameAngle(rot.y,rr.y) or not sameAngle(rot.z,rr.z) then return false end
    if parent~=childParent then return nearVec(cc,oldChild,.15) end
    return nearVec({x=cc.x-now.x,y=cc.y-now.y,z=cc.z-now.z},
      {x=oldChild.x-old.x,y=oldChild.y-old.y,z=oldChild.z-old.z},.30)
   end,1500)
  end
  if not unattached() then stopWhy('Initial unattached child readback unavailable');return end
  track(child)
  report(s,'PLAYBACK','RUNNING','One local child: attach to A, verify movement, detach, then attach to B and move each parent independently.')
  if not attach(parentA,parentB) or not move(parentA,points[4],parentA,parentB) or not detach(parentA,parentB) then
   stopWhy('Parent A attach, movement, or detach not independently observed');return end
  if not attach(parentB,parentA) or not move(parentA,points[1],parentB,parentB) or not move(parentB,points[5],parentB,parentA) then
   stopWhy('Parent B transfer or independent parent movement not observed');return end
  local atB,atC=GetEntityCoords(b,false),GetEntityCoords(c,false)
  if not attached(parentB,parentA) or not release(parentA) then stopWhy('Old parent removal not verified');return end
  table.remove(s.entities,1) -- retire only this verified removed handle; do not mutate it again.
  local alive=stableReadback(function()
   return DoesEntityExist(a)==false and attached(parentB,nil) and nearVec(GetEntityCoords(b,false),atB,.15) and nearVec(GetEntityCoords(c,false),atC,.15)
  end,1000)
  if not alive then stopWhy('Child or new parent changed after old parent removal');return end
  if not attached(parentB,nil) then stopWhy('Transferred relationship no longer valid');return end
  DetachEntity(c,true,true);FreezeEntityPosition(c,true)
  if not waitFor(function()
   return IsEntityAttached(c)==false and GetEntityAttachedTo(c)==0 and IsEntityAttachedToEntity(c,b)==false
  end,1200) then stopWhy('Final detach not verified');return end
  addmetrics(s,'Parent transitions','A -> none -> B -> none');addmetrics(s,'A movement after transfer','child unchanged');addmetrics(s,'B movement after transfer','child followed');addmetrics(s,'Old parent removal','B and child unchanged')
  finish('One local child transferred between two owned ped roots with exclusive relationship readbacks and independent motion; deleting detached A leaves B and child unchanged.')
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
-- Two independent, task-driven local NPCs. No relationship/global group change,
-- no synthetic animation conversation; actual heading, movement and distinct IDs.
local function runNPCGroup(s)
 local required={'GetCurrentServerEndpoint','GetGameTimer','Wait','GetGamePool','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetGroundZFor_3dCoord',
  'IsModelValid','IsModelAPed','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded','DoesEntityExist','GetEntityModel','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity',
  'IsEntityAPed','IsPedAPlayer','CreatePed','DeletePed','SetBlockingOfNonTemporaryEvents','SetEntityInvincible','TaskTurnPedToFaceCoord','GetEntityHeading',
  'ClearPedTasks','TaskStandStill','TaskWalkAway','IsPedStopped','IsPedWalking','GetEntitySpeed','vector3'}
 local ok,why=check(required);if not ok then fail(s,why);return end
 local p,why=origin();if s.ctx.mode~='local-visual' or not p or not sceneScope(s,p) then fail(s,why or 'Private loopback NPC scene required');return end
 local k=resolve(s,PED);if not k then fail(s,'Verified QA ped model unavailable');return end
 local function clear(q)
  local found,z=GetGroundZFor_3dCoord(q.x,q.y,q.z+1.5)
  if found~=true or not finite(z) or math.abs(z-q.z)>1.3 then return false end
  for _,v in ipairs({{'CPed',1.5},{'CVehicle',3},{'CObject',1}})do
   local pool=GetGamePool(v[1]);if type(pool)~='table' or #pool>1024 then return false end
   for _,h in ipairs(pool)do
    if math.type(h)~='integer' or h<=0 then return false end
    if DoesEntityExist(h)==true then
     local ours=false
     for _,e in ipairs(s.entities)do if e.handle==h and own(e) then ours=true;break end end
     if not ours then
      local pos=GetEntityCoords(h,false)
      if not pos or not finite(pos.x) or not finite(pos.y) or not finite(pos.z) or nearVec(pos,q,v[2]) then return false end
     end
    end
   end
  end
  return true
 end
 local offsets={{x=3.3,y=-1.5},{x=4.9,y=1.2}}
 local start={{x=p.x+3.3,y=p.y-1.5,z=p.z},{x=p.x+4.9,y=p.y+1.2,z=p.z}}
 local dx,dy=start[2].x-start[1].x,start[2].y-start[1].y;local len=math.sqrt(dx*dx+dy*dy)
 local paths={{x=start[1].x-dx/len,y=start[1].y-dy/len,z=p.z},{x=start[2].x+dx/len,y=start[2].y+dy/len,z=p.z}}
 for _,q in ipairs({start[1],start[2],paths[1],paths[2]})do if not clear(q) then fail(s,'NPC group start or dispersal scene not clear');return end end
 local function block(why)if current(s) then fail(s,why) elseif active==s then cleanup(s);active=nil end end
 report(s,'PREPARING','RUNNING','Preparing two distinct owned local NPCs in a clear private scene')
 for i,v in ipairs(offsets)do
  local loaded,why=load(s,k,'scene');if not loaded then block(why);return end
  if not sceneScope(s,p) or not clear(start[i]) then block('NPC group scope changed during load');return end
  local e,why=createAt(s,{kind='ped',model=PED.model,taskMotion=true},k,p,v);if not e then block(why);return end
  if not releaseClaim(s) then block('NPC group model release unverified');return end
 end
 local a,b=s.entities[1],s.entities[2]
 local function scope()
  if not sceneScope(s,p) or a.handle==b.handle or not own(a) or not own(b) then return false end
  for _,e in ipairs({a,b})do
   if NetworkGetNetworkIdFromEntity(e.handle)~=0 then return false end
   local at=GetEntityCoords(e.handle,false);if not nearVec(at,p,7) or not clear(at) then return false end
  end
  return not nearVec(GetEntityCoords(a.handle,false),GetEntityCoords(b.handle,false),1.5)
 end
 local function stand(e)
  return scope() and ClearPedTasks(e.handle,false,false)~=false and TaskStandStill(e.handle,-1)~=false
 end
 local function still(e)
  local speed=GetEntitySpeed(e.handle);return finite(speed) and speed<.15 and IsPedStopped(e.handle)==true
 end
 local function waitFor(pred,ms)
  local at=GetGameTimer()
  repeat if not scope() then return false end;if pred() then return true end;Wait(100) until elapsed(GetGameTimer(),at)>=ms
  return false
 end
 if not stand(a) or not stand(b) or not waitFor(function()return still(a) and still(b)end,1300) then block('Two distinct stationary NPC readbacks not confirmed');return end
 if type(s.ctx.track)=='function' then local yes,tracked=pcall(s.ctx.track,a.handle,'ped');if yes and tracked==true then s.tracked=a end end
 local pa,pb=GetEntityCoords(a.handle,false),GetEntityCoords(b.handle,false)
 local h1,h2=GetEntityHeading(a.handle),GetEntityHeading(b.handle)
 if not finite(h1) or not finite(h2) then block('NPC heading readbacks missing');return end
 local wantA=math.atan(-(pb.x-pa.x),pb.y-pa.y);local wantB=math.atan(-(pa.x-pb.x),pa.y-pb.y)
 local function angle(x,y)if not finite(x) then return math.huge end;return math.abs((x-y+math.pi)%(2*math.pi)-math.pi)end
 if angle(h1,wantA)<.25 and angle(h2,wantB)<.25 then block('NPCs already facing; no new orientation transition confirmed');return end
 if not scope() or TaskTurnPedToFaceCoord(a.handle,vector3(pb.x,pb.y,pb.z),1800)==false or not scope() or TaskTurnPedToFaceCoord(b.handle,vector3(pa.x,pa.y,pa.z),1800)==false then block('Paired native turn request failed');return end
 report(s,'PLAYBACK','RUNNING','Two distinct local task-driven NPCs orient to each other; no conversation or shared AI claim')
 if not waitFor(function()
  return nearVec(GetEntityCoords(a.handle,false),pa,.6) and nearVec(GetEntityCoords(b.handle,false),pb,.6) and angle(GetEntityHeading(a.handle),wantA)<.45 and angle(GetEntityHeading(b.handle),wantB)<.45
 end,2000) then block('Both actual heading targets not observed');return end
 if not stand(a) or not stand(b) or not waitFor(function()return still(a) and still(b)end,1200) then block('Pair did not settle before dispersal');return end
 pa,pb=GetEntityCoords(a.handle,false),GetEntityCoords(b.handle,false)
 for _,q in ipairs(paths)do if not clear(q) then block('NPC dispersal path changed');return end end
 if not scope() or TaskWalkAway(a.handle,b.handle)==false or not scope() or TaskWalkAway(b.handle,a.handle)==false then block('Own NPC dispersal requests refused');return end
 local function distance(v,w)return math.sqrt((v.x-w.x)^2+(v.y-w.y)^2+(v.z-w.z)^2)end
 local d0=distance(pa,pb);local movedA,movedB,separated=false,false,false;local at=GetGameTimer()
 repeat
  if not scope() then block('NPC pair left bounded scene');return end
  local qa,qb=GetEntityCoords(a.handle,false),GetEntityCoords(b.handle,false)
  if not nearVec(qa,pa,1.3) or not nearVec(qb,pb,1.3) then break end
  local sa,sb=GetEntitySpeed(a.handle),GetEntitySpeed(b.handle)
  if not finite(sa) or not finite(sb) or sa>2.5 or sb>2.5 then block('Unexpected NPC speed');return end
  movedA=movedA or (not nearVec(qa,pa,.15) and IsPedWalking(a.handle)==true and sa>.15)
  movedB=movedB or (not nearVec(qb,pb,.15) and IsPedWalking(b.handle)==true and sb>.15)
  separated=separated or distance(qa,qb)>d0+.25
  if movedA and movedB and separated then break end
  Wait(100)
 until elapsed(GetGameTimer(),at)>=1000
 if not scope() or not stand(a) or not stand(b) or not waitFor(function()return still(a) and still(b)end,1500) then block('NPC pair stop not observed');return end
 if not movedA or not movedB or not separated then block('Both movement flags/displacement and growing separation not observed');return end
 addmetrics(s,'Distinct local actors',2);addmetrics(s,'Heading targets confirmed',2);addmetrics(s,'Dispersal readbacks',2);addmetrics(s,'Separation increased','yes')
 if cleanup(s) then addmetrics(s,'Owned cleanup','verified');report(s,'LOCAL_DONE','INCONCLUSIVE','Two separately tasked local NPCs faced each other and dispersed; distinct local handles and rest observed. No conversation, group AI or remote claim.')
 else report(s,'BLOCKED','BLOCKED','Owned NPC group cleanup not fully verified.') end
 if active==s then active=nil end
end
-- W6: two tiny own script props, actual pair contact and displacement/rotation.
-- Unlike the collision-disabled dynamic probe this opts into temporary local
-- collision, ONLY within a long-suite/private grant and checked empty scene.
local function runPropContact(s,spec)
 local required={'GetCurrentServerEndpoint','GetGameTimer','Wait','GetGamePool','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetGroundZFor_3dCoord','GetModelKey','IsModelValid','IsModelAPed','IsModelAnObject','GetModelDimensions',
  'HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded','DoesEntityExist','GetEntityModel','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity','IsEntityAnObject','CreateObject','DeleteObject',
  'FreezeEntityPosition','SetEntityCollision','GetEntityCollisionDisabled','SetEntityVelocity','GetEntitySpeed','GetEntityRotation','IsEntityAttached','IsEntityTouchingEntity','vector3'}
 local ok,why=check(required);if not ok then fail(s,why);return end
 if s.ctx.mode~='local-visual' or s.ctx.allowPropContact~=true or type(Citizen)~='table' or type(Citizen.PointerValueVector)~='function' then fail(s,'Real prop contact requires explicit private long-suite grant and verified model bounds');return end
 local p,why=origin();if not p or not sceneScope(s,p) then fail(s,why or 'Private loopback contact scene required');return end
 local k=resolve(s,spec)
 local function tiny(key)
  if not key then return nil end
  local good,lo,hi=pcall(GetModelDimensions,key,Citizen.PointerValueVector(),Citizen.PointerValueVector())
  if not good or not lo or not hi then return nil end
  local size=0
  for _,axis in ipairs({'x','y','z'})do
   if not finite(lo[axis]) or not finite(hi[axis]) or hi[axis]-lo[axis]<.05 or hi[axis]-lo[axis]>.80 then return nil end
   size=math.max(size,hi[axis]-lo[axis])
  end
  return size
 end
 local size=tiny(k)
 if not size then fail(s,'Documented QA prop missing or too large for contact (all bounds <=0.80m); supply a verified small fixture model.');return end
 local offsets={{x=4.2,y=.6},{x=4.2+size+.25,y=.6}}
 local points={{x=p.x+offsets[1].x,y=p.y+.6,z=p.z},{x=p.x+offsets[2].x,y=p.y+.6,z=p.z},{x=p.x+offsets[2].x+.9,y=p.y+.6,z=p.z}}
 local function clearScene()
  if not sceneScope(s,p) then return false end
  for _,q in ipairs(points)do
   local yes,z=GetGroundZFor_3dCoord(q.x,q.y,q.z+1.5)
   if yes~=true or not finite(z) or math.abs(z-q.z)>1.3 then return false end
  end
  for _,v in ipairs({{'CPed',3.0},{'CVehicle',4.0},{'CObject',2.25}})do
   local pool=GetGamePool(v[1]);if type(pool)~='table' or #pool>512 then return false end
   for _,h in ipairs(pool)do
    if math.type(h)~='integer' or h<=0 then return false end
    if DoesEntityExist(h)==true then
     local ours=false;for _,e in ipairs(s.entities)do if e.handle==h and own(e) then ours=true;break end end
     if not ours then
      local at=GetEntityCoords(h,false)
      if not at or not finite(at.x) or not finite(at.y) or not finite(at.z) then return false end
      for _,q in ipairs(points)do if nearVec(q,at,v[2]) then return false end end
     end
    end
   end
  end
  return true
 end
 if not clearScene() then fail(s,'Contact scene must be flat and clear of other local peds, vehicles and props');return end
 local function block(why)if current(s) then fail(s,why) elseif active==s then cleanup(s);active=nil end end
 report(s,'PREPARING','RUNNING','Creating two tiny private local props with collision disabled')
 for _,v in ipairs(offsets)do
  local loaded,why=load(s,k,'scene');if not loaded then block(why);return end
  if not clearScene() then block('Contact scene changed during model load');return end
  local e,why=createAt(s,{kind='prop',model=spec.model,dynamic=true},k,p,v);if not e then block(why);return end
  if not releaseClaim(s) then block('Contact model release unverified');return end
 end
 local a,b=s.entities[1],s.entities[2]
 local function scope(collider)
  if not clearScene() or a.handle==b.handle then return false end
  for i,e in ipairs({a,b})do
   if not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 or IsEntityAttached(e.handle)~=false or GetEntityCollisionDisabled(e.handle)~=not collider then return false end
   local q=GetEntityCoords(e.handle,false);local speed=GetEntitySpeed(e.handle)
   if not nearVec(q,points[i],1.4) or not finite(speed) or speed>2.5 then return false end
  end
  return true
 end
 if not scope(false) then block('Contact local identity/collision-disabled preflight failed');return end
 if type(s.ctx.track)=='function' then local good,tracked=pcall(s.ctx.track,b.handle,'prop');if good and tracked==true then s.tracked=b end end
 for _,e in ipairs({a,b})do
  if not clearScene() or not own(e) then block('Contact scene no longer safe');return end
  e.contactActive=true
  -- own vimp.cpp/trafficsync.h uses the exact typed enable flags true,true,false.
  SetEntityCollision(e.handle,true,true,false);FreezeEntityPosition(e.handle,false)
 end
 local still=0;local t=GetGameTimer()
 repeat
  if not scope(true) then block('Contact scene changed during settling');return end
  local touching=IsEntityTouchingEntity(a.handle,b.handle)
  if touching~=false then block('Contact baseline already touching or unreadable');return end
  if GetEntitySpeed(a.handle)<.08 and GetEntitySpeed(b.handle)<.08 then still=still+1 else still=0 end
  if still>=3 then break end
  Wait(50)
 until elapsed(GetGameTimer(),t)>=700
 if still<3 then block('Two stationary contact baselines not observed');return end
 local baseline=GetEntityCoords(b.handle,false);local rot=GetEntityRotation(b.handle,2)
 if not rot or not finite(rot.x) or not finite(rot.y) or not finite(rot.z) then block('Target rotation unavailable');return end
 if not scope(true) then block('Contact scope expired before stimulus');return end
 report(s,'PLAYBACK','RUNNING','Applying low-speed horizontal stimulus to one own prop; requiring actual pair touch and second prop change')
 SetEntityVelocity(a.handle,vector3(.8,0,0))
 local touch=false;local changed=false;local samples=0;t=GetGameTimer()
 repeat
  if not scope(true) then block('Contact safety bounds, clearance or identity changed');return end
  local touching=IsEntityTouchingEntity(a.handle,b.handle)
  if type(touching)~='boolean' then block('Pair contact readback unavailable');return end
  local q,r=GetEntityCoords(b.handle,false),GetEntityRotation(b.handle,2)
  if not r or not finite(r.x) or not finite(r.y) or not finite(r.z) then block('Target transform unavailable');return end
  local moved=not nearVec(q,baseline,.05) or not sameAngle(r.x,rot.x) or not sameAngle(r.y,rot.y) or not sameAngle(r.z,rot.z)
  -- Evidence must follow an observed touch; pre-contact target drift invalidates the baseline.
  if not touch and not touching and moved then block('Second prop changed before observed contact');return end
  touch=touch or touching
  if touch and moved then changed=true end
  samples=samples+1
  if touch and changed then break end
  Wait(25)
 until elapsed(GetGameTimer(),t)>=800
 -- Safely quench both before final clean-up; never leave collision enabled on error.
 for _,e in ipairs({a,b})do
  if own(e) then FreezeEntityPosition(e.handle,true);SetEntityCollision(e.handle,false,false,false) end
 end
 if not scope(false) then block('Contact shutdown readback or identity failed');return end
 a.contactActive=false;b.contactActive=false
 if not touch or not changed then block('Actual pair contact and target transform change after it were not both observed');return end
 addmetrics(s,'Pair touch','observed');addmetrics(s,'Second prop changed','observed');addmetrics(s,'Motion samples',samples)
 if cleanup(s) then addmetrics(s,'Owned cleanup','verified');report(s,'LOCAL_DONE','INCONCLUSIVE','Actual low-speed own-prop contact and second-prop displacement/rotation observed before freeze/cleanup; no deliberate map alteration, vehicle hit or remote sync claim.')
 else report(s,'BLOCKED','BLOCKED','Contact own cleanup not confirmed') end
 if active==s then active=nil end
end

-- Separate the visible/collision-disabled support probe from real physical
-- support. Never alter the floor or player. Two fresh tiny own local props,
-- one frozen above terrain, one released by gravity. Require the pair's
-- actual contact AND settled payload above terrain, not collider flags alone.
local function runPropSupport(s,spec)
 local required={'GetCurrentServerEndpoint','GetGameTimer','Wait','GetGamePool','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetGroundZFor_3dCoord','GetModelKey','IsModelValid','IsModelAPed','IsModelAnObject','GetModelDimensions','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded',
 'DoesEntityExist','GetEntityModel','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity','IsEntityAnObject','CreateObject','DeleteObject','FreezeEntityPosition','IsEntityFrozen','SetEntityCollision','GetEntityCollisionDisabled','HasCollisionLoadedAroundEntity','SetEntityCoordsNoOffset','GetEntitySpeed','GetEntityRotation','IsEntityAttached','IsEntityTouchingEntity','IsEntityVisible','GetEntityAlpha','IsEntityOnScreen','vector3'}
 local ok,why=check(required);if not ok then fail(s,why);return end
 if s.ctx.mode~='local-visual' or s.ctx.allowPropContact~=true then fail(s,'Support physics requires explicit private long-suite grant');return end
 local p,why=origin();if not p or not sceneScope(s,p) then fail(s,why or 'Private support scene required');return end
 local k=resolve(s,spec);local b=k and smallBounds(k)
 if not b or b.top-b.bottom<.25 then fail(s,'Verified small fixture with support thickness unavailable');return end
 local point=flatPoint(p,p.x+4,p.y)
 if not point then fail(s,'Flat loaded ground unavailable');return end
 local supportZ=point.z-b.bottom+.12
 local supportTop=supportZ+b.top
 local payloadZ=supportTop-b.bottom+.35
 local function clearScene()
  if not sceneScope(s,p) then return false end
  for _,v in ipairs({{'CPed',3.0},{'CVehicle',4.0},{'CObject',2.25}})do
   local pool=GetGamePool(v[1]);if type(pool)~='table' or #pool>512 then return false end
   for _,h in ipairs(pool)do
    if math.type(h)~='integer' or h<=0 then return false end
    if DoesEntityExist(h)==true then
     local ours=false;for _,e in ipairs(s.entities)do if e.handle==h and own(e) then ours=true;break end end
     if not ours then
      local at=GetEntityCoords(h,false)
      if not at or not finite(at.x) or not finite(at.y) or not finite(at.z) or nearVec(point,at,v[2]) then return false end
     end
    end
   end
  end
  return true
 end
 local function block(why)if current(s) then fail(s,why) elseif active==s then cleanup(s);active=nil end end
 if not clearScene() then block('Clear private support scene required');return end
 local function allocate(dynamic,z)
  local loaded,why=load(s,k,'scene');if not loaded then return nil,why end
  if not clearScene() then return nil,'Scene changed during model loading' end
  local e,why=createAt(s,{kind='prop',model=spec.model,dynamic=dynamic,requireFresh=true},k,p,{x=4,y=0})
  if not e then return nil,why end
  if not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 then return nil,'Own local support identity unverified' end
  SetEntityCoordsNoOffset(e.handle,vector3(point.x,point.y,z),false,false,false,-1.0)
  if not releaseClaim(s) then return nil,'Model claim release unverified' end
  return e
 end
 report(s,'PREPARING','RUNNING','Preparing the frozen collision-disabled support visual control')
 local a,why=allocate(false,supportZ);if not a then block(why);return end
 local function pos(e,z,tol)
  local at=GetEntityCoords(e.handle,false);return at and finite(at.x) and finite(at.y) and finite(at.z) and math.abs(at.x-point.x)<.18 and math.abs(at.y-point.y)<.18 and math.abs(at.z-z)<tol
 end
 local function valid(e,coll,frozen)
  return own(e) and NetworkGetNetworkIdFromEntity(e.handle)==0 and GetEntityCollisionDisabled(e.handle)==not coll and IsEntityFrozen(e.handle)==frozen and IsEntityAttached(e.handle)==false and HasCollisionLoadedAroundEntity(e.handle)==true
 end
 if not clearScene() or not valid(a,false,true) or not pos(a,supportZ,.12) then block('Frozen visual control unverified');return end
 if type(s.ctx.track)=='function' then local good,v=pcall(s.ctx.track,a.handle,'prop');if good and v==true then s.tracked=a end end
 if not visible(s,a) or not clearScene() or not valid(a,false,true) then block('Visible collision-disabled support control not observed');return end
 local d,why=allocate(true,payloadZ);if not d then block(why);return end
 if d.handle==a.handle or not clearScene() or not valid(a,false,true) or not valid(d,false,true) or not pos(d,payloadZ,.12) then block('Two distinct frozen controls not verified');return end
 local aRot,dRot=GetEntityRotation(a.handle,2),GetEntityRotation(d.handle,2)
 local function rotOK(r)return r and finite(r.x) and finite(r.y) and finite(r.z) and math.abs(r.x)<.1 and math.abs(r.y)<.1 end
 -- Bounding-box top estimates are only interpretable for upright fixtures.
 if not rotOK(aRot) or not rotOK(dRot) then block('Upright support/payload geometry unverified');return end
 if IsEntityTouchingEntity(a.handle,d.handle)~=false then block('Separated no-collision baseline unverified');return end
 for _,e in ipairs({a,d})do
  if not clearScene() or not own(e) then block('Support scene changed before enabling collision');return end
  e.contactActive=true;SetEntityCollision(e.handle,true,true,false)
 end
 if not clearScene() or not valid(a,true,true) or not valid(d,true,true) or IsEntityTouchingEntity(a.handle,d.handle)~=false then block('Enabled collision baseline not separated');return end
 report(s,'PLAYBACK','RUNNING','Releasing payload under gravity; observing actual pair contact and support above terrain')
 FreezeEntityPosition(d.handle,false)
 local peak,fall,stable,touched=0,0,0,false
 for _=1,70 do
  if not clearScene() or not valid(a,true,true) or not valid(d,true,false) or not pos(a,supportZ,.08) then block('Support scene, identity or collision changed');return end
  local at=GetEntityCoords(d.handle,false);local speed=GetEntitySpeed(d.handle);local touch=IsEntityTouchingEntity(a.handle,d.handle)
  local r=GetEntityRotation(d.handle,2)
  if not at or not finite(at.x) or not finite(at.y) or not finite(at.z) or math.abs(at.x-point.x)>.30 or math.abs(at.y-point.y)>.30 or math.abs(at.z-point.z)>2.0 or not finite(speed) or speed<0 or speed>4 or type(touch)~='boolean' or not rotOK(r) then block('Payload left safe bounds or physical readback unavailable');return end
  peak=math.max(peak,speed);fall=math.max(fall,payloadZ-at.z);touched=touched or touch
  local payloadBottom=at.z+b.bottom
  -- Real touch must be currently observed, height must be above original
  -- terrain, and landing must match support top without tunneling.
  if touch and fall>.15 and peak>.1 and speed<.10 and payloadBottom>point.z+.20 and math.abs(payloadBottom-supportTop)<.15 then stable=stable+1 else stable=0 end
  if stable>=6 then break end
  Wait(50)
 end
 if not current(s) then return end
 if stable<6 or not touched then block('Actual pair contact and six stable above-terrain support samples not both confirmed; fixture surface may not support load');return end
 addmetrics(s,'Visible non-solid control','observed');addmetrics(s,'Actual pair contact','observed');addmetrics(s,'Settled support samples',stable);addmetrics(s,'Above-terrain support',supportTop-point.z,'m');addmetrics(s,'Payload descent',fall,'m')
 if cleanup(s) then addmetrics(s,'Owned cleanup','verified');report(s,'LOCAL_DONE','INCONCLUSIVE','Visible collision-disabled frozen control, collision-enabled gravity release, actual pair touch and above-terrain settled support observed. Own fixtures removed; not remote or rendered pixel certification.')
 else report(s,'BLOCKED','BLOCKED','Own physical support cleanup incomplete') end
 if active==s then active=nil end
end

-- The exact style/modifier and six-argument entity blip call are used in the
-- project's own testdata/example/resources/playerblips/client.lua and
-- client/blips.h. Unlike coordinate blips, never update its coords manually.
local function runEntityBlip(s,spec,k)
 local p,why=origin();if not p then fail(s,why);return end
 local a=flatPoint(p,p.x+3,p.y);local b=flatPoint(p,p.x+5,p.y+1)
 if not sceneScope(s,p) or not a or not b or not clearPoint(a,1.5) or not clearPoint(b,1.5) then fail(s,'Clear private entity-blip fixture scene unavailable');return end
 local function prepare(at)
   local e,why=createAt(s,spec,k,p,{x=at.x-p.x,y=at.y-p.y})
   if not e then return nil,why end
   if not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 then return nil,'Owned local ped identity unavailable' end
   return e
 end
 local function safe(e)
   return current(s) and sceneScope(s,p) and own(e)
 end
 local function matches(e,blip)
   if not safe(e) or DoesBlipExist(blip)~=true or IsBlipAttachedToAnyEntity(blip)~=true then return false end
   local coords=GetBlipCoords(blip);local at=GetEntityCoords(e.handle,false)
   -- Attached icon height can be offset by the engine; compare actual XY
   -- following, not an invented vertical offset or same handle on other peers.
   return coords and at and finite(coords.x) and finite(coords.y) and finite(at.x) and finite(at.y)
     and (coords.x-at.x)^2+(coords.y-at.y)^2<.16
 end
 local function observe(fn)
   for i=1,30 do
     if not current(s) then return false end
     if fn() then return true end
     if i<30 then Wait(50) end
   end
   return false
 end
 local function bind(e)
   if not safe(e) then return nil,'Owned ped no longer scoped' end
   local h=BlipAddForEntity(0x811F9939,e.handle,0xEA2BE367,0,vector3(0,0,0),true)
   if math.type(h)~='integer' or h<=0 or h>2147483647 then return nil,'Entity blip creation refused' end
   s.blip=h
   if not current(s) then cleanupBlip(s);return nil,'Cancelled' end
   if SetBlipCustomName(h,'QA entity blip')~=true then return nil,'Resource-owned blip naming/refusal check failed' end
   if not observe(function()return matches(e,h)end) then return nil,'Entity blip initial attachment/coordinate readback unavailable' end
   return h
 end
 local e,reason=prepare(a);if not e then if current(s) then fail(s,reason)end;return end
 local h,why=bind(e);if not h then if current(s) then fail(s,why)end;return end
 addmetrics(s,'Entity blip attached',1)
 if type(s.ctx.track)=='function' then local ok,tracked=pcall(s.ctx.track,e.handle,e.kind);if ok and tracked==true then s.tracked=e end end
 report(s,'PLAYBACK','RUNNING','Moving only the frozen local fixture ped and observing its attached blip without setting blip coordinates...')
 local old=GetEntityCoords(e.handle,false)
 if not safe(e) or not clearPoint(b,1.5,e.handle) then fail(s,'Destination occupied or scope lost');return end
 SetEntityCoordsNoOffset(e.handle,vector3(b.x,b.y,b.z),false,false,false,-1.0)
 local moved=observe(function()
   local now=GetEntityCoords(e.handle,false)
   return safe(e) and now and old and finite(now.x) and finite(now.y) and nearVec(now,b,.5)
     and not nearVec(now,old,.8) and matches(e,h)
 end)
 if not moved then if current(s) then fail(s,'Entity moved but native blip did not show expected following readback')end;return end
 addmetrics(s,'Blip followed translation','observed')
 untrack(s,e)
 if not release(e) then fail(s,'Own ped deletion failed');return end
 s.entities={}
 -- Observe automatic disappearance when it happens. The own production
 -- playerblips resource explicitly removes a blip when its ped disappears;
 -- if the engine keeps it, perform and independently verify our own cleanup.
 local gone=observe(function()return DoesBlipExist(h)==false end)
 if not current(s) then return end
 addmetrics(s,'Blip after ped delete',gone and 'automatically absent' or 'explicit removal needed')
 if not cleanupBlip(s) then fail(s,'Owned blip cleanup could not be verified');return end
 local nextPed,err=prepare(a);if not nextPed then if current(s) then fail(s,err)end;return end
 local nextBlip,err=bind(nextPed);if not nextBlip then if current(s) then fail(s,err)end;return end
 addmetrics(s,'Recreated fixture blip',1)
 if not cleanupBlip(s) then fail(s,'Recreated blip deletion unverified');return end
 if not release(nextPed) then fail(s,'Recreated local ped deletion unverified');return end
 s.entities={}
 if not releaseClaim(s) then fail(s,'Model release call failed');return end
 addmetrics(s,'Blip generations removed',2)
 report(s,'LOCAL_DONE','INCONCLUSIVE','Two actual entity-blip generations: attachment, ped translation and coordinate following, old marker removed before recreating, new marker verified and deleted. Real map pixels and network stream-out not certified.')
 if active==s then active=nil end
end
-- Compare the exact same finite native motion recipe on two distinct own
-- appearance-resource model keys (vimp-appearance/catalog.lua). This checks
-- action/heading/rest compatibility, not skeletal joint or garment fidelity.
local function runRetarget(s)
 local models={
  {kind='ped',model='0x6B13B6B43F959856',key=0x6B13B6B43F959856},
  {kind='ped',model='0xFBF1DAE41545B75D',key=0xFBF1DAE41545B75D}
 }
 local recipe=type(QAPlaybackAdapters)=='table' and QAPlaybackAdapters.F1 and QAPlaybackAdapters.F1.privateSequence
 if type(recipe)~='table' or recipe.sequence~=true or type(recipe.action)~='function' or type(recipe.tick)~='function' then fail(s,'Verified finite local turn recipe unavailable');return end
 local required=names({'GetGameTimer','Wait','GetCurrentServerEndpoint','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords','GetGroundZFor_3dCoord',
 'IsModelValid','IsModelAPed','RequestModel','HasModelLoaded','SetModelAsNoLongerNeeded','CreatePed','DeletePed','GetEntityModel',
 'DoesEntityExist','IsEntityAPed','IsPedAPlayer','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity','SetBlockingOfNonTemporaryEvents',
 'SetEntityInvincible','FreezeEntityPosition','SetEntityCollision','GetGamePool','IsEntityVisible','IsEntityOnScreen','GetEntityAlpha'},recipe.required or {})
 local ok,why=check(required);if not ok then fail(s,why);return end
 local p,why=origin();if not p then fail(s,why);return end
 if s.ctx.mode~='local-visual' or not sceneScope(s,p) then fail(s,'Retarget comparison requires private local scene');return end
 for _,model in ipairs(models)do if not resolve(s,model)then fail(s,'One of the two verified rig model keys is unavailable in this build');return end end
 local visibleModels=0
 for i,model in ipairs(models)do
  if not sceneScope(s,p) then fail(s,'Viewer scope changed before rig '..i);return end
  local point=flatPoint(p,p.x+3,p.y)
  if not point or not clearPoint(point,1.5) then fail(s,'Retarget fixture needs a clear nearby turn point');return end
  report(s,'LOADING_MODEL','RUNNING','Loading verified rig '..i..' of 2...')
  local loaded,why=load(s,model.key,'scene');if not loaded then if current(s)then fail(s,why)end;return end
  local e,why=createAt(s,model,model.key,p,{x=3,y=0})
  if not e then if current(s) then fail(s,why)end;return end
  if not own(e) or NetworkGetNetworkIdFromEntity(e.handle)~=0 then fail(s,'Retarget rig is not an owned local ped');return end
  if not releaseClaim(s) then fail(s,'Retarget model release unverified');return end
  FreezeEntityPosition(e.handle,false)
  local c={mode='local-visual',handle=e.handle,state={},now=GetGameTimer,anchor=p,
   own=function()return current(s) and sceneScope(s,p) and own(e) end}
  if type(s.ctx.track)=='function' then local good,res=pcall(s.ctx.track,e.handle,e.kind);if good and res==true then s.tracked=e end end
  if not c.own() then fail(s,'Retarget rig scope changed');return end
  local accepted,reason=recipe.action(c)
  if accepted~=true then fail(s,'Rig '..i..' turn request blocked: '..tostring(reason));return end
  report(s,'PLAYBACK','RUNNING','Rig '..i..' executing identical finite stationary-turn recipe...')
  local done,metrics=false,nil
  local start=GetGameTimer()
  for _=1,120 do
   if not c.own() then fail(s,'Retarget rig left private scope');return end
   local yes,why,observed,finished=recipe.tick(c);metrics=observed
   if yes~=true then
    local explanation='Rig '..i..' local motion/readback failed: '..tostring(why)
    if why=='Requested heading was never reached within angular tolerance.' or why=='Turn recovery did not settle' then
     local clean=cleanup(s)
     report(s,'LOCAL_DONE',clean and 'FAIL' or 'BLOCKED',explanation..(clean and '' or '; cleanup unverified'))
     if active==s then active=nil end
    else fail(s,explanation) end
    return
   end
   if IsEntityVisible(e.handle)==true and GetEntityAlpha(e.handle)==255 and IsEntityOnScreen(e.handle)==true then c.state.sawVisible=true end
   if finished==true then done=true;break end
   if elapsed(GetGameTimer(),start)>=6000 then break end
   Wait(50)
  end
  if not done or type(metrics)~='table' then fail(s,'Rig '..i..' finite action did not reach completion');return end
  local turns,stops
  for _,v in ipairs(metrics) do
   if v.label=='Turns observed' then turns=v.value elseif v.label=='Stops observed' then stops=v.value end
  end
  if turns~=2 or stops~=2 then fail(s,'Rig '..i..' actual two-turn/rest counters unavailable');return end
  addmetrics(s,'Rig '..i..' key',('0x%016X'):format(model.key))
  addmetrics(s,'Rig '..i..' turns',turns);addmetrics(s,'Rig '..i..' rests',stops)
  if c.state.sawVisible then visibleModels=visibleModels+1 end
  untrack(s,e)
  if not release(e) then fail(s,'Retarget rig deletion unverified');return end
  s.entities={}
 end
 addmetrics(s,'Rigs with visibility flags',visibleModels);addmetrics(s,'Own rig cleanup',2)
 report(s,'LOCAL_DONE','INCONCLUSIVE','Same finite native two-turn/rest action completed on two exact distinct appearance models, with independent heading/rest readbacks and cleanup. No joint/garment/pixel fidelity or remote animation claim.')
 if active==s then active=nil end
end
-- Local generation recreation with unchanged then changed presentation state.
-- Every native write is gated by logical generation + metadata revision, not
-- numeric handles. This is not actual remote streaming or state bag reentry.
local function runStreamRecreate(s,spec)
 local ok,why=check({'GetGameTimer','Wait','GetCurrentServerEndpoint','GetGamePool','PlayerPedId','IsPedInAnyVehicle','GetEntityCoords',
  'GetGroundZFor_3dCoord','GetModelDimensions','GetModelKey','IsModelValid','IsModelAnObject','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded',
  'DoesEntityExist','GetEntityModel','IsEntityAnObject','NetworkGetEntityIsNetworked','NetworkGetNetworkIdFromEntity','CreateObject','DeleteObject',
  'FreezeEntityPosition','SetEntityCollision','GetEntityCollisionDisabled','SetEntityAlpha','GetEntityAlpha'})
 if not ok then fail(s,why);return end
 local p,problem=origin();if not p then fail(s,problem);return end
 if s.ctx.mode~='local-visual' or not sceneScope(s,p) then fail(s,'Generation fixture requires private local loopback.');return end
 local k,reason=resolve(s,spec)
 if not k or not smallBounds(k) then
  local alternative,err=discoverProp(s,k,true,.8)
  if not alternative then fail(s,'Small verified model unavailable. '..tostring(err or reason));return end
  spec=alternative;k=spec.key
 end
 if not smallBounds(k) then fail(s,'Fixture bounds unavailable or oversized');return end
 spec={kind='prop',model=spec.model,key=k,requireFresh=true}
 local meta={version=1,value=102}
 local generation=nil
 local function scoped(g)
  return generation==g and sceneScope(s,p) and own(g.entity) and GetEntityCollisionDisabled(g.entity.handle)==true and NetworkGetNetworkIdFromEntity(g.entity.handle)==0
 end
 local function apply(g,rev)
  if not g or generation~=g or rev~=meta.version or not scoped(g) then return false end
  SetEntityAlpha(g.entity.handle,meta.value,false)
  return true
 end
 local function read(g)
  if not scoped(g) then return nil end
  local a=GetEntityAlpha(g.entity.handle)
  if type(a)=='number' and a%1==0 and a>=0 and a<=255 then return a end
 end
 local function waitAlpha(g,expected,baseline)
  local t=GetGameTimer()
  repeat
   if not scoped(g) then return nil end
   local a=read(g)
   if a and a>0 and a<255 and ((expected and a==expected) or (not expected and a~=baseline)) then return a end
   Wait(50)
  until elapsed(GetGameTimer(),t)>=1200
 end
 local function createGeneration(n)
  if not sceneScope(s,p) then return nil,'Generation scope changed' end
  local loaded,err=load(s,k,'scene');if not loaded then return nil,err end
  local entity,info=createAt(s,spec,k,p,{x=3,y=0})
  if not entity then return nil,info end
  if not releaseClaim(s) then return nil,'Own model request release failed' end
  local g={number=n,entity=entity};generation=g
  if not scoped(g) or read(g)~=255 then return nil,'New generation not initially opaque/local/collision-disabled' end
  return g
 end
 local function remove(g)
  if not scoped(g) then return false end
  generation=nil;untrack(s,g.entity)
  if not release(g.entity) then return false end
  s.entities={};return true
 end
 report(s,'PREPARING','RUNNING','Preparing local metadata generation test; no remote scope change.')
 local a,err=createGeneration(1);if not a then fail(s,err);return end
 if not apply(a,1) then fail(s,'Generation A metadata request rejected');return end
 local alphaA=waitAlpha(a,nil,255);if not alphaA or not remove(a) then fail(s,'Generation A alpha or deletion unverified');return end
 local b,why=createGeneration(2);if not b then fail(s,why);return end
 if not apply(b,1) or waitAlpha(b,alphaA)~=alphaA then fail(s,'Unchanged metadata was not reconstructed on B');return end
 if apply(a,1) or read(b)~=alphaA then fail(s,'Stale generation callback accepted');return end
 meta={version=2,value=204}
 if apply(b,1) or read(b)~=alphaA or not apply(b,2) then fail(s,'Stale metadata revision callback accepted or current callback refused');return end
 local alphaB=waitAlpha(b,nil,alphaA)
 if not alphaB or not remove(b) then fail(s,'Changed metadata or B deletion unverified');return end
 local c,msg=createGeneration(3);if not c then fail(s,msg);return end
 if not apply(c,2) or waitAlpha(c,alphaB)~=alphaB then fail(s,'Latest metadata was not reconstructed on C');return end
 if apply(a,2) or apply(b,2) or apply(c,1) or read(c)~=alphaB then fail(s,'Stale generation/revision unexpectedly mutated C');return end
 if not remove(c) then fail(s,'Generation C deletion not verified');return end
 addmetrics(s,'Owned recreated generations',3);addmetrics(s,'Unchanged alpha A/B',alphaA);addmetrics(s,'Current alpha B/C',alphaB)
 addmetrics(s,'Stale callbacks refused',5);addmetrics(s,'Own deleted generations',3)
 report(s,'LOCAL_DONE','INCONCLUSIVE','Three actual owned local generations reconstructed same then updated alpha metadata, independent readbacks and stale generation/revision negative callbacks. No remote scope, network state bag or pixel certification.')
 if active==s then active=nil end
end
local function run(s)
 local mode,spec=s.route[1],s.route[2]
 if mode=='retarget-turn' then runRetarget(s);return end
 if mode=='stream-recreate' then runStreamRecreate(s,spec);return end
 if mode=='npc-group' then runNPCGroup(s);return end
 if mode=='prop-contact' then runPropContact(s,spec);return end
 if mode=='prop-support' then runPropSupport(s,spec);return end
 if mode:match('^prop%-') then runPropMechanics(s,mode,spec);return end
 if mode:match('^scene%-') then
   local ok,why=check({'GetGameTimer','Wait','IsModelValid','IsModelAnObject','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded'})
   if not ok then fail(s,why);return end
   runScene(s,mode);return
 end
 local required={'GetGameTimer','Wait','IsModelValid','IsModelAPed','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded'}
 if spec.kind=='prop' then required=names(required,'GetModelKey','IsModelAnObject') end
 if mode=='wrong-type' then required=names(required,'IsModelAnObject') end
 local entityMode=mode=='spawn' or mode=='delete' or mode=='batch' or mode=='model64' or mode=='inspect-prop' or mode=='presentation' or mode=='map-placement' or mode=='dynamic-drop' or mode=='entity-blip'
 if mode=='model64' then required=names(required,'GetEntityModelNameHash') end
 if mode=='inspect-prop' then required=names(required,{'GetEntityCollisionDisabled','IsEntityStatic','IsEntityAttached','NetworkGetNetworkIdFromEntity'}) end
 if mode=='presentation' then required=names(required,{'SetEntityAlpha','ResetEntityAlpha','GetEntityCollisionDisabled','GetCurrentServerEndpoint'}) end
 if mode=='entity-blip' then
   required=names(required,{'GetCurrentServerEndpoint','GetGamePool','NetworkGetNetworkIdFromEntity','BlipAddForEntity','IsBlipAttachedToAnyEntity','DoesBlipExist','GetBlipCoords','SetBlipCustomName','ClearBlip','SetEntityCoordsNoOffset','vector3'})
 end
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
 if (mode=='batch' or mode=='presentation' or mode=='map-placement' or mode=='dynamic-drop' or mode=='entity-blip') and s.ctx.mode~='local-visual' then fail(s,'This fixture requires the private loopback local-visual profile.');return end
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
 if mode=='entity-blip' then runEntityBlip(s,spec,k);return end
 if mode=='map-placement' then runPlacement(s,spec,k);return end
 if mode=='dynamic-drop' then runDynamicDrop(s,spec,k,bounds);return end
 if not entityMode then
   local madeClaim=s.claim~=nil
   if not releaseClaim(s) then fail(s,'Model release call failed.');return end
   addmetrics(s,'Claim issued',madeClaim and 'yes' or 'no; initially resident')
   addmetrics(s,'Own release call',madeClaim and 'accepted' or 'not needed')
   report(s,'LOCAL_DONE','INCONCLUSIVE',madeClaim and 'Model residency observed and owned request/release calls accepted. No forced eviction, visual or network assertion.' or 'Already-resident model observed; no request or release performed against another owner. No visual or network assertion.')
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

-- Finite NPC scenario operations using the existing owned local ped fixture.
-- These are actual in-place engine scenario tasks from the project's existing
-- trainer fixture list (same vetted hashes as locomotion_next.lua), not arbitrary
-- clip playback or a claim of natural/remote AI synchronization.
local npcScenarioNames={sit={0x889397D6,'ground seated'},phone={0x924F0761,'standing cellphone'},camera={0xF7356024,'cellphone camera'}}
local function npcClearAt(c,q)
 for _,entry in ipairs({{'CPed',1.35},{'CVehicle',3.0}})do
  local pool=GetGamePool(entry[1]);if type(pool)~='table' or #pool>4096 then return false end
  for _,h in ipairs(pool)do
   if math.type(h)~='integer' or h<=0 then return false end
   if h~=c.handle and DoesEntityExist(h)==true then
    local at=GetEntityCoords(h,false)
    if not at or not finite(at.x) or not finite(at.y) or not finite(at.z) or nearVec(at,q,entry[2]) then return false end
   end
  end
 end
 return true
end
local function npcScene(c)
 if not owned(c) or c.mode~='local-visual' or NetworkGetEntityIsNetworked(c.handle)~=false or IsEntityAPed(c.handle)~=true or IsPedAPlayer(c.handle)~=false then return nil end
 local ep=GetCurrentServerEndpoint();if type(ep)~='string' or not (ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$')) then return nil end
 local viewer=PlayerPedId();if viewer~=c.state.viewer or not nearVec(GetEntityCoords(viewer,false),c.state.viewerAt,1.0) then return nil end
 local q=GetEntityCoords(c.handle,false);if not nearVec(q,c.state.viewerAt,7) or not nearVec(q,c.state.anchor,2.6) then return nil end
 local ok,z=GetGroundZFor_3dCoord(q.x,q.y,q.z+1.5)
 if ok~=true or not finite(z) or math.abs(z-q.z)>1.5 then return nil end
 if not npcClearAt(c,q) then return nil end
 return q
end
local function npcStand(c)
 if not npcScene(c) then return false end
 local a=ClearPedTasks(c.handle,false,false);if a==false then return false end
 return TaskStandStill(c.handle,-1)~=false
end
local function npcStatus(c,item)
 local any=IsPedUsingAnyScenario(c.handle,true);local exact=IsPedUsingScenarioHash(c.handle,item[1]);local speed=GetEntitySpeed(c.handle)
 if type(any)~='boolean' or type(exact)~='boolean' or not finite(speed) or speed<0 then return nil end
 return any,exact,speed
end
local function npcMetrics(s)
 return {{label='Exact scenario starts',value=s.starts},{label='Observed exits',value=s.exits},
  {label='Scenario stages',value=#s.items},{label='Native walk observed',value=s.walked and 'yes' or (s.walk and 'not observed' or 'not requested')}}
end
local function npcStart(c)
 local s=c.state;local item=s.items[s.index]
 if not npcScene(c) then return false,'NPC private scope or ownership unavailable' end
 if TaskStartScenarioInPlaceHash(c.handle,item[1],-1,true,0,0.0,false)==false then return false,'Scenario request rejected' end
 s.phase='start';s.at=c.now()
 return true,'Requested exact engine scenario: '..item[2],npcMetrics(s)
end
local function npcScenarioAction(c,items,walk)
 if not owned(c) or c.mode~='local-visual' or type(c.state)~='table' then return false,'Private own NPC fixture required' end
 local s=c.state;s.viewer=PlayerPedId();s.viewerAt=GetEntityCoords(s.viewer,false);s.anchor=GetEntityCoords(c.handle,false)
 if not nearVec(s.anchor,s.viewerAt,5.5) or nearVec(s.anchor,s.viewerAt,1.5) or not npcScene(c) then return false,'Clear private scene required' end
 s.items=items;s.index=1;s.starts=0;s.exits=0;s.walk=walk;s.walked=false
 if IsPedUsingAnyScenario(c.handle,true)~=false then return false,'NPC already in a scenario' end
 if not npcStand(c) then return false,'Initial stand request rejected' end
 s.phase='initial';s.at=c.now();return true,'Observed initial standing state required',npcMetrics(s)
end
local function npcScenarioTick(c)
 local s=c.state;local q=npcScene(c);if not q then return false,'NPC scene scope or ownership changed',npcMetrics(s) end
 local now=c.now();local dt=elapsed(now,s.at);local item=s.items[s.index]
 local any,exact,speed=npcStatus(c,item);if any==nil then return false,'NPC scenario readbacks unavailable',npcMetrics(s) end
 if s.phase=='initial' then
  if not any and not exact and speed<.15 and IsPedStopped(c.handle)==true and dt>=300 then return npcStart(c) end
  if dt>=1500 then return false,'Initial standing readback missing',npcMetrics(s) end
 elseif s.phase=='start' then
  if any and exact then s.phase='hold';s.at=now;s.starts=s.starts+1;return true,'Actual requested scenario active: '..item[2],npcMetrics(s) end
  if any or exact or dt>=4500 then return false,'Expected native scenario did not start',npcMetrics(s) end
 elseif s.phase=='hold' then
  if not any or not exact then return false,'Requested scenario ended unexpectedly',npcMetrics(s) end
  if dt>=900 then if not npcStand(c) then return false,'Scenario clear rejected',npcMetrics(s) end;s.phase='exit';s.at=now end
 elseif s.phase=='exit' then
  if not any and not exact and speed<.15 and IsPedStopped(c.handle)==true then
   s.exits=s.exits+1;s.phase='rest';s.at=now;return true,'Actual scenario stop and stand witnessed',npcMetrics(s)
  end
  if dt>=2200 then return false,'Scenario clear not confirmed',npcMetrics(s) end
 elseif s.phase=='rest' then
  if any or exact or IsPedStopped(c.handle)~=true then return false,'Previous native scenario restarted or stand was lost',npcMetrics(s) end
  if dt>=450 then
   if s.index<#s.items then s.index=s.index+1;return npcStart(c) end
   if s.walk then
    -- Existing own locomotion fixture's exact TaskWalkAway(ped, entity) ABI.
    -- Inspect two forward ground points away from the stationary viewer first.
    local dx,dy=q.x-s.viewerAt.x,q.y-s.viewerAt.y;local d=math.sqrt(dx*dx+dy*dy)
    if d<1.5 then return false,'Unsafe walk direction',npcMetrics(s) end
    for _,step in ipairs({.6,1.2})do
     local x,y=q.x+dx/d*step,q.y+dy/d*step;local good,z=GetGroundZFor_3dCoord(x,y,q.z+1.5)
     if good~=true or not finite(z) or math.abs(z-q.z)>1.2 or not npcClearAt(c,{x=x,y=y,z=z}) then return false,'NPC walk path unavailable',npcMetrics(s) end
    end
    s.walkStart=q
    if TaskWalkAway(c.handle,s.viewer)==false then return false,'Native NPC walk request rejected',npcMetrics(s) end
    s.phase='walk';s.at=now;return true,'Walking away after actual scenario exit',npcMetrics(s)
   end
   return true,'Exact scenario transitions witnessed on one owned NPC; no visual/network certification.',npcMetrics(s),true
  end
 elseif s.phase=='walk' then
  if any or exact then return false,'Old scenario replayed during NPC walk',npcMetrics(s) end
  s.walked=s.walked or (not nearVec(q,s.walkStart,.15) and IsPedWalking(c.handle)==true and speed>.15)
  if dt>=1200 or not nearVec(q,s.walkStart,.85) then
   if not npcStand(c) then return false,'NPC walk stop rejected',npcMetrics(s) end
   s.phase='walk-stop';s.at=now
  end
 elseif s.phase=='walk-stop' then
  if dt>=350 and not any and not exact and IsPedStopped(c.handle)==true and speed<.15 then
   if not s.walked then return false,'NPC gait and movement were not observed',npcMetrics(s) end
   return true,'Standing, seated exact scenario, exit, actual walk and rest witnessed; owner transfer/rejoin untested.',npcMetrics(s),true
  end
  if dt>=1500 then return false,'NPC walk stop not observed',npcMetrics(s) end
 else return false,'Invalid NPC scenario phase',npcMetrics(s) end
 return true,nil,npcMetrics(s)
end
local function npcScenarioAdapter(id,itemIds,walk,description)
 local items={} for _,id in ipairs(itemIds)do items[#items+1]=npcScenarioNames[id] end
 local required={'PlayerPedId','GetCurrentServerEndpoint','NetworkGetEntityIsNetworked','IsEntityAPed','IsPedAPlayer','GetEntityCoords','GetGroundZFor_3dCoord','GetGamePool','DoesEntityExist',
  'ClearPedTasks','TaskStandStill','TaskStartScenarioInPlaceHash','IsPedUsingAnyScenario','IsPedUsingScenarioHash','IsPedStopped','GetEntitySpeed'}
 if walk then required=names(required,{'TaskWalkAway','IsPedWalking'})end
 QAAppearanceAdapters[id]={required=required,description=description,coverage='partial',privateOnly=true,sequence=true,tickMs=100,
  action=function(c)return npcScenarioAction(c,items,walk)end,tick=npcScenarioTick}
end
npcScenarioAdapter('N4',{'sit','phone'},false,'Finite owned NPC ground seated and standing cellphone scenarios; exact start/stop flags only.')
npcScenarioAdapter('QA.EXTRA.NPC.SCENARIO',{'sit'},true,'Finite owned NPC stand/seated/exit/walk/rest with exact native readbacks and bounded path.')
npcScenarioAdapter('QA.EXTRA.GESTURE.NATURAL',{'sit'},false,'Actual engine seated scenario and natural task exit; no arbitrary animation clip or point/bench claim.')
npcScenarioAdapter('QA.EXTRA.ACTION.DEVICE',{'phone','camera'},false,'Actual engine phone and cellphone-camera scenario flags and exits; device prop, audio, light and network not certified.')
