-- AFH addon graffiti_helper
-- AFH_ADDON_VERSION: 1.0.0
-- Adapted from GraffitiHelper 1.0.0 by ModioZodio.
return {['lib.afh_graffiti_helper'] = function()
local M = {}
local encoding = require 'encoding'
encoding.default = 'CP1251'
local u8 = encoding.UTF8
local Core = {}
Core.gangs = {
    {id = 'grove', name = 'Grove Street', aliases = {'grove', 'groove'}},
    {id = 'ballas', name = 'Ballas', aliases = {'ballas'}},
    {id = 'vagos', name = 'Los Santos Vagos', aliases = {'vagos'}},
    {id = 'aztecas', name = 'Varrios Los Aztecas', aliases = {'aztecas'}},
    {id = 'rifa', name = 'The Rifa', aliases = {'rifa'}},
    {id = 'wolves', name = 'Night Wolves', aliases = {'wolves', 'night wolf'}}
}

Core.phoenixCoordinates = {
    [1]={1850.007812,-1876.897949,14.359398}, [2]={2203.816895,-1966.913086,13.935144},
    [4]={2353.472168,-1508.226929,24.750000}, [5]={2536.280762,-1352.765625,31.085899},
    [6]={2542.881104,-1363.242188,31.765600}, [7]={2767.853271,-1621.187500,11.234398},
    [8]={2839.412354,-1478.387329,12.096929}, [9]={2797.917236,-1097.630859,31.062500},
    [10]={2271.305664,-1099.122070,38.476021}, [11]={2281.543213,-1118.968994,27.021938},
    [12]={2234.015137,-1367.617188,24.531300}, [13]={2346.515625,-1350.853271,24.281300},
    [14]={2322.491699,-1254.459839,22.903177}, [15]={2182.230713,-1467.846191,25.578148},
    [16]={2404.397705,-1499.503784,24.510912}, [17]={2394.101562,-1468.429199,24.781300},
    [18]={2399.438965,-1551.985962,28.790815}, [20]={2522.398926,-1478.742188,24.164101},
    [3]={2422.848303,-1682.297032,13.990000}, [19]={2462.265625,-1541.466064,25.421900},
    [21]={2747.679932,-1187.725830,69.887329}, [22]={2766.147949,-1197.140625,69.070297},
    [23]={2755.914795,-1388.123901,39.460899}, [24]={2767.765137,-1820.013916,12.260919},
    [25]={2794.531250,-1906.750488,14.671898}, [26]={2874.572021,-1909.382812,8.390600},
    [27]={2763.062012,-2012.088379,14.132800}, [28]={2704.298584,-2144.304688,11.820300},
    [29]={2704.257324,-1966.687500,13.757800}, [30]={2640.897949,-2022.409546,13.881960},
    [31]={2553.500488,-1939.648926,4.496775}, [32]={2475.093018,-1747.038940,14.016424},
    [33]={2519.968262,-1715.520142,14.159224}, [34]={2273.015625,-1687.491699,14.968798},
    [35]={2162.751465,-1786.153442,14.247994}, [37]={2034.435181,-1801.742798,14.646441},
    [36]={2110.072510,-1790.985596,14.036344}, [40]={1950.678833,-2034.445435,14.106645},
    [42]={1889.180176,-1982.507812,15.757800}, [45]={2074.117649,-1579.148678,14.030000},
    [38]={1808.395752,-2092.265381,14.218798}, [39]={1927.258301,-2121.448486,13.992959},
    [41]={1928.971436,-1979.076416,14.068993}, [43]={1918.552002,-1786.443970,14.353090},
    [44]={1959.315186,-1577.723755,13.811652}, [46]={2102.133301,-1648.757812,13.585900},
    [47]={2066.501709,-1652.476562,14.281298}, [48]={2046.354248,-1635.843750,13.585900},
    [49]={2241.301270,-1722.385376,14.066567}, [51]={1732.681885,-963.103638,41.437500},
    [50]={1966.945313,-1174.798584,20.039101}, [54]={1969.531980,-1289.695260,24.560000},
    [52]={1746.750000,-1359.711426,16.210899}, [53]={1974.085938,-1351.216064,24.562500},
    [55]={2119.203125,-1196.534180,24.632799}, [56]={2224.746826,-1193.142944,25.835899},
    [57]={2335.082764,-1318.743408,24.821077}, [58]={1904.688477,-1450.939819,14.300081},
    [59]={2621.528076,-1092.283081,69.796898}, [60]={2820.354980,-1190.897583,25.671900},
    [61]={2687.540039,-1101.277832,69.946617}, [62]={2486.641846,-1321.617310,39.070305},
    [63]={2401.008789,-2059.272705,14.136402}, [64]={2652.968018,-1542.518555,23.149090},
    [65]={2527.334229,-1663.462402,15.529331}, [66]={2437.684570,-1219.173462,25.938787},
    [67]={2381.064941,-1186.792236,28.058123}, [68]={2576.782959,-1143.327515,48.224190},
    [69]={1941.447266,-1034.747681,24.662603}, [70]={2580.930420,-1444.142578,24.628147},
    [71]={2195.635010,-1834.974609,13.526550}, [72]={2308.822510,-1634.731201,15.117351},
    [73]={2188.253418,-1884.463379,13.849873}, [74]={2625.418457,-1629.020020,19.948023},
    [75]={2197.609375,-1494.813599,24.482191}, [76]={2323.737305,-1956.464722,14.043968},
    [77]={2497.500000,-1977.938354,13.810752}, [78]={2428.518066,-1884.467407,14.227437},
    [79]={2420.957520,-1391.033081,25.082001}, [80]={1991.613159,-1988.788940,13.753247}
}


Core.coordinateTolerance = 0.75
Core.graffitiTextures = {
    ['hud:radar_gangg'] = true, ['hud:radar_gangb'] = true,
    ['hud:radar_gangy'] = true, ['hud:radar_gangn'] = true,
    ['hud:radar_tattoo'] = true
}
Core.expectedPhoenixMarkers = 80



Core.phoenixTextdrawFirst = 2097
Core.phoenixTextdrawLast = 2176
Core.textdrawMappingVersion = 3

function Core.coordinate(id)
    local point = Core.phoenixCoordinates[tonumber(id)]
    if not point then return nil end
    return {x = point[1], y = point[2], z = point[3], interior = 0,
        provisional = point[4] == true, source = point[4] and 'embedded-provisional' or 'embedded'}
end

function Core.nearestCoordinate(position, radius)
    local found, best = nil, radius or Core.coordinateTolerance
    for id, point in pairs(Core.phoenixCoordinates) do
        local dx, dy = position.x - point[1], position.y - point[2]
        local distance = math.sqrt(dx * dx + dy * dy)
        if distance <= best then found, best = id, distance end
    end
    return found, best
end

function Core.clean(value)
    return (tostring(value or ''):gsub('{%x%x%x%x%x%x%x%x}', '')
        :gsub('{%x%x%x%x%x%x}', ''):gsub('~n~', '\n'):gsub('~[%a]~', '')
        :gsub('<[bB][rR]%s*/?>', '\n'):gsub('</[pP]>', '\n'):gsub('<[^>]*>', '')
        :gsub('&nbsp;', ' '):gsub('\194\160', ' '):gsub('\r', '')
        :gsub('^[%s%-]+', ''):gsub('%s+$', ''))
end

function Core.lower(s)
    local upper, lower = u8'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ', u8'абвгдеёжзийклмнопрстуфхцчшщъыьэюя'
    s = s:gsub('[A-Z]', string.lower)
    for i = 1, #upper, 2 do s = s:gsub(upper:sub(i, i + 1), lower:sub(i, i + 1)) end
    return s
end

function Core.gang(name)
    local s = Core.lower(Core.clean(name))
    for _, gang in ipairs(Core.gangs) do
        if s == gang.id then return gang.id end
        for _, alias in ipairs(gang.aliases) do
            if s:find(alias, 1, true) then return gang.id end
        end
    end
end

function Core.status(status)
    local s = Core.lower(Core.clean(status)):gsub('[%.!]+$', '')
    local availability = 'unknown'
    if s:find(u8'недоступ', 1, true) or s:find(u8'не доступ', 1, true)
        or s:find(u8'будет через', 1, true) or s:find(u8'можно через', 1, true)
        or s:find(u8'нельзя', 1, true) then
        availability = 'blocked'
    elseif s == u8'доступно' or s == u8'доступно для перекраски' or s == u8'доступно для закраски'
        or s == u8'можно перекрасить' then
        availability = 'available'
    elseif s:find(u8'повторно закрасить можно', 1, true) then
        availability = 'available'
    end
    local seconds = 0
    for _, unit in ipairs({{u8'дн', 86400}, {u8'час', 3600}, {u8'мин', 60}, {u8'сек', 1}}) do
        local value = s:match('(%d+)%s*' .. unit[1])
        if value then seconds = seconds + tonumber(value) * unit[2] end
    end
    return availability, seconds > 0 and seconds or nil
end

function Core.parse(text, now)
    local clean = Core.clean(text)
    local id = clean:match(u8'Граффити%s*№%s*(%d+)') or clean:match(u8'Граффити%s*#%s*(%d+)')
    local owner = clean:match(u8'Принадлежит:%s*([^\n]+)')
    local status = clean:match(u8'Статус доступности:%s*([^\n]+)')
    if not id or not owner or not status then return nil end
    owner, status = Core.clean(owner), Core.clean(status)
    local availability, seconds = Core.status(status)
    return {id = tonumber(id), owner = owner, ownerGang = Core.gang(owner),
        availability = availability, statusText = status, observedAt = now,
        estimatedAvailableAt = seconds and now + seconds or nil}
end

function Core.parseWorldGraffiti(text, now)
    local clean = Core.clean(text)
    local owner = clean:match(u8'Банда:%s*([^\n]+)') or clean:match('[Gg]ang:%s*([^\n]+)')
    local status = Core.lower(clean):match(u8'(повторно%s+закрасить%s+можно[^\n]*)')
        or clean:match('([Rr]epaint[^\n]*)') or clean:match('([Cc]an%s+repaint[^\n]*)')
    if not owner or not status then return nil end
    owner, status = Core.clean(owner), Core.clean(status)
    local availability, seconds = Core.status(status)
    return {owner = owner, ownerGang = Core.gang(owner), statusText = status,
        availability = availability, observedAt = now,
        estimatedAvailableAt = seconds and now + seconds or nil, sourceText = clean}
end

function Core.eligibility(record, organization, session, now)
    if record.session ~= session or now - record.observedAt > 300 then return 'stale' end
    if organization and record.ownerGang == organization then return 'own' end
    if record.availability == 'blocked' then return 'blocked' end
    if not organization or not record.ownerGang then return 'unknown' end
    return record.availability
end

function Core.signature(td)
    if not td or (td.selectable ~= 1 and td.selectable ~= true) then return nil end
    if td.style ~= 4 and td.style ~= 5 then return nil end
    local width, height = math.abs(td.lineWidth or 0), math.abs(td.lineHeight or 0)
    if width <= 0 or height <= 0 then return nil end
    return {style = td.style, width = width, height = height}
end

function Core.matches(td, signature, bounds)
    local s = Core.signature(td)
    local p = td and td.position
    return s and signature and p and s.style == signature.style
        and math.abs(s.width - signature.width) < 0.1
        and math.abs(s.height - signature.height) < 0.1
        and p.x >= bounds[1] and p.y >= bounds[2] and p.x <= bounds[3] and p.y <= bounds[4]
end

function Core.isGraffitiMarker(td, bounds)
    local s, p = Core.signature(td), td and td.position
    local texture = s and Core.lower(Core.clean(td.text)) or ''
    return s and p and Core.graffitiTextures[texture]
        and s.style == 4 and math.abs(s.width - 9) < 0.1 and math.abs(s.height - 11) < 0.1
        and p.x >= bounds[1] and p.y >= bounds[2] and p.x <= bounds[3] and p.y <= bounds[4]
end


function Core.scanner(queue, now)
    return {queue = queue, index = 0, phase = 'next', due = now, deadline = 0, done = 0,
        duplicates = 0, seen = {}, deferred = {}, pass = 1}
end


function Core.restartMissing(scan, queue, now)
    scan.queue, scan.index, scan.phase = queue, 0, 'next'
    scan.due, scan.deadline, scan.current = now, 0, nil
    scan.pass = (scan.pass or 1) + 1
    return scan
end

function Core.deferTimedOut(scan, now)
    scan.deferred[scan.current.id] = scan.current
    scan.phase, scan.due, scan.deadline, scan.current = 'next', now, 0, nil
end

function Core.tick(scan, now, valid)
    if not scan then return end
    if scan.phase == 'waiting' then
        if now >= scan.deadline then return 'timeout' end
        return
    end
    if scan.phase ~= 'next' or now < scan.due then return end
    if scan.index == #scan.queue then return 'complete' end
    local item = scan.queue[scan.index + 1]
    if not valid(item) then return 'changed' end
    scan.index = scan.index + 1

    scan.current, scan.phase, scan.due, scan.deadline = item, 'waiting', now, now + 1200
    return 'click', item.id
end

function Core.response(scan, record, now)
    if not scan or scan.phase ~= 'waiting' then return false end
    if scan.seen[record.id] then

        scan.duplicates, scan.due = scan.duplicates + 1, now + 50
        return 'duplicate'
    end
    local reboundFrom
    if scan.current.expectedGraffitiId and record.id ~= scan.current.expectedGraffitiId then

        reboundFrom = scan.current.expectedGraffitiId
        scan.current.expectedGraffitiId = record.id
        scan.current.reboundFrom = reboundFrom
    end
    scan.seen[record.id] = true
    scan.deferred[scan.current.id] = nil

    scan.done, scan.phase, scan.due = scan.done + 1, 'next', now
    return reboundFrom and 'rebound' or 'accepted'
end

local events = {}
local imgui = require 'mimgui'
local host, gang, chain
local root = getWorkingDirectory() .. '\\config\\GraffitiHelper'
local db, dbPath, profileKey, session = nil, nil, nil, nil
local textdraws, generation, scan = {}, 0, nil
local dirty = false
local radarBlips = {}
local routeBlip, routeCheckpoint, routeTarget = nil, nil, nil
local lastSave, nextRadarRefresh, nextPlayerPositionRefresh = 0, 0, 0
local playerPosition = {x = 0, y = 0}
local sessionNonce = tostring(os.time()) .. '-' .. tostring(math.random(100000, 999999))
local bounds = {90, 10, 639, 440}

local save, stop, ingest, command, refreshRadar, clearRadar, clearRoute, setRoute, nearestAvailable, updateRoute
local function scanSummary(scan)
    local unique, missing = {}, {}
    for id in pairs(scan.seen) do unique[#unique + 1] = id end
    table.sort(unique)
    for id = 1, Core.expectedPhoenixMarkers do
        if not scan.seen[id] then missing[#missing + 1] = id end
    end
    return unique, missing
end

local function scanAvailableCount(scan)
    local available = 0
    for id in pairs(scan.seen) do
        local record = db and db.graffiti[tostring(id)]
        if record and Core.eligibility(record, gang, session, os.time()) == 'available' then
            available = available + 1
        end
    end
    return available
end

local function cooldownText(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if hours > 0 then return (u8'%d ч %d мин'):format(hours, minutes) end
    if minutes > 0 then return (u8'%d мин'):format(minutes) end
    return u8'меньше минуты'
end

local knownGraffitiForTextdraw
local function missingMarkerQueue()
    local mapped, queue = {}, {}
    for _, record in pairs(db.graffiti) do
        if record.session == session and record.textdraw and record.textdraw.id then
            mapped[record.textdraw.id] = true
        end
    end
    for id, td in pairs(textdraws) do
        if not mapped[id] and Core.isGraffitiMarker(td, bounds) then
            queue[#queue + 1] = {id = id, td = td, generation = td.generation,
                expectedGraffitiId = knownGraffitiForTextdraw(id)}
        end
    end
    table.sort(queue, function(a, b) return a.id < b.id end)
    return queue
end

knownGraffitiForTextdraw = function(textdrawId)
    if not db then return nil end
    for id, record in pairs(db.graffiti) do
        if record.textdraw and record.textdraw.id == textdrawId then return tonumber(id) end
    end
    return nil
end

local function mapMarkerQueue()
    local queue, present, lowest, highest = {}, {}, nil, nil
    for id, td in pairs(textdraws) do
        if Core.isGraffitiMarker(td, bounds) then
            present[id] = true
            lowest = not lowest and id or math.min(lowest, id)
            highest = not highest and id or math.max(highest, id)
            queue[#queue + 1] = {id = id, td = td, generation = td.generation,
                expectedGraffitiId = knownGraffitiForTextdraw(id)}
        end
    end

    if #queue >= 60 and highest - lowest < Core.expectedPhoenixMarkers then
        local first = lowest
        for id = first, first + Core.expectedPhoenixMarkers - 1 do
            if not present[id] then
                queue[#queue + 1] = {id = id, inferred = true,
                    expectedGraffitiId = knownGraffitiForTextdraw(id)}
            end
        end
    end
    table.sort(queue, function(a, b) return a.id < b.id end)
    return queue
end

local function finalRetryQueue(scan)
    local queue, queued = missingMarkerQueue(), {}
    for _, item in ipairs(queue) do queued[item.id] = true end
    for id, item in pairs(scan.deferred) do
        if not queued[id] then queue[#queue + 1], queued[id] = item, true end
    end
    table.sort(queue, function(a, b) return a.id < b.id end)
    return queue
end

local function deferredIdText(scan)
    local ids = {}
    for id in pairs(scan.deferred) do ids[#ids + 1] = id end
    table.sort(ids)
    if #ids > 12 then
        local shown = {}
        for i = 1, 12 do shown[i] = ids[i] end
        return table.concat(shown, ', ') .. u8' … (' .. tostring(#ids) .. u8' всего)'
    end
    return table.concat(ids, ', ')
end

local function ms() return getGameTimer() end
local function message(text)
    sampAddChatMessage(u8:decode('[Graffiti] ' .. text), 0x8DE7D4)
end
local function fromSamp(text) return u8(text or '') end
local function coordinateFor(id)
    return Core.coordinate(id)
end


local function removeNonFiniteNumbers(value, visited)
    if type(value) ~= 'table' then return 0 end
    visited = visited or {}
    if visited[value] then return 0 end
    visited[value] = true
    local removed = 0
    for key, child in pairs(value) do
        if type(child) == 'number' then

            if child ~= child or child == math.huge or child == -math.huge then
                value[key] = nil
                removed = removed + 1
            end
        elseif type(child) == 'table' then
            removed = removed + removeNonFiniteNumbers(child, visited)
        end
    end
    return removed
end

save = function()
    if not db or not dbPath then return end
    lastSave = ms()
    local removed = removeNonFiniteNumbers(db)
    local ok, json = pcall(encodeJson, db)
    if not ok or type(json) ~= 'string' then
        message(u8'Не удалось сериализовать базу: запись отменена, предыдущий файл сохранён.')
        return
    end
    if removed > 0 then message((u8'Из базы убрано некорректных чисел: %d.'):format(removed)) end

    local f = io.open(dbPath .. '.tmp', 'wb')
    if not f then message(u8'Не удалось открыть файл базы.'); return end
    local written = f:write(json)
    local closed = f:close()
    if not written or not closed then message(u8'Не удалось записать базу.'); return end
    os.remove(dbPath .. '.bak')
    local old = io.open(dbPath, 'rb')
    if old then
        old:close()
        if not os.rename(dbPath, dbPath .. '.bak') then message(u8'Не удалось сохранить резервную копию.'); return end
    end
    if not os.rename(dbPath .. '.tmp', dbPath) then
        os.rename(dbPath .. '.bak', dbPath)
        message(u8'Не удалось заменить базу.'); return
    end
    dirty, lastSave = false, ms()
end

local opening
local function cancelOpening()
    if opening and opening.sent then pcall(opening.eval, 'if (window.afhCancelMap) window.afhCancelMap();') end
    opening = nil
end

stop = function(reason)
    cancelOpening()
    if scan and db and db.lastScan then
        db.lastScan.collected = scan.done
        db.lastScan.duplicates = scan.duplicates
        db.lastScan.uniqueIds, db.lastScan.missingIds = scanSummary(scan)
        db.lastScan.stopReason = reason
        dirty = true
    end
    scan = nil
    if reason then message(reason) end
    if dirty then save() end
end

local function snapshot(td)
    return {text = fromSamp(td.text), style = td.style, selectable = td.selectable,
        lineWidth = td.lineWidth, lineHeight = td.lineHeight, modelId = td.modelId,
        letterColor = td.letterColor, position = td.position and {x = td.position.x, y = td.position.y},
        generation = td.generation}
end

ingest = function(text, transport)
    if not db then return end
    local record = Core.parse(text, os.time())
    if not record then return end

    if scan and scan.phase ~= 'waiting' then return end
    local source = scan and scan.phase == 'waiting' and scan.current or nil
    if scan and scan.phase == 'waiting' then
        local result = Core.response(scan, record, ms())
        if result == 'duplicate' then
            if db.lastScan then
                db.lastScan.collected, db.lastScan.duplicates = scan.done, scan.duplicates
                dirty = true
            end
            return
        elseif result ~= 'accepted' and result ~= 'rebound' then
            stop(u8'Ответ карточки получен вне очереди. Обход остановлен.'); return
        end
    end
    record.transport, record.session = transport, session
    local previous = db.graffiti[tostring(record.id)]
    if previous then
        record.textdraw = previous.textdraw
        if previous.session == session then record.labelId = previous.labelId end
    end
    record.coordinates = coordinateFor(record.id)
    if source then

        for otherId, other in pairs(db.graffiti) do
            if tonumber(otherId) ~= record.id and other.textdraw and other.textdraw.id == source.id then
                other.textdraw = nil
            end
        end
        local sourceTd = source.td or textdraws[source.id]
        record.textdraw = {id = source.id, data = sourceTd and snapshot(sourceTd) or nil}
    end
    db.graffiti[tostring(record.id)], dirty = record, true
    refreshRadar()
end

clearRadar = function()
    for id, blip in pairs(radarBlips) do
        pcall(removeBlip, blip)
        radarBlips[id] = nil
    end
end

local function validBlip(blip)
    return blip ~= nil and blip ~= false and blip ~= -1
end

local function createMapMarker(point, colour)
    local ok, blip = pcall(addBlipForCoord, point.x, point.y, point.z)
    if not ok or not validBlip(blip) then return nil end
    local colourOk = pcall(changeBlipColour, blip, colour)
    local scaleOk = pcall(changeBlipScale, blip, 2)
    local displayOk = pcall(changeBlipDisplay, blip, 3)
    if not (colourOk and scaleOk and displayOk) then
        pcall(removeBlip, blip)
        return nil
    end
    return blip
end

refreshRadar = function()
    if not db or type(addBlipForCoord) ~= 'function' then return end
    local desired = {}
    for id, record in pairs(db.graffiti) do
        local state = Core.eligibility(record, gang, session, os.time())
        local point = record.coordinates or coordinateFor(id)
        if state == 'available' and point and not (routeTarget and tonumber(id) == routeTarget.id) then desired[id] = point end
    end
    for id, blip in pairs(radarBlips) do
        if not desired[id] then pcall(removeBlip, blip); radarBlips[id] = nil end
    end
    for id, point in pairs(desired) do
        if not radarBlips[id] then

            radarBlips[id] = createMapMarker(point, 1)
        end
    end
end

clearRoute = function()
    if routeBlip then pcall(removeBlip, routeBlip) end
    if routeCheckpoint then pcall(deleteCheckpoint, routeCheckpoint) end
    routeBlip, routeCheckpoint, routeTarget = nil, nil, nil
    chain = false
end

nearestAvailable = function()
    if not db then return nil end
    local x, y = playerPosition.x, playerPosition.y
    local found, bestId, bestDistance = nil, nil, math.huge
    for id, record in pairs(db.graffiti) do
        local point = record.coordinates or coordinateFor(id)
        if point and Core.eligibility(record, gang, session, os.time()) == 'available' then
            local dx, dy = point.x - x, point.y - y
            local distance = math.sqrt(dx * dx + dy * dy)
            if distance < bestDistance then found, bestId, bestDistance = point, tonumber(id), distance end
        end
    end
    return bestId, bestDistance, found
end

local function nearestCooldown()
    if not db then return nil end
    local x, y = playerPosition.x, playerPosition.y
    local bestId, bestAt, bestDistance = nil, nil, math.huge
    for id, record in pairs(db.graffiti) do
        local point = record.coordinates or coordinateFor(id)
        local state = Core.eligibility(record, gang, session, os.time())
        if point and state == 'blocked' and record.estimatedAvailableAt and record.estimatedAvailableAt > os.time() then
            local dx, dy = point.x - x, point.y - y
            local distance = math.sqrt(dx * dx + dy * dy)
            if distance < bestDistance then bestId, bestAt, bestDistance = tonumber(id), record.estimatedAvailableAt, distance end
        end
    end
    return bestId, bestAt, bestDistance
end

setRoute = function(id)
    local record = db and db.graffiti[tostring(id)]
    local point = record and (record.coordinates or coordinateFor(id))
    if not record or not point then message(u8'Граффити №' .. tostring(id) .. u8' ещё не прочитано.'); return false end
    local state = Core.eligibility(record, gang, session, os.time())
    if state ~= 'available' and state ~= 'blocked' then
        message(u8'Граффити №' .. tostring(id) .. u8' сейчас недоступно для закраски.'); return false
    end
    clearRoute()
    local blip = createMapMarker(point, 4)
    if not blip then message(u8'Не удалось создать жёлтую метку маршрута.'); return false end
    routeBlip, routeTarget = blip, {id = tonumber(id), x = point.x, y = point.y, z = point.z}

    local okCheckpoint, checkpoint = pcall(createCheckpoint, 0, point.x, point.y, point.z,
        point.x, point.y, point.z, 4.0)
    if okCheckpoint and checkpoint and checkpoint ~= -1 then routeCheckpoint = checkpoint end
    refreshRadar()
    return true
end

local function startChain()
    local id = nearestAvailable()
    if not id then
        message(u8'Нет доступных граффити. Обновите карту через /ghs.')
        return
    end
    if setRoute(id) then chain = true end
end

-- Some clients update label text without creating a new label.
local function pollTarget(record)
    local label = record.labelId
    if not label or type(sampGet3dTextInfoById) ~= 'function'
        or type(sampIs3dTextDefined) ~= 'function' or not sampIs3dTextDefined(label) then return end
    local ok, text, _, x, y = pcall(sampGet3dTextInfoById, label)
    if not ok or type(text) ~= 'string' or not x or not y
        or Core.nearestCoordinate({x=x, y=y}) ~= routeTarget.id then return end
    local fresh = Core.parseWorldGraffiti(fromSamp(text), os.time())
    if not fresh or fresh.ownerGang ~= gang then return end
    record.owner, record.ownerGang = fresh.owner, fresh.ownerGang
    record.statusText, record.availability = fresh.statusText, fresh.availability
    record.observedAt, record.estimatedAvailableAt = fresh.observedAt, fresh.estimatedAvailableAt
    dirty = true
end

-- Keep the target on arrival. Only an ownership change for this ID confirms a repaint.
updateRoute = function()
    if not routeTarget then return end
    local id = routeTarget.id
    local dx, dy = routeTarget.x - playerPosition.x, routeTarget.y - playerPosition.y
    local near = dx * dx + dy * dy <= 100
    if chain then
        local record = db.graffiti[tostring(id)]
        if not record or record.session ~= session then clearRoute(); refreshRadar(); return end
        if near and record.ownerGang ~= gang and ms() >= (routeTarget.nextPoll or 0) then
            routeTarget.nextPoll = ms() + 400
            pollTarget(record)
        end
        if record.ownerGang == gang then
            clearRoute()
            refreshRadar()
            if not near then
                message(u8'Владелец цели изменился вдали от вас. Цепочка остановлена.')
                return
            end
            local nextId = nearestAvailable()
            if not nextId then
                message(u8'Цепочка завершена. Доступных граффити больше нет. Обновите карту через /ghs.')
            elseif setRoute(nextId) then
                chain = true
                message((u8'Следующее граффити №%d'):format(nextId))
            end
        elseif record.availability == 'blocked' then
            clearRoute()
            refreshRadar()
            message(u8'Цель недоступна для закраски. Цепочка остановлена.')
        end
    elseif near then
        clearRoute()
        refreshRadar()
        message((u8'Маршрут к граффити №%d завершён.'):format(id))
    end
end

function events.onShowTextDraw(id, td)
    generation = generation + 1
    td = setmetatable({generation = generation}, {__index = td})
    textdraws[id] = td
end

function events.onTextDrawSetString(id, text)
    if textdraws[id] then textdraws[id].text = text end
end

function events.onTextDrawHide(id)
    textdraws[id] = nil
    if scan then stop(u8'Карта скрыта или пересоздана. Обход остановлен.'); end
end

function events.onCreate3DText(id, color, position, distance, testLOS, attachedPlayerId, attachedVehicleId, text)
    if not db or attachedPlayerId ~= 65535 or attachedVehicleId ~= 65535 then return end
    local record = Core.parseWorldGraffiti(fromSamp(text), os.time())
    if not record then return end
    local point = {x = position.x, y = position.y, z = position.z}

    local graffitiId = Core.nearestCoordinate(point)
    if not graffitiId then return end
    local target = db.graffiti[tostring(graffitiId)] or {id = graffitiId}
    target.owner, target.ownerGang = record.owner, record.ownerGang
    target.availability, target.statusText = record.availability, record.statusText
    target.estimatedAvailableAt, target.observedAt = record.estimatedAvailableAt, record.observedAt
    target.session, target.coordinates = session, coordinateFor(graffitiId)
    target.labelId, target.labelDistance = id, distance
    db.graffiti[tostring(graffitiId)], dirty = target, true
    refreshRadar()
end

local sendingClick = false
function events.onSendClickTextDraw(id)
    if sendingClick then return end
    if scan then stop(u8'Ручной клик: обход остановлен.') end
end

function events.onShowDialog(id, style, title, button1, button2, text)
    local utf8 = fromSamp(text)
    if scan and scan.phase == 'waiting' and not Core.parse(utf8, os.time()) then
        stop(u8'Получен другой диалог: обход остановлен.')
    end
    ingest(utf8, 'native')
end

-- Arizona inventory UI. Never select by slot number or by action order.
local openMapJS = [=[
if (window.afhCancelMap) window.afhCancelMap();
const visible = el => el.getClientRects().length && getComputedStyle(el).visibility !== 'hidden';
const isMap = el => {
    const img = el.querySelector('.inventory-item__image');
    if (!img || !visible(el)) return false;
    const id = (img.getAttribute('alt') || '').match(/ID\s*:\s*(\d+)/i);
    return id ? id[1] === '7453' : /\/7453\.webp(?:\?|$)/i.test(img.getAttribute('src') || '');
};
const buttons = () => Array.from(document.querySelectorAll('.inventory-button--context')).filter(visible);
let target, timer;
const cancel = () => {
    clearInterval(timer);
    document.removeEventListener('mousedown', interrupt, true);
    document.removeEventListener('keydown', interrupt, true);
    delete window.afhCancelMap;
};
const interrupt = e => { if (e.isTrusted) cancel(); };
window.afhCancelMap = cancel;
document.addEventListener('mousedown', interrupt, true);
document.addEventListener('keydown', interrupt, true);
const deadline = Date.now() + 4000;
timer = setInterval(() => {
    if (Date.now() >= deadline) return cancel();
    if (!target) {
        if (buttons().length) return cancel();
        const matches = Array.from(document.querySelectorAll('.inventory-item')).filter(isMap);
        if (matches.length !== 1) return;
        target = matches[0];
        const rect = target.getBoundingClientRect();
        for (const type of ['mousedown','mouseup','contextmenu']) {
            target.dispatchEvent(new MouseEvent(type, {bubbles:true, cancelable:true, button:2,
                buttons:type === 'mousedown' ? 2 : 0, clientX:rect.left+rect.width/2, clientY:rect.top+rect.height/2}));
        }
        return;
    }
    if (!target.isConnected || !isMap(target)) return cancel();
    const actions = buttons().filter(b => /^(?:\u0438\u0441\u043f\u043e\u043b\u044c\u0437\u043e\u0432\u0430\u0442\u044c|use)$/i.test(b.textContent.trim()));
    if (actions.length === 1) { cancel(); actions[0].click(); }
}, 75);
]=]

local function beginScan(queue)
    scan = Core.scanner(queue, ms() + 500)

    scan.mapDeadline = ms() + 12000
    db.lastScan = {startedAt = os.time(), candidates = #queue, expected = Core.expectedPhoenixMarkers,
        collected = 0, duplicates = 0, complete = false}
    dirty = true
end

local function startScan()
    if not db then message(u8'Дождитесь входа в игру.'); return end
    if scan or opening then message(u8'Сканирование уже запущено. Для остановки введите /ghs stop.'); return end
    if sampIsDialogActive() then message(u8'Сначала закройте диалог.'); return end
    local queue = mapMarkerQueue()
    if #queue > 0 then beginScan(queue); return end
    local cef = rawget(_G, 'AFH_ARIZONA_CEF')
    if not cef or type(cef.eval) ~= 'function' then
        message(u8'Автооткрытие недоступно. Откройте карту вручную и введите /ghs.')
        return
    end
    opening = {started = ms(), eval = cef.eval}
end

local function pollMap()
    local elapsed = ms() - opening.started
    if elapsed < 0 or elapsed >= 8000 or sampIsDialogActive() then
        cancelOpening()
        message(u8'Карта не открылась. Проверьте предмет «Карта граффити» или откройте его вручную и введите /ghs.')
        return
    end
    if elapsed < 100 then return end
    local queue = mapMarkerQueue()
    if #queue == 0 and not opening.requested then
        if type(sampIsChatInputActive) == 'function' and sampIsChatInputActive() then return end
        opening.requested = elapsed
        if type(sampIsCursorActive) ~= 'function' or not sampIsCursorActive() then
            if sampSendChat('/invent') == false then
                cancelOpening()
                message(u8'Не удалось открыть инвентарь.')
            end
        end
        return
    end
    if #queue > 0 then
        if opening.count ~= #queue then opening.count, opening.changed = #queue, elapsed end
        if #queue >= Core.expectedPhoenixMarkers or elapsed - opening.changed >= 500 then
            cancelOpening()
            beginScan(queue)
        end
    elseif not opening.sent and elapsed - opening.requested >= 150 then
        opening.sent = true
        if not pcall(opening.eval, openMapJS) then
            cancelOpening()
            message(u8'Откройте карту вручную и введите /ghs.')
        end
    end
end

command = function(arg)
    local action, rest = (arg or ''):match('^(%S+)%s*(.-)%s*$')
    if not action then host.open(); return end
    if action == 'stop' then stop(u8'Обход остановлен.'); return end
    if not db then message(u8'Дождитесь входа в игру.'); return end
    if action == 'scan' then startScan()
    elseif action == 'route' then
        local id, distance
        if rest == '' or Core.lower(rest) == 'nearest' then id, distance = nearestAvailable()
        elseif Core.lower(rest) == 'clear' then clearRoute(); refreshRadar(); return
        else id = tonumber(rest) end
        if not id then message(u8'Нет доступных граффити для маршрута.'); return end
        if setRoute(id) then message((u8'Маршрут: №%d%s'):format(id, distance and (u8' · %.0f м'):format(distance) or '')) end
    end
end

local statusNames = {available = u8'Можно перекрасить', blocked = u8'Недоступно', own = u8'Своя банда',
    unknown = u8'Не определено', stale = u8'Нужно обновить'}
function M.drawTab()
    if not db then imgui.TextUnformatted(u8'Дождитесь входа в игру.'); return end
    if not gang then
        imgui.TextWrapped('%s', u8'Банда не определена. Проверьте организацию на главной странице хелпера.')
        return
    end
    local rows, now = {}, os.time()
    for _, record in pairs(db.graffiti) do
        if Core.eligibility(record, gang, session, now) == 'available' then
            local point = record.coordinates or coordinateFor(record.id)
            if point then
                local dx, dy = point.x - playerPosition.x, point.y - playerPosition.y
                rows[#rows+1] = {id=record.id, owner=record.owner, distance=math.sqrt(dx*dx+dy*dy)}
            end
        end
    end
    table.sort(rows, function(a,b)
        if a.distance == b.distance then return a.id < b.id end
        return a.distance < b.distance
    end)
    if host.ui.Button(u8'К ближайшему') then command('route nearest') end
    imgui.SameLine()
    if host.ui.Button(chain and u8'Остановить цепочку' or u8'Запустить цепочку') then
        if chain then clearRoute(); refreshRadar() else startChain() end
    end
    if scan or opening then
        imgui.SameLine()
        if host.ui.Button(u8'Остановить сканирование') then command('stop') end
    end
    local status = (u8'Доступно %d'):format(#rows)
    if routeTarget then
        status = status .. (chain and u8'   Цепочка - №' or u8'   Маршрут - №') .. routeTarget.id
    end
    if scan then status = status .. (u8'   Сканирование %d/%d'):format(scan.done, Core.expectedPhoenixMarkers) end
    imgui.TextUnformatted(status)
    imgui.TextDisabled(opening and u8'Открываем карту граффити…' or u8'/ghs — открыть карту из инвентаря и обновить список.')
    imgui.Separator()
    if #rows == 0 then imgui.TextUnformatted(u8'Доступных граффити пока нет.'); return end
    if imgui.BeginChild('##gh_rows', imgui.ImVec2(0,0), false) then
        imgui.Columns(4, '##gh_table', false)
        local width = imgui.GetWindowWidth()
        imgui.SetColumnWidth(0, width * 0.12)
        imgui.SetColumnWidth(1, width * 0.38)
        imgui.SetColumnWidth(2, width * 0.23)
        for _, name in ipairs({u8'№', u8'Владелец', u8'Расстояние', u8'Маршрут'}) do
            imgui.TextDisabled(name)
            imgui.NextColumn()
        end
        imgui.Separator()
        for _, row in ipairs(rows) do
            imgui.TextUnformatted(tostring(row.id)); imgui.NextColumn()
            imgui.TextUnformatted(row.owner); imgui.NextColumn()
            imgui.TextUnformatted((u8'%.0f м'):format(row.distance)); imgui.NextColumn()
            local active = routeTarget and routeTarget.id == row.id
            if host.ui.SmallButton((active and u8'Снять' or u8'Проложить') .. '##gh_' .. row.id) then
                command(active and 'route clear' or 'route ' .. row.id)
            end
            imgui.NextColumn()
        end
        imgui.Columns(1)
    end
    imgui.EndChild()
end

local function loadProfile(key)
    cancelOpening()
    if dirty then save() end
    clearRoute()
    profileKey, session = key, sessionNonce .. ':' .. tostring(ms())
    dbPath = root .. '\\' .. key:gsub('[^%w_.%-]', '_') .. '.json'
    db = {schema = 5, graffiti = {}}
    local f = io.open(dbPath, 'rb')
    if f then
        local text = f:read('*a'); f:close()
        local ok, value = pcall(decodeJson, text)
        if ok and type(value) == 'table' and (value.schema == 1 or value.schema == 2 or value.schema == 3 or value.schema == 4 or value.schema == 5) and type(value.graffiti) == 'table' then
            db = value
            db.schema = 5
            for id, record in pairs(db.graffiti) do
                if type(record) ~= 'table' or type(record.id) ~= 'number' or type(record.observedAt) ~= 'number'
                    or type(record.owner) ~= 'string' or type(record.statusText) ~= 'string'
                    or not statusNames[record.availability] then db.graffiti[id] = nil end
            end
        else

            dbPath = dbPath .. '.recovered.json'
            message(u8'База повреждена; новая запись пойдёт в ' .. dbPath)
        end
    end

    local mappingReset = db.textdrawMappingVersion ~= Core.textdrawMappingVersion
    if mappingReset then
        for _, record in pairs(db.graffiti) do record.textdraw = nil end
        db.textdrawMappingVersion = Core.textdrawMappingVersion
    end
    db.manualGang = nil
    gang, scan = nil, nil
    dirty, nextRadarRefresh, nextPlayerPositionRefresh = mappingReset, 0, 0
    refreshRadar()
end

local function onScriptTerminate(script)
    if script == thisScript() then
        cancelOpening()
        clearRoute()
        clearRadar()
        if dirty then save() end
    end
end

local function run()
    while true do
        wait(50)
        if isSampAvailable() and sampIsLocalPlayerSpawned() then
            local ok, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
            if ok then
                local ip, port = sampGetCurrentServerAddress()
                local key = tostring(ip) .. '_' .. tostring(port) .. '_' .. sampGetPlayerNickname(id)
                if profileKey ~= key then loadProfile(key) end
                local current = Core.gang(host.organization())
                if current ~= gang then
                    gang = current
                    clearRoute()
                    refreshRadar()
                end
                if ms() >= nextPlayerPositionRefresh then
                    local x, y = getCharCoordinates(PLAYER_PED)
                    playerPosition.x, playerPosition.y = x, y
                    nextPlayerPositionRefresh = ms() + 200
                end
                if ms() >= nextRadarRefresh then
                    nextRadarRefresh = ms() + 1000
                    refreshRadar()
                end
                updateRoute()
                if opening then pollMap() end
                if scan then
                    local now = ms()
                    local action, tdId
                    if scan.phase == 'mapwait' then
                        if now >= scan.due then
                            local newlyLoaded = missingMarkerQueue()
                            if #newlyLoaded > 0 then
                                Core.restartMissing(scan, newlyLoaded, now)
                            elseif now >= scan.mapDeadline then
                                stop((u8'Карта не догрузила все значки: %d/%d. Повторите скан после полной загрузки карты.')
                                    :format(scan.done, Core.expectedPhoenixMarkers))
                            else
                                scan.due = now + 250
                            end
                        end
                    else
                        action, tdId = Core.tick(scan, now, function(item)
                                return item.inferred or (textdraws[item.id]
                                    and textdraws[item.id].generation == item.generation
                                    and Core.isGraffitiMarker(textdraws[item.id], bounds))
                            end)
                    end
                    if action == 'click' then
                            sendingClick = true
                            sampSendClickTextdraw(tdId)
                            sendingClick = false
                        elseif action == 'complete' then
                            if scan.done < Core.expectedPhoenixMarkers then
                                local unresolved = finalRetryQueue(scan)
                                if #unresolved > 0 then
                                    if (scan.pass or 1) < 4 then
                                        Core.restartMissing(scan, unresolved, ms())
                                        db.lastScan.collected = scan.done
                                        db.lastScan.correctivePass = scan.pass
                                        dirty = true
                                    else
                                        stop((u8'Не ответили TextDraw ID: %s. Скан: %d/%d.')
                                            :format(deferredIdText(scan), scan.done, Core.expectedPhoenixMarkers))
                                    end
                                elseif ms() < scan.mapDeadline then

                                    scan.phase, scan.due = 'mapwait', ms() + 250
                                else
                                    stop((u8'Скан не подтверждён: %d/%d уникальных. Откройте карту заново и повторите.')
                                        :format(scan.done, Core.expectedPhoenixMarkers))
                                end
                            else
                                db.lastScan.complete, db.lastScan.finishedAt = true, os.time()
                                db.lastScan.collected = scan.done
                                db.lastScan.duplicates = scan.duplicates
                                db.lastScan.uniqueIds, db.lastScan.missingIds = scanSummary(scan)
                                db.lastScan.available = scanAvailableCount(scan)
                                dirty = true
                                local nearestId, nearestDistance = nearestAvailable()
                                local result = (u8'Скан: %d/%d. Доступно для закраски: %s.')
                                    :format(scan.done, Core.expectedPhoenixMarkers,
                                        db.lastScan.available > 0 and tostring(db.lastScan.available) or u8'нет')
                            if nearestId then
                                result = result .. (u8' Ближайшее: №%d (%.0f м).'):format(nearestId, nearestDistance)
                            else
                                local cooldownId, availableAt, cooldownDistance = nearestCooldown()
                                if cooldownId then
                                    result = result .. (u8' Ближайшее на КД: №%d, через %s (%.0f м). Маршрут: /ghr %d.')
                                        :format(cooldownId, cooldownText(availableAt - os.time()), cooldownDistance, cooldownId)
                                end
                            end
                                stop(result)
                            end
                    elseif action == 'timeout' then
                        if scan.current then

                            Core.deferTimedOut(scan, ms())
                        end
                    elseif action == 'changed' then stop(u8'Карта изменилась. Обход остановлен.') end
                end
                if dirty and ms() - lastSave > 2000 then save() end
            end
        elseif profileKey then
            stop()
            clearRadar()
            clearRoute()
            profileKey, db, dbPath, session = nil, nil, nil, nil
            textdraws, gang = {}, nil
        end
    end
end

function M.init(context)
    host = context
    if not doesDirectoryExist(root) then createDirectory(root) end
    sampRegisterChatCommand('gh', function(arg) command(arg or '') end)
    sampRegisterChatCommand('ghs', function(arg) command((arg == 'stop') and 'stop' or 'scan') end)
    sampRegisterChatCommand('ghr', function(arg) command('route ' .. tostring(arg or '')) end)
    local sampEvents = require 'samp.events'
    for name, handler in pairs(events) do
        local previous = sampEvents[name]
        sampEvents[name] = function(...)
            local ok, err = pcall(handler, ...)
            if not ok then print('[Graffiti Helper] ' .. tostring(err)) end
            if previous then return previous(...) end
        end
    end
    addEventHandler('onScriptTerminate', onScriptTerminate)
    lua_thread.create(run)
end
return M
end}
-- AFH addon complete
