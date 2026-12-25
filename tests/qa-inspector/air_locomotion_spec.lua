-- Finite private motion adapter state machines against transparent native mocks.
-- These are not actual in-game/visual/network results.
local actor,player=11,5
local clock,ownership,peds,calls,mode,flags,speed,groundFn,nearby
local function reset()
    clock=0;ownership=true;peds={[actor]={x=3,y=0,z=0},[player]={x=0,y=0,z=0}};calls={};mode='none'
    flags={air=false,jump=false,fall=false,stopped=true,run=false,rag=false,fallover=false,getup=false,dead=false,climb=false,heading=0}
    speed=0;groundFn=function()return 0 end;nearby=nil
end
local function native(h,name,...)assert(h==actor and ownership,'foreign native mutation');calls[#calls+1]={name,...};mode=name end
function PlayerPedId()return player end
function DoesEntityExist(h)return peds[h]~=nil end
function IsEntityAPed(h)return peds[h]~=nil end
function IsPedAPlayer(h)return h==player end
function NetworkGetEntityIsNetworked(h)return h==player or (h==actor and not ownership) end
function GetEntityCoords(h)return peds[h]end
function GetEntitySpeed(h)assert(h==actor);return speed end
function IsEntityInAir(h)assert(h==actor);return flags.air end
function IsPedJumping(h)assert(h==actor);return flags.jump end
function IsPedFalling(h)assert(h==actor);return flags.fall end
function IsPedStopped(h)assert(h==actor);return flags.stopped end
function IsPedRunning(h)assert(h==actor);return flags.run end
function IsPedRagdoll(h)assert(h==actor);return flags.rag end
function IsPedFallingOver(h)assert(h==actor);return flags.fallover end
function IsPedGettingUp(h)assert(h==actor);return flags.getup end
function IsEntityDead(h)assert(h==actor);return flags.dead end
function GetEntityHealth(h)assert(h==actor);return 170 end
function IsPedClimbing(h)assert(h==actor);return flags.climb end
function GetEntityHeading(h)assert(h==actor);return flags.heading end
function GetGroundZFor_3dCoord(x,y,z)local h=groundFn(x,y,z);return h~=nil,h end
function GetGamePool(k)
    if k=='CVehicle' then return {} end
    assert(k=='CPed');return nearby and {actor,player,nearby} or {actor,player}
end
function vector3(x,y,z)return {x=x,y=y,z=z}end
function ClearPedTasks(h,a,b)assert(a==false and b==false);native(h,'clear')end
function TaskStandStill(h,ms)assert(ms==-1);native(h,'stand')end
function TaskJump(h,moving)assert(type(moving)=='boolean');native(h,moving and 'run-jump' or 'standing-jump')end
function SetEntityCoordsNoOffset(h,v,a,b,c,d)
    assert(a==false and b==false and c==false and d==-1)
    native(h,'place',v);peds[h]={x=v.x,y=v.y,z=v.z}
end
function TaskGoToCoordAnyMeans(h,v,gait,veh,b,style,r)
    assert(v.x==3 and v.y==3 and v.z==0 and gait==2 and veh==0 and b==false and style==0 and r==0)
    native(h,'run')
end
function TaskKnockedOut(h,d,b)assert(d==-1 and b==true);native(h,'knockout')end
function TaskKnockedOutSetDuration(h,d)assert(d==0);native(h,'duration-zero')end
function SetPedCanRagdoll(h,b)assert(b==true);native(h,'ragdoll-enable')end
function TaskTurnPedToFaceCoord(h,v,ms)assert(ms==1500);native(h,'face',v)end
function TaskClimb(h,b)assert(b==false);native(h,'climb')end
dofile('resources/vimp-qa-inspector/locomotion.lua')
local J,D,K,C=QAPlaybackAdapters.F7.privateSequence,QAPlaybackAdapters.F9.privateSequence,QAPlaybackAdapters.F10,QAPlaybackAdapters.F8
local count=0
local function check(ok,name)assert(ok,name);count=count+1 end
local function ctx(m)return {handle=actor,mode=m or 'local-visual',own=function()return ownership end,now=function()return clock end,state={},anchor={x=0,y=0,z=0}}end
local function tick(a,c,dt)clock=clock+dt;return a.tick(c)end
local function standingJump(c,miss)
    check(J.action(c) and mode=='stand','standing jump prepares verified rest')
    tick(J,c,350);check(mode=='clear','standing tasks clear before jump')
    tick(J,c,100);check(mode=='standing-jump','standing TaskJump false')
    flags.air=true;flags.jump=not miss;flags.stopped=false;speed=1;peds[actor].z=.3
    check(tick(J,c,200),'airborne observation')
    flags.jump=false;flags.fall=true;peds[actor].z=.4;tick(J,c,150)
    flags.air=false;flags.fall=false;flags.stopped=true;speed=0;peds[actor].z=0
    local ok,_,_,done=tick(J,c,250);check(ok and not done and mode=='stand','landing does not end F7 prematurely')
    tick(J,c,350);check(mode=='place','reset only after stationary landing')
    tick(J,c,50);check(mode=='clear','run reset readback verified')
    tick(J,c,100);check(mode=='run','actual runup task with confirmed typed parameters')
end
reset();local c=ctx();standingJump(c,false)
flags.run=false;speed=1.5;peds[actor].y=.3;flags.stopped=false
tick(J,c,100);check(mode=='run','speed without running flag cannot trigger running jump')
flags.run=true;peds[actor].y=.65
tick(J,c,100);check(mode=='run-jump','actual running flag plus displacement triggers jump true')
flags.air=true;flags.jump=true;peds[actor].y=1.4;peds[actor].z=.3;tick(J,c,200)
flags.jump=false;flags.fall=true;peds[actor].y=1.7;peds[actor].z=.4;tick(J,c,150)
flags.run=false;flags.air=false;flags.fall=false;flags.stopped=true;speed=0;peds[actor].y=1.9;peds[actor].z=0
tick(J,c,250);local ok,why,_,done=tick(J,c,350)
check(ok and done and c.state.recoveries==2 and why:find('not animation quality or sync'),'both authentic native jump observations finish local only')
reset();c=ctx();standingJump(c,true)
flags.run=true;flags.stopped=false;speed=2;peds[actor].y=.5;tick(J,c,100)
flags.air=true;flags.jump=true;peds[actor].z=.3;peds[actor].y=1.2;tick(J,c,250)
flags.air=false;flags.run=false;flags.jump=false;flags.stopped=true;speed=0;peds[actor].z=0;peds[actor].y=1.5
tick(J,c,200);local ok,why,_,done=tick(J,c,350)
check(not ok and done and why:find('not observed'),'height alone never certifies standing jump')
reset();c=ctx();standingJump(c,false);peds[actor].y=1.5;check(not tick(J,c,100),'no observed run before safety limit blocks')
reset();c=ctx();groundFn=function(_,y)if y>1 then return .8 else return 0 end end
check(not J.action(c) and #calls==0,'runup obstacle blocks before first movement')
reset();c=ctx();J.action(c);ownership=false;local n=#calls;check(not tick(J,c,400) and #calls==n,'jump ownership loss cancels')
reset();c=ctx();check(D.action(c) and mode=='stand','drop prepares')
tick(D,c,350);check(mode=='clear','drop releases stand after rest')
tick(D,c,100);check(mode=='place' and peds[actor].z==1.1,'single controlled short placement')
flags.air=true;flags.fall=true;flags.stopped=false;peds[actor].z=.85;tick(D,c,100)
peds[actor].z=.45;tick(D,c,100)
peds[actor].z=0;flags.air=false;flags.fall=false;flags.stopped=true;tick(D,c,100)
ok,why,_,done=tick(D,c,450);check(ok and done and c.state.descent>=.8 and why:find('rolling not tested'),'actual fall descent plus landing');
local placements=0;for _,r in ipairs(calls)do if r[1]=='place' then placements=placements+1 end end
check(placements==1,'never place per frame')
reset();c=ctx();D.action(c);tick(D,c,350);tick(D,c,100);peds[actor].z=0
check(not tick(D,c,2500),'placement without airborne readback does not pass')
reset();c=ctx();D.action(c);tick(D,c,350);tick(D,c,100);flags.air=true;peds[actor].z=.8;tick(D,c,100)
flags.air=false;peds[actor].z=0;tick(D,c,250);ok,why,_,done=tick(D,c,450)
check(not ok and done and why:find('falling flag'),'air alone not actual fall')
reset();c=ctx();check(K.action(c) and mode=='stand','knockout fixture starts safe')
tick(K,c,350);tick(K,c,100);check(mode=='knockout','exact own down-state task form')
flags.rag=true;flags.fallover=true;flags.stopped=false;tick(K,c,850);check(mode=='clear' and calls[#calls-1][1]=='duration-zero','exact own recovery call form')
flags.rag=false;flags.fallover=false;flags.getup=true;tick(K,c,450)
flags.getup=false;flags.stopped=true;ok,why,_,done=tick(K,c,450)
check(ok and done and c.state.getup and c.state.recovered and why:find('impacts and explosions not exercised'),'actual ragdoll and recovery')
reset();c=ctx();K.action(c);tick(K,c,350);tick(K,c,100);flags.fallover=true;tick(K,c,1850)
flags.fallover=false;ok,why,_,done=tick(K,c,450)
check(not ok and done and why:find('never observed'),'fall-over does not substitute for ragdoll')
reset();c=ctx();K.action(c);tick(K,c,350);tick(K,c,100);ownership=false;n=#calls
check(not tick(K,c,100) and #calls==n,'never release tasks on lost ownership')
reset();c=ctx();check(not C.action(c) and #calls==0,'flat ground no fake climb')
reset();c=ctx();groundFn=function(x,y)if x>=3.78 then return .8 else return 0 end end
check(C.action(c) and mode=='clear' and c.state.step==.8,'actual measured step candidate')
tick(C,c,100);check(mode=='face','prepare exact task facing')
flags.heading=-math.pi/2;tick(C,c,450);check(mode=='climb','matching heading triggers exact climb')
flags.climb=true;flags.stopped=false;peds[actor].x=3.6;peds[actor].z=.45;tick(C,c,250)
flags.climb=false;flags.stopped=true;peds[actor].x=4.1;peds[actor].z=.8;tick(C,c,450);check(mode=='stand','verified elevated top settles')
ok,why,_,done=tick(C,c,450);check(ok and done and c.state.recovered and why:find('ladder'),'local low climb only')
reset();c=ctx();groundFn=function(x)if x>=3.78 then return .8 else return 0 end end;C.action(c);tick(C,c,100);flags.heading=-math.pi/2;tick(C,c,450)
peds[actor].x=4.1;peds[actor].z=.8;check(not tick(C,c,3300),'elevation alone not actual climb flag')
reset();c=ctx();J.action(c);tick(J,c,350);tick(J,c,100)
local ok,why=tick(J,c,2500);check(ok and mode=='stand' and why:find('unobserved'),'no-air standing attempt still recovers safely')
tick(J,c,350);tick(J,c,50);tick(J,c,100);check(mode=='run' and not c.state.observations.standing.credible,'separate running stimulus attempted without fake standing result')
for _,a in ipairs({J,D,K,C})do reset();check(not a.action(ctx('public-observer')) and #calls==0,'private only');check(a.sequence==true and a.tickMs and a.tickMs>=50,'finite fast readback declaration') end
print(('air/knockout/climb finite recipe tests: %d PASS; native mocks only'):format(count))
local Cycle=QAPlaybackAdapters['QA.EXTRA.RAGDOLL.CYCLE']
local before=count
reset();c=ctx();check(Cycle.action(c) and mode=='stand','ordered cycle requires grounded local actor')
tick(Cycle,c,350);tick(Cycle,c,100);check(mode=='knockout' and c.state.cycleStand,'standing snapshot before exact knockout task')
flags.rag=true;flags.air=true;flags.stopped=false;tick(Cycle,c,350)
check(c.state.cycleDown and not c.state.cycleGrounded,'airborne ragdoll cannot count grounded contact')
tick(Cycle,c,650);check(mode=='knockout','no recovery mutation before grounded-down')
flags.air=false;tick(Cycle,c,100);check(c.state.cycleGrounded and mode=='clear','confirmed grounded-down before own task release')
flags.rag=false;flags.getup=true;tick(Cycle,c,450)
flags.getup=false;flags.stopped=true;local ok,why,_,done=tick(Cycle,c,450)
check(ok and done and c.state.cycleDown<=c.state.cycleGrounded and c.state.cycleGrounded<=c.state.cycleUp and c.state.cycleUp<=c.state.cycleRest and why:find('Contact geometry'),'ordered observation only, no contact mesh claim')
reset();c=ctx();Cycle.action(c);tick(Cycle,c,350);tick(Cycle,c,100)
flags.rag=true;flags.air=true;flags.getup=true;flags.stopped=false;local n=#calls
check(not tick(Cycle,c,350) and #calls==n,'early get-up blocks without native mutation')
reset();c=ctx();Cycle.action(c);tick(Cycle,c,350);tick(Cycle,c,100)
flags.rag=true;flags.air=true;flags.stopped=false;tick(Cycle,c,350);n=#calls
check(not tick(Cycle,c,1500) and #calls==n,'never force recovery when grounded flag missing')
reset();flags.air=true;c=ctx();check(not Cycle.action(c) and #calls==0,'no airborne initial fixture')
print(('ordered ragdoll cycle checks: %d PASS; mocks only'):format(count-before))
