-- An elevated in-game camera. The selected vehicle is a real GTA entity, not a UI render.
-- Signatures come from client/natives_fivem.inc on beta.8, not equivalent GTA V natives.
DerbyShowroomCamera = {}
local camera = DerbyShowroomCamera
local state
local START_TIMEOUT = 900
local DISTANCE, HEIGHT, TARGET_Z, FOV = 6.2, 3.8, 0.65, 50.0
local HEADING = -math.pi / 4

local function finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

local function abiReady()
    for _, name in ipairs({
        'CreateCamera', 'DoesCamExist', 'DoesEntityExist', 'GetEntityCoords', 'GetGameTimer',
        'IsCamRendering', 'IsGameplayCamRendering', 'PointCamAtCoord', 'RenderScriptCams',
        'SetCamActive', 'SetCamCoord', 'SetCamFov', 'DestroyCam', 'GetHashKey', 'vector3',
    }) do
        if type(_ENV[name]) ~= 'function' then return false end
    end
    return true
end

local function pose(s)
    local pos = GetEntityCoords(s.vehicle, false)
    if not pos or not finite(pos.x) or not finite(pos.y) or not finite(pos.z) then return false end
    SetCamCoord(s.cam, vector3(pos.x + DISTANCE * math.cos(s.angle),
        pos.y + DISTANCE * math.sin(s.angle), pos.z + HEIGHT), false)
    PointCamAtCoord(s.cam, vector3(pos.x, pos.y, pos.z + TARGET_Z))
    return true
end

function camera.close()
    local s = state
    state = nil
    if not s or not s.cam then return end

    -- The render toggle is global. A cutscene or another resource that took over keeps its view.
    local ownOk, owns = pcall(IsCamRendering, s.cam)
    local gameplayOk, gameplay = pcall(IsGameplayCamRendering)
    if s.requested and ((ownOk and owns) or (not s.rendered and gameplayOk and gameplay)) then
        pcall(RenderScriptCams, false, false, 0, true, false, 0)
    end
    local existsOk, exists = pcall(DoesCamExist, s.cam)
    if not existsOk or exists then
        pcall(SetCamActive, s.cam, false)
        pcall(DestroyCam, s.cam, false)
    end
end

function camera.open(vehicle, grid)
    if state and state.vehicle == vehicle then return true end
    camera.close()
    if type(vehicle) ~= 'number' or not finite(vehicle) or vehicle <= 0 or vehicle % 1 ~= 0 then
        return false, 'invalid preview vehicle'
    end
    if not abiReady() then return false, 'scripted cameras unavailable on this client' end
    local ok, success, reason = pcall(function()
        if not DoesEntityExist(vehicle) then return false, 'preview vehicle unavailable' end
        if IsGameplayCamRendering() ~= true then return false, 'another camera is active' end

        local cam = CreateCamera(GetHashKey('DEFAULT_SCRIPTED_CAMERA'), false)
        if type(cam) ~= 'number' or cam <= 0 then return false, 'camera creation failed' end
        state = {cam = cam, vehicle = vehicle, angle = HEADING, target = HEADING,
            grid = grid == true, rendered = false, requested = false}
        local now = GetGameTimer()
        state.started, state.prev = now, now
        if not DoesCamExist(cam) or not pose(state) then return false, 'camera placement failed' end
        SetCamFov(cam, FOV)
        SetCamActive(cam, true)
        state.requested = true
        RenderScriptCams(true, false, 0, true, false, 0)
        return true
    end)
    if ok and success then return true end
    camera.close()
    return false, ok and reason or 'camera native failed'
end

function camera.active() return state ~= nil end
function camera.rendered() return state ~= nil and state.rendered end

-- A tap moves a quarter turn. Keep the same camera and focus point throughout.
function camera.nudge(direction)
    local s = state
    if not s or s.grid or not s.rendered or (direction ~= 1 and direction ~= -1) then return false end
    s.target = s.angle + math.max(-math.pi, math.min(math.pi, s.target - s.angle + direction * math.pi / 2))
    return true
end

local function advance()
    local s = state
    if not s or not DoesCamExist(s.cam) or not DoesEntityExist(s.vehicle) then return false end

    local now = GetGameTimer()
    if IsCamRendering(s.cam) then
        local dt = math.min((now - s.prev) & 0xffffffff, 80) / 1000
        s.prev, s.rendered = now, true
        if s.grid then
            local elapsed = ((now - s.started) & 0xffffffff) / 3200
            if elapsed >= 1 then return false end
            s.angle = HEADING + 1.25 * elapsed * (2 - elapsed)
        elseif s.target ~= s.angle then
            local delta = s.target - s.angle
            s.angle = math.abs(delta) < 0.002 and s.target or s.angle + delta * (1 - math.exp(-8 * dt))
        else
            return true
        end
        return pose(s)
    elseif s.rendered or ((now - s.started) & 0xffffffff) >= START_TIMEOUT then
        -- Don't repeatedly toggle scripted rendering: it steals camera ownership and can flicker.
        return false
    end

    return true
end

CreateThread(function()
    while true do
        if state then
            local ok, keep = pcall(advance)
            if not ok or not keep then camera.close() end
        end
        local moving = state and (state.grid or state.angle ~= state.target)
        Wait(moving and 0 or state and 50 or 125)
    end
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then camera.close() end
end)
