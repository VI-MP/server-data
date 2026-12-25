-- Plain-Lua, read-only motion analysis. No engine writes or claims of visual certification.
QAMotion={}
local M=QAMotion
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<1e9 end
function M.new()
    return {samples=0,path=0,turn=0,peak=0,maxStep=0,maxGap=0,stationary=0,moving=0}
end
function M.sample(m,ms,x,y,z,heading,speed)
    if not (finite(ms) and ms>=0 and finite(x) and finite(y) and finite(z) and finite(heading) and finite(speed) and speed>=0) then return false end
    if m.last then
        local dt=ms-m.last[1]
        if dt<=0 or dt>10000 then return false end
        local dx,dy,dz=x-m.last[2],y-m.last[3],z-m.last[4]
        local step=math.sqrt(dx*dx+dy*dy+dz*dz)
        m.path=m.path+step;m.maxStep=math.max(m.maxStep,step);m.maxGap=math.max(m.maxGap,dt)
        -- Native GetEntityHeading is radians; unwrap shortest delta in radians,
        -- then accumulate degrees for the report and the F1 threshold.
        local headingDelta=(heading-m.last[5]+math.pi)%(2*math.pi)-math.pi
        m.turn=m.turn+math.abs(math.deg(headingDelta))
        if speed<=0.25 then m.stationary=m.stationary+dt else m.moving=m.moving+dt end
    else m.first=ms end
    m.last={ms,x,y,z,heading};m.samples=m.samples+1;m.peak=math.max(m.peak,speed)
    return true
end
local function round(n) return math.floor(n*100+0.5)/100 end
function M.report(m,id)
    local duration=m.last and (m.last[1]-m.first) or 0
    local metric=function(label,value,unit) return {label=label,value=round(value),unit=unit} end
    local metrics={metric('Samples',m.samples,''),metric('Duration',duration/1000,'s'),metric('Path observed',m.path,'m'),
      metric('Heading change',m.turn,'deg'),metric('Peak entity speed',m.peak,'m/s'),metric('Largest sample gap',m.maxGap,'ms'),
      metric('Largest step',m.maxStep,'m'),metric('Moving time',m.moving/1000,'s')}
    if duration<5000 or m.samples<25 or m.maxGap>350 then return 'INCONCLUSIVE','Insufficient cadence; repeat the measurement.',metrics end
    if id=='F1' and (m.turn<45 or m.path>2) then return 'INCONCLUSIVE','Standing turn not established; verify actor performed the intended stimulus.',metrics end
    if id=='F2' and (m.moving<2000 or m.path<2) then return 'INCONCLUSIVE','Locomotion stimulus not established; verify actor movement.',metrics end
    return 'INCONCLUSIVE','Motion sampled. Compare source and observer/video; visual sync is not certified.',metrics
end
