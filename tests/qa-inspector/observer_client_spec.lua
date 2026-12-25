-- Mock engine boundary; exercise the actual observer resource's revision and actor checks.
dofile('resources/vimp-qa/motion.lua')
local callbacks,threads,reports={},{},{};local clock=0;local case,rev,ped,sid='F3',1,90,101;local nativeReads=0
exports={['vimp-qa-inspector']={GetSelection=function()return case,rev end,
 GetCaseActor=function(_,i,r)if i==case and r==rev then return ped,sid end end,
 SetCaseReport=function(_,i,r,v)reports[#reports+1]={id=i,rev=r,result=v};return true end}}
function AddEventHandler(n,f)callbacks[n]=f end
function CreateThread(f)threads[#threads+1]=coroutine.create(f)end
function Wait(ms)clock=clock+ms;coroutine.yield()end
function GetGameTimer()return clock end
function GetEntityCoords(h)assert(h==90,'outside bound actor');nativeReads=nativeReads+1;return {x=math.min(clock,2000)*.001,y=0,z=0}end
function GetEntityHeading(h)assert(h==90);return clock<2000 and 0 or math.pi end
function GetEntitySpeed(h)assert(h==90);return clock<2000 and 1 or 0 end
function GetCurrentResourceName()return 'vimp-qa'end
local function tick(n)for i=1,n do for _,t in ipairs(threads)do if coroutine.status(t)~='dead'then local ok,e=coroutine.resume(t);assert(ok,e)end end end end
local function latest()return reports[#reports].result end
local checks=0;local function check(x,label)assert(x,label);checks=checks+1 end
dofile('resources/vimp-qa/client.lua')
callbacks['vimp-qa-inspector:selected']();check(latest().canRun,'bound F3 ready')
callbacks['vimp-qa-inspector:runRequested']('F3',1);check(latest().status=='RUNNING','actual observer starts')
tick(130);check(latest().status=='INCONCLUSIVE' and latest().message:find('Motion sampled',1,true),'completed receiver-only not certified')
check(nativeReads>=100,'50ms sampling')
case,rev='F7',2;callbacks['vimp-qa-inspector:selected']();check(latest().status=='BLOCKED' and not latest().canRun,'required native flag unavailable')
function IsPedJumping(h)return false end;function IsEntityInAir(h)return false end
callbacks['vimp-qa-inspector:selected']();check(latest().canRun,'capabilities now ready')
callbacks['vimp-qa-inspector:runRequested']('F7',2);check(latest().status=='RUNNING','second case starts');tick(2)
local before=nativeReads;ped=91;tick(1);check(latest().status=='ABORTED' and nativeReads==before,'actor replacement aborts before reading new entity')
case,rev,ped,sid='F3',3,nil,nil;callbacks['vimp-qa-inspector:selected']();check(not latest().canRun,'no authorized actor, no run')
print('remote observer actual callback integration: '..checks..' PASS, mocked native boundary')
