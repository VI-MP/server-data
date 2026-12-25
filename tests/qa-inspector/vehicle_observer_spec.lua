dofile('resources/vimp-qa/vehicle_observer.lua')
local Q=QAVehicleObserver
local count=0;local function check(v,why)assert(v,why);count=count+1 end
local function fixture()
    local x={actor=9,car=20,net=110,model=0x1234567898765432,trailer=30,tnet=112,tmodel=0x1122334455667788,current=20,driver=9,pass=0,
       speed=0,engine=false,body=1,engineHealth=1,dead=false,fire=false,lock=1,door=0,tyre=false,window=true,roof=0,alarm=false,dirt=0,
       x=0,tow=false,reads=0,mode='remote-visual'}
    local e={Citizen={PointerValueEntity=function()return 'out' end}}
    local function car(h)assert(h==20,'foreign vehicle read: '..tostring(h));x.reads=x.reads+1 end
    e.GetGameTimer=function()return 0 end
    e.DoesEntityExist=function(h)return h==20 or h==30 end
    e.IsEntityAVehicle=e.DoesEntityExist
    e.GetEntityModel=function(h)return h==20 and x.model or x.tmodel end
    e.NetworkGetEntityIsNetworked=function(h)return h==30 or x.net>0 end
    e.NetworkGetNetworkIdFromEntity=function(h)return h==20 and x.net or x.tnet end
    e.NetworkGetEntityFromNetworkId=function(n)return n==x.net and 20 or n==x.tnet and 30 or 0 end
    e.GetVehiclePedIsIn=function(h,last)assert(h==9 and last==false);return x.current end
    e.GetDriverSeatIndex=function(h)car(h);return -1 end
    e.GetVehicleMaxNumberOfPassengers=function(h)car(h);return 3 end
    e.GetPedInVehicleSeat=function(h,i)car(h);return i==-1 and x.driver or i==0 and x.pass or 0 end
    e.GetEntityCoords=function(h,last)assert(last==false and (h==9 or h==20));return{x=x.x,y=0,z=0}end
    e.GetEntitySpeed=function(h)car(h);return x.speed end
    e.GetIsVehicleEngineRunning=function(h)car(h);return x.engine end
    e.GetVehicleBodyHealth=function(h)car(h);return x.body end
    e.GetVehicleEngineHealth=function(h)car(h);return x.engineHealth end
    e.IsEntityDead=function(h)car(h);return x.dead end
    e.IsEntityOnFire=function(h)car(h);return x.fire end
    e.GetVehicleDoorLockStatus=function(h)car(h);return x.lock end
    e.GetVehicleDoorAngleRatio=function(h,i)car(h);assert(i>=0 and i<=5);return i==0 and x.door or 0 end
    e.IsVehicleDoorBroken=function(h,i)car(h);return i==2 and x.tyre or false end
    e.IsVehicleTyreBurst=function(h,i,b)car(h);assert(b==false);return i==0 and x.tyre end
    e.IsVehicleWindowIntact=function(h,i)car(h);return i~=1 or x.window end
    e.GetConvertibleRoofState=function(h)car(h);return x.roof end
    e.IsVehicleAConvertible=function(h,b)car(h);assert(b==false);return true end
    e.IsVehicleAlarmActivated=function(h)car(h);return x.alarm end
    e.GetVehicleDirtLevel=function(h)car(h);return x.dirt end
    e.GetVehicleTrailerVehicle=function(h,out)car(h);assert(out=='out');return x.tow,x.tow and 30 or 0 end
    e.IsVehicleAttachedToTrailer=function(h)car(h);return x.tow end
    e.IsThisModelABicycle=function(k)assert(k==x.model);return true end
    e.IsThisModelABoat=function(k)assert(k==x.model&0xffffffff);return true end
    e.IsThisModelAHeli=function(k)assert(k==x.model);return true end
    e.IsThisModelAPlane=function(k)assert(k==x.model);return true end
    e.IsThisModelATrain=function(k)assert(k==x.model&0xffffffff);return true end
    e.IsThisModelABike=function(k)assert(k==x.model);return true end
    e.IsEntityInWater=function(h)car(h);return true end
    e.IsEntityInAir=function(h)car(h);return true end
    e.GetLandingGearState=function(h)car(h);return x.roof end
    e.IsVehicleSirenOn=function(h)car(h);return x.engine end
    e.IsVehicleSirenAudioOn=function(h)car(h);return x.engine end
    return x,e
end
local function values(result)local out={};for _,m in ipairs(result)do out[m.label]=m.value end;return out end
local function run(id,change,checkResult)
    local x,e=fixture();local m=Q.new(id);check(Q.capable(id,e),id..' capabilities')
    for i=0,120 do if change then change(x,i)end;local ok,why=Q.sample(m,i*50,e,9);assert(ok,id..':'..tostring(why))end
    local status,msg,metrics=Q.report(m);check(status=='INCONCLUSIVE' and values(metrics)['Source comparison']=='not collected',id..' receiver-only')
    if checkResult then checkResult(m,values(metrics),msg)end;return m
