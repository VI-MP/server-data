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
-- Native task recipes cross-checked with the owner's VI:MP tree at
-- 257a4ba072325926a879fb3428bf8506d2ef80c0:
-- vimp.cpp:4631 (moving TaskJump true); 4813,4851 (TaskGoToCoordAnyMeans
-- with a null vehicle, false, zero flags, range default zero); animsync.h:
-- 436-461 (knockout duration reset/ragdoll and TaskClimb false).
-- All scenarios mutate only the disposable local non-player ped. Every
-- positive observation requires actual native readbacks, never just a task.
local function horiz(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)end
local function floorAt(c,p,z)
    if not owned(c) then return nil end
    local ok,found,h=pcall(GetGroundZFor_3dCoord,p.x,p.y,z+1.5)
    if ok and found==true and finite(h) then return h end
end
local function airFlags(c)
    local a,j,f=read(c,'IsEntityInAir'),read(c,'IsPedJumping'),read(c,'IsPedFalling')
    if type(a)~='boolean' or type(j)~='boolean' or type(f)~='boolean' then return nil end
    return {air=a,jump=j,fall=f}
end
local function standing(c)
    local f=airFlags(c);local speed=read(c,'GetEntitySpeed')
    return f and not f.air and not f.jump and not f.fall and read(c,'IsPedStopped')==true and finite(speed) and speed<.15
end
local function flatFootprint(c,p)
    if not ground(c,p) or not clearNear(c,p) then return false end
    for _,v in ipairs({{.35,0},{-.35,0},{0,.35},{0,-.35}}) do
        local q={x=p.x+v[1],y=p.y+v[2],z=p.z}
        local g=floorAt(c,q,p.z)
        if not finite(g) or math.abs(g-p.z)>.3 or not clearNear(c,q) then return false end
    end
    return true
end
local function flatAirScope(c,s,p,limits)
    if p.z<s.origin.z-.45 or p.z>s.origin.z+limits.height or horiz(p,s.origin)>limits.horizontal then return false end
    local g=floorAt(c,p,s.origin.z)
    if not finite(g) or math.abs(g-s.origin.z)>.5 then return false end
    if not s.lastClear or elapsed(c.now(),s.lastClear)>=200 then
        if not clearNear(c,{x=p.x,y=p.y,z=g}) then return false end
        s.lastClear=c.now()
    end
    return true
end
local function airReadback(c,s,p)
    local f=airFlags(c);if not f then return nil end
    local rec=s.airRec
    rec.jump=rec.jump or f.jump;rec.air=rec.air or f.air;rec.fall=rec.fall or f.fall
    rec.rise=math.max(rec.rise,p.z-rec.z0);rec.travel=math.max(rec.travel,horiz(p,rec.p0))
    return f
