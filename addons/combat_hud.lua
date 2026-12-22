-- AFH addon combat_hud
-- AFH_ADDON_VERSION: 1.0.1
return {['lib.afh_combat_hud'] = function()
-- Based on Garou Combat HUD 1.1 by Codex.
local M, host = {}, nil
local imgui = require "mimgui"
local nextTick, refreshedAt, ammoReady, vitalsReady = 0, 0, false, false
local vitalsCfg = {enabled = true, x = 0, y = 0}
local enabled = true
local aimOnly = false
local customWeapons = {}
local offsetX, offsetY = 0, -32

local function now()
    return type(getGameTimer)=='function' and getGameTimer() or os.clock()*1000
end

local function cefEval(code)
    local text = '(() => {' .. code .. '})();'
    if #text > 65535 then return false end
    local bs
    local ok = pcall(function()
        bs = raknetNewBitStream()
        assert(bs and bs ~= 0)
        -- Arizona CEF incoming packet 220 / 17, browser 0, uncompressed JS.
        raknetBitStreamWriteInt8(bs, 17)
        raknetBitStreamWriteInt32(bs, 0)
        raknetBitStreamWriteInt16(bs, #text)
        raknetBitStreamWriteInt8(bs, 0)
        raknetBitStreamWriteString(bs, text)
        raknetEmulPacketReceiveBitStream(220, bs)
    end)
    if bs and bs ~= 0 then pcall(raknetDeleteBitStream, bs) end
    return ok
end

local function newOverlay(id, kind)
    local key = string.format('%q', id)
    local lastFrame
    local setup = 'const key=' .. key .. ', kind=' .. string.format('%q', kind) .. ';' .. [=[
const host=document.body;
if(!host)return;
const previous=window[key];
if(previous && previous.timer)clearInterval(previous.timer);
let canvas=document.getElementById(key+'Canvas');
if(!canvas){
    canvas=document.createElement('canvas');
    canvas.id=key+'Canvas';
    canvas.style.cssText='position:fixed;left:0;top:0;width:100vw;height:100vh;pointer-events:none;z-index:-1';
    host.insertBefore(canvas,host.firstChild);
}
const g=window[key]={canvas:canvas};
g.render=(f)=>{
    const c=g.canvas,d=c.getContext('2d');
    if(c.width!==f.width || c.height!==f.height){c.width=f.width;c.height=f.height;}
    d.clearRect(0,0,c.width,c.height);
    if(!f.visible)return;
    d.font='bold 12px Tahoma,Arial,sans-serif';
    d.textBaseline='top';d.textAlign='left';
    d.lineWidth=3;d.lineJoin='round';d.strokeStyle='#080808';
    const write=(value,x,y,color)=>{
        d.strokeText(value,x,y);
        d.fillStyle=color;d.fillText(value,x,y);
    };
    if(kind==='vitals'){
        const hp=String(f.health),ap=String(f.armour);
        const width=Math.max(d.measureText(hp).width,d.measureText(ap).width);
        const x=f.x-width/2;
        if(x<0 || x+width>c.width || f.y<12 || f.y+12>c.height)return;
        write(ap,f.x-d.measureText(ap).width/2,f.y-12,'#3399ff');
        write(hp,f.x-d.measureText(hp).width/2,f.y,'#ff3333');
    }else{
        const prefix=f.prefix||'',tail=f.tail||'';
        const width=d.measureText(prefix+tail).width;
        const x=f.x-width/2,y=f.y-12;
        if(x<0 || x+width>c.width || y<0 || y+12>c.height)return;
        write(prefix,x,y,'#ffffff');
        if(tail)write(tail,x+d.measureText(prefix).width,y,'#ff4d4d');
    }
};
]=]
    local overlay = {}
    function overlay.update(frame, refresh)
        local encoded = encodeJson(frame)
        if not refresh and encoded == lastFrame then return true end
        local render = 'if(window[' .. key .. '])window[' .. key .. '].render(' .. encoded .. ');'
        if cefEval((refresh and setup or '') .. render) then
            lastFrame = encoded
            return true
        end
        lastFrame = nil
        return false
    end
    function overlay.destroy()
        cefEval('const g=window[' .. key .. '];if(g){if(g.timer)clearInterval(g.timer);if(g.canvas)g.canvas.remove();}delete window[' .. key .. '];')
    end
    return overlay
end

local ammoOverlay = newOverlay('__garouAmmo', 'ammo')
local vitalsOverlay = newOverlay('__garouVitals', 'vitals')

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) ~= math.huge
end

local function aiming()
    -- IS_BUTTON_PRESSED expects the local pad index (0), not a player handle.
    if type(isButtonPressed) ~= 'function' then return false end
    local ok, pressed = pcall(isButtonPressed, 0, 6)
    return ok and pressed == true
end

local function readActiveClip(weapon, base, total)
    if type(readMemory) ~= 'function' or type(getCharPointer) ~= 'function' then return end
    local ok, clip = pcall(function()
        local ped = getCharPointer(PLAYER_PED)
        if not finite(ped) or ped == 0 then return end
        local slot = readMemory(ped + 0x718, 1, false)
        if slot < 0 or slot > 12 then return end
        local record = ped + 0x5A0 + slot * 0x1C
        local id = readMemory(record, 4, false)
        if id ~= weapon and id ~= base then return end
        if readMemory(record + 0xC, 4, false) ~= total then return end
        return readMemory(record + 0x8, 4, false)
    end)
    if ok and finite(clip) and clip >= 0 and clip <= total then return clip end
end

local function readAmmo()
    local weapon = getCurrentCharWeapon(PLAYER_PED)
    local base = customWeapons[weapon] or weapon
    if not finite(base) or base < 22 or base > 38 then return weapon, base end
    local total
    -- The real slot holds the count even when the skin has a different weapon ID.
    local slot = base <= 24 and 2 or base <= 27 and 3
        or (base == 28 or base == 29 or base == 32) and 4
        or base <= 31 and 5 or base <= 34 and 6 or 7
    local slotWeapon
    if type(getCharWeaponInSlot) == 'function' then
        local ok, id, ammo = pcall(getCharWeaponInSlot, PLAYER_PED, slot)
        if ok and (id == weapon or id == base) and finite(ammo) and ammo >= 0 then
            slotWeapon, total = id, ammo
        end
    end
    if total == nil then
        local ok, ammo = pcall(getAmmoInCharWeapon, PLAYER_PED, weapon)
        if ok and finite(ammo) and ammo >= 0 then total = ammo end
        -- A zero for an unconfirmed custom ID is ambiguous.
        if weapon ~= base and total == 0 then total = nil end
    end
    if total == nil then return weapon, base end
    total = math.floor(total)
    local clip
    if type(getAmmoInClip) == 'function' then
        local success, available, value = pcall(getAmmoInClip, PLAYER_PED, slotWeapon or weapon)
        if success and value == nil and finite(available) then value = available end
        if success and available and finite(value) and value >= 0 and value <= total then clip = math.floor(value) end
    end
    if clip == nil then clip = readActiveClip(weapon, base, total) end
    return weapon, base, total, clip
end

local function message(text)
    sampAddChatMessage('[Garou Ammo] ' .. text, 0xDDDDDD)
end

local function saveAmmo()
    local f=io.open(getWorkingDirectory() .. '/config/GarouAmmo.ini','w')
    if not f then message('Не удалось сохранить настройки.'); return end
    local ok=f:write(tostring(enabled),' ',tostring(aimOnly),' ',offsetX,' ',offsetY,'\n')
    local closed=f:close()
    if not ok or not closed then message('Не удалось сохранить настройки.') end
end

local function loadAmmo()
    local f=io.open(getWorkingDirectory() .. '/config/GarouAmmo.ini','r')
    if not f then return end
    local a,b,x,y=f:read('*a'):match('^(%a+)%s+(%a+)%s+([+-]?%d+)%s+([+-]?%d+)')
    f:close()
    if a and (a=='true' or a=='false') and (b=='true' or b=='false') then
        enabled,aimOnly=a=='true',b=='true'
        offsetX,offsetY=math.max(-1000,math.min(1000,tonumber(x))),math.max(-1000,math.min(1000,tonumber(y)))
    end
end

local function ammoCommand(args)
    args = tostring(args or ''):match('^%s*(.-)%s*$')
    if args == '' then
        enabled = not enabled
        message(enabled and 'Счётчик включён.' or 'Счётчик выключен.')
    elseif args == 'help' then
        message('/garouammo — вкл/выкл; /garouammo pos X Y — смещение в пикселях; /garouammo reset — сброс.')
        message('/garouammo aim — только при прицеливании; always — всегда с оружием; status — диагностика.')
    elseif args == 'aim' then
        aimOnly = true
        enabled = true
        message('Показ только при прицеливании.')
    elseif args == 'always' then
        aimOnly = false
        enabled = true
        message('Показ при выбранном огнестрельном оружии.')
    elseif args == 'status' then
        if not doesCharExist(PLAYER_PED) then message('Персонаж ещё не создан.'); return end
        local weapon, base, total, clip = readAmmo()
        message(string.format('weapon=%s base=%s total=%s clip=%s aim=%s enabled=%s mode=%s',
            tostring(weapon), tostring(base), tostring(total), tostring(clip), tostring(aiming()),
            tostring(enabled), aimOnly and 'aim' or 'always'))
    elseif args == 'reset' then
        offsetX, offsetY = 0, -32
        enabled, aimOnly = true, false
        message('Сброшено: счётчик включён, показ с оружием.')
    else
        local x, y = args:match('^pos%s+([+-]?%d+)%s+([+-]?%d+)$')
        x, y = tonumber(x), tonumber(y)
        if x and y and math.abs(x) <= 1000 and math.abs(y) <= 1000 then
            offsetX, offsetY = x, y
            message('Положение изменено до перезапуска скрипта.')
        else
            message('Настройки: /garouammo help')
        end
    end
    saveAmmo()
end

local function ammoFrame()
    local width, height = getScreenResolution()
    local frame={visible=false,width=width,height=height}
    if not enabled or not isSampAvailable() or isPauseMenuActive() or not isPlayerPlaying(PLAYER_HANDLE) then return frame end
    if sampIsChatInputActive() or sampIsDialogActive() or sampIsCursorActive() then return frame end
    if not doesCharExist(PLAYER_PED) or isCharDead(PLAYER_PED) then return frame end
    if aimOnly and not aiming() then return frame end
    local _, weapon, total, clip = readAmmo()
    if not finite(weapon) or weapon < 22 or weapon > 38 then return frame end
    local text = total ~= nil and (tostring(total) .. ' total') or '--'
    local prefix
    if clip ~= nil then
        prefix = string.format('%d-', total - clip)
        text = prefix .. tostring(clip)
    end

    -- Default third-person GTA aim anchor; scoped weapons use screen centre.
    -- Custom crosshair/camera mods may need /garouammo pos X Y.
    local x, y = width * 0.53, height * 0.40
    if weapon == 34 or weapon == 35 or weapon == 36 then
        x, y = width * 0.50, height * 0.50
    end
    x, y = x + offsetX, y + offsetY
    frame.visible, frame.x, frame.y = true, x, y
    if prefix then
        frame.prefix, frame.tail = prefix, tostring(clip)
    else
        frame.prefix, frame.tail = text, ''
    end
    return frame
end

local function vitalsNumber(value, default)
    value = tonumber(value)
    if not value or value ~= value or math.abs(value) == math.huge then return default end
    return value
end

local function vitalsPath()
    return getWorkingDirectory() .. '\\config\\GarouVitals.ini'
end

local function loadVitals()
    local file = io.open(vitalsPath(), 'r')
    if not file then return end
    local section
    for line in file:lines() do
        section = line:match('^%s*%[([^%]]+)%]%s*$') or section
        if section == 'vitals' then
            local key, value = line:match('^%s*(%w+)%s*=%s*(.-)%s*$')
            if key == 'enabled' then
                vitalsCfg.enabled = value:lower() ~= 'false'
            elseif key == 'x' or key == 'y' then
                vitalsCfg[key] = math.max(-1000, math.min(1000, vitalsNumber(value, 0)))
            end
        end
    end
    file:close()
end

local function saveVitals()
    local ok, result = pcall(function()
        local dir = getWorkingDirectory() .. '\\config'
        if not doesDirectoryExist(dir) then createDirectory(dir) end
        local file = io.open(vitalsPath(), 'w')
        if not file then return false end
        local written = file:write('[vitals]\nenabled=', tostring(vitalsCfg.enabled), '\nx=', tostring(vitalsCfg.x), '\ny=', tostring(vitalsCfg.y), '\n')
        local closed = file:close()
        return written and closed
    end)
    if not ok or not result then sampAddChatMessage('[Garou Vitals] Settings could not be saved.', -1) end
end

local function vitalsCommand(args)
    args = tostring(args or ''):match('^%s*(.-)%s*$')
    if args == '' then vitalsCfg.enabled = not vitalsCfg.enabled
    elseif args == 'reset' then vitalsCfg = {enabled = true, x = 0, y = 0}
    else
        local x, y = args:match('^pos%s+([+-]?%d+)%s+([+-]?%d+)$')
        x, y = vitalsNumber(x), vitalsNumber(y)
        if not x or not y or math.abs(x) > 1000 or math.abs(y) > 1000 then
            sampAddChatMessage('[Garou Vitals] /garouvitals | /garouvitals pos X Y | /garouvitals reset', -1)
            return
        end
        vitalsCfg.x, vitalsCfg.y = x, y
    end
    saveVitals()
    sampAddChatMessage('[Garou Vitals] ' .. (vitalsCfg.enabled and 'ON' or 'OFF'), -1)
end

local function vitalsFrame()
    local width, height = getScreenResolution()
    local frame = {visible=false,width=width,height=height}
    if not vitalsCfg.enabled or not isSampAvailable() or isPauseMenuActive() then return frame end
    if not isPlayerPlaying(PLAYER_HANDLE) or not doesCharExist(PLAYER_PED) then return frame end
    if isCharDead(PLAYER_PED) or not isCharOnScreen(PLAYER_PED) then return frame end
    if sampIsScoreboardOpen() or sampIsDialogActive() or sampIsCursorActive() then return frame end
    -- Ped origin is at the pelvis; follow it through the world-to-screen projection.
    local x, y, z = getCharCoordinates(PLAYER_PED)
    if not isPointOnScreen(x, y, z, 0.1) then return frame end
    local sx, sy = convert3DCoordsToScreen(x, y, z)
    sx, sy = vitalsNumber(sx), vitalsNumber(sy)
    if not sx or not sy then return frame end
    sx, sy = sx + vitalsCfg.x, sy + vitalsCfg.y
    local health = math.max(0, math.floor(vitalsNumber(getCharHealth(PLAYER_PED), 0)))
    local armour = math.max(0, math.floor(vitalsNumber(getCharArmour(PLAYER_PED), 0)))
    if sx<0 or sx>width or sy<12 or sy+12>height then return frame end
    frame.visible, frame.x, frame.y = true, math.floor(sx+0.5), math.floor(sy+0.5)
    frame.health, frame.armour = health, armour
    return frame
end

function M.init(context)
    host=context
    local file = io.open(getGameDirectory() .. '\\core\\custom_weapon.txt', 'r')
    if file then
        for line in file:lines() do
            local custom, base = line:match('^%s*(%d+)%s*,%s*%d+%s*,%s*(%d+)')
            custom, base = tonumber(custom), tonumber(base)
            if custom and custom > 46 and base and base >= 0 and base <= 46 then customWeapons[custom] = base end
        end
        file:close()
    end
    pcall(loadVitals)
    pcall(loadAmmo)
    sampRegisterChatCommand('garouammo', ammoCommand)
    sampRegisterChatCommand('garouvitals', vitalsCommand)
end

function M.tick()
    local t=now()
    if t<nextTick and nextTick-t<1000 then return end
    nextTick=t+75
    local refresh=t-refreshedAt>=3000 or t<refreshedAt
    if refresh then refreshedAt=t end
    local function frame(fn)
        if host.spawned() then return fn() end
        local w,h=getScreenResolution()
        return {visible=false,width=w,height=h}
    end
    ammoReady=ammoOverlay.update(frame(ammoFrame),refresh or not ammoReady)
    vitalsReady=vitalsOverlay.update(frame(vitalsFrame),refresh or not vitalsReady)
end

function M.destroy()
    pcall(ammoOverlay.destroy)
    pcall(vitalsOverlay.destroy)
end

function M.isEnabled()
    return enabled or vitalsCfg.enabled
end

function M.setEnabled(value)
    value=not not value
    enabled=value
    vitalsCfg.enabled=value
    saveAmmo()
    saveVitals()
end

function M.drawSettings()
    local ui=host.ui
    local function toggle(label,value,change)
        local v=imgui.new.bool(value)
        if ui.Checkbox(host.utf8(label),v) then change(v[0]) end
    end
    local function offset(label,value,change)
        local v=imgui.new.int(value)
        if imgui.SliderInt(host.utf8(label),v,-1000,1000) then change(v[0]) end
    end
    imgui.TextUnformatted(host.utf8('ХП и броня персонажа'))
    toggle('Показывать ХП и броню',vitalsCfg.enabled,function(v) vitalsCfg.enabled=v; saveVitals() end)
    offset('Смещение X##vitals',vitalsCfg.x,function(v) vitalsCfg.x=v; saveVitals() end)
    offset('Смещение Y##vitals',vitalsCfg.y,function(v) vitalsCfg.y=v; saveVitals() end)
    if ui.Button(host.utf8('Сбросить##vitals')) then vitalsCommand('reset') end
    imgui.Separator()
    imgui.TextUnformatted(host.utf8('Патроны над прицелом'))
    toggle('Показывать патроны',enabled,function(v) enabled=v; saveAmmo() end)
    toggle('Только при прицеливании',aimOnly,function(v) aimOnly=v; saveAmmo() end)
    offset('Смещение X##ammo',offsetX,function(v) offsetX=v; saveAmmo() end)
    offset('Смещение Y##ammo',offsetY,function(v) offsetY=v; saveAmmo() end)
    if ui.Button(host.utf8('Сбросить##ammo')) then ammoCommand('reset') end
end

return M
end}
-- AFH addon complete
