dofile('resources/vimp-qa-inspector/runtime_state.lua')
local A=QARuntimeState
local count=0
local function check(v,m)assert(v,m);count=count+1 end
local function setup(opts)
 opts=opts or {};local point=opts.prior and {x=4,y=6,z=0} or nil
 local thread,result=nil,nil;local live=true;local calls={create=0,clear=0}
 local e={}
 function e.PlayerPedId()return 1 end
 function e.DoesEntityExist(h)return h==1 end
 function e.IsEntityAPed(h)return h==1 end
 function e.IsPedAPlayer(h)return h==1 end
 function e.GetEntityCoords(h)return {x=10,y=20,z=30}end
 function e.GetGroundZFor_3dCoord(x,y,z)assert(x==18 and y==25 and z==32);return true,30 end
 function e.IsWaypointActive()return point~=nil end
 function e.GetWaypointCoords()return point end
 function e.N_0x43d5f41aed047ff0(x,y,z,last)
  assert(x==18 and y==25 and z==30 and last==0 and point==nil)
  calls.create=calls.create+1;if not opts.noCreate then point={x=x,y=y,z=z} end
 end
 function e.SetWaypointOff()
  assert(point and point.x==18 and point.y==25,'never clear unrelated waypoint')
  calls.clear=calls.clear+1;point=nil
 end
 function e.Wait(ms)if opts.replace then point={x=99,y=88,z=0}end;coroutine.yield()end
 function e.CreateThread(fn)thread=coroutine.create(fn)end
 local c={env=e,mode='local-visual',authorized=true,token=1,current=function()return live end,
 report=function(phase,status,message,metrics)assert(not result);result={status=status,metrics=metrics}end}
 local function step()if coroutine.status(thread)~='dead' then local ok,err=coroutine.resume(thread);assert(ok,err)end end
 local function finish()for _=1,70 do step();if coroutine.status(thread)=='dead' then return end end;error('waypoint timeout')end
 return {c=c,calls=calls,step=step,finish=finish,get=function()return result end,point=function()return point end,cancel=function()live=false;A.cancel()end}
end
local id='QA.CLIENT.WAYPOINT'
do local w=setup()
 check(A.run(id,w.c),'route selected');w.step();check(w.get()==nil and w.point(),'no early result');w.finish()
 check(w.get().status=='INCONCLUSIVE' and w.calls.create==1 and w.calls.clear==1 and not w.point(),'verified create/read/remove and baseline')
end
do local w=setup({prior=true})
 check(A.run(id,w.c),'existing point scenario');w.finish()
 check(w.get().status=='BLOCKED' and w.calls.create==0 and w.calls.clear==0 and w.point().x==4,'existing waypoint untouched')
end
do local w=setup({replace=true})
 check(A.run(id,w.c),'replacement scenario');w.finish()
 check(w.get().status=='BLOCKED' and w.calls.clear==0 and w.point().x==99,'later unrelated waypoint untouched')
end
do local w=setup({noCreate=true})
 check(A.run(id,w.c),'failed creation scenario');w.finish()
 check(w.get().status=='FAIL' and w.calls.clear==0 and not w.point(),'missing create readback is failure')
end
do local w=setup()
 check(A.run(id,w.c),'cancel scenario');w.step();w.cancel();w.finish()
 check(w.calls.clear==1 and not w.point() and not w.get(),'cancel clears only own waypoint, no late report')
end
print(('waypoint safety/lifecycle: %d checks PASS'):format(count))
