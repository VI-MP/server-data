fx_version 'cerulean'
game 'common'
version '1.1.0'
lua54 'yes'
description 'The player list for every player'

-- While this resource runs, every player has the player list, on their players_key (F3). Stop it and nobody has it.
-- Its page is html/: change it as you like.
client_script 'client.lua'

ui_page 'html/index.html'
ui_page_fps '30'  -- the most pictures a second it needs; an older VI:MP ignores it
files {
  'html/index.html',
  'html/style.css',
  'html/app.js',
  'html/fonts/*.ttf',
}
