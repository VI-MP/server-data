-- Actual adapter logic tested against native mocks. No game/visual/network proof.
local actor,player=11,5
local clock,ownership,mode,peds,calls,desired,observed,flag,speed,stopped,duck,groundOK,nearby
local function reset()
    clock=0;ownership=true;mode='none';peds={[actor]={x=3,y=0,z=0},[player]={x=0,y=0,z=0}}
    calls={};desired=0;observed=nil;flag='none';speed=0;stopped=true;duck=false;groundOK=true;nearby=nil
end
local function call(p,n,...) assert(p==actor and ownership,'foreign mutation');calls[#calls+1]={n,...};mode=n end
function PlayerPedId()return player end
function DoesEntityExist(h)return peds[h]~=nil end
function IsEntityAPed(h)return peds[h]~=nil end
function IsPedAPlayer(h)return h==player end
function NetworkGetEntityIsNetworked(h)return h==player or (h==actor and not ownership) end
function GetEntityCoords(h)return peds[h]end
function GetEntitySpeed(h)assert(h==actor);return speed end
function IsPedStopped(h)assert(h==actor);return stopped end
function IsPedWalking(h)assert(h==actor);return flag=='walk' end
function IsPedRunning(h)assert(h==actor);return flag=='run' end
function IsPedSprinting(h)assert(h==actor);return flag=='sprint' end
function IsPedDucking(h)assert(h==actor);return duck end
function GetPedDesiredMoveBlendRatio(h)assert(h==actor);return observed or desired end
function SetPedDesiredMoveBlendRatio(h,v)call(h,'ratio',v);desired=v end
function GetGroundZFor_3dCoord(x,y,z)return groundOK,z-1.5 end
function GetGamePool(k)
    if k=='CVehicle' then return {} end
    assert(k=='CPed');return nearby and {player,actor,nearby} or {player,actor}
end
function vector3(x,y,z)return {x=x,y=y,z=z}end
function TaskWalkAway(h,v)assert(v==player);call(h,'walk')end
function ClearPedTasks(h,a,b)assert(a==false and b==false);call(h,'clear')end
function TaskStandStill(h,t)assert(t==-1);call(h,'stand')end
function TaskDuck(h,t)assert(t==1800);call(h,'duck')end
function SetEntityCoordsNoOffset(h,v,a,b,c,d)assert(a==false and b==false and c==false and d==-1.0);call(h,'reset');peds[h]=v end
dofile('resources/vimp-qa-inspector/locomotion.lua')
local gait,duckAdapter=QAPlaybackAdapters.F2.privateSequence,QAPlaybackAdapters.F5
local count=0
local function check(ok,name)assert(ok,name);count=count+1 end
local function ctx(m)return {handle=actor,mode=m or 'local-visual',own=function()return ownership end,now=function()return clock end,state={},anchor={x=0,y=0,z=0}}end
local function tick(adapter,c,dt)clock=clock+dt;return adapter.tick(c)end
local function motion(c,g,failFlag)
    peds[actor].x=4;speed=1+g;stopped=false;flag=failFlag and 'none' or ({'walk','run','run','sprint'})[g]
    local ok,_,_,complete=tick(gait,c,400);check(ok and not complete,'intermediate is nonterminal')
    local ok,_,_,complete=tick(gait,c,1050);check(ok and not complete and mode=='stand','bounded stop')
    speed=0;stopped=true;flag='none'
    return tick(gait,c,450)
end
reset();local c=ctx();check(gait.sequence and gait.action(c) and mode=='ratio' and desired==.8,'walk requested with ratio')
for g=1,4 do
    local ok,why,m,complete=motion(c,g,false)
    check(ok and c.state.gaits[g].observed,'actual gait readback '..g)
    if g<4 then
        check(not complete and mode=='reset','owned reset is nonterminal')
        local ok,_,_,complete=tick(gait,c,250);check(ok and not complete and mode=='ratio' and desired==({.8,1.35,1.85,2.75})[g+1],'next gait requested')
    else
        check(complete and #m==5 and c.state.stops==4 and why:find('network animation remain unverified'),'finite sequence terminal, no sync claim')
    end
end
reset();c=ctx();check(gait.action(c),'negative run starts')
for g=1,4 do
    local ok,why,m,complete=motion(c,g,g==3)
    if g<4 then
        check(ok and not complete,'negative gait still executes remaining variants');tick(gait,c,250)
    else check(not ok and complete and why:find('not observed') and not c.state.gaits[3].observed and c.state.gaits[4].observed,'no fabricated PASS for missing run flag') end
end
reset();c=ctx();gait.action(c);peds[actor].x=4;speed=2;flag='walk';observed=0
tick(gait,c,400);check(not c.state.gaits[1].observed,'wrong actual ratio not accepted')
reset();c=ctx();gait.action(c);flag='walk';speed=2
tick(gait,c,400);check(not c.state.gaits[1].observed,'no displacement cannot be accepted')
reset();c=ctx();gait.action(c);ownership=false;local n=#calls;check(not tick(gait,c,500) and #calls==n,'ownership loss cannot mutate')
reset();c=ctx();gait.action(c);peds[player].x=1.1;n=#calls;check(not tick(gait,c,500) and #calls==n,'moved viewer cancels')
reset();c=ctx();nearby=88;peds[88]={x=4,y=0,z=0};check(not gait.action(c) and #calls==0,'nearby ped blocks gait')
reset();check(not gait.action(ctx('public-observer')) and #calls==0,'private sequence rejects public')
reset();check(not duckAdapter.action(ctx('public-observer')) and #calls==0,'duck rejects public')
reset();c=ctx();check(duckAdapter.sequence and duckAdapter.action(c) and mode=='clear','duck prepares')
local ok,_,_,complete=tick(duckAdapter,c,200);check(ok and not complete and mode=='duck','duck requested later')
duck=true;ok,_,_,complete=tick(duckAdapter,c,400);check(ok and not complete and c.state.ducked,'actual duck readback')
tick(duckAdapter,c,1450);check(mode=='stand','duck bounded stop')
duck=false;ok,_,_,complete=tick(duckAdapter,c,450);check(ok and complete and c.state.recovered,'recovery completes finite observation')
reset();c=ctx();duckAdapter.action(c);tick(duckAdapter,c,200);tick(duckAdapter,c,1850)
local verdict,why,_,done=tick(duckAdapter,c,450);check(not verdict and done and why:find('never observed'),'no fake task success')
reset();c=ctx();duck=true;check(not duckAdapter.action(c) and #calls==0,'must start unducked')
reset();c=ctx();duckAdapter.action(c);tick(duckAdapter,c,200);ownership=false;n=#calls;check(not tick(duckAdapter,c,300) and #calls==n,'duck cannot mutate foreign ped')
print(('finite locomotion: %d PASS (mock native logic; no in-game or network certification)'):format(count))
local heading=0
function GetEntityHeading(h)assert(h==actor);return heading end
function TaskTurnPedToFaceCoord(h,pos,ms)assert(ms==1800 and pos.x and pos.y and pos.z);call(h,'turn',pos) end
local f1,f3=QAPlaybackAdapters.F1.privateSequence,QAPlaybackAdapters.F3.privateSequence
local old=count
reset();heading=0;c=ctx();check(f1.action(c) and mode=='clear','F1 finite starts with clear')
tick(f1,c,250);check(mode=='turn' and math.abs(calls[#calls][2].x)<.01 and math.abs(calls[#calls][2].y)<.01,'relative positive 90 degree target coordinate')
heading=math.pi/2;local ok,_,_,done=tick(f1,c,1900);check(ok and not done and mode=='stand','first measured turn not terminal')
tick(f1,c,450);check(mode=='clear','second direction after rest')
tick(f1,c,250);heading=0;tick(f1,c,1900)
ok,_,_,done=tick(f1,c,450);check(ok and done and c.state.completed==2 and c.state.stops==2,'both actual opposed turns observed')
reset();heading=0;c=ctx();f1.action(c);tick(f1,c,250);heading=.2
check(not tick(f1,c,1900),'tiny heading change cannot certify quarter turn')
reset();heading=0;c=ctx();check(f3.action(c) and mode=='walk','F3 finite real walking')
peds[actor].x=4;flag='walk';speed=1.4;stopped=false;tick(f3,c,1450);check(mode=='stand','F3 abrupt stop')
speed=0;stopped=true;tick(f3,c,450);check(mode=='clear','F3 actual stop then prepare turn')
tick(f3,c,250);check(mode=='turn','F3 actual turn requested')
heading=math.pi;tick(f3,c,1900)
ok,_,_,done=tick(f3,c,450);check(ok and done and c.state.maxHeading>=179 and c.state.stops==2,'F3 measured 180 and rest')
reset();heading=0;c=ctx();f3.action(c);tick(f3,c,1450);check(not tick(f3,c,450),'F3 cannot count no walking')
reset();heading=0;c=ctx();f1.action(c);tick(f1,c,250);ownership=false;n=#calls
check(not tick(f1,c,1900) and #calls==n,'finite turn cancels on ownership loss')
print(('finite turning: %d PASS; native mocks only'):format(count-old))
