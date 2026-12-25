-- VI:MP QA playback for locally owned and non-networked fixture peds.
-- This module issues native stimuli only; neither its return value nor its readback proves network sync.
-- ctx.handle: owned ped; ctx.own(): rechecks current case/revision/grant and entity ownership.
-- ctx.now(): GetGameTimer(); ctx.state: fresh per case; ctx.anchor: optional viewer start world position.
-- action/tick return (ok, observation, metrics); false cancels fixture, true does NOT mean PASS.
QAPlaybackAdapters=QAPlaybackAdapters or {}
local A=QAPlaybackAdapters
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<1e7 end
local function point(v)
    if not v or not finite(v.x) or not finite(v.y) or not finite(v.z) then return nil end
    return {x=v.x,y=v.y,z=v.z}
end
local function elapsed(a,b) return (a-b)&0xffffffff end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
local function owned(c)
    return c and type(c.handle)=='number' and c.handle>0 and type(c.own)=='function' and c.own()==true and
        PlayerPedId()~=c.handle and DoesEntityExist(c.handle)==true and IsEntityAPed(c.handle)==true and
        IsPedAPlayer(c.handle)==false and NetworkGetEntityIsNetworked(c.handle)==false
end
local function mutate(c,name,...)
    if not owned(c) then return false,'Local fixture ownership lost' end
    if type(_ENV[name])~='function' then return false,'Missing native '..name end
    local ok,result=pcall(_ENV[name],c.handle,...)
    if not ok or result==false then return false,'Native failed: '..name end
    return true,nil
end
local function read(c,name,...)
    if not owned(c) or type(_ENV[name])~='function' then return nil end
    local ok,v=pcall(_ENV[name],c.handle,...)
    if ok then return v end
end
local function coord(c)
    return point(read(c,'GetEntityCoords',false))
end
local function viewer()
    local p=PlayerPedId()
    if type(p)~='number' or p<=0 or DoesEntityExist(p)~=true or IsEntityAPed(p)~=true then return nil end
    local ok,pos=pcall(GetEntityCoords,p,false)
    return ok and point(pos) or nil,p
end
local function scene(c)
    local s=c.state
    if type(s)~='table' or not owned(c) then return nil,'Not an owned fixture' end
    s.origin=coord(c);s.viewer,s.viewerPed=viewer()
    if not s.origin or not s.viewer or distance(s.origin,s.viewer)>6 or distance(s.origin,s.viewer)<1.5 then
        return nil,'Choose a clear, level scene within 1.5–6 m of the viewer'
    end
    local a=point(c.anchor)
    if a and distance(a,s.viewer)>1.0 then return nil,'Viewer moved during fixture preparation' end
    s.at=c.now()
    return s
end
local function scope(c)
    local s=c.state;local pos=coord(c);local v,p=viewer()
    if not s or not s.origin or not s.viewer or not pos or not v or p~=s.viewerPed then return nil,'Fixture or viewer unavailable' end
    if distance(v,s.viewer)>1.0 then return nil,'Viewer moved; reselect the local scene' end
    if distance(v,pos)>=8.0 or distance(s.viewer,pos)>=8.0 then return nil,'Fixture exceeded conservative 8 m stop boundary' end
    return pos,v
end
local function metric(label,value,unit) return {label=label,value=value,unit=unit or ''} end
local function rounded(n) return math.floor(n*100+0.5)/100 end
local function locomotionMetrics(s)
    return {metric('Travel observed',rounded(s.maxTravel or 0),'m'),metric('Peak speed',rounded(s.maxSpeed or 0),'m/s'),
        metric('Walk flag',s.walking and 'observed' or 'not observed'),metric('Stopped flag',s.stopped and 'observed' or 'not observed'),
        metric('Replays',s.cycles or 0)}
end
local function stop(c)
    -- VI:MP own jumptest uses CLEAR_PED_TASKS(ped,false,false), TASK_STAND_STILL(ped,ms).
    local ok,why=mutate(c,'ClearPedTasks',false,false)
    if not ok then return false,why end
    return mutate(c,'TaskStandStill',-1)
end
local function walk(c)
    local v,p=viewer()
    if not v or p~=c.state.viewerPed then return false,'Viewer changed' end
    local ok,why=mutate(c,'TaskWalkAway',p)
    if ok then c.state.phase='walk';c.state.at=c.now() end
    return ok,why
end
local function ground(c,p)
    if not owned(c) then return false end
    local ok,found,z=pcall(GetGroundZFor_3dCoord,p.x,p.y,p.z+1.5)
    return ok and found==true and finite(z) and math.abs(z-p.z)<=0.5