end
local function jumpObsMetrics(s)
    local out={}
    for _,k in ipairs({'standing','running'}) do
        local v=s.observations[k]
        local msg='not attempted'
        if v then msg=('jump=%s air=%s rise=%.2fm travel=%.2fm land=%s'):format(tostring(v.jump),tostring(v.air),v.rise,v.travel,tostring(v.land==true)) end
        out[#out+1]=metric(k..' jump',msg)
    end
    out[#out+1]=metric('Runup',s.runObserved and 'running flag + movement observed' or 'not observed')
    out[#out+1]=metric('Stationary recoveries',s.recoveries or 0)
    return out
end
local function startFiniteJump(c,s,p,moving)
    local kind=moving and 'running' or 'standing'
    local rec={p0=p,z0=p.z,rise=0,travel=0,jump=false,air=false,fall=false}
    s.observations[kind]=rec;s.airRec=rec;s.jumpKind=kind
    local ok,why=mutate(c,'TaskJump',moving);if not ok then return false,why end
    s.phase='jump';s.at=c.now()
    return true,'Requested '..kind..' jump; waiting for actual airborne/height/landing readbacks.',jumpObsMetrics(s)
end
local function jumpSequenceAction(c)
    if c.mode~='local-visual' then return false,'Jump sequence needs private loopback QA' end
    local s,why=scene(c);if not s then return false,why end
    if distance(s.origin,s.viewer)>3.5 or not flatFootprint(c,s.origin) then return false,'No clear level standing jump fixture' end
    local dx,dy=s.origin.x-s.viewer.x,s.origin.y-s.viewer.y
    local len=math.sqrt(dx*dx+dy*dy)
    if len<1.5 then return false,'No safe running jump corridor' end
    -- Tangential path, away from the observer (not through them); preflight
    -- the whole short runup and likely landing track before any stimulus.
    s.ux=-dy/len;s.uy=dx/len
    for _,d in ipairs({.6,1.2,1.8,2.4,3,3.6}) do
        local q={x=s.origin.x+s.ux*d,y=s.origin.y+s.uy*d,z=s.origin.z}
        if not ground(c,q) or not clearNear(c,q) then return false,'Running jump corridor not clear and level' end
    end
    s.runGoal={x=s.origin.x+s.ux*3,y=s.origin.y+s.uy*3,z=s.origin.z}
    s.observations={};s.recoveries=0;s.runObserved=false
    local ok,err=stop(c);if not ok then return false,err end
    s.phase='wait-standing';s.at=c.now()
    return true,'Waiting for verified stationary takeoff.',jumpObsMetrics(s)
end
local function jumpSequenceTick(c)
    local s=c.state;local p,v=scope(c);if not p then return false,v end
    if not flatAirScope(c,s,p,{height=2.0,horizontal=4.0}) then return false,'Jump trajectory left clear bounded scene',jumpObsMetrics(s) end
    local t=elapsed(c.now(),s.at)
    if s.phase=='wait-standing' then
        if t>=300 and standing(c) then
            local ok,why=mutate(c,'ClearPedTasks',false,false);if not ok then return false,why end
            s.phase='standing-prepared';s.at=c.now()
        elseif t>=1000 then return false,'Standing takeoff not observed',jumpObsMetrics(s) end
    elseif s.phase=='standing-prepared' and t>=100 then
        if not standing(c) then return false,'Standing takeoff lost after clearing tasks',jumpObsMetrics(s) end
        return startFiniteJump(c,s,p,false)
    elseif s.phase=='jump' then
        local f=airReadback(c,s,p);if not f then return false,'Airborne readback unavailable',jumpObsMetrics(s) end
        local rec=s.airRec
        if t>=350 and rec.air and not f.air and not f.jump and not f.fall and math.abs(p.z-s.origin.z)<=.4 then
            rec.land=true
            local ok,why=stop(c);if not ok then return false,why end
            s.phase='jump-recover';s.at=c.now()
            return true,'Actual air-to-ground transition observed; confirming rest.',jumpObsMetrics(s)
        elseif t>=2400 then
            -- A missing air flag must remain missing, but a safely grounded
            -- standing attempt should not prevent the distinct running attempt.
            if s.jumpKind=='standing' and not f.air and not f.jump and not f.fall and math.abs(p.z-s.origin.z)<=.4 then
                local ok,why=stop(c);if not ok then return false,why end
                s.phase='jump-recover';s.at=c.now()
                return true,'Standing jump/landing unobserved; safe recovery before distinct running stimulus.',jumpObsMetrics(s)
            end
            return false,'Jump did not produce a confirmed landing within deadline',jumpObsMetrics(s)
        end
    elseif s.phase=='jump-recover' then
        if t>=300 and standing(c) then
            s.recoveries=s.recoveries+1
            local rec=s.airRec
            local credible=rec.jump and rec.air and rec.land and rec.rise>=.15 and (s.jumpKind~='running' or rec.travel>=.25)
            rec.credible=credible
            if s.jumpKind=='running' then
                s.phase='done'
                if not credible or not s.observations.standing.credible then return false,'Both jumps attempted, but an expected jump flag/height/movement was not observed.',jumpObsMetrics(s),true end
                return true,'Standing and running takeoffs, native jump flags, rise and landings observed; only local fixture readbacks, not animation quality or sync.',jumpObsMetrics(s),true
            end
            local ok,why=resetPosition(c,s.origin);if not ok then return false,why end
            s.phase='run-reset';s.at=c.now()
            return true,'Resetting owned fixture before running takeoff; not movement evidence.',jumpObsMetrics(s)
        elseif t>=1200 then return false,'Post-jump stationary recovery not observed',jumpObsMetrics(s) end
    elseif s.phase=='run-reset' then
        if distance(p,s.origin)<=.4 and standing(c) then
            local ok,why=mutate(c,'ClearPedTasks',false,false);if not ok then return false,why end
            s.phase='run-start';s.at=c.now()
        elseif t>=650 then return false,'Runup reset not confirmed',jumpObsMetrics(s) end
    elseif s.phase=='run-start' and t>=100 then
        local goal=s.runGoal
        local ok,why=mutate(c,'TaskGoToCoordAnyMeans',vector3(goal.x,goal.y,goal.z),2.0,0,false,0,0.0)
        if not ok then return false,why end
        s.phase='runup';s.at=c.now()
        return true,'Running task issued; jump only after actual running flag and displacement.',jumpObsMetrics(s)
    elseif s.phase=='runup' then
        local dx,dy=p.x-s.origin.x,p.y-s.origin.y;local along=dx*s.ux+dy*s.uy
        local lateral=math.abs(dx*s.uy-dy*s.ux)
        local speed=read(c,'GetEntitySpeed');local run=read(c,'IsPedRunning')
        if not finite(speed) or type(run)~='boolean' then return false,'Runup readback unavailable',jumpObsMetrics(s) end
        if along>1.4 or lateral>.75 or t>=1800 then return false,'No verified running takeoff before safe corridor limit',jumpObsMetrics(s) end
        if run and speed>.6 and along>=.25 and lateral<=.45 then
            s.runObserved=true
            -- Do not clear a running ped before TaskJump(ped,true).
            return startFiniteJump(c,s,p,true)
        end
    elseif s.phase=='done' then return true,'Local jump observations complete.',jumpObsMetrics(s),true end
    return true,nil,jumpObsMetrics(s)
end
A.F7.privateSequence={required=req(jumpReq,'TaskGoToCoordAnyMeans','IsPedRunning','ClearPedTasks','TaskStandStill','GetGroundZFor_3dCoord','GetGamePool','SetEntityCoordsNoOffset','vector3'),description='Finite standing and genuinely observed running takeoffs, native jump and landing readbacks.',coverage='partial',sequence=true,tickMs=50,action=jumpSequenceAction,tick=jumpSequenceTick}

-- F9 uses a one-shot placement of ONLY the disposable fixture a short distance
-- above verified level ground. Does not continually place it or fake fall flags:
-- actual falling, descent, landing and stationary recovery must be read back.
local function dropMetrics(s)
    return {metric('Fall flag',s.fell and 'observed' or 'not observed'),metric('Air flag',s.air and 'observed' or 'not observed'),
        metric('Measured initial elevation',rounded(s.top or 0),'m'),metric('Measured descent',rounded(s.descent or 0),'m'),metric('Landing recovery',s.recovered and 'observed' or 'not observed')}
end
local function dropAction(c)
    if c.mode~='local-visual' then return false,'Drop fixture requires private loopback QA' end
    local s,why=scene(c);if not s then return false,why end
    if not flatFootprint(c,s.origin) then return false,'Drop needs an unobstructed level ground footprint' end
    local ok,err=stop(c);if not ok then return false,err end
    s.phase='drop-prepare';s.at=c.now();s.top=0;s.descent=0
    return true,'Preparing short local fall and readback.',dropMetrics(s)
end
local function dropTick(c)
    local s=c.state;local p,v=scope(c);if not p then return false,v end
    if not flatAirScope(c,s,p,{height=1.65,horizontal=.8}) then return false,'Drop fixture left the checked footprint',dropMetrics(s) end
    local t=elapsed(c.now(),s.at);local f=airFlags(c);if not f then return false,'Fall flags unavailable',dropMetrics(s) end
    if s.phase=='drop-prepare' then
        if t>=300 and standing(c) then
            local ok,why=mutate(c,'ClearPedTasks',false,false);if not ok then return false,why end
            s.phase='drop-clear';s.at=c.now()
        elseif t>=1000 then return false,'Drop fixture did not stand still',dropMetrics(s) end
    elseif s.phase=='drop-clear' and t>=100 then
        if not flatFootprint(c,s.origin) or not standing(c) then return false,'Drop origin no longer safe',dropMetrics(s) end
        -- Same typed EVBBBF call used in VI:MP sync; one controlled placement
        -- at 1.1 m, then allow only engine gravity to demonstrate descent.
        local q=s.origin
        local ok,why=mutate(c,'SetEntityCoordsNoOffset',vector3(q.x,q.y,q.z+1.1),false,false,false,-1.0)
        if not ok then return false,why end
        s.phase='falling';s.at=c.now()
        return true,'Short local elevation requested once; waiting for actual descent and fall flags.',dropMetrics(s)
    elseif s.phase=='falling' then
        local h=p.z-s.origin.z
        s.top=math.max(s.top,h);s.descent=math.max(s.descent,s.top-h)
        s.air=s.air or f.air;s.fell=s.fell or f.fall
        if t>=200 and s.air and not f.air and not f.jump and not f.fall and math.abs(h)<=.3 then
            local ok,why=stop(c);if not ok then return false,why end
            s.phase='drop-recover';s.at=c.now()
            return true,'Engine descent returned to ground; checking stationary recovery.',dropMetrics(s)
        elseif t>=2400 then return false,'No verified air-to-ground transition after short placement',dropMetrics(s) end
    elseif s.phase=='drop-recover' then
        if t>=350 and standing(c) then
            s.recovered=true;s.phase='done'
            if not s.fell or s.top<.45 or s.descent<.4 then return false,'Expected falling flag or actual descent not observed.',dropMetrics(s),true end
            return true,'Observed airborne fall, actual downward travel and stationary landing; rolling not tested.',dropMetrics(s),true
        elseif t>=1200 then return false,'Drop recovery did not settle',dropMetrics(s) end
    elseif s.phase=='done' then return true,'Local fall observation complete.',dropMetrics(s),true end
    return true,nil,dropMetrics(s)
end
A.F9.privateSequence={required=req(jumpReq,'ClearPedTasks','TaskStandStill','GetGroundZFor_3dCoord','GetGamePool','SetEntityCoordsNoOffset','vector3'),description='Finite short controlled drop, engine falling flag, descent and stationary landing.',coverage='partial',sequence=true,tickMs=50,action=dropAction,tick=dropTick}

-- F10: reproduce own client's TASK_KNOCKED_OUT recipe on the disposable
-- local actor, no impact/explosion/weapon stimulus, release it via the
-- verified duration setter before requiring actual ragdoll recovery.
local function knockoutMetrics(s)
    return {metric('Ragdoll flag',s.ragdoll and 'observed' or 'not observed'),metric('Falling-over flag',s.fell and 'observed' or 'not observed'),
        metric('Getting-up flag',s.getup and 'observed' or 'not observed'),metric('Stationary recovery',s.recovered and 'observed' or 'not observed'),
        metric('Health',s.hp or 'unread')}
end
A.F10={required={'TaskKnockedOut','TaskKnockedOutSetDuration','SetPedCanRagdoll','IsPedRagdoll','IsPedFallingOver','IsPedGettingUp','IsEntityDead','GetEntityHealth','ClearPedTasks','TaskStandStill','GetEntitySpeed','IsPedStopped','GetGroundZFor_3dCoord','GetGamePool'},description='Finite knockout/ragdoll and recovery using VI:MP own native task; no collision/explosion claims.',coverage='partial',privateOnly=true,sequence=true,tickMs=100,
    action=function(c)
        if c.mode~='local-visual' then return false,'Knockout fixture requires private loopback QA' end
        local s,why=scene(c);if not s then return false,why end
        if not flatFootprint(c,s.origin) or read(c,'IsEntityDead')~=false or read(c,'IsPedRagdoll')~=false then return false,'Knockout needs a live standing disposable fixture on clear ground' end
        local ok,err=stop(c);if not ok then return false,err end
        s.phase='ko-prepare';s.at=c.now()
        return true,'Preparing bounded local knockout.',knockoutMetrics(s)
    end,
    tick=function(c)
        local s=c.state;local p,why=scope(c);if not p then return false,why end
        if distance(p,s.origin)>1.6 or read(c,'IsEntityDead')~=false or not ground(c,{x=p.x,y=p.y,z=s.origin.z}) or not clearNear(c,p) then return false,'Knockout fixture left safe living local footprint',knockoutMetrics(s) end
        local t=elapsed(c.now(),s.at)
        local rag,fall,up=read(c,'IsPedRagdoll'),read(c,'IsPedFallingOver'),read(c,'IsPedGettingUp')
        local hp,speed=read(c,'GetEntityHealth'),read(c,'GetEntitySpeed')
        if type(rag)~='boolean' or type(fall)~='boolean' or type(up)~='boolean' or not finite(hp) or hp<=0 or not finite(speed) or speed<0 then return false,'Knockout readback unavailable',knockoutMetrics(s) end
        s.hp=hp
        if s.phase=='ko-prepare' then
            if t>=300 and read(c,'IsPedStopped')==true and not rag and not fall and not up and speed<.15 then
                local ok,err=mutate(c,'ClearPedTasks',false,false);if not ok then return false,err end
                s.phase='ko-cleared';s.at=c.now()
            elseif t>=1000 then return false,'Knockout actor failed to stand still',knockoutMetrics(s) end
        elseif s.phase=='ko-cleared' and t>=100 then
            local ok,err=mutate(c,'SetPedCanRagdoll',true);if not ok then return false,err end
            ok,err=mutate(c,'TaskKnockedOut',-1,true);if not ok then return false,err end
            s.phase='ko-down';s.at=c.now()
            return true,'Own native knockout requested; waiting for actual ragdoll/down flags.',knockoutMetrics(s)
        elseif s.phase=='ko-down' then
            s.ragdoll=s.ragdoll or rag;s.fell=s.fell or fall
            if s.requireGroundedCycle and t>=1800 and not s.cycleGrounded then
                return false,'No grounded ragdoll observation before recovery deadline; fixture will be released.',knockoutMetrics(s)
            end
            if (t>=1800 or (s.ragdoll and t>=800)) and (not s.requireGroundedCycle or s.cycleGrounded) then
                local ok,err=mutate(c,'TaskKnockedOutSetDuration',0);if not ok then return false,err end
                ok,err=mutate(c,'ClearPedTasks',false,false);if not ok then return false,err end
                s.phase='ko-recovery';s.at=c.now()
                return true,'Knockout duration reset and task cleared; observing recovery.',knockoutMetrics(s)
            end
        elseif s.phase=='ko-recovery' then
            s.getup=s.getup or up
            if t>=400 and not rag and not fall and not up and read(c,'IsPedStopped')==true and speed<.15 then
                local ok,err=mutate(c,'TaskStandStill',-1);if not ok then return false,err end
                s.recovered=true;s.phase='done'
                if not s.ragdoll then return false,'Knockout task executed but native ragdoll flag was never observed.',knockoutMetrics(s),true end
                return true,'Observed actual ragdoll and stationary recovery. Get-up flag reported separately; impacts and explosions not exercised.',knockoutMetrics(s),true
            elseif t>=4000 then return false,'Knockout did not recover before deadline',knockoutMetrics(s) end
        elseif s.phase=='done' then return true,'Local knockout observation complete.',knockoutMetrics(s),true end
        return true,nil,knockoutMetrics(s)
    end}

-- Distinct ragdoll lifecycle case: the same own verified native knockout
-- stimulus, but check observed DOWN → grounded DOWN → getting-up/rest order
-- before recovery, rather than treating a task return as physical contact.
-- IsEntityInAir is only a grounded-state readback, not mesh/contact geometry.
local function cycleMetrics(s)
    return {metric('Baseline standing',s.cycleStand and 'observed' or 'not observed'),
        metric('First ragdoll',s.cycleDown or 'not observed',s.cycleDown and 'ms' or ''),
        metric('Grounded while down',s.cycleGrounded or 'not observed',s.cycleGrounded and 'ms' or ''),
        metric('Getting-up flag',s.cycleUp or 'not observed',s.cycleUp and 'ms' or ''),
        metric('Recovery rest',s.cycleRest or 'not observed',s.cycleRest and 'ms' or '')}
end
A['QA.EXTRA.RAGDOLL.CYCLE']={required=req(A.F10.required,'IsEntityInAir'),description='Finite local ragdoll lifecycle with ordered grounded-down and recovery readbacks.',coverage='partial',sequence=true,privateOnly=true,tickMs=100,
    action=function(c)
        if c.mode~='local-visual' or read(c,'IsEntityInAir')~=false then return false,'Private grounded disposable ragdoll fixture required' end
        local ok,why=A.F10.action(c);if not ok then return false,why end
        local s=c.state;s.requireGroundedCycle=true;s.cycleAt=c.now()
        return true,'Preparing ordered local ragdoll cycle.',cycleMetrics(s)
    end,
    tick=function(c)
        local s=c.state;local p,v=scope(c);if not p then return false,v end
        local air,rag,up=read(c,'IsEntityInAir'),read(c,'IsPedRagdoll'),read(c,'IsPedGettingUp')
        local speed=read(c,'GetEntitySpeed')
        if type(air)~='boolean' or type(rag)~='boolean' or type(up)~='boolean' or not finite(speed) then return false,'Ragdoll cycle readback unavailable',cycleMetrics(s) end
        local t=elapsed(c.now(),s.cycleAt)
        if s.phase=='ko-prepare' and not air and not rag and not up and read(c,'IsPedStopped')==true and speed<.15 then s.cycleStand=true end
        if rag then
            if not s.cycleStand then return false,'No verified standing posture before ragdoll',cycleMetrics(s) end
            s.cycleDown=s.cycleDown or t
            if not air and ground(c,{x=p.x,y=p.y,z=s.origin.z}) then s.cycleGrounded=s.cycleGrounded or t end
        end
        if up then
            if not s.cycleGrounded then return false,'Getting-up flag appeared before grounded-down observation',cycleMetrics(s) end
            s.cycleUp=s.cycleUp or t
        end
        local ok,why,_,done=A.F10.tick(c)
        if not ok then return false,why,cycleMetrics(s) end
        if done then
            if air or rag or up or not s.cycleStand or not s.cycleDown or not s.cycleGrounded or not s.recovered then
                return false,'Ordered grounded-down/recovery cycle not fully observed',cycleMetrics(s),true
            end
            s.cycleRest=t
            return true,'Observed standing → native ragdoll → grounded-down → stable recovery, with get-up flag reported separately. Contact geometry and network animation unverified.',cycleMetrics(s),true
        end
        return true,why,cycleMetrics(s)
    end}

-- F8: discover a nearby conservative low step from actual ground samples,
-- then face it and request the verified TaskClimb(ped,false). A ground step
-- is only a candidate, not proof of climbable geometry: require climbing
-- flag, measured ascent, supported top landing and rest. No prop/model or
-- absolute world coordinates assumed, and no ladder/fence claim.
local function climbMetrics(s)
    return {metric('Candidate step',rounded(s.step or 0),'m'),metric('Climbing flag',s.climbed and 'observed' or 'not observed'),
        metric('Actual ascent',rounded(s.ascent or 0),'m'),metric('Along candidate',rounded(s.along or 0),'m'),
        metric('Top recovery',s.recovered and 'observed' or 'not observed')}
end
A.F8={required={'TaskClimb','IsPedClimbing','TaskTurnPedToFaceCoord','GetEntityHeading','ClearPedTasks','TaskStandStill','GetEntitySpeed','IsPedStopped','GetGroundZFor_3dCoord','GetGamePool','vector3'},description='Finite low-step candidate discovery, native climb request and actual ascent/top recovery; ladders, fences and descent pending.',coverage='partial',privateOnly=true,sequence=true,tickMs=100,
    action=function(c)
        if c.mode~='local-visual' then return false,'Climb requires private loopback QA' end
        local s,why=scene(c);if not s then return false,why end
        if distance(s.origin,s.viewer)>3.5 or not ground(c,s.origin) or not clearNear(c,s.origin) then return false,'No safe base for low climb scan' end
        local dx,dy=s.origin.x-s.viewer.x,s.origin.y-s.viewer.y;local facing=math.atan(dy,dx)
        -- Deterministically scan only the half-circle away from the observer.
        for _,angle in ipairs({0,math.pi/4,-math.pi/4,math.pi/2,-math.pi/2}) do
            local a=facing+angle;local ux,uy=math.cos(a),math.sin(a)
            local function probe(d)
                local q={x=s.origin.x+ux*d,y=s.origin.y+uy*d,z=s.origin.z}
                local h=floorAt(c,q,s.origin.z);if not finite(h) then return nil end
                q.z=h;if not clearNear(c,q) then return nil end
                return h
            end
            local near,top,far,far2=probe(.35),probe(.8),probe(1.2),probe(1.6)
            if finite(near) and finite(top) and finite(far) and finite(far2) and math.abs(near-s.origin.z)<=.25
                and top-s.origin.z>=.45 and top-s.origin.z<=1.15 and math.abs(far-top)<=.2 and math.abs(far2-top)<=.2 then
                s.ux=ux;s.uy=uy;s.step=top-s.origin.z;s.topZ=top;s.heading=math.atan(-ux,uy);break
            end
        end
        if not s.step then return false,'No bounded low-step candidate near the actor; verified obstacle/ladder fixture needed.' end
        local ok,err=mutate(c,'ClearPedTasks',false,false);if not ok then return false,err end
        s.phase='climb-face-prepare';s.at=c.now();s.ascent=0;s.along=0
        return true,'Measured low-step candidate; checking actual heading before climb.',climbMetrics(s)
    end,
    tick=function(c)
        local s=c.state;local p,why=scope(c);if not p then return false,why end
        local dx,dy=p.x-s.origin.x,p.y-s.origin.y
        local along=dx*s.ux+dy*s.uy;local side=math.abs(dx*s.uy-dy*s.ux)
        if horiz(p,s.origin)>2.4 or p.z<s.origin.z-.3 or p.z>s.topZ+.8 or side>.9 or not clearNear(c,p) then return false,'Climb left bounded candidate footprint',climbMetrics(s) end
        local t=elapsed(c.now(),s.at);local h=read(c,'GetEntityHeading')
        local speed=read(c,'GetEntitySpeed');local climbing=read(c,'IsPedClimbing')
        if not finite(h) or not finite(speed) or type(climbing)~='boolean' then return false,'Climb readback unavailable',climbMetrics(s) end
        if s.phase=='climb-face-prepare' and t>=100 then
            local ok,err=mutate(c,'TaskTurnPedToFaceCoord',vector3(p.x+s.ux*2,p.y+s.uy*2,p.z),1500);if not ok then return false,err end
            s.phase='climb-face';s.at=c.now()
        elseif s.phase=='climb-face' then
            if t>=400 and headingDeltaDegrees(h,s.heading)<=25 and horiz(p,s.origin)<=.4 then
                local ok,err=mutate(c,'TaskClimb',false);if not ok then return false,err end
                s.phase='climb';s.at=c.now()
                return true,'Native climb requested toward candidate; actual climb flag and top ascent required.',climbMetrics(s)
            elseif t>=1800 then return false,'Unable to face low-step candidate',climbMetrics(s) end
        elseif s.phase=='climb' then
            s.climbed=s.climbed or climbing;s.ascent=math.max(s.ascent,p.z-s.origin.z);s.along=math.max(s.along,along)
            local g=floorAt(c,p,s.origin.z)
            if t>=350 and s.climbed and not climbing and s.ascent>=.35 and along>=.35 and math.abs(p.z-s.topZ)<=.35 and finite(g) and math.abs(g-s.topZ)<=.25 then
                local ok,err=stop(c);if not ok then return false,err end
                s.phase='climb-rest';s.at=c.now()
                return true,'Observed climbing and elevated supported endpoint; confirming rest.',climbMetrics(s)
            elseif t>=3200 then return false,'Low-step candidate did not produce verified climb/ascent/landing.',climbMetrics(s) end
        elseif s.phase=='climb-rest' then
            if t>=350 and not climbing and read(c,'IsPedStopped')==true and speed<.15 and math.abs(p.z-s.topZ)<=.35 then
                s.recovered=true;s.phase='done'
                return true,'Native climbing flag, measured ascent and supported top rest observed locally. Fence, ladder and descent still untested.',climbMetrics(s),true
            elseif t>=1200 then return false,'Climb top recovery not observed',climbMetrics(s) end
        elseif s.phase=='done' then return true,'Local climb observation complete.',climbMetrics(s),true end
        return true,nil,climbMetrics(s)
    end}

-- Own polishsync.h defines injured movement source as living HP below 60.
-- Compare the same requested local native walking route at original HP and
-- at an observed 50 HP, then restore the exact original health. This tests
-- the real threshold and movement only, not the visual limp animation.
local function injuryMetrics(s)
    return {metric('Original HP',s.hp0 or 'unread'),metric('Low HP',s.low or 'unobserved'),
        metric('Baseline walking',s.baseline and (rounded(s.baseline.speed)..'m/s / '..(s.baseline.move and 'observed' or 'unobserved')) or 'unobserved'),
        metric('Low-HP walking',s.injured and (rounded(s.injured.speed)..'m/s / '..(s.injured.move and 'observed' or 'unobserved')) or 'unobserved'),
        metric('HP restored',s.restored and 'observed' or 'not observed')}
end
local function injuryLeg(c,s)
    local q=s.target
    local current=read(c,'GetEntityHealth')
    if current~=(s.kind=='baseline' and s.hp0 or s.low) or read(c,'IsEntityDead')~=false then return false,'Expected living health state changed',injuryMetrics(s) end
    local rec={speed=0,move=false};s[s.kind]=rec
    local ok,why=mutate(c,'TaskGoToCoordAnyMeans',vector3(q.x,q.y,q.z),1.0,0,false,0,0.0)
    if not ok then return false,why end
    s.phase='injury-walk';s.at=c.now()
    return true,'Walking same local route at verified '..s.kind..' health.',injuryMetrics(s)
end
A.F14.privateSequence={required={'GetEntityHealth','IsEntityDead','SetEntityHealth','TaskGoToCoordAnyMeans','GetEntitySpeed','IsPedWalking','IsPedStopped','ClearPedTasks','TaskStandStill','GetGroundZFor_3dCoord','GetGamePool','SetEntityCoordsNoOffset','vector3'},description='Finite baseline and living low-HP native walks with exact health readback/restoration; visual limp and network sync pending.',coverage='partial',sequence=true,
    action=function(c)
        if c.mode~='local-visual' then return false,'Low-health fixture requires private loopback QA' end
        local s,why=scene(c);if not s then return false,why end
        local hp=read(c,'GetEntityHealth')
        if not finite(hp) or hp%1~=0 or hp<100 or read(c,'IsEntityDead')~=false or distance(s.origin,s.viewer)>3.5 or not flatFootprint(c,s.origin) then return false,'No safe live baseline fixture' end
        s.hp0=hp;s.kind='baseline'
        local dx,dy=s.origin.x-s.viewer.x,s.origin.y-s.viewer.y;local len=math.sqrt(dx*dx+dy*dy)
        if len<1.5 then return false,'No safe walking corridor' end
        s.ux=-dy/len;s.uy=dx/len
        for _,d in ipairs({.5,1,1.5,2}) do
            local q={x=s.origin.x+s.ux*d,y=s.origin.y+s.uy*d,z=s.origin.z}
            if not ground(c,q) or not clearNear(c,q) then return false,'Health comparison route not clear/level' end
            s.target=q
        end
        local ok,err=stop(c);if not ok then return false,err end
        s.phase='injury-ready';s.at=c.now()
        return true,'Preparing intact-health baseline before low-health movement.',injuryMetrics(s)
    end,
    tick=function(c)
        local s=c.state;local p,why=scope(c);if not p then return false,why end
        local dx,dy=p.x-s.origin.x,p.y-s.origin.y
        local along=dx*s.ux+dy*s.uy;local side=math.abs(dx*s.uy-dy*s.ux)
        if along<-.4 or along>2.5 or side>.75 or not ground(c,p) or not clearNear(c,p) or read(c,'IsEntityDead')~=false then return false,'Health fixture left clear living movement corridor',injuryMetrics(s) end
        local speed=read(c,'GetEntitySpeed');local hp=read(c,'GetEntityHealth');local t=elapsed(c.now(),s.at)
        if not finite(speed) or speed<0 or not finite(hp) or hp<=0 then return false,'Health/movement readback unavailable',injuryMetrics(s) end
        if s.phase=='injury-ready' then
            if t>=300 and read(c,'IsPedStopped')==true and speed<.15 then
                local ok,err=mutate(c,'ClearPedTasks',false,false);if not ok then return false,err end
                s.phase='injury-start';s.at=c.now()
            elseif t>=1200 then return false,'Health fixture baseline/low-HP start did not settle',injuryMetrics(s) end
        elseif s.phase=='injury-start' and t>=100 then return injuryLeg(c,s)
        elseif s.phase=='injury-walk' then
            if hp~=(s.kind=='baseline' and s.hp0 or s.low) then return false,'Expected health changed during movement',injuryMetrics(s) end
            local rec=s[s.kind];rec.speed=math.max(rec.speed,speed)
            rec.move=rec.move or (read(c,'IsPedWalking')==true and speed>.15 and along>.15)
            if distance(p,s.target)<=.5 and rec.move then
                local ok,err=stop(c);if not ok then return false,err end
                s.phase='injury-rest';s.at=c.now()
                return true,'Observed same-route actual walking; checking rest.',injuryMetrics(s)
            elseif t>=4200 then return false,'Health movement endpoint or walking flag not observed',injuryMetrics(s) end
        elseif s.phase=='injury-rest' then
            if t>=350 and read(c,'IsPedStopped')==true and speed<.15 then
                if s.kind=='baseline' then
                    local ok,err=resetPosition(c,s.origin);if not ok then return false,err end
                    s.phase='injury-reset';s.at=c.now()
                    return true,'Healthy baseline observed; resetting owned fixture for controlled low HP.',injuryMetrics(s)
                end
                local ok,err=mutate(c,'SetEntityHealth',s.hp0,0,false,false);if not ok then return false,err end
                s.phase='injury-restore';s.at=c.now()
            elseif t>=1200 then return false,'Health movement recovery not observed',injuryMetrics(s) end
        elseif s.phase=='injury-reset' then
            if distance(p,s.origin)<=.4 and read(c,'IsPedStopped')==true and speed<.15 then
                -- 50 is below the verified own source threshold of 60.
                -- Read exact live HP before requesting any movement.
                local ok,err=mutate(c,'SetEntityHealth',50,0,false,false);if not ok then return false,err end
                s.phase='injury-low';s.at=c.now()
            elseif t>=650 then return false,'Baseline reset not confirmed',injuryMetrics(s) end
        elseif s.phase=='injury-low' then
            if hp==50 and read(c,'IsEntityDead')==false then
                s.low=hp;s.kind='injured';s.phase='injury-ready';s.at=c.now()
            elseif t>=650 then return false,'Living health below 60 not verified',injuryMetrics(s) end
        elseif s.phase=='injury-restore' then
            if hp==s.hp0 and read(c,'IsEntityDead')==false then
                s.restored=true;s.phase='done'
                return true,'Measured baseline and living HP 50 walks on matching route and exact restored HP; visual injury gait and sync unverified.',injuryMetrics(s),true
            elseif t>=650 then return false,'Original fixture health not restored',injuryMetrics(s) end
        elseif s.phase=='done' then return true,'Local low-health observation complete.',injuryMetrics(s),true end
        return true,nil,injuryMetrics(s)
    end}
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
