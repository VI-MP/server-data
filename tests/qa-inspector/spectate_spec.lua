-- Actual observer callback loop with a mock Inspector/native boundary.
dofile('resources/vimp-qa/motion.lua')
dofile('resources/vimp-qa/spectate.lua')
local callbacks,thread,reports
local clock,case,rev,ped,sid,gen,finishCalls,opts
local function reset(extra)
 callbacks={};thread=nil;reports={};clock=0;case='I5';rev=1;ped=3;sid=11;gen=2;finishCalls=0;opts=extra or {}
end
reset()
function AddEventHandler(n,f)callbacks[n]=f end
function CreateThread(f)thread=coroutine.create(f)end
function Wait(ms)clock=clock+ms;coroutine.yield()end
function GetCurrentResourceName()return 'vimp-qa'end
function GetGameTimer()return clock end
local function v(x,y,z)return {x=x,y=y,z=z}end
exports={['vimp-qa-inspector']={
 GetSelection=function()return case,rev end,
 GetCaseActor=function(_,id,r)assert(id==case and r==rev);return ped,sid end,
 GetBoundCameraState=function(_,id,r)
  assert(id==case and r==rev)
  if opts.noCamera or ped==nil or (opts.noCameraLate and clock>=200) then return nil,'no bound camera' end
  local x=opts.still and 0 or clock*.001
  return {generation=gen,actor=v(x,0,1),expected=v(x+2,0,2),actual=v(x+2+(opts.badPose and 1 or 0),0,2),fov=opts.badFov and 30 or 48}
 end,
 FinishBoundCameraObservation=function(_,id,r,g,a)
  assert(id==case and r==rev and g==gen and a==sid,'stale finish')
  finishCalls=finishCalls+1;ped=nil;sid=nil
  return {removed=not opts.noCleanup,gameplay=not opts.noGameplay}
 end,
 SetCaseReport=function(_,id,r,row)assert(case==id and rev==r);reports[#reports+1]=row;return true end}}
local function run(extra)
 reset(extra);dofile('resources/vimp-qa/client.lua')
 callbacks['vimp-qa-inspector:selected']()
end
local function tick(n)for i=1,n do local ok,why=coroutine.resume(thread);assert(ok,why)end end
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local function latest()return reports[#reports]end
local function metric(label)for _,m in ipairs(latest().metrics or {})do if m.label==label then return m.value end end end
local function start()callbacks['vimp-qa-inspector:runRequested'](case,rev)end
run();check(latest().canRun,'ready only bound camera');start();check(latest().status=='RUNNING','runner starts')
tick(130);check(latest().status=='INCONCLUSIVE' and finishCalls==1 and latest().message:find('followed',1,true),'bounded follow and terminal retained')
check(metric('Render samples')>=100 and metric('Camera follow samples')>3 and metric('Own camera removed')=='yes' and metric('Gameplay camera rendering')=='yes','measured actual samples and cleanup')
run({still=true});start();tick(130);check(latest().status=='INCONCLUSIVE' and latest().message:find('insufficient',1,true) and metric('Camera follow samples')==0,'still actor not certified')
for _,bad in ipairs({'badPose','badFov'})do run({[bad]=true});start();tick(1);check(latest().status=='FAIL' and finishCalls==1,bad)end
for _,bad in ipairs({'noCleanup','noGameplay'})do run({[bad]=true});start();tick(130);check(latest().status=='BLOCKED' and finishCalls==1,bad)end
run({noCamera=true});check(latest().status=='BLOCKED' and not latest().canRun,'missing camera denied');start();tick(2);check(finishCalls==0,'nothing released')
run({noCameraLate=true});start();tick(5);check(latest().status=='ABORTED' and finishCalls==1,'lost render, only exact old camera released')
run();start();tick(1);gen=3;tick(1);check(latest().status=='ABORTED' and finishCalls==0,'generation takeover left untouched')
run();start();tick(1);ped=4;sid=12;tick(1);check(latest().status=='ABORTED' and finishCalls==0,'changed actor not released')
run();start();tick(1);rev=2;tick(1);check(finishCalls==0,'navigation no stale finish')
run();start();tick(1);callbacks.onClientResourceStop('vimp-qa');check(finishCalls==1,'observer stop releases exactly its active private observation')
run();start();tick(1);callbacks.onClientResourceStop('vimp-qa-inspector');check(finishCalls==0,'Inspector stop delegates own lifecycle instead of calling stopped resource')
print(('bound spectate observer: %d PASS (mock Inspector/runtime)'):format(count))