end
run('D8',function(x,i)x.engine=i>30 and i<80 end,function(m,v,msg)check(m.fields[1].changes==2 and v['Engine running']=='false → false (2)','actual engine start/stop state changes')end)
run('D2',function(x,i)x.door=math.min(1,i/50)end,function(m,v)check(m.fields[1].max==1 and m.fields[1].changes>=3,'door angle change sampled')end)
run('D3',function(x,i)x.lock=i<60 and 1 or 2 end,function(m,v)check(m.fields[1].changes==1,'exact lock transition')end)
run('D7',function(x,i)x.engine=i>30 end)
run('D10',function(x,i)if i>60 then x.body=.7;x.engineHealth=.8 end end)
run('D11',function(x,i)x.tyre=i>30 end)
run('D12',function(x,i)x.tyre=i>30;x.window=i<70 end,function(m,v)check(m.fields[1].changes==1 and m.fields[8].changes==1,'actual tyre and window state changes')end)
run('D13',function(x,i)if i>60 then x.dead=true;x.body=0 end end,function(m,v,msg)check(m.fields[3].seenTrue and msg:find('state/action sampled'),'existing wreck observed, not created')end)
run('D14',function(x,i)x.fire=i>50 end)
run('D15',function(x,i)x.roof=i>50 and 2 or 0 end)
run('D16',function(x,i)x.alarm=i>50 end)
run('D17',function(x,i)x.dirt=i<40 and .4 or 0 end)
run('V1',function(x,i)x.current=i>20 and i<90 and 20 or 0;x.driver=x.current~=0 and 9 or 0 end,
    function(m,v)check(m.entered==1 and m.exited==1 and m.driver==69,'seat verified enter/exit')end)
run('V7',function(x,i)x.current=i>20 and i<90 and 20 or 0;x.driver=8;x.pass=x.current~=0 and 9 or 0 end,
    function(m,v)check(m.passenger==69 and m.entered==1 and m.exited==1,'exact passenger seat')end)
run('V4',function(x,i)x.current=i<60 and 20 or 0;x.driver=x.current~=0 and 9 or 0 end)
run('V9',function(x,i)x.current=i<60 and 20 or 0;x.driver=x.current~=0 and 9 or 0 end)
run('V10',function(x,i)x.current=i<60 and 20 or 0;x.driver=x.current~=0 and 9 or 0 end,
    function(m,v,msg)check(m.parkedMs>=1000 and msg:find('state/action sampled'),'exit and nearby parked persistence')end)
run('V5',function(x,i)x.speed=i<80 and 2 or 0;x.x=math.min(i,80)*.1 end,function(m,v)check(m.path>=7.9 and m.stops==1,'actual vehicle path and stop')end)
run('V13',function(x,i)x.tow=i>20 and i<90 end,function(m)check(m.towTransitions==2 and m.towSeen,'exact trailer link/unlink observed')end)
for _,id in ipairs({'K1','K2','K4','K5','K7','QA.EXTRA.VEHICLE.MOTORBIKE','QA.EXTRA.VEHICLE.TRAIN','QA.EXTRA.VEHICLE.WATER','QA.EXTRA.VEHICLE.AIR'})do run(id,function(x,i)x.x=i*.1;x.speed=2 end)end
run('QA.EXTRA.VEHICLE.TOW',function(x,i)x.tow=i>40 end)
run('QA.EXTRA.VEHICLE.NATURAL-ACCESS',function(x,i)x.current=i>20 and i<90 and 20 or 0;x.driver=x.current~=0 and 9 or 0 end)
do
 local x,e=fixture();local m=Q.new('D8');check(Q.sample(m,0,e,9),'initial identity'); x.net=111
 local ok,why=Q.sample(m,50,e,9);check(not ok and why:find('identity changed'),'no network ID substitution')
 x,e=fixture();m=Q.new('D8');check(Q.sample(m,0,e,9),'initial model');x.model=x.model+1
 ok,why=Q.sample(m,50,e,9);check(not ok and why:find('identity changed'),'model change refused')
 x,e=fixture();m=Q.new('D8');x.driver=8
 ok,why=Q.sample(m,0,e,9);check(not ok and why:find('seat relation'),'unconfirmed exact seat rejected')
 x,e=fixture();m=Q.new('D8');x.pass=9
 ok,why=Q.sample(m,0,e,9);check(not ok and why:find('seat relation'),'duplicate actor seat rejected')
 x,e=fixture();m=Q.new('V4');check(Q.sample(m,0,e,9),'seated');x.current=0
 ok,why=Q.sample(m,50,e,9);check(not ok and why:find('exit not corroborated'),'false actor exit rejected')
 x,e=fixture();m=Q.new('D8');x.net=0
 ok,why=Q.sample(m,0,e,9);check(not ok and why:find('verified shared'),'local-only vehicle refused')
 x,e=fixture();m=Q.new('K4');e.IsThisModelAHeli=function()return false end
 ok,why=Q.sample(m,0,e,9);check(not ok and why:find('class'),'wrong class no substitution')
 x,e=fixture();m=Q.new('D8');e.GetIsVehicleEngineRunning=function()return nil end
 ok,why=Q.sample(m,0,e,9);check(not ok and why:find('readback unavailable'),'nil is not engine off')
 check(Q.private('remote-visual') and Q.private('local-visual') and not Q.private('public-observer') and not Q.private(nil),'private grants only')
end
run('D8',nil,function(m,v,msg)check(msg:find('not observed'),'unchanged engine not considered transition')end)
print('bound vehicle observer: '..count..' checks passed')
