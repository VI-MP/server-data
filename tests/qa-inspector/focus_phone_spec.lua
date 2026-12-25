dofile('resources/vimp-qa-inspector/runtime_state.lua')
local A=QARuntimeState
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local function harness(opts)
 opts=opts or {};local e={};local thread,result=nil,nil;local live=true;local clock=0
 local focus,keep,gameKey,gameMouse=true,false,false,false;local foreign=false
 local phone=opts.alreadyPhone or false
 local calls={focus={},key={},mouse={},phone={}}
 function e.CreateThread(fn)thread=coroutine.create(fn)end
 function e.Wait(ms)clock=clock+ms;if opts.foreign and not focus then foreign=true end;coroutine.yield()end
 function e.IsNuiFocused()return focus or foreign end
 function e.IsNuiFocusKeepingInput()return keep end
 function e.SetNuiFocusKeepInput(v)keep=v end
 function e.SetNuiFocus(a,b)
  assert(a==b,'only own fully focused/unfocused state')
  if a then assert(not foreign,'must never take foreign focus') end
  focus=a;calls.focus[#calls.focus+1]=a
 end
 function e.SetGameKeyboardBlocked(v)gameKey=v;calls.key[#calls.key+1]=v end
 function e.SetGameMouseBlocked(v)gameMouse=v;calls.mouse[#calls.mouse+1]=v end
 function e.PlayerPedId()return 1 end
 function e.DoesEntityExist(h)return h==1 end
 function e.IsEntityAPed(h)return h==1 end
 function e.IsPedAPlayer(h)return h==1 end
 function e.GetEntityCoords(h)return {x=10,y=20,z=30}end
 function e.GetEntityModel(h)return 0x123456789abcdef end
 function e.IsEntityDead(h)return false end
 function e.IsPedInAnyVehicle(h,b)return false end
 function e.GetConvar(k,default)assert(k=='vimp_qa_disposable_nonpersistent_ack');return opts.disposable and '1' or default end
 function e.GetCurrentServerEndpoint()return opts.remote and '192.0.2.1:7790' or '127.0.0.1:7790'end
 function e.IsPedRunningMobilePhoneTask(h,b)assert(h==1 and type(b)=='boolean');return phone end
 function e.SetVimpPhonePose(n)
  calls.phone[#calls.phone+1]=n
  if n==0 and opts.loading and #calls.phone==1 then return false,'loading' end
  if n==0 or n==9 then phone=not opts.noTask
  elseif n==-1 then phone=false
  else error('unknown state')end
  return true
 end
 local c={env=e,mode='local-visual',authorized=true,token=1,focusRequested=true,current=function()return live end,
  report=function(phase,status,msg,metrics)assert(not result);result={status=status,metrics=metrics}end}
 local function step()if coroutine.status(thread)~='dead' then local ok,err=coroutine.resume(thread);assert(ok,err)end end
 local function finish()for _=1,150 do step();if coroutine.status(thread)=='dead'then return end end;error('timeout')end
 return {e=e,c=c,calls=calls,step=step,finish=finish,get=function()return result end,
  focus=function()return focus,foreign,gameKey,gameMouse end,phone=function()return phone end,
  cancel=function()live=false;A.cancel()end}
end
local focusId,phoneId='QA.CLIENT.NUI.FOCUS','QA.CLIENT.PHONE.POSE'
do local w=harness()
 check(A.run(focusId,w.c),'focus selected');w.step();check(not w.get() and #w.calls.focus==0,'one scheduler interval for input blocking')
 w.finish();local a,b,k,m=w.focus()
 check(w.get().status=='INCONCLUSIVE' and a and not b and not k and not m,'focus restored and blockers released')
 check(#w.calls.focus==2 and w.calls.focus[1]==false and w.calls.focus[2]==true and #w.calls.key==2 and #w.calls.mouse==2,'actual release/reacquire and blocker cycle')
end
do local w=harness({foreign=true})
 check(A.run(focusId,w.c),'foreign focus scenario');w.finish();local a,b,k,m=w.focus()
 check(w.get().status=='BLOCKED' and not a and b and not k and not m and #w.calls.focus==1,'foreign focus preserved, own blockers removed')
end
do local w=harness()
 check(A.run(focusId,w.c),'cancel focus scenario');w.step();w.step();w.cancel();w.finish();local a,b,k,m=w.focus()
 check(not w.get() and not a and not k and not m and #w.calls.focus==1,'cancel never reacquires focus; blockers removed')
end
do local w=harness({disposable=true})
 check(A.run(phoneId,w.c),'phone selected with disposable ack');w.finish()
 check(w.get().status=='INCONCLUSIVE' and table.concat(w.calls.phone,',')=='0,9,-1' and not w.phone(),'actual phone open/pose/closed readback')
end
do local w=harness({disposable=true,loading=true})
 check(A.run(phoneId,w.c),'phone loading retry');w.step();check(not w.get(),'no early terminal result')
 w.finish();check(w.get().status=='INCONCLUSIVE' and table.concat(w.calls.phone,',')=='0,0,9,-1','loading retry and cleanup')
end
for _,o in ipairs({{}, {disposable=true,remote=true}, {disposable=true,alreadyPhone=true}})do local w=harness(o)
 check(A.run(phoneId,w.c),'blocked phone scenario');w.finish()
 check(w.get().status=='BLOCKED' and #w.calls.phone==0,'non-disposable/remote/preexisting phone untouched')
end
do local w=harness({disposable=true,noTask=true})
 check(A.run(phoneId,w.c),'missing task state');w.finish()
 check(w.get().status=='BLOCKED' and table.concat(w.calls.phone,',')=='0,-1','no fake opening result, own phone put away')
end
do local w=harness({disposable=true,loading=true})
 check(A.run(phoneId,w.c),'cancel during load');w.step();w.cancel();w.finish()
 check(not w.get() and table.concat(w.calls.phone,',')=='0,-1' and not w.phone(),'cancelled loading request removed, no stale result')
end
print(('NUI focus and disposable phone pose: %d checks PASS'):format(count))
