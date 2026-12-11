-- AFH addon chat_filter
return {
    ["lib.afh_chat_filter"] = function(...)
-- Arizona advertisement formats documented by qrluke/adblock.
-- Source https://github.com/qrluke/adblock/blob/master/!adblock.lua
-- Server text and this module use CP1251.
local F = {}
local AD_COLOR = 1941201407

local function clean(text)
    return (text:gsub('{%x%x%x%x%x%x%x%x}', ''):gsub('{%x%x%x%x%x%x}', '')
        :gsub('%s+', ' '):match('^%s*(.-)%s*$'))
end

local function category(text, color)
    if type(text) ~= 'string' then return false end
    local line = clean(text)
    -- VIP advertisements retain the same sender and phone fields.
    line = line:gsub('^:uf23c:%s*', ''):gsub('^%[VIP%]%s*', '')
    if line:match('^Объявление: .+ Отправил[а]?: [%w_%.%[%]%(%)$@=]+%[%d+%] Тел%. [%d%-]+%.?$') then
        return true, 'advertisement'
    end
    local unsigned = tonumber(color)
    if unsigned then unsigned = unsigned % 4294967296 end
    -- The secondary News line has no advertisement body or telephone number.
    -- Requiring both its server color and News attribution avoids normal chat.
    if (unsigned == AD_COLOR or text:find('{C17C2D}', 1, true)) and
        (line:match('^Объявление .+сотрудник СМИ') or line:match('^Отредактировал[а]? сотрудник СМИ')) then
        return true, 'editor'
    end
    return false
end

local cfg, host
local input, flag, errorText
function F.init(config, context)
    cfg, host = config, context
    if type(cfg.chat_filter_rules) ~= 'table' then
        cfg.chat_filter_rules = {
            {kind = 'advertisement', enabled = true, label = 'Обычные и VIP-объявления'},
            {kind = 'editor', enabled = true, label = 'Строки редактора СМИ'}
        }
        host.save()
    end
end

local function normalized(text)
    text = host.normalize(text)
    return host.lower(clean(text))
end

function F.addRule(text)
    local phrase = clean(host.normalize(text))
    if phrase == '' then return false, 'Введите фразу.' end
    for _, rule in ipairs(cfg.chat_filter_rules) do
        if rule.phrase and normalized(rule.phrase) == normalized(phrase) then
            return false, 'Такая фраза уже есть.'
        end
    end
    table.insert(cfg.chat_filter_rules, {phrase = phrase, enabled = true})
    host.save()
    return true
end

function F.shouldHide(text, color)
    if type(text) ~= 'string' then return false end
    local normalizedText = host.normalize(text)
    local body = host.lower(clean(normalizedText))
    local _, kind = category(normalizedText, color)
    for _, rule in ipairs(cfg.chat_filter_rules) do
        if rule.enabled ~= false then
            if (kind and rule.kind == kind) or
                (type(rule.phrase) == 'string' and rule.phrase ~= '' and
                 body:find(normalized(rule.phrase), 1, true)) then
                return true
            end
        end
    end
    return false
end

function F.draw()
    local imgui, u8 = host.imgui, host.utf8
    input = input or imgui.new.char[256]()
    flag = flag or imgui.new.bool()
    flag[0] = cfg.hide_chat_ads ~= false
    if imgui.Checkbox(u8('Включить очистку чата'), flag) then
        cfg.hide_chat_ads = flag[0]
        host.save()
    end
    imgui.TextWrapped('%s', u8('Новые сообщения скрываются при совпадении с любым включённым правилом. Своя фраза ищется в любой части сообщения без учёта регистра.'))
    imgui.InputTextWithHint('##chat_filter_phrase', u8('Фраза для скрытия'), input, 256)
    imgui.SameLine()
    if imgui.Button(u8('Добавить')) then
        local added, err = F.addRule(host.string(input))
        errorText = err
        if added then input[0] = 0 end
    end
    if errorText then imgui.TextDisabled('%s', u8(errorText)) end
    if imgui.BeginChild('##chat_filter_rules', imgui.ImVec2(0, 0), false) then
        local remove
        for index, rule in ipairs(cfg.chat_filter_rules) do
            flag[0] = rule.enabled ~= false
            if imgui.Checkbox('##chat_rule_' .. index, flag) then
                rule.enabled = flag[0]
                host.save()
            end
            imgui.SameLine()
            if imgui.SmallButton(u8('Удалить') .. '##chat_remove_' .. index) then remove = index end
            imgui.SameLine()
            imgui.TextWrapped('%s', u8(rule.phrase or rule.label or rule.kind or ''))
        end
        if remove then
            table.remove(cfg.chat_filter_rules, remove)
            host.save()
        end
    end
    imgui.EndChild()
end

return F

end,
}
-- AFH addon complete
