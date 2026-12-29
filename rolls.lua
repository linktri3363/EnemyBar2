--[[
    COR rolls panel for EnemyBar2 (the roll display from ohShi, done EB2's way).

    One line per Phantom Roll you're under:
        Chaos Roll  4  Lucky  +31.25% Attack  4:51          (another COR's roll adds their name)
    The number is green when lucky, orange when unlucky, gold on 11 and red on a bust.

    For your own latest roll, while you can still Double-Up:
        Double-Up 38s   Bust 33%          (or "Lucky - keep it")
        1 2 3 [4] 5 6 7 8 9 10 11          (optional strip: lucky green, unlucky orange)

    A roll leaves the panel when its effect wears off you (or its timer runs out, whichever comes
    first). Passive only: reads the roll actions the game already sends.

    Roll data: RollTracker by Balloon (Thomas Rogers), BSD 3-Clause (licenses/RollTracker-LICENSE.txt).
    Commands: //eb rolls help. Move it in setup mode (//eb setup).
]]

local texts = require('texts')
local res   = require('resources')

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local C_LABEL = '\\cs(200,220,255)'
local C_VALUE = '\\cs(255,255,255)'
local C_DIM   = '\\cs(150,160,180)'
local C_LUCKY = '\\cs(80,255,80)'
local C_UNLUCKY = '\\cs(255,165,0)'
local C_ELEVEN = '\\cs(255,215,120)'
local C_BUST  = '\\cs(255,90,90)'
local C_BONUS = '\\cs(140,220,255)'
local C_GOLD  = '\\cs(255,215,120)'
local C_END   = '\\cr'

local DOUBLE_UP_WINDOW = 45     -- seconds after a roll / Double-Up during which you can Double-Up
local BUST = 12                 -- the "total" the game reports for a bust

local DEFAULT_CFG = {
    pos = {x = 150, y = 600}, font = 'Grammara', font_size = 0,
    show = true, show_others = true, show_double_up = true, show_track = true,
    duration = 300, roll_plus = 0, chat = true,
    -- Your Bolter's Roll missed someone in the party: one /p line each (%s = their name)
    bolter_announce = true,
    bolter_message = "%s missed Bolter's Roll. Get sexxxtra close for double up! Time to dangle those dice!",
}

Rolls = {
    text = nil, cfg = nil, x = 0, y = 0, last_text = nil,
    active = {},        -- roll name -> {name, total, roller_id, roller, mine, started, last, saw_buff}
    data = nil, by_id = nil,
}

local function now() return os.clock() end
local function say(msg) windower.add_to_chat(207, 'EnemyBar Rolls: ' .. msg) end
local function save() if settings and settings.save then settings:save() end end

-- ---------------------------------------------------------------------------
-- Data
-- ---------------------------------------------------------------------------
function Rolls:load()
    if self.data then return self.data end
    local ok, t = pcall(dofile, windower.addon_path .. 'roll_data.lua')
    self.data = (ok and type(t) == 'table') and t or {}
    self.by_id = {}
    for id, ja in pairs(res.job_abilities or {}) do
        local name = type(ja) == 'table' and (ja.en or ja.english or ja.name)
        if name and self.data[name] then self.by_id[id] = name end
    end
    return self.data
end

local function fmt_num(v)
    if type(v) ~= 'number' then return tostring(v) end
    if v == math.floor(v) then return tostring(v) end
    return (('%.2f'):format(v):gsub('0+$', ''):gsub('%.$', ''))
end

-- What a total gives: "+31.25% Attack", "+5 Regen", "Pet: +10 Regen +30 Regain"; '' if unknown
-- mult: 1.2 for a Crooked Cards roll
function Rolls.effect(name, total, plus, mult)
    local d = Rolls:load()[name]
    if not d then return '' end
    local effect = d.effect:gsub('!', ''):gsub('^%s+', '')
    if total == BUST then
        if d.bust == '?' or d.bust == '0' then return 'Bust' end
        local sep = d.effect:sub(1, 1) == '%' and '' or ' '
        return d.bust .. sep .. effect
    end
    local v = d.values[total]
    if v == nil or v == '?' then return '' end
    plus = tonumber(plus) or 0
    mult = tonumber(mult) or 1
    if type(v) == 'table' then        -- Companion's: pet Regen / Regain
        local p = type(d.plus) == 'table' and d.plus or {0, 0}
        return ('Pet: +%s Regen +%s Regain'):format(fmt_num((v[1] + p[1] * plus) * mult), fmt_num((v[2] + p[2] * plus) * mult))
    end
    v = (v + (tonumber(d.plus) or 0) * plus) * mult
    if name == 'Chaos Roll' or name == "Gallant's Roll" or name == 'Beast Roll' then
        v = v / 1024 * 100
    elseif name == "Bolter's Roll" then
        v = 100 * ((5 + v) / 5 - 1)
    end
    local sep = d.effect:sub(1, 1) == '%' and '' or ' '
    return '+' .. fmt_num(v) .. sep .. effect
end

-- Chance a Double-Up busts from this total
function Rolls.bust_chance(total)
    if not total or total <= 5 or total >= 11 then return 0 end
    return (total - 5) / 6
end

-- ---------------------------------------------------------------------------
-- Tracking
-- ---------------------------------------------------------------------------
local function my_id()
    local p = windower.ffxi.get_player()
    return p and p.id
end

local CROOKED_MULT = 1.2      -- Crooked Cards: the COR's next roll is 20% stronger

function Rolls:onAction(act)
    if not act or act.category ~= 6 then return end
    self:load()
    -- Crooked Cards: remember it for that COR's next roll
    local ja = res.job_abilities[act.param]
    if ja and (ja.en or ja.english) == 'Crooked Cards' then
        self.crooked = self.crooked or {}
        self.crooked[act.actor_id] = true
        return
    end
    local name = self.by_id[act.param]
    if not name then return end
    local first = act.targets and act.targets[1]
    local total = first and first.actions and first.actions[1] and first.actions[1].param
    if not total then return end
    -- Only rolls that landed on you
    local me = my_id()
    local hit = false
    for _, t in ipairs(act.targets or {}) do if t.id == me then hit = true end end
    if not hit then return end
    local roller = windower.ffxi.get_mob_by_id(act.actor_id)
    local e = self.active[name]
    local t = now()
    local new_roll = not e or e.unknown or e.roller_id ~= act.actor_id or t - (e.last or 0) > 45
    if new_roll then
        e = {name = name, started = t, saw_buff = false}
        self.active[name] = e
        -- a Crooked Cards used just before carries into this roll (and its Double-Ups)
        if self.crooked and self.crooked[act.actor_id] then e.crooked = true; self.crooked[act.actor_id] = nil end
    end
    e.total, e.roller_id, e.last = total, act.actor_id, t
    e.roller = roller and roller.name or '?'
    e.mine = act.actor_id == me
    if total == BUST then e.busted = true end
    if self.cfg and self.cfg.chat ~= false and (e.mine or self.cfg.show_others ~= false) then
        self:chatLine(e, act)
    end
    if e.mine and name == "Bolter's Roll" and total ~= BUST and self.cfg and self.cfg.bolter_announce ~= false then
        self:announceMissed(act)
    end
end

-- Party members (in your zone, not Trusts) your roll didn't reach
function Rolls.missed(act)
    local hit = {}
    for _, t in ipairs(act.targets or {}) do hit[t.id] = true end
    local party = windower.ffxi.get_party() or {}
    local info = windower.ffxi.get_info()
    local out = {}
    for _, key in ipairs({'p1', 'p2', 'p3', 'p4', 'p5'}) do
        local pm = party[key]
        if type(pm) == 'table' and pm.name and (not info or not pm.zone or pm.zone == info.zone) then
            local m = pm.mob
            local trust = m and (m.spawn_type == 14 or m.is_npc)
            local id = m and m.id
            if not trust and not (id and hit[id]) then out[#out + 1] = pm.name end
        end
    end
    return out
end

function Rolls:announceMissed(act)
    local msg = self.cfg.bolter_message or DEFAULT_CFG.bolter_message
    for i, name in ipairs(Rolls.missed(act)) do
        local line = msg:find('%%s') and msg:format(name) or (name .. ' ' .. msg)
        line = line:gsub('[;"]', '')      -- keep Windower's command line happy
        coroutine.schedule(function() windower.send_command('input /p ' .. line) end, (i - 1) * 1.5)
    end
end

-- One chat line per roll / Double-Up, like RollTracker's:
--   4 Chaos Roll Lucky! +25% Attack > 3: Linktri, Lacia, Ripapa  (bust 0%)
local CHAT_LUCKY, CHAT_UNLUCKY, CHAT_BONUS, CHAT_BUST = 158, 167, 205, 167
local function cc(n) return string.char(0x1F, n) end
-- FFXI's own circled numbers (Windower's chat.chars, as RollTracker used); "(4)" if unavailable
local ok_chars, CHARS = pcall(require, 'chat.chars')
local function circled(n)
    local c = ok_chars and type(CHARS) == 'table' and CHARS['circle' .. n]
    return type(c) == 'string' and c or ('(' .. n .. ')')
end
local CHAT_RESET = string.char(0x1E, 1)

function Rolls:chatLine(e, act)
    local d = self:load()[e.name]
    local names = {}
    local party = windower.ffxi.get_party() or {}
    local me = windower.ffxi.get_player()
    for _, t in ipairs(act.targets or {}) do
        local m = windower.ffxi.get_mob_by_id(t.id)
        local name = m and m.name
        if not name and me and t.id == me.id then name = me.name end
        if not name then
            for _, pm in pairs(party) do
                if type(pm) == 'table' and pm.mob and pm.mob.id == t.id then name = pm.name end
            end
        end
        names[#names + 1] = name or '?'
    end
    local who = (#names > 0 and (' > ' .. #names .. ': ' .. table.concat(names, ', ')) or '')
    local by = e.mine and '' or (' (' .. e.roller .. ')')
    local line
    if e.total == BUST then
        local eff = Rolls.effect(e.name, BUST, 0)
        line = cc(CHAT_BUST) .. 'Bust!' .. CHAT_RESET .. ' ' .. e.name .. by .. (eff ~= 'Bust' and (' ' .. cc(CHAT_BUST) .. eff .. CHAT_RESET) or '') .. who
    else
        local luck = ''
        if e.total == 11 or (d and e.total == d.lucky) then luck = ' ' .. cc(CHAT_LUCKY) .. 'Lucky!' .. CHAT_RESET
        elseif d and e.total == d.unlucky then luck = ' ' .. cc(CHAT_UNLUCKY) .. 'Unlucky' .. CHAT_RESET end
        local eff = Rolls.effect(e.name, e.total, e.mine and self.cfg.roll_plus or 0, e.crooked and CROOKED_MULT)
        -- number, roll, effect, then who it landed on
        -- number, roll name and effect in one color; Lucky / Unlucky / Crooked keep their own
        line = cc(CHAT_BONUS) .. circled(e.total) .. ' ' .. e.name .. CHAT_RESET .. by .. luck
            .. (e.crooked and (' ' .. cc(CHAT_LUCKY) .. 'Crooked Cards' .. CHAT_RESET) or '')
            .. (eff ~= '' and (' ' .. cc(CHAT_BONUS) .. eff .. CHAT_RESET) or '') .. who
        if e.mine and e.total < 11 and not (d and e.total == d.lucky) then
            line = line .. '  (bust ' .. math.floor(Rolls.bust_chance(e.total) * 100 + 0.5) .. '%)'
        end
    end
    windower.add_to_chat(207, line)
end

-- Drop rolls whose effect has worn off you (and anything past its duration)
-- ---------------------------------------------------------------------------
-- Real end times: the game's buff-timer packet (0x063, order 9) lists your buffs and when each ends.
-- Decoded as in Windower's packets library: end = base_offset + raw / 60 (os.time() seconds).
-- ---------------------------------------------------------------------------
Rolls.buff_ends = {}      -- buff name -> os.time() it ends

local function u16(d, o) local a, b = d:byte(o + 1, o + 2); return (a or 0) + (b or 0) * 256 end
local function u32(d, o) local a, b, c, e = d:byte(o + 1, o + 4); return (a or 0) + (b or 0) * 256 + (c or 0) * 65536 + (e or 0) * 16777216 end

function Rolls.decode_buff_times(data, now_os)
    if #data < 0x48 + 128 or u16(data, 0x04) ~= 9 then return nil end
    now_os = now_os or os.time()
    local start_epoch, epoch_diff = 1009810800, 0x100000000 / 60
    local base = start_epoch + math.floor((now_os - start_epoch) / epoch_diff) * epoch_diff
    local out = {}
    for i = 0, 31 do
        local id = u16(data, 0x08 + i * 2)
        if id ~= 0 and id ~= 255 then
            local r = res.buffs[id]
            local name = r and (r.en or r.english)
            local raw = u32(data, 0x48 + i * 4)
            if name and raw > 0 then
                local ends = base + raw / 60
                if ends < now_os - 3600 then ends = ends + epoch_diff end   -- crossed the counter's wrap
                if not out[name] or ends > out[name] then out[name] = ends end
            end
        end
    end
    return out
end

-- Seconds left on a roll: from the game when known, else from the duration setting
function Rolls:left(e, t, dur)
    local ends = self.buff_ends[e.busted and e.total == BUST and 'Bust' or e.name]
    if ends then return ends - os.time(), true end
    return dur - (t - e.started), false
end

function Rolls:prune()
    local p = windower.ffxi.get_player()
    local held = {}
    for _, b in ipairs(p and p.buffs or {}) do
        local r = res.buffs[b]
        if r then held[r.en or r.english or ''] = true end
    end
    local dur = tonumber(self.cfg and self.cfg.duration) or 300
    local t = now()
    -- rolls on you that EB2 didn't see rolled (loaded/reloaded mid-roll, zoned): name and time left only
    local data = self:load()
    for name in pairs(held) do
        if data[name] and not self.active[name] then
            self.active[name] = {name = name, total = nil, roller = '?', mine = false, unknown = true,
                started = t, last = t - 999, saw_buff = true}
        end
    end
    for name, e in pairs(self.active) do
        local has = held[name] or (e.busted and held['Bust'])
        if has then e.saw_buff = true end
        local left, known = self:left(e, t, dur)
        -- gone when the effect leaves you; without a known end time, after the duration setting
        if (e.saw_buff and not has) or (known and left < -3) or (not known and left < 0 and not has) then
            self.active[name] = nil
        end
    end
end

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------
local function clock(secs)
    secs = math.max(0, math.ceil(secs))
    return ('%d:%02d'):format(math.floor(secs / 60), secs % 60)
end

local function number_color(d, total)
    if total == BUST then return C_BUST end
    if total == 11 then return C_ELEVEN end
    if d and total == d.lucky then return C_LUCKY end
    if d and total == d.unlucky then return C_UNLUCKY end
    return C_VALUE
end

function Rolls:track(d, total)
    local parts = {}
    for n = 1, 11 do
        local c = n == 11 and C_ELEVEN or (n == d.lucky and C_LUCKY or (n == d.unlucky and C_UNLUCKY or C_DIM))
        parts[#parts + 1] = n == total and (C_VALUE .. '[' .. C_END .. c .. n .. C_END .. C_VALUE .. ']' .. C_END) or (c .. n .. C_END)
    end
    return table.concat(parts, ' ')
end

-- The panel's lines (rolls sorted oldest first so lines don't jump around)
function Rolls:buildLines(list, t)
    local cfg = self.cfg
    local out = {C_GOLD .. 'Rolls' .. C_END}
    local data = self:load()
    local dur = tonumber(cfg.duration) or 300
    local latest_mine
    for _, e in ipairs(list) do
        if e.mine and (not latest_mine or e.last > latest_mine.last) then latest_mine = e end
    end
    for _, e in ipairs(list) do
        local d = data[e.name]
        local col = number_color(d, e.total)
        local num = e.unknown and '?' or (e.total == BUST and 'Bust' or tostring(e.total))
        local tag = ''
        if e.total == 11 or (d and e.total == d.lucky) then tag = '  ' .. C_LUCKY .. 'Lucky' .. C_END
        elseif d and e.total == d.unlucky then tag = '  ' .. C_UNLUCKY .. 'Unlucky' .. C_END end
        local eff = Rolls.effect(e.name, e.total, e.mine and cfg.roll_plus or 0, e.crooked and CROOKED_MULT)
        if e.crooked and e.total ~= BUST then tag = tag .. '  ' .. C_GOLD .. 'Crooked' .. C_END end
        local line = C_LABEL .. e.name .. C_END .. '  ' .. col .. num .. C_END .. tag
        if eff ~= '' and eff ~= 'Bust' then line = line .. '  ' .. (e.total == BUST and C_BUST or C_BONUS) .. eff .. C_END end
        line = line .. '  ' .. C_DIM .. clock((self:left(e, t, dur))) .. C_END
        if not e.mine and not e.unknown then line = line .. C_DIM .. '  ' .. e.roller .. C_END end
        out[#out + 1] = line
        -- Double-Up help for your own latest roll
        if e == latest_mine and e.total ~= BUST and cfg.show_double_up and t - e.last <= DOUBLE_UP_WINDOW then
            local left = math.ceil(DOUBLE_UP_WINDOW - (t - e.last))
            local s
            if e.total == 11 or (d and e.total == d.lucky) then
                s = C_LUCKY .. 'Lucky - keep it' .. C_END
            else
                local ch = Rolls.bust_chance(e.total)
                s = C_LABEL .. 'Double-Up' .. C_END .. ' ' .. C_VALUE .. left .. 's' .. C_END .. '   ' .. C_LABEL .. 'Bust' .. C_END .. ' ' ..
                    (ch >= 0.5 and C_BUST or (ch > 0 and C_UNLUCKY or C_LUCKY)) .. math.floor(ch * 100 + 0.5) .. '%' .. C_END
            end
            out[#out + 1] = '    ' .. s
            if cfg.show_track and d then out[#out + 1] = '    ' .. self:track(d, e.total) end
        end
    end
    return out
end

local DEMO = {
    {name = 'Chaos Roll', total = 4, mine = true, roller = 'You'},
    {name = "Samurai Roll", total = 9, mine = false, roller = 'Lyndra'},
}

function Rolls:destroyDisplay()
    if self.text then self.text:destroy() end
    self.text, self.last_text = nil, nil
end

function Rolls:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.cfg = cfg
    for k, v in pairs(DEFAULT_CFG) do
        if cfg[k] == nil then cfg[k] = type(v) == 'table' and {x = v.x, y = v.y} or v end
    end
    -- v2.26.0's default had a typo ("Time dangle"): fix it if it was never changed
    if cfg.bolter_message == "%s missed Bolter's Roll. Get sexxxtra close for double up! Time dangle those dice!" then
        cfg.bolter_message = DEFAULT_CFG.bolter_message
        save()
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

-- Called from EB2's main update loop (~10/s)
function Rolls:update(setup_mode)
    if not self.text then
        if settings and not settings.rolls_bar then settings.rolls_bar = DEFAULT_CFG end
        self:initialize(settings and settings.rolls_bar or DEFAULT_CFG)
    end
    if not self.text or not self.cfg then return end
    local info = windower.ffxi.get_info()
    if not self.cfg.show or not info or not info.logged_in or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs) then
        self.text:hide()
        return
    end
    local t = now()
    local list = {}
    if setup_mode then
        for i, e in ipairs(DEMO) do
            list[i] = {name = e.name, total = e.total, mine = e.mine, roller = e.roller, started = t - 9, last = t - 7}
        end
    else
        self:prune()
        for _, e in pairs(self.active) do
            if e.mine or e.unknown or self.cfg.show_others then list[#list + 1] = e end
        end
        table.sort(list, function(a, b) return a.started < b.started end)
    end
    if #list == 0 then self.text:hide() return end
    local str = table.concat(self:buildLines(list, t), '\n')
    if str ~= self.last_text then
        self.text:text(str)
        self.last_text = str
    end
    self.text:pos(self.x, self.y)
    self.text:show()
end

-- Dragging (EB2's setup-mode mouse handler)
function Rolls:hover(x, y)
    return self.text ~= nil and self.text:visible() and self.text:hover(x, y) or false
end

function Rolls:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    if self.text then self.text:pos(x, y) end
end

-- ---------------------------------------------------------------------------
-- Commands: //eb rolls ...
-- ---------------------------------------------------------------------------
function Rolls:handleCommand(args)
    local cmd = (args[1] or 'help'):lower()
    local cfg = self.cfg
    if not cfg then return end
    local function flag(key, label)
        local v = (args[2] or ''):lower()
        if v == 'on' then cfg[key] = true elseif v == 'off' then cfg[key] = false else cfg[key] = not cfg[key] end
        save()
        say(label .. ': ' .. (cfg[key] and 'ON' or 'OFF'))
    end
    if cmd == 'on' or cmd == 'off' then
        cfg.show = (cmd == 'on'); save(); say('Panel ' .. (cfg.show and 'on.' or 'off.'))
    elseif cmd == 'others' then flag('show_others', "Other CORs' rolls")
    elseif cmd == 'doubleup' or cmd == 'du' then flag('show_double_up', 'Double-Up help')
    elseif cmd == 'track' then flag('show_track', '1-11 strip')
    elseif cmd == 'chat' then flag('chat', 'Roll lines in chat')
    elseif cmd == 'bolter' then
        local sub = (args[2] or ''):lower()
        if sub == 'msg' or sub == 'message' then
            local text = table.concat(args, ' ', 3)
            if text == '' then say('Bolter message: ' .. (cfg.bolter_message or '')) return end
            cfg.bolter_message = text; save()
            say('Bolter message: ' .. text .. '  (%s = their name)')
        elseif sub == 'reset' then
            cfg.bolter_message = DEFAULT_CFG.bolter_message; save(); say('Bolter message reset.')
        else
            local v = sub
            if v == 'on' then cfg.bolter_announce = true elseif v == 'off' then cfg.bolter_announce = false else cfg.bolter_announce = not cfg.bolter_announce end
            save(); say("Bolter's Roll missed-player callout in party chat: " .. (cfg.bolter_announce and 'ON' or 'OFF'))
        end
    elseif cmd == 'duration' and tonumber(args[2]) then
        cfg.duration = math.max(60, math.min(900, math.floor(tonumber(args[2])))); save()
        say('Roll duration: ' .. cfg.duration .. 's')
    elseif cmd == 'plus' and tonumber(args[2]) then
        cfg.roll_plus = math.max(0, math.min(20, math.floor(tonumber(args[2])))); save()
        say('Your Phantom Roll +' .. cfg.roll_plus .. ' (added to your own rolls)')
    elseif cmd == 'clear' then
        self.active = {}; say('Cleared.')
    else
        for _, line in ipairs({
            'COR rolls (//eb rolls):',
            '  on / off - The panel (shows while you have a roll on you)',
            '  others [on|off] - Rolls from other CORs too (shows their name)',
            '  du [on|off] - Double-Up countdown and bust chance for your own roll',
            '  track [on|off] - The 1-11 strip (lucky green, unlucky orange, yours boxed)',
            '  chat [on|off] - A chat line per roll / Double-Up: who got it, the number, lucky, the bonus',
            "  bolter [on|off] - Your Bolter's Roll missed someone: a /p line for each of them",
            '  bolter msg <text> - The line (%s = their name); bolter reset - back to the default',
            '  plus <n> - Your Phantom Roll+ from gear, added to your own rolls (0 = listed values)',
            '  duration <seconds> - How long a roll lasts for you (default 300)',
            '  clear - Forget the rolls shown',
            '  Move it with //eb setup like the other parts.',
        }) do windower.add_to_chat(207, line) end
    end
end

windower.register_event('action', function(act) pcall(Rolls.onAction, Rolls, act) end)
-- On load / reload: the game's last buff-timer packet, so rolls already on you show their real time left
do
    local last = windower.packets and windower.packets.last_incoming and windower.packets.last_incoming(0x063)
    if last then
        local ok, t = pcall(Rolls.decode_buff_times, last)
        if ok and t then Rolls.buff_ends = t end
    end
end

windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x063 then return end
    local ok, t = pcall(Rolls.decode_buff_times, data)
    if ok and t then Rolls.buff_ends = t end
end)
windower.register_event('zone change', function() Rolls.active = {}; Rolls.crooked = {} end)
windower.register_event('logout', function() Rolls.active = {} end)
