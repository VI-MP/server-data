local open, busy, saving, cam, draft, angle, zoom
local saveRequest = 0
local function current()
    local key = GetEntityModel(PlayerPedId())
    for name, model in pairs(Models) do
        if key == tonumber(model) then return name end
    end
end

local function defaults(model)
    return {model=model, height=100, muscle=0, fat=0, tops=0, shorts=0, shoes=0}
end

local function refresh(message)
    if open then
        SendNUIMessage({action='show', profile=draft, wardrobe=Wardrobe[draft.model],
            busy=busy or saving or false, message=message or '', camera=cam ~= nil})
    end
    if message then print('studio: ' .. message) end
end

local function close()
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({action='hide'})
    if cam then
        if IsCamRendering(cam) then pcall(RenderScriptCams, false, false, 0, true, false, 0) end
        pcall(DestroyCam, cam, false)
        cam = nil
    end
end

local function pose()
    if not cam then return end
    local ped = PlayerPedId()
    local p = GetEntityCoords(ped, true, false)
    local a = GetEntityHeading(ped) + angle
    local d = zoom and 1.45 or 3.35
    local z = p.z + (zoom and 0.47 or 0.0)
    SetCamCoord(cam, vector3(p.x - d*math.sin(a), p.y + d*math.cos(a), z + 0.12), false)
    PointCamAtCoord(cam, vector3(p.x, p.y, z))
end

local function camera()
    if not IsGameplayCamRendering() then return end
    local handle = CreateCamera(GetHashKey('DEFAULT_SCRIPTED_CAMERA'), false)
    if not handle or handle <= 0 or not DoesCamExist(handle) then return end
    cam, angle, zoom = handle, 0, false
    pose()
    SetCamFov(cam, 40.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, false, 0)
end

local function body(ped, p)
    if not SetPedBodyShape or not SetPedBodyScale then return false, 'Body controls unavailable' end
    local f, m = p.fat/100, p.muscle/100
    local ok, why = SetPedBodyShape(ped, {
        belly_fat=f, chest_fat=f, hip_fat=f, thigh_fat=f, upper_arm_fat=f,
        chest_muscle=m, shoulder_muscle=m, biceps=m, thigh_muscle=m, belly_muscle=m
    })
    local scaled, reason = SetPedBodyScale(ped, p.height/100)
    return ok and scaled, why or reason
end

local function wear(hash)
    if not SetPlayerOutfitPiece or not GetPlayerOutfitNow then return false, 'Outfit editing unavailable' end
    local ok, why = SetPlayerOutfitPiece(hash, 0, false)
    if not ok then return false, why end
    for i=1,42 do
        Wait(200)
        for _, row in ipairs(GetPlayerOutfitNow() or {}) do
            if row.hash == hash then return true end
        end
    end
    return false, 'Item did not load'
end

local function apply(p)
    if current() ~= p.model then
        if not SetPlayerModel(PlayerId(), Models[p.model]) then return 'Could not change model' end
        local untilTime = GetGameTimer() + 10000
        repeat Wait(100) until GetPlayerModelChangeState() ~= 1 or GetGameTimer() >= untilTime
        if current() ~= p.model then return 'Model unavailable' end
        Wait(500)
        pose()
    end
    draft = defaults(p.model)
    local ok, why = body(PlayerPedId(), p)
    if ok then draft.height, draft.muscle, draft.fat = p.height, p.muscle, p.fat end
    for _, slot in ipairs({'tops','shorts','shoes'}) do
        if p[slot] > 0 then
            local worn, reason = wear(Wardrobe[p.model][slot][p[slot]])
            if worn then draft[slot] = p[slot] else why = reason end
        end
    end
    return why or 'Character ready'
end

local function run(fn)
    busy = true
    refresh('Loading…')
    CreateThread(function()
        local ok, result = pcall(fn)
        busy = false
        if not ok then print(tostring(result)) end
        refresh(ok and result or 'Preview failed')
    end)
