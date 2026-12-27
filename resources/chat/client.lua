-- chat: hands the chat of every player to this resource's page (html/). VI:MP gives the page the lines, opens it with the
-- player's chat key and runs what they write; docs/UI.md of VI-MP/VI-MP says how to make another page.
-- An older VI:MP does not have the function and keeps drawing the chat itself: then the page stays empty.
if not SetVimpInterfacePage or not SetVimpInterfacePage('chat') then return end

-- What client scripts say with FiveM's chat events. The server's chat:addMessage reaches the page through VI:MP, so
-- it is not registered as a net event here: each line would show twice.
local function text(v) return v == nil and '' or tostring(v) end

local function hex(c)
  if type(c) ~= 'table' then return nil end
  local function part(i) return math.max(0, math.min(255, math.floor(tonumber(c[i]) or 255))) end
  return ('#%02x%02x%02x'):format(part(1), part(2), part(3))
end

AddEventHandler('chat:addMessage', function(message)
  if source and source ~= '' and source ~= 0 then return end
  local line = { kind = 'system' }
  if type(message) == 'table' then
    local words = {}
    for i, v in ipairs(message.args or {}) do words[i] = text(v) end
    if #words > 1 then
      line.kind, line.name, line.color = 'player', table.remove(words, 1), hex(message.color) or '#27d3c3'
    end
    line.text = table.concat(words, ' ')
  else
    line.text = text(message)
  end
  if line.text ~= '' then SendNUIMessage({ type = 'vimp:chat:lines', lines = { line } }) end
end)

local function suggestion(name, help, params)
  local args = {}
  for i, p in ipairs(type(params) == 'table' and params or {}) do args[i] = ('[%s]'):format(text(p.name)) end
  return { name = text(name):gsub('^/', ''):lower(), what = text(help), args = table.concat(args, ' '), server = false }
end

RegisterNetEvent('chat:addSuggestion', function(name, help, params)
  SendNUIMessage({ type = 'suggest', commands = { suggestion(name, help, params) } })
end)
RegisterNetEvent('chat:addSuggestions', function(all)
  local out = {}
  for i, s in ipairs(type(all) == 'table' and all or {}) do out[i] = suggestion(s.name, s.help, s.params) end
  if #out > 0 then SendNUIMessage({ type = 'suggest', commands = out }) end
end)
RegisterNetEvent('chat:removeSuggestion', function(name)
  SendNUIMessage({ type = 'unsuggest', name = suggestion(name).name })
end)
RegisterNetEvent('chat:clear', function()
  SendNUIMessage({ type = 'vimp:chat:lines', clear = true, lines = {} })
end)
