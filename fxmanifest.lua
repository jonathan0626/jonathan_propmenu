fx_version 'cerulean'
game 'gta5'

author 'Jonathan'
description 'Local prop previews for ESX administrators'
version '1.1.0'

dependency 'es_extended'
shared_script '@es_extended/imports.lua'
server_script 'server.lua'
client_scripts { 'config.lua', 'client.lua' }

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/script.js',
    'html/style.css'
}
