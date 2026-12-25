-- VI:MP QA Inspector: owned, local visual preparation only. Copyright VI:MP QA authors.
-- Native contracts: CLIENT-API.md (VI:MP snapshot 8ad6933...), SDK luals/client/vimp.lua,
-- tools/vimp_api_docs.json and client/natives_fivem.inc. No invented model keys or hashes.
-- Public and remote grants cannot activate these fixtures.
QAVehicleAdapters = {}
local Q=QAVehicleAdapters

Q.byId={
    V1={adapter='natural',coverage='PARTIAL',detail='Native natural enter and exit on an owned stationary vehicle, seat readback; remote animation not certified.'},
    V4={adapter='natural',coverage='PARTIAL',detail='Native stationary exit with seat readback; moving-car jump remains a separate controlled case.'},
    V5={adapter='drive',coverage='PARTIAL',detail='Two bounded low-speed driving legs with direction change and natural stopping readbacks; drifts, handbrake and burnouts remain separate.'},
    V7={adapter='passenger',coverage='PARTIAL',detail='Natural passenger-seat entry and exit, with exact index readback on our stationary fixture; two-game test still required.'},
    V9={adapter='natural',coverage='PARTIAL',detail='Native stationary driver exit; rolling after egress requires additional controlled motion.'},
    V10={adapter='parked',coverage='PARTIAL',detail='Spawned owned parked vehicle; measure local stationary speed, not network persistence.'},
    W13={adapter='parked',coverage='PARTIAL',detail='Script-created stationary vehicle and pedestrian; not shared entity replication.'},
    ['QA.EXTRA.NPC.SEAT']={adapter='seat',coverage='PARTIAL',detail='Resource-owned local NPC placement into documented driver seat with readback; no shared occupant relationship proof.'},
    ['QA.EXTRA.VEHICLE.NATURAL-ACCESS']={adapter='natural',coverage='PARTIAL',detail='Native entry/exit with no warp fallback; natural animation requires real visual review and two-game observations.'},
    ['QA.EXTRA.VEHICLE.SIGN-PLATE']={adapter='plate',coverage='PARTIAL',detail='Own lowline: initial/updated plate and documented patrol sign/livery with sign and plate-prefix readbacks; remote late join remains separate.'},
    ['QA.CLIENT.MARKER.TYPES']={adapter='markers',coverage='PARTIAL',detail='Three documented marker types with varying colour/alpha/rotation; visual review required, no pixel verifier.'},
    ['QA.CLIENT.MARKER.LIFECYCLE']={adapter='marker-life',coverage='PARTIAL',detail='Owned marker create/delete/recreate; no capacity flooding or restart of other resources.'},
    ['QA.CLIENT.BLIP.COORDS']={adapter='blip',coverage='PARTIAL',detail='A local named coordinate blip, move/readback/remove; valid style hash must be supplied in trusted fixture config. Map pixels not certified.'},
    ['QA.CLIENT.BLIP.STYLE']={adapter='blip-style',coverage='PARTIAL',detail='Local UTF-8 label, icon scale, legend registration with readback acceptance; map visibility and foreign handle negative case remain separate.'},
}
local reasons={
    V2='Simultaneous seat contention requires two real consenting actors and authoritative seat reports.',
    V3='Natural jacking semantics need verified task-flag definitions and two consenting test actors.',
    V6='Passing another player fast requires two consenting actors and an isolated road circuit.',
    V8='Passenger shooting is a separate multi-actor combat test, not a local parked preview.',
    V11='Owner disconnect needs two game clients, server leases and isolated fixture entities.',
    V12='Two game clients plus controlled network impairment and logs; not local playback.',
    V13='Requires verified tow-capable vehicle/trailer pair and hook/release task contract.',
    V14='Requires real actor and isolated collision area; no ambient or foreign vehicle mutation.',
    K1='Requires source-verified bicycle/motorbike model keys and natural leaning/wheelie actor sequence.',
    K2='Requires source-verified boat and water scene; verify wake with live visuals.',
    K3='Requires source-verified watercraft classes/model keys and an isolated water scene.',
    K4='Requires verified helicopter model, launch area and flight pilot.',
    K5='Requires verified plane, runway, and piloting/gear/flap sequence.',
    K6='Requires consenting test actor and verified aircraft/parachute task sequence.',
    K7='Requires verified train track/rolling stock and known spawn/occupant semantics; not normal vehicle creation.',
    K8='Requires compatible hydraulic/special model and confirmed mechanism contract.',
    X1='Two real players and a bounded, isolated collision track; no public collision stimulus.',
    X2='Two consenting actors and tracked fixture vehicles; never target parked ambient cars.',
    X3='Consenting test actor and controlled nonlethal collision stimulus in private lab.',
    X4='WorldSync-owned test NPC and server identity observer required; never target ambient NPCs.',
    X5='Two real consenting actors required.',
    X6='Two real consenting actors and known owned vehicle; needs passenger/standing physics observation.',
    X7='Requires verified prop and isolated contact track; generic collision getter does not identify pair.',
    X8='Requires private lab explosion fixture and verified participants/prop ownership.',
    ['QA.EXTRA.VEHICLE.MOTORBIKE']='Verified bike keys and class-specific actions required.',
    ['QA.EXTRA.VEHICLE.WATER']='Verified watercraft/terrain fixtures required.',
    ['QA.EXTRA.VEHICLE.AIR']='Verified aircraft/terrain and natural flight actions required.',
    ['QA.EXTRA.VEHICLE.TRAIN']='Verified train compositional/track fixtures plus real observers required.',
    ['QA.EXTRA.VEHICLE.TOW']='Requires verified tow-capable model/trailer pair and hook/release signatures.',
    ['QA.EXTRA.VEHICLE.PARKED-HANDOVER']='Requires server migration/late join real runner; local stationary preview cannot prove it.',
    ['QA.EXTRA.VEHICLE.VELOCITY-COLLISION']='Needs controlled two-game contact scene with measured convergence.',
    ['QA.EXTRA.VEHICLE.DENSITY-MIX']='Requires multiple approved classes, isolated server, and measured entity generation/ownership.',
    ['QA.CLIENT.BLIP.ENTITY']='BlipAddForEntity ABI is listed, but extra parameters meaning not verified in local API docs. Do not guess.',
}
Q.blocked=reasons

