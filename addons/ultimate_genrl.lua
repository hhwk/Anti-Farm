-- AFH addon ultimate_genrl
-- AFH_ADDON_VERSION: 1.1.0
-- Adapted from ULTIMATE GENRL 1.3.2 by lay3r, https://www.blast.hk/threads/53959/
return {
    ['lib.afh_ultimate_genrl'] = function()
local imgui = require 'lib.afh_ui_compat'
local ui = require('lib.afh_ui_core').Components
local files = require 'lib.afh_config_io'
local G = {}
local host, u8, root, config, controls, status
local streams, choices, available, pending = {}, {}, {}, {}
local groups = {
    {24,'Deagle'}, {25,'Shotgun'}, {31,'M4'}, {'hit','Hit'}, {'pain','Pain'},
    {22,'9mm'}, {23,'Silenced','Sdpistol'}, {26,'Sawnoff'}, {27,'Combat','Combat-Shotgun'},
    {28,'Uzi'}, {29,'MP5'}, {30,'AK-47'}, {32,'TEC-9'}, {33,'Rifle'}, {34,'Sniper'}
}
local cfg = {
    main = {enable=false, weapon=true, enemyWeapon=true, enemyWeaponDist=70,
        hit=true, pain=true, notifications=true},
    silent = {},
    volume = {weapon=0.8, hit=0.8, pain=0.8},
    sounds = {
        [22] = '9mm.mp3',
        [23] = 'Sdpistol.mp3',
        [24] = 'Deagle.1.mp3',
        [25] = 'Shotgun.1.mp3',
        [26] = 'Sawnoff-Shotgun.mp3',
        [27] = 'Combat-Shotgun.mp3',
        [28] = 'Uzi.mp3',
        [29] = 'MP5.mp3',
        [30] = 'AK-47.mp3',
        [31] = 'M4.1.mp3',
        [32] = 'TEC-9.mp3',
        [33] = 'Rifle.mp3',
        [34] = 'Sniper.mp3',
        hit = 'Hit.1.mp3',
        pain = 'Pain.1.mp3'
    }
}
for id = 22, 34 do cfg.silent[id] = false end
local muted, dirty, lastChange = false, false, 0
local aliases = {}
local function loadAliases()
    if type(getGameDirectory) ~= 'function' then return end
    local f = io.open(getGameDirectory() .. '/core/custom_weapon.txt', 'r')
    if not f then return end
    for line in f:lines() do
        local custom, base = line:match('^%s*(%d+)%s*,%s*%d+%s*,%s*(%d+)')
        custom, base = tonumber(custom), tonumber(base)
        if custom and custom > 46 and cfg.sounds[base] then aliases[custom] = base end
    end
    f:close()
end

function G.soundInfo(id)
    local key = aliases[id] or id
    return cfg.sounds[key], cfg.silent[key], available[cfg.sounds[key]] and muted and cfg.main.weapon and cfg.volume.weapon > 0
end

local function openFolder()
    local folder = root:gsub('/', '\\'):gsub('\\+$', '')
    if not doesDirectoryExist(folder) then createDirectory(folder) end
    assert(doesDirectoryExist(folder))
    local ffi = require 'ffi'
    ffi.cdef[[intptr_t __stdcall ShellExecuteA(void *, const char *, const char *, const char *, const char *, int);]]
    local shell = ffi.load('shell32')
    assert(tonumber(shell.ShellExecuteA(nil, 'open', folder, nil, nil, 1)) > 32)
end

local function readConfig(path)
    local f = io.open(path, 'r')
    if not f then return false end
    local section
    for line in f:lines() do
        local name = line:match('^%s*%[(%w+)%]')
        if name then
            section = cfg[name]
        elseif section then
            local k, v = line:match('^%s*(%w+)%s*=%s*(.-)%s*$')
            k = tonumber(k) or k
            local old = section[k]
            if type(old) == 'boolean' and (v == 'true' or v == 'false') then
                section[k] = v == 'true'
            elseif type(old) == 'number' and tonumber(v) then
                local n = tonumber(v)
                section[k] = k == 'enemyWeaponDist' and math.floor(math.max(0, math.min(100,n)))
                    or math.max(0, math.min(1,n))
            elseif type(old) == 'string' and #v <= 120 and not v:find('[/\\:%c]') then
                section[k] = v
            end
        end
    end
    f:close()
    return true
end

local function save()
    dirty = false
    if not files.saveIni(config, cfg) then status = 'Не удалось сохранить настройки Ultimate Genrl.' end
end

local function scan()
    available, choices, status = {}, {}, nil
    for _, pair in ipairs(groups) do choices[pair[1]] = {} end
    local ok = pcall(function()
        for name in require('lfs').dir(root) do
            local lower = name:lower()
            if (lower:match('%.mp3$') or lower:match('%.wav$')) and #name <= 120 and not name:find('[%c/\\:]') then
                available[name] = true
                for _, pair in ipairs(groups) do
                    if lower:find((pair[3] or pair[2]):lower(), 1, true) then
                        table.insert(choices[pair[1]], name)
                    end
                end
            end
        end
    end)
    if not ok or not next(available) then
        status = 'Нет звуков. Проверьте resource/ugenrl и библиотеку lfs.'
        return false
    end
    for _, pair in ipairs(groups) do
        local key, list = pair[1], choices[pair[1]]
        table.sort(list, function(a,b)
            local x,y = tonumber(a:match('%.(%d+)%.')), tonumber(b:match('%.(%d+)%.'))
            if (x or 0) ~= (y or 0) then return (x or 0) < (y or 0) end
            return a < b
        end)
        if not available[cfg.sounds[key]] and list[1] then cfg.sounds[key] = list[1] end
    end
    return true
end

local function release(i)
    local stream = table.remove(streams, i)
    pcall(setAudioStreamState, stream, 0)
    pcall(releaseAudioStream, stream)
end
local function cleanup(all)
    for i = #streams, 1, -1 do
        local ok, state = pcall(getAudioStreamState, streams[i])
        if all or not ok or state ~= 1 then release(i) end
    end
end
local function play(key, ped, preview)
    key = aliases[key] or key
    if not preview and cfg.silent[key] then return end
    local name = cfg.sounds[key]
    local volume = cfg.volume[key] or cfg.volume.weapon
    if not available[name] or volume <= 0 or #streams >= 32 then return end
    local ok, stream = pcall(ped and load3dAudioStream or loadAudioStream, root .. name)
    if not ok or not stream or stream == 0 then return end
    streams[#streams+1] = stream
    local started = pcall(function()
        if ped then setPlay3dAudioStreamAtChar(stream, ped) end
        setAudioStreamVolume(stream, volume)
        setAudioStreamState(stream, 1)
    end)
    if not started then release(#streams) end
end

-- Original Windows GTA SA audio switch. Never replace an unexpected instruction.
local ownsPatch = false
local function mute(enable)
    if muted == enable and ownsPatch == enable then return true end
    local address = 0x507750
    local ok, err = pcall(function()
        if enable then
            assert(not muted and not ownsPatch and readMemory(address, 1, true) == 0x56, 'audio conflict')
            writeMemory(address, 1, 0xC3, true)
            ownsPatch = true
            assert(readMemory(address, 1, true) == 0xC3, 'audio write failed')
            muted = true
            callFunction(0x507430, 0, 0)
            local bs = raknetNewBitStream()
            pcall(raknetEmulRpcReceiveBitStream, 42, bs)
            raknetDeleteBitStream(bs)
        else
            if ownsPatch then
                local byte = readMemory(address, 1, true)
                if byte == 0xC3 then writeMemory(address, 1, 0x56, true) end
                assert(readMemory(address, 1, true) == 0x56, 'audio restore failed')
                ownsPatch = false
            end
            if muted then callFunction(0x507440, 0, 0) end
            muted = false
        end
    end)
    if not ok then
        if enable and (muted or ownsPatch) then mute(false) end
        status = 'Не удалось переключить звук GTA. Проверьте версию игры и другие звуковые моды.'
        print('[Ultimate Genrl] ' .. tostring(err))
    end
    cfg.main.enable = muted
    return ok
end

local function toggle(value)
    status = nil
    if value and not scan() then return end
    if not mute(value) then return end
    cfg.main.enable = value
    if not value then cleanup(true); pending = {} end
    save()
    if cfg.main.notifications then
        sampAddChatMessage('[Ultimate Genrl] ' .. (value and 'Включён.' or 'Выключен.'), -1)
    end
end

function G.damage(kind, weapon)
    if not muted or not cfg.main[kind] then return end
    local now = getGameTimer()
    if now < (pending[kind] or 0) then return end
    pending[kind] = now + ((weapon == 9 and 200) or (weapon == 37 and 900) or 0)
    pending[kind .. 'Play'] = true
end
function G.enabled() return muted end
function G.tick()
    if dirty and getGameTimer() - lastChange >= 350 then save() end
    if #streams > 0 then cleanup(false) end
    if not host.spawned() then return end
    if isKeyDown(18) and isKeyJustPressed(85) and not host.busy() then
        toggle(not muted)
        if status then sampAddChatMessage('[Ultimate Genrl] ' .. status, -1) end
    end
    if not muted then return end
    if pending.hitPlay then play('hit'); pending.hitPlay = nil end
    if pending.painPlay then play('pain'); pending.painPlay = nil end
    if not cfg.main.weapon then return end
    if isCharShooting(PLAYER_PED) then play(getCurrentCharWeapon(PLAYER_PED)) end
    if cfg.main.enemyWeapon and cfg.main.enemyWeaponDist > 0 then
        local x,y,z = getCharCoordinates(PLAYER_PED)
        repeat
            local found, ped = findAllRandomCharsInSphere(x,y,z,cfg.main.enemyWeaponDist,true,true)
            if found and ped ~= PLAYER_PED and doesCharExist(ped) and isCharShooting(ped) then
                play(getCurrentCharWeapon(ped), ped)
            end
        until not found
    end
end
function G.destroy()
    if muted or ownsPatch then mute(false) end
    cleanup(true)
    if dirty then save() end
end

local function checkbox(key,label)
    controls.flag[0] = cfg.main[key]
    if ui.Checkbox(u8(label), controls.flag) then
        if key == 'enable' then toggle(controls.flag[0])
        else cfg.main[key] = controls.flag[0]; save() end
    end
end
local function volume(key,label)
    controls.volume[0] = cfg.volume[key] * 100
    if ui.SliderFloat(u8(label), controls.volume, 0, 100, '%.0f%%') then
        cfg.volume[key] = controls.volume[0] / 100
        dirty, lastChange = true, getGameTimer()
    end
end
function G.drawTab()
    if imgui.BeginChild('##AFH_GENRL', imgui.ImVec2(0,0), true) then
        checkbox('enable', 'Включить Ultimate Genrl')
        imgui.SameLine()
        imgui.TextDisabled('Alt + U   /ugs')
        imgui.TextWrapped('%s', u8('Заменяет звуки игры выбранными эффектами. При отключении вернётся обычный звук GTA.'))
        if status then imgui.TextWrapped('%s', u8(status)) end
        imgui.Separator()
        checkbox('weapon','Мои выстрелы')
        if cfg.main.weapon then
            imgui.SameLine()
            checkbox('enemyWeapon','Выстрелы других игроков')
            if cfg.main.enemyWeapon then
                controls.distance[0] = cfg.main.enemyWeaponDist
                if ui.SliderInt(u8('Дальность'), controls.distance, 0, 100, u8('%d м')) then
                    cfg.main.enemyWeaponDist = controls.distance[0]
                    dirty, lastChange = true, getGameTimer()
                end
            end
        end
        checkbox('hit','Попадание')
        imgui.SameLine()
        checkbox('pain','Получение урона')
        imgui.SameLine()
        checkbox('notifications','Уведомления')
        imgui.Separator()
        imgui.TextDisabled(u8('ГРОМКОСТЬ'))
        volume('weapon','Выстрелы')
        volume('hit','Попадание##volume')
        volume('pain','Урон##volume')
        imgui.Separator()
        imgui.TextDisabled(u8('ЗВУКИ'))
        if ui.Button(u8('Открыть папку звуков')) then
            local ok = pcall(openFolder)
            if not ok then status = 'Не удалось открыть папку resource/ugenrl.' end
        end
        imgui.SameLine()
        if ui.Button(u8('Обновить список звуков')) then
            if not scan() and muted then
                mute(false)
                cfg.main.enable = muted
                cleanup(true)
                save()
            end
        end
        for _, pair in ipairs(groups) do
            local key, label = pair[1], pair[2]
            imgui.PushIDStr(label)
            local silent = cfg.silent[key]
            local off = u8('Отключить звук')
            if ui.BeginCombo('##sound', silent and off or u8(cfg.sounds[key])) then
                if silent ~= nil and ui.Selectable(off, silent) then
                    cfg.silent[key] = true
                    save()
                end
                for _, name in ipairs(choices[key]) do
                    if ui.Selectable(u8(name), not silent and cfg.sounds[key] == name) then
                        if silent ~= nil then cfg.silent[key] = false end
                        cfg.sounds[key] = name
                        play(key, nil, true)
                        save()
                    end
                end
                imgui.EndCombo()
            end
            imgui.SameLine()
            if ui.Button(u8('Слушать')) then play(key, nil, true) end
            imgui.SameLine()
            imgui.TextUnformatted(label)
            imgui.PopID()
        end
    end
    imgui.EndChild()
end

function G.init(context)
    host, u8 = context, context.utf8
    loadAliases()
    root = getWorkingDirectory() .. '/resource/ugenrl/'
    config = getWorkingDirectory() .. '/config/AFHUltimateGenrl.ini'
    if not readConfig(config) then readConfig(getWorkingDirectory() .. '/config/ugenrl.ini') end
    controls = {flag=imgui.new.bool(), volume=imgui.new.float(), distance=imgui.new.int()}
    if not scan() then cfg.main.enable = false
    elseif cfg.main.enable then mute(true) end
end
return G
    end
}
-- AFH addon complete