end

RegisterCommand('character', function()
    if open then close() return end
    local ped = PlayerPedId()
    if ped == 0 or IsPlayerDead(PlayerId()) or IsPedInAnyVehicle(ped, false, false, false) then
        TriggerEvent('chat:addMessage', 'Use /character on foot.')
        return
    end
    local model = current()
    if not draft or draft.model ~= model then draft = defaults(model or 'female') end
    open = true
    local ok, err = pcall(camera)
    if not ok then print(tostring(err)) end
    SetNuiFocus(true, true)
    refresh(model and 'Preview live' or 'Select a model first')
end, false)

RegisterNUICallback('edit', function(data, cb)
    cb({ok=true})
    if not open or type(data) ~= 'table' then return end
    local action = data.action
    if action == 'close' then close() return end
    if action == 'left' or action == 'right' or action == 'zoom' then
        if not cam then return end
        if action == 'zoom' then zoom = not zoom
        else angle = angle + (action == 'left' and -1 or 1)*math.pi/6 end
        pose()
        return
    end
    if busy or saving then return end
    if action == 'model' and Models[data.model] then
        if current() == data.model then refresh('Model active') return end
        run(function() return apply(defaults(data.model)) end)
        return
    end
    if current() ~= draft.model then refresh('Select a model first') return end
    if action == 'shape' then
        local p = StudioProfile(data.profile)
        if not p or p.model ~= draft.model then return end
        local ok, why = body(PlayerPedId(), p)
        if ok then draft.height, draft.fat, draft.muscle = p.height, p.fat, p.muscle end
        refresh(ok and 'Body updated' or why)
    elseif action == 'wear' then
        local slot, i = data.slot, data.index
        local items = Wardrobe[draft.model][slot]
        if not items or not items[i] then return end
        run(function()
            local ok, why = wear(items[i])
            if ok then draft[slot] = i end
            return ok and 'Piece equipped' or why
        end)
    elseif action == 'save' then
        saveRequest = saveRequest + 1
        local request = saveRequest
        saving = true
        refresh('Saving…')
        TriggerServerEvent('studio:save', draft)
        SetTimeout(5000, function()
            if saving and request == saveRequest then saving = false refresh('Save timed out') end
        end)
    end
end)

RegisterNetEvent('studio:result', function(ok)
    if not saving then return end
    saving = false
    refresh(ok and 'Character saved' or 'Save failed. Try again.')
end)

RegisterNetEvent('studio:loaded', function(data)
    local saved = StudioProfile(data)
    if saved and not draft and not open and not busy then run(function() return apply(saved) end) end
end)

CreateThread(function()
    repeat Wait(250) until PlayerPedId() ~= 0 and IsScreenFadedIn() and not GetIsLoadingScreenActive()
    Wait(5500)
    TriggerServerEvent('studio:load')
end)

-- Game sync handles clothing. Body offsets must be reapplied to each new remote ped.
CreateThread(function()
    local applied = {}
    while true do
        Wait(1000)
        local seen = {}
        for _, idx in ipairs(GetActivePlayers()) do
            if idx ~= PlayerId() then
                local id, ped = GetPlayerServerId(idx), GetPlayerPed(idx)
                local v = Player(id).state.studioBody
                if ped ~= 0 and type(v) == 'table' then
                    local p = defaults('female')
                    p.height, p.muscle, p.fat = v.height, v.muscle, v.fat
                    if StudioProfile(p) then
                        local tag = table.concat({ped,p.height,p.muscle,p.fat}, '/')
                        if applied[id] == tag or body(ped,p) then seen[id] = tag end
                    end
                end
            end
        end
        applied = seen
    end
end)

CreateThread(function()
    while true do
        Wait(250)
        if open and (PlayerPedId() == 0 or IsPlayerDead(PlayerId())) then close() end
    end
end)
AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() and open then close() end
end)
