-- Native mocks: finite private NPC task sequencing, readbacks, failures and scope.
local t,actor,viewer,foreign,own,mode,ep,opts,calls,scenario,speed,stopped,walked
local P,V=10,1
local function xyz(x,y,z)return {x=x,y=y,z=z}end
local function cp(q)return xyz(q.x,q.y,q.z)end
function PlayerPedId()return V end
function GetCurrentServerEndpoint()return ep end
function NetworkGetEntityIsNetworked(h)return h==V or not own end
function IsEntityAPed(h)return h==P or h==V end
function IsPedAPlayer(h)return h==V end
function DoesEntityExist(h)return h==P or h==V or (h==77 and foreign~=nil) end
function GetEntityCoords(h)if h==P then return cp(actor) elseif h==V then return cp(viewer) elseif foreign then return cp(foreign) end end
function GetGroundZFor_3dCoord(x,y,z)return not opts.noGround,z-1.5 end
function GetGamePool(k)if k=='CVehicle' then return foreign and {77} or {} end;return {V,P}end
local function log(h,n,arg)assert(h==P and own and mode=='local-visual','foreign mutation');calls[#calls+1]={n,arg}end
function ClearPedTasks(h,a,b)assert(a==false and b==false);log(h,'clear');if not opts.ignoreClear then scenario=nil end end
function TaskStandStill(h,ms)assert(ms==-1);log(h,'stand');speed=0;stopped=true;walked=false end
function TaskStartScenarioInPlaceHash(h,id,ms,a,b,c,d)assert(ms==-1 and a==true and b==0 and c==0 and d==false);log(h,'scenario',id);if not opts.ignoreStart then scenario=opts.wrongScenario and 123 or id end end
function IsPedUsingScenarioHash(h,id)assert(h==P);return scenario==id end
function IsPedUsingAnyScenario(h,b)assert(h==P and b==true);return scenario~=nil end
function IsPedStopped(h)assert(h==P);return stopped end
function GetEntitySpeed(h)assert(h==P);return speed end
function TaskWalkAway(h,target)assert(target==V);log(h,'walk');if not opts.ignoreWalk then speed=.8;stopped=false;walked=true end end
function IsPedWalking(h)assert(h==P);return walked end
local function init(o)
 t=0;actor=xyz(3,0,1);viewer=xyz(0,0,1);foreign=nil;own=true;mode='local-visual';ep='127.0.0.1:7788';opts=o or {};calls={};scenario=nil;speed=0;stopped=true;walked=false
 return {handle=P,mode=mode,own=function()return own end,now=function()return t end,state={}}
end
local function step(a,c,ms)
 t=t+ms;if walked then actor.x=actor.x+speed*ms/1000 end
 return a.tick(c)
end
local count=0;local function check(v,m)assert(v,m);count=count+1 end
dofile('resources/vimp-qa-inspector/appearance.lua')
local specs={N4={0x889397D6,0x924F0761},['QA.EXTRA.NPC.SCENARIO']={0x889397D6},['QA.EXTRA.GESTURE.NATURAL']={0x889397D6},['QA.EXTRA.ACTION.DEVICE']={0x924F0761,0xF7356024}}
for id,expected in pairs(specs)do
 local a=assert(QAAppearanceAdapters[id]);local c=init();check(a.sequence and a.privateOnly and a.action(c),'start '..id)
 local done=false
 for i=1,180 do local ok,why,m,complete=step(a,c,100);check(ok,why or 'tick');if complete then done=true;check(m[1].value==#expected and m[2].value==#expected,'exact start/exit witness counts');check(not scenario,'final scenario clear');if id=='QA.EXTRA.NPC.SCENARIO' then check(m[4].value=='yes','actual walk observed')end;break end end
 check(done,'finite sequence completed');local got={};for _,call in ipairs(calls)do if call[1]=='scenario' then got[#got+1]=call[2]end end
 check(#got==#expected,'exact task counts');for i,v in ipairs(got)do check(v==expected[i],'exact whitelisted scenario sequence')end
end
local function negative(o,id)
 local a=QAAppearanceAdapters[id or 'N4'];local c=init(o);check(a.action(c),'negative scenario prepared');local rejected=false
 for i=1,180 do local ok,why,_,complete=step(a,c,100);if not ok then rejected=true;break end;check(not complete,'negative cannot complete')end
 check(rejected,'negative readback rejected')
end
negative({ignoreStart=true});negative({wrongScenario=true});negative({ignoreClear=true});negative({ignoreWalk=true},'QA.EXTRA.NPC.SCENARIO')
local a=QAAppearanceAdapters.N4;local c=init();mode='public-observer';c.mode=mode;check(not a.action(c) and #calls==0,'public rejected')
c=init();ep='remote.example:7791';check(not a.action(c) and #calls==0,'non-loopback rejected')
c=init();foreign=xyz(3,0,1);check(not a.action(c) and #calls==0,'foreign scene proximity rejected')
c=init();check(a.action(c),'ownership fixture');own=false;local n=#calls;check(not step(a,c,100) and #calls==n,'ownership loss no mutation')
c=init();check(a.action(c),'moved viewer fixture');viewer.x=1.1;n=#calls;check(not step(a,c,100) and #calls==n,'viewer drift no mutation')
print(('NPC scenario adapters: %d PASS (native mocks)'):format(count))
