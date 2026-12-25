-- Actual resource routing with native API doubles: no visual/network certification.
dofile('resources/vimp-qa-inspector/runtime_state.lua')
dofile('resources/vimp-qa-inspector/media_qa.lua')
local count=0
local function check(x,m)assert(x,m);count=count+1 end
local function harness(A,opts)
 opts=opts or {}
 local thread,result,live,clock=nil,nil,true,0
 local e={}
 function e.CreateThread(fn)thread=coroutine.create(fn)end
 function e.Wait(ms)clock=clock+math.max(ms,1);coroutine.yield()end
 function e.GetGameTimer()return clock end
 local c={mode=opts.mode or 'local-visual',authorized=true,token=1,rev=2,env=e,current=function()return live end,
 report=function(phase,status,msg,metrics)assert(not result);result={phase=phase,status=status,msg=msg,metrics=metrics}end}
 local function step()
  if thread and coroutine.status(thread)~='dead' then local ok,r=coroutine.resume(thread);assert(ok,r)end
 end
 local function finish()
  for _=1,350 do step();if coroutine.status(thread)=='dead' then return end end;error('fixture timeout')
 end
 return {e=e,c=c,step=step,finish=finish,get=function()return result end,cancel=function()live=false;A.cancel()end}
end
local idleId='QA.CLIENT.CAMERA.IDLE'
local function idle(opts)
 local w=harness(QARuntimeState,opts);local e=w.e;local on=opts.on or false;local calls={}
 function e.IsGameplayCamRendering()return not opts.other end
 function e.IsIdleCamEnabled()return on end
 function e.SetIdleCamEnabled(v)
  calls[#calls+1]=v
  if not opts.noEnable or v==false then on=v end
 end
 return w,calls,function()return on end
end
do local w,calls,on=idle({})
 check(QARuntimeState.run(idleId,w.c),'idle selected')
 w.step();check(on() and not w.get(),'actual enable requested, no early terminal report')
 w.finish()
 check(w.get().status=='INCONCLUSIVE' and #calls==2 and calls[1] and calls[2]==false and on()==false,'enable samples and restore baseline')
end
do local w,calls=idle({on=true})
 check(QARuntimeState.run(idleId,w.c),'foreign idle state checks')
 w.finish();check(w.get().status=='BLOCKED' and #calls==0,'preexisting request never disabled')
end
do local w,calls,on=idle({})
 check(QARuntimeState.run(idleId,w.c),'cancel idle request starts')
 w.step();w.cancel();w.finish()
 check(on()==false and #calls==2 and not w.get(),'cancel releases own request without stale result')
end
do local w,calls=idle({noEnable=true})
 check(QARuntimeState.run(idleId,w.c),'rejected enable starts')
 w.finish();check(w.get().status=='FAIL' and #calls==2,'readback failure distinguished')
end
local function map(opts)
 local w=harness(QARuntimeState,opts);local e=w.e;local tabs={};local b=nil;local coords=nil;local assignments={}
 function e.PlayerPedId()return 1 end
 function e.DoesEntityExist(h)return h==1 end
 function e.IsEntityAPed(h)return h==1 end
 function e.IsPedAPlayer(h)return h==1 end
 function e.GetEntityCoords(h)assert(h==1);return {x=10,y=20,z=30}end
 function e.vector3(x,y,z)return {x=x,y=y,z=z}end
 function e.CreateMapCategory(id,label)assert(id=='qa-runtime-state-tab');tabs[id]=true;return true end
 function e.CreateMapGroup(id,g,label)assert(tabs[id]);tabs[g]=true;return true end
 function e.AddMapHeading(id,label)return tabs[id]==true end
 function e.SetMapCategoryHighlighted(id,v)return tabs[id]==true end
 function e.SetMapCategoryVisible(id,v)return tabs[id]==true end
 function e.RemoveMapCategory(id)assert(tabs[id]);tabs[id]=nil;if id=='qa-runtime-state-tab' then tabs['qa-runtime-state-group']=nil end;return true end
 function e.BlipAddForCoords(style,p)assert(style==0x811F9939 and p.x==14 and p.y==22);b=8;coords=p;return b end
 function e.DoesBlipExist(id)return id==b end
 function e.GetBlipCoords(id)assert(id==b);return opts.badCoords and {x=0,y=0,z=0} or coords end
 function e.SetBlipCustomName(id,label)return id==b end
 function e.SetBlipMapGroup(id,parent)assert(id==b and (parent==nil or tabs[parent]));assignments[#assignments+1]=parent or 'none';return true end
 function e.ClearBlip(id)assert(id==b);b=nil end
 return w,tabs,assignments,function()return b end
end
do local w,tabs,assignments,b=map({})
 check(QARuntimeState.run('QA.CLIENT.MAP.HUD',w.c),'map route selected')
 w.finish()
 check(w.get().status=='INCONCLUSIVE' and #assignments==3 and assignments[3]=='none','owned group reassignment native calls observed')
 check(next(tabs)==nil and b()==nil,'owned tab/group/blip cleanup verified')
end
do local w,tabs,assignments,b=map({badCoords=true})
 check(QARuntimeState.run('QA.CLIENT.MAP.HUD',w.c),'wrong map coordinates route')
 w.finish();check(w.get().status=='BLOCKED' and b()==nil and next(tabs)==nil and #assignments==0,'bad readback cleanup and no subsequent assignment')
end
local function dui(opts)
 local w=harness(QAMedia,opts);local e=w.e;local h=nil;local calls={messages=0,move=0,down=0,up=0,destroy=0};local payload=nil
 function e.CreateDui(url,x,y)assert(url=='nui://vimp-qa-inspector/html/media_dui.html' and x==320 and y==180);h=10;return h end
 function e.DestroyDui(v)assert(v==h);calls.destroy=calls.destroy+1;if not opts.badDestroy then h=nil end end
 function e.IsDuiAvailable(v)return h==v end
 function e.GetDuiHandle(v)assert(v==h);return 'private-dui' end
 local function ack(step,rev)
  return QAMedia.ack({token=1,rev=rev or 2,caseId='QA.CLIENT.NUI.DUI',nonce=payload.nonce,action='dui_observe',step=step,observed=true})
 end
 function e.SendDuiMessage(v,json)
  assert(v==h);calls.messages=calls.messages+1
  payload={nonce=tonumber(json:match('"nonce":(%d+)')),step=tonumber(json:match('"step":(%d+)'))}
  check(not ack(payload.step,99),'stale DUI acknowledgment rejected')
  if not opts.noAck then check(ack(payload.step),'expected DUI ack accepted');check(not ack(payload.step),'duplicate ack rejected') end
 end
 function e.SendDuiMouseMove(v,x,y)assert(v==h and x==84 and y==100);calls.move=calls.move+1 end
 function e.SendDuiMouseDown(v,key)assert(v==h and key=='left');calls.down=calls.down+1 end
 function e.SendDuiMouseUp(v,key)assert(v==h and key=='left');calls.up=calls.up+1;check(ack(3),'mouse stage ack')end
 return w,calls,function()return h end
end
do local w,calls,h=dui({})
 check(QAMedia.run('QA.CLIENT.NUI.DUI',w.c),'DUI actual probe')
 w.finish()
 check(w.get().status=='INCONCLUSIVE' and calls.messages==2 and calls.move==1 and calls.down==1 and calls.up==1 and calls.destroy==1 and not h(),'two message acknowledgments, own pointer and destroy')
end
do local w,calls,h=dui({noAck=true})
 check(QAMedia.run('QA.CLIENT.NUI.DUI',w.c),'missing DUI ack')
 w.finish();check(w.get().status=='BLOCKED' and calls.messages==1 and calls.move==0 and calls.destroy==1 and not h(),'timeout has no false result, cleanup')
end
do local w,calls=dui({badDestroy=true})
 check(QAMedia.run('QA.CLIENT.NUI.DUI',w.c),'DUI failed destroy probe')
 w.finish();check(w.get().status=='BLOCKED' and calls.destroy==1,'DUI unavailable readback mandatory')
end
print(('extended client runtime + DUI: %d checks PASS'):format(count))
