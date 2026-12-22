-- AFH addon taxi_helper
-- AFH_ADDON_VERSION: 1.1.6
return {['lib.afh_taxi_helper'] = function()
-- Based on ArizonaTaxiTracker 1.4.0 by user, Codex, Cruel.
require 'lib.moonloader'
local M, host = {}, nil
local imgui = require 'mimgui'
local encoding = require 'encoding'
local ffi = require 'ffi'
local lfs = require 'lfs'
encoding.default = 'CP1251'
local u8 = encoding.UTF8
pcall(ffi.cdef, 'unsigned long __stdcall GetTickCount(void);')

local folder = getWorkingDirectory() .. '\\config\\ArizonaTaxiTracker'
local function dayKey(t) return math.floor((t - 7200) / 86400) end -- 05:00 Moscow (UTC+3)
local function mskDate(format,t) return os.date('!'..format,t+10800) end
local function newSession(now, generation, prior, working)
    prior = prior or {}
    return {generation=generation or 0, started=now, day=dayKey(now), session_id=generation or 0,
        gross=0, sa=0, vc=0, unknown=0, trips=0, seconds=0, last=0, last_currency=0,
        chests=0, coins=0, tips=0, rewards_known=1, rate_seconds=0,
        x=prior.x or 30, y=prior.y or 260, visible=working and 1 or (prior.visible or 0), was_active=working and 1 or 0}
end
local data = newSession(os.time(),0)
local fields={'generation','started','gross','trips','seconds','last','x','y','visible','was_active','rate_seconds',
    'day','session_id','sa','vc','unknown','last_currency','chests','coins','tips','rewards_known'}
local active,ready,storageError=false,false,false
local function defaultHud()
    return {scale=1,opacity=0.98,border=1,rate=1,last=1,time=1,chests=1,coins=1,tips=1}
end
local hud=defaultHud()
local hudOpen,hudError=false,false
local hudNumber,hudFlag=imgui.new.float(0),imgui.new.bool(false)
local lastTick,lastWall,lastSave,resetUntil=nil,nil,0,0
local drag,nextTick=nil,0
local history,historyError,skippedArchives={},nil,0
local pending,recent,lastDelivery={}, {}, nil

local function clock() return tonumber(ffi.C.GetTickCount())/1000 end
local function delta(now, before) local n=now-before; return n<0 and n+4294967.296 or n end
local function chat(text,color) sampAddChatMessage('[Taxi Helper] '..text,color or 0xFFFFCC00) end
local function checksum(s)
    local n=0
    for i=1,#s do n=(n*33+s:byte(i))%2147483647 end
    return n
end
local function encode(t)
    local lines={'version=5\n'}
    for _,key in ipairs(fields) do lines[#lines+1]=key..'='..string.format('%.3f',t[key])..'\n' end
    local body=table.concat(lines)
    return body..'checksum='..string.format('%.0f',checksum(body))..'\n'
end
local function decode(raw)
    if not raw then return end
    local body,sum=raw:match('^(.*\n)checksum=(%d+)\n$')
    if not body or checksum(body)~=tonumber(sum) then return end
    local t={}
    for k,v in body:gmatch('([%w_]+)=([^\n]+)\n') do t[k]=tonumber(v) end
    if t.version~=1 and t.version~=2 and t.version~=3 and t.version~=4 and t.version~=5 then return end
    if t.version<4 then
        if not t.started or not t.generation or not t.gross then return end
        if t.version<3 then t.last=0 end
        if t.version==1 then t.rate_seconds=0 end
        t.day,t.session_id=dayKey(t.started),t.generation
        t.sa,t.vc,t.unknown,t.last_currency=0,0,t.gross,0
        t.chests,t.coins,t.tips,t.rewards_known=0,0,0,0
    end
    for _,k in ipairs(fields) do
        local v=t[k]
        if not v or v~=v or math.abs(v)==math.huge or (k~='x' and k~='y' and v<0) then return end
    end
    for _,k in ipairs({'generation','started','day','session_id','gross','trips','last','sa','vc','unknown','last_currency','chests','coins','tips','rewards_known'}) do
        if t[k]%1~=0 then return end
    end
    if t.gross~=t.sa+t.vc+t.unknown or t.last_currency>2 or t.day~=dayKey(t.started) or t.session_id>t.generation then return end
    if (t.visible~=0 and t.visible~=1) or (t.was_active~=0 and t.was_active~=1) or (t.rewards_known~=0 and t.rewards_known~=1) then return end
    -- Prior records without a currency belong to VC; new unknown currencies remain distinct.
    if t.version<5 then
        t.vc,t.unknown=t.vc+t.unknown,0
        if t.last>0 and t.last_currency==0 then t.last_currency=2 end
    end
    return t
end
local function readRaw(path)
    local f=io.open(path,'rb'); if not f then return end
    local raw=f:read(16384); f:close(); return raw
end
local function readState(path) return decode(readRaw(path)) end
local function writeRaw(path, raw)
    local ok, lib=pcall(require,'lib.afh_config_io')
    if ok and type(lib.write)=='function' then return lib.write(path,raw) end
    local f=io.open(path,'wb'); if not f then return false end
    local wrote=f:write(raw); local closed=f:close(); return not not (wrote and closed)
end
local function loadHud()
    hud=defaultHud()
    local raw=readRaw(folder..'\\hud.ini')
    if not raw then return end
    for k,v in raw:gmatch('([%w_]+)=([^\r\n]+)') do
        local n=tonumber(v)
        if hud[k]~=nil and n and n==n and math.abs(n)<math.huge then
            if k=='scale' then hud[k]=math.max(0.65,math.min(1.5,n))
            elseif k=='opacity' then hud[k]=math.max(0,math.min(1,n))
            elseif n==0 or n==1 then hud[k]=n end
        end
    end
end
local function saveHud()
    local rows={'version=1'}
    for _,key in ipairs({'scale','opacity','border','rate','last','time','chests','coins','tips'}) do
        rows[#rows+1]=key..'='..string.format('%.3f',hud[key])
    end
    hudError=not writeRaw(folder..'\\hud.ini',table.concat(rows,'\n')..'\n')
end
local function failStorage()
    if not storageError then chat('Не удалось сохранить статистику. Старые данные не удалены.',0xFFFF6666) end
    storageError=true
    return false
end
local function snapshot(t)
    if storageError then return false end
    local generation=t.generation
    t.generation=generation+1
    local path=folder..(t.generation%2==1 and '\\state-a.ini' or '\\state-b.ini')
    if not writeRaw(path,encode(t)) then t.generation=generation; return failStorage() end
    lastSave=clock(); return true
end
local function save() return snapshot(data) end
local function refreshHistory()
    local rows,skipped,migrationFailed={},0,false
    local ok=pcall(function()
        for name in lfs.dir(folder) do
            if name:match('^session%-%d+%-%d+%.ini$') then
                local record=readState(folder..'\\'..name)
                if record then
                    if record.version<5 and not writeRaw(folder..'\\'..name,encode(record)) then migrationFailed=true end
                    record.filename=name; rows[#rows+1]=record
                else skipped=skipped+1 end
            end
        end
    end)
    if not ok then historyError='Не удалось прочитать папку сессий.'; return end
    table.sort(rows,function(a,b) if a.started==b.started then return a.generation>b.generation end; return a.started>b.started end)
    history,skippedArchives,historyError=rows,skipped,migrationFailed and 'Не удалось сохранить валюту некоторых архивов.' or nil
end
local function nonempty(t)
    return t.trips>0 or t.gross>0 or t.seconds>0 or t.chests>0 or t.coins>0 or t.tips>0
end
local function rotate(now, announce)
    if storageError then return false end
    if nonempty(data) then
        -- A stable filename survives a restart between archiving and installing the new snapshot.
        local path=folder..'\\session-'..string.format('%.0f',data.started)..'-'..string.format('%.0f',data.session_id)..'.ini'
        local previous=readRaw(path)
        if previous then
            local old=decode(previous)
            if not old or old.started~=data.started or old.session_id~=data.session_id then return failStorage() end
        end
        if not previous and not writeRaw(path,encode(data)) then return failStorage() end
    end
    local nextData=newSession(now,data.generation,data,active)
    nextData.session_id=data.generation+1
    if not snapshot(nextData) then return false end
    data=nextData; resetUntil=0
    if not announce then pending,recent,lastDelivery={}, {},nil end
    refreshHistory()
    if announce then chat('Новая сессия. Предыдущая сохранена в историю (граница дня 05:00 МСК).') end
    return true
end
local function advance(now)
    now=now or os.time()
    local tick=clock()
    local elapsed=active and lastTick and delta(tick,lastTick) or 0
    if dayKey(now)>data.day then
        local boundary=(data.day+1)*86400+7200
        local before=lastWall and math.max(0,math.min(elapsed,boundary-lastWall)) or 0
        data.seconds=data.seconds+before
        if rotate(now,true) then
            data.seconds=data.seconds+math.max(0,elapsed-before)
        else data.seconds=data.seconds+math.max(0,elapsed-before) end
    else data.seconds=data.seconds+elapsed end
    lastTick,lastWall=tick,now
end
local function setActive(value,announce)
    advance()
    active=value; data.was_active=value and 1 or 0
    if value then data.visible=1 end
    save()
    if announce then chat(value and 'Учёт времени включён.' or 'Учёт времени на паузе. Сессия сохранена.') end
end
local function number(n)
    local s=string.format('%.0f',math.floor(n+0.5))
    return (s:reverse():gsub('(%d%d%d)','%1.'):reverse():gsub('^%.',''))
end
local function money(n,currency)
    return number(n)..(currency==1 and ' $' or currency==2 and ' VC$' or ' (валюта не определена)')
end
local function duration(s)
    s=math.floor(s); return string.format('%02d:%02d:%02d',math.floor(s/3600),math.floor(s/60)%60,s%60)
end
local function plain(text)
    return tostring(text or ''):gsub('{%x%x%x%x%x%x%x%x}',''):gsub('{%x%x%x%x%x%x}',''):gsub('\160',' '):match('^%s*(.-)%s*$')
end
local function integer(text)
    text=plain(text)
    if text:match('^%d+$') then return #text<=15 and tonumber(text) or nil end
    if not text:match('^%d[%d%., ]*%d$') then return end
    local first,rest=text:match('^(%d+)(.*)$')
    if #first>3 then return end
    local separator=rest:sub(1,1)
    if separator~='.' and separator~=',' and separator~=' ' then return end
    local digits=first
    while #rest>0 do
        if rest:sub(1,1)~=separator then return end
        local group=rest:sub(2,4)
        if not group:match('^%d%d%d$') then return end
        digits=digits..group; rest=rest:sub(5)
    end
    return #digits<=15 and tonumber(digits) or nil
end
local function currencyOf(unit)
    unit=plain(unit):upper():gsub('%s+','')
    if unit=='VC$' or unit=='V$' or unit=='VC' or unit=='$VC' then return 2 end
    if unit=='$' or unit=='SA$' or unit=='$SA' then return 1 end
end
local function payment(text)
    local body=text:match('^%[Такси%]%s*Клиент оплатил:%s*(.+)$')
    if not body then return end
    body=plain((body:match('^([^%(]+)') or body))
    local pre,num,post=body:match('^([^%d%-%+]*)(%d[%d%., ]*)(.*)$')
    if not num then return end
    local n=integer(num); if not n then return end
    pre,post=plain(pre),plain(post)
    local left,right=currencyOf(pre),currencyOf(post)
    local leftGeneric=pre=='' or pre:upper()==':CASH:' or pre=='$'
    local rightGeneric=post=='' or post:upper()==':CASH:' or post=='$'
    if not left and not leftGeneric or not right and not rightGeneric then return end
    if not leftGeneric and not rightGeneric and left~=right then return end
    local named=(not leftGeneric and left) or (not rightGeneric and right)
    local c=named or left or right
    -- A bare dollar sign can be the generic server cash symbol; named SA$/VC$ wins.
    if host and host.currency and not named then
        local ok,serverCurrency=pcall(host.currency)
        if ok and (serverCurrency==1 or serverCurrency==2) then c=serverCurrency end
    end
    return n,c or 0
end
local function addReward(key,n)
    if not n or n<1 or n%1~=0 or n>10000 then return false end
    data[key]=data[key]+n; data.visible=1; save(); return true
end
local function confirmedDelivery()
    lastDelivery=clock()
    for _,r in ipairs(pending) do if delta(lastDelivery,r.at)<=8 then addReward(r.key,r.n) end end
    pending={}
end
function M.onServerMessage(color,text)
    if not ready then return end
    text=plain(text); advance()
    local info=text:gsub('^%[Информация%]%s*',''):gsub('^%[Такси%]%s*','')
    if info:match('^Вы начали работу таксистом%.') then setActive(true,true)
    elseif info=='Вы закончили работу таксистом.' then setActive(false,true)
    elseif info:match('^Вы доставили клиента по имени') then confirmedDelivery()
    else
        local n,c=payment(text)
        if n then
            active=true; data.was_active=1; data.visible=1
            local key=c==1 and 'sa' or c==2 and 'vc' or 'unknown'
            data[key]=data[key]+n; data.gross=data.gross+n; data.last=n; data.last_currency=c
            data.trips=data.trips+1; data.rate_seconds=data.seconds
            confirmedDelivery(); save()
        else
            local chests=info:match('^%+(%d+)%s+[Лл]арцов за выполненный заказ[%.!]?%s*$')
                or info:match('^%+(%d+)%s+[Лл]арца за выполненный заказ[%.!]?%s*$')
                or info:match('^%+(%d+)%s+[Лл]арец за выполненный заказ[%.!]?%s*$')
            if chests then addReward('chests',tonumber(chests))
            elseif text:find('Ваш общий бонус Таксиста:',1,true) then
                local prefix=text:match('^(.-)Ваш общий бонус Таксиста:') or ''
                if not prefix:find('[%w%[%]:]') and not active then setActive(true,false) end
            end
        end
    end
end
function M.onCEF(raw)
    if not ready or type(raw)~='string' or #raw>65536 or not raw:find('damageInformer.initializeDamageInfo',1,true) then return end
    local payload=raw:match('damageInformer%.initializeDamageInfo%s*%(%s*`(.-)`%s*%)') or raw:match('`(%[.-%])`')
    if not payload then return end
    local ok,rows=pcall(decodeJson,payload)
    if not ok or type(rows)~='table' then return end
    advance()
    local at=clock()
    for id,seen in pairs(recent) do if delta(at,seen)>1 then recent[id]=nil end end
    for i=#pending,1,-1 do if delta(at,pending[i].at)>8 then table.remove(pending,i) end end
    local awards,signature={},{}
    for _,item in ipairs(rows) do
        if type(item)=='table' then
            local id,image=tonumber(item.id),tonumber(item.imageId)
            local key=(id==10429 or image==10429) and 'coins' or (id==10428 or image==10428) and 'tips' or nil
            local n=type(item.tag)=='string' and tonumber(item.tag:match('^%s*%+(%d+)%s*$')) or nil
            if key and n and n>=1 and n<=10000 and not (id==10429 and image==10428 or id==10428 and image==10429) then
                awards[#awards+1]={key=key,n=n,at=at}
                signature[#signature+1]=key..':'..n
            end
        end
    end
    -- Duplicate display packets can repeat, but entries within one packet are distinct awards.
    local sig=table.concat(signature,';')
    if sig=='' or (recent[sig] and delta(at,recent[sig])<=0.9) then return end
    recent[sig]=at
    for _,r in ipairs(awards) do
        if lastDelivery and delta(at,lastDelivery)<=8 then addReward(r.key,r.n)
        elseif #pending<100 then pending[#pending+1]=r end
    end
end
function M.disconnect()
    if ready and active then setActive(false,false) end
    pending,recent,lastDelivery={}, {},nil
end
local function command(args)
    local cmd=tostring(args or ''):match('^%s*(.-)%s*$'):lower()
    advance()
    if cmd=='' then data.visible=1-data.visible; drag=nil; save()
    elseif cmd=='resume' then setActive(true,true)
    elseif cmd=='pause' then setActive(false,true)
    elseif cmd=='reset' then resetUntil=os.time()+30; chat('Новая сессия: /taxi reset confirm (30 секунд).')
    elseif cmd=='reset confirm' then
        if resetUntil==0 or os.time()>resetUntil then chat('Сначала введите /taxi reset.'); return end
        if rotate(os.time(),false) then chat('Новая сессия. Предыдущая сохранена в архиве.') end
    elseif cmd=='help' then refreshHistory(); host.open()
    else chat('Неизвестная команда. /taxi help — откроет Доп. функции > Taxi Helper.') end
end
function M.init(context)
    host=context
    if not doesDirectoryExist(folder) then createDirectory(folder) end
    loadHud()
    local a,b=readState(folder..'\\state-a.ini'),readState(folder..'\\state-b.ini')
    if a and (not b or a.generation>=b.generation) then data=a elseif b then data=b
    elseif readRaw(folder..'\\state-a.ini') or readRaw(folder..'\\state-b.ini') then failStorage() end
    lastTick,lastWall,lastSave=clock(),os.time(),clock(); ready=true
    if data.version and data.version<5 and save() then data.version=5 end
    advance(); refreshHistory()
    sampRegisterChatCommand('taxi',command)
    imgui.OnFrame(function() return ready and data.visible==1 and host.spawned() end,M.drawHud)
    chat('Загружен. /taxi help — Доп. функции > Taxi Helper. Новая сессия в 05:00 МСК.')
    if data.was_active==1 then chat('Время на паузе. /taxi resume — продолжить работу.') end
end
function M.tick()
    if not ready then return end
    local t=clock()
    if t>=nextTick or nextTick-t>1 then
        nextTick=t+0.25; advance()
        if active and delta(t,lastSave)>=5 then save() end
    end
    if drag and (not host.menuOpen() or not host.spawned() or data.visible~=1) then drag=nil; save() end
end
function M.destroy()
    if ready then advance(); save(); ready=false end
end

-- The dashboard borrows AFH's dark surface, spacing and typography, with its own yellow accent.
local function gold() return imgui.ImVec4(1,0.78,0.19,1) end
local function yellowStyle()
    local c=imgui.Col
    imgui.PushStyleColor(c.Button,imgui.ImVec4(0.28,0.23,0.10,1))
    imgui.PushStyleColor(c.ButtonHovered,imgui.ImVec4(0.48,0.35,0.12,1))
    imgui.PushStyleColor(c.ButtonActive,imgui.ImVec4(0.62,0.46,0.14,1))
    imgui.PushStyleColor(c.Border,imgui.ImVec4(1,0.78,0.19,0.45))
    imgui.PushStyleColor(c.Separator,imgui.ImVec4(1,0.78,0.19,0.32))
end
local function deleteHistoryRow(name)
    if not name or not name:match('^session%-%d+%-%d+%.ini$') then return end
    for _,row in ipairs(history) do if row.filename==name then
        if not os.remove(folder..'\\'..name) then historyError='Не удалось удалить сессию.' else refreshHistory() end
        return
    end end
end
local deletePending
local function text(s) imgui.TextUnformatted(u8(s)) end
local function accent(s) imgui.TextColored(gold(),u8(s)) end
local function button(s) return imgui.Button(u8(s)) end
local function summary(t)
    -- Archive average uses the entire recorded working time, as in the original tracker.
    local rates={}
    local function addRate(amount,currency)
        if t.seconds<=0 then return end
        local value=amount*60/t.seconds
        rates[#rates+1]=currency==0 and number(value) or money(value,currency)
    end
    if t.sa>0 then accent('Заработок SA: '..money(t.sa,1)); addRate(t.sa,1) end
    if t.vc>0 then accent('Заработок VC: '..money(t.vc,2)); addRate(t.vc,2) end
    if t.unknown>0 then accent('Без валюты: '..number(t.unknown)); addRate(t.unknown,0) end
    if t.sa==0 and t.vc==0 and t.unknown==0 then accent('Заработок: 0'); addRate(0,0) end
    text('Заказы: '..t.trips..'  |  Время: '..duration(t.seconds)..'  |  В минуту: '..(#rates>0 and table.concat(rates,' / ') or '—')..'  |  Ларцы: '..t.chests..'  |  Монеты: '..t.coins..'  |  Чаевые: '..t.tips)
end
local function hudSlider(label,key,low,high)
    hudNumber[0]=hud[key]
    if imgui.SliderFloat(u8(label),hudNumber,low,high,'%.2f') then
        hud[key]=math.max(low,math.min(high,tonumber(hudNumber[0]))); saveHud()
    end
end
local function hudCheckbox(label,key)
    hudFlag[0]=hud[key]==1
    if imgui.Checkbox(u8(label),hudFlag) then hud[key]=hudFlag[0] and 1 or 0; saveHud() end
end
local function drawHudSettings()
    hudSlider('Масштаб HUD', 'scale', 0.65, 1.5)
    hudSlider('Непрозрачность фона', 'opacity', 0, 1)
    hudCheckbox('Рамка', 'border')
    hudCheckbox('Доход в минуту', 'rate')
    hudCheckbox('Последний заказ', 'last')
    hudCheckbox('Время и заказы', 'time')
    hudCheckbox('Ларцы', 'chests')
    hudCheckbox('Монеты таксиста', 'coins')
    hudCheckbox('Чаевые таксиста', 'tips')
    if button('Сбросить позицию HUD') then drag=nil; data.x,data.y=30,260; save() end
    imgui.SameLine(); if button('Настройки по умолчанию') then hud=defaultHud(); saveHud() end
    if hudError then text('Не удалось сохранить настройки HUD.') end
end
function M.drawTab()
    yellowStyle()
    if imgui.BeginChild('##AFH_TaxiTab',imgui.ImVec2(0,0),false) then
        if button(data.visible==1 and 'Скрыть HUD' or 'Показать HUD') then command('') end
        imgui.SameLine(); if button(active and 'Пауза' or 'Продолжить') then setActive(not active,true) end
        imgui.SameLine(); if button('Настройки HUD') then hudOpen=not hudOpen end
        if hudOpen then drawHudSettings(); imgui.Separator() end
        if button('Новая сессия') then command('reset') end
        if resetUntil>0 and os.time()<=resetUntil then
            text('Сохранить текущую сессию в архив?')
            if button('Подтвердить') then command('reset confirm') end
            imgui.SameLine(); if button('Отмена') then resetUntil=0 end
        end
        if storageError then accent('Ошибка записи — исходные данные сохранены.') end
        imgui.Separator(); accent('ИТОГО В АРХИВЕ')
        local total={sa=0,vc=0,unknown=0,trips=0,seconds=0,chests=0,coins=0,tips=0}
        for _,row in ipairs(history) do
            for _,k in ipairs({'sa','vc','unknown','trips','seconds','chests','coins','tips'}) do total[k]=total[k]+row[k] end
        end
        summary(total)
        imgui.Separator(); accent('ИСТОРИЯ СЕССИЙ: '..#history)
        imgui.SameLine(); if button('Обновить список') then refreshHistory() end
        if historyError then text(historyError) end
        if skippedArchives>0 then text('Повреждённых архивов: '..skippedArchives) end
        local removeName
        for _,row in ipairs(history) do
            local id='##taxi_'..row.filename
            accent(mskDate('%d.%m.%Y %H:%M',row.started))
            imgui.SameLine()
            if deletePending==row.filename then
                if button('Подтвердить удаление'..id) then removeName=row.filename; deletePending=nil end
                imgui.SameLine(); if button('Отмена'..id) then deletePending=nil end
            elseif button('Удалить'..id) then deletePending=row.filename end
            summary(row); imgui.Separator()
        end
        if removeName then deleteHistoryRow(removeName) end
        if #history==0 then text('Сохранённых сессий пока нет.') end
    end
    imgui.EndChild(); imgui.PopStyleColor(5)
end
local hudMeasuredWidth=400
function M.drawHud(frame)
    local menuOpen=host.menuOpen(); frame.HideCursor=not menuOpen; frame.LockPlayer=false
    local sw,sh=getScreenResolution(); local T=host.theme
    local currencies={}
    if data.sa>0 then currencies[#currencies+1]={value=data.sa,id=1} end
    if data.vc>0 then currencies[#currencies+1]={value=data.vc,id=2} end
    if data.unknown>0 then currencies[#currencies+1]={value=data.unknown,id=0} end
    if #currencies==0 then currencies[1]={value=0,id=0} end
    local rows={}
    local function add(label,value,highlight)
        rows[#rows+1]={label=u8(label),value=u8(value),highlight=highlight}
    end
    local function hudMoney(n,c) return c==0 and (number(n)..(n>0 and ' (неизв.)' or '')) or money(n,c) end
    for _,value in ipairs(currencies) do
        add('Заработок',hudMoney(value.value,value.id),true)
        if hud.rate==1 then add('В минуту',data.rate_seconds>0 and hudMoney(value.value/(data.rate_seconds/60),value.id) or '—') end
    end
    if hud.last==1 then add('Последний заказ',data.last>0 and hudMoney(data.last,data.last_currency) or '—') end
    if hud.time==1 then add('Время / заказы',duration(data.seconds)..' / '..data.trips) end
    if hud.chests==1 then add('Ларцы',tostring(data.chests)) end
    if hud.coins==1 then add('Монеты таксиста',tostring(data.coins)) end
    if hud.tips==1 then add('Чаевые таксиста',tostring(data.tips)) end
    local title=u8('TAXI HELPER  /  '..(active and 'НА РАБОТЕ' or 'ПАУЗА'))
    local dpi=T and T.dpi() or 1
    local h=48+#rows*21+8
    local S=math.min(dpi*hud.scale,sw/hudMeasuredWidth,sh/h)
    local width,height=math.min(sw,math.ceil(hudMeasuredWidth*S)),math.min(sh,math.ceil(h*S))
    if menuOpen and isKeyDown(1) then
        local mx,my=getCursorPos()
        if not drag and mx>=data.x and mx<=data.x+width and my>=data.y and my<=data.y+height then drag={dx=mx-data.x,dy=my-data.y} end
        if drag then data.x=mx-drag.dx; data.y=my-drag.dy end
    elseif drag then drag=nil; save() end
    data.x=math.max(0,math.min(data.x,sw-width)); data.y=math.max(0,math.min(data.y,sh-height))
    local flags=imgui.WindowFlags.NoTitleBar+imgui.WindowFlags.NoResize+imgui.WindowFlags.NoScrollbar+
        imgui.WindowFlags.NoSavedSettings+imgui.WindowFlags.NoMove+imgui.WindowFlags.NoInputs+imgui.WindowFlags.NoFocusOnAppearing+imgui.WindowFlags.NoBackground
    imgui.SetNextWindowPos(imgui.ImVec2(data.x,data.y),imgui.Cond.Always)
    imgui.SetNextWindowSize(imgui.ImVec2(width,height),imgui.Cond.Always)
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding,imgui.ImVec2(0,0))
    if imgui.Begin('##AFH_TaxiHUD',nil,flags) then
        local font=T and T.fonts and T.fonts.chase
        local pushed=font and pcall(imgui.PushFont,font)
        imgui.SetWindowFontScale(S/dpi)
        -- Measure with the current ImGui window/font, not raw ImFont pointers.
        -- Use on the next frame, keeping native window sizing and draw calls unchanged.
        local function measure(value) return imgui.CalcTextSize(value).x end
        local required=measure(title)+22*S
        for _,row in ipairs(rows) do
            row.valueWidth=measure(row.value)
            required=math.max(required,measure(row.label)+row.valueWidth+34*S)
        end
        hudMeasuredWidth=math.max(1,math.ceil(required/S))
        local dl=imgui.GetWindowDrawList(); local V=imgui.ImVec2
        local function C(r,g,b,a) return imgui.GetColorU32Vec4(imgui.ImVec4(r,g,b,a)) end
        local x,y=data.x,data.y; local radius=T and T.window_radius or 8
        local bg=T and T.col(T.P.window,T.hud_fill(hud.opacity)) or C(0.07,0.08,0.10,hud.opacity)
        if hud.opacity>0 and T and T.blur_window then pcall(T.blur_window,x,y,width,height,hud.opacity,radius,nil,0xD2D2D2) end
        if hud.opacity>0 then dl:AddRectFilled(V(x,y),V(x+width,y+height),bg,radius) end
        if hud.border==1 then dl:AddRect(V(x,y),V(x+width,y+height),C(1,0.78,0.19,0.78),radius,0,1.2) end
        dl:AddRectFilled(V(x+12*S,y+36*S),V(x+width-12*S,y+38*S),C(1,0.78,0.19,0.8),1)
        local pad=10*S; local line=21*S
        local function draw(value,px,py,color)
            dl:AddText(V(px,py),color,value)
        end
        draw(title,x+pad,y+11*S,C(1,0.78,0.19,1))
        local at=48*S
        for _,row in ipairs(rows) do
            local color=row.highlight and C(1,0.78,0.19,1) or C(0.92,0.94,0.97,1)
            draw(row.label,x+pad,y+at,C(0.70,0.73,0.78,1))
            if required<=width+1 then
                draw(row.value,x+width-pad-row.valueWidth,y+at,color)
            end
            at=at+line
        end
        imgui.SetWindowFontScale(1)
        if pushed then imgui.PopFont() end
    end
    imgui.End(); imgui.PopStyleVar()
end
return M
end}
-- AFH addon complete
