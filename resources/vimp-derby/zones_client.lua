-- Derby venue: navigation only. Occupancy, enrollment and garage choices are server decisions.
-- GTA VI uses BlipAddForCoords/BlipAddForRadius, not GTA V's AddBlipForCoord/DrawMarker.
-- The buddy style is the researched native style used by VI:MP's own coordinate blips.
local STYLE = 0x811F9939
local HINT_RANGE, VERTICAL_RANGE = 72.0, 14.0
local RING_RANGE, RING_STEPS, MAX_ROWS = 22.0, 12, 32
local NEAR_MS, FAR_MS, CAMERA_REFRESH_MS = 125, 750, 2000
local FAST_RING_MS, SCREEN_GRID = 67, 2000
local ringHz = 8
local venues, ordered = {}, {}
local stopped, ringEnabled = false, true
local lastRows = {}
local cameraSample, cameraAt, projectionEpoch = nil, nil, 0
-- Try the cardinal edges first. A partially offscreen ring never draws.
local ringOrder, ringOffsets = {1, 4, 7, 10, 2, 3, 5, 6, 8, 9, 11, 12}, {}
for i=1,RING_STEPS do
    local theta=2*math.pi*(i-1)/RING_STEPS
    ringOffsets[i]={math.cos(theta), math.sin(theta)}
end
local serverArenas, serverGarage, lobby = nil, nil, Config.Lobby
local function finite(n) return type(n) == 'number' and n == n and math.abs(n) < math.huge end
local function coords(p,allowZero)
    local t=type(p)
    if t~='table' and t~='userdata' and t~='vector3' and t~='vector4' then return end
    local x,y,z = p.x or p[1], p.y or p[2], p.z or p[3]
    if finite(x) and finite(y) and finite(z) and (allowZero or x ~= 0 or y ~= 0 or z ~= 0) then return x,y,z end
end
local function call(fn,...)
    if type(fn) ~= 'function' then return end
    local ok,a,b,c = pcall(fn,...)
    if ok then return a,b,c end
end
-- One native pause-map tab, with regular legend entries on earlier clients.
local tab, group, mapAttempts, retryMap = false, false, 0, 0
local function setupMap(t)
    if tab or mapAttempts >= 3 or t < retryMap or type(SetBlipMapGroup) ~= 'function' then return end
    mapAttempts, retryMap = mapAttempts + 1, t + 5000
    tab = call(CreateMapCategory, 'derby', 'Derby Arcade') == true
    if tab then
        call(SetMapCategoryHighlighted, 'derby', true)
        call(SetMapCategoryIconColor, 'derby', 0xff4f8b)
        group = call(CreateMapGroup, 'derby', 'arenas', 'Arenas') == true
    end
end
local function caption(v)
    local desc = v.kind == 'garage' and 'Elige tu vehículo a pie con /ddgarage'
        or v.kind == 'arena' and ('Entra a pie para competir · En cola: %d'):format(math.floor(v.queued or 0))
        or 'Punto de encuentro · Acceso libre'
    if v.caption ~= desc or v.title ~= v.label then
        local label = v.label:gsub('[%c"~]', ' ')
        if #label > 64 then label = label:sub(1, (utf8.offset(label, 0, 62) or 62) - 1) .. '…' end
        if v.title ~= v.label then call(SetBlipCustomName, v.pin, label) end
        call(SetBlipDescription, v.pin, desc)
        v.caption, v.title = desc, v.label
    end
    local parent = tab and (v.kind == 'arena' and group and 'arenas' or 'derby') or false
    if v.parent ~= parent then
        local grouped = parent and call(SetBlipMapGroup, v.pin, parent) == true
        call(SetBlipInLegend, v.pin, not grouped)
        v.parent = parent
    end
end
local function clearMarker(v)
    if v.marker then call(DeleteWorldMarker, v.marker) end
    v.marker, v.markerRetry = nil, nil
