-- AFH addon fast_map
-- AFH_ADDON_VERSION: 1.3.0
return {
    ["lib.afh_game_map"] = function(...)
-- Build the overlay from the radar TXDs selected by the running ModLoader session.
-- No game memory addresses are used. The result is a snapshot refreshed on prepare().
local M = {}
local TILE = 128
local function cacheFolder()
    local config=getWorkingDirectory()..'/config'
    if not doesDirectoryExist(config) then createDirectory(config) end
    local folder=config..'/AntiFarmMap'
    if not doesDirectoryExist(folder) then createDirectory(folder) end
    return folder
end
local function u16(s, p)
    local a,b = s:byte(p,p+1)
    if not b then return nil end
    return a + b*256
end
local function u32(s, p)
    local a,b,c,d = s:byte(p,p+3)
    if not d then return nil end
    return a+b*256+c*65536+d*16777216
end
local function le(value, bytes)
    value = value % (256^bytes)
    local result = {}
    for i=1,bytes do
        result[i]=string.char(value%256)
        value=math.floor(value/256)
    end
    return table.concat(result)
end
local function read(path)
    local f=io.open(path,'rb')
    if not f then return nil end
    local data=f:read('*a')
    f:close()
    return data
end
local function radarId(name)
    local id = name:lower():match('radar(%d+)%.txd$')
    id=tonumber(id)
    if id and id>=0 and id<144 then return id end
end
local function sources(base)
    local selected, archives, paths = {}, {}, {}
    local log=io.open(base..'/modloader/modloader.log','r')
    if log then
        for line in log:lines() do
            local action,path=line:match('(Installing) file "([^"]+)"')
            if not action then action,path=line:match('(Uninstalling) file "([^"]+)"') end
            if path then
                local id=radarId(path)
                if id then
                    if action=='Installing' then selected[id]=base..'/'..path
                    elseif selected[id]==base..'/'..path then selected[id]=nil end
                end
            end
            local archive=line:match('Opening file for streaming "([^"]+%.img)"')
            if archive then paths[#paths+1]=base..'/'..archive end
        end
        log:close()
    end
    if #paths==0 then
        -- Stock SA stores radar tiles in gta3.img; Arizona also uses gta3_def.img.
        paths={base..'/models/gta3.img',base..'/models/gta3_def.img'}
    end
    for _,path in ipairs(paths) do
        local file=io.open(path,'rb')
        if file then
            local header=file:read(8)
            if header and header:sub(1,4)=='VER2' then
                local count=u32(header,5)
                if count and count<100000 then
                    for _=1,count do
                        local entry=file:read(32)
                        if not entry or #entry<32 then break end
                        local name=entry:sub(9,32):match('^[^%z]+') or ''
                        local id=radarId(name)
                        if id then archives[id]={path=path,offset=u32(entry,1)*2048,size=u16(entry,5)*2048} end
                    end
                end
            end
            file:close()
        end
    end
    return selected,archives
end
local function decodeDXT1(data, offset, width, height)
    local rows={}
    for y=1,height do rows[y]={} end
    local function rgb565(value)
        local r=math.floor(value/2048)%32
        local g=math.floor(value/32)%64
        local b=value%32
        return {math.floor(b*255/31+0.5),math.floor(g*255/63+0.5),math.floor(r*255/31+0.5),255}
    end
    for by=0,math.ceil(height/4)-1 do
        for bx=0,math.ceil(width/4)-1 do
            local c0,c1=u16(data,offset),u16(data,offset+2)
            local codes=u32(data,offset+4)
            offset=offset+8
            local colors={rgb565(c0),rgb565(c1),{}, {}}
            for channel=1,3 do
                if c0>c1 then
                    colors[3][channel]=math.floor((2*colors[1][channel]+colors[2][channel])/3)
                    colors[4][channel]=math.floor((colors[1][channel]+2*colors[2][channel])/3)
                else
                    colors[3][channel]=math.floor((colors[1][channel]+colors[2][channel])/2)
                    colors[4][channel]=0
                end
            end
            colors[3][4],colors[4][4]=255,c0>c1 and 255 or 0
            for py=0,3 do
                for px=0,3 do
                    local index=codes%4+1
                    codes=math.floor(codes/4)
                    local x,y=bx*4+px+1,by*4+py+1
                    if x<=width and y<=height then rows[y][x]=string.char(unpack(colors[index])) end
                end
            end
        end
    end
    for y=1,height do rows[y]=table.concat(rows[y]) end
    return table.concat(rows)
end
local function nativePixels(txd, wanted)
    local function find(kind, start, finish)
        local pos=start
        while pos+11<=finish do
            local size=u32(txd,pos+4)
            if not size or pos+11+size>finish then return nil end
            if u32(txd,pos)==kind then return pos+12,size end
            pos=pos+12+size
        end
    end
    local dict,size=find(22,1,#txd)
    if not dict then return nil,'TXD dictionary missing' end
    local texture,ts=find(21,dict,dict+size-1)
    local data,ds
    while texture do
        data,ds=find(1,texture,texture+ts-1)
        if not data or ds<92 then return nil,'native texture header missing' end
        local name=txd:sub(data+8,data+39):match('^[^%z]+') or ''
        if not wanted or name==wanted then break end
        texture,ts=find(21,texture+ts,dict+size-1)
    end
    if not texture then return nil,'native radar texture missing' end
    local platform=u32(txd,data)
    local format=u32(txd,data+76)
    local width,height=u16(txd,data+80),u16(txd,data+82)
    local depth=txd:byte(data+84)
    local bytes=u32(txd,data+88)
    if not width or width<1 or height<1 or width>4096 or height>4096 or
        not bytes or data+91+bytes>data+ds-1 then
        return nil,'invalid radar raster dimensions'
    end
    if platform==9 and format==0x31545844 then
        if bytes<math.ceil(width/4)*math.ceil(height/4)*8 then return nil,'incomplete DXT1 raster' end
        local pixels=decodeDXT1(txd,data+92,width,height)
        return {data=pixels,offset=1,width=width,height=height}
    end
    if platform~=9 or (format~=21 and format~=22) or depth~=32 then
        return nil,'unsupported radar raster format '..tostring(format)
    end
    if bytes<width*height*4 then return nil,'incomplete radar raster' end
    return {data=txd,offset=data+92,width=width,height=height}
end
local function bitmapHeader(width,height)
    local stride=math.floor((width*3+3)/4)*4
    local bytes=stride*height
    return 'BM'..le(54+bytes,4)..le(0,4)..le(54,4)..le(40,4)..
        le(width,4)..le(-height,4)..le(1,2)..le(24,2)..le(0,4)..le(bytes,4)..
        le(0,4)..le(0,4)..le(0,4)..le(0,4),stride
end
function M.prepare()
    local base=getWorkingDirectory():gsub('\\','/'):gsub('/moonloader/?$','')
    local selected,archive=sources(base)
    local tiles,custom={},0
    local function fail(message)
        return nil,message
    end
    for id=0,143 do
        local txd
        if selected[id] then
            txd=read(selected[id])
            if not txd then return fail('Cannot read selected radar TXD: '..selected[id]) end
            custom=custom+1
        elseif archive[id] then
            local entry=archive[id]
            local file=io.open(entry.path,'rb')
            if file then
                file:seek('set',entry.offset)
                txd=file:read(entry.size)
                file:close()
            end
        end
        if not txd then return fail('Radar tile missing: '..id) end
        local raster,err=nativePixels(txd)
        if not raster then return fail('radar'..id..': '..err) end
        -- Downsample each tile before retaining it to bound memory use.
        local rows={}
        for y=0,TILE-1 do
            local row={}
            local sy=math.floor(y*raster.height/TILE)
            for x=0,TILE-1 do
                local sx=math.floor(x*raster.width/TILE)
                local pos=raster.offset+(sy*raster.width+sx)*4
                row[x+1]=raster.data:sub(pos,pos+2)
            end
            rows[y+1]=table.concat(row)
        end
        tiles[id]=rows
        if type(wait)=='function' and id%12==11 then wait(0) end
    end
    local width=TILE*12
    local header=bitmapHeader(width,width)
    local folder=cacheFolder()
    local path=folder..'/game_radar.bmp'
    local output=io.open(path..'.pending','wb')
    if not output then return nil,'Cannot write game radar image' end
    local ok=output:write(header)~=nil
    for y=0,width-1 do
        local parts={}
        local tileRow=math.floor(y/TILE)
        for x=0,11 do parts[x+1]=tiles[tileRow*12+x][y%TILE+1] end
        ok=output:write(table.concat(parts))~=nil and ok
    end
    local closed=output:close()
    if not ok or not closed then os.remove(path..'.pending') return nil,'Cannot save radar image' end
    -- Windows rename cannot replace an existing cache.
    os.remove(path)
    local renamed,err=os.rename(path..'.pending',path)
    if not renamed then return nil,tostring(err) end
    M.description=custom>0 and ('ModLoader radar TXD ('..custom..'/144)') or 'game IMG radar TXD'
    return path,M.description
end
function M.prepareVC()
    local base=getWorkingDirectory():gsub('\\','/'):gsub('/moonloader/?$','')
    local path=base..'/models/txd/vicecity.txd'
    local txd=read(path)
    if not txd then return nil,'Cannot read models/txd/vicecity.txd' end
    local raster,err=nativePixels(txd,'full_map')
    if not raster then return nil,err end
    local outputPath=cacheFolder()..'/game_vicecity.bmp'
    local output=io.open(outputPath..'.pending','wb')
    if not output then return nil,'Cannot write Vice City map' end
    local header,stride=bitmapHeader(raster.width,raster.height)
    local pad=string.rep(string.char(0),stride-raster.width*3)
    local ok=output:write(header)~=nil
    for y=0,raster.height-1 do
        local pixels={}
        for x=0,raster.width-1 do
            local pos=raster.offset+(y*raster.width+x)*4
            pixels[x+1]=raster.data:sub(pos,pos+2)
        end
        ok=output:write(table.concat(pixels),pad)~=nil and ok
    end
    local closed=output:close()
    if not ok or not closed then os.remove(outputPath..'.pending') return nil,'Cannot save Vice City map' end
    os.remove(outputPath)
    local renamed,errorText=os.rename(outputPath..'.pending',outputPath)
    if not renamed then return nil,tostring(errorText) end
    return outputPath,'models/txd/vicecity.txd: full_map'
end
return M

end,
    ["lib.afh_fast_map"] = function(...)
-- Adapted from Mapa pe M v1.4 by Tibi (moduri.ro).
-- Map texture extracted from this Arizona client; VC world square: -MAP_HALF..MAP_HALF.
--[[
    Mapa pe M v1.4
    Author: Tibi - moduri.ro
    
    Fast map overlay with optional GPS line.
    Hold M (or configured key) to enlarge map.
    
    Commands:
      /gpsm - Toggle GPS
      /gpsmap - Settings
    Keys:
      M - Hold to enlarge map
]]

local R = {events = {}}
local host = {}
local imgui = require 'lib.afh_ui_compat'
local AFH_UI = require 'lib.afh_ui_core'
local ffi = require 'ffi'
local bit = require 'bit'
local sampev = R.events
local encoding = require 'encoding'
local labelCache = {}
local function mapUtf8(literal)
    local label = labelCache[literal]
    if not label then
        label = encoding.UTF8:encode(literal, 'CP1251')
        labelCache[literal] = label
    end
    return label
end
local map_img, sa_img
local function selectedTexture(world)
    if world == 0 then return map_img end
    return sa_img
end

local gameMap = require 'lib.afh_game_map'
local saPath, vcPath, saSource, vcSource

local texturesAttempted = false
local rotateVector, returnAngle, ImRotate, calcAddImVec2, ImageRotated
local function mapChat(text, color)
    sampAddChatMessage(encoding.UTF8:decode(text, 'CP1251'), color)
end
local function combo(label, value, options, count)
    local changed = false
    if AFH_UI.Components.BeginCombo(label, options[value[0] + 1] or options[1]) then
        for index = 1, count do
            if AFH_UI.Components.Selectable(options[index], value[0] == index - 1) then
                value[0] = index - 1
                changed = true
            end
        end
        imgui.EndCombo()
    end
    return changed
end
local inicfg = {}
function inicfg.load(defaults, name)
    local file = io.open(getWorkingDirectory() .. '/config/' .. name .. '.ini', 'r')
    if not file then return defaults end
    local section
    for line in file:lines() do
        local name = line:match('^%s*%[([^%]]+)%]%s*$')
        if name then section = defaults[name]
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
    return defaults
end
function inicfg.save(config, name)
    local dir = getWorkingDirectory() .. '/config'
    if not doesDirectoryExist(dir) then createDirectory(dir) end
    return require('lib.afh_config_io').saveIni(dir .. '/' .. name .. '.ini', config)
end

-- Resource folder


-- Config
local CONFIG_FILE = "gps_map_vicecity"
local DEFAULT_CONFIG = {
    settings = {
        enabled = true,
        lineColorIndex = 2,  -- 0=Red, 1=Blue, 2=Green (default)
        arrowColorIndex = 4,  -- 0=Red, 1=Blue, 2=Green, 3=Yellow, 4=Purple-Pink (default), 5=Orange, 6=Cyan, 7=White
        mapKeyIndex = 0,
        hideMessages = false,
        centerEnlargedMap = true,
        enlargedMapSize = 0,  -- 0=60%, 1=70%, 2=80%, 3=90%
        mapOpacity = 100,  -- 0-100%
        mapWorld = 1, -- 0=Vice City, 1=San Andreas
        showToyPoints = true,
        showTheftPoints = true,
        showGangZones = false,  -- Show gang zones/turfs on map
        showFlashingZones = true
    }
}

local config = inicfg.load(DEFAULT_CONFIG, CONFIG_FILE)
if not config then
    config = DEFAULT_CONFIG
end

local MAP_HALF, MAP_SIZE
local function updateMapWorld()
    MAP_HALF = config.settings.mapWorld == 0 and 2000 or 3000
    MAP_SIZE = MAP_HALF * 2
end
updateMapWorld()

-- AHER / ARZ Wiki, 29.12.2026. Visible marker centres, approximate SA X/Y.
-- https://arz-wiki.com/wp-content/uploads/2026/12/arz-rp-elki-karta.webp
-- Static overlay only. No fake Z values or user bookmark edits.
local TOY_POINTS = {
    {-1472,2619}, {-2459,2518}, {1887,2363}, {2502,2351}, {-2445,2321}, {2574,2309},
    {1578,2262}, {-2621,2244}, {-2487,2232}, {2779,2220}, {1730,2119}, {1049,2042},
    {1611,1958}, {2064,1928}, {1568,1905}, {2464,1768}, {996,1732}, {2507,1684},
    {1053,1672}, {2521,1595}, {2474,1536}, {-2692,1411}, {-1687,1333}, {-1715,1280},
    {-2168,1208}, {-2549,1137}, {-1949,1113}, {-1811,1083}, {1082,1071}, {-2440,1047},
    {-2321,1030}, {-1935,1000}, {1673,964}, {1916,958}, {-2406,952}, {1997,952},
    {-1754,946}, {-2283,922}, {-2125,911}, {1411,887}, {-2044,881}, {2793,875},
    {-2764,827}, {-2082,792}, {1973,750}, {2545,744}, {1406,672}, {-2101,661},
    {-2120,434}, {1711,422}, {-1711,399}, {-1725,292}, {-2692,274}, {-2759,232},
    {-1954,184}, {-2030,178}, {-2116,172}, {300,89}, {-2754,77}, {-2130,18},
    {253,18}, {-2716,-6}, {-1858,-18}, {-2073,-42}, {248,-60}, {-2020,-78},
    {358,-89}, {296,-113}, {-2268,-137}, {148,-179}, {205,-179}, {81,-185},
    {-977,-214}, {191,-244}, {305,-244}, {-2397,-256}, {38,-268}, {-2788,-274},
    {1053,-298}, {-133,-316}, {-2759,-357}, {672,-453}, {610,-506}, {858,-595},
    {96,-601}, {701,-625}, {634,-631}, {-2116,-744}, {1030,-744}, {791,-863},
    {-2092,-887}, {610,-935}, {963,-941}, {2011,-970}, {1044,-1000}, {1206,-1000},
    {2064,-1000}, {2135,-1018}, {-1944,-1024}, {1282,-1030}, {2269,-1042}, {1845,-1054},
    {987,-1060}, {829,-1066}, {2721,-1066}, {2254,-1113}, {1177,-1119}, {1258,-1125},
    {744,-1137}, {1459,-1155}, {2760,-1185}, {-1477,-1191}, {601,-1197}, {2335,-1262},
    {2845,-1280}, {815,-1351}, {2183,-1351}, {443,-1363}, {768,-1435}, {2173,-1441},
    {215,-1447}, {-1682,-1453}, {2750,-1482}, {720,-1494}, {2536,-1494}, {486,-1518},
    {2192,-1530}, {396,-1548}, {672,-1548}, {-71,-1572}, {2402,-1572}, {2660,-1595},
    {305,-1607}, {2750,-1607}, {2231,-1625}, {2240,-1697}, {2660,-1768}, {2259,-1774},
    {2569,-1774}, {2493,-1780}, {1273,-1798}, {529,-1822}, {1220,-1822}, {1864,-1833},
    {1478,-1851}, {1907,-1881}, {248,-1893}, {1826,-1893}, {1668,-1923}, {396,-1929},
    {1721,-1947}, {1930,-2012}, {1926,-2125}, {-1415,-2143}, {2307,-2298}, {-2192,-2316},
    {-2154,-2381}, {2436,-2423}, {-2178,-2435}, {2674,-2447}, {-2111,-2494},
}
local toyTexture
local function loadToyTexture()
    -- RGB samples around the marker at (830,438). Build a small round
    -- sprite in the map cache using a transparent edge and a 1px margin.
    local rgb = ([[
413d57433e4f473e4a4e414c53424c69535f755d67725a62735b6377636c83727a8679847c737f7a73837c768a
3c364c443b454a3b40442d3245222b54253055212c541f28511d275727335b333e7355617965726052654e435c
463c5148363f482b304b1c235617216618257723307b2530711e286e212d581623582633664353503b50453853
513f574a2a3a4d19246616268a2837ad3a4abd4454c24753b7414ba93e498c2f3a6d2230541f314b2c44483959
58445d4b1f335f15278d2639c14558d95362d8505cd44f58d24f56cd4f57b945519937485e172d431b36463556
5c445e511b316d162ab0364bda5161de5662eb696eee7579ef7378e35b62d24c59bf485b791e394917333a2749
553d57541c347f2339c34257e35364f66e77ff959affaab0ff9fa5fe767fe05361cb495e8f29444d14313e2647
513b554b182c822b3dca4a5ce05363f97881ffa6adffbfc9ffb1bcff828de15665cf4a629b304b51132f422443
503c534d1d2d812f3fbe4557d34a5aec6b76ff8e99ffa3b1ff9aa5f2707cd8525fcb4c62952f4a4f1431422443
5d4d604e212e6a1d29a83c4cc04352dc5364ec5e6eee6372e55a66de535dd85460b4435a76203b481534412a4b
5d5162542e3853141b7f2933b04552c74a59da5161de535fd64e5ad4525eb7455387283f560f2c492040453357
5d556850363f471b1f57192073222b9536429f3743a43a45a1394393343f7c27365f19334f1a3a4c2b514b3c63
5e586a4f41484c303352282d58212858151e5d121e61141e6119244d0d1a460f224b1b36522c504e355d4c3e69
5e5b6e49414b47393e5f474d5f41465a343c5329335528335c313d512e3c44273c442b484e3b5f493963473e6a
5d5c6e47434e4942476c606670616879656e76606a785f6c78637174667662586d554c68524a6d4d456c4f4971
]]):gsub('%s+', '')
    local pixels = {string.char(0,0,2,0,0,0,0,0,0,0,0,0,16,0,16,0,32,40)}
    for y=0,15 do
        for x=0,15 do
            local dx,dy=x-7,y-7
            local a=math.min(1,math.max(0,6.95-math.sqrt(dx*dx+dy*dy)))
            local n=(y*15+x)*6+1
            if a>0 then
                local r,g,b=rgb:sub(n,n+5):match('(..)(..)(..)')
                pixels[#pixels+1]=string.char(tonumber(b,16),tonumber(g,16),tonumber(r,16),math.floor(a*255+0.5))
            else
                pixels[#pixels+1]=string.char(0,0,0,0)
            end
        end
    end
    local path=getWorkingDirectory()..'/config/AntiFarmMap/toy_pin_v1.tga'
    local file=io.open(path,'wb')
    if not file then return end
    local ok=file:write(table.concat(pixels))
    if file:close() and ok then return imgui.CreateTextureFromFile(path) end
end

local function drawToys(dl, project, left, top, width, height, zoom)
    local half = zoom and 8 or math.max(4,math.min(7,math.floor(width/145+0.5)))
    local tl,tr,br,bl = imgui.ImVec2(0,0),imgui.ImVec2(1,0),imgui.ImVec2(1,1),imgui.ImVec2(0,1)
    local white = imgui.GetColorU32Vec4(imgui.ImVec4(1,1,1,1))
    for _,point in ipairs(TOY_POINTS) do
        local x,y=project(point)
        if x>=left+half and x<=left+width-half and y>=top+half and y<=top+height-half then
            if toyTexture then
                -- The source centre is texel (7.5,7.5) on a 16x16 texture.
                local x0,y0=x-half*15/16,y-half*15/16
                local x1,y1=x0+2*half,y0+2*half
                dl:AddImageQuad(toyTexture,imgui.ImVec2(x0,y0),imgui.ImVec2(x1,y0),
                    imgui.ImVec2(x1,y1),imgui.ImVec2(x0,y1),tl,tr,br,bl,white)
            else
                -- Some AFH renderers only support BMP/PNG.
                local pos=imgui.ImVec2(x,y)
                dl:AddCircleFilled(pos,half*0.86,0xFF27134B,16)
                dl:AddCircleFilled(pos,half*0.62,0xFF5341CC,16)
                dl:AddCircleFilled(pos,half*0.4,0xFF6754E4,16)
                dl:AddCircleFilled(pos,half*0.21,0xFFC9BFFF,12)
            end
        end
    end
end

local THEFT_POINTS = {
    {-2648.022, 86.888, 4.074},
    {1492.616, 2290.783, 10.820},
    {2081.406, 2787.994, 10.820},
    {2400.112, 1675.821, 10.820},
    {2197.590, 1504.381, 11.055},
    {-146.639, 2712.305, 61.956},
    {-1528.463, 2525.067, 55.783},
    {-2113.905, -2466.238, 30.625},
    {-2321.854, -45.225, 35.137},
    {2336.320, 6.298, 26.295},
    {1297.236, 219.675, 19.374},
    {-70.038, -1105.118, 1.078},
    {-303.100, 1751.973, 42.533},
    {2383.576, -1928.155, 13.517},
    {2226.511, -1351.110, 23.825},
    {2420.592, -1225.596, 24.898},
}

-- Manually supplied stash locations, independent of server object streaming.
local SAVED_STASH_POINTS = {
    {2322.382, -1454.083, 20.961},
}


local GHETTO_SEED_POINTS = {
    {-386.06, -1969.69, 26.04},
    {-375.61, -2003.62, 28.42},
    {-421.26, -1962.83, 21.07},
    {-563.51, -2000.95, 48.32},
    {-653.24, -2185.17, 14.95},
    {-697.13, -2144.54, 24.76},
    {-652.97, -2255.32, 23.35},
    {-568.46, -2275.66, 27.55},
    {-556.08, -2224.26, 34.62},
    {-515.39, -2223.37, 42.72},
    {-614.27, -2398.33, 28.08},
    {-673.48, -2561.92, 58.25},
    {-797.24, -2610.86, 85.94},
    {-901.08, -2634.87, 96.41},
    {-1347.62, -2506.66, 36.83},
    {-1328.40, -2467.98, 27.94},
    {-1289.67, -2480.94, 16.68},
    {-1277.44, -2497.63, 11.50},
    {-1401.62, -2548.12, 56.04},
    {-1434.78, -2544.34, 60.35},
    {-1465.10, -2556.33, 63.74},
    {-1734.79, -2500.91, 10.42},
    {-1840.42, -2381.47, 29.25},
    {-1905.36, -2212.58, 77.52},
    {-1955.14, -2162.99, 76.15},
    {-1943.94, -2144.07, 76.87},
    {-2006.51, -1938.00, 76.95},
    {920.99, -480.18, 43.87},
    {891.05, -494.62, 37.21},
    {879.17, -483.27, 35.76},
    {733.34, -365.90, 9.52},
    {732.40, -359.44, 9.13},
    {740.92, -365.76, 10.16},
    {705.81, -366.46, 12.62},
    {692.36, -364.32, 14.05},
    {679.31, -356.21, 13.92},
    {653.02, -358.75, 19.74},
    {646.50, -370.94, 23.16},
    {442.33, -381.12, 31.59},
    {439.33, -351.31, 32.66},
    {425.51, -431.29, 28.40},
    {423.07, -445.80, 29.92},
    {389.72, -564.16, 42.39},
    {410.94, -693.39, 25.27},
    {434.85, -698.99, 24.17},
    {497.77, -680.45, 19.21},
    {551.73, -711.03, 15.72},
    {549.24, -725.46, 16.40},
    {702.79, -705.26, 18.14},
    {-333.06, -1987.64, 26.10},
    {-370.51, -2048.38, 28.55},
    {-284.99, -2062.57, 34.72},
    {-515.14, -1990.91, 46.86},
    {-1869.00, -1895.08, 88.96},
    {-1740.08, -1950.02, 98.85},
    {-1874.43, -1969.21, 87.29},
    {434.71, -450.17, 32.19},
    {411.71, -449.34, 29.24},
    {430.78, -472.24, 34.57},
    {407.89, -537.79, 41.41},
    {396.64, -547.58, 41.66},
    {429.82, -613.83, 34.20},
    {423.71, -631.62, 31.47},
    {629.56, -626.36, 16.80},
    {-1745.25, -2017.24, 75.12},
    {-1613.19, -1867.88, 86.29},
    {-1823.26, -2169.66, 77.79},
    {-490.32, -2121.63, 89.36},
    {-447.77, -2072.76, 80.47},
    {-619.82, -2477.11, 52.76},
    {-814.79, -2712.50, 90.57},
    {-1091.40, -2576.52, 77.38},
    {-928.87, -2453.64, 91.43},
    {-907.91, -2450.59, 86.13},
    {-923.85, -2393.13, 64.06},
    {-921.93, -2419.94, 73.52},
    {-1035.75, -2331.37, 60.12},
    {-1095.03, -2317.67, 51.36},
    {-1114.42, -2327.07, 44.64},
    {-1551.13, -2504.98, 90.91},
    {-1643.75, -2411.29, 95.70},
    {-1685.79, -2385.37, 99.29},
    {493.92, 97.70, 27.75},
    {547.78, 172.53, 27.32},
    {271.45, -263.07, 1.58},
    {707.92, 306.56, 20.23},
    {743.78, 332.02, 20.32},
    {942.90, 408.29, 20.23},
    {1330.55, 494.78, 20.22},
    {1234.19, 537.01, 20.23},
    {1491.62, 323.93, 18.84},
    {1484.76, 274.21, 18.90},
    {1429.16, 164.78, 21.93},
    {1983.60, 89.86, 29.49},
    {2210.31, 145.97, 26.18},
    {108.43, -135.62, 1.58},
}

local GHETTO_DRAG_POINTS = {
    {2051.2656, -1156.4294, 23.8502},
    {2115.4988, -1095.2936, 24.7771},
    {2051.3401, -1041.9553, 26.5127},
    {2357.4819, -1133.4607, 28.3938},
    {2359.8284, -1171.2126, 28.2831},
    {2314.9907, -1200.4818, 28.2262},
    {2559.2310, -1109.2358, 64.2670},
    {2628.7939, -1124.2505, 66.5594},
    {2559.2410, -1241.3362, 48.8187},
    {2522.7737, -1233.6808, 45.5962},
    {2509.5601, -1126.1271, 41.5980},
    {1846.2993, -1066.0305, 24.6667},
    {1906.2572, -1208.8391, 19.5152},
    {1769.5657, -1269.2799, 14.1775},
    {1829.7423, -1383.6549, 15.1998},
    {1964.8093, -1360.9491, 18.5781},
    {2054.5581, -1326.3584, 24.2201},
    {2017.6685, -1353.2582, 24.2693},
    {2020.1677, -1284.9058, 24.1846},
    {2416.6184, -1354.7859, 25.0912},
    {2438.1675, -1344.4335, 30.5403},
    {2262.4863, -1440.3964, 24.0092},
    {2321.9722, -1454.2347, 21.2680},
    {2387.6304, -1482.6478, 24.6273},
    {2373.1194, -1489.6899, 28.7267},
    {2764.3159, -1182.5099, 69.6838},
    {2748.8960, -1244.6897, 60.6338},
    {2785.7996, -1415.1720, 16.3880},
    {2588.3672, -2061.9470, 4.75751},
    {2827.6787, -1160.9064, 25.3925},
    {2848.3298, -1942.6093, 12.7612},
    {2372.0056, -2114.5867, 27.3039},
    {2427.9353, -2027.5251, 13.7694},
    {2440.2705, -1981.6669, 13.5469},
    {2307.7266, -2009.5165, 19.0014},
    {2190.4375, -2029.0265, 13.7296},
    {2246.0425, -1931.4435, 13.8074},
    {2122.4360, -1933.3767, 13.5469},
    {2637.1528, -2024.9476, 13.6671},
    {2021.6184, -2093.2749, 19.0454},
    {1905.4556, -2136.0786, 15.4430},
    {1889.7408, -2010.2220, 13.5469},
    {1805.8722, -2083.0471, 13.8553},
    {1971.7415, -1535.3516, 11.4262},
    {2233.2390, -1700.1475, 22.5497},
    {2066.9160, -1690.3385, 13.8153},
    {1987.8599, -1628.1263, 16.2498},
    {2145.1350, -1613.7839, 13.7605},
    {2257.3027, -1620.9314, 15.7393},
    {2368.2910, -1702.8949, 13.8794},
    {2527.6074, -1642.2953, 13.9939},
    {2521.1274, -1670.7814, 15.1195},
    {2395.9255, -1816.7269, 13.7957},
    {2376.1086, - 1814.9210, 13.7681},
    {2019.8030, -1898.4729, 9.16811},
    {2280.3914, -2113.9587, 13.7744},
    {2301.2146, -2130.9661, 13.9171},
    {2323.5144, -2161.7908, 13.8654},
    {2300.8599, -2232.1970, 13.7277},
    {2286.2788, -2195.1948, 7.24131},
    {2219.3274, -2103.9907, 8.03221},
    {1711.1694, -1852.1277, 13.7792},
    {1967.8704, -1844.5211, 4.14571},
    {2093.0811, -1845.7833, 4.03511},
    {2102.4995, -1639.3700, 13.6343},
    {2128.6104, -1710.7371, 15.2948},
    {2346.2971, -1040.7277, 53.9172},
    {2383.5659, -1941.3464, 13.5469},
    {2291.5208, -1693.4148, 13.6857},
    {1837.9935, -1599.3556, 13.5677},
    {2497.2095, -1793.5551, 14.3287},
}

local function saveConfig()
    inicfg.save(config, CONFIG_FILE)
end

local VC_THEFT_POINTS = {}
local savedTheftPath = getWorkingDirectory() .. '\\config\\gps_map_theft_points.txt'
local theftStorageReady = false

local function validCoordinate(n)
    return type(n) == 'number' and n == n and math.abs(n) < 100000
end

local function theftList(world)
    return world == 0 and VC_THEFT_POINTS or THEFT_POINTS
end

local function existingTheft(list, x, y, z)
    for _, p in ipairs(list) do
        if (p[1]-x)^2 + (p[2]-y)^2 + (p[3]-z)^2 < 1 then return true end
    end
    return false
end

local function loadSavedThefts()
    local file = io.open(savedTheftPath, 'rb')
    if not file then
        theftStorageReady = not doesFileExist(savedTheftPath)
        if not theftStorageReady then mapChat(mapUtf8('[Координаты] Не удалось прочитать сохранённые угонки.'), 0xFFFF7777) end
        return
    end
    local raw = file:read('*a'); file:close()
    local pending = {}
    if not raw or (#raw > 0 and raw:sub(-1) ~= '\n') then
        mapChat(mapUtf8('[Координаты] Файл угонок повреждён. Новые записи отключены, файл сохранён.'), 0xFFFF7777)
        return
    end
    for line in raw:gmatch('[^\r\n]+') do
        local world, x, y, z = line:match('^([01]),([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)$')
        world, x, y, z = tonumber(world), tonumber(x), tonumber(y), tonumber(z)
        if world == nil or not validCoordinate(x) or not validCoordinate(y) or not validCoordinate(z) then
            mapChat(mapUtf8('[Координаты] Файл угонок повреждён. Новые записи отключены, файл сохранён.'), 0xFFFF7777)
            return
        end
        pending[#pending+1] = {world, x, y, z}
    end
    for _, p in ipairs(pending) do
        local list = theftList(p[1])
        if not existingTheft(list, p[2], p[3], p[4]) then list[#list+1] = {p[2], p[3], p[4]} end
    end
    theftStorageReady = true
end

-- Append-only edits also preserve deletion of bundled points across reloads.
local extraPoints = {[0] = {[3]={}, [4]={}, [5]={}}, [1] = {[3]=SAVED_STASH_POINTS, [4]=GHETTO_SEED_POINTS, [5]=GHETTO_DRAG_POINTS}}
local pointEditsPath = getWorkingDirectory() .. '\\config\\gps_map_point_edits.txt'
local function pointList(world, kind)
    return kind == 1 and theftList(world) or extraPoints[world][kind]
end
local function readPointEdits()
    local file = io.open(pointEditsPath, 'rb')
    if not file then
        if doesFileExist(pointEditsPath) then return nil end
        return '', {}
    end
    local raw = file:read('*a')
    file:close()
    if not raw or (#raw > 0 and raw:sub(-1) ~= '\n') then return nil end
    local pending = {}
    for line in raw:gmatch('[^\r\n]+') do
        local op,w,k,x,y,z = line:match('^([AD]),([01]),([1-5]),([^,]+),([^,]+),([^,]+)$')
        w,k,x,y,z = tonumber(w),tonumber(k),tonumber(x),tonumber(y),tonumber(z)
        if not op or not validCoordinate(x) or not validCoordinate(y) or not validCoordinate(z) then return nil end
        if k ~= 2 then pending[#pending+1]={op,w,k,x,y,z} end -- retired layer
    end
    return raw, pending
end

local function loadPointEdits()
    local _, edits = readPointEdits()
    if not edits then return end
    for _, e in ipairs(edits) do
        local list = pointList(e[2],e[3])
        if e[1] == 'A' then
            if not existingTheft(list,e[4],e[5],e[6]) then list[#list+1]={e[4],e[5],e[6]} end
        else
            for i=#list,1,-1 do
                local point=list[i]
                if point[1]==e[4] and point[2]==e[5] and point[3]==e[6] then table.remove(list,i); break end
            end
        end
    end
end

local editableLayers = {theft=1, seed=4, stash=5}
function R.editMarker(layer, action)
    local kind = editableLayers[layer]
    if not kind or (action ~= 'add' and action ~= 'delete') then return false, 'Неизвестный тип метки или действие.' end
    if not host.spawned or not host.spawned() then return false, 'Дождитесь появления персонажа.' end
    local world = config.settings.mapWorld == 0 and 0 or 1
    if world == 0 and kind >= 4 then return false, 'Этот слой доступен только на карте Сан-Андреаса.' end
    local x,y,z = getCharCoordinates(PLAYER_PED)
    if not validCoordinate(x) or not validCoordinate(y) or not validCoordinate(z) then
        return false, 'Не удалось определить положение персонажа.'
    end
    local list = pointList(world, kind)
    local point, index
    if action == 'add' then
        if existingTheft(list,x,y,z) then return false, 'Такая метка уже есть рядом.' end
        point = {x,y,z}
    else
        local closest
        for i, marker in ipairs(list) do
            local dist = (marker[1]-x)^2 + (marker[2]-y)^2
            if not closest or dist < closest then point,index,closest = marker,i,dist end
        end
        if not index then return false, 'На этой карте нет меток выбранного типа.' end
    end
    local raw = readPointEdits()
    if not raw then return false, 'Не удалось прочитать файл правок Fast Map.' end
    local function decimal(n) return (('%.17g'):format(n):gsub(',', '.')) end
    local fields = {index and 'D' or 'A', world, kind,
        decimal(point[1]), decimal(point[2]), decimal(point[3])}
    local files = require 'lib.afh_config_io'
    if not files.write(pointEditsPath, raw .. table.concat(fields, ',') .. '\n') then
        return false, 'Не удалось сохранить правку Fast Map.'
    end
    if index then table.remove(list, index) else list[#list+1] = point end
    return true, index and 'Ближайшая метка удалена.' or 'Метка добавлена.'
end

-- GTA V Style Theme Colors (matching AutoReconnect)
local GTAV_YELLOW = imgui.ImVec4(0.96, 0.76, 0.07, 1.0)
local GTAV_YELLOW_DARK = imgui.ImVec4(0.85, 0.65, 0.05, 1.0)
local GTAV_BG_DARK = imgui.ImVec4(0.08, 0.08, 0.10, 0.97)
local GTAV_BG_PANEL = imgui.ImVec4(0.12, 0.12, 0.14, 0.95)
local GTAV_BG_ITEM = imgui.ImVec4(0.16, 0.16, 0.18, 1.0)
local GTAV_BG_HOVER = imgui.ImVec4(0.22, 0.22, 0.24, 1.0)
local GTAV_TEXT = imgui.ImVec4(0.95, 0.95, 0.95, 1.0)
local GTAV_TEXT_DIM = imgui.ImVec4(0.60, 0.60, 0.62, 1.0)
local GTAV_BORDER = imgui.ImVec4(0.25, 0.25, 0.28, 0.60)
local GTAV_ORANGE = imgui.ImVec4(1.0, 0.5, 0.0, 1.0)
local GTAV_GREEN = imgui.ImVec4(0.30, 0.85, 0.40, 1.0)

local MAP_KEYS = {
    { name = "M", code = 0x4D },
    { name = "E", code = 0x45 },
    { name = "Z", code = 0x5A },
    { name = "X", code = 0x58 },
    { name = "C", code = 0x43 },
    { name = "V", code = 0x56 },
    { name = "B", code = 0x42 },
    { name = "N", code = 0x4E },
    { name = "Tab", code = 0x09 },
    { name = "CapsLock", code = 0x14 }
}

local vkeys = require 'vkeys'
local capture, pressed = nil, {}
config.settings.mapKey = tonumber(config.settings.mapKey) or
    (MAP_KEYS[(tonumber(config.settings.mapKeyIndex) or 0) + 1] or MAP_KEYS[1]).code

local function keyName(code)
    for name, value in pairs(vkeys) do
        if value == code and type(name) == 'string' and name:sub(1,3) == 'VK_' then return name:sub(4) end
    end
    return tostring(code)
end

local function captureKey(field)
    if AFH_UI.Components.Button(capture == field and mapUtf8('Нажмите клавишу (Esc - отмена)') or keyName(config.settings[field])) then
        capture = field
        for key = 1, 255 do pressed[key] = isKeyDown(key) end
    end
end

local function updateCapture()
    if not capture then return false end
    local capturing = capture ~= nil
    for key = 1, 255 do
        local down = isKeyDown(key)
        if capture and down and not pressed[key] then
            if key ~= 0x1B then config.settings[capture] = key saveConfig() end
            capture = nil
        end
        pressed[key] = down
    end
    return capturing
end

-- State
local window_state = imgui.new.bool(false)
local enlargedMode, zoomActive = false, false
local activation = {key = config.settings.mapKey, down = false}
local function updateActivation(key, down, allowed, now)
    if activation.key ~= key then
        activation.key, activation.down, activation.lastPress, activation.zoom = key, down, nil, false
    end
    if not allowed then
        activation.down, activation.lastPress, activation.zoom = down, nil, false
        return false, false
    end
    if down and not activation.down then
        local elapsed = activation.lastPress and now - activation.lastPress
        activation.zoom = elapsed ~= nil and elapsed >= 0 and elapsed <= 330
        if activation.zoom then activation.lastPress = nil
        else activation.lastPress = now end
    elseif not down then
        activation.zoom = false
    end
    activation.down = down
    return down, activation.zoom
end
local checkpoint = { active = false, x = 0, y = 0, z = 0 }
local raceCheckpoint = { active = false, x = 0, y = 0, z = 0 }
local displayPath = {}  -- Path currently being displayed
local map = nil
local RadarX, RadarY, RadarSize
local lastCalcTime = 0
local calculating = false
local gangZones = {}  -- Store gang zones: gangZones[id] = {minX, minY, maxX, maxY, color, flashing, flashColor}
local mapIcons = {}  -- Store map icons: mapIcons[id] = {x, y, z, type, color, style}

local function clearRoute()
    local ok, removed = pcall(removeWaypoint)
    checkpoint.active, raceCheckpoint.active = false, false
    displayPath = {}
    mapChat(mapUtf8('[Карта] Маршрут сброшен. Новый серверный чекпоинт может создать его снова.'), 0xFFFF77BB)
    if not ok then mapChat(mapUtf8('[Карта] Не удалось удалить GPS-метку.'),0xFFFF7777) end
end
local MAP_HELP_SECTIONS = {
    {title=mapUtf8('КАРТА И МАРШРУТ'), rows={
        {'/gpsmap', mapUtf8('Открыть настройки карты')},
        {'/gpsmap help', mapUtf8('Открыть эту справку')},
        {mapUtf8('/gpsmap sa · /gpsmap vc'), mapUtf8('Выбрать Сан-Андреас или Вайс-Сити')},
        {'/gpsm', mapUtf8('Включить или выключить карту')},
        {'/gpsmap clear', mapUtf8('Убрать GPS-метку и текущий маршрут')}
    }, note=mapUtf8('Удерживайте клавишу для обзора карты. Быстро нажмите дважды и удерживайте второе нажатие для приближения x4. Новый серверный чекпоинт может снова создать маршрут.')},

}

function R.init(context)
    host = context
    saPath, saSource = gameMap.prepare()
    vcPath, vcSource = gameMap.prepareVC()
    if not saPath then
        mapChat(mapUtf8('[Карта] Не удалось получить карту SA из игры: ') .. tostring(saSource), 0xFFFF7777)
    end
    if not vcPath then
        mapChat(mapUtf8('[Карта] Не удалось получить карту VC из игры: ') .. tostring(vcSource), 0xFFFF7777)
    end
    loadSavedThefts()
    loadPointEdits()
    
    local screenW, screenH = getScreenResolution()
    RadarSize = math.min(screenW, screenH) * 0.09

    sampRegisterChatCommand("gpsm", function()
        config.settings.enabled = not config.settings.enabled
        saveConfig()
        if not config.settings.hideMessages then
            mapChat(config.settings.enabled and mapUtf8("{FF77BB}[Карта] {FFFFFF}Включена.") or mapUtf8("{FF77BB}[Карта] {FFFFFF}Выключена."), -1)
        end
        if not config.settings.enabled then 
            window_state[0] = false
            displayPath = {}
        end
    end)
    sampRegisterChatCommand("gpsmap", function(args)
        args = (args or ""):lower():match("^%s*(.-)%s*$")
        if args == "help" then
            R.help = true
            host.openTab()
        elseif args == "clear" then
            clearRoute()
        elseif args == "sa" or args == "vc" then
            config.settings.mapWorld = args == "vc" and 0 or 1
            updateMapWorld()
            displayPath = {}
            saveConfig()
            mapChat(mapUtf8("{FF77BB}[Карта] ") .. (args == "sa" and mapUtf8("Сан-Андреас") or mapUtf8("Вайс-Сити")) .. mapUtf8(". Удерживайте выбранную клавишу."), -1)
        else
            R.help = false
            host.openTab()
        end
    end)
    
    if not config.settings.hideMessages then
        mapChat(mapUtf8("{FF77BB}[Карта] {FFFFFF}Загружена! Удерживайте выбранную клавишу. /gpsmap - настройки, /gpsm - включить или выключить."), -1)
    end
    
end
function R.tick()
    local capturing = updateCapture()
    local key = config.settings.mapKey
    local down = isKeyDown(key)
    local allowed = not capturing and config.settings.enabled and host.spawned()
        and not (sampIsChatInputActive() or sampIsDialogActive() or isGamePaused() or sampIsCursorActive())
    enlargedMode, zoomActive = updateActivation(key, down, allowed, getGameTimer())
    window_state[0] = enlargedMode
    if not window_state[0] then return end

    local x, y
    if checkpoint.active then
        x, y = checkpoint.x, checkpoint.y
    elseif raceCheckpoint.active then
        x, y = raceCheckpoint.x, raceCheckpoint.y
    else
        local found, bx, by = getTargetBlipCoordinates()
        if found then x, y = bx, by end
    end
    if x then
        local point = displayPath[1] or {}
        point[1] = math.ceil((MAP_HALF + x) / (MAP_SIZE / 500))
        point[2] = math.ceil((MAP_HALF - y) / (MAP_SIZE / 500))
        displayPath[1] = point
    else
        displayPath[1] = nil
    end
end

rotateVector = function(vec, ang)
    return {vec[1]*math.cos(ang) - vec[2]*math.sin(ang), vec[1]*math.sin(ang) + vec[2]*math.cos(ang)}
end

returnAngle = function()
    local cx, cy = getActiveCameraCoordinates()
    local tx, ty = getActiveCameraPointAt()
    return getHeadingFromVector2d(tx - cx, ty - cy)
end

ImRotate = function(v, cos_a, sin_a) return imgui.ImVec2(v.x*cos_a - v.y*sin_a, v.x*sin_a + v.y*cos_a) end
calcAddImVec2 = function(l, r) return imgui.ImVec2(l.x + r.x, l.y + r.y) end

ImageRotated = function(tex_id, center, size, angle, alpha, bounds)
    alpha = alpha or 1.0
    local cos_a, sin_a = math.cos(angle), math.sin(angle)
    local pos = {
        calcAddImVec2(center, ImRotate(imgui.ImVec2(-size.x*0.5, -size.y*0.5), cos_a, sin_a)),
        calcAddImVec2(center, ImRotate(imgui.ImVec2(size.x*0.5, -size.y*0.5), cos_a, sin_a)),
        calcAddImVec2(center, ImRotate(imgui.ImVec2(size.x*0.5, size.y*0.5), cos_a, sin_a)),
        calcAddImVec2(center, ImRotate(imgui.ImVec2(-size.x*0.5, size.y*0.5), cos_a, sin_a))
    }
    local uvs = {imgui.ImVec2(0,0), imgui.ImVec2(1,0), imgui.ImVec2(1,1), imgui.ImVec2(0,1)}
    local color = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, alpha))
    local dl = imgui.GetWindowDrawList()
    local function draw()
        dl:AddImageQuad(tex_id, pos[1], pos[2], pos[3], pos[4], uvs[1], uvs[2], uvs[3], uvs[4], color)
    end
    local left, top, right, bottom = bounds[1], bounds[2], bounds[3], bounds[4]
    -- Pixel-aligned scissor rows keep the rotated UVs and clip the map corners.
    local radius = math.min(AFH_UI.Theme.window_radius, (right-left)*0.5, (bottom-top)*0.5)
    local rows = math.ceil(radius)
    local function strip(y0, y1, inset)
        dl:PushClipRect(imgui.ImVec2(left + inset, y0), imgui.ImVec2(right - inset, y1), true)
        draw()
        dl:PopClipRect()
    end
    for row = 0, rows - 1 do
        local d = math.max(0, radius - row - 0.5)
        local inset = math.floor(radius - math.sqrt(radius*radius - d*d) + 0.5)
        strip(top + row, top + row + 1, inset)
        strip(bottom - row - 1, bottom - row, inset)
    end
    strip(top + rows, bottom - rows, 0)
end

function sampev.onSetCheckpoint(position)
    checkpoint = {active = true, x = position.x, y = position.y, z = position.z}
    -- Don't print spam
end

function sampev.onDisableCheckpoint()
    checkpoint.active = false
    -- DON'T clear path here - /find disables and re-enables rapidly
end

function sampev.onSetRaceCheckpoint(cpType, position)
    raceCheckpoint = {active = true, x = position.x, y = position.y, z = position.z}
end

function sampev.onDisableRaceCheckpoint()
    raceCheckpoint.active = false
    -- DON'T clear path here either
end

function sampev.onSetMapIcon(iconId, position, type, color, style)
    mapIcons[iconId] = {
        x = position.x,
        y = position.y,
        z = position.z,
        type = type,
        color = color,
        style = style
    }
end

function sampev.onRemoveMapIcon(iconId)
    mapIcons[iconId] = nil
end

-- Helper function to convert ABGR color to RGBA values (SA-MP uses ABGR)
local function abgrToRgba(abgrColor)
    local a = bit.band(bit.rshift(abgrColor, 24), 0xFF) / 255
    local b = bit.band(bit.rshift(abgrColor, 16), 0xFF) / 255  -- Blue is in the "R" position
    local g = bit.band(bit.rshift(abgrColor, 8), 0xFF) / 255
    local r = bit.band(abgrColor, 0xFF) / 255  -- Red is in the "B" position
    -- Boost for visibility
    r = math.min(1, r * 1.3)
    g = math.min(1, g * 1.3)
    b = math.min(1, b * 1.3)
    return r, g, b, a
end

-- Gang Zone Events
function sampev.onCreateGangZone(zoneId, squareStart, squareEnd, color)
    local r, g, b, a = abgrToRgba(color)
    gangZones[zoneId] = {
        minX = squareStart.x, minY = squareStart.y,
        maxX = squareEnd.x, maxY = squareEnd.y,
        -- Pre-calculated colors
        r = r, g = g, b = b, a = a,
        fillAlpha = math.max(a * 0.9, 0.6),  -- More visible fill
        -- Other
        flashing = false,
        flashR = 0, flashG = 0, flashB = 0, flashA = 0
    }
end

function sampev.onGangZoneDestroy(zoneId)
    gangZones[zoneId] = nil
end

function sampev.onGangZoneFlash(zoneId, color)
    if gangZones[zoneId] then
        gangZones[zoneId].flashing = true
        local r, g, b, a = abgrToRgba(color)
        gangZones[zoneId].flashR = r
        gangZones[zoneId].flashG = g
        gangZones[zoneId].flashB = b
        gangZones[zoneId].flashA = a
    end
end

function sampev.onGangZoneStopFlash(zoneId)
    if gangZones[zoneId] then
        gangZones[zoneId].flashing = false
    end
end

local function drawGangZones(draw_list, sizeMap, offsetX, offsetY, winPosX, winPosY, winSize, centerX, centerY, angle)
    draw_list:PushClipRect(imgui.ImVec2(winPosX, winPosY), imgui.ImVec2(winPosX + winSize, winPosY + winSize), true)
    for _, zone in pairs(gangZones) do
        local visible = zone.flashing and config.settings.showFlashingZones ~= false or
            (not zone.flashing and config.settings.showGangZones == true)
        if visible then
            local function project(x, y)
                local point = rotateVector({winPosX + (MAP_HALF + x) * sizeMap / MAP_SIZE - offsetX - centerX,
                    winPosY + (MAP_HALF - y) * sizeMap / MAP_SIZE - offsetY - centerY}, angle)
                return imgui.ImVec2(point[1] + centerX, point[2] + centerY)
            end
            local a, cornerB = project(zone.minX, zone.minY), project(zone.maxX, zone.minY)
            local c, d = project(zone.maxX, zone.maxY), project(zone.minX, zone.maxY)
            local flash = zone.flashing and math.floor(os.clock() * 2) % 2 == 0
            local r, g, b = zone.r, zone.g, zone.b
            if flash then r, g, b = zone.flashR, zone.flashG, zone.flashB end
            local alpha = zone.flashing and (flash and 0.48 or 0.16) or 0.18
            local fill = imgui.GetColorU32Vec4(imgui.ImVec4(r, g, b, alpha))
            local border = imgui.GetColorU32Vec4(imgui.ImVec4(r, g, b, 0.85))
            draw_list:AddQuadFilled(a, cornerB, c, d, fill)
            draw_list:AddQuad(a, cornerB, c, d, border, 1.5)
        end
    end
    draw_list:PopClipRect()
end

local function drawMap(frame)
    if not texturesAttempted then
    texturesAttempted = true
    -- Load textures
    map_img = vcPath and imgui.CreateTextureFromFile(vcPath)
    sa_img = saPath and imgui.CreateTextureFromFile(saPath)
    if sa_img then
        local ok,texture = pcall(loadToyTexture)
        if ok and texture and texture ~= 0 and texture ~= ffi.NULL then toyTexture = texture end
    end
    
    if not selectedTexture(config.settings.mapWorld) then
        mapChat(mapUtf8("{FF8080}[Карта] Не удалось загрузить текстуры карты."), -1)
        window_state[0] = false return
    end
    end
    if not selectedTexture(config.settings.mapWorld) then return end
    frame.HideCursor = true
    frame.LockPlayer = false
    -- Map Window
    if not window_state[0] or not config.settings.enabled then return end
    
    local X, Y = getScreenResolution()
    
    -- Larger size when M held, smaller when just checkpoint
    local winSize
    local posX, posY
    
    if enlargedMode then
        -- Enlarged: size based on setting
        local sizeMultipliers = { 0.6, 0.7, 0.8, 0.9 }
        local sizeIndex = (config.settings.enlargedMapSize or 0) + 1
        if sizeIndex < 1 or sizeIndex > 4 then sizeIndex = 1 end
        winSize = math.min(X, Y) * sizeMultipliers[sizeIndex]
        
        if config.settings.centerEnlargedMap then
            -- Center of screen
            posX = X / 2
            posY = Y / 2
        else
            -- Bottom-left corner (default)
            posX = winSize/2 + 20
            posY = Y - winSize/2 - 20
        end
    else
        -- Normal: larger map on left side
        winSize = RadarSize * 4  -- Bigger default size
        posX = winSize/2 + 100
        posY = Y - winSize/2 - 20
    end
    
    imgui.SetNextWindowSize(imgui.ImVec2(winSize, winSize), imgui.Cond.Always)
    imgui.SetNextWindowPos(imgui.ImVec2(posX, posY), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
    
    imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, AFH_UI.Theme.window_radius)
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(0,0))
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, imgui.ImVec2(0,0))
    AFH_UI.Components.Begin("##AFH_FAST_MAP", window_state, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar +
        imgui.WindowFlags.NoMove + imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoFocusOnAppearing + 
        imgui.WindowFlags.NoInputs + imgui.WindowFlags.NoBringToFrontOnFocus)
    
    local draw_list = imgui.GetWindowDrawList()
    
    -- Zoom level: smaller value = more zoomed out (shows more area)
    local sizeMap
    if enlargedMode then
        sizeMap = winSize * (zoomActive and 4 or 1)
    else
        sizeMap = X * 0.6   -- Normal zoom
    end
    local x, y = getCharCoordinates(PLAYER_PED)
    local mapX = x < 0 and (MAP_HALF - math.abs(x)) or (MAP_HALF + x)
    local mapY = y < 0 and (MAP_HALF + math.abs(y)) or (MAP_HALF - y)
    local offsetX = (mapX / (MAP_SIZE/sizeMap)) - (imgui.GetWindowSize().x/2)
    local offsetY = (mapY / (MAP_SIZE/sizeMap)) - (imgui.GetWindowSize().y/2)
    
    -- The zoomed view keeps the player centered even near the edge.
    if enlargedMode and not zoomActive then
        local maxOffset = sizeMap - winSize
        offsetX = math.max(0, math.min(offsetX, maxOffset))
        offsetY = math.max(0, math.min(offsetY, maxOffset))
    end
    local winPosX, winPosY = imgui.GetWindowPos().x, imgui.GetWindowPos().y
    local winW, winH = imgui.GetWindowSize().x, imgui.GetWindowSize().y
    local centerX, centerY = winPosX + winW/2, winPosY + winH/2
    
    -- Rotation angle: rotate in normal mode, no rotation in enlarged mode
    local angle
    if enlargedMode then
        angle = 0  -- No rotation when M pressed
    else
        angle = math.rad(returnAngle())  -- Rotate with camera
    end
    
    -- Draw map (with transparency)
    local mapAlpha = (config.settings.mapOpacity or 100) / 100
    local rv = rotateVector({winPosX + sizeMap/2 - offsetX - centerX, winPosY + sizeMap/2 - offsetY - centerY}, angle)
    
    -- Select map based on style setting
    local selectedMap = selectedTexture(config.settings.mapWorld)
    
    ImageRotated(selectedMap, imgui.ImVec2(rv[1] + centerX, rv[2] + centerY), imgui.ImVec2(sizeMap, sizeMap),
                 angle, mapAlpha, {math.floor(winPosX), math.floor(winPosY), math.floor(winPosX + winW), math.floor(winPosY + winH)})
    drawGangZones(draw_list, sizeMap, offsetX, offsetY, winPosX, winPosY, winSize, centerX, centerY, angle)
    
    -- Project both bookmarks and toys with the same zoom, offset and rotation.
    local function projectPoint(point)
        local mx, my = MAP_HALF + point[1], MAP_HALF - point[2]
        local v = rotateVector({winPosX + mx * sizeMap / MAP_SIZE - offsetX - centerX,
            winPosY + my * sizeMap / MAP_SIZE - offsetY - centerY}, angle)
        return v[1] + centerX, v[2] + centerY
    end
    if config.settings.mapWorld == 1 and config.settings.showToyPoints ~= false then
        drawToys(draw_list, projectPoint, winPosX, winPosY, winW, winH, zoomActive)
    end

    -- Draw path - connected line with small dots
    local LINE_COLORS = {
        imgui.ImVec4(1, 0, 0, 1),       -- Red
        imgui.ImVec4(0.2, 0.5, 1, 1),   -- Blue
        imgui.ImVec4(0.2, 0.9, 0.3, 1), -- Green
        imgui.ImVec4(1, 0.9, 0.1, 1),   -- Yellow
        imgui.ImVec4(0.7, 0.3, 1, 1),   -- Purple
        imgui.ImVec4(1, 0.5, 0, 1),     -- Orange
        imgui.ImVec4(0, 0.9, 1, 1),     -- Cyan
        imgui.ImVec4(1, 1, 1, 1)        -- White
    }
    local gpsColor = imgui.GetColorU32Vec4(LINE_COLORS[config.settings.lineColorIndex + 1] or LINE_COLORS[1])
    local gpsOutline = imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 0.7))  -- Dark outline for visibility
    local lineThickness = 3  -- Medium line
    local outlineThickness = 4.5  -- Thin outline behind the line
    
    -- Draw line from player position to first waypoint
    if #displayPath > 0 then
        -- Calculate player screen position
        local playerScreenX, playerScreenY
        if enlargedMode then
            playerScreenX = winPosX + (mapX / (MAP_SIZE/sizeMap)) - offsetX
            playerScreenY = winPosY + (mapY / (MAP_SIZE/sizeMap)) - offsetY
        else
            playerScreenX = centerX
            playerScreenY = centerY
        end
        
        -- Get first waypoint position
        local firstWP = displayPath[1]
        local fpv = rotateVector({winPosX + firstWP[1]*(sizeMap/500) - offsetX - centerX, winPosY + firstWP[2]*(sizeMap/500) - offsetY - centerY}, angle)
        local firstPoint = imgui.ImVec2(fpv[1] + centerX, fpv[2] + centerY)
        local playerPoint = imgui.ImVec2(playerScreenX, playerScreenY)
        
        -- Draw outline and line from player to first waypoint
        draw_list:AddLine(playerPoint, firstPoint, gpsOutline, outlineThickness)
        draw_list:AddLine(playerPoint, firstPoint, gpsColor, lineThickness)
    end
    
    -- Draw cursor (player position)
    local cursorX, cursorY
    local cursorSize
    if enlargedMode then
        -- In enlarged mode, calculate actual player position on map
        local playerPosX = winPosX + (mapX / (MAP_SIZE/sizeMap)) - offsetX
        local playerPosY = winPosY + (mapY / (MAP_SIZE/sizeMap)) - offsetY
        cursorX, cursorY = playerPosX, playerPosY
        -- Scale cursor size based on map size (bigger map = bigger cursor)
        local sizeMultipliers = { 14, 16, 18, 20 }  -- For 60%, 70%, 80%, 90%
        local sizeIndex = (config.settings.enlargedMapSize or 0) + 1
        if sizeIndex < 1 or sizeIndex > 4 then sizeIndex = 1 end
        cursorSize = sizeMultipliers[sizeIndex]
    else
        -- In normal mode, player is always at center
        cursorX, cursorY = centerX, centerY
        cursorSize = 18  -- Size for normal view
    end
    local cursorAngle = -math.rad(getCharHeading(PLAYER_PED)) + angle
    
    -- Draw arrow with code (more visible than image)
    local cos_a, sin_a = math.cos(cursorAngle), math.sin(cursorAngle)
    local function rotatePoint(px, py)
        return cursorX + px * cos_a - py * sin_a, cursorY + px * sin_a + py * cos_a
    end
    
    -- Arrow triangle points (pointing up by default)
    local tipX, tipY = rotatePoint(0, -cursorSize)  -- Top point
    local leftX, leftY = rotatePoint(-cursorSize * 0.6, cursorSize * 0.6)  -- Bottom left
    local rightX, rightY = rotatePoint(cursorSize * 0.6, cursorSize * 0.6)  -- Bottom right
    local backX, backY = rotatePoint(0, cursorSize * 0.2)  -- Back indent for arrow shape
    
    -- Arrow colors (same order as LINE_COLORS but with purple-pink)
    local ARROW_COLORS = {
        imgui.ImVec4(1, 0.2, 0.2, 1),     -- Red
        imgui.ImVec4(0.3, 0.6, 1, 1),     -- Blue
        imgui.ImVec4(0.2, 1, 0.3, 1),     -- Green
        imgui.ImVec4(1, 0.95, 0.2, 1),    -- Yellow
        imgui.ImVec4(1, 0.3, 0.8, 1),     -- Purple-Pink (default)
        imgui.ImVec4(1, 0.6, 0.1, 1),     -- Orange
        imgui.ImVec4(0.2, 1, 1, 1),       -- Cyan
        imgui.ImVec4(1, 1, 1, 1)          -- White
    }
    local arrowColorIdx = (config.settings.arrowColorIndex or 4) + 1
    local arrowColor = imgui.GetColorU32Vec4(ARROW_COLORS[arrowColorIdx] or ARROW_COLORS[5])
    local outlineColor = imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 1))  -- Black outline
    
    -- Draw outline first (thicker)
    draw_list:AddTriangleFilled(
        imgui.ImVec2(tipX, tipY),
        imgui.ImVec2(leftX, leftY),
        imgui.ImVec2(backX, backY),
        outlineColor
    )
    draw_list:AddTriangleFilled(
        imgui.ImVec2(tipX, tipY),
        imgui.ImVec2(backX, backY),
        imgui.ImVec2(rightX, rightY),
        outlineColor
    )
    
    -- Draw arrow slightly smaller on top
    local scale = 0.85
    local tipX2, tipY2 = rotatePoint(0, -cursorSize * scale)
    local leftX2, leftY2 = rotatePoint(-cursorSize * 0.6 * scale, cursorSize * 0.6 * scale)
    local rightX2, rightY2 = rotatePoint(cursorSize * 0.6 * scale, cursorSize * 0.6 * scale)
    local backX2, backY2 = rotatePoint(0, cursorSize * 0.2 * scale)
    
    draw_list:AddTriangleFilled(
        imgui.ImVec2(tipX2, tipY2),
        imgui.ImVec2(leftX2, leftY2),
        imgui.ImVec2(backX2, backY2),
        arrowColor
    )
    draw_list:AddTriangleFilled(
        imgui.ImVec2(tipX2, tipY2),
        imgui.ImVec2(backX2, backY2),
        imgui.ImVec2(rightX2, rightY2),
        arrowColor
    )
    
    -- Draw target marker (bigger, different color)
    if checkpoint.active or raceCheckpoint.active then
        local tx = checkpoint.active and checkpoint.x or raceCheckpoint.x
        local ty = checkpoint.active and checkpoint.y or raceCheckpoint.y
        local tz = checkpoint.active and checkpoint.z or raceCheckpoint.z
        local tmx = tx < 0 and (MAP_HALF - math.abs(tx)) or (MAP_HALF + tx)
        local tmy = ty < 0 and (MAP_HALF + math.abs(ty)) or (MAP_HALF - ty)
        local bv = rotateVector({winPosX + tmx/(MAP_SIZE/sizeMap) - offsetX - centerX, winPosY + tmy/(MAP_SIZE/sizeMap) - offsetY - centerY}, angle)
        local targetColor = imgui.GetColorU32Vec4(imgui.ImVec4(1, 0, 0, 1))  -- Red
        draw_list:AddCircleFilled(imgui.ImVec2(bv[1] + centerX, bv[2] + centerY), 6, targetColor)
        draw_list:AddCircle(imgui.ImVec2(bv[1] + centerX, bv[2] + centerY), 8, targetColor, 12, 2)
        
        -- Calculate and display distance
        local px, py, pz = getCharCoordinates(PLAYER_PED)
        local dist = math.sqrt((px - tx)^2 + (py - ty)^2 + (pz - tz)^2)
        local distText
        if dist >= 1000 then
            distText = string.format(mapUtf8("%.1f км"), dist / 1000)
        else
            distText = string.format(mapUtf8("%.0f м"), dist)
        end
        
        -- Draw distance text at bottom of map
        local textSize = imgui.CalcTextSize(distText)
        local scale = 1.5  -- Make text bigger
        local scaledW = textSize.x * scale
        local scaledH = textSize.y * scale
        local textX = winPosX + (winSize - scaledW) / 2
        local textY = winPosY + winSize - scaledH - 15
        
        -- Background
        draw_list:AddRectFilled(
            imgui.ImVec2(textX - 8, textY - 4),
            imgui.ImVec2(textX + scaledW + 8, textY + scaledH + 4),
            imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 0.8)),
            4  -- rounded corners
        )
        
        -- Text (draw at 1.5x scale by drawing 3 copies offset slightly for thickness)
        local textColor = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, 1))
        imgui.SetWindowFontScale(scale)
        draw_list:AddText(imgui.ImVec2(textX, textY), textColor, distText)
        imgui.SetWindowFontScale(1.0)
    else
        -- Draw marker for custom map marker (target blip) when no checkpoint active
        local blipRes, blipX, blipY = getTargetBlipCoordinates()
        if blipRes then
            local tmx = blipX < 0 and (MAP_HALF - math.abs(blipX)) or (MAP_HALF + blipX)
            local tmy = blipY < 0 and (MAP_HALF + math.abs(blipY)) or (MAP_HALF - blipY)
            local bv = rotateVector({winPosX + tmx/(MAP_SIZE/sizeMap) - offsetX - centerX, winPosY + tmy/(MAP_SIZE/sizeMap) - offsetY - centerY}, angle)
            local markerPos = imgui.ImVec2(bv[1] + centerX, bv[2] + centerY)
            
            local targetColor = imgui.GetColorU32Vec4(imgui.ImVec4(1, 0.2, 0.2, 1))
            draw_list:AddCircleFilled(markerPos, 6, targetColor)
            draw_list:AddCircle(markerPos, 8, targetColor, 12, 2)

            -- Calculate and display distance
            local px, py, _ = getCharCoordinates(PLAYER_PED)
            local dist = math.sqrt((px - blipX)^2 + (py - blipY)^2)
            local distText
            if dist >= 1000 then
                distText = string.format(mapUtf8("%.1f км"), dist / 1000)
            else
                distText = string.format(mapUtf8("%.0f м"), dist)
            end
            
            -- Draw distance text at bottom of map
            local textSize = imgui.CalcTextSize(distText)
            local scale = 1.5
            local scaledW = textSize.x * scale
            local scaledH = textSize.y * scale
            local textX = winPosX + (winSize - scaledW) / 2
            local textY = winPosY + winSize - scaledH - 15
            
            draw_list:AddRectFilled(
                imgui.ImVec2(textX - 8, textY - 4),
                imgui.ImVec2(textX + scaledW + 8, textY + scaledH + 4),
                imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 0.8)),
                4
            )
            
            local textColor = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, 1))
            imgui.SetWindowFontScale(scale)
            draw_list:AddText(imgui.ImVec2(textX, textY), textColor, distText)
            imgui.SetWindowFontScale(1.0)
        end
    end
    
    -- Server position markers may be GPS destinations. Render circles, not squares.
    -- Do not choose one as the route target: multiple server markers may coexist.
    for _, icon in pairs(mapIcons) do
        if icon.type == 0 then
            local mx, my = MAP_HALF + icon.x, MAP_HALF - icon.y
            local v = rotateVector({winPosX + mx * sizeMap / MAP_SIZE - offsetX - centerX,
                winPosY + my * sizeMap / MAP_SIZE - offsetY - centerY}, angle)
            local pos = imgui.ImVec2(v[1] + centerX, v[2] + centerY)
            if pos.x >= winPosX and pos.x <= winPosX + winSize and
                pos.y >= winPosY and pos.y <= winPosY + winSize then
                local r = bit.band(bit.rshift(icon.color, 24), 255) / 255
                local g = bit.band(bit.rshift(icon.color, 16), 255) / 255
                local b = bit.band(bit.rshift(icon.color, 8), 255) / 255
                local color = imgui.GetColorU32Vec4(imgui.ImVec4(r, g, b, 1))
                draw_list:AddCircleFilled(pos, 6, color, 20)
                draw_list:AddCircle(pos, 8, imgui.GetColorU32Vec4(imgui.ImVec4(1,1,1,1)), 20, 2)
            end
        end
    end

    local world = config.settings.mapWorld == 0 and 0 or 1
    local iconFont = AFH_UI.Theme.fonts and AFH_UI.Theme.fonts.pie_icon or AFH_UI.Theme.icon_font
    local icons = host.icons
    local canUseIcons = iconFont and icons and type(draw_list.AddTextFontPtr) == 'function'
    if canUseIcons then canUseIcons = pcall(imgui.PushFont, iconFont) end
    local layers = {
        {world == 1 and config.settings.showGhettoSeeds ~= false, pointList(1, 4), 'CANNABIS', 0.2, 1, 0.3},
        {world == 1 and config.settings.showGhettoDrags ~= false, pointList(1, 5), 'BOOKMARK', 1, 0.75, 0.1},
        {config.settings.showTheftPoints ~= false, theftList(world), 'CAR_SIDE', 1, 0.24, 0.24}
    }
    local outline = imgui.GetColorU32Vec4(imgui.ImVec4(0.02, 0.03, 0.05, 0.95))
    local radius, iconSize = 9, 12
    local fontScale = canUseIcons and iconSize / math.max(1, imgui.GetFontSize())
    for _, layer in ipairs(layers) do
        if layer[1] then
            local glyph = canUseIcons and icons[layer[3]]
            local bounds = glyph and imgui.CalcTextSize(glyph)
            local color = imgui.GetColorU32Vec4(imgui.ImVec4(layer[4], layer[5], layer[6], 1))
            for _, point in ipairs(layer[2]) do
                local px, py = projectPoint(point)
                if px >= winPosX + radius and px <= winPosX + winW - radius
                    and py >= winPosY + radius and py <= winPosY + winH - radius then
                    local pos = imgui.ImVec2(px, py)
                    if bounds then
                        draw_list:AddCircleFilled(pos, radius, outline, 14)
                        draw_list:AddTextFontPtr(iconFont, iconSize,
                            imgui.ImVec2(px - bounds.x * fontScale * 0.5, py - bounds.y * fontScale * 0.5), color, glyph)
                    else
                        draw_list:AddCircleFilled(pos, 5, outline, 12)
                        draw_list:AddCircleFilled(pos, 4, color, 12)
                    end
                end
            end
        end
    end
    if canUseIcons then imgui.PopFont() end

    -- Draw border
    draw_list:AddRect(imgui.ImVec2(winPosX, winPosY), imgui.ImVec2(winPosX + winSize, winPosY + winSize), imgui.GetColorU32Vec4(imgui.ImVec4(1,1,1,1)), 10, 0, 10)
    
    AFH_UI.Components.End()
    imgui.PopStyleVar(3)
