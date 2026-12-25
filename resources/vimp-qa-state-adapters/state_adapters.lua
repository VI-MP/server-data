-- VI:MP QA-state execution adapters. Read-only by default. No live server mutation.
-- Load state_base.lua before this file; runner supplies validated private lab permissions.
local Q=assert(QAState,'load state_base.lua first')
QAStateAdapters={}
local M=QAStateAdapters
local R=Q.read
local function finite(v)return Q.finite(v)end
local function int(v,min,max)return Q.integer(v) and v>=min and v<=max end
local function bool(v)if type(v)=='boolean' then return v end end
local function num(v,min,max)if finite(v) and v>=min and v<=max then return v end end
local function model(v)if type(v)=='number' and math.type(v)=='integer' and v~=0 then return ('0x%016X'):format(v)end end
local function stringkey(v)if type(v)=='string' and #v==18 and v:match('^0x%x+$') and v~='0x0000000000000000' then return v:upper():gsub('^0X','0x') end end
local function point(v)
 local ok,x,y,z=pcall(function()return v.x,v.y,v.z end)
 if ok and num(x,-100000,100000) and num(y,-100000,100000) and num(z,-100000,100000) then return {x=x,y=y,z=z} end
end
local function u32(v)if int(v,0,4294967295) then return v end end
local function boundedString(v,max)if type(v)=='string' and #v<=max then return v end end
local function canonicalArray(t)
 if type(t)~='table' or #t>512 then return nil end
 local out={}
 for i=1,#t do if not u32(t[i]) then return nil end;out[#out+1]=('%08X'):format(t[i]) end
 table.sort(out);return table.concat(out,',')
