--[[
    pDIF module for EnemyBar2.

    Estimates whether your melee damage on the current target is hitting the pDIF cap, from your own
    hits. Shows it as a movable text line (drag it in //eb setup like the other bars).

      Fully capped    more Attack adds nothing; PDL (Physical Damage Limit) adds damage
      Partly capped   both Attack and PDL help
      At the cap edge your top hits are right at the cap
      Not capped      more Attack adds damage; shows the attack/defense ratio, effective Defense and
                      roughly how much more Attack reaches the cap

    How: every attack round, the FIRST swing (always the main hand) is recorded if it's a normal,
    non-crit hit. Your Attack comes from the game itself (packet 0x061). Hits are grouped by target,
    by the Defense-lowering debuffs on it (Dia, Defense Down, Box Step), by weapon type, and by Attack:
    a hit joins the group whose Attack is within 2% of yours, so small buff changes keep adding up
    while a roll or a big buff gets its own group (and goes back to the old one when it wears off).
    Defense changes EB2 can't see (a GEO bubble, a mob buff) are caught by checking whether the latest
    15 hits have shifted from the older ones; if so the older hits are dropped.
    The math (pdif_math.lua) fits BG-Wiki's melee pDIF model to the hits.

    Commands: //eb pdif [on|off|reset|samples <n>|status|debug]
]]

local texts = require('texts')
local res = require('resources')
local PM = require('pdif_math')

local DEFAULT_CFG = {pos = {x = 1500, y = 135}, font = 'Grammara', font_size = 0, show = true, min_samples = 30,
                     gs_autoswap = false, memory = true}

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local C_LABEL = '\\cs(200,220,255)'
local C_VALUE = '\\cs(255,255,255)'
local C_DIM   = '\\cs(150,150,150)'
local C_CAP   = '\\cs(255,200,90)'
local C_OK    = '\\cs(80,255,128)'
local C_END   = '\\cr'

local MAX_SAMPLES = 80     -- rolling window per group
local MAX_POOLS = 40       -- groups kept (oldest dropped)
local REESTIMATE_EVERY = 3 -- new hits between re-estimates
local ATTACK_BAND = 0.02   -- hits within 2% of a group's Attack join that group
local SHIFT_RECENT = 15    -- hits compared against the older ones for an unseen Defense change
local SHIFT_LIMIT = 3.8    -- how far beyond chance (z) counts as a change: ~1 false alarm per 200 long fights
local FULL_ON, FULL_OFF = 0.90, 0.80   -- "fully capped" turns on at 90% capped, off below 80%

Pdif = {
    text = nil, cfg = nil, x = 0, y = 0,
    attack = 0,            -- your Attack, from packet 0x061
    pools = {},            -- key -> {d = {...}, crits = 0, misses = 0, since = 0, est = nil, cap0 = 3.25, attack = n}
    pool_order = {},
    debug = false,
    last = nil,            -- latest result for the current target
    sent = nil,            -- last message sent to GearSwap (only resent when it changes)
}

-- ---------------------------------------------------------------------------
-- GearSwap link (EB2-GearSwap.lua). EB2 decides; GearSwap only obeys "yes"/"no".
-- Message (version 1):  gs c eb2 pdif 1 <yes|no|unknown> <target id> <verdict>
-- Decision rule lives HERE so it can change without touching anyone's GearSwap files:
--   PDL only when hits are FULLY capped (90%+). When only partly capped, the extra PDL lifts just the
--   capped share of hits while the WSD/Attack pieces it replaces cost every hit, so it's usually a loss.
--   Fully capped usually means comfortably past the cap, where PDL turns straight into damage.
-- ---------------------------------------------------------------------------
local PDL_VERDICTS = {full = true}

function Pdif:sendToGearSwap(verdict, target_id)
    -- Auto-swap off: say nothing to GearSwap (one final "off" if we had been talking to it).
    if not (self.cfg and self.cfg.gs_autoswap) then
        local off = 'gs c eb2 pdif 1 no 0 off'
        if self.sent and self.sent ~= off then self.sent = off; windower.send_command(off) end
        return
    end
    local use = not verdict and 'unknown' or (PDL_VERDICTS[verdict] and 'yes' or 'no')
    local msg = ('gs c eb2 pdif 1 %s %d %s'):format(use, target_id or 0, verdict or 'unknown')
    if msg ~= self.sent then
        self.sent = msg
        windower.send_command(msg)
    end
end

-- ---------------------------------------------------------------------------
-- Memory: remembered thresholds per enemy, so a known setup gets an answer without waiting for hits.
--   Key: zone | enemy name | weapon type | Defense-lowering debuffs on it
--   cap   = lowest Attack at which you were FULLY capped   (at or above it: fully capped)
--   nocap = highest Attack at which you were NOT fully capped (at or below it: not)
--   A 3% margin keeps borderline Attack values waiting for real hits, and live hits always win:
--   a result that contradicts a threshold removes it. Saved per character in data/.
-- ---------------------------------------------------------------------------
local MARGIN = 0.03
Pdif.mem = nil
Pdif.mem_owner = nil

local function mem_path(name) return windower.addon_path .. 'data/pdif_memory_' .. name .. '.txt' end

local function sig_of(target_id) return (Debuffs and Debuffs.defenseSignature) and Debuffs:defenseSignature(target_id) or '' end

function Pdif:memLoad()
    local me = windower.ffxi.get_player()
    if not me or not me.name then return end
    if self.mem_owner == me.name and self.mem then return end
    self.mem, self.mem_owner = {}, me.name
    local f = io.open(mem_path(me.name), 'r')
    if not f then return end
    for line in f:lines() do
        -- zone<TAB>name<TAB>weapon<TAB>sig<TAB>cap<TAB>nocap
        local z, n, w, g, c, nc = line:match('^(%d+)\t([^\t]+)\t(%d+)\t([^\t]*)\t(%-?%d*)\t(%-?%d*)$')
        if z then
            self.mem[z..'|'..n..'|'..w..'|'..g] = {zone = tonumber(z), name = n, weapon = tonumber(w), sig = g,
                cap = tonumber(c), nocap = tonumber(nc)}
        end
    end
    f:close()
end

function Pdif:memSave()
    if not self.mem or not self.mem_owner then return end
    local f = io.open(mem_path(self.mem_owner), 'w')
    if not f then return end
    local keys = {}
    for k in pairs(self.mem) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local e = self.mem[k]
        if e.cap or e.nocap then
            f:write(('%d\t%s\t%d\t%s\t%s\t%s\n'):format(e.zone, e.name, e.weapon, e.sig, e.cap or '', e.nocap or ''))
        end
    end
    f:close()
end

local function mem_key(zone, name, weapon, sig) return zone..'|'..name..'|'..weapon..'|'..sig end

-- Learn from a finished live estimate.
function Pdif:memLearn(target_id, weapon, attack, verdict)
    if not (self.cfg and self.cfg.memory) or not attack or attack <= 0 then return end
    self:memLoad()
    if not self.mem then return end
    local mob = windower.ffxi.get_mob_by_id(target_id)
    local info = windower.ffxi.get_info()
    if not mob or not mob.name or not info then return end
    local sig = sig_of(target_id)
    local k = mem_key(info.zone, mob.name, weapon, sig)
    local e = self.mem[k] or {zone = info.zone, name = mob.name, weapon = weapon, sig = sig}
    local before = (e.cap or '')..'/'..(e.nocap or '')
    if verdict == 'full' then
        if not e.cap or attack < e.cap then e.cap = attack end
        if e.nocap and e.nocap >= attack then e.nocap = nil end      -- contradiction: drop the old threshold
    else
        if not e.nocap or attack > e.nocap then e.nocap = attack end
        if e.cap and e.cap <= attack then e.cap = nil end
    end
    self.mem[k] = e
    if (e.cap or '')..'/'..(e.nocap or '') ~= before then self:memSave() end
end

-- Remembered verdict for the current target and Attack, or nil.
function Pdif:memLookup(target_id, mob_name, weapon, attack)
    if not (self.cfg and self.cfg.memory) or not attack or attack <= 0 then return nil end
    self:memLoad()
    local info = windower.ffxi.get_info()
    if not self.mem or not info then return nil end
    local e = self.mem[mem_key(info.zone, mob_name, weapon, sig_of(target_id))]
    if not e then return nil end
    if e.cap and attack >= e.cap * (1 + MARGIN) then return 'full', e end
    if e.nocap and attack <= e.nocap * (1 - MARGIN) then return 'none', e end
    return nil, e
end

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
local function say(msg, col) windower.add_to_chat(col or 207, 'EnemyBar pDIF: '..msg) end

local function main_weapon_skill()
    local items = windower.ffxi.get_items()
    local eq = items and items.equipment
    if not eq or not eq.main or eq.main == 0 then return 1 end   -- empty hand = Hand-to-Hand
    local it = windower.ffxi.get_items(eq.main_bag, eq.main)
    local r = it and it.id and res.items[it.id]
    return r and r.skill or 0
end

-- Group for this target/debuffs/weapon whose Attack is within 2% of `attack` (the nearest one),
-- or the key a new group would get.
local function pool_key(target_id, weapon, attack)
    attack = attack or Pdif.attack
    local sig = (Debuffs and Debuffs.defenseSignature) and Debuffs:defenseSignature(target_id) or ''
    local base = target_id..'|'..sig..'|'..weapon..'|'
    local best, bestd
    for key, p in pairs(Pdif.pools) do
        if key:sub(1, #base) == base and p.attack > 0 then
            local d = math.abs(attack - p.attack) / p.attack
            if d <= ATTACK_BAND and (not bestd or d < bestd) then best, bestd = key, d end
        end
    end
    return best or (base..attack)
end
Pdif.pool_key = pool_key

-- Verdict with hysteresis: once a group is fully capped it stays so until fewer than 80% of hits
-- are capped, so GearSwap isn't flipped between sets by a hit or two.
local function pool_verdict(pool)
    local est = pool and pool.est
    if not est or est.failed then return nil end
    local v = PM.verdict(est)
    if pool.full and v ~= 'full' and est.capped_fraction >= FULL_OFF then v = 'full' end
    pool.full = (v == 'full')
    return v
end
Pdif.pool_verdict = pool_verdict

local function get_pool(key, weapon)
    local p = Pdif.pools[key]
    if not p then
        p = {d = {}, crits = 0, misses = 0, since = 0, est = nil, attack = Pdif.attack,
             cap0 = PM.BASE_CAP[weapon] or PM.DEFAULT_CAP}
        Pdif.pools[key] = p
        table.insert(Pdif.pool_order, key)
        if #Pdif.pool_order > MAX_POOLS then
            Pdif.pools[table.remove(Pdif.pool_order, 1)] = nil
        end
    end
    return p
end

function Pdif:reset()
    self.pools, self.pool_order, self.last = {}, {}, nil
end

-- ---------------------------------------------------------------------------
-- Packets (called from EB2's incoming chunk handler)
-- ---------------------------------------------------------------------------
function Pdif:handlePacket(id, data)
    if id == 0x061 then
        -- Attack is the unsigned short at offset 0x30 (unpack positions are 1-based)
        local atk = data:unpack('H', 0x31)
        if atk and atk > 0 then self.attack = atk end
    end
end

-- After a reload mid-fight no 0x061 has arrived yet: read the last one the game already got.
function Pdif:readLastAttack()
    if self.attack > 0 then return end
    local ok, last = pcall(function() return windower.packets and windower.packets.last_incoming(0x061) end)
    if ok and last then self:handlePacket(0x061, last) end
end

-- ai = windower.packets.parse_action(data) for 0x028
function Pdif:handleAction(ai)
    if not ai or ai.category ~= 1 then return end
    if self.attack <= 0 then self:readLastAttack() end
    if self.attack <= 0 then self.waiting_attack = true; return end
    self.waiting_attack = false
    local me = windower.ffxi.get_player()
    if not me or ai.actor_id ~= me.id then return end
    local t = ai.targets and ai.targets[1]
    local a = t and t.actions and t.actions[1]   -- first swing of the round = main hand
    if not a then return end
    local weapon = main_weapon_skill()
    local pool = get_pool(pool_key(t.id, weapon), weapon)
    if a.message == 1 then
        local d = a.param
        if d and d > 0 then
            table.insert(pool.d, d)
            if #pool.d > MAX_SAMPLES then table.remove(pool.d, 1) end
            pool.since = pool.since + 1
            if self.debug then say(('hit %d (n=%d, atk %d)'):format(d, #pool.d, self.attack), 8) end
        end
    elseif a.message == 67 then
        pool.crits = pool.crits + 1
    elseif a.message == 15 then
        pool.misses = pool.misses + 1
    end
    local need = self.cfg and self.cfg.min_samples or DEFAULT_CFG.min_samples
    -- Unseen Defense change: the latest hits moved away from the older ones. Keep only the latest.
    if pool.since >= REESTIMATE_EVERY and #pool.d >= 2 * SHIFT_RECENT then
        local moved, z = PM.shifted(pool.d, SHIFT_RECENT, SHIFT_LIMIT)
        if moved then
            local keep = {}
            for i = #pool.d - SHIFT_RECENT + 1, #pool.d do keep[#keep + 1] = pool.d[i] end
            pool.dropped = (pool.dropped or 0) + (#pool.d - #keep)
            pool.d, pool.est, pool.full, pool.shift_at = keep, nil, false, os.clock()
            if self.debug then say(('Defense changed (z %.1f): kept the last %d hits'):format(z, #keep), 8) end
        end
    end
    if #pool.d >= need and (pool.since >= REESTIMATE_EVERY or not pool.est) then
        local ok, est = pcall(PM.estimate, pool.d, pool.cap0)
        if ok and est then
            pool.est = est
            local v = pool_verdict(pool)
            if v then self:memLearn(t.id, weapon, pool.attack, v) end
        elseif not ok and self.debug then
            say('estimate error: '..tostring(est), 123)
        end
        pool.since = 0
    end
end

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------
function Pdif:destroyDisplay()
    if self.text then self.text:destroy() end
    self.text = nil
end

function Pdif:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.cfg = cfg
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
end

local function pct(f) return math.floor(f * 100 + 0.5)..'%' end

-- Lines for a pool (or nil to hide)
function Pdif:buildLines(pool, remembered)
    local need = self.cfg.min_samples or DEFAULT_CFG.min_samples
    local head = C_LABEL..'pDIF'..C_END..' '
    if (not pool or #pool.d == 0) and self.attack <= 0 and not remembered then
        return {head..C_DIM..'waiting for your Attack (swap gear or use a WS)'..C_END}
    end
    if not pool or #pool.d < need then
        local n = pool and #pool.d or 0
        local count = C_DIM..('hits %d/%d'):format(n, need)..C_END
        if pool and pool.shift_at and os.clock() - pool.shift_at < 60 then
            return {head..C_CAP..'Defense changed'..C_END..' '..C_DIM..('- recounting %d/%d'):format(n, need)..C_END}
        end
        if remembered == 'full' then
            return {head..C_CAP..'FULLY CAPPED'..C_END..' '..C_DIM..'(remembered)'..C_END..'  '..count,
                    C_DIM..'More Attack: no gain · PDL: adds damage'..C_END}
        elseif remembered == 'none' then
            return {head..C_OK..'Not fully capped'..C_END..' '..C_DIM..'(remembered)'..C_END..'  '..count}
        end
        return {head..C_DIM..('collecting hits %d/%d'):format(n, need)..C_END}
    end
    local est = pool.est
    if not est then return {head..C_DIM..'working...'..C_END} end
    if est.failed then
        -- More than 1 in 5 hits fit no single answer (or only an implausibly low ratio fits):
        -- Defense or Attack changed partway through.
        local why = est.low and '(no believable fit)' or ('(%d of %d stray)'):format(est.outliers, est.n)
        return {head..C_CAP..'hits don\'t agree'..C_END..' '..C_DIM..why..C_END,
                C_DIM..'Defense likely changed mid-fight · //eb pdif reset'..C_END}
    end
    -- pool.full carries the hysteresis (set by pool_verdict); the demo pool has none
    local v = pool.full and 'full' or PM.verdict(est)
    local n = C_DIM..' (n='..est.n..')'..C_END
    if v == 'full' then
        return {head..C_CAP..'FULLY CAPPED'..C_END..' '..C_DIM..pct(est.capped_fraction)..' of hits at cap'..C_END..n,
                C_DIM..'More Attack: no gain · PDL: adds damage'..C_END}
    elseif v == 'partial' then
        return {head..C_CAP..'Partly capped'..C_END..' '..C_VALUE..pct(est.capped_fraction)..C_END..C_DIM..' of hits at cap'..C_END..n,
                C_DIM..'Attack and PDL both help'..C_END}
    end
    local def = math.floor(pool.attack / est.cratio + 0.5)
    local need_atk = PM.attack_to_cap(pool.attack, est, pool.cap0)
    local l1 = head..(v == 'near' and (C_CAP..'At the cap edge'..C_END..' '..C_DIM..pct(est.capped_fraction)..' capped'..C_END)
                                   or (C_OK..'Not capped'..C_END))..n
    local l2 = C_LABEL..'ratio'..C_END..' '..C_VALUE..('~%.2f'):format(est.cratio)..C_END..
               '  '..C_LABEL..'eff. DEF'..C_END..' '..C_VALUE..'~'..def..C_END
    if need_atk and need_atk > 0 then
        l2 = l2..'  '..C_VALUE..'~+'..need_atk..' Atk'..C_END..' '..C_LABEL..'to reach cap'..C_END
    end
    return {l1, l2}
end

local DEMO_POOL = {d = {}, attack = 2129, cap0 = 3.25,
                   est = {n = 42, cratio = 2.71, capped_fraction = 0.02, cap = nil}}
for i = 1, 42 do DEMO_POOL.d[i] = 1000 end

-- Called from EB2's main update loop (~10/s)
function Pdif:update(setup_mode)
    if not self.text then
        if settings and not settings.pdif_bar then settings.pdif_bar = DEFAULT_CFG end
        self:initialize(settings and settings.pdif_bar or DEFAULT_CFG)
    end
    if not self.text or not self.cfg then return end
    if not self.cfg.show then self.text:hide(); self:sendToGearSwap(nil, 0); return end

    local pool
    if setup_mode then
        pool = DEMO_POOL
    else
        local me = windower.ffxi.get_player()
        local mob = windower.ffxi.get_mob_by_target('t')
        -- Only while you're engaged on a monster
        if not me or me.status ~= 1 or not mob or not mob.id or mob.id <= 0 or not mob.is_npc or mob.spawn_type ~= 16 then
            self.text:hide(); self.last = nil
            self:sendToGearSwap(nil, 0)
            return
        end
        local weapon = main_weapon_skill()
        if self.attack <= 0 then self:readLastAttack() end
        pool = self.pools[pool_key(mob.id, weapon)]
        if pool and pool.est and not pool.est.failed then
            self.last = {verdict = pool_verdict(pool), est = pool.est, attack = pool.attack, target = mob.id}
        else
            -- No live answer yet: use what we remember about this enemy, if anything.
            local v = self:memLookup(mob.id, mob.name, weapon, self.attack)
            self.last = v and {verdict = v, remembered = true, attack = self.attack, target = mob.id} or nil
        end
        self:sendToGearSwap(self.last and self.last.verdict or nil, mob.id)
    end

    local lines = self:buildLines(pool, not setup_mode and self.last and self.last.remembered and self.last.verdict)
    if not lines then self.text:hide(); return end
    self.text:text(table.concat(lines, '\n'))
    self.text:pos(self.x, self.y)
    self.text:show()
end

-- ---------------------------------------------------------------------------
-- Dragging (EB2 setup mode)
-- ---------------------------------------------------------------------------
function Pdif:hover(x, y)
    return self.text ~= nil and self.text:visible() and self.text:hover(x, y) or false
end

function Pdif:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    if self.text then self.text:pos(x, y) end
end

-- ---------------------------------------------------------------------------
-- Commands: //eb pdif ...
-- ---------------------------------------------------------------------------
function Pdif:handleCommand(args)
    local cmd = (args[1] or 'help'):lower()
    if not self.cfg then say('Not initialized yet.', 123) return end
    if cmd == 'on' or cmd == 'off' then
        self.cfg.show = (cmd == 'on'); settings:save()
        say('Module '..(self.cfg.show and 'enabled' or 'disabled')..'.')
    elseif cmd == 'reset' then
        self:reset(); say('Cleared all recorded hits.')
    elseif cmd == 'samples' and tonumber(args[2]) then
        self.cfg.min_samples = math.max(10, math.floor(tonumber(args[2]))); settings:save()
        say('Hits needed before an estimate: '..self.cfg.min_samples)
    elseif cmd == 'debug' then
        self.debug = not self.debug; say('Debug '..(self.debug and 'on' or 'off'))
    elseif cmd == 'autoswap' then
        local a = (args[2] or ''):lower()
        if a == 'on' then self.cfg.gs_autoswap = true elseif a == 'off' then self.cfg.gs_autoswap = false
        else self.cfg.gs_autoswap = not self.cfg.gs_autoswap end
        settings:save()
        if self.cfg.gs_autoswap then self.sent = nil end   -- resend with the new setting
        say('GearSwap auto-swap '..(self.cfg.gs_autoswap and 'ON: when fully capped, weapon skills get your sets.PDL pieces.' or 'OFF.'))
        if self.cfg.gs_autoswap then say('Needs EB2-GearSwap.lua in your GearSwap lua. See //eb gs install') end
    elseif cmd == 'memory' or cmd == 'mem' then
        local a = (args[2] or ''):lower()
        if a == 'on' or a == 'off' then
            self.cfg.memory = (a == 'on'); settings:save()
            say('Memory '..(self.cfg.memory and 'on' or 'off')..'.')
            return
        end
        self:memLoad()
        local list = {}
        for _, e in pairs(self.mem or {}) do list[#list + 1] = e end
        if #list == 0 then say('Nothing remembered yet. Fight something until the pDIF line gives a verdict.') return end
        table.sort(list, function(x, y) return x.name < y.name end)
        say(#list..' remembered (enemy · weapon type · debuffs: fully capped at / not capped at):')
        for _, e in ipairs(list) do
            local zone = res.zones[e.zone] and res.zones[e.zone].en or ('zone '..e.zone)
            local wt = res.skills[e.weapon] and res.skills[e.weapon].en or ('skill '..e.weapon)
            windower.add_to_chat(207, ('  %s (%s) · %s · %s: %s / %s'):format(e.name, zone, wt,
                e.sig ~= '' and e.sig or 'no def-down', e.cap and ('>= '..e.cap..' Atk') or '-', e.nocap and ('<= '..e.nocap..' Atk') or '-'))
        end
    elseif cmd == 'forget' then
        self:memLoad()
        local who = table.concat(args, ' ', 2)
        if who == '' then say('Usage: //eb pdif forget <enemy name>  or  //eb pdif forget all') return end
        local n = 0
        for k, e in pairs(self.mem or {}) do
            if who:lower() == 'all' or e.name:lower() == who:lower() then self.mem[k] = nil; n = n + 1 end
        end
        self:memSave()
        say(('Forgot %d entr%s.'):format(n, n == 1 and 'y' or 'ies'))
    elseif cmd == 'resend' then
        self.sent = nil   -- GearSwap reloaded; send the current state again on the next update
    elseif cmd == 'status' then
        say(('Attack (from the game): %d · GearSwap auto-swap: %s'):format(self.attack, self.cfg.gs_autoswap and 'on' or 'off'))
        local mob = windower.ffxi.get_mob_by_target('t')
        local pool = mob and self.pools[pool_key(mob.id, main_weapon_skill())]
        if not pool then say('No hits recorded on your current target with this Attack/weapon/debuffs yet.') return end
        say(('Hits %d · crits %d · misses %d · base cap %.2f · group Attack %d'):format(#pool.d, pool.crits, pool.misses, pool.cap0, pool.attack))
        if pool.dropped then say(('Defense changed mid-fight: %d older hits dropped.'):format(pool.dropped)) end
        if pool.est and pool.est.failed then
            say(pool.est.low and 'No believable fit: only an attack/defense ratio below 0.6 matches these hits.'
                or ('No consistent fit: %d of %d hits stray (more than 1 in 5).'):format(pool.est.outliers, pool.est.n))
        elseif pool.est then
            local e = pool.est
            say(('Capped share %s · ratio %.2f · fitted cap %s · stray hits ignored %d'):format(pct(e.capped_fraction), e.cratio,
                e.cap and ('%.2f'):format(e.cap) or 'not reached', e.outliers or 0))
        end
    else
        for _, l in ipairs({
            'pDIF (//eb pdif):',
            '  on / off      Show or hide the pDIF line',
            '  reset         Clear recorded hits',
            '  samples <n>   Hits needed before an estimate (default 30)',
            '  status        Print the numbers behind the current estimate',
            '  debug         Log each recorded hit',
            '  autoswap [on/off]  Let GearSwap put on your PDL set when you\'re capped (off by default)',
            '  memory [on/off]    List what\'s remembered per enemy, or turn memory on/off',
            '  forget <name|all>  Forget an enemy (or everything)',
            '  Move it with //eb setup like the other bars.',
        }) do windower.add_to_chat(207, l) end
    end
end
