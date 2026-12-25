-- Pure mathematics and camera-handle lifecycle; no entity mutations.
QAOrbit={}
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<10000000 end
local function clamp(v,l,h) return math.max(l,math.min(h,v)) end
function QAOrbit.new() return {yaw=math.rad(35),pitch=math.rad(17),radius=3.4,height=0.85} end
function QAOrbit.adjust(s,dx,dy,dz)
    if not finite(dx) or not finite(dy) or not finite(dz) then return false end
    dx,dy,dz=clamp(dx,-150,150),clamp(dy,-150,150),clamp(dz,-180,180)
    s.yaw=(s.yaw-dx*0.006)%(2*math.pi)
    s.pitch=clamp(s.pitch+dy*0.004,math.rad(-8),math.rad(65))
    s.radius=clamp(s.radius*math.exp(dz*0.0015),1.45,9.0)
    return true
end
function QAOrbit.pose(s,x,y,z)
    if not(finite(x) and finite(y) and finite(z)) then return nil end
    local h=math.cos(s.pitch)*s.radius
    local target={x=x,y=y,z=z+s.height}
    return {x=x+math.cos(s.yaw)*h,y=y+math.sin(s.yaw)*h,z=target.z+math.sin(s.pitch)*s.radius},target
end
function QAOrbit.finite(v) return finite(v) end
