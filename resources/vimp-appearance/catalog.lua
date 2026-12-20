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

function StudioProfile(p)
    if type(p) ~= 'table' or not Models[p.model] then return end
    local result = {model = p.model}
    local function valid(n, lo, hi)
        return type(n) == 'number' and n >= lo and n <= hi and n % 1 == 0
    end
    if not valid(p.height, 95, 115) or not valid(p.fat, -50, 50) or not valid(p.muscle, -50, 50) then return end
    result.height, result.fat, result.muscle = p.height, p.fat, p.muscle
    for slot, items in pairs(Wardrobe[p.model]) do
        if not valid(p[slot], 0, #items) then return end
        result[slot] = p[slot]
    end
    return result
end
