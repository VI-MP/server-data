-- basic-gamemode: hands config.lua to spawnmanager once the world is up, and turns its auto-respawn on.
-- With Config.spawn and Config.model both nil that part does nothing: players stay where VI:MP put them.
-- It also puts a player the game brought back on a hospital's roof at that hospital's door (Config.hospitals).

local function worldUp()
    local ped = PlayerPedId()
    return ped ~= 0 and not GetIsLoadingScreenActive() and IsScreenFadedIn()
end

local SETTLED = 4000  -- ms after the world is up when VI:MP's own start is done (3 s, and a second to act)
local AWAY = 30.0     -- m from Config.spawn: further than a player walks meanwhile

CreateThread(function()
    if not Config.spawn and not Config.model then return end
    local point = nil
    if Config.spawn then
        point = {
            x = Config.spawn.x, y = Config.spawn.y, z = Config.spawn.z,
            heading = Config.spawn.heading or 0.0, model = Config.model,
        }
    else
        point = { model = Config.model }  -- spawnmanager keeps the player where they are and changes the body
    end
    -- Only the place: at once, while the game settles. The body needs a settled world (below).
    local since = nil
    while true do
        if worldUp() then
            since = since or GetGameTimer()
            if GetGameTimer() - since >= 500 then break end
        else
            since = nil
        end
        Wait(100)
    end
    local function place()
        local ped = PlayerPedId()
        RequestCollisionAtCoord(point.x + 0.0, point.y + 0.0, point.z + 0.0)
        SetEntityCoords(ped, point.x + 0.0, point.y + 0.0, point.z + 0.0)
        SetEntityHeading(ped, point.heading)
    end
    local function away()
        local c = GetEntityCoords(PlayerPedId())
        return math.sqrt((c.x - point.x) ^ 2 + (c.y - point.y) ^ 2) > AWAY
    end
    if Config.spawn then place() end
    -- VI:MP ends the story's prologue 3 s after the world is up, and moves the player to vimp_spawn if server.cfg has
    -- one. The player is put back at Config.spawn if that, or the prologue, took them away.
    while GetGameTimer() - since < SETTLED do
        Wait(100)
        if not worldUp() then
            since = GetGameTimer()  -- a fade: the 3 s start again
        elseif Config.spawn and away() then
            place()
        end
    end
    -- Already there: only the body and playerSpawned, so a player who took a few steps is not pulled back.
    local first = Config.spawn and away() and point or { model = Config.model }
    if Config.spawn and Config.respawn then
        exports.spawnmanager:setAutoSpawnCallback(function()
            local to = first or point
            first = nil
            exports.spawnmanager:spawnPlayer(to)
        end)
        exports.spawnmanager:setAutoSpawn(true)  -- spawns now, and again after each death
        return
    end
    exports.spawnmanager:spawnPlayer(first)
    if not Config.respawn or not Config.model then return end
    -- Only a body: the game brings the player back where it wants, and they get the body again.
    local died = false
    while true do
        Wait(250)
        local ped = PlayerPedId()
        if ped ~= 0 and IsEntityDead(ped) then
            died = true
        elseif ped ~= 0 and died then
            died = false
            exports.spawnmanager:spawnPlayer(point)
        end
    end
end)

-- How near a hospital's door (m, on the map) the game must have brought the player back for the door to be theirs,
-- and how near the door (m) they are already there.
local HOSPITAL_RANGE = 150.0
local AT_DOOR = 3.0

local function hospitalDoor(pos)
    local best, bestD = nil, HOSPITAL_RANGE
    for _, h in ipairs(Config.hospitals) do
        local dx, dy = pos.x - h.x, pos.y - h.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= bestD then best, bestD = h, d end
    end
    return best
end

-- How long after coming back to life the player is watched (ms), and how long they must have stayed at the door, with
-- the screen faded in, for it to be over.
local WATCH_MS = 20000
local STAYED_MS = 1500

-- After a death the game brings the player back at a hospital by itself: alive while the screen is still black, on the
-- roof or in the air above it, and held there until it fades in. A player moved only once is taken back up, so they are
-- put at the door as often as it takes, until they stay there with the screen faded in.
CreateThread(function()
    if type(Config.hospitals) ~= 'table' or #Config.hospitals == 0 then return end
    if Config.spawn and Config.respawn then return end  -- spawnmanager takes the player to Config.spawn
    local died, aliveSince, stayedSince, moves = false, nil, nil, 0
    while true do
        Wait(100)
        local ped = PlayerPedId()
        if ped ~= 0 and IsEntityDead(ped) then
            died, aliveSince, stayedSince, moves = true, nil, nil, 0
        elseif ped ~= 0 and died then
            local now, pos, shown = GetGameTimer(), GetEntityCoords(ped), worldUp()
            aliveSince = aliveSince or now
            local door = hospitalDoor(pos)
            if door then
                local flat = math.sqrt((pos.x - door.x) ^ 2 + (pos.y - door.y) ^ 2)
                -- Once at the door with the screen on, the player may walk away: only the height tells the roof then.
                local atDoor = math.abs(pos.z - door.z) <= AT_DOOR and (flat <= AT_DOOR or stayedSince ~= nil)
                if not atDoor then
                    stayedSince = nil
                    RequestCollisionAtCoord(door.x + 0.0, door.y + 0.0, door.z + 0.0)
                    SetEntityCoords(ped, door.x + 0.0, door.y + 0.0, door.z + 0.0)
                    if door.heading then SetEntityHeading(ped, door.heading + 0.0) end
                    moves = moves + 1
                    if moves == 1 then
                        print(('basic-gamemode: to the hospital door, from %.1f %.1f %.1f'):format(pos.x, pos.y, pos.z))
                    end
                elseif shown then
                    stayedSince = stayedSince or now
                    if now - stayedSince >= STAYED_MS then
                        print(('basic-gamemode: at the hospital door (moved %d times)'):format(moves))
                        died = false
                    end
                end
            end
            if died and now - aliveSince > WATCH_MS then
                -- Said with the place, so that a hospital missing from Config.hospitals can be added.
                print(('basic-gamemode: %s, at %.1f %.1f %.1f'):format(
                    door and 'could not keep the player at the hospital door' or 'back away from the known hospitals',
                    pos.x, pos.y, pos.z))
                died = false
            end
        end
    end
end)
