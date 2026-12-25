dofile('resources/vimp-qa-inspector/suite.lua')
local ids={'a','b','c'}
local s=QASuite.new(ids,0,{timeout=15000,observation=3000})
assert(QASuite.next(s,0)=='select')
assert(not QASuite.selected(s,'b',1,0));assert(QASuite.selected(s,'a',1,0))
assert(not QASuite.record(s,1,'a',2,'PASS','READBACK','stale',{},'local'))
assert(not QASuite.record(s,1,'a',1,'RUNNING','PREPARING','busy',{},'local'))
assert(not QASuite.record(s,1,'a',1,'INCONCLUSIVE','PLAYBACK','motion',{},'local'))
assert(not QASuite.record(s,3000,'a',1,'INCONCLUSIVE','PLAYBACK','motion',{},'local'))
assert(QASuite.record(s,3001,'a',1,'INCONCLUSIVE','PLAYBACK','motion',{},'local'))
assert(QASuite.selected(s,'b',2,3010));assert(QASuite.record(s,3012,'b',2,'PASS','READBACK','local only',{},'local'))
assert(s.results[2].status=='INCONCLUSIVE')
assert(QASuite.selected(s,'c',3,3020));assert(QASuite.next(s,18020)=='timeout')
assert(QASuite.timeout(s,18020));assert(not s.running and s.phase=='DONE')
local sum=QASuite.summary(s);assert(sum.done==3 and sum.counts.BLOCKED==1 and sum.counts.INCONCLUSIVE==2 and sum.counts.PASS==0)
local t=QASuite.new(ids,0,{limit=3000});assert(QASuite.selected(t,'a',1,0));assert(QASuite.next(t,3000)=='expire')
QASuite.stop(t,3000,'expired');assert(t.results[1].status=='ABORTED');assert(t.phase=='STOPPED' and QASuite.summary(t).nextId=='b')
local q=QASuite.new(ids,0xffffffff-10);assert(QASuite.selected(q,'a',1,0xffffffff-10));assert(not QASuite.next(q,25));assert(QASuite.record(q,25,'a',1,'FAIL','READBACK','assertion false',{},'network'))
assert(q.results[1].duration_ms==36)
local seen={};dofile('resources/vimp-qa-inspector/catalog.lua');local all={};for _,c in ipairs(QAInspectorCatalog)do all[#all+1]=c.id end
local a=QASuite.new(all,0);for i,id in ipairs(all)do local op,nextId=QASuite.next(a,i);assert(op=='select' and nextId==id);assert(QASuite.selected(a,id,i,i));assert(QASuite.record(a,i,id,i,'BLOCKED','NO_ADAPTER','deliberate fixture',{},'none'));assert(not seen[id]);seen[id]=true end
assert(#a.results==421 and QASuite.summary(a).counts.BLOCKED==421 and not a.running)
print('suite: bounded sequencing, stale revision, observation dwell, timeout, local result non-certification, cancellation, wrap, 421-ID traversal PASS')

local full=QASuite.new(all,0,{limit=14399000})
for i,id in ipairs(all) do
    local at=(i-1)*26000
    assert(QASuite.next(full,at)=='select');assert(QASuite.selected(full,id,i,at));
    assert(QASuite.next(full,at+25000)=='timeout');assert(QASuite.timeout(full,at+25000))
end
assert(full.phase=='DONE' and #full.results==421 and QASuite.summary(full).counts.BLOCKED==421)
print('suite full worst-case time budget: 421 deadline cases without renewal PASS')
