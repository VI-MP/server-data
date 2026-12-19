fx_version 'cerulean'
game 'common'
lua54 'yes'

name 'vimp-derby'
description 'Destruction Derby: un lobby, una partida a la vez, autos en una plataforma y si te caes quedas fuera'
version '1.1.0'

shared_scripts {
	'config.lua',
	'zone.lua',
}
server_script 'server.lua'
client_script 'client.lua'

ui_page 'html/index.html'
files {
	'html/index.html',
	'html/style.css',
	'html/app.js',
	'html/fonts/*.ttf',
	'html/fonts/OFL-BarlowCondensed.txt',
}
