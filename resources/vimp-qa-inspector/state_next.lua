-- Safe client/world/lifecycle readback adapters. All fixture object handles come from a trusted runner ledger.
-- No public server commands, no player teleport/model changes, no door lock manipulation, no gameplay generation.
QANextState={}
local A=QANextState
local routes={}
local inspectorIds={['P1']=true,['P4']=true,['R2']=true,['R3']=true,['Q7']=true,['QA.EXTRA.STATE.MODEL-IN-ACTION']=true,['QA.EXTRA.STATE.RESPAWN']=true,['QA.EXTRA.INTERIOR.THRESHOLD']=true,['QA.EXTRA.INTERIOR.STACKED']=true,['QA.EXTRA.WORLD.TIME-WEATHER']=true,['QA.EXTRA.WORLD.WEATHER-EFFECT']=true,['QA.EXTRA.FLOW.BUCKET-INTERIOR']=true,['QA.CLIENT.COLLISION.LOAD']=true,['QA.CLIENT.STORAGE.KVP']=true,['QA.EXT.VISE.DATA.STATS']=true,['QA.CLIENT.EVENTS']=true,['QA.EXT.TRAINER.TIME.PAUSE']=true,['QA.EXT.TRAINER.WEATHER.TRANSITION']=true}
function A.inspectorSupports(id) return inspectorIds[id]==true and routes[id]~=nil end
A.routes=routes
local function add(id,kind,probe,requirements,limitations)
 assert(not routes[id],id)
 routes[id]={id=id,kind=kind,probe=probe,requirements=requirements,limitations=limitations}
end
local function r(e,n,...)
 if type(e[n])~='function' then return nil end
 local ok,a,b,c=pcall(e[n],...);if ok then return a,b,c end
end
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<1e13 end
local function num(v,min,max)if finite(v) and v>=min and v<=max then return v end end
local function int(v,min,max)if finite(v) and v%1==0 and v>=min and v<=max then return v end end
local function bool(v)if type(v)=='boolean' then return v end end
local function str(v,max)if type(v)=='string' and #v<=max then return v end end
local function hex64(v)
 if type(v)=='number' and math.type(v)=='integer' and v~=0 then return ('0x%016X'):format(v) end
end
local function vec(v)
 local ok,x,y,z=pcall(function()return v.x,v.y,v.z end)
 if ok and num(x,-100000,100000) and num(y,-100000,100000) and num(z,-100000,100000) then return {x=x,y=y,z=z} end
