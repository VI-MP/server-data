-- Actual vimp-qa event dispatch; use only bound remote actor's verified vehicle.
dofile('resources/vimp-qa/vehicle_observer.lua')
local callbacks,threads,reports={}, {},{};local clock=0;local case,rev,ped,sid,mode='D8',1,90,101,'remote-visual'
local nativeReads=0;local vehicleNet=122
exports={['vimp-qa-inspector']={GetSelection=function()return case,rev end,
 GetCaseActor=function(_,i,r)if i==case and r==rev then return ped,sid,mode end end,
 SetCaseReport=function(_,i,r,v)assert(i==case and r==rev);reports[#reports+1]=v;return true end}}
function AddEventHandler(n,f)callbacks[n]=f end
function CreateThread(f)threads[#threads+1]=coroutine.create(f)end
function Wait(ms)clock=clock+ms;coroutine.yield()end
function GetGameTimer()return clock end
function GetCurrentResourceName()return 'vimp-qa'end
local function car(h)assert(h==20,'outside verified bound vehicle');nativeReads=nativeReads+1 end
function DoesEntityExist(h)car(h);return true end
function IsEntityAVehicle(h)car(h);return true end
function GetEntityModel(h)car(h);return 0x123456789ABA0012 end
function NetworkGetEntityIsNetworked(h)car(h);return true end
function NetworkGetNetworkIdFromEntity(h)car(h);return vehicleNet end
function NetworkGetEntityFromNetworkId(n)assert(n==vehicleNet);return 20 end
function GetVehiclePedIsIn(h,last)assert(h==90 and last==false);return 20 end
function GetDriverSeatIndex(h)car(h);return -1 end
function GetVehicleMaxNumberOfPassengers(h)car(h);return 2 end
function GetPedInVehicleSeat(h,i)car(h);return i==-1 and 90 or 0 end
function GetEntityCoords(h,last)car(h);return{x=0,y=0,z=0}end
function GetEntitySpeed(h)car(h);return 0 end
function GetIsVehicleEngineRunning(h)car(h);return clock>2000 and clock<4000 end
local function tick(n)for i=1,n do for _,t in ipairs(threads)do if coroutine.status(t)~='dead'then local ok,e=coroutine.resume(t);assert(ok,e)end end end end
local function latest()return reports[#reports]end
local count=0;local function check(x,why)assert(x,why);count=count+1 end
dofile('resources/vimp-qa/client.lua')
local selected=callbacks['vimp-qa-inspector:selected'];local run=callbacks['vimp-qa-inspector:runRequested']
selected();check(latest().canRun,'private bound true')
run(case,rev);check(latest().status=='RUNNING','actual vehicle dispatch starts')
tick(130);check(latest().status=='INCONCLUSIVE' and latest().message:find('source reports'),'actual receiver only no pass')
local before=nativeReads;rev=2;mode='public-observer';selected();check(not latest().canRun,'public grant cannot run')
run(case,rev);tick(5);check(nativeReads==before,'public observer reads no vehicle natives')
mode='remote-visual';rev=3;selected();run(case,rev);tick(1)
before=nativeReads;mode='public-observer';tick(1);check(latest().status=='ABORTED' and nativeReads==before,'mode changed aborts before native read')
mode='remote-visual';rev=4;selected();run(case,rev);tick(1)
before=nativeReads;ped=91;tick(1);check(latest().status=='ABORTED' and nativeReads==before,'actor changed aborts before native read')
ped=90;rev=5;selected();run(case,rev);tick(1);vehicleNet=123;tick(1)
check(latest().status=='BLOCKED' and latest().message:find('identity changed'),'net ID changed during observation')
rev=6;mode=nil;selected();before=nativeReads;run(case,rev);tick(2)
check(nativeReads==before and not latest().canRun,'missing mode fails closed')
print('bound vehicle observer dispatch: '..count..' checks passed')
