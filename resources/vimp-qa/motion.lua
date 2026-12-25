-- Plain-Lua, read-only observer motion analysis. No engine writes or visual certification.
QAMotion={}
local M=QAMotion
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<1e9 end
local allowed={walking=true,running=true,sprinting=true,duck=true,jump=true,air=true,fall=true,climb=true,ragdoll=true,getup=true}
local alias={['VIS.ANIM.LOCOMOTION']='F2',['VIS.ANIM.TURN']='F3',['VIS.ANIM.VERTICAL']='F7',['VIS.ANIM.STANCE']='F5'}
function M.kind(id)return alias[id] or id end
function M.new()
    return {samples=0,path=0,turn=0,peak=0,maxStep=0,maxGap=0,stationary=0,moving=0,
        stallMs=0,stopTransitions=0,landings=0,flags={},seen={},speedErrors={},maxHeadingStep=0}
end
function M.sample(m,ms,x,y,z,heading,speed,flags)
    if not (finite(ms) and ms>=0 and finite(x) and finite(y) and finite(z) and finite(heading) and finite(speed) and speed>=0) then return false end
    if m.samples>=256 or (flags~=nil and type(flags)~='table') then return false end
    flags=flags or {}
    for k,v in pairs(flags) do if not allowed[k] or type(v)~='boolean' then return false end end
    if m.last then
        local dt=ms-m.last[1]
        if dt<=0 or dt>10000 then return false end
        local dx,dy,dz=x-m.last[2],y-m.last[3],z-m.last[4]
        local step=math.sqrt(dx*dx+dy*dy+dz*dz)
        m.path=m.path+step;m.maxStep=math.max(m.maxStep,step);m.maxGap=math.max(m.maxGap,dt)
        -- Native heading is radians, unwrap shortest angular delta, report degrees.
        local headingDelta=math.abs(math.deg((heading-m.last[5]+math.pi)%(2*math.pi)-math.pi))
        m.turn=m.turn+headingDelta;m.maxHeadingStep=math.max(m.maxHeadingStep,headingDelta)
        if speed<=0.25 then m.stationary=m.stationary+dt else m.moving=m.moving+dt end
        -- These are receiver diagnostics, not proof that engine and wire pose agree.
        local measured=step*1000/dt
        if speed>.5 and m.last[6]>.5 and step<.01 then m.stallMs=m.stallMs+dt end
        m.speedErrors[#m.speedErrors+1]=math.abs(measured-(speed+m.last[6])*.5)
        if speed<=.25 and m.last[6]>.25 and m.lastFast and ms-m.lastFast<=500 then m.stopTransitions=m.stopTransitions+1 end
        if m.flags.air==true and flags.air==false then m.landings=m.landings+1 end
    else m.first=ms;m.minZ=z;m.maxZ=z end
    if speed>=.8 then m.lastFast=ms end
    m.minZ=math.min(m.minZ,z);m.maxZ=math.max(m.maxZ,z)
    for k,v in pairs(flags) do
        if v then m.seen[k]=true end
        if m.flags[k]==true and v==false then m.seen[k..'Exit']=true end
    end
    local copy={};for k,v in pairs(flags)do copy[k]=v end;m.flags=copy
    m.last={ms,x,y,z,heading,speed};m.samples=m.samples+1;m.peak=math.max(m.peak,speed)
    return true
end
local function round(n) return math.floor(n*100+0.5)/100 end
local function p95(values)
    if #values==0 then return 0 end
    local sorted={table.unpack(values)};table.sort(sorted);return sorted[math.ceil(#sorted*.95)]
end
function M.report(m,id)
    id=M.kind(id)
    local duration=m.last and (m.last[1]-m.first) or 0
    local metric=function(label,value,unit) return {label=label,value=type(value)=='number' and round(value) or value,unit=unit or ''} end
    local metrics={metric('Samples',m.samples,''),metric('Duration',duration/1000,'s'),metric('Path observed',m.path,'m'),
      metric('Largest sample gap',m.maxGap,'ms'),metric('Largest step',m.maxStep,'m')}
    local function add(label,val,unit) metrics[#metrics+1]=metric(label,val,unit) end
    local function flag(k)return m.seen[k] and 'observed' or 'not observed' end
    if id=='F1' then add('Heading change',m.turn,'deg');add('Largest heading step',m.maxHeadingStep,'deg');add('Peak entity speed',m.peak,'m/s')
    elseif id=='F2' then add('Gait flags',(m.seen.walking and 'W' or '-')..(m.seen.running and 'R' or '-')..(m.seen.sprinting and 'S' or '-'));add('Motion speed error p95',p95(m.speedErrors),'m/s');add('Stall while speed > 0.5',m.stallMs,'ms')
    elseif id=='F3' then add('Heading change',m.turn,'deg');add('Stop transitions',m.stopTransitions);add('Motion speed error p95',p95(m.speedErrors),'m/s')
    elseif id=='F5' then add('Duck flag',flag('duck'));add('Duck exit',flag('duckExit'));add('Moving time',m.moving/1000,'s')
    elseif id=='F7' then add('Jump flag',flag('jump'));add('Landings',m.landings);add('Vertical extent',(m.maxZ or 0)-(m.minZ or 0),'m')
    elseif id=='F8' then add('Climb flag',flag('climb'));add('Climb exit',flag('climbExit'));add('Vertical extent',(m.maxZ or 0)-(m.minZ or 0),'m')
    elseif id=='F9' then add('Fall flag',flag('fall'));add('Landings',m.landings);add('Vertical extent',(m.maxZ or 0)-(m.minZ or 0),'m')
    elseif id=='F10' then add('Ragdoll flag',flag('ragdoll'));add('Get-up flag',flag('getup'));add('Ragdoll exit',flag('ragdollExit')) end
    if duration<5000 or m.samples<25 or m.maxGap>350 then return 'INCONCLUSIVE','Insufficient cadence; repeat the measurement.',metrics end
    local missing
    if id=='F1' and (m.turn<45 or m.path>2) then missing='Standing turn not established.'
    elseif id=='F2' and (m.moving<2000 or m.path<2 or not (m.seen.walking and m.seen.running and m.seen.sprinting)) then missing='All walking/running/sprinting states not observed.'
    elseif id=='F3' and (m.stopTransitions<1 or m.turn<90 or m.path<1) then missing='Moving, stopping and a substantial turn not observed.'
    elseif id=='F5' and not (m.seen.duck and m.seen.duckExit) then missing='Duck and standing transition not observed.'
    elseif id=='F7' and not (m.seen.jump and m.seen.air and m.landings>0 and m.maxZ-m.minZ>.15) then missing='Jump, airborne movement and landing not observed.'
    elseif id=='F8' and not (m.seen.climb and m.seen.climbExit and m.maxZ-m.minZ>.2) then missing='Climb, ascent and exit not observed.'
    elseif id=='F9' and not (m.seen.fall and m.seen.air and m.landings>0 and m.maxZ-m.minZ>.15) then missing='Fall, descent and landing not observed.'
    elseif id=='F10' and not (m.seen.ragdoll and m.seen.ragdollExit and m.seen.getup) then missing='Ragdoll, get-up and recovery not all observed.' end
    if missing then return 'INCONCLUSIVE',missing..' Verify the actor performed the intended stimulus.',metrics end
    return 'INCONCLUSIVE','Motion sampled. Receiver state/readbacks only; compare source and observer/video. No visual sync certificate.',metrics
end