local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function integer(x) return finite(x) and x%1==0 end
local function handle(x) return integer(x) and x>0 and x<=2147483647 end
local function point(v) return v and finite(v.x) and finite(v.y) and finite(v.z) end
local function d2(a,b) if not point(a) or not point(b) then return math.huge end; return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 end
local function key(v)
    if type(v)=='string' and v:match('^0[xX][0-9a-fA-F]+$') and #v<=18 then
        local digits=v:sub(3):upper():gsub('^0+','')
        if digits=='' then return nil end
        return ('0'):rep(16-#digits)..digits
    end
    if math.type(v)=='integer' and v~=0 then return ('%016X'):format(v) end
end
local function modelKey(v)
    local k=key(v); if not k then return nil end
    return '0x'..k
end
local function bad(reason) error({qa_reason=reason},0) end
local function getReason(e) return type(e)=='table' and e.qa_reason or 'Native/adapter failed; inspect client diagnostics.' end
local function time(env) local n=env.GetGameTimer();if not integer(n) then bad('game timer unavailable') end;return n end
local function elapsed(e,a) return (time(e)-a)&0xffffffff end
local function requireFns(env,names)
    for _,n in ipairs(names) do if type(env[n])~='function' then bad('Capability unavailable: '..n) end end
end
local function metric(metrics,label,value,unit)
    metrics[#metrics+1]={label=label,value=value,unit=unit or ''}
end
local function report(ctx,text,stage,status,metrics)
    if ctx.isCurrent() then ctx.report(text,stage,status,metrics or {}) end
end
local function still(ctx)
    if not ctx.isCurrent() then bad('Selection cancelled') end
end

-- Resource-owned handle ledger created before any native can yield. The inspector's
-- release callback MUST call cleanup. A late asynchronous result is independently
-- disposed after it is returned; a cancelled state may never publish a result.
local function ledger(ctx,e)
    local s={closed=false,peds={},vehicles={},markers={},blips={},claims={},cleanupProblems=0}
    local function localEntity(ent,kind)
        local h=ent.handle
        if not handle(h) or e.DoesEntityExist(h)~=true then return false end
        if kind=='ped' and (e.IsEntityAPed(h)~=true or e.IsPedAPlayer(h)~=false or h==e.PlayerPedId()) then return false end
        if kind=='vehicle' and e.IsEntityAVehicle(h)~=true then return false end
        return key(e.GetEntityModel(h))==ent.key and e.NetworkGetEntityIsNetworked(h)==false
    end
    s.localEntity=localEntity
    local function deleteEntity(ent,kind)
        local ok,own=pcall(localEntity,ent,kind)
        if not ok or not own then s.cleanupProblems=s.cleanupProblems+1;return false end
        if kind=='vehicle' then
            -- Never delete a vehicle occupied by a foreign ped. Since our NPCs
            -- are deleted first, any remaining occupancy must be treated as foreign.
            local good,empty=pcall(function()
                local driver=e.GetDriverSeatIndex(ent.handle)
                return integer(driver) and e.GetPedInVehicleSeat(ent.handle,driver)==0 and e.GetVehicleNumberOfPassengers(ent.handle)==0
            end)
            if not good or not empty then s.cleanupProblems=s.cleanupProblems+1;return false end
        end
        local removed=pcall(kind=='ped' and e.DeletePed or e.DeleteVehicle,ent.handle)
        if not removed then s.cleanupProblems=s.cleanupProblems+1 end
        return removed
    end
    local function releaseClaim(c)
        if not c.released and c.requested then
            c.released=true
            local ok=pcall(e.SetModelAsNoLongerNeeded,c.key)
            if not ok then s.cleanupProblems=s.cleanupProblems+1 end
        end
    end
    function s.cleanup()
        if s.closed then return end;s.closed=true
        for _,c in ipairs(s.claims)do releaseClaim(c)end
        for _,b in ipairs(s.blips)do
            if not b.deleted then
                b.deleted=true
                local ok,present=pcall(e.DoesBlipExist,b.handle)
                if ok and present==true then pcall(e.ClearBlip,b.handle) end
            end
        end
        for _,m in ipairs(s.markers)do
            if not m.deleted then m.deleted=true;pcall(e.DeleteWorldMarker,m.handle) end
        end
        -- Stop only our own in-flight native scenario. If the vehicle became
        -- shared/foreign or seats changed, leave it untouched and preserve safety.
        if s.moving then
            local ok,own=pcall(localEntity,s.moving,'vehicle')
            if ok and own then
                local good,driver,passengers=pcall(function()
                    local h=s.moving.handle
                    return e.GetPedInVehicleSeat(h,e.GetDriverSeatIndex(h)),e.GetVehicleNumberOfPassengers(h)
                end)
                if good and passengers==0 then
                    for _,p in ipairs(s.peds)do
                        local checked,owns=pcall(localEntity,p,'ped')
                        if p.handle==driver and checked and owns then
                            pcall(e.ClearPedTasks,p.handle,false,false)
                            pcall(e.FreezeEntityPosition,s.moving.handle,true)
                            break
                        end
                    end
                end
            end
        end
        for _,p in ipairs(s.peds)do deleteEntity(p,'ped')end
        for _,v in ipairs(s.vehicles)do deleteEntity(v,'vehicle')end
    end
    function s.addEntity(h,expected,kind)
        local ent={handle=h,key=key(expected)}
        if not ent.key then bad('Unverified fixture model identity') end
        local ok,owned=pcall(localEntity,ent,kind)
        if not ok or not owned then bad('Created entity identity or local-only status unconfirmed; do not mutate it') end
        if s.closed or not ctx.isCurrent() then deleteEntity(ent,kind);bad('Selection cancelled after async creation') end
        local list=kind=='ped' and s.peds or s.vehicles
        list[#list+1]=ent
        return ent
    end
    function s.newClaim(k)
        local c={key=k,requested=false};s.claims[#s.claims+1]=c;return c
    end
    s.releaseClaim=releaseClaim
    function s.addMarker(h)
        if not handle(h) then bad('Marker creation refused') end
        local m={handle=h,deleted=false}
        if s.closed or not ctx.isCurrent() then pcall(e.DeleteWorldMarker,h);bad('Selection cancelled') end
        s.markers[#s.markers+1]=m;return m
    end
    function s.deleteMarker(m)
        if m.deleted then return end
        if e.DeleteWorldMarker(m.handle)~=true then bad('Marker deletion refused')end
        m.deleted=true
    end
    function s.addBlip(h)
        if not handle(h) then bad('Blip creation refused') end
        local b={handle=h,deleted=false};s.blips[#s.blips+1]=b
        if s.closed or not ctx.isCurrent() then if e.DoesBlipExist(h)==true then e.ClearBlip(h) end;bad('Selection cancelled') end
        return b
    end
    ctx.registerCleanup(s.cleanup)
    return s
end

local function loadModel(ctx,e,s,k,metrics,label)
    still(ctx)
    if e.IsModelValid(k)~=true then bad('Fixture model is not valid in this build') end
    local c=s.newClaim(k);local start=time(e)
    if e.HasModelLoaded(k)~=true then
        c.requested=true;e.RequestModel(k)
        while e.HasModelLoaded(k)~=true do
            still(ctx);if elapsed(e,start)>=6000 then bad('Fixture model load timed out') end;e.Wait(50)
        end
    end
    still(ctx);metric(metrics,label,elapsed(e,start),'ms');return c
end
local function ground(e,p,x,y)
    local ok,z=e.GetGroundZFor_3dCoord(x,y,p.z+1.5)
    if ok~=true or not finite(z) or math.abs(z-p.z)>1.5 then bad('Fixture needs a nearby flat area') end
    return {x=x,y=y,z=z+0.05}
end
local function nearbyClear(e,at,exclude,radius)
    for _,pool in ipairs({'CPed','CVehicle','CObject'}) do
        local list=e.GetGamePool(pool)
        if type(list)~='table' then bad('Local entity pool unavailable') end
        for _,h in ipairs(list)do
            if handle(h) and not exclude[h] and e.DoesEntityExist(h)==true then
                local q=e.GetEntityCoords(h,false)
                if not point(q) then bad('Nearby entity position unavailable')end
                if d2(q,at)<radius*radius then bad('Fixture blocked: clear area required; existing entities are untouched.') end
            end
        end
    end
end
local modelPed='0x09F52475B7518AE5' -- verified visible in VI:MP QA v0.5.2 game log
local functions={
    vehicle={'GetGameTimer','Wait','PlayerPedId','DoesEntityExist','GetEntityCoords','GetGroundZFor_3dCoord','GetEntityHeading',
        'IsPedInAnyVehicle','GetGamePool','IsModelValid','HasModelLoaded','RequestModel','SetModelAsNoLongerNeeded','GetModelKey',
        'CreateVehicle','DeleteVehicle','IsEntityAVehicle','GetEntityModel','NetworkGetEntityIsNetworked',
        'GetDriverSeatIndex','GetPedInVehicleSeat','GetVehicleNumberOfPassengers','IsVehicleSeatFree','GetEntitySpeed','IsVehicleStopped',
        'FreezeEntityPosition','IsEntityVisible','GetEntityAlpha','IsEntityOnScreen',
        'CreatePed','DeletePed','IsEntityAPed','IsPedAPlayer','SetBlockingOfNonTemporaryEvents'},
    markers={'GetGameTimer','Wait','PlayerPedId','GetEntityCoords','GetGroundZFor_3dCoord','GetEntityHeading',
        'CreateWorldMarker','DeleteWorldMarker'},
    blips={'GetGameTimer','Wait','PlayerPedId','GetEntityCoords','vector3','BlipAddForCoords','DoesBlipExist',
        'GetBlipCoords','SetBlipCoords','SetBlipCustomName','ClearBlip'},
}
local function playerOrigin(e)
    local player=e.PlayerPedId();if not handle(player) then bad('Viewer unavailable')end
    local p=e.GetEntityCoords(player,false);if not point(p) then bad('Viewer position unavailable')end
    return p,player
end
local function visible(e,h)
    local alpha=e.GetEntityAlpha(h);return e.IsEntityVisible(h)==true and finite(alpha) and alpha>0 and e.IsEntityOnScreen(h)==true
end
local function waitUntil(ctx,e,ms,fn)
    local at=time(e)
    repeat still(ctx);if fn() then return true end;e.Wait(50) until elapsed(e,at)>=ms
    return false
end

-- We can create a stationary vehicle in the private lab because CreateVehicle has
-- no network id until driven. It has no true 'isNetwork' boolean; always verify
-- local identity after creation. Freeze prevents traffic-like movement. Existing
-- traffic never gets selected or modified. Placement uses heading and a flat area.
local function runVehicle(id,ctx,e,s,metrics)
    requireFns(e,functions.vehicle)
    if id.adapter=='seat' then requireFns(e,{'SetPedIntoVehicle','GetVehiclePedIsIn'}) end
    local natural=id.adapter=='natural' or id.adapter=='passenger' or id.adapter=='drive'
    if natural then requireFns(e,{'TaskEnterVehicle','TaskLeaveAnyVehicle','ClearPedTasks','GetVehiclePedIsIn','SetVehicleDoorsLocked'}) end
    if id.adapter=='passenger' then requireFns(e,{'GetVehicleMaxNumberOfPassengers'}) end
    if id.adapter=='drive' then
        if not ctx.config or ctx.config.allowDriving~=true then bad('Moving-vehicle demo requires an explicit grant-suite for the isolated loopback lab')end
        requireFns(e,{'TaskVehicleDriveToCoord','OverrideVehicleMaxSpeed','vector3'})
    end
    if id.adapter=='plate' then requireFns(e,{'GetVehicleNumberPlateText','SetVehicleNumberPlateText','SetVehicleSignText','GetVehicleSignText','SetVehicleLivery'}) end
    local p,v=playerOrigin(e)
    if e.IsPedInAnyVehicle(v,false)~=false then bad('Viewer must be on foot')end
    local heading=e.GetEntityHeading(v);if not finite(heading) then bad('Viewer heading unavailable')end
    -- In private lab only, pick two nearby placements with ground checks. The
    -- fixture is frozen; its driver placement does not request movement.
    local carAt=ground(e,p,p.x+6,p.y);local npcAt=ground(e,p,p.x+3,p.y+1.5)
    local route=nil
    if id.adapter=='drive' then
        route={ground(e,p,p.x+16,p.y),ground(e,p,p.x+19,p.y+8)}
        local prev=carAt
        for _,dest in ipairs(route) do
            local dx,dy=dest.x-prev.x,dest.y-prev.y
            local steps=math.ceil(math.sqrt(dx*dx+dy*dy)/1.5)
            for i=0,steps do
                local q=ground(e,p,prev.x+dx*i/steps,prev.y+dy*i/steps)
                -- Flat, empty corridor; never move/clear an ambient entity.
                if math.abs(q.z-carAt.z)>0.4 then bad('Drive requires a level, clear private-lab corridor')end
                nearbyClear(e,q,{[v]=true},4.0)
            end
            prev=dest
        end
    end
    nearbyClear(e,carAt,{[v]=true},3.5);nearbyClear(e,npcAt,{[v]=true},1.6)
    local configured=ctx.config and ctx.config.vehicleModel
    if id.adapter=='plate' and configured and configured~='lowline' then bad('Patrol sign case requires the documented lowline model')end
    local model=configured or 'lowline' -- existing documented fixture in VI:MP CLIENT-API.md
    if type(model)~='string' or #model<1 or #model>64 then bad('Fixture vehicle model must be trusted name or 64-bit hex')end
    local raw=key(model) and model or (type(e.GetModelKey)=='function' and e.GetModelKey(model))
    local vehicleKey=modelKey(raw);if not vehicleKey then bad('No verified 64-bit vehicle model key') end
    -- Bind model name to the isolated fixture config; don't use arbitrary GTA V hashes.
    report(ctx,'Loading documented vehicle fixture…','LOADING_MODEL','RUNNING',metrics)
    local claim=loadModel(ctx,e,s,vehicleKey,metrics,'Vehicle model ready')
    local start=time(e)
    report(ctx,'Creating stationary owned vehicle…','CREATING_ACTOR','RUNNING',metrics)
    still(ctx)
    local h=e.CreateVehicle(vehicleKey,carAt.x,carAt.y,carAt.z,heading,id.adapter=='plate' and 'QA001' or nil)
    local car=s.addEntity(h,vehicleKey,'vehicle')
    s.releaseClaim(claim);metric(metrics,'Create vehicle',elapsed(e,start),'ms')
    still(ctx);if not s.localEntity(car,'vehicle') then bad('Vehicle ownership changed')end
    if e.GetPedInVehicleSeat(h,e.GetDriverSeatIndex(h))~=0 or e.GetVehicleNumberOfPassengers(h)~=0 then bad('Vehicle is not empty')end
    e.FreezeEntityPosition(h,true)
    if id.adapter=='plate' then
        local function ownEmpty()
            still(ctx)
            if not s.localEntity(car,'vehicle') or e.GetPedInVehicleSeat(h,e.GetDriverSeatIndex(h))~=0 or e.GetVehicleNumberOfPassengers(h)~=0 then
                bad('Vehicle identity or occupancy changed')
            end
        end
        if not waitUntil(ctx,e,3000,function()ownEmpty();return e.GetVehicleNumberPlateText(h)=='QA001' end) then bad('Initial plate readback unavailable')end
        ownEmpty()
        if e.SetVehicleNumberPlateText(h,'QA002')~=true then bad('Plate update refused')end
        if not waitUntil(ctx,e,3000,function()ownEmpty();return e.GetVehicleNumberPlateText(h)=='QA002' end) then bad('Updated plate readback unavailable')end
        metric(metrics,'Initial plate','QA001');metric(metrics,'Updated plate','QA002')
        -- VI:MP CLIENT-API.md explicitly documents SetVehicleSignText before
        -- fitting 0x7D06B144 on lowline, waiting at least 400 ms before livery.
        -- The plate begins with the sign while keeping its own ending.
        ownEmpty();report(ctx,'Applying documented patrol sign before livery…','PLAYBACK','RUNNING',metrics)
        if e.SetVehicleSignText(h,'17')~=true then bad('Patrol sign request refused')end
        e.Wait(500);ownEmpty()
        e.SetVehicleLivery(h,0x7D06B144)
        local signed=nil
        if not waitUntil(ctx,e,3000,function()
            ownEmpty();local plate=e.GetVehicleNumberPlateText(h)
            if e.GetVehicleSignText(h)=='17' and type(plate)=='string' and plate:sub(1,2)=='17' then signed=plate;return true end
            return false
        end) then bad('Patrol sign and plate prefix readback unavailable')end
        metric(metrics,'Patrol sign','17');metric(metrics,'Patrol plate',signed)

    end
    local pc=loadModel(ctx,e,s,modelPed,metrics,'Ped model ready')
    start=time(e)
    still(ctx)
    local ph=e.CreatePed(4,modelPed,npcAt.x,npcAt.y,npcAt.z,0.0,false,false)
    local actor=s.addEntity(ph,modelPed,'ped')
    s.releaseClaim(pc);metric(metrics,'Create ped',elapsed(e,start),'ms')
    e.SetBlockingOfNonTemporaryEvents(ph,true)
    still(ctx)
    if not s.localEntity(car,'vehicle') or not s.localEntity(actor,'ped') then bad('Fixture identity changed')end
    if not ctx.track(ph,'ped') then bad('Camera did not accept fixture')end
    if not waitUntil(ctx,e,4000,function()return visible(e,h) and s.localEntity(car,'vehicle')end) then bad('Vehicle visibility flags did not become ready')end
    local seat=e.GetDriverSeatIndex(h)
    if not integer(seat) or seat< -1 or seat>31 then bad('Driver index unavailable')end
    local driverSeat=seat
    if id.adapter=='passenger' then
        local max=e.GetVehicleMaxNumberOfPassengers(h)
        if not integer(max) or max<1 then bad('Fixture has no documented passenger seats')end
        seat=nil
        for i=0,math.min(max-1,7) do
            if i~=driverSeat and e.IsVehicleSeatFree(h,i)==true and e.GetPedInVehicleSeat(h,i)==0 then seat=i;break end
        end
        if seat==nil then bad('No free passenger seat confirmed')end
    end
    local function both()
        still(ctx)
        if not s.localEntity(car,'vehicle') or not s.localEntity(actor,'ped') then bad('Fixture identity changed; task aborted') end
        local driver=e.GetPedInVehicleSeat(h,driverSeat)
        if driver~=0 and driver~=ph then bad('Foreign driver detected; task aborted') end
        local passengers=e.GetVehicleNumberOfPassengers(h)
        if not integer(passengers) or passengers<0 or passengers>(id.adapter=='passenger' and 1 or 0) then bad('Unexpected passengers detected')end
        if id.adapter=='passenger' and passengers==1 and e.GetPedInVehicleSeat(h,seat)~=ph then bad('Foreign passenger detected')end
    end
    local function safeTaskCheck()
        both()
        local at=e.GetEntityCoords(h,false)
        if not point(at) or d2(at,p)>24^2 or d2(at,e.GetEntityCoords(v,false))<4^2 then bad('Fixture left bounded scene or approached viewer')end
        nearbyClear(e,at,{[h]=true,[ph]=true,[v]=true},3)
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left fixture range')end
    end
    local seated=false
    if id.adapter=='seat' or natural then
        both()
        if e.IsVehicleSeatFree(h,seat)~=true or e.GetPedInVehicleSeat(h,seat)~=0 then bad('Selected seat not free')end
        local at=time(e)
        if natural then
            -- Verified exact call from VI:MP 257a4ba0 client/animsync.h:244,
            -- own client/vimp.cpp:6651. No warp fallback on a failed task.
            safeTaskCheck()
            e.SetVehicleDoorsLocked(h,1)
            report(ctx,'Native entry in progress; waiting for seat readback…','PLAYBACK','RUNNING',metrics)
            e.TaskEnterVehicle(ph,h,12000,seat,1.0,1)
        else
            e.SetPedIntoVehicle(ph,h,seat)
        end
        if not waitUntil(ctx,e,natural and 12000 or 2000,function()
            safeTaskCheck()
            return e.GetPedInVehicleSeat(h,seat)==ph and e.GetVehiclePedIsIn(ph,false)==h
        end) then
            if natural then both();e.ClearPedTasks(ph,false,false)end
            bad('Seat task timed out; no warp fallback')
        end
        seated=true;metric(metrics,'Seat index',seat);metric(metrics,'Seat readback','matched');metric(metrics,'Entry elapsed',elapsed(e,at),'ms')
        if id.adapter=='drive' then
            -- VI:MP own vimp.cpp uses TaskVehicleDriveToCoord with this verified
            -- argument layout/style; lower speed and exact owned local fixture.
            safeTaskCheck()
            local startPos=e.GetEntityCoords(h,false);local maxSpeed=0;local total=0
            local function driveGuard()
                safeTaskCheck()
                if e.GetPedInVehicleSeat(h,driverSeat)~=ph or e.GetVehiclePedIsIn(ph,false)~=h then bad('Owned driver no longer in fixture')end
                local at=e.GetEntityCoords(h,false);local speed=e.GetEntitySpeed(h)
                if not point(at) or not finite(speed) or speed<0 or speed>3.5 or
                   at.x<p.x+3 or at.x>p.x+22 or at.y<p.y-4 or at.y>p.y+11 then
                    bad('Bounded drive safety envelope exceeded')
                end
                return at,speed
            end
            e.OverrideVehicleMaxSpeed(h,2.0)
            s.moving=car
            e.FreezeEntityPosition(h,false)
            local firstDX,firstDY
            for i,dest in ipairs(route) do
                local before=driveGuard();local peak=0
                report(ctx,'Native driving leg '..i..'/2; waiting for movement and natural stop.','PLAYBACK','RUNNING',metrics)
                e.TaskVehicleDriveToCoord(ph,h,e.vector3(dest.x,dest.y,dest.z),2.0,0,0,786603,4.0,-1.0)
                local reached=waitUntil(ctx,e,7000,function()
                    local pos,sp=driveGuard()
                    peak=math.max(peak,sp);maxSpeed=math.max(maxSpeed,sp)
                    local advance=i==1 and pos.x-before.x>3 or i==2 and pos.y-before.y>2
                    -- No artificial freeze as evidence of braking. Must actually
                    -- move in the leg's intended direction and stop while free.
                    return advance and d2(pos,dest)<5^2 and peak>0.2 and sp<=0.2 and e.IsVehicleStopped(h)==true
                end)
                if not reached then bad('Drive leg '..i..' movement/natural stop readback not achieved')end
                local after=driveGuard();total=total+math.sqrt(d2(after,before))
                if i==1 then
                    local dx,dy=after.x-startPos.x,after.y-startPos.y
                    if math.abs(dy)>math.abs(dx)*0.5 then bad('First drive leg is not predominantly straight')end
                    firstDX,firstDY=dx,dy
                else
                    local dx,dy=after.x-before.x,after.y-before.y
                    local mag=math.sqrt((firstDX^2+firstDY^2)*(dx^2+dy^2))
                    if mag<=0 or (firstDX*dx+firstDY*dy)/mag>0.95 then bad('Direction change readback not achieved')end
                end
            end
            -- Readback has already observed a stop; freeze now only prevents
            -- further motion while the operator inspects the local fixture.
            both();e.ClearPedTasks(ph,false,false);e.FreezeEntityPosition(h,true);s.moving=nil
            metric(metrics,'Peak speed',maxSpeed,'m/s')
            metric(metrics,'Distance travelled',math.floor(total*100)/100,'m')
            metric(metrics,'Direction change','observed');metric(metrics,'Natural stops',2)
        elseif natural then
            e.Wait(1000);safeTaskCheck()
            local atExit=time(e)
            -- Confirmed by VI:MP own autotest client/vimp.cpp:7029.
            report(ctx,'Native stationary exit; waiting for on-foot readback…','PLAYBACK','RUNNING',metrics)
            e.TaskLeaveAnyVehicle(ph,0,0)
            if not waitUntil(ctx,e,6000,function()
                safeTaskCheck();return e.GetPedInVehicleSeat(h,seat)==0 and e.GetVehiclePedIsIn(ph,false)==0
            end) then
                both();e.ClearPedTasks(ph,false,false)
                bad('Natural exit timed out')
            end
            seated=false;metric(metrics,'Exit elapsed',elapsed(e,atExit),'ms');metric(metrics,'Exit readback','on foot')
        end
    end
    still(ctx)
    if not waitUntil(ctx,e,1000,function()local speed=e.GetEntitySpeed(h);return finite(speed) and speed>=0 and speed<=0.2 and e.IsVehicleStopped(h)==true end) then bad('Stationary vehicle readback did not match')end
    local speed=e.GetEntitySpeed(h)
    metric(metrics,'Stationary speed',speed,'m/s');metric(metrics,'Vehicle flags','visible')
    report(ctx,'LOCAL PREVIEW · '..id.detail,'PLAYBACK','INCONCLUSIVE',metrics)
    while ctx.isCurrent() and not s.closed do
        e.Wait(250)
        if not s.localEntity(car,'vehicle') or not s.localEntity(actor,'ped') then bad('Fixture identity or local-only status changed; stopping without touching foreign entities') end
        local viewer=e.GetEntityCoords(v,false)
        if d2(viewer,p)>9 or e.GetEntitySpeed(h)>0.5 then bad('Viewer left scene or vehicle moved; safely ending fixture')end
        if seated and e.GetPedInVehicleSeat(h,seat)~=ph then bad('Expected seat occupancy changed')end
        if not seated and e.GetPedInVehicleSeat(h,seat)~=0 then bad('Unexpected seat occupancy')end
        both()
    end
end

local function runMarkers(id,ctx,e,s,metrics)
    requireFns(e,functions.markers)
    local p,v=playerOrigin(e)
    local base=ground(e,p,p.x+3,p.y)
    local function make(kind,at,rot,sx,sy,sz,colour,alpha)
        still(ctx);local h,why=e.CreateWorldMarker(kind,at.x,at.y,at.z,rot,0,0,sx,sy,sz,colour,alpha)
        if not handle(h) then bad('Marker refused: '..tostring(why))end
        return s.addMarker(h)
    end
    if id.adapter=='marker-life' then
        local m=make('MARKERTYPE_CYLINDER',base,0,1.2,1.2,0.5,'COLOR_RED',220);metric(metrics,'Create accepted',1)
        e.Wait(700);still(ctx);s.deleteMarker(m);metric(metrics,'Delete accepted',1)
        e.Wait(300);still(ctx)
        make('MARKERTYPE_RING',base,0,1.2,1.2,0.3,'COLOR_BLUE',220);metric(metrics,'Recreate accepted',1)
    else
        local positions={ground(e,p,p.x+3,p.y-2),base,ground(e,p,p.x+3,p.y+2)}
        positions[1].z=positions[1].z+0.75
        make('MARKERTYPE_ARROW',positions[1],180,0.7,0.7,0.7,'COLOR_RED',255)
        make('MARKERTYPE_CYLINDER',positions[2],0,1.2,1.2,0.5,'COLOR_BLUE',220)
        make('MARKERTYPE_RING',positions[3],0,1.3,1.3,0.3,'COLOR_RED',180)
        metric(metrics,'Marker handles accepted',3)
    end
    still(ctx)
    if not ctx.track(v,'ped') then bad('Camera unavailable')end
    report(ctx,'LOCAL PREVIEW · '..id.detail..' Orbit around the viewer to inspect nearby markers.','PLAYBACK','INCONCLUSIVE',metrics)
    while ctx.isCurrent() and not s.closed do
        e.Wait(250);if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left fixture range')end
    end
end

local function runBlip(id,ctx,e,s,metrics)
    requireFns(e,functions.blips)
    if id.adapter=='blip-style' then requireFns(e,{'SetBlipIconScale','SetBlipInLegend','SetBlipDescription'})end
    local conf=ctx.config or {}
    local style=conf.blipStyle
    if not integer(style) or style<=0 or style>0xffffffff then bad('Trusted fixture needs a verified GTA VI blip style hash; no default guessed') end
    local p,v=playerOrigin(e)
    local a=e.vector3(p.x+4,p.y,p.z);local b=e.vector3(p.x+4,p.y+2,p.z)
    still(ctx)
    local h=e.BlipAddForCoords(style,a)
    local own=s.addBlip(h)
    if not waitUntil(ctx,e,1000,function()return e.DoesBlipExist(h)==true end) then bad('Coordinate blip not present')end
    if e.SetBlipCustomName(h,'QA - ubicación')~=true then bad('Blip name refused')end
    if not waitUntil(ctx,e,1000,function()return d2(e.GetBlipCoords(h),a)<0.04 end) then bad('Initial blip coordinate readback unavailable')end
    if e.SetBlipCoords(h,b)~=true then bad('Coordinate update refused')end
    if not waitUntil(ctx,e,1000,function()return d2(e.GetBlipCoords(h),b)<0.04 end) then bad('Moved coordinate readback unavailable')end
    metric(metrics,'Position readback','matched');metric(metrics,'Name accepted',1)
    if id.adapter=='blip-style' then
        if e.SetBlipDescription(h,'Control QA','none')~=true or e.SetBlipIconScale(h,1.25)~=true or e.SetBlipInLegend(h,true)~=true then bad('Style/description/legend operation refused')end
        metric(metrics,'Style operations accepted',3)
    end
    if not ctx.track(v,'ped') then bad('Camera unavailable')end
    report(ctx,'LOCAL PREVIEW · '..id.detail..' View map separately; this is not pixel verification.','PLAYBACK','INCONCLUSIVE',metrics)
    while ctx.isCurrent() and not s.closed do
        e.Wait(250);if e.DoesBlipExist(h)~=true then own.deleted=true;bad('Blip removed before scene completed')end
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left fixture range')end
    end
end

function Q.run(case,ctx)
    local id=Q.byId[case]
    if not id then return false,Q.blocked[case] or 'No vehicle adapter for this case' end
    if type(ctx)~='table' or ctx.mode~='local-visual' or type(ctx.isCurrent)~='function' or
       type(ctx.registerCleanup)~='function' or type(ctx.track)~='function' or type(ctx.report)~='function' then
        return false,'Only server-authorized private loopback QA may create vehicle/marker/blip fixtures'
    end
    if not ctx.isCurrent() then return false,'Selection cancelled' end
    local e=ctx.env or _ENV
    local s=ledger(ctx,e);local metrics={}
    local ok,err=xpcall(function()
        if id.adapter=='markers' or id.adapter=='marker-life' then runMarkers(id,ctx,e,s,metrics)
        elseif id.adapter=='blip' or id.adapter=='blip-style' then runBlip(id,ctx,e,s,metrics)
        else runVehicle(id,ctx,e,s,metrics) end
    end,function(x)return x end)
    s.cleanup()
    if not ok then
        local why=getReason(err)
        if s.cleanupProblems>0 then why=why..'; some entity identities/occupancy changed; private lab owner must inspect leftovers.' end
        report(ctx,why,'BLOCKED','BLOCKED',metrics);return false,why
    end
    return true,'Preview ended; network correctness not certified.'
end
