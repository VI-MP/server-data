-- Explicit operator-controlled private-lab shared object execution + observation.
-- Shared objects are client-managed in the documented VI:MP build.
QAPrivateProp={}
local P=QAPrivateProp
local current
local function int(v) return math.type(v)=='integer' and v>0 end
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<100000 end
local function pos(p) return p and finite(p.x) and finite(p.y) and finite(p.z) end
local function dist(a,b) return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 end
-- The documented game transform uses radians, rotation order 2 (propshare.h).
local function angleNear(a,b)
 return finite(a) and finite(b) and math.abs((a-b+math.pi)%(2*math.pi)-math.pi)<=0.10
end
local function sameRotation(q,ref)
 return pos(q) and angleNear(q.x,ref.rx) and angleNear(q.y,ref.ry) and angleNear(q.z,ref.rz)
end
local function elapsed(t) return (GetGameTimer()-t)&0xffffffff end
local function alive(s) return current==s and s.ctx.current()==true end
local function localSession(s) return s.ctx.sessionCurrent()==true end
local function loopback()
 local ep=GetCurrentServerEndpoint()
 return type(ep)=='string' and (ep:match('^127%.0%.0%.1:%d+$') or ep:match('^%[::1%]:%d+$'))~=nil
end
local function required(list)
 for _,n in ipairs(list) do if type(_ENV[n])~='function' then return false,n end end
 return true
end
local common={'CreateThread','Wait','GetGameTimer','GetCurrentServerEndpoint','PlayerPedId','GetEntityCoords','DoesEntityExist',
 'IsEntityAnObject','GetEntityModel','GetEntityRotation','NetworkGetNetworkIdFromEntity','NetworkGetEntityFromNetworkId','NetworkGetEntityIsNetworked'}
local ownerReq={'RequestModel','HasModelLoaded','SetModelAsNoLongerNeeded',
 'CreateObject','DeleteObject','NetworkHasControlOfEntity','GetGroundZFor_3dCoord','IsPedInAnyVehicle'}
local observerReq={'GetGamePool'}
local function releaseModel(s)
 if not s.claim then return true end
 local key=s.claim;s.claim=nil
 return pcall(SetModelAsNoLongerNeeded,key)
end
local function matching(h,k)
 return int(h) and DoesEntityExist(h)==true and IsEntityAnObject(h)==true and GetEntityModel(h)==k
end
local function own(s,e)
 if not localSession(s) or not matching(e.h,e.key) or NetworkHasControlOfEntity(e.h)~=true then return false end
 local net=NetworkGetNetworkIdFromEntity(e.h)
 if not e.shared then return net==0 and NetworkGetEntityIsNetworked(e.h)==false end
 -- A newly returned shared fixture can legitimately await its network id.
 -- Once id assigned, never delete an entity that has become a different net id/handle.
 if e.net then return net==e.net and NetworkGetEntityIsNetworked(e.h)==true and NetworkGetEntityFromNetworkId(e.net)==e.h end
 if int(net) then return NetworkGetEntityIsNetworked(e.h)==true and NetworkGetEntityFromNetworkId(net)==e.h end
 return net==0 and NetworkGetEntityIsNetworked(e.h)==false
end
local function remove(s,e)
 if not e or not own(s,e) then return false end
 local ok=pcall(DeleteObject,e.h)
 if not ok then return false end
 local start=GetGameTimer()
 while localSession(s) and DoesEntityExist(e.h)==true and elapsed(start)<3000 do
    if not own(s,e) then return false end
    Wait(50)
 end
 return localSession(s) and DoesEntityExist(e.h)==false
end
local function cleanup(s)
 local good=releaseModel(s)
 if s.entity then
   local e=s.entity;s.entity=nil
   local ok,removed=pcall(remove,s,e)
   good=good and ok and removed==true
 end
 return good
end
local function send(s,phase,payload)
 if alive(s) then s.ctx.report(phase,payload or {}) end
end
local function finish(s,phase,reason)
 local cleaned=cleanup(s)
 if not cleaned then reason=reason..' Cleanup could not be verified; discard isolated scene.';print('[qa-private-prop] '..reason) end
 send(s,phase,{reason=reason,cleanup=cleaned})
 if current==s then current=nil end
end
function P.cancel()
 if current then current.cancelled=true end -- worker handles cleanup even after selection invalidated
end
function P.busy()return current~=nil end
local function coordinateOrigin()
 local p=PlayerPedId()
 if IsPedInAnyVehicle(p,false)~=false then return nil end
 local q=GetEntityCoords(p,false);if not pos(q) then return nil end
 local x,y=q.x+3,q.y
 local found,z=GetGroundZFor_3dCoord(x,y,q.z+1.5)
 if found~=true or not finite(z) or math.abs(z-q.z)>1.5 then return nil end
 return {x=x,y=y,z=z}
