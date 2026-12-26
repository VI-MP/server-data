-- Run from resources/vimp-appearance. The game bindings below simulate a local ped.
dofile('models.lua')
dofile('pieces.lua')
dofile('catalog.lua')
dofile('browser.lua')
local function example()
    return {model='female', height=100, fat=-20, muscle=50, tops=1, shorts=0, shoes=4}
end
for key, invalid in pairs({model='custom', height=116, fat=-51, muscle=51, tops=5, shorts=-1, shoes=1.5}) do
    local p = example()
    p[key] = invalid
    assert(not StudioProfile(p), key)
end
assert(not StudioProfile(nil) and not StudioProfile({}))
local p = example()
p.injected = true
assert(StudioProfile(p).injected == nil)
local token = 'v1:01020304:6b13b6b43f959856:' .. string.rep('01', 20)
p.refs = token
assert(StudioProfile(p).refs == token)
p.refs = token .. string.rep('a', 260)
assert(not StudioProfile(p))
for model, groups in pairs(Wardrobe) do
    for slot, ids in pairs(groups) do
        for i, hash in ipairs(ids) do
            local legacy = example()
            legacy.model, legacy[slot] = model, i
            local id = ('%08X'):format(hash)
            assert(StudioProfile(legacy).pieces['s'..StudioPieces[id][3]] == id)
        end
    end
end

local look
local events, sent, focus, page, command, edit = {}, {}, false
local model, worn, scale, clock = Models.female, 0, 0, 0
function PlayerPedId() return 42 end
function PlayerId() return 0 end
function GetEntityModel() return tonumber(model) end
function IsPlayerDead() return false end
function IsPedInAnyVehicle() return false end
function SetPlayerModel(_, key) model = key return true end
function GetPlayerModelChangeState() return 2 end
function SetPedBodyShape(_, controls) assert(controls.biceps) return true end
function SetPedBodyScale(_, size) scale = size return true end
function SetPlayerOutfitPiece(hash) worn = hash return true end
function GetPlayerOutfitNow() return {{hash=worn}} end
function GetPlayerOutfitRefs() return token end
function IsGameplayCamRendering() return false end
function SetNuiFocus(v) focus = v end
function SendNUIMessage(v) page = v end
function RegisterCommand(name, fn) if name == 'look' then look = fn else assert(name == 'character') command = fn end end
function RegisterNUICallback(name, fn) if name == 'edit' then edit = fn end end
function IsPedMale() return model == tonumber(Models.male) end
function IsModelAPed(key) return key ~= 123 end
local hashes, count = {}, 1000
function GetModelKey(name)
    if not hashes[name] then count = count + 1 hashes[name] = count end
    return hashes[name]
end
function RegisterNetEvent(name, fn) events[name] = fn end
function AddEventHandler(name, fn) events[name] = fn end
function TriggerServerEvent(name, value) sent[name] = value end
function GetGameTimer() return clock end
function Wait(ms) clock = clock + ms end
function SetTimeout() end
function CreateThread() end
dofile('client.lua')
function CreateThread(fn) fn() end

local function click(action)
    edit(action, function(reply) assert(reply.ok) end)
end
command()
assert(focus and page.action == 'show')
click({action='model',model='male'})
assert(model == tonumber(Models.male) and page.profile.model == 'male')
click({action='wear',id='1A403DA7'})
assert(worn == Wardrobe.male.tops[2] and page.profile.pieces.s0 == '1A403DA7')
click({action='wear',id='INVALID'})
assert(page.profile.pieces.s0 == '1A403DA7')
local shape = StudioProfile(page.profile)
shape.height = 112
click({action='shape',profile=shape})
assert(scale == 1.12)
click({action='save'})
assert(page.busy and sent['studio:save'].height == 112)
assert(sent['studio:save'].refs == token)
events['studio:result'](true)
assert(not page.busy and page.message == 'Character saved')
click({action='close'})
assert(not focus and page.action == 'hide')
-- A late initial load cannot overwrite an edit. A fresh client restores the save.
events['studio:loaded'](example())
assert(model == tonumber(Models.male))
function CreateThread() end
dofile('client.lua')
function CreateThread(fn) fn() end
local restored = false
function SetPlayerOutfitRefs(refs)
    assert(model == tonumber(Models.female) and refs == token)
    restored = true
    return true
