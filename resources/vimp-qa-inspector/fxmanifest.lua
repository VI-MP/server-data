fx_version 'cerulean'
game 'common'
lua54 'yes'
name 'vimp-qa-inspector'
description 'Private QA case browser and orbital camera (candidate)'
version '0.9.0'
shared_script 'catalog.lua'
server_scripts {'host_bridge_server.lua','server.lua'}
client_scripts {'orbit.lua','suite.lua','appearance.lua','locomotion.lua','locomotion_next.lua','vehicle_adapters.lua','state_next.lua','runtime_state.lua','media_qa.lua','snapshot_qa.lua','client.lua'}
ui_page 'html/index.html'
files {'html/index.html','html/style.css','html/app.js','html/catalog.json','html/guided.js','html/guided-cases.json','html/coverage.json','html/media_qa.js','html/snapshot_review.js','html/snapshot_qa.js','html/media_dui.html'}
