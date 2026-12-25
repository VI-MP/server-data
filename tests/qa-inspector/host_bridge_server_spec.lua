-- Real server.lua integration at native/file API doubles. No server/game opened.
local C,E,H,T={},{},{},{};local sent,files,writes,objects={},{},{},{}
local now=10;local players={'7'};local endpoints={[7]='127.0.0.1',[8]='10.0.0.8'}
local session=string.rep('a',32);local currentSession={schema=1,session=session,active=true}
local convars={vimp_qa_inspector='1',vimp_qa_profile='local-visual',sv_master='0',vimp_qa_automatic_suite='1',vimp_qa_headless='1',vimp_autoreload='0'}
local function encode(v)local k='doc'..tostring(#objects+1);objects[#objects+1]=v;return k end
local function decode(k)local n=tonumber(k:match('^doc(%d+)$'));return objects[n] end
json={encode=encode,decode=decode}
files['host/headless_cases.json']=encode({cases={F1={mode='bot_socket'},F2={mode='sim_tests'},['EXT.SRV.D04']={mode='real_fixture',complete_server=true},['EXT.SRV.O03']={mode='bot_scenario'},['QA.CLIENT.MAP.PARSER']={mode='cpp_mapper'},['QA.EXT.SPECTATE.SCOPE']={mode='scope_fixture'}}})
files['host_bridge_runtime/session.json']=encode(currentSession)
function LoadResourceFile(r,p)assert(r=='vimp-qa-inspector');return files[p] end
function SaveResourceFile(r,p,v,len)assert(r=='vimp-qa-inspector' and len==#v);assert(p:match('^host_bridge_runtime/sessions/[0-9a-f]+/requests/[0-9a-f]+%.[a-z]+$'));files[p]=v;writes[#writes+1]=p;return true end
function GetConvar(k,d)return convars[k] or d end
function GetPlayers()return players end
function GetPlayerEndpoint(id)return endpoints[id] end
function GetPlayerRoutingBucket()return 0 end
function GetGameTimer()return now end
function GetCurrentResourceName()return 'vimp-qa-inspector'end
function RegisterCommand(n,f)C[n]=f end
function RegisterNetEvent(n,f)E[n]=f end
function AddEventHandler(n,f)H[n]=f end
function TriggerClientEvent(n,id,...)sent[#sent+1]={n=n,id=id,args={...}}end
function CreateThread(f)T[#T+1]=coroutine.create(f)end
function Wait()coroutine.yield()end
for _,file in ipairs({'catalog','host_bridge_server','server'})do assert(loadfile('resources/vimp-qa-inspector/'..file..'.lua'))()end
local prefix='vimp-qa-inspector:'
local cnt=0;local function check(a,m)assert(a,m);cnt=cnt+1 end
local function evt(n,id,...)source=id;E[prefix..n](...)end
local function grant(kind,id)C.qa_inspector(0,{kind,tostring(id)})end
local function request(id)now=now+1001;evt('request',id);return sent[#sent]end
local function select(id,case,rev)now=now+120;evt('caseRequest',id,case,rev)end
local function tick(ms)now=now+(ms or 1000);for _,c in ipairs(T)do local ok,e=coroutine.resume(c);assert(ok,e)end end
tick(0)
local function job(case,rev,tag)
    evt('headlessStart',7,case,rev,tag);local m=sent[#sent]
    check(m.n==prefix..'headlessUpdate' and m.args[4]=='RUNNING','real job accepted')
    local nonce=m.args[5];check(type(nonce)=='string' and #nonce==32,'server-generated nonce')
    local base='host_bridge_runtime/sessions/'..session..'/';local req=base..'requests/'..nonce
    local d=decode(files[req..'.json']);check(d.caseId==case and d.session==session and d.nonce==nonce,'exact request record')
    check(writes[#writes]==req..'.ready' and files[req..'.lease']==nonce and files[req..'.ready']==nonce,'ready last')
    return nonce,req,base..'reports/'..nonce..'.json'
end
local function report(path,case,nonce,status,visual)
    files[path]=encode({schema=1,session=session,nonce=nonce,caseId=case,headless_status=status,visual_status=visual or 'NOT_RUN'})
end
grant('grant',7);check(request(7).args[6]==nil,'ordinary grant no headless')
select(7,'F1',1);local n=#writes;evt('headlessStart',7,'F1',1,1);check(#writes==n,'ordinary grant cannot write')
grant('grant-suite',7);local r=request(7);check(r.args[6] and #r.args[6]==6,'explicit private headless allowlist')
select(7,'F1',2);n=#writes;evt('headlessStart',8,'F1',2,1);evt('headlessStart',7,'F1',1,1);evt('headlessStart',7,'F2',2,1);check(#writes==n,'source/revision/case mismatch blocked')
local nonce,req,path=job('F1',2,1)
n=#writes;evt('headlessStart',7,'F1',2,1);check(#writes==n,'tag replay rejected')
local m=#sent;report(path,'F1',string.rep('b',32),'PASS');tick();check(#sent==m,'wrong nonce rejected')
report(path,'F1',nonce,'PASS','PASS');tick();check(#sent==m,'visual PASS rejected')
report(path,'F1',nonce,'RUNNING');tick();check(#sent==m,'running report does not finish')
evt('headlessPulse',7,'F1',2,1);report(path,'F1',nonce,'PASS');tick();check(sent[#sent].args[4]=='PASS' and sent[#sent].args[5]==nonce,'exact headless result delivered')
-- New selection cancels old job, even if forged report arrives later.
select(7,'F2',3);nonce,req,path=job('F2',3,2);select(7,'F1',4);check(files[req..'.cancel']==nonce,'selection cancels old job')
m=#sent;report(path,'F2',nonce,'PASS');tick();check(#sent==m,'stale result ignored')
nonce,req,path=job('F1',4,3);evt('headlessCancel',8,'F1',4,3);check(not files[req..'.cancel'],'wrong requester cannot cancel')
evt('headlessCancel',7,'F1',4,3);check(files[req..'.cancel']==nonce and sent[#sent].args[4]=='ABORTED','authorized cancel')
nonce,req,path=job('F1',4,4);tick(8100);check(files[req..'.cancel']==nonce and sent[#sent].args[4]=='ABORTED','client pulse expiry cancels')
nonce,req,path=job('F1',4,5);files['host_bridge_runtime/session.json']=encode({schema=1,session=string.rep('b',32),active=true});tick();check(files[req..'.cancel']==nonce and sent[#sent].args[4]=='BLOCKED','host restart cancels stale request')
files['host_bridge_runtime/session.json']=encode(currentSession)
nonce,req,path=job('F1',4,6);players={'7','8'};tick();check(files[req..'.cancel']==nonce,'nonloopback entrant revokes host')
players={'7'};grant('grant-suite',7);request(7);select(7,'F1',1);nonce,req,path=job('F1',1,1);H.onResourceStop('vimp-qa-inspector');check(files[req..'.cancel']==nonce,'resource stop cancels owned job')
convars.vimp_qa_profile='public-observer';convars.vimp_qa_public_observer='1';convars.sv_master='1';grant('grant',7);check(request(7).args[6]==nil,'public no bridge')
convars.vimp_qa_profile='local-visual';convars.sv_master='0';convars.vimp_autoreload='1';grant('grant-suite',7);check(request(7).args[6]==nil,'autoreload must be expressly disabled')
convars.vimp_autoreload='0';grant('grant-suite',7);request(7);select(7,'EXT.SRV.O03',99)
nonce,req,path=job('EXT.SRV.O03',99,99)
evt('headlessPulse',7,'EXT.SRV.O03',99,99)
evt('headlessCancel',7,'EXT.SRV.O03',99,99)
check(files[req..'.cancel']==nonce and sent[#sent].args[4]=='ABORTED','scenario cancellation')
select(7,'QA.CLIENT.MAP.PARSER',100);nonce,req,path=job('QA.CLIENT.MAP.PARSER',100,100)
evt('headlessCancel',7,'QA.CLIENT.MAP.PARSER',100,100)
check(files[req..'.cancel']==nonce and sent[#sent].args[4]=='ABORTED','mapper cancellation')
select(7,'QA.EXT.SPECTATE.SCOPE',101);nonce,req,path=job('QA.EXT.SPECTATE.SCOPE',101,101)
evt('headlessCancel',7,'QA.EXT.SPECTATE.SCOPE',101,101)
-- Complete marker must belong to manifest's exact server-only case, never a bot.
select(7,'F1',102);nonce,req,path=job('F1',102,102);m=#sent
files[path]=encode({schema=1,session=session,nonce=nonce,caseId='F1',headless_status='PASS',visual_status='NOT_RUN',complete_server=true});tick();check(#sent==m,'forged complete bot marker rejected')
evt('headlessCancel',7,'F1',102,102)
select(7,'EXT.SRV.D04',103);nonce,req,path=job('EXT.SRV.D04',103,103)
files[path]=encode({schema=1,session=session,nonce=nonce,caseId='EXT.SRV.D04',headless_status='PASS',visual_status='NOT_RUN',complete_server=true});tick();check(sent[#sent].args[4]=='PASS' and sent[#sent].args[6]==true,'complete pure server witness transmitted with no visual PASS')
print(('host server integration: %d PASS'):format(cnt))
-- Rapid automatic case traversal: a throttled selection must not launch until acknowledged and retried.
select(7,'F1',104)
local priorWrites=#writes;local beforeAck=#sent
evt('caseRequest',7,'F2',105)
evt('headlessStart',7,'F2',105,105)
check(#writes==priorWrites and #sent==beforeAck,'throttled selection has no job or acknowledgement')
now=now+250;evt('caseRequest',7,'F2',105)
local accepted=false
for i=beforeAck+1,#sent do local v=sent[i];if v.n==prefix..'caseAccepted' and v.args[1]=='F2' and v.args[2]==105 then accepted=true end end
check(accepted,'retry selection acknowledges exact accepted revision')
nonce,req,path=job('F2',105,105)
evt('headlessCancel',7,'F2',105,105)
print('rate-limited selection acknowledgement regression PASS')
local staleBefore=#sent;now=now+250;evt('caseRequest',7,'F1',104)
local staleAck=false;for i=staleBefore+1,#sent do if sent[i].n==prefix..'caseAccepted' then staleAck=true end end
check(not staleAck,'old server revision cannot acknowledge selection')
print('stale server acknowledgement gate PASS')