end
local function canonicalOutfit(rows)
 if type(rows)~='table' or #rows==0 or #rows>256 then return nil end
 local out={}
 for _,r in ipairs(rows)do
  if type(r)~='table' or not (u32(r.hash) and r.hash~=0 and u32(r.variant) and u32(r.category) and r.category~=0) then return nil end
  out[#out+1]=('%08X:%08X:%08X'):format(r.hash,r.variant,r.category)
 end
 table.sort(out);return table.concat(out,',')
end
local function installed(t)
 if type(t)~='table' or t.pending~=false or not stringkey(t.model) or not u32(t.kit) or not u32(t.preset) then return nil end
 local parts=canonicalArray(t.installed)
 if not parts then return nil end
 return ('%s/%08X/%08X/%s'):format(stringkey(t.model),t.kit,t.preset,parts)
end
local function fieldNative(e,h,name,type_,min,max,...)
 local v=R(e,name,h,...)
 if type_=='b' then return bool(v) elseif type_=='n' then return num(v,min,max) elseif type_=='i' and int(v,min,max) then return v end
end
local function vehicleNet(e,h)
 local v=R(e,'GetVehiclePedIsIn',h,false)
 if v==0 then return 0 elseif int(v,1,2147483647) then
  local n=R(e,'NetworkGetNetworkIdFromEntity',v);if int(n,1,65535) then return n end
 end
end
local function seatNet(e,h,i)
 local v=R(e,'GetPedInVehicleSeat',h,i)
 if v==0 then return 0 elseif int(v,1,2147483647) then
  local n=R(e,'NetworkGetNetworkIdFromEntity',v);if int(n,1,65535) then return n end
 end
end
local simple={
 engineRunning={'GetIsVehicleEngineRunning','b'},body={'GetVehicleBodyHealth','n',0,1.2},
 engineHealth={'GetVehicleEngineHealth','n',0,1.2},tankHealth={'GetVehiclePetrolTankHealth','n',0,1.2},
 dead={'IsEntityDead','b'},onFire={'IsEntityOnFire','b'},siren={'IsVehicleSirenOn','b'},sirenAudio={'IsVehicleSirenAudioOn','b'},
 lock={'GetVehicleDoorLockStatus','i',0,20},headlightLBroken={'GetIsLeftVehicleHeadlightDamaged','b'},headlightRBroken={'GetIsRightVehicleHeadlightDamaged','b'},
 roof={'GetConvertibleRoofState','i',0,4294967295},alarm={'IsVehicleAlarmActivated','b'},dirt={'GetVehicleDirtLevel','n',0,100},
 speed={'GetEntitySpeed','n',0,1000},health={'GetEntityHealth','i',0,100000},
 walking={'IsPedWalking','b'},running={'IsPedRunning','b'},still={'IsPedStill','b'},onFoot={'IsPedOnFoot','b'},
 ragdoll={'IsPedRagdoll','b'},fleeing={'IsPedFleeing','b'},cowerRaw={'IsPedCowering','i',-2147483648,2147483647},
 human={'IsPedHuman','b'},melee={'IsPedInMeleeCombat','b'},meleeTask={'IsPedRunningMeleeTask','b'},sittingVehicle={'IsPedSittingInAnyVehicle','b'},
 ambientSpeech={'IsAmbientSpeechPlaying','b'},scriptedSpeech={'IsScriptedSpeechPlaying','b'},inWater={'IsEntityInWater','b'},
 inAir={'IsEntityInAir','b'},swimming={'IsPedSwimming','b'},swimmingUnder={'IsPedSwimmingUnderWater','b'},
 stoppedAtLights={'IsVehicleStoppedAtTrafficLights','b'},searchlight={'IsVehicleSearchlightOn','b'}
}
-- No getters invented for client headlights, horn, indicator or tank pointer outputs.
local function readfield(f,e,h,n,ctx,cache)
 if simple[f] then local s=simple[f];return fieldNative(e,h,s[1],s[2],s[3],s[4]) end
 if f=='model' then return model(R(e,'GetEntityModel',h))
 elseif f=='position' then return point(R(e,'GetEntityCoords',h,false))
 elseif f=='rotation' then return point(R(e,'GetEntityRotation',h,2))
 elseif f=='heading' then return num(R(e,'GetEntityHeading',h),-36000,36000)
 elseif f=='sharedId' then local id=R(e,'NetworkGetNetworkIdFromEntity',h);if int(id,0,65535) then return id end
 elseif f=='localControl' then return bool(R(e,'NetworkHasControlOfEntity',h))
 elseif f=='owner' then
  local idx=R(e,'NetworkGetEntityOwner',h)
  if idx==-1 then return -1 elseif int(idx,0,65535) then local id=R(e,'GetPlayerServerId',idx);if int(id,1,65535) then return id end end
 elseif f=='vehicleNet' then return vehicleNet(e,h)
 elseif f=='plate' then return boundedString(R(e,'GetVehicleNumberPlateText',h),8)
 elseif f=='sign' then return boundedString(R(e,'GetVehicleSignText',h),3)
 elseif f=='tuning' then
  if not cache.tuningRead then cache.tuningRead=true;cache.tuning=installed(R(e,'GetVehicleTuning',h)) end
  return cache.tuning
 elseif f=='deformationKind' or f=='deformationGroups' or f=='deformationPoints' or f=='deformationChecksum' then
  if not cache.shapeRead then cache.shapeRead=true;cache.shape=Q.deformation(R(e,'GetVehicleDeformationData',h),model(R(e,'GetEntityModel',h))) end
  local k=({deformationKind='kind',deformationGroups='groups',deformationPoints='points',deformationChecksum='checksum'})[f]
  return cache.shape and cache.shape[k]
 elseif f=='animPlaying' or f=='animPhase' then
  local a=ctx.animation
  if type(a)~='table' or a.verified~=true or type(a.dict)~='string' or type(a.clip)~='string' or #a.dict>120 or #a.clip>120 then return nil end
  local d,c=R(e,'GetHashKey',a.dict),R(e,'GetHashKey',a.clip)
  if not (int(d,-2147483648,4294967295) and int(c,-2147483648,4294967295)) then return nil end
  if f=='animPlaying' then if int(a.selector,0,127) then return bool(R(e,'IsEntityPlayingAnim',h,d,c,a.selector)) end
  else return num(R(e,'GetEntityAnimCurrentTime',h,d,c),0,1.1) end
 elseif f=='scenario' then
  if ctx.scenarioVerified==true and int(ctx.scenarioHash,-2147483648,4294967295) then return bool(R(e,'IsPedUsingScenarioHash',h,ctx.scenarioHash)) end
 elseif f=='outfit' or f=='outfitDenied' or f=='outfitCount' then
  if not n or n==0 then return nil end
  if not cache.outfitRead then cache.outfitRead=true;cache.outfitRows,cache.outfitReason=R(e,'GetSharedNpcOutfit',n);cache.outfit=canonicalOutfit(cache.outfitRows) end
  if f=='outfit' then return cache.outfit
  elseif f=='outfitCount' then if cache.outfit then return #cache.outfitRows end
  else if cache.outfitRows==nil and cache.outfitReason=='not owner' then return true elseif cache.outfit then return false end end
 elseif f=='radioLocal' then
  -- Only player's current radio state, not the remote vehicle's station/audio.
  local ped=R(e,'PlayerPedId')
  if int(ped,1,2147483647) and R(e,'GetVehiclePedIsIn',ped,false)==h then local v=R(e,'GetPlayerRadioStationIndex');if int(v,-1,1024) then return v end end
 end
 local i=f:match('^door(%d)$')
 if i then return Q.classifyDoor(R(e,'GetVehicleDoorAngleRatio',h,tonumber(i))) end
 i=f:match('^doorBroken(%d)$')
 if i then return bool(R(e,'IsVehicleDoorDamaged',h,tonumber(i))) end
 i=f:match('^tyre(%d)$')
 if i then return bool(R(e,'IsVehicleTyreBurst',h,tonumber(i),false)) end
 i=f:match('^window(%d)$')
 if i then return bool(R(e,'IsVehicleWindowIntact',h,tonumber(i))) end
 i=f:match('^seat(-?%d+)$')
 if i then return seatNet(e,h,tonumber(i)) end
 -- Explicitly unknown client APIs and semantics (must remain absent):
 -- headlights, highBeams, indicators, horn, fuel, driveable, detachedParts, paint/livery, carry/death cause, police task.
end
M.ids={}
local function list(...)
 local v={}
 for _,s in ipairs({...})do for x in s:gmatch('[^ ]+')do v[#v+1]=x end end
 return v
end
local function indexed(prefix)
 local t={};for i=0,5 do t[#t+1]=prefix..i end;return table.concat(t,' ')
end
local doors=indexed('door');local broken=indexed('doorBroken');local tyres=indexed('tyre');local windows=indexed('window')
local base='model sharedId owner localControl position';local move=base..' heading speed'
local pedMove=move..' walking running still onFoot'
local pedAnim=base..' scenario animPlaying animPhase walking still'
local pedHealth=base..' health dead ragdoll'
local vehicle=base..' rotation speed engineRunning body engineHealth dead'
local vehDesign=base..' tuning plate sign paint livery'
local geom='deformationKind deformationGroups deformationPoints deformationChecksum detachedParts'
local function add(id,kind,fields,mode,requirements,limits)
 assert(not M.ids[id],id)
 M.ids[id]={id=id,kind=kind,fields=list(fields),mode=mode,requirements=requirements,limitations=limits or ''}
end
local function d(id,f,mode,req,limits)add(id,'vehicle',f,mode or 'paired-readback',req,limits)end
local function n(id,f,mode,req,limits)add(id,'npc',f,mode or 'paired-readback',req,limits)end
-- All official vehicle state cases. Mode documents what is actually executable.
d('D1',vehDesign,'paired-readback','A settled authorized model/kit/parts change, owner and observer','Paint/livery visual; sign may be local-only')
d('D2',base..' '..doors,'paired-readback','Manually open/shut supported doors, hood, trunk; settled snapshots','Invalid slots/model specific are visual N/A')
d('D3',base..' lock','paired-readback','Manual lock/unlock; unknown lock 0 is INCONCLUSIVE')
d('D4',base..' headlights highBeams headlightLBroken headlightRBroken','server-readback+visual','Toggle lights; server GetVehicleLightsState telemetry and source/witness visual confirmation','Client lights getter absent')
d('D5',base..' indicators','visual+identity','Turn/hazard signals, observe both views','No verified client indicator getter')
d('D6',base..' horn','visual+identity','Consent to in-game horns; observe owner/witness','No verified horn getter; no audio capture')
d('D7',base..' siren sirenAudio','paired-readback+visual','Supported emergency model and voluntary siren toggle','Siren appearance/audio must be visually/aurally observed, not recorded')
d('D8',base..' engineRunning','paired-readback','Manually stop/start engine, repeat both states')
d('D9',base..' radioLocal radioVehicle','local-context+manual','Both consented testers inside same vehicle, station index optional, no song playback or recording by adapter','Only local current radio station index known')
d('D10',vehicle..' tankHealth onFire','paired-readback+visual','Source vehicle already damaged while parked in safe game fixture','Smoke visual; no fire/explosion created here')
d('D11',base..' '..geom..' '..broken,'paired-readback+visual','Existing damaged fixture; compare accepted VDF1 summary and broken doors','Detached exterior parts visual')
d('D12',base..' '..tyres..' '..windows,'paired-readback','Disposable damaged fixture without script attack; compare broken parts','Model slot validity manual')
d('D13',vehicle..' onFire '..broken..' '..tyres..' '..windows..' '..geom,'paired-readback+visual','Existing wreck, source dead true; observe disappearance separately','No explosion stimulus or auto destruction')
d('D14',vehicle..' onFire','paired-readback+visual','Existing isolated burning game fixture; no ignition command')
d('D15',base..' roof','paired-readback+visual','Convertible model confirmed; owner toggles roof','Raw state integer/hash; no guessed state enum')
d('D16',base..' alarm','paired-readback+visual','Supported car alarm voluntarily activated then stopped')
d('D17',base..' dirt','paired-readback+visual','Known dirty car, clean via ordinary game interaction')
d('D18',base..' tankHealth engineRunning fuel battery','paired-readback+visual','Record fuel/battery actual UI separately; tank health not fuel level','No validated pointer-output adapter for fuel/battery')
-- Shared NPC cases. Never generate combat/crime tasks or control shared NPCs.
n('N1',pedMove,'paired-readback+visual','Existing shared pedestrian walking; compare network ID and locomotion across several timed frames')
n('N2',pedMove,'multi-entity-readback','Explicit authorized shared NPC IDs from both perspectives; compare membership/owners, two or more')
n('N3',pedMove,'paired-readback+manual-handover','Owner goes away naturally then rejoin; compare same-generation network identity')
n('N4',pedAnim,'paired-readback+visual','Existing scenario NPC, supplied verified scenario hash or dict/clip/selector; observe phase')
n('N5',pedAnim..' fleeing cowerRaw ragdoll','paired-readback+visual','Existing natural reaction or dedicated local idle/hands-up fixture; no scripted attack')
n('N6',pedHealth,'paired-readback+visual','Observe already incurred virtual NPC health state; no attack command')
n('N7',pedHealth,'paired-readback+visual','Existing dead shared ped; record persistence/removal; do not revive')
n('N8',base..' vehicleNet sittingVehicle','paired-readback','Known seated shared NPC; compare vehicle net ID; seat observation via QA.EXTRA.NPC.SEAT')
n('N9',pedHealth..' melee meleeTask','paired-readback+visual','Observe scene already in game; no forced weapons or combat')
n('N10',pedMove..' fleeing','paired-readback+visual','Observe authorized existing game scenario; no forced pursuit or arrest behavior')
n('N11',base..' ambientSpeech scriptedSpeech','paired-readback+manual','Natural NPC ambient speech indicators; no speech/music recording')
n('N12',pedMove..' human inAir inWater swimming','paired-readback+visual','Actual authorized animal fixture; classify human false; verify model and movement separately')
n('N13',pedAnim,'paired-readback+visual','Observe existing permitted NPC service/interaction scene; no robbery mechanics scripted')
n('N14',pedHealth..' melee meleeTask','paired-readback+visual','Observe already present game reaction; no fight task')
n('N15',pedHealth..' carryState','visual+identity','Authorized existing carry scene; compare model/position/state,'..' no actor edits','Carry-state getter/args not verified')
-- Traffic, ownership and population. Light signal itself not equated to stopped-at-light.
d('T1',vehicle..' seat-1','paired-readback+visual','Shared traffic vehicle in motion and driver identity, not scripted duplicate')
d('T2',vehicle..' seat-1','paired-readback+visual','Existing parked shared vehicle, verify stationary and empty seat')
d('T3',vehicle..' seat-1','paired-readback+manual-handover','Authorized roadworthy empty or naturally changing seat in QA fixture; compare driver before/after; no scripted eject')
d('T4',vehicle..' horn','paired-readback+visual','Observe natural reaction without artificially starting a crash')
d('T5',base..' stoppedAtLights','paired-readback+visual','Observe stopped-at-traffic-light status; signal colors independently visible','Does not expose signal light color')
d('T6',vehicle..' siren sirenAudio','paired-readback+visual','Existing emergency traffic; observe state/behavior, not force response')
add('T7','mixed',vehicle..' seat-1','multi-entity-readback','Use explicit allowlisted network IDs of both clients; compare membership and owner')
-- Extended state cases. Other teams cover V/K gameplay locomotion independently.
n('QA.WORLD.PED.SHARED',pedMove,'paired-readback+manual-handover','True shared NPC ID; compare same-generation owner and witness')
n('QA.EXTRA.ANIMAL.TERRAIN',pedMove..' human','paired-readback+visual','Known animal, rest/walk/run/stop without harm')
n('QA.EXTRA.ANIMAL.WATERAIR',pedMove..' human inWater inAir swimming swimmingUnder','paired-readback+visual','Compatible naturally active animal fixture; do not force movement')
n('QA.EXTRA.ANIMAL.REACTION',pedMove..' human fleeing cowerRaw','paired-readback+visual','Natural approach, no harm; identify same animal')
n('QA.EXTRA.NPC.GROUP',pedMove..' ambientSpeech','multi-entity-readback','Explicit group of two or more net IDs; observe orientation/conversation apart')
n('QA.EXTRA.NPC.ATTIREOWNER',base..' outfit outfitDenied outfitCount','owner-readback+manual-mutation','Explicit fixture; owner reading, observer receives not-owner; removal adapter separate')
n('QA.EXTRA.NPC.SCENARIO',pedAnim,'paired-readback+manual-handover','Verified scenario hash or clip; owner leaves/re-enters, identity continuity')
n('QA.EXTRA.NPC.SEAT',base..' vehicleNet sittingVehicle','paired-readback+visual','Known seated NPC; sample corresponding network vehicle seats separately')
n('QA.EXTRA.NPC.ROLE',pedAnim,'paired-readback+visual','Known fixture role; role intent/mission state verified manually, not inferred from pose')
d('QA.EXTRA.VEHICLE.MOTORBIKE',vehicle..' seat-1 seat0','paired-readback+visual','Known bike fixture; capture rotation and motion, observe pedal/lean')
d('QA.EXTRA.VEHICLE.WATER',vehicle..' inWater seat-1 seat0','paired-readback+visual','Known boat fixture and consented pilot; observe wake separately')
d('QA.EXTRA.VEHICLE.AIR',vehicle..' inAir seat-1 seat0','paired-readback+visual','Known aircraft and consented pilot; actual rotor/gear/flap visually inspected')
d('QA.EXTRA.VEHICLE.TRAIN',vehicle..' seat-1','paired-readback+visual','Only actual shared train if build supports; otherwise BLOCKED, no fake spawn')
d('QA.EXTRA.VEHICLE.TOW',vehicle..' trailerLink','multi-entity-readback+visual','Known trailer and tow net IDs; compare positions and actual coupling visually','No verified link getter')
d('QA.EXTRA.VEHICLE.NATURAL-ACCESS',base..' seat-1 seat0 seat1 seat2 '..doors,'paired-readback+visual','Natural door/seat claim staged by consenting actors; sample phases')
d('QA.EXTRA.VEHICLE.SIGN-PLATE',vehDesign,'paired-readback+visual','Same model, full plate changes, sign may be local-only')
d('QA.EXTRA.VEHICLE.MECHANISMS',base..' engineRunning siren sirenAudio lock roof alarm dirt headlights highBeams indicators horn radioLocal '..doors,'paired-readback+visual','One mechanism at a time; explicit expected state, visual unsupported fields')
d('QA.EXTRA.VEHICLE.PARKED-HANDOVER',vehicle..' seat-1 '..geom,'paired-readback+manual-handover','Owner exits/leaves normally then new owner; same generation')
d('QA.EXTRA.VEHICLE.VELOCITY-COLLISION',vehicle..' '..geom,'multi-entity-readback+visual','Two isolated controlled vehicles; compare naturally observed convergence, no scripted collision')
add('QA.EXTRA.VEHICLE.DENSITY-MIX','mixed',vehicle..' seat-1','multi-entity-readback','Explicit fixture IDs; no broad world mutation, compare membership/generation')
n('QA.CLIENT.NPC.OUTFIT.OWNER',base..' outfit outfitDenied outfitCount','owner-readback','GetSharedNpcOutfit only owner; observer deny expected')
n('QA.CLIENT.NPC.OUTFIT.REMOVE',base..' outfit outfitDenied outfitCount','explicit-disposable-mutation','Owner only; run removal only after verified explicit safe fixture consent; re-read separately')
add('QA.EXT.TRAINER.POPULATION.MEDIA','mixed',base..' speed inWater inAir','multi-entity-readback+visual','Water/rail population only if actually shared; explicit IDs, no simulated spawn')
d('QA.EXT.TRAINER.VEHICLE.REPAIR',vehicle..' '..geom..' '..broken..' '..tyres..' '..windows,'paired-readback+visual','Vehicle repaired by operator in isolated fixture; compare before/after, no repair command')
d('QA.EXT.TRAINER.RADIO.STATE',base..' radioLocal radioVehicle','local-context+manual','Station numeric read only; no music/audio capture')
n('QA.EXT.VISE.NPC.DIRECTOR',pedAnim..' fleeing cowerRaw','multi-entity-readback+visual','Explicit shared IDs or local fixtures separately; no artificial network NPC creation')
M.readfield=readfield
local vehicleOnly={engineRunning=true,body=true,engineHealth=true,tankHealth=true,siren=true,sirenAudio=true,lock=true,headlightLBroken=true,headlightRBroken=true,roof=true,alarm=true,dirt=true,plate=true,sign=true,tuning=true,deformationKind=true,deformationGroups=true,deformationPoints=true,deformationChecksum=true,stoppedAtLights=true,searchlight=true,radioLocal=true,headlights=true,highBeams=true,indicators=true,horn=true,fuel=true,battery=true,driveable=true,detachedParts=true,paint=true,livery=true,radioVehicle=true,trailerLink=true}
local npcOnly={health=true,walking=true,running=true,still=true,onFoot=true,ragdoll=true,fleeing=true,cowerRaw=true,human=true,melee=true,meleeTask=true,sittingVehicle=true,ambientSpeech=true,scriptedSpeech=true,swimming=true,swimmingUnder=true,vehicleNet=true,scenario=true,animPlaying=true,animPhase=true,outfit=true,outfitDenied=true,outfitCount=true,carryState=true}
local function applies(field,kind)
 if field:match('^door%d$') or field:match('^doorBroken%d$') or field:match('^tyre%d$') or field:match('^window%d$') or field:match('^seat%-?%d+$') then return kind=='vehicle' end
 if vehicleOnly[field] then return kind=='vehicle' elseif npcOnly[field] then return kind=='npc' end
 return true
end
local function ids(ctx,many)
 local a=ctx.fixtureNetIds
 if type(a)~='table' or #a==0 or #a>16 then return nil,'explicit 1–16 fixture network IDs required' end
 local out,seen={},{}
 for _,n in ipairs(a)do
  if not int(n,1,65535) or seen[n] then return nil,'invalid/duplicate fixture network ID' end
  seen[n]=true
  if many or n==ctx.netId or (#a==1 and ctx.netId==nil) then out[#out+1]=n end
 end
 if #out==0 then return nil,'target ID is not in fixture allowlist' end
 return out
end
local function auth(ctx)
 return type(ctx)=='table' and ctx.authorized==true and ctx.lab==true and type(ctx.env)=='table' and
       (ctx.role=='owner' or ctx.role=='observer' or ctx.role=='server')
end
local function result(id,status,message,payload)
 local r=payload or {};r.caseId=id;r.status=status;r.message=message;r.canRun=false;return r
end
local function entityKind(e,h)
 if not int(h,1,2147483647) or R(e,'DoesEntityExist',h)~=true then return nil end
 if R(e,'IsEntityAVehicle',h)==true then return 'vehicle' end
 if R(e,'IsEntityAPed',h)==true and R(e,'IsPedAPlayer',h)==false then return 'npc' end
end
function M.describe(id)return M.ids[id]end
function M.serverReadback(ctx)
 local id=type(ctx)=='table' and ctx.caseId
 local d=M.ids[id]
 if not d or d.kind~='vehicle' or not auth(ctx) or ctx.role~='server' or ctx.scopeVerified~=true then
  return result(id,'BLOCKED','server readback requires trusted scoped private QA context')
 end
 local a,why=ids(ctx,false);if not a then return result(id,'BLOCKED',why) end
 local n=a[1];local e=ctx.env
 if R(e,'DoesEntityExist',n)~=true or R(e,'GetEntityType',n)~=2 then return result(id,'BLOCKED','vehicle not present on server')end
 local p=Q.serverVehicle(e,n);local known=p.lightsKnown==true
 p.body=num(p.body,0,1.2);p.engineHealth=num(p.engineHealth,0,1.2);p.lock=int(p.lock,0,20) and p.lock or nil
 p.siren=bool(p.siren)
 return result(id,'INCONCLUSIVE','server state readback, not observer render proof',{mode='server-readback',netId=n,server=p,metrics={{label='Lights known',value=known and 1 or 0}}})
end
local USED={}
local function removeOutfit(ctx,d,entry)
 local e=ctx.env;local piece=ctx.piece
 if ctx.allowMutation~=true or ctx.disposableFixture~=true or ctx.pieceVerified~=true or ctx.role~='owner' or
  type(piece)~='table' or not u32(piece.hash) or piece.hash==0 or not u32(piece.variant) or not u32(piece.category) or piece.category==0 or
  type(ctx.runId)~='string' or #ctx.runId==0 or #ctx.runId>100 or USED[ctx.runId] then
  return result(d.id,'BLOCKED','requires single explicit disposable owner fixture mutation, verified piece and new run ID')
 end
 local count=0;for _ in pairs(USED)do count=count+1 end
 if count>=32 then return result(d.id,'BLOCKED','mutation budget reached; restart QA resource, no automatic retry') end
 if R(e,'NetworkGetEntityFromNetworkId',entry.netId)~=entry.handle or R(e,'NetworkHasControlOfEntity',entry.handle)~=true then
  return result(d.id,'ABORTED','fixture ownership or handle changed')
 end
 local before=R(e,'GetSharedNpcOutfit',entry.netId)
 if not canonicalOutfit(before) then return result(d.id,'BLOCKED','owner outfit unavailable') end
 local matches,variant=0,nil
 for _,x in ipairs(before) do if x.hash==piece.hash and x.category==piece.category then matches=matches+1;variant=x.variant end end
 if matches~=1 or variant~=piece.variant then return result(d.id,'BLOCKED','garment absent, changed or ambiguous') end
 if type(e.RemoveSharedNpcOutfitPiece)~='function' then return result(d.id,'BLOCKED','native wrapper unavailable') end
 USED[ctx.runId]=true
 -- Exactly one documented targeted mutation. No retries/rollback — fixture MUST be disposable.
 local ok,why=R(e,'RemoveSharedNpcOutfitPiece',entry.netId,piece.hash,piece.variant,piece.category)
 if ok~=true then return result(d.id,'BLOCKED','game refused removal: '..(boundedString(why,100) or 'unknown reason')) end
 return result(d.id,'INCONCLUSIVE','removal requested; read outfit after streaming and visually inspect, no claim of application',{requested=true,netId=entry.netId})
end
function M.run(ctx)
 local id=type(ctx)=='table' and ctx.caseId
 local d=M.ids[id]
 if not d then return result(id,'BLOCKED','case is not covered by state module') end
 if not auth(ctx) or ctx.scopeVerified~=true then return result(id,'BLOCKED','requires authorized scoped private laboratory context') end
 if ctx.role=='server' then return M.serverReadback(ctx) end
 local e=ctx.env;local many=d.mode:find('multi%-entity')~=nil
 local entries={}
 if ctx.localFixture==true then
  -- Local-only created entity, verified against caller's handle ledger. Cannot prove network sync.
  if many or ctx.fixtureOwned~=true or not int(ctx.fixtureHandle,1,2147483647) then return result(id,'BLOCKED','local fixture needs single resource-owned handle in ledger') end
  local h=ctx.fixtureHandle
  if R(e,'NetworkGetEntityIsNetworked',h)~=false then return result(id,'BLOCKED','local fixture is networked or membership unknown') end
  entries[1]={handle=h,netId=0}
 else
  local a,why=ids(ctx,many);if not a then return result(id,'BLOCKED',why)end
  for _,n in ipairs(a)do entries[#entries+1]={handle=R(e,'NetworkGetEntityFromNetworkId',n),netId=n}end
 end
 local rows,observed,missing,absent={},0,0,0
 for _,entry in ipairs(entries)do
  local h,n=entry.handle,entry.netId
  local kind=entityKind(e,h)
  local row={netId=n,fields={},unavailable={},kind=kind or 'unknown',scope='absent'}
  if kind and (kind==d.kind or d.kind=='mixed') then
   local current=R(e,'NetworkGetNetworkIdFromEntity',h)
   if (n==0 and R(e,'NetworkGetEntityIsNetworked',h)==false) or current==n then
    local control=R(e,'NetworkHasControlOfEntity',h)
    if n>0 and not many and ((ctx.role=='owner' and control~=true) or (ctx.role=='observer' and control~=false)) then
     return result(id,'ABORTED','owner/observer control no longer matches the authorized paired role')
    end
    row.scope='visible';local cache={}
    if id=='QA.CLIENT.NPC.OUTFIT.REMOVE' and ctx.action=='remove' then
     if n<=0 then return result(id,'BLOCKED','target must be genuine shared NPC')end
     return removeOutfit(ctx,d,entry)
    end
    for _,f in ipairs(d.fields)do if applies(f,kind) then
     local value=readfield(f,e,h,n,ctx,cache)
     if value~=nil then row.fields[f]=value;observed=observed+1
     else row.unavailable[#row.unavailable+1]=f;missing=missing+1 end
    end end
   end
  end
  if row.scope~='visible' then absent=absent+1 end
  rows[#rows+1]=row
 end
 local status=observed==0 and 'BLOCKED' or 'INCONCLUSIVE'
 local message=(observed==0 and 'No valid entity state readbacks in scope' or 'State readbacks captured; paired/stable/visual verification remains')
 if ctx.localFixture==true then message='LOCAL FIXTURE ONLY; shared replication not tested' end
 return result(id,status,message,{mode=d.mode,rows=rows,observed=observed,unavailable=missing,absent=absent,
  requirements=d.requirements,limitations=d.limitations,metrics={{label='Observed reads',value=observed},{label='Missing reads',value=missing},{label='Absent fixtures',value=absent}}})
end
local info={position=true,rotation=true,heading=true,speed=true,owner=true,localControl=true,animPhase=true,deformationChecksum=true,
 sign=true,radioLocal=true,outfit=true,outfitCount=true,outfitDenied=true,cowerRaw=true,ambientSpeech=true,scriptedSpeech=true}
local tolerance={body=.04,engineHealth=.04,tankHealth=.04,dirt=.1}
local function comparable(f,a,b)
 if info[f] or type(a)~=type(b) or a=='TRANSITION' or b=='TRANSITION' or f=='lock' and (a==0 or b==0) then return nil end
 if type(a)=='number' and finite(a) and finite(b) then return math.abs(a-b)<=(tolerance[f] or 0) end
 if type(a)=='boolean' or type(a)=='string' then return a==b end
end
function M.compare(caseId,owner,witness,meta)
 -- The trusted runner, not clients, verifies roles, same generation and time-aligned settled checkpoints.
 if not M.ids[caseId] or type(meta)~='table' or meta.authorized~=true or meta.lab~=true or meta.sameGeneration~=true then
  return result(caseId,'BLOCKED','comparison requires verified private fixture generation and role mapping') end
 if type(owner)~='table' or type(witness)~='table' or owner.caseId~=caseId or witness.caseId~=caseId or type(owner.rows)~='table' or type(witness.rows)~='table' or #owner.rows>16 or #witness.rows>16 then
  return result(caseId,'BLOCKED','invalid readback pair')end
 local om,wm={},{}
 for _,r in ipairs(owner.rows)do if type(r)~='table' or not int(r.netId,1,65535) or om[r.netId] or type(r.fields)~='table' then return result(caseId,'BLOCKED','invalid source identity') end;om[r.netId]=r end
 for _,r in ipairs(witness.rows)do if type(r)~='table' or not int(r.netId,1,65535) or wm[r.netId] or type(r.fields)~='table' then return result(caseId,'BLOCKED','invalid witness identity') end;wm[r.netId]=r end
 local matches,diffs,unknown,absent=0,0,0,0
 local stimulusMatch,stimulusMissing,stimulusUnknown=0,0,0
 local fields={}
 local expected=type(meta.expect)=='table' and meta.expect or nil
 for net,a in pairs(om)do
  local b=wm[net]
  if not b or a.scope~='visible' or b.scope~='visible' then absent=absent+1
  elseif a.kind~=b.kind then diffs=diffs+1;fields[#fields+1]={netId=net,key='kind',match=false}
  else
   for _,f in ipairs(M.ids[caseId].fields)do
    if applies(f,a.kind) then
     local x,y=a.fields[f],b.fields[f]
     local same=comparable(f,x,y)
     if x==nil or y==nil or same==nil then unknown=unknown+1
     elseif same==true then matches=matches+1 else diffs=diffs+1;fields[#fields+1]={netId=net,key=f,match=false}end
     if expected and expected[f]~=nil then
      local target=expected[f];local equal=comparable(f,x,target)
      if equal==false then stimulusMissing=stimulusMissing+1;fields[#fields+1]={netId=net,key=f,sourceStimulus=false}
      elseif equal==true then stimulusMatch=stimulusMatch+1 else stimulusUnknown=stimulusUnknown+1 end
     end
    end
   end
   if caseId=='QA.CLIENT.NPC.OUTFIT.OWNER' then
    if a.fields.outfitDenied==false and b.fields.outfitDenied==true then matches=matches+1
    elseif a.fields.outfitDenied==true or b.fields.outfitDenied==false then diffs=diffs+1 else unknown=unknown+1 end
   end
  end
 end
 for net in pairs(wm)do if not om[net] then absent=absent+1 end end
 -- FAIL only when external runner has qualified settled/stable measurements; absence is not proof of deletion.
 local verdict='INCONCLUSIVE';local msg='Readbacks compared; no visual certification'
 if stimulusMissing>0 or stimulusUnknown>0 then msg='Expected source stimulus missing or not read back; no sync failure concluded'
 elseif diffs>0 and meta.settled==true and meta.repeatConfirmed==true then verdict='FAIL';msg='Repeated settled readback discrepancy observed' end
 if matches==0 and diffs==0 then verdict='BLOCKED';msg='No comparable stable state fields from both scopes' end
 return result(caseId,verdict,msg,{matches=matches,differences=diffs,unknown=unknown,absent=absent,fields=fields,stimulusMatch=stimulusMatch,stimulusMissing=stimulusMissing,stimulusUnknown=stimulusUnknown,
  metrics={{label='Matching fields',value=matches},{label='Differing fields',value=diffs},{label='Unknown/informational',value=unknown},{label='Missing scoped IDs',value=absent}}})
end
return M
