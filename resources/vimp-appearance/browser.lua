-- Keep 64-bit model keys in Lua. Only names and eight-digit garment IDs cross the UI boundary.
local byKey, people, nearby, clothes = {}, {}, {}, {}
local labels = {
    [0]='Tees & tanks', 'Shirts', 'Sweaters', 'Hoodies', 'Jackets', 'Vests', 'Base tops', 'Swimwear',
    'Dresses', 'Coveralls', 'Pants', 'Shorts', 'Skirts', 'Swim bottoms', 'Leggings', 'Shoes', 'Socks',
    'Hats', 'Helmets', 'Masks', 'Glasses', 'Headphones', 'Necklaces', 'Watches', 'Bracelets', 'Rings',
    'Gloves', 'Bags', 'Armor', 'Outfits', 'Other', 'Hair', 'Hair color', 'Beards', 'Brow & beard color',
    'Brows', 'Makeup', 'Nails', 'Tattoos', 'Piercings', 'Teeth', 'Chest hair', 'Other'
}

function StudioModelKey(name)
    if Models[name] then return tonumber(Models[name]) end
    if StudioModels[name] then return GetModelKey(name) end
end

local function index()
    if #people > 0 then return end
    for name, group in pairs(StudioModels) do
        byKey[StudioModelKey(name)] = name
        people[#people+1] = {id=name, group=group}
    end
    table.sort(people, function(a,b) return a.id < b.id end)
    for id, item in pairs(StudioPieces) do
        clothes[#clothes+1] = {id=id, group=labels[item[1]], fit=item[2], slot='s'..item[3]}
    end
    table.sort(clothes, function(a,b) return a.id < b.id end)
end

function StudioModelName(key)
    for name, model in pairs(Models) do
        if key == tonumber(model) then return name end
    end
    index()
    return byKey[key]
end

local function scan()
    local exclude = {[PlayerPedId()]=true}
    for _, idx in ipairs(GetActivePlayers()) do exclude[GetPlayerPed(idx)] = true end
    local p = GetEntityCoords(PlayerPedId(), true, false)
    local distance = {}
    for _, ped in ipairs(GetGamePool('CPed')) do
        if not exclude[ped] and DoesEntityExist(ped) and not IsPedAPlayer(ped)
            and not IsEntityDead(ped) and IsPedHuman(ped) then
            local name = byKey[GetEntityModel(ped)]
            if name then
                local at = GetEntityCoords(ped, true, false)
                local d = math.sqrt((at.x-p.x)^2 + (at.y-p.y)^2 + (at.z-p.z)^2)
                distance[name] = math.min(d, distance[name] or math.huge)
            end
        end
    end
    nearby = {}
    for name, d in pairs(distance) do
        nearby[#nearby+1] = {id=name, group=StudioModels[name], distance=math.floor(d+0.5)}
    end
    table.sort(nearby, function(a,b) return a.distance < b.distance end)
end

-- What /look asks for: the name of a model, or nil and what to say. `now`: the model worn, `random(n)`: 1 to n.
function StudioFind(words, now, random)
    index()
    local first, rest = words[1], table.concat(words, '_', 2)
    local step = ({random=0, next=1, prev=-1})[first]
    if first == 'near' then
        scan()
        if nearby[1] then return nearby[1].id end
        return nil, 'Nobody near to copy.'
    end
    if Models[first] then return first end
    local q = (step and rest or table.concat(words, '_')):lower()
    if not step and StudioModels[q] then return q end
    local found, at = {}, nil
    for _, row in ipairs(people) do
        if row.id:lower():find(q,1,true) or row.group:lower():gsub(' ', '_'):find(q,1,true) then
            found[#found+1] = row.id
            if row.id == now then at = #found end
        end
    end
    if #found == 0 then return nil, 'No look has "' .. q .. '" in its name.' end
    if step == 0 then return found[random(#found)] end
    if step then return found[((at or (step > 0 and 0 or 1)) - 1 + step) % #found + 1] end
    if #found == 1 then return found[1] end
    local some = {}
    for i=1, math.min(8, #found) do some[i] = found[i] end
    return nil, #found .. ' looks: ' .. table.concat(some, ', ') .. (#found > 8 and '...' or '')
end

function StudioBrowse(data)
    index()
    local mode = data.mode
    if mode == 'near' and data.scan then scan() end
    local rows = mode == 'near' and nearby or mode == 'models' and people or clothes
    local fit = IsPedMale(PlayerPedId()) and 1 or 2
    local q = tostring(data.search or ''):sub(1,64):lower():gsub(' ', '_')
    local matches, groups = {}, {}
    for _, row in ipairs(rows) do
        if not row.fit or row.fit == 0 or row.fit == fit then
            groups[row.group] = true
            if (not data.group or data.group == '' or data.group == row.group)
                and (row.id:lower():find(q,1,true) or row.group:lower():gsub(' ', '_'):find(q,1,true)) then
                matches[#matches+1] = row
            end
        end
    end
    local options, page = {}, {}
    for k in pairs(groups) do options[#options+1] = k end
    table.sort(options)
    local pages = math.max(1, math.ceil(#matches/8))
    local n = math.min(pages, math.max(1, math.floor(tonumber(data.page) or 1)))
    for i=(n-1)*8+1, math.min(n*8,#matches) do page[#page+1] = matches[i] end
    return {items=page, groups=options, page=n, pages=pages, total=#matches}
end
