-- Real finite locomotion adapter is reused, only game native boundaries are mocked.
dofile('resources/vimp-qa-inspector/locomotion.lua')
dofile('resources/vimp-qa-inspector/appearance.lua')
local A=QAAppearance
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local a,b=0x6B13B6B43F959856,0xFBF1DAE41545B75D
local function harness(opts)
 opts=opts or {};local peds={};local resident={};local thread,reports=nil,{};local t=0;local live=true;local id=10
 local calls={created={},deleted=0,request=0,release=0,turns={[a]=0,[b]=0},stop={[a]=0,[b]=0}}
 function GetGameTimer()return t end
 function CreateThread(fn)thread=coroutine.create(fn)end
 function Wait(ms)
  t=t+ms
  for _,ped in pairs(peds)do
   if ped.target and not (opts.stuckB and ped.model==b) then ped.heading=ped.target end
  end
  coroutine.yield()
 end
 function GetCurrentServerEndpoint()return '127.0.0.1:7791'end
 function PlayerPedId()return 1 end
 function IsPedInAnyVehicle()return false end
 function GetEntityCoords(h)
  if h==1 then return {x=10,y=20,z=30}end
  local p=peds[h];return p and {x=p.x,y=p.y,z=p.z}
 end
 function GetGroundZFor_3dCoord()return true,30 end
 function IsModelValid(k)return k==a or (k==b and not opts.noB)end
 function IsModelAPed(k)return k==a or k==b end
 function RequestModel(k)resident[k]=true;calls.request=calls.request+1 end
 function HasModelLoaded(k)return resident[k]==true end
 function SetModelAsNoLongerNeeded(k)calls.release=calls.release+1 end
 function CreatePed(kind,model,x,y,z,heading,net,host)
  assert(kind==4 and net==false and host==false);local k=tonumber(model);assert(k==a or k==b)
  assert(next(peds)==nil,'one rig at a time, previous cleaned')
  id=id+1;peds[id]={model=k,x=x,y=y,z=z,heading=0,stopped=true};calls.created[#calls.created+1]=k;return id
 end
 function DeletePed(h)assert(peds[h]);peds[h]=nil;calls.deleted=calls.deleted+1 end
 function DoesEntityExist(h)return h==1 or peds[h]~=nil end
 function IsEntityAPed(h)return h==1 or peds[h]~=nil end
 function IsPedAPlayer(h)return h==1 end
 function GetEntityModel(h)return peds[h] and peds[h].model end
 function NetworkGetEntityIsNetworked(h)assert(peds[h]);return false end
 function NetworkGetNetworkIdFromEntity(h)assert(peds[h]);return 0 end
 function SetBlockingOfNonTemporaryEvents(h,v)assert(peds[h] and v)end
 function SetEntityInvincible(h,v)assert(peds[h] and v)end
 function FreezeEntityPosition(h,v)assert(peds[h]);peds[h].frozen=v end
 function SetEntityCollision(h,x,y,z)assert(peds[h] and not x and not y and not z)end
 function IsEntityVisible(h)return peds[h]~=nil end
 function GetEntityAlpha(h)assert(peds[h]);return 255 end
 function IsEntityOnScreen(h)return peds[h]~=nil end
 function GetGamePool(k)local t={};if k=='CPed'then t={1};for h in pairs(peds)do t[#t+1]=h end end;return t end
 function vector3(x,y,z)return {x=x,y=y,z=z}end
 function GetEntityHeading(h)assert(peds[h]);return peds[h].heading end
 function GetEntitySpeed(h)assert(peds[h]);return 0 end
 function IsPedStopped(h)assert(peds[h]);return peds[h].stopped end
 function ClearPedTasks(h,a,b)assert(peds[h] and a==false and b==false);peds[h].target=nil end
 function TaskStandStill(h,ms)assert(peds[h] and ms==-1);calls.stop[peds[h].model]=calls.stop[peds[h].model]+1;peds[h].stopped=true end
 function TaskTurnPedToFaceCoord(h,v,ms)
  local p=peds[h];assert(p and not p.frozen and ms==1800);p.target=math.atan(-(v.x-p.x),v.y-p.y);p.stopped=false;calls.turns[p.model]=calls.turns[p.model]+1
 end
 local ctx={mode='local-visual',current=function()return live end,
 report=function(stage,status,msg,metrics)reports[#reports+1]={stage=stage,status=status,msg=msg,metrics=metrics}end}
 local function step()if coroutine.status(thread)~='dead'then local ok,err=coroutine.resume(thread);assert(ok,err)end end
 local function finish()for _=1,300 do step();if coroutine.status(thread)=='dead' then return end end;error('timeout')end
 return {ctx=ctx,step=step,finish=finish,calls=calls,peds=peds,report=function()return reports[#reports]end,cancel=function()live=false;A.cancel()end}
end
local case='VIS.ANIM.RETARG'
do local w=harness()
 check(A.run(case,w.ctx),'retarget selected');w.step();check(w.report().status=='RUNNING' and #w.calls.created==1,'first real rig scenario running')
 w.finish();check(w.report().status=='INCONCLUSIVE' and w.calls.created[1]==a and w.calls.created[2]==b,'distinct verified model keys, not visual pass')
 check(w.calls.turns[a]==2 and w.calls.turns[b]==2 and w.calls.stop[a]==2 and w.calls.stop[b]==2,'identical native turn/rest sequence observed independently')
 check(w.calls.deleted==2 and w.calls.request==2 and w.calls.release==2 and next(w.peds)==nil,'rig and model claims cleaned')
end
do local w=harness({noB=true})
 check(A.run(case,w.ctx),'missing rig preflight');w.finish()
 check(w.report().status=='BLOCKED' and #w.calls.created==0,'does not silently reduce two-rig test to one')
end
do local w=harness({stuckB=true})
 check(A.run(case,w.ctx),'bad second movement');w.finish()
 check(w.report().status=='FAIL' and #w.calls.created==2 and w.calls.deleted==2 and next(w.peds)==nil,'actual second rig motion mismatch not concealed')
end
do local w=harness()
 check(A.run(case,w.ctx),'cancel first rig');w.step();w.cancel();w.finish()
 check(#w.calls.created==1 and w.calls.deleted==1 and next(w.peds)==nil and w.report().status=='RUNNING','cancellation does not start second or publish stale result')
end
print(('retarget native two-rig sequence: %d checks PASS'):format(count))
