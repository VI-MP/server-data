dofile('resources/vimp-qa/motion.lua')
local M=QAMotion;local count=0
local function check(v,s)assert(v,s);count=count+1 end
local function metric(m,id,label)
 local status,msg,metrics=M.report(m,id);check(status=='INCONCLUSIVE','never certify observer-only')
 for _,v in ipairs(metrics)do if v.label==label then return v.value,msg end end
 error('missing metric '..label)
end
local function trace(fn)
 local m=M.new();for i=0,120 do local x,y,z,h,s,f=fn(i);assert(M.sample(m,i*50,x,y,z,h,s,f))end;return m
end
local m=trace(function(i)return 0,0,0, i<=10 and i*math.pi/10 or math.pi,0,{} end)
check(metric(m,'F1','Heading change')==180,'radians to degrees');check(metric(m,'F1','Largest heading step')==18,'largest turning step')
local x=0;m=trace(function(i)local speed=i<40 and 1.4 or i<80 and 3.0 or 5.2;if i>0 then x=x+speed*.05 end;return x,0,0,0,speed,{walking=i<40,running=i>=40 and i<80,sprinting=i>=80}end)
local gait,msg=metric(m,'F2','Gait flags');check(gait=='WRS' and msg:find('Motion sampled',1,true),'all three gait states actually represented');local err=metric(m,'F2','Motion speed error p95');check(err==0,'smooth sample baseline');check(metric(m,'F2','Stall while speed > 0.5')==0,'no stall')
m=trace(function(i)return 0,0,0,0,3,{walking=false,running=true,sprinting=false}end)
local stall,why=metric(m,'F2','Stall while speed > 0.5');check(stall==6000 and why:find('not observed',1,true),'stuck receiver flagged; no fake result')
m=trace(function(i)return math.min(i,40)*.1,0,0,i<40 and 0 or math.pi,i<40 and 2 or 0,{}end)
check(metric(m,'F3','Stop transitions')==1,'abrupt stop witness');check(metric(m,'F3','Heading change')==180,'turn witness')
m=trace(function(i)return 0,0,0,0,0,{duck=i>=20 and i<60}end)
check(metric(m,'F5','Duck flag')=='observed' and metric(m,'F5','Duck exit')=='observed','duck cycle')
m=trace(function(i)local air=i>=20 and i<40;return .05*i,0,air and math.sin((i-20)/20*math.pi)*1.2 or 0,0,1,{jump=i>=20 and i<24,air=air}end)
check(metric(m,'F7','Landings')==1 and metric(m,'F7','Vertical extent')==1.2,'jump and landing sequence')
m=trace(function(i)return 0,0,math.max(0,math.min(1.0,(i-20)*.05)),0,0,{climb=i>=20 and i<40}end)
check(metric(m,'F8','Climb exit')=='observed' and metric(m,'F8','Vertical extent')==1,'climb ascent')
m=trace(function(i)return 0,0,math.max(0,1.2-(i-20)*.06),0,0,{fall=i>=20 and i<40,air=i>=20 and i<40}end)
check(metric(m,'F9','Fall flag')=='observed' and metric(m,'F9','Landings')==1,'fall and landing')
m=trace(function(i)return 0,0,0,0,0,{ragdoll=i>=20 and i<40,getup=i>=40 and i<50}end)
check(metric(m,'F10','Get-up flag')=='observed' and metric(m,'F10','Ragdoll exit')=='observed','recovery witness')
m=M.new();check(M.sample(m,0,0,0,0,math.rad(179),0,{}),'first');check(M.sample(m,50,0,0,0,math.rad(-179),0,{}),'wrap');check(metric(m,'F1','Heading change')==2,'shortest seam delta')
check(not M.sample(m,50,9,0,0,0,2,{}),'duplicate timestamp rejected');check(not M.sample(m,100,9,0,0,0,2,{duck='true'}),'nonboolean flag rejected');check(not M.sample(m,100,9,0,0,0,2,{unrecognized=true}),'unknown flag rejected');check(m.samples==2 and m.path==0,'invalid sample did not mutate state')
local _,reason=M.report(m,'F1');check(reason:find('Insufficient cadence',1,true),'short sample not passed')
m=M.new();for i=0,255 do check(M.sample(m,i*50,0,0,0,0,0,{}),'bounded sample')end;check(not M.sample(m,12800,0,0,0,0,0,{}),'bounded sample memory')
print('observer motion: '..count..' PASS; synthetic traces only')
