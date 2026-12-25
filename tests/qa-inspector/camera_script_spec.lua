-- Native mocks exercise the actual runtime camera adapter. They do not certify pixels.
dofile('resources/vimp-qa-inspector/runtime_state.lua')
local A=QARuntimeState
local count=0
local function check(p,m)assert(p,m);count=count+1 end
local function world(opts)
 opts=opts or {}
 local cam,render,other=nil,false,opts.other==true
 local activated=false
 local fov,coord=nil,nil
 local report,thread=nil,nil
 local calls={create=0,destroy=0,globalOn=0,globalOff=0,pose=0,wait=0}
 local live=true
 local e={}
 function e.PlayerPedId()return 1 end
 function e.DoesEntityExist(h)return h==1 end
 function e.IsEntityAPed(h)return h==1 end
 function e.IsPedAPlayer(h)return h==1 end
 function e.GetEntityCoords(h)assert(h==1);return {x=10,y=20,z=30} end
 function e.vector3(x,y,z)return {x=x,y=y,z=z}end
 function e.GetHashKey(s)assert(s=='DEFAULT_SCRIPTED_CAMERA');return 123 end
 function e.CreateCamera(hash,active)
  assert(hash==123 and active==false and cam==nil and not other)
  cam=100;calls.create=calls.create+1;return cam
 end
 function e.DoesCamExist(h)return cam==h end
 function e.SetCamCoord(h,p,last)assert(h==cam and last==false);coord=p;calls.pose=calls.pose+1 end
 function e.PointCamAtCoord(h,p)assert(cam==h and p.x==10 and p.y==20)end
 function e.SetCamFov(h,f)assert(cam==h);fov=f end
 function e.GetCamCoord(h)assert(cam==h);return coord end
 function e.GetCamFov(h)assert(cam==h);return opts.badFov and 20 or fov end
 function e.SetCamActive(h,v)assert(cam==h);activated=v end
 function e.IsCamActive(h)return cam==h and activated end
 function e.IsCamRendering(h)return cam==h and render and not other end
 function e.IsGameplayCamRendering()return not render and not other end
 function e.RenderScriptCams(v,a,b,c,d,last)
  assert(a==false and b==0 and c==true and d==false and last==0)
  assert(not other,'must never disable/override an unrelated camera')
  if v then calls.globalOn=calls.globalOn+1 else calls.globalOff=calls.globalOff+1 end
  render=v
 end
 function e.DestroyCam(h,v)assert(h==cam and v==false);calls.destroy=calls.destroy+1;cam=nil end
 function e.Wait(ms)
  assert(ms==50);calls.wait=calls.wait+1
  if opts.takeoverOnWait and render then other=true end
  coroutine.yield()
 end
 function e.CreateThread(fn)thread=coroutine.create(fn)end
 if opts.missing then e[opts.missing]=nil end
 local c={env=e,mode=opts.mode or 'local-visual',authorized=true,token=1,
  current=function()return live end,
  report=function(phase,status,message,metrics)
   assert(not report,'one terminal report only')
   report={phase=phase,status=status,message=message,metrics=metrics}
  end}
 local function tick()
  if thread and coroutine.status(thread)~='dead' then local ok,why=coroutine.resume(thread);assert(ok,why) end
 end
 local function finish()
  for _=1,150 do tick();if not thread or coroutine.status(thread)=='dead' then return end end
  error('probe did not terminate')
 end
 return {e=e,c=c,tick=tick,finish=finish,calls=calls,get=function()return report end,
  other=function()return other end,cam=function()return cam end,live=function(v)live=v end}
end
local id='QA.CLIENT.CAMERA.SCRIPT'
check(A.supports(id),'case explicitly wired')
do local w=world()
 check(A.run(id,w.c),'automatic start')
 w.finish();local r=w.get()
 check(r and r.phase=='READBACK' and r.status=='INCONCLUSIVE','actual local readback, not visual certification')
 check(w.calls.create==1 and w.calls.pose==2 and w.calls.globalOn==1 and w.calls.globalOff==1 and w.calls.destroy==1,'two actual native pose writes and cleanup')
 check(w.cam()==nil and w.e.IsGameplayCamRendering(),'gameplay restored')
 local m={};for _,v in ipairs(r.metrics) do m[v.label]=v.value end
 check(m.initialPoseVerified=='true' and m.secondPoseVerified=='true' and m.renderSamples==5 and m.cleanupVerified=='true','observations exported')
end
do local w=world({badFov=true})
 check(A.run(id,w.c),'bad readback test accepted')
 w.finish();check(w.get().status=='FAIL','known bad local FOV is a test failure')
 check(w.calls.globalOn==0 and w.calls.destroy==1 and w.cam()==nil,'mismatch never activated, cleanup done')
end
do local w=world({missing='GetCamFov'})
 check(A.run(id,w.c),'dispatch missing capability')
 w.finish();check(w.get().status=='BLOCKED' and w.calls.create==0,'missing API blocks before allocation')
end
do local w=world({other=true})
 check(A.run(id,w.c),'dispatch other camera test')
 w.finish();check(w.get().status=='BLOCKED' and w.calls.create==0 and w.calls.globalOff==0,'foreign camera untouched')
end
do local w=world()
 check(A.run(id,w.c),'cancellation test starts')
 w.tick();check(w.cam() and not w.get(),'no early report while stimulus in progress')
 w.live(false);A.cancel();w.finish()
 check(w.calls.destroy==1 and w.calls.globalOff==1 and w.cam()==nil and w.get()==nil,'cancellation releases own rendered camera, no stale report')
end
do local w=world({takeoverOnWait=true})
 check(A.run(id,w.c),'takeover test starts')
 w.finish();check(w.get().status=='BLOCKED' and w.other() and w.calls.globalOff==0 and w.calls.destroy==1,'foreign renderer takeover preserved, own handle removed')
end
do local w=world({mode='public-observer'})
 check(not A.run(id,w.c) and w.calls.create==0,'public observer cannot run private camera stimulus')
end
print(('camera script local adapter: %d checks PASS'):format(count))
