-- Actual finite route/posture adapter state machines; native mocks only.
local actor,player=11,5
local clock,ownership,peds,calls,mode,speed,walking,stopped,groundFn,interiorFn,hp,dead,scenario,currentScenario,failScenario
local function reset()
    clock=0;ownership=true;peds={[actor]={x=3,y=0,z=0},[player]={x=0,y=0,z=0}};calls={};mode='none'
    speed=0;walking=false;stopped=true;groundFn=function()return 0 end;interiorFn=function()return 0 end
    hp=200;dead=false;scenario=false;currentScenario=nil;failScenario=false
end
local function native(h,n,...)assert(h==actor and ownership,'foreign mutation');calls[#calls+1]={n,...};mode=n end
function PlayerPedId()return player end
function DoesEntityExist(h)return peds[h]~=nil end
function IsEntityAPed(h)return peds[h]~=nil end
function IsPedAPlayer(h)return h==player end
function NetworkGetEntityIsNetworked(h)return h==player or (h==actor and not ownership) end
function GetEntityCoords(h)return peds[h]end
function GetEntitySpeed(h)assert(h==actor);return speed end
function IsPedStopped(h)assert(h==actor);return stopped end
function IsPedWalking(h)assert(h==actor);return walking end
function IsEntityDead(h)assert(h==actor);return dead end
function GetEntityHealth(h)assert(h==actor);return hp end
function SetEntityHealth(h,value,inst,a,b)assert(inst==0 and a==false and b==false);native(h,'health',value);hp=value end
function GetGroundZFor_3dCoord(x,y,z)local h=groundFn(x,y,z);return h~=nil,h end
function GetGamePool(k)if k=='CVehicle' then return {} end;assert(k=='CPed');return {actor,player}end
function vector3(x,y,z)return {x=x,y=y,z=z}end
function ClearPedTasks(h,a,b)assert(a==false and b==false);native(h,'clear');scenario=false end
function TaskStandStill(h,ms)assert(ms==-1);native(h,'stand')end
function TaskGoToCoordAnyMeans(h,v,gait,veh,a,style,r)
    assert(gait==1 and veh==0 and a==false and style==0 and r==0)
    native(h,'goto',v)
end
function SetEntityCoordsNoOffset(h,v,a,b,c,d)assert(a==false and b==false and c==false and d==-1);native(h,'place',v);peds[h]=v end
function GetInteriorAtCoords(v)return interiorFn(v.x,v.y,v.z)end
function GetInteriorFromEntity(h)return interiorFn(peds[h].x,peds[h].y,peds[h].z)end
function TaskStartScenarioInPlaceHash(h,hash,duration,a,b,c,d)
    assert(duration==-1 and a==true and b==0 and c==0 and d==false);native(h,'scenario',hash)
    scenario=not failScenario;currentScenario=hash
end
function IsPedUsingAnyScenario(h,a)assert(h==actor and a==true);return scenario end
function IsPedUsingScenarioHash(h,hash)assert(h==actor);return scenario and currentScenario==hash end
function IsPedMale(h)assert(h==actor);return true end
dofile('resources/vimp-qa-inspector/locomotion.lua')
dofile('resources/vimp-qa-inspector/locomotion_next.lua')
local A=QAPlaybackAdapters
local count=0
local function check(ok,msg)assert(ok,msg);count=count+1 end
local function ctx(m)return {handle=actor,mode=m or 'local-visual',own=function()return ownership end,now=function()return clock end,state={},anchor={x=0,y=0,z=0}}end
local function tick(a,c,dt)clock=clock+dt;return a.tick(c)end
local function ready(a,c)
    local ok,_,_,done=tick(a,c,350)
    check(ok and not done and mode=='clear','separate task clearing')
    ok,_,_,done=tick(a,c,100);check(ok and not done and mode=='goto','typed route task requested')
end
local function travel(a,c,x,y,z)
    peds[actor]={x=x,y=y,z=z};walking=true;speed=1;stopped=false
    return tick(a,c,400)
end
local function rest(a,c,dt)
    walking=false;speed=0;stopped=true
    return tick(a,c,dt or 450)
end
local slope=A.F4.privateSequence
reset();groundFn=function(x)return (x-3)*.2 end;local c=ctx()
check(slope.action(c) and mode=='stand' and c.state.range>.45,'actual slope preflight')
ready(slope,c)
check(math.abs(calls[#calls][2].x-5.4)<.01,'slope explicit target')
travel(slope,c,4.2,0,.24);check(mode=='goto','ongoing first leg')
travel(slope,c,5.4,0,.48);check(mode=='stand','slope endpoint and walk observed')
local ok,_,_,done=rest(slope,c);check(ok and not done and c.state.legs==1,'outbound leg not terminal')
ready(slope,c);check(calls[#calls][2].x==3,'return target original without viewer teleport')
travel(slope,c,4.2,0,.24);travel(slope,c,3,0,0);ok,_,_,done=rest(slope,c)
check(ok and done and c.state.legs==2 and c.state.moves==2,'actual two-way sloped walking')
reset();c=ctx();check(not slope.action(c) and #calls==0,'flat terrain cannot fake slope')
reset();groundFn=function(x)return (x-3)*.2 end;c=ctx();slope.action(c);ready(slope,c)
peds[actor]={x=5.4,y=1.1,z=.48};check(not tick(slope,c,400),'unsafe lateral route detour blocked')
local door=A.F16.privateSequence
reset();interiorFn=function(x)return x>=4.2 and 10 or 0 end;c=ctx()
check(door.action(c) and c.state.initialInterior==0 and c.state.goalInterior==10,'interior destination preflight')
ready(door,c);travel(door,c,4.3,0,0);travel(door,c,5.4,0,0);rest(door,c)
check(c.state.currentInterior==10 and c.state.legs==1,'actual interior entry')
ready(door,c);travel(door,c,4.1,0,0);travel(door,c,3,0,0);ok,_,_,done=rest(door,c)
check(ok and done and c.state.changes==2 and c.state.currentInterior==0,'actual exit and return ID confirmed')
reset();interiorFn=function(x)return x>=4.2 and 10 or 0 end;c=ctx();door.action(c);ready(door,c)
interiorFn=function()return 0 end
travel(door,c,5.4,0,0)
check(not tick(door,c,5000),'walking coords without interior change cannot pass')
reset();c=ctx();check(not door.action(c) and #calls==0,'no boundary blocked before native')
local injury=A.F14.privateSequence
reset();c=ctx();check(injury.action(c) and hp==200,'intact baseline required')
ready(injury,c);travel(injury,c,3,1,0);travel(injury,c,3,2,0);rest(injury,c)
check(mode=='place' and hp==200,'reset baseline before reducing health')
tick(injury,c,100);check(mode=='health' and hp==50,'real own injury threshold request')
tick(injury,c,100);check(c.state.low==50 and c.state.kind=='injured','live low health readback')
ready(injury,c);travel(injury,c,3,1,0);travel(injury,c,3,2,0);rest(injury,c)
check(mode=='health' and hp==200,'restore original HP after movement')
local ok,why,_,done=tick(injury,c,100);check(ok and done and c.state.restored and why:find('visual injury gait'),'baseline-low-restoration observed, no animation claim')
reset();c=ctx();injury.action(c);ready(injury,c);travel(injury,c,3,1,0);travel(injury,c,3,2,0);rest(injury,c);tick(injury,c,100)
hp=0;dead=true;local n=#calls;check(not tick(injury,c,100) and #calls==n,'no movement if fixture dead')
reset();c=ctx();hp=70;check(not injury.action(c) and #calls==0,'no healthy baseline blocks')
-- All private scenario variants must reach exact flag then exit, not dwell for
-- eight seconds and mark later variants as if they were observed.
local emote=A.L9.privateSequence
reset();c=ctx();check(emote.action(c) and scenario and currentScenario==0x889397D6,'first exact scenario requested')
for i,hash in ipairs({0x889397D6,0x03F4C5C7,0x739EC644}) do
    check(currentScenario==hash,'expected distinct scenario '..i)
    local ok,_,_,done=tick(emote,c,100);check(ok and not done,'start flag observed but sequence not terminal')
    tick(emote,c,2300);check(not scenario and mode=='stand','exact scenario clear and rest')
    tick(emote,c,100)
    ok,_,_,done=tick(emote,c,600)
    check(ok and (done== (i==3)),'completion only after last variant')
end
check(c.state.starts==3 and c.state.stops==3,'all scenario starts/exits observed')
reset();c=ctx();failScenario=true;emote.action(c)
check(not tick(emote,c,5100),'no synthetic scenario flag')
for _,id in ipairs({'F6','L7','L9','L10','QA.EXTRA.MOVE.POSTURES','VIS.ANIM.START','VIS.ANIM.STANCE','VIS.ANIM.FULL_BODY','VIS.ANIM.BLEND','VIS.ANIM.INTERRUPT','QA.EXTRA.MOVE.SURFACES','VIS.ANIM.LOCOMOTION','VIS.ANIM.TURN','VIS.ANIM.VERTICAL','QA.EXTRA.MOVE.AIRBORNE'}) do
    check(A[id].privateSequence and A[id].privateSequence.sequence==true,'finite route '..id)
end
print(('finite out/back, injury and native-scenario tests: %d PASS; mocks only'):format(count))
local Catalog=A['QA.EXT.VISE.SCENARIO.CATALOG'];local humanFlag,maleFlag=true,true
function IsPedHuman(h)assert(h==actor);return humanFlag end
function IsPedMale(h)assert(h==actor);return maleFlag end
local prior=count
reset();c=ctx();check(Catalog.action(c) and c.state.catalogRig=='human male','catalog reads actual human/male rig')
for i,hash in ipairs({0x889397D6,0x03F4C5C7,0x9DFF1839})do
    check(currentScenario==hash,'exact compatible category task '..i)
    local ok,_,_,done=tick(Catalog,c,100);check(ok and not done and c.state.catalogRows[i].started,'actual scenario start only')
    tick(Catalog,c,850);tick(Catalog,c,100)
    ok,_,_,done=tick(Catalog,c,550)
    check(ok and c.state.catalogRows[i].stopped and (done==(i==3)),'each category exits before completion')
end
reset();maleFlag=false;c=ctx();check(Catalog.action(c) and c.state.catalogRows[3].item.hash==0x924F0761,'female rig gets known compatible phone instead of male-only binoculars')
reset();humanFlag=false;c=ctx();check(not Catalog.action(c) and #calls==0,'unknown/incompatible rig blocked without task')
reset();humanFlag=true;maleFlag=true;c=ctx();Catalog.action(c);maleFlag=false;local n=#calls
check(not tick(Catalog,c,100) and #calls==n,'rig change cancels before mutation')
reset();maleFlag=true;check(not Catalog.action(ctx('public-observer')) and #calls==0,'catalog private only')
print(('native scenario catalog checks: %d PASS; mocks only'):format(count-prior))
local Rig=A['QA.EXT.TRAINER.MODEL.INCOMPATIBLE'];local model=0x1234567890
function GetEntityModel(h)assert(h==actor);return model end
local prev=count
reset();humanFlag=true;maleFlag=false;c=ctx()
check(Rig.action(c) and c.state.rejectedRig and c.state.identityPreserved and currentScenario==0x924F0761,'actual female guard rejected and compatible control starts')
for _,entry in ipairs(calls) do check(not (entry[1]=='scenario' and entry[2]==0x9DFF1839),'rejected male-only task never invoked') end
local ok,_,_,done=tick(Rig,c,100);check(ok and not done,'positive control starts but not terminal')
tick(Rig,c,850);tick(Rig,c,100);ok,_,_,done=tick(Rig,c,550)
check(ok and done and c.state.rigModel==model and not scenario,'positive compatible control exits and exact model remains')
reset();maleFlag=true;c=ctx();check(not Rig.action(c) and #calls==0,'wrong fixture rig not forced')
reset();maleFlag=false;c=ctx();Rig.action(c);model=0x1234567891;local n=#calls
check(not tick(Rig,c,100) and #calls==n,'changed model blocks before another action')
print(('rig eligibility positive control: %d PASS; mocks only'):format(count-prev))
