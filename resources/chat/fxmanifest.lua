fx_version 'cerulean'
game 'common'
version '1.1.0'
lua54 'yes'
description 'The text chat for every player, with who joins, leaves and dies'

-- While this resource runs, every player has a chat and the server relays chat lines. Stop it and nobody has chat.
-- Its page is html/: change it as you like. A chat of your own: name it chat, or say provide 'chat'.
server_script 'server.lua'
client_script 'client.lua'

ui_page 'html/index.html'
ui_page_fps '30'  -- the most pictures a second it needs; an older VI:MP ignores it
files {
  'html/index.html',
  'html/style.css',
  'html/app.js',
  'html/fonts/*.ttf',
}