end
function GetPlayerOutfitRefsState() return 2 end
local loaded = example()
loaded.refs = token
events['studio:loaded'](loaded)
assert(restored)
assert(model == tonumber(Models.female) and scale == 1 and worn == Wardrobe.female.shoes[4])
local npc = 'a_m_m_aa_bigshot_beachpop_mixed_high_00'
assert(StudioBrowse({mode='models', search='bigshot beachpop'}).total > 0)
function GetActivePlayers() return {0, 1002} end
function GetPlayerPed(idx) return idx == 0 and 42 or 50 end
function GetGamePool() return {42,50,51,52,53} end
function DoesEntityExist() return true end
function IsPedAPlayer() return false end
function IsEntityDead() return false end
function IsPedHuman(id) return id ~= 53 end
function GetEntityCoords(id) return {x=id,y=0,z=0} end
function GetEntityModel(id) return id == 42 and tonumber(model) or GetModelKey(npc) end
local near = StudioBrowse({mode='near',scan=true})
assert(near.total == 1 and near.items[1].distance == 9)
-- /look
local pick = function(n) return n end
assert(StudioFind({'male'}) == 'male' and StudioFind({npc}) == npc)
assert(StudioFind({'near'}) == npc)
local none, hint = StudioFind({'zzz'})
assert(not none and hint:find('zzz'))
none, hint = StudioFind({'cs_a'})
assert(not none and hint:find('cs_abe_gonzales'))
assert(StudioFind({'random','cs_abe'}, nil, pick):find('cs_abe', 1, true))
local a = StudioFind({'next','cs_ab'}, 'none of these')
local b = StudioFind({'next','cs_ab'}, a)
assert(a == 'cs_abe_gonzales' and b == 'cs_abel' and StudioFind({'prev','cs_ab'}, b) == a)
assert(StudioFind({'prev','cs_ab'}, a) ~= a)
assert(not StudioFind({'cs','a'}) and StudioFind({'cs','abel'}) == 'cs_abel')
command()
click({action='model',model=npc})
assert(page.profile.model == npc)
local custom = StudioProfile(page.profile)
custom.detail.hip_width = 21
click({action='shape',profile=custom})
assert(page.profile.detail.hip_width == 21)
custom.detail.biceps = 51
assert(not StudioProfile(custom))
custom.detail.biceps = nil
custom.pieces.s0 = 'FFFFFFFF'
assert(not StudioProfile(custom))
custom.model = '0xFFFFFFFFFFFFFFFF'
assert(not StudioProfile(custom))
assert(not StudioProfile({model=custom.model,height=100,muscle=0,fat=0}))

-- No base refs on some peds. Only replay the last local list for the same build and model.
local cached, packed, replayed
function GetPlayerOutfitRefs() return nil, 'no outfit refs' end
function GetGameBuildNumber() return 123 end
function GetHashKey() return 0xabcdef12 end
function SetResourceKvp(_, raw) cached = raw end
function GetResourceKvpString() return cached end
function GetPlayerOutfitNow() return {{hash=1234, variant=55}} end
json = {
    encode = function(v) packed = v return 'encoded' end,
    decode = function(raw) assert(raw == 'encoded') return packed end
}
function SetPlayerOutfit(ids, variants)
    replayed = ids[1] == 1234 and variants[1] == 55
    return true
end
click({action='save'})
local profile = sent['studio:save']
assert(profile.localLook == 'abcdef12' and not profile.refs and not profile.ids)
local function reconnect()
    function CreateThread() end
    dofile('client.lua')
    function CreateThread(fn) fn() end
    events['studio:loaded'](profile)
end
reconnect()
assert(replayed)
replayed = false
packed.build = 124
reconnect()
assert(not replayed)
print('Studio tests passed')
