-- Run from resources/vimp-appearance. The game bindings below simulate a local ped.
dofile('catalog.lua')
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
function IsGameplayCamRendering() return false end
function SetNuiFocus(v) focus = v end
function SendNUIMessage(v) page = v end
function RegisterCommand(name, fn) assert(name == 'character') command = fn end
function RegisterNUICallback(name, fn) assert(name == 'edit') edit = fn end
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
assert(model == Models.male and page.profile.model == 'male')
click({action='wear',slot='tops',index=2})
assert(worn == Wardrobe.male.tops[2] and page.profile.tops == 2)
click({action='wear',slot='tops',index=55})
assert(page.profile.tops == 2)
local shape = StudioProfile(page.profile)
shape.height = 112
click({action='shape',profile=shape})
assert(scale == 1.12)
click({action='save'})
assert(page.busy and sent['studio:save'].height == 112)
events['studio:result'](true)
assert(not page.busy and page.message == 'Character saved')
click({action='close'})
assert(not focus and page.action == 'hide')
-- A late initial load cannot overwrite an edit. A fresh client restores the save.
events['studio:loaded'](example())
assert(model == Models.male)
function CreateThread() end
dofile('client.lua')
function CreateThread(fn) fn() end
events['studio:loaded'](example())
assert(model == Models.female and scale == 1 and worn == Wardrobe.female.shoes[4])
print('Studio tests passed')
