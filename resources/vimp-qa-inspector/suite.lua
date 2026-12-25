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
        headless=opts.headless==true,combined=opts.combined==true,hostIds=opts.hostIds or {},hostEnabled=opts.hostEnabled==true,timeout=math.max(1000,math.min(opts.headless==true and 950000 or 60000,opts.timeout or 25000)),
        observation=math.max(1000,math.min(30000,opts.observation or 8000))}
end
function QASuite.next(s,t)
    if not s.running then return end
    if elapsed(t,s.started)>=s.limit then return 'expire' end
    if s.phase=='SELECT' then return 'select',s.ids[s.index] end
    if s.phase=='WAIT' and elapsed(t,s.caseStarted)>=s.timeout then return 'timeout' end
    if s.phase=='HOST' then return 'host' end
    if s.phase=='WAIT_HOST' and elapsed(t,s.hostStarted)>=950000 then return 'host_timeout' end
end
function QASuite.selected(s,id,rev,t)
    if not s.running or s.phase~='SELECT' or id~=s.ids[s.index] then return false end
    s.rev=rev;s.caseStarted=t;s.observedAt=nil;s.localResult=nil;s.snapshotPending=nil;s.hostStarted=nil;s.phase='WAIT';return true
end
local function finish(s,row)
    s.results[#s.results+1]=row
    s.index=s.index+1
    if s.index>#s.ids then s.running=false;s.phase='DONE' else s.phase='SELECT' end
    return true
end
local function lane(status,stage,message,metrics,duration)
    return {status=status,stage=stage or '',reason=message or '',metrics=metrics or {},duration_ms=duration}
end
local function combinedFinish(s,t,host)
    local complete=host.complete_server==true and (s.ids[s.index]=='EXT.SRV.D04' or s.ids[s.index]=='EXT.SRV.D06') and (host.status=='PASS' or host.status=='FAIL')
    local l=s.localResult or lane('NOT_RUN','LOCAL','Local phase did not run.',{},0)
    local status='INCONCLUSIVE'
    if l.status=='ABORTED' or host.status=='ABORTED' then status='ABORTED'
    elseif l.status=='FAIL' or host.status=='FAIL' then status='FAIL'
    elseif (l.status=='BLOCKED' or l.status=='NOT_RUN') and (host.status=='BLOCKED' or host.status=='NOT_RUN') then status='BLOCKED'
    elseif complete and host.status=='PASS' then status='PASS' end
    -- FAIL indicates a lane failure, not a verdict about visible replica behavior.
    return finish(s,{id=s.ids[s.index],status=status,scope=complete and 'server' or 'combined',stage='COMBINED',
        reason=complete and 'Full pure-server verdict; remote visual synchronization not applicable.' or 'Separate local and headless evidence; remote visual synchronization NOT_RUN.',
        lanes={local_fixture=l,headless=host},visual='NOT_RUN',visualApplicable=not complete,metrics={},duration_ms=elapsed(t,s.caseStarted)})
end
function QASuite.localReady(s,t,status,stage)
    if not s.running or s.phase~='WAIT' or not terminal[status] then return false end
    if status=='INCONCLUSIVE' and stage=='PLAYBACK' then
        s.observedAt=s.observedAt or t
        if elapsed(t,s.observedAt)<s.observation then return false end
    end
    return true
end
function QASuite.record(s,t,id,rev,status,stage,message,metrics,scope,snapshot)
    if not s.running or s.ids[s.index]~=id or s.rev~=rev or not terminal[status] then return false end
    if s.combined and s.phase=='WAIT_HOST' then
        if scope~='headless' and scope~='server' then return false end
        local h=lane(status,stage,message,metrics,elapsed(t,s.hostStarted))
        h.complete_server=scope=='server' and (id=='EXT.SRV.D04' or id=='EXT.SRV.D06') and (status=='PASS' or status=='FAIL') or nil
        return combinedFinish(s,t,h)
    end
    if s.phase~='WAIT' then return false end
    if s.combined and scope~='local' and scope~='none' then return false end
    if not QASuite.localReady(s,t,status,stage) then return false end
    if s.combined then
        s.localResult=lane(status,stage,message,metrics,elapsed(t,s.caseStarted));s.localResult.snapshot=snapshot
        if s.hostIds[id] then s.phase='HOST';return true end
        return combinedFinish(s,t,lane(s.hostEnabled and 'NOT_RUN' or 'BLOCKED','HOST_UNAVAILABLE',
            s.hostEnabled and 'No allowlisted host recipe for this case.' or 'Private host bridge unavailable.',{},0))
    end
    -- A local readback cannot promote a full synchronization case to PASS.
    if scope=='server' and (not s.headless or (id~='EXT.SRV.D04' and id~='EXT.SRV.D06') or (status~='PASS' and status~='FAIL')) then scope='headless' end
    if scope~='network' and scope~='server' and status=='PASS' then status='INCONCLUSIVE' end
    return finish(s,{id=id,status=status,stage=stage or '',reason=message or '',
        metrics=metrics or {},snapshot=snapshot,scope=scope or 'local',visual=scope=='server' and 'NOT_RUN' or nil,visualApplicable=scope~='server',duration_ms=elapsed(t,s.caseStarted)})
end
function QASuite.hostStarted(s,id,rev,t)
    if not s.combined or not s.running or s.phase~='HOST' or id~=s.ids[s.index] or rev~=s.rev then return false end
    s.hostStarted=t;s.phase='WAIT_HOST';return true
end
function QASuite.timeout(s,t)
    if s.combined and s.phase=='WAIT_HOST' then
        return QASuite.record(s,t,s.ids[s.index],s.rev,'BLOCKED','TIMEOUT','Host deadline exceeded.',{},'headless')
    end
    return QASuite.record(s,t,s.ids[s.index],s.rev,'BLOCKED','TIMEOUT',
        'No terminal result within the bounded case deadline. No synchronization claim.',{},'none')
end
function QASuite.stop(s,t,why)
    if not s.running then return end
    if s.combined then
        if s.phase~='SELECT' then
            if s.snapshotPending and not s.localResult then
                local r=s.snapshotPending
                s.localResult=lane(r.status,r.stage,r.message,r.metrics,elapsed(t,s.caseStarted))
                s.localResult.snapshot={status='ABORTED',reason=why,visual='NOT_CERTIFIED'}
                s.snapshotPending=nil
            end
            s.localResult=s.localResult or lane('ABORTED','ABORTED',why,{},elapsed(t,s.caseStarted))
            combinedFinish(s,t,lane('ABORTED','ABORTED',why,{},s.hostStarted and elapsed(t,s.hostStarted) or 0))
        end
    elseif s.phase=='WAIT' then
        if s.snapshotPending then
            local r=s.snapshotPending;s.snapshotPending=nil
            QASuite.record(s,t,s.ids[s.index],s.rev,r.status,r.stage,r.message,r.metrics,'local',{status='ABORTED',reason=why,visual='NOT_CERTIFIED'})
        else QASuite.record(s,t,s.ids[s.index],s.rev,'ABORTED','ABORTED',why,{},'none') end
    end
    s.running=false;s.phase='STOPPED';s.reason=why
end
function QASuite.resume(s,t,opts)
    if s.running or s.phase~='STOPPED' or not s.ids[s.index] then return false end
    s.running=true;s.phase='SELECT';s.started=t;s.limit=math.max(1000,math.min(14400000,opts.limit or 800000))
    s.hostIds=opts.hostIds or {};s.hostEnabled=opts.hostEnabled==true;s.captureConsent=opts.captureConsent==true and not s.headless;s.snapshotConsent=opts.snapshotConsent==true and not s.headless
    s.reason=nil;return true
end
function QASuite.summary(s)
    local counts={PASS=0,FAIL=0,BLOCKED=0,INCONCLUSIVE=0,ABORTED=0}
    for _,r in ipairs(s.results) do counts[r.status]=counts[r.status]+1 end
    local headlessCounts,localCounts
    if s.headless or s.combined then
        headlessCounts={PASS=0,FAIL=0,BLOCKED=0,INCONCLUSIVE=0,ABORTED=0,NOT_RUN=0}
        for _,r in ipairs(s.results) do
            local state=r.status
            if r.lanes then state=r.lanes.headless.status end
            for _,m in ipairs(r.metrics or {}) do if m.label=='Headless' and headlessCounts[m.value]~=nil then state=m.value;break end end
            if headlessCounts[state]~=nil then headlessCounts[state]=headlessCounts[state]+1 end
        end
    end
    if s.combined then
        localCounts={PASS=0,FAIL=0,BLOCKED=0,INCONCLUSIVE=0,ABORTED=0,NOT_RUN=0}
        for _,r in ipairs(s.results) do local v=r.lanes.local_fixture.status;localCounts[v]=localCounts[v]+1 end
    end
    return {running=s.running,phase=s.phase,total=#s.ids,done=#s.results,counts=counts,nextId=s.ids[s.index],reason=s.reason,
        headless=s.headless==true,combined=s.combined==true,headlessCounts=headlessCounts,localCounts=localCounts,scope=s.scope}
end
