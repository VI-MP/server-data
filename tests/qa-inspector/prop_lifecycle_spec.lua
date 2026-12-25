-- Actual appearance adapter sequencing against local native doubles.
dofile('resources/vimp-qa-inspector/appearance.lua')
local A=QAAppearance
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local function setup(opts)
 opts=opts or {}
 local thread,reports=nil,{};local t=0;local live=true
 local pool={};local id=10;local model=0x1234567812345678;local resident=false
 local calls={create=0,delete=0,nativeDrop=0,request=0,release=0,freeze=0,alpha=0}
 local p={x=10,y=20,z=30}
 function GetGameTimer()return t end
 function CreateThread(fn)thread=coroutine.create(fn)end
 function Wait(ms)
  t=t+math.max(ms,1)
  for _,v in pairs(pool)do if v.dynamic and not v.frozen then
   if not opts.noGravity then
    if v.z>30.2 then v.z=math.max(30.2,v.z-.18);v.speed=1.2 else v.speed=0 end
   end
  end end
  coroutine.yield()
 end
 function GetCurrentServerEndpoint()return opts.remote and '192.0.2.1:7790' or '127.0.0.1:7790' end
 function PlayerPedId()return 1 end
 function IsPedInAnyVehicle()return false end
 function GetEntityCoords(h)
  if h==1 then return p end
  if h==2 then return {x=14,y=20,z=30}end
  return pool[h] and {x=pool[h].x,y=pool[h].y,z=pool[h].z}
 end
 function GetGroundZFor_3dCoord()return true,30 end
 function GetGamePool(kind)
  if kind=='CPed' then return opts.occupied and {1,2} or {1} end
  if kind=='CObject' then local r={};for h in pairs(pool)do r[#r+1]=h end;return r end
  return {}
 end
 function DoesEntityExist(h)return h==1 or (opts.occupied and h==2) or pool[h]~=nil end
 function GetEntityModel(h)return pool[h] and model end
 function GetModelKey(name)assert(name=='prop_bench_01a');return model end
 function IsModelValid(k)return k==model end
 function IsModelAPed()return false end
 function IsModelAnObject(k)return k==model end
 function IsEntityAnObject(h)return pool[h]~=nil end
 function NetworkGetEntityIsNetworked(h)assert(pool[h]);return false end
 function NetworkGetNetworkIdFromEntity(h)assert(pool[h]);return 0 end
 function HasModelLoaded(k)return resident end
 function RequestModel(k)assert(k==model);resident=true;calls.request=calls.request+1 end
 function SetModelAsNoLongerNeeded(k)assert(k==model);calls.release=calls.release+1 end
 function FreezeEntityPosition(h,v)assert(pool[h]);pool[h].frozen=v;calls.freeze=calls.freeze+1;if not v then calls.nativeDrop=calls.nativeDrop+1 end end
 function SetEntityCollision(h,v,a,b)assert(pool[h] and v==false and a==false and b==false);pool[h].disabled=true end
 function GetEntityCollisionDisabled(h)return pool[h].disabled end
 function HasCollisionLoadedAroundEntity(h)return pool[h] and not opts.missingColl end
 function IsEntityVisible(h)return pool[h]~=nil end
 function IsEntityOnScreen(h)return pool[h]~=nil end
 function GetEntityAlpha(h)return pool[h] and (pool[h].alpha or 255) end
 function SetEntityAlpha(h,value,skin)
  assert(pool[h] and pool[h].disabled and skin==false and (value==102 or value==204));calls.alpha=calls.alpha+1
  if not opts.noAlpha and not (opts.noRecreatedAlpha and calls.create>1) then pool[h].alpha=value end
 end
 function GetEntitySpeed(h)return pool[h].speed end
 function vector3(x,y,z)return {x=x,y=y,z=z}end
 function SetEntityCoordsNoOffset(h,v,a,b,c,d)
  assert(pool[h] and pool[h].frozen and a==false and b==false and c==false and d==-1.0)
  pool[h].x=v.x;pool[h].y=v.y;pool[h].z=v.z
 end
 Citizen={PointerValueVector=function()return {} end}
 function GetModelDimensions(k)
  assert(k==model)
  return {x=-.2,y=-.2,z=-.2},{x=.2,y=.2,z=opts.large and 2 or .2}
 end
 local function create(name,x,y,z,n,mission,dynamic)
  assert(name=='prop_bench_01a' and n==false and mission==false)
  id=opts.recycle and 11 or id+1;pool[id]={x=x,y=y,z=z,dynamic=dynamic,disabled=false,speed=0,frozen=not dynamic};calls.create=calls.create+1;return id
 end
 function CreateObject(...)return create(...)end
 function CreateObjectNoOffset(...)return create(...)end
 function DeleteObject(h)assert(pool[h]);pool[h]=nil;calls.delete=calls.delete+1 end
 local ctx={mode=opts.mode or 'local-visual',current=function()return live end,allowAmbientPropDiscovery=false,
 report=function(stage,status,msg,metrics)reports[#reports+1]={stage=stage,status=status,msg=msg,metrics=metrics}end}
 local function step()
  if coroutine.status(thread)~='dead' then local ok,err=coroutine.resume(thread);assert(ok,err)end
 end
 local function finish()for _=1,200 do step();if coroutine.status(thread)=='dead' then return end end;error('fixture timeout')end
 return {ctx=ctx,step=step,finish=finish,calls=calls,pool=pool,report=function()return reports[#reports]end,reports=reports,cancel=function()live=false;A.cancel()end}
end
local placement,dynamic='QA.CLIENT.MAP.PLACEMENT','QA.CLIENT.COLLISION.DYNAMIC'
do local w=setup({})
 check(A.run(placement,w.ctx),'placement automatic route')
 w.finish()
 check(w.report().status=='INCONCLUSIVE' and w.report().stage=='LOCAL_DONE','placement readback not full map verification')
 check(w.calls.create==3 and w.calls.delete==3 and w.calls.request==1 and w.calls.release==1 and next(w.pool)==nil,'all three native generations and ownership cleanup')
 for i=1,#w.reports-1 do check(w.reports[i].status~='INCONCLUSIVE','no early terminal report')end
end
do local w=setup({})
 check(A.run(dynamic,w.ctx),'dynamic route')
 w.step();check(w.report().status=='RUNNING','real drop running before terminal')
 w.finish();check(w.report().status=='INCONCLUSIVE' and w.calls.nativeDrop==1 and w.calls.create==1 and w.calls.delete==1 and next(w.pool)==nil,'dynamic motion and settling, cleanup')
end
do local w=setup({noGravity=true})
 check(A.run(dynamic,w.ctx),'no movement variant')
 w.finish();check(w.report().status=='FAIL' and w.calls.delete==1 and next(w.pool)==nil,'no motion fails actual readback')
end
do local w=setup({missingColl=true})
 check(A.run(dynamic,w.ctx),'collision unavailable variant')
 w.finish();check(w.report().status=='BLOCKED' and w.calls.nativeDrop==0 and w.calls.delete==1,'no release without collision loaded')
end
do local w=setup({occupied=true})
 check(A.run(dynamic,w.ctx),'occupied scene')
 w.finish();check(w.report().status=='BLOCKED' and w.calls.create==0,'no dynamic prop in occupied area')
end
do local w=setup({large=true})
 check(A.run(dynamic,w.ctx),'oversize fixture')
 w.finish();check(w.report().status=='BLOCKED' and w.calls.create==0,'oversize prop blocked before creation')
end
do local w=setup({})
 check(A.run(dynamic,w.ctx),'drop cancellation start')
 w.step();w.cancel();w.finish()
 check(w.calls.delete==1 and w.calls.release==1 and next(w.pool)==nil and w.report().status=='RUNNING','drop cancellation cleans owned handle without stale terminal result')
end
do local w=setup({remote=true})
 check(A.run(dynamic,w.ctx),'remote opt-in rejection')
 w.finish();check(w.report().status=='BLOCKED' and w.calls.create==0,'non-loopback no mutation')
end
print(('local placement + dynamic prop lifecycle: %d checks PASS'):format(count))

do
 local recreate='QA.EXT.TRAINER.STREAM.RECREATE';local before=count
 for _,o in ipairs({{}, {recycle=true}})do
  local w=setup(o);check(A.run(recreate,w.ctx),'stream-generation route')
  w.finish();check(w.report().status=='INCONCLUSIVE' and w.report().stage=='LOCAL_DONE','local readback only')
  check(w.calls.create==3 and w.calls.delete==3 and w.calls.alpha==4 and next(w.pool)==nil,'all generations removed; stale callbacks issued no writes')
  local m={};for _,v in ipairs(w.report().metrics)do m[v.label]=v.value end
  check(m['Unchanged alpha A/B']==102 and m['Current alpha B/C']==204 and m['Stale callbacks refused']==5,'same/current metadata and negative generation observations')
 end
 for _,o in ipairs({{remote=true},{large=true},{noAlpha=true},{noRecreatedAlpha=true}})do
  local w=setup(o);check(A.run(recreate,w.ctx),'generation negative started')
  w.finish();check(w.report().status=='BLOCKED' and next(w.pool)==nil,'generation failure cleanup')
  if o.remote or o.large then check(w.calls.create==0 and w.calls.alpha==0,'preflight fails before writes') end
 end
 print(('local metadata generations: %d PASS (native boundary mocked)'):format(count-before))
end
