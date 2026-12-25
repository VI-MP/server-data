-- Exercise real adapter control flow against typed native doubles. No pixels certified.
dofile('resources/vimp-qa-inspector/runtime_state.lua')
local A=QARuntimeState;local id='QA.CLIENT.CAMERA.INTERP';local checks=0
local function check(v,m)assert(v,m);checks=checks+1 end
local function world(opts)
 opts=opts or {};local cams,seq={},100;local render,other,active=false,opts.other==true,nil
 local now,thread,report,live=0,nil,nil,true;local created,deleted,off=0,0,0
 local e={}
 function e.PlayerPedId()return 1 end
 function e.DoesEntityExist(h)return h==1 end
 e.IsEntityAPed=e.DoesEntityExist;e.IsPedAPlayer=e.DoesEntityExist
 function e.GetEntityCoords(h)assert(h==1);return {x=0,y=0,z=20}end
 function e.vector3(x,y,z)return {x=x,y=y,z=z}end
 function e.GetHashKey(v)assert(v=='DEFAULT_SCRIPTED_CAMERA');return 123 end
 function e.CreateCamera(k,a)assert(k==123 and not a and not other);seq=seq+1;cams[seq]={};created=created+1;return seq end
 function e.DoesCamExist(h)return cams[h]~=nil end
 function e.SetCamCoord(h,p,b)assert(b==false);cams[h].p=p end
 function e.PointCamAtCoord(h,p)assert(cams[h] and p.x==0)end
 function e.SetCamFov(h,v)cams[h].f=v end
 function e.GetCamCoord(h)return cams[h].p end
 function e.GetCamFov(h)return cams[h].f end
 function e.SetCamActive(h,v)assert(cams[h]);if v then active=h elseif active==h then active=nil end end
 function e.IsCamActive(h)return h==active end
 function e.IsCamRendering(h)return not other and render and active==h end
 function e.IsGameplayCamRendering()return not other and not render end
 function e.RenderScriptCams(v,...)assert(not other,'foreign render changed');render=v;if not v then off=off+1 end end
 function e.GetFinalRenderedCamCoord()assert(active and not other);if opts.broken and now>0 then return {x=0,y=0,z=0}end;return cams[active].p end
 function e.DestroyCam(h,v)assert(v==false and cams[h]);cams[h]=nil;deleted=deleted+1 end
 function e.GetGameTimer()return now end
 function e.Wait(ms)assert(ms==50);now=now+ms;if opts.takeover and now>=150 then other=true end;coroutine.yield()end
 function e.CreateThread(f)thread=coroutine.create(f)end
 if opts.missing then e[opts.missing]=nil end
 local c={env=e,mode=opts.mode or 'local-visual',authorized=true,token=1,current=function()return live end,
 report=function(phase,status,msg,metrics)assert(not report);report={phase=phase,status=status,msg=msg,metrics=metrics}end}
 local function tick()if thread and coroutine.status(thread)~='dead' then local ok,why=coroutine.resume(thread);assert(ok,why)end end
 local function finish()for _=1,100 do tick();if coroutine.status(thread)=='dead' then return end end;error('timeout')end
 return {c=c,tick=tick,finish=finish,report=function()return report end,counts=function()return created,deleted,off end,foreign=function()return other end,stop=function()live=false end}
end
local function counts(w,a,b,c)local x,y,z=w.counts();return x==a and y==b and z==c end
check(A.supports(id),'route')
do local w=world();check(A.run(id,w.c),'starts');w.tick();check(w.report()==nil,'not prematurely terminal');w.finish()
 local r=w.report();check(r.status=='INCONCLUSIVE','local state not remote evidence');check(counts(w,2,2,1),'own two handles deleted')
 local m={};for _,v in ipairs(r.metrics) do m[v.label]=v.value end
 check(m.interpolatedRenderedSamples>=5 and m.intermediateRenderedSamples>=3 and m.secondCameraEndpoint=='true' and m.gameplayRestored=='true','actual distinct trajectory and handoff readbacks exported')
end
do local w=world({broken=true});check(A.run(id,w.c),'bad rendered coord starts');w.finish();check(w.report().status=='BLOCKED' and counts(w,2,2,1),'reject state-only fake success')end
do local w=world({other=true});check(A.run(id,w.c),'foreign starts');w.finish();check(w.report().status=='BLOCKED' and counts(w,0,0,0),'foreign unaffected')end
do local w=world({takeover=true});check(A.run(id,w.c),'takeover starts');w.finish();check(w.report().status=='BLOCKED' and counts(w,2,2,0) and w.foreign(),'foreign takeover preserved')end
do local w=world();check(A.run(id,w.c),'cancel starts');w.tick();w.stop();A.cancel();w.finish();check(not w.report() and counts(w,2,2,1),'cancel cleans only own')end
do local w=world({missing='GetFinalRenderedCamCoord'});check(A.run(id,w.c),'missing capability');w.finish();check(w.report().status=='BLOCKED' and counts(w,0,0,0),'fail before allocation')end
do local w=world({mode='public-observer'});check(not A.run(id,w.c),'public denied')end
print(('camera interpolation: %d checks PASS'):format(checks))
