Models = { female = '0x6B13B6B43F959856', male = '0xFBF1DAE41545B75D' }

-- Individual GTA VI item keys. Keep each list append-only: saves use indices.
Wardrobe = {
    female = {
        tops = { 0x058aa8f3, 0x1469cb27, 0x15bd7749, 0x1ea35b24 },
        shorts = { 0x034b989d, 0x12218da4, 0x13788de5, 0x13dacc4d },
        shoes = { 0x0099f1ef, 0x02c049ac, 0x0fa407d0, 0x102f2d2e }
    },
    male = {
        tops = { 0x0f0d6b03, 0x1a403da7, 0x1b36978a, 0x1da98913 },
        shorts = { 0x0211d64c, 0x02202800, 0x03205cdb, 0x03e5a476 },
        shoes = { 0x08fe0fb2, 0x09050a5e, 0x09c19031, 0x0a233319 }
    }
}

-- Only named controls from VI:MP's client/bodynames.h are accepted.
StudioControls = {}
for name in ([[
    chest_fat chest_muscle breast_size breast_height breast_spacing breast_round cleavage chest_height
    belly_fat belly_muscle belly_round love_handles love_handles_muscle hip_fat hip_muscle hip_width hip_height
    butt_fat butt_muscle butt_size thigh_fat thigh_muscle calf_fat calf_muscle shoulder_fat shoulder_muscle
    upper_arm_fat upper_arm_muscle biceps triceps forearm_fat forearm_muscle back_fat back_muscle neck_fat neck_muscle
]]):gmatch('%S+') do StudioControls[name] = true end

function StudioProfile(p)
    if type(p) ~= 'table' or not (Models[p.model] or StudioModels[p.model]) then return end
    local result = {model = p.model}
    -- Opaque and private to this profile. The client checks the build and model.
    if p.refs ~= nil then
        if type(p.refs) ~= 'string' or #p.refs > 256 or not p.refs:match('^v1:%x+:%x+:%x+$') then return end
        result.refs = p.refs
    end
    if p.localLook ~= nil then
        if type(p.localLook) ~= 'string' or #p.localLook ~= 8 or not p.localLook:match('^%x+$') then return end
        result.localLook = p.localLook
    end
    local function valid(n, lo, hi)
        return type(n) == 'number' and n >= lo and n <= hi and n % 1 == 0
    end
    if not valid(p.height, 95, 115) or not valid(p.fat, -50, 50) or not valid(p.muscle, -50, 50) then return end
    result.height, result.fat, result.muscle = p.height, p.fat, p.muscle
    result.detail, result.pieces = {}, {}
    if type(p.detail or {}) ~= 'table' or type(p.pieces or {}) ~= 'table' then return end
    for name, value in pairs(p.detail or {}) do
        if not StudioControls[name] or not valid(value, -50, 50) then return end
        result.detail[name] = value
    end
    -- Version 1 stored three indices. Convert them to stable item IDs once.
    for slot, items in pairs(Wardrobe[p.model] or {}) do
        if p[slot] ~= nil then
            if not valid(p[slot], 0, #items) then return end
            if p[slot] > 0 then
                local id = ('%08X'):format(items[p[slot]])
                local item = StudioPieces[id]
                if item then result.pieces['s'..item[3]] = id end
            end
        end
    end
    for slot, id in pairs(p.pieces or {}) do
        local item = StudioPieces[id]
        if not item or slot ~= 's'..item[3] then return end
        if (p.model == 'male' and item[2] == 2) or (p.model == 'female' and item[2] == 1) then return end
        result.pieces[slot] = id
    end
    return result
end
