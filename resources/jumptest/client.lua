-- jumptest, the player's side: each part of the round the bot announces (jumptest:seg: standing still, walking or
-- running across, with or without a jump, aiming or not), its copy here is watched every frame until the part is
-- over and a moment more, and measured:
--   jerks    frames where the copy's sideways speed changed faster than a person can (a snap: it was placed)
--   zsnaps   frames where its height changed more than 0.25 m at once
--   back     times it went backwards along its way
--   stalls   times it nearly stopped halfway (under 30 % of the bot's speed for 150 ms)
--   lat      how far it left the bot's line, at most (m)
--   speed    its speed along the way in the middle of the line, against the bot's (%)
--   drift    standing parts: how far it moved from where it stood (m)
--   rise     jumps: how high it rose (PASS = MIN_RISE or more), and whether the jump animation played
--   face     aiming: how far its heading was from us, on average (degrees)
-- Each part gets OK or BAD by the limits below, and a summary per style and kind comes at the end of the run.

local MIN_RISE = 0.25
local MIN_RISE_ANIM = 0.15 -- with the jump animation the game's own jump plays: its height is the game's, not the bot's 0.55 m
local AFTER_MS = 1500     -- watched after the bot's part ends (the copy is ~0.2 s behind, then settles)
local JERK = 15.0         -- m/s2 sideways, speeds taken over 100 ms (a frame's position repeats now and then): more is a snap
local LIMITS = { lat = 0.35, speedLo = 80, speedHi = 135, drift = 0.3, face = 25, over = 0.4 }

local bot, style, plan = nil, nil, nil
local results = {} -- results[style][kind] = { n, ok, sums... }
local order = {}

local function say(text)
    print('[jumptest] ' .. text)
    TriggerServerEvent('jumptest:result', text) -- the server prints it and puts it in your chat
end

local function truthy(v) return v == true or (type(v) == 'number' and v ~= 0) end

RegisterNetEvent('jumptest:round', function(b, s, i, total, p)
    bot, style, plan = b, s, p
    if not results[s] then
        results[s] = {}
        order[#order + 1] = s
    end
    say(('style %d (%d of %d), plan %s: watch the bot'):format(s, i, total, tostring(p)))
    -- Where we stand and look: the bot may be too far to get our poses (the server sends them within vimp_range
    -- only, and freeroam moves us to the spawn point after the bot first stood in front of us).
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    TriggerServerEvent('jumptest:here', c.x, c.y, c.z, GetEntityHeading(ped))
end)

-- This build's GET_ENTITY_HEADING answers in radians (client/vimp.cpp); degrees are taken as they come.
local function headingDeg(e)
    local h = GetEntityHeading(e) or 0.0
    if math.abs(h) <= 6.2832 + 0.01 then h = math.deg(h) end
    return h
end

local function angleOff(a, b)
    local d = (a - b) % 360.0
    if d > 180.0 then d = 360.0 - d end
    return d
end

local function measure(s, kind, n, height, speed, line, dur)
    local p = GetPlayerFromServerId(bot or -1)
    local ped = p ~= -1 and GetPlayerPed(p) or 0
    local r = results[s] and results[s][kind]
    if not r then
        r = { n = 0, ok = 0, pass = 0, anim = 0, rise = 0, jerks = 0, zsnaps = 0, back = 0, stalls = 0, lat = 0, speed = 0,
            speedN = 0, drift = 0, face = 0, faceN = 0 }
        results[s][kind] = r
    end
    r.n = r.n + 1
    if ped == 0 or not DoesEntityExist(ped) then
        say(('style %d %s #%d: BAD (no copy of the bot here)'):format(s, kind, n))
        return
    end
    local fx, fy, tx, ty = line[1] or 0.0, line[2] or 0.0, line[3] or 0.0, line[4] or 0.0
    local L = math.sqrt((tx - fx) ^ 2 + (ty - fy) ^ 2)
    local ux, uy = 0.0, 0.0
    if L > 0.1 then ux, uy = (tx - fx) / L, (ty - fy) / L end
    local moving = speed > 0.1 and L > 0.1
    local jump = height > 0.0
    local aim = kind:find('^aim') ~= nil

    local c0 = GetEntityCoords(ped, true, false)
    local baseZ, top, anim = c0.z, c0.z, false
    local jerks, jerkMax, lastJerk, zsnaps = 0, 0.0, -1000, 0
    local back, lastBack, stalls, stallFrom, lastStall = 0, -1000, 0, nil, -1000
    local latMax, drift = 0.0, 0.0
    local midT0, midS0, midT1, midS1
    local faceSum, faceN = 0.0, 0
    local me = PlayerPedId()
    local prev, prev2 = nil, nil -- { t, x, y, z }
    local win = {}
    local trace, lastTrace = {}, -1000 -- every 100 ms: ms since the part began, along the line (m), sideways (m), heading, height (m)
    local t0 = GetGameTimer()
    local untilT = t0 + dur + AFTER_MS
    while GetGameTimer() < untilT do
        Wait(0)
        if not DoesEntityExist(ped) then break end
        local t = GetGameTimer()
        local c = GetEntityCoords(ped, true, false)
        local cur = { t, c.x, c.y, c.z }
        if c.z > top then top = c.z end
        if truthy(IsPedJumping(ped)) or truthy(IsPedClimbing(ped)) then anim = true end
        local d = math.sqrt((c.x - c0.x) ^ 2 + (c.y - c0.y) ^ 2)
        if d > drift then drift = d end
        if moving then
            local rx, ry = c.x - fx, c.y - fy
            local along = rx * ux + ry * uy
            local lat = math.abs(rx * uy - ry * ux)
            if along > -1.0 and along < L + 1.0 and lat > latMax then latMax = lat end
            if along >= 0.25 * L and not midT0 then midT0, midS0 = t, along end
            if along <= 0.75 * L then midT1, midS1 = t, along end
            if prev then
                local dt = (t - prev[1]) / 1000.0
                if dt > 0.004 then
                    local va = ((c.x - prev[2]) * ux + (c.y - prev[3]) * uy) / dt
                    if va < -0.5 and t - lastBack > 300 then back = back + 1 lastBack = t end
                    -- Halfway (the middle half of the line): nearly stopped for 150 ms.
                    if along > 0.25 * L and along < 0.75 * L and t < t0 + dur + 600 then
                        if va < 0.3 * speed then
                            stallFrom = stallFrom or t
                            if t - stallFrom >= 150 and t - lastStall > 500 then stalls = stalls + 1 lastStall = t end
                        else
                            stallFrom = nil
                        end
                    end
                end
            end
        end
        if prev and math.abs(c.z - prev[4]) > 0.25 then zsnaps = zsnaps + 1 end
        -- Snaps: the speed over the last 100 ms against the 100 ms before.
        if not win[1] or t - win[#win][1] >= 100 then
            win[#win + 1] = cur
            if #win > 3 then table.remove(win, 1) end
            if #win == 3 then
                local a, b, d = win[1], win[2], win[3]
                local dt1, dt2 = (b[1] - a[1]) / 1000.0, (d[1] - b[1]) / 1000.0
                if dt1 < 0.3 and dt2 < 0.3 then
                    local v1x, v1y = (b[2] - a[2]) / dt1, (b[3] - a[3]) / dt1
                    local v2x, v2y = (d[2] - b[2]) / dt2, (d[3] - b[3]) / dt2
                    local acc = math.sqrt((v2x - v1x) ^ 2 + (v2y - v1y) ^ 2) / ((dt1 + dt2) / 2)
                    if acc > jerkMax then jerkMax = acc end
                    if acc > JERK and t - lastJerk > 250 then jerks = jerks + 1 lastJerk = t end
                end
            end
        end
        if aim and t < t0 + dur then
            local m = GetEntityCoords(me, true, false)
            local want = math.deg(math.atan(-(m.x - c.x), m.y - c.y))
            faceSum = faceSum + angleOff(headingDeg(ped), want)
            faceN = faceN + 1
        end
        if t - lastTrace >= 100 then
            lastTrace = t
            local rx, ry = c.x - fx, c.y - fy
            local a, l = rx * ux + ry * uy, rx * uy - ry * ux
            if not moving then a, l = c.x - c0.x, c.y - c0.y end -- standing: east/north of where it stood
            trace[#trace + 1] = ('%d:%.2f/%.2f/%.0f/%.2f'):format(t - t0, a, l, headingDeg(ped), c.z - c0.z)
        end
        prev2, prev = prev, cur
    end
    print(('[jumptest] trace style %d %s #%d (bot: %.1f m in %d ms): %s'):format(s, kind, n, L, dur, table.concat(trace, ' ')))
    local rise = top - baseZ
    local spd = nil
    if moving and midT0 and midT1 and midT1 > midT0 + 100 then spd = (midS1 - midS0) / ((midT1 - midT0) / 1000.0) / speed * 100 end
    local face = faceN > 0 and faceSum / faceN or nil
    local over = nil
    if moving and prev then over = (prev[2] - fx) * ux + (prev[3] - fy) * uy - L end

    local bad = {}
    if jerks > 0 then bad[#bad + 1] = 'jerks' end
    if zsnaps > (jump and 1 or 0) then bad[#bad + 1] = 'zsnaps' end
    if moving then
        if back > 0 then bad[#bad + 1] = 'back' end
        if stalls > 0 then bad[#bad + 1] = 'stalls' end
        if latMax > LIMITS.lat then bad[#bad + 1] = 'lat' end
        if not spd or spd < LIMITS.speedLo or spd > LIMITS.speedHi then bad[#bad + 1] = 'speed' end
        if over and math.abs(over) > LIMITS.over then bad[#bad + 1] = 'end' end
    elseif not jump and drift > LIMITS.drift then
        bad[#bad + 1] = 'drift'
    end
    if jump then
        if rise < (anim and MIN_RISE_ANIM or MIN_RISE) then bad[#bad + 1] = 'rise' end
        if not anim then bad[#bad + 1] = 'anim' end
    end
    if aim and (not face or face > LIMITS.face) then bad[#bad + 1] = 'face' end
    local ok = #bad == 0

    r.ok = r.ok + (ok and 1 or 0)
    r.jerks = r.jerks + jerks
    r.zsnaps = r.zsnaps + zsnaps
    r.back = r.back + back
    r.stalls = r.stalls + stalls
    if latMax > r.lat then r.lat = latMax end
    if spd then r.speed, r.speedN = r.speed + spd, r.speedN + 1 end
    if drift > r.drift then r.drift = drift end
    if jump then
        if rise >= (anim and MIN_RISE_ANIM or MIN_RISE) then r.pass = r.pass + 1 end
        if anim then r.anim = r.anim + 1 end
        r.rise = r.rise + rise
    end
    if face then r.face, r.faceN = r.face + face, r.faceN + 1 end

    local parts = { ('jerks %d (max %.0f m/s2)'):format(jerks, jerkMax), ('zsnaps %d'):format(zsnaps) }
    if moving then
        parts[#parts + 1] = ('back %d, stalls %d, lat %.2f m, speed %s, ends %+.2f m from the end'):format(back, stalls, latMax,
            spd and ('%.0f%%'):format(spd) or '?', over or 0)
    else
        parts[#parts + 1] = ('drift %.2f m'):format(drift)
    end
    if jump then parts[#parts + 1] = ('rose %.2f of %.2f m, anim %s'):format(rise, height, anim and 'yes' or 'no') end
    if aim then parts[#parts + 1] = ('face %s'):format(face and ('%.0f deg'):format(face) or '?') end
    say(('style %d %s #%d: %s%s | %s'):format(s, kind, n, ok and 'OK' or 'BAD', ok and '' or (' (' .. table.concat(bad, ',') .. ')'),
        table.concat(parts, ', ')))
end

RegisterNetEvent('jumptest:seg', function(kind, n, height, speed, line, dur)
    local s = style
    CreateThread(function()
        measure(s, kind, n, tonumber(height) or 0.0, tonumber(speed) or 0.0, type(line) == 'table' and line or {}, tonumber(dur) or 0)
    end)
end)

RegisterNetEvent('jumptest:done', function(why)
    say('summary (OK = no snap, no stop, on its line, at speed, and for a jump: the animation and rose ' .. MIN_RISE_ANIM .. ' m):')
    for _, s in ipairs(order) do
        local parts = {}
        for kind, r in pairs(results[s]) do
            if r.n > 0 then
                local x = ('%s OK %d/%d (jerks %d, zsnaps %d, back %d, stalls %d, lat max %.2f'):format(kind, r.ok, r.n, r.jerks, r.zsnaps,
                    r.back, r.stalls, r.lat)
                if r.speedN > 0 then x = x .. (', speed %.0f%%'):format(r.speed / r.speedN) end
                if r.rise > 0 or r.anim > 0 or r.pass > 0 then x = x .. (', rise PASS %d anim %d avg %.2f m'):format(r.pass, r.anim, r.rise / r.n) end
                if r.faceN > 0 then x = x .. (', face %.0f deg'):format(r.face / r.faceN) end
                parts[#parts + 1] = x .. ')'
            end
        end
        table.sort(parts)
        say(('style %d: %s'):format(s, table.concat(parts, ' | ')))
    end
    results, order = {}, {}
end)

-- jt_probe (server console): TASK_JUMP on our own ped or the bot's copy, and which tasks come and go for 1.5 s.
RegisterNetEvent('jumptest:probe', function(b, what, variant)
    CreateThread(function()
        local ped = PlayerPedId()
        if what == 'copy' then
            local p = GetPlayerFromServerId(b or -1)
            ped = p ~= -1 and GetPlayerPed(p) or 0
        end
        if ped == 0 or not DoesEntityExist(ped) then return say('probe ' .. what .. ': no ped') end
        local function sweep()
            local t = {}
            for i = 0, 599 do if truthy(GetIsTaskActive(ped, i)) then t[i] = true end end
            return t
        end
        local function list(t)
            local l = {}
            for i = 0, 599 do if t[i] then l[#l + 1] = tostring(i) end end
            return table.concat(l, ' ')
        end
        local prev = sweep()
        say(('probe %s v%d: speed %.2f tasks %s'):format(what, variant, GetEntitySpeed(ped) or 0, list(prev)))
        if variant == 1 then ClearPedTasks(ped, false, false) Wait(0) end
        if variant == 2 then SetPedMoveRateOverride(ped, 1.0) end
        if variant == 3 then ForcePedMotionState(ped, -1871534317, false, 0, false) Wait(0) end
        if variant == 4 then
            local h = math.rad(headingDeg(ped))
            SetEntityVelocity(ped, -math.sin(h) * 1.2, math.cos(h) * 1.2, 0.0)
            Wait(0)
        end
        if variant == 5 then TaskStandStill(ped, 1) Wait(0) end
        local z0 = GetEntityCoords(ped, true, false).z
        if variant == 10 then ForcePedMotionState(ped, -668482597, false, 0, false) Wait(0) end
        if variant == 11 then ForcePedMotionState(ped, -530524, false, 0, false) Wait(0) end
        if variant == 12 then SetPedDesiredMoveBlendRatio(ped, 1.0) end
        if variant < 6 or (variant >= 10 and variant <= 13) then TaskJump(ped, false) end
        if variant == 14 then TaskJump(ped, true) end
        local h0 = headingDeg(ped)
        if variant == 15 then ClearPedTasks(ped, false, false) TaskAchieveHeading(ped, (h0 + 90.0) % 360.0, 2000) end
        if variant == 16 then ClearPedTasks(ped, false, false) TaskAchieveHeading(ped, math.rad((h0 + 90.0) % 360.0), 2000) end
        if variant == 8 or variant == 9 then
            local h, c = math.rad(headingDeg(ped)), GetEntityCoords(ped, true, false)
            local d = variant == 8 and 1.0 or 1.5
            TaskJump2(ped, vector3(c.x - math.sin(h) * d, c.y + math.cos(h) * d, c.z + (variant == 9 and 0.6 or 0.0)), 0)
        end
        local long = variant == 7 and 25000 or 1500
        local t0, anim, rise, changes, prevJ = GetGameTimer(), -1, 0.0, {}, false
        while GetGameTimer() - t0 < long do
            Wait(0)
            local ms = GetGameTimer() - t0
            if variant == 13 and ms < 300 then SetPedDesiredMoveBlendRatio(ped, 1.0) end
            local j = truthy(IsPedJumping(ped)) or truthy(IsPedClimbing(ped))
            if anim < 0 and j then anim = ms end
            if variant == 7 and j ~= (prevJ or false) then changes[#changes + 1] = ms .. ':' .. (j and 'JUMPING' or 'landed') end
            prevJ = j
            rise = math.max(rise, GetEntityCoords(ped, true, false).z - z0)
            local now = sweep()
            local d = {}
            for i = 0, 599 do
                if now[i] and not prev[i] then d[#d + 1] = '+' .. i end
                if prev[i] and not now[i] then d[#d + 1] = '-' .. i end
            end
            if #d > 0 then changes[#changes + 1] = ms .. ':' .. table.concat(d, ',') end
            prev = now
        end
        print('[jumptest] probe full: ' .. table.concat(changes, ' '))
        say(('probe %s v%d: jumping at %s ms, rose %.2f m, heading %.0f -> %.0f; %s'):format(what, variant,
            anim >= 0 and tostring(anim) or 'never', rise, h0, headingDeg(ped), table.concat(changes, ' ')))
    end)
end)
