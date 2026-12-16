--[[
    Odyssey module for EnemyBar2.

    A small panel in Rabao and inside Odyssey (Walk of Echoes):
      - Mog Segments held, earned this run (colored as it grows) and your best run
      - Moglophone: held, ready, or how long until you can pick up the next one
      - Moglophone IIs (out of 3), how many Moogle Amplifiers you hold, and whether you're Amplified in Sheol Gaol
      - Inside Sheol A/B/C: your target's slashing / piercing / blunt resistances (best in green) and
        its weak and strong elements

    Passive only: it reads what the game already sends and sends nothing to the server.
    The moglophone timer is shared with SeggsyTime (addons/linkui_odyssey.txt) so whichever addon
    sees the pickup keeps the other up to date.

    Resistance data: SheolHelper (c) 2022 Marian Arlt, BSD 3-Clause (licenses/SheolHelper-LICENSE.txt),
    with additions. Segment message facts (as established by OdyPro): incoming 0x02A, message 40017
    (7249 in its low 14 bits), Param 1 = segments gained, Param 2 = new total.

    Commands: //eb ody help
    Move it in setup mode (//eb setup) like the other bars.
]]

local texts   = require('texts')
local packets = require('packets')
local bit     = require('bit')

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local C_LABEL = '\\cs(200,220,255)'
local C_VALUE = '\\cs(255,255,255)'
local C_DIM   = '\\cs(150,160,180)'
local C_GOOD  = '\\cs(120,230,140)'
local C_BAD   = '\\cs(255,120,120)'
local C_GOLD  = '\\cs(255,215,120)'
local C_END   = '\\cr'

local RABAO = 247
local ODYSSEY = {[279] = true, [298] = true}          -- Walk of Echoes [P1] / [P2]
local INSTANCES = {[1019] = 'Sheol A', [1020] = 'Sheol A', [1021] = 'Sheol B', [1022] = 'Sheol B',
    [1023] = 'Sheol C', [1024] = 'Sheol C'}
local KI_MOGLOPHONE = 3212
local KI_MOGLOPHONE_II = {3234, 3235, 3236}
local ITEM_AMPLIFIER = 6608
local BUFF_AMPLIFIED = 629
local MOGLOPHONE_COOLDOWN = 20 * 3600
local SEG_MSG_DEFAULT = 7249                          -- 40017 in the low 14 bits
local BAGS = {'inventory', 'safe', 'safe2', 'storage', 'locker', 'satchel', 'sack', 'case',
    'wardrobe', 'wardrobe2', 'wardrobe3', 'wardrobe4', 'wardrobe5', 'wardrobe6', 'wardrobe7', 'wardrobe8'}
local ELEMENTS = {'Fire', 'Ice', 'Wind', 'Earth', 'Thunder', 'Water', 'Light', 'Dark'}
local PHYS = {{'slashing', 'Slash'}, {'piercing', 'Pierce'}, {'blunt', 'Blunt'}}

local DEFAULT_CFG = {
    pos = {x = 150, y = 320}, font = 'Grammara', font_size = 0,
    show = true, show_rabao = true, show_anywhere = false, show_res = true, mog_alert = true,
    layout = 'stacked', res_layout = 'rows', res_attach = false, res_pos = {x = 150, y = 400},
    show_run = true, show_best = true, show_elements = true,
    seg_msg = SEG_MSG_DEFAULT, seg_total = 0, seg_record = 0, run = 0, run_start = 0,
}

Odyssey = {
    text = nil, cfg = nil, x = 0, y = 0, zoning = false, last_text = nil,
    total = nil, run = 0, in_odyssey = false, record_told = false,
    had_mog = nil, mog_told = false,
    counts = {mog = false, mog2 = 0, amps = 0, amplified = false}, counts_at = nil,
    sheol = nil, sheol_at = nil,
}

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
local function say(msg, col) windower.add_to_chat(col or 207, 'EnemyBar Odyssey: ' .. msg) end

local function commas(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (out:gsub('^,', ''))
end

local function zone_id()
    local info = windower.ffxi.get_info()
    return info and info.zone
end

local function save() if settings and settings.save then settings:save() end end

-- Run colors: red -> orange -> yellow -> green -> blue -> purple at 0 / 2.5k / 5k / 7.5k / 12k / 14k
local RUN_COLORS = {
    {0, 255, 90, 90}, {2500, 255, 165, 0}, {5000, 255, 255, 0},
    {7500, 80, 255, 80}, {12000, 90, 150, 255}, {14000, 200, 110, 255},
}
local function run_color(n)
    for i = 1, #RUN_COLORS - 1 do
        local a, b = RUN_COLORS[i], RUN_COLORS[i + 1]
        if n >= a[1] and n < b[1] then
            local f = (n - a[1]) / (b[1] - a[1])
            return ('\\cs(%d,%d,%d)'):format(a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f)
        end
    end
    local last = RUN_COLORS[#RUN_COLORS]
    return ('\\cs(%d,%d,%d)'):format(last[2], last[3], last[4])
end

-- ---------------------------------------------------------------------------
-- Moglophone timer shared with SeggsyTime: addons/linkui_odyssey.txt, one "Name ready_at" per line
-- ---------------------------------------------------------------------------
local function shared_file() return (windower.addon_path or '') .. '../linkui_odyssey.txt' end

local function shared_read()
    local t = {}
    local f = io.open(shared_file(), 'r')
    if not f then return t end
    for line in f:lines() do
        local name, at = line:match('^(%S+)%s+(%d+)')
        if name then t[name] = tonumber(at) end
    end
    f:close()
    return t
end

local function my_name()
    local p = windower.ffxi.get_player()
    return p and p.name
end

function Odyssey:readyAt()
    local name = my_name()
    if not name then return 0 end
    return shared_read()[name] or 0
end

function Odyssey:setReadyAt(at)
    local name = my_name()
    if not name then return end
    local t = shared_read()
    t[name] = math.floor(at)
    local f = io.open(shared_file(), 'w')
    if not f then return end
    f:write('-- Moglophone timers shared by EnemyBar2 and SeggsyTime (character, os.time() when ready). Safe to delete.\n')
    local names = {}
    for n in pairs(t) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do f:write(n .. ' ' .. t[n] .. '\n') end
    f:close()
end

-- ---------------------------------------------------------------------------
-- Resistance data
-- ---------------------------------------------------------------------------
local RES, FAMILY_OF, FAMILY_WEAK
local function load_data()
    if RES then return true end
    local ok1, r = pcall(dofile, windower.addon_path .. 'odyssey_resistances.lua')
    local ok2, ty = pcall(dofile, windower.addon_path .. 'odyssey_types.lua')
    if not ok1 or not ok2 or type(r) ~= 'table' or type(ty) ~= 'table' then return false end
    RES, FAMILY_OF, FAMILY_WEAK = r, {}, {}
    for fam, list in pairs(ty) do
        if fam ~= '_extra' then
            FAMILY_WEAK[fam] = (list[1] or ''):lower()
            for i = 2, #list do FAMILY_OF[list[i]] = fam end
        end
    end
    for fam, names in pairs(ty._extra or {}) do
        for _, n in ipairs(names) do FAMILY_OF[n] = fam end
    end
    return true
end

-- "Nostos Bat" -> "Bat", "Agon Fighter" -> "Fighter"; NMs keep their names
local function family_name(name)
    if name:find('^Nostos ') or name:find('^Agon ') then return (name:gsub('^%a+%s', '')) end
    return name
end

-- {phys = {slashing=, piercing=, blunt=}, elements = {Fire=...}} or nil
function Odyssey.resistances(name)
    if not name or not load_data() then return nil end
    local fam = family_name(name)
    local r = RES[fam]
    if not r then return nil end
    local resisted = FAMILY_WEAK[FAMILY_OF[fam] or ''] or ''   -- the type this family takes 0.5 less from
    local out = {phys = {}, elements = {}}
    for i, p in ipairs(PHYS) do out.phys[p[1]] = r[i] - ((p[1] == resisted) and 0.5 or 0) end
    for i, e in ipairs(ELEMENTS) do out.elements[e] = r[4 + i] end
    return out
end

-- ---------------------------------------------------------------------------
-- Segments
-- ---------------------------------------------------------------------------
function Odyssey:setTotal(total)
    self.total = total
    if self.cfg and self.cfg.seg_total ~= total then self.cfg.seg_total = total; save() end
end

function Odyssey:gain(amount, new_total)
    self:setTotal(new_total)
    if not self.in_odyssey then return end
    self.run = self.run + amount
    local cfg = self.cfg
    if cfg then
        cfg.run = self.run
        if not self.record_told and (cfg.seg_record or 0) > 0 and self.run > cfg.seg_record then
            self.record_told = true
            say('this run just passed your best (' .. commas(cfg.seg_record) .. ' segments)!')
        end
        save()
    end
end

-- 0x02A in Odyssey: Param 1 = segments gained, Param 2 = new total
function Odyssey:checkMessage(msg, p1, p2)
    local cfg = self.cfg
    if not cfg or not p1 or not p2 or p1 <= 0 then return false end
    if msg == cfg.seg_msg then
        if self.total ~= p2 then self:gain(p1, p2) end
        return true
    end
    -- SE added a currency and the message ID moved: learn it from a matching total
    if self.total and self.total > 0 and p2 == self.total + p1 then
        cfg.seg_msg = msg
        self:gain(p1, p2)
        return true
    end
    return false
end

function Odyssey:startRun()
    self.in_odyssey, self.run, self.record_told = true, 0, false
    if self.cfg then self.cfg.run, self.cfg.run_start = 0, os.time(); save() end
end

function Odyssey:endRun()
    local cfg = self.cfg
    self.in_odyssey = false
    if cfg and self.run > (cfg.seg_record or 0) then
        cfg.seg_record = self.run
        say('new best run: ' .. commas(self.run) .. ' segments.')
    end
    if cfg then cfg.run, cfg.run_start = 0, 0; save() end
end

function Odyssey:enterZone(new_id, old_id)
    if ODYSSEY[new_id] and not ODYSSEY[old_id or 0] then self:startRun()
    elseif not ODYSSEY[new_id] and ODYSSEY[old_id or 0] then self:endRun() end
    self.sheol, self.sheol_at = nil, nil
end

-- ---------------------------------------------------------------------------
-- Counts (key items, items, buff): read once a second
-- ---------------------------------------------------------------------------
local function count_item(id)
    local n = 0
    for _, bag in ipairs(BAGS) do
        local items = windower.ffxi.get_items(bag)
        if items and (items.max or 0) > 0 then
            for _, it in ipairs(items) do
                if type(it) == 'table' and it.id == id then n = n + (it.count or 0) end
            end
        end
    end
    return n
end

function Odyssey:refreshCounts()
    local held = {}
    for _, k in ipairs(windower.ffxi.get_key_items() or {}) do held[k] = true end
    local c = self.counts
    c.mog = held[KI_MOGLOPHONE] or false
    c.mog2 = 0
    for _, id in ipairs(KI_MOGLOPHONE_II) do if held[id] then c.mog2 = c.mog2 + 1 end end
    c.amps = count_item(ITEM_AMPLIFIER)
    c.amplified = false
    local p = windower.ffxi.get_player()
    for _, b in ipairs(p and p.buffs or {}) do if b == BUFF_AMPLIFIED then c.amplified = true end end

    -- A moglophone appearing = picked up: the next one is 20 hours away
    if c.mog and self.had_mog == false then
        self:setReadyAt(os.time() + MOGLOPHONE_COOLDOWN)
        self.mog_told = false
    end
    self.had_mog = c.mog
    -- Tell you once when the next one is ready
    if not c.mog and self.cfg and self.cfg.mog_alert then
        local at = self:readyAt()
        if at > 0 and os.time() >= at and not self.mog_told then
            self.mog_told = true
            if os.time() - at < 600 then say('your next moglophone is ready.', 158) end
        elseif at > os.time() then
            self.mog_told = false
        end
    end
end

-- Which Sheol, from the instance number in a monster's ID (nil in the lobby)
function Odyssey:findSheol()
    for _, m in pairs(windower.ffxi.get_mob_array() or {}) do
        if m.spawn_type == 16 and m.id and m.id > 0 then
            return INSTANCES[math.floor(m.id / 4096) % 4096] or 'Sheol Gaol'
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Display
--   layout 'stacked': three lines (heading / segments / moglophones)    'line': all on one line
--   res_layout 'rows': target + numbers on one line, elements on another 'list': one thing per line
--   res_attach: off (default) = the target part is its own box you move separately; on = under the panel
-- ---------------------------------------------------------------------------
local function seg(label, value) return C_LABEL .. label .. C_END .. ' ' .. value end

local function fmt_left(secs)
    return ('%dh%02dm'):format(math.floor(secs / 3600), math.floor(secs % 3600 / 60))
end

-- Moglophone IIs: "2/3"
local function n3(n)
    return ((n >= 3) and C_GOOD or (n == 0 and C_BAD or C_VALUE)) .. n .. C_END .. C_DIM .. '/3' .. C_END
end

local INDENT = '    '

function Odyssey:resistanceLines(target)
    local cfg = self.cfg
    local r = target and Odyssey.resistances(target.name)
    if not r then return {} end
    local best, worst
    for _, p in ipairs(PHYS) do
        local v = r.phys[p[1]]
        if not best or v > best then best = v end
        if not worst or v < worst then worst = v end
    end
    local function phys(p)
        local v = r.phys[p[1]]
        local col = (best ~= worst and v == best) and C_GOOD or ((best ~= worst and v == worst) and C_BAD or C_VALUE)
        return col .. ('%.2f'):format(v) .. C_END
    end
    -- Elements: weak = above 1, strong = below 1 (sorted, top three each)
    local weak, strong = {}, {}
    for _, e in ipairs(ELEMENTS) do
        local v = r.elements[e]
        if v and v > 1.001 then weak[#weak + 1] = {e, v} elseif v and v < 0.999 then strong[#strong + 1] = {e, v} end
    end
    table.sort(weak, function(a, b) return a[2] > b[2] end)
    table.sort(strong, function(a, b) return a[2] < b[2] end)
    local function top(t) local o = {}; for i = 1, math.min(3, #t) do o[i] = t[i][1] end; return o end
    weak, strong = top(weak), top(strong)
    local show_el = cfg.show_elements ~= false

    local lines = {}
    if cfg.res_layout == 'list' then
        lines[1] = C_GOLD .. target.name .. C_END
        for _, p in ipairs(PHYS) do lines[#lines + 1] = INDENT .. C_LABEL .. p[2] .. C_END .. '  ' .. phys(p) end
        if show_el and #weak > 0 then
            lines[#lines + 1] = C_LABEL .. 'Weak' .. C_END
            for _, e in ipairs(weak) do lines[#lines + 1] = INDENT .. C_GOOD .. e .. C_END end
        end
        if show_el and #strong > 0 then
            lines[#lines + 1] = C_LABEL .. 'Strong' .. C_END
            for _, e in ipairs(strong) do lines[#lines + 1] = INDENT .. C_BAD .. e .. C_END end
        end
        return lines
    end

    local parts = {}
    for _, p in ipairs(PHYS) do parts[#parts + 1] = C_LABEL .. p[2] .. C_END .. ' ' .. phys(p) end
    lines[1] = C_GOLD .. target.name .. C_END .. '  ' .. table.concat(parts, '  ')
    if show_el then
        local s = ''
        if #weak > 0 then s = seg('Weak', C_GOOD .. table.concat(weak, ' ') .. C_END) end
        if #strong > 0 then s = s .. (s ~= '' and '   ' or '') .. seg('Strong', C_BAD .. table.concat(strong, ' ') .. C_END) end
        if s ~= '' then lines[#lines + 1] = s end
    end
    return lines
end

-- The panel's lines for where you are ('rabao', 'odyssey' or 'elsewhere'), without the target part
function Odyssey:statusLines(where)
    local cfg, c = self.cfg, self.counts
    local place = where == 'rabao' and 'Rabao' or (where == 'odyssey' and (self.sheol or 'Lobby') or '')
    local head = C_GOLD .. 'Odyssey' .. C_END .. (place ~= '' and (C_DIM .. '  ' .. place .. C_END) or '')

    local total = self.total or ((cfg.seg_total or 0) > 0 and cfg.seg_total or nil)
    local segs = {seg('Segments', C_VALUE .. (total and commas(total) or '?') .. C_END)}
    if where == 'odyssey' and cfg.show_run ~= false then segs[#segs + 1] = seg('Run', run_color(self.run) .. '+' .. commas(self.run) .. C_END) end
    if cfg.show_best ~= false and (cfg.seg_record or 0) > 0 then segs[#segs + 1] = seg('Best', C_VALUE .. commas(cfg.seg_record) .. C_END) end

    local mog
    if c.mog then mog = C_GOOD .. 'Held' .. C_END
    else
        local left = self:readyAt() - os.time()
        mog = left > 0 and (C_DIM .. 'in ' .. fmt_left(left) .. C_END) or (C_GOLD .. 'Ready' .. C_END)
    end
    local items = {seg('Moglophone', mog), seg('II', n3(c.mog2)), seg('Amps', (c.amps == 0 and C_BAD or C_VALUE) .. commas(c.amps) .. C_END)}
    if where == 'odyssey' and self.sheol == 'Sheol Gaol' then
        items[#items + 1] = c.amplified and (C_GOOD .. 'Amplified' .. C_END) or (C_BAD .. 'Not amplified' .. C_END)
    end

    if cfg.layout == 'line' then
        local all = {head}
        for _, s in ipairs(segs) do all[#all + 1] = s end
        for _, s in ipairs(items) do all[#all + 1] = s end
        return {table.concat(all, '   ')}
    end
    return {head, table.concat(segs, '   '), table.concat(items, '   ')}
end

-- Everything in the main box (the target part too, when it's attached)
function Odyssey:buildLines(where, target)
    local out = self:statusLines(where)
    if self.cfg.res_attach ~= false and self.cfg.show_res and where == 'odyssey' then
        for _, l in ipairs(self:resistanceLines(target)) do out[#out + 1] = l end
    end
    return out
end

function Odyssey:destroyDisplay()
    if self.text then self.text:destroy() end
    if self.rtext then self.rtext:destroy() end
    self.text, self.rtext, self.last_text, self.last_rtext = nil, nil, nil, nil
end

function Odyssey:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.cfg = cfg
    for k, v in pairs(DEFAULT_CFG) do
        if cfg[k] == nil then cfg[k] = type(v) == 'table' and {x = v.x, y = v.y} or v end
    end
    -- v2: the target part is its own movable box by default (it used to sit under the panel)
    if (cfg.ody_v or 1) < 2 then
        cfg.res_attach, cfg.ody_v = false, 2
        save()
    end
    self.x, self.y = cfg.pos.x or 0, cfg.pos.y or 0
    OdysseyTarget.x, OdysseyTarget.y = cfg.res_pos.x or 0, cfg.res_pos.y or 0
    local size = cfg.font_size
    if not size or size <= 0 then
        size = settings and settings.points_bar and settings.points_bar.font_size or 9
        if size <= 0 then size = settings and settings.target_bar and settings.target_bar.font_size or 10 end
    end
    local function box(x, y)
        return texts.new('', {
            pos = {x = x, y = y},
            text = {size = size, font = cfg.font, stroke = STROKE},
            flags = {bold = true, draggable = false, italic = false},
            bg = {visible = false},
        })
    end
    self.text = box(self.x, self.y)
    self.rtext = box(OdysseyTarget.x, OdysseyTarget.y)
    if not self.loaded then
        self.loaded = true
        self.total = (cfg.seg_total or 0) > 0 and cfg.seg_total or nil
        local zone = zone_id()
        if zone and ODYSSEY[zone] then
            -- Reloaded mid-run: pick it back up if it started within the last 2 hours
            self.in_odyssey = true
            if (cfg.run_start or 0) > 0 and os.time() - cfg.run_start < 7200 then
                self.run = cfg.run or 0
            else
                self.run = 0; cfg.run_start = os.time()
            end
        elseif (cfg.run or 0) > (cfg.seg_record or 0) then
            cfg.seg_record = cfg.run      -- logged out mid-run last time: keep that run's best
            cfg.run, cfg.run_start = 0, 0
        end
        local last = windower.packets and windower.packets.last_incoming and windower.packets.last_incoming(0x118)
        if last then pcall(function() local p = packets.parse('incoming', last); if p['Mog Segments'] then self:setTotal(p['Mog Segments']) end end) end
    end
end

local DEMO_TARGET = {name = 'Nostos Bat'}

function Odyssey:hideAll()
    if self.text then self.text:hide() end
    if self.rtext then self.rtext:hide() end
end

-- Called from EB2's main update loop (~10/s)
function Odyssey:update(setup_mode)
    if not self.text then
        if settings and not settings.odyssey_bar then settings.odyssey_bar = DEFAULT_CFG end
        self:initialize(settings and settings.odyssey_bar or DEFAULT_CFG)
    end
    if not self.text or not self.cfg then return end
    local cfg = self.cfg
    local info = windower.ffxi.get_info()
    if not cfg.show or not info or not info.logged_in or (self.zoning and not setup_mode)
        or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs) then
        self:hideAll()
        return
    end

    local now = os.clock()
    if not self.counts_at or now - self.counts_at >= 1 then self.counts_at = now; self:refreshCounts() end

    local where
    if setup_mode then where = 'odyssey'
    elseif ODYSSEY[info.zone] then where = 'odyssey'
    elseif info.zone == RABAO and cfg.show_rabao then where = 'rabao'
    elseif cfg.show_anywhere then where = 'elsewhere' end
    if not where then self:hideAll() return end

    local target
    if setup_mode then
        self.sheol = 'Sheol A'
        target = DEMO_TARGET
    else
        if where == 'odyssey' and (not self.sheol_at or now - self.sheol_at >= 2) then self.sheol_at = now; self.sheol = self:findSheol() end
        local t = windower.ffxi.get_mob_by_target('t')
        if t and t.spawn_type == 16 then target = t end
    end

    local str = table.concat(self:buildLines(where, target), '\n')
    if str ~= self.last_text then
        self.text:text(str)
        self.last_text = str
    end
    self.text:pos(self.x, self.y)
    self.text:show()

    -- The target part in its own box
    local rstr = ''
    if cfg.res_attach == false and cfg.show_res and where == 'odyssey' then
        rstr = table.concat(self:resistanceLines(target), '\n')
    end
    if rstr == '' then
        self.rtext:hide()
    else
        if rstr ~= self.last_rtext then
            self.rtext:text(rstr)
            self.last_rtext = rstr
        end
        self.rtext:pos(OdysseyTarget.x, OdysseyTarget.y)
        self.rtext:show()
    end
end

-- ---------------------------------------------------------------------------
-- Dragging (used by EB2's setup-mode mouse handler). The target box drags on its own.
-- ---------------------------------------------------------------------------
function Odyssey:hover(x, y)
    return self.text ~= nil and self.text:visible() and self.text:hover(x, y) or false
end

function Odyssey:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    if self.text then self.text:pos(x, y) end
end

OdysseyTarget = {x = 0, y = 0}

function OdysseyTarget:hover(x, y)
    local t = Odyssey.rtext
    return t ~= nil and t:visible() and t:hover(x, y) or false
end

function OdysseyTarget:move(x, y)
    self.x, self.y = x, y
    if Odyssey.cfg then Odyssey.cfg.res_pos = {x = x, y = y} end
    if Odyssey.rtext then Odyssey.rtext:pos(x, y) end
end

-- ---------------------------------------------------------------------------
-- Commands: //eb ody ... (or //eb odyssey ...)
-- ---------------------------------------------------------------------------
function Odyssey:handleCommand(args)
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
    elseif cmd == 'rabao' then flag('show_rabao', 'Show in Rabao')
    elseif cmd == 'anywhere' then flag('show_anywhere', 'Show everywhere')
    elseif cmd == 'res' or cmd == 'resist' or cmd == 'resistances' then flag('show_res', 'Target resistances')
    elseif cmd == 'alert' then flag('mog_alert', 'Moglophone ready alert')
    elseif cmd == 'run' then flag('show_run', 'Show this run')
    elseif cmd == 'best' and (args[2] or ''):lower() ~= 'reset' then flag('show_best', 'Show best run')
    elseif cmd == 'elements' then flag('show_elements', 'Weak / strong elements')
    elseif cmd == 'layout' then
        local v = (args[2] or ''):lower()
        if v ~= 'stacked' and v ~= 'line' then say('layout stacked | line') return end
        cfg.layout = v; save(); say('Layout: ' .. v)
    elseif cmd == 'target' or cmd == 'tgt' then
        local v = (args[2] or ''):lower()
        if v == 'rows' or v == 'list' then cfg.res_layout = v; save(); say('Target part: ' .. v)
        elseif v == 'attach' or v == 'attached' then cfg.res_attach = true; save(); say('Target part: under the panel.')
        elseif v == 'detach' or v == 'separate' then
            cfg.res_attach = false; save(); say('Target part: its own box (move it with //eb setup).')
        else say('target rows | list | attach | detach') end
    elseif cmd == 'style' then
        local v = (args[2] or ''):lower()
        if v == 'compact' then
            cfg.layout, cfg.res_layout, cfg.res_attach = 'line', 'list', false
        elseif v == 'classic' or v == 'default' then
            cfg.layout, cfg.res_layout, cfg.res_attach = 'stacked', 'rows', true
        else say('style compact (one line + target list in its own box) | classic') return end
        save(); say('Style: ' .. v .. '. Move the pieces with //eb setup.')
    elseif cmd == 'best' and (args[2] or ''):lower() == 'reset' then
        cfg.seg_record = 0; save(); say('Best run cleared.')
    elseif cmd == 'mog' then
        local h = tonumber(args[2])
        if h then
            self:setReadyAt(os.time() + h * 3600); self.mog_told = false
            say(('Next moglophone set to %s from now.'):format(fmt_left(h * 3600)))
        else
            local left = self:readyAt() - os.time()
            say(left > 0 and ('Next moglophone in ' .. fmt_left(left) .. '.') or 'Your next moglophone is ready.')
        end
    elseif cmd == 'status' then
        say(('segments=%s run=%d best=%d msg=%d in_odyssey=%s sheol=%s'):format(tostring(self.total), self.run,
            cfg.seg_record or 0, cfg.seg_msg or 0, tostring(self.in_odyssey), tostring(self.sheol)))
    else
        for _, line in ipairs({
            'Odyssey (//eb ody):',
            '  on / off - The panel (shows in Rabao and inside Odyssey)',
            '  rabao [on|off] - Show it in Rabao',
            '  anywhere [on|off] - Show it everywhere',
            '  res [on|off] - Your target\'s resistances inside Sheol',
            '  alert [on|off] - Chat note when your next moglophone is ready',
            '  mog [hours] - Time to your next moglophone (or set it by hand)',
            '  style compact | classic - One line + target list in its own box, or the 3-line panel',
            '  layout stacked | line - The panel on 3 lines or 1',
            '  target rows | list | attach | detach - The target part: 2 lines or a list; under the panel or its own box',
            '  run / best / elements [on|off] - Show this run / best run / weak & strong elements',
            '  best reset - Clear your best run',
            '  Segments update as you earn them, or when you open the Currencies menu.',
            '  Move it with //eb setup like the other bars.',
        }) do windower.add_to_chat(207, line) end
    end
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
windower.register_event('incoming chunk', function(id, data, modified, injected, blocked)
    if id == 0x00B then Odyssey.zoning = true return end
    if id == 0x00A then Odyssey.zoning = false return end
    if injected or blocked then return end
    if id == 0x118 then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p and p['Mog Segments'] then Odyssey:setTotal(p['Mog Segments']) end
    elseif id == 0x02A then
        local zone = zone_id()
        if not zone or not ODYSSEY[zone] then return end
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p then
            Odyssey:checkMessage(bit.band(p['Message ID'] or 0, 0x3FFF), p['Param 1'], p['Param 2'])
        end
    end
end)

windower.register_event('zone change', function(new_id, old_id)
    Odyssey:enterZone(new_id, old_id)
end)

windower.register_event('login', function()
    Odyssey.had_mog, Odyssey.mog_told, Odyssey.counts_at = nil, false, nil
end)
