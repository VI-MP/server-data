assert(loadfile('resources/vimp-qa-inspector/vehicle_adapters.lua'))()
local count=0
local function check(v,msg)assert(v,msg);count=count+1 end
local function fixture(overrides)
    local f={now=0,seq=10,entities={},markers={},blips={},logs={},reports={},requests=0,releases=0,created={},deleted={},cancel=false}
    local p={x=0,y=0,z=10}; f.entities[1]={kind='ped',key=0x01,at=p,player=true}
    local function E(h)local v=f.entities[h];assert(v,'no entity '..tostring(h));return v end
    local function record(n)f.logs[#f.logs+1]=n end
    local e={}
    e.GetGameTimer=function()return f.now end
    e.Wait=function(ms)
        f.now=f.now+ms
        for _,obj in pairs(f.entities)do if obj.passDirection and not obj.frozen then obj.at.x=obj.at.x+obj.passDirection*2*ms/1000;obj.speed=2 end end
        if f.case=='X1' and f.created[1] and f.created[2] then
            local a,b=f.entities[f.created[1]],f.entities[f.created[2]]
            if a and b and a.passDirection and b.passDirection and not a.frozen and not b.frozen and b.at.x-a.at.x<=4 then
                f.contact={car=f.created[1],target=f.created[2]};a.speed=0;b.speed=0;a.passDirection=nil;b.passDirection=nil
            end
        end
        if f.pushPending then local q=f.entities[f.pushPending];q.at.x=q.at.x+0.4;q.speed=0.3;f.pushPending=nil end
        for _,obj in pairs(f.entities)do if obj.ambient and obj.kind=='vehicle' and obj.speed and obj.speed>0 then obj.at.x=obj.at.x+obj.speed*ms/1000 end;if obj.ambient and obj.light and f.now>700 then obj.light=false;obj.speed=2 end;if obj.drivePending then obj.speed=0;obj.drivePending=nil end;if obj.tuningPending then obj.tuningItem=obj.tuningPending;obj.tuningPending=nil end end
        if f.waitHook then f.waitHook(ms)end
        coroutine.yield()
    end
    e.GetEntityCoords=function(h)return E(h).at end
    e.GetEntityHeading=function()return 25 end
    e.PlayerPedId=function()return 1 end
    e.GetGroundZFor_3dCoord=function(x,y,z)if (f.case=='K2' or f.case=='K3' or f.case=='QA.EXTRA.VEHICLE.WATER') and math.abs(x)>=6 then return true,7 end;return true,10 end
    e.DoesEntityExist=function(h)return f.entities[h]~=nil end
    e.IsEntityAVehicle=function(h)return E(h).kind=='vehicle'end
    e.IsEntityAnObject=function(h)return E(h).kind=='object'end
    e.IsEntityAttached=function(h)return E(h).attached==true end
    e.GetEntityCollisionDisabled=function(h)return E(h).collisionDisabled==true end
    e.GetEntityForwardVector=function(h)return {x=E(h).heading==180 and -1 or 1,y=0,z=0}end
    e.IsEntityTouchingEntity=function(a,b)return f.contact and f.contact.car==a and f.contact.target==b or false end
    e.IsEntityAPed=function(h)return E(h).kind=='ped'end
    e.IsPedAPlayer=function(h)return E(h).player==true end
    e.GetEntityModel=function(h)return E(h).key end
    e.NetworkGetEntityIsNetworked=function(h)return E(h).net==true end
    e.IsEntityAMissionEntity=function(h)return E(h).mission==true end
    e.IsVehicleStoppedAtTrafficLights=function(h)return E(h).light==true end
    e.IsPedInAnyVehicle=function()return false end
    e.GetGamePool=function(pool)
        local kind=({CPed='ped',CVehicle='vehicle',CObject='object'})[pool]
        assert(kind);local out={}
        for h,v in pairs(f.entities) do if v.kind==kind then out[#out+1]=h end end
        return out
    end
    e.GetModelKey=function(n)assert(n=='lowline' or n=='prop_bench_01a');return n=='lowline' and 0x123456789ABA0012 or 0x9988776655443322 end
    local verified={['0xAB8A9425D879B1C4']=true,['0x123456789ABA0012']=true,['0x09F52475B7518AE5']=true,['0x70D54E4D43616BCB']=true,['0x10D323D555AC74DB']=true,['0xCA0D7CD291657C2A']=true,['0x22E9AE3CD4DC5EFF']=true,['0x30034415462A23E1']=true,['0xA12D0ADFB58E0BC1']=true,['0x3B0670BEA7102573']=true,['0xA2D98D0BFF75BABB']=true,['0x1D8B67FC5923E749']=true,['0x9988776655443322']=true}
    e.IsModelValid=function(k)return verified[k]==true end
    e.IsModelAnObject=function(k)return k=='0x9988776655443322' end
    e.GetModelDimensions=function(k,a,b)assert(a=='vector-pointer' and b=='vector-pointer');if k=='0x9988776655443322' then return {x=-0.7,y=-0.4,z=0},{x=0.7,y=0.4,z=1} end;assert(k=='0x123456789ABA0012');return {x=-1,y=-2,z=-0.5},{x=1,y=2,z=1} end
    e.HasModelLoaded=function(k)return f.loaded~=false end
    e.RequestModel=function(k)f.requests=f.requests+1 end
    e.SetModelAsNoLongerNeeded=function()f.releases=f.releases+1 end
    local function spawn(k,x,y,z,kind)
        f.seq=f.seq+1;local h=f.seq;f.entities[h]={kind=kind,key=tonumber(k),at={x=x,y=y,z=z}};f.created[#f.created+1]=h
        if f.spawnHook then f.spawnHook(h,kind)end
        return h
    end
    e.CreateVehicle=function(k,x,y,z,heading,plate)local h=spawn(k,x,y,z,'vehicle');local x=E(h);x.heading=heading;x.plate=plate;x.lock=1;x.body=1;x.engine=1;x.engineRunning=false;x.dirt=0;x.roof=0;x.gear=0;x.siren=false;x.sirenAudio=false;x.alarm=false;x.door={};x.broken={};x.tyre={};x.window={};x.tuningItem=11;x.fuelCapacity=60;x.fuelLevel=18;return h end
    e.CreateObject=function(k,x,y,z,net,host,dynamic)assert(k=='0x9988776655443322' and net==false and host==false and dynamic==true);return spawn(k,x,y,z,'object')end
    e.DeleteObject=function(h)assert(E(h).kind=='object' and not E(h).net and not E(h).attached);f.deleted[#f.deleted+1]=h;f.entities[h]=nil end
    e.CreatePed=function(t,k,x,y,z,heading,net,host)assert(net==false and host==false);return spawn(k,x,y,z,'ped')end
    e.DeleteVehicle=function(h)assert(not E(h).net and not E(h).driver and not E(h).passengers);f.deleted[#f.deleted+1]=h;f.entities[h]=nil end
    e.DeletePed=function(h)assert(h~=1 and not E(h).player and not E(h).net);f.deleted[#f.deleted+1]=h;for _,v in pairs(f.entities)do if v.driver==h then v.driver=nil end;if v.passenger==h then v.passenger=nil end end;f.entities[h]=nil end
    e.GetDriverSeatIndex=function(h)assert(E(h).kind=='vehicle');return -1 end
    e.GetPedInVehicleSeat=function(h,seat)if seat==-1 then return E(h).driver or 0 elseif seat==0 then return E(h).passenger or 0 end;return 0 end
    e.GetVehicleNumberOfPassengers=function(h)return E(h).passengers or (E(h).passenger and 1 or 0) end
    e.GetVehicleMaxNumberOfPassengers=function()return 3 end
    e.IsVehicleSeatFree=function(h,seat)return e.GetPedInVehicleSeat(h,seat)==0 end
    e.GetVehiclePedIsIn=function(h,b)return E(h).veh or 0 end
    e.SetPedIntoVehicle=function(ph,vh,seat)assert(seat==-1 and ph~=1);E(ph).veh=vh;E(vh).driver=ph;record('seat') end
    e.FreezeEntityPosition=function(h,b)assert(h~=1);E(h).frozen=b;if b then E(h).speed=0 end;record('freeze')end
    e.SetVehicleDoorsLocked=function(h,v)assert((v==1 or v==2) and h~=1);E(h).lock=v;record('lock-'..v)end
    e.GetVehicleDoorLockStatus=function(h)return E(h).lock end
    e.TaskEnterVehicle=function(ph,vh,timeout,seat,speed,flag)
        assert(ph~=1 and (seat==-1 or seat==0) and (timeout==12000 or timeout==10000) and speed==1.0 and flag==1)
        if seat==-1 then E(vh).driver=ph else E(vh).passenger=ph end;E(ph).veh=vh;record('natural-enter')
    end
    e.TaskLeaveAnyVehicle=function(ph,a,b)assert(ph~=1 and a==0 and b==0)
        local vh=E(ph).veh;assert(vh);if E(vh).driver==ph then E(vh).driver=nil end;if E(vh).passenger==ph then E(vh).passenger=nil end
        E(ph).veh=nil;record('natural-exit')
    end
    e.ClearPedTasks=function(ph,a,b)assert(ph~=1 and a==false and b==false);record('clear-task')end
    e.OverrideVehicleMaxSpeed=function(h,max)assert(E(h).kind=='vehicle' and max==2.0);record('cap')end
    e.TaskVehicleDriveToCoord=function(ph,vh,dest,sp,a,b,style,stop,rest)
        assert(ph~=1 and E(vh).driver==ph and sp==2.0 and a==0 and b==0 and style==786603 and stop==4.0 and rest==-1.0)
        assert(not E(vh).frozen,'a frozen car must never count as a driving stimulus')
        if f.case=='V6' or f.case=='X1' then E(vh).passDirection=dest.x>E(vh).at.x and 1 or -1;E(vh).speed=2;record('drive-passing')
        elseif f.case=='V14' or f.case=='X2' or f.case=='X7' or f.case=='QA.EXTRA.VEHICLE.VELOCITY-COLLISION' then
            local target=f.created[2];local q=E(target);assert(not q.frozen,'target must remain unfrozen during collision')
            E(vh).at={x=q.at.x-2,y=q.at.y,z=q.at.z};E(vh).speed=1.5;f.contact={car=vh,target=target};f.pushPending=target;record('drive-contact')
        else E(vh).at={x=dest.x-3,y=dest.y,z=dest.z};E(vh).speed=1.5;E(vh).drivePending=true;record('drive')end
    end
    e.GetEntitySpeed=function(h)return E(h).speed or 0 end
    e.IsVehicleStopped=function(h)return e.GetEntitySpeed(h)<0.2 end
    e.IsEntityFrozen=function(h)return E(h).frozen==true end
    e.IsEntityInWater=function(h)return E(h).kind=='vehicle' end
    e.GetWaterHeightNoWaves=function(at)return math.abs(at.x)>=6,10 end
    e.GetWaterHeight=function(at)return true,10+((f.now%800)/800)*0.1 end
    e.GetEntityRotation=function(h,order)assert(order==2);return {x=f.now%100/100,y=f.now%160/160,z=0}end
    e.IsThisModelABike=function(k)return k==0x70D54E4D43616BCB or k==0x10D323D555AC74DB end
    e.IsThisModelABicycle=function(k)return k==0x70D54E4D43616BCB end
    e.IsThisModelABoat=function(k)return k==0x91657C2A or k==0xD4DC5EFF end
    e.IsThisModelAPlane=function(k)return k==0xA12D0ADFB58E0BC1 end
    local function mech(h)assert(h~=1 and E(h).kind=='vehicle' and not E(h).net and not E(h).driver and E(h).frozen==true);return E(h)end
    e.GetVehicleTuning=function(h)local x=E(h);return {model=('0x%016X'):format(x.key),kit=1,pending=x.tuningPending~=nil,slots={{hash=9,item=x.tuningItem,options={11,12,13}}},linkedOnly={13}}end
    e.GetVehicleTuningSlot=function(h,slot)assert(slot==9);return E(h).tuningItem end
    e.SetVehicleTuningPart=function(h,slot,item)assert(slot==9 and item==12);mech(h).tuningPending=item;record('tuning');return true end
    e.SetVehicleDoorOpen=function(h,i,a,b)assert((i==0 or i==4 or i==5) and a==false and b==false);mech(h).door[i]=0.7;record('panel-open-'..i)end
    e.SetVehicleDoorShut=function(h,i,b)assert(b==false);mech(h).door[i]=0;record('panel-shut-'..i)end
    e.GetVehicleDoorAngleRatio=function(h,i)return E(h).door[i] or 0 end
    e.IsVehicleDoorBroken=function(h,i)return E(h).broken[i]==true end
    e.SetVehicleDoorBroken=function(h,i,destroy)assert(i==0 and destroy==true);mech(h).broken[i]=true;record('door-break')end
    e.SetVehicleSiren=function(h,on)mech(h).siren=on;record('siren-'..tostring(on))end
    e.SetSirenWithNoDriver=function(h,on)mech(h).sirenAudio=on;record('siren-audio-'..tostring(on))end
    e.IsVehicleSirenOn=function(h)return E(h).siren end
    e.IsVehicleSirenAudioOn=function(h)return E(h).sirenAudio end
    e.SetVehicleEngineOn=function(h,on,a,b)assert(a==true and b==false);mech(h).engineRunning=on;record('engine-'..tostring(on))end
    e.GetIsVehicleEngineRunning=function(h)return E(h).engineRunning end
    e.GetVehicleBodyHealth=function(h)return E(h).body end
    e.GetVehicleEngineHealth=function(h)return E(h).engine end
    e.SetVehicleBodyHealth=function(h,w)assert(w==0.65);mech(h).body=w;record('body')end
    e.SetVehicleEngineHealth=function(h,w)assert(w==0.70);mech(h).engine=w;record('engine-health')end
    e.IsEntityOnFire=function(h)return false end
    e.IsEntityDead=function(h)return false end
    e.SetVehicleTyreBurst=function(h,i,b,damage)assert(i==0 and b==false and damage==1000);mech(h).tyre[i]=true;record('tyre')end
    e.IsVehicleTyreBurst=function(h,i,b)assert(b==false);return E(h).tyre[i]==true end
    e.RemoveVehicleWindow=function(h,i)assert(i==0);mech(h).window[i]=false;record('window')end
    e.IsVehicleWindowIntact=function(h,i)return E(h).window[i]~=false end
    e.SetVehicleFixed=function(h)local x=mech(h);x.body=1;x.engine=1;x.tyre={};record('repair')end
    e.IsVehicleAConvertible=function(h,b)assert(b==false);return E(h).key==0x30034415462A23E1 end
    e.GetConvertibleRoofState=function(h)return E(h).roof end
    e.LowerConvertibleRoof=function(h,b)assert(b==false);mech(h).roof=2;record('roof-down')end
    e.RaiseConvertibleRoof=function(h,b)assert(b==false);mech(h).roof=0;record('roof-up')end
    e.SetVehicleAlarm=function(h,b)local x=mech(h);if not b then x.alarm=false else x.armed=true end;record('alarm-arm-'..tostring(b))end
    e.StartVehicleAlarm=function(h)local x=mech(h);assert(x.armed);x.alarm=true;record('alarm-start')end
    e.IsVehicleAlarmActivated=function(h)return E(h).alarm end
    e.SetVehicleDirtLevel=function(h,w)assert(w==0 or w==0.85);mech(h).dirt=w;record('dirt-'..w)end
    e.GetVehicleDirtLevel=function(h)return E(h).dirt end
    e.GetVehicleFuelState=function(h)local x=E(h);return {capacity=x.fuelCapacity,level=x.fuelLevel,fraction=x.fuelLevel/x.fuelCapacity}end
    e.GetVehicleFuelLevel=function(h)return E(h).fuelLevel end
    e.SetVehicleFuelLevel=function(h,w)local x=mech(h);if w<0 or w>x.fuelCapacity then return false end;x.fuelLevel=w;record('fuel-litres-'..w);return true end
    e.SetVehicleFuelFraction=function(h,w)local x=mech(h);if w<0 or w>1 then return false end;x.fuelLevel=w*x.fuelCapacity;record('fuel-fraction-'..w);return true end
    e.ControlLandingGear=function(h,order)assert(order==0 or order==3);mech(h).gear=order;record('gear-'..order)end
    e.GetLandingGearState=function(h)return E(h).gear end
    e.Citizen={PointerValueEntity=function()return 'entity-pointer' end,PointerValueVector=function()return 'vector-pointer' end}
    e.GetVehicleTrailerVehicle=function(h,pointer)assert(pointer=='entity-pointer');local r=E(h).tow;return r~=nil,r or 0 end
    e.IsVehicleAttachedToTrailer=function(h)return E(h).tow~=nil end
    e.AttachVehicleToTrailer=function(th,rh,tolerance)assert(tolerance==10 and mech(th).key==0xA2D98D0BFF75BABB and mech(rh).key==0x1D8B67FC5923E749);mech(th).tow=rh;record('hitch')end
    e.DetachVehicleFromTrailer=function(th)mech(th).tow=nil;record('unhitch')end
    e.SetBlockingOfNonTemporaryEvents=function(h,b)assert(h~=1 and b);record('block-ped')end
    e.GetEntityAlpha=function(h)return E(h).alpha or 255 end
    e.IsEntityVisible=function(h)return E(h).visible~=false end
    e.IsEntityOnScreen=function(h)return E(h).screen~=false end
    e.GetVehicleNumberPlateText=function(h)return E(h).plate end
    e.SetVehicleNumberPlateText=function(h,v)E(h).plate=v;record('plate');return true end
    e.SetVehicleSignText=function(h,v)assert(v=='17' and E(h).kind=='vehicle');E(h).pendingSign=v;E(h).signAt=f.now;record('sign');return true end
    e.SetVehicleLivery=function(h,livery)local x=E(h);assert(livery==0x7D06B144 and x.pendingSign=='17' and f.now-x.signAt>=400);x.sign=x.pendingSign;x.plate=x.sign..x.plate:sub(3);record('livery')end
    e.GetVehicleSignText=function(h)return E(h).sign end
    e.CreateWorldMarker=function(kind,x,y,z,rx,ry,rz,sx,sy,sz,colour,alpha)
        f.seq=f.seq+1;f.markers[f.seq]={kind=kind,at={x=x,y=y,z=z},rot=rx,alpha=alpha,colour=colour};record('marker+');return f.seq
    end
    e.DeleteWorldMarker=function(h)assert(f.markers[h]);f.markers[h]=nil;record('marker-');return true end
    e.vector3=function(x,y,z)return {x=x,y=y,z=z}end
    e.BlipAddForCoords=function(s,p)assert(s==1234 or s==0x811F9939);f.seq=f.seq+1;f.blips[f.seq]={at=p};return f.seq end
    e.DoesBlipExist=function(h)return f.blips[h]~=nil end
    e.GetBlipCoords=function(h)local q=f.blips[h];return q.ped and E(q.ped).at or q.at end
    e.BlipAddForEntity=function(style,ph,modifier,a,b,c)
        assert((style==1234 or style==0x811F9939) and ph~=1 and modifier==0xEA2BE367 and a==0 and b.x==0 and b.y==0 and b.z==0 and c==true)
        f.seq=f.seq+1;f.blips[f.seq]={ped=ph};return f.seq
    end
    e.IsBlipAttachedToAnyEntity=function(h)return f.blips[h] and f.blips[h].ped~=nil end
    e.SetEntityCoords=function(h,pos,a,b,c,d)assert(h~=1 and not a and not b and not c and d==false);E(h).at=pos end
    e.SetBlipCoords=function(h,p)f.blips[h].at=p;return true end
    e.SetBlipCustomName=function(h,n)f.blips[h].name=n;return true end
    e.SetBlipDescription=function(h,d,i)f.blips[h].desc=d;return true end
    e.SetBlipIconScale=function(h,scale)f.blips[h].scale=scale;return true end
    e.SetBlipInLegend=function(h,b)f.blips[h].legend=b;return true end
    e.ClearBlip=function(h)assert(f.blips[h]);f.blips[h]=nil;return true end
    if overrides then overrides(f,e)end
    local ctx={mode='local-visual',env=e,config={blipStyle=1234,allowDriving=true},
        isCurrent=function()return not f.cancel end,
        registerCleanup=function(fn)f.cleanup=fn end,
        track=function(h,kind)f.track=h;return true end,
        report=function(msg,stage,status,metrics)f.reports[#f.reports+1]={msg=msg,stage=stage,status=status,metrics=metrics};assert(status~='PASS')end}
    f.ctx=ctx;f.e=e
    function f.start(id)
        f.case=id
        if id=='T1' or id=='T2' or id=='T5' then
            f.entities[6]={kind='vehicle',key=0x123456789ABA0012,at={x=10,y=0,z=10},ambient=true,speed=id=='T1' and 2 or 0,light=id=='T5',driver=id=='T2' and nil or 7}
            if id=='T2' then f.entities[6].driver=nil else f.entities[7]={kind='ped',key=0x09F52475B7518AE5,at={x=10,y=0,z=10},ambient=true,veh=6}end
            if f.trafficHook then f.trafficHook()end
        end
        f.thread=coroutine.create(function()f.result,f.why=QAVehicleAdapters.run(id,ctx)end)
        return f
    end
    function f.tick(n)
        for i=1,(n or 1)do if coroutine.status(f.thread)~='dead' then
            local ok,r=coroutine.resume(f.thread);assert(ok,r)
        end end
        return f
    end
    function f.stop()
        f.cancel=true;if f.cleanup then f.cleanup()end;f.tick(5);return f
    end
    return f
end

for id,meta in pairs(QAVehicleAdapters.byId)do
    check(meta.coverage=='PARTIAL',id..' never falsely marked full')
    local t=fixture().start(id).tick((id=='V6' or id=='X1') and 180 or 35)
    local last=t.reports[#t.reports]
    if not(last and last.status=='INCONCLUSIVE')then print(id,t.result,t.why,last and last.msg)end
    check(last and last.status=='INCONCLUSIVE' and (last.stage=='PLAYBACK' or (meta.adapter=='traffic' and last.stage=='READBACK')),id..' real preparation entry point')
    check(t.track and t.entities[t.track],id..' tracks real existing target')
    t.stop()
    if meta.adapter=='traffic' then check(#t.created==0 and #t.deleted==0 and t.entities[6]~=nil,id..' read-only never mutates ambient traffic')
    else check(next(t.markers)==nil and next(t.blips)==nil and next(t.entities)==1 and next(t.entities,1)==nil,id..' cleans only fixtures')end
end
local denied=fixture();denied.ctx.mode='public-observer';denied.start('V10').tick()
check(denied.result==false and #denied.created==0,'public blocked before native')
local remote=fixture();remote.ctx.mode='remote-visual';remote.start('V10').tick()
check(remote.result==false and not remote.cleanup,'remote blocked')
local missing=fixture(function(f,e)e.FreezeEntityPosition=nil end).start('V10').tick()
check(missing.result==false and #missing.created==0 and missing.why:find('FreezeEntityPosition'),'missing native blocks')
local occupied=fixture(function(f,e)f.entities[8]={kind='vehicle',key=999,at={x=6.2,y=0,z=10}} end).start('V10').tick()
check(occupied.result==false and #occupied.deleted==0 and #occupied.created==0,'ambient vehicle untouched')
local busy=fixture(function(f,e)e.IsPedInAnyVehicle=function()return true end end).start('V10').tick()
check(busy.result==false and #busy.created==0,'viewer on foot required')
local wrong=fixture(function(f,e)f.spawnHook=function(h,kind)if kind=='vehicle' then f.entities[h].key=999 end end end).start('V10').tick()
check(not wrong.result and #wrong.logs==0 and #wrong.deleted==0,'wrong identity never mutated')
local net=fixture(function(f,e)f.spawnHook=function(h,kind)if kind=='vehicle' then f.entities[h].net=true end end end).start('V10').tick()
check(not net.result and #net.logs==0 and #net.deleted==0,'shared handle never mutated')
local changed=fixture().start('V10').tick(3)
local vid=changed.created[1];changed.entities[vid].net=true;changed.tick(5)
check(changed.result==false and changed.entities[vid]~=nil and #changed.deleted==1,'became shared: preserves vehicle and deletes local fixture NPC')
local foreign=fixture().start('V10').tick(3)
local fid=foreign.created[1];foreign.entities[fid].driver=1;foreign.tick(5)
check(foreign.result==false and foreign.entities[fid]~=nil and foreign.entities[1]~=nil,'foreign occupant retained')
local passenger=fixture().start('V10').tick(2)
passenger.entities[passenger.created[1]].passengers=1;passenger.stop()
check(passenger.entities[passenger.created[1]]~=nil,'foreign passenger on cleanup preserved')
local cancelled=fixture(function(f,e)
    local real=e.CreateVehicle
    e.CreateVehicle=function(...)coroutine.yield();return real(...) end
end).start('V10').tick()
cancelled.stop()
check(#cancelled.deleted==1 and #cancelled.created==1 and cancelled.entities[cancelled.created[1]]==nil,'late spawn cleaned after cancellation')
local cold=fixture(function(f,e)f.loaded=false end).start('V10').tick(2)
cold.stop()
check(cold.requests==1 and cold.releases==1 and #cold.created==0,'cancelled model claim released')
local failedLoad=fixture(function(f,e)f.loaded=false end).start('V10').tick(130)
check(failedLoad.result==false and failedLoad.why:find('timed out') and failedLoad.releases==1,'model timeout cleanup')
local badPlate=fixture(function(f,e)e.SetVehicleNumberPlateText=function()return false end end).start('QA.EXTRA.VEHICLE.SIGN-PLATE').tick(5)
check(badPlate.result==false and #badPlate.deleted==1 and badPlate.why:find('Plate update refused'),'plate rejection cleanup')
local markerFail=fixture(function(f,e)
    local base=e.CreateWorldMarker;local i=0
    e.CreateWorldMarker=function(...)i=i+1;if i==2 then return false,'unsupported' end;return base(...)end
end).start('QA.CLIENT.MARKER.TYPES').tick(4)
check(markerFail.result==false and next(markerFail.markers)==nil,'partial marker failure rollback')
local noStyle=fixture();noStyle.ctx.config={blipStyle=0};noStyle.start('QA.CLIENT.BLIP.COORDS').tick()
check(noStyle.result==false and next(noStyle.blips)==nil,'unknown style not guessed')
local blipWrong=fixture(function(f,e)e.SetBlipCoords=function()return false end end).start('QA.CLIENT.BLIP.COORDS').tick(2)
check(blipWrong.result==false and next(blipWrong.blips)==nil,'blip coordinate failure cleanup')
for _,id in ipairs({'V2','V3','K4','X3'})do
  local t=fixture().start(id).tick();check(t.result==false and t.why==QAVehicleAdapters.blocked[id] and #t.created==0,id..' explicit unverified requirement')
end
local driveDenied=fixture();driveDenied.ctx.config.allowDriving=false;driveDenied.start('V5').tick()
check(driveDenied.result==false and #driveDenied.created==0,'moving requires explicit isolated-lab opt-in')
local drive=fixture().start('V5').tick(35)
check(table.concat(drive.logs,','):find('drive,drive',1,true) and not table.concat(drive.logs,','):find('seat'),'drive uses two native legs and not warp')
local dlast=drive.reports[#drive.reports];local seen={}
for _,m in ipairs(dlast.metrics)do seen[m.label]=m.value end
check(dlast.status=='INCONCLUSIVE' and seen['Natural stops']==2 and seen['Direction change']=='observed' and seen['Distance travelled']>10,'two stops, direction change, distance metrics, no false PASS')
for i,r in ipairs(drive.reports)do if i<#drive.reports and r.stage=='PLAYBACK' then check(r.status=='RUNNING','in-progress drive cannot complete automatic suite')end end
drive.stop()
local enter=fixture().start('V1').tick(35)
check(table.concat(enter.logs,','):find('natural-enter',1,true) and table.concat(enter.logs,','):find('natural-exit',1,true) and not table.concat(enter.logs,','):find('seat'),'V1 natural enter exit no warp')
for i,r in ipairs(enter.reports)do if i<#enter.reports and r.stage=='PLAYBACK' then check(r.status=='RUNNING','in-progress enter/exit cannot complete automatic suite')end end
enter.stop()
local enterBlocked=fixture(function(f,e)e.TaskEnterVehicle=function()end end).start('V1').tick(300)
check(enterBlocked.result==false and enterBlocked.why:find('timed out') and #enterBlocked.deleted==2 and not table.concat(enterBlocked.logs,','):find('seat'),'natural timeout does not warp')
local noBrake=fixture(function(f,e)
    local original=e.TaskVehicleDriveToCoord
    e.TaskVehicleDriveToCoord=function(...)
        original(...);local h=f.created[1];f.entities[h].drivePending=nil;f.entities[h].speed=1.5
    end
end).start('V5').tick(300)
check(noBrake.result==false and noBrake.why:find('natural stop') and noBrake.reports[#noBrake.reports].status=='BLOCKED','unfrozen motion without natural braking cannot complete')
local straightOnly=fixture(function(f,e)
    local original=e.TaskVehicleDriveToCoord;local calls=0
    e.TaskVehicleDriveToCoord=function(...)
        original(...);calls=calls+1
        if calls==2 then local h=f.created[1];f.entities[h].at.y=1 end
    end
end).start('V5').tick(300)
check(straightOnly.result==false and straightOnly.why:find('leg 2'),'second directional leg cannot silently count')
local obstructed=fixture(function(f,e)f.entities[8]={kind='vehicle',key=999,at={x=18,y=4,z=10}} end).start('V5').tick()
check(obstructed.result==false and #obstructed.created==0 and #obstructed.deleted==0,'drive corridor preflight rejects ambient vehicle')
local incline=fixture(function(f,e)e.GetGroundZFor_3dCoord=function(x,y,z)return true,y>3 and 10.8 or 10 end end).start('V5').tick()
check(incline.result==false and #incline.created==0,'nonflat route rejected before spawn')
local signed=fixture().start('QA.EXTRA.VEHICLE.SIGN-PLATE').tick(35)
local signedReadback={};for _,m in ipairs(signed.reports[#signed.reports].metrics)do signedReadback[m.label]=m.value end
check(signedReadback['Patrol sign']=='17' and signedReadback['Patrol plate']=='17002','sign before documented livery, exact sign and prefix readback')
signed.stop()
local signBad=fixture(function(f,e)e.GetVehicleSignText=function()return '99' end end).start('QA.EXTRA.VEHICLE.SIGN-PLATE').tick(80)
check(signBad.result==false and signBad.why:find('Patrol sign') and next(signBad.entities)==1 and next(signBad.entities,1)==nil,'wrong sign readback blocks and cleans own vehicle')
local signForeign=fixture(function(f,e)f.waitHook=function(ms)if ms==500 then f.entities[f.created[1]].driver=1 end end end).start('QA.EXTRA.VEHICLE.SIGN-PLATE').tick(5)
check(signForeign.result==false and not table.concat(signForeign.logs,','):find('livery',1,true) and signForeign.entities[signForeign.created[1]]~=nil,'foreign driver before livery prevents mutation/deletion')
local drivingCancel=fixture().start('V5').tick(1)
check(drivingCancel.created[1] and drivingCancel.entities[drivingCancel.created[1]].frozen==false,'in-flight driving fixture')
drivingCancel.stop()
check(next(drivingCancel.entities)==1 and next(drivingCancel.entities,1)==nil,'cancel stops and removes only owned moving fixture')
local countBefore=count
local function latest(t)return t.reports[#t.reports]end
local function values(t)local x={};for _,m in ipairs(latest(t).metrics)do x[m.label]=m.value end;return x end
local function scenario(id,logs)
    local t=fixture().start(id).tick(50)
    check(latest(t).status=='INCONCLUSIVE',id..' local scenario completed without false pass')
    local all=table.concat(t.logs,',')
    for _,l in ipairs(logs)do check(all:find(l,1,true)~=nil,id..' actual native action '..l)end
    for i,r in ipairs(t.reports)do if i<#t.reports and r.stage=='PLAYBACK' then check(r.status=='RUNNING',id..' never terminal during action')end end
    t.stop();return t
end
scenario('D1',{'tuning'});scenario('D2',{'panel-open-0','panel-open-4','panel-open-5'});scenario('D3',{'lock-2','lock-1'})
scenario('D7',{'siren-true','siren-audio-true','siren-false'});scenario('D8',{'engine-true','engine-false'});scenario('D10',{'body','engine-health'})
scenario('D11',{'door-break'});scenario('D12',{'tyre','window'});scenario('D15',{'roof-down','roof-up'});scenario('D16',{'alarm-start','alarm-arm-false'});scenario('D17',{'dirt-0.85','dirt-0'})
scenario('QA.EXT.TRAINER.VEHICLE.REPAIR',{'tyre','repair'});scenario('K5',{'gear-3','gear-0'});scenario('V13',{'hitch','unhitch'});scenario('K1',{'drive,drive','natural-enter'})
scenario('QA.EXTRA.VEHICLE.MOTORBIKE',{'drive,drive','natural-enter'});local water=fixture().start('K2').tick(35)
check(values(water)['Water contact samples']==10 and not water.entities[water.created[1]].frozen,'actual unfrozen water sample evidence');water.stop()
local badEngine=fixture(function(f,e)e.GetIsVehicleEngineRunning=function()return false end end).start('D8').tick(80)
check(badEngine.result==false and badEngine.why:find('transition not observed'),'engine request without transition blocks')
local badRoof=fixture(function(f,e)e.IsVehicleAConvertible=function()return false end end).start('D15').tick(20)
check(badRoof.result==false and not table.concat(badRoof.logs,','):find('roof-down'),'incompatible model never gets roof action')
local badTuning=fixture(function(f,e)e.SetVehicleTuningPart=function()return true end end).start('D1').tick(100)
check(badTuning.result==false and badTuning.why:find('did not settle'),'queued setter acceptance is not tuning proof')
local badGear=fixture(function(f,e)e.ControlLandingGear=function()end end).start('K5').tick(100)
check(badGear.result==false and badGear.why:find('transition not observed'),'aircraft without confirmed moving gear does not count')
local wrongBike=fixture(function(f,e)e.IsThisModelABike=function()return false end end).start('K1').tick()
check(wrongBike.result==false and #wrongBike.created==0,'bike native class mismatch blocks pre-spawn')
local shallow=fixture(function(f,e)e.GetGroundZFor_3dCoord=function()return true,9.5 end end).start('K2').tick()
check(shallow.result==false and #shallow.created==0,'shallow water cannot create boat')
local dry=fixture(function(f,e)e.GetWaterHeightNoWaves=function()return false,0 end end).start('K2').tick()
check(dry.result==false and #dry.created==0,'no water means no model spawn on land')
local frozen=fixture(function(f,e)local fn=e.FreezeEntityPosition;e.FreezeEntityPosition=function(h,b)fn(h,true)end end).start('K2').tick(5)
check(frozen.result==false and frozen.why:find('unfrozen'),'frozen boat cannot count as buoyancy')
local noWet=fixture(function(f,e)e.IsEntityInWater=function()return false end end).start('K2').tick(20)
check(noWet.result==false and noWet.why:find('No actual water contact'),'water surface only without contact is blocked')
local deniedTow=fixture();deniedTow.ctx.config.allowDriving=false;deniedTow.start('V13').tick()
check(deniedTow.result==false and #deniedTow.created==0,'ordinary grant cannot initiate tow')
local towFail=fixture(function(f,e)e.AttachVehicleToTrailer=function()end end).start('V13').tick(80)
check(towFail.result==false and towFail.why:find('did not attach') and #towFail.deleted==2,'real trailer link required, failed pair cleaned')
local towForeign=fixture(function(f,e)e.AttachVehicleToTrailer=function(a,b,r)f.entities[a].tow=99 end end).start('V13').tick(5)
check(towForeign.result==false and #towForeign.deleted==0 and not table.concat(towForeign.logs,','):find('unhitch'),'unexpected foreign hitch preserved; no detach or vehicle mutation')
local towCancel=fixture().start('V13').tick(1)
check(towCancel.entities[towCancel.created[1]].tow==towCancel.created[2],'hitch active at cancellation');towCancel.stop()
check(#towCancel.deleted==2 and table.concat(towCancel.logs,','):find('unhitch'),'cancel releases exact hitch before own entity cleanup')
print('wave2 vehicle scenarios: '..(count-countBefore)..' additional action/negative assertions')
local wave3Before=count
local fuel=fixture().start('D18').tick(35)
local fv=values(fuel);check(fv['Quarter tank litres']==15 and fv['Three-quarter tank litres']==45 and fv['Restored litres']==18 and fv['Tank capacity']==60,'D18 exact litres, fraction, and restoration')
check(fv['Invalid ranges']=='rejected unchanged','D18 invalid range no mutation');fuel.stop()
local fuelBad=fixture(function(f,e)e.SetVehicleFuelFraction=function()return true end end).start('D18').tick(80)
check(fuelBad.result==false and fuelBad.why:find('not observed'),'setter acceptance without fuel state transition not counted')
local inconsistent=fixture(function(f,e)e.GetVehicleFuelLevel=function()return 999 end end).start('D18').tick(6)
check(inconsistent.result==false and inconsistent.why:find('inconsistent'),'independent fuel readback inconsistency blocks')
local rejectedInvalid=fixture(function(f,e)local original=e.SetVehicleFuelLevel;e.SetVehicleFuelLevel=function(h,w)if w<0 then return true end;return original(h,w)end end).start('D18').tick(10)
check(rejectedInvalid.result==false and rejectedInvalid.why:find('Invalid fuel range'),'invalid range wrongly accepted blocks')
local t1=fixture().start('T1').tick(30);check(values(t1)['Maximum displacement']>=1 and #t1.created==0 and #t1.deleted==0,'T1 actual observed local movement')
local t2=fixture().start('T2').tick(30);check(values(t2)['Empty stationary residency']=='observed','T2 stationary empty vehicle sampled')
local t5=fixture().start('T5').tick(40);check(values(t5)['Traffic light stop/release']=='observed','T5 exact stopped-at-light to moving observation')
local sharedTraffic=fixture(function(f,e)f.trafficHook=function()f.entities[6].net=true end end).start('T1').tick(20)
check(sharedTraffic.result==false and #sharedTraffic.created==0 and #sharedTraffic.deleted==0,'shared traffic not misclassified or changed')
local playerTraffic=fixture(function(f,e)f.trafficHook=function()f.entities[7].player=true end end).start('T1').tick(20)
check(playerTraffic.result==false and #playerTraffic.deleted==0,'player driver excluded from ambient readback')
local missionTraffic=fixture(function(f,e)f.trafficHook=function()f.entities[6].mission=true end end).start('T2').tick(20)
check(missionTraffic.result==false and #missionTraffic.deleted==0,'script mission vehicle excluded')
local changedTraffic=fixture(function(f,e)f.waitHook=function()f.entities[6].key=0x22 end end).start('T1').tick(10)
check(changedTraffic.result==false and changedTraffic.why:find('identity'),'traffic handle identity changed blocks continuity')
local falseLight=fixture(function(f,e)f.waitHook=function()f.entities[6].light=true;f.entities[6].speed=0 end end).start('T5').tick(80)
check(falseLight.result==false and falseLight.why:find('not observed'),'traffic light getter stuck true does not count')
print('wave3 A fuel/traffic tests: '..(count-wave3Before)..' additional action/negative assertions')
local wave3B=count
local propContact=fixture().start('X7').tick(35);local pm=values(propContact)
check(pm['Exact pair touching']=='observed' and pm['Target forward displacement']>=0.39 and pm['Driver peak velocity']>0.2,'X7 exact prop contact and actual unfrozen movement evidence')
check(propContact.entities[propContact.created[2]].kind=='object','X7 target is exact dynamic local prop');propContact.stop()
local carContact=fixture().start('V14').tick(35);local cm=values(carContact)
check(cm['Target forward displacement']>=0.39 and cm['Exact pair touching']=='observed' and carContact.entities[carContact.created[2]].kind=='vehicle','V14 exact local parked car push and motion');carContact.stop()
local noTouch=fixture(function(f,e)e.IsEntityTouchingEntity=function()return false end end).start('X7').tick(30)
check(noTouch.result==false and noTouch.why:find('before exact pair contact'),'generic target movement is not exact pair collision evidence')
local noDisplace=fixture(function(f,e)local original=e.TaskVehicleDriveToCoord;e.TaskVehicleDriveToCoord=function(...)original(...);f.pushPending=nil end end).start('X7').tick(100)
check(noDisplace.result==false and noDisplace.why:find('no observed forward'),'exact contact without displacement not a push result')
local badBounds=fixture(function(f,e)e.GetModelDimensions=function()return nil,nil end end).start('X7').tick(10)
check(badBounds.result==false and #badBounds.created==0,'model dimensions gate physical scene before spawn')
local deniedContact=fixture();deniedContact.ctx.config.allowDriving=false;deniedContact.start('X7').tick()
check(deniedContact.result==false and #deniedContact.created==0,'ordinary grant refuses physical contact fixture')
local occupiedCorridor=fixture(function(f,e)f.entities[8]={kind='vehicle',key=0x44,at={x=17,y=0,z=10}} end).start('X7').tick(20)
check(occupiedCorridor.result==false and occupiedCorridor.entities[8]~=nil and not table.concat(occupiedCorridor.logs,','):find('drive-contact'),'foreign car in route prevents collision action')
local preTouch=fixture(function(f,e)e.IsEntityTouchingEntity=function()return true end end).start('X7').tick(20)
check(preTouch.result==false and preTouch.why:find('already touching') and not table.concat(preTouch.logs,','):find('drive-contact'),'pre-touching pair cannot count as driven contact')
local wrongForward=fixture(function(f,e)e.GetEntityForwardVector=function()return {x=-1,y=0,z=0}end end).start('X7').tick(15)
check(wrongForward.result==false and wrongForward.why:find('approaches viewer'),'actual forward direction toward viewer blocks route')
local targetShared=fixture(function(f,e)f.waitHook=function()if f.contact then f.entities[f.contact.target].net=true end end end).start('X7').tick(20)
check(targetShared.result==false and targetShared.entities[targetShared.created[2]]~=nil and not targetShared.entities[targetShared.created[2]].frozen,'late shared target remains untouched by stop/cleanup')
local contactCancel=fixture().start('X7').tick(1)
check(contactCancel.contact~=nil,'driver action in flight at cancellation');contactCancel.stop();check(#contactCancel.deleted==3,'cancel stops owned moving car and releases owned target/driver')
print('wave3 B contact tests: '..(count-wave3B)..' additional action/negative assertions')
local beforeC=count
local pass=fixture().start('V6').tick(180);local pv=values(pass)
check(pv['Relative order before']<=-10 and pv['Relative order after']>=1.5 and pv['Both drivers moving samples']>=5,'V6 actual relative-order crossing with simultaneous motion')
check(pv['Driver A path']>=5 and pv['Driver B path']>=5,'V6 both exact actors move in opposite lanes')
pass.stop();check(#pass.deleted==4,'V6 owned pair and own drivers cleaned')
local stationary=fixture(function(f,e)local original=e.TaskVehicleDriveToCoord;e.TaskVehicleDriveToCoord=function(ph,vh,...)if vh==f.created[2]then return end;original(ph,vh,...)end end).start('V6').tick(220)
check(stationary.result==false,'V6 no relative crossing when second actor does not move')
local crossing=fixture(function(f,e)f.waitHook=function()if f.entities[f.created[1]] and f.entities[f.created[1]].passDirection then f.entities[f.created[1]].at.y=5 end end end).start('V6').tick(20)
check(crossing.result==false and crossing.why:find('left its separated lane'),'V6 unsafe lane crossing refused')
local passForeign=fixture(function(f,e)f.waitHook=function()local h=f.created[2];if h and f.entities[h] and f.entities[h].passDirection then f.entities[h].net=true end end end).start('V6').tick(20)
check(passForeign.result==false and passForeign.entities[passForeign.created[2]] and not passForeign.entities[passForeign.created[2]].frozen,'V6 late shared car unchanged by cleanup')
local deniedPass=fixture();deniedPass.ctx.config.allowDriving=false;deniedPass.start('V6').tick();check(deniedPass.result==false and #deniedPass.created==0,'V6 no ordinary grant')
local falseOpposite=fixture(function(f,e)e.GetEntityForwardVector=function()return{x=1,y=0,z=0}end end).start('V6').tick(20)
check(falseOpposite.result==false and falseOpposite.why:find('opposite lane') and not table.concat(falseOpposite.logs,','):find('drive-passing'),'V6 second vehicle orientation preflight')
print('wave3 C passing tests: '..(count-beforeC)..' additional assertions')
local beforeDual=count
local dual=fixture().start('X1').tick(120);local dv=values(dual)
check(dv['Exact dual-car contact']=='observed' and dv['Both drivers moving samples']>=5,'X1 exact physical pair only after simultaneous motion')
check(dv['Driver A path']>=1 and dv['Driver B path']>=1,'X1 measured prior movement both exact drivers')
check(dv['A / B contact speeds']=='0.00 / 0.00','X1 samples actual stopped contact speeds, not commanded speed')
dual.stop();check(#dual.deleted==4,'X1 own cars and drivers cleanup')
local noDualContact=fixture(function(f,e)e.IsEntityTouchingEntity=function()return false end end).start('X1').tick(230)
check(noDualContact.result==false and noDualContact.why:find('No exact contact'),'proximity and both movements do not prove contact')
local oneStationary=fixture(function(f,e)local original=e.TaskVehicleDriveToCoord;e.TaskVehicleDriveToCoord=function(ph,vh,...)if vh==f.created[2]then return end;original(ph,vh,...)end
 e.IsEntityTouchingEntity=function()return f.now>=1500 end end).start('X1').tick(200)
check(oneStationary.result==false and oneStationary.why:find('prior simultaneous driven motion'),'X1 stationary target not accepted')
local preContact=fixture(function(f,e)e.IsEntityTouchingEntity=function()return true end end).start('X1').tick(20)
check(preContact.result==false and preContact.why:find('already touching'),'X1 preexisting contact refused')
local foreignDuring=fixture(function(f,e)f.waitHook=function()local h=f.created[2];if h and f.entities[h] and f.entities[h].passDirection then f.entities[h].net=true end end end).start('X1').tick(20)
check(foreignDuring.result==false and foreignDuring.entities[foreignDuring.created[2]] and not foreignDuring.entities[foreignDuring.created[2]].frozen,'X1 shared second actor preserved')
local deniedDual=fixture();deniedDual.ctx.config.allowDriving=false;deniedDual.start('X1').tick()
check(deniedDual.result==false and #deniedDual.created==0,'X1 explicit long lab grant mandatory')
print('wave4 X1 dual driver tests: '..(count-beforeDual)..' assertions')
print('vehicle_spec: '..count..' checks passed')
