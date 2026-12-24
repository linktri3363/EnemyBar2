--[[
    Procs panel for EnemyBar2 (ohShi's Abyssea, Voidwatch and Vagary messages, done EB2's way).
      Voidwatch: Blue / Red proc gauges.  Vagary: "<X> is the key to victory".

    Shows the hints Abyssea gives while you work a mob for its procs (red / yellow / blue lights,
    e.g. for Empyrean weapon and armor items):
        Weak to  Fire elemental magic      (extremely = red, highly = orange)
        Proc!  Linktri devastated the fiend
    Each line stays for a while (default 90s, //eb aby time) and the newest is at the bottom.
    It only appears when one of these messages arrives, and clears when you leave the zone.

    Reads the game's own chat messages, so don't filter them out.
    Message patterns as used by ohShi by Ricky Gall (BSD 3-Clause).
    Commands: //eb aby help. Move it in setup mode (//eb setup).
]]

local texts = require('texts')

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local C_LABEL = '\\cs(200,220,255)'
local C_VALUE = '\\cs(255,255,255)'
local C_DIM   = '\\cs(150,160,180)'
local C_PROC  = '\\cs(120,230,140)'
local C_HIGH  = '\\cs(255,165,0)'
local C_EXTREME = '\\cs(255,100,100)'
local C_GOLD  = '\\cs(255,215,120)'
local C_BLUE  = '\\cs(120,170,255)'
local C_RED   = '\\cs(255,110,110)'
local C_END   = '\\cr'
local MAX_LINES = 6

local DEFAULT_CFG = {pos = {x = 150, y = 680}, font = 'Grammara', font_size = 0, show = true, duration = 90}

Abyssea = {text = nil, cfg = nil, x = 0, y = 0, last_text = nil, lines = {}}

local function now() return os.clock() end
local function say(msg) windower.add_to_chat(207, 'EnemyBar Abyssea: ' .. msg) end
local function save() if settings and settings.save then settings:save() end end

local function capitalize(s) return (s:gsub('^%l', string.upper)) end

-- Strip FFXI chat control codes (0x1E/0x1F + one byte) and auto-translate brackets
local function clean(s)
    return (s:gsub('[\30\31].', ''):gsub('\239[\39\40]', ''))
end

-- Turn one chat line into a panel line, or nil if it's not an Abyssea message
function Abyssea.parse(line)
    line = clean(line or '')
    local level, what = line:match('The fiend appears(.-)vulnerable to ([^!]+)!')
    if what then
        level = level:gsub('%s', '')
        local col = level == 'extremely' and C_EXTREME or (level == 'highly' and C_HIGH or C_VALUE)
        local tag = level ~= '' and (C_DIM .. '  (' .. level .. ')' .. C_END) or ''
        return C_LABEL .. 'Weak to' .. C_END .. '  ' .. col .. capitalize(what) .. C_END .. tag
    end
    local who = line:match("^(%S+)'s attack devastates the fiend")
    if who then
        return C_PROC .. 'Proc!' .. C_END .. '  ' .. C_VALUE .. who .. C_END .. ' devastated the fiend'
    end
    -- Voidwatch: proc gauges
    local blue, red = line:match('Blue: (%d+)%% / Red: (%d+)%%')
    if blue then
        return C_LABEL .. 'Voidwatch' .. C_END .. '  ' .. C_BLUE .. 'Blue ' .. blue .. '%' .. C_END .. '  ' .. C_RED .. 'Red ' .. red .. '%' .. C_END
    end
    blue = line:match('Blue: (%d+)')
    if blue then return C_LABEL .. 'Voidwatch' .. C_END .. '  ' .. C_BLUE .. 'Blue ' .. blue .. '%' .. C_END end
    red = line:match('Red: (%d+)')
    if red then return C_LABEL .. 'Voidwatch' .. C_END .. '  ' .. C_RED .. 'Red ' .. red .. '%' .. C_END end
    -- Vagary: weakness hint
    local key = line:match('(%w+) is the key to victory')
    if key then
        return C_LABEL .. 'Vagary' .. C_END .. '  ' .. C_GOLD .. capitalize(key) .. C_END .. ' is the key to victory'
    end
    return nil
end

function Abyssea:add(line)
    self.lines[#self.lines + 1] = {text = line, at = now()}
    while #self.lines > MAX_LINES do table.remove(self.lines, 1) end
end

function Abyssea:destroyDisplay()
    if self.text then self.text:destroy() end
    self.text, self.last_text = nil, nil
end

function Abyssea:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.cfg = cfg
    for k, v in pairs(DEFAULT_CFG) do
        if cfg[k] == nil then cfg[k] = type(v) == 'table' and {x = v.x, y = v.y} or v end
    end
    self.x, self.y = cfg.pos.x or 0, cfg.pos.y or 0
    local size = cfg.font_size
    if not size or size <= 0 then
        size = settings and settings.points_bar and settings.points_bar.font_size or 9
        if size <= 0 then size = settings and settings.target_bar and settings.target_bar.font_size or 10 end
    end
    self.text = texts.new('', {
        pos = {x = self.x, y = self.y},
        text = {size = size, font = cfg.font, stroke = STROKE},
        flags = {bold = true, draggable = false, italic = false},
        bg = {visible = false},
    })
end

local DEMO = {
    C_LABEL .. 'Weak to' .. C_END .. '  ' .. C_EXTREME .. 'Fire elemental magic' .. C_END .. C_DIM .. '  (extremely)' .. C_END,
    C_PROC .. 'Proc!' .. C_END .. '  ' .. C_VALUE .. 'Linktri' .. C_END .. ' devastated the fiend',
}

function Abyssea:update(setup_mode)
    if not self.text then
        if settings and not settings.abyssea_bar then settings.abyssea_bar = DEFAULT_CFG end
        self:initialize(settings and settings.abyssea_bar or DEFAULT_CFG)
    end
    if not self.text or not self.cfg then return end
    local info = windower.ffxi.get_info()
    if not self.cfg.show or not info or not info.logged_in or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs) then
        self.text:hide()
        return
    end
    local shown = {}
    if setup_mode then
        shown = DEMO
    else
        local keep = tonumber(self.cfg.duration) or 90
        local t = now()
        for i = #self.lines, 1, -1 do
            if t - self.lines[i].at > keep then table.remove(self.lines, i) end
        end
        for _, l in ipairs(self.lines) do shown[#shown + 1] = l.text end
    end
    if #shown == 0 then self.text:hide() return end
    local str = C_GOLD .. 'Procs' .. C_END .. '\n' .. table.concat(shown, '\n')
    if str ~= self.last_text then
        self.text:text(str)
        self.last_text = str
    end
    self.text:pos(self.x, self.y)
    self.text:show()
end

function Abyssea:hover(x, y)
    return self.text ~= nil and self.text:visible() and self.text:hover(x, y) or false
end

function Abyssea:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    if self.text then self.text:pos(x, y) end
end

function Abyssea:handleCommand(args)
    local cmd = (args[1] or 'help'):lower()
    local cfg = self.cfg
    if not cfg then return end
    if cmd == 'on' or cmd == 'off' then
        cfg.show = (cmd == 'on'); save(); say('Panel ' .. (cfg.show and 'on.' or 'off.'))
    elseif cmd == 'time' and tonumber(args[2]) then
        cfg.duration = math.max(10, math.min(600, math.floor(tonumber(args[2])))); save()
        say('Lines stay ' .. cfg.duration .. 's.')
    elseif cmd == 'clear' then
        self.lines = {}; say('Cleared.')
    else
        for _, line in ipairs({
            'Abyssea procs (//eb aby):',
            '  on / off - The panel (appears when Abyssea gives a weakness hint or a proc lands)',
            '  time <seconds> - How long each line stays (default 90)',
            '  clear - Clear the lines',
            '  Move it with //eb setup like the other parts.',
        }) do windower.add_to_chat(207, line) end
    end
end

local PLAYER_CHAT = {}
for m = 1, 15 do PLAYER_CHAT[m] = true end
for m = 205, 222 do PLAYER_CHAT[m] = true end

windower.register_event('incoming text', function(original, modified, mode)
    if PLAYER_CHAT[mode] then return end
    local ok, line = pcall(Abyssea.parse, original)
    if ok and line then Abyssea:add(line) end
end)
windower.register_event('zone change', function() Abyssea.lines = {} end)
