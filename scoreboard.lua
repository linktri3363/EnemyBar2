--[[
    Scoreboard module for EnemyBar2 (based on Scoreboard by Suji / Jerry Hebert,
    Copyright (c) 2013-2014, BSD 3-clause license; see licenses/scoreboard-LICENSE.txt).

    Live damage meter for your alliance: one EB2-style bar per player, filled to their share of the
    top damage, with total damage, percent and DPS. Draggable in //eb setup like the other modules,
    with an optional dark box behind it (same steps as SkillchainsPlus: off/10/25/50/75/100%).

    Changes from the standalone addon:
      * Reads EB2's already-parsed action packets (no second packet decode, no 'actions' library).
      * Parses the alliance even while you're not engaged (support jobs hanging back). The DPS clock
        runs while anyone in the alliance, or their pet, is engaged.
      * Drain/Aspir-style HP drains on the mob count as damage.
      * Weapon skill stats keep a count and a sum instead of every hit, so memory doesn't grow
        over a long session.
      * 'off' stops all work; 'hide' keeps parsing with the display hidden.

    Commands: //eb sb help
]]

local texts  = require('texts')
local images = require('images')
local files  = require('files')

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------
local STROKE    = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local BOX_STEPS = {0, 10, 25, 50, 75, 100}
local BOX_PAD   = 6
local BOX_NAME  = 'eb2_scoreboard_box'
local REDRAW_INTERVAL = 0.5     -- seconds between display rebuilds
local ALLY_REFRESH    = 1.0     -- seconds between alliance list rebuilds

local DEFAULT_CFG = {
    pos = {x = 500, y = 100},
    width = 300, font = 'Arial', font_size = 10,
    show = true,            -- false = module off (no parsing, nothing drawn)
    hidden = false,         -- true = keep parsing, don't draw
    numplayers = 8,
    box = 0, box_autohide = false,
    idle_hide = true, idle_minutes = 2,   -- hide after this many minutes with no new damage
    pets = 'combine',       -- 'combine' (one "Pets" row), 'owner' (credit the owner), 'separate'
    compact_sc = false,
    fellow = true,
    alli_dps = true,
    reset_filters = true,
    show_button = true,     -- the floating "SB" button that shows/hides the meter
    mode = 'dps',           -- what the meter shows: dps, acc, crit, ws, racc (the Mode button cycles)
    button = nil,           -- its own position (independent of the meter; starts beside the EB2 button)
    one_per_line = false,
}

local COLORS = {
    self  = {255, 200,  80},
    other = { 80, 140, 220},
    pet   = { 40, 150, 120},
    sc    = {170, 110, 230},
}

