local open, busy, saving, cam, draft, angle, zoom
local saveRequest = 0
local function current()
    return StudioModelName(GetEntityModel(PlayerPedId()))
end

local function defaults(model)
    return {model=model, height=100, muscle=0, fat=0, detail={}, pieces={}}
end

local function available()
    local names = {}
    if GetPedBodyControls then
        for _, row in ipairs(GetPedBodyControls(PlayerPedId()) or {}) do
            if row.name and StudioControls[row.name] then names[row.name] = true end
        end
    end
    return names
end

local function base(p)
    return {
        belly_fat=p.fat, chest_fat=p.fat, hip_fat=p.fat, thigh_fat=p.fat, upper_arm_fat=p.fat,
        chest_muscle=p.muscle, shoulder_muscle=p.muscle, biceps=p.muscle,
        thigh_muscle=p.muscle, belly_muscle=p.muscle
    }
end

local function refresh(message)
    if open then
        SendNUIMessage({action='show', profile=draft, controls=available(), base=base(draft),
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
    local offsets = base(p)
    for k, v in pairs(offsets) do offsets[k] = v/100 end
    for k, v in pairs(p.detail) do offsets[k] = v/100 end
    local ok, why = SetPedBodyShape(ped, offsets)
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

-- Some ambient models have no base references. Keep their full worn list on this
-- client only. A server may echo the tag for the last save, never supply its items.
local function cacheLook(profile)
    if not GetGameBuildNumber or not GetPlayerOutfitNow or not SetResourceKvp then return end
    local build = GetGameBuildNumber()
    if build == 0 then return end
    local rows = GetPlayerOutfitNow()
    if not rows or #rows == 0 or #rows > 64 then return end
    local ids, variants = {}, {}
    for i, row in ipairs(rows) do ids[i], variants[i] = row.hash, row.variant end
    local raw = json.encode({model=profile.model, build=build, ids=ids, variants=variants})
    local tag = ('%08x'):format(GetHashKey(raw) & 0xffffffff)
    SetResourceKvp('studio:last', raw)
    profile.localLook = tag
    print('studio: Cached ' .. #rows .. ' items')
end

local function restoreLocal(p)
    if not p.localLook or not GetResourceKvpString or not SetPlayerOutfit then return end
    local raw = GetResourceKvpString('studio:last')
    if not raw or ('%08x'):format(GetHashKey(raw) & 0xffffffff) ~= p.localLook then return end
    local ok, look = pcall(json.decode, raw)
    if not ok or type(look) ~= 'table' or look.model ~= p.model or look.build ~= GetGameBuildNumber() then return end
    local accepted, reason = SetPlayerOutfit(look.ids, look.variants)
    if not accepted then return reason or 'Local outfit rejected' end
    Wait(1600)
    print('studio: Requested local outfit')
end

local function restoreBase(refs)
    if not refs then return end
    if not SetPlayerOutfitRefs or not GetPlayerOutfitRefsState then return 'Base restore unavailable' end
    local accepted, why = SetPlayerOutfitRefs(refs)
    if not accepted then return why or 'Base rejected' end
    local deadline = GetGameTimer() + 16000
    repeat Wait(100) until GetPlayerOutfitRefsState() ~= 1 or GetGameTimer() >= deadline
    if GetPlayerOutfitRefsState() ~= 2 then return 'Base restore failed' end
    Wait(350)
    print('studio: Base restored')
end

local function apply(p)
    if current() ~= p.model then
        local key = StudioModelKey(p.model)
        if not key or (StudioModels[p.model] and not IsModelAPed(key)) then return 'Unavailable in this build' end
        if not SetPlayerModel(PlayerId(), key) then return 'Could not change model' end
        local untilTime = GetGameTimer() + 10000
        repeat Wait(100) until GetPlayerModelChangeState() ~= 1 or GetGameTimer() >= untilTime
        if current() ~= p.model then return 'Model unavailable' end
        Wait(500)
        pose()
    end
    draft = defaults(p.model)
    local warning = restoreBase(p.refs)
    if not p.refs then warning = restoreLocal(p) end
    if current() ~= p.model then return 'Model changed during restore' end
    local ok, why = body(PlayerPedId(), p)
    if ok then draft.height, draft.muscle, draft.fat, draft.detail = p.height, p.muscle, p.fat, p.detail end
    local slots = {}
    for slot in pairs(p.pieces) do slots[#slots+1] = slot end
    table.sort(slots, function(a,b) return tonumber(a:sub(2)) < tonumber(b:sub(2)) end)
    local failed = 0
    for _, slot in ipairs(slots) do
        if current() ~= p.model or IsPlayerDead(PlayerId()) then return 'Restore interrupted' end
        local id = p.pieces[slot]
        if wear(tonumber(id,16)) then draft.pieces[slot] = id else failed = failed + 1 end
    end
    if failed > 0 then return ('%d pieces could not be restored'):format(failed) end
    return warning or why or 'Character ready'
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

-- /look: another look with one line, no window. It is not saved: /character, Save does that.
RegisterCommand('look', function(_, args)
    local function say(text)
        TriggerEvent('chat:addMessage', text)
        print('look: ' .. text)
    end
    local now = current()
    if not args or not args[1] then
        say('You are ' .. (now or 'someone unknown') .. '. /look <name>, random, next, prev, near, male or female.')
        return
    end
    if open or busy or saving then say('One moment, your look is still changing.') return end
    local ped = PlayerPedId()
    if ped == 0 or IsPlayerDead(PlayerId()) or IsPedInAnyVehicle(ped, false, false, false) then
        say('Use /look on foot.')
        return
    end
    local model, why = StudioFind(args, now, math.random)
    if not model then say(why) return end
    run(function()
        local said = apply(defaults(model))
        say(current() == model and 'You are ' .. model .. ' now.' or model .. ': ' .. said)
        return said
    end)
end, false)

RegisterNUICallback('browse', function(data, cb)
    if not open or type(data) ~= 'table' then cb({}) return end
    cb(StudioBrowse(data))
end)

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
    if action == 'model' and (Models[data.model] or StudioModels[data.model]) then
        if current() == data.model then refresh('Model active') return end
        run(function() return apply(defaults(data.model)) end)
        return
    end
    if current() ~= draft.model then refresh('Select a model first') return end
    if action == 'shape' then
        local p = StudioProfile(data.profile)
        if not p or p.model ~= draft.model then return end
        local ok, why = body(PlayerPedId(), p)
        if ok then draft.height, draft.fat, draft.muscle, draft.detail = p.height, p.fat, p.muscle, p.detail end
        refresh(ok and 'Body updated' or why)
    elseif action == 'wear' then
        local item = StudioPieces[data.id]
        local fit = IsPedMale(PlayerPedId()) and 1 or 2
        if not item or (item[2] ~= 0 and item[2] ~= fit) then return end
        run(function()
            local ok, why = wear(tonumber(data.id,16))
            if ok then draft.pieces['s'..item[3]] = data.id end
            return ok and 'Piece equipped' or why
        end)
    elseif action == 'save' then
        saveRequest = saveRequest + 1
        local request = saveRequest
        saving = true
        refresh('Saving…')
        local profile = StudioProfile(draft)
        if GetPlayerOutfitRefs then
            local refs, why = GetPlayerOutfitRefs()
            profile.refs = refs
            print(refs and 'studio: Base captured' or 'studio: Base unavailable ' .. tostring(why))
        end
        if not profile.refs then cacheLook(profile) end
        TriggerServerEvent('studio:save', profile)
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
                    p.detail = v.detail
                    p = StudioProfile(p)
                    if p then
                        local tag = table.concat({ped,p.height,p.muscle,p.fat}, '/')
                        for name in pairs(StudioControls) do
                            if p.detail[name] then tag = tag .. name .. p.detail[name] end
                        end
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
