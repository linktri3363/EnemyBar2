--[[
    Points module for EnemyBar2.

    Experience / merit / capacity / exemplar points with per-hour rates, Sparks, Unity accolades,
    the Dynamis timer and granules, Abyssea lights and visitant time (based on PointWatch by
    Byrthnoth, Copyright (c) 2014, BSD 3-clause license, see licenses/PointWatch-LICENSE.txt),
    plus a Gallimaufry ("muffins") tracker (idea from Gallionaire by Staticvoid): muffins held,
    muffins earned this Sortie run, and your best run.

    Passive only: it reads packets the game already receives and sends nothing to the server.
    The muffin total updates whenever you earn muffins in Sortie or open the Currencies menu.

    Commands: //eb pw (or //eb points) help
    Move it in setup mode (//eb setup) like the other bars.
]]

local texts   = require('texts')
local packets = require('packets')
local res     = require('resources')
local bit     = require('bit')
require('points_data')

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}

local C_LABEL = '\\cs(200,220,255)'
local C_VALUE = '\\cs(255,255,255)'
local C_DIM   = '\\cs(150,160,180)'
local C_GOOD  = '\\cs(187,255,0)'
local C_END   = '\\cr'

local MUFFIN_MSG_DEFAULT = 7238   -- 0x02A message ID (low 14 bits) for "obtained X gallimaufry"

local DEFAULT_CFG = {
    pos = {x = 172, y = -4}, font = 'Grammara', font_size = 9,   -- top of the screen, above the menu bar; 0 = match the target bar
    show = true, layout = 'line',                                  -- 'line' or 'stack'
    show_xp = true, show_merits = true, show_cp = true, show_ep = true,
    show_sparks = false, show_accolades = false,
    muffins = 'sortie',                                            -- 'sortie', 'always' or 'off'
    muffin_msg = MUFFIN_MSG_DEFAULT, muffin_total = 0, muffin_record = 0,
    muffin_run = 0, muffin_run_start = 0,
}

Points = {
    text = nil, cfg = nil, x = 0, y = 0, zoning = false, last_text = nil,
}

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
function Points:resetState()
    self.xp  = {registry = {}, current = 0, tnl = 0, rate = 0, total = 0, job_level = 0}
    self.lp  = {registry = self.xp.registry, current = 0, tnm = 10000, merits = 0, max_merits = 30}
    self.cp  = {registry = {}, current = 0, tnjp = 30000, jp = 0, max_jp = 500, rate = 0, total = 0}
    self.ep  = {registry = {}, current = 0, tnml = 0, ml = 0, rate = 0}
    self.sparks, self.accolades = 0, 0
    self.dynamis = {kis = {}, entry_time = 0, time_limit = 0, zone = 0}
    self.abyssea = {amber = 0, azure = 0, ruby = 0, pearlescent = 0, ebon = 0, silvery = 0, golden = 0,
                    time_remaining = 0, update_time = 0}
    self.muffins = self.muffins or {total = nil, run = 0, run_start = 0, in_sortie = false, record_told = false}
end
Points:resetState()

local function zone_id()
    local info = windower.ffxi.get_info()
    return info and info.zone
end

