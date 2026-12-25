-- Deterministic, bounded private-lab suite coordinator.
-- It never certifies visual/network sync from a local fixture.
QASuite = {}
local terminal={PASS=true,FAIL=true,BLOCKED=true,INCONCLUSIVE=true,ABORTED=true}
local function elapsed(a,b)return (a-b)&0xffffffff end
function QASuite.new(ids,t,opts)
    assert(type(ids)=='table' and #ids>0 and #ids<=1000)
    local seen,ordered={},{}
    for i,id in ipairs(ids) do
        assert(type(id)=='string' and #id<=80 and not seen[id])
        seen[id]=true; ordered[i]=id
    end
    opts=opts or {}
    return {ids=ordered,index=1,results={},started=t,caseStarted=t,
        phase='SELECT',running=true,limit=math.max(1000,math.min(14400000,opts.limit or 800000)),
        headless=opts.headless==true,timeout=math.max(1000,math.min(opts.headless==true and 950000 or 60000,opts.timeout or 25000)),
        observation=math.max(1000,math.min(30000,opts.observation or 8000))}
end
function QASuite.next(s,t)
    if not s.running then return end
    if elapsed(t,s.started)>=s.limit then return 'expire' end
    if s.phase=='SELECT' then return 'select',s.ids[s.index] end
    if s.phase=='WAIT' and elapsed(t,s.caseStarted)>=s.timeout then return 'timeout' end
end
function QASuite.selected(s,id,rev,t)
    if not s.running or s.phase~='SELECT' or id~=s.ids[s.index] then return false end
    s.rev=rev;s.caseStarted=t;s.observedAt=nil;s.phase='WAIT';return true
end
function QASuite.record(s,t,id,rev,status,stage,message,metrics,scope)
    if not s.running or s.phase~='WAIT' or s.ids[s.index]~=id or s.rev~=rev or not terminal[status] then return false end
    if status=='INCONCLUSIVE' and stage=='PLAYBACK' then
        s.observedAt=s.observedAt or t
        if elapsed(t,s.observedAt)<s.observation then return false end
    end
    -- A local readback cannot promote a full synchronization case to PASS/FAIL.
    if scope~='network' and status=='PASS' then status='INCONCLUSIVE' end
    s.results[#s.results+1]={id=id,status=status,stage=stage or '',reason=message or '',
        metrics=metrics or {},scope=scope or 'local',duration_ms=elapsed(t,s.caseStarted)}
    s.index=s.index+1
    if s.index>#s.ids then s.running=false;s.phase='DONE' else s.phase='SELECT' end
    return true
end
function QASuite.timeout(s,t)
    return QASuite.record(s,t,s.ids[s.index],s.rev,'BLOCKED','TIMEOUT',
        'No terminal result within the bounded case deadline. No synchronization claim.',{},'none')
end
function QASuite.stop(s,t,why)
    if not s.running then return end
    if s.phase=='WAIT' then QASuite.record(s,t,s.ids[s.index],s.rev,'ABORTED','ABORTED',why,{},'none') end
    s.running=false;s.phase='STOPPED';s.reason=why
end
function QASuite.summary(s)
    local counts={PASS=0,FAIL=0,BLOCKED=0,INCONCLUSIVE=0,ABORTED=0}
    for _,r in ipairs(s.results) do counts[r.status]=counts[r.status]+1 end
    local headlessCounts
    if s.headless then
        headlessCounts={PASS=0,FAIL=0,BLOCKED=0,INCONCLUSIVE=0,ABORTED=0}
        for _,r in ipairs(s.results) do
            local state=r.status
            for _,m in ipairs(r.metrics or {}) do if m.label=='Headless' and headlessCounts[m.value]~=nil then state=m.value;break end end
            if headlessCounts[state]~=nil then headlessCounts[state]=headlessCounts[state]+1 end
        end
    end
    return {running=s.running,phase=s.phase,total=#s.ids,done=#s.results,counts=counts,nextId=s.ids[s.index],reason=s.reason,
        headless=s.headless==true,headlessCounts=headlessCounts}
end
