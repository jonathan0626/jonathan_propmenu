local active, serial = nil, 0
local keys = { w = true, a = true, s = true, d = true, q = true, e = true }

local function elapsed(start)
    return (GetGameTimer() - start) & 0xffffffff
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function reply(cb, message)
    if message then cb({ status = 'error', message = message })
    else cb({ status = 'ok' }) end
end

-- Each request owns at most one model, local object and scripted camera.
local function ownsProp(s)
    return s.object and s.object ~= 0 and DoesEntityExist(s.object)
        and not NetworkGetEntityIsNetworked(s.object)
        and (GetEntityModel(s.object) & 0xffffffff) == (s.hash & 0xffffffff)
end

local function releaseModel(s)
    if s.requested then
        SetModelAsNoLongerNeeded(s.hash)
        s.requested = nil
    end
end

local function clearScene(s)
    if s.rendering and GetRenderingCam() == s.cam then
        RenderScriptCams(false, false, 0, true, true)
    end
    if s.cam and DoesCamExist(s.cam) then DestroyCam(s.cam, false) end
    if ownsProp(s) then DeleteObject(s.object) end
    releaseModel(s)
    s.cam, s.rendering, s.object, s.keys = nil, nil, nil, nil
end

local function close(s)
    if not s or active ~= s then return end
    active = nil
    clearScene(s)
    SendNUIMessage({ action = 'hidePreviewPanel', session = s.id })
    SetNuiFocus(false, false)
    if s.pending then reply(s.pending, '已取消預覽。') end
end

-- Rotate around the bounding box center, even for off-center model pivots.
local function orient(s)
    local c, t = math.cos(math.rad(s.heading)), math.sin(math.rad(s.heading))
    SetEntityHeading(s.object, s.heading)
    SetEntityCoordsNoOffset(s.object,
        s.x - c * s.mx + t * s.my, s.y - t * s.mx - c * s.my, s.z - s.mz,
        false, false, false)
end

local function positionCamera(s)
    local horizontal = s.distance * math.cos(s.pitch)
    SetCamCoord(s.cam, s.x + horizontal * math.sin(s.yaw),
        s.y - horizontal * math.cos(s.yaw), s.z + s.distance * math.sin(s.pitch))
    PointCamAtCoord(s.cam, s.x, s.y, s.z)
end

local function moveCamera(s)
    local held = s.keys
    if not next(held) then return end
    local dt = clamp(GetFrameTime(), 0.0, 0.1)
    local zoom = (held.s or 0) - (held.w or 0)
    local turn = (held.d or 0) - (held.a or 0)
    local tilt = (held.e or 0) - (held.q or 0)
    s.distance = clamp(s.distance + zoom * s.far * dt * 0.5, s.near, s.far)
    s.yaw = s.yaw + turn * math.rad(90) * dt
    s.pitch = clamp(s.pitch + tilt * math.rad(55) * dt, 0, math.rad(70))
    positionCamera(s)
end

local function buildScene(s)
    local low, high = GetModelDimensions(s.hash)
    local dx, dy, dz = high.x - low.x, high.y - low.y, high.z - low.z
    local radius = math.sqrt(dx * dx + dy * dy + dz * dz) / 2
    s.mx, s.my, s.mz = (high.x + low.x) / 2, (high.y + low.y) / 2, (high.z + low.z) / 2
    if not (dx >= 0 and dy >= 0 and dz >= 0 and radius > 0 and radius <= 5
        and math.abs(s.mx) <= 10 and math.abs(s.my) <= 10 and math.abs(s.mz) <= 10) then
        return '物件尺寸異常或對角線超過 10 公尺，請換個模型。'
    end

    -- Fit a bounding sphere inside the 45 degree field of view with a margin.
    -- Keep the player behind the orbit without changing their visibility.
    s.distance = math.max(0.4, radius * 3)
    s.near, s.far = math.max(0.2, radius * 1.2), math.min(20, s.distance * 1.5)
    local heading = GetEntityHeading(s.actor)
    s.heading, s.yaw, s.pitch = (heading + 180) % 360, math.rad(heading), math.rad(18)
    s.x = s.origin.x - math.sin(s.yaw) * (s.far + 1.25)
    s.y = s.origin.y + math.cos(s.yaw) * (s.far + 1.25)
    s.z = s.origin.z + math.max(0.4, dz / 2 - 0.7)

    s.object = CreateObjectNoOffset(s.hash, s.x, s.y, s.z, false, false, false)
    if not ownsProp(s) then return '無法建立預覽物件。' end
    SetEntityCollision(s.object, false, false)
    FreezeEntityPosition(s.object, true)
    orient(s)
    s.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', false)
    if not s.cam or not DoesCamExist(s.cam) then return '無法建立預覽鏡頭。' end
    SetCamFov(s.cam, 45.0)
    SetCamNearClip(s.cam, 0.05)
    positionCamera(s)
    SetCamActive(s.cam, true)
    RenderScriptCams(true, false, 0, true, true)
    s.rendering = true
end

local function showPanel(s, remaining)
    -- A reloaded document owns a new input stream even though the prop survives.
    s.cameraEpoch, s.cameraSeq = (s.cameraEpoch or 0) + 1, 0
    SendNUIMessage({
        action = 'showPreviewPanel', session = s.id, propId = s.name,
        cameraEpoch = s.cameraEpoch,
        durationMs = Config.PreviewDurationMs, remainingMs = remaining
    })
end