end
local function verdict(id,status,message,fields,d)
 local n=0;local metrics={};local seen={};local values=fields or {}
 -- Deterministic and case-relevant: the UI is bounded and must not drop the state transition on table iteration order.
 local primary={interior={'crossedThreshold','inside','interiorLocal','roomRaw','ready','positionZ','heightDelta'},
  life={'deathStateChanged','positionDelta','dead','localPlayerDead','health','inVehicle','inWater','inAir','modelChanged'},
  modelAssign={'modelChanged','modelChangeState','model','dead','positionDelta'},
  wanted={'wantedChanged','wantedRaw','arrestRaw'}, frame={'frameSeconds','framesObserved','frameCounter'},
  world={'clockDelta','clockSeconds','weatherChanged','prevWeather','nextWeather','rain','wind'},
  clock={'clockDelta','clockSeconds','hour','minute','second'},weather={'weatherChanged','prevWeather','nextWeather','rain','wind','snow'},
  collisionLoad={'requested','loaded','polls'}}
 local function append(k,v)
  if not seen[k] and #metrics<8 and (type(v)=='string' or type(v)=='number' or type(v)=='boolean') then
   seen[k]=true;metrics[#metrics+1]={label=k,value=type(v)=='boolean' and tostring(v) or v,unit=''}
  end
 end
 local keys={};for k in pairs(values)do n=n+1;keys[#keys+1]=k end;table.sort(keys)
 for _,k in ipairs(primary[d and d.probe] or {})do append(k,values[k])end
 for _,k in ipairs(keys)do append(k,values[k])end
 return {caseId=id,status=status,message=message,fields=fields or {},observed=n,metrics=metrics,kind=d and d.kind,probe=d and d.probe,requirements=d and d.requirements,limitations=d and d.limitations}
end
local function current(c)
 if type(c)~='table' or c.lab~=true or c.authorized~=true or c.scopeVerified~=true or type(c.current)~='function' then return false end
 local ok,v=pcall(c.current);return ok and v==true
end
local function viewer(c,e)
 local h=r(e,'PlayerPedId')
 if not int(h,1,2147483647) or r(e,'DoesEntityExist',h)~=true or r(e,'IsEntityAPed',h)~=true or r(e,'IsPedAPlayer',h)~=true then return nil end
 return h
end
local function owned(c,e,spec)
 -- A caller's positive ledger assertion is mandatory in addition to fresh handle/model checks.
 -- Shared fixtures must be explicit approved observation handles; no world scans.
 if type(spec)~='table' or not int(spec.handle,1,2147483647) or not hex64(spec.modelKey) or type(c.ownsFixture)~='function' then return nil end
 local h=spec.handle
 local ok,v=pcall(c.ownsFixture,spec);if not ok or v~=true then return nil end
 local exists=r(e,'DoesEntityExist',h)
 if exists==false then return nil,'absent' end
 if exists~=true or r(e,'GetEntityModel',h)~=spec.modelKey then return nil,'identity_changed' end
 local k=spec.kind
 if (k=='object' or k=='door') and r(e,'IsEntityAnObject',h)~=true then return nil,'wrong_kind'
 elseif k=='ped' and (r(e,'IsEntityAPed',h)~=true or r(e,'IsPedAPlayer',h)~=false) then return nil,'wrong_kind'
 elseif k=='vehicle' and r(e,'IsEntityAVehicle',h)~=true then return nil,'wrong_kind'
 elseif k~='object' and k~='door' and k~='ped' and k~='vehicle' then return nil,'wrong_kind' end
 if spec.shared==false and r(e,'NetworkGetEntityIsNetworked',h)~=false then return nil,'no_longer_local' end
 return h
end
local function sampleEntity(e,h)
 return {model=hex64(r(e,'GetEntityModel',h)),position=vec(r(e,'GetEntityCoords',h,false)),rotation=vec(r(e,'GetEntityRotation',h,2)),
 speed=num(r(e,'GetEntitySpeed',h),0,1000),visible=bool(r(e,'IsEntityVisible',h)),alpha=int(r(e,'GetEntityAlpha',h),0,255),
 collisionDisabled=bool(r(e,'GetEntityCollisionDisabled',h)),collisionLoaded=bool(r(e,'HasCollisionLoadedAroundEntity',h)),
 waitingCollision=bool(r(e,'IsEntityWaitingForWorldCollision',h)),static=bool(r(e,'IsEntityStatic',h)),
 networked=bool(r(e,'NetworkGetEntityIsNetworked',h)),netId=int(r(e,'NetworkGetNetworkIdFromEntity',h),0,65535)}
end
local function interior(e,h)
 local out={interiorLocal=int(r(e,'GetInteriorFromEntity',h),0,2147483647),roomRaw=int(r(e,'GetRoomKeyFromEntity',h),-2147483648,4294967295),position=vec(r(e,'GetEntityCoords',h,false))}
 if out.interiorLocal~=nil then
  out.inside=out.interiorLocal~=0
  if out.inside then out.ready=bool(r(e,'IsInteriorReady',out.interiorLocal))end
 end
 return out
end
local function playerLife(e,h)
 local p=r(e,'PlayerId')
 local v=r(e,'GetVehiclePedIsIn',h,false)
 local out={model=hex64(r(e,'GetEntityModel',h)),position=vec(r(e,'GetEntityCoords',h,false)),
  health=int(r(e,'GetEntityHealth',h),0,100000),dead=bool(r(e,'IsEntityDead',h)),
  inWater=bool(r(e,'IsEntityInWater',h)),inAir=bool(r(e,'IsEntityInAir',h)),screenFadedOut=bool(r(e,'IsScreenFadedOut')),
  modelChangeState=int(r(e,'GetPlayerModelChangeState'),-1,2)}
 if int(p,0,2147483647)then out.localPlayerDead=bool(r(e,'IsPlayerDead',p))end
 if int(v,0,2147483647) then out.inVehicle=v~=0;if v~=0 then out.vehicleModel=hex64(r(e,'GetEntityModel',v));out.vehicleNetId=int(r(e,'NetworkGetNetworkIdFromEntity',v),0,65535)end end
 return out
end
local function world(e)
 local h=int(r(e,'GetClockHours'),0,23)
 local m=int(r(e,'GetClockMinutes'),0,59)
 local s=int(r(e,'GetClockSeconds'),0,59)
 local out={hour=h,minute=m,second=s,prevWeather=int(r(e,'GetPrevWeatherTypeHashName'),-2147483648,4294967295),
 nextWeather=int(r(e,'GetNextWeatherTypeHashName'),-2147483648,4294967295),
 rain=num(r(e,'GetRainLevel'),0,100),snow=num(r(e,'GetSnowLevel'),0,100),wind=num(r(e,'GetWindSpeed'),0,1000)}
 if h~=nil and m~=nil and s~=nil then out.clockSeconds=h*3600+m*60+s end
 return out
end
local function obj(c,e,h,d)
 local a=sampleEntity(e,h)
 a.attached=bool(r(e,'IsEntityAttached',h))
 if a.attached==true then
  -- Do NOT query properties of the returned parent until it passes a separate ledger check.
  local ph=r(e,'GetEntityAttachedTo',h)
  a.parentAuthorized=false
  if c.parentFixture then
   local known=owned(c,e,c.parentFixture)
   if known and known==ph then
    a.parentAuthorized=true;a.parentModel=hex64(r(e,'GetEntityModel',known))
    local p=vec(r(e,'GetEntityCoords',known,false));local q=a.position
    if p and q then a.relativeOffset={x=q.x-p.x,y=q.y-p.y,z=q.z-p.z}end
   end
  end
 elseif a.attached==false then a.parentAuthorized=false end
 return a
end
local function door(e,h)
 local a,b,c=r(e,'VimpBuildingDoor',h,'read')
 return {doorId=hex64(a),locked=bool(b),openRatio=num(c,0,1.01)}
end
local function bagValue(e,bag,key)
 if type(key)~='string' or not key:match('^vimpqa:[%w_%-]+$') or #key>96 then return nil,nil end
 local present=r(e,'StateBagHasKey',bag,key)
 if type(present)~='boolean' then return nil,nil end
 local val=nil
 if present then
  local raw=r(e,'GetStateBagValue',bag,key)
  if type(raw)=='boolean' or finite(raw) or type(raw)=='string' and #raw<=96 then val=raw end
 end
 return present,val
end
local function entityBag(c,e,h)
 local name=r(e,'GetEntityStateBagNameFromHandle',h)
 local out={}
 if type(name)=='string' then
  local n=name:match('^entity:(%d+)$');n=tonumber(n)
  if int(n,1,65535) then
   out.hasCanonicalBag=true;out.bagNetId=int(r(e,'GetEntityFromStateBagName',name),0,65535)
   local mapped=int(r(e,'GetEntityHandleFromStateBagName',name),0,2147483647)
   if mapped~=nil then out.liveMapping=mapped==h end
   out.keyPresent,out.keyValue=bagValue(e,name,c.qaKey)
  end
 elseif name==nil and type(e.GetEntityStateBagNameFromHandle)=='function' and r(e,'NetworkGetEntityIsNetworked',h)==false then out.hasCanonicalBag=false end
 return out
end
local function playerBag(c,e,h)
 local pid=r(e,'PlayerId')
 local n=int(r(e,'GetPlayerServerId',pid),1,65535)
 if not n then return {} end
 local name='player:'..n
 local mapped=int(r(e,'GetPlayerFromStateBagName',name),0,65535)
 local out={bagSelfMatches=mapped~=nil and mapped==n or nil}
 if mapped==0 then out.bagSelfMatches=false end
 out.keyPresent,out.keyValue=bagValue(e,name,c.qaKey)
 return out
end
local function readModel(e,h)
 local k=r(e,'GetEntityModel',h);local v=hex64(k)
 local out={model=v}
 if v then
  local ok,round=pcall(tonumber,v)
  out.luaRoundtrip=ok and math.type(round)=='integer' and round==k
  out.aboveJsSafeInteger=k>9007199254740991 or k< -9007199254740991
 end
 return out
end
local function coverageFields(id,f)
 local d=routes[id]
 -- Do not count incidental identity as meaningful support when the requested probe itself is unavailable.
 local evidence=false
 if d.probe=='interior' then evidence=f.inside~=nil or f.roomRaw~=nil
 elseif d.probe=='life' then evidence=f.dead~=nil or f.modelChangeState~=nil
 elseif d.probe=='model' then evidence=f.luaRoundtrip~=nil
 elseif d.probe=='door' then evidence=f.doorId~=nil and f.locked~=nil and f.openRatio~=nil
 elseif d.probe=='world' then evidence=f.clockSeconds~=nil or f.prevWeather~=nil or f.rain~=nil
 elseif d.probe=='weather' then evidence=f.prevWeather~=nil or f.nextWeather~=nil or f.rain~=nil or f.wind~=nil
 elseif d.probe=='clock' then evidence=f.clockSeconds~=nil
 elseif d.probe=='wanted' then evidence=f.wantedRaw~=nil
 elseif d.probe=='props' then evidence=f.model~=nil and (f.visible~=nil or f.position~=nil or f.networked~=nil)
 elseif d.probe=='attachment' then evidence=f.attached~=nil
 elseif d.probe=='presentation' then evidence=f.alpha~=nil and f.collisionDisabled~=nil
 elseif d.probe=='collision' then evidence=f.collisionLoaded~=nil or f.waitingCollision~=nil or f.collisionDisabled~=nil
 elseif d.probe=='support' then evidence=f.touching~=nil and f.collisionDisabled~=nil
 elseif d.probe=='entityBag' then evidence=f.hasCanonicalBag~=nil
 elseif d.probe=='playerBag' then evidence=f.keyPresent~=nil
 elseif d.probe=='frame' then evidence=f.frameSeconds~=nil
 elseif d.probe=='lifecycle' then evidence=f.fixtureAbsent~=nil
 elseif d.probe=='modelAssign' then evidence=f.modelChangeState~=nil
 end
 return evidence
end
-- Actual descriptor list; all remain partial or guided, never full certification.
add('F16','player','interior','Enter/exit authorized accessible interior; compare before/after and second client','Interior handle is client-local; room and render separate')
add('W7','door','door','Explicit approved building-door fixture; operator changes naturally then reads','Read only local native, not replicated state')
add('P1','player','wanted','Observe local game wanted indicator; no crime stimulus generated','Raw wanted getter with declared entity argument; no cross-player star or response certification')
add('P4','player','wanted','Observe existing local wanted level clear/arrest state naturally','No police behavior forced; arrest raw state informational')
add('R2','player','life','Observe existing voluntary game death scenario and vehicle/water/air context','Never kills or revives player')
add('R3','player','life','Record before/after voluntary respawn, model and coordinates','No forced respawn; compare snapshots across actual event')
add('QA.MODEL.PLAYER.ASSIGN','player','modelAssign','Operator makes authorized model assignment; read declared state and actual model key','Module never changes player model')
add('QA.PERF.VIEWER','player','frame','Record frame time/count locally while one approved fixture is visible','Frame time != first image or remote render')
add('Q7','player','frame','Observe receiver under requested FPS profile; do not throttle process','Local measurements only; no induced load')
add('QA.EXTRA.STATE.MODEL-IN-ACTION','player','modelAssign','Read change state and actual model before/during/after existing authorized transition','No forced target change; motion/appearance visual')
add('QA.EXTRA.STATE.RESPAWN','player','life','Observe actor reappearance, model, health, actual position and fade flags','No cleanup inference from position; separate controls manual')
add('QA.EXTRA.PROP.DYNAMIC','object','props','Own disposable prop, manually stimulate inert movement then compare samples','Position/static/collision readback; not physics equality')
add('QA.EXTRA.PROP.COMPOUND','object','attachment','Fixture prop and separate approved parent; observe attachment and offset','No arbitrary reparent; never inspect foreign parent')
add('QA.EXTRA.PROP.LIFECYCLE','object','lifecycle','Record owned prop exists then disappears after own fixture cleanup','Local presence only; no network identity proof')
add('QA.EXTRA.INTERIOR.THRESHOLD','player','interior','Natural doorway crossing; repeat both consented clients','Read local interior/room key; no forced streaming')
add('QA.EXTRA.INTERIOR.STACKED','player','interior','Compare actual floor, room hash, coordinates; bucket separately server-side','Bucket and room are independent; local IDs not cross-client equality')
add('QA.EXTRA.WORLD.DOOR-STATE','door','door','Approved door read local while operator changes naturally','No lock bypass or mutation')
add('QA.EXTRA.WORLD.TIME-WEATHER','world','world','Operator applies QA world clock/weather A→B→A; read snapshots per client','Weather render/phase and server config separate')
add('QA.EXTRA.WORLD.WEATHER-EFFECT','world','weather','Observe declared climate, rain/snow/wind readbacks','Scalar/hash observations not particle render')
add('QA.EXTRA.FLOW.BUCKET-INTERIOR','player','interior','Natural scene entry/exit; separately supply server bucket trace','No bucket setter or third-player claim')
add('QA.CLIENT.COLLISION.LOAD','player','collisionLoad','Request collision at current own player position, poll documented loaded predicates','No teleport, does not test physical contact')
add('QA.CLIENT.COLLISION.SUPPORT','object','support','Local disposable prop and own viewer touching/not touching; inspect collision flag','Contact boolean not support or visual proof')
add('QA.CLIENT.COLLISION.DYNAMIC','object','props','Owned prop moved naturally; sample pose/speed/collision','Readbacks not remote collider confirmation')
add('QA.CLIENT.STATE.ENTITY','fixture','entityBag','Explicit current shared fixture mapping and approved vimpqa key; resolve canonical bag anew','No stale-handle caching, callback ordering belongs to runner')
add('QA.CLIENT.STATE.PLAYER','player','playerBag','Read explicitly approved existing vimpqa key on local player bag','No arbitrary bag write or access to other identities')
add('QA.CLIENT.MODEL64','player','model','Native model key; fixed hex and exact Lua roundtrip','JS/C# roundtrip not certified')
add('QA.CLIENT.ENTITY.NETID.PROP','object','entityBag','Registered prop handle, read canonical bag and actual mapping (if supported)','Docs conflict on shared prop net IDs; report absence without inventing ID')
add('QA.CLIENT.DOOR.FIXTURE','door','door','Approved local building-door fixture read exact wrapper','No unlock/move/clear mutation')
add('QA.CLIENT.STORAGE.KVP','local','kvp','Private resource-owned string/int/float scratch keys absent; write/read/delete verify','Single scope; cross-server isolation requires second server')
add('QA.EXT.VISE.DATA.STATS','local','syntheticStats','Two synthetic resource-KVP profiles, bounds validation, independent reads and owned deletion','Own synthetic keys only; no real user/story stats, cross-bucket or restart persistence')
add('QA.CLIENT.EVENTS','local','event','Resource-scoped ordinary/repeated/cancelled local event and exact callback count; remove handler','No network event replication/ACL certification')
add('QA.EXT.TRAINER.TIME.PAUSE','world','clock','Sample clock before and after manual QA worldscale freeze/resume','No automatic server clock mutation; sustained freeze requires follow-up')
add('QA.EXT.TRAINER.WEATHER.TRANSITION','world','weather','Manual weather cycle on isolated server; source/observer before/during/after','No visual phase equivalence')
add('QA.EXT.VISE.PROP.INSPECTOR','object','props','Own prop model/pose/visibility/collision/attachment read','No unrelated-world read or mutation')
add('QA.EXT.ATTACH.REPARENT','object','attachment','Approved prop and parent A/B, operator changes through authorized scene; read attached and relative offset','No arbitrary reparent setter or unknown-parent query')
add('QA.EXT.ENTITY.PRESENTATION.ISOLATION','object','presentation','Approved static innocuous prop; compare alpha and collision independently','Read only; no hiding remote players or applying unknown collision flags')
-- Omit unsupported shared-prop identity lifecycle (QA.PROP.SHARED.*) rather than calling a local read a shared adapter.
A.omitted={'QA.PROP.SHARED.SPAWN','QA.PROP.SHARED.LATEJOIN','QA.PROP.SHARED.DELETE',
 'QA.EXTRA.FLOW.RESOURCE-STOP','QA.EXTRA.STREAM.SCENE','W2','W3','W5','W10'}
function A.supports(id)return routes[id]~=nil end
function A.describe(id)return routes[id]end
local function boolText(v) return v==true and 'yes' or v==false and 'no' or 'unknown' end
local function attempt(e,name,...)
 local fn=e[name];if type(fn)~='function' then return false end
 local ok,v=pcall(fn,...);return ok and v~=false
end
function A.sample(id,c)
 local d=routes[id]
 if not d or not current(c) then return verdict(id,'BLOCKED','Authorized private fixture and current session required',{},d) end
 local e=c.env or _ENV;local f={}
 local h
 if d.kind=='player' then
  h=viewer(c,e);if not h then return verdict(id,'BLOCKED','Own live player ped unavailable',{},d) end
 elseif d.kind=='object' or d.kind=='door' or d.kind=='fixture' then
  local why
  h,why=owned(c,e,c.fixture)
  if not h then
   if d.probe=='lifecycle' and why=='absent' then return verdict(id,'INCONCLUSIVE','Ledger handle absent; only local presence observed, no network deletion claim',{fixtureAbsent=true},d)end
   return verdict(id,'BLOCKED','Approved current fixture handle/model unavailable: '..tostring(why),{},d)
  end
  if d.kind~='fixture' and c.fixture.kind~=d.kind then return verdict(id,'BLOCKED','Incorrect fixture type',{},d)end
 end
 if d.probe=='interior' then f=interior(e,h)
 elseif d.probe=='life' or d.probe=='modelAssign' then f=playerLife(e,h)
 elseif d.probe=='model' then f=readModel(e,h)
 elseif d.probe=='world' or d.probe=='clock' or d.probe=='weather' then f=world(e)
 elseif d.probe=='wanted' then
  -- The pinned native registry declares an entity argument for GetPlayerWantedLevel
  -- and IsPedBeingArrested; only the caller's own live ped is sampled.
  f.wantedRaw=int(r(e,'GetPlayerWantedLevel',h),0,100)
  f.arrestRaw=int(r(e,'IsPedBeingArrested',h),-2147483648,2147483647)
 elseif d.probe=='door' then f=door(e,h)
 elseif d.probe=='props' or d.probe=='presentation' or d.probe=='attachment' or d.probe=='support' or d.probe=='lifecycle' then
  f=obj(c,e,h,d)
  if d.probe=='lifecycle' then f.fixtureAbsent=false end
  if d.probe=='support' then
   local p=viewer(c,e);if p then f.touching=bool(r(e,'IsEntityTouchingEntity',p,h))end
  end
 elseif d.probe=='entityBag' then f=entityBag(c,e,h)
 elseif d.probe=='playerBag' then f=playerBag(c,e,h)
 elseif d.probe=='frame' then
  f.frameSeconds=num(r(e,'GetFrameTime'),0,10)
  f.frameCounter=int(r(e,'GetFrameCount'),0,2147483647)
 elseif d.probe=='collisionLoad' then
  f.collisionLoaded=bool(r(e,'HasCollisionLoadedAroundEntity',h));f.waitingCollision=bool(r(e,'IsEntityWaitingForWorldCollision',h))
  return verdict(id,(f.collisionLoaded~=nil and 'INCONCLUSIVE' or 'BLOCKED'),'Initial collision state; run invokes bounded request at own existing position',f,d)
 elseif d.probe=='event' or d.probe=='kvp' or d.probe=='syntheticStats' then return verdict(id,'BLOCKED','Use run() to execute this dedicated resource-local operation',{},d)
 end
 if not coverageFields(id,f) then return verdict(id,'BLOCKED','Required readback unsupported or no valid QA state key',f,d)end
 return verdict(id,'INCONCLUSIVE','Actual local probe captured; not visual/network conformance',f,d)
end
local function kvp(id,c,e,d)
 -- This resource owns only these three reserved scratch keys. Never overwrite
 -- a key that survived a previous crash or an incompatible implementation.
 local rows={
  {key='vimpqa-state-next-ephemeral',write='SetResourceKvp',read='GetResourceKvpString',value='qa-state-next-scratch',metric='stringMatched'},
  {key='vimpqa-state-next-ephemeral-int',write='SetResourceKvpInt',read='GetResourceKvpInt',value=-1234567,metric='intMatched'},
  {key='vimpqa-state-next-ephemeral-float',write='SetResourceKvpFloat',read='GetResourceKvpFloat',value=1.25,metric='floatMatched'}
 }
 for _,name in ipairs({'GetResourceKvpString','DeleteResourceKvp','SetResourceKvp','GetResourceKvpInt','SetResourceKvpInt','GetResourceKvpFloat','SetResourceKvpFloat'})do
  if type(e[name])~='function' then return verdict(id,'BLOCKED','Missing typed KVP API: '..name,{},d)end
 end
 local function absent(row)
  local ok,raw=pcall(e.GetResourceKvpString,row.key)
  if not ok or raw~=nil then return false end
  if row.read~='GetResourceKvpString' then
   local good,v=pcall(e[row.read],row.key)
   if not good or (v~=nil and v~=0) then return false end
  end
  return true
 end
 local function matched(row)
  local ok,v=pcall(e[row.read],row.key)
  if not ok then return false end
  if row.read=='GetResourceKvpFloat' then return finite(v) and math.abs(v-row.value)<=0.000001 end
  if row.read=='GetResourceKvpInt' then return math.type(v)=='integer' and v==row.value end
  return v==row.value
 end
 for _,row in ipairs(rows) do
  if not absent(row) then return verdict(id,'BLOCKED','Scratch key already used or unavailable; will not overwrite',{},d)end
 end
 local f={writeAccepted=true,readbackMatched=true,cleanupVerified=true}
 local touched={}
 for _,row in ipairs(rows)do
  if not current(c) then f.readbackMatched=false;break end
  touched[#touched+1]=row
  local wrote=attempt(e,row.write,row.key,row.value)
  local seen=matched(row)
  f[row.metric]=wrote and seen
  f.writeAccepted=f.writeAccepted and wrote;f.readbackMatched=f.readbackMatched and seen
  if not wrote or not seen then break end
 end
 -- No yields occur within the write/read/delete sequence. Delete only exact
 -- values observed from our writes; an unknown value cannot be reclaimed.
 for i=#touched,1,-1 do
  local row=touched[i]
  if matched(row) then
   local removed=attempt(e,'DeleteResourceKvp',row.key)
   f.cleanupVerified=f.cleanupVerified and removed and absent(row)
  elseif not absent(row) then f.cleanupVerified=false end
 end
 local good=f.writeAccepted and f.readbackMatched and f.cleanupVerified and #touched==#rows
 return verdict(id,good and 'INCONCLUSIVE' or 'BLOCKED',good and 'String, signed integer and float resource-local roundtrips and deletion observed; cross-server isolation/restart persistence untested' or 'Typed KVP roundtrip or owned scratch cleanup unverified',f,d)
end
-- A distinct synthetic stats fixture, not the game's progression system:
-- exercise actual resource-local KVP storage with two bounded typed profiles.
-- Fixed reserved keys, strict absent preflight, no user identifiers, no
-- external payloads and no persistence beyond this run.
local function syntheticStats(id,c,e,d)
 for _,n in ipairs({'GetResourceKvpString','GetResourceKvpInt','GetResourceKvpFloat','SetResourceKvp','DeleteResourceKvp'}) do
  if type(e[n])~='function' then return verdict(id,'BLOCKED','Missing typed KVP API: '..n,{},d) end
 end
 local ka,kb='vimpqa-synthetic-stats-A','vimpqa-synthetic-stats-B'
 local function absent(k)
  local good,v=pcall(e.GetResourceKvpString,k)
  local gi,iv=pcall(e.GetResourceKvpInt,k)
  local gf,fv=pcall(e.GetResourceKvpFloat,k)
  return good and v==nil and gi and (iv==nil or iv==0) and gf and (fv==nil or fv==0)
 end
 if not absent(ka) or not absent(kb) then return verdict(id,'BLOCKED','Synthetic stat scratch key already present; no existing data touched',{},d) end
 local function encoded(p)
  if type(p)~='table' then return nil end
  local n=0;for k in pairs(p) do if k~='stamina' and k~='credits' and k~='stage' then return nil end;n=n+1 end
  if n~=3 or not int(p.stamina,0,100) or not int(p.credits,0,10000) or not int(p.stage,0,3) then return nil end
  return ('stamina=%d;credits=%d;stage=%d'):format(p.stamina,p.credits,p.stage)
 end
 local expected={};local touched={};local f={invalidRejected=0,updatesObserved=0,profilesObserved=0,cleanupVerified=true,isolationObserved=false}
 local function write(k,p)
  local s=encoded(p)
  if not s or not current(c) then return false end
  -- Track possible writes before invoking the setter; call may partially fail.
  touched[k]=touched[k] or {};touched[k][s]=true
  local ok=attempt(e,'SetResourceKvp',k,s)
  local good,v=pcall(e.GetResourceKvpString,k)
  if not ok or not good or v~=s then return false end
  expected[k]=s;f.updatesObserved=f.updatesObserved+1;return true
 end
 local function both()
  for _,k in ipairs({ka,kb}) do
   local ok,v=pcall(e.GetResourceKvpString,k)
   if not ok or v~=expected[k] then return false end
  end
  return true
 end
 local ok=write(ka,{stamina=80,credits=12,stage=1}) and write(kb,{stamina=65,credits=7,stage=0}) and both()
 if ok then
  f.profilesObserved=2
  ok=write(ka,{stamina=0,credits=10000,stage=3}) and both() and write(ka,{stamina=100,credits=0,stage=0}) and both()
  f.isolationObserved=ok
 end
 if ok then
  for _,invalid in ipairs({{stamina=-1,credits=0,stage=0},{stamina=101,credits=0,stage=0},
      {stamina=100,credits=-1,stage=0},{stamina=100,credits=10001,stage=0},
      {stamina=100,credits=0,stage=-1},{stamina=100,credits=0,stage=4},{stamina=50.5,credits=0,stage=0}}) do
   if not current(c) or write(ka,invalid) or not both() then ok=false;break end
   f.invalidRejected=f.invalidRejected+1
  end
 end
 -- No yields inside the operation. Always clean only exact known values
 -- written by this run, never overwrite/delete unknown content.
 for _,k in ipairs({kb,ka}) do
  if touched[k] then
   local good,v=pcall(e.GetResourceKvpString,k)
   if good and type(v)=='string' and touched[k][v] then
    local removed=attempt(e,'DeleteResourceKvp',k)
    f.cleanupVerified=f.cleanupVerified and removed and absent(k)
   elseif not absent(k) then f.cleanupVerified=false end
  end
 end
 ok=ok and current(c) and f.profilesObserved==2 and f.updatesObserved==4 and f.invalidRejected==7 and f.isolationObserved and f.cleanupVerified
 return verdict(id,ok and 'INCONCLUSIVE' or 'BLOCKED',ok and 'Actual synthetic stats KVP bounds, independent profile updates/readbacks and deletion observed. No story stats, real identities, cross-bucket or restart persistence tested.' or 'Synthetic stats bounds, independent readback or owned cleanup unverified.',f,d)
end
local eventSeq=0
local function event(id,c,e,d,token)
 for _,n in ipairs({'AddEventHandler','TriggerEvent','RemoveEventHandler','Wait','GetCurrentResourceName','CancelEvent','WasEventCanceled'})do if type(e[n])~='function' then return verdict(id,'BLOCKED','Missing '..n,{},d)end end
 local res=str(r(e,'GetCurrentResourceName'),96)
 if not res or not res:match('^[%w_%-]+$') then return verdict(id,'BLOCKED','Resource namespace unavailable',{},d)end
 eventSeq=eventSeq+1
 local tag='vimpqa-next:'..res..':'..eventSeq
 local ordinary,cancelled=0,0;local cancelCallOK=true
 local cookie=r(e,'AddEventHandler',tag,function(x,kind)
  if current(c) and x==tag then
   if kind=='ordinary' then ordinary=ordinary+1
   elseif kind=='cancel' then cancelled=cancelled+1;cancelCallOK=attempt(e,'CancelEvent') end
  end
 end)
 if cookie==nil or cookie==false then return verdict(id,'BLOCKED','Local handler unavailable',{},d)end
 local removed=false
 local function cleanup()
  if not removed then removed=attempt(e,'RemoveEventHandler',cookie) end
  return removed
 end
 token.cleanup=cleanup
 local function settle(expectedOrdinary,expectedCancelled)
  -- Let the handler's coroutine deliver; also wait a bounded quiet window
  -- afterwards so accidental duplicate callbacks do not appear successful.
  for _=1,8 do
   if not current(c) then return false end
   if ordinary>=expectedOrdinary and cancelled>=expectedCancelled then break end
   r(e,'Wait',50)
  end
  for _=1,2 do if not current(c) then return false end;r(e,'Wait',50)end
  return current(c) and ordinary==expectedOrdinary and cancelled==expectedCancelled
 end
 local function fire(kind)
  if not current(c) then return false,nil end
  local sent=attempt(e,'TriggerEvent',tag,tag,kind)
  return sent,bool(r(e,'WasEventCanceled'))
 end
 local a,ac=fire('ordinary')
 local first=settle(1,0)
 local b,bc=fire('ordinary') -- repeated payload is a distinct emission
 local duplicate=settle(2,0)
 local k,kc=fire('cancel')
 local cancellation=settle(2,1)
 local delivered=ordinary+cancelled
 cleanup()
 local replay,rc=fire('ordinary')
 local silent=settle(2,1)
 -- A failed removal/readback is not a pass. Retry this exact owned cookie once
 -- to avoid accumulating handlers even on a runtime with a broken remove call.
 if not removed or (current(c) and not silent) then removed=false;cleanup() end
 token.cleanup=nil
 local f={delivered=delivered,duplicateDelivered=ordinary==2,cancellationObserved=kc==true and cancelCallOK,
  cancelledDelivered=cancelled,afterRemove=ordinary+cancelled,removed=removed and silent}
 local good=a and ac==false and first and b and bc==false and duplicate and k and kc==true and cancelCallOK and cancellation and removed and replay and rc==false and silent
 local observed=a and b and k and replay and ac~=nil and bc~=nil and kc~=nil and rc~=nil and current(c)
 return verdict(id,good and 'INCONCLUSIVE' or (observed and 'FAIL' or 'BLOCKED'),good and 'Local ordinary/repeated/cancelled events observed exactly once per emission, cancellation flag and removal verified; remote/lifecycle/order/error behavior untested' or 'Local event dispatch/cancellation/removal did not meet the expected observations',f,d)
end
local function collisionLoad(id,c,e,d)
 local h=viewer(c,e)
 if not h then return verdict(id,'BLOCKED','Own player unavailable',{},d)end
 if type(e.vector3)~='function' or type(e.RequestCollisionAtCoord)~='function' or type(e.HasCollisionLoadedAroundPosition)~='function' or type(e.Wait)~='function' then return verdict(id,'BLOCKED','Collision request/poll interface unavailable',{},d)end
 local p=vec(r(e,'GetEntityCoords',h,false))
 if not p then return verdict(id,'BLOCKED','Own actual coordinates unavailable',{},d)end
 local v=r(e,'vector3',p.x,p.y,p.z)
 if not v then return verdict(id,'BLOCKED','Vector ABI unavailable',{},d)end
 local before=bool(r(e,'HasCollisionLoadedAroundPosition',v))
 local requested=attempt(e,'RequestCollisionAtCoord',v)
 local last=before;local polls=0
 for i=1,20 do
  if not current(c) or viewer(c,e)~=h then return verdict(id,'ABORTED','Viewer moved to a new ped or case cancelled',{},d)end
  local q=vec(r(e,'GetEntityCoords',h,false));if not q or (q.x-p.x)^2+(q.y-p.y)^2+(q.z-p.z)^2>1 then return verdict(id,'ABORTED','Viewer left collision request point',{},d)end
  last=bool(r(e,'HasCollisionLoadedAroundPosition',v));polls=i
  if last==true then break end
  r(e,'Wait',100)
 end
 local f={initialLoaded=before,requested=requested,loaded=last,polls=polls}
 return verdict(id,requested and last==true and 'INCONCLUSIVE' or 'BLOCKED',requested and last==true and 'Collision request/readback observed at own current position; physical support separate' or 'Collision loading unavailable or timed out',f,d)
end
local function report(c,v)
 if type(c.report)=='function' and current(c) then pcall(c.report,'READBACK',v.status,v.message,v.metrics)end
end
local active=nil
function A.cancel()local t=active;active=nil;if t and t.cleanup then pcall(t.cleanup) end end
function A.run(id,c)
 local d=routes[id]
 if not d or not current(c) then return false,'Authorized private QA session required' end
 local e=c.env or _ENV
 if type(c.report)~='function' then return false,'Report callback required' end
 if active then return false,'Another local readback active' end
 if type(e.CreateThread)~='function' or type(e.Wait)~='function' then return false,'Runtime thread/Wait unavailable' end
 local token={};active=token
 local ownerCurrent=c.current
 local cc={};for k,v in pairs(c)do cc[k]=v end
 cc.current=function()return active==token and ownerCurrent()==true end
 local launched=attempt(e,'CreateThread',function()
  if not current(cc) then if active==token then active=nil end;return end
  local v
  if d.probe=='kvp'then v=kvp(id,cc,e,d)
  elseif d.probe=='syntheticStats'then v=syntheticStats(id,cc,e,d)
  elseif d.probe=='event'then v=event(id,cc,e,d,token)
  elseif d.probe=='collisionLoad'then v=collisionLoad(id,cc,e,d)
  else
   v=A.sample(id,cc)
   -- For actual game-time/frame/lifecycle state gather a second bounded observation,
   -- never infer the intended stimulus occurred solely because the case selected.
   if v.status=='INCONCLUSIVE' and (d.probe=='world' or d.probe=='clock' or d.probe=='weather' or d.probe=='frame' or d.probe=='interior' or d.probe=='life' or d.probe=='modelAssign' or d.probe=='wanted') then
    r(e,'Wait',800)
    if current(cc) then
     local b=A.sample(id,cc)
     if b.status=='INCONCLUSIVE' then
      local fields=b.fields;local a=v.fields
      if a.clockSeconds and fields.clockSeconds then fields.clockDelta=(fields.clockSeconds-a.clockSeconds+86400)%86400 end
      if a.frameCounter and fields.frameCounter and fields.frameCounter>=a.frameCounter then fields.framesObserved=fields.frameCounter-a.frameCounter end
      if a.inside~=nil and fields.inside~=nil then fields.crossedThreshold=a.inside~=fields.inside end
      if a.dead~=nil and fields.dead~=nil then fields.deathStateChanged=a.dead~=fields.dead end
      if a.model and fields.model then fields.modelChanged=a.model~=fields.model end
      if a.wantedRaw~=nil and fields.wantedRaw~=nil then fields.wantedChanged=a.wantedRaw~=fields.wantedRaw end
      if a.nextWeather~=nil and fields.nextWeather~=nil then fields.weatherChanged=a.nextWeather~=fields.nextWeather end
      if a.position and fields.position then
       local dx,dy,dz=fields.position.x-a.position.x,fields.position.y-a.position.y,fields.position.z-a.position.z
       fields.positionDelta=math.sqrt(dx*dx+dy*dy+dz*dz);fields.heightDelta=dz;fields.positionZ=fields.position.z
      end
      v=verdict(id,'INCONCLUSIVE','Two bounded local samples; actual stimulus or visual/network convergence remains separate',fields,d)
     else v=b end
    end
   end
  end
  if active==token then report(cc,v);active=nil end
 end)
 if not launched then active=nil;return false,'Thread launch failed' end
 return true,'Private state probe started'
end
function A.serverWorld(ctx)
 if not current(ctx) or ctx.role~='server' then return verdict('QA.EXTRA.WORLD.TIME-WEATHER','BLOCKED','Trusted private server scope required',{},routes['QA.EXTRA.WORLD.TIME-WEATHER'])end
 local e=ctx.env or _ENV
 if type(e.GetConvar)~='function' then return verdict('QA.EXTRA.WORLD.TIME-WEATHER','BLOCKED','Server convar getter unavailable',{},routes['QA.EXTRA.WORLD.TIME-WEATHER'])end
 local f={}
 for _,k in ipairs({'vimp_world','vimp_time','vimp_time_scale','vimp_weather','vimp_weather_blend'})do
  local v=r(e,'GetConvar',k,'')
  if type(v)=='string' and #v>0 and #v<=128 then f[k]=v end
 end
 return verdict('QA.EXTRA.WORLD.TIME-WEATHER','INCONCLUSIVE','Server config only; actual client clock/weather measured separately',f,routes['QA.EXTRA.WORLD.TIME-WEATHER'])
end
return A
