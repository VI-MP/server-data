local C,E,H,T={},{},{},{}; local emitted={};local convars={};local players={'7','8'};local endpoints={[7]='127.0.0.1',[8]='10.0.0.8'};local time=1;local buckets={[7]=0,[8]=0,[9]=0}
function GetConvar(k,d)return convars[k] or d end
function GetPlayers()return players end
function GetPlayerEndpoint(id)return endpoints[id] end
local bmap={[7]=0,[8]=0,[9]=0};function GetPlayerRoutingBucket(id)return bmap[id] end
function GetGameTimer()return time end
function RegisterCommand(n,fn) C[n]=fn end
function RegisterNetEvent(n,fn) E[n]=fn end
function AddEventHandler(n,fn) H[n]=fn end
function TriggerClientEvent(n,id,ok,ttl,mode,discoverProps,longSuite)emitted[#emitted+1]={n=n,id=id,ok=ok,ttl=ttl,mode=mode,discoverProps=discoverProps,longSuite=longSuite}end
function CreateThread(fn) T[#T+1]=coroutine.create(fn) end
function Wait(ms)coroutine.yield(ms)end
function GetCurrentResourceName()return 'vimp-qa-inspector'end
local count=0;local function check(c,msg)assert(c,msg);count=count+1 end
local function request(id)source=id;time=time+1001;E['vimp-qa-inspector:request']();return emitted[#emitted]end
local function grant(id,src)C.qa_inspector(src or 0,{'grant',tostring(id)})end
local function tick()for _,t in ipairs(T)do local ok,e=coroutine.resume(t);assert(ok,e)end end
assert(loadfile('resources/vimp-qa-inspector/catalog.lua'))();assert(loadfile('resources/vimp-qa-inspector/server.lua'))()
grant(7);check(request(7).ok==false,'default disabled')
convars={vimp_qa_inspector='1',vimp_qa_profile='local-visual',sv_master='1'};grant(7);check(request(7).ok==false,'public blocked')
convars.sv_master='0';grant(7,7);check(request(7).ok==false,'player not console')
grant(8);check(request(8).ok==false,'nonloopback blocked')
local n=#emitted;grant(7);check(#emitted==n,'grant never opens UI');check(request(7).ok==true,'granted player can request')
source=7;n=#emitted;E['vimp-qa-inspector:request']();check(#emitted==n,'request rate limit')
check(request(8).ok==false,'other player denied');C.qa_inspector(0,{'revoke','7'});check(emitted[#emitted].ok==false,'revoke sent');check(request(7).ok==false,'revoked access denied')
grant(7);check(request(7).ok==true,'regrant');source=7;H.playerDropped();check(request(7).ok==false,'reused ID not granted')
grant(7);tick();time=time+901000;tick();check(emitted[#emitted].ok==false,'TTL expired');check(request(7).ok==false,'TTL request denied')
grant(7);check(request(7).ok==true,'valid before master toggle');convars.sv_master='1';tick();check(emitted[#emitted].ok==false,'configuration change closes')
convars.sv_master='0';players={'7','8','9'};endpoints[9]='127.0.0.1:19999';grant(7);check(request(7).ok==true,'viewer grant');local case=QAInspectorCatalog[1].id
local function askCase(c,rev)source=7;time=time+101;E['vimp-qa-inspector:caseRequest'](c,rev);return emitted[#emitted] end
C.qa_inspector(0,{'bind','7',case,'9'});check(askCase(case,1).ttl==1 and emitted[#emitted].n=='vimp-qa-inspector:caseActor','explicit response')
-- capture variadic values in a separate witness, since prior event mock only stored first two payload fields.
local target
local oldTrigger=TriggerClientEvent;function TriggerClientEvent(n,id,...) if n=='vimp-qa-inspector:caseActor' then target={...} end;oldTrigger(n,id,...) end
askCase(case,2);check(target[3]==0,'human actor consent required');source=9;E['vimp-qa-inspector:volunteer'](true);C.qa_inspector(0,{'bind','7',case,'9'});askCase(case,3);check(target[3]==9,'consenting actor bound');
bmap[9]=1;askCase(case,4);check(target[3]==0,'bucket mismatch blocks target');bmap[9]=0;source=9;E['vimp-qa-inspector:volunteer'](false);askCase(case,5);check(target[3]==0,'withdrawn consent clears binding');C.qa_inspector(0,{'bindbot','7',case,'9'});askCase(case,6);check(target[3]==9,'explicit lab bot bound');source=9;H.playerDropped();askCase(case,7);check(target[3]==0,'reused actor id does not retain binding');C.qa_inspector(0,{'bindbot','7',case,'8'});askCase(case,8);check(target[3]==0,'remote nonloopback bot rejected');

-- Explicit remote profile (unlisted, password required, grants for the two humans).
convars.vimp_qa_profile='remote-visual';convars.vimp_qa_remote='0';convars.sv_password='fixture';grant(8);check(request(8).ok==false,'remote opt-in required')
convars.vimp_qa_remote='1';convars.sv_password='';grant(8);check(request(8).ok==false,'remote password required')
convars.sv_password='  ';grant(8);check(request(8).ok==false,'blank password rejected')
convars.sv_password='synthetic-private-test';convars.sv_master='1';grant(8);check(request(8).ok==false,'remote public blocked')
convars.sv_master='0';grant(8,8);check(request(8).ok==false,'remote non-console grant denied')
grant(8);check(request(8).ok==true,'explicit remote grant works')
grant(7);check(request(7).ok==true,'second viewer grant works')
source=8;E['vimp-qa-inspector:volunteer'](true)
C.qa_inspector(0,{'bindbot','7',case,'8'});askCase(case,9);check(target[3]==0,'remote bot bypass denied')
C.qa_inspector(0,{'bind','7',case,'8'});askCase(case,10);check(target[3]==8,'remote consenting granted human accepted')
bmap[8]=1;askCase(case,11);check(target[3]==0,'remote cross bucket denied');bmap[8]=0
source=8;E['vimp-qa-inspector:volunteer'](false);askCase(case,12);check(target[3]==0,'remote withdrawal invalidates binding')
C.qa_inspector(0,{'revoke','8'});source=8;E['vimp-qa-inspector:volunteer'](true);C.qa_inspector(0,{'bind','7',case,'8'});askCase(case,13);check(target[3]==0,'ungranted remote actor cannot volunteer')
grant(8);source=8;E['vimp-qa-inspector:volunteer'](true);C.qa_inspector(0,{'bind','7',case,'8'});askCase(case,14);check(target[3]==8,'fresh grant and consent')
C.qa_inspector(0,{'revoke','8'});askCase(case,15);check(target[3]==0,'remote revoke clears actor')
grant(8);source=8;E['vimp-qa-inspector:volunteer'](true);C.qa_inspector(0,{'bind','7',case,'8'});source=8;H.playerDropped();askCase(case,16);check(target[3]==0,'remote reconnect cannot inherit consent')
grant(8);check(request(8).ok==true,'remote regrant after reconnect')
convars.sv_password='';tick();check(request(8).ok==false,'password removal revokes grants')
convars.sv_password='synthetic-private-test';grant(8);convars.vimp_qa_profile='local-visual';check(request(8).ok==false,'mode switch blocks remote grant')
grant(7);convars.vimp_qa_profile='remote-visual';check(request(7).ok==false,'local grant cannot carry into remote mode')

-- Public observer profile is separate: read-only, two explicit grants, consent, nearby humans only.
convars.vimp_qa_profile='public-observer';convars.sv_master='1';convars.sv_password='';convars.vimp_qa_public_observer='0'
grant(8);check(request(8).ok==false,'public observer requires separate opt-in')
convars.vimp_qa_public_observer='1';grant(8,8);check(request(8).ok==false,'public cannot self-grant')
grant(8);grant(7);check(request(8).ok==true,'public console grant accepted')
local coords={[7]={x=0,y=0,z=1},[8]={x=5,y=0,z=1}}
function GetPlayerPed(id)return id end
function GetEntityCoords(id)return coords[id]end
C.qa_inspector(0,{'bindbot','7',case,'8'});askCase(case,17);check(target[3]==0,'public bindbot refused')
C.qa_inspector(0,{'bind','7',case,'8'});askCase(case,18);check(target[3]==0,'public requires consent')
source=8;E['vimp-qa-inspector:volunteer'](true);C.qa_inspector(0,{'bind','7',case,'8'});askCase(case,19);check(target[3]==8,'nearby consenting public human')
coords[8].x=16;askCase(case,20);check(target[3]==0,'public distance limit')
coords[8].x=5;bmap[8]=1;askCase(case,21);check(target[3]==0,'public bucket limit');bmap[8]=0
coords[8].x=0/0;askCase(case,22);check(target[3]==0,'invalid coordinates fail closed');coords[8].x=5
C.qa_inspector(0,{'revoke','8'});askCase(case,23);check(target[3]==0,'public revoked actor')
convars.vimp_qa_public_observer='0';tick();check(request(7).ok==false,'public opt-in removed')
function SetConvar(k,v) convars[k]=v end
convars.vimp_qa_profile='remote-visual';convars.vimp_qa_inspector='0';convars.sv_master='1'
C.qa_inspector_public_enable(7);check(convars.vimp_qa_profile=='remote-visual','player cannot activate')
C.qa_inspector_public_enable(0);check(convars.vimp_qa_profile=='public-observer' and convars.sv_master=='1' and convars.vimp_qa_inspector=='1','console activates only QA convars')
grant(7);check(request(7).ok==true,'activation permits explicit grant')
C.qa_inspector_public_enable(0);check(request(7).ok==false,'reactivation invalidates previous grant')
print(('server checks: %d PASS'):format(count))

convars.vimp_qa_profile='public-observer';convars.vimp_qa_public_observer='1';convars.vimp_qa_inspector='1'
C.qa_inspector(0,{'revoke','8'});local before=#emitted
C.qa_inspector(0,{'offer','8'});check(#emitted==before,'no invite without existing grant')
grant(7);before=#emitted;C.qa_inspector(7,{'offer','7'});check(#emitted==before,'no client offers')
C.qa_inspector(0,{'offer','7'});check(emitted[#emitted].n=='vimp-qa-inspector:offer' and emitted[#emitted].id==7,'only granted target invited')
before=#emitted;C.qa_inspector(0,{'offer','7'});check(#emitted==before,'repeat offer rate limited')
time=time+120001;C.qa_inspector(0,{'offer','7'});check(#emitted==before+1,'invite may be repeated after cooldown')
print('invite server checks: 5 PASS')

-- Opt-in discovery is console-only, per-grant, and revoked if policy changes.
local prior=count
local function discoveryGrant(src) C.qa_inspector(src or 0,{'grant','7','discover-props'}) end
convars={vimp_qa_inspector='1',vimp_qa_profile='local-visual',sv_master='0'}
players={'7'};endpoints[7]='127.0.0.1'
C.qa_inspector(0,{'revoke','7'});discoveryGrant();check(request(7).ok==false,'discovery requires dedicated convar')
convars.vimp_qa_ambient_prop_discovery='1';grant(7);check(request(7).ok==true and request(7).discoverProps==false,'ordinary grant has no discovery even with server convar')
discoveryGrant(7);check(request(7).discoverProps==false,'viewer cannot self-upgrade grant')
discoveryGrant();local r=request(7);check(r.ok==true and r.discoverProps==true and r.mode=='local-visual','trusted explicit discovery grant')
convars.vimp_qa_ambient_prop_discovery='0';tick();check(request(7).ok==false,'discovery opt-in removal revokes active grant')
convars.vimp_qa_ambient_prop_discovery='1';discoveryGrant();check(request(7).discoverProps==true,'regrant valid')
players={'7','8'};endpoints[8]='10.0.0.8';tick();check(request(7).ok==false,'non-loopback entrant revokes discovery')
discoveryGrant();check(request(7).ok==false,'mixed participant lab denied')
players={'7'};discoveryGrant();check(request(7).discoverProps==true,'fresh loopback-only grant')
grant(7);check(request(7).ok==true and request(7).discoverProps==false,'ordinary regrant clears broader permission')
convars.vimp_qa_profile='public-observer';convars.vimp_qa_public_observer='1';convars.sv_master='1'
discoveryGrant();grant(7);r=request(7);check(r.ok==true and r.discoverProps==false,'public never receives discovery')
convars.vimp_qa_profile='remote-visual';convars.vimp_qa_remote='1';convars.sv_master='0';convars.sv_password='private-test'
discoveryGrant();grant(7);r=request(7);check(r.ok==true and r.discoverProps==false,'remote never receives discovery')
print(('discovery server checks: %d PASS'):format(count-prior))

-- Long grant is opt-in and strictly private. Ordinary/public grants are unchanged.
local prior=count
local function fullGrant(src) C.qa_inspector(src or 0,{'grant-suite','7'}) end
convars={vimp_qa_inspector='1',vimp_qa_profile='local-visual',sv_master='0'}
players={'7'}; endpoints[7]='127.0.0.1'; C.qa_inspector(0,{'revoke','7'})
fullGrant();check(request(7).ok==false,'long suite requires explicit convar')
convars.vimp_qa_automatic_suite='1';grant(7);local r=request(7);check(r.ok==true and r.ttl<=900000 and r.longSuite==false,'ordinary grant unchanged')
fullGrant(7);check(request(7).longSuite==false,'client cannot extend grant')
fullGrant();r=request(7);check(r.ok==true and r.ttl>14390000 and r.longSuite==true and r.discoverProps==false,'explicit private long grant')
time=time+901000;check(request(7).ok==true,'survives ordinary expiry')
players={'7','8'};tick();check(request(7).ok==false,'nonloopback entrant invalidates long grant')
fullGrant();check(request(7).ok==false,'mixed lab refuses long grant')
players={'7'};fullGrant();check(request(7).longSuite==true,'isolated lab can regrant')
convars.vimp_qa_automatic_suite='0';tick();check(request(7).ok==false,'opt-in removal revokes')
convars.vimp_qa_automatic_suite='1';fullGrant();time=time+14400001;tick();check(request(7).ok==false,'long grant has hard expiry')
convars.vimp_qa_profile='public-observer';convars.vimp_qa_public_observer='1';convars.sv_master='1';fullGrant();check(request(7).ok==false,'public profile refuses long grant')
grant(7);r=request(7);check(r.ok==true and r.ttl<=900000 and r.longSuite==false,'public ordinary grant unchanged')
print(('suite long-grant checks: %d PASS'):format(count-prior))
do
 local before=count;local perf='QA.PERF.VIEWER'
 local key=0x09F52475B7518AE5
 players={'7','9'};endpoints[9]='127.0.0.1:19999';bmap[7]=0;bmap[9]=0
 convars={vimp_qa_inspector='1',vimp_qa_profile='local-visual',sv_master='0'}
 function GetPlayerPed(id)return id end
 function GetEntityModel(id)assert(id==9);return key end
 grant(7);source=9;E['vimp-qa-inspector:volunteer'](true)
 C.qa_inspector(0,{'bind','7',perf,'9'});askCase(perf,900);check(target[3]==9 and target[4]=='0x09F52475B7518AE5','hex64 exact model only on private authorized receiver')
 bmap[9]=1;askCase(perf,901);check(target[3]==0 and target[4]==nil,'cross bucket no model disclosure');bmap[9]=0
 function GetEntityModel(id)return 0 end
 askCase(perf,902);check(target[3]==9 and target[4]==nil,'unknown model omitted')
 convars.vimp_qa_profile='public-observer';convars.vimp_qa_public_observer='1';convars.sv_master='1'
 function GetEntityCoords(id)return {x=id,y=0,z=0}end
 function GetEntityModel(id)error('public must not read model')end
 grant(7);grant(9);source=9;E['vimp-qa-inspector:volunteer'](true);C.qa_inspector(0,{'bind','7',perf,'9'});askCase(perf,903);check(target[3]==9 and target[4]==nil,'public observer receives no expected model')
 print(('viewer private identity gate: %d PASS'):format(count-before))
end
