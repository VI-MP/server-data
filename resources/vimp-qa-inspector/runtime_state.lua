-- Private own-resource runtime probes. No arbitrary NUI handles, audio capture or remote claims.
-- Focus uses resource-local blockers; phone pose requires a disposable loopback profile.
QARuntimeState={}
local A=QARuntimeState
local routes={['QA.CLIENT.ZONES']='zone',['QA.CLIENT.PROMPT.NATIVE']='prompt',['QA.CLIENT.PROMPT.OPTIONS']='prompt-options',
 ['QA.CLIENT.SETTINGS']='settings',['QA.CLIENT.VOICE']='voice',['QA.CLIENT.STATE.PLAYER']='player-bag',['QA.CLIENT.STATE.ENTITY']='entity-bag',
 ['QA.CLIENT.MAP.HUD']='map',['QA.CLIENT.WAYPOINT']='waypoint',['QA.CLIENT.PHONE.POSE']='phone-pose',['QA.CLIENT.CAMERA.IDLE']='idle-camera',['QA.CLIENT.CAMERA.SCRIPT']='camera',['QA.CLIENT.CAMERA.INTERP']='camera-interp',['QA.CLIENT.NUI.FOCUS']='focus',['W7']='door',['QA.EXTRA.WORLD.DOOR-STATE']='door',['QA.CLIENT.DOOR.FIXTURE']='door'}
function A.supports(id)return routes[id]~=nil end
local registries={door=nil,entity=nil};local active=nil;local settingRegistered=false
local function requiref(e,n)if type(e[n])~='function' then error('Missing verified API: '..n,0) end;return e[n] end
local function call(e,n,...)return requiref(e,n)(...)end
local function assertq(v,msg)if not v then error(msg,0)end;return v end
local function validN(v,lo,hi)return type(v)=='number' and v==v and v>=lo and v<=hi end
local function int(v,lo,hi)return validN(v,lo,hi) and math.type(v)=='integer' end
local function safeCurrent(c)
 if type(c)~='table' or c.mode~='local-visual' or c.authorized~=true or not int(c.token,1,0x7fffffff) or type(c.current)~='function' then return false end
 local ok,v=pcall(c.current);return ok and v==true
end
local function current(c)assertq(safeCurrent(c),'Private local grant or case expired')end
local function position(e,h)
 local p=call(e,'GetEntityCoords',h,false);assertq(p and validN(p.x,-1e5,1e5) and validN(p.y,-1e5,1e5) and validN(p.z,-1e5,1e5),'Invalid entity position');return p
end
local function ownPlayer(e)
 local h=call(e,'PlayerPedId');assertq(int(h,1,0x7fffffff) and call(e,'DoesEntityExist',h)==true and call(e,'IsEntityAPed',h)==true and call(e,'IsPedAPlayer',h)==true,'Own player unavailable');return h
