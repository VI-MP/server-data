fx_version 'cerulean'
game 'common'
lua54 'yes'
description 'Sync test: a row of bots (vimp-bot --synctest) each walk, run, jump, aim, shoot, fight or drive on their own lane in front of you, to see how other players look in your game (/synctest)'

shared_script 'config.lua'
server_script 'server.lua'
client_scripts { 'client.lua', 'panel.lua' }

-- /bots, or the Home key: the camera and the buttons.
ui_page 'html/index.html'
files { 'html/index.html', 'html/panel.css', 'html/lanes.js', 'html/panel.js' }
