-- Only the server resolves ESX permissions. Preview entities stay on the admin's client.
RegisterCommand('propmenu', function(src)
    if src <= 0 then return end
    local player = ESX.GetPlayerFromId(src)
    if not player then return end
    if player.getGroup() ~= 'admin' then
        TriggerClientEvent('esx:showNotification', src, '您沒有權限使用此指令。')
        return
    end
    TriggerClientEvent('propMenu:openMenu', src)
end, false)
