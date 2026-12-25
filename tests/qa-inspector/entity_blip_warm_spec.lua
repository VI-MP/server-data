-- Exercise actual appearance adapter routes with exact native API doubles.
dofile('resources/vimp-qa-inspector/appearance.lua')
local A=QAAppearance
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local function setup(opts)
 opts=opts or {};local live=true;local thread,reports=nil,{};local t=0
 local peds,blips={},{};local pedSeq,blipSeq=10,100
 local key=0x09F52475B7518AE5;local resident=opts.resident==true
 local calls={create=0,delete=0,addBlip=0,clear=0,request=0,release=0,move=0,cacheReads=0}
 function GetGameTimer()return t end
 function CreateThread(fn)thread=coroutine.create(fn)end
 function Wait(ms)t=t+math.max(ms,1);coroutine.yield()end
 function GetCurrentServerEndpoint()return '127.0.0.1:7790'end
 function PlayerPedId()return 1 end
 function IsPedInAnyVehicle(h,v)return false end
 function GetEntityCoords(h,b)
  if h==1 then return {x=10,y=20,z=30}end
  local p=peds[h];return p and {x=p.x,y=p.y,z=p.z}
 end
 function GetGroundZFor_3dCoord()return true,30 end
 function DoesEntityExist(h)return h==1 or peds[h]~=nil end
 function IsEntityAPed(h)return h==1 or peds[h]~=nil end
 function IsPedAPlayer(h)return h==1 end
 function GetEntityModel(h)assert(peds[h]);return key end
 function IsModelValid(k)return k==key end
 function IsModelAPed(k)return k==key end
 function HasModelLoaded(k)calls.cacheReads=calls.cacheReads+1;return resident end
 function RequestModel(k)assert(k==key);calls.request=calls.request+1;resident=not opts.noLoad end
 function SetModelAsNoLongerNeeded(k)assert(k==key);calls.release=calls.release+1 end
 function CreatePed(kind,model,x,y,z,heading,net,host)
  assert(kind==4 and tonumber(model)==key and heading==0 and net==false and host==false)
  pedSeq=pedSeq+1;peds[pedSeq]={x=x,y=y,z=z};calls.create=calls.create+1;return pedSeq
 end
 function DeletePed(h)
  assert(peds[h] and h~=1);calls.delete=calls.delete+1
  for n,b in pairs(blips)do if b.ped==h then
   if opts.foreignReuse then b.owned=false
   elseif not opts.keepBlip then blips[n]=nil end
  end end
  peds[h]=nil
 end
 function SetBlockingOfNonTemporaryEvents(h,v)assert(peds[h] and v)end
 function SetEntityInvincible(h,v)assert(peds[h] and v)end
 function FreezeEntityPosition(h,v)assert(peds[h] and v)end
 function SetEntityCollision(h,a,b,c)assert(peds[h] and a==false and b==false and c==false)end
 function NetworkGetEntityIsNetworked(h)assert(peds[h]);return false end
 function NetworkGetNetworkIdFromEntity(h)assert(peds[h]);return 0 end
 function GetGamePool(k)
  local out={}
  if k=='CPed'then out={1};for h in pairs(peds)do out[#out+1]=h end end
  return out
 end
 function IsEntityVisible()return true end
 function IsEntityOnScreen()return true end
 function GetEntityAlpha()return 255 end
 function vector3(x,y,z)return {x=x,y=y,z=z}end
 function SetEntityCoordsNoOffset(h,v,a,b,c,d)
  assert(peds[h] and a==false and b==false and c==false and d==-1.0)
  calls.move=calls.move+1;peds[h]={x=v.x,y=v.y,z=v.z}
 end
 function BlipAddForEntity(style,ped,modifier,zero,v,flag)
  assert(style==0x811F9939 and peds[ped] and modifier==0xEA2BE367 and zero==0 and v.x==0 and v.y==0 and v.z==0 and flag==true)
  blipSeq=blipSeq+1;local p=peds[ped]
  blips[blipSeq]={ped=ped,owned=true,x=p.x,y=p.y,z=p.z,reads=0}
  calls.addBlip=calls.addBlip+1;return blipSeq
 end
 function IsBlipAttachedToAnyEntity(h)return blips[h] and peds[blips[h].ped]~=nil end
 function DoesBlipExist(h)return blips[h]~=nil end
 function GetBlipCoords(h)
  local b=blips[h];assert(b);b.reads=b.reads+1
  if opts.delayFirst and b.reads==1 then return {x=0,y=0,z=0}end
  if not opts.noFollow then local p=peds[b.ped];if p then return {x=p.x,y=p.y,z=p.z+.4}end end
  return {x=b.x,y=b.y,z=b.z}
 end
 function SetBlipCustomName(h,text)assert(text=='QA entity blip');return blips[h] and blips[h].owned==true end
 function ClearBlip(h)assert(blips[h] and blips[h].owned,'must not clear recycled foreign handle');calls.clear=calls.clear+1;blips[h]=nil;return true end
 local c={mode='local-visual',current=function()return live end,report=function(stage,status,msg,metrics)reports[#reports+1]={stage=stage,status=status,msg=msg,metrics=metrics}end}
 local function step()if coroutine.status(thread)~='dead'then local ok,err=coroutine.resume(thread);assert(ok,err)end end
 local function finish()for _=1,180 do step();if coroutine.status(thread)=='dead'then return end end;error('fixture timeout')end
 local function final()return reports[#reports]end
 local function metric(k)for _,v in ipairs(final().metrics)do if v.label==k then return v.value end end end
 return {ctx=c,calls=calls,peds=peds,blips=blips,step=step,finish=finish,report=final,metric=metric,
 cancel=function()live=false;A.cancel()end}
end
local blip,warm='QA.CLIENT.BLIP.ENTITY','QA.MODEL.WARM'
do local w=setup()
 check(A.run(blip,w.ctx),'entity blip selected');w.finish()
 check(w.report().status=='INCONCLUSIVE' and w.calls.addBlip==2 and w.calls.move==1 and w.calls.clear==1 and w.calls.delete==2,'actual entity blip follows ped and two generations removed')
 check(next(w.peds)==nil and next(w.blips)==nil and w.metric('Blip after ped delete')=='automatically absent','auto-removal separately recorded')
end
do local w=setup({keepBlip=true})
 check(A.run(blip,w.ctx),'engine retains old blip variant');w.finish()
 check(w.report().status=='INCONCLUSIVE' and w.calls.clear==2 and next(w.blips)==nil,'explicit owned removal verified')
end
do local w=setup({noFollow=true})
 check(A.run(blip,w.ctx),'stuck blip variant');w.finish()
 check(w.report().status=='BLOCKED' and w.calls.addBlip==1 and w.calls.clear==1 and next(w.peds)==nil,'no fake follow; own cleanup')
end
do local w=setup({foreignReuse=true})
 check(A.run(blip,w.ctx),'foreign recycled marker scenario');w.finish()
 check(w.report().status=='BLOCKED' and w.calls.clear==0 and next(w.blips) and next(w.peds)==nil,'foreign marker never cleared')
end
do local w=setup({delayFirst=true})
 check(A.run(blip,w.ctx),'cancel while attachment waits');w.step();w.cancel();w.finish()
 check(w.calls.clear==1 and next(w.peds)==nil and next(w.blips)==nil and w.calls.addBlip==1,'cancel removes own blip and ped without recreation')
end
do local w=setup({resident=true})
 check(A.run(warm,w.ctx),'initially warm case');w.step();check(w.report().status=='NOT_RUN','no early terminal warm sample')
 w.finish();check(w.report().status=='INCONCLUSIVE' and w.metric('Warm hits')==8 and w.calls.request==0 and w.calls.release==0,'eight distinct cache hits; no eviction of another resident owner')
end
do local w=setup()
 check(A.run(warm,w.ctx),'case-prefilled warm case');w.finish()
 check(w.report().status=='INCONCLUSIVE' and w.metric('Warm hits')==8 and w.metric('Warm prefill')=='case requested' and w.calls.request==1 and w.calls.release==1,'cold prefill separate own claim')
end
do local w=setup()
 check(A.run(warm,w.ctx),'cancel warm claim');w.step();w.cancel();w.finish()
 check(w.calls.request==1 and w.calls.release==1 and w.report().status=='NOT_RUN','cancel releases own model, no fake result')
end
print(('entity blip and warm-cache lifecycle: %d checks PASS'):format(count))