end
local function near(e,h)
 local p=position(e,h);local q=position(e,ownPlayer(e));return (p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2<=25
end
local function doorRead(e,h)
 local id,locked,ratio=call(e,'VimpBuildingDoor',h,'read')
 assertq(type(id)=='number' and math.type(id)=='integer' and id~=0 and type(locked)=='boolean' and validN(ratio,-1,1),'Verified building-door readback unavailable')
 return id,locked,ratio
end
local function binding(e,c,kind,h,old,ownedCleanup)
 if not ownedCleanup then current(c)end
 assertq(int(h,1,0x7fffffff) and call(e,'DoesEntityExist',h)==true and (ownedCleanup and old~=nil or near(e,h)),'Fixture must be an existing entity within 5 m')
 local model=call(e,'GetEntityModel',h);assertq(type(model)=='number' and math.type(model)=='integer' and model~=0,'Exact model identity unavailable')
 if old then assertq(old.token==c.token and old.handle==h and old.model==model,'Fixture approval expired or identity changed')end
 local rec={token=c.token,handle=h,model=model}
 if kind=='door' then
  assertq(call(e,'IsEntityAnObject',h)==true and call(e,'NetworkGetEntityIsNetworked',h)==false,'Door fixture must be a local object')
  local doorId=doorRead(e,h);if old then assertq(old.doorId==doorId,'Building-door identity changed')end;rec.doorId=doorId
 elseif kind=='entity' then
  -- Only explicitly approved locally controlled shared non-player NPC or prop; no vehicle/remote-player fixture.
  local obj=call(e,'IsEntityAnObject',h)==true
  local npc=not obj and call(e,'IsEntityAPed',h)==true and call(e,'IsPedAPlayer',h)==false
  assertq((obj or npc) and call(e,'NetworkGetEntityIsNetworked',h)==true and call(e,'NetworkHasControlOfEntity',h)==true,'Owned shared non-player fixture required')
  local bag=call(e,'GetEntityStateBagNameFromHandle',h);assertq(type(bag)=='string' and bag:match('^entity:%d+$') and call(e,'GetEntityHandleFromStateBagName',bag)==h,'Canonical shared entity bag unavailable')
  local net=tonumber(bag:match('^entity:(%d+)$'));assertq(int(net,1,65535) and call(e,'GetEntityFromStateBagName',bag)==net,'Canonical network identity unavailable')
  if old then assertq(old.bag==bag and old.net==net,'Network identity changed')end;rec.bag=bag;rec.net=net
 else error('Unsupported registration kind',0)end
 return rec
end
function A.register(kind,h,c)
 if kind~='door' and kind~='entity' then return false,'Specify door or entity' end
 if not safeCurrent(c) then return false,'Private local grant required' end
 local ok,v=pcall(binding,c.env or _ENV,c,kind,h,nil)
 if not ok then registries[kind]=nil;return false,tostring(v) end
 registries[kind]=v;return true,'Approved nearby fixture for this inspector session'
end
local function metric(m,label,v)
 if type(v)=='boolean' then v=tostring(v)end
 if type(v)=='number' and not validN(v,-1e12,1e12) then return end
 if type(v)=='number' or type(v)=='string' then m[#m+1]={label=label,value=v,unit=''}end
end
local function readDoor(e,c,m)
 local old=registries.door;assertq(old,'Register a nearby local door handle explicitly: qa_state_fixture door <handle>')
 local rec=binding(e,c,'door',old.handle,old)
 local id,locked,ratio=doorRead(e,rec.handle);assertq(id==rec.doorId,'Door identity changed')
 metric(m,'doorId',('0x%016X'):format(id));metric(m,'locked',locked);metric(m,'openRatio',ratio)
 return 'Local building-door state read; no lock/unlock, movement or network equivalence.'
end
local function zone(e,c,m,cleanup)
 local p=position(e,ownPlayer(e));local x,y,z=p.x+1000,p.y,p.z
 -- Synthetic point evaluation away from the viewer; never move anyone or emit scene-changing commands.
 local shape=call(e,'CreateColshapeSphere',x,y,z,2);assertq(int(shape,0,0x7fffffff),'Sphere creation refused')
 cleanup(function()if call(e,'DoesColshapeExist',shape)==true then call(e,'DeleteColshape',shape)end;return call(e,'DoesColshapeExist',shape)==false end)
 assertq(call(e,'DoesColshapeExist',shape)==true and call(e,'IsColshapeSphere',shape)==true,'Sphere identity unavailable')
 local found,sx,sy,sz,r=call(e,'GetColshapeSphereData',shape);assertq(found==true and validN(sx,x-.01,x+.01) and validN(sy,y-.01,y+.01) and validN(sz,z-.01,z+.01) and validN(r,1.99,2.01),'Sphere data differs')
 local center=call(e,'IsPointInsideColshape',shape,x,y,z);local inner=call(e,'IsPointInsideColshape',shape,x+1.9,y,z)
 local outer=call(e,'IsPointInsideColshape',shape,x+2.1,y,z);local above=call(e,'IsPointInsideColshape',shape,x,y,z+3)
 assertq(center==true and inner==true and outer==false and above==false,'Sphere point containment mismatch')
 metric(m,'center',center);metric(m,'inside',inner);metric(m,'outside',not outer);metric(m,'heightExcluded',not above)
 return 'Own colshape data/point geometry measured and removed; actual crossing events and bucket behavior untested.'
end
local function prompt(e,c,m,cleanup,opts)
 local h=call(e,'UiPromptRegisterBegin');assertq(int(h,1,0x7fffffff),'Prompt allocation refused')
 -- Even a begin/end sequence that fails has an owned allocation; delete it rather than relying on registration validity.
 cleanup(function()call(e,'UiPromptDelete',h);return call(e,'UiPromptIsValid',h)==false end)
 local key=call(e,'GetHashKey','INPUT_ENTER');assertq(type(key)=='number' and math.type(key)=='integer' and key~=0,'Documented prompt input key unavailable')
 local slot=call(e,'UiPromptSetControlAction',h,key);assertq(int(slot,0,3),'Prompt control slot refused')
 call(e,'UiPromptSetText',h,'QA private prompt');call(e,'UiPromptSetStandardMode',h,1);call(e,'UiPromptRegisterEnd',h)
 assertq(call(e,'UiPromptIsValid',h)==true,'Registered prompt not valid')
 call(e,'UiPromptSetEnabled',h,true);assertq(call(e,'UiPromptIsEnabled',h)==true,'Prompt enable readback mismatch')
 metric(m,'valid',true);metric(m,'controlSlot',slot);metric(m,'enabled',true)
 if opts then
  call(e,'UiPromptSetText',h,'QA private prompt B');call(e,'UiPromptSetEnabled',h,false);assertq(call(e,'UiPromptIsEnabled',h)==false,'Prompt disable readback mismatch')
  call(e,'UiPromptSetEnabled',h,true);assertq(call(e,'UiPromptIsEnabled',h)==true,'Prompt re-enable readback mismatch');metric(m,'disabledThenRestored',true)
  return 'Own prompt label/enable lifecycle exercised; list-menu/options render and actual user key action unverified.'
 end
 local pressed=call(e,'UiPromptIsJustPressed',h);assertq(type(pressed)=='boolean','Pressed-state getter unavailable');metric(m,'pressedAtSample',pressed)
 return 'Own prompt registration, control slot, readback and deletion; actual user press/ESC sequence and rendering unverified.'
end
local function settings(e,c,m)
 local key='qa_runtime_state_probe'
 if not settingRegistered then
  call(e,'RegisterVimpSetting',key,'QA private preference','boolean',false);settingRegistered=true
 end
 local v=call(e,'GetVimpSetting',key);assertq(type(v)=='boolean','Resource-local setting value unavailable')
 metric(m,'ownBoolean',v);metric(m,'registered',true)
 return 'Resource-owned QA preference registered/read; manual F2 toggle and rejoin persistence remain unverified. Row expires with resource stop; no value forced.'
end
local function voice(e,c,m)
 local v=call(e,'GetVimpVoiceState');if v==nil then metric(m,'voiceOff',true);return 'Passive voice HUD state reports off; no microphone or routing action.' end
 assertq(type(v)=='table','Voice state read invalid');local known=false
 for _,k in ipairs({'talking','monitor','muted','serverMuted'})do if type(v[k])=='boolean' then metric(m,k,v[k]);known=true end end
 if v.mode=='ptt' or v.mode=='open' or v.mode=='listen' then metric(m,'mode',v.mode);known=true end
 if validN(v.heardBy,0,65535) then metric(m,'heardBy',v.heardBy);known=true end
 assertq(known,'No documented voice state fields')
 return 'Passive documented local voice status only; no voice capture, PTT, channel/route mutation or recipient certification.'
end
local function playerBag(e,c)
 ownPlayer(e);local pid=call(e,'PlayerId');assertq(int(pid,0,0x7fffffff),'Local player index unavailable')
 local sid=call(e,'GetPlayerServerId',pid);assertq(int(sid,1,65535),'Local player server identity unavailable')
 local bag='player:'..sid;assertq(call(e,'GetPlayerFromStateBagName',bag)==sid,'Own player bag identity differs')
 local proxy=e.LocalPlayer;assertq(type(proxy)=='table' or type(proxy)=='userdata','LocalPlayer bag unavailable');return bag,proxy.state
end
local function statebag(e,c,m,cleanup,entity)
 local bag,proxy,verify
 if entity then
  local old=registries.entity;assertq(old,'Register approved own shared entity: qa_state_fixture entity <handle>')
  local rec=binding(e,c,'entity',old.handle,old);bag=rec.bag;proxy=call(e,'Entity',rec.net).state
  verify=function(ownedCleanup)local ok,b=pcall(binding,e,c,'entity',rec.handle,rec,ownedCleanup);return ok and b.bag==bag end
 else
  bag,proxy=playerBag(e,c);verify=function()local ok,b=pcall(playerBag,e,c);return ok and b==bag end
 end
 assertq(proxy~=nil and type(proxy.set)=='function','Documented state bag proxy unavailable')
 local key='vimpqa:runtime-state-scratch';local marker='qa-local-roundtrip'
 assertq(call(e,'StateBagHasKey',bag,key)==false,'Scratch key already present or unavailable; will not overwrite')
 cleanup(function()
  if not verify(true) then return false end
  local present=call(e,'StateBagHasKey',bag,key);if present==false then return true end
  if present~=true or call(e,'GetStateBagValue',bag,key)~=marker then return false end
  proxy:set(key,nil,false);return call(e,'StateBagHasKey',bag,key)==false
 end)
 current(c);assertq(verify(),'Bag identity changed');proxy:set(key,marker,false)
 assertq(call(e,'StateBagHasKey',bag,key)==true and call(e,'GetStateBagValue',bag,key)==marker,'Nonreplicated scratch roundtrip failed')
 metric(m,'canonicalIdentity',true);metric(m,'localRoundtrip',true)
 return 'Explicit own bag nonreplicated scratch readback, removal verified separately; server and receiver routing not tested.'
end
local function map(e,c,m,cleanup)
 local required={'CreateMapCategory','RemoveMapCategory','CreateMapGroup','AddMapHeading',
  'SetMapCategoryHighlighted','SetMapCategoryVisible','SetBlipMapGroup','BlipAddForCoords','DoesBlipExist',
  'GetBlipCoords','SetBlipCustomName','ClearBlip','PlayerPedId','DoesEntityExist','IsEntityAPed','IsPedAPlayer','GetEntityCoords','vector3','Wait'}
 for _,n in ipairs(required) do requiref(e,n)end
 local p=position(e,ownPlayer(e))
 local id='qa-runtime-state-tab';local group='qa-runtime-state-group'
 -- Own registry IDs, no built-in tab or another resource's category touched.
 assertq(call(e,'CreateMapCategory',id,'QA private category')==true,'Own category creation refused (existing/capability)')
 cleanup(function()return call(e,'RemoveMapCategory',id)==true end)
 assertq(call(e,'CreateMapGroup',id,group,'QA group')==true,'Own group creation refused')
 assertq(call(e,'AddMapHeading',group,'QA heading')==true and call(e,'SetMapCategoryHighlighted',id,true)==true,'Own category heading/highlight refused')
 current(c)
 -- 0x811F9939 is used by this repository's vimp-derby/zones_client.lua;
 -- no entity-blip arguments or unverified style hash guessed.
 local q={x=p.x+4,y=p.y+2,z=p.z}
 local blip=call(e,'BlipAddForCoords',0x811F9939,call(e,'vector3',q.x,q.y,q.z))
 assertq(int(blip,1,0x7fffffff),'Own coordinate blip creation refused')
 cleanup(function()
  if call(e,'DoesBlipExist',blip)==true then call(e,'ClearBlip',blip)end
  return call(e,'DoesBlipExist',blip)==false
 end)
 local exact=false
 for i=1,20 do
  current(c)
  if call(e,'DoesBlipExist',blip)==true then
   local at=call(e,'GetBlipCoords',blip)
   if at and validN(at.x,q.x-.1,q.x+.1) and validN(at.y,q.y-.1,q.y+.1) and validN(at.z,q.z-.1,q.z+.1) then exact=true;break end
  end
  if i<20 then call(e,'Wait',50)end
 end
 assertq(exact,'Own blip coordinate readback unavailable')
 assertq(call(e,'SetBlipCustomName',blip,'QA map marker')==true,'Own blip name refused')
 assertq(call(e,'SetBlipMapGroup',blip,group)==true,'Blip group assignment refused')
 assertq(call(e,'SetMapCategoryVisible',group,false)==true and call(e,'SetMapCategoryVisible',group,true)==true,'Own group hide/show rejected')
 assertq(call(e,'SetBlipMapGroup',blip,id)==true and call(e,'SetBlipMapGroup',blip,nil)==true,'Own blip reassignment/unassignment rejected')
 assertq(call(e,'RemoveMapCategory',group)==true,'Own group deletion refused')
 -- Group deletion must not delete its blip; unassigned marker exists independently.
 assertq(call(e,'DoesBlipExist',blip)==true,'Blip vanished during category lifecycle')
 metric(m,'categoryAccepted',true);metric(m,'groupAccepted',true);metric(m,'headingAccepted',true)
 metric(m,'blipCoordinatesMatched',true);metric(m,'assignReassignUnassign',true);metric(m,'groupHideShow',true)
 metric(m,'groupRemovedBlipRetained',true)
 return 'Own map tab/group, heading and real coordinate blip creation/readback, assignment, visibility, reassignment, unassignment and group removal observed. Cleanup of owned blip and tab separately verified; no minimap pixels or global visibility claim.'
end
-- CLIENT-API.md documents the resource-owned idle-camera enable request and
-- its aggregate readback. Never disable a pre-existing (possibly foreign) request.
local function idleCamera(e,c,m,cleanup,alive)
 for _,n in ipairs({'SetIdleCamEnabled','IsIdleCamEnabled','IsGameplayCamRendering','Wait'})do requiref(e,n)end
 current(c)
 assertq(call(e,'IsGameplayCamRendering')==true,'Gameplay camera unavailable; no other camera will be overridden')
 local before=call(e,'IsIdleCamEnabled')
 assertq(type(before)=='boolean','Idle camera state unavailable')
 assertq(before==false,'Idle camera was already enabled; cannot attribute request ownership')
 metric(m,'idleBaseline',false)
 local asked,finished,clean=false,false,false
 local function restore()
  if finished then return clean end
  finished=true
  if not asked then clean=true;return true end
  -- This API releases the calling resource's own enable request. Do not
  -- touch global RenderScriptCams or another resource's view.
  local ok,v=pcall(call,e,'SetIdleCamEnabled',false)
  clean=ok and v~=false and call(e,'IsIdleCamEnabled')==false
  return clean
 end
 cleanup(restore)
 local function live()assertq(alive() and safeCurrent(c),'Idle camera probe cancelled')end
 asked=true
 local accepted=call(e,'SetIdleCamEnabled',true)
 assertq(accepted~=false,'Own idle camera enable refused')
 local enabled=false
 for i=1,20 do
  live()
  if call(e,'IsIdleCamEnabled')==true then enabled=true;break end
  if i<20 then call(e,'Wait',50)end
 end
 if not enabled then
  if restore() then return 'Idle enable state never became true although request returned','FAIL' end
  return 'Idle enable readback failed and restoration not verified','BLOCKED'
 end
 metric(m,'idleEnabled',true)
 -- Sample state over real scheduler intervals; never wait for an idle cutaway
 -- or claim the cinematic camera actually rendered from this policy readback.
 local samples=0
 for _=1,5 do
  live()
  assertq(call(e,'IsIdleCamEnabled')==true,'Idle enable state changed during observation')
  samples=samples+1;call(e,'Wait',100)
 end
 live();metric(m,'enabledSamples',samples)
 assertq(restore(),'Resource idle-camera request restoration unverified')
 metric(m,'idleRestored',true)
 return 'Idle camera enable request became active and remained enabled for five samples; own request removed and baseline false restored. Cinematic rendering, visual timing and gameplay camera pixels not certified.'
end
-- Exact waypoint creation arguments were supplied by the VI:MP owner and
-- corroborated by native table entry N_0x43d5f41aed047ff0 (fffi). A waypoint is
-- personal; never replace an existing one or clear an unrelated later waypoint.
local function waypoint(e,c,m,cleanup,alive)
 local required={'PlayerPedId','DoesEntityExist','IsEntityAPed','IsPedAPlayer','GetEntityCoords',
  'GetGroundZFor_3dCoord','IsWaypointActive','GetWaypointCoords','N_0x43d5f41aed047ff0','SetWaypointOff','Wait'}
 for _,n in ipairs(required) do requiref(e,n)end
 local function live()assertq(alive() and safeCurrent(c),'Waypoint probe cancelled')end
 live()
 local before=call(e,'IsWaypointActive')
 assertq(before==false,'Existing or unknown personal waypoint; did not overwrite')
 local p=position(e,ownPlayer(e))
 local x,y=p.x+8,p.y+5
 local found,z=call(e,'GetGroundZFor_3dCoord',x,y,p.z+2.0)
 assertq(found==true and validN(z,p.z-2,p.z+2),'Nearby waypoint ground unavailable')
 local asked,cleaned,clean=false,false,false
 local function ours()
  if call(e,'IsWaypointActive')~=true then return false end
  local at=call(e,'GetWaypointCoords')
  return at and validN(at.x,x-.25,x+.25) and validN(at.y,y-.25,y+.25)
 end
 local function release()
  if cleaned then return clean end;cleaned=true
  if not asked then clean=true;return true end
  local activeNow=call(e,'IsWaypointActive')
  if activeNow==false then clean=true;return true end
  -- Only remove a still-active marker whose coordinates match our exact
  -- request. No GPS path/global waypoint clear and no unknown marker touched.
  if activeNow~=true or not ours() then return false end
  local ok,v=pcall(call,e,'SetWaypointOff')
  clean=ok and v~=false and call(e,'IsWaypointActive')==false
  return clean
 end
 cleanup(release)
 live();assertq(call(e,'IsWaypointActive')==false,'Personal waypoint appeared before creation')
 asked=true
 local accepted=call(e,'N_0x43d5f41aed047ff0',x+0.0,y+0.0,z+0.0,0)
 assertq(accepted~=false,'Waypoint creation refused')
 local matched=false
 for i=1,20 do
  live()
  if ours() then matched=true;break end
  if i<20 then call(e,'Wait',50)end
 end
 if not matched then
  if release() then return 'Waypoint creation never produced requested coordinates','FAIL' end
  return 'Requested waypoint could not be identified; existing or changed waypoint left untouched','BLOCKED'
 end
 metric(m,'createdWaypointActive',true);metric(m,'waypointXYMatched',true)
 for _=1,3 do
  live();assertq(ours(),'Personal waypoint changed; no unrelated waypoint removed')
  call(e,'Wait',100)
 end
 live();assertq(release(),'Own waypoint removal not verified; unrelated waypoint left untouched')
 metric(m,'baselineRestored',true)
 return 'Initially no waypoint; exact native creation produced requested XY, and only the matching marker was cleared. Inactive baseline restored; GPS route rendering or remote sync not certified.'
end
-- This helper affects only PlayerPedId(), not inspector-owned local NPCs.
-- Require the same explicit disposable/nonpersistent acknowledgement as the
-- private appearance lab; ordinary public/remote or persistent saves cannot run.
local function phonePose(e,c,m,cleanup,alive)
 local required={'GetConvar','GetCurrentServerEndpoint','PlayerPedId','DoesEntityExist','IsEntityAPed','IsPedAPlayer',
 'GetEntityModel','IsEntityDead','IsPedInAnyVehicle','GetEntityCoords','IsNuiFocused',
 'IsPedRunningMobilePhoneTask','SetVimpPhonePose','Wait'}
 for _,n in ipairs(required)do requiref(e,n)end
 local endpoint=call(e,'GetCurrentServerEndpoint')
 assertq(type(endpoint)=='string' and (endpoint:match('^127%.0%.0%.1:%d+$') or endpoint:match('^%[::1%]:%d+$')),'Phone pose is loopback-only')
 assertq(call(e,'GetConvar','vimp_qa_disposable_nonpersistent_ack','0')=='1','Phone pose needs explicit disposable nonpersistent lab acknowledgement')
 local ped=ownPlayer(e);local model=call(e,'GetEntityModel',ped);local origin=position(e,ped)
 assertq(type(model)=='number' and math.type(model)=='integer' and model~=0,'Player model identity unavailable')
 local function samePed()
  return call(e,'PlayerPedId')==ped and call(e,'DoesEntityExist',ped)==true and call(e,'IsEntityAPed',ped)==true
   and call(e,'IsPedAPlayer',ped)==true and call(e,'GetEntityModel',ped)==model
 end
 local function live()
  assertq(alive() and safeCurrent(c) and samePed(),'Phone pose probe expired or local ped changed')
  assertq(c.focusRequested==true and call(e,'IsNuiFocused')==true and call(e,'IsEntityDead',ped)==false and call(e,'IsPedInAnyVehicle',ped,false)==false,'Need a focused private on-foot session')
  local p=position(e,ped);assertq((p.x-origin.x)^2+(p.y-origin.y)^2+(p.z-origin.z)^2<=.25,'Local player moved; phone pose cancelled')
 end
 local function mobileTask()
  -- Native table confirms (entity,bool) ABI; no claim about what the boolean
  -- distinguishes. Sample both documented typed variant values read-only.
  local a=call(e,'IsPedRunningMobilePhoneTask',ped,false)
  local b=call(e,'IsPedRunningMobilePhoneTask',ped,true)
  assertq(type(a)=='boolean' and type(b)=='boolean','Mobile phone task readback unavailable')
  return a or b
 end
 live()
 assertq(mobileTask()==false,'A personal phone task already runs; no preexisting pose will be changed')
 metric(m,'phoneBaselineClosed',true)
 local asked,cleaned,clean=false,false,false
 local function putAway()
  if cleaned then return clean end;cleaned=true
  if not asked then clean=true;return true end
  if not samePed() then return false end
  local ok,accepted=pcall(call,e,'SetVimpPhonePose',-1)
  clean=ok and accepted==true
  return clean
 end
 cleanup(putAway)
 local function set(state)
  asked=true
  for i=1,30 do
   live()
   local good,why=call(e,'SetVimpPhonePose',state)
   if good==true then return true end
   if why~='loading' then return false end
   if i<30 then call(e,'Wait',100)end
  end
  return false
 end
 local function expectTask(wanted)
  for i=1,30 do
   live()
   if mobileTask()==wanted then return true end
   if i<30 then call(e,'Wait',100)end
  end
  return false
 end
 assertq(set(0),'Documented pose 0 request refused or timed out')
 assertq(expectTask(true),'Pose 0 accepted but mobile-task opening not observed')
 metric(m,'openTaskObserved',true)
 assertq(set(9),'Documented pose 9 request refused or timed out')
 assertq(expectTask(true),'Mobile task not retained after pose 9 request')
 metric(m,'pose9RequestAccepted',true);metric(m,'taskAfterPose9',true)
 assertq(putAway(),'Own phone put-away request not accepted')
 local closed=expectTask(false)
 if not closed then
  -- One retry of our own put-away before reporting a real restoration block.
  cleaned=false;clean=false
  if putAway() then closed=expectTask(false) end
 end
 clean=closed
 metric(m,'phoneBaselineRestored',closed)
 assertq(closed,'Phone task closure not verified; keep/discard the disposable profile as appropriate')
 return 'Documented pose 0 and 9 accepted, mobile-task open/retained and put-away -1 with closed baseline observed on the same disposable local player. Exact pose 9 rendering, phone UI and remote appearance not certified.'
end
-- Known VI:MP camera signatures: client/natives_fivem.inc and the inspector's own
-- cameraOpen/Close. No interpolation/idle toggle is guessed. Only this probe's
-- allocated camera is mutated or destroyed; the player's ped is read-only.
local function camera(e,c,m,cleanup,alive)
 local required={'PlayerPedId','DoesEntityExist','IsEntityAPed','IsPedAPlayer','GetEntityCoords',
 'vector3','GetHashKey','CreateCamera','DoesCamExist','GetCamCoord','GetCamFov','SetCamCoord',
 'PointCamAtCoord','SetCamFov','SetCamActive','IsCamActive','IsCamRendering',
 'IsGameplayCamRendering','RenderScriptCams','DestroyCam','Wait'}
 for _,n in ipairs(required) do requiref(e,n) end
 local function still()
  assertq(alive() and safeCurrent(c),'Camera probe cancelled')
 end
 local function poll(fn)
  for i=1,40 do
   still()
   if fn() then return true end
   if i<40 then call(e,'Wait',50) end
  end
  return false
 end
 still()
 assertq(poll(function()return call(e,'IsGameplayCamRendering')==true end),'Gameplay camera not available; no other camera will be overridden')
 local p=position(e,ownPlayer(e))
 local hash=call(e,'GetHashKey','DEFAULT_SCRIPTED_CAMERA')
 assertq(type(hash)=='number' and math.type(hash)=='integer' and hash~=0,'Scripted camera hash unavailable')
 local h=call(e,'CreateCamera',hash,false)
 assertq(int(h,1,0x7fffffff),'Camera creation refused')
 local requested,seen,cleaned,clean=false,false,false,false
 local function release()
  if cleaned then return clean end
  cleaned=true
  -- RenderScriptCams is global. Never disable it when another script view
  -- took over. The pending-start exception is valid only while gameplay is
  -- still rendering and this probe has not seen its own camera render yet.
  local exists=call(e,'DoesCamExist',h)
  if exists==false then clean=true;return true end
  if exists~=true then return false end
  local renderOK,rendering=pcall(call,e,'IsCamRendering',h)
  local gameplayOK,gameplay=pcall(call,e,'IsGameplayCamRendering')
  local ok=renderOK and gameplayOK
  local function safe(name,...)
   local success=pcall(call,e,name,...)
   if not success then ok=false end
  end
  if (renderOK and rendering==true) or (renderOK and requested and not seen and gameplayOK and gameplay==true) then
   safe('RenderScriptCams',false,false,0,true,false,0)
  end
  safe('SetCamActive',h,false)
  safe('DestroyCam',h,false)
  clean=ok and call(e,'DoesCamExist',h)==false
  return clean
 end
 cleanup(release)
 local function owned()
  still();assertq(call(e,'DoesCamExist',h)==true,'Own camera missing')
 end
 local function pose(x,y,z,fov)
  owned()
  local target=call(e,'vector3',p.x,p.y,p.z+.85)
  call(e,'SetCamCoord',h,call(e,'vector3',x,y,z),false)
  call(e,'PointCamAtCoord',h,target)
  call(e,'SetCamFov',h,fov)
  return poll(function()
   assertq(call(e,'DoesCamExist',h)==true,'Own camera missing during readback')
   local at=call(e,'GetCamCoord',h)
   local f=call(e,'GetCamFov',h)
   return at and validN(at.x,x-.05,x+.05) and validN(at.y,y-.05,y+.05) and validN(at.z,z-.05,z+.05)
     and validN(f,fov-.5,fov+.5)
  end)
 end
 local function mismatch(message)
  local removed=release()
  local restored=poll(function()return call(e,'IsGameplayCamRendering')==true end)
  metric(m,'gameplayRestored',restored)
  if not removed or not restored then return message..'; camera cleanup/restoration unavailable','BLOCKED' end
  return message,'FAIL'
 end
 if not pose(p.x+2.5,p.y+1.5,p.z+1.6,48) then return mismatch('Own first camera position/FOV readback differs') end
 metric(m,'initialPoseVerified',true)
 owned()
 assertq(call(e,'IsGameplayCamRendering')==true,'Another camera took over before activation')
 call(e,'SetCamActive',h,true)
 requested=true
 call(e,'RenderScriptCams',true,false,0,true,false,0)
 if not poll(function()
  local a=call(e,'IsCamActive',h);local drawing=call(e,'IsCamRendering',h)
  if drawing==true then seen=true end
  return a==true and drawing==true and call(e,'IsGameplayCamRendering')==false
 end) then
  return mismatch('Own camera never became active and rendering')
 end
 metric(m,'renderingVerified',true)
 -- Use the existing native setter signatures to exercise a second distinct
 -- pose. This is not a claim about native camera-to-camera interpolation.
 owned()
 assertq(call(e,'IsCamRendering',h)==true,'Own camera stopped rendering before second pose')
 if not pose(p.x-2.0,p.y+2.0,p.z+1.9,60) then return mismatch('Own second camera position/FOV readback differs') end
 metric(m,'secondPoseVerified',true)
 for _=1,5 do
  owned();assertq(call(e,'IsCamRendering',h)==true and call(e,'IsGameplayCamRendering')==false,'Own rendering interrupted')
  call(e,'Wait',50)
 end
 metric(m,'renderSamples',5)
 assertq(release(),'Own camera deletion unverified')
 local restored=poll(function()return call(e,'IsGameplayCamRendering')==true end)
 metric(m,'gameplayRestored',restored)
 assertq(restored,'Gameplay camera not restored; no further global camera action attempted')
 return 'Own camera activated; two exact coordinate/FOV readbacks, five rendering samples, deletion and return to gameplay verified locally. Visual flicker and remote evidence not assessed.'
end
-- Verify a bounded sampled transition between TWO own cameras. The actual
-- native-camera easing ABI is not established: use only the typed coordinate,
-- pointing and FOV primitives already exercised by this resource, and read
-- the final rendered view rather than just the requested handle state.
local function cameraInterp(e,c,m,cleanup,alive)
 local required={'PlayerPedId','DoesEntityExist','IsEntityAPed','IsPedAPlayer','GetEntityCoords','GetGameTimer',
 'vector3','GetHashKey','CreateCamera','DoesCamExist','GetCamCoord','GetCamFov','SetCamCoord',
 'PointCamAtCoord','SetCamFov','SetCamActive','IsCamActive','IsCamRendering','GetFinalRenderedCamCoord',
 'IsGameplayCamRendering','RenderScriptCams','DestroyCam','Wait'}
 for _,n in ipairs(required)do requiref(e,n)end
 local cams={};local requested,seen,cleaned,clean=false,false,false,false
 local function live()assertq(alive() and safeCurrent(c),'Camera interpolation cancelled')end
 local function match(at,x,y,z,tol)return at and validN(at.x,x-tol,x+tol) and validN(at.y,y-tol,y+tol) and validN(at.z,z-tol,z+tol)end
 local function poll(fn,n)
  for i=1,n or 40 do live();if fn() then return true end;if i<(n or 40) then call(e,'Wait',50) end end
  return false
 end
 local function release()
  if cleaned then return clean end;cleaned=true
  local all=true;local ownRender=false
  local function safe(n,...)local ok,v=pcall(call,e,n,...);if not ok then all=false end;return ok and v or nil end
  for _,h in ipairs(cams)do
   if safe('DoesCamExist',h)==true and safe('IsCamRendering',h)==true then ownRender=true end
  end
  local gameplay=safe('IsGameplayCamRendering')
  if ownRender or (requested and not seen and gameplay==true) then safe('RenderScriptCams',false,false,0,true,false,0) end
  for _,h in ipairs(cams)do
   local exists=safe('DoesCamExist',h)
   if exists==true then safe('SetCamActive',h,false);safe('DestroyCam',h,false) end
   local ok,remaining=pcall(call,e,'DoesCamExist',h)
   if not ok or remaining~=false then all=false end
  end
  clean=all;return clean
 end
 cleanup(release)
 live();assertq(call(e,'IsGameplayCamRendering')==true,'Gameplay view unavailable; no foreign camera touched')
 local p=position(e,ownPlayer(e));local hash=call(e,'GetHashKey','DEFAULT_SCRIPTED_CAMERA')
 assertq(type(hash)=='number' and math.type(hash)=='integer' and hash~=0,'Scripted camera hash unavailable')
 local function make()
  live();assertq(call(e,'IsGameplayCamRendering')==true,'Another camera acquired before preparation')
  local h=call(e,'CreateCamera',hash,false)
  assertq(int(h,1,0x7fffffff),'Camera create refused')
  for _,other in ipairs(cams)do assertq(other~=h,'Camera handles are not distinct')end
  cams[#cams+1]=h;assertq(call(e,'DoesCamExist',h)==true,'Camera allocation unreadable')
  return h
 end
 local a,b=make(),make()
 local target=call(e,'vector3',p.x,p.y,p.z+.8)
 local first={x=p.x+3,y=p.y,z=p.z+1.5,fov=48}
 local last={x=p.x,y=p.y+3,z=p.z+1.7,fov=64}
 local function has(h)assertq(call(e,'DoesCamExist',h)==true,'Own camera vanished')end
 local function pose(h,v)
  live();has(h);call(e,'SetCamCoord',h,call(e,'vector3',v.x,v.y,v.z),false)
  call(e,'PointCamAtCoord',h,target);call(e,'SetCamFov',h,v.fov)
  assertq(match(call(e,'GetCamCoord',h),v.x,v.y,v.z,.1) and validN(call(e,'GetCamFov',h),v.fov-.5,v.fov+.5),'Own camera pose/FOV readback differs')
 end
 pose(a,first);pose(b,last)
 assertq(call(e,'IsGameplayCamRendering')==true,'Foreign camera acquired')
 call(e,'SetCamActive',a,true);requested=true;call(e,'RenderScriptCams',true,false,0,true,false,0)
 local function rendering(h,v)
  has(h)
  if call(e,'IsCamRendering',h)==true then seen=true;return call(e,'IsGameplayCamRendering')==false and match(call(e,'GetFinalRenderedCamCoord'),v.x,v.y,v.z,.35) end
  return false
 end
 assertq(poll(function()return rendering(a,first)end),'Initial rendered view not confirmed')
 local start=call(e,'GetGameTimer');assertq(type(start)=='number' and math.type(start)=='integer','Monotonic game clock unavailable')
 local sampleCount=0;local middle=0;local previous=-1
 for i=1,32 do
  live();has(a);has(b)
  assertq(call(e,'IsCamRendering',a)==true and call(e,'IsGameplayCamRendering')==false,'Own camera lost rendering')
  local now=call(e,'GetGameTimer');assertq(type(now)=='number' and math.type(now)=='integer','Invalid game clock')
  local fraction=math.min(1,((now-start)&0xffffffff)/800)
  local nextPose={x=first.x+(last.x-first.x)*fraction,y=first.y+(last.y-first.y)*fraction,z=first.z+(last.z-first.z)*fraction,fov=first.fov+(last.fov-first.fov)*fraction}
  pose(a,nextPose)
  call(e,'Wait',50);live()
  assertq(rendering(a,nextPose),'Interpolated final rendered view differs or foreign camera took over')
  if fraction>previous+.01 then sampleCount=sampleCount+1;if fraction>=.15 and fraction<=.85 then middle=middle+1 end end
  previous=fraction
  if fraction==1 then break end
 end
 assertq(previous==1 and sampleCount>=5 and middle>=3,'Transition missing distinct intermediate rendered samples')
 live();assertq(rendering(a,last),'Endpoint view not attained before camera handoff')
 call(e,'SetCamActive',b,true);call(e,'SetCamActive',a,false)
 assertq(poll(function()return rendering(b,last)end),'Second own camera did not render endpoint')
 metric(m,'interpolatedRenderedSamples',sampleCount);metric(m,'intermediateRenderedSamples',middle);metric(m,'secondCameraEndpoint',true)
 assertq(release(),'Own camera deletion unverified')
 assertq(poll(function()return call(e,'IsGameplayCamRendering')==true end),'Gameplay camera not restored')
 metric(m,'gameplayRestored',true)
 return 'Two own cameras: sampled scripted position/FOV interpolation confirmed by final rendered camera coordinates and endpoint handoff; own handles removed. Native easing ABI, flicker and pixels not certified.'
end

local function focus(e,c,m,cleanup,alive)
 for _,n in ipairs({'IsNuiFocused','IsNuiFocusKeepingInput','SetNuiFocus','SetNuiFocusKeepInput',
  'SetGameKeyboardBlocked','SetGameMouseBlocked','Wait'})do requiref(e,n)end
 local function live()assertq(alive() and safeCurrent(c),'NUI focus probe cancelled')end
 live()
 local a,b=call(e,'IsNuiFocused'),call(e,'IsNuiFocusKeepingInput')
 assertq(c.focusRequested==true and a==true and b==false,'Inspector keyboard focus/keep-input baseline mismatch')
 metric(m,'initialFocused',true);metric(m,'initialKeepInput',false)
 -- These are documented resource-scoped input blockers, cleared on stop.
 -- Protect raw game controls before briefly releasing this inspector page's
 -- own focus. Do not inject any game key or collect a person's input.
 local keyboard,mouse=false,false
 local function unblock()
  local ok=true
  if mouse then local yes,v=pcall(call,e,'SetGameMouseBlocked',false);local released=yes and v~=false;if released then mouse=false end;ok=ok and released end
  if keyboard then local yes,v=pcall(call,e,'SetGameKeyboardBlocked',false);local released=yes and v~=false;if released then keyboard=false end;ok=ok and released end
  return ok
 end
 cleanup(unblock)
 keyboard=true;assertq(call(e,'SetGameKeyboardBlocked',true)~=false,'Own keyboard blocker refused')
 mouse=true;assertq(call(e,'SetGameMouseBlocked',true)~=false,'Own mouse blocker refused')
 call(e,'Wait',50);live();call(e,'SetNuiFocusKeepInput',false);call(e,'SetNuiFocus',false,false)
 local unfocused=false
 for i=1,15 do
  live()
  if call(e,'IsNuiFocused')==false and call(e,'IsNuiFocusKeepingInput')==false then unfocused=true;break end
  if i<15 then call(e,'Wait',50)end
 end
 assertq(unfocused,'NUI focus did not release or another page already holds it; no focus takeover attempted')
 metric(m,'releasedFocus',true)
 call(e,'Wait',50);live()
 -- Never reacquire if another resource has obtained keyboard or mouse focus.
 assertq(call(e,'IsNuiFocused')==false,'Another page gained focus; inspector did not steal it')
 call(e,'SetNuiFocusKeepInput',false);call(e,'SetNuiFocus',true,true)
 local restored=false
 for i=1,15 do
  live()
  if call(e,'IsNuiFocused')==true and call(e,'IsNuiFocusKeepingInput')==false then restored=true;break end
  if i<15 then call(e,'Wait',50)end
 end
 assertq(restored,'Inspector focus restoration not verified')
 metric(m,'restoredFocus',true);metric(m,'restoredKeepInput',false)
 -- Cleanup releases only this resource's raw-control blocking requests,
 -- never forces focus on cancel. Main inspector's close releases its page.
 assertq(unblock(),'Own input-block release calls failed')
 metric(m,'inputBlockReleaseAccepted',true)
 return 'Inspector requested and observed baseline focus, released it while issuing resource-local raw-control blockers, then reacquired only with no competing page. Focus and keep-input state restored; actual physical input routing, ESC/chat/F8 behavior and suppression pixels not certified.'
end
local function finish(s)
 if s.cleaned then return s.clean end;s.cleaned=true;local ok=true
 for i=#s.cleanup,1,-1 do local good,v=pcall(s.cleanup[i]);if not good or v~=true then ok=false end end
 s.clean=ok;return ok
end
function A.cancel()local s=active;active=nil;if s then finish(s) end end
function A.run(id,c)
 local route=routes[id];if not route or not safeCurrent(c) then return false,'Private local grant required' end
 if active then return false,'Previous state probe active' end
 local e=c.env or _ENV;if type(e.CreateThread)~='function' then return false,'Missing verified API: CreateThread' end
 local s={cleanup={}};active=s
 local function cleanup(f)s.cleanup[#s.cleanup+1]=f end
 local ok,why=pcall(requiref(e,'CreateThread'),function()
  if active~=s or not safeCurrent(c) then if active==s then active=nil end;finish(s);return end
  local m={};local good,msg,result=pcall(function()
   current(c)
   if route=='zone' then return zone(e,c,m,cleanup) elseif route=='prompt' or route=='prompt-options' then return prompt(e,c,m,cleanup,route=='prompt-options')
   elseif route=='settings' then return settings(e,c,m) elseif route=='voice' then return voice(e,c,m)
   elseif route=='player-bag' or route=='entity-bag' then return statebag(e,c,m,cleanup,route=='entity-bag')
   elseif route=='map' then return map(e,c,m,cleanup) elseif route=='door' then return readDoor(e,c,m)
   elseif route=='focus' then return focus(e,c,m,cleanup,function()return active==s end)
   elseif route=='camera' then return camera(e,c,m,cleanup,function()return active==s end)
   elseif route=='camera-interp' then return cameraInterp(e,c,m,cleanup,function()return active==s end)
   elseif route=='idle-camera' then return idleCamera(e,c,m,cleanup,function()return active==s end)
   elseif route=='waypoint' then return waypoint(e,c,m,cleanup,function()return active==s end)
   elseif route=='phone-pose' then return phonePose(e,c,m,cleanup,function()return active==s end) end
   error('Unknown probe',0)
  end)
  local clean=finish(s);if #s.cleanup>0 then metric(m,'cleanupVerified',clean)end
  if active==s then active=nil;if safeCurrent(c) and type(c.report)=='function' then c.report('READBACK',good and clean and (result or 'INCONCLUSIVE') or 'BLOCKED',good and clean and msg or 'Probe blocked: '..tostring(msg)..(clean and '' or '; own cleanup unverified'),m)end end
 end)
 if not ok then if active==s then active=nil end;finish(s);return false,tostring(why)end
 return true,'Scoped runtime readback started'
end