end
local function create(s,key,name,p,shared)
 local ok,h=pcall(CreateObject,name,p.x,p.y,p.z,shared,false,false)
 if not ok or not matching(h,key) then return nil,'Entity creation/type readback failed.' end
 local e={h=h,key=key,shared=shared}
 s.entity=e
 if not own(s,e) then return nil,'New fixture control/network identity not confirmed.' end
 return e
end
-- Trusted fixture may contain an exact integer model key recorded from the
-- private inspector readback. Never use an invented/rounded key or accept
-- arbitrary values from the network payload in place of local fixture config.
local function approvedModel(fixture)
 if type(fixture)~='table' or fixture.kind~='prop' then return nil end
 local arg,key
 if fixture.modelKey~=nil then
   if fixture.model~=nil or math.type(fixture.modelKey)~='integer' or fixture.modelKey==0 then return nil end
   key=fixture.modelKey;arg=key
 elseif type(fixture.model)=='string' and #fixture.model>0 and type(GetModelKey)=='function' then
   key=GetModelKey(fixture.model);arg=fixture.model
 end
 if math.type(key)~='integer' or key==0 or type(IsModelValid)~='function' or type(IsModelAnObject)~='function'
    or IsModelValid(key)~=true or IsModelAnObject(key)~=true then return nil end
 return key,arg
end
local function owner(s,fixture,case)
 local ok,why=required(ownerReq);if not ok then finish(s,'blocked','Missing capability '..why);return end
 local key,model=approvedModel(fixture)
 if not key then finish(s,'blocked','Approved prop fixture unavailable/incompatible.');return end
 local resident=HasModelLoaded(key)
 if resident~=true then
   if resident~=false then finish(s,'blocked','Residency probe unavailable.');return end
   s.claim=key;RequestModel(key)
   local t=GetGameTimer()
   while alive(s) and not s.cancelled and elapsed(t)<6000 and HasModelLoaded(key)~=true do Wait(50) end
   if not alive(s) or s.cancelled then finish(s,'blocked','Run cancelled while loading.');return end
   if HasModelLoaded(key)~=true then finish(s,'blocked','Prop model did not become resident.');return end
 end
 local p=coordinateOrigin();if not p then finish(s,'blocked','Move to loaded flat clear ground, on foot.');return end
 if case=='QA.CLIENT.ENTITY.NETID.PROP' then
   local e,err=create(s,key,model,p,false)
   if not e then finish(s,'blocked',err);return end
   if NetworkGetNetworkIdFromEntity(e.h)~=0 or NetworkGetEntityIsNetworked(e.h)~=false then finish(s,'blocked','Local negative control has unexpected network ID.');return end
   if not remove(s,e) then finish(s,'blocked','Local negative control deletion not verified.');return end
   s.entity=nil;s.localNegative=true
 end
 if not alive(s) or s.cancelled then finish(s,'blocked','Run cancelled before shared spawn.');return end
 local e,err=create(s,key,model,p,true);if not e then finish(s,'blocked',err);return end
 if not releaseModel(s) then finish(s,'blocked','Model release could not be verified.');return end
 local t=GetGameTimer()
 while alive(s) and not s.cancelled and elapsed(t)<8000 and own(s,e) do
   local net=NetworkGetNetworkIdFromEntity(e.h)
   if int(net) and NetworkGetEntityIsNetworked(e.h)==true and NetworkGetEntityFromNetworkId(net)==e.h then e.net=net;break end
   Wait(50)
 end
 if not alive(s) or s.cancelled or not e.net or not own(s,e) then finish(s,'blocked','Shared ID/control not confirmed.');return end
 local q=GetEntityCoords(e.h,false);local rot=GetEntityRotation(e.h,2)
 if not pos(q) or not pos(rot) then finish(s,'blocked','Shared prop transform unavailable.');return end
 send(s,'created',{net=e.net,model=('0x%016X'):format(key),x=q.x,y=q.y,z=q.z,rx=rot.x,ry=rot.y,rz=rot.z,localNegative=s.localNegative==true})
 local wait=GetGameTimer()
 while alive(s) and not s.cancelled and not s.deleteRequested and elapsed(wait)<240000 do
   if not own(s,e) then finish(s,'blocked','Shared fixture ownership lost.');return end
   local viewer=GetEntityCoords(PlayerPedId(),false);local ep=GetEntityCoords(e.h,false)
   if not pos(viewer) or not pos(ep) or dist(viewer,ep)>100 then finish(s,'blocked','Owner left 10m fixture range.');return end
   Wait(250)
 end
 if not alive(s) or s.cancelled or not s.deleteRequested then finish(s,'blocked','Run cancelled or expired.');return end
 local clean=remove(s,e)
 if clean then s.entity=nil;send(s,'deleted',{net=e.net,cleanup=true})
 else finish(s,'blocked','Owner delete was not confirmed.');return end
 if current==s then current=nil end
end
local function nearRef(ref)
 local p=GetEntityCoords(PlayerPedId(),false)
 return pos(p) and dist(p,ref)<=100
