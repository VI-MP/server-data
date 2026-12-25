-- VI:MP QA Inspector: owned, local visual preparation only. Copyright VI:MP QA authors.
-- Native contracts: CLIENT-API.md (VI:MP snapshot 8ad6933...), SDK luals/client/vimp.lua,
-- tools/vimp_api_docs.json and client/natives_fivem.inc. No invented model keys or hashes.
-- Public and remote grants cannot activate these fixtures.
QAVehicleAdapters = {}
local Q=QAVehicleAdapters

-- Individual factual model keys from the existing VI:MP trainer's generated
-- vehicle fixture catalogue (ViceHook menu/spawnlist.h, MIT). Runtime validity
-- and relevant class/state predicates are still required; no model is guessed.
local verifiedModels={
    bmx='0x70D54E4D43616BCB',sanchez='0x10D323D555AC74DB',
    dinghy='0xCA0D7CD291657C2A',seashark='0x22E9AE3CD4DC5EFF',
    vigero3='0x30034415462A23E1',shamal='0xA12D0ADFB58E0BC1',
    ambulance='0x3B0670BEA7102573',hauler='0xA2D98D0BFF75BABB',
    freighttrailer='0x1D8B67FC5923E749'
}

Q.byId={
    X1={adapter='passing',contact=true,coverage='PARTIAL',detail='Two own NPC-driver vehicles, bounded opposed corridor, exact physical pair contact after measured simultaneous motion; real independent player drivers and remote collision replication remain untested.'},
    V6={adapter='passing',coverage='PARTIAL',detail='Two owned local NPC-driven vehicles in separate opposing lanes; measured concurrent motion and relative-order crossing, no high-speed or player/remote replication certification.'},
    V14={adapter='contact',target='vehicle',coverage='PARTIAL',detail='Owned local NPC-driven car physically pushes exact empty unfrozen local target car; contact and forward displacement measured. Pushing by hand and shared ownership remain untested.'},
    X2={adapter='contact',target='vehicle',coverage='PARTIAL',detail='Exact local driven/parked car contact and target displacement; another player owning the target and remote collision replication untested.'},
    X7={adapter='contact',target='prop',coverage='PARTIAL',detail='Owned local car and documented dynamic prop exact pair contact plus forward displacement while both unfrozen. Remote collision replication untested.'},
    ['QA.EXTRA.VEHICLE.VELOCITY-COLLISION']={adapter='contact',target='vehicle',coverage='PARTIAL',detail='Exact local car pair contact, measured driver speed and target displacement with no injected impulse. Remote convergence remains untested.'},
    D18={adapter='mechanic',mechanic='D18',model='lowline',coverage='PARTIAL',detail='Own vehicle actual fuel capacity/litres/fraction getter; set quarter and three-quarter tank, verify and restore original litres. Battery and fuel synchronization/persistence remain unverified.'},
    T1={adapter='traffic',traffic='moving',coverage='PARTIAL',detail='Read-only local nonmission, nonshared NPC-driven vehicle trajectory measured near viewer; remote population ownership not certified.'},
    T2={adapter='traffic',traffic='parked',coverage='PARTIAL',detail='Read-only local nonmission empty stopped vehicle sampled continuously; latejoin persistence remains unverified.'},
    T5={adapter='traffic',traffic='lights',coverage='PARTIAL',detail='Read-only actual NPC-driven vehicle stopped at traffic lights then moving with measured displacement; light rendering/replication not certified.'},
    V13={adapter='tow',coverage='PARTIAL',detail='Stationary native hitch and unhitch of exact owned hauler/freight trailer pair; shared driving/physics remains untested.'},
    K1={adapter='drive',coverage='PARTIAL',detail='Verified bicycle class, natural mount, two low-speed drive legs and natural stops; wheelies, pedalling quality and lean synchronization not certified.',model='bmx'},
    K2={adapter='water',coverage='PARTIAL',detail='Verified boat model on a probed deep-water scene; unoccupied floating trajectory and wave/pose samples, no driven wake or grounding certification.',model='dinghy'},
    K3={adapter='water',coverage='PARTIAL',detail='Verified jet-ski model on a probed deep-water scene; unoccupied floating trajectory only, hovercraft/airboat not exercised.',model='seashark'},
    K5={adapter='mechanic',coverage='PARTIAL',detail='Verified plane class and stationary native landing-gear up/down readbacks; takeoff, flaps and landing remain untested.',model='shamal',mechanic='K5'},
    D1={adapter='mechanic',coverage='PARTIAL',detail='Own vehicle model and actual offered tuning-part replacement with settled slot readback; paint/livery replication remains untested.',model='lowline',mechanic='D1'},
    D2={adapter='mechanic',coverage='PARTIAL',detail='Own vehicle door indices 0/4/5 native open/shut with angle readbacks; remote animation remains unobserved.',model='lowline',mechanic='D2'},
    D3={adapter='mechanic',coverage='PARTIAL',detail='Own vehicle native lock/unlock and exact door-lock state readbacks; remote access authority untested.',model='lowline',mechanic='D3'},
    D7={adapter='mechanic',coverage='PARTIAL',detail='Own ambulance siren and no-driver audio state toggles with both native readbacks; rendered lights/audio require observers.',model='ambulance',mechanic='D7'},
    D8={adapter='mechanic',coverage='PARTIAL',detail='Own parked vehicle engine on/off with real engine-running getter readbacks.',model='lowline',mechanic='D8'},
    D10={adapter='mechanic',coverage='PARTIAL',detail='Own parked vehicle body/engine health reduced within the verified normalized nonzero range and measured; smoke/fire remains untested.',model='lowline',mechanic='D10'},
    D11={adapter='mechanic',coverage='PARTIAL',detail='Own vehicle door removal and exact broken-part readback; falling-debris physics and dents remain separate.',model='lowline',mechanic='D11'},
    D12={adapter='mechanic',coverage='PARTIAL',detail='Own vehicle tyre burst and window removal with intact/burst readbacks; glass physics and remote replication remain unverified.',model='lowline',mechanic='D12'},
    D15={adapter='mechanic',coverage='PARTIAL',detail='Exact convertible model, native lowering/raising and settled roof-state readbacks; animation quality remains visual.',model='vigero3',mechanic='D15'},
    D16={adapter='mechanic',coverage='PARTIAL',detail='Own stationary vehicle alarm start/stop native activated-state readbacks; audio perception remains unverified.',model='lowline',mechanic='D16'},
    D17={adapter='mechanic',coverage='PARTIAL',detail='Set own vehicle dirt level within verified 0..1 range, measure dirty and clean states.',model='lowline',mechanic='D17'},
    ['QA.EXTRA.VEHICLE.MOTORBIKE']={adapter='drive',coverage='PARTIAL',detail='Verified motorbike class, natural mount, two bounded drive legs and natural stop readbacks; lean/wheelie remain separate.',model='sanchez'},
    ['QA.EXTRA.VEHICLE.WATER']={adapter='water',coverage='PARTIAL',detail='Exact boat on confirmed water, unoccupied buoyancy/pose sampling; no remote wake/driven behavior.',model='dinghy'},
    ['QA.EXTRA.VEHICLE.AIR']={adapter='mechanic',coverage='PARTIAL',detail='Verified plane class and stationary native landing-gear state up/down; flight dynamics/rotor remain untested.',model='shamal',mechanic='K5'},
    ['QA.EXTRA.VEHICLE.TOW']={adapter='tow',coverage='PARTIAL',detail='Own exact hauler/trailer native attach/detach relationship readbacks without moving or claiming remote towing.'},
    ['QA.EXT.TRAINER.VEHICLE.REPAIR']={adapter='mechanic',coverage='PARTIAL',detail='Damage own disposable vehicle health and tyre then native repair, verifying restored health and intact tyre; no external trainer invoked.',model='lowline',mechanic='repair'},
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
    V8='Passenger shooting is a separate multi-actor combat test, not a local parked preview.',
    V11='Owner disconnect needs two game clients, server leases and isolated fixture entities.',
    V12='Two game clients plus controlled network impairment and logs; not local playback.',
    K4='Requires verified helicopter model, launch area and flight pilot.',
    K6='Requires consenting test actor and verified aircraft/parachute task sequence.',
    K7='Requires verified train track/rolling stock and known spawn/occupant semantics; not normal vehicle creation.',
    K8='Requires compatible hydraulic/special model and confirmed mechanism contract.',
    X3='Consenting test actor and controlled nonlethal collision stimulus in private lab.',
    X4='WorldSync-owned test NPC and server identity observer required; never target ambient NPCs.',
    X5='Two real consenting actors required.',
    X6='Two real consenting actors and known owned vehicle; needs passenger/standing physics observation.',
    X8='Requires private lab explosion fixture and verified participants/prop ownership.',
    ['QA.EXTRA.VEHICLE.TRAIN']='Verified train compositional/track fixtures plus real observers required.',
    ['QA.EXTRA.VEHICLE.PARKED-HANDOVER']='Requires server migration/late join real runner; local stationary preview cannot prove it.',
    ['QA.EXTRA.VEHICLE.DENSITY-MIX']='Requires multiple approved classes, isolated server, and measured entity generation/ownership.',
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
    local s={closed=false,peds={},vehicles={},props={},markers={},blips={},claims={},cleanupProblems=0,beforeVehicles={},protectedVehicles={}}
    local function localEntity(ent,kind)
        local h=ent.handle
        if not handle(h) or e.DoesEntityExist(h)~=true then return false end
        if kind=='ped' and (e.IsEntityAPed(h)~=true or e.IsPedAPlayer(h)~=false or h==e.PlayerPedId()) then return false end
        if kind=='vehicle' and e.IsEntityAVehicle(h)~=true then return false end
        if kind=='prop' and (e.IsEntityAnObject(h)~=true or e.IsEntityAttached(h)~=false)then return false end
        return key(e.GetEntityModel(h))==ent.key and e.NetworkGetEntityIsNetworked(h)==false
    end
    s.localEntity=localEntity
    local function deleteEntity(ent,kind)
        local ok,own=pcall(localEntity,ent,kind)
        if not ok or not own then s.cleanupProblems=s.cleanupProblems+1;return false end
        if kind=='vehicle' then
            if s.protectedVehicles[ent.handle] then s.cleanupProblems=s.cleanupProblems+1;return false end
            -- Never delete a vehicle occupied by a foreign ped. Since our NPCs
            -- are deleted first, any remaining occupancy must be treated as foreign.
            local good,empty=pcall(function()
                local driver=e.GetDriverSeatIndex(ent.handle)
                return integer(driver) and e.GetPedInVehicleSeat(ent.handle,driver)==0 and e.GetVehicleNumberOfPassengers(ent.handle)==0
            end)
            if not good or not empty then s.cleanupProblems=s.cleanupProblems+1;return false end
        end
        local removed=pcall(kind=='ped' and e.DeletePed or kind=='prop' and e.DeleteObject or e.DeleteVehicle,ent.handle)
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
        for _,fn in ipairs(s.beforeVehicles)do
            local ok,done=pcall(fn);if not ok or done~=true then s.cleanupProblems=s.cleanupProblems+1 end
        end
        for _,p in ipairs(s.props)do deleteEntity(p,'prop')end
        for _,p in ipairs(s.peds)do deleteEntity(p,'ped')end
        for _,v in ipairs(s.vehicles)do deleteEntity(v,'vehicle')end
    end
    function s.addEntity(h,expected,kind)
        local ent={handle=h,key=key(expected)}
        if not ent.key then bad('Unverified fixture model identity') end
        local ok,owned=pcall(localEntity,ent,kind)
        if not ok or not owned then bad('Created entity identity or local-only status unconfirmed; do not mutate it') end
        if s.closed or not ctx.isCurrent() then deleteEntity(ent,kind);bad('Selection cancelled after async creation') end
        local list=kind=='ped' and s.peds or kind=='prop' and s.props or s.vehicles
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
    local model=id.model and verifiedModels[id.model] or configured or 'lowline' -- documented lowline or exact class fixture
    if type(model)~='string' or #model<1 or #model>64 then bad('Fixture vehicle model must be trusted name or 64-bit hex')end
    local raw=key(model) and model or (type(e.GetModelKey)=='function' and e.GetModelKey(model))
    local vehicleKey=modelKey(raw);if not vehicleKey then bad('No verified 64-bit vehicle model key') end
    -- Validate the exact full native class key before spawning the bike/bicycle.
    if id.model=='bmx' or id.model=='sanchez' then
        requireFns(e,{'IsThisModelABike','IsThisModelABicycle'})
        local numeric=tonumber(vehicleKey)
        if not numeric or math.type(numeric)~='integer' or e.IsThisModelABike(numeric)~=true or e.IsThisModelABicycle(numeric)~=(id.model=='bmx') then bad('Exact bike/bicycle class predicate refused model')end
        metric(metrics,'Verified vehicle class',id.model)
    end
    -- Bind model name to the isolated fixture config; don't use arbitrary GTA V hashes.
    report(ctx,'Loading documented vehicle fixture…','LOADING_MODEL','RUNNING',metrics)
    local claim=loadModel(ctx,e,s,vehicleKey,metrics,'Vehicle model ready')
    local start=time(e)
    report(ctx,'Creating stationary owned vehicle…','CREATING_ACTOR','RUNNING',metrics)
    still(ctx)
    if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left fixture preparation')end
    nearbyClear(e,carAt,{[v]=true},3.5)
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

-- Shared safeguards for new stationary and water vehicle scenarios. All identities
-- come from this resource's ledger, and the fixture is checked before every native.
local function verifiedVehicleKey(e,name)
    local k=verifiedModels[name]
    if name=='lowline' then k=modelKey(e.GetModelKey('lowline')) end
    if not k or e.IsModelValid(k)~=true then bad('Verified vehicle model unavailable in this build: '..name)end
    return k
end
local function emptyVehicle(e,s,ent)
    if not s.localEntity(ent,'vehicle') then return false end
    local h=ent.handle;local seat=e.GetDriverSeatIndex(h)
    return integer(seat) and seat>=-1 and seat<=31 and e.GetPedInVehicleSeat(h,seat)==0 and e.GetVehicleNumberOfPassengers(h)==0
end
local function spawnOwnedVehicle(ctx,e,s,metrics,k,at,heading,freeze,label,preflight)
    local claim=loadModel(ctx,e,s,k,metrics,label..' model ready')
    local start=time(e);still(ctx);preflight();still(ctx)
    local h=e.CreateVehicle(k,at.x,at.y,at.z,heading)
    local ent=s.addEntity(h,k,'vehicle');s.releaseClaim(claim)
    still(ctx);if not emptyVehicle(e,s,ent) then bad('Created vehicle is not empty and local')end
    if freeze then e.FreezeEntityPosition(h,true)end
    metric(metrics,label..' create',elapsed(e,start),'ms');return ent
end
local function localMechanicReady(ctx,e,p,viewer,s,ent,at,clearance)
    still(ctx)
    if not emptyVehicle(e,s,ent) then bad('Vehicle identity/occupancy changed; no mutation')end
    local pos=e.GetEntityCoords(ent.handle,false);local sp=e.GetEntitySpeed(ent.handle)
    if d2(pos,at)>4 or not finite(sp) or sp<0 or sp>0.5 or d2(e.GetEntityCoords(viewer,false),p)>9 then bad('Stationary vehicle or viewer left fixture')end
    nearbyClear(e,at,{[viewer]=true,[ent.handle]=true},clearance)
end
local function expect(ctx,e,guard,ms,fn,why)
    if not waitUntil(ctx,e,ms,function()guard();return fn()==true end) then bad(why)end
end
local mechanismFns={
    D1={'GetVehicleTuning','GetVehicleTuningSlot','SetVehicleTuningPart'},
    D2={'SetVehicleDoorOpen','SetVehicleDoorShut','GetVehicleDoorAngleRatio','IsVehicleDoorBroken'},
    D3={'SetVehicleDoorsLocked','GetVehicleDoorLockStatus'},
    D7={'SetVehicleSiren','SetSirenWithNoDriver','IsVehicleSirenOn','IsVehicleSirenAudioOn'},
    D8={'SetVehicleEngineOn','GetIsVehicleEngineRunning'},
    D10={'GetVehicleBodyHealth','GetVehicleEngineHealth','SetVehicleBodyHealth','SetVehicleEngineHealth','IsEntityOnFire','IsEntityDead'},
    D11={'SetVehicleDoorBroken','IsVehicleDoorBroken'},
    D12={'SetVehicleTyreBurst','IsVehicleTyreBurst','RemoveVehicleWindow','IsVehicleWindowIntact'},
    D15={'IsVehicleAConvertible','GetConvertibleRoofState','LowerConvertibleRoof','RaiseConvertibleRoof'},
    D16={'SetVehicleAlarm','StartVehicleAlarm','IsVehicleAlarmActivated'},
    D17={'SetVehicleDirtLevel','GetVehicleDirtLevel'},
    D18={'GetVehicleFuelState','GetVehicleFuelLevel','SetVehicleFuelFraction','SetVehicleFuelLevel'},
    K5={'IsThisModelAPlane','ControlLandingGear','GetLandingGearState'},
    repair={'GetVehicleBodyHealth','GetVehicleEngineHealth','SetVehicleBodyHealth','SetVehicleEngineHealth','IsVehicleTyreBurst','SetVehicleTyreBurst','SetVehicleFixed','IsEntityOnFire','IsEntityDead'},
}
local function runMechanic(id,ctx,e,s,metrics)
    local m=id.mechanic;requireFns(e,functions.vehicle);requireFns(e,mechanismFns[m])
    if (m=='D7' or m=='D10' or m=='D11' or m=='D12' or m=='D16' or m=='repair' or m=='K5') and not (ctx.config and ctx.config.allowDriving==true) then
        bad('This active fixture requires explicit grant-suite in the isolated loopback lab')
    end
    local p,v=playerOrigin(e);if e.IsPedInAnyVehicle(v,false)~=false then bad('Viewer on foot required')end
    local k=verifiedVehicleKey(e,id.model)
    if m=='K5' then
        local numeric=tonumber(k);if not numeric or math.type(numeric)~='integer' or e.IsThisModelAPlane(numeric)~=true then bad('Exact plane class refused')end
    end
    local offset,clearance=m=='K5' and 19 or 7,m=='K5' and 13 or 4.5
    local at=ground(e,p,p.x+offset,p.y)
    if d2(at,p)<(clearance+1)^2 then bad('Fixture too close to viewer')end
    -- Guard the whole nearby fixture envelope, including flat ground under the larger plane.
    for _,xy in ipairs({{0,0},{clearance*0.7,0},{-clearance*0.7,0},{0,clearance*0.7},{0,-clearance*0.7}})do
        local q=ground(e,p,at.x+xy[1],at.y+xy[2]);if math.abs(q.z-at.z)>0.35 then bad('Fixture requires level ground')end
    end
    nearbyClear(e,at,{[v]=true},clearance)
    local ent=spawnOwnedVehicle(ctx,e,s,metrics,k,at,0,true,id.model,function()
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left scene during model load')end
        nearbyClear(e,at,{[v]=true},clearance)
    end);local h=ent.handle
    local function guard()localMechanicReady(ctx,e,p,v,s,ent,at,clearance)end
    if not ctx.track(v,'ped')then bad('Camera unavailable')end
    expect(ctx,e,guard,2000,function()return e.IsEntityVisible(h)==true and finite(e.GetEntityAlpha(h)) and e.GetEntityAlpha(h)>0 end,'Vehicle presentation unavailable')
    local function phase(t)guard();report(ctx,t,'PLAYBACK','RUNNING',metrics)end
    local function read(n,...)
        guard();return e[n](h,...)
    end
    local function set(n,...)
        guard();if e[n](h,...)==false then bad(n..' refused')end
    end
    local function same(n,want,ms,...)
        local args=table.pack(...)
        expect(ctx,e,guard,ms,function()return e[n](h,table.unpack(args,1,args.n))==want end,n..' transition not observed')
    end
    local function exactNumber(n,want,tolerance,ms,...)
        local args=table.pack(...)
        expect(ctx,e,guard,ms,function()
            local value=e[n](h,table.unpack(args,1,args.n));return finite(value) and math.abs(value-want)<=tolerance
        end,n..' readback missing or mismatched')
    end
    local function stopOnCleanup(fn)
        s.beforeVehicles[#s.beforeVehicles+1]=function()
            if not emptyVehicle(e,s,ent) then return false end
            fn();return true
        end
    end
    if m=='D1' then
        local function tuning()
            local t=read('GetVehicleTuning')
            if type(t)~='table' or key(t.model)~=key(k) or t.pending~=false or not integer(t.kit) or type(t.slots)~='table' or #t.slots>128 then return nil end
            return t
        end
        local snap=nil
        expect(ctx,e,guard,3000,function()snap=tuning();return snap~=nil end,'Tuning snapshot not settled')
        local linked={};for _,x in ipairs(snap.linkedOnly or {})do linked[x]=true end
        local choices={}
        for _,slot in ipairs(snap.slots)do
            if type(slot)=='table' and integer(slot.hash) and slot.hash>0 and slot.hash<=0xffffffff and integer(slot.item) and type(slot.options)=='table' and #slot.options<=128 then
                for _,item in ipairs(slot.options)do if integer(item) and item>0 and item<=0xffffffff and item~=slot.item and not linked[item] then choices[#choices+1]={slot=slot.hash,item=item,old=slot.item}end end
            end
        end
        table.sort(choices,function(a,b)return a.slot==b.slot and a.item<b.item or a.slot<b.slot end)
        local c=choices[1];if not c then bad('No offered independent tuning alternative on this fixture')end
        if read('GetVehicleTuningSlot',c.slot)~=c.old then bad('Tuning slot changed before action')end
        phase('Applying actual offered tuning option and waiting for settled slot readback')
        if read('SetVehicleTuningPart',c.slot,c.item)~=true then bad('Offered tuning option not accepted')end
        expect(ctx,e,guard,4000,function()
            local t=tuning();return t~=nil and t.kit==snap.kit and read('GetVehicleTuningSlot',c.slot)==c.item
        end,'Tuning queue did not settle at the requested slot')
        e.Wait(350);local t=tuning();if not t or t.kit~=snap.kit or read('GetVehicleTuningSlot',c.slot)~=c.item then bad('Tuning second settled readback mismatched')end
        metric(metrics,'Tuning slot',('0x%08X'):format(c.slot));metric(metrics,'Before',('0x%08X'):format(c.old));metric(metrics,'After',('0x%08X'):format(c.item))
    elseif m=='D2' then
        for _,i in ipairs({0,4,5})do
            phase('Opening and closing owned vehicle panel index '..i)
            if read('IsVehicleDoorBroken',i)~=false then bad('Panel absent or broken before action')end
            set('SetVehicleDoorShut',i,false);exactNumber('GetVehicleDoorAngleRatio',0,0.07,2000,i)
            set('SetVehicleDoorOpen',i,false,false)
            expect(ctx,e,guard,2000,function()local a=e.GetVehicleDoorAngleRatio(h,i);return finite(a) and a>=0.25 and a<=1.05 and e.IsVehicleDoorBroken(h,i)==false end,'Panel open movement not observed')
            local opened=read('GetVehicleDoorAngleRatio',i);e.Wait(350);guard()
            set('SetVehicleDoorShut',i,false);exactNumber('GetVehicleDoorAngleRatio',0,0.07,2000,i)
            metric(metrics,'Panel '..i..' open ratio',opened);metric(metrics,'Panel '..i..' closed','observed')
        end
    elseif m=='D3' then
        phase('Locking then unlocking own vehicle')
        set('SetVehicleDoorsLocked',1);same('GetVehicleDoorLockStatus',1,1500)
        set('SetVehicleDoorsLocked',2);same('GetVehicleDoorLockStatus',2,1500);e.Wait(350);same('GetVehicleDoorLockStatus',2,500)
        set('SetVehicleDoorsLocked',1);same('GetVehicleDoorLockStatus',1,1500)
        metric(metrics,'Lock sequence','1 -> 2 -> 1')
    elseif m=='D7' then
        stopOnCleanup(function()e.SetSirenWithNoDriver(h,false);e.SetVehicleSiren(h,false)end)
        phase('Starting/stopping ambulance siren and no-driver audio')
        set('SetSirenWithNoDriver',false);set('SetVehicleSiren',false);same('IsVehicleSirenOn',false,2000);same('IsVehicleSirenAudioOn',false,2000)
        set('SetVehicleSiren',true);set('SetSirenWithNoDriver',true);same('IsVehicleSirenOn',true,2000);same('IsVehicleSirenAudioOn',true,2000);e.Wait(600);same('IsVehicleSirenAudioOn',true,500)
        set('SetSirenWithNoDriver',false);set('SetVehicleSiren',false);same('IsVehicleSirenOn',false,2000);same('IsVehicleSirenAudioOn',false,2000)
        metric(metrics,'Siren and audio flags','off -> on -> off')
    elseif m=='D8' then
        stopOnCleanup(function()e.SetVehicleEngineOn(h,false,true,false)end)
        phase('Engine-running state from real native getter')
        set('SetVehicleEngineOn',false,true,false);same('GetIsVehicleEngineRunning',false,2000)
        set('SetVehicleEngineOn',true,true,false);same('GetIsVehicleEngineRunning',true,2000);e.Wait(500);same('GetIsVehicleEngineRunning',true,500)
        set('SetVehicleEngineOn',false,true,false);same('GetIsVehicleEngineRunning',false,2000)
        metric(metrics,'Engine-running sequence','off -> on -> off')
    elseif m=='D10' or m=='repair' then
        local body,engine=read('GetVehicleBodyHealth'),read('GetVehicleEngineHealth')
        if not finite(body) or not finite(engine) or body<0.95 or engine<0.95 or body>1.2 or engine>1.2 or read('IsEntityOnFire')~=false or read('IsEntityDead')~=false then bad('Fresh healthy normalized vehicle required')end
        phase('Lowering body and engine health to verified nonzero normalized values')
        set('SetVehicleBodyHealth',0.65);set('SetVehicleEngineHealth',0.70)
        exactNumber('GetVehicleBodyHealth',0.65,0.04,1500);exactNumber('GetVehicleEngineHealth',0.70,0.04,1500)
        if read('IsEntityOnFire')~=false or read('IsEntityDead')~=false then bad('Unexpected fire/death on health fixture')end
        metric(metrics,'Body damaged',read('GetVehicleBodyHealth'));metric(metrics,'Engine damaged',read('GetVehicleEngineHealth'))
        if m=='repair' then
            if read('IsVehicleTyreBurst',0,false)~=false then bad('Fresh tyre required')end
            set('SetVehicleTyreBurst',0,false,1000.0);same('IsVehicleTyreBurst',true,1500,0,false)
            phase('Repairing disposable fixture and verifying health and tyre')
            set('SetVehicleFixed')
            exactNumber('GetVehicleBodyHealth',1.0,0.05,2000);exactNumber('GetVehicleEngineHealth',1.0,0.05,2000);same('IsVehicleTyreBurst',false,2000,0,false)
            metric(metrics,'Repair body',read('GetVehicleBodyHealth'));metric(metrics,'Repair engine',read('GetVehicleEngineHealth'));metric(metrics,'Tyre restored','observed')
        end
    elseif m=='D11' then
        phase('Removing own driver door without spawning falling debris')
        if read('IsVehicleDoorBroken',0)~=false then bad('Fresh door required')end
        set('SetVehicleDoorBroken',0,true);same('IsVehicleDoorBroken',true,2000,0)
        metric(metrics,'Door 0 broken','observed')
    elseif m=='D12' then
        phase('Bursting own tyre and removing own window')
        if read('IsVehicleTyreBurst',0,false)~=false or read('IsVehicleWindowIntact',0)~=true then bad('Fresh tyre and window required')end
        set('SetVehicleTyreBurst',0,false,1000.0);same('IsVehicleTyreBurst',true,2000,0,false)
        set('RemoveVehicleWindow',0);same('IsVehicleWindowIntact',false,2000,0)
        metric(metrics,'Tyre 0 burst','observed');metric(metrics,'Window 0 removed','observed')
    elseif m=='D15' then
        phase('Lowering and raising roof on exact convertible model')
        if read('IsVehicleAConvertible',false)~=true then bad('Convertible class refused model')end
        local state=read('GetConvertibleRoofState');if state~=0 and state~=2 then bad('Roof initial state not settled')end
        if state==2 then set('RaiseConvertibleRoof',false);same('GetConvertibleRoofState',0,6500)end
        set('LowerConvertibleRoof',false);same('GetConvertibleRoofState',2,6500);e.Wait(500);same('GetConvertibleRoofState',2,500)
        set('RaiseConvertibleRoof',false);same('GetConvertibleRoofState',0,6500)
        metric(metrics,'Roof states','0 -> 2 -> 0')
    elseif m=='D16' then
        stopOnCleanup(function()e.SetVehicleAlarm(h,false)end)
        phase('Activating and stopping own vehicle alarm')
        set('SetVehicleAlarm',false);same('IsVehicleAlarmActivated',false,2000)
        set('SetVehicleAlarm',true);set('StartVehicleAlarm');same('IsVehicleAlarmActivated',true,2000);e.Wait(750);same('IsVehicleAlarmActivated',true,500)
        set('SetVehicleAlarm',false);same('IsVehicleAlarmActivated',false,2000)
        metric(metrics,'Alarm active sequence','off -> on -> off')
    elseif m=='D17' then
        phase('Applying normalized dirt then cleaning')
        local old=read('GetVehicleDirtLevel');if not finite(old) or old<0 or old>1 then bad('Dirt getter outside verified 0..1 range')end
        set('SetVehicleDirtLevel',0);exactNumber('GetVehicleDirtLevel',0,0.05,1500)
        set('SetVehicleDirtLevel',0.85);exactNumber('GetVehicleDirtLevel',0.85,0.05,1500);metric(metrics,'Dirty level',read('GetVehicleDirtLevel'));e.Wait(500);guard()
        set('SetVehicleDirtLevel',0);exactNumber('GetVehicleDirtLevel',0,0.05,1500);metric(metrics,'Clean level',read('GetVehicleDirtLevel'))
    elseif m=='D18' then
        -- Official VI:MP SDK and script binding tests (9d30dba) expose actual
        -- local tank capacity/litres/fraction. They explicitly do not replicate.
        local function fuel()
            local f=read('GetVehicleFuelState');local level=read('GetVehicleFuelLevel')
            if type(f)~='table' or not finite(f.capacity) or f.capacity<=0 or f.capacity>10000 or
               not finite(f.level) or f.level<0 or f.level>f.capacity or not finite(f.fraction) or f.fraction<0 or f.fraction>1 or
               not finite(level) or math.abs(f.level-level)>0.05 or math.abs(f.fraction-f.level/f.capacity)>0.01 then
                bad('Fuel tank state/independent litres readback unavailable or inconsistent')
            end
            return f
        end
        local initial=fuel();local capacity=initial.capacity
        local function expectFuel(litres)
            expect(ctx,e,guard,2000,function()
                local value=fuel();return math.abs(value.capacity-capacity)<=0.05 and math.abs(value.level-litres)<=0.05
            end,'Requested fuel state not observed')
        end
        phase('Fuel quarter/three-quarter transitions on the owned parked fixture')
        if read('SetVehicleFuelFraction',0.25)~=true then bad('Fuel fraction refused')end
        expectFuel(capacity*0.25);metric(metrics,'Quarter tank litres',fuel().level,'L')
        if read('SetVehicleFuelLevel',capacity*0.75)~=true then bad('Fuel litres refused')end
        expectFuel(capacity*0.75);metric(metrics,'Three-quarter tank litres',fuel().level,'L')
        -- Binding's own tests reject negative litres and a fraction above one.
        if read('SetVehicleFuelLevel',-1)~=false or read('SetVehicleFuelFraction',1.1)~=false then bad('Invalid fuel range not rejected')end
        expectFuel(capacity*0.75);metric(metrics,'Invalid ranges','rejected unchanged')
        if read('SetVehicleFuelLevel',initial.level)~=true then bad('Fuel restore refused')end
        expectFuel(initial.level);metric(metrics,'Tank capacity',capacity,'L');metric(metrics,'Restored litres',fuel().level,'L')
    elseif m=='K5' then
        phase('Raising/lowering landing gear while plane is frozen and unoccupied')
        if read('GetLandingGearState')~=0 then bad('Initial gear state not confirmed down')end
        set('ControlLandingGear',3);same('GetLandingGearState',3,3000);e.Wait(500);same('GetLandingGearState',3,500)
        set('ControlLandingGear',0);same('GetLandingGearState',0,6000)
        metric(metrics,'Plane gear states','0 -> 3 -> 0')
    else bad('Unknown specific vehicle mechanism')end
    guard();report(ctx,'LOCAL PREVIEW · '..id.detail,'PLAYBACK','INCONCLUSIVE',metrics)
    while ctx.isCurrent() and not s.closed do e.Wait(250);if ctx.isCurrent() then guard()end end
end

local function runTow(id,ctx,e,s,metrics)
    if not (ctx.config and ctx.config.allowDriving==true) then bad('Tow fixture requires explicit grant-suite in isolated loopback lab')end
    requireFns(e,functions.vehicle);requireFns(e,{'AttachVehicleToTrailer','DetachVehicleFromTrailer','GetVehicleTrailerVehicle','IsVehicleAttachedToTrailer'})
    if type(e.Citizen)~='table' or type(e.Citizen.PointerValueEntity)~='function' then bad('Verified entity pointer API unavailable')end
    local p,v=playerOrigin(e);if e.IsPedInAnyVehicle(v,false)~=false then bad('Viewer on foot required')end
    local a,b=ground(e,p,p.x+12,p.y+8),ground(e,p,p.x+12,p.y-2)
    if d2(a,p)<9^2 or d2(b,p)<9^2 or math.abs(a.z-b.z)>0.3 then bad('Tow fixture needs large level scene away from viewer')end
    nearbyClear(e,a,{[v]=true},7);nearbyClear(e,b,{[v]=true},7)
    local truck=spawnOwnedVehicle(ctx,e,s,metrics,verifiedVehicleKey(e,'hauler'),a,0,true,'Hauler',function()
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left tow preparation')end;nearbyClear(e,a,{[v]=true},7)
    end)
    -- Both centers were preflighted; do not create trailer if unrelated entity moved into its area.
    nearbyClear(e,b,{[v]=true,[truck.handle]=true},7)
    local trailer=spawnOwnedVehicle(ctx,e,s,metrics,verifiedVehicleKey(e,'freighttrailer'),b,0,true,'Trailer',function()
        if not emptyVehicle(e,s,truck) or d2(e.GetEntityCoords(v,false),p)>9 then bad('Tow preparation identity/viewer changed')end
        nearbyClear(e,b,{[v]=true,[truck.handle]=true},7)
    end)
    local th,rh=truck.handle,trailer.handle
    if not ctx.track(v,'ped')then bad('Camera unavailable')end
    local function guard()
        still(ctx);if not emptyVehicle(e,s,truck) or not emptyVehicle(e,s,trailer) then bad('Tow identity/occupancy changed')end
        local q1,q2=e.GetEntityCoords(th,false),e.GetEntityCoords(rh,false)
        if d2(q1,a)>16 or d2(q2,b)>16 or d2(e.GetEntityCoords(v,false),p)>9 then bad('Tow fixture moved outside bounded scene')end
        local ignore={[v]=true,[th]=true,[rh]=true};nearbyClear(e,q1,ignore,5);nearbyClear(e,q2,ignore,5)
    end
    local function towOf()
        local found,out=e.GetVehicleTrailerVehicle(th,e.Citizen.PointerValueEntity())
        if found==false and (out==0 or out==nil)then return 0 end
        if found==true and handle(out) then return out end
        bad('Trailer pointer readback unavailable')
    end
    -- If a relationship changes to an unknown/foreign entity, leave both vehicles
    -- alone. Only unlink the exact two still-owned, empty fixtures that we attached.
    local function protect()s.protectedVehicles[th]=true;s.protectedVehicles[rh]=true end
    s.beforeVehicles[#s.beforeVehicles+1]=function()
        protect()
        if not emptyVehicle(e,s,truck) or not emptyVehicle(e,s,trailer) then return false end
        local found=towOf();if found==rh then e.DetachVehicleFromTrailer(th);found=towOf()end
        if found~=0 or e.IsVehicleAttachedToTrailer(th)~=false then return false end
        s.protectedVehicles[th]=nil;s.protectedVehicles[rh]=nil;return true
    end
    guard();if towOf()~=0 or e.IsVehicleAttachedToTrailer(th)~=false then bad('Hauler already has trailer')end
    protect();report(ctx,'Native hitch attempt between exact owned truck and trailer','PLAYBACK','RUNNING',metrics)
    -- Native ABI and 10m receiver tolerance verified in VI:MP client/towsync.h + tow.h.
    e.AttachVehicleToTrailer(th,rh,10.0)
    expect(ctx,e,guard,3000,function()local x=towOf();if x~=0 and x~=rh then bad('Foreign trailer relationship; do not alter')end;return x==rh and e.IsVehicleAttachedToTrailer(th)==true end,'Exact hauler/trailer pair did not attach')
    metric(metrics,'Trailer attached identity','matched')
    e.Wait(500);guard();if towOf()~=rh then bad('Trailer relation changed before detach')end
    e.DetachVehicleFromTrailer(th)
    expect(ctx,e,guard,2000,function()return towOf()==0 and e.IsVehicleAttachedToTrailer(th)==false end,'Exact trailer detach not observed')
    metric(metrics,'Trailer detached','observed');s.protectedVehicles[th]=nil;s.protectedVehicles[rh]=nil
    report(ctx,'LOCAL PREVIEW · '..id.detail,'PLAYBACK','INCONCLUSIVE',metrics)
    while ctx.isCurrent()and not s.closed do e.Wait(250);if ctx.isCurrent()then guard();if towOf()~=0 then protect();bad('Unexpected trailer relation after detach')end end end
end

local function runWater(id,ctx,e,s,metrics)
    if not (ctx.config and ctx.config.allowDriving==true)then bad('Floating fixture requires explicit grant-suite in isolated loopback lab')end
    requireFns(e,functions.vehicle);requireFns(e,{'GetWaterHeight','GetWaterHeightNoWaves','IsThisModelABoat','GetEntityRotation','IsEntityFrozen','IsEntityInWater','vector3'})
    local p,v=playerOrigin(e);if e.IsPedInAnyVehicle(v,false)~=false then bad('Viewer on foot required')end
    local k=verifiedVehicleKey(e,id.model);local numeric=tonumber(k)
    if not numeric or math.type(numeric)~='integer' or e.IsThisModelABoat(numeric&0xffffffff)~=true then bad('Exact watercraft class predicate refused model')end
    -- No teleports or arbitrary ocean coordinates. Probe nearby water and under-water
    -- ground, with sufficient clearance from both shore and foreign entities.
    local function water(x,y)
        local at=e.vector3(x,y,p.z+2)
        local found,z=e.GetWaterHeightNoWaves(at);local floorFound,floor=e.GetGroundZFor_3dCoord(x,y,p.z+2)
        if found==true and finite(z) and math.abs(z-p.z)<=2.5 and floorFound==true and finite(floor) and z-floor>=2 then return z end
    end
    local at=nil
    for _,r in ipairs({8,11,14})do
        for _,unit in ipairs({{1,0},{0,1},{-1,0},{0,-1}})do
            local x,y=p.x+r*unit[1],p.y+r*unit[2];local z=water(x,y)
            if z and water(x+2,y) and water(x-2,y) and water(x,y+2) and water(x,y-2) then
                local q={x=x,y=y,z=z+0.20}
                local clear=pcall(nearbyClear,e,q,{[v]=true},5)
                if clear then at=q;break end
            end
        end
        if at then break end
    end
    if not at then bad('No nearby deep, clear water fixture; stand on a suitable QA shoreline')end
    local ent=spawnOwnedVehicle(ctx,e,s,metrics,k,at,0,false,id.model,function()
        if d2(e.GetEntityCoords(v,false),p)>9 or not water(at.x,at.y)then bad('Water preparation scene changed')end
        nearbyClear(e,at,{[v]=true},5)
    end);local h=ent.handle
    still(ctx);if not emptyVehicle(e,s,ent)then bad('Watercraft identity changed')end
    e.FreezeEntityPosition(h,false)
    if not ctx.track(v,'ped')then bad('Camera unavailable')end
    local function guard()
        still(ctx);if not emptyVehicle(e,s,ent) or e.IsEntityFrozen(h)~=false then bad('Watercraft identity/occupancy/unfrozen state changed')end
        local now=e.GetEntityCoords(h,false);local speed=e.GetEntitySpeed(h)
        if not point(now) or d2(now,at)>16 or d2(now,e.GetEntityCoords(v,false))<4^2 or not finite(speed) or speed<0 or speed>2 or d2(e.GetEntityCoords(v,false),p)>9 then bad('Watercraft left bounded floating scene')end
        nearbyClear(e,now,{[v]=true,[h]=true},3);return now
    end
    -- Genuine unpowered buoyancy sample. This is not a driving/wake test. The
    -- fixture stays unfrozen during all reads; changing waves may legitimately be absent.
    report(ctx,'Sampling unoccupied unfrozen watercraft against actual water surface','PLAYBACK','RUNNING',metrics)
    local minDelta,maxDelta=nil,nil;local minPitch,maxPitch=nil,nil;local minRoll,maxRoll=nil,nil;local wet=0
    for i=1,10 do
        local q=guard();local yes,z=e.GetWaterHeight(e.vector3(q.x,q.y,p.z+2));local rot=e.GetEntityRotation(h,2)
        if yes~=true or not finite(z) or math.abs(q.z-z)>2 or not point(rot) then bad('Floating water surface/pose readback unavailable')end
        local inWater=e.IsEntityInWater(h);if type(inWater)~='boolean' then bad('Water contact readback unavailable')end;if inWater then wet=wet+1 end
        local delta=q.z-z;minDelta=math.min(minDelta or delta,delta);maxDelta=math.max(maxDelta or delta,delta)
        minPitch=math.min(minPitch or rot.x,rot.x);maxPitch=math.max(maxPitch or rot.x,rot.x)
        minRoll=math.min(minRoll or rot.y,rot.y);maxRoll=math.max(maxRoll or rot.y,rot.y)
        e.Wait(200)
    end
    guard();if wet==0 then bad('No actual water contact observed on unfrozen craft')end
    metric(metrics,'Water surface samples',10);metric(metrics,'Water contact samples',wet);metric(metrics,'Height offset variation',maxDelta-minDelta,'m');metric(metrics,'Pitch raw range',maxPitch-minPitch);metric(metrics,'Roll raw range',maxRoll-minRoll)
    report(ctx,'LOCAL PREVIEW · '..id.detail,'PLAYBACK','INCONCLUSIVE',metrics)
    while ctx.isCurrent() and not s.closed do e.Wait(250);if ctx.isCurrent()then guard()end end
end

-- Local ambient-like candidates follow VI:MP clearworld's conservative exclusions:
-- non-mission, nonshared, no player driver. Read only, with a fixed handle/model
-- and unchanged driver identity for the entire observed transition.
local function runTraffic(id,ctx,e,s,metrics)
    requireFns(e,{'GetGameTimer','Wait','PlayerPedId','DoesEntityExist','GetGamePool','GetEntityCoords','GetEntityModel','IsEntityAVehicle',
        'IsEntityAMissionEntity','NetworkGetEntityIsNetworked','GetDriverSeatIndex','GetPedInVehicleSeat','GetVehicleNumberOfPassengers',
        'GetEntitySpeed','IsVehicleStopped','IsEntityAPed','IsPedAPlayer'})
    if id.traffic=='lights' then requireFns(e,{'IsVehicleStoppedAtTrafficLights'})end
    local p,v=playerOrigin(e)
    local function sample(h)
        still(ctx);if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left traffic observation area')end
        if not handle(h) or e.DoesEntityExist(h)~=true or e.IsEntityAVehicle(h)~=true or e.IsEntityAMissionEntity(h)~=false or e.NetworkGetEntityIsNetworked(h)~=false then return nil end
        local pos=e.GetEntityCoords(h,false);local model=key(e.GetEntityModel(h));local speed=e.GetEntitySpeed(h)
        if not point(pos) or d2(pos,p)>45^2 or not model or not finite(speed) or speed<0 or speed>60 then return nil end
        local seat=e.GetDriverSeatIndex(h);if not integer(seat) or seat< -1 or seat>31 then return nil end
        local driver=e.GetPedInVehicleSeat(h,seat);local passengers=e.GetVehicleNumberOfPassengers(h)
        if not integer(passengers) or passengers<0 or passengers>31 or not integer(driver) or driver<0 then return nil end
        local driverModel=nil
        if driver~=0 then
            if driver==v or not handle(driver) or e.DoesEntityExist(driver)~=true or e.IsEntityAPed(driver)~=true or
               e.IsPedAPlayer(driver)~=false or e.IsEntityAMissionEntity(driver)~=false or e.NetworkGetEntityIsNetworked(driver)~=false then return nil end
            driverModel=key(e.GetEntityModel(driver));if not driverModel then return nil end
        end
        local stopped=e.IsVehicleStopped(h);if type(stopped)~='boolean' then return nil end
        local light=nil;if id.traffic=='lights' then light=e.IsVehicleStoppedAtTrafficLights(h);if type(light)~='boolean' then return nil end end
        return {h=h,model=model,driver=driver,driverModel=driverModel,passengers=passengers,pos={x=pos.x,y=pos.y,z=pos.z},speed=speed,stopped=stopped,light=light}
    end
    local function matching(o)
        if id.traffic=='moving' then return o.driver~=0 and o.speed>=0.5 and not o.stopped end
        if id.traffic=='parked' then return o.driver==0 and o.passengers==0 and o.speed<=0.15 and o.stopped end
        return o.driver~=0 and o.speed<=0.2 and o.stopped and o.light==true
    end
    local chosen=nil;local cursor=1
    local function selectCandidate()
        local list=e.GetGamePool('CVehicle');if type(list)~='table' or #list>1024 then bad('Traffic pool unavailable or exceeds bounded observation budget')end
        local candidates={}
        if #list==0 then return nil end
        cursor=(cursor-1)%#list+1
        local budget=math.min(#list,128)
        for _=1,budget do
            local h=list[cursor];cursor=cursor%#list+1
            if #candidates>=32 then break end
            local o=sample(h);if o and matching(o) then candidates[#candidates+1]=o end
        end
        table.sort(candidates,function(a,b)return d2(a.pos,p)<d2(b.pos,p)end)
        return candidates[1]
    end
    report(ctx,'Searching for local nonmission traffic matching this specific scene','PLAYBACK','RUNNING',metrics)
    local start=time(e)
    repeat chosen=selectCandidate();if not chosen then e.Wait(250)end until chosen or elapsed(e,start)>=3000
    if not chosen then bad('No matching local nonmission traffic scene observed (world may be empty or traffic is shared)')end
    if not ctx.track(v,'ped')then bad('Camera unavailable')end
    local function same()
        local o=sample(chosen.h)
        if not o or o.model~=chosen.model or o.driver~=chosen.driver or o.driverModel~=chosen.driverModel or o.passengers~=chosen.passengers then
            bad('Traffic identity/driver/occupancy changed or left observation range')
        end
        return o
    end
    local peak,travel,n=chosen.speed,0,0
    local at=time(e);local observed=false
    repeat
        local o=same();n=n+1;peak=math.max(peak,o.speed);travel=math.max(travel,math.sqrt(d2(chosen.pos,o.pos)))
        if id.traffic=='parked' then
            if not matching(o) or travel>0.15 then bad('Parked vehicle changed position or occupancy')end
            observed=n>=7
        elseif id.traffic=='moving' then observed=travel>=1.0 and peak>=0.5 and n>=5
        else observed=o.light==false and o.speed>=0.5 and travel>=1.0 end
        if not observed then e.Wait(200)end
    until observed or elapsed(e,at)>=(id.traffic=='lights' and 11000 or 3000)
    if not observed then bad('Requested traffic movement/light/residency transition was not observed within the deadline')end
    metric(metrics,'Local vehicle samples',n);metric(metrics,'Maximum displacement',travel,'m');metric(metrics,'Peak speed',peak,'m/s')
    if id.traffic=='lights' then metric(metrics,'Traffic light stop/release','observed')elseif id.traffic=='parked' then metric(metrics,'Empty stationary residency','observed')end
    report(ctx,'LOCAL PREVIEW · '..id.detail,'READBACK','INCONCLUSIVE',metrics)
    -- Read-only sample finished. Never manipulate or delete ambient handles.
end

-- Controlled local physical contact. No weapon, explosion, artificial impulse,
-- networked target, player target, or mutation of an ambient entity is used.
local function runContact(id,ctx,e,s,metrics)
    if not (ctx.config and ctx.config.allowDriving==true)then bad('Physical fixture contact requires explicit grant-suite in isolated loopback lab')end
    requireFns(e,functions.vehicle)
    requireFns(e,{'GetEntityForwardVector','GetModelDimensions','IsEntityFrozen','GetEntityCollisionDisabled','IsEntityTouchingEntity',
        'TaskVehicleDriveToCoord','OverrideVehicleMaxSpeed','TaskEnterVehicle','ClearPedTasks','GetVehiclePedIsIn','SetVehicleDoorsLocked','vector3'})
    if id.target=='prop' then requireFns(e,{'CreateObject','DeleteObject','IsEntityAnObject','IsEntityAttached','IsModelAnObject'})end
    if type(e.Citizen)~='table' or type(e.Citizen.PointerValueVector)~='function' then bad('Verified model bounds pointer API unavailable')end
    local p,v=playerOrigin(e);if e.IsPedInAnyVehicle(v,false)~=false then bad('Viewer on foot required')end
    local carKey=verifiedVehicleKey(e,'lowline')
    -- The same full-key GetModelDimensions pointer contract as the existing
    -- VI:MP appearance/prop fixtures; measured bounds gate our safety corridor.
    local function dimensions(k,limit)
        local lo,hi=e.GetModelDimensions(k,e.Citizen.PointerValueVector(),e.Citizen.PointerValueVector())
        if not point(lo) or not point(hi) or hi.x<=lo.x or hi.y<=lo.y or hi.z<=lo.z then bad('Exact fixture model bounds unavailable')end
        local rx,ry=math.max(math.abs(lo.x),math.abs(hi.x)),math.max(math.abs(lo.y),math.abs(hi.y))
        local r=math.sqrt(rx*rx+ry*ry)
        if r<0.15 or r>limit or hi.z-lo.z>4 then bad('Fixture dimensions exceed conservative lab envelope')end
        return r
    end
    local carAt=ground(e,p,p.x+9,p.y)
    nearbyClear(e,carAt,{[v]=true},6)
    local carClaim=loadModel(ctx,e,s,carKey,metrics,'Driver model ready')
    local carRadius=dimensions(carKey,3.8)
    local car=spawnOwnedVehicle(ctx,e,s,metrics,carKey,carAt,0,true,'Driver vehicle',function()
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer left contact preparation')end
        nearbyClear(e,carAt,{[v]=true},carRadius+2)
    end)
    s.releaseClaim(carClaim)
    local ch=car.handle
    if e.GetEntityCollisionDisabled(ch)~=false or e.IsEntityFrozen(ch)~=true then bad('Driver fixture collision/frozen state unavailable')end
    -- Route follows the game's actual forward vector, not a guessed heading
    -- conversion. Reject a route aimed toward the viewer or blocked corridor.
    local forward=e.GetEntityForwardVector(ch)
    if not point(forward) or math.abs(forward.z)>0.2 then bad('Driver forward vector unavailable or slope too steep')end
    local len=math.sqrt(forward.x^2+forward.y^2)
    if len<0.5 or len>1.5 then bad('Invalid driver forward vector')end
    local dx,dy=forward.x/len,forward.y/len
    local function offset(t,side)local a=ground(e,p,carAt.x+dx*t-dy*(side or 0),carAt.y+dy*t+dx*(side or 0));if math.abs(a.z-carAt.z)>0.35 then bad('Contact corridor not level')end;return a end
    local targetKey,targetRadius,targetClaim
    if id.target=='vehicle'then targetKey=carKey;targetRadius=carRadius
    else
        -- CLIENT-API.md/MAPS.md's documented local dynamic prop example. A
        -- runtime class/bounds check must succeed; no replacement model is guessed.
        targetKey=modelKey(e.GetModelKey('prop_bench_01a'))
        if not targetKey or e.IsModelValid(targetKey)~=true or e.IsModelAnObject(targetKey)~=true then bad('Documented dynamic prop model unavailable')end
        targetClaim=loadModel(ctx,e,s,targetKey,metrics,'Prop model ready');targetRadius=dimensions(targetKey,1.8)
    end
    local gap=carRadius+targetRadius+3
    local targetAt,dest=offset(gap,0),offset(gap+6,0)
    local clearance=math.max(carRadius,targetRadius)+1.8
    local function corridor(extra)
        local n=math.ceil((gap+7)/2);local skip={[v]=true,[ch]=true}
        if extra then for h in pairs(extra)do skip[h]=true end end
        for i=0,n do
            local q=offset((gap+7)*i/n,0)
            if d2(q,p)<(clearance+2)^2 or d2(q,p)>30^2 then bad('Contact corridor approaches viewer or exceeds bounded scene')end
            nearbyClear(e,q,skip,clearance)
        end
    end
    corridor()
    local target
    if id.target=='vehicle' then
        target=spawnOwnedVehicle(ctx,e,s,metrics,targetKey,targetAt,0,true,'Parked target',function()
            if not emptyVehicle(e,s,car) or d2(e.GetEntityCoords(v,false),p)>9 then bad('Driver scene changed before target creation')end
            corridor()
        end)
    else
        still(ctx);corridor()
        local at=time(e);local h=e.CreateObject(targetKey,targetAt.x,targetAt.y,targetAt.z,false,false,true)
        target=s.addEntity(h,targetKey,'prop');s.releaseClaim(targetClaim)
        still(ctx);if not s.localEntity(target,'prop') then bad('Prop identity changed')end
        metric(metrics,'Dynamic target create',elapsed(e,at),'ms')
    end
    local th=target.handle
    local function targetOwned()
        if id.target=='vehicle'then return emptyVehicle(e,s,target)end
        return s.localEntity(target,'prop')
    end
    if not targetOwned() or e.GetEntityCollisionDisabled(th)~=false then bad('Target ownership or collider unavailable')end
    -- Own NPC natural driver entry. Its camera target remains distinct from
    -- the human viewer, who is never moved by this scenario.
    local npcAt=offset(-2,carRadius+1.5)
    if d2(npcAt,p)<2^2 then bad('Driver staging too close to viewer')end
    nearbyClear(e,npcAt,{[v]=true,[ch]=true,[th]=true},1.8)
    local pc=loadModel(ctx,e,s,modelPed,metrics,'Driver ped model ready')
    still(ctx);nearbyClear(e,npcAt,{[v]=true,[ch]=true,[th]=true},1.8)
    if not emptyVehicle(e,s,car) or not targetOwned() then bad('Contact fixture identity changed during model load')end
    local ph=e.CreatePed(4,modelPed,npcAt.x,npcAt.y,npcAt.z,0,false,false)
    local actor=s.addEntity(ph,modelPed,'ped');s.releaseClaim(pc);e.SetBlockingOfNonTemporaryEvents(ph,true)
    if not ctx.track(ph,'ped')then bad('Camera target unavailable')end
    local ds=e.GetDriverSeatIndex(ch)
    if not integer(ds) or ds< -1 or ds>31 or e.IsVehicleSeatFree(ch,ds)~=true then bad('Local driver seat unavailable')end
    local function baseGuard()
        still(ctx)
        if not s.localEntity(car,'vehicle') or not s.localEntity(actor,'ped') or not targetOwned() then bad('Contact fixture identity or target occupancy changed')end
        local driver=e.GetPedInVehicleSeat(ch,ds)
        if (driver~=0 and driver~=ph) or e.GetVehicleNumberOfPassengers(ch)~=0 or e.GetEntityCollisionDisabled(ch)~=false or e.GetEntityCollisionDisabled(th)~=false then bad('Contact collider or driver occupancy changed')end
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer moved during contact fixture')end
        local cp,tp=e.GetEntityCoords(ch,false),e.GetEntityCoords(th,false)
        if not point(cp) or not point(tp) or d2(cp,p)<(carRadius+2)^2 or d2(tp,p)<(targetRadius+2)^2 or d2(tp,targetAt)>25 then bad('Contact fixtures outside bounded scene')end
        local x,y=cp.x-carAt.x,cp.y-carAt.y;local along=x*dx+y*dy;local across=x*dy-y*dx
        if along< -1 or along>gap+8 or math.abs(across)>3 or math.abs(cp.z-carAt.z)>1.5 then bad('Driver left bounded contact corridor')end
        local skip={[v]=true,[ch]=true,[th]=true,[ph]=true}
        nearbyClear(e,cp,skip,carRadius+1.8);nearbyClear(e,tp,skip,targetRadius+1.8)
        return cp,tp
    end
    baseGuard();report(ctx,'Natural entry on owned collision-test driver','PLAYBACK','RUNNING',metrics)
    e.SetVehicleDoorsLocked(ch,1);e.TaskEnterVehicle(ph,ch,10000,ds,1.0,1)
    expect(ctx,e,baseGuard,10000,function()return e.GetPedInVehicleSeat(ch,ds)==ph and e.GetVehiclePedIsIn(ph,false)==ch end,'Owned driver natural entry not observed; no warp fallback')
    baseGuard();if not targetOwned() then bad('Target ownership changed')end
    -- Unfreeze the target and observe it settled BEFORE issuing the driver's
    -- native task. No setter changes either target velocity or coordinates.
    e.FreezeEntityPosition(th,false)
    expect(ctx,e,baseGuard,2000,function()
        local speed=e.GetEntitySpeed(th);local q=e.GetEntityCoords(th,false)
        return finite(speed) and speed<=0.1 and speed>=0 and e.IsEntityFrozen(th)==false and d2(q,targetAt)<=1.0
    end,'Target did not settle unfrozen at the fixture location')
    local cp,origin=baseGuard()
    local startPos={x=cp.x,y=cp.y,z=cp.z};local targetStart={x=origin.x,y=origin.y,z=origin.z}
    if e.IsEntityTouchingEntity(ch,th)~=false then bad('Pair already touching before drive task')end
    if e.GetPedInVehicleSeat(ch,ds)~=ph or e.GetVehiclePedIsIn(ph,false)~=ch then bad('Driver identity lost before motion')end
    corridor({[th]=true,[ph]=true})
    e.OverrideVehicleMaxSpeed(ch,2.0);s.moving=car;e.FreezeEntityPosition(ch,false)
    report(ctx,'Low-speed owned driver approaching exact physical target','PLAYBACK','RUNNING',metrics)
    e.TaskVehicleDriveToCoord(ph,ch,e.vector3(dest.x,dest.y,dest.z),2.0,0,0,786603,4.0,-1.0)
    local at=time(e);local touchedAt=nil;local peak,impactSpeed,targetMoved,driverTravel=0,0,0,0;local success=false
    repeat
        local carPos,targetPos=baseGuard()
        if e.GetPedInVehicleSeat(ch,ds)~=ph or e.GetVehiclePedIsIn(ph,false)~=ch or e.IsEntityFrozen(ch)~=false or e.IsEntityFrozen(th)~=false then bad('Driver/target no longer unfrozen and controlled')end
        local speed,targetSpeed=e.GetEntitySpeed(ch),e.GetEntitySpeed(th)
        if not finite(speed) or speed<0 or speed>3.5 or not finite(targetSpeed) or targetSpeed<0 or targetSpeed>3.5 then bad('Velocity exceeded bounded local contact fixture')end
        peak=math.max(peak,speed);driverTravel=math.max(driverTravel,math.sqrt(d2(carPos,startPos)))
        local moved=(targetPos.x-targetStart.x)*dx+(targetPos.y-targetStart.y)*dy
        local touching=e.IsEntityTouchingEntity(ch,th)
        if type(touching)~='boolean' then bad('Exact pair touching readback unavailable')end
        if touching and not touchedAt then touchedAt=time(e);impactSpeed=speed end
        if not touchedAt and d2(targetPos,targetStart)>0.18^2 then bad('Target moved before exact pair contact; cannot attribute displacement')end
        if touchedAt then
            targetMoved=math.max(targetMoved,moved)
            success=peak>0.2 and driverTravel>=1 and targetMoved>=0.12
            if elapsed(e,touchedAt)>=1500 and not success then bad('Exact contact produced no observed forward target displacement')end
        end
        if not success then e.Wait(20)end
    until success or elapsed(e,at)>=7000
    if not success then bad('No exact physical pair contact plus measured forward displacement within deadline')end
    -- Physical evidence was collected while both fixtures were unfrozen. Stop
    -- only the own driver task now, then freeze verified fixtures for inspection.
    baseGuard();if e.GetPedInVehicleSeat(ch,ds)~=ph or e.GetVehiclePedIsIn(ph,false)~=ch then bad('Driver ownership lost before cleanup')end
    e.ClearPedTasks(ph,false,false);e.FreezeEntityPosition(ch,true);s.moving=nil
    if not targetOwned() then bad('Target ownership changed before stop')end
    e.FreezeEntityPosition(th,true)
    -- Key metrics first, so the narrow inspector displays them before setup timings.
    local result={}
    metric(result,'Exact pair touching','observed');metric(result,'Driver peak velocity',peak,'m/s');metric(result,'Contact sample velocity',impactSpeed,'m/s');metric(result,'Target forward displacement',targetMoved,'m');metric(result,'Driver displacement',driverTravel,'m')
    for _,m in ipairs(metrics)do result[#result+1]=m end
    report(ctx,'LOCAL PREVIEW · '..id.detail,'PLAYBACK','INCONCLUSIVE',result)
    while ctx.isCurrent() and not s.closed do e.Wait(250);if ctx.isCurrent() then baseGuard()end end
end

-- Two own NPC drivers. V6 uses physically separated lanes; X1 uses a
-- specifically opt-in same-corridor approach and exact native pair contact.
-- No player, shared, or foreign actor is ever a collision target.
local function runPassing(id,ctx,e,s,metrics)
    local contact=id.contact==true
    if not (ctx.config and ctx.config.allowDriving==true) then bad('Dual-driver passing requires explicit long isolated grant')end
    requireFns(e,functions.vehicle)
    requireFns(e,{'GetEntityForwardVector','GetModelDimensions','IsEntityFrozen','GetEntityCollisionDisabled',
        'IsEntityTouchingEntity','TaskVehicleDriveToCoord','OverrideVehicleMaxSpeed','TaskEnterVehicle',
        'ClearPedTasks','GetVehiclePedIsIn','SetVehicleDoorsLocked','vector3'})
    if type(e.Citizen)~='table' or type(e.Citizen.PointerValueVector)~='function' then bad('Model bounds pointer API unavailable')end
    local p,v=playerOrigin(e);if e.IsPedInAnyVehicle(v,false)~=false then bad('Viewer on foot required')end
    local k=verifiedVehicleKey(e,'lowline')
    local claim=loadModel(ctx,e,s,k,metrics,'Passing model ready')
    local lo,hi=e.GetModelDimensions(k,e.Citizen.PointerValueVector(),e.Citizen.PointerValueVector())
    if not point(lo) or not point(hi) or hi.x<=lo.x or hi.y<=lo.y or hi.z<=lo.z then bad('Fixture vehicle dimensions unavailable')end
    local rx,ry=math.max(math.abs(lo.x),math.abs(hi.x)),math.max(math.abs(lo.y),math.abs(hi.y))
    local radius=math.sqrt(rx*rx+ry*ry)
    if radius<0.5 or radius>3.2 or hi.z-lo.z>3 then bad('Passing vehicle outside bounded model envelope')end
    local start=ground(e,p,p.x+9,p.y);nearbyClear(e,start,{[v]=true},radius+2)
    local a=spawnOwnedVehicle(ctx,e,s,metrics,k,start,0,true,'Passing vehicle A',function()
        if d2(e.GetEntityCoords(v,false),p)>9 then bad('Viewer moved during passing preparation')end
        nearbyClear(e,start,{[v]=true},radius+2)
    end)
    s.releaseClaim(claim)
    local f=e.GetEntityForwardVector(a.handle)
    if not point(f) or math.abs(f.z)>0.2 then bad('Passing scene direction unavailable')end
    local norm=math.sqrt(f.x*f.x+f.y*f.y)
    if norm<0.5 or norm>1.5 then bad('Invalid passing direction')end
    local dx,dy=f.x/norm,f.y/norm;local length=12;local lanes=contact and 0 or 2*radius+2.5
    local function offset(t,side)
        local q=ground(e,p,start.x+dx*t-dy*side,start.y+dy*t+dx*side)
        if math.abs(q.z-start.z)>0.35 then bad('Passing corridor not level')end;return q
    end
    local origins={start,offset(length,lanes)};local dests={offset(length,0),offset(0,lanes)}
    local skip={[v]=true,[a.handle]=true}
    local function corridor()
        for side=0,1 do for step=0,6 do
            local q=offset(length*step/6,side*lanes)
            if d2(q,p)<(radius+3)^2 or d2(q,p)>30^2 then bad('Passing corridor approaches viewer or exceeds lab radius')end
            nearbyClear(e,q,skip,radius+1.5)
        end end
    end
    corridor()
    local b=spawnOwnedVehicle(ctx,e,s,metrics,k,origins[2],180,true,'Passing vehicle B',function()
        if not emptyVehicle(e,s,a) or d2(e.GetEntityCoords(v,false),p)>9 then bad('Passing fixture changed')end;corridor()
    end)
    skip[b.handle]=true
    local bf=e.GetEntityForwardVector(b.handle)
    if not point(bf) or math.abs(bf.z)>0.2 or bf.x*dx+bf.y*dy> -0.8 then bad('Second vehicle does not face opposite lane direction')end
    local cars={a,b};local actors,seats={},{}
    for i,c in ipairs(cars)do
        local npcAt=offset(i==1 and 0 or length,i==1 and -(radius+1.5) or lanes+radius+1.5)
        if d2(npcAt,p)<9 or d2(npcAt,p)>30^2 then bad('Driver staging outside lab envelope')end
        nearbyClear(e,npcAt,skip,1.8)
        local pc=loadModel(ctx,e,s,modelPed,metrics,'Passing actor model ready')
        still(ctx);nearbyClear(e,npcAt,skip,1.8)
        if not emptyVehicle(e,s,c) then bad('Passing car no longer empty')end
        local h=e.CreatePed(4,modelPed,npcAt.x,npcAt.y,npcAt.z,0,false,false)
        local actor=s.addEntity(h,modelPed,'ped');s.releaseClaim(pc);actors[i]=actor;skip[h]=true
        e.SetBlockingOfNonTemporaryEvents(h,true)
        local seat=e.GetDriverSeatIndex(c.handle)
        if not integer(seat) or seat< -1 or seat>31 or e.IsVehicleSeatFree(c.handle,seat)~=true then bad('Passing driver seat unavailable')end;seats[i]=seat
    end
    local function driverOwned(i,requireSeat)
        local c,actor,seat=cars[i],actors[i],seats[i]
        if not s.localEntity(c,'vehicle') or not s.localEntity(actor,'ped') or e.GetVehicleNumberOfPassengers(c.handle)~=0 then return false end
        local h=e.GetPedInVehicleSeat(c.handle,seat)
        if requireSeat then return h==actor.handle and e.GetVehiclePedIsIn(actor.handle,false)==c.handle end
        return h==0 or h==actor.handle
    end
    local function guard(requireSeat)
        still(ctx);if d2(e.GetEntityCoords(v,false),p)>9 then bad('Passing viewer moved')end
        local positions,along={},{}
        for i,c in ipairs(cars)do
            if not driverOwned(i,requireSeat) or e.GetEntityCollisionDisabled(c.handle)~=false then bad('Passing fixture ownership or occupancy changed')end
            local q=e.GetEntityCoords(c.handle,false);if not point(q) or d2(q,p)<(radius+3)^2 or d2(q,p)>30^2 then bad('Passing actor out of bounded scene')end
            local x,y=q.x-start.x,q.y-start.y;local t=x*dx+y*dy;local cross=-x*dy+y*dx
            if t< -1 or t>length+1 or math.abs(cross-(i-1)*lanes)>0.75 or math.abs(q.z-start.z)>1.5 then bad('Passing driver left its separated lane')end
            nearbyClear(e,q,skip,radius+1.5);positions[i]=q;along[i]=t
        end
        local touching=e.IsEntityTouchingEntity(a.handle,b.handle)
        if type(touching)~='boolean' then bad('Exact dual-car touching state unavailable')end
        if not contact and (d2(positions[1],positions[2])<(2*radius+0.5)^2 or touching) then bad('Passing pair crossed safe separation; no collision allowed')end
        return along,touching
    end
    for i,c in ipairs(cars)do
        local h=actors[i].handle;guard(false)
        e.SetVehicleDoorsLocked(c.handle,1);e.TaskEnterVehicle(h,c.handle,10000,seats[i],1.0,1)
        expect(ctx,e,function()guard(false)end,10000,function()return driverOwned(i,true)end,'Natural passing driver entry not observed')
    end
    if not ctx.track(actors[1].handle,'ped')then bad('Passing camera actor unavailable')end
    local initial,touchedBefore=guard(true);if initial[2]-initial[1]<10 or touchedBefore then bad('Initial relative ordering invalid or pair already touching')end
    corridor()
    local moving={}
    local function stopOwned(i)
        if not moving[i] then return true end
        if not driverOwned(i,true)then s.protectedVehicles[cars[i].handle]=true;return false end
        e.ClearPedTasks(actors[i].handle,false,false);e.FreezeEntityPosition(cars[i].handle,true);moving[i]=false;return true
    end
    s.beforeVehicles[#s.beforeVehicles+1]=function()
        local aa,bb=stopOwned(1),stopOwned(2);return aa and bb
    end
    for i,c in ipairs(cars)do
        guard(true);e.OverrideVehicleMaxSpeed(c.handle,2.0);moving[i]=true;e.FreezeEntityPosition(c.handle,false)
        local dest=dests[i];e.TaskVehicleDriveToCoord(actors[i].handle,c.handle,e.vector3(dest.x,dest.y,dest.z),2.0,0,0,786603,4.0,-1.0)
    end
    report(ctx,contact and 'Two own drivers approaching each other in isolated contact corridor' or 'Two own drivers on separated bounded lanes','PLAYBACK','RUNNING',metrics)
    local at=time(e);local peak={0,0};local travel={0,0};local both=0;local samples=0;local final;local hit=false;local firstContactSpeeds={0,0};local previousSpeeds={0,0}
    repeat
        local t,touching=guard(true);final=t[1]-t[2];samples=samples+1
        local active=true;local currentSpeeds={}
        for i,c in ipairs(cars)do
            local speed=e.GetEntitySpeed(c.handle)
            if not finite(speed) or speed<0 or speed>3.5 or e.IsEntityFrozen(c.handle)~=false then bad('Passing driver exceeded speed envelope or is frozen')end
            peak[i]=math.max(peak[i],speed);currentSpeeds[i]=speed;if speed<0.2 then active=false end
        end
        travel[1]=math.max(travel[1],t[1]-initial[1]);travel[2]=math.max(travel[2],initial[2]-t[2])
        if contact then
            if touching then
                -- Exact native pair contact, not overlap/position or generic damage.
                -- Require both actors already moving for several independent samples
                -- and genuine own movement BEFORE contact; reject stationary target.
                if both<5 or travel[1]<1 or travel[2]<1 or previousSpeeds[1]<.2 or previousSpeeds[2]<.2 then bad('Exact dual-car contact lacks prior simultaneous driven motion')end
                hit=true;firstContactSpeeds=currentSpeeds;break
            end
            if final>=0 then bad('Cars crossed without exact physical pair contact')end
        end
        if active then both=both+1 end
        previousSpeeds=currentSpeeds
        if not contact and final>=1.5 and travel[1]>=5 and travel[2]>=5 and both>=5 then break end
        e.Wait(50)
    until elapsed(e,at)>=10000
    if contact then
        if not hit then bad('No exact contact after simultaneous dual-driver motion; NPC avoidance may have prevented contact')end
    elseif final<1.5 or travel[1]<5 or travel[2]<5 or both<5 then bad('No measured two-driver relative-order passing with actual simultaneous motion')end
    guard(true);if not stopOwned(1) or not stopOwned(2)then bad('Passing actor changed before stop')end
    local result={}
    if contact then
        metric(result,'Exact dual-car contact','observed');metric(result,'A / B contact speeds',('%.2f / %.2f'):format(firstContactSpeeds[1],firstContactSpeeds[2]),'m/s')
    else metric(result,'Relative order before',initial[1]-initial[2],'m');metric(result,'Relative order after',final,'m')end
    metric(result,'Both drivers moving samples',both);metric(result,'Driver A path',travel[1],'m');metric(result,'Driver B path',travel[2],'m')
    metric(result,'Driver A peak',peak[1],'m/s');metric(result,'Driver B peak',peak[2],'m/s')
    for _,m in ipairs(metrics)do result[#result+1]=m end
    report(ctx,'LOCAL PREVIEW · '..id.detail,'PLAYBACK','INCONCLUSIVE',result)
    while ctx.isCurrent() and not s.closed do e.Wait(250);if ctx.isCurrent() then guard(true)end end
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
        elseif id.adapter=='mechanic' then runMechanic(id,ctx,e,s,metrics)
        elseif id.adapter=='tow' then runTow(id,ctx,e,s,metrics)
        elseif id.adapter=='water' then runWater(id,ctx,e,s,metrics)
        elseif id.adapter=='traffic' then runTraffic(id,ctx,e,s,metrics)
        elseif id.adapter=='contact' then runContact(id,ctx,e,s,metrics)
        elseif id.adapter=='passing' then runPassing(id,ctx,e,s,metrics)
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