local function loadPreview(s)
    local errorMessage
    if elapsed(s.started) >= Config.LoadTimeoutMs then
        errorMessage = '模型載入逾時，請稍後再試。'
    elseif not HasModelLoaded(s.hash) then
        return
    else
        -- A broken add-on can fail partway through creation. Keep the watcher
        -- alive so partially created entities, focus and callbacks are handled.
        local ok, result = pcall(buildScene, s)
        if ok then
            errorMessage = result
        else
            print(('[jonathan_propmenu] %s: %s'):format(s.name, tostring(result)))
            errorMessage = '建立預覽時發生錯誤，請換個模型。'
        end
    end
    local cb = s.pending
    s.pending, s.started = nil, GetGameTimer()
    if errorMessage then
        clearScene(s)
        s.phase = 'input'
    else
        releaseModel(s)
        s.phase, s.keys = 'preview', {}
        showPanel(s, Config.PreviewDurationMs)
    end
    reply(cb, errorMessage)
end

local function actorReady(s)
    return PlayerPedId() == s.actor and DoesEntityExist(s.actor) and not IsEntityDead(s.actor)
        and #(GetEntityCoords(s.actor) - s.origin) <= 3.0
end

local function previewReady(s)
    return elapsed(s.started) < Config.PreviewDurationMs and ownsProp(s)
        and DoesCamExist(s.cam) and GetRenderingCam() == s.cam
end

-- A new document has no session ID yet. Only replay an existing, live session.
RegisterNUICallback('ready', function(_, cb)
    local s = active
    if not s then return reply(cb) end
    if not actorReady(s) or (s.phase == 'input' and elapsed(s.started) >= Config.MenuTimeoutMs)
        or (s.phase == 'preview' and not previewReady(s)) then
        close(s)
        return reply(cb)
    end
    if s.phase == 'loading' then
        -- The old form owned the pending callback. Return its model name for retry.
        local pending = s.pending
        releaseModel(s)
        s.pending, s.phase, s.started = nil, 'input', GetGameTimer()
        reply(pending, '介面已重新載入，請再次預覽。')
    end
    SendNUIMessage({ action = 'show', session = s.id, propId = s.name })
    if s.phase == 'preview' then
        s.keys = {}
        showPanel(s, Config.PreviewDurationMs - elapsed(s.started))
    end
    reply(cb)
end)

-- There is no background worker when the menu is closed. A superseded
-- session cannot wake up and close a newer preview.
local function watch(s)
    while active == s do
        if not actorReady(s) then return close(s) end
        if s.phase == 'input' then
            if elapsed(s.started) >= Config.MenuTimeoutMs then return close(s) end
        elseif s.phase == 'loading' then
            loadPreview(s)
        else
            if not previewReady(s) then return close(s) end
            moveCamera(s)
        end
        Wait(s.phase == 'input' and 100 or s.phase == 'loading' and 25 or 0)
    end
end

RegisterNetEvent('propMenu:openMenu', function()
    if source ~= 65535 then return end
    close(active)
    local actor = PlayerPedId()
    if not DoesEntityExist(actor) or IsEntityDead(actor) then return end
    serial = serial + 1
    local s = { id = serial, actor = actor, origin = GetEntityCoords(actor),
        phase = 'input', started = GetGameTimer() }
    active = s
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'show', session = s.id })
    CreateThread(function() watch(s) end)
end)

local function on(name, phase, fn)
    RegisterNUICallback(name, function(data, cb)
        local s = active
        if not s or type(data) ~= 'table' or data.session ~= s.id then
            return reply(cb, '選單已關閉，請重新開啟。')
        end
        if phase and s.phase ~= phase then return reply(cb, '目前無法執行此操作。') end
        if phase == 'preview' and (not ownsProp(s) or elapsed(s.started) >= Config.PreviewDurationMs) then
            close(s)
            return reply(cb, '預覽已結束。')
        end
        fn(s, data, cb)
    end)
end

on('previewProp', 'input', function(s, data, cb)
    local name = type(data.propId) == 'string' and data.propId:match('^%s*(.-)%s*$')
    if not name or #name > 100 or not name:match('^[%w_%.%-]+$') then
        return reply(cb, '請輸入有效的物件模型名稱。')
    end
    local hash = GetHashKey(name)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) or IsModelAPed(hash) or IsModelAVehicle(hash) then
        return reply(cb, '找不到此物件，或模型為角色或載具。')
    end
    s.name, s.hash, s.pending = name, hash, cb
    s.phase, s.started, s.requested = 'loading', GetGameTimer(), true
    RequestModel(hash)
end)

on('rotateProp', 'preview', function(s, _, cb)
    s.heading = (s.heading + 180) % 360
    orient(s)
    reply(cb)
end)

on('cameraKeys', 'preview', function(s, data, cb)
    -- POST callbacks may be delivered out of order. A late keydown must never
    -- reverse a newer keyup or blur, including after a document reload.
    if data.cameraEpoch ~= s.cameraEpoch or type(data.sequence) ~= 'number'
        or not math.tointeger(data.sequence) or data.sequence <= s.cameraSeq then
        return reply(cb, '鏡頭操作已過期。')
    end
    s.cameraSeq = data.sequence
    local held = {}
    s.keys = held
    if type(data.keys) ~= 'table' then return reply(cb, '無效的鏡頭按鍵。') end
    for i, key in pairs(data.keys) do
        if type(i) ~= 'number' or not math.tointeger(i) or i < 1 or i > 6 or not keys[key] or held[key] then
            s.keys = {}
            return reply(cb, '無效的鏡頭按鍵。')
        end
        held[key] = 1
    end
    reply(cb)
end)

on('cancelPreview', nil, function(s, _, cb)
    close(s)
    reply(cb)
end)

local function stop(name)
    if name == GetCurrentResourceName() then close(active) end
end
AddEventHandler('onClientResourceStop', stop)
AddEventHandler('onResourceStop', stop)
