-- /prop [model]: a prop 3 m in front of you (a model name, or a 64-bit key). /prop again removes the last one.
local last = 0

RegisterCommand('prop', function(_, args)
    if last ~= 0 then
        DeleteObject(last)
        last = 0
        if not args[1] then return end
    end
    local model = args[1] or 'prop_barrier_windsock_01a'
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local h = GetEntityHeading(ped) -- radians in GTA VI
    local x, y = pos.x - math.sin(h) * 3.0, pos.y + math.cos(h) * 3.0
    CreateThread(function()
        -- GetEntityCoords gives the hips, about 1 m above the feet.
        local obj = CreateObject(model, x, y, pos.z - 1.0, false, false, false)
        if obj == 0 then
            TriggerEvent('chat:addMessage', { args = { 'mapdemo', 'the game would not make ' .. model } })
        else
            last = obj
        end
    end)
end, false)
