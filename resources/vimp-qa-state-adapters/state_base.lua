QAState={}
local Q=QAState
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<1e12 end
local function boolean(v) return type(v)=='boolean' end
local function integer(v) return finite(v) and v%1==0 end
Q.integer=integer
Q.finite=finite
-- Field schema deliberately bounded. Missing native/readback is explicitly BLOCKED.
Q.vehicle={
 {key='model',type='model'},{key='engineRunning',type='boolean'},{key='body',type='number',tol=.04,min=0,max=1.2},
 {key='engineHealth',type='number',tol=.04,min=0,max=1.2},{key='tankHealth',type='number',tol=.04,min=0,max=1.2},
 {key='dead',type='boolean'},{key='driveable',type='boolean'},{key='siren',type='boolean'},
 {key='deformationKind',type='enum',values={CLEAN=true,DEFORMED=true}},{key='deformationGroups',type='integer',min=0,max=256},{key='deformationPoints',type='integer',min=0,max=2048},{key='deformationChecksum',type='digest',informational=true},
 {key='lock',type='integer',min=0,max=20},{key='headlightLBroken',type='boolean'},{key='headlightRBroken',type='boolean'}
}
for i=0,5 do
 Q.vehicle[#Q.vehicle+1]={key='door'..i,type='door'}
 Q.vehicle[#Q.vehicle+1]={key='doorBroken'..i,type='boolean'}
 Q.vehicle[#Q.vehicle+1]={key='tyre'..i,type='boolean'}
 Q.vehicle[#Q.vehicle+1]={key='window'..i,type='boolean'}
end
Q.ped={{key='model',type='model'},{key='dead',type='boolean'},{key='health',type='integer',min=0,max=100000},
 {key='animPlaying',type='boolean'},{key='animPhase',type='number',tol=.2,min=0,max=1.1,informational=true},
 {key='animSamples',type='integer',min=0,max=3,informational=true},{key='animPhaseChanged',type='boolean',informational=true}}
local function ok(f,v)
 if f.type=='boolean' then return boolean(v)
 elseif f.type=='model' then return type(v)=='string' and #v==18 and v:match('^0x%x+$')~=nil and v~='0x0000000000000000'
 elseif f.type=='enum' then return f.values[v]==true
 elseif f.type=='digest' then return type(v)=='string' and #v==8 and v:match('^%x+$')~=nil
 elseif f.type=='door' then return v=='OPEN' or v=='SHUT' or v=='TRANSITION'
 elseif f.type=='number' or f.type=='integer' then return finite(v) and (f.type~='integer' or integer(v)) and v>=f.min and v<=f.max end
 return false
end
function Q.schema(kind) return kind=='vehicle' and Q.vehicle or kind=='npc' and Q.ped or nil end
function Q.clean(kind,report)
 if type(report)~='table' or not Q.schema(kind) then return {} end
 local a={}
 for _,f in ipairs(Q.schema(kind))do if ok(f,report[f.key]) then a[f.key]=report[f.key] end end
 return a
end
function Q.classifyDoor(v)
 if not finite(v) or v<0 or v>1.01 then return nil end
 if v<.1 then return 'SHUT' end
 if v>=.3 then return 'OPEN' end
 return 'TRANSITION'
end
function Q.read(env,name,...)
 local fn=env[name]
 if type(fn)~='function' then return nil end
 local good,a,b,c=pcall(fn,...)
 if good then return a,b,c end
end
local function model(x)
 if type(x)~='number' or math.type(x)~='integer' or x==0 then return nil end
 local success,out=pcall(string.format,'0x%016X',x)
 if success then return out end
end
-- Documented VDF1 wire layout; bounded read-only parsing, no geometry uploads.
function Q.deformation(raw,wantedModel)
 if type(wantedModel)~='string' or wantedModel=='0x0000000000000000' or type(raw)~='string' or #raw<24 or #raw>24+512+24576 or raw:sub(1,4)~='VDF1' then return nil end
 local success,stamp,m,g,p,offset=pcall(string.unpack,'<I4I8I4I4',raw,5)
 if not success or stamp~=1794606036 or model(m)~=wantedModel or g>256 or p>2048 or ((g==0)~=(p==0)) or #raw~=24+2*g+12*p then return nil end
 local last=-1
 for i=1,g do
  local id;id,offset=string.unpack('<I2',raw,offset)
  if id<=last or id>=4096 then return nil end;last=id
 end
 for i=1,p*3 do
  local value;value,offset=string.unpack('<f',raw,offset)
  if not finite(value) or math.abs(value)>64 then return nil end
 end
 local checksum=2166136261
 for i=1,#raw do checksum=((checksum~raw:byte(i))*16777619)&0xffffffff end
 return {kind=g==0 and 'CLEAN' or 'DEFORMED',groups=g,points=p,checksum=string.format('%08X',checksum)}
end
function Q.capture(env,kind,h,anim)
 local r=Q.read
 if not integer(h) or h<=0 or r(env,'DoesEntityExist',h)~=true then return {} end
 local k=kind=='vehicle' and 'IsEntityAVehicle' or kind=='npc' and 'IsEntityAPed'
 if not k or r(env,k,h)~=true then return {} end
 if kind=='npc' and r(env,'IsPedAPlayer',h)~=false then return {} end
 local v={model=model(r(env,'GetEntityModel',h)),dead=r(env,'IsEntityDead',h)}
 if kind=='vehicle' then
  v.engineRunning=r(env,'GetIsVehicleEngineRunning',h)
  v.body=r(env,'GetVehicleBodyHealth',h);v.engineHealth=r(env,'GetVehicleEngineHealth',h);v.tankHealth=r(env,'GetVehiclePetrolTankHealth',h)
  -- Driveability's two BOOL arguments in the VI:MP native table are not documented semantically.
  -- Do not guess them. Record dead and health, driveability is a manually validated gap.
  v.siren=r(env,'IsVehicleSirenOn',h);v.lock=r(env,'GetVehicleDoorLockStatus',h)
  local shape=Q.deformation(r(env,'GetVehicleDeformationData',h),v.model)
  if shape then v.deformationKind=shape.kind;v.deformationGroups=shape.groups;v.deformationPoints=shape.points;v.deformationChecksum=shape.checksum end
  v.headlightLBroken=r(env,'GetIsLeftVehicleHeadlightDamaged',h);v.headlightRBroken=r(env,'GetIsRightVehicleHeadlightDamaged',h)
  for i=0,5 do
   v['door'..i]=Q.classifyDoor(r(env,'GetVehicleDoorAngleRatio',h,i))
   v['doorBroken'..i]=r(env,'IsVehicleDoorDamaged',h,i)
   -- Tyre mode false reads burst, not completely destroyed; schema requires real bool.
   v['tyre'..i]=r(env,'IsVehicleTyreBurst',h,i,false)
   v['window'..i]=r(env,'IsVehicleWindowIntact',h,i)
  end
 elseif kind=='npc' then
  v.health=r(env,'GetEntityHealth',h)
  if type(anim)=='table' and type(anim.dict)=='string' and type(anim.clip)=='string' then
   local d,c=r(env,'GetHashKey',anim.dict),r(env,'GetHashKey',anim.clip)
   if integer(d) and integer(c) then
    v.animPhase=r(env,'GetEntityAnimCurrentTime',h,d,c)
    -- Caller supplies a verified task selector since the table only specifies an int.
    if integer(anim.selector) and anim.selector>=0 and anim.selector<=127 then v.animPlaying=r(env,'IsEntityPlayingAnim',h,d,c,anim.selector) end
   end
  end
 end
 return Q.clean(kind,v)
end
function Q.compare(kind,a,b)
 a,b=Q.clean(kind,a),Q.clean(kind,b)
 local rows,counts={},{MATCH=0,DIFF=0,BLOCKED=0,INFO=0,INCONCLUSIVE=0}
 for _,f in ipairs(Q.schema(kind) or {}) do
  local x,y=a[f.key],b[f.key]
  local s
  if x==nil or y==nil then s='BLOCKED'
  elseif f.informational then s='INFO'
  elseif x=='TRANSITION' or y=='TRANSITION' then s='INCONCLUSIVE'
  elseif f.key=='lock' and (x==0 or y==0) then s='INCONCLUSIVE' -- not known
  elseif f.tol then s=math.abs(x-y)<=f.tol and 'MATCH' or 'DIFF'
  else s=x==y and 'MATCH' or 'DIFF' end
  counts[s]=counts[s]+1
  rows[#rows+1]={key=f.key,owner=x,witness=y,status=s}
 end
 -- A snapshot does not prove smoothness, exact timing, model capability, or complete physics.
 local verdict=counts.DIFF>0 and 'DIFFERENCE_OBSERVED' or counts.BLOCKED>0 and 'PARTIAL_OBSERVATION' or 'OBSERVED_MATCH_NOT_VISUAL_PASS'
 return {rows=rows,counts=counts,verdict=verdict}
end
-- The expected fixture state is independently checked against observed owner readback.
-- No auto PASS even when both agree: the two copies could be equally wrong.
function Q.stimulus(stage,owner,server)
 if stage==nil or stage=='observe' then return 'OBSERVE_ONLY' end
 if stage=='engine-on' or stage=='engine-off' then
  if type(owner.engineRunning)~='boolean' then return 'BLOCKED' end
  return owner.engineRunning==(stage=='engine-on') and 'STIMULUS_OBSERVED' or 'MISSING_STIMULUS'
 elseif stage=='intact' then
  if owner.body==nil or owner.engineHealth==nil or owner.dead==nil then return 'BLOCKED' end
  return owner.body>=.96 and owner.engineHealth>=.96 and owner.dead==false and 'STIMULUS_OBSERVED' or 'MISSING_STIMULUS'
 elseif stage=='damaged' then
  if owner.body==nil or owner.engineHealth==nil then return 'BLOCKED' end
  return (owner.body<.9 or owner.engineHealth<.9) and 'STIMULUS_OBSERVED' or 'MISSING_STIMULUS'
 elseif stage=='wreck' then
  if type(owner.dead)~='boolean' then return 'BLOCKED' end
  return owner.dead and 'STIMULUS_OBSERVED' or 'MISSING_STIMULUS'
 elseif stage=='lights-on' or stage=='lights-off' then
  if not server or not server.lightsKnown or server.lights==nil then return 'BLOCKED' end
  -- Source telemetry, not source/observer visual readback.
  return server.lights==(stage=='lights-on' and 1 or 0) and 'SERVER_REPORTED_ONLY' or 'MISSING_STIMULUS'
 end
 return 'BLOCKED'
end
function Q.serverVehicle(env,id)
 local r=Q.read
 local known,lights,high=r(env,'GetVehicleLightsState',id)
 local out={lightsKnown=known==true}
 if known==true and (lights==0 or lights==1) and (high==0 or high==1) then out.lights=lights;out.high=high end
 out.body=r(env,'GetVehicleBodyHealth',id)
 out.engineHealth=r(env,'GetVehicleEngineHealth',id)
 out.lock=r(env,'GetVehicleDoorLockStatus',id)
 out.siren=r(env,'IsVehicleSirenOn',id)
 return out
end