end
local function clearNear(c,pos)
    -- Read-only pool queries, never clear nearby entities. Some game builds enumerate only shared
    -- entities, so this is a conservative collision guard rather than proof of completely free space.
    if not owned(c) or type(GetGamePool)~='function' then return false end
    for _,spec in ipairs({{'CPed',1.0},{'CVehicle',3.0}}) do
        local ok,pool=pcall(GetGamePool,spec[1])
        if not ok or type(pool)~='table' or #pool>4096 then return false end
        for _,h in ipairs(pool) do
            if type(h)~='number' or h<=0 then return false end
            if h~=c.handle and DoesEntityExist(h)==true then
                local readOK,near=pcall(GetEntityCoords,h,false);near=readOK and point(near) or nil
                if not near or distance(pos,near)<=spec[2] then return false end
            end
        end
    end
    return true
end
local function resetPosition(c,pos)
    local v=viewer()
    if not owned(c) or not v or not pos or distance(v,pos)<1.5 or distance(v,pos)>6.0 or not ground(c,pos) or not clearNear(c,pos) then
        return false,'Reset point no longer passes local ground/range/nearby-entity checks'
    end
    -- Confirmed VI:MP native ABI evbbbf; own C++ sync calls with false,false,false,-1.0.
    return mutate(c,'SetEntityCoordsNoOffset',vector3(pos.x,pos.y,pos.z),false,false,false,-1.0)
end
local walkReq={'TaskWalkAway','TaskStandStill','ClearPedTasks','GetEntitySpeed','IsPedWalking','IsPedStopped','GetGroundZFor_3dCoord','SetEntityCoordsNoOffset','GetGamePool','vector3'}
local function boundedWalkAction(c,withTurn,withHealth)
    local s,why=scene(c);if not s then return false,why end
    s.cycles=0;s.maxTravel=0;s.maxSpeed=0;s.walking=false;s.stopped=false;s.withTurn=withTurn
    if withHealth then
        local hp=read(c,'GetEntityHealth')
        if not finite(hp) or hp<100 or hp%1~=0 then return false,'Health not in verified range for controlled fixture' end
        s.healthBefore=hp
        -- Relatively reduced nonzero health; does not establish an injured gait.
        local target=math.max(100,math.floor(hp*0.60))
        if target>=hp then return false,'Fixture health too low to reduce without risk of death' end
        local ok,err=mutate(c,'SetEntityHealth',target,0,false,false);if not ok then return false,err end
        local actual=read(c,'GetEntityHealth')
        if not finite(actual) or actual<=0 or actual>=hp or read(c,'IsEntityDead')~=false then
            return false,'Health reduction was not confirmed on living fixture'
        end
        s.healthAfter=actual
    end
    local ok,err=walk(c)
    return ok,err or 'Walking stimulus issued; actual motion is observed locally only.'
end
local function addHealth(m,s)
    if s.healthBefore then table.insert(m,1,metric('Health after',s.healthAfter));table.insert(m,1,metric('Health before',s.healthBefore)) end
    return m
end
local function boundedWalkTick(c)
    local s=c.state
    local p,v=scope(c)
    if not p then return false,v end
    if s.healthAfter and read(c,'IsEntityDead')~=false then return false,'Health fixture no longer alive' end
    local t=elapsed(c.now(),s.at)
    local speed=read(c,'GetEntitySpeed')
    if finite(speed) and speed>=0 then s.maxSpeed=math.max(s.maxSpeed,speed) end
    if s.phase=='walk' then
        s.maxTravel=math.max(s.maxTravel,distance(p,s.origin))
        s.walking=s.walking or read(c,'IsPedWalking')==true
        -- Native TASK_WALK_AWAY is unbounded. Finish by distance or time BEFORE the inspector's 10 m deletion guard.
        if distance(v,p)>=5.5 or distance(p,s.origin)>=2.5 or t>=1800 then
            local ok,why=stop(c);if not ok then return false,why end
            s.phase='stop';s.at=c.now()
            return true,'Walk segment completed; stopping fixture. Not a run/sprint or sync result.',addHealth(locomotionMetrics(s),s)
        end
    elseif s.phase=='stop' then
        local halted=read(c,'IsPedStopped')==true or (finite(speed) and speed<0.1)
        s.stopped=s.stopped or halted
        if t>=700 and halted then
            if s.withTurn then
                local dx,dy=s.origin.x-p.x,s.origin.y-p.y
                if dx*dx+dy*dy<0.10 then dx,dy=-1,0 end
                local ok,why=mutate(c,'TaskTurnPedToFaceCoord',vector3(p.x+dx,p.y+dy,p.z),1500)
                if not ok then return false,why end
                s.phase='turn';s.at=c.now()
                return true,'Stopped and turning back toward the start point. Strafing not implemented.',addHealth(locomotionMetrics(s),s)
            end
            s.phase='reset';s.at=c.now()
            return true,'Stationary rest before explicit local reset/replay.',addHealth(locomotionMetrics(s),s)
        elseif t>=1700 then
            return false,'Stop not observed within the safety window'
        end
    elseif s.phase=='turn' then
        if t>=1600 then
            local ok,why=stop(c);if not ok then return false,why end
            s.phase='reset';s.at=c.now()
        end
    elseif s.phase=='reset' then
        if t>=450 then
            local ok,why=resetPosition(c,s.origin)
            if not ok then return false,why end
            s.phase='verify-reset';s.at=c.now()
            return true,'Explicit local reset between repetitions (not movement evidence).',addHealth(locomotionMetrics(s),s)
        end
    elseif s.phase=='verify-reset' then
        if distance(p,s.origin)<=0.75 then
            s.cycles=s.cycles+1
            local ok,why=walk(c);if not ok then return false,why end
            return true,'Repeating a bounded, real walking task. Network result unobserved.',addHealth(locomotionMetrics(s),s)
        elseif t>600 then return false,'Native reset not confirmed at original position' end
    else return false,'Invalid locomotion phase' end
    return true
