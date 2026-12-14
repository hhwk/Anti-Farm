-- AFH addon reminder
-- AFH_ADDON_VERSION: 1.1.0
return {
    ["lib.afh_reminder"] = function(...)
-- Reminder logic shared by Anti-Farm Helper. Text is stored in CP1251.
local R = {}
local host = {}
local cfg = {
    pos = {x = -1, y = 10}, hud = {visible = true},
    zavod = {anchor_date = '2026-06-02', anchor_bonus = false},
    obrez = {last_use = 0}, traksa = {last_use = 0},
    theft = {last_sale = 0}, mask = {last_use = 0},
    settings = {scale = 1.0, alpha = 0.78, sort = 'default', alert_mins = 5,
        show_next = true, hide_distant = true, traksa_hide_idle = false, accessory_hud = 'separate'},
    hide = {}, custom = {next_id = 1}
}
R.cfg = cfg
local previous, fired, flash = {}, {}, {}
local nextTick = 0
local configPath
local rowsCache, rowsSecond
local function getBool(value, default)
    if value == nil then return default end
    return value == true or value == 'true'
end
local function getNum(value, default) return tonumber(value) or default end
local function say(text)
    if host.chat then host.chat('[Напоминалка] ' .. text) end
end

local function loadConfig(path)
    local file = io.open(path, 'r')
    if not file then return false end
    local section
    for line in file:lines() do
        local name = line:match('^%s*%[([^%]]+)%]%s*$')
        if name then
            section = cfg[name]
        else
            local key, value = line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
            if section and key then
                if value == 'true' then value = true
                elseif value == 'false' then value = false
                else value = tonumber(value) or value end
                section[key] = value
            end
        end
    end
    file:close()
    return true
end

function R.save()
    rowsCache, rowsSecond = nil, nil
    if not configPath then return false end
    return require('lib.afh_config_io').saveIni(configPath, cfg)
end

-- Custom names are hex-encoded to keep the INI grammar and user text separate.
local MAX_CUSTOM, MAX_MINUTES = 50, 525600
local function validName(name)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('[%c]', ''):gsub('{%x%x%x%x%x%x%x%x}', ''):gsub('{%x%x%x%x%x%x}', '')
    name = name:match('^%s*(.-)%s*$')
    if name == '' or #name > 48 then return nil end
    return name
end
local function decodeCustom(id, value)
    if type(id) ~= 'string' or not id:match('^item_%d+$') or type(value) ~= 'string' then return nil end
    local deadline, hex = value:match('^(%d+):(%x+)$')
    deadline = tonumber(deadline)
    if not deadline or deadline < 1 or deadline > 253402300799 or #hex > 96 or #hex % 2 ~= 0 then return nil end
    local name = hex:gsub('%x%x', function(pair) return string.char(tonumber(pair, 16)) end)
    name = validName(name)
    if not name then return nil end
    return {id = id, name = name, deadline = deadline}
end
function R.customReminders()
    local result = {}
    for id, value in pairs(cfg.custom) do
        local item = decodeCustom(id, value)
        if item then result[#result + 1] = item end
    end
    table.sort(result, function(a, b)
        if a.deadline == b.deadline then return a.id < b.id end
        return a.deadline < b.deadline
    end)
    return result
end
function R.createReminder(name, minutes)
    name = validName(name)
    minutes = tonumber(minutes)
    if not name then return false, 'Укажите имя от 1 до 48 символов.' end
    if not minutes or minutes ~= math.floor(minutes) or minutes < 1 or minutes > MAX_MINUTES then
        return false, 'Введите целое число минут от 1 до 525600.'
    end
    if #R.customReminders() >= MAX_CUSTOM then return false, 'Можно сохранить до 50 напоминаний.' end
    local nextId = tonumber(cfg.custom.next_id) or 1
    if nextId ~= math.floor(nextId) or nextId < 1 or nextId > 2147483647 then nextId = 1 end
    while cfg.custom['item_' .. nextId] ~= nil do nextId = nextId + 1 end
    local id = 'item_' .. nextId
    local oldNext = cfg.custom.next_id
    local hex = name:gsub('.', function(byte) return ('%02x'):format(byte:byte()) end)
    cfg.custom[id] = string.format('%.0f:%s', os.time() + minutes * 60, hex)
    cfg.custom.next_id = nextId + 1
    if not R.save() then
        cfg.custom[id], cfg.custom.next_id = nil, oldNext
        return false, 'Не удалось сохранить напоминание. Проверьте доступ к файлу настроек.'
    end
    return true, id
end
function R.removeReminder(id)
    if not decodeCustom(id, cfg.custom[id]) then return false, 'Напоминание не найдено.' end
    local old = cfg.custom[id]
    cfg.custom[id] = nil
    if not R.save() then
        cfg.custom[id] = old
        return false, 'Не удалось сохранить удаление напоминания.'
    end
    previous[id], fired[id], flash[id] = nil, nil, nil
    return true
end

local EVENTS = {
    {id='miraj',  name='Мираж',          times={{13,30},{18,25}}, days='daily'},
    {id='sobir',  name='Собиратели',      times={{20,15}},         days='daily'},
    {id='lottery',name='Лотерея',         times={{21,10}},         days='daily'},
    {id='cont',   name='Контейнеры',      times={{15,0},{19,0}},   days='daily'},
    {id='svalka', name='Свалка',          times={{15,30},{22,10}}, days='daily'},
    {id='zavod',  name='Бой за завод',    times={{19,30}},         days='daily', bonus=true},
    {id='priton', name='Бой за притон',   times={{18,20}},         days={7}},
    {id='vyshki', name='Бой за вышки',    times={{19,10}},         days={6}},
    {id='guram',  name='Закладки Гурама', times='interval2h',      days='daily'},
}
local eventById = {}
for _, e in ipairs(EVENTS) do eventById[e.id] = e end

local function fmtTime(s)
    s = math.max(0, math.floor(s))
    if s < 3600 then
        return string.format('%02d:%02d', math.floor(s/60), s%60)
    elseif s < 86400 then
        return string.format('%d:%02d:%02d', math.floor(s/3600), math.floor(s%3600/60), s%60)
    else
        local d = math.floor(s/86400)
        return string.format('%dd %02d:%02d', d, math.floor((s%86400)/3600), math.floor((s%3600)/60))
    end
end

local function getEventStatus(ev)
    local t   = os.date('*t')
    local now = t.hour*3600 + t.min*60 + t.sec
    if ev.times == 'interval2h' then
        for h = 0, 22, 2 do
            if h*3600 > now then return h*3600-now, false, string.format('%02d:00',h) end
        end
        return 86400-now, false, '00:00'
    end
    local todayOk = ev.days == 'daily'
    if not todayOk then
        for _, wd in ipairs(ev.days) do
            if t.wday == wd then todayOk = true; break end
        end
    end
    if todayOk then
        for _, tm in ipairs(ev.times) do
            local s = tm[1]*3600 + tm[2]*60
            if s > now then
                local nxt = (#ev.times > 1) and string.format('%02d:%02d', tm[1], tm[2]) or nil
                return s-now, false, nxt
            end
        end
        return nil, true, nil
    end
    local daysUntil = 0
    for d = 1, 7 do
        local wd = (t.wday-1+d)%7+1
        for _, target in ipairs(ev.days) do
            if wd == target then daysUntil = d; break end
        end
        if daysUntil > 0 then break end
    end
    local first = ev.times[1]
    return (86400-now)+(daysUntil-1)*86400+first[1]*3600+first[2]*60, false,
           string.format('%02d:%02d', first[1], first[2])
end

local function zavodBonus()
    local d  = cfg.zavod.anchor_date or '2026-06-02'
    local ab = getBool(cfg.zavod.anchor_bonus, false)
    local y, mo, day = d:match('(%d+)-(%d+)-(%d+)')
    if not y then return false end
    local at = os.time({year=tonumber(y), month=tonumber(mo), day=tonumber(day), hour=12})
    local t  = os.date('*t')
    local tt = os.time({year=t.year, month=t.month, day=t.day, hour=12})
    local diff = math.floor((tt-at)/86400)
    if diff%2 == 0 then return ab end
    return not ab
end


R.events = EVENTS
R.format = fmtTime
R.bonus = zavodBonus
R.status = getEventStatus

local timers = {
    {id = 'obrez', name = 'Обрезы', duration = 3600, section = 'obrez', field = 'last_use', ready = 'ГОТОВЫ'},
    {id = 'traksa', name = 'Тракса', duration = 120, section = 'traksa', field = 'last_use', ready = 'ГОТОВА'},
    {id = 'mask', name = 'Маска', duration = 1200, section = 'mask', field = 'last_use', ready = 'ИСТЕКЛА'},
    {id = 'theft', name = 'Автоугон', duration = 600, section = 'theft', field = 'last_sale', ready = 'ГОТОВО'}
}
R.timers = timers
local function remaining(timer)
    local accessory = host[timer.id]
    if accessory then return math.max(0, (tonumber(accessory.ready_at) or 0) - os.time()) end
    local last = getNum(cfg[timer.section][timer.field], 0)
    if last <= 0 then return 0 end
    return math.max(0, math.min(timer.duration, timer.duration - (os.time() - last)))
end

function R.setPosition(x, y)
    cfg.pos.x, cfg.pos.y = math.floor(x), math.floor(y)
    R.save()
end
function R.toggleBonus()
    local value = not zavodBonus()
    cfg.zavod.anchor_date, cfg.zavod.anchor_bonus = os.date('%Y-%m-%d'), value
    R.save()
    return value
end

function R.init(callbacks)
    host = callbacks or {}
    local dir = getWorkingDirectory() .. '/config'
    if not doesDirectoryExist(dir) then createDirectory(dir) end
    configPath = dir .. '/AFHReminder.ini'
    local loaded = loadConfig(configPath)
    if not loaded then loadConfig(dir .. '/ArizonaReminder.ini') end
    for _, timer in ipairs(timers) do
        local accessory = host[timer.id]
        if accessory then
            local last = getNum(cfg[timer.section][timer.field], 0)
            if last > 0 then
                local imported = math.min(os.time() + timer.duration, last + timer.duration)
                if imported > os.time() and imported > (tonumber(accessory.ready_at) or 0) then
                    accessory.ready_at = imported
                    if accessory.save then accessory.save() end
                end
            end
            local readyAt = tonumber(accessory.ready_at) or 0
            if readyAt > 0 then cfg[timer.section][timer.field] = readyAt - timer.duration end
        end
        previous[timer.id] = remaining(timer)
    end
    for _, event in ipairs(EVENTS) do previous[event.id] = getEventStatus(event) end
    -- Keep only bounded, validated records from the user's config.
    local custom = {next_id = cfg.custom.next_id}
    for index, item in ipairs(R.customReminders()) do
        if index <= MAX_CUSTOM then custom[item.id] = cfg.custom[item.id] end
    end
    cfg.custom = custom
    for _, item in ipairs(R.customReminders()) do
        previous[item.id] = math.max(0, item.deadline - os.time())
    end
    if not loaded then R.save() end
    return R
end

local function start(id)
    for _, timer in ipairs(timers) do
        if timer.id == id then
            cfg[timer.section][timer.field] = os.time()
            local accessory = host[id]
            if accessory and accessory.ready_at ~= os.time() + timer.duration then
                accessory.ready_at = os.time() + timer.duration
                if accessory.save then accessory.save() end
            end
            previous[id], fired[id], flash[id] = timer.duration, nil, nil
            R.save()
            if not host[id] and not getBool(cfg.hide[id], false) then
                say(timer.name .. ': таймер запущен на ' .. fmtTime(timer.duration) .. '.')
            end
            return
        end
    end
end

function R.onMessage(text)
    local clean = tostring(text or ''):gsub('{%x%x%x%x%x%x%x%x}', ''):gsub('{%x%x%x%x%x%x}', '')
    clean = clean:gsub('%s+', ' '):match('^%s*(.-)%s*$')
    if clean:match('^%[Информация%] Время действия маски 20 минут,') then start('mask')
    elseif clean == '[Информация] Вы начали перевозку угнанного транспорта. Доставьте его в точку сбыта.'
        or clean == '[Информация] Вы начали взлом транспорта. Нажимайте на "ЛКМ", чтобы взломать замок.' then start('theft')
    elseif clean == '[Информация] Вы активировали Арбалет Траксы! Первая пуля ослепит игрока на 10 секунд.' then start('traksa')
    elseif clean:find('запас обрезов', 1, true) then start('obrez')
    else
        local mins = clean:match('пройти ещё (%d+) минут')
        if mins then
            local seconds = math.min(3600, tonumber(mins) * 60)
            cfg.obrez.last_use = os.time() - (3600 - seconds)
            if host.obrez then
                host.obrez.ready_at = os.time() + seconds
                if host.obrez.save then host.obrez.save() end
            end
            previous.obrez, fired.obrez = seconds, nil
            R.save()
            say('Таймер обрезов синхронизирован: ' .. fmtTime(seconds) .. ' осталось.')
        end
    end
end

function R.command(args)
    local action, id = tostring(args or ''):match('^%s*(%S*)%s*(%S*)')
    if action == '' then
        cfg.hud.visible = not getBool(cfg.hud.visible, true)
        R.save()
        say('HUD ' .. (cfg.hud.visible and 'показан.' or 'скрыт.'))
    elseif action == 'help' then
        if host.openTab then host.openTab() end
    elseif action == 'reset' then
        if host.obrez then
            host.obrez.ready_at = os.time() + 3600
            if host.obrez.save then host.obrez.save() end
        end
        start('obrez')
        say('Таймер обрезов сброшен.')
    elseif action == 'bonus' then
        say('Бой за завод сегодня: ' .. (R.toggleBonus() and 'С БОНУСОМ' or 'без бонуса'))
    elseif action == 'check' then
        for _, timer in ipairs(timers) do
            if timer.id == id then
                local seconds = remaining(timer)
                local known = getNum(cfg[timer.section][timer.field], 0) > 0
                say(timer.name .. ': ' .. (not known and id ~= 'obrez' and 'таймер ещё не запущен' or (seconds <= 0 and timer.ready or fmtTime(seconds))))
                return
            end
        end
        local event = eventById[id]
        if event then
            local seconds, done, nextText = getEventStatus(event)
            if done then say('"' .. event.name .. '" - сегодня уже прошло.')
            else
                local extra = event.bonus and (zavodBonus() and ' [С БОНУСОМ]' or ' [без бонуса]') or ''
                say('"' .. event.name .. '"' .. extra .. ' - через ' .. fmtTime(seconds) .. (nextText and (' (' .. nextText .. ')') or ''))
            end
        else say('Неизвестный ID: ' .. id .. '. /rem help - список событий.') end
    else say('/rem help - настройки, /rem check ID, /rem reset, /rem bonus.') end
end

function R.tick()
    local now = os.time()
    if now < nextTick then return end
    nextTick = now + 1
    local alertSeconds = getNum(cfg.settings.alert_mins, 5) * 60
    for _, timer in ipairs(timers) do
        local id, seconds = timer.id, remaining(timer)
        local accessory = host[id]
        if accessory and (tonumber(accessory.ready_at) or 0) > now then
            cfg[timer.section][timer.field] = accessory.ready_at - timer.duration
        end
        if (previous[id] or 0) > 0 and seconds <= 0 then
            flash[id] = os.clock()
            if not accessory and not getBool(cfg.hide[id], false) then
                say(id == 'mask' and 'Время действия маски истекло. Маску нужно выбросить.' or 'Автоугон: 10 минут прошло!')
            end
        end
        if seconds > 0 and seconds <= alertSeconds and not fired[id] and not getBool(cfg.hide[id], false) then
            fired[id] = true
            say(timer.name .. (id == 'mask' and ': время действия истечёт через ' or ': готовность через ') .. fmtTime(seconds) .. '!')
        elseif seconds > alertSeconds or seconds <= 0 then fired[id] = nil end
        previous[id] = seconds
    end
    for _, item in ipairs(R.customReminders()) do
        local seconds = math.max(0, item.deadline - now)
        if seconds <= 0 and not fired[item.id] then
            fired[item.id], flash[item.id] = true, os.clock()
            say(item.name .. ': время наступило! Удалите напоминание во вкладке Reminder.')
        end
        previous[item.id] = seconds
    end
    local bonus = zavodBonus()
    for _, event in ipairs(EVENTS) do
        local seconds = getEventStatus(event)
        if seconds and seconds < 300 and previous[event.id] and previous[event.id] >= 300 then flash[event.id] = os.clock() end
        if seconds and seconds <= alertSeconds then
            if not fired[event.id] and not getBool(cfg.hide[event.id], false) then
                fired[event.id] = true
                say('"' .. event.name .. '"' .. (event.bonus and bonus and ' [С БОНУСОМ]' or '') .. ' через ' .. fmtTime(seconds) .. '!')
            end
        else fired[event.id] = nil end
        previous[event.id] = seconds
    end
end

function R.rows()
    local now = os.time()
    if rowsCache and rowsSecond == now then return rowsCache end
    local result = {}
    for _, timer in ipairs(timers) do
        local seconds = remaining(timer)
        local isAccessory = timer.id == 'obrez' or timer.id == 'traksa'
        if not isAccessory and seconds > 0 and not getBool(cfg.hide[timer.id], false) then
            result[#result + 1] = {id = timer.id, name = timer.name, time = seconds <= 0 and timer.ready or fmtTime(seconds),
                seconds = seconds, ready = seconds <= 0, bonus = false, flash = flash[timer.id]}
        end
    end
    local bonus = zavodBonus()
    for _, event in ipairs(EVENTS) do
        local seconds, done, nextText = getEventStatus(event)
        if not getBool(cfg.hide[event.id], false) and not done and seconds and
            (not getBool(cfg.settings.hide_distant, true) or seconds <= 18000) then
            local eventBonus = event.bonus and bonus or false
            result[#result + 1] = {id = event.id, name = event.name .. (eventBonus and ' [БОН]' or ''),
                time = fmtTime(seconds), nextText = getBool(cfg.settings.show_next, true) and nextText or nil,
                seconds = seconds, ready = false, bonus = eventBonus, flash = flash[event.id]}
        end
    end
    for _, item in ipairs(R.customReminders()) do
        local seconds = math.max(0, item.deadline - now)
        result[#result + 1] = {id = item.id, name = item.name,
            time = seconds <= 0 and 'ПОРА' or fmtTime(seconds), seconds = seconds,
            ready = seconds <= 0, bonus = false, flash = flash[item.id]}
    end
    if cfg.settings.sort == 'time' then
        table.sort(result, function(a, b)
            if a.seconds == b.seconds then return a.id < b.id end
            return a.seconds < b.seconds
        end)
    end
    rowsCache, rowsSecond = result, now
    return result
end

return R

end,
    ["lib.afh_reminder_ui"] = function(...)
local imgui = require 'lib.afh_ui_compat'
local AFH_UI = require 'lib.afh_ui_core'
local UI = {}
local ffi = require 'ffi'
local encoding = require 'encoding'
local customError
local R, host
local controls
local drag
local events = {
    {'mask', 'Маска'}, {'theft', 'Автоугон'},
    {'miraj', 'Мираж'}, {'sobir', 'Собиратели'}, {'lottery', 'Лотерея'},
    {'cont', 'Контейнеры'}, {'svalka', 'Свалка'}, {'zavod', 'Бой за завод'},
    {'priton', 'Бой за притон'}, {'vyshki', 'Бой за вышки'}, {'guram', 'Закладки Гурама'}
}

local function utf8(text)
    return host.utf8(text)
end

local function bool(value, default)
    if value == nil then return default end
    return value == true or value == 'true'
end

local function color(r, g, b)
    return imgui.ImVec4(r, g, b, 1)
end

local function colors(row)
    local flash_age = tonumber(row.flash) and os.clock() - tonumber(row.flash)
    if flash_age and flash_age < (row.ready and 4 or 2.5) and math.floor(flash_age / 0.25) % 2 == 0 then
        return color(1, 0.85, 0), color(1, 0.85, 0)
    end
    if row.ready then return color(0.2, 1, 0.4), color(0.2, 1, 0.4) end
    local seconds = tonumber(row.seconds) or 0
    if seconds < 300 then return color(1, 0.25, 0.25), color(1, 0.25, 0.25) end
    if seconds < 1800 then return color(1, 0.6, 0), color(1, 0.6, 0) end
    if seconds >= 86400 then return color(0.5, 0.5, 0.5), color(0.5, 0.5, 0.5) end
    if row.bonus then return color(1, 0.85, 0), color(1, 0.85, 0) end
    return color(0.9, 0.9, 0.9), color(0.2, 1, 0.4)
end

-- Reminder HUD follows the compact cooldown panels.
local function finishDrag()
    if not drag then return end
    if drag.moved then R.setPosition(drag.x, drag.y) end
    drag = nil
end

local function drawHud(frame)
    local menuOpen = host.menuOpen()
    frame.HideCursor = not menuOpen
    frame.LockPlayer = false
    local cfg, rows = R.cfg, R.rows()
    local theme = rawget(_G, 'NIO_THEME')
    if not theme then return end

    local S = theme.dpi()
    local display = imgui.GetIO().DisplaySize
    local scale = math.max(0.5, math.min(2, tonumber(cfg.settings.scale) or 1))
    local screenScale = math.max(0.5, (display.x - 8 * S) / (270 * S))
    -- A long list can require a smaller scale than the manual slider allows.
    local heightScale = math.max(0.05,
        (display.y - 16 * S) / ((44 + math.max(1, #rows) * 19) * S))
    scale = math.min(scale, screenScale, heightScale)
    local rowHeight = 19 * S * scale
    local headerHeight = 22 * S * scale
    local padding = 10 * S * scale
    local width = 270 * S * scale
    local height = padding * 2 + headerHeight + math.max(1, #rows) * rowHeight
    local font = theme.fonts and theme.fonts.chase
    local x, y = tonumber(cfg.pos.x) or -1, tonumber(cfg.pos.y) or 10
    if x < 0 then x = display.x - width - 18 * S end
    local margin = 4 * S
    local maxX, maxY = display.x - width - margin, display.y - height - margin
    x = math.max(margin, math.min(maxX, x))
    y = math.max(margin, math.min(maxY, y))
    if menuOpen and isKeyDown(1) then
        local mx, my = getCursorPos()
        if not drag and mx >= x and mx <= x + width and my >= y and my <= y + height then
            drag = {dx = mx - x, dy = my - y, x = x, y = y}
        end
        if drag then
            x = math.max(margin, math.min(maxX, mx - drag.dx))
            y = math.max(margin, math.min(maxY, my - drag.dy))
            drag.moved = drag.moved or x ~= drag.x or y ~= drag.y
            drag.x, drag.y = x, y
        end
    elseif drag then
        x, y = drag.x, drag.y
        finishDrag()
    end

    local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoResize +
        imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoSavedSettings +
        imgui.WindowFlags.NoBackground + imgui.WindowFlags.NoFocusOnAppearing +
        imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
    imgui.SetNextWindowPos(imgui.ImVec2(x, y), imgui.Cond.Always)
    imgui.SetNextWindowSize(imgui.ImVec2(width, height), imgui.Cond.Always)
    local opened = AFH_UI.Components.Begin('##AFH_REMINDER_HUD', nil, flags)
    if opened then
        local pushedFont = font and pcall(imgui.PushFont, font)
        imgui.SetWindowFontScale(scale)
        local alpha = math.max(0.1, math.min(1, tonumber(cfg.settings.alpha) or 0.78))
        local drawList = imgui.GetWindowDrawList()
        local V2 = theme.v2
        local right, bottom = x + width, y + height
        local radius = theme.window_radius
        local windowColor = theme.col(theme.P.window, theme.hud_fill(0.985) * alpha)
        drawList:AddRectFilled(V2(x, y + 2 * S), V2(right, bottom + 2 * S),
            imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 0.20 * alpha)), radius)
        pcall(theme.blur_window, x, y, width, height, alpha, radius, nil, 0xD2D2D2)
        drawList:AddRectFilled(V2(x, y), V2(right, bottom), windowColor, radius)
        drawList:AddRect(V2(x, y), V2(right, bottom),
            theme.col(theme.P.border, 0.88 * alpha), radius, theme.RC, 1)
        theme.glass_layer(drawList, x, y, width, height, alpha, 0)
        theme.draw_jopa_border(drawList, x, y, width, height, alpha, nil,
            false, 'ReminderHUD##Anti-Farm Helper', radius)

        local title = utf8('НАПОМИНАНИЯ')
        drawList:AddText(V2(x + padding, y + padding * 0.65),
            theme.col(theme.P.muted, 0.96), title)
        local rowY = y + padding + headerHeight
        if #rows == 0 then
            drawList:AddText(V2(x + padding, rowY),
                theme.col(theme.P.muted), utf8('Нет активных событий'))
        else
            for _, row in ipairs(rows) do
                local nameColor, timeColor = colors(row)
                local name = utf8(row.name or '')
                local time = utf8(row.time or '')
                local nextText = row.nextText and utf8(' ' .. row.nextText) or nil
                local rightWidth = imgui.CalcTextSize(time).x
                if nextText then rightWidth = rightWidth + imgui.CalcTextSize(nextText).x end
                name = theme.fit_text(name,
                    math.max(24 * S, width - padding * 2 - rightWidth - 8 * S))
                drawList:AddText(V2(x + padding, rowY),
                    imgui.GetColorU32Vec4(nameColor), name)
                drawList:AddText(V2(right - padding - rightWidth, rowY),
                    imgui.GetColorU32Vec4(timeColor), time)
                if nextText then
                    drawList:AddText(V2(right - padding - imgui.CalcTextSize(nextText).x, rowY),
                        theme.col(theme.P.muted), nextText)
                end
                rowY = rowY + rowHeight
            end
        end
        imgui.SetWindowFontScale(1)
        if pushedFont then pcall(imgui.PopFont) end
    end
    AFH_UI.Components.End()
end

function UI.init(reminder, context)
    R, host = reminder, context
    controls = {flag = imgui.new.bool(), number = imgui.new.float(), integer = imgui.new.int(),
        customName = imgui.new.char[193](), customMinutes = imgui.new.char[16]('60')}
    imgui.OnFrame(function()
        local visible = R and host.spawned() and not isGamePaused() and bool(R.cfg.hud.visible, true)
        if not visible then finishDrag() end
        return visible
    end, drawHud)
end

local function checkbox(label, group, key, default, invert)
    local value = bool(group[key], default)
    controls.flag[0] = value
    if invert then controls.flag[0] = not value end
    if AFH_UI.Components.Checkbox(utf8(label), controls.flag) then
        group[key] = controls.flag[0]
        if invert then group[key] = not controls.flag[0] end
        R.save()
    end
end

local function slider(label, key, low, high, integer)
    local value = integer and controls.integer or controls.number
    value[0] = tonumber(R.cfg.settings[key]) or low
    local changed
    if integer then changed = AFH_UI.Components.SliderInt(utf8(label), value, low, high)
    else changed = AFH_UI.Components.SliderFloat(utf8(label), value, low, high, '%.2f') end
    if changed then R.cfg.settings[key] = value[0] R.save() end
end

function UI.drawTab()
    if not R then return end
    local cfg = R.cfg
    if imgui.BeginChild('##AFH_REMINDER_SETTINGS', imgui.ImVec2(0, 0), true) then
        imgui.TextDisabled(utf8'ОТОБРАЖЕНИЕ HUD')
        checkbox('Показывать HUD напоминалки', cfg.hud, 'visible', true)
        imgui.SameLine()
        if AFH_UI.Components.Button(utf8'Сбросить позицию HUD') then
            drag = nil
            R.setPosition(-1, 10)
        end

        imgui.Separator()
        imgui.TextDisabled(utf8'МОИ НАПОМИНАНИЯ')
        AFH_UI.Components.InputTextWithHint('##AFH_REMINDER_NAME', utf8'Имя напоминания', controls.customName, 193)
        AFH_UI.Components.InputTextWithHint('##AFH_REMINDER_MINUTES', utf8'Время в минутах', controls.customMinutes, 16)
        if AFH_UI.Components.Button(utf8'Создать напоминание') then
            local converted, name = pcall(function()
                return encoding.UTF8:decode(ffi.string(controls.customName), 'CP1251')
            end)
            local ok, err
            if converted then ok, err = R.createReminder(name, ffi.string(controls.customMinutes))
            else err = 'Не удалось прочитать имя напоминания.' end
            customError = not ok and err or nil
            if ok then ffi.fill(controls.customName, 193) end
        end
        if customError then imgui.TextWrapped('%s', utf8(customError)) end
        imgui.TextWrapped('%s', utf8('Напоминание сохраняется после перезахода и остаётся в HUD до удаления. Имя до 48 символов, время от 1 до 525600 минут.'))
        for _, item in ipairs(R.customReminders()) do
            local seconds = math.max(0, item.deadline - os.time())
            imgui.TextWrapped('%s', utf8(item.name .. ' - ' .. (seconds <= 0 and 'Время наступило' or R.format(seconds))))
            if AFH_UI.Components.Button(utf8('Удалить##AFH_REMINDER_' .. item.id)) then
                local ok, err = R.removeReminder(item.id)
                customError = not ok and err or nil
            end
        end

        imgui.Separator()
        imgui.TextDisabled(utf8'СОБЫТИЯ И ТАЙМЕРЫ')
        imgui.Columns(2, '##AFH_REMINDER_EVENTS', false)
        for _, event in ipairs(events) do
            checkbox(event[2], cfg.hide, event[1], false, true)
            imgui.NextColumn()
        end
        imgui.Columns(1)

        imgui.Separator()
        imgui.TextDisabled(utf8'ВИД И УВЕДОМЛЕНИЯ')
        slider('Масштаб HUD', 'scale', 0.5, 2, false)
        slider('Плотность фона', 'alpha', 0.1, 1, false)
        slider('Напоминать за минут', 'alert_mins', 1, 60, true)
        controls.flag[0] = cfg.settings.sort == 'time'
        if AFH_UI.Components.Checkbox(utf8'Сортировать по времени', controls.flag) then
            cfg.settings.sort = controls.flag[0] and 'time' or 'default'
            R.save()
        end
        checkbox('Скрывать события дальше 5 часов', cfg.settings, 'hide_distant', true)
        checkbox('Показывать время следующего сеанса', cfg.settings, 'show_next', true)

        imgui.Separator()
        imgui.TextDisabled(utf8'БОЙ ЗА ЗАВОД')
        imgui.Text(utf8(R.bonus() and 'Сегодня действует бонус' or 'Сегодня бонуса нет'))
        if AFH_UI.Components.Button(utf8'Переключить бонус завода') then
            R.toggleBonus()
        end

        imgui.Separator()
        imgui.TextWrapped('%s', utf8('/rem - показать или скрыть HUD; /rem help - открыть эту вкладку; /rem check ID - проверить событие. Перетащите HUD мышью при открытом меню Anti-Farm.'))
        imgui.TextWrapped('%s', utf8('ID событий: mask, theft, miraj, sobir, lottery, cont, svalka, zavod, priton, vyshki, guram.'))
    end
    imgui.EndChild()
end

return UI

end,
}
-- AFH addon complete
