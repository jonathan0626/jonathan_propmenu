-- Stock Lua 5.4. Each fake native checks its arguments as the real callbacks run.
local checks = 0
local function check(value, label)
    assert(value, label)
    checks = checks + 1
end

local command, sent
function RegisterCommand(name, run, restricted)
    assert(name == 'propmenu' and not restricted)
    command = run
end
ESX = {
    GetPlayerFromId = function(id)
        assert(id > 0)
        if id == 1 then return nil end
        return { getGroup = function() return id == 3 and 'admin' or 'user' end }
    end,
}
function TriggerClientEvent(name, target) sent = { name, target } end
dofile('server.lua')
command(0)
command(1)
check(not sent, 'console and missing players cannot open a menu')
command(2)
check(sent[1] == 'esx:showNotification' and sent[2] == 2, 'only the caller receives a denial')
command(3)
check(sent[1] == 'propMenu:openMenu' and sent[2] == 3, 'only the admin receives the open event')

local vec = {}
local function point(x, y, z) return setmetatable({x=x, y=y, z=z}, vec) end
function vec.__sub(a, b) return point(a.x-b.x, a.y-b.y, a.z-b.z) end
function vec.__len(v) return math.sqrt(v.x^2 + v.y^2 + v.z^2) end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local events, nui, threads = {}, {}, {}
local now, actor, position, dead = 0, 1, point(10, 20, 1), false
local focus, displayed, messages = false, nil, 0
local requested, releases, loaded = 0, 0, true
local object, camera, rendering, deletes, destroys = nil, nil, nil, 0, 0
local failObject, failCam, networked, frame = false, false, false, 0.05
local models = { chair = -3, car = 2, guard = 3, invalid = 4, huge = 5, small = 6, empty = 7 }
function RegisterNetEvent(name, fn) events[name] = fn end
AddEventHandler = RegisterNetEvent
function RegisterNUICallback(name, fn) nui[name] = fn end
function CreateThread(fn) threads[#threads+1] = coroutine.create(fn) end
Wait = coroutine.yield
function GetGameTimer() return now & 0xffffffff end
function GetFrameTime() return frame end
function GetCurrentResourceName() return 'jonathan_propmenu' end
function PlayerPedId() return actor end
function GetEntityCoords(id) assert(id == actor) return position end
function GetEntityHeading(id) assert(id == actor) return 0 end
function DoesEntityExist(id) return id == actor or (id == 10 and object ~= nil) end
function IsEntityDead(id) assert(id == actor) return dead end
function SendNUIMessage(msg) displayed, messages = msg, messages + 1 end
function SetNuiFocus(enabled, mouse) assert(enabled == mouse) focus = enabled end
function GetHashKey(name) return models[name] or 0 end
function IsModelInCdimage(id) return id ~= 0 end
function IsModelValid(id) return id ~= models.invalid end
function IsModelAPed(id) return id == models.guard end
function IsModelAVehicle(id) return id == models.car end
function RequestModel(id) assert(type(id) == 'number') requested = requested + 1 end
function HasModelLoaded() return loaded end
function SetModelAsNoLongerNeeded() releases = releases + 1 assert(releases <= requested) end
function GetModelDimensions(id)
    if id == models.huge then return point(0, 0, 0), point(0, 0, 11) end
    if id == models.empty then return point(0, 0, 0), point(0, 0, 0) end
    if id == models.small then return point(0, 0, 0), point(0.1, 0.1, 0.1) end
    return point(0, 0, 0), point(2, 1, 2)
end
function CreateObjectNoOffset(hash, _, _, _, network, mission, door)
    assert(not object and not network and not mission and not door)
    if failObject then return 0 end
    object = { hash = hash & 0xffffffff }
    return 10
end
function NetworkGetEntityIsNetworked(id) assert(id == 10) return networked end
function GetEntityModel(id) assert(id == 10) return object.hash end
function SetEntityCollision(id, enabled) assert(id == 10 and not enabled) end
function FreezeEntityPosition(id, frozen) assert(id == 10 and frozen) end
function SetEntityHeading(id, value) assert(id == 10) object.heading = value end
function SetEntityCoordsNoOffset(id, x, y, z) assert(id == 10) object.pos = point(x, y, z) end
function DeleteObject(id)
    assert(id == 10 and object and not networked)
    object, deletes = nil, deletes + 1
end
function CreateCam(_, enabled)
    assert(not enabled and not camera)
    if failCam then return -1 end
    camera = {}
    return 20
end
function DoesCamExist(id) return id == 20 and camera ~= nil end
function SetCamActive(id, enabled) assert(id == 20 and enabled) end
function SetCamFov(id, fov) assert(id == 20 and fov == 45) end
function SetCamNearClip(id, clip) assert(id == 20 and clip > 0) end
function SetCamCoord(id, x, y, z) assert(id == 20) camera.pos = point(x, y, z) end
function PointCamAtCoord(id, x, y, z) assert(id == 20) camera.target = point(x, y, z) end
function RenderScriptCams(value)
    if not value then assert(rendering == 20) end
    rendering = value and 20 or nil
end
function GetRenderingCam() return rendering end
function DestroyCam(id)
    assert(id == 20 and camera)
    camera, destroys = nil, destroys + 1
end
dofile('config.lua')
dofile('client.lua')

local function tick(ms)
    now = now + ms
    for i = #threads, 1, -1 do
        local thread = threads[i]
        local ok, delay = coroutine.resume(thread)
        assert(ok, delay)
        if coroutine.status(thread) == 'dead' then table.remove(threads, i) end
    end
end
local function open()
    source = 65535
    events['propMenu:openMenu']()
    assert(focus and displayed.action == 'show' and math.tointeger(displayed.session))
    return displayed.session
end
local function call(name, session, data)
    local result = {}
    data = data or {}
    data.session = session
    nui[name](data, function(response)
        assert(not result.status, 'duplicate NUI response')
        result.status, result.message = response.status, response.message
        if result.status == 'error' then assert(#result.message > 0) end
    end)
    return result
end
local function preview(session, name)
    return call('previewProp', session, { propId = name or 'chair' })
end
local function start(name)
    local session = open()
    local answer = preview(session, name)
    tick(25)
    assert(answer.status == 'ok' and displayed.action == 'showPreviewPanel')
    assert(displayed.session == session and displayed.durationMs == 15000)
    assert(camera and object and rendering == 20 and releases == requested)
    return session
end
local function closed()
    tick(0)
    return not focus and not camera and not object and releases == requested
        and #threads == 0 and displayed.action == 'hidePreviewPanel'
end
source = 0
events['propMenu:openMenu']()
check(not focus and not displayed, 'local opens are ignored')
check(preview(1).status == 'error', 'preview requires an active session')
local id = open()
for _, bad in ipairs({ '', '   ', 'x/y', {}, 12, string.rep('a', 101), 'missing', 'invalid', 'guard', 'car' }) do
    check(preview(id, bad).status == 'error', 'reject invalid model before streaming')
end
check(requested == 0 and focus and not object, 'validation failures keep the form open')
check(call('rotateProp', id).status == 'error', 'no rotation before preview')
check(call('cancelPreview', id).status == 'ok' and closed(), 'cancel closes input')
id = open()
tick(60000)
check(closed(), 'unattended input expires')

loaded = false
id = open()
local first = preview(id)
tick(25)
check(not first.status and preview(id).status == 'error' and requested == 1, 'one pending request per session')
tick(4975)
check(first.status == 'error' and focus and releases == 1 and not object, 'load timeout returns to input')
local retry = preview(id)
tick(100)
call('cancelPreview', id)
loaded = true
check(retry.status == 'error' and closed(), 'late load cannot spawn after cancel')
id = open()
for _, bad in ipairs({ 'huge', 'empty', 'object failure', 'camera failure' }) do
    failObject, failCam = bad == 'object failure', bad == 'camera failure'
    local result = preview(id, (failObject or failCam) and 'chair' or bad)
    tick(100)
    check(result.status == 'error' and not object and not camera and focus and releases == requested, bad)
end
failObject, failCam = false, false
local setFov, log = SetCamFov, print
local diagnostic
function SetCamFov() error('failed camera setup') end
function print(line) diagnostic = line end
local interrupted = preview(id)
tick(25)
SetCamFov, print = setFov, log
check(interrupted.status == 'error' and diagnostic:find('failed camera setup') and focus
    and not object and not camera and releases == requested, 'partial creation errors return to input')
local pending = preview(id)
local fresh = open()
check(pending.status == 'error' and fresh ~= id and releases == requested, 'replace a pending load')
check(call('cancelPreview', id).status == 'error' and focus, 'stale cancel ignored')

id = start(' chair ')
local target, original = camera.target, camera.pos
check(displayed.propId == 'chair' and near(#(original - target), 4.5), 'frame the bounding sphere')
check(near(object.pos.x - 1, target.x) and near(object.pos.y - 0.5, target.y), 'center an offset pivot')
check(call('rotateProp', id).status == 'ok' and object.heading == 0, 'rotate by 180 degrees')
check(near(object.pos.x + 1, target.x) and near(object.pos.y + 0.5, target.y), 'rotation preserves center')
check(preview(id).status == 'error', 'duplicate preview rejected')
local sequence = 0
local function keys(list)
    sequence = sequence + 1
    return call('cameraKeys', id, { keys = list, cameraEpoch = displayed.cameraEpoch, sequence = sequence }).status
end
check(keys({ 'w', 'e', 'd' }) == 'ok', 'accept held camera keys')
for _ = 1, 30 do tick(50) end
check(near(#(camera.pos - target), 1.8) and camera.pos.z > original.z, 'zoom and elevation bounded')
check(camera.pos.x > original.x and #(camera.target - target) == 0, 'orbit stays on target')
check(keys({}) == 'ok', 'release keys')
local back = camera.pos
local staleKeys = call('cameraKeys', id, { keys = {'d'}, cameraEpoch = displayed.cameraEpoch, sequence = sequence - 1 })
check(staleKeys.status == 'error', 'late keydown cannot supersede a release')
tick(50)
check(back == camera.pos, 'idle camera stays still')
check(keys({ 'q', 's', 'a' }) == 'ok', 'opposite directions')
for _ = 1, 30 do tick(50) end
check(near(#(camera.pos - target), 6.75) and near(camera.pos.z, target.z), 'bounded zoom out and descent')
check(keys({ 'a', 'a' }) == 'error' and keys({ 'x' }) == 'error' and keys({ bad = 'w' }) == 'error', 'invalid keys')
check(call('cancelPreview', id).status == 'ok' and closed(), 'cancel releases the camera, prop and focus')
check(call('cancelPreview', id).status == 'error', 'duplicate cancel is harmless')

now = 0xffffffff - 5000
id = start('small')
check(near(#(camera.pos - camera.target), 0.4), 'small props use a minimum distance')
tick(14999)
check(focus and object and camera, 'timer survives a clock wrap')
tick(1)
check(closed(), 'preview expires at the configured duration')
id = start()
tick(14000)
local nextId = start()
tick(1200)
check(focus and displayed.session == nextId and id ~= nextId, 'old deadline cannot close the new preview')
check(call('rotateProp', id).status == 'error' and object.heading == 180, 'old callbacks ignored')
actor = 2
check(closed(), 'character replacement ends the preview')
start()
position = point(14, 20, 1)
check(closed(), 'excessive movement ends the preview')
start()
dead = true
check(closed(), 'player death ends the preview')
dead = false
start()
object = nil
check(closed(), 'lost prop ends the preview')
start()
rendering = 99
check(closed() and rendering == 99, 'do not disable a different scripted camera')
rendering = nil
start()
local oldDeletes = deletes
networked = true
tick(0)
check(not focus and not camera and deletes == oldDeletes, 'do not delete a networked replacement')
object, networked = nil, false
id = start()
events.onResourceStop('other')
check(focus and camera, 'ignore unrelated resource stops')
local oldDestroys, oldMessages = destroys, messages
events.onClientResourceStop('jonathan_propmenu')
events.onResourceStop('jonathan_propmenu')
check(closed() and destroys == oldDestroys + 1 and messages == oldMessages + 1, 'cleanup exactly once')
id = open()
pending = preview(id)
events.onResourceStop('jonathan_propmenu')
check(closed() and pending.status == 'error', 'stop resolves pending callbacks and releases streaming')

-- A reloaded web view has no session or key state, but the client may still own the camera.
local beforeReady = messages
check(call('ready').status == 'ok' and messages == beforeReady and not focus, 'idle ready cannot open a menu')
id = open()
displayed = nil
tick(59000)
call('ready')
check(displayed.action == 'show' and displayed.session == id, 'restore an input missed during startup')
tick(1000)
check(closed(), 'restoring input does not extend its lifetime')

id = open()
loaded = false
local loading = preview(id)
tick(25)
call('ready')
check(loading.status == 'error' and requested == releases and displayed.propId == 'chair',
    'release a load owned by the old document and prefill the retry')
loaded = true
local resumed = preview(id)
tick(25)
check(resumed.status == 'ok', 'retry after reload')
keys({ 'd' })
tick(6000)
local still, liveObject, oldEpoch = camera.pos, object, displayed.cameraEpoch
call('ready')
check(displayed.action == 'showPreviewPanel' and displayed.session == id and displayed.remainingMs == 9000
    and displayed.durationMs == 15000, 'replay the original preview timeline')
check(call('cameraKeys', id, { keys = {'d'}, cameraEpoch = oldEpoch, sequence = 1000 }).status == 'error',
    'ignore queued movement from a previous document')
check(call('cameraKeys', id, { keys = {}, cameraEpoch = displayed.cameraEpoch, sequence = 1 }).status == 'ok',
    'reloaded controls can restart sequencing while the original prop is active')
tick(50)
check(camera.pos == still and object == liveObject and focus, 'clear lost key presses without recreating the scene')
tick(8950)
check(closed(), 'the original preview deadline still wins')
start()
now = now + Config.PreviewDurationMs
call('ready')
check(closed(), 'ready before the next watcher tick cannot restore an expired preview')
print(('%d checks passed'):format(checks))
