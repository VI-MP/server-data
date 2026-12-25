-- Lua orchestration/guard regression only; no real game or visual assertion.
local t,entities,nextId,calls,thread,reportRows,witness,granted,profile,ep,opts,tracks
local P=0x09F52475B7518AE5;local O=0x123456789abcdef
local function xyz(x,y,z)return {x=x,y=y,z=z}end
vector3=xyz
local function copy(p)return xyz(p.x,p.y,p.z)end
local function set(p,x,y,z)p.x=x;p.y=y;p.z=z end
local function init(extra)
 t=0;entities={[1]={kind='ped',key=P,pos=xyz(0,0,1),player=true,network=true,collision=true}};nextId=20;calls={};thread=nil;reportRows={};witness={};granted=true;profile='local-visual';ep='127.0.0.1:7788';opts=extra or {};tracks={}
end
local function own(h)assert(entities[h] and h~=1 and h~=77 and not entities[h].network,'foreign mutation');return entities[h]end
local function log(n,h,...) if h then own(h) end;calls[#calls+1]={n,h,...}end
function GetGameTimer()return t end
function CreateThread(fn)thread=coroutine.create(fn)end
function Wait(ms)coroutine.yield(ms)end
function PlayerPedId()return 1 end
function IsPedInAnyVehicle(h)return false end
function GetCurrentServerEndpoint()return ep end
function GetGamePool(class)local out={};for h,e in pairs(entities)do if (class=='CPed' and e.kind=='ped') or (class=='CObject' and e.kind=='prop') or (class=='CVehicle' and e.kind=='car') then out[#out+1]=h end end;return out end
function DoesEntityExist(h)return entities[h]~=nil end
function IsEntityAPed(h)return entities[h] and entities[h].kind=='ped' or false end
function IsPedAPlayer(h)return entities[h] and entities[h].player==true or false end
function IsEntityAnObject(h)return entities[h] and entities[h].kind=='prop' or false end
function NetworkGetEntityIsNetworked(h)return entities[h] and entities[h].network==true or false end
function NetworkGetNetworkIdFromEntity(h)return entities[h] and entities[h].network and 99 or 0 end
function GetEntityModel(h)return entities[h] and entities[h].key or 0 end
function GetEntityCoords(h)return entities[h] and copy(entities[h].pos) end
function GetGroundZFor_3dCoord(x,y,z)return not opts.noGround,1 end
function GetEntityRotation(h,order)assert(order==2);return xyz(0,0,0)end
function GetModelKey(name)assert(name=='prop_barrier_windsock_01a');return O end
function IsModelValid(k)return (k==O and not opts.missingModel) or k==P end
function IsModelAPed(k)return k==P end
function IsModelAnObject(k)return k==O end
function GetModelDimensions(k,a,b)assert(k==O);return xyz(0,0,0),xyz(opts.oversize and 4 or .5,.5,.5)end
Citizen={PointerValueVector=function()return {}end}
function HasModelLoaded(k)return k==P or k==O end
function RequestModel(k)error('unnecessary request')end
function SetModelAsNoLongerNeeded(k)end
local function create(kind,key,x,y,z,dyn)
 if opts.duplicatePed and kind=='ped' and nextId==21 then return 21 end
 nextId=nextId+1;local h=nextId;entities[h]={kind=kind,key=key,pos=xyz(x,y,z),collision=true,network=false,dynamic=dyn,freeze=false,vel=xyz(0,0,0)}
 calls[#calls+1]={'create',h,kind,dyn};witness.created=(witness.created or 0)+1;return h
end
function CreateObject(model,x,y,z,net,mission,dyn)assert(net==false and mission==false and type(dyn)=='boolean');return create('prop',O,x,y,z,dyn)end
function CreatePed(typ,model,x,y,z,h,net,mission)assert(typ==4 and net==false and mission==false);return create('ped',P,x,y,z,false)end
function SetBlockingOfNonTemporaryEvents(h,v)log('block',h,v)end
function SetEntityInvincible(h,v)log('invincible',h,v)end
function FreezeEntityPosition(h,v)log('freeze',h,v);own(h).freeze=v end
function SetEntityCollision(h,v,a,b)assert(v==false and a==false and b==false);log('collision',h,v);own(h).collision=v end
function GetEntityCollisionDisabled(h)return entities[h].collision==false end
function IsEntityAttached(h)return entities[h].to~=nil end
function GetEntityAttachedTo(h)return entities[h].to or 0 end
function IsEntityAttachedToEntity(h,k)
 return entities[h].to==k or (opts.doubleRelationship==true and entities[h].to==22 and k==21)
end
function AttachEntityToEntity(h,k,bone,offset,rot,a,b,c,d,order)
 assert(own(h).kind=='prop' and own(k).kind=='ped' and bone==0 and a==false and b==false and c==false and d==true and order==2)
 log('attach',h,k);witness.attach=(witness.attach or 0)+1
 if not opts.noAttach then
  local ped=own(k);local o=own(h);o.to=k;o.off=copy(offset);o.pos=xyz(ped.pos.x+offset.x,ped.pos.y+offset.y,ped.pos.z+offset.z)
 end
end
function DetachEntity(h,a,b)assert(a==true and b==true and own(h).to~=nil);log('detach',h);witness.detach=(witness.detach or 0)+1;if not opts.noDetach then own(h).to=nil end end
function SetEntityCoordsNoOffset(h,v,a,b,c,d)
 assert(own(h).kind=='ped' and a==false and b==false and c==false and d==-1.0);log('move',h);own(h).pos=copy(v)
 if opts.oldParentInfluences and h==21 and witness.attach==2 then for _,e in pairs(entities)do if e.to==22 then e.pos.x=e.pos.x+1 end end end
 if not opts.noFollow then for _,e in pairs(entities)do if e.to==h then e.pos=xyz(v.x+e.off.x,v.y+e.off.y,v.z+e.off.z)end end end
 if opts.controlMoved then for _,e in pairs(entities)do if e.kind=='prop' and e.to==nil then e.pos.x=e.pos.x+1 end end end
end
function SetEntityVelocity(h,v)assert(own(h).kind=='prop' and own(h).dynamic==true);assert(not own(h).collision);log('velocity',h,v.x);own(h).vel=copy(v)end
function IsEntityStatic(h)return not entities[h].dynamic or entities[h].freeze end
function GetEntitySpeed(h)local e=entities[h];return e.freeze and 0 or math.sqrt(e.vel.x^2+e.vel.y^2+e.vel.z^2)end
local function delete(kind,h)assert(own(h).kind==kind);
 if opts.oldParentRemovalInfluences and h==21 then for _,e in pairs(entities)do if e.to==22 then e.pos.x=e.pos.x+1 end end end;log('delete',h,kind);entities[h]=nil;witness.deleted=(witness.deleted or 0)+1 end
function DeleteObject(h)delete('prop',h)end
function DeletePed(h)delete('ped',h)end
local function advance(ms)
 if not opts.noMotion then for h,e in pairs(entities)do if h~=1 and h~=77 and e.dynamic and not e.freeze then e.pos.x=e.pos.x+e.vel.x*ms/1000 end end end
 t=t+ms
end
local function ctx()
 return {mode=profile,current=function()return granted end,report=function(stage,status,msg,metrics)reportRows[#reportRows+1]={stage=stage,status=status,msg=msg,metrics=metrics}end,
 track=function(h,kind)assert(QAAppearance.isOwned(h,kind));tracks[#tracks+1]=h;return true end,
 untrack=function(h)tracks[#tracks+1]=-h end}
end
local function step()local ok,ms=coroutine.resume(thread);assert(ok,ms);advance(ms or 0)end
local function drain()
 for i=1,200 do if coroutine.status(thread)=='dead' then return end;step() end;error('fixture did not terminate')
end
local count=0
local function check(ok,label)assert(ok,label);count=count+1 end
local function finish(expect)
 drain();local final=reportRows[#reportRows];check(final.status==expect,'expected '..expect..': '..final.msg)
 if expect=='INCONCLUSIVE' then check(final.stage=='LOCAL_DONE','finite terminal');check(final.msg:find('No visual or network')~=nil,'no sync certification')end
 check(witness.created==witness.deleted,'owned cleanup counts');for h in pairs(entities)do check(h==1 or h==77,'no orphan')end
 for i=1,#reportRows-1 do check(reportRows[i].status=='RUNNING','nonterminal progress')end
end
dofile('resources/vimp-qa-inspector/appearance.lua')
local C='QA.EXTRA.PROP.COMPOUND'; local D='QA.EXTRA.PROP.DYNAMIC';local L='QA.EXTRA.PROP.LIFECYCLE'
for _,id in ipairs({C,"QA.CLIENT.MAP.COMPOSITE",D,L}) do init();check(QAAppearance.supports(id) and QAAppearance.run(id,ctx()),id);finish('INCONCLUSIVE') end
check(witness.created==2 and witness.deleted==2,'local two generations')
init();QAAppearance.run(C,ctx());finish('INCONCLUSIVE');check(witness.attach==2 and witness.detach==2,'attach, translate, detach, reattach, detach');check(witness.created==3,'parent, child, independent');check(#tracks==2,'camera released')
init();QAAppearance.run(D,ctx());finish('INCONCLUSIVE');check(witness.created==2,'dynamic and static controls');local dyn,stat=0,0;for _,r in ipairs(calls)do if r[1]=='create' then if r[4] then dyn=dyn+1 else stat=stat+1 end end end;check(dyn==1 and stat==1,'typed dynamic flag exercised')
for _,bad in ipairs({'noAttach','noDetach','noFollow','controlMoved'})do init({[bad]=true});QAAppearance.run(C,ctx());finish('BLOCKED')end
init({noMotion=true});QAAppearance.run(D,ctx());finish('BLOCKED')
for _,bad in ipairs({'noGround','oversize','missingModel'})do init({[bad]=true});QAAppearance.run(C,ctx());finish('BLOCKED');check(not witness.created,'preflight no mutations')end
init();profile='public-observer';QAAppearance.run(C,ctx());finish('BLOCKED');check(not witness.created,'public refused')
init();ep='example.invalid:7791';QAAppearance.run(C,ctx());finish('BLOCKED');check(not witness.created,'remote refused')
init();entities[77]={kind='car',pos=xyz(3,-1.5,1),network=true};QAAppearance.run(C,ctx());finish('BLOCKED');check(not witness.created,'nearby vehicle preflight')
-- Cancel mid-velocity window: controller deletes owned children/props immediately.
init();QAAppearance.run(D,ctx());step();check(witness.created==2 and coroutine.status(thread)=='suspended','motion in progress');granted=false;QAAppearance.cancel();drain();check(witness.created==witness.deleted and #reportRows==2 and reportRows[2].status=='RUNNING','cancel no terminal success/leak')
local R='QA.EXT.ATTACH.REPARENT'
init();check(QAAppearance.supports(R) and QAAppearance.run(R,ctx()),R);finish('INCONCLUSIVE')
check(witness.attach==2 and witness.detach==2 and witness.created==3,'two parents and one unique child')
local expected={'attach:23:21','move:21','detach:23','attach:23:22','move:21','move:22','delete:21','detach:23','delete:23','delete:22'}
local actual={}
for _,r in ipairs(calls) do
 if r[1]=='attach' then actual[#actual+1]=r[1]..':'..r[2]..':'..r[3]
 elseif r[1]=='move' or r[1]=='detach' or r[1]=='delete' then actual[#actual+1]=r[1]..':'..r[2] end
end
check(table.concat(actual,',')==table.concat(expected,','),'exclusive transition, independent motion and old-parent retirement order')
for _,bad in ipairs({'noAttach','noDetach','noFollow','doubleRelationship','oldParentInfluences','oldParentRemovalInfluences','duplicatePed'})do
 init({[bad]=true});QAAppearance.run(R,ctx());finish('BLOCKED')
end
init();profile='public-observer';QAAppearance.run(R,ctx());finish('BLOCKED');check(not witness.created,'reparent public refused')
init();entities[77]={kind='car',pos=xyz(5,2,1),network=true};QAAppearance.run(R,ctx());finish('BLOCKED');check(not witness.created,'reparent destination clearance preflight')
init({noFollow=true});QAAppearance.run(R,ctx());step();check(witness.created==3 and coroutine.status(thread)=='suspended','reparent pending movement')
granted=false;QAAppearance.cancel();drain();check(witness.created==witness.deleted,'reparent cancellation removes all owned objects')
print(('prop mechanics: %d PASS (local API mocks)'):format(count))
