--[[
    Gil module for EnemyBar2 (based on giltracker by sylandro, Copyright © 2017, BSD 3-clause license;
    see licenses/giltracker-LICENSE.txt).

    Shows your current gil with a coin icon, in EnemyBar2's text style.
    Drag it in //eb setup like the other bars.

    Changes from giltracker:
      * Positioned from the top-left like every other EB2 module. giltracker anchored its text to the
        bottom-right corner and left it draggable; Windower's drag code mishandles right/bottom-anchored
        text, so a click could throw the text off-screen (and save that spot), while the coin icon,
        which wasn't draggable, stayed behind. Here nothing moves except in //eb setup, and the coin
        always follows the text.
      * Reads gil from the game ~once a second and redraws only when it changes, instead of a packet
        watcher plus a 5-second refresh loop.
      * Hidden during cutscenes (EB2's cutscene state). The Scroll Lock hide key is kept, and optional.
      * The coin sits to the right of the amount and is the anchor: the amount grows leftward.
      * Click the coin or the number to hide the amount (the coin stays as a placeholder); click the
        coin to show it again. Remembered across reloads, so streaming stays private.

    Commands: //eb gil [on|off|hide|show|sep <comma|period|space|none|any char>|hidekey [on|off]|size <n>|reset]
]]

local texts = require('texts')
local images = require('images')

local SEPARATORS = {none = '', space = ' ', period = '.', comma = ','}
local SCROLL_LOCK = 70

-- pos -9999 = place it at first load (bottom-right of the screen, like giltracker's default)
local DEFAULT_CFG = {pos = {x = -9999, y = -9999}, font = 'Grammara', font_size = 0, show = true,
                     separator = 'comma', hide_key = true, masked = false, text_dy = 0}

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local C_VALUE = '\\cs(255,252,240)'
local C_END = '\\cr'
local ICON_GAP = 4

Gil = {
    text = nil, icon = nil, cfg = nil,
    x = 0, y = 0,
    size = 12,
    shown_value = nil,      -- last text drawn
    last_read = 0,
    hidden_by_key = false,
    pressed = false,        -- left button went down on the coin/number (click-to-hide)
    text_w = 0,             -- measured width of the amount, in pixels
}

local function default_pos()
    local ws = windower.get_windower_settings and windower.get_windower_settings()
    local w = ws and ws.ui_x_res or 1920
    local h = ws and ws.ui_y_res or 1080
    return {x = w - 40, y = h - 70}      -- the coin's spot; the amount extends to its left
end

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------
function Gil:destroyDisplay()
    if self.text then self.text:destroy() end
    if self.icon then self.icon:destroy() end
    self.text, self.icon, self.shown_value = nil, nil, nil
end

-- font_size 0 = match the Points line (XP/merits/muffins), which itself falls back to the target bar.
function Gil.fontSize(cfg)
    if cfg and cfg.font_size and cfg.font_size > 0 then return cfg.font_size end
    local pb = settings and settings.points_bar
    if pb and pb.font_size and pb.font_size > 0 then return pb.font_size end
    return settings and settings.target_bar and settings.target_bar.font_size or 12
end

-- Coin size follows the font size (about the height of a line of text).
function Gil:iconSize()
    return math.floor(self.size * 1.6 + 0.5)
end

function Gil:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.placed_now = false
    if not cfg.pos or not cfg.pos.x or cfg.pos.x < -5000 then
        cfg.pos = default_pos(); cfg.coin_right = true; self.placed_now = true
    end
    self.cfg = cfg
    self.x, self.y = cfg.pos.x, cfg.pos.y
    self.size = Gil.fontSize(cfg)
    local size = self.size
    local isz = self:iconSize()
    self.icon = images.new({
        pos = {x = self.x, y = self.y},
        visible = false,
        color = {alpha = 255, red = 255, green = 255, blue = 255},
        size = {width = isz, height = isz},
        texture = {path = windower.addon_path .. 'icons/gil.png', fit = true},
        repeatable = {x = 1, y = 1},
        draggable = false,
    })
    self.text = texts.new('', {
        pos = {x = self.x + isz + ICON_GAP, y = self.y},
        text = {size = size, font = cfg.font, stroke = STROKE},
        flags = {bold = true, draggable = false, italic = false},
        bg = {visible = false},
    })
end

function Gil:separator()
    local s = self.cfg and self.cfg.separator or 'comma'
    if SEPARATORS[s] then return SEPARATORS[s] end
    return type(s) == 'string' and s or ','
end

function Gil.format(amount, sep)
    local s = tostring(math.floor(tonumber(amount) or 0))
    if sep == '' then return s end
    local rep = '%1' .. sep:gsub('%%', '%%%%') .. '%2'
    local k
    repeat
        s, k = s:gsub('^(-?%d+)(%d%d%d)', rep)
    until k == 0
    return s
end

-- Width and height of the amount in pixels. Windower can only measure text after it has been drawn
-- once, so until then (or if measuring fails) estimate from the character count and font size.
function Gil:measure()
    local ok, w, h = pcall(self.text.extents, self.text)
    if ok and type(w) == 'number' and w > 0 then
        return w, true, (type(h) == 'number' and h > 0) and h or math.floor(self.size * 1.9 + 0.5)
    end
    local plain = (self.shown_value or ''):gsub('\\cs%(%d+,%d+,%d+%)', ''):gsub('\\cr', '')
    return math.floor(#plain * self.size * 0.62 + 0.5), false, math.floor(self.size * 1.9 + 0.5)
end

-- The digits' middle sits above the middle of the text's box: the box also holds room below the
-- line (for letters like g and y). Measured in-game: the digits' centre is about 15% of the box
-- height above the box's centre, so the text goes that much lower to put the digits on the coin's axis.
local DIGIT_DROP = 0.15

-- (x, y) is the coin's top-left. The amount is right-aligned to the coin's left, so the coin stays
-- put while the amount grows leftward as digits are added, and its digits are centred on the coin.
function Gil:place()
    local w, _, h = self:measure()
    self.text_w = w
    self.icon:pos(self.x, self.y)
    local dy = math.floor((self:iconSize() - h) / 2 + h * DIGIT_DROP + 0.5) + (tonumber(self.cfg and self.cfg.text_dy) or 0)
    self.text:pos(self.x - ICON_GAP - w, self.y + dy)
end

-- One-time move for positions saved when the coin was on the left (v2.7.0): put the coin where the
-- amount used to end, so the whole display keeps the same footprint on screen.
function Gil:migrateCoinRight()
    if not self.cfg or self.cfg.coin_right then return end
    local w, real = self:measure()
    if not real then return end                       -- wait for a real measurement
    self.cfg.coin_right = true
    if self.cfg.pos and self.cfg.pos.x and self.cfg.pos.x > -5000 and not self.placed_now then
        self:move(self.x + ICON_GAP + w, self.y)
    end
    if settings and settings.save then settings:save() end
end

function Gil:hide()
    if self.text then self.text:hide() end
    if self.icon then self.icon:hide() end
end

-- Called from EB2's main update loop (~10/s)
function Gil:update(setup_mode)
    if not self.text then
        if settings and not settings.gil_bar then settings.gil_bar = DEFAULT_CFG end
        self:initialize(settings and settings.gil_bar or DEFAULT_CFG)
    end
    if not self.text or not self.cfg then return end

    local value
    if setup_mode then
        value = 12345678
    else
        local info = windower.ffxi.get_info()
        if not self.cfg.show or not info or not info.logged_in or self.hidden_by_key
           or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs) then
            self:hide()
            return
        end
        -- Reading gil is cheap, but there's no need to do it 10 times a second.
        local now = os.clock()
        if self.shown_value and now - self.last_read < 1 then
            value = nil
        else
            self.last_read = now
            value = windower.ffxi.get_items('gil')
            if type(value) ~= 'number' then self:hide(); return end   -- inventory not loaded yet
        end
    end

    if value then
        local s = C_VALUE .. Gil.format(value, self:separator()) .. C_END
        if s ~= self.shown_value then
            self.text:text(s)
            self.shown_value = s
        end
    end
    self:place()
    self.icon:show()
    if self.cfg.masked and not setup_mode then self.text:hide() else self.text:show() end
    if not setup_mode and not self.cfg.masked then self:migrateCoinRight() end
end

-- ---------------------------------------------------------------------------
-- Dragging (EB2 setup mode)
-- ---------------------------------------------------------------------------
function Gil:hover(x, y)
    if not self.icon or not self.icon:visible() then return false end
    return self.icon:hover(x, y) or (self.text:visible() and self.text:hover(x, y)) or false
end

-- Click-to-hide, outside setup mode. Called for every mouse event; returns true to swallow it.
-- type 1 = left button down, 2 = left button up. Both halves of a click on the gil are swallowed
-- so the game doesn't also act on it (and never gets an "up" without its "down").
function Gil:handleClick(type, x, y)
    if type == 1 then
        if self:hover(x, y) then self.pressed = true; return true end
        self.pressed = false
    elseif type == 2 and self.pressed then
        self.pressed = false
        if self:hover(x, y) then self:setMasked(not self.cfg.masked) end
        return true
    end
    return false
end

function Gil:setMasked(on)
    if not self.cfg then return end
    self.cfg.masked = on and true or false
    if settings and settings.save then settings:save() end
    if self.text then
        if self.cfg.masked then self.text:hide() elseif self.icon and self.icon:visible() then self.text:show() end
    end
end

function Gil:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    if self.text then self:place() end
end

-- Scroll Lock toggles the display (giltracker's hide key), if enabled.
function Gil:handleKey(dik, down)
    if dik == SCROLL_LOCK and down and self.cfg and self.cfg.hide_key then
        self.hidden_by_key = not self.hidden_by_key
    end
end

-- ---------------------------------------------------------------------------
-- Commands: //eb gil ...
-- ---------------------------------------------------------------------------
function Gil:handleCommand(args)
    local cmd = (args[1] or 'help'):lower()
    local function say(msg, col) windower.add_to_chat(col or 207, 'EnemyBar Gil: ' .. msg) end
    if not self.cfg then say('Not initialized yet.', 123) return end

    if cmd == 'on' or cmd == 'off' then
        self.cfg.show = (cmd == 'on'); self.hidden_by_key = false
        settings:save()
        say('Gil display ' .. (self.cfg.show and 'on' or 'off') .. '.')
    elseif cmd == 'hide' or cmd == 'show' then
        self:setMasked(cmd == 'hide')
        say(self.cfg.masked and 'Amount hidden (coin only). Click the coin or //eb gil show to bring it back.'
                             or 'Amount shown.')
    elseif cmd == 'sep' or cmd == 'separator' then
        local v = args[2]
        if not v then say('Usage: //eb gil sep comma|period|space|none|<character>') return end
        self.cfg.separator = SEPARATORS[v:lower()] and v:lower() or v
        self.shown_value = nil; self.last_read = 0
        settings:save()
        say('Separator: ' .. Gil.format(1234567, self:separator()))
    elseif cmd == 'hidekey' then
        local v = (args[2] or ''):lower()
        if v == 'on' then self.cfg.hide_key = true elseif v == 'off' then self.cfg.hide_key = false
        else self.cfg.hide_key = not self.cfg.hide_key end
        if not self.cfg.hide_key then self.hidden_by_key = false end
        settings:save()
        say('Scroll Lock hides the gil display: ' .. (self.cfg.hide_key and 'ON' or 'OFF'))
    elseif cmd == 'size' and tonumber(args[2]) then
        self.cfg.font_size = math.max(0, math.floor(tonumber(args[2])))
        settings:save()
        self:initialize(self.cfg)
        say('Font size: ' .. (self.cfg.font_size == 0 and ('match the Points line (' .. self.size .. ')') or self.cfg.font_size))
    elseif cmd == 'nudge' then
        local n = tonumber(args[2])
        if n then
            self.cfg.text_dy = math.floor(n); settings:save(); self:place()
        end
        say('Text nudge: ' .. (self.cfg.text_dy or 0) .. ' px (positive = lower, negative = higher; 0 = centred on the coin)')
    elseif cmd == 'reset' or cmd == 'pos' then
        self.cfg.coin_right = true
        self:move(default_pos().x, default_pos().y)
        settings:save()
        say('Moved back to the bottom-right corner.')
    else
        for _, l in ipairs({
            'Gil (//eb gil):',
            '  on / off            Show or hide the whole display',
            '  hide / show         Hide just the amount, keeping the coin (or click the coin/number)',
            '  sep <comma|period|space|none|char>   Thousands separator',
            '  hidekey [on/off]    Scroll Lock hides/shows it (on by default)',
            '  size <n>            Font size (0 = match the Points line)',
            '  nudge <px>          Fine-tune the amount up (-) or down (+) against the coin (0 = centred)',
            '  reset               Put it back in the bottom-right corner',
            '  Move it with //eb setup like the other bars.',
        }) do windower.add_to_chat(207, l) end
    end
end
