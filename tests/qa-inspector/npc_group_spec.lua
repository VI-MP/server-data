-- Scope/identity/task regression mocks only; no game or visual/network verdict.
local t,entities,nextId,active,thread,reports,opts,trace
local P=0x09F52475B7518AE5
local function v(x,y,z)return {x=x,y=y,z=z}end
vector3=v
local function pos(q)return v(q.x,q.y,q.z)end
local function init(o)t=0;entities={[1]={player=true,pos=v(0,0,1),kind='ped',net=true,heading=0}};nextId=20;active=true;thread=nil;reports={};opts=o or {};trace={made=0,deleted=0,turns=0,walks=0} end
local function own(h)local e=entities[h];assert(e and not e.player and h~=77 and not e.net,'foreign entity mutation');return e end
function GetGameTimer()return t end
function CreateThread(fn)thread=coroutine.create(fn)end
function Wait(ms)coroutine.yield(ms)end
function GetCurrentServerEndpoint()return opts.remote and 'bad.example:7788' or '127.0.0.1:7788' end
function PlayerPedId()return 1 end
function IsPedInAnyVehicle(h)return false end
function GetGroundZFor_3dCoord(x,y,z)return not opts.noGround,1 end
function GetGamePool(kind)local out={};for h,e in pairs(entities)do if (kind=='CPed' and e.kind=='ped') or (kind=='CVehicle' and e.kind=='car') then out[#out+1]=h end end;return out end
function DoesEntityExist(h)return entities[h]~=nil end
function GetEntityCoords(h)return entities[h] and pos(entities[h].pos)end
function NetworkGetEntityIsNetworked(h)return entities[h] and entities[h].net==true or false end
function NetworkGetNetworkIdFromEntity(h)return NetworkGetEntityIsNetworked(h) and 99 or 0 end
function IsEntityAPed(h)return entities[h] and entities[h].kind=='ped' or false end
function IsPedAPlayer(h)return entities[h] and entities[h].player==true or false end
function GetEntityModel(h)return entities[h] and P or 0 end
function IsModelValid(k)return k==P end
function IsModelAPed(k)return k==P end
function HasModelLoaded(k)return k==P end
function RequestModel(k)error('model already loaded')end
function SetModelAsNoLongerNeeded(k)end
function CreatePed(type,model,x,y,z,heading,net,mission)
 assert(type==4 and net==false and mission==false);nextId=nextId+1;local h=nextId;entities[h]={kind='ped',pos=v(x,y,z),heading=heading,vel=v(0,0,0),walk=false};trace.made=trace.made+1;return h
end
function DeletePed(h)own(h);entities[h]=nil;trace.deleted=trace.deleted+1 end
function SetBlockingOfNonTemporaryEvents(h,b)assert(b==true);own(h)end
function SetEntityInvincible(h,b)assert(b==true);own(h)end
function FreezeEntityPosition()error('task NPC must not freeze/warp')end
function SetEntityCollision()error('task NPC uses default collision')end
function ClearPedTasks(h,a,b)assert(a==false and b==false);own(h).walk=false end
function TaskStandStill(h,ms)assert(ms==-1);local e=own(h);e.walk=false;e.vel=v(0,0,0)end
function GetEntitySpeed(h)local e=entities[h];return math.sqrt(e.vel.x^2+e.vel.y^2)end
function IsPedStopped(h)return not entities[h].walk end
function GetEntityHeading(h)return entities[h].heading end
function TaskTurnPedToFaceCoord(h,target,ms)
 assert(ms==1800);local e=own(h);trace.turns=trace.turns+1
 if not opts.noTurn or h~=21 then e.heading=math.atan(-(target.x-e.pos.x),target.y-e.pos.y) end
end
function TaskWalkAway(h,target)
 local e,tgt=own(h),own(target);assert(h~=target);trace.walks=trace.walks+1
 if not opts.noWalk or h~=22 then
  local dx,dy=e.pos.x-tgt.pos.x,e.pos.y-tgt.pos.y;local d=math.sqrt(dx*dx+dy*dy);local sp=opts.tooFast and 3 or .8;e.vel=v(dx/d*sp,dy/d*sp,0);e.walk=true
 end
end
function IsPedWalking(h)return entities[h].walk end
local function step()
 local ok,ms=coroutine.resume(thread);assert(ok,ms);ms=ms or 0;t=t+ms
 for h,e in pairs(entities)do if h~=1 and h~=77 and e.walk then e.pos.x=e.pos.x+e.vel.x*ms/1000;e.pos.y=e.pos.y+e.vel.y*ms/1000 end end
end
local function ctx()return {mode=opts.public and 'public-observer' or 'local-visual',current=function()return active end,report=function(stage,status,msg,m)reports[#reports+1]={stage=stage,status=status,msg=msg,metrics=m}end,track=function(h,kind)assert(kind=='ped' and QAAppearance.isOwned(h,kind));return true end,untrack=function(h)end}end
local function drain()for _=1,100 do if coroutine.status(thread)=='dead' then return end;step() end;error('timed out')end
local count=0;local function check(v,m)assert(v,m);count=count+1 end
local function run(expect)
 check(QAAppearance.run('QA.EXTRA.NPC.GROUP',ctx()),'group route exists');drain();local final=reports[#reports];check(final.status==expect,final.msg)
 if expect=='INCONCLUSIVE'then check(final.stage=='LOCAL_DONE' and trace.turns==2 and trace.walks==2,'actual paired stimuli');check(final.msg:find('No conversation')~=nil,'no network/AI claim')end
 check(trace.made==trace.deleted,'own pair cleanup');for h in pairs(entities)do check(h==1 or h==77,'no orphan')end
 for i=1,#reports-1 do check(reports[i].status=='RUNNING','progress nonterminal')end
end
dofile('resources/vimp-qa-inspector/appearance.lua')
init();run('INCONCLUSIVE')
for _,bad in ipairs({'noTurn','noWalk','tooFast','remote','public','noGround'})do init({[bad]=true});run('BLOCKED');if bad=='remote' or bad=='public' or bad=='noGround' then check(trace.made==0,'preflight no creation')end end
init();entities[77]={kind='car',pos=v(3.3,-1.5,1),net=true};run('BLOCKED');check(trace.made==0,'nearby vehicle blocks before spawn')
init();QAAppearance.run('QA.EXTRA.NPC.GROUP',ctx());step();check(trace.made==2 and coroutine.status(thread)=='suspended','pair is active');active=false;QAAppearance.cancel();drain();check(trace.deleted==2 and reports[#reports].status=='RUNNING','cancel deletes both and no terminal success')
print(('NPC group: %d PASS (native mocks)'):format(count))
