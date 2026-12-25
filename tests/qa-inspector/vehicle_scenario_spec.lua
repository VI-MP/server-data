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
        for _,obj in pairs(f.entities)do if obj.drivePending then obj.speed=0;obj.drivePending=nil end end
        if f.waitHook then f.waitHook(ms)end
        coroutine.yield()
    end
    e.GetEntityCoords=function(h)return E(h).at end
    e.GetEntityHeading=function()return 25 end
    e.PlayerPedId=function()return 1 end
    e.GetGroundZFor_3dCoord=function(x,y,z)return true,10 end
    e.DoesEntityExist=function(h)return f.entities[h]~=nil end
    e.IsEntityAVehicle=function(h)return E(h).kind=='vehicle'end
    e.IsEntityAPed=function(h)return E(h).kind=='ped'end
    e.IsPedAPlayer=function(h)return E(h).player==true end
    e.GetEntityModel=function(h)return E(h).key end
    e.NetworkGetEntityIsNetworked=function(h)return E(h).net==true end
    e.IsPedInAnyVehicle=function()return false end
    e.GetGamePool=function(pool)
        local kind=({CPed='ped',CVehicle='vehicle',CObject='object'})[pool]
        assert(kind);local out={}
        for h,v in pairs(f.entities) do if v.kind==kind then out[#out+1]=h end end
        return out
    end
    e.GetModelKey=function(n)assert(n=='lowline');return 0x123456789ABA0012 end
    e.IsModelValid=function(k)return k=='0xAB8A9425D879B1C4' or k=='0x123456789ABA0012' or k=='0x09F52475B7518AE5'end
    e.HasModelLoaded=function(k)return f.loaded~=false end
    e.RequestModel=function(k)f.requests=f.requests+1 end
    e.SetModelAsNoLongerNeeded=function()f.releases=f.releases+1 end
    local function spawn(k,x,y,z,kind)
        f.seq=f.seq+1;local h=f.seq;f.entities[h]={kind=kind,key=tonumber(k),at={x=x,y=y,z=z}};f.created[#f.created+1]=h
        if f.spawnHook then f.spawnHook(h,kind)end
        return h
    end
    e.CreateVehicle=function(k,x,y,z,heading,plate)local h=spawn(k,x,y,z,'vehicle');E(h).plate=plate;return h end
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
    e.SetVehicleDoorsLocked=function(h,v)assert(v==1 and h~=1);record('unlock')end
    e.TaskEnterVehicle=function(ph,vh,timeout,seat,speed,flag)
        assert(ph~=1 and (seat==-1 or seat==0) and timeout==12000 and speed==1.0 and flag==1)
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
        E(vh).at={x=dest.x-3,y=dest.y,z=dest.z};E(vh).speed=1.5;E(vh).drivePending=true;record('drive')
    end
    e.GetEntitySpeed=function(h)return E(h).speed or 0 end
    e.IsVehicleStopped=function(h)return e.GetEntitySpeed(h)<0.2 end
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
    local t=fixture().start(id).tick(35)
    local last=t.reports[#t.reports]
    if not(last and last.status=='INCONCLUSIVE')then print(id,t.result,t.why,last and last.msg)end
    check(last and last.status=='INCONCLUSIVE' and last.stage=='PLAYBACK',id..' real preparation entry point')
    check(t.track and t.entities[t.track],id..' tracks real existing target')
    t.stop()
    check(next(t.markers)==nil and next(t.blips)==nil and next(t.entities)==1 and next(t.entities,1)==nil,id..' cleans only fixtures')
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
for _,id in ipairs({'V2','V3','K1','X7'})do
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
print('vehicle_spec: '..count..' checks passed')
