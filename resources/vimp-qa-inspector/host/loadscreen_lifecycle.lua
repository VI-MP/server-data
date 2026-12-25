-- Run the actual sibling vimp-loadscreen/client.lua in fresh Lua VM environments.
-- The scheduler and engine natives are test doubles, not a game.
local checks=0
local function check(v,m)assert(v,m);checks=checks+1 end
local function world(opts)
 opts=opts or {};local now=1000;local tasks,events,exported,msgs,closed,hello={}, {}, {}, {}, {},0
 local shown=opts.shown~=false;local shutdown=0;local faded=true;local ped=17
 local states={a='starting',b='starting'}
 local e=setmetatable({}, {__index=_G})
 e.Config={Title='QA',MinSeconds=2,MaxSeconds=10,ManualShutdown=opts.manual==true}
 e.GetGameTimer=function()return now end
 e.SendLoadingScreenMessage=function(m)msgs[#msgs+1]=m end
 e.VimpIsLoadingScreenShown=function()return shown end
 if opts.incompatible then e.SendLoadingScreenMessage=false end
 e.ShutdownLoadingScreenNui=function()shutdown=shutdown+1;shown=false end
 e.AddEventHandler=function(n,f)events[n]=f end
 e.RegisterNetEvent=e.AddEventHandler
 e.exports=function(n,f)exported[n]=f end
 e.TriggerServerEvent=function(n)assert(n=='vimp-loadscreen:hello');hello=hello+1 end
 e.TriggerEvent=function(n,why)assert(n=='vimp-loadscreen:closed');closed[#closed+1]=why end
 e.SetTimeout=function(ms,f)tasks[#tasks+1]={at=now+ms,c=coroutine.create(f)}end
 e.CreateThread=function(f)tasks[#tasks+1]={at=now,c=coroutine.create(f)}end
 e.Wait=function(ms)return coroutine.yield(ms)end
 e.GetResourceState=function(n)return states[n]end
 e.PlayerPedId=function()return ped end;e.IsScreenFadedIn=function()return faded end
 e.PlayerId=function()return 1 end;e.GetPlayerName=function()return 'QA fixture' end
 e.GetCurrentServerEndpoint=function()return '127.0.0.1:1234' end
 e.print=function()end
 assert(loadfile('client.lua','t',e))()
 local function advance(ms)
  local target=now+ms;local steps=0
  repeat
   local nextTask
   for _,t in ipairs(tasks)do
    if coroutine.status(t.c)~='dead' and t.at<=target and (not nextTask or t.at<nextTask.at) then nextTask=t end
   end
   if not nextTask then break end
   now=nextTask.at;local ok,delay=coroutine.resume(nextTask.c);assert(ok,delay)
   if coroutine.status(nextTask.c)~='dead' then assert(type(delay)=='number' and delay>0);nextTask.at=now+delay end
   steps=steps+1;assert(steps<1000,'scheduler bounded')
  until false
  now=target
 end
 local function phase()
  for i=#msgs,1,-1 do if msgs[i].type=='state' then return msgs[i] end end
 end
 local function count(t)local n=0;for _,m in ipairs(msgs)do if m.type==t then n=n+1 end end;return n end
 return {advance=advance,phase=phase,count=count,hello=function()return hello end,
 info=function()events['vimp-loadscreen:info']({resources={'a','b'},hostname='QA'})end,
 states=states,setFaded=function(v)faded=v end,setPed=function(v)ped=v end,closeCore=function()shown=false end,
 eventClose=function()events['vimp-loadscreen:shutdown']()end,exported=exported,shutdown=function()return shutdown end,closed=closed}
end
-- Incompatible API and hidden core screen do nothing.
for _,opt in ipairs({{incompatible=true},{shown=false}})do local w=world(opt);w.advance(20000);check(w.hello()==0 and w.count('setup')==0 and w.shutdown()==0,'old build/no screen must not block')end
do local w=world();w.advance(0);check(w.hello()==1 and w.count('setup')==1,'setup and hello once')
 w.info();w.advance(200);check(w.phase().phase=='resources' and w.phase().started==0,'resources incomplete')
 w.states.a='started';w.advance(200);check(w.phase().started==1,'first resource observed')
 w.states.b='started';w.setFaded(false);w.advance(200);check(w.phase().phase=='world' and w.count('hide')==0,'world gate')
 w.setFaded(true);w.advance(1000);w.setFaded(false);w.advance(200);check(w.count('hide')==0,'faded interruption resets settle')
 w.setFaded(true);w.advance(1400);check(w.count('hide')==0,'world not settled')
 w.advance(400);check(w.phase().phase=='ready' and w.phase().progress==1 and w.count('hide')==1,'ready and automatic hide')
 check(w.shutdown()==0,'fade delay respected');w.eventClose();w.exported.Shutdown();w.advance(700);check(w.shutdown()==1 and #w.closed==1 and w.count('hide')==1,'idempotent close')
end
do local w=world({manual=true});w.advance(0);w.info();w.states.a='started';w.states.b='started';w.advance(3000)
 check(w.phase().phase=='waiting' and w.count('hide')==0,'manual keeps ready page')
 w.exported.Shutdown();w.advance(700);check(w.shutdown()==1 and #w.closed==1,'manual shutdown')
end
do local w=world({manual=true});w.advance(0);w.setPed(0);w.advance(10000);check(w.count('hide')==1 and w.shutdown()==0,'maximum timeout hides')
 w.advance(700);check(w.shutdown()==1 and w.closed[1]=='it was up for Config.MaxSeconds','timeout actually closes')
end
do local w=world();w.advance(0);w.closeCore();w.advance(20000);check(w.count('hide')==0 and w.shutdown()==0 and #w.closed==0,'already closed by core no second close')end
-- A missing server hello answer does not hold the UI indefinitely.
do local w=world();w.advance(0);w.advance(11000);check(w.shutdown()==1,'no server info bounded by timeout')end
assert(checks==17);print(('loadscreen_lifecycle: %d checks ok'):format(checks))
