-- Inspector-bound private vehicle receiver. Read-only; no pool scans, setters,
-- actor commands, source claims, or public mode. Own VI:MP CLIENT-API and
-- vimp-qa-state-adapters/vehicle_adapters getter contracts.
QAVehicleObserver={}
local Q=QAVehicleObserver
local function num(v,lo,hi)return type(v)=='number' and v==v and v>=lo and v<=hi end
local function integer(v,lo,hi)return num(v,lo,hi) and v%1==0 end
local function bool(v)return type(v)=='boolean' and v~=nil end
local function point(v)return v and num(v.x,-100000,100000) and num(v.y,-100000,100000) and num(v.z,-100000,100000)end
local function pos(v)return{x=v.x,y=v.y,z=v.z}end
local function distance(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)end
local function round(n)return math.floor(n*100+.5)/100 end
local function field(label,native,kind,args,lo,hi)
    return {label=label,native=native,kind=kind,args=args or {},lo=lo,hi=hi}
end
local function b(label,native,...)return field(label,native,'b',{...})end
local function n(label,native,lo,hi,...)return field(label,native,'n',{...},lo,hi)end
local function ind(prefix,native,kind,lo,hi)
    local out={};for i=0,5 do out[#out+1]=field(prefix..i,native,kind,{i},lo,hi)end;return out
end
local doors=ind('Door angle ','GetVehicleDoorAngleRatio','n',0,1.2)
local broken=ind('Broken door ','IsVehicleDoorBroken','b')
local tyres,windows={},{}
for i=0,5 do tyres[#tyres+1]=b('Burst tyre '..i,'IsVehicleTyreBurst',i,false);windows[#windows+1]=b('Intact window '..i,'IsVehicleWindowIntact',i)end
for _,x in ipairs(windows)do tyres[#tyres+1]=x end
local health={n('Body health','GetVehicleBodyHealth',0,1.2),n('Engine health','GetVehicleEngineHealth',0,1.2)}
local wreck={health[1],health[2],b('Dead','IsEntityDead'),b('On fire','IsEntityOnFire')}
local cases={
  V1={access=true,expected='entry-exit'},V4={access=true,expected='exit'},V7={access=true,expected='passenger'},V9={access=true,expected='exit'},V5={motion=true,expected='driving'},
  V10={access=true,motion=true,expected='parked'},V13={tow=true},K1={modelClass='IsThisModelABicycle',motion=true},
  K2={modelClass='IsThisModelABoat',low32=true,fields={b('In water','IsEntityInWater')},motion=true},
  K4={modelClass='IsThisModelAHeli',fields={b('In air','IsEntityInAir')},motion=true},
  K5={modelClass='IsThisModelAPlane',fields={n('Landing gear','GetLandingGearState',0,4),b('In air','IsEntityInAir')},motion=true},
  K7={modelClass='IsThisModelATrain',low32=true,motion=true},
  D2={fields=doors,threshold=.2},D3={fields={n('Door lock state','GetVehicleDoorLockStatus',0,20)}},
  D7={fields={b('Siren active','IsVehicleSirenOn'),b('Siren audio state','IsVehicleSirenAudioOn')}},
  D8={fields={b('Engine running','GetIsVehicleEngineRunning')}},
  D10={fields=health,threshold=.02},D11={fields=broken},
  D12={fields=tyres},D13={fields=wreck,threshold=.02,retain=true,expected='wreck'},D14={fields={b('On fire','IsEntityOnFire')},retain=true,expected='fire'},
  D15={fields={n('Roof state','GetConvertibleRoofState',0,4294967295)},convertible=true},
  D16={fields={b('Alarm active','IsVehicleAlarmActivated')}},
  D17={fields={n('Dirt level','GetVehicleDirtLevel',0,1.2)},threshold=.05},
  ['QA.EXTRA.VEHICLE.NATURAL-ACCESS']={access=true,fields=doors,threshold=.2,expected='entry-exit'},
  ['QA.EXTRA.VEHICLE.TOW']={tow=true},
  ['QA.EXTRA.VEHICLE.MOTORBIKE']={modelClass='IsThisModelABike',motion=true},
  ['QA.EXTRA.VEHICLE.WATER']={modelClass='IsThisModelABoat',low32=true,fields={b('In water','IsEntityInWater')},motion=true},
  ['QA.EXTRA.VEHICLE.AIR']={modelClass='IsThisModelAPlane',fields={b('In air','IsEntityInAir'),n('Landing gear','GetLandingGearState',0,4)},motion=true},
  ['QA.EXTRA.VEHICLE.TRAIN']={modelClass='IsThisModelATrain',low32=true,motion=true},
}
function Q.supports(id)return cases[id]~=nil end
function Q.private(mode)return mode=='local-visual' or mode=='remote-visual' end
local base={'GetGameTimer','DoesEntityExist','IsEntityAVehicle','GetEntityModel','NetworkGetEntityIsNetworked',
  'NetworkGetNetworkIdFromEntity','NetworkGetEntityFromNetworkId','GetVehiclePedIsIn','GetDriverSeatIndex',
  'GetVehicleMaxNumberOfPassengers','GetPedInVehicleSeat','GetEntityCoords','GetEntitySpeed'}
function Q.capable(id,e)
    local c=cases[id];if not c then return false end
    for _,v in ipairs(base)do if type(e[v])~='function' then return false end end
    for _,f in ipairs(c.fields or {})do if type(e[f.native])~='function' then return false end end
    if c.modelClass and type(e[c.modelClass])~='function' then return false end
    if c.convertible and type(e.IsVehicleAConvertible)~='function' then return false end
    if c.tow and (type(e.GetVehicleTrailerVehicle)~='function' or type(e.IsVehicleAttachedToTrailer)~='function' or
      type(e.Citizen)~='table' or type(e.Citizen.PointerValueEntity)~='function')then return false end
    return true
end
local function identity(e,h)
    if not integer(h,1,2147483647) or e.DoesEntityExist(h)~=true or e.IsEntityAVehicle(h)~=true or e.NetworkGetEntityIsNetworked(h)~=true then return nil end
    local net,model=e.NetworkGetNetworkIdFromEntity(h),e.GetEntityModel(h)
    if not integer(net,1,65535) or math.type(model)~='integer' or model==0 or e.NetworkGetEntityFromNetworkId(net)~=h then return nil end
    return {h=h,net=net,model=model}
end
local function same(a,b)return a and b and a.h==b.h and a.net==b.net and a.model==b.model end
local function seat(e,h,ped)
    local ds,count=e.GetDriverSeatIndex(h),e.GetVehicleMaxNumberOfPassengers(h)
    if not integer(ds,-1,31) or not integer(count,0,32) then return nil end
    local occupied,seatIndex=0,nil
    local function check(s)
        local x=e.GetPedInVehicleSeat(h,s)
        if not integer(x,0,2147483647) then return false end
        if x==ped then occupied=occupied+1;seatIndex=s end
        return true
    end
    if not check(ds)then return nil end
    for i=0,count-1 do if i~=ds and not check(i)then return nil end end
    if occupied==0 then return nil,ds,true end
    if occupied~=1 then return nil end
    return seatIndex,ds,true
end
function Q.new(id)
    local c=assert(cases[id]);return{caseId=id,c=c,samples=0,vehicleSamples=0,path=0,peak=0,gap=0,changes={},fields={},
      entered=0,exited=0,driver=0,passenger=0,stops=0,towTransitions=0,source='not collected'}
end
local function sample(ms,m,e,ped)
    local c=m.c
    if not integer(ms,0,12000) or m.samples>=256 or m.last and (ms<=m.last or ms-m.last>10000)then return false,'Invalid sample cadence' end
    if m.last then m.gap=math.max(m.gap,ms-m.last)else m.first=ms end
    local h=e.GetVehiclePedIsIn(ped,false)
    if not integer(h,0,2147483647) then return false,'Actor seat lookup unavailable' end
    local idx,driver
    if h~=0 then
        local i=identity(e,h);if not i then return false,'Actor vehicle is not a verified shared entity' end
        if m.identity and not same(m.identity,i)then return false,'Vehicle identity changed; no continuity claim' end
        idx,driver=seat(e,h,ped);if idx==nil then return false,'Exact actor seat relation not confirmed' end
        if not m.identity then
            if c.modelClass then local key=c.low32 and (i.model&0xffffffff) or i.model;if e[c.modelClass](key)~=true then return false,'Vehicle model class does not match this case' end end
            if c.convertible and e.IsVehicleAConvertible(h,false)~=true then return false,'Vehicle not confirmed convertible' end
            m.identity=i
        end
        if m.previousSeated==false then m.entered=m.entered+1 end
        if idx==driver then m.driver=m.driver+1 else m.passenger=m.passenger+1 end
    elseif m.identity then
        if not (c.access or c.retain)then return false,'Actor left vehicle; no further unrelated readback' end
        -- A previously observed vehicle is retained only with exact identity
        -- and nearby bound actor, never looked up from arbitrary IDs or pools.
        h=m.identity.h
        if not same(m.identity,identity(e,h)) then return false,'Previously observed vehicle lost identity or scope' end
        local previousSeat,_,validSeats=seat(e,h,ped)
        if not validSeats or previousSeat~=nil then return false,'Actor exit not corroborated by exact seats' end
        local pp,vp=e.GetEntityCoords(ped,false),e.GetEntityCoords(h,false)
        if not point(pp) or not point(vp) or distance(pp,vp)>12 then return false,'Actor left retained vehicle range' end
        if m.previousSeated==true then m.exited=m.exited+1 end
    elseif not c.access then return false,'Bound actor must occupy a shared vehicle for this case'
    end
    m.previousSeated=idx~=nil
    if h~=0 then
        local vehiclePos=e.GetEntityCoords(h,false);local speed=e.GetEntitySpeed(h)
        if not point(vehiclePos) or not num(speed,0,1000)then return false,'Vehicle motion readback unavailable' end
        if m.previousPos then
            if idx==nil and speed<.2 and m.previousSpeed<.2 and distance(vehiclePos,m.previousPos)<.05 and m.last then m.parkedMs=(m.parkedMs or 0)+ms-m.last end
            m.path=m.path+distance(vehiclePos,m.previousPos)
            if m.previousSpeed and m.previousSpeed>.5 and speed<.2 then m.stops=m.stops+1 end
        end
        m.previousPos=pos(vehiclePos);m.previousSpeed=speed;m.peak=math.max(m.peak,speed)
        for i,f in ipairs(c.fields or {})do
            local x=e[f.native](h,table.unpack(f.args))
            if f.kind=='b' and not bool(x) or f.kind=='n' and not num(x,f.lo,f.hi)then return false,'Required vehicle readback unavailable: '..f.label end
            local a=m.fields[i]
            if not a then m.fields[i]={first=x,last=x,changes=0,min=x,max=x}
            else
                local change=f.kind=='b' and x~=a.last or f.kind=='n' and math.abs(x-a.last)>(c.threshold or 0)
                if change then a.changes=a.changes+1;a.last=x end
                if f.kind=='n' then a.min=math.min(a.min,x);a.max=math.max(a.max,x)end
                -- Keep latest raw sample separate from stable change baseline.
                a.latest=x
            end
            if f.kind=='b' and x then m.fields[i].seenTrue=true end
        end
        if c.tow then
            local linked,th=e.GetVehicleTrailerVehicle(h,e.Citizen.PointerValueEntity())
            local attached=e.IsVehicleAttachedToTrailer(h)
            if not bool(linked) or not bool(attached) or linked~=attached then return false,'Hitch relationship unavailable or inconsistent' end
            if linked then
                local tr=identity(e,th)
                if not tr or tr.net==m.identity.net then return false,'Trailer shared identity unconfirmed' end
                if m.trailer and not same(m.trailer,tr)then return false,'Trailer identity changed' end
                m.trailer=tr
            elseif th~=0 and th~=nil then return false,'Detached readback contains unexpected trailer' end
            if m.linked~=nil and m.linked~=linked then m.towTransitions=m.towTransitions+1 end
            m.linked=linked;m.towSeen=m.towSeen or linked
        end
        -- Verify the same identity again after all getters; no publish on swap.
        if not same(m.identity,identity(e,h))then return false,'Vehicle identity changed during sample' end
        if idx~=nil then local after=seat(e,h,ped);if after~=idx or e.GetVehiclePedIsIn(ped,false)~=h then return false,'Actor seat changed during sample' end else if e.GetVehiclePedIsIn(ped,false)~=0 then return false,'Actor re-entered during sample' end end
        m.vehicleSamples=m.vehicleSamples+1
    end
    m.last=ms;m.samples=m.samples+1;return true
end
function Q.sample(m,ms,e,ped)
    local ok,a,b=pcall(sample,ms,m,e,ped)
    if not ok then return false,'Vehicle native read failed; no result certified' end
    return a,b
end
function Q.report(m)
    local c=m.c
    local out={}
    local function add(label,value,unit)if #out<8 then out[#out+1]={label=label,value=type(value)=='number' and round(value) or tostring(value),unit=unit or ''}end end
    add('Receiver samples',m.vehicleSamples);add('Largest sample gap',m.gap,'ms');add('Source comparison','not collected')
    if c.access then add('Exact actor enters / exits',m.entered..' / '..m.exited);add('Driver / passenger samples',m.driver..' / '..m.passenger)end
    if c.tow then add('Exact linked trailer ever observed',m.towSeen and 'yes' or 'no');add('Hitch state changes',m.towTransitions)end
    local changed=0
    for i,f in ipairs(c.fields or {})do local a=m.fields[i];if a and a.changes>0 then changed=changed+1 end end
    if c.fields then
        add('Changed receiver fields',changed)
        -- Show changed exact field first rather than accidental first slot.
        local function show(changes)
            for i,f in ipairs(c.fields)do local a=m.fields[i]
                if a and (a.changes>0)==changes and #out<8 then
                    local latest=a.latest;if latest==nil then latest=a.last end
                    add(f.label,tostring(a.first)..' → '..tostring(latest)..' ('..a.changes..')')
                end
            end
        end
        show(true);show(false)
    end
    if c.motion then add('Receiver path',m.path,'m');add('Peak receiver speed',m.peak,'m/s');add('Stop transitions',m.stops)end
    if not m.last or m.last-m.first<5000 or m.vehicleSamples<10 or m.gap>350 then return 'INCONCLUSIVE','Insufficient identified vehicle samples/cadence; repeat. Source and visual evidence not collected.',out end
    local captured=c.access and (m.entered>0 or m.exited>0) or c.tow and m.towTransitions>0 or c.fields and changed>0 or c.motion and m.path>=1 and m.peak>.2
    if c.expected=='entry-exit' then captured=m.entered>0 and m.exited>0
    elseif c.expected=='exit' then captured=m.exited>0
    elseif c.expected=='passenger' then captured=m.passenger>0 and (m.entered>0 or m.exited>0)
    elseif c.expected=='parked' then captured=m.exited>0 and (m.parkedMs or 0)>=1000
    elseif c.expected=='driving' then captured=m.path>=2 and m.peak>.5 and m.stops>0
    elseif c.expected=='wreck' then captured=m.fields[3] and m.fields[3].seenTrue==true
    elseif c.expected=='fire' then captured=m.fields[1] and m.fields[1].seenTrue==true end
    if not captured then return 'INCONCLUSIVE','Intended transition not observed; repeat with actor performing the case. Receiver only, no source/visual certificate.',out end
    return 'INCONCLUSIVE','Vehicle receiver state/action sampled. Compare independent owner/source reports and video; not certified synchronization.',out
end
