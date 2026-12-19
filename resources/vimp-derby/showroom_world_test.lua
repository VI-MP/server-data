-- Single-client test instances only. Use the game's regular car spawner at a surveyed stand.
-- VI:MP can clean late Lua completions while this resource is alive. If the native itself
-- times out or the resource VM is stopped mid-spawn, cancellation is not guaranteed.
DerbyWorldShowroomTest = {}
function DerbyWorldShowroomTest.new()
    local g = Config and Config.Garage and Config.Garage.Showroom
    if type(g) ~= 'table' or g.AllowWorldSpawnForTest ~= true then return nil end
    for _, n in ipairs({'CreateThread','CreateVehicle','DoesEntityExist','GetEntityModel',
        'DeleteEntity','FreezeEntityPosition','SetEntityCollision','GetEntityCollisionDisabled',
        'SetVehicleDoorsLockedForAllPlayers','SetVehicleUndriveable'}) do
        if type(_ENV[n]) ~= 'function' then return nil end
    end
    local api = {}
    local nextId, active, queued, busy = 0, nil, nil, false
    local owned = {}
    local function remove(handle, model)
        if not handle or handle == 0 then return end
        if DoesEntityExist(handle) and GetEntityModel(handle) == model then pcall(DeleteEntity,handle) end
        owned[handle] = nil
    end
    local function run()
        while queued do
            local job = queued
            queued = nil
            local p = job.pos
            local ok, handle = pcall(CreateVehicle,job.model,p.x,p.y,p.z,p.heading)
            if ok and type(handle) == 'number' and handle > 0 and DoesEntityExist(handle)
                and GetEntityModel(handle) == job.model then
                owned[handle] = job.model
                if active ~= job then
                    remove(handle, job.model)
                else
                    local prepared = pcall(function()
                        FreezeEntityPosition(handle,true)
                        SetEntityCollision(handle,false,false,false)
                        SetVehicleDoorsLockedForAllPlayers(handle,true)
                        SetVehicleUndriveable(handle,true)
                        assert(GetEntityCollisionDisabled(handle) == true)
                    end)
                    if prepared then job.result = handle
                    else remove(handle,job.model); job.result = false end
                end
            elseif active == job then job.result = false end
        end
        busy = false
    end
    function api.begin(model,pos)
        if active then return nil end
        nextId = nextId + 1
        local job = {id=nextId,model=model,pos=pos}
        active, queued = job, job
        if not busy then busy=true; CreateThread(run) end
        return job.id
    end
    function api.poll(id)
        if not active or active.id ~= id then return false end
        local r = active.result
        if r ~= nil then active=nil end
        return r
    end
    function api.cancel(id)
        if not active or active.id ~= id then return false end
        local a = active
        active = nil
        if queued == a then queued = nil end
        if a.result and owned[a.result] then remove(a.result,a.model) end
        return true
    end
    function api.destroy(handle)
        local model=owned[handle]
        if not model then return false end
        remove(handle,model)
        return true
    end
    function api.exists(handle)
        local model=owned[handle]
        return model ~= nil and DoesEntityExist(handle) and GetEntityModel(handle) == model
    end
    return api
end
