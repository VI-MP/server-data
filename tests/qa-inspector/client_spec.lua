local C,E,H,N,T,X={},{},{},{},{},{};local messages,requests,steps,camCalls,positions={},{},{},{},{};local clock=10;local focus=false;local otherCamera=false;local camera=nil;local scripted=false;local entity={[5]={x=10,y=20,z=30},[6]={x=11,y=22,z=30},[7]={x=15,y=25,z=30}};local localPed=5;local invoking=nil;local created=100;local destroyed={};local keep=false
local paused,loading=false,false
function IsPauseMenuActive()return paused end
function VimpIsLoadingScreenShown()return loading end
function GetGameTimer()return clock end
function RegisterCommand(n,f)C[n]=f end
function RegisterNetEvent(n,f)E[n]=f end
function AddEventHandler(n,f)H[n]=f end
function RegisterNUICallback(n,f)N[n]=f end
local autoCaseAck=true
function TriggerServerEvent(n,...)
 requests[#requests+1]={n=n,...}
 if autoCaseAck and n=='vimp-qa-inspector:caseRequest' and E['vimp-qa-inspector:caseAccepted'] then E['vimp-qa-inspector:caseAccepted'](...) end
end
function TriggerEvent(n,...)steps[#steps+1]={n=n,...}end
function SendNUIMessage(m)messages[#messages+1]=m end
function exports(n,f)X[n]=f end
function GetInvokingResource()return invoking end
function PlayerPedId()return localPed end
local remoteMap={[9]=6,[10]=7};function GetPlayerFromServerId(id)return remoteMap[id] and 1000+id or -1 end
function GetPlayerServerId(idx)return idx-1000 end
function GetPlayerPed(idx)return remoteMap[idx-1000] or 0 end
function DoesEntityExist(h)return entity[h]~=nil end
function IsEntityAPed(h)return entity[h]~=nil end
function GetEntityCoords(h)return entity[h] end
function DoesCamExist(h)return h==camera end
function CreateCamera(hash,flag)created=created+1;camera=created;camCalls[#camCalls+1]='create';return camera end
function SetCamActive(h,val)camCalls[#camCalls+1]=val and 'active' or 'inactive' end
function SetCamCoord(h,v,b)positions[#positions+1]=v end
function PointCamAtCoord()end
function SetCamFov()end
function RenderScriptCams(v,...)scripted=v;camCalls[#camCalls+1]=v and 'render' or 'unrender'end
function DestroyCam(h,b)destroyed[#destroyed+1]=h;if h==camera then camera=nil end end
function IsCamRendering(h)return h==camera and scripted and not otherCamera end
function IsGameplayCamRendering()return not scripted and not otherCamera end
function GetHashKey()return 1 end
function vector3(x,y,z)return {x=x,y=y,z=z}end
function SetNuiFocus(k,m)focus=k end
function SetNuiFocusKeepInput(v)keep=v end
function IsNuiFocused()return focus end
function CreateThread(fn)T[#T+1]=coroutine.create(fn)end
function Wait(ms)coroutine.yield(ms)end
function GetCurrentResourceName()return 'vimp-qa-inspector'end
local function tick()clock=clock+16;for _,t in ipairs(T)do if coroutine.status(t)~='dead' then local ok,r=coroutine.resume(t);assert(ok,r) end end end
for _,f in ipairs({'catalog','orbit','suite','appearance','client'})do assert(loadfile('resources/vimp-qa-inspector/'..f..'.lua'))() end
local count=0;local function check(ok,label)assert(ok,label);count=count+1 end
local function state()return messages[#messages]end
local function cb(n,body)local out;N[n](body,function(r)assert(not out,'callback twice');out=r end);assert(out,'callback absent');return out end
local function body(data)local s=state();local d={token=s.token,rev=s.rev};for k,v in pairs(data or {})do d[k]=v end;return d end
local function open()C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000);tick()end
local function trusted(fn,...)invoking='vimp-qa';local a,b=fn(...);invoking=nil;return a,b end
check(#QAInspectorCatalog==421,'catalog count');C.qa_inspect();check(not focus and #requests==1,'requires permission');E['vimp-qa-inspector:permission'](false);check(not focus,'denied no focus');
open();check(focus and scripted and state().camera=='tracking','camera and focus');check(state().status=='NOT_RUN' and state().targetMode=='preview' and not state().canRun,'honest preview');
local old=positions[#positions];check(cb('qaOrbit',body({dx=100,dy=-20,dz=-100})).ok,'rotate accepted');tick();local new=positions[#positions];check(new.x~=old.x and new.y~=old.y,'orbit moved');check(cb('qaOrbit',body({dx=0/0,dy=0,dz=0})).ok==false,'nan rejected');entity[5]={x=13,y=20,z=30};tick();check(math.abs(positions[#positions].x-new.x-3)<0.0001,'follows ped');
local prev=state();check(cb('qaSelect',body({id=QAInspectorCatalog[2].id})).ok,'select second');check(state().caseId==QAInspectorCatalog[2].id and state().status=='NOT_RUN','case changed');check(cb('qaSelect',{token=prev.token,rev=prev.rev,id=QAInspectorCatalog[3].id}).ok==false,'stale rev');
check(X.SetCaseTarget(state().caseId,state().rev,6)==false,'untrusted adapter');check(trusted(X.SetCaseTarget,state().caseId,state().rev,6)==true,'trusted actor');check(state().targetMode=='case','case mode');
check(trusted(X.SetCaseReport,state().caseId,state().rev,{status='PASS',runId='fixture-01',metrics={{label='Latency',value=36,unit='ms'}},canRun=true})==true,'trusted metrics');check(state().status=='PASS' and state().metrics[1].value==36,'real adapter status');
local last=state();check(cb('qaSelect',body({id=QAInspectorCatalog[3].id})).ok,'next case');check(state().targetMode=='awaiting' and state().camera=='unavailable' and state().status=='NOT_RUN','not old case');check(trusted(X.SetCaseReport,last.caseId,last.rev,{status='PASS'})==false,'stale runner report rejected');
local n=count;local calls=#camCalls;check(trusted(X.SetCaseTarget,state().caseId,state().rev,7)==true,'switch camera target');check(#camCalls==calls,'no repeated render toggle');tick();check(state().targetMode=='case','tracking next');entity[7]=nil;tick();check(focus and camera==nil and state().camera=='unavailable','missing actor releases camera but UI remains');
check(cb('qaPreview',body({})).ok,'explicit local preview');tick();check(state().targetMode=='preview' and camera~=nil,'preview returns');local tok=state().token;local rev=state().rev;check(cb('qaClose',{token=tok,rev=rev}).ok,'close');check(not focus and not scripted and camera==nil,'restore focus and gameplay');check(cb('qaClose',{token=tok,rev=rev}).ok==false,'idempotent stale close');
open();local renderCount=#camCalls;otherCamera=true;tick();check(not focus and camera==nil,'close on takeover');local stopped=false;for i=renderCount+1,#camCalls do if camCalls[i]=='unrender' then stopped=true end end;check(not stopped,'never turn off other camera');
otherCamera=false;scripted=false;focus=true;C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000);check(camera==nil and focus,'other NUI not stolen');focus=false;open();H.onClientResourceStop('vimp-qa-inspector');check(not focus and camera==nil and not scripted,'resource stop cleanup');
open();E['vimp-qa-inspector:permission'](false);check(not focus and camera==nil,'revoke cleanup');
open();clock=clock+901000;tick();check(not focus and camera==nil,'TTL cleanup');
local orbit=QAOrbit.new();for i=1,500 do assert(QAOrbit.adjust(orbit,1000,1000,1000))end;check(orbit.radius==9 and orbit.pitch<=math.rad(65),'orbit max clamps');for i=1,500 do assert(QAOrbit.adjust(orbit,-1000,-1000,-1000))end;check(orbit.radius==1.45 and orbit.pitch>=math.rad(-8),'orbit min clamps');check(QAOrbit.pose(orbit,0/0,0,0)==nil,'bad coordinates rejected');
entity[7]={x=15,y=25,z=30};open();local selected=state();E['vimp-qa-inspector:caseActor'](selected.caseId,selected.rev-1,9);check(state().targetMode=='preview','stale map ignored');E['vimp-qa-inspector:caseActor'](selected.caseId,selected.rev,9);check(state().targetMode=='bound' and state().status=='NOT_RUN','manual binding camera only')
check(X.GetCaseActor(state().caseId,state().rev)==nil,'untrusted observer lookup forbidden')
check(trusted(X.GetCaseActor,state().caseId,state().rev-1)==nil,'stale actor lookup forbidden')
local ped,sid=trusted(X.GetCaseActor,state().caseId,state().rev)
check(ped==6 and sid==9,'trusted observer receives bound actor only')
tick();local prior=state();check(cb('qaSelect',body({id=QAInspectorCatalog[2].id})).ok,'switch mapped case');E['vimp-qa-inspector:caseActor'](prior.caseId,prior.rev,9);check(state().targetMode=='awaiting','old response ignored');E['vimp-qa-inspector:caseActor'](state().caseId,state().rev,10);check(state().targetMode=='bound','next bot mapped');tick();E['vimp-qa-inspector:actorGone'](state().caseId,10);check(state().targetMode=='awaiting' and not camera and focus,'unbound actor camera release');check(trusted(X.GetCaseActor,state().caseId,state().rev)==nil,'revoked actor not exposed');cb('qaClose',body({}));

-- Public observer authority is restricted to the assigned nearby actor.
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick()
local a=state();check(trusted(X.SetCaseTarget,a.caseId,a.rev,6)==false,'public core cannot choose arbitrary target')
check(trusted(X.SetCaseReport,a.caseId,a.rev,{status='NOT_RUN',canRun=true})==true and not state().canRun,'public preview cannot run')
entity[5]={x=10,y=20,z=30};entity[6]={x=12,y=20,z=30};E['vimp-qa-inspector:caseActor'](a.caseId,a.rev,9)
check(state().targetMode=='bound','public nearby actor accepted')
check(trusted(X.GetCaseActor,a.caseId,a.rev)==6,'public bound actor exposed only to trusted core')
entity[6]={x=50,y=20,z=30};tick();check(state().targetMode=='awaiting' and not camera,'public distant actor drops camera')
check(trusted(X.GetCaseActor,a.caseId,a.rev)==nil,'public distant actor no longer exposed')
cb('qaClose',body({}))

-- Local only fixtures (explicit viewer grant, actual resource-owned model identity).
local fixtures,deleted,taskCount={}, {},0;local lastPed=50
local modelLoaded,modelRequests,modelReleases=true,0,0
function IsModelValid(k)return k==0x09F52475B7518AE5 end
function HasModelLoaded(k)return modelLoaded end
function RequestModel(k,arg)assert(k==0x09F52475B7518AE5 and arg==nil);modelRequests=modelRequests+1 end
function SetModelAsNoLongerNeeded(k)assert(k==0x09F52475B7518AE5);modelReleases=modelReleases+1 end
function CreatePed(_,model,x,y,z,heading,network,host)assert(network==false and host==false);lastPed=lastPed+1;entity[lastPed]={x=x,y=y,z=z};fixtures[lastPed]=model;return lastPed end
function NetworkGetEntityIsNetworked(h)return fixtures[h]==nil end
function IsPedAPlayer(h)return fixtures[h]==nil end
function GetEntityModel(h)return fixtures[h]end
function DeletePed(h)assert(fixtures[h]~=nil,'must delete only owned fixture');deleted[#deleted+1]=h;fixtures[h]=nil;entity[h]=nil end
function GetGroundZFor_3dCoord()return true,30 end
function IsPedInAnyVehicle()return false end
local renderVisible=false;local renderAlpha=0;local renderOnScreen=false
function IsEntityVisible(h)assert(fixtures[h]);return renderVisible end
function GetEntityAlpha(h)assert(fixtures[h]);return renderAlpha end
function IsEntityOnScreen(h)assert(fixtures[h]);return renderOnScreen end
function SetEntityVisible(h,v)assert(fixtures[h] and v==true);renderVisible=true end
function ResetEntityAlpha(h)assert(fixtures[h]);renderAlpha=255 end
function SetBlockingOfNonTemporaryEvents(h)assert(fixtures[h])end
function SetEntityInvincible(h)assert(fixtures[h])end
function TaskTurnPedToFaceCoord(h,pos,duration)assert(fixtures[h] and duration==1500);taskCount=taskCount+1 end
function TaskJump(h,b)assert(fixtures[h] and b==false);taskCount=taskCount+1 end
function TaskWalkAway(h,p)assert(fixtures[h] and p==PlayerPedId());taskCount=taskCount+1 end
function TaskHandsUp(h)assert(fixtures[h]);taskCount=taskCount+1 end
function selectFixture()local a=state();H['vimp-qa-inspector:selected'](a.caseId,a.rev);tick()end
modelLoaded=false
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick();selectFixture()
check(state().fixtureStage=='LOADING_MODEL' and modelRequests==1 and taskCount==0 and lastPed==50,'load model before spawn')
modelLoaded=true;tick()
check(state().fixtureStage=='WAITING_RENDER' and taskCount==0,'no animation before display readiness')
renderOnScreen=true;tick()
check(modelReleases==1,'release only requested model after creation')
check(state().targetMode=='fixture' and fixtures[lastPed]~=nil and taskCount==1,'F1 local ped and actual requested action')
check(state().status=='INCONCLUSIVE' and state().fixtureStage=='PLAYBACK' and not state().canRun,'local fixture not sync evidence')
check(fixtures[lastPed]=='0x09F52475B7518AE5' and renderVisible and renderAlpha==255,'known model and visibility recovery')
check(trusted(X.SetCaseReport,state().caseId,state().rev,{status='PASS'})==false,'core cannot certify local fixture')
local first=lastPed;selectFixture();check(lastPed==first,'same revision cannot duplicate fixture')
local r=state();check(r.canReplay==true,'local scene exposes replay')
check(cb('qaReplay',body({})).ok,'current local fixture can replay')
check(fixtures[first]==nil and state().rev~=r.rev,'replay deletes prior fixture and advances revision')
check(cb('qaReplay',{token=r.token,rev=r.rev}).ok==false,'stale replay rejected')
selectFixture();check(lastPed~=first and fixtures[lastPed]~=nil,'replay creates own new ped')
first=lastPed
check(cb('qaSelect',body({id='F7'})).ok,'navigate to jump');selectFixture()
check(fixtures[first]==nil and fixtures[lastPed]~=nil and taskCount==3,'jump scene replaces old actor')
local second=lastPed;cb('qaClose',body({}));check(fixtures[second]==nil,'close immediately deletes own actor')
modelLoaded=false
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick();selectFixture()
check(state().fixtureStage=='LOADING_MODEL','new case waiting')
local last=lastPed;check(cb('qaSelect',body({id='F3'})).ok,'navigate away during load');selectFixture();tick()
check(lastPed==last and modelReleases==2,'cancelled load releases model; no stale ped')
cb('qaClose',body({}))
-- Timeout releases a claim, never invokes CreatePed or the animation.
modelLoaded=false
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick();selectFixture()
clock=clock+6100;tick()
check(state().status=='BLOCKED' and lastPed==last and modelReleases==3,'loading timeout releases without spawning')
cb('qaClose',body({}))
print(('client checks: %d PASS'):format(count))

H.onClientResourceStop('vimp-qa-inspector');focus=false;otherCamera=false;scripted=false
local ev=E['vimp-qa-inspector:offer'];local nreq=#requests
ev(700,30000);check(focus and not scripted and state().type=='qa:offer','offer only shows prompt')
check(cb('qaOffer',{id=699,accept=true}).ok==false and #requests==nreq,'stale click denied')
check(cb('qaOffer',{id=700,accept=false}).ok and not focus and #requests==nreq,'decline no request')
ev(700,30000);check(not focus,'replay ignored')
ev(701,30000);check(cb('qaOffer',{id=701,accept=true}).ok and not focus and #requests==nreq+1,'accept requests regular authorization')
E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick();check(focus and scripted,'normal permission opens')
H.onClientResourceStop('vimp-qa-inspector');ev(702,1000);clock=clock+1500;tick();check(not focus and not scripted,'expired offer cleanup')
ev(703,30000);E['vimp-qa-inspector:permission'](false);check(not focus,'revocation closes offer')
focus=true;ev(704,30000);check(focus and state().type~='qa:offer','other focused page not stolen');focus=false
print('invite client checks: 9 PASS')
-- Guided gameplay control is private, scoped to the current authorized session.
focus=false;otherCamera=false;scripted=false;modelLoaded=true
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick()
check(not cb('qaGuideControl',body({})).ok,'public guide cannot release for gameplay fixture')
cb('qaClose',body({}))
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'local-visual');tick()
local saved=state();check(cb('qaGuideControl',body({})).ok and not focus and not scripted,'private guide releases own camera and NUI')
check(state().type=='qa:guide-suspend','guide suspend acknowledged')
check(not cb('qaSelect',{token=saved.token,rev=saved.rev,id='F2'}).ok,'selection disallowed while guide suspended')
focus=true;C.qa_resume();check(state().type=='qa:guide-suspend','guide cannot take another NUI focus')
focus=false;C.qa_resume();check(focus and state().type=='qa:state' and state().rev==saved.rev,'resume returns original case')
cb('qaClose',body({}));check(not focus and not scripted,'guide closes normally')
print('guide control checks: 6 PASS')
-- Integrate actual v0.6 playback module with the inspector's selection/revision/ownership.
assert(loadfile('resources/vimp-qa-inspector/locomotion.lua'))()
assert(loadfile('resources/vimp-qa-inspector/locomotion_next.lua'))()
assert(loadfile('resources/vimp-qa-inspector/vehicle_adapters.lua'))()
function TaskStandStill(h,ms)assert(fixtures[h] and ms==-1)end
function ClearPedTasks(h,a,b)assert(fixtures[h] and a==false and b==false)end
function IsPedStopped(h)assert(fixtures[h]);return true end
function GetEntitySpeed(h)assert(fixtures[h]);return 0 end
function GetEntityHeading(h)assert(fixtures[h]);return 0 end
function IsPedWalking(h)assert(fixtures[h]);return true end
function GetGamePool(kind)assert(kind=='CPed' or kind=='CVehicle');return {} end
function SetEntityCoordsNoOffset(h,p,a,b,c,d)assert(fixtures[h] and type(p)=='table' and d==-1);entity[h]=p end
entity[5]={x=10,y=20,z=30};modelLoaded=true;focus=false;scripted=false;otherCamera=false
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick()
check(cb('qaSelect',body({id='F2'})).ok,'select F2 real adapter');selectFixture()
check(state().fixtureStage=='PLAYBACK' and state().status=='INCONCLUSIVE','real F2 adapter routed from selection')
local fh=lastPed;entity[fh]={x=15.6,y=20,z=30};clock=clock+1900;tick()
check(fixtures[fh] and state().status=='INCONCLUSIVE','bounded stop before leash cleanup')
clock=clock+800;tick();clock=clock+500;tick();clock=clock+500;tick()
check(fixtures[fh] and state().targetMode=='fixture','F2 bounded reset keeps camera/actor')
check(cb('qaSelect',body({id='V10'})).ok,'private vehicle case select');selectFixture()
check(not fixtures[fh] and state().status=='BLOCKED' and not state().canReplay,'public vehicle case blocked before any creation')
cb('qaClose',body({}));print('adapter integration checks: 6 PASS')

-- Genuine pause guard: never create/capture over the engine menu, independent of WebView focus.
paused=true;focus=false;scripted=false
E['vimp-qa-inspector:offer'](800,120000);check(not focus,'invite not presented over pause')
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');check(not focus and not scripted,'command cannot open over pause')
paused=false;loading=true;E['vimp-qa-inspector:offer'](801,120000);check(not focus,'invite not presented during loading')
loading=false;C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick();selectFixture()
check(focus and state().targetMode=='fixture','normal gameplay allows fixture')
local h=lastPed;paused=true;tick();check(not focus and not scripted and not fixtures[h],'pause while active cleans fixture and camera')
paused=false;print('pause guard checks: 5 PASS')

-- Permission wire argument is passed only from an authorized private grant;
-- a public/remote mode never enables discovery even if the flag is malformed.
local priorCount=count
local realRun=QAAppearance.run
local discovery
QAAppearance.run=function(id,ctx)
    discovery=ctx.allowAmbientPropDiscovery
    ctx.report('LOCAL_DONE','INCONCLUSIVE','test witness',{})
    return true
end
local function propPermission(mode,flag)
    focus=false;otherCamera=false;scripted=false
    C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,mode,flag);tick()
    discovery=nil
    check(cb('qaSelect',body({id='QA.PROP.LOCAL.SPAWN'})).ok,'select prop case for permission witness');selectFixture()
    local observed=discovery==true
    cb('qaClose',body({}))
    return observed
end
check(not propPermission('public-observer',true),'public wire flag ignored')
check(not propPermission('remote-visual',true),'remote wire flag ignored')
check(not propPermission('local-visual',nil),'legacy permission defaults off')
check(not propPermission('local-visual','true'),'string flag rejected')
check(propPermission('local-visual',true),'trusted local flag reaches appearance adapter')
QAAppearance.run=realRun;print(('discovery client checks: %d PASS'):format(count-priorCount))


-- Actual NUI entry point: private authorization, auto select, stale/manual rejection,
-- terminal reports and cleanup; native boundary remains mocked.
local before=count
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick()
check(not cb('qaSuiteStart',body({scope='all'})).ok,'public cannot start suite')
cb('qaClose',body({}))
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'local-visual');tick()
check(not cb('qaSuiteStart',body({scope='invalid'})).ok,'invalid scope blocked')
check(not cb('qaSuiteStart',body({scope='all'})).ok,'ordinary grant refuses all when time insufficient')
check(cb('qaSuiteStart',body({scope='group'})).ok,'private group suite starts')
check(not cb('qaSuiteStart',body({scope='all'})).ok,'duplicate blocked')
tick();local sid=state().caseId;check(sid=='F1' and state().suite.running,'first case auto selected')
check(not cb('qaSelect',body({id='F2'})).ok,'manual navigation rejected')
check(not trusted(X.SetCaseTarget,sid,state().rev,6),'unrelated actor cannot replace local fixture')
check(not trusted(X.SetCaseReport,sid,state().rev,{status='PASS'}),'unrelated report cannot certify suite')
clock=clock+26000;tick();tick()
check(state().caseId=='F2' and state().suite.done==1 and state().suite.counts.BLOCKED==1,'deadline advances to next case')
local stopBody=body({});check(cb('qaReady',{}).ok,'reload ready callback')
local snapshot=messages[#messages];check(snapshot.type=='qa:suite-snapshot' and snapshot.summary.done==1 and #snapshot.results==1 and snapshot.results[1].id=='F1','reload sends complete evidence snapshot')
check(cb('qaSuiteStop',stopBody).ok,'operator cancels')
check(not state().suite.running and state().suite.counts.ABORTED==1 and camera==nil,'cancel reports and releases view')
cb('qaClose',body({}))
print(('suite client integration: %d PASS'):format(count-before))

C.qa_inspect();E['vimp-qa-inspector:permission'](true,14400000,'public-observer',false,true);tick()
check(not focus,'public cannot receive extended grant')
C.qa_inspect();E['vimp-qa-inspector:permission'](true,14400000,'local-visual',false,true);tick()
check(focus and cb('qaSuiteStart',body({scope='all'})).ok,'private explicit long grant can start all')
check(state().suite.total==421,'all case count')
C.qa_inspect();check(not focus,'operator closes extended grant')
print('client full suite grant checks PASS')
-- Finite-sequence integration: actual local adapter remains RUNNING until all
-- observations finish. No early suite advance on first native return.
local duckFlag=false;local issuedDuck=false
function IsPedDucking(h)assert(fixtures[h]);return duckFlag end
function TaskDuck(h,t)assert(fixtures[h] and t==1800);issuedDuck=true end
function IsPedRunning(h)assert(fixtures[h]);return false end
function IsPedSprinting(h)assert(fixtures[h]);return false end
local ratio=0
function SetPedDesiredMoveBlendRatio(h,v)assert(fixtures[h]);ratio=v end
function GetPedDesiredMoveBlendRatio(h)assert(fixtures[h]);return ratio end
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'public-observer');tick()
check(cb('qaSelect',body({id='F5'})).ok,'select F5 as public observer');selectFixture()
check(state().status=='BLOCKED' and not state().canReplay and not issuedDuck,'public F5 does not spawn a fixture')
cb('qaClose',body({}))
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'local-visual');tick()
check(cb('qaSelect',body({id='F5'})).ok,'select private F5');selectFixture()
check(state().status=='RUNNING' and state().fixtureStage=='PLAYBACK','finite fixture starts RUNNING')
clock=clock+250;tick();check(issuedDuck and state().status=='RUNNING','actual duck stimulus not terminal')
duckFlag=true;clock=clock+500;tick();check(state().status=='RUNNING','duck observation remains nonterminal')
clock=clock+1500;tick();check(state().status=='RUNNING','standing requested, still nonterminal')
duckFlag=false;clock=clock+500;tick()
check(state().status=='INCONCLUSIVE' and state().fixtureStage=='READBACK' and state().targetMode=='fixture','actual readback complete, local inconclusive only')
cb('qaClose',body({}))
C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,'local-visual');tick()
check(cb('qaSelect',body({id='F2'})).ok,'select private F2');selectFixture()
check(state().status=='RUNNING' and state().fixtureStage=='PLAYBACK' and ratio==.8,'private F2 selects finite gait sequence, not old loop')
cb('qaClose',body({}))
print('finite sequence client integration: 9 PASS')
-- NUI consent is local, per-run only, and cannot authorize a future case/run.
local captureCase='QA.CLIENT.CAPTURE.NATIVE';local captureContext;local captureCalls=0
QAMedia={supports=function(id)return id==captureCase end,run=function(id,ctx)captureCalls=captureCalls+1;captureContext=ctx;return true end,cancel=function()end}
local function captureRun(consent)
 C.qa_inspect();E['vimp-qa-inspector:permission'](true,14400000,'local-visual',false,true);tick()
 check(cb('qaSelect',body({id=captureCase})).ok,'select capture case without implicit consent')
 check(cb('qaSuiteStart',body({scope='remaining',captureConsent=consent})).ok,'start capture scope')
 tick();local current=state();check(current.caseId==captureCase and current.suite.running,'first capture selected automatically')
 H['vimp-qa-inspector:selected'](current.caseId,current.rev);tick()
end
captureRun(false);check(captureCalls==0 and state().suite.counts.BLOCKED>=1,'unconsented automatic capture blocked');cb('qaSuiteStop',body({}));cb('qaClose',body({}))
captureRun(true);check(captureCalls==1 and captureContext.suiteCaptureAllowed()==true,'trusted local run grants scoped capture');local priorCapture=captureContext
check(cb('qaSuiteStop',body({})).ok and not priorCapture.suiteCaptureAllowed(),'cancel revokes capture permission');cb('qaClose',body({}))
captureRun('true');check(captureCalls==1 and not priorCapture.suiteCaptureAllowed(),'string or previous consent cannot start capture');cb('qaSuiteStop',body({}));cb('qaClose',body({}))
print('suite capture client integration PASS')


-- Host integration: distinct private, headless-only signal; never visual/network PASS.
local hbBefore=count
local hn=string.rep('a',32)
local function lastHostRequest(name)
    for i=#requests,1,-1 do if requests[i].n=='vimp-qa-inspector:'..name then return requests[i] end end
end
local function hostOpen(mode,extended,ids)
    C.qa_inspect();E['vimp-qa-inspector:permission'](true,extended and 14400000 or 900000,mode,false,extended,ids);tick()
end
hostOpen('public-observer',false,{'F1'});check(not state().hostAvailable and not cb('qaHostStart',body({})).ok,'public cannot run host');cb('qaClose',body({}))
hostOpen('local-visual',false,{'F1'});check(not state().hostAvailable and not cb('qaHostStart',body({})).ok,'ordinary private no host grant');cb('qaClose',body({}))
hostOpen('local-visual',true,{'F1','F2'});check(state().hostAvailable and state().hostSupported,'private explicit host grant')
check(cb('qaHostStart',body({})).ok and state().host.status=='RUNNING','manual host request via callback')
local q=lastHostRequest('headlessStart');local hc,hr,ht=q[1],q[2],q[3]
check(hc=='F1' and type(hr)=='number' and type(ht)=='number' and camera==nil,'case/revision/tag bound; own camera released')
E['vimp-qa-inspector:headlessUpdate'](hc,hr,ht,'RUNNING',hn)
E['vimp-qa-inspector:headlessUpdate'](hc,hr,ht+1,'PASS',hn);check(state().host.status=='RUNNING','wrong tag ignored')
E['vimp-qa-inspector:headlessUpdate'](hc,hr,ht,'PASS',string.rep('b',32));check(state().host.status=='RUNNING','wrong nonce ignored')
clock=clock+2100;tick();check(lastHostRequest('headlessPulse')[3]==ht,'client sends bounded heartbeat')
E['vimp-qa-inspector:headlessUpdate'](hc,hr,ht,'PASS',hn)
check(state().host.status=='PASS' and state().status=='NOT_RUN','headless PASS does not certify gameplay')
check(cb('qaHostStart',body({})).ok,'new explicit host job')
q=lastHostRequest('headlessStart');check(cb('qaSelect',body({id='F2'})).ok and lastHostRequest('headlessCancel')[3]==q[3],'navigation cancels old job')
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn);check(state().host==nil,'old result cannot overwrite selected case')
check(cb('qaHostStart',body({})).ok,'second case can run')
q=lastHostRequest('headlessStart');check(cb('qaHostCancel',body({})).ok and state().host.status=='ABORTED' and lastHostRequest('headlessCancel')[3]==q[3],'manual cancellation')
check(cb('qaSuiteStart',body({scope='headless'})).ok and state().suite.total==2,'headless suite uses only allowed recipes')
tick();clock=clock+550;tick();q=lastHostRequest('headlessStart');check(q[1]=='F1' and state().host.status=='RUNNING','suite dispatches first host case automatically')
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'RUNNING',hn)
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn);tick();tick()
check(state().suite.done==1 and state().suite.counts.INCONCLUSIVE==1 and state().suite.counts.PASS==0 and state().suite.headlessCounts.PASS==1,'headless suite cannot certify visual')
clock=clock+550;tick();q=lastHostRequest('headlessStart');check(q[1]=='F2','suite proceeds to next host case')
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'FAIL',string.rep('b',32));tick()
check(not state().suite.running and state().suite.counts.FAIL==1,'actual headless fail preserved')
check(cb('qaHostStart',body({})).ok,'manual run after suite')
q=lastHostRequest('headlessStart');cb('qaClose',body({}));check(lastHostRequest('headlessCancel')[3]==q[3] and not focus,'close cancels and releases')
print(('host client integration: %d PASS'):format(count-hbBefore))

-- Combined actual client orchestration: no local re-trigger during host, one aggregate row.
local combinedBefore=count
hostOpen('public-observer',false,{'F1'})
check(not cb('qaSuiteStart',body({scope='combined'})).ok,'public cannot start combined')
cb('qaClose',body({}))
hostOpen('local-visual',true,{'F1'})
check(cb('qaSuiteStart',body({scope='combined'})).ok and state().suite.total==421,'combined starts all IDs')
tick();local revCombined=state().rev;check(state().caseId=='F1','combined selects first')
clock=clock+26000;tick();check(state().suite.done==0 and state().suite.phase=='HOST','local deadline is lane terminal not aggregate')
tick();q=lastHostRequest('headlessStart')
check(q[1]=='F1' and q[2]==revCombined and state().suite.phase=='WAIT_HOST','dispatch host after local only')
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'RUNNING',hn)
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn);tick()
check(state().suite.done==1 and state().suite.localCounts.BLOCKED==1 and state().suite.headlessCounts.PASS==1,'separate mixed counts retained')
check(cb('qaReady',{}).ok,'combined snapshot')
snapshot=messages[#messages];check(snapshot.results[1].visual=='NOT_RUN' and snapshot.results[1].lanes.headless.status=='PASS' and snapshot.results[1].status=='INCONCLUSIVE','aggregate evidence never visual pass')
tick();check(state().caseId=='F2','advance after both terminal')
check(cb('qaSuiteStop',body({})).ok,'cancel combined second case')
check(state().suite.done==2 and state().suite.nextId=='F3','cancelled lane checkpoint next case')
cb('qaClose',body({}))
hostOpen('local-visual',true,{'F1'})
check(state().caseId=='F3' and state().resumeSuite.nextId=='F3','explicit resume shows next case after reopening')
check(cb('qaSuiteResume',body({captureConsent=false})).ok,'resume requires private valid grant and action')
check(state().suite.done==2 and state().suite.nextId=='F3','resume preserves exactly two prior rows')
tick();check(state().caseId=='F3','resume selects saved next case')
cb('qaClose',body({}))
print(('combined client integration: %d PASS'):format(count-combinedBefore))
-- Server completion flag requires exact pure-server case ID and previously matched nonce.
hostOpen('local-visual',true,{'F1','EXT.SRV.D04'})
check(cb('qaSelect',body({id='F1'})).ok,'reset to ordinary F1')
check(cb('qaHostStart',body({})).ok,'ordinary host start')
q=lastHostRequest('headlessStart');E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'RUNNING',hn)
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn,true)
check(not state().host.completeServer,'ordinary case cannot self-label full server')
check(cb('qaSelect',body({id='EXT.SRV.D04'})).ok and cb('qaHostStart',body({})).ok,'pure server case selected')
q=lastHostRequest('headlessStart');E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn,true)
check(not state().host.completeServer,'terminal without previously latched nonce cannot certify pure-server')
check(cb('qaHostStart',body({})).ok,'explicit new pure-server test')
q=lastHostRequest('headlessStart');E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'RUNNING',hn)
E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn,true)
check(state().host.completeServer and state().status=='NOT_RUN','valid pure-server full verdict, no visual state promotion')
cb('qaClose',body({}))
print('pure-server completion client allowlist and nonce gate PASS')
-- I5 guarded bridge: actual Inspector camera lifecycle, mocks for native readbacks.
local spectateBefore=count
function IsCamActive(h)return h==camera end
function GetCamCoord(h)assert(h==camera);return positions[#positions]end
function GetCamFov(h)assert(h==camera);return 48 end
local function boundSpectate(mode)
 entity[6]={x=12,y=20,z=30};localPed=5
 C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,mode);tick()
 check(cb('qaSelect',body({id='I5'})).ok,'select I5')
 local s=state();E['vimp-qa-inspector:caseActor'](s.caseId,s.rev,9);tick()
 return state()
