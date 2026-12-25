-- Verify actual state adapter's bounded own KVP/event calls using API mocks.
dofile('resources/vimp-qa-inspector/state_next.lua')
local A=QANextState
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local key='vimpqa-state-next-ephemeral'
local function env(opts)
 local t={};opts=opts or {}
 local store=opts.store or {}
 local handlers={}
 local thread,report
 local alive=true;local cancelled=false
 local calls={writes=0,deletes=0,remove=0,trigger=0}
 local e={}
 function e.GetResourceKvpString(k)local v=store[k];return v~=nil and tostring(v) or nil end
 function e.GetResourceKvpInt(k)return math.type(store[k])=='integer' and store[k] or 0 end
 function e.GetResourceKvpFloat(k)return type(store[k])=='number' and store[k] or 0 end
 function e.SetResourceKvp(k,v)assert(k==key and type(v)=='string');store[k]=v;calls.writes=calls.writes+1 end
 function e.SetResourceKvpInt(k,v)assert(k==key..'-int' and math.type(v)=='integer');store[k]=v;calls.writes=calls.writes+1 end
 function e.SetResourceKvpFloat(k,v)assert(k==key..'-float' and math.type(v)=='float');store[k]=v;calls.writes=calls.writes+1 end
 function e.DeleteResourceKvp(k)assert(k==key or k==key..'-int' or k==key..'-float');store[k]=nil;calls.deletes=calls.deletes+1 end
 function e.GetCurrentResourceName()return 'vimp-qa-inspector'end
 function e.AddEventHandler(name,cb)assert(name:match('^vimpqa%-next:vimp%-qa%-inspector:%d+$'));handlers[name]=cb;return {name=name}end
 function e.RemoveEventHandler(h)calls.remove=calls.remove+1;if not opts.badRemove then handlers[h.name]=nil end end
 function e.TriggerEvent(name,...)
  calls.trigger=calls.trigger+1;cancelled=false
  if handlers[name] then
   handlers[name](...)
   if opts.double then handlers[name](...) end
  end
 end
 function e.CancelEvent()cancelled=true end
 function e.WasEventCanceled()return cancelled end
 function e.CreateThread(fn)thread=coroutine.create(fn)end
 function e.Wait()coroutine.yield()end
 if opts.missing then e[opts.missing]=nil end
 local c={env=e,lab=true,authorized=true,scopeVerified=true,current=function()return alive end,
  report=function(stage,status,msg,metrics)assert(not report);report={stage=stage,status=status,msg=msg,metrics=metrics}end}
 local function tick()if coroutine.status(thread)~='dead' then local ok,err=coroutine.resume(thread);assert(ok,err) end end
 local function finish()for _=1,100 do tick();if coroutine.status(thread)=='dead' then return end end;error('timeout')end
 local function metric(k)for _,m in ipairs(report.metrics)do if m.label==k then return m.value end end end
 return {context=c,calls=calls,store=store,handlers=handlers,tick=tick,finish=finish,report=function()return report end,metric=metric,stop=function()alive=false;A.cancel()end}
end
local kvp,event='QA.CLIENT.STORAGE.KVP','QA.CLIENT.EVENTS'
do local w=env()
 check(A.run(kvp,w.context),'start typed KVP');w.finish()
 check(w.report().status=='INCONCLUSIVE' and w.calls.writes==3 and w.calls.deletes==3 and next(w.store)==nil,'three typed lifecycle writes, readback and deletion')
 check(w.metric('stringMatched')=='true' and w.metric('intMatched')=='true' and w.metric('floatMatched')=='true','typed evidence exported')
end
do local w=env({store={[key..'-float']=7}})
 check(A.run(kvp,w.context),'occupied key probe starts');w.finish()
 check(w.report().status=='BLOCKED' and w.calls.writes==0 and w.store[key..'-float']==7,'preexisting typed scratch not modified')
end
do local w=env({missing='SetResourceKvpFloat'})
 check(A.run(kvp,w.context),'missing KVP probe starts');w.finish()
 check(w.report().status=='BLOCKED' and w.calls.writes==0,'missing capability preflight before mutation')
end
do local w=env()
 check(A.run(event,w.context),'start local events')
 w.tick();check(w.report()==nil and next(w.handlers)~=nil,'no terminal report before execution')
 w.finish()
 check(w.report().status=='INCONCLUSIVE' and w.calls.trigger==4 and w.calls.remove==1 and next(w.handlers)==nil,'three distinct initial emissions and fourth silent after remove')
 check(w.metric('cancellationObserved')=='true' and w.metric('delivered')==3 and w.metric('afterRemove')==3,'cancel and exact callback counts reported')
end
do local w=env({double=true})
 check(A.run(event,w.context),'duplicate injection starts');w.finish()
 check(w.report().status=='FAIL','extra callbacks prevent successful readback')
end
do local w=env({badRemove=true})
 check(A.run(event,w.context),'failed removal probe starts');w.finish()
 check(w.report().status=='FAIL','callback after remove prevents successful readback')
end
do local w=env()
 check(A.run(event,w.context),'cancel probe starts');w.tick();w.stop()
 check(next(w.handlers)==nil and w.calls.remove==1,'cancellation synchronously releases handler')
 w.finish();check(w.report()==nil and w.calls.remove==1,'stale coroutine cannot report or remove twice')
end
print(('typed KVP/local event adapters: %d checks PASS'):format(count))