-- Message IDs (from Windower's actions library) where the target loses HP.
local TARGET_LOSES_HP = S{
    1, 2, 67, 77, 110, 157, 163, 185, 196, 197, 223, 229, 252, 264, 265,
    288, 289, 290, 291, 292, 293, 294, 295, 296, 297, 298, 299, 300, 301, 302,
    317, 352, 353, 379, 419, 522, 576, 577, 648, 650, 732, 767, 768,
}
-- The actor drains HP from the target (Drain, Absorb-type added effects...): the mob loses HP.
local ACTOR_STEALS_HP = S{161, 187, 227, 274, 281}
-- The target recovers HP (e.g. absorbed an element): counts as negative damage.
local TARGET_GAINS_HP = S{
    7, 24, 102, 103, 238, 263, 306, 318, 357, 367, 373, 382, 384,
    385, 386, 387, 388, 389, 390, 391, 392, 393, 394, 395, 396, 397, 398,
    539, 587, 606, 651, 769, 770,
}
-- Spikes: the attacker loses HP.
local SPIKE_DAMAGE = S{33, 44, 536}
-- Added-effect messages that mean a skillchain.
local SKILLCHAIN = S{
    196, 223, 288, 289, 290, 291, 292, 293, 294, 295, 296, 297, 298, 299,
    300, 301, 302, 385, 386, 387, 388, 389, 390, 391, 392, 393, 394, 395,
    396, 397, 398, 732, 767, 768, 769, 770,
}
local RANGED_HIT = S{157, 352, 576, 577}

local CHATMODES = S{'s', 'l', 'l2', 'p', 't', 'say', 'linkshell', 'linkshell2', 'party', 'tell', 'echo'}
local TELLMODES = S{'t', 'tell'}

-- name, kind ('avg' | 'pct' | 'range'), title
local STATS = {
    {'mavg',       'avg',   'Melee Non-Crit. Avg. Damage'},
    {'mrange',     'range', 'Melee Non-Crit. Range'},
    {'critavg',    'avg',   'Melee Crit. Avg. Damage'},
    {'critrange',  'range', 'Melee Crit. Range'},
    {'ravg',       'avg',   'Ranged Non-Crit. Avg. Damage'},
    {'rrange',     'range', 'Ranged Non-Crit. Range'},
    {'rcritavg',   'avg',   'Ranged Crit. Avg. Damage'},
    {'rcritrange', 'range', 'Ranged Crit. Range'},
    {'acc',        'pct',   'Accuracy'},
    {'racc',       'pct',   'Ranged Accuracy'},
    {'crit',       'pct',   'Melee Crit. Rate'},
    {'rcrit',      'pct',   'Ranged Crit. Rate'},
    {'wsavg',      'avg',   'WS Average'},
    {'wsacc',      'pct',   'WS Accuracy'},
}
local STAT_INFO = {}
for _, s in ipairs(STATS) do STAT_INFO[s[1]] = {kind = s[2], title = s[3]} end

Scoreboard = {
    cfg = nil, x = 0, y = 0,
    db = {},                -- db[mob_name][actor_name] = record
    filters = {},           -- lowercase Lua patterns
    clock = {seconds = 0, prev = 0, active = false},
    allies = {},            -- [mob id] = {name = ..., owner = owner name or nil}
    allies_at = -1,
    mob_names = {},         -- [mob id] = name (cleared on zone)
    last_tick = -1e9,
    last_activity = os.clock(), -- last time any damage was recorded (idle auto-hide)
    last_draw = -1e9,
    rows = {},              -- display rows: {bg, fg, name, total, pct, dps}
    shown = false,
}

local function say(msg, col) windower.add_to_chat(col or 207, 'EnemyBar Scoreboard: ' .. msg) end

local function now() return os.clock() end

-- ---------------------------------------------------------------------------
-- Data
-- ---------------------------------------------------------------------------
local function new_record(name)
    return {
        damage = 0,
        m_hits = 0, m_sum = 0, m_min = math.huge, m_max = 0, m_miss = 0,
        m_crits = 0, mc_sum = 0, mc_min = math.huge, mc_max = 0,
        r_hits = 0, r_sum = 0, r_min = math.huge, r_max = 0, r_miss = 0,
        r_crits = 0, rc_sum = 0, rc_min = math.huge, rc_max = 0,
        ws_count = 0, ws_sum = 0, ws_miss = 0,
        is_sc = name:match('^Skillchain %(') ~= nil or name:match('^SC:') ~= nil,
    }
end

function Scoreboard:record(mob, actor)
    self.last_activity = now()
    local per_mob = self.db[mob]
    if not per_mob then per_mob = {}; self.db[mob] = per_mob end
    local r = per_mob[actor]
    if not r then r = new_record(actor); per_mob[actor] = r end
    return r
end

local function add_hit(r, prefix, d)
    r[prefix .. '_sum'] = r[prefix .. '_sum'] + d
    r[prefix .. '_min'] = math.min(r[prefix .. '_min'], d)
    r[prefix .. '_max'] = math.max(r[prefix .. '_max'], d)
    r.damage = r.damage + d
end

function Scoreboard:isEmpty() return next(self.db) == nil end

function Scoreboard:mobPasses(mob)
    if #self.filters == 0 then return true end
    local name = mob:lower()
    for _, pat in ipairs(self.filters) do
        local ok, found = pcall(string.find, name, pat)
        if ok and found then return true end
    end
    return false
end

-- Damage per actor across the mobs that pass the filters: sorted {name, damage} list and the total.
function Scoreboard:damageTable()
    local per = {}
    for mob, actors in pairs(self.db) do
        if self:mobPasses(mob) then
            for name, r in pairs(actors) do per[name] = (per[name] or 0) + r.damage end
        end
    end
    local list, total = {}, 0
    for name, dmg in pairs(per) do
        list[#list + 1] = {name, dmg}
        total = total + dmg
    end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    return list, total
end

-- Returns {name = {value, samples}} (or {min, max} for ranges), merged across filtered mobs.
function Scoreboard:queryStat(stat, player)
    if player and player:match('^%a+$') then player = player:sub(1, 1):upper() .. player:sub(2):lower() end

    local merged = {}
    for mob, actors in pairs(self.db) do
        if self:mobPasses(mob) then
            for name, r in pairs(actors) do
                if (player and name == player) or (not player and not r.is_sc) then
                    local m = merged[name]
                    if not m then m = new_record(name); merged[name] = m end
                    for k, v in pairs(r) do
                        if type(v) == 'number' then
                            if k:match('_min$') then m[k] = math.min(m[k], v)
                            elseif k:match('_max$') then m[k] = math.max(m[k], v)
                            else m[k] = m[k] + v end
                        end
                    end
                end
            end
        end
    end

    local function avg(sum, n) return n > 0 and {sum / n, n} or {0, 0} end
    local function range(mn, mx) return {mn ~= math.huge and mn or mx, mx} end
    local function rate(good, n) return n > 0 and {good / n, n} or {0, 0} end

    local out = {}
    for name, m in pairs(merged) do
        local v
        if     stat == 'mavg'       then v = avg(m.m_sum, m.m_hits)
        elseif stat == 'mrange'     then v = range(m.m_min, m.m_max)
        elseif stat == 'critavg'    then v = avg(m.mc_sum, m.m_crits)
        elseif stat == 'critrange'  then v = range(m.mc_min, m.mc_max)
        elseif stat == 'ravg'       then v = avg(m.r_sum, m.r_hits)
        elseif stat == 'rrange'     then v = range(m.r_min, m.r_max)
        elseif stat == 'rcritavg'   then v = avg(m.rc_sum, m.r_crits)
        elseif stat == 'rcritrange' then v = range(m.rc_min, m.rc_max)
        elseif stat == 'acc'        then v = rate(m.m_hits + m.m_crits, m.m_hits + m.m_crits + m.m_miss)
        elseif stat == 'racc'       then v = rate(m.r_hits + m.r_crits, m.r_hits + m.r_crits + m.r_miss)
        elseif stat == 'crit'       then v = rate(m.m_crits, m.m_hits + m.m_crits)
        elseif stat == 'rcrit'      then v = rate(m.r_crits, m.r_hits + m.r_crits)
        elseif stat == 'wsavg'      then v = avg(m.ws_sum, m.ws_count)
        elseif stat == 'wsacc'      then v = rate(m.ws_count, m.ws_count + m.ws_miss)
        end
        out[name] = v
    end
    return out
end

function Scoreboard:reset()
    self.db = {}
    self.clock = {seconds = 0, prev = 0, active = false}
    if self.cfg and self.cfg.reset_filters then self.filters = {} end
    self.last_draw = -1e9
end

-- Reset from the command, the Reset button or the settings window.
function Scoreboard:resetNow(quiet)
    self:reset()
    self.last_activity = now()
    if not quiet then say('Reset.') end
end

-- ---------------------------------------------------------------------------
-- Alliance
-- ---------------------------------------------------------------------------
function Scoreboard:refreshAllies()
    local allies = {}
    local party = windower.ffxi.get_party() or {}
    local count_npcs = not self.cfg or self.cfg.fellow ~= false
    for _, member in pairs(party) do
        -- Trusts are party members too; they follow the Adventuring fellow/Trusts setting
        if type(member) == 'table' and member.mob and (count_npcs or not member.mob.is_npc) then
            allies[member.mob.id] = {name = member.mob.name, mob = member.mob}
            local pi = member.mob.pet_index
            if pi and pi > 0 then
                local pet = windower.ffxi.get_mob_by_index(pi)
                if pet then allies[pet.id] = {name = pet.name, owner = member.mob.name, mob = pet} end
            end
        end
    end
    if self.cfg and self.cfg.fellow then
        local fellow = windower.ffxi.get_mob_by_target('ft')
        if fellow then allies[fellow.id] = {name = fellow.name, mob = fellow} end
    end
    self.allies, self.allies_at = allies, now()
end

function Scoreboard:ally(id)
    local a = self.allies[id]
    -- A pet summoned since the last refresh won't be listed yet: refresh early on a miss.
    if not a and now() - self.allies_at > 0.25 then
        self:refreshAllies()
        a = self.allies[id]
    end
    return a
end

-- Row label for an ally (pets per the 'pets' setting).
function Scoreboard:actorName(a)
    if not a.owner then return a.name end
    local mode = self.cfg and self.cfg.pets or 'combine'
    if mode == 'owner' then return a.owner end
    if mode == 'separate' then return a.name:sub(1, 8) .. ' (' .. a.owner:sub(1, 3) .. ')' end
    return 'Pets'
end

function Scoreboard:mobName(id)
    local name = self.mob_names[id]
    if not name then
        local mob = windower.ffxi.get_mob_by_id(id)
        name = mob and mob.name
        if name then self.mob_names[id] = name end
    end
    return name
end

function Scoreboard:anyoneEngaged()
    local player = windower.ffxi.get_player()
    if not player then return false end
    if player.in_combat then return true end
    for _, a in pairs(self.allies) do
        local mob = a.mob and windower.ffxi.get_mob_by_id(a.mob.id)
        if mob and mob.status == 1 then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Parsing: called by EB2's ActionTracker with windower.packets.parse_action() output
-- ---------------------------------------------------------------------------
local function credit_hp(self, mob, actor, msg, param)
    if not param or param == 0 then return end
    local sign = (TARGET_LOSES_HP:contains(msg) or ACTOR_STEALS_HP:contains(msg)) and 1
              or TARGET_GAINS_HP:contains(msg) and -1
    if sign then
        local r = self:record(mob, actor)
        r.damage = r.damage + sign * param
    end
end

function Scoreboard:handleAction(ai)
    if not ai or not ai.targets or not self.cfg or not self.cfg.show then return end
    if now() - self.allies_at > ALLY_REFRESH then self:refreshAllies() end

    local actor_ally = self:ally(ai.actor_id)

    for _, target in ipairs(ai.targets) do
        local target_ally = self.allies[target.id]

        if actor_ally and not target_ally then
            -- Alliance hitting a mob
            local mob = self:mobName(target.id)
            if mob then
                local actor = self:actorName(actor_ally)
                for _, a in ipairs(target.actions or {}) do
                    local msg, p = a.message, a.param or 0
                    if msg == 1 then
                        local r = self:record(mob, actor); r.m_hits = r.m_hits + 1; add_hit(r, 'm', p)
                    elseif msg == 67 then
                        local r = self:record(mob, actor); r.m_crits = r.m_crits + 1; add_hit(r, 'mc', p)
                    elseif msg == 15 or msg == 63 then
                        local r = self:record(mob, actor); r.m_miss = r.m_miss + 1
                    elseif msg == 353 then
                        local r = self:record(mob, actor); r.r_crits = r.r_crits + 1; add_hit(r, 'rc', p)
                    elseif RANGED_HIT:contains(msg) then
                        local r = self:record(mob, actor); r.r_hits = r.r_hits + 1; add_hit(r, 'r', p)
                    elseif msg == 354 then
                        local r = self:record(mob, actor); r.r_miss = r.r_miss + 1
                    elseif msg == 188 then
                        local r = self:record(mob, actor); r.ws_miss = r.ws_miss + 1
                    elseif ai.category == 3 and (ai.param or 0) <= 256 and TARGET_LOSES_HP:contains(msg) then
                        -- Weapon skill (category 3, ids 1-256; higher ids are monster abilities)
                        local r = self:record(mob, actor)
                        r.ws_count, r.ws_sum, r.damage = r.ws_count + 1, r.ws_sum + p, r.damage + p
                    elseif msg == 802 then
                        -- Siren's Hysteric Assault (HP drain)
                        local r = self:record(mob, actor); r.damage = r.damage + p
                    else
                        credit_hp(self, mob, actor, msg, p)
                    end

                    -- Added effects (enspells, skillchains...)
                    local am = a.add_effect_message
                    if am and am ~= 0 then
                        local add_actor = actor
                        if SKILLCHAIN:contains(am) then
                            add_actor = self.cfg.compact_sc and ('SC:' .. actor:sub(1, 13))
                                                            or ('Skillchain (' .. actor:sub(1, 3) .. ')')
                        end
                        credit_hp(self, mob, add_actor, am, a.add_effect_param)
                    end
                end
            end
        elseif target_ally and not actor_ally then
            -- A mob hit an ally that has spikes up: the spike damage is the ally's
            local mob = self:mobName(ai.actor_id)
            if mob then
                for _, a in ipairs(target.actions or {}) do
                    local sm = a.spike_effect_message
                    if sm and SPIKE_DAMAGE:contains(sm) and (a.spike_effect_param or 0) ~= 0 then
                        local r = self:record(mob, self:actorName(target_ally))
                        r.damage = r.damage + a.spike_effect_param
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- DPS clock
-- ---------------------------------------------------------------------------
function Scoreboard:tickClock()
    local c = self.clock
    if self:anyoneEngaged() then
        local t = os.time()
        if c.prev == 0 then c.prev = t end
        c.seconds = c.seconds + (t - c.prev)
        c.prev = t
        c.active = true
    else
        c.active, c.prev = false, 0
    end
end

local function clock_string(seconds)
    local h = math.floor(seconds / 3600)
    local m = math.floor(seconds % 3600 / 60)
    local s = seconds % 60
    return (h > 0 and h .. 'h' or '') .. (m > 0 and m .. 'm' or '') .. s .. 's'
end

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------
local function new_text(cfg, scale)
    return texts.new('', {
        pos = {x = 0, y = 0},
        text = {size = math.floor(cfg.font_size * (scale or 1) + 0.5), font = cfg.font,
                red = 235, green = 235, blue = 235, stroke = STROKE},
        flags = {bold = true, draggable = false, italic = false},
        bg = {visible = false},
    })
end

local function new_image(file, w, h, rgb, alpha)
    return images.new({
        pos = {x = 0, y = 0},
        visible = false,
        color = {alpha = alpha, red = rgb[1], green = rgb[2], blue = rgb[3]},
        size = {width = w, height = h},
        texture = {path = windower.addon_path .. file, fit = true},
        repeatable = {x = 1, y = 1},
        draggable = false,
    })
end

-- Footer buttons, right to left from the DPS column's edge. Colors: alpha, r, g, b.
local FOOTER_BUTTONS = {
    {id = 'reset',  label = 'Reset',  bg = {200, 45, 45, 60}, hover = {230, 120, 95, 40}},
    {id = 'report', label = 'Report', bg = {200, 40, 60, 95}, hover = {230, 70, 120, 190}},
    {id = 'mode',   label = 'DPS',    bg = {200, 70, 45, 95}, hover = {230, 150, 90, 190}},   -- label = current mode
}

-- Display modes. cols = the three column headings; the Mode button shows `short`.
local MODES = {
    {id = 'dps',  short = 'DPS',   title = 'DPS',             cols = {'Total', 'Pct', 'DPS'}},
    {id = 'acc',  short = 'Acc',   title = 'Accuracy',        cols = {'Hits', 'Swings', 'Acc'},     stat = 'acc'},
    {id = 'crit', short = 'Crit',  title = 'Crit Rate',       cols = {'Crits', 'Hits', 'Crit'},     stat = 'crit'},
    {id = 'ws',   short = 'WS',    title = 'Weapon Skills',   cols = {'WS', 'WS Acc', 'Avg'},       stat = 'wsavg'},
    {id = 'racc', short = 'R.Acc', title = 'Ranged Accuracy', cols = {'Hits', 'Shots', 'R.Acc'},    stat = 'racc'},
}
local MODE_BY_ID = {}
for i, m in ipairs(MODES) do m.index = i; MODE_BY_ID[m.id] = m end
local REPORT_COOLDOWN = 3   -- seconds between Report clicks (no party-chat spam)

local function format_int(n)
    local s = tostring(math.floor(n + 0.5))
    local k
    repeat s, k = s:gsub('^(-?%d+)(%d%d%d)', '%1,%2') until k == 0
    return s
end

function Scoreboard:destroyDisplay()
    if self.box_made then windower.prim.delete(BOX_NAME); self.box_made = false end
    for _, e in ipairs(self.elements or {}) do e:destroy() end
    self.elements, self.rows, self.header, self.footer, self.labels = {}, {}, nil, nil, nil
    self.fbtn, self.label_str = nil, nil
    self.shown = false
end

function Scoreboard:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    for k, v in pairs(DEFAULT_CFG) do if cfg[k] == nil then cfg[k] = v end end
    self.cfg = cfg
    self.x, self.y = cfg.pos.x or 0, cfg.pos.y or 0

    local fs = cfg.font_size
    self.row_h  = fs + 8
    self.head_h = math.floor(fs * 3.2 + 0.5)    -- status line + column labels

    -- Box first so it draws underneath everything else
    windower.prim.create(BOX_NAME)
    windower.prim.set_color(BOX_NAME, 0, 10, 10, 20)
    windower.prim.set_visibility(BOX_NAME, false)
    self.box_made, self.box_shown = true, false

    self.header = new_text(cfg, 0.9)
    self.labels = {total = new_text(cfg, 0.8), pct = new_text(cfg, 0.8), dps = new_text(cfg, 0.8)}
    self.labels.total:text('Total'); self.labels.pct:text('Pct'); self.labels.dps:text('DPS')
    self.label_str = nil
    self.elements = {self.header, self.labels.total, self.labels.pct, self.labels.dps}
    for i = 1, cfg.numplayers do
        local row = {
            bg    = new_image('bg_body.png', cfg.width, self.row_h - 2, {0, 0, 0}, 170),
            fg    = new_image('fg_body.png', cfg.width, self.row_h - 2, COLORS.other, 220),
            name  = new_text(cfg),
            total = new_text(cfg),
            pct   = new_text(cfg),
            dps   = new_text(cfg),
        }
        self.rows[i] = row
        for _, k in ipairs({'bg', 'fg', 'name', 'total', 'pct', 'dps'}) do table.insert(self.elements, row[k]) end
    end
    self.footer = new_text(cfg, 0.9)
    table.insert(self.elements, self.footer)
    -- Report and Reset buttons on the footer row, right-aligned under the Total / Pct / DPS columns
    self.fbtn, self.fbtn_pressed = {}, nil
    for _, def in ipairs(FOOTER_BUTTONS) do
        local b = {def = def, hover = false}
        b.bg = images.new({
            pos = {x = 0, y = 0}, visible = false,
            color = {alpha = def.bg[1], red = def.bg[2], green = def.bg[3], blue = def.bg[4]},
            size = {width = 30, height = 12}, texture = {fit = false}, draggable = false,
        })
        b.txt = new_text(cfg, 0.8)
        b.txt:text(def.label)
        table.insert(self.elements, b.bg)
        table.insert(self.elements, b.txt)
        self.fbtn[def.id] = b
    end
    self.last_draw = -1e9
end

function Scoreboard:boxOpacity()
    local v = tonumber(self.cfg and self.cfg.box) or 0
    return math.max(0, math.min(100, v))
end

function Scoreboard:hide()
    for _, e in ipairs(self.elements or {}) do e:hide() end
    if self.box_made and self.box_shown then windower.prim.set_visibility(BOX_NAME, false); self.box_shown = false end
    self.shown = false
end

-- Width of a text in pixels. Windower only measures text after it has been drawn once, so until
-- then estimate it from the character count (bold digits are about 0.62 of the font size wide).
local function text_width(t, str, size)
    local ok, w = pcall(t.extents, t)
    if ok and type(w) == 'number' and w > 0 then return w end
    return math.floor(#(str or '') * size * 0.62 + 0.5)
end

-- Places and fills the display. lines = {{name, damage, total_damage, kind}}, header and footer strings.
-- Columns: Total, Pct and DPS are right-aligned to their own column edge, and each column is as wide
-- as its widest entry, measured, so large numbers can never run into the next column.
function Scoreboard:draw(header, lines, footer)
    local cfg, fs = self.cfg, self.cfg.font_size
    local x, y, w = self.x, self.y, cfg.width
    local text_dy = math.floor((self.row_h - 2 - fs * 1.35) / 2)
    local GAP = math.max(8, math.floor(fs * 0.9))

    -- Fill the row texts first so the columns can be measured
    local strs = {}
    for i, row in ipairs(self.rows) do
        local l = lines[i]
        if l then
            local s = l.cols and {total = l.cols[1], pct = l.cols[2], dps = l.cols[3]}
                   or {total = format_int(l[2]),
                       pct = l[3] > 0 and ('%.1f%%'):format(100 * l[2] / l[3]) or '0%',
                       dps = tostring(l[5] or '')}
            strs[i] = s
            row.total:text(s.total); row.pct:text(s.pct); row.dps:text(s.dps)
        end
    end
    local heads = (self.demo and MODES[1] or self:modeInfo()).cols   -- setup mode shows DPS sample rows
    local head = {total = heads[1], pct = heads[2], dps = heads[3]}
    for k, t in pairs(self.labels) do
        if not self.label_str or self.label_str[k] ~= head[k] then t:text(head[k]) end
    end
    self.label_str = head
    local col_w = {}
    for _, k in ipairs({'total', 'pct', 'dps'}) do
        local lw = text_width(self.labels[k], head[k], fs * 0.8)
        col_w[k] = lw
        for i, s in pairs(strs) do col_w[k] = math.max(col_w[k], text_width(self.rows[i][k], s[k], fs)) end
    end
    -- Right edges, from the bar's right end leftward
    local right = {dps = x + w - 4}
    right.pct = right.dps - col_w.dps - GAP
    right.total = right.pct - col_w.pct - GAP
    local names_end = right.total - col_w.total - GAP     -- names must stop before here
    local function place(t, str, r, ty, size) t:pos(r - text_width(t, str, size), ty) end

    self.header:text(header)
    self.header:pos(x, y)
    self.header:show()
    local label_y = y + math.floor(fs * 1.6 + 0.5)
    place(self.labels.total, head.total, right.total, label_y, fs * 0.8)
    place(self.labels.pct, head.pct, right.pct, label_y, fs * 0.8)
    place(self.labels.dps, head.dps, right.dps, label_y, fs * 0.8)
    for _, l in pairs(self.labels) do if #lines > 0 then l:show() else l:hide() end end

    local top = lines[1] and lines[1][2] or 0
    local ry = y + self.head_h
    for i, row in ipairs(self.rows) do
        local l = lines[i]
        if l then
            local frac = l.frac or ((top > 0 and l[2] > 0) and math.min(1, l[2] / top) or 0)
            local c = COLORS[l[4]] or COLORS.other
            row.bg:pos(x, ry); row.bg:show()
            row.fg:color(c[1], c[2], c[3])
            row.fg:size(math.max(1, math.floor(w * frac + 0.5)), self.row_h - 2)
            row.fg:pos(x, ry)
            if frac > 0 then row.fg:show() else row.fg:hide() end
            -- Name: shortened with ~ if it would reach the Total column
            local name = l[1]
            local room = names_end - (x + 4)
            -- (estimated from the length, not measured: a measured width would shrink once shortened
            -- and let the full name flicker back)
            if #name * fs * 0.7 > room and #name > 4 then
                local fit = math.max(4, math.floor(room / (fs * 0.7)))
                if fit < #name then name = name:sub(1, fit - 1) .. '~' end
            end
            if row.name_str ~= name then row.name:text(name); row.name_str = name end
            row.name:pos(x + 4, ry + text_dy)
            local s = strs[i]
            place(row.total, s.total, right.total, ry + text_dy, fs)
            place(row.pct, s.pct, right.pct, ry + text_dy, fs)
            place(row.dps, s.dps, right.dps, ry + text_dy, fs)
            row.name:show(); row.total:show(); row.pct:show(); row.dps:show()
            ry = ry + self.row_h
        else
            row.bg:hide(); row.fg:hide(); row.name:hide(); row.total:hide(); row.pct:hide(); row.dps:hide()
        end
    end

    if footer then
        self.footer:text(footer)
        self.footer:pos(x, ry + 2)
        self.footer:show()
    else
        self.footer:hide()
    end

    -- Footer buttons (Report, Reset): only when there's something to report or clear
    if self.fbtn then
        local edge = right.dps
        for _, def in ipairs(FOOTER_BUTTONS) do
            local b = self.fbtn[def.id]
            local label = def.id == 'mode' and self:modeInfo().short or def.label
            if b.label_str ~= label then b.txt:text(label); b.label_str = label end
            -- Mode: while there's any damage parsed (so a stat mode with no stat data can still switch
            -- back); Report/Reset: while rows are showing. Nothing while idle/waiting.
            local want = #lines > 0
            if def.id == 'mode' then want = want or (self.has_damage and not self.demo) or (self.demo and #lines > 0) end
            if want then
                local bfs = fs * 0.8
                local tw = text_width(b.txt, label, bfs)
                local bw, bh = tw + 10, math.floor(fs * 1.45 + 0.5)
                local bx, by = edge - bw, ry + 2
                local c = b.hover and def.hover or def.bg
                b.bg:color(c[2], c[3], c[4]); b.bg:alpha(c[1])
                b.bg:size(bw, bh); b.bg:pos(bx, by); b.bg:show()
                b.txt:pos(bx + 5, by + math.floor((bh - bfs * 1.5) / 2 + 0.5)); b.txt:show()
                b.rect = {x = bx, y = by, w = bw, h = bh}
                edge = bx - 4
            else
                b.bg:hide(); b.txt:hide(); b.rect = nil
            end
        end
    end

    -- Box: a fixed size (room for every row and the footer) so it doesn't jump around
    local opacity = self:boxOpacity()
    local idle = #lines == 0
    if opacity > 0 and not (cfg.box_autohide and idle) then
        local h = self.head_h + cfg.numplayers * self.row_h + math.floor(fs * 1.9 + 0.5) + 2
        windower.prim.set_position(BOX_NAME, x - BOX_PAD, y - BOX_PAD)
        windower.prim.set_size(BOX_NAME, w + 2 * BOX_PAD, h + 2 * BOX_PAD)
        windower.prim.set_color(BOX_NAME, math.floor(255 * opacity / 100 + 0.5), 10, 10, 20)
        if not self.box_shown then windower.prim.set_visibility(BOX_NAME, true); self.box_shown = true end
    elseif self.box_shown then
        windower.prim.set_visibility(BOX_NAME, false); self.box_shown = false
    end
    self.shown = true
end

-- Report: the damage summary to party chat (at most once every few seconds)
function Scoreboard:reportToParty()
    local t = now()
    if self.last_report and t - self.last_report < REPORT_COOLDOWN then return end
    self.last_report = t
    local mode = self:modeInfo()
    if mode.stat then self:reportStat(mode.stat, nil, 'p') else self:reportSummary('p') end
end

function Scoreboard:footerButtonAt(x, y)
    if not (self.shown and self.fbtn) then return nil end
    for id, b in pairs(self.fbtn) do
        local r = b.rect
        if r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then return id end
    end
    return nil
end

-- Mouse for the footer buttons and the SB button (outside setup mode).
-- Returns true when the event was used.
function Scoreboard:handleClick(type, x, y, delta)
    if self:buttonMouse(type, x, y, delta) then return true end
    local id = self:footerButtonAt(x, y)
    if type == 0 then
        for bid, b in pairs(self.fbtn or {}) do
            local over = (bid == id)
            if over ~= b.hover then b.hover = over; self.last_draw = -1e9 end
        end
        return false
    elseif type == 1 then
        self.fbtn_pressed = id
        return id ~= nil
    elseif type == 2 and self.fbtn_pressed then
        local pressed = self.fbtn_pressed
        self.fbtn_pressed = nil
        if id == pressed then
            if id == 'reset' then self:resetNow()
            elseif id == 'report' then self:reportToParty()
            elseif id == 'mode' then self:cycleMode(1) end
        end
        return true
    elseif type == 4 then          -- right button down: the Mode button goes back one
        self.fbtn_rpressed = id
        return id ~= nil
    elseif type == 5 and self.fbtn_rpressed then
        local pressed = self.fbtn_rpressed
        self.fbtn_rpressed = nil
        if id == pressed and id == 'mode' then self:cycleMode(-1) end
        return true
    end
    return false
end

--------------------------------------------------------------------------------------------------
-- The "SB" button: shown while the meter is hidden (by //eb sb hide or idle auto-hide).
-- Same shape, size, colors and font as the Hub and EB2 buttons. Drag to move; click to show the meter.
--------------------------------------------------------------------------------------------------
local ui = require('linkui')
local UIC = ui.palette()
local SBW, SBH = ui.BUTTON_W, ui.BUTTON_H   -- the size every launcher button shares (LinkUI)
local SB_DOCK = 'SB'

-- Starting spot: right of the EB2 button (bottom-left, above the compass). The row is
-- Hub 110, EB2 160, SB 210, Trust 260, DI 310 (46 wide, 4 apart).
function Scoreboard.defaultButtonPos()
    local ws = windower.get_windower_settings and windower.get_windower_settings() or {}
    return {x = 210, y = math.max(100, (ws.ui_y_res or 1080) - 340)}
end

function Scoreboard:buttonPos()
    local c = self.cfg
    if not c.button or not c.button.x then c.button = Scoreboard.defaultButtonPos() end
    -- the old default (x 198) is where the Trust and DI buttons used to start: move to the new one
    if c.button.x == 198 and c.button.y == Scoreboard.defaultButtonPos().y then c.button = Scoreboard.defaultButtonPos() end
    return c.button
end

function Scoreboard:ensureButton()
    if self.sb_button then return self.sb_button end
    local press
    local win
    win = ui.window{
        pos = function() return self:buttonPos() end,
        width = SBW, height = SBH,
        font = function() return 'Consolas', 10 end,
        title_h = SBH,
        render = function()
            local b = win:get('b')
            if b then win:set_color(b, self.sb_button_hover and UIC.hover or UIC.bar) end
        end,
        on_moved = function()
            local p = self:buttonPos()
            if press and math.abs(p.x - press.x) < 3 and math.abs(p.y - press.y) < 3 then
                p.x, p.y = press.x, press.y   -- a click, not a drag
                win:place()
                self:toggleFromButton()
            else
                -- snap flush to a nearby Hub/EB2/Trust/DI button (LinkUI's button dock)
                p.x, p.y = ui.dock.snap(SB_DOCK, p.x, p.y, SBW, SBH)
                win:place()
                ui.dock.set(SB_DOCK, p.x, p.y, SBW, SBH)
                if settings then settings:save() end
            end
        end,
    }
    self.sb_press = function(v) press = v end
    self.sb_button = win
    return win
end

-- Open or close the SB button. `meter_up` = the meter is on screen (gold "SB"); hidden = dimmed "SB".
function Scoreboard:syncButton(want, meter_up)
    want = want and self.cfg and self.cfg.show_button ~= false
    local win = self.sb_button
    if want then
        win = self:ensureButton()
        local label = (meter_up and ui.GOLD or ui.DIM) .. 'SB'
        if not win:is_open() or self.sb_label ~= label then
            win:clear()
            win:add('b', 0, 0, SBW, SBH, {color = self.sb_button_hover and UIC.hover or UIC.bar, text = label, center = true})
            if not win:is_open() then
                win:open()
                local p = self:buttonPos()
                ui.dock.set(SB_DOCK, p.x, p.y, SBW, SBH)
            end
            win:apply_visibility()   -- LinkUI creates widgets hidden; this draws them
            self.sb_label = label
        end
    elseif win and win:is_open() then
        win:close()
        ui.dock.set(SB_DOCK)
        self.sb_button_hover, self.sb_label = false, nil
    end
end

-- SB button click: hide the meter if it's up, otherwise bring it back (also from idle).
function Scoreboard:toggleFromButton()
    local c = self.cfg
    if self.shown then
        c.hidden = true
    else
        c.hidden = false
        self.last_activity = now()   -- coming back from idle counts as activity
    end
    if settings then settings:save() end
    self.last_draw = -1e9
end
Scoreboard.showFromButton = Scoreboard.toggleFromButton

function Scoreboard:buttonMouse(kind, x, y, delta)
    local win = self.sb_button
    if not (win and win:is_open()) then return false end
    if kind == 1 and self.sb_press then local p = self:buttonPos(); self.sb_press({x = p.x, y = p.y}) end
    if kind == 0 then
        local over = win:inside(x, y) or false
        if over ~= (self.sb_button_hover or false) then
            self.sb_button_hover = over
            local b = win:get('b')
            if b then win:set_color(b, over and UIC.hover or UIC.bar) end
        end
    end
    return win:mouse(kind, x, y, delta) == true
end

function Scoreboard:filterString()
    if #self.filters == 0 then return 'All' end
    return table.concat(self.filters, ', ')
end

function Scoreboard:dpsString(dmg)
    return self.clock.seconds > 0 and ('%.1f'):format(dmg / self.clock.seconds) or '-'
end

function Scoreboard:rowKind(name)
    local me = windower.ffxi.get_player()
    if me and name == me.name then return 'self' end
    if name:match('^Skillchain %(') or name:match('^SC:') then return 'sc' end
    if name == 'Pets' or name:match('%(%a%a%a%)$') then return 'pet' end
    return 'other'
end

function Scoreboard:render(setup_mode)
    local header, lines, footer
    if setup_mode then
        header = 'Scoreboard   DPS: Active (2m14s)   Mobs: All'
        local sample = {{'Yourname', 48211, 'self'}, {'Partymember', 39550, 'other'}, {'Pets', 12804, 'pet'},
                        {'Skillchain (You)', 9120, 'sc'}}
        local total = 109685
        lines = {}
        for i, s in ipairs(sample) do
            if i > self.cfg.numplayers then break end
            lines[i] = {s[1], s[2], total, s[3], ('%.1f'):format(s[2] / 134)}
        end
        footer = self.cfg.alli_dps and ('Alliance DPS  %.1f'):format(total / 134) or nil
    else
        local c = self.clock
        local status = c.active and 'Active' or 'Paused'
        if c.active or c.seconds > 1 then status = status .. ' (' .. clock_string(c.seconds) .. ')' end
        header = 'Scoreboard   DPS: ' .. status .. '   Mobs: ' .. self:filterString()

        local mode = self:modeInfo()
        self.has_damage = next(self.db) ~= nil and select(2, self:damageTable()) > 0
        if mode.stat then
            header = 'Scoreboard   ' .. mode.title .. '   Mobs: ' .. self:filterString()
            lines, footer = self:modeLines(mode)
        else
            local list, total = self:damageTable()
            lines = {}
            for i, v in ipairs(list) do
                if i > self.cfg.numplayers then break end
                lines[i] = {v[1], v[2], total, self:rowKind(v[1]), self:dpsString(v[2])}
            end
            if #lines == 0 then
                footer = 'Waiting for results...'
            elseif self.cfg.alli_dps and c.seconds > 0 then
                footer = ('Alliance DPS  %.1f'):format(total / c.seconds)
            end
        end
    end
    self.demo = setup_mode and true or false
    self:draw(header, lines, footer)
    self.demo = false
end

-- ---------------------------------------------------------------------------
-- Display modes (DPS, Accuracy, Crit, WS, Ranged)
-- ---------------------------------------------------------------------------
function Scoreboard:modeInfo()
    return MODE_BY_ID[self.cfg and self.cfg.mode] or MODES[1]
end

function Scoreboard:setMode(id, quiet)
    local m = MODE_BY_ID[id]
    if not m then return false end
    self.cfg.mode = m.id
    if settings then settings:save() end
    self.last_draw = -1e9
    if not quiet then say('Showing ' .. m.title .. '.') end
    return true
end

function Scoreboard:cycleMode(step)
    local i = self:modeInfo().index + (step or 1)
    if i > #MODES then i = 1 elseif i < 1 then i = #MODES end
    self:setMode(MODES[i].id, true)
end

-- Rows for a stat mode: {name, sort value, 0, kind, cols = {3 strings}, frac = bar fill}
function Scoreboard:modeLines(mode)
    local rows, sum_good, sum_n = {}, 0, 0
    if mode.id == 'ws' then
        local acc = self:queryStat('wsacc')
        for name, v in pairs(self:queryStat('wsavg')) do
            if v[2] > 0 then
                local a = acc[name] or {0, 0}
                rows[#rows + 1] = {name, v[1], 0, self:rowKind(name),
                    cols = {tostring(v[2]), a[2] > 0 and ('%.0f%%'):format(100 * a[1]) or '-', format_int(v[1])}}
                sum_good, sum_n = sum_good + v[1] * v[2], sum_n + v[2]
            end
        end
        table.sort(rows, function(a, b) return a[2] > b[2] end)
        local top = rows[1] and rows[1][2] or 0
        for _, r in ipairs(rows) do r.frac = top > 0 and r[2] / top or 0 end
    else
        for name, v in pairs(self:queryStat(mode.stat)) do
            if v[2] > 0 then
                local good = math.floor(v[1] * v[2] + 0.5)
                rows[#rows + 1] = {name, v[1], 0, self:rowKind(name), frac = v[1],
                    cols = {format_int(good), format_int(v[2]), ('%.1f%%'):format(100 * v[1])}}
                sum_good, sum_n = sum_good + good, sum_n + v[2]
            end
        end
        table.sort(rows, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    end
    local lines = {}
    for i, r in ipairs(rows) do
        if i > self.cfg.numplayers then break end
        lines[i] = r
    end
    local footer
    if #lines == 0 then
        footer = 'No ' .. mode.title:lower() .. ' data yet'
    elseif mode.id == 'ws' then
        footer = ('Alliance WS Avg  %s'):format(format_int(sum_good / sum_n))
    else
        footer = ('Alliance %s  %.1f%%'):format(mode.short, 100 * sum_good / sum_n)
    end
    return lines, footer
end

-- True once nothing has been recorded for idle_minutes (when idle auto-hide is on).
-- The meter comes back on its own as soon as anyone does damage again.
function Scoreboard:isIdle()
    local cfg = self.cfg
    if not cfg or not cfg.idle_hide then return false end
    local minutes = math.max(1, math.min(10, tonumber(cfg.idle_minutes) or 2))
    return now() - self.last_activity > minutes * 60
end

-- Called from EB2's main update loop (every frame)
function Scoreboard:update(setup_mode)
    if not self.header then
        if settings and not settings.scoreboard_bar then settings.scoreboard_bar = DEFAULT_CFG end
        self:initialize(settings and settings.scoreboard_bar or DEFAULT_CFG)
    end
    if not self.header or not self.cfg then return end

    if not self.cfg.show then
        if self.shown then self:hide() end
        self:syncButton(false)
        return
    end

    local t = now()
    if t - self.last_tick >= REDRAW_INTERVAL then
        self.last_tick = t
        if now() - self.allies_at > ALLY_REFRESH then self:refreshAllies() end
        self:tickClock()
    end

    local info = windower.ffxi.get_info()
    local away = not info or not info.logged_in or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs)
    -- The SB button floats on its own whenever you're in game (not in setup mode or cutscenes)
    if not setup_mode and (self.cfg.hidden or away or self:isIdle()) then
        if self.shown then self:hide() end
        self:syncButton(not away, false)
        return
    end
    self:syncButton(not away and not setup_mode, true)

    if setup_mode ~= self.was_setup or not self.shown or t - self.last_draw >= REDRAW_INTERVAL then
        self.was_setup, self.last_draw = setup_mode, t
        self:render(setup_mode)
    end
end

-- ---------------------------------------------------------------------------
-- Dragging (EB2 setup mode)
-- ---------------------------------------------------------------------------
function Scoreboard:hover(x, y)
    if not self.shown or not self.header then return false end
    if self.header:hover(x, y) then return true end
    for _, row in ipairs(self.rows) do
        if row.bg:visible() and row.bg:hover(x, y) then return true end
    end
    return false
end

function Scoreboard:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    self.last_draw = -1e9
end

-- ---------------------------------------------------------------------------
-- Chat reports
-- ---------------------------------------------------------------------------
-- Wraps elements into lines that fit an FFXI chat line.
local function wrap(elements, header, one_per_line)
    if one_per_line then
        local lines = {header}
        for _, e in ipairs(elements) do lines[#lines + 1] = e end
        return lines
    end
    local lines, cur, len = {}, {}, #header
    for _, e in ipairs(elements) do
        if #cur > 0 and len + #e + 2 > 120 then
            lines[#lines + 1] = table.concat(cur, ', ')
            cur, len = {}, 0
        end
        cur[#cur + 1] = e
        len = len + #e + 2
    end
    if #cur > 0 then lines[#lines + 1] = table.concat(cur, ', ') end
    if #lines > 0 then lines[1] = header .. lines[1] end
    return lines
end

local function send_lines(lines, chatmode, tell_target)
    if #lines == 0 then return end
    local prefix = 'input '
    if chatmode then
        prefix = prefix .. '/' .. chatmode .. ' '
        if tell_target then prefix = prefix .. tell_target .. ' ' end
    end
    local cmds = {}
    for _, l in ipairs(lines) do cmds[#cmds + 1] = prefix .. l end
    -- The wait keeps the game from dropping lines sent too quickly
    windower.send_command(table.concat(cmds, '; wait 1.2; '))
end

function Scoreboard:reportSummary(chatmode, tell_target)
    local list, total = self:damageTable()
    if #list == 0 or total <= 0 then say('No damage to report yet.') return end
    local elements = {}
    for _, v in ipairs(list) do
        elements[#elements + 1] = ('%s %d(%.1f%%)'):format(v[1], math.floor(v[2] + 0.5), 100 * v[2] / total)
    end
    send_lines(wrap(elements, 'Damage: ', self.cfg.one_per_line), chatmode, tell_target)
end

-- Sorted stat entries: {sort_key, chat_text, panel_text}, players with no samples skipped.
function Scoreboard:statEntries(stat, player)
    local info = STAT_INFO[stat]
    local entries = {}
    for name, v in pairs(self:queryStat(stat, player)) do
        if v[2] > 0 then
            local chat, panel, key
            if info.kind == 'range' then
                key = v[2]
                chat = ('%s %d~%d'):format(name, v[1], v[2])
                panel = ('%-20s %d min   %d max'):format(name, v[1], v[2])
            elseif info.kind == 'pct' then
                key = v[1]
                chat = ('%s %.2f%% (%ds)'):format(name, v[1] * 100, v[2])
                panel = ('%-20s %.2f%% (%d sample%s)'):format(name, v[1] * 100, v[2], v[2] == 1 and '' or 's')
            else
                key = v[1]
                chat = ('%s %d (%ds)'):format(name, math.floor(v[1] + 0.5), v[2])
                panel = ('%-20s %d (%ds)'):format(name, math.floor(v[1] + 0.5), v[2])
            end
            entries[#entries + 1] = {key, chat, panel}
        end
    end
    table.sort(entries, function(a, b) return a[1] > b[1] end)
    return entries
end

function Scoreboard:showStat(stat, player)
    local entries = self:statEntries(stat, player)
    local title = STAT_INFO[stat].title
    local filters = #self.filters == 0 and 'All mobs' or table.concat(self.filters, ', ')
    if #entries == 0 then say('No ' .. title .. ' data yet (' .. filters .. ').') return end
    say('-= ' .. title .. ' (' .. filters .. ') =-')
    for _, e in ipairs(entries) do windower.add_to_chat(207, '  ' .. e[3]) end
end

function Scoreboard:reportStat(stat, player, chatmode, tell_target)
    local entries = self:statEntries(stat, player)
    if #entries == 0 then say('No ' .. STAT_INFO[stat].title .. ' data to report yet.') return end
    local elements = {}
    for i, e in ipairs(entries) do
        if i > self.cfg.numplayers then break end
        elements[#elements + 1] = e[2]
    end
    send_lines(wrap(elements, STAT_INFO[stat].title .. ': ', self.cfg.one_per_line), chatmode, tell_target)
end

-- //eb sb save: plain-text parse in EB2's data/parses/ (never overwrites)
function Scoreboard:save(filename)
    if self:isEmpty() then say('Nothing to save yet.') return end
    filename = filename or os.date('sb_%Y-%m-%d_%H%M.txt')
    local base, ext = filename:match('^(.*)(%.[^%.]+)$')
    if not base then base, ext = filename, '' end
    local f = files.new('data/parses/' .. filename)
    local n = 1
    while f:exists() do
        f = files.new('data/parses/' .. base .. '.' .. n .. ext)
        n = n + 1
    end

    local out = {}
    out[#out + 1] = 'EnemyBar2 Scoreboard parse - ' .. os.date('%Y-%m-%d %H:%M')
    out[#out + 1] = 'Mobs: ' .. self:filterString()
    out[#out + 1] = 'DPS clock: ' .. clock_string(self.clock.seconds)
    out[#out + 1] = ''
    local list, total = self:damageTable()
    out[#out + 1] = ('%-25s%12s%9s%10s'):format('Damage', 'Total', 'Pct', 'DPS')
    for _, v in ipairs(list) do
        out[#out + 1] = ('%-25s%12s%8.1f%%%10s'):format(v[1], format_int(v[2]),
            total > 0 and 100 * v[2] / total or 0, self:dpsString(v[2]))
    end
    out[#out + 1] = ('%-25s%12s'):format('Total', format_int(total))
    for _, s in ipairs(STATS) do
        local entries = self:statEntries(s[1])
        if #entries > 0 then
            out[#out + 1] = ''
            out[#out + 1] = '-= ' .. s[3] .. ' =-'
            for _, e in ipairs(entries) do out[#out + 1] = e[3] end
        end
    end
    f:write(table.concat(out, '\n') .. '\n')
    say('Parse saved to ' .. f.path)
end

-- ---------------------------------------------------------------------------
-- Commands: //eb sb ...
-- ---------------------------------------------------------------------------
local function is_name(s) return s ~= nil and s:match('^%a+$') ~= nil end

local function on_off(arg, current)
    arg = (arg or ''):lower()
    if arg == 'on' or arg == 'true' then return true end
    if arg == 'off' or arg == 'false' then return false end
    return not current
end

local HELP = {
    'Scoreboard (//eb sb):',
    '  on / off            Turn the damage meter on or off (off = no parsing at all)',
    '  show / hide         Show or hide the display; parsing continues while hidden',
    '  reset               Clear all damage and the DPS clock',
    '  report [mode [name]]          Send damage to chat (s, p, l, l2, t <name>, echo...)',
    '  mode [dps|acc|crit|ws|racc]   What the meter shows (no name = next). Also the Mode button.',
    '  rs <stat> [player] [mode [name]]   Send a stat to chat',
    '  stat <stat> [player]          Show a stat in your chat log',
    '    Stats: mavg mrange critavg critrange ravg rrange rcritavg rcritrange acc racc crit rcrit wsavg wsacc',
    '  filter add <mob...> / clear / show   Only count matching mobs (substrings or Lua patterns)',
    '  box [off|10|25|50|75|100]     Dark box behind the meter (box alone steps through)',
    '  box autohide        Hide the box while there is no data',
    '  autohide [on|off|<1-10>]      Hide the meter after that many minutes with no new damage (default on, 2)',
    '  button [on|off|reset]         The floating SB button: click to show/hide the meter, drag to move it',
    '  players <n> / width <n> / size <n>  Rows shown, bar width, font size',
    '  pets combine|owner|separate   One "Pets" row, credit the owner, or a row per pet',
    '  compactsc / fellow / allidps / resetfilters / oneperline [on|off]',
    '  save [filename]     Save the parse to data/parses/',
    '  Move it with //eb setup like the other bars.',
}

function Scoreboard:handleCommand(args)
    local cmd = (args[1] or 'help'):lower()
    if not self.cfg then say('Not initialized yet.', 123) return end
    local cfg = self.cfg

    local function save_and(msg, rebuild)
        settings:save()
        if rebuild then self:initialize(cfg) end
        self.last_draw = -1e9
        if msg then say(msg) end
    end

    if cmd == 'on' or cmd == 'off' then
        cfg.show = (cmd == 'on')
        if cfg.show then self:refreshAllies(); self.last_activity = now() end
        save_and('Damage meter ' .. (cfg.show and 'on.' or 'off (not parsing).'))
    elseif cmd == 'show' or cmd == 'hide' or cmd == 'visible' then
        if cmd == 'visible' then cfg.hidden = not cfg.hidden else cfg.hidden = (cmd == 'hide') end
        self.last_activity = now()   -- showing it counts as activity, so it doesn't vanish straight away
        save_and(cfg.hidden and 'Display hidden; still parsing.' or 'Display shown.')
    elseif cmd == 'mode' then
        local v = (args[2] or ''):lower()
        local alias = {dps = 'dps', damage = 'dps', acc = 'acc', accuracy = 'acc', crit = 'crit',
                       ws = 'ws', wsavg = 'ws', racc = 'racc', ranged = 'racc'}
        if v == '' then self:cycleMode(1); say('Showing ' .. self:modeInfo().title .. '.')
        elseif not (alias[v] and self:setMode(alias[v])) then say('Modes: dps, acc, crit, ws, racc', 123) end
    elseif cmd == 'button' then
        local v = (args[2] or ''):lower()
        if v == 'reset' then
            cfg.button = Scoreboard.defaultButtonPos()
            if self.sb_button and self.sb_button:is_open() then
                self.sb_button:place()
                ui.dock.set(SB_DOCK, cfg.button.x, cfg.button.y, SBW, SBH)
            end
            save_and('SB button moved back to its starting spot (right of the EB2 button).')
        else
            cfg.show_button = (v == 'on') or (v ~= 'off' and cfg.show_button == false)
            if not cfg.show_button then self:syncButton(false) end
            save_and('SB button ' .. (cfg.show_button and 'on: click it to show or hide the meter, drag it anywhere.'
                or 'off. //eb sb show / hide still work.'))
        end
    elseif cmd == 'autohide' or cmd == 'idle' then
        local v = args[2] and args[2]:lower()
        local n = tonumber(v)
        if n then
            if n < 1 or n > 10 or n ~= math.floor(n) then say('Usage: //eb sb autohide [on|off|<1-10 minutes>]', 123) return end
            cfg.idle_minutes, cfg.idle_hide = n, true
        elseif v == nil or v == 'toggle' or v == 'on' or v == 'off' then
            cfg.idle_hide = on_off(v, cfg.idle_hide)
        else
            say('Usage: //eb sb autohide [on|off|<1-10 minutes>]', 123) return
        end
        self.last_activity = now()
        save_and('Idle auto-hide ' .. (cfg.idle_hide and ('on: hides after ' .. cfg.idle_minutes .. ' minute'
            .. (cfg.idle_minutes == 1 and '' or 's') .. ' with no new damage.') or 'off.'))
    elseif cmd == 'reset' then
        self:resetNow()
    elseif cmd == 'report' then
        local mode, target = args[2] and args[2]:lower(), args[3]
        if mode and not CHATMODES:contains(mode) then say('Unknown chat mode: ' .. mode, 123) return end
        if TELLMODES:contains(mode) and not is_name(target) then say('Usage: //eb sb report t <name>', 123) return end
        self:reportSummary(mode, target)
    elseif cmd == 'rs' or cmd == 'reportstat' or cmd == 'stat' then
        local stat = args[2] and args[2]:lower()
        if not stat or not STAT_INFO[stat] then
            say('Usage: //eb sb ' .. cmd .. ' <stat> ... Stats: mavg mrange critavg critrange ravg rrange rcritavg rcritrange acc racc crit rcrit wsavg wsacc', 123)
            return
        end
        if cmd == 'stat' then
            if args[3] and not is_name(args[3]) then say('Invalid player name: ' .. args[3], 123) return end
            self:showStat(stat, args[3])
            return
        end
        local player, mode, target
        local a3 = args[3] and args[3]:lower()
        if a3 and CHATMODES:contains(a3) then
            mode, target = a3, args[4]
        else
            player = args[3]
            mode, target = args[4] and args[4]:lower(), args[5]
            if player and not is_name(player) then say('Invalid player name: ' .. player, 123) return end
            if mode and not CHATMODES:contains(mode) then say('Unknown chat mode: ' .. mode, 123) return end
        end
        -- The tell target goes into a send_command string: plain names only
        if TELLMODES:contains(mode) and not is_name(target) then say('Tell needs a valid player name.', 123) return end
        self:reportStat(stat, player, mode, target)
    elseif cmd == 'filter' then
        local sub = (args[2] or 'show'):lower()
        if sub == 'add' then
            if not args[3] then say('Usage: //eb sb filter add <mob1> <mob2> ...', 123) return end
            for i = 3, #args do
                local pat = args[i]:lower()
                local ok, err = pcall(string.find, string.rep('a', 32), pat)
                if not ok then
                    say('Invalid filter "' .. args[i] .. '": ' .. tostring(err), 123)
                else
                    local dup = false
                    for _, f in ipairs(self.filters) do dup = dup or f == pat end
                    if not dup then table.insert(self.filters, pat) end
                end
            end
            self.last_draw = -1e9
            say('Filters: ' .. self:filterString())
        elseif sub == 'clear' then
            self.filters = {}
            self.last_draw = -1e9
            say('Filters cleared.')
        else
            say('Filters: ' .. (#self.filters == 0 and 'None (all mobs)' or self:filterString()))
        end
    elseif cmd == 'box' then
        local v = args[2] and args[2]:lower()
        if v == 'autohide' then
            cfg.box_autohide = not cfg.box_autohide
            save_and('Box auto-hide ' .. (cfg.box_autohide and 'on (hidden while there is no data).' or 'off.'))
            return
        end
        local new
        if not v then
            local cur = self:boxOpacity()
            new = BOX_STEPS[1]
            for i, step in ipairs(BOX_STEPS) do
                if step == cur then new = BOX_STEPS[i % #BOX_STEPS + 1] end
            end
        else
            new = (v == 'off') and 0 or tonumber(v)
            local valid = false
            for _, step in ipairs(BOX_STEPS) do valid = valid or step == new end
            if not valid then say('Usage: //eb sb box [off|10|25|50|75|100|autohide]', 123) return end
        end
        cfg.box = new
        save_and('Box: ' .. (new == 0 and 'off' or new .. '% opaque'))
    elseif cmd == 'players' or cmd == 'numplayers' then
        local n = tonumber(args[2])
        if not n or n < 1 or n > 18 or n ~= math.floor(n) then say('Usage: //eb sb players <1-18>', 123) return end
        cfg.numplayers = n
        save_and('Showing up to ' .. n .. ' rows.', true)
    elseif cmd == 'width' then
        local n = tonumber(args[2])
        if not n or n < 150 or n > 1000 then say('Usage: //eb sb width <150-1000>', 123) return end
        cfg.width = math.floor(n)
        save_and('Width: ' .. cfg.width, true)
    elseif cmd == 'size' then
        local n = tonumber(args[2])
        if not n or n < 6 or n > 30 then say('Usage: //eb sb size <6-30>', 123) return end
        cfg.font_size = math.floor(n)
        save_and('Font size: ' .. cfg.font_size, true)
    elseif cmd == 'pets' then
        local v = (args[2] or ''):lower()
        if v ~= 'combine' and v ~= 'owner' and v ~= 'separate' then
            say('Usage: //eb sb pets combine|owner|separate (now: ' .. cfg.pets .. ')', 123) return
        end
        cfg.pets = v
        save_and('Pet damage: ' .. ({combine = 'one "Pets" row', owner = 'credited to the owner',
                                     separate = 'a row per pet'})[v] .. ' (applies to new damage).')
    elseif cmd == 'compactsc' or cmd == 'fellow' or cmd == 'allidps' or cmd == 'resetfilters' or cmd == 'oneperline' then
        local key = ({compactsc = 'compact_sc', fellow = 'fellow', allidps = 'alli_dps',
                      resetfilters = 'reset_filters', oneperline = 'one_per_line'})[cmd]
        cfg[key] = on_off(args[2], cfg[key])
        if key == 'fellow' then self.allies_at = -1 end
        save_and(cmd .. ': ' .. (cfg[key] and 'on' or 'off'))
    elseif cmd == 'save' then
        if args[2] and not args[2]:match('^[%w_%-%.]+$') then
            say("Invalid filename (letters, digits, '_', '-' and '.' only).", 123) return
        end
        self:save(args[2])
    else
        for _, l in ipairs(HELP) do windower.add_to_chat(207, l) end
    end
end

windower.register_event('zone change', function() Scoreboard.mob_names = {}; Scoreboard.allies_at = -1 end)
windower.register_event('unload', function() Scoreboard:destroyDisplay() end)