end
local function lookup(ref)
 local h=NetworkGetEntityFromNetworkId(ref.net)
 if h==0 then return 'absent' end
 if not matching(h,ref.key) or NetworkGetNetworkIdFromEntity(h)~=ref.net or NetworkGetEntityIsNetworked(h)~=true then return 'mismatch' end
 local q=GetEntityCoords(h,false)
 if not pos(q) or dist(q,ref)>1.0 or not sameRotation(GetEntityRotation(h,2),ref) then return 'mismatch' end
 local count=0
 local pool=GetGamePool('CObject')
 if type(pool)~='table' then return 'unavailable' end
 for _,v in ipairs(pool) do
   if int(v) and DoesEntityExist(v)==true and NetworkGetNetworkIdFromEntity(v)==ref.net then count=count+1 end
 end
 return count==1 and 'one' or 'mismatch'
end
local function observe(s,fixture)
 local ok,why=required(observerReq);if not ok then finish(s,'blocked','Missing observer capability '..why);return end
 local t=GetGameTimer()
 while alive(s) and not s.cancelled and not s.reference and elapsed(t)<240000 do Wait(100) end
 if not alive(s) or s.cancelled or not s.reference then finish(s,'blocked','Observer reference unavailable.');return end
 local ref=s.reference
 if approvedModel(fixture)~=ref.key then finish(s,'blocked','Observer local approved model differs from owner reference.');return end
 t=GetGameTimer();local consecutive=0
 while alive(s) and not s.cancelled and elapsed(t)<12000 do
   if nearRef(ref) and lookup(ref)=='one' then consecutive=consecutive+1;if consecutive>=3 then break end
   else consecutive=0 end
   Wait(250)
 end
 if not alive(s) or s.cancelled or consecutive<3 then finish(s,'blocked','Observer did not confirm one matching model/ID/position/rotation while in range.');return end
 send(s,'observed',{net=ref.net,matchingSamples=consecutive})
 t=GetGameTimer()
 while alive(s) and not s.cancelled and not s.deleteRequested and elapsed(t)<20000 do
   if not nearRef(ref) then finish(s,'blocked','Observer left 10m fixture range before deletion.');return end
   Wait(100)
 end
 if not alive(s) or s.cancelled or not s.deleteRequested then finish(s,'blocked','Delete coordination timed out.');return end
 consecutive=0;t=GetGameTimer()
 while alive(s) and not s.cancelled and elapsed(t)<12000 do
    if not nearRef(ref) then finish(s,'blocked','Observer left 10m range; absence not deletion evidence.');return end
    if lookup(ref)=='absent' then consecutive=consecutive+1;if consecutive>=3 then break end else consecutive=0 end
    Wait(250)
 end
 if not alive(s) or s.cancelled or consecutive<3 then finish(s,'blocked','Observer removal not confirmed.');return end
 send(s,'absent',{net=ref.net,absenceSamples=consecutive})
 if current==s then current=nil end
end
function P.supports(case)
 return case=='QA.PROP.SHARED.SPAWN' or case=='QA.PROP.SHARED.DELETE' or
 case=='QA.PROP.SHARED.LATEJOIN' or case=='QA.CLIENT.ENTITY.NETID.PROP'
end
function P.start(case,role,ctx,fixture)
 if not P.supports(case) or (role~='owner' and role~='observer') or type(ctx)~='table' or type(ctx.report)~='function' then return false end
 if current or ctx.mode~='local-visual' or ctx.privateSceneConfirmed~=true or type(ctx.current)~='function' or type(ctx.sessionCurrent)~='function' then
   ctx.report('blocked',{reason='Private loopback scene confirmation required, or prior run still active.'});return true
 end
 local ok,why=required(common);if not ok then ctx.report('blocked',{reason='Missing capability '..why});return true end
 if not loopback() or not ctx.current() or not ctx.sessionCurrent() then ctx.report('blocked',{reason='Private loopback session unavailable.'});return true end
 local s={ctx=ctx,role=role};current=s
 CreateThread(function()
   local good,err=pcall(function() if role=='owner' then owner(s,fixture,case) else observe(s,fixture) end end)
   if not good then print('[qa-private-prop] '..tostring(err));finish(s,'blocked','Shared prop native failed.') end
 end)
 return true
end
function P.reference(ref)
 local s=current
 if not s or s.role~='observer' or s.reference or type(ref)~='table' or not int(ref.net) or ref.net>2147483647 or
    type(ref.model)~='string' or #ref.model~=18 or not ref.model:match('^0x[%x]+$') or not pos(ref) or not finite(ref.rx) or not finite(ref.ry) or not finite(ref.rz) then return false end
 local key=tonumber(ref.model);if math.type(key)~='integer' or key==0 then return false end
 s.reference={net=ref.net,key=key,x=ref.x,y=ref.y,z=ref.z,rx=ref.rx,ry=ref.ry,rz=ref.rz};return true
end
function P.delete()
 if current then current.deleteRequested=true;return true end
 return false
end