end
local function erase(zone)
    if not zone then return end
    clearMarker(zone)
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
-- CreateWorldMarker persists across frames. Only use a few slots from the shared game pool.
local function updateMarkers(nearby, now)
    local enabled = ringEnabled and type(CreateWorldMarker)=='function' and type(DeleteWorldMarker)=='function'
        and not (DerbyShowroomCamera and DerbyShowroomCamera.active())
    local wanted = {}
    if enabled then
        for i=1,math.min(#nearby,4) do
            local v = nearby[i].v
            if v.kind ~= 'lobby' then wanted[v] = true end
        end
    end
    for _,v in ipairs(ordered) do
        if not wanted[v] then
            clearMarker(v)
        elseif not v.marker and (not v.markerRetry or now >= v.markerRetry) then
            local h = call(CreateWorldMarker, 0x0C5B4035, v.x, v.y, v.z + 0.35,
                0, 0, 0, 1.2, 1.2, 1.2, v.kind=='garage' and 'COLOR_BLUE' or 'COLOR_RED', 220)
            if validHandle(h) then v.marker=h else v.markerRetry=now+5000 end
        end
    end
end
-- The fight is on a different level from the entry pads. Never use a circular
-- boundary for a polygon, or a lobby height for a missing arena coordinate.
local boundary
local function updateBoundary(s)
    local a = s.arena
    if (s.phase ~= 'running' and s.phase ~= 'countdown') or type(a) ~= 'table'
        or a.polygon or not coords(a) or not finite(a.radius) or a.radius < 1 then
        erase(boundary)
        boundary = nil
        return
    end
    if not Citizen or type(Citizen.PointerValueIntInitialized) ~= 'function'
        or type(RemoveBlip) ~= 'function' or type(BlipAddForRadius) ~= 'function' then return end
    -- Round down to whole meters to avoid replacing a native handle for every snapshot.
    local radius = math.floor(a.radius)
    if boundary and boundary.x == a.x and boundary.y == a.y and boundary.z == a.z
        and boundary.radius == radius then return end
    erase(boundary)
    boundary = nil
    local area = call(BlipAddForRadius, STYLE, a.x, a.y, a.z, radius, false)
    if validHandle(area) then boundary = {area=area, x=a.x, y=a.y, z=a.z, radius=radius} end
end
local function ensureBlips(t)
    if not Citizen or type(Citizen.PointerValueIntInitialized)~='function' or type(RemoveBlip)~='function' then return end
    setupMap(t)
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
        if v.pin then caption(v) end
    end
end
local function quantize(n,scale) return math.floor(n*scale+0.5) end
local function canProject()
    return Citizen and type(Citizen.PointerValueFloat)=='function' and type(GetScreenCoordFromWorldCoord)=='function'
end
local function updateCamera(now)
    -- Match the *rendered* camera, including scripted views, FOV and viewport aspect changes.
    -- Missing camera data falls back to refreshing this tick, not stale projected geometry.
    local x,y,z=coords(call(GetFinalRenderedCamCoord),true)
    local rx,ry,rz=coords(call(GetFinalRenderedCamRot,2),true)
    local fov,aspect=call(GetFinalRenderedCamFov),call(GetAspectRatio)
    local sample
    if x and rx and finite(fov) and fov>0 and finite(aspect) and aspect>0 then
        sample={quantize(x,40),quantize(y,40),quantize(z,40),
            quantize(rx,10),quantize(ry,10),quantize(rz,10),quantize(fov,10),quantize(aspect,1000)}
    end
    if sample and cameraSample and now>=cameraAt and now-cameraAt<CAMERA_REFRESH_MS then
        local same=true
        for i=1,#sample do if sample[i]~=cameraSample[i] then same=false; break end end
        if same then return end
    end
    cameraSample,cameraAt,projectionEpoch=sample,now,projectionEpoch+1
end
local function project(x,y,z)
    local ok,sx,sy=call(GetScreenCoordFromWorldCoord,x,y,z,Citizen.PointerValueFloat(),Citizen.PointerValueFloat())
    if ok==true and finite(sx) and finite(sy) and sx>=0 and sx<=1 and sy>=0 and sy<=1 and (sx~=0 or sy~=0) then
        return quantize(sx,SCREEN_GRID)/SCREEN_GRID,quantize(sy,SCREEN_GRID)/SCREEN_GRID
    end
end
local function pinProjection(v)
    if v.pinEpoch~=projectionEpoch then
        v.screenX,v.screenY=project(v.x,v.y,v.z+1.1)
        v.pinEpoch=projectionEpoch
    end
    return v.screenX,v.screenY
end
local function outline(v)
    if v.ringEpoch==projectionEpoch then return v.ringPoints end
    -- Cache misses too: the same offscreen geometry does not need probing again.
    v.ringEpoch,v.ringPoints=projectionEpoch,nil
    local points={}
    for _,i in ipairs(ringOrder) do
        local offset=ringOffsets[i]
        local x,y=project(v.x+v.radius*offset[1],v.y+v.radius*offset[2],v.z+0.06)
        if not x then return nil end
        points[i]={x=x,y=y}
    end
    v.ringPoints=points
    return points
end
local function sameRows(a,b)
    if #a~=#b then return false end
    for i=1,#a do
        local x,y=a[i],b[i]
        if x.id~=y.id or x.kind~=y.kind or x.label~=y.label or x.distance~=y.distance
            or x.inside~=y.inside or x.inVehicle~=y.inVehicle or x.sx~=y.sx or x.sy~=y.sy
            or x.queued~=y.queued then return false end
        if x.ring~=y.ring then
            if not x.ring or not y.ring then return false end
            for j=1,RING_STEPS do
                if x.ring[j].x~=y.ring[j].x or x.ring[j].y~=y.ring[j].y then return false end
            end
        end
    end
    return true
end
local function send(rows)
    if sameRows(rows,lastRows) then return end
    lastRows=rows
    call(SendNUIMessage,{type='zones',zones=rows})
end
if type(RegisterCommand)=='function' then
    RegisterCommand('ddringrate',function(_,args)
        local rate=tonumber(args and args[1])
        if rate==8 or rate==15 then ringHz=rate end
        call(TriggerEvent,'chat:addMessage',{args={'[Derby]',('Contorno: %d Hz. Uso: /ddringrate 8|15 (solo en esta sesión).'):format(ringHz)}})
    end,false)
    RegisterCommand('ddring',function(_,args)
        local mode=(args and args[1] or ''):lower()
        if mode=='on' or mode=='off' then
            ringEnabled=mode=='on'
            -- Remove the polygon immediately without touching labels, map pins or queue behaviour.
            if not ringEnabled then
                for _,v in ipairs(ordered) do clearMarker(v) end
                local rows={}
                for i,r in ipairs(lastRows) do
                    if r.ring then
                        local copy={}
                        for k,value in pairs(r) do if k~='ring' then copy[k]=value end end
                        rows[i]=copy
                    else
                        rows[i]=r
                    end
                end
                send(rows)
            end
        end
        call(TriggerEvent,'chat:addMessage',{args={'[Derby]',('Marcadores %s. Uso: /ddring on|off (solo en esta sesión).'):format(ringEnabled and 'activados' or 'desactivados')}})
    end,false)
end
RegisterNetEvent('derby:state',function(s)
    if stopped or type(s)~='table' then return end
    updateBoundary(s)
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
    erase(boundary)
    if tab then call(RemoveMapCategory, "derby") end
    for _,v in ipairs(ordered) do erase(v) end
    send({})
end)
rebuild()
CreateThread(function()
    while not stopped do
        local ped=call(PlayerPedId)
        local x,y,z=coords(ped and ped~=0 and call(GetEntityCoords,ped,false))
        local rows,ringRow,ringVenue={},nil,nil
        if x then
            local now=GetGameTimer()
            ensureBlips(now)
            local dist={}
            for _,v in ipairs(ordered) do
                local dx,dy,dz=x-v.x,y-v.y,z-v.z
                local d2=dx*dx+dy*dy
                if math.abs(dz)<=VERTICAL_RANGE and d2<=HINT_RANGE*HINT_RANGE then
                    local meters=math.sqrt(d2+dz*dz)
                    dist[#dist+1]={v=v,meters=meters,inside=d2<=v.radius*v.radius and math.abs(dz)<=v.height}
                end
            end
            table.sort(dist,function(a,b)
                if a.meters==b.meters then return a.v.id<b.v.id end
                return a.meters<b.meters
            end)
            updateMarkers(dist, now)
            local projecting=#dist>0 and canProject()
            if projecting then updateCamera(now) else cameraSample=nil end
            local car=#dist>0 and call(GetVehiclePedIsIn,ped,false) or nil
            for i=1,math.min(#dist,4) do
                local it=dist[i]; local v=it.v
                local sx,sy
                if projecting then sx,sy=pinProjection(v) end
                local row={id=v.id,kind=v.kind,label=v.label,distance=math.floor(it.meters+0.5),
                    inside=it.inside,inVehicle=validHandle(car),sx=sx,sy=sy,queued=v.queued}
                rows[#rows+1]=row
                if ringEnabled and not ringRow and sx and v.kind~='lobby' and it.meters<=RING_RANGE then
                    ringRow,ringVenue=row,v
                end
            end
            if ringRow and not ringVenue.marker then ringRow.ring=outline(ringVenue) end
        else
            updateMarkers({}, 0)
        end
        send(rows)
        Wait(#rows==0 and FAR_MS or (ringRow and ringHz==15 and FAST_RING_MS or NEAR_MS))
    end
end)
