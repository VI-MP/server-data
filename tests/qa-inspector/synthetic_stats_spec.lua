-- Actual QANextState.run and synthetic KVP profile logic under native mocks.
dofile('resources/vimp-qa-inspector/state_next.lua')
local id='QA.EXT.VISE.DATA.STATS'
local ka,kb='vimpqa-synthetic-stats-A','vimpqa-synthetic-stats-B'
local e,mem,writes,deletes,live,result,damage
local function reset()
    mem={};writes={};deletes={};live=true;result=nil;damage=nil;e={}
    function e.GetResourceKvpString(k)return type(mem[k])=='string' and mem[k] or nil end
    function e.GetResourceKvpInt(k)return type(mem[k])=='number' and mem[k] or 0 end
    function e.GetResourceKvpFloat(k)return type(mem[k])=='number' and mem[k] or 0 end
    function e.SetResourceKvp(k,v)
        assert(live and (k==ka or k==kb),'foreign or stale write')
        assert(type(v)=='string');writes[#writes+1]={k,v};mem[k]=v
        if damage=='first-write' and #writes==1 then mem[k]='unknown-foreign-value' end
        if damage=='cancel' and #writes==1 then live=false end
        if damage=='cross' and #writes==3 then mem[kb]='foreign-cross-write' end
    end
    function e.DeleteResourceKvp(k)
        assert(k==ka or k==kb,'foreign delete');deletes[#deletes+1]=k
        if damage~='delete' then mem[k]=nil end
    end
    function e.CreateThread(f)f()end
    function e.Wait()error('unexpected yield during scratch operation')end
end
local n=0
local function check(ok,msg)assert(ok,msg);n=n+1 end
local function run()
    return QANextState.run(id,{env=e,lab=true,authorized=true,scopeVerified=true,current=function()return live end,
      report=function(phase,status,message,metrics)result={phase=phase,status=status,message=message,metrics=metrics}end})
end
local function metric(name)
    for _,v in ipairs(result.metrics)do if v.label==name then return v.value end end
end
reset();check(QANextState.inspectorSupports(id),'catalog case linked to actual run dispatch')
check(run() and result.status=='INCONCLUSIVE' and result.phase=='READBACK','actual synthetic profile readback, no full certification')
check(#writes==4 and #deletes==2 and not next(mem),'four exact writes and only owned deletion')
check(metric('invalidRejected')==7 and metric('profilesObserved')==2 and metric('isolationObserved')=='true' and metric('cleanupVerified')=='true','bounded invalid attempts and independent readback observed')
check(writes[1][1]==ka and writes[2][1]==kb and writes[3][1]==ka and writes[4][1]==ka,'second isolated profile never overwritten')
check(writes[3][2]=='stamina=0;credits=10000;stage=3' and writes[4][2]=='stamina=100;credits=0;stage=0','valid min/max boundaries actually stored')
reset();mem[ka]='existing';check(run() and result.status=='BLOCKED' and #writes==0 and #deletes==0 and mem[ka]=='existing','never overwrite pre-existing key')
reset();mem[kb]=19;check(run() and result.status=='BLOCKED' and #writes==0 and #deletes==0 and mem[kb]==19,'numeric existing key preflight blocks')
reset();damage='first-write';check(run() and result.status=='BLOCKED' and #writes==1 and #deletes==0 and mem[ka]=='unknown-foreign-value','unexpected readback preserved instead of deleting it')
reset();damage='cancel';check(run() and result==nil and #writes==1 and #deletes==1 and not next(mem),'cancel cleans only own committed value, no stale result')
reset();damage='delete';check(run() and result.status=='BLOCKED' and metric('cleanupVerified')=='false' and mem[ka]~=nil and mem[kb]~=nil,'cleanup failure blocks')
reset();damage='cross';check(run() and result.status=='BLOCKED' and mem[kb]=='foreign-cross-write' and mem[ka]==nil,'wrong second profile readback blocks; preserve unknown value')
reset();e.GetResourceKvpFloat=nil;check(run() and result.status=='BLOCKED' and #writes==0,'missing capability fails before writes')
print(('synthetic KVP stats fixture: %d PASS; native mocks only'):format(n))