local function commas(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (out:gsub('^,', ''))
end

local function per_hour(n)
    return ('%.1fk'):format(math.floor((n or 0) / 100) / 10)
end

local RATE_SHOW_FOR = 300   -- show a per-hour rate only while there was a gain in the last 5 minutes

-- Rate over the last 10 minutes (needs at least 30 seconds of data)
local function rate_of(tab)
    local t, total, span, newest = os.clock(), 0, 29, math.huge
    for ts, pts in pairs(tab) do
        local diff = t - ts
        if diff > 600 then
            tab[ts] = nil
        else
            total = total + pts
            if diff > span then span = diff end
            if diff < newest then newest = diff end
        end
    end
    return span == 29 and 0 or math.floor(total / span * 3600), newest
end

-- ' 12.3k/hr' while points are coming in (gain in the last 5 minutes and enough data), else ''
local function rate_text(tab)
    local rate, since = rate_of(tab)
    if rate <= 0 or since > RATE_SHOW_FOR then return '' end
    return ' \\cs(150,160,180)' .. per_hour(rate) .. '/hr\\cr'
end

-- ---------------------------------------------------------------------------
-- Muffins (Gallimaufry)
-- ---------------------------------------------------------------------------
function Points:saveMuffins()
    if not self.cfg then return end
    local m = self.muffins
    self.cfg.muffin_total = m.total or self.cfg.muffin_total
    self.cfg.muffin_run = m.run
    self.cfg.muffin_run_start = m.run_start
    settings:save()
end

function Points:startRun()
    local m = self.muffins
    m.in_sortie, m.run, m.run_start, m.record_told = true, 0, os.time(), false
    self:saveMuffins()
end

function Points:endRun()
    local m, cfg = self.muffins, self.cfg
    if not m.in_sortie then return end
    m.in_sortie = false
    if m.run > 0 and cfg then
        if m.run > (cfg.muffin_record or 0) and m.run < 200000 then
            cfg.muffin_record = m.run
            windower.add_to_chat(207, ('EnemyBar: Sortie haul %s muffins. New best run!'):format(commas(m.run)))
        else
            windower.add_to_chat(207, ('EnemyBar: Sortie haul %s muffins (best %s).'):format(commas(m.run), commas(cfg.muffin_record)))
        end
    end
    m.run, m.run_start = 0, 0
    self:saveMuffins()
end

function Points:gainMuffins(amount, new_total)
    local m, cfg = self.muffins, self.cfg
    m.total = new_total
    if m.in_sortie then
        m.run = m.run + amount
        if not m.record_told and (cfg.muffin_record or 0) > 0 and m.run > cfg.muffin_record then
            m.record_told = true
            windower.add_to_chat(207, 'EnemyBar: this run just passed your best (' .. commas(cfg.muffin_record) .. ' muffins)!')
        end
    end
    self:saveMuffins()
end

-- 0x02A in Sortie: Param 1 = muffins gained, Param 2 = new total
function Points:checkMuffinMessage(msg, p1, p2)
    local m, cfg = self.muffins, self.cfg
    if not cfg or not p1 or not p2 or p1 <= 0 then return false end
    if msg == cfg.muffin_msg then
        if m.total ~= p2 then self:gainMuffins(p1, p2) end
        return true
    end
    -- SE added a currency and the message ID moved: learn it from a matching total
    if m.total and m.total > 0 and p2 == m.total + p1 then
        cfg.muffin_msg = msg
        self:gainMuffins(p1, p2)
        return true
    end
    return false
end

function Points:showMuffins(zone)
    local mode = self.cfg and self.cfg.muffins or 'sortie'
    if mode == 'off' then return false end
    return mode == 'always' or (zone and PointsData.muffin_zones[zone]) or false
end

-- ---------------------------------------------------------------------------
-- Points messages (XP / LP / CP / EP gains)
-- ---------------------------------------------------------------------------
function Points:expMessage(val, msg)
    local t = os.clock()
    local xp, lp, cp, ep = self.xp, self.lp, self.cp, self.ep
    if msg == 718 or msg == 735 then
        cp.registry[t] = (cp.registry[t] or 0) + val
        cp.total = cp.total + val
        cp.current = cp.current + val
        if cp.current >= cp.tnjp and cp.jp < cp.max_jp then
            cp.jp = math.min(cp.jp + math.floor(cp.current / cp.tnjp), cp.max_jp)
            cp.current = cp.current % cp.tnjp
        end
    elseif msg == 8 or msg == 105 or msg == 253 then   -- 253 = EXP chain
        xp.registry[t] = (xp.registry[t] or 0) + val
        xp.total = xp.total + val
        xp.current = math.min(xp.current + val, 55999)
        if xp.tnl > 0 and xp.current > xp.tnl then xp.current = xp.current - xp.tnl end
    elseif msg == 371 or msg == 372 then
        lp.registry[t] = (lp.registry[t] or 0) + val
        lp.current = lp.current + val
        if lp.current >= lp.tnm and lp.merits < lp.max_merits then
            lp.merits = math.min(lp.merits + math.floor(lp.current / lp.tnm), lp.max_merits)
            lp.current = lp.current % lp.tnm
        else
            lp.current = math.min(lp.current, lp.tnm - 1)
        end
    elseif msg == 809 or msg == 810 then
        ep.registry[t] = (ep.registry[t] or 0) + val
        ep.current = ep.current + val
        if ep.tnml > 0 and ep.current >= ep.tnml then ep.current = ep.current - ep.tnml end
    end
end

-- ---------------------------------------------------------------------------
-- Packet handlers
-- ---------------------------------------------------------------------------
local granule_kis = nil
local function get_granule_kis()
    if granule_kis then return granule_kis end
    granule_kis = {}
    for _, ki in pairs(res.key_items) do
        if ki.en and ki.en:find('granules of time$') then
            granule_kis[#granule_kis + 1] = {type = math.floor(ki.id / 0x200), offset = ki.id % 0x200,
                name = ki.en:match('%w+')}
        end
    end
    return granule_kis
end

local handlers = {}

handlers[0x029] = function(data)
    local p = packets.parse('incoming', data)
    Points:expMessage(p['Param 1'], p['Message'])
end
handlers[0x02D] = handlers[0x029]

handlers[0x02A] = function(data)
    local zone = zone_id()
    local p = packets.parse('incoming', data)
    local msg = bit.band(p['Message ID'] or 0, 0x3FFF)

    if zone and PointsData.sortie_zones[zone] then
        Points:checkMuffinMessage(msg, p['Param 1'], p['Param 2'])
        return
    end

    local z = zone and PointsData.abyssea[zone]
    if not z then return end
    local a = Points.abyssea
    local p1, p2, p3, p4 = p['Param 1'], p['Param 2'], p['Param 3'], p['Param 4']
    for name, rel in pairs(z.msgs) do
        if rel + z.offset == msg then
            if name == 'pearl_ebon_gold_silvery' then
                a.pearlescent, a.ebon, a.golden, a.silvery = p1, p2, p3, p4
            elseif name == 'azure_ruby_amber' then
                a.azure, a.ruby, a.amber = p1, p2, p3
            elseif name == 'amber_light' then a.amber = math.min(a.amber + 8, 255)
            elseif name == 'azure_light' then a.azure = math.min(a.azure + 8, 255)
            elseif name == 'ruby_light' then a.ruby = math.min(a.ruby + 8, 255)
            elseif name == 'pearlescent_light' then a.pearlescent = math.min(a.pearlescent + 5, 230)
            elseif name == 'ebon_light' then a.ebon = math.min(a.ebon + p1 + 1, 200)
            elseif name == 'silvery_light' then a.silvery = math.min(a.silvery + 5 * (p1 + 1), 200)
            elseif name == 'golden_light' then a.golden = math.min(a.golden + 5 * (p1 + 1), 200)
            elseif name == 'visitant_status_extend' then
                a.time_remaining = a.time_remaining + p1
                a.update_time = os.clock()
            elseif name:find('visitant_status_', 1, true) then
                a.time_remaining = p1
                a.update_time = os.clock()
            end
        end
    end
end

handlers[0x055] = function(data)
    local p = packets.parse('incoming', data)
    local d = Points.dynamis
    for _, ki in ipairs(get_granule_kis()) do
        if p['Type'] == ki.type then
            local byte = p['Key item available']:byte(math.floor(ki.offset / 8) + 1)
            if byte and bit.band(bit.rshift(byte, ki.offset % 8), 1) == 1 then
                d.kis[ki.name] = true
                local map = PointsData.dynamis_map[d.zone]
                if map then
                    d.time_limit = 3600
                    for name, minutes in pairs(map) do
                        if d.kis[name] then d.time_limit = d.time_limit + minutes * 60 end
                    end
                end
            end
        end
    end
end

handlers[0x061] = function(data)
    local p = packets.parse('incoming', data)
    local xp, ep = Points.xp, Points.ep
    xp.current = p['Current EXP'] or xp.current
    xp.tnl = p['Required EXP'] or xp.tnl
    xp.job_level = p['Main Job Level'] or xp.job_level
    Points.accolades = p['Unity Points'] or Points.accolades
    ep.current = p['Current Exemplar Points'] or ep.current
    ep.tnml = p['Required Exemplar Points'] or ep.tnml
    ep.ml = PointsData.tnml[ep.tnml] or ep.ml
end

handlers[0x063] = function(data)
    local p = packets.parse('incoming', data)
    if p['Order'] == 2 then
        Points.lp.known = true
        Points.lp.current = p['Limit Points'] or Points.lp.current
        Points.lp.merits = p['Merit Points'] or Points.lp.merits
        Points.lp.max_merits = p['Max Merit Points'] or Points.lp.max_merits
        Points:saveMerits()
    elseif p['Order'] == 5 then
        local player = windower.ffxi.get_player()
        if player and player.main_job_full then
            local job = player.main_job_full
            Points.cp.current = p[job .. ' Capacity Points'] or Points.cp.current
            Points.cp.jp = p[job .. ' Job Points'] or Points.cp.jp
        end
    end
end

handlers[0x110] = function(data)
    local p = packets.parse('incoming', data)
    Points.sparks = p['Sparks Total'] or Points.sparks
end

handlers[0x118] = function(data)   -- Currencies 2 (sent when the client asks, e.g. opening the menu)
    local p = packets.parse('incoming', data)
    local total = p['Gallimaufry']
    if total then
        Points.muffins.total = total
        if Points.cfg and Points.cfg.muffin_total ~= total then
            Points.cfg.muffin_total = total
            settings:save()
        end
    end
end

windower.register_event('incoming chunk', function(id, data, modified, injected, blocked)
    if id == 0x00B then Points.zoning = true return end
    if id == 0x00A then Points.zoning = false return end
    if injected or blocked then return end
    local h = handlers[id]
    if h then
        local ok, err = pcall(h, data)
        if not ok then windower.add_to_chat(123, 'EnemyBar Points: packet error - ' .. tostring(err)) end
    end
end)

-- ---------------------------------------------------------------------------
-- Zones
-- ---------------------------------------------------------------------------
function Points:enterZone(new_id, old_id)
    local zone_name = new_id and res.zones[new_id] and res.zones[new_id].english or ''
    local d, a = self.dynamis, self.abyssea

    if old_id and PointsData.sortie_zones[old_id] and not PointsData.sortie_zones[new_id] then
        self:endRun()
    end
    if new_id and PointsData.sortie_zones[new_id] and not (old_id and PointsData.sortie_zones[old_id]) then
        self:startRun()
    end

    a.update_time, a.time_remaining = 0, 0
    d.entry_time, d.time_limit, d.zone = 0, 0, 0
    if zone_name:sub(1, 7) == 'Dynamis' then
        d.entry_time, d.time_limit, d.zone, d.kis = os.clock(), 3600, new_id, {}
    elseif zone_name:sub(1, 7) == 'Abyssea' then
        a.update_time, a.time_remaining = os.clock(), 5
        PointsData.update_abyssea_offset(new_id)
    end
end

windower.register_event('zone change', function(new_id, old_id)
    local ok, err = pcall(Points.enterZone, Points, new_id, old_id)
    if not ok then windower.add_to_chat(123, 'EnemyBar Points: zone error - ' .. tostring(err)) end
end)

-- Merits: the game only sends them on zoning, so keep the last known values per character
-- and show those right away after a reload or login.
function Points:saveMerits()
    local lp, cfg = self.lp, self.cfg
    if not cfg or not lp.known then return end
    local c = cfg.merit_cache
    if type(c) == 'table' and c.merits == lp.merits and c.limit == lp.current and c.max == lp.max_merits then return end
    cfg.merit_cache = {merits = lp.merits, limit = lp.current, max = lp.max_merits}
    settings:save()
end

function Points:loadMerits()
    local c = self.cfg and self.cfg.merit_cache
    if type(c) ~= 'table' or not tonumber(c.merits) then return end
    local lp = self.lp
    lp.merits, lp.current, lp.max_merits = tonumber(c.merits), tonumber(c.limit) or 0, tonumber(c.max) or lp.max_merits
    lp.known = true
end

windower.register_event('unload', function()
    if Points.cfg then
        pcall(Points.saveMuffins, Points)
        pcall(Points.saveMerits, Points)
    end
end)

windower.register_event('logout', function()
    if Points.cfg then
        pcall(Points.saveMerits, Points)
        pcall(Points.saveMuffins, Points)
    end
    -- Next character starts clean and loads its own saved merits and muffins
    Points.muffins = nil
    Points:resetState()
    Points.loaded = false
end)

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------
function Points:destroyDisplay()
    if self.text then self.text:destroy() end
    self.text, self.last_text = nil, nil
end

function Points:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.cfg = cfg
    for k, v in pairs(DEFAULT_CFG) do
        if cfg[k] == nil then cfg[k] = v end
    end
    -- v2.6.0 put it mid-screen at the target bar's size; move an untouched one to the top, smaller
    if not cfg.placed_v261 then
        cfg.placed_v261 = true
        if cfg.pos and cfg.pos.x == 500 and cfg.pos.y == 50 and (cfg.font_size or 0) == 0 then
            cfg.pos = {x = DEFAULT_CFG.pos.x, y = DEFAULT_CFG.pos.y}
            cfg.font_size = DEFAULT_CFG.font_size
        end
        if settings and settings.save then settings:save() end
    end
    self.x, self.y = cfg.pos.x or 0, cfg.pos.y or 0
    local size = cfg.font_size
    if not size or size <= 0 then
        size = settings and settings.target_bar and settings.target_bar.font_size or 12
    end
    self.text = texts.new('', {
        pos = {x = self.x, y = self.y},
        text = {size = size, font = cfg.font, stroke = STROKE},
        flags = {bold = true, draggable = false, italic = false},
        bg = {visible = false},
    })

    if not self.loaded then
        self.loaded = true
        local m = self.muffins
        m.total = m.total or (cfg.muffin_total and cfg.muffin_total > 0 and cfg.muffin_total) or nil
        local zone = zone_id()
        if (not zone or not PointsData.sortie_zones[zone]) and (cfg.muffin_run or 0) > (cfg.muffin_record or 0)
            and cfg.muffin_run < 200000 then
            -- Logged out or unloaded mid-run last time: keep that run's best
            cfg.muffin_record = cfg.muffin_run
            cfg.muffin_run, cfg.muffin_run_start = 0, 0
            settings:save()
        end
        if zone and PointsData.sortie_zones[zone] then
            m.in_sortie = true
            -- Reloaded mid-run: pick the run back up if it started within the last 70 minutes
            if (cfg.muffin_run_start or 0) > 0 and os.time() - cfg.muffin_run_start < 70 * 60 then
                m.run, m.run_start = cfg.muffin_run or 0, cfg.muffin_run_start
                m.record_told = (cfg.muffin_record or 0) > 0 and m.run > cfg.muffin_record
            else
                m.run, m.run_start = 0, os.time()
            end
        end
        if zone then
            local name = res.zones[zone] and res.zones[zone].english or ''
            if name:sub(1, 7) == 'Dynamis' then
                self.dynamis.entry_time, self.dynamis.time_limit, self.dynamis.zone = os.clock(), 3600, zone
            elseif name:sub(1, 7) == 'Abyssea' then
                PointsData.update_abyssea_offset(zone)
            end
        end
        self:loadMerits()
        -- Job points for the current job straight from memory (the merit/JP packets only
        -- arrive on zoning, so they may not be the last ones the game kept)
        local player = windower.ffxi.get_player()
        local jp = player and player.job_points and player.main_job and player.job_points[player.main_job:lower()]
        if jp and jp.jp then
            self.cp.jp = jp.jp
            self.cp.current = jp.cp or self.cp.current
        end
        -- Read what the game already received before EB2 loaded (passive)
        for _, id in ipairs({0x055, 0x061, 0x063, 0x110, 0x118}) do
            local last = windower.packets.last_incoming(id)
            if last then pcall(handlers[id], last) end
        end
    end
end

-- Gallionaire's colors: red -> orange -> yellow -> green -> blue -> purple at 0/20k/30k/40k/50k/60k
local RUN_COLORS = {
    {0, 255, 60, 60}, {20000, 255, 165, 0}, {30000, 255, 255, 0},
    {40000, 80, 255, 80}, {50000, 90, 150, 255}, {60000, 200, 110, 255},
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

local function seg(label, value)
    return C_LABEL .. label .. C_END .. ' ' .. value
end

function Points:buildSegments(zone)
    local cfg, out = self.cfg, {}
    local xp, lp, cp, ep = self.xp, self.lp, self.cp, self.ep
    local xp_rate = rate_text(xp.registry)

    if cfg.show_xp and xp.job_level > 0 and xp.job_level < 99 then
        out[#out + 1] = seg('XP', C_VALUE .. commas(xp.current) .. '/' .. commas(xp.tnl) .. C_END .. xp_rate)
    end
    if cfg.show_merits and lp.known then
        -- Full: '75/75' in green. Otherwise merits plus progress to the next one: '12.43/75'
        local full = lp.merits >= lp.max_merits
        local merits = full and tostring(lp.merits)
            or ('%.2f'):format(math.floor(lp.current / lp.tnm * 100) / 100 + lp.merits)
        local s = seg('Merits', (full and C_GOOD or C_VALUE) .. merits .. C_END .. C_DIM .. '/' .. lp.max_merits .. C_END)
        if xp.job_level >= 99 then s = s .. xp_rate end
        out[#out + 1] = s
    end
    if cfg.show_merits and not lp.known then
        -- Not seen yet on this character: the game sends merits when you zone, then they're remembered
        out[#out + 1] = seg('Merits', C_DIM .. '? (zone once)' .. C_END)
    end
    if cfg.show_cp then
        local jp = tostring(math.floor(cp.jp))   -- whole job points only
        out[#out + 1] = seg('JP', (cp.jp >= cp.max_jp and C_GOOD or C_VALUE) .. jp .. C_END .. rate_text(cp.registry))
    end
    if cfg.show_ep and ep.tnml and ep.tnml > 0 then
        out[#out + 1] = seg('ML' .. (ep.ml or 0), C_VALUE .. commas(ep.current) .. '/' .. commas(ep.tnml) .. C_END
            .. rate_text(ep.registry))
    end
    if cfg.show_sparks then out[#out + 1] = seg('Sparks', C_VALUE .. commas(self.sparks) .. C_END) end
    if cfg.show_accolades then out[#out + 1] = seg('Accolades', C_VALUE .. commas(self.accolades) .. C_END) end

    -- Dynamis
    local d = self.dynamis
    if d.entry_time > 0 then
        local left = d.entry_time + d.time_limit - os.clock()
        if left > 0 then
            local kis = ''
            for _, name in ipairs({'Crimson', 'Azure', 'Amber', 'Alabaster', 'Obsidian'}) do
                kis = kis .. (d.kis[name] and (C_GOOD .. 'O' .. C_END) or (C_DIM .. 'X' .. C_END))
            end
            out[#out + 1] = seg('Dynamis', C_VALUE .. os.date('!%H:%M:%S', left) .. C_END .. ' ' .. kis)
        end
    end

    -- Abyssea
    local a = self.abyssea
    if a.update_time > 0 then
        local mins = math.floor((os.clock() - a.update_time) / 60)
        if mins >= 1 then
            a.time_remaining = math.max(0, a.time_remaining - mins)
            a.update_time = a.update_time + mins * 60
        end
        out[#out + 1] = seg('Time', C_VALUE .. a.time_remaining .. 'm' .. C_END)
        out[#out + 1] = ('%sPearl%s %d %sEbon%s %d %sGold%s %d %sSilver%s %d %sAzure%s %d %sRuby%s %d %sAmber%s %d'):format(
            C_LABEL, C_END, a.pearlescent, C_LABEL, C_END, a.ebon, C_LABEL, C_END, a.golden, C_LABEL, C_END, a.silvery,
            C_LABEL, C_END, a.azure, C_LABEL, C_END, a.ruby, C_LABEL, C_END, a.amber)
    end

    -- Muffins
    if self:showMuffins(zone) then
        local m = self.muffins
        local s = seg('Muffins', C_VALUE .. (m.total and commas(m.total) or '?') .. C_END)
        if m.in_sortie then
            s = s .. '  ' .. seg('Run', run_color(m.run) .. commas(m.run) .. C_END)
        end
        s = s .. '  ' .. seg('Best', C_VALUE .. commas(cfg.muffin_record or 0) .. C_END)
        out[#out + 1] = s
    end
    return out
end

local DEMO = {
    xp = {registry = {}, current = 12345, tnl = 44000, job_level = 99},
    lp = {current = 4321, tnm = 10000, merits = 12, max_merits = 75, known = true},
    cp = {registry = {}, current = 15000, tnjp = 30000, jp = 432, max_jp = 500},
    ep = {registry = {}, current = 52000, tnml = 173018, ml = 25},
}

-- Called from EB2's main update loop (~10/s)
function Points:update(setup_mode)
    if not self.text then
        if settings and not settings.points_bar then settings.points_bar = DEFAULT_CFG end
        self:initialize(settings and settings.points_bar or DEFAULT_CFG)
    end
    if not self.text or not self.cfg then return end
    local info = windower.ffxi.get_info()
    if not self.cfg.show or not info.logged_in or (self.zoning and not setup_mode)
        or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs) then
        self.text:hide()
        return
    end

    local segs
    if setup_mode then
        local saved = {self.xp, self.lp, self.cp, self.ep, self.muffins}
        self.xp, self.lp, self.cp, self.ep = DEMO.xp, DEMO.lp, DEMO.cp, DEMO.ep
        self.muffins = {total = 123456, run = 45210, in_sortie = true}
        segs = self:buildSegments(133)
        self.xp, self.lp, self.cp, self.ep, self.muffins = saved[1], saved[2], saved[3], saved[4], saved[5]
    else
        segs = self:buildSegments(info.zone)
    end
    if #segs == 0 then self.text:hide() return end

    local str = table.concat(segs, self.cfg.layout == 'stack' and '\n' or '   ')
    if str ~= self.last_text then
        self.text:text(str)
        self.last_text = str
    end
    self.text:pos(self.x, self.y)
    self.text:show()
end

-- ---------------------------------------------------------------------------
-- Dragging (used by EB2's setup-mode mouse handler)
-- ---------------------------------------------------------------------------
function Points:hover(x, y)
    return self.text ~= nil and self.text:visible() and self.text:hover(x, y) or false
end

function Points:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    if self.text then self.text:pos(x, y) end
end

-- ---------------------------------------------------------------------------
-- Commands: //eb pw ... or //eb points ...
-- ---------------------------------------------------------------------------
local TOGGLES = {xp = 'show_xp', merits = 'show_merits', merit = 'show_merits', lp = 'show_merits',
    cp = 'show_cp', jp = 'show_cp', ep = 'show_ep', ml = 'show_ep', sparks = 'show_sparks',
    accolades = 'show_accolades', unity = 'show_accolades'}

function Points:handleCommand(args)
    local cmd = (args[1] or 'help'):lower()
    local arg = args[2] and args[2]:lower()
    local function say(msg, col) windower.add_to_chat(col or 207, 'EnemyBar Points: ' .. msg) end
    if not self.cfg then say('Not initialized yet.', 123) return end
    local cfg = self.cfg

    if cmd == 'on' or cmd == 'off' or cmd == 'toggle' then
        if cmd == 'toggle' then cfg.show = not cfg.show else cfg.show = (cmd == 'on') end
        say('module ' .. (cfg.show and 'on' or 'off') .. '.')
    elseif TOGGLES[cmd] then
        local key = TOGGLES[cmd]
        if arg == 'on' then cfg[key] = true elseif arg == 'off' then cfg[key] = false else cfg[key] = not cfg[key] end
        say(cmd .. ' ' .. (cfg[key] and 'shown' or 'hidden') .. '.')
    elseif cmd == 'stack' or cmd == 'line' then
        cfg.layout = cmd
        say(cmd == 'stack' and 'one item per line.' or 'everything on one line.')
    elseif cmd == 'size' and tonumber(arg) then
        cfg.font_size = math.max(0, tonumber(arg))
        self:initialize(cfg)
        say('font size ' .. (cfg.font_size == 0 and 'matches the target bar' or cfg.font_size) .. '.')
    elseif cmd == 'reset' then
        local m = self.muffins
        self:resetState()
        self.muffins = m
        self:loadMerits()
        say('rates and counters reset.')
    elseif cmd == 'muffins' or cmd == 'muffin' or cmd == 'galli' then
        if arg == 'always' or arg == 'sortie' or arg == 'off' then
            cfg.muffins = arg
            say('muffins shown ' .. (arg == 'always' and 'everywhere' or arg == 'sortie' and 'in Sortie and its home zones' or 'nowhere') .. '.')
        elseif arg == 'on' then
            cfg.muffins = 'sortie'
            say('muffins shown in Sortie and its home zones.')
        elseif arg == 'resetrun' then
            self.muffins.run = 0
            self:saveMuffins()
            say('this run reset to 0.')
        elseif arg == 'resetbest' then
            cfg.muffin_record = 0
            say('best run cleared.')
        else
            local m = self.muffins
            say(('held %s, this run %s, best %s. Options: //eb pw muffins [always|sortie|off|resetrun|resetbest]'):format(
                m.total and commas(m.total) or '? (open the Currencies menu)', commas(m.run), commas(cfg.muffin_record)))
            return
        end
    else
        local help = {
            'Points (//eb pw or //eb points):',
            '  on / off / toggle - Show or hide the module',
            '  xp / merits / cp / ep / sparks / accolades [on/off] - Show or hide a part',
            '  muffins [always|sortie|off|resetrun|resetbest] - Gallimaufry tracker',
            '  line / stack - One line, or one item per line',
            '  size <n> - Font size (0 = match the target bar)',
            '  reset - Reset XP/CP/EP rates',
            '  Move it with //eb setup like the other bars.',
        }
        for _, l in ipairs(help) do windower.add_to_chat(207, l) end
        return
    end
    self.last_text = nil
    settings:save()
end
