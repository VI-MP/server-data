-- Second batch of local visual adapters. Load after locomotion.lua, before client.lua.
-- Every adapter is partial and records native observations only; never a network or animation verdict.
local A=assert(QAPlaybackAdapters,'load locomotion.lua first')
local function fin(n) return type(n)=='number' and n==n and math.abs(n)<1e7 end
local function pos(v) if v and fin(v.x) and fin(v.y) and fin(v.z) then return {x=v.x,y=v.y,z=v.z} end end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
local function elapsed(a,b) return (a-b)&0xffffffff end
local function r(n) return math.floor(n*100+.5)/100 end
local function m(label,value,unit) return {label=label,value=value,unit=unit or ''} end
local function req(base,...)
    local out={};for _,n in ipairs(base or {}) do out[#out+1]=n end
    for i=1,select('#',...) do out[#out+1]=select(i,...) end
    return out
end
local function own(c)
    return c and type(c.handle)=='number' and c.handle>0 and c.own()==true and
      c.handle~=PlayerPedId() and DoesEntityExist(c.handle)==true and IsEntityAPed(c.handle)==true and
      IsPedAPlayer(c.handle)==false and NetworkGetEntityIsNetworked(c.handle)==false
end
local function read(c,name,...)
    if not own(c) or type(_ENV[name])~='function' then return nil end
    local ok,v=pcall(_ENV[name],c.handle,...);if ok then return v end
end
local function mutate(c,name,...)
    if not own(c) then return false,'Fixture ownership lost' end
    if type(_ENV[name])~='function' then return false,'Missing native '..name end
    local ok,result=pcall(_ENV[name],c.handle,...)
    if not ok or result==false then return false,'Native failed: '..name end
    return true
end
local function coords(c) return pos(read(c,'GetEntityCoords',false)) end
local function player()
    local h=PlayerPedId()
    if type(h)~='number' or h<=0 or not DoesEntityExist(h) or not IsEntityAPed(h) then return nil end
    local ok,p=pcall(GetEntityCoords,h,false)
    if ok then return pos(p),h end
end
local function init(c)
    local s=c.state;if not own(c) or type(s)~='table' then return nil,'Local fixture unavailable' end
    s.origin=coords(c);s.viewer,s.viewerPed=player()
    if not s.origin or not s.viewer or distance(s.origin,s.viewer)<1.5 or distance(s.origin,s.viewer)>5.5 then
        return nil,'Choose a clear nearby local scene'
    end
    local anchor=pos(c.anchor)
    if anchor and distance(anchor,s.viewer)>1 then return nil,'Viewer moved during preparation' end
    s.at=c.now()
    return s
end
local function safe(c)
    local s=c.state
    local p=coords(c);local v,h=player()
    if not p or not v or h~=s.viewerPed or distance(v,s.viewer)>1 or distance(v,p)>=8 or distance(s.viewer,p)>=8 then
        return nil,'Fixture/observer left a bounded scene'
    end
    return p,v
end
local function clear(c,p)
    if not own(c) then return false end
    for _,pool in ipairs({{'CPed',1.35},{'CVehicle',3.0}}) do
        local ok,list=pcall(GetGamePool,pool[1])
        if not ok or type(list)~='table' or #list>4096 then return false end
        for _,h in ipairs(list) do
            if type(h)~='number' or h<=0 then return false end
            if h~=c.handle and DoesEntityExist(h)==true then
                local yes,v=pcall(GetEntityCoords,h,false);v=yes and pos(v) or nil
                if not v or distance(p,v)<=pool[2] then return false end
            end
        end
    end
    return true
end
local function ground(c,p)
    if not own(c) then return nil end
    local ok,found,z=pcall(GetGroundZFor_3dCoord,p.x,p.y,p.z+1.5)
    if ok and found==true and fin(z) and math.abs(z-p.z)<=1.25 then return z end
end
local function stop(c)
    local ok,why=mutate(c,'ClearPedTasks',false,false);if not ok then return false,why end
    return mutate(c,'TaskStandStill',-1)
end
-- One-shot bounded walk along a locally selected, pre-inspected slope or doorway.
-- No pathfinding guesses, warp or clearing nearby world; task may choose a different path,
-- so require actual sampled ground/interior observations before reporting even partial evidence.
local routeReq={'TaskWalkAway','ClearPedTasks','TaskStandStill','GetGroundZFor_3dCoord','GetGamePool','GetEntitySpeed','IsPedWalking','IsPedStopped','vector3'}
local function interiorAt(c,p)
    if not own(c) then return nil end
    local ok,v=pcall(GetInteriorAtCoords,vector3(p.x,p.y,p.z+.4))
    if ok and fin(v) and v>=0 and v%1==0 then return v end
end
local function routeMetrics(s)
    if s.kind=='door' then
        return {m('Path interior candidate',s.interiorTarget),m('Observed interior start',s.interiorOrigin),
            m('Observed interior current',s.interiorCurrent),m('Interior changes',s.changed),m('Travel',r(s.travel),'m')}
    end
    return {m('Slope preview range',r(s.plannedRise),'m'),m('Observed ground range',r(s.maxGround-s.minGround),'m'),
        m('Travel',r(s.travel),'m'),m('Walk flag',s.walked and 'observed' or 'not observed'),m('Peak speed',r(s.speed),'m/s')}
end
local function routeAction(c,kind)
    local s,why=init(c);if not s then return false,why end
    s.kind=kind;s.travel=0;s.speed=0;s.walked=false;s.changed=0
    local g=ground(c,s.origin)
    if not g then return false,'No confirmed start ground' end
    s.maxGround=g;s.minGround=g;s.plannedRise=0
    local dx,dy=s.origin.x-s.viewer.x,s.origin.y-s.viewer.y
    local len=math.sqrt(dx*dx+dy*dy)
    if len<1.5 then return false,'No room to inspect a nearby route' end
    dx,dy=dx/len,dy/len
    local min,max,last=g,g,g
    if kind=='door' then
        local i=read(c,'GetInteriorFromEntity')
        if not fin(i) or i<0 or i%1~=0 then return false,'Interior ID unavailable' end
        s.interiorOrigin=i;s.interiorCurrent=i;s.interiorTarget=i
    end
    for _,d in ipairs({.7,1.4,2.1}) do
        local p={x=s.origin.x+dx*d,y=s.origin.y+dy*d,z=last}
        local z=ground(c,p)
        if not z or math.abs(z-last)>.65 or not clear(c,{x=p.x,y=p.y,z=z}) then return false,'Choose an unobstructed gentle slope or doorway close to the fixture' end
        last=z;min=math.min(min,z);max=math.max(max,z)
        if kind=='door' then
            local id=interiorAt(c,{x=p.x,y=p.y,z=z})
            if id==nil then return false,'Interior path preflight unavailable' end
            if id~=s.interiorOrigin then s.interiorTarget=id end
        end
    end
    s.plannedRise=max-min
    if kind=='door' and s.interiorTarget==s.interiorOrigin then return false,'No interior boundary on the short path: place viewer near an open doorway' end
    if kind~='door' and s.plannedRise<.20 then return false,'Flat terrain: choose a nearby gentle slope to execute this case' end
    local ok,err=mutate(c,'TaskWalkAway',s.viewerPed)
    if not ok then return false,err end
    s.at=c.now();s.phase='walk'
    return true,'Bounded native route requested; actual terrain/interior readback required.',routeMetrics(s)
end
local function routeTick(c)
    local s=c.state;local p,v=safe(c);if not p then return false,v end
    if s.phase=='done' then return true end
    local t=elapsed(c.now(),s.at)
    local g=ground(c,p)
    if not g then return false,'Terrain readback lost' end
    if g<s.minGround-.7 or g>s.maxGround+.7 then return false,'Unexpected terrain drop/step beyond safety range' end
    s.minGround=math.min(s.minGround,g);s.maxGround=math.max(s.maxGround,g);s.travel=math.max(s.travel,distance(p,s.origin))
    local speed=read(c,'GetEntitySpeed');if fin(speed) and speed>=0 then s.speed=math.max(s.speed,speed) end
    s.walked=s.walked or read(c,'IsPedWalking')==true
    if s.kind=='door' then
        local id=read(c,'GetInteriorFromEntity')
        if not fin(id) or id%1~=0 or id<0 then return false,'Interior readback unavailable' end
        if id~=s.interiorCurrent then s.changed=s.changed+1;s.interiorCurrent=id end
    end
    if s.phase=='walk' and (t>=1800 or distance(p,v)>=5.5 or s.travel>=2.5 or (s.kind=='door' and s.changed>0)) then
        local ok,err=stop(c);if not ok then return false,err end
        s.phase='stop';s.at=c.now()
        return true,'Stopping local route before range limit; no teleport.',routeMetrics(s)
    elseif s.phase=='stop' then
        if t>=700 and (read(c,'IsPedStopped')==true or (fin(speed) and speed<.1)) then
            s.phase='done'
            local observed=s.kind=='door' and s.changed>0 or (s.kind~='door' and s.maxGround-s.minGround>=.15 and s.travel>=.3 and s.walked)
            if not observed then return false,'Native route ended; required terrain/interior transition NOT observed.',routeMetrics(s) end
            return true,'Local route transition observed; stopped in place. Visual review pending, no sync verdict.',routeMetrics(s)
        elseif t>=1700 then return false,'Local stop was not observed',routeMetrics(s) end
    end
    return true
end
A.F4={required=routeReq,description='Walk measured gentle slope, no teleport; stairs/rough-ground variants remain visual/manual.',coverage='partial',action=function(c)return routeAction(c,'slope') end,tick=routeTick}
A['QA.EXTRA.MOVE.SURFACES']={required=routeReq,description='Short slope route, actual ground range and stopping readback; no stair claim.',coverage='partial',action=function(c)return routeAction(c,'slope') end,tick=routeTick}
A.F16={required=req(routeReq,'GetInteriorAtCoords','GetInteriorFromEntity'),description='Nearby open doorway walk with measured interior transition; reverse direction requires repositioning viewer.',coverage='partial',action=function(c)return routeAction(c,'door') end,tick=routeTick}
-- Minimal scenario-identifier facts from user's existing trainer data/scenarios.lua,
-- independently cross-checked against local Kerosene MIT src/animations_data.inc.
-- No external scenario list or gameplay code copied; no unknown hashes accepted from NUI.
local scenarios={
    prone={hash=0xE2BCA31D,name='Ground prone / sunbathe (both)'},
    sit={hash=0x889397D6,name='Ground seated (both)'},
    arms={hash=0x03F4C5C7,name='Arms crossed (both)'},
    cheer={hash=0x739EC644,name='Cheer (both)'},
    binocular={hash=0x9DFF1839,name='Binoculars (male)',props=true,male=true},
    phone={hash=0x924F0761,name='Standing cellphone (both)',props=true},
    camera={hash=0xF7356024,name='Cellphone camera (both)',props=true}
}
local scenarioReq={'TaskStartScenarioInPlaceHash','IsPedUsingScenarioHash','IsPedUsingAnyScenario','ClearPedTasks','TaskStandStill','IsPedStopped','GetEntitySpeed','GetGroundZFor_3dCoord','GetGamePool'}
local function scenarioRead(c,s)
    local any=read(c,'IsPedUsingAnyScenario',true)
    local exact=read(c,'IsPedUsingScenarioHash',s.items[s.i].hash)
    if type(any)~='boolean' or type(exact)~='boolean' then return nil,nil end
    return any,exact
end
local function scenarioMetrics(s)
    return {m('Expected scenario',s.items[s.i].name),m('Starts observed',s.starts),m('Stops observed',s.stops),
        m('Start latency',s.lastLatency or 'not observed',s.lastLatency and 'ms' or ''),m('Unrelated scenario',s.other and 'observed' or 'not observed')}
end
local function issueScenario(c,s)
    local item=s.items[s.i]
    if item.props and c.mode~='local-visual' and c.mode~='remote-visual' then return false,'Engine-created scenario props require private visual lab' end
    if item.male and read(c,'IsPedMale')~=true then return false,'Binocular scenario requires confirmed male fixture' end
    -- Own VI:MP client/pedactivity.h uses this exact parameter sequence; local trainer has same native.
    local ok,why=mutate(c,'TaskStartScenarioInPlaceHash',item.hash,-1,true,0,0.0,false)
    if not ok then return false,why end
    s.phase='wait-start';s.at=c.now()
    return true,'Local scenario task requested; waiting for exact scenario flag.',scenarioMetrics(s)
end
local function scenarioAction(c,items,hold,loop)
    local s,why=init(c);if not s then return false,why end
    s.items=items;s.i=1;s.hold=hold;s.loop=loop;s.starts=0;s.stops=0;s.other=false;s.lastLatency=nil
    for _,it in ipairs(items) do
        if it.props and c.mode~='local-visual' and c.mode~='remote-visual' then return false,'Scenario with possible engine props requires a private visual lab' end
        if it.male and read(c,'IsPedMale')~=true then return false,'Binocular scenario requires confirmed male fixture' end
    end
    if not ground(c,s.origin) or not clear(c,s.origin) then return false,'Scenario requires clear nearby ground' end
    -- Check a small footprint before prone or seated scenarios, not a claim of mesh collision safety.
    for _,d in ipairs({{x=.65,y=0},{x=-.65,y=0},{x=0,y=.65},{x=0,y=-.65}}) do
        local p={x=s.origin.x+d.x,y=s.origin.y+d.y,z=s.origin.z};local z=ground(c,p)
        if not z or math.abs(z-s.origin.z)>.25 then return false,'Scenario requires level ground around fixture' end
    end
    local any=read(c,'IsPedUsingAnyScenario',true)
    if any~=false then return false,'Fixture already in a scenario or readback unavailable' end
    local ok,err=stop(c);if not ok then return false,err end
    return issueScenario(c,s)
end
local function scenarioTick(c)
    local s=c.state;local p,why=safe(c);if not p then return false,why end
    if distance(p,s.origin)>1.5 then return false,'In-place scenario left its anchor' end
    if s.phase=='done' then return true end
    local any,exact=scenarioRead(c,s)
    if any==nil or exact==nil then return false,'Scenario readback unavailable',scenarioMetrics(s) end
    local t=elapsed(c.now(),s.at)
    if s.phase=='wait-start' then
        if any and exact then
            s.starts=s.starts+1;s.lastLatency=t;s.phase='hold';s.at=c.now()
            return true,'Exact scenario flag observed; review animation, posture and props locally.',scenarioMetrics(s)
        end
        if any and not exact then s.other=true;return false,'Different scenario entered; expected hash not observed',scenarioMetrics(s) end
        if t>=5000 then return false,'Scenario request timed out without exact hash readback',scenarioMetrics(s) end
    elseif s.phase=='hold' then
        if not any or not exact then return false,'Expected scenario ended early or changed unexpectedly',scenarioMetrics(s) end
        if t>=s.hold then
            local ok,err=stop(c);if not ok then return false,err end
            s.phase='wait-stop';s.at=c.now()
            return true,'Clear task requested; waiting for scenario exit and stable stand.',scenarioMetrics(s)
        end
    elseif s.phase=='wait-stop' then
        local speed=read(c,'GetEntitySpeed')
        if not any and not exact and (read(c,'IsPedStopped')==true or (fin(speed) and speed<.1)) then
            s.stops=s.stops+1;s.phase='rest';s.at=c.now()
            return true,'Scenario cleared and stationary flag confirmed.',scenarioMetrics(s)
        elseif t>=2500 then return false,'Scenario did not clear/settle within the safety window',scenarioMetrics(s) end
    elseif s.phase=='rest' and t>=500 then
        if any or exact then return false,'Old scenario replayed after cancel',scenarioMetrics(s) end
        if s.i==#s.items and not s.loop then s.phase='done';return true,'Local sequence complete; visual review pending, no sync certification.',scenarioMetrics(s) end
        s.i=s.i%#s.items+1;return issueScenario(c,s)
    end
    return true
end
local function registerScenario(id,items,hold,loop,description)
    local a={}
    for _,name in ipairs(items) do a[#a+1]=assert(scenarios[name]) end
    local need=scenarioReq
    for _,it in ipairs(a) do if it.male then need=req(need,'IsPedMale');break end end
    A[id]={required=need,description=description,coverage='partial',action=function(c)return scenarioAction(c,a,hold,loop) end,tick=scenarioTick}
end
registerScenario('F6',{'prone'},2400,true,'Ground prone scenario with exit to stand; crawling locomotion not implemented.')
registerScenario('QA.EXTRA.MOVE.POSTURES',{'prone','sit'},2200,true,'Prone and seated scenarios with confirmed exit to stationary state; crouch/stealth/crawl not claimed.')
registerScenario('L7',{'binocular'},2500,true,'Male fixture binoculars scenario in private lab; rod/flashlight not implemented.')
registerScenario('L9',{'sit','arms','cheer'},2200,true,'Ground sitting, arms crossed and cheer scenarios; bench/lean/smoking not claimed.')
registerScenario('L10',{'phone','camera'},2400,true,'Phone and phone-camera scenarios on a local ped in private lab; no call or actual camera capture.')
registerScenario('VIS.ANIM.START',{'arms'},2000,false,'Request-to-exact-scenario-flag latency; first visible animated frame still needs review.')
registerScenario('VIS.ANIM.STANCE',{'sit','prone'},2200,true,'Ground posture alternation with exit/stand readback; not crouching or moving posture.')
registerScenario('VIS.ANIM.FULL_BODY',{'cheer'},2200,true,'Repeat whole-body scenario start/hold/clear; not clip phase or natural final-frame proof.')
registerScenario('VIS.ANIM.BLEND',{'arms','cheer','arms'},1250,true,'A→exit→B→exit→A task transitions; inspect blend visually, not numerical blend weights.')
registerScenario('VIS.ANIM.INTERRUPT',{'cheer','sit'},800,false,'Observe first scenario, interrupt early, confirm old task cleared, start second distinct scenario, clear; network/resource-stop variants pending.')
-- Existing local primitives are reused as actual stimuli with case-specific honest scope,
-- not as arbitrary substitutes. Their readbacks already sample locomotion, root heading and height.
local function reuse(id,base,description)
    assert(A[base] and A[base].action and A[base].tick)
    A[id]={required=A[base].required,description=description,coverage='partial',action=A[base].action,tick=A[base].tick}
end
reuse('VIS.ANIM.LOCOMOTION','F2','Native walk/stop transition and speed/flags; local reset between repetitions, run/sprint/strafe absent.')
reuse('VIS.ANIM.TURN','F1','Alternate in-place turns; measured root heading delta, no head/eyes inference.')
reuse('VIS.ANIM.VERTICAL','F7','Standing jump/air/fall/landing and vertical height; obstacles/stairs still pending.')
reuse('QA.EXTRA.MOVE.AIRBORNE','F9','Local small jump descent and landing; freefall/parachute not implemented.')
-- Traversal begins with an actual observed landing, then starts a bounded native walk.
-- No walking continuation is claimed from a jump merely requested but not observed.
A['QA.EXTRA.MOVE.TRAVERSAL']={required=req(A.F7.required,table.unpack(A.F2.required)),description='Standing jump and observed landing→bounded walk continuation; fences/ladders/running jump pending.',coverage='partial',
    action=function(c)
        local ok,why,metrics=A.F7.action(c);c.state.composite='jump';return ok,why,metrics
    end,
    tick=function(c)
        if c.state.composite=='jump' then
            local ok,why,mets=A.F7.tick(c)
            if not ok then return false,why,mets end
            if c.state.landed and c.state.landed>0 then
                local rise=c.state.maxRise;local s=c.state
                s.composite='walk';s.traversalRise=rise
                local moved,why2=A.F2.action(c);if not moved then return false,why2 end
                return true,'Landing flag observed; starting native walk continuation.',{m('Jump-to-ground observed','yes'),m('Vertical rise',r(rise),'m')}
            end
            if c.state.cycles and c.state.cycles>=2 then return false,'No landing was observed in two attempts; walk continuation blocked',mets end
            return true,why,mets
        end
        local ok,why,mets=A.F2.tick(c)
        if type(mets)=='table' then table.insert(mets,1,m('Jump-to-ground observed','yes')) end
        return ok,why,mets
    end}
