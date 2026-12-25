-- W6 local own-object contact scenario, simulated native boundary only.
local P=0x09F52475B7518AE5;local O=0x123456789abcdef
local t,entities,opts,thread,nextId,reports,active,trace,stepped
local function v(x,y,z)return{x=x,y=y,z=z}end;vector3=v
local function cp(q)return v(q.x,q.y,q.z)end
local function init(o)t=0;entities={[1]={player=true,kind='ped',pos=v(0,0,1),net=true}};opts=o or {};thread=nil;nextId=20;reports={};active=true;trace={created=0,deleted=0,enabled=0,quench=0};stepped=false end
local function own(h)local e=entities[h];assert(e and h~=1 and h~=77 and not e.net,'foreign mutation');return e end
function GetCurrentServerEndpoint()return opts.remote and 'remote.example:7791' or '127.0.0.1:7788'end
function GetGameTimer()return t end
function CreateThread(fn)thread=coroutine.create(fn)end
function Wait(ms)coroutine.yield(ms)end
function PlayerPedId()return 1 end
function IsPedInAnyVehicle(h)return false end
function DoesEntityExist(h)return entities[h]~=nil end
function GetEntityCoords(h)return cp(entities[h].pos)end
function GetGroundZFor_3dCoord(x,y,z)return not opts.noGround,1 end
function GetGamePool(kind)local out={};for h,e in pairs(entities)do if (kind=='CPed' and e.kind=='ped') or (kind=='CObject' and e.kind=='prop') or (kind=='CVehicle' and e.kind=='car') then out[#out+1]=h end end;return out end
function GetModelKey(name)assert(name=='prop_barrier_windsock_01a');return O end
function IsModelValid(k)return k==O and not opts.missingModel end
function IsModelAPed(k)return k==P end
function IsModelAnObject(k)return k==O end
function GetModelDimensions(k)return v(0,0,0),v(opts.oversize and 1 or .5,.5,.5)end
Citizen={PointerValueVector=function()return {}end}
function HasModelLoaded(k)return k==O end
function RequestModel(k)error('unexpected load')end
function SetModelAsNoLongerNeeded()end
function GetEntityModel(h)return O end
function IsEntityAnObject(h)return entities[h].kind=='prop'end
function NetworkGetEntityIsNetworked(h)return entities[h].net==true end
function NetworkGetNetworkIdFromEntity(h)return entities[h].net and 99 or 0 end
function CreateObject(m,x,y,z,a,b,dyn)assert(a==false and b==false and dyn==true);nextId=nextId+1;entities[nextId]={kind='prop',pos=v(x,y,z),vel=v(0,0,0),freeze=false,coll=true};trace.created=trace.created+1;return nextId end
function DeleteObject(h)local e=own(h);assert(e.freeze and not e.coll,'contact fixture not quenched before deletion');entities[h]=nil;trace.deleted=trace.deleted+1 end
function FreezeEntityPosition(h,b)own(h).freeze=b end
function SetEntityCollision(h,on,a,b)
 local e=own(h);assert(b==false and a==on,'typed flags must exactly match enable/disable')
 if on then trace.enabled=trace.enabled+1;e.coll=true else if e.coll then trace.quench=trace.quench+1 end;e.coll=false end
end
function GetEntityCollisionDisabled(h)return not own(h).coll end
function SetEntityVelocity(h,m)local e=own(h);assert(e.coll and not e.freeze and m.x==.8 and m.y==0 and m.z==0);e.vel=cp(m);stepped=true end
function GetEntitySpeed(h)local e=own(h);return e.freeze and 0 or math.abs(e.vel.x)end
function GetEntityRotation(h,i)assert(i==2);return v(0,0,0)end
function IsEntityAttached(h)return false end
function IsEntityTouchingEntity(a,b)
 local ea,eb=own(a),own(b)
 if opts.unreadable then return nil end
 if opts.alwaysTouch then return true end
 return not opts.noTouch and ea.coll and eb.coll and math.abs(ea.pos.x-eb.pos.x)<=.51
end
local function step()
 local ok,ms=coroutine.resume(thread);assert(ok,ms);ms=ms or 0;t=t+ms
 for h,e in pairs(entities)do if h>20 and h~=77 and not e.freeze then e.pos.x=e.pos.x+e.vel.x*ms/1000 end end
 local a,b=entities[21],entities[22]
 if a and b and stepped and a.coll and b.coll and not a.freeze and math.abs(a.pos.x-b.pos.x)<=.51 and not opts.noChange then b.vel.x=.4 end
 if a and b and stepped and opts.preDrift and b.pos.x<5.2 then b.pos.x=b.pos.x+.09 end
end
local function drain()for _=1,200 do if coroutine.status(thread)=='dead' then return end;step()end;error('fixture timeout')end
local function ctx()return {mode=opts.public and 'public-observer' or 'local-visual',allowPropContact=not opts.noGrant,current=function()return active end,report=function(stage,status,msg,metrics)reports[#reports+1]={stage=stage,status=status,msg=msg,metrics=metrics}end}end
local count=0;local function check(v,m)assert(v,m);count=count+1 end
local function run(expect)
 check(QAAppearance.run('W6',ctx()),'contact route');drain();local final=reports[#reports];check(final.status==expect,final.msg)
 if expect=='INCONCLUSIVE' then check(final.stage=='LOCAL_DONE' and trace.enabled==2 and stepped,'actual enabled-contact stimulus');check(final.msg:find('no deliberate map alteration')~=nil,'scope clear')end
 check(trace.created==trace.deleted,'own contact cleanup');for h in pairs(entities)do check(h==1 or h==77,'no orphans')end
 for i=1,#reports-1 do check(reports[i].status=='RUNNING','progress nonterminal')end
end
dofile('resources/vimp-qa-inspector/appearance.lua')
init();run('INCONCLUSIVE')
for _,bad in ipairs({'noTouch','noChange','preDrift','alwaysTouch','unreadable','oversize','noGrant','remote','public','missingModel','noGround'})do
 init({[bad]=true});run('BLOCKED');if bad=='oversize' or bad=='remote' or bad=='public' or bad=='noGrant' or bad=='missingModel' or bad=='noGround' then check(trace.created==0,'preflight no spawn')end
end
init();entities[77]={kind='car',pos=v(4.2,.6,1),net=true};run('BLOCKED');check(trace.created==0,'foreign nearby object no spawn')
init();QAAppearance.run('W6',ctx());for i=1,20 do if stepped then break end;step()end;check(stepped and trace.enabled==2,'cancel during motion');active=false;QAAppearance.cancel();drain();check(trace.deleted==2 and trace.quench>=4 and reports[#reports].status=='RUNNING','cancel quenched and deleted, no success')
print(('Prop contact: %d PASS (native mocks)'):format(count))