end
local i5=boundSpectate('remote-visual')
check(X.GetBoundCameraState('I5',i5.rev)==nil,'untrusted camera denied')
check(trusted(X.GetBoundCameraState,'I5',i5.rev-1)==nil,'stale revision denied')
local observed=trusted(X.GetBoundCameraState,'I5',i5.rev)
check(observed and observed.actor.x==12 and observed.actual.x==observed.expected.x and observed.fov==48,'actual readback after private binding')
local initial=observed.actual.x;entity[6].x=13;tick();observed=trusted(X.GetBoundCameraState,'I5',i5.rev)
check(math.abs(observed.actual.x-initial-1)<.00001,'actual camera position follows bound actor')
check(trusted(X.FinishBoundCameraObservation,'I5',i5.rev,observed.generation+1,9)==nil and camera~=nil,'stale generation cannot release')
check(trusted(X.FinishBoundCameraObservation,'I5',i5.rev,observed.generation,10)==nil and camera~=nil,'different actor cannot release')
local done=trusted(X.FinishBoundCameraObservation,'I5',i5.rev,observed.generation,9)
check(done and done.removed and done.gameplay and camera==nil and state().targetMode=='awaiting','own camera destroyed and gameplay restored')
check(trusted(X.GetCaseActor,'I5',i5.rev)==nil,'finished binding retired')
cb('qaClose',body({}))
i5=boundSpectate('public-observer')
check(trusted(X.GetBoundCameraState,'I5',i5.rev)==nil,'public camera observation adapter denied')
check(trusted(X.FinishBoundCameraObservation,'I5',i5.rev,1,9)==nil,'public finish denied')
cb('qaClose',body({}))
i5=boundSpectate('local-visual');observed=trusted(X.GetBoundCameraState,'I5',i5.rev)
otherCamera=true
check(trusted(X.GetBoundCameraState,'I5',i5.rev)==nil,'foreign renderer takeover not accepted')
local off=0;for _,v in ipairs(camCalls)do if v=='unrender' then off=off+1 end end
done=trusted(X.FinishBoundCameraObservation,'I5',i5.rev,observed.generation,9)
local afterOff=0;for _,v in ipairs(camCalls)do if v=='unrender' then afterOff=afterOff+1 end end
check(done and done.removed and not done.gameplay and off==afterOff,'foreign renderer never toggled off')
otherCamera=false;scripted=false;cb('qaClose',body({}))
print(('bound spectate Inspector bridge: %d PASS'):format(count-spectateBefore))

