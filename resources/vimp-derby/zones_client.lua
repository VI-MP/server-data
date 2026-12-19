-- Derby venue: navigation only. Occupancy, enrollment and garage choices are server decisions.
-- GTA VI uses BlipAddForCoords/BlipAddForRadius, not GTA V's AddBlipForCoord/DrawMarker.
-- The buddy style is the researched native style used by VI:MP's own coordinate blips.
local STYLE = 0x811F9939
local HINT_RANGE, VERTICAL_RANGE = 72.0, 14.0
local RING_RANGE, RING_STEPS, MAX_ROWS = 22.0, 12, 32
local venues, ordered = {}, {}
local stopped, hudVisible = false, false
local serverArenas, serverGarage, lobby = nil, nil, Config.Lobby
local function finite(n) return type(n) == 'number' and n == n and math.abs(n) < math.huge end
local function coords(p)
    if not p then return end
    local x,y,z = p.x or p[1], p.y or p[2], p.z or p[3]
    if finite(x) and finite(y) and finite(z) and (x ~= 0 or y ~= 0 or z ~= 0) then return x,y,z end
end
local function call(fn,...)
    if type(fn) ~= 'function' then return end
    local ok,a,b,c = pcall(fn,...)
    if ok then return a,b,c end
end
local function erase(zone)
    if not zone then return end
    if Citizen and type(Citizen.PointerValueIntInitialized)=='function' then
        for _,field in ipairs({'pin','area'}) do
            local h=zone[field]
            if h then call(RemoveBlip,Citizen.PointerValueIntInitialized(h)); zone[field]=nil end
        end
    end
end
local function rebuild()
    if stopped then return end
    local nextSet, nextOrder = {}, {}
    local function put(id,kind,label,src,queued)
        if type(src)~='table' or nextSet[id] then return end
        local x,y,z=coords(src)
        if not x then return end
        local radius,height=tonumber(src.radius) or Config.Entry.radius,tonumber(src.height) or Config.Entry.height
        if not finite(radius) or radius<=0 or not finite(height) or height<=0 then return end
        local v=venues[id]
        if not v or v.x~=x or v.y~=y or v.z~=z or v.radius~=radius then
            erase(v)
            v={id=id,kind=kind,x=x,y=y,z=z,radius=radius,attempts=0}
        end
        v.height,v.label,v.queued=height,label,finite(queued) and queued or nil
        nextSet[id]=v; nextOrder[#nextOrder+1]=v
    end
    put('lobby','lobby','Lobby libre',lobby)
    put('garage','garage','Garaje',serverGarage or Config.Garage.Zone)
    for _,a in ipairs(serverArenas or Config.Arenas or {}) do
        if #nextOrder>=MAX_ROWS+2 then break end
        if type(a)=='table' and type(a.id)=='string' and #a.id>0 then
            put('arena:'..a.id,'arena',type(a.name)=='string' and a.name or a.id,a.entry,a.queued)
        end
    end
    for id,v in pairs(venues) do if not nextSet[id] then erase(v) end end
    venues,ordered=nextSet,nextOrder
end
local function validHandle(h) return finite(h) and h>0 and h%1==0 end
local function ensureBlips(t)
    if not Citizen or type(Citizen.PointerValueIntInitialized)~='function' or type(RemoveBlip)~='function' then return end
    for _,v in ipairs(ordered) do
        if not v.complete and v.attempts<3 and (not v.retry or t>=v.retry) then
            if not v.pin then
                local h=call(BlipAddForCoords,STYLE,v.x,v.y,v.z)
                if validHandle(h) then
                    v.pin=h
                    call(SetBlipScale,h,v.kind=='lobby' and 0.6 or 0.9)
                end
            end
            -- Visible map radius for queue pads; leave garage/lobby as distinct point landmarks.
            if v.kind=='arena' and not v.area and type(BlipAddForRadius)=='function' then
                local h=call(BlipAddForRadius,STYLE,v.x,v.y,v.z,v.radius,false)
                if validHandle(h) then v.area=h end
            end
            v.complete=v.pin~=nil and (v.kind~='arena' or v.area~=nil or type(BlipAddForRadius)~='function')
            v.attempts=v.attempts+1; v.retry=t+5000
        end
    end
end
local function project(x,y,z)
    if not Citizen or type(Citizen.PointerValueFloat)~='function' or type(GetScreenCoordFromWorldCoord)~='function' then return end
    local ok,sx,sy=call(GetScreenCoordFromWorldCoord,x,y,z,Citizen.PointerValueFloat(),Citizen.PointerValueFloat())
    if ok==true and finite(sx) and finite(sy) and sx>=0 and sx<=1 and sy>=0 and sy<=1 and (sx~=0 or sy~=0) then
        return sx,sy
    end
end
local function outline(v)
    local points={}
    for i=0,RING_STEPS-1 do
        local theta=2*math.pi*i/RING_STEPS
        local x,y=project(v.x+v.radius*math.cos(theta),v.y+v.radius*math.sin(theta),v.z+0.06)
        if not x then return nil end
        points[#points+1]={x=x,y=y}
    end
    return points
end
local function send(rows)
    if #rows==0 and not hudVisible then return end
    hudVisible=#rows>0
    call(SendNUIMessage,{type='zones',zones=rows})
end
RegisterNetEvent('derby:state',function(s)
    if type(s)~='table' then return end
    if type(s.arenas)=='table' then serverArenas=s.arenas end
    if type(s.garage)=='table' then serverGarage=s.garage end
    rebuild()
end)
RegisterNetEvent('derby:lobbyPoint',function(p)
    if type(p)=='table' and coords(p) then lobby=p; rebuild() end
end)
AddEventHandler('onClientResourceStop',function(name)
    if name~=GetCurrentResourceName() then return end
    stopped=true
    for _,v in ipairs(ordered) do erase(v) end
    send({})
end)
rebuild()
CreateThread(function()
    while not stopped do
        local ped=call(PlayerPedId)
        local x,y,z=coords(ped and ped~=0 and call(GetEntityCoords,ped,false))
        local rows,best,bestDist={},nil,nil
        if x then
            ensureBlips(GetGameTimer())
            local dist={}
            local minDist=math.huge
            for _,v in ipairs(ordered) do
                local dx,dy,dz=x-v.x,y-v.y,z-v.z
                local d2=dx*dx+dy*dy
                if math.abs(dz)<=VERTICAL_RANGE and d2<=HINT_RANGE*HINT_RANGE then
                    local meters=math.sqrt(d2+dz*dz)
                    dist[#dist+1]={v=v,meters=meters,inside=d2<=v.radius*v.radius and math.abs(dz)<=v.height}
                    minDist=math.min(minDist,meters)
                end
            end
            table.sort(dist,function(a,b) return a.meters<b.meters end)
            local car=minDist~=math.huge and call(GetVehiclePedIsIn,ped,false) or nil
            for i=1,math.min(#dist,4) do
                local it=dist[i]; local v=it.v
                local sx,sy=project(v.x,v.y,v.z+1.1)
                local row={id=v.id,kind=v.kind,label=v.label,distance=math.floor(it.meters+0.5),
                    inside=it.inside,inVehicle=validHandle(car),sx=sx,sy=sy,queued=v.queued}
                rows[#rows+1]=row
                if not best and v.kind~='lobby' and sx and it.meters<=RING_RANGE then best,bestDist=row,v end
            end
            if best then best.ring=outline(bestDist) end
        end
        send(rows)
        Wait(#rows>0 and 125 or 750)
    end
end)
