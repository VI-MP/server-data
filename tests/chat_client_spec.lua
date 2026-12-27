-- chat's client script on a pretend client: `lua5.4 tests/chat_client_spec.lua` from the repository's folder.
local failures = 0
local function check(ok, what)
    print((ok and 'ok   ' or 'FAIL ') .. what)
    if not ok then failures = failures + 1 end
end

-- Loads client.lua; `answer` is what SetVimpInterfacePage says (nil: a client without it).
local function load(answer)
    local handlers, net, sent = {}, {}, {}
    local env = setmetatable({}, { __index = _G })
    if answer ~= nil then env.SetVimpInterfacePage = function(part) check(part == 'chat', 'asks for the chat') return answer end end
    env.AddEventHandler = function(name, f) handlers[name] = f end
    env.RegisterNetEvent = function(name, f) handlers[name], net[name] = f, true end
    env.SendNUIMessage = function(m) sent[#sent + 1] = m end
    assert(loadfile('resources/chat/client.lua', 't', env))()
    return handlers, sent, net, env
end

check(next((load())) == nil, 'an older client: it does nothing')
check(next((load(false))) == nil, 'no page: it does nothing')

local on, sent, net, env = load(true)
on['chat:addMessage']('hello')
on['chat:addMessage']({ color = { 255, 0, 300 }, args = { 'Ana', 'hi', 5 } })
on['chat:addMessage']({ args = { 'only text' } })
on['chat:addMessage']({})
check(#sent == 3, 'an empty line is not sent')
local a, b, c = sent[1].lines[1], sent[2].lines[1], sent[3].lines[1]
check(a.kind == 'system' and a.text == 'hello', 'a text is a line of the server')
check(b.kind == 'player' and b.name == 'Ana' and b.text == 'hi 5' and b.color == '#ff00ff', 'an author, the text and the colour')
check(c.kind == 'system' and c.text == 'only text', 'one argument has no author')
check(not net['chat:addMessage'], 'the server cannot trigger it: VI:MP already shows its lines')
env.source = 65535
on['chat:addMessage']('twice')
check(#sent == 3, 'a line of the server is not shown again')

on['chat:addSuggestion']('/Pay', 'gives money', { { name = 'id' }, { name = 'amount' } })
local s = sent[4].commands[1]
check(sent[4].type == 'suggest' and s.name == 'pay' and s.args == '[id] [amount]' and s.what == 'gives money', 'a suggestion')
on['chat:addSuggestions']({ { name = '/a' }, { name = '/b', help = 'x' } })
check(#sent[5].commands == 2, 'several')
on['chat:removeSuggestion']('/pay')
check(sent[6].type == 'unsuggest' and sent[6].name == 'pay', 'and one less')
on['chat:clear']()
check(sent[7].clear == true, 'clear')

os.exit(failures == 0 and 0 or 1)
