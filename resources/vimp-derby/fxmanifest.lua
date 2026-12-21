fx_version 'cerulean'
game 'common'
lua54 'yes'

name 'vimp-derby'
description 'Derby Arcade for VI:MP: free-roam lobby, a garage and arena entry pads'
version '1.2.0'

shared_scripts {
	'config.lua',
	'zone.lua',
}
server_script 'server.lua'
client_scripts {
	'showroom_camera.lua',
	'showroom_world_test.lua',
	'preview_vehicle_client.lua',
	'client.lua',
	'zones_client.lua',
}

ui_page 'html/index.html'
files {
	'html/index.html',
	'html/style.css',
	'html/app.js',
	'html/turntable.js',
	'html/fonts/*.ttf',
	'html/fonts/OFL-BarlowCondensed.txt',
}