end

function R.drawTab()
    if imgui.BeginChild('##AFH_FAST_MAP_SETTINGS', imgui.ImVec2(0,0), false) then
        local enabled = imgui.new.bool(config.settings.enabled)
        if AFH_UI.Components.Checkbox(mapUtf8('Включить Fast Map'), enabled) then config.settings.enabled = enabled[0] saveConfig() end
        if AFH_UI.Components.Button(R.help and mapUtf8('Настройки карты') or mapUtf8('Справка по карте')) then R.help = not R.help end
        if R.help then
            for _, section in ipairs(MAP_HELP_SECTIONS) do
                imgui.Separator()
                imgui.TextUnformatted(section.title)
                for _, row in ipairs(section.rows) do imgui.TextWrapped('%s - %s', row[1], row[2]) end
                imgui.TextWrapped('%s', section.note)
            end
        else
        -- Header
        imgui.Text(mapUtf8("GPS: прямая линия до цели"))

        imgui.Spacing()

        -- Line Color
        imgui.AlignTextToFramePadding()
        imgui.Text(mapUtf8("Цвет линии:"))
        imgui.SameLine(imgui.GetWindowWidth() - 180)
        imgui.PushItemWidth(160)
        local lineColorCombo = imgui.new.int(config.settings.lineColorIndex)
        if combo("##linecolor", lineColorCombo, {mapUtf8("Красный"), mapUtf8("Синий"), mapUtf8("Зелёный"), mapUtf8("Жёлтый"), mapUtf8("Фиолетовый"), mapUtf8("Оранжевый"), mapUtf8("Голубой"), mapUtf8("Белый")}, 8) then
            config.settings.lineColorIndex = lineColorCombo[0]
            saveConfig()
        end
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8("Цвет линии GPS на карте."))
        end
        imgui.PopItemWidth()
        
        imgui.Spacing()
        
        -- Arrow Color
        imgui.AlignTextToFramePadding()
        imgui.Text(mapUtf8("Цвет стрелки:"))
        imgui.SameLine(imgui.GetWindowWidth() - 180)
        imgui.PushItemWidth(160)
        local arrowColorCombo = imgui.new.int(config.settings.arrowColorIndex or 4)
        if combo("##arrowcolor", arrowColorCombo, {mapUtf8("Красный"), mapUtf8("Синий"), mapUtf8("Зелёный"), mapUtf8("Жёлтый"), mapUtf8("Розовый"), mapUtf8("Оранжевый"), mapUtf8("Голубой"), mapUtf8("Белый")}, 8) then
            config.settings.arrowColorIndex = arrowColorCombo[0]
            saveConfig()
        end
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8("Цвет стрелки персонажа."))
        end
        imgui.PopItemWidth()
        
        imgui.Spacing()
        
        -- Map Key
        imgui.AlignTextToFramePadding()
        imgui.Text(mapUtf8("Клавиша карты:"))
        imgui.SameLine(imgui.GetWindowWidth() - 180)
        imgui.PushItemWidth(160)
        captureKey('mapKey')
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8("Удерживайте клавишу для просмотра карты. Нажмите дважды и удерживайте второе нажатие для приближения x4."))
        end
        imgui.PopItemWidth()
        
        imgui.Spacing()
        
        -- Enlarged Map Size
        imgui.AlignTextToFramePadding()
        imgui.Text(mapUtf8("Размер карты:"))
        imgui.SameLine(imgui.GetWindowWidth() - 180)
        imgui.PushItemWidth(160)
        local enlargedSizeCombo = imgui.new.int(config.settings.enlargedMapSize or 0)
        if combo("##enlargedsize", enlargedSizeCombo, {"60%", "70%", "80%", "90%"}, 4) then
            config.settings.enlargedMapSize = enlargedSizeCombo[0]
            saveConfig()
        end
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8("Размер карты при удержании выбранной клавиши."))
        end
        imgui.PopItemWidth()
        
        imgui.Spacing()
        
        -- Center Enlarged Map option
        local centerMapBool = imgui.new.bool(config.settings.centerEnlargedMap or false)
        if AFH_UI.Components.Checkbox(mapUtf8("Карта по центру экрана"), centerMapBool) then
            config.settings.centerEnlargedMap = centerMapBool[0]
            saveConfig()
        end
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8("Показывать карту по центру экрана.\nИначе она находится в левом нижнем углу."))
        end
        
        imgui.Spacing()
        
        -- Map Opacity
        imgui.AlignTextToFramePadding()
        imgui.Text(mapUtf8("Непрозрачность:"))
        imgui.SameLine(imgui.GetWindowWidth() - 180)
        imgui.PushItemWidth(130)
        local opacityFloat = imgui.new.float(config.settings.mapOpacity or 100)
        if AFH_UI.Components.SliderFloat("##opacity", opacityFloat, 20, 100, "%.0f%%") then
            config.settings.mapOpacity = math.floor(opacityFloat[0])
            saveConfig()
        end
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8("Непрозрачность изображения карты (20–100%)."))
        end
        imgui.PopItemWidth()
        
        imgui.Spacing()
        
        local worldChoice = imgui.new.int(config.settings.mapWorld == 0 and 0 or 1)
        if combo(mapUtf8("Карта"), worldChoice, {mapUtf8("Вайс-Сити"), mapUtf8("Сан-Андреас")}, 2) then
            config.settings.mapWorld = worldChoice[0]
            updateMapWorld()
            displayPath = {}
            saveConfig()
        end
        local flashingZones = imgui.new.bool(config.settings.showFlashingZones ~= false)
        if AFH_UI.Components.Checkbox(mapUtf8('Мигающие зоны'), flashingZones) then
            config.settings.showFlashingZones = flashingZones[0]
            saveConfig()
        end
        imgui.Spacing()
        imgui.Separator()
        imgui.Spacing()

        local pointsVisible = imgui.new.bool(config.settings.showTheftPoints ~= false)
        if AFH_UI.Components.Checkbox(mapUtf8("Точки угонок"), pointsVisible) then
            config.settings.showTheftPoints = pointsVisible[0]
            saveConfig()
        end
        
        local seedsVisible = imgui.new.bool(config.settings.showGhettoSeeds ~= false)
        if AFH_UI.Components.Checkbox(mapUtf8('Семена укропа'), seedsVisible) then
            config.settings.showGhettoSeeds = seedsVisible[0]
            saveConfig()
        end
        imgui.Spacing()
        local dragsVisible = imgui.new.bool(config.settings.showGhettoDrags ~= false)
        if AFH_UI.Components.Checkbox(mapUtf8('Закладки'), dragsVisible) then
            config.settings.showGhettoDrags = dragsVisible[0]
            saveConfig()
        end
        imgui.Spacing()

        local toysVisible = imgui.new.bool(config.settings.showToyPoints ~= false)
        if AFH_UI.Components.Checkbox(mapUtf8('Ёлочные игрушки'), toysVisible) then
            config.settings.showToyPoints = toysVisible[0]
            saveConfig()
        end
        if imgui.IsItemHovered() then
            AFH_UI.Components.SetTooltip(mapUtf8('Сан-Андреас. Красные точки с карты AHER показывают примерные места появления игрушек.'))
        end
        imgui.Spacing()

        if AFH_UI.Components.Button(mapUtf8('Убрать маршрут')) then clearRoute() end
        imgui.Spacing()


        end
    end
    imgui.EndChild()
end
function R.wantedKeyConflict(key)
    return (config.settings.enabled and tonumber(config.settings.mapKey) == key)
end
function R.destroy()
    for _, texture in pairs({map_img, sa_img, toyTexture}) do pcall(imgui.ReleaseTexture, texture) end
    map_img, sa_img, toyTexture = nil, nil, nil
    texturesAttempted = false
end
imgui.OnFrame(function() return window_state[0] and config.settings.enabled and host.spawned and host.spawned() end, drawMap)
return R
end,
}
-- AFH addon complete