-- Native/storage module independently tested; here exercise actual inspector callbacks
-- and the ordering of fixture terminal readback -> optional evidence -> next case.
local snapCtx,snapResult,snapStarts
snapStarts=0
QASnapshot={cancel=function()snapCtx=nil end,start=function(ctx)snapStarts=snapStarts+1;snapCtx=ctx end,
    poll=function()return snapResult end,ack=function()return true end}
local function runSnapshot(consent)
    hostOpen('local-visual',true,{'F1'})
    check(cb('qaSelect',body({id='F5'})).ok,'select local finite fixture')
    check(cb('qaSuiteStart',body({scope='combined_remaining',snapshotConsent=consent})).ok,'start combined with snapshot policy')
    tick();selectFixture()
    clock=clock+250;tick();duckFlag=true;clock=clock+500;tick()
    clock=clock+1500;tick();duckFlag=false;clock=clock+500;tick();tick()
end
runSnapshot(false)
check(snapStarts==0 and state().suite.done>=1,'no opt-in no snapshot')
cb('qaClose',body({}))
runSnapshot(true)
check(snapStarts==1 and snapCtx and snapCtx.current()==true and state().suite.done==0,'terminal fixture held for one screenshot')
snapResult={status='BLOCKED',reason='local storage unavailable',visual='NOT_CERTIFIED'};tick()
check(state().suite.done==1 and state().suite.localCounts.INCONCLUSIVE==1,'blocked screenshot cannot overwrite local terminal verdict')
check(cb('qaReady',{}).ok,'snapshot checkpoint read')
local qSnap=messages[#messages].results[1]
check(qSnap.lanes.local_fixture.snapshot.status=='BLOCKED' and qSnap.status=='INCONCLUSIVE','separate screenshot evidence status')
cb('qaClose',body({}))
check(snapCtx==nil,'close cancels evidence scope')
print('snapshot client ordering and consent PASS')
-- Private no-prefill receiver timing from the server's exact bind-model receipt.
do
 local before=count;local perf='QA.PERF.VIEWER';local key=0x09F52475B7518AE5
 local oldModel,oldVisible,oldScreen,oldAlpha=GetEntityModel,IsEntityVisible,IsEntityOnScreen,GetEntityAlpha
 local resident,seen,actual=false,false,key
 function GetEntityModel(h)if h==6 then return actual end;return oldModel(h)end
 function IsEntityVisible(h)if h==6 then return seen end;return oldVisible(h)end
 function IsEntityOnScreen(h)if h==6 then return seen end;return oldScreen(h)end
 function GetEntityAlpha(h)if h==6 then return seen and 255 or 0 end;return oldAlpha(h)end
 function HasModelLoaded(k)assert(k==key,'exact model key');return resident end
 local function begin(mode,model)
  entity[6]=nil;resident=false;seen=false;actual=key
  C.qa_inspect();E['vimp-qa-inspector:permission'](true,900000,mode);tick()
  check(cb('qaSelect',body({id=perf})).ok,'viewer case selected');selectFixture()
  local s=state();E['vimp-qa-inspector:caseActor'](s.caseId,s.rev,9,model);tick()
 end
 local model=('0x%016X'):format(key)
 local req,rel=modelRequests,modelReleases
 begin('remote-visual',model);check(state().status=='RUNNING' and not camera,'initially absent receiver timed, no camera')
 for _=1,10 do tick() end
 resident=true;tick();entity[6]={x=13,y=20,z=30};tick();check(state().status=='RUNNING' and camera~=nil,'resolved actual actor before visible')
 seen=true;for _=1,9 do tick() end
 local s=state();check(s.status=='INCONCLUSIVE' and s.targetMode=='bound','sustained flags partial only')
 local m={};for _,v in ipairs(s.metrics)do m[v.label]=v.value end
 check(m['Initially resident at bind']=='false' and m['Bind to model resident']>0,'actual initial cold state and timing')
 check(m['Bind to actor resolved']>=m['Bind to model resident'] and m['Bind to visibility flags']>=m['Bind to actor resolved'],'separate ordered time metrics')
 check(m['Consecutive flag samples']>=3 and m['Profile']=='no prefill requested','no false prefill claim')
 check(modelRequests==req and modelReleases==rel,'read-only model residency')
 E['vimp-qa-inspector:caseActor'](s.caseId,s.rev,9,model);check(state().status=='INCONCLUSIVE','duplicate bind ignored after report')
 cb('qaClose',body({}))
 begin('local-visual',nil);check(state().status=='BLOCKED','no expected exact model blocks');cb('qaClose',body({}))
 begin('remote-visual',model);actual=key+1;resident=true;entity[6]={x=13,y=20,z=30};tick();check(state().status=='BLOCKED' and not camera,'wrong exact actor model rejected');cb('qaClose',body({}))
 begin('remote-visual',model);E['vimp-qa-inspector:actorGone'](perf,9);check(state().status=='ABORTED' and not camera,'pending actor revoke');cb('qaClose',body({}))
 begin('remote-visual',model);clock=clock+8100;tick();check(state().status=='BLOCKED' and not camera,'bounded timeout');cb('qaClose',body({}))
 begin('remote-visual',model);check(cb('qaPreview',body({})).ok,'cancel timing via local preview');resident=true;entity[6]={x=13,y=20,z=30};tick();check(state().targetMode=='preview' and state().status=='NOT_RUN','cancellation leaves preview intact');cb('qaClose',body({}))
 begin('public-observer',model);check(state().status~='RUNNING' and #state().metrics==0,'public timing refused');cb('qaClose',body({}))
 print(('viewer receiver timing: %d PASS (native boundary mocked)'):format(count-before))
end

-- Real client selection/host handshake with dropped/throttled selection simulation.
local ackBefore=count
autoCaseAck=false
hostOpen('local-visual',true,{'F1','F2'})
check(cb('qaSelect',body({id='F1'})).ok,'select host case without ack')
local hostCount=0;local function countHostRequests()
    local k=0;for _,v in ipairs(requests) do if v.n=='vimp-qa-inspector:headlessStart' then k=k+1 end end;return k
end
hostCount=countHostRequests();local selectedRev=state().rev
check(cb('qaHostStart',body({})).ok and state().host.awaitingSelection==true,'manual host waits for accepted selection')
check(countHostRequests()==hostCount,'cannot dispatch before accepted exact rev')
E['vimp-qa-inspector:caseAccepted']('F1',selectedRev-1);E['vimp-qa-inspector:caseAccepted']('F2',selectedRev)
check(countHostRequests()==hostCount,'wrong case/rev ack ignored')
clock=clock+260;tick()
check(lastHostRequest('caseRequest')[1]=='F1' and lastHostRequest('caseRequest')[2]==selectedRev,'bounded retry after throttle')
E['vimp-qa-inspector:caseAccepted']('F1',selectedRev)
check(countHostRequests()==hostCount+1 and not state().host.awaitingSelection,'accepted exact revision dispatches once')
E['vimp-qa-inspector:caseAccepted']('F1',selectedRev);check(countHostRequests()==hostCount+1,'duplicate ack no duplicate process')
q=lastHostRequest('headlessStart');E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn)
check(state().canPrepareCurrent==true,'finished host can reprepare same local case')
local beforeSteps=#steps;check(cb('qaSelect',body({id='F1'})).ok and state().rev>selectedRev and #steps==beforeSteps+1,'same case after host creates new local selection exactly once')
check(state().host==nil and not state().canPrepareCurrent,'old host result removed after reprepare')
hostCount=countHostRequests()
check(cb('qaHostStart',body({})).ok,'pending host may retry selection')
clock=clock+3001;tick();check(state().host.status=='BLOCKED' and countHostRequests()==hostCount,'selection timeout never dispatches')
E['vimp-qa-inspector:caseAccepted']('F1',state().rev);check(countHostRequests()==hostCount,'late ack cannot launch expired job')
cb('qaClose',body({}))
autoCaseAck=true
print(('host selection race and same-case reprepare: %d PASS'):format(count-ackBefore))
autoCaseAck=false
hostOpen('local-visual',true,{'F1'})
hostCount=countHostRequests()
check(cb('qaSuiteStart',body({scope='combined'})).ok,'combined scope starts with dropped case acknowledgements')
tick();clock=clock+26000;tick();tick()
check(state().suite.phase=='WAIT_HOST' and state().host.awaitingSelection and countHostRequests()==hostCount,'combined local deadline cannot dispatch unaccepted host revision')
local combinedRev=state().rev;clock=clock+260;tick()
check(lastHostRequest('caseRequest')[2]==combinedRev,'combined retries exact selected rev')
E['vimp-qa-inspector:caseAccepted']('F1',combinedRev)
check(countHostRequests()==hostCount+1,'combined host dispatch after accepted revision')
q=lastHostRequest('headlessStart');E['vimp-qa-inspector:headlessUpdate'](q[1],q[2],q[3],'PASS',hn);tick()
check(state().suite.done==1 and state().suite.counts.INCONCLUSIVE==1,'combined retry yields evidence, never whole visual PASS')
cb('qaClose',body({}));autoCaseAck=true
print('combined throttled case replay end-to-end Lua mock PASS')