end
A.F2={required=walkReq,description='Bounded walk / stop / explicit local reset, repeating; run and sprint still pending.',coverage='partial',
    action=function(c) return boundedWalkAction(c,false,false) end,tick=boundedWalkTick}
-- Private finite gait probe. The native catalog exposes both ratio accessors
-- and all three gait flags with typed signatures. VI:MP's own mbrForSpeed
-- maps walk=0..1, run=1..2, sprint=2..3. Ratio is only a stimulus/readback:
-- a requested ratio NEVER substitutes for actual engine motion/gait flags.
local gaitSteps={
    {name='Walk',ratio=.8,flag='IsPedWalking'},
    {name='Jog',ratio=1.35,flag='IsPedRunning'},
    {name='Run',ratio=1.85,flag='IsPedRunning'},
    {name='Sprint',ratio=2.75,flag='IsPedSprinting'}
}
local function gaitMetrics(s)
    local out={}
    for i,g in ipairs(gaitSteps) do
        local v=s.gaits[i]
        local msg='not attempted'
        if v then
            msg=(v.observed and 'flag+movement observed' or 'not observed')
                ..'; '..rounded(v.speed)..'m/s; ratio '..(v.ratio and tostring(rounded(v.ratio)) or 'unread')
        end
        out[#out+1]=metric(g.name,msg)
    end
    out[#out+1]=metric('Stops observed',s.stops or 0)
    return out
end
local function beginGait(c)
    local s=c.state;local g=gaitSteps[s.i]
    -- Preflight a short outbound corridor; inspect actual trajectory at every tick too.
    local dx,dy=s.origin.x-s.viewer.x,s.origin.y-s.viewer.y
    local len=math.sqrt(dx*dx+dy*dy)
    if len<1.5 then return false,'No room for gait fixture' end
    for _,d in ipairs({0,1,2}) do
        local p={x=s.origin.x+dx/len*d,y=s.origin.y+dy/len*d,z=s.origin.z}
        if not ground(c,p) or not clearNear(c,p) then return false,'Gait corridor not clear/level' end
    end
    s.gaits[s.i]={speed=0,observed=false,travel=0}
    local ok,why=walk(c);if not ok then return false,why end
    ok,why=mutate(c,'SetPedDesiredMoveBlendRatio',g.ratio)
    if not ok then return false,why end
    return true,'Requested '..g.name..'; waiting for actual gait and displacement.',gaitMetrics(s)
end
local function gaitAction(c)
    if c.mode~='local-visual' then return false,'Gait sequence requires private loopback QA' end
    local s,why=scene(c);if not s then return false,why end
    if distance(s.origin,s.viewer)>3.5 then return false,'Gait sequence requires a clear nearby scene' end
    s.i=1;s.gaits={};s.stops=0
    return beginGait(c)
end
local function gaitTick(c)
    local s=c.state;local p,v=scope(c);if not p then return false,v end
    local t=elapsed(c.now(),s.at);local g=gaitSteps[s.i];local obs=s.gaits[s.i]
    if s.phase=='walk' then
        if not ground(c,p) or not clearNear(c,p) then return false,'Actual gait left a clear level scene',gaitMetrics(s) end
        local speed,ratio,flag=read(c,'GetEntitySpeed'),read(c,'GetPedDesiredMoveBlendRatio'),read(c,g.flag)
        if not finite(speed) or speed<0 or not finite(ratio) or type(flag)~='boolean' then return false,'Gait readback unavailable',gaitMetrics(s) end
        obs.travel=math.max(obs.travel,distance(p,s.origin));obs.speed=math.max(obs.speed,speed);obs.ratio=ratio
        -- Require motion and matching gait flag, not merely a successful setter.
        if flag and speed>.15 and obs.travel>.15 and math.abs(ratio-g.ratio)<=.35 then obs.observed=true end
        if t>=1400 or distance(v,p)>=5.3 or obs.travel>=2.2 then
            local ok,why=stop(c);if not ok then return false,why,gaitMetrics(s) end
            s.phase='stop';s.at=c.now()
            return true,'Stopped '..g.name..'; confirming rest before next ratio.',gaitMetrics(s)
        end
    elseif s.phase=='stop' then
        local speed=read(c,'GetEntitySpeed');local stopped=read(c,'IsPedStopped')
        if t>=400 and stopped==true and finite(speed) and speed<.15 then
            s.stops=s.stops+1
            if s.i==#gaitSteps then
                s.phase='done'
                for _,x in ipairs(s.gaits) do if not x.observed then return false,'All four gait stimuli executed; one or more expected movement flags not observed.',gaitMetrics(s),true end end
                return true,'All four local gait stimuli and stops observed; jog/run share a native running flag. Direct gait transitions and network animation remain unverified.',gaitMetrics(s),true
            end
            local ok,why=resetPosition(c,s.origin);if not ok then return false,why,gaitMetrics(s) end
            s.phase='reset';s.at=c.now()
            return true,'Resetting owned fixture between gait variants (not motion evidence).',gaitMetrics(s)
        elseif t>=1200 then return false,'Native stop not observed',gaitMetrics(s) end
    elseif s.phase=='reset' then
        if distance(p,s.origin)<=.5 then s.i=s.i+1;return beginGait(c)
        elseif t>=600 then return false,'Reset not observed',gaitMetrics(s) end
    elseif s.phase=='done' then return true,'Local gait observations complete.',gaitMetrics(s),true
    else return false,'Unknown local gait phase' end
    return true,nil,gaitMetrics(s)
end
A.F2.privateSequence={required={'TaskWalkAway','ClearPedTasks','TaskStandStill','GetEntitySpeed','IsPedStopped','IsPedWalking','IsPedRunning','IsPedSprinting','SetPedDesiredMoveBlendRatio','GetPedDesiredMoveBlendRatio','GetGroundZFor_3dCoord','GetGamePool','SetEntityCoordsNoOffset','vector3'},description='Finite walk/jog/run/sprint locomotion probe; confirms actual motion and gait, resets between variants.',coverage='partial',sequence=true,action=gaitAction,tick=gaitTick}

-- TASK_DUCK has the typed entity/int signature in VI:MP's own native table;
-- a bounded positive duration requests a short duck. A readback must show
-- the actual duck flag and then its exit. This does not claim crouch-walking
-- or stealth mode. Restrict to an owned local-visual fixture.
local function duckMetrics(s)
    return {metric('Duck flag',s.ducked and 'observed' or 'not observed'),metric('Standing recovery',s.recovered and 'observed' or 'not observed'),metric('Duck observed duration',s.duckDuration or 0,'ms')}
end
A.F5={required={'TaskDuck','IsPedDucking','TaskStandStill','ClearPedTasks','GetEntitySpeed','IsPedStopped','GetGroundZFor_3dCoord','GetGamePool'},description='Finite duck task with actual duck and standing readback; crouch locomotion/stealth pending.',coverage='partial',sequence=true,privateOnly=true,
    action=function(c)
        if c.mode~='local-visual' then return false,'Duck fixture requires private loopback QA' end
        local s,why=scene(c);if not s then return false,why end
        if not ground(c,s.origin) or not clearNear(c,s.origin) or read(c,'IsPedDucking')~=false then return false,'Duck fixture must start on clear level ground, not already ducking' end
        local ok,err=mutate(c,'ClearPedTasks',false,false);if not ok then return false,err end
        s.phase='prepare-duck';s.at=c.now();s.ducked=false;s.recovered=false
        return true,'Preparing bounded duck fixture.',duckMetrics(s)
    end,
    tick=function(c)
        local s=c.state;local p,why=scope(c);if not p then return false,why end
        if distance(p,s.origin)>.75 or not ground(c,p) or not clearNear(c,p) then return false,'Duck fixture left its clear level anchor',duckMetrics(s) end
        local t=elapsed(c.now(),s.at);local duck=read(c,'IsPedDucking')
        if type(duck)~='boolean' then return false,'Duck flag readback unavailable',duckMetrics(s) end
        if s.phase=='prepare-duck' and t>=100 then
            local ok,err=mutate(c,'TaskDuck',1800);if not ok then return false,err,duckMetrics(s) end
            s.phase='duck';s.at=c.now()
            return true,'Requested duck; waiting for native state.',duckMetrics(s)
        elseif s.phase=='duck' then
            if duck then s.ducked=true;s.duckStart=s.duckStart or c.now();s.duckDuration=elapsed(c.now(),s.duckStart) end
            if t>=1800 then
                local ok,err=stop(c);if not ok then return false,err,duckMetrics(s) end
                s.phase='recover';s.at=c.now()
                return true,'Requested stand; observing recovery.',duckMetrics(s)
            end
        elseif s.phase=='recover' then
            local speed=read(c,'GetEntitySpeed')
            if t>=300 and not duck and read(c,'IsPedStopped')==true and finite(speed) and speed<.15 then
                s.recovered=true;s.phase='done'
                if not s.ducked then return false,'Duck task requested but the duck flag was never observed.',duckMetrics(s),true end
                return true,'Duck and stationary recovery observed locally; stealth movement and network animation remain unverified.',duckMetrics(s),true
            elseif t>=1200 then return false,'Standing recovery was not observed.',duckMetrics(s) end
        elseif s.phase=='done' then return true,'Duck observation complete.',duckMetrics(s),true end
        return true,nil,duckMetrics(s)
    end}
local function req(base,...)
    local t={};for _,v in ipairs(base) do t[#t+1]=v end;for i=1,select('#',...) do t[#t+1]=select(i,...) end;return t
end
A.F3={required=req(walkReq,'TaskTurnPedToFaceCoord'),description='Bounded walk, sudden stop and return turn; strafe not simulated.',coverage='partial',
    action=function(c) return boundedWalkAction(c,true,false) end,tick=boundedWalkTick}
A.F14={required=req(walkReq,'GetEntityHealth','SetEntityHealth','IsEntityDead'),description='Health-reduced living ped with bounded walk; injured gait requires visual review.',coverage='partial',
    action=function(c) return boundedWalkAction(c,false,true) end,tick=boundedWalkTick}
-- Headings in VI:MP's game API are radians (docs/CLIENT-API.md). Report human-readable degrees.
local function headingDeltaDegrees(a,b)
    if not finite(a) or not finite(b) then return nil end
    return math.deg(math.abs(((a-b+math.pi)%(2*math.pi))-math.pi))
end
local function turnMetrics(s)
    return {metric('Turns with heading change',s.turns),metric('Max heading delta',rounded(s.maxDelta),'deg'),
        metric('Max travel from anchor',rounded(s.maxTravel),'m'),metric('Stand observed',s.stopped and 'yes' or 'not observed'),
        metric('Unobserved turns',s.misses)}
end
local function prepareTurn(c)
    local ok,why=mutate(c,'ClearPedTasks',false,false)
    if not ok then return false,why end
    c.state.at=c.now();c.state.phase='prepare-turn'
    return true,'Preparing turn; releasing previous stand task.',turnMetrics(c.state)
end
local function issueTurn(c)
    local s=c.state;local p=coord(c);if not p then return false,'Invalid ped position' end
    local before=read(c,'GetEntityHeading')
    if not finite(before) then return false,'Cannot read fixture heading before turn' end
    s.direction=not s.direction;s.headingBefore=before;s.cycleMax=0;s.headingReads=0
    -- Relative quarter-turn, not a fixed world direction that may already match the actor.
    -- GTA build heading convention: forward=(-sin(h),cos(h)); h is radians.
    local target=before+(s.direction and math.pi/2 or -math.pi/2)
    local ok,why=mutate(c,'TaskTurnPedToFaceCoord',vector3(p.x-3*math.sin(target),p.y+3*math.cos(target),p.z),1800)
    if not ok then return false,why end
    s.at=c.now();s.phase='turn'
    return true,'Turn task requested; waiting for actual heading change.',turnMetrics(s)
end
A.F1={required={'TaskTurnPedToFaceCoord','TaskStandStill','ClearPedTasks','GetEntityHeading','IsPedStopped','GetEntitySpeed','vector3'},description='Stand, alternate quarter turns on the spot using native tasks; local heading readback in degrees.',coverage='partial',
    action=function(c)
        local s,why=scene(c);if not s then return false,why end
        s.turns=0;s.maxDelta=0;s.maxTravel=0;s.stopped=false;s.misses=0;s.consecutiveMisses=0
        return prepareTurn(c)
    end,
    tick=function(c)
        local s=c.state;local p,why=scope(c);if not p then return false,why end
        local travel=distance(p,s.origin);s.maxTravel=math.max(s.maxTravel,travel)
        if travel>1.5 then return false,'Stationary-turn fixture left its anchor',turnMetrics(s) end
        local t=elapsed(c.now(),s.at)
        if s.phase=='prepare-turn' then
            -- The inspector ticks every 250 ms. Let the clear complete on a different game frame.
            if t>=100 then return issueTurn(c) end
        elseif s.phase=='turn' then
            local delta=headingDeltaDegrees(read(c,'GetEntityHeading'),s.headingBefore)
            if delta then
                s.headingReads=s.headingReads+1;s.cycleMax=math.max(s.cycleMax,delta);s.maxDelta=math.max(s.maxDelta,delta)
            end
            if t>=1850 then
                local observed=s.headingReads>0 and s.cycleMax>=10
                if observed then s.turns=s.turns+1;s.consecutiveMisses=0
                else s.misses=s.misses+1;s.consecutiveMisses=s.consecutiveMisses+1 end
                if s.consecutiveMisses>=2 then
                    return false,'Two turn tasks produced no measured heading change; inspect native task/visibility.',turnMetrics(s)
                end
                local ok,err=mutate(c,'ClearPedTasks',false,false);if not ok then return false,err,turnMetrics(s) end
                s.phase='prepare-stand';s.at=c.now()
                return true,observed and 'Heading changed; local observation only.' or 'Turn unobserved; will retry after stand.',turnMetrics(s)
            end
        elseif s.phase=='prepare-stand' then
            if t>=100 then
                local ok,err=mutate(c,'TaskStandStill',700);if not ok then return false,err,turnMetrics(s) end
                s.phase='stand';s.at=c.now()
                return true,'Observing bounded stand before next turn.',turnMetrics(s)
            end
        elseif s.phase=='stand' then
            local speed=read(c,'GetEntitySpeed')
            s.stopped=s.stopped or read(c,'IsPedStopped')==true or (finite(speed) and speed<0.1)
            if t>=850 then return prepareTurn(c) end
        else
            return false,'Unknown local turn fixture phase',turnMetrics(s)
        end
        return true,nil,turnMetrics(s)
    end}
-- Finite private turning recipes: F1 measures two opposed quarter-turns;
-- F3 observes a moving actor, the abrupt stop and actual ~180 degree reversal.
-- Tasks only: no teleport, artificial heading assignment or fabricated strafe.
local function finiteTurnMetrics(s)
    return {metric('Walking movement',s.walkObserved and 'observed' or 'not observed'),
        metric('Max travel',rounded(s.travel or 0),'m'),metric('Stops observed',s.stops or 0),
        metric('Turns observed',s.completed or 0),metric('Max heading delta',rounded(s.maxHeading or 0),'deg')}
end
local turnReq={'TaskTurnPedToFaceCoord','TaskStandStill','ClearPedTasks','GetEntityHeading','IsPedStopped','GetEntitySpeed','GetGroundZFor_3dCoord','GetGamePool','vector3'}
local function startFiniteTurn(c,s,p)
    local ok,why=mutate(c,'ClearPedTasks',false,false);if not ok then return false,why end
    s.turnOrigin=p;s.phase='turn-prepare';s.at=c.now()
    return true,'Preparing native heading task.',finiteTurnMetrics(s)
end
local function turnFixtureAction(c,moving)
    if c.mode~='local-visual' then return false,'Finite turn fixture needs private loopback QA' end
    local s,why=scene(c);if not s then return false,why end
    s.moving=moving;s.completed=0;s.stops=0;s.maxHeading=0;s.travel=0;s.walkObserved=false;s.turns=moving and 1 or 2;s.turnIndex=1
    local p=s.origin
    if not ground(c,p) or not clearNear(c,p) then return false,'Turn scene not clear/level' end
    if not moving then return startFiniteTurn(c,s,p) end
    if distance(s.origin,s.viewer)>3.5 then return false,'Walking turn fixture requires a nearby clear scene' end
    local dx,dy=p.x-s.viewer.x,p.y-s.viewer.y
    local len=math.sqrt(dx*dx+dy*dy)
    if len<1.5 then return false,'No safe walking corridor' end
    for _,d in ipairs({1,2}) do
        local q={x=p.x+dx/len*d,y=p.y+dy/len*d,z=p.z}
        if not ground(c,q) or not clearNear(c,q) then return false,'Walking corridor not clear/level' end
    end
    local ok,why=walk(c);if not ok then return false,why end
    return true,'Walking before sudden stop and 180-degree native turn.',finiteTurnMetrics(s)
end
local function turnFixtureTick(c)
    local s=c.state;local p,v=scope(c);if not p then return false,v end
    if not ground(c,p) or not clearNear(c,p) then return false,'Actual turn fixture left clear level ground',finiteTurnMetrics(s) end
    local t=elapsed(c.now(),s.at);local speed=read(c,'GetEntitySpeed')
    if not finite(speed) or speed<0 then return false,'Movement readback unavailable',finiteTurnMetrics(s) end
    s.travel=math.max(s.travel,distance(p,s.origin))
    if s.phase=='walk' then
        s.walkObserved=s.walkObserved or (read(c,'IsPedWalking')==true and speed>.15 and s.travel>.15)
        if t>=1400 or s.travel>=2.2 or distance(v,p)>=5.3 then
            local ok,why=stop(c);if not ok then return false,why end
            s.phase='walk-stop';s.at=c.now()
            return true,'Abrupt native stop requested; waiting for stopped readback.',finiteTurnMetrics(s)
        end
    elseif s.phase=='walk-stop' then
        if t>=250 and read(c,'IsPedStopped')==true and speed<.15 then
            s.stops=s.stops+1
            if not s.walkObserved then return false,'Walking flag and displacement not observed before stop.',finiteTurnMetrics(s) end
            return startFiniteTurn(c,s,p)
        elseif t>=1200 then return false,'Requested stop not observed.',finiteTurnMetrics(s) end
    elseif s.phase=='turn-prepare' then
        if distance(p,s.turnOrigin)>.75 then return false,'Ped left stationary turn anchor',finiteTurnMetrics(s) end
        if t>=100 then
            local h=read(c,'GetEntityHeading');if not finite(h) then return false,'Heading readback unavailable' end
            s.before=h;s.request=s.moving and math.pi or (s.turnIndex==1 and math.pi/2 or -math.pi/2)
            local target=h+s.request
            local ok,why=mutate(c,'TaskTurnPedToFaceCoord',vector3(p.x-3*math.sin(target),p.y+3*math.cos(target),p.z),1800)
            if not ok then return false,why end
            s.phase='turn';s.at=c.now()
            return true,'Requested '..math.abs(math.deg(s.request))..' degree native turn.',finiteTurnMetrics(s)
        end
    elseif s.phase=='turn' then
        if distance(p,s.turnOrigin)>.75 then return false,'Stationary turn left the anchor',finiteTurnMetrics(s) end
        local h=read(c,'GetEntityHeading')
        local d=headingDeltaDegrees(h,s.before)
        if not d then return false,'Heading readback unavailable during turn',finiteTurnMetrics(s) end
        s.maxHeading=math.max(s.maxHeading,d)
        if t>=1850 then
            local finalError=headingDeltaDegrees(h,s.before+s.request)
            if finalError>(s.moving and 30 or 20) then return false,'Requested heading was never reached within angular tolerance.',finiteTurnMetrics(s) end
            s.completed=s.completed+1
            local ok,why=stop(c);if not ok then return false,why end
            s.phase='turn-stop';s.at=c.now()
            return true,'Measured heading change within target tolerance; confirming rest.',finiteTurnMetrics(s)
        end
    elseif s.phase=='turn-stop' then
        if distance(p,s.turnOrigin)>.75 then return false,'Ped drifted away during turn recovery',finiteTurnMetrics(s) end
        if t>=400 and read(c,'IsPedStopped')==true and speed<.15 then
            s.stops=s.stops+1
            if s.turnIndex<s.turns then s.turnIndex=s.turnIndex+1;return startFiniteTurn(c,s,p) end
            s.phase='done'
            return true,s.moving and 'Observed walking, abrupt stop, near-180-degree turn and rest; strafe and network sync unverified.' or 'Observed opposed 90-degree turns and rest in place; network sync unverified.',finiteTurnMetrics(s),true
        elseif t>=1200 then return false,'Turn recovery did not settle',finiteTurnMetrics(s) end
    elseif s.phase=='done' then return true,'Local turn observation complete.',finiteTurnMetrics(s),true
    else return false,'Unknown finite turn state' end
    return true,nil,finiteTurnMetrics(s)
end
A.F1.privateSequence={required=turnReq,description='Finite opposed 90-degree turns and verified rests.',coverage='partial',sequence=true,action=function(c)return turnFixtureAction(c,false) end,tick=turnFixtureTick}
A.F3.privateSequence={required=req(turnReq,'TaskWalkAway','IsPedWalking'),description='Finite walk, abrupt stop, measured near-180-degree native turn and rest; strafe pending.',coverage='partial',sequence=true,action=function(c)return turnFixtureAction(c,true) end,tick=turnFixtureTick}

local jumpReq={'TaskJump','IsPedJumping','IsEntityInAir','IsPedFalling','IsPedStopped','GetEntitySpeed'}
local function issueJump(c)
    local s=c.state;local p=coord(c);if not p then return false,'Jump origin unavailable' end
    s.jumpZ=p.z;s.phase='jump';s.at=c.now();s.jumpSeen=false;s.airSeen=false;s.fallSeen=false;s.maxRise=0
    return mutate(c,'TaskJump',false)
end
local function jumpAction(c)
    local s,why=scene(c);if not s then return false,why end
    s.cycles=0;s.landed=0
    return issueJump(c)
end
local function jumpTick(c)
    local s=c.state;local p,why=scope(c);if not p then return false,why end
    local t=elapsed(c.now(),s.at);local airborne=read(c,'IsEntityInAir')==true;local jumping=read(c,'IsPedJumping')==true;local falling=read(c,'IsPedFalling')==true
    if s.phase=='jump' then
        s.maxRise=math.max(s.maxRise,p.z-s.jumpZ)
        s.jumpSeen=s.jumpSeen or jumping;s.airSeen=s.airSeen or airborne;s.fallSeen=s.fallSeen or falling
        if (s.airSeen or s.fallSeen) and not airborne and not falling and not jumping and t>450 then
            s.landed=s.landed+1;s.phase='rest';s.at=c.now()
        elseif t>2200 then
            if airborne or jumping or falling then return false,'Jump did not settle within local safety window' end
            s.phase='rest';s.at=c.now()
        else return true end
        s.cycles=s.cycles+1
        return true,s.landed>0 and 'Air-to-ground transition observed; review animation. No sync verdict.' or 'Jump stimulus requested; no air-to-ground transition confirmed.',
            {metric('Jump flag',s.jumpSeen and 'observed' or 'not observed'),metric('Falling flag',s.fallSeen and 'observed' or 'not observed'),
             metric('Vertical rise',rounded(s.maxRise),'m'),metric('Landings',s.landed),metric('Attempts',s.cycles)}
    elseif s.phase=='rest' and t>=950 then
        if airborne or jumping or falling then return false,'Ped is not grounded for next attempt' end
        return issueJump(c)
    end
    return true
end
A.F7={required=jumpReq,description='Standing jump and landing readback, repeated on safe ground; running jump not implemented.',coverage='partial',action=jumpAction,tick=jumpTick}
A.F9={required=jumpReq,description='Small standing jump descent and landing only; no ledge fall or roll.',coverage='partial',action=jumpAction,tick=jumpTick}
A.F15={required={'SetEntityCoordsNoOffset','GetGroundZFor_3dCoord','GetGamePool','TaskStandStill','ClearPedTasks','vector3'},description='Local script teleport between verified nearby points; no respawn or remote player teleport.',coverage='partial',
    action=function(c)
        local s,why=scene(c);if not s then return false,why end
        local dx,dy=s.origin.x-s.viewer.x,s.origin.y-s.viewer.y
        local length=math.sqrt(dx*dx+dy*dy);if length<1.5 then return false,'No room for safe teleport fixture' end
        -- Tangential offset, avoiding teleport toward the viewer.
        s.other={x=s.origin.x-dy/length*1.5,y=s.origin.y+dx/length*1.5,z=s.origin.z}
        if not ground(c,s.origin) or not ground(c,s.other) or not clearNear(c,s.other) or distance(s.viewer,s.other)>6.0 then return false,'Teleport endpoints not confirmed on nearby ground' end
        local ok,err=stop(c);if not ok then return false,err end
        s.toOther=true;s.moves=0;s.maxObserved=0;s.phase='wait';s.at=c.now()
        return true,'Preparing two local teleport points.'
    end,
    tick=function(c)
        local s=c.state;local p,why=scope(c);if not p then return false,why end
        local t=elapsed(c.now(),s.at)
        if s.phase=='wait' and t>=1200 then
            local dest=s.toOther and s.other or s.origin
            s.before=p;s.dest=dest
            local ok,err=resetPosition(c,dest);if not ok then return false,err end
            s.phase='verify';s.at=c.now()
            return true,'Local script teleport requested; waiting for coordinate readback.'
        elseif s.phase=='verify' then
            if distance(p,s.dest)<=0.35 then
                s.moves=s.moves+1;s.maxObserved=math.max(s.maxObserved,distance(p,s.before));s.phase='wait';s.toOther=not s.toOther;s.at=c.now()
                return true,'Local endpoint reached; visual review only.',{metric('Teleport endpoints reached',s.moves),metric('Max observed displacement',rounded(s.maxObserved),'m')}
            elseif t>=650 then return false,'Teleport endpoint was not reached' end
        end
        return true
    end}
-- Model and hands-up remain no-op/visual-only when used by the original inspector;
-- include explicit adapters so callers never need a duplicate hardcoded action path.
A.L1={required={},description='Verify a locally created non-player ped model and camera; no player model assignment.',coverage='partial',
    action=function(c) local s,why=scene(c);return s~=nil,why or 'Local ped model visible; no network evidence' end}
A.N5={required={'TaskHandsUp'},description='Local ped hands-up response only; no flee, cower, flinch, or remote reaction.',coverage='partial',
    action=function(c)
        local s,why=scene(c);if not s then return false,why end
        return mutate(c,'TaskHandsUp',-1,s.viewerPed,-1,0)
    end,
    tick=function(c) local p,why=scope(c);if not p then return false,why end;return true end}
