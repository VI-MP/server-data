-- The voice HUD on a pretend client: `lua5.4 tests/voice_hud_spec.lua` from the repository's folder.
-- It says where the HUD lands in the window's pixels, not how the real game draws it.
local failures = 0
local function check(ok, what)
    print((ok and 'ok   ' or 'FAIL ') .. what)
    if not ok then failures = failures + 1 end
end

-- One frame of the HUD in a window of W x H at an interface size: its right and top edges, in window pixels.
local function hud(W, H, scale, old)
    local unit = H / 1080 * scale  -- a design pixel, as the client scales it (client/ui_kit.h)
    local threads, plate = {}, nil
    local env = setmetatable({}, { __index = _G })
    env.GetConvar = function(_, default) return default end
    env.MumbleSetTalkerProximity = function() end
    env.CreateThread = function(f) threads[#threads + 1] = coroutine.create(f) end
    env.Wait = function() coroutine.yield() end
    env.GetGameTimer = function() return 0 end
    env.PlayerId = function() return 0 end
    env.GetActivePlayers = function() return {} end
    env.GetVimpVoiceState = function()
        return { talking = false, mode = 'ptt', key = 'N', micLevel = 0, ackAgo = -1, heardBy = 0 }
    end
    env.MeasureVimpText = function(text, size) return #text * size * 0.6 end
    env.DrawVimpText = function() end
    env.DrawVimpRect = function(x, y, w) if w > 0 then plate = { right = (x + w) * unit, top = y * unit } end end
    if not old then env.GetVimpDrawSize = function() return W / unit, H / unit end end
    assert(loadfile('resources/voice/client.lua', 't', env))()
    for _, co in ipairs(threads) do assert(coroutine.resume(co)) end
    return plate, unit
end

for _, window in ipairs({ { 1920, 1080 }, { 2560, 1440 }, { 2560, 1080 }, { 1280, 800 } }) do
    for _, scale in ipairs({ 0.5, 0.75, 1, 1.25, 2, 3 }) do
        local W, H = window[1], window[2]
        local plate, unit = hud(W, H, scale)
        check(math.abs(W - plate.right - 24 * unit) < 0.01 and math.abs(H - plate.top - 184 * unit) < 0.01,
            ('%dx%d at %d%%: in the bottom right corner'):format(W, H, scale * 100))
    end
end

local plate = hud(1920, 1080, 1, true)
check(plate.right == 1896 and plate.top == 896, 'a client without GetVimpDrawSize: where it was')

os.exit(failures == 0 and 0 or 1)
