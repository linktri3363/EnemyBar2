--[[
    Target extras for EnemyBar2's bars (target, subtarget, focus target, aggro list).

      - SP ability timers: when a monster (or player) uses Mighty Strikes, Hundred Fists, Perfect Dodge
        and the like, a countdown shows after its HP% until the ability wears off. It goes away early
        when the monster dies, the effect wears off, or a THF steals it with Larceny.
        (The action alert still flashes the moment it's used; this is the countdown that follows.)
      - Monster level, read from widescan results (passive: shows for monsters you've widescanned).
      - Monster jobs for Dynamis-Divergence, Orb BCNM, Master Trial and Sinister Reign monsters.
        Shown instead of the level when known.
      - Facing arrows, left of the distance:
          first arrow  = where the monster is from where YOU face   (up = ahead of you; green)
          second arrow = where YOU are from where the MONSTER faces (down = behind it; green)

    Passive only: reads actions and packets the game already sends.

    SP durations, the Divergence job list and the facing math follow Bars by Key (Keylesta@Valefor),
    github.com/iLVL-Key/FFXI, BSD 3-Clause (licenses/Bars-LICENSE.txt).
]]

local packets = require('packets')
local res = require('resources')

TargetExtras = {
    sp = {},          -- actor id -> {name =, ends = os.clock()}
    levels = {},      -- mob index -> level (from widescan)
    jobs = nil,       -- mob name -> job
}

-- Seconds each SP ability lasts (as listed by Bars)
local SP_DURATIONS = {
    ['Mighty Strikes'] = 45, ['Brazen Rush'] = 30,
    ['Hundred Fists'] = 45, ['Inner Strength'] = 30,
    ['Benediction'] = 10, ['Asylum'] = 10,
    ['Manafont'] = 60, ['Subtle Sorcery'] = 60,
    ['Chainspell'] = 60, ['Stymie'] = 10,
    ['Perfect Dodge'] = 30, ['Larceny'] = 10,
    ['Invincible'] = 30, ['Intervene'] = 10,
    ['Blood Weapon'] = 30, ['Soul Enslavement'] = 30,
    ['Unleash'] = 60, ['Familiar'] = 10, ['Charm'] = 10,
    ['Soul Voice'] = 180, ['Clarion Call'] = 180,
    ['Eagle Eye Shot'] = 10, ['Overkill'] = 60,
    ['Meikyo Shisui'] = 30, ['Yaegasumi'] = 45,
    ['Mijin Gakure'] = 10, ['Mikage'] = 45,
    ['Spirit Surge'] = 60, ['Fly High'] = 30,
    ['Astral Flow'] = 180, ['Astral Conduit'] = 30,
    ['Azure Lore'] = 30, ['Unbridled Wisdom'] = 60,
    ['Wild Card'] = 10, ['Cutting Cards'] = 10,
    ['Overdrive'] = 60, ['Heady Artifice'] = 10,
    ['Trance'] = 60, ['Grand Pas'] = 30,
    ['Tabula Rasa'] = 180, ['Caper Emissarius'] = 10,
    ['Bolster'] = 180, ['Widened Compass'] = 60,
    ['Elemental Sforzo'] = 30, ['Odyllic Subterfuge'] = 10,
}
TargetExtras.SP_DURATIONS = SP_DURATIONS

local DEATH_MESSAGES = {[6] = true, [20] = true, [113] = true, [406] = true, [605] = true, [646] = true}
local WEAR_OFF_MESSAGES = {[64] = true, [204] = true, [206] = true, [350] = true, [531] = true}
local MSG_LARCENY = 453     -- "<thief> steals the effect of <buff> from <mob>"

local C_SP   = '\\cs(255,120,120)'
local C_JOB  = '\\cs(255,200,120)'
local C_LVL  = '\\cs(200,210,230)'
local C_END  = '\\cr'
local ARROW = {up = '↑', left = '←', right = '→', down = '↓'}
local C_GOOD, C_SIDE, C_BAD = '\\cs(150,255,150)', '\\cs(140,150,255)', '\\cs(255,150,150)'

-- ---------------------------------------------------------------------------
-- SP timers
-- ---------------------------------------------------------------------------
function TargetExtras.start(actor_id, name, now)
    local secs = SP_DURATIONS[name]
    if not secs or not actor_id then return false end
    TargetExtras.sp[actor_id] = {name = name, ends = (now or os.clock()) + secs}
    return true
end

function TargetExtras.stop(actor_id) TargetExtras.sp[actor_id] = nil end

-- "  Mighty Strikes 27" (m:ss from a minute up), or '' when nothing is running
function TargetExtras.spText(target, now)
    local e = target and TargetExtras.sp[target.id]
    if not e then return '' end
    local left = e.ends - (now or os.clock())
    if left <= 0 then TargetExtras.sp[target.id] = nil return '' end
    left = math.ceil(left)
    local t = left >= 60 and ('%d:%02d'):format(math.floor(left / 60), left % 60) or tostring(left)
    return '  ' .. C_SP .. e.name .. ' ' .. t .. C_END
end

-- ---------------------------------------------------------------------------
-- Level / job
-- ---------------------------------------------------------------------------
local function load_jobs()
    if TargetExtras.jobs then return TargetExtras.jobs end
    local ok, t = pcall(dofile, windower.addon_path .. 'mob_jobs.lua')
    TargetExtras.jobs = (ok and type(t) == 'table') and t or {}
    return TargetExtras.jobs
end

local function is_monster(t) return t and t.id and t.id >= 0x01000000 and t.spawn_type == 16 end

-- " WAR" or " Lv 135" after the name; '' when neither is known (or turned off)
function TargetExtras.tag(target, show_job, show_level)
    if not target or not target.name then return '' end
    if show_job ~= false then
        local job = load_jobs()[target.name]
        if job then return ' ' .. C_JOB .. job .. C_END end
    end
    if show_level ~= false and is_monster(target) and target.index then
        local lv = TargetExtras.levels[target.index]
        if lv and lv > 0 then return ' ' .. C_LVL .. 'Lv ' .. lv .. C_END end
    end
    return ''
end

-- ---------------------------------------------------------------------------
-- Facing
-- ---------------------------------------------------------------------------
local function norm(a) return (a + 180) % 360 - 180 end

-- Where `b` is, seen from `a` facing its way: 0 = straight ahead, +/-180 = behind
function TargetExtras.relative(a, b)
    if not a or not b or not a.x or not b.x or not a.facing then return nil end
    local ang = math.deg(math.atan2(b.y - a.y, b.x - a.x))
    return math.floor(norm(ang - (-math.deg(a.facing))))
end

local function arrow(angle)
    if angle >= -45 and angle <= 45 then return ARROW.up
    elseif angle > 45 and angle < 135 then return ARROW.left
    elseif angle < -45 and angle > -135 then return ARROW.right end
    return ARROW.down
end

-- Two colored arrows and a space, or '' if positions aren't known
function TargetExtras.facing(target, me)
    me = me or windower.ffxi.get_mob_by_target('me')
    if not target or not me or target.id == me.id then return '' end
    local mob_from_me = TargetExtras.relative(me, target)
    local me_from_mob = TargetExtras.relative(target, me)
    if not mob_from_me or not me_from_mob then return '' end
    local a1, a2 = math.abs(mob_from_me), math.abs(me_from_mob)
    -- 1: is the monster in front of you?  green ahead, blue to a side, red behind you
    local c1 = a1 <= 45 and C_GOOD or (a1 >= 135 and C_BAD or C_SIDE)
    -- 2: are you behind the monster?  green behind it, blue at a side, red in front of it
    local c2 = a2 >= 135 and C_GOOD or (a2 <= 45 and C_BAD or C_SIDE)
    return c1 .. arrow(mob_from_me) .. C_END .. c2 .. arrow(me_from_mob) .. C_END .. ' '
end

-- Sample text for setup mode
TargetExtras.SAMPLE = {
    tag = ' ' .. C_JOB .. 'WAR' .. C_END,
    sp = '  ' .. C_SP .. 'Mighty Strikes 27' .. C_END,
    facing = C_GOOD .. ARROW.up .. C_END .. C_GOOD .. ARROW.down .. C_END .. ' ',
}

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local function ability_name(act)
    if act.category == 11 then
        local a = res.monster_abilities[act.param]
        return a and a.en
    elseif act.category == 6 then
        local a = res.job_abilities[act.param]
        return a and a.en
    end
end

function TargetExtras.onAction(act)
    if not act or not act.actor_id then return end
    local name = ability_name(act)
    if name and SP_DURATIONS[name] then TargetExtras.start(act.actor_id, name) end
    -- Larceny: the stolen SP ability is gone from the monster
    if act.category == 6 then
        for _, t in ipairs(act.targets or {}) do
            for _, a in ipairs(t.actions or {}) do
                if a.message == MSG_LARCENY then
                    local b = res.buffs[a.param]
                    local e = TargetExtras.sp[t.id]
                    if e and (not b or b.en == e.name or SP_DURATIONS[b.en]) then TargetExtras.stop(t.id) end
                end
            end
        end
    end
end

function TargetExtras.onMessage(target_id, param, message)
    if not target_id then return end
    if DEATH_MESSAGES[message] then
        TargetExtras.stop(target_id)
        local m = windower.ffxi.get_mob_by_id(target_id)
        if m and m.index then TargetExtras.levels[m.index] = nil end
    elseif WEAR_OFF_MESSAGES[message] then
        local e = TargetExtras.sp[target_id]
        local b = res.buffs[param or 0]
        if e and b and b.en == e.name then TargetExtras.stop(target_id) end
    end
end

function TargetExtras.clear()
    TargetExtras.sp, TargetExtras.levels = {}, {}
end

windower.register_event('action', function(act) pcall(TargetExtras.onAction, act) end)

windower.register_event('incoming chunk', function(id, data, modified, injected, blocked)
    if id == 0x029 then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p then TargetExtras.onMessage(p['Target'], p['Param 1'], (p['Message'] or 0) % 32768) end
    elseif id == 0x0F4 then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p and p['Index'] and p['Level'] then TargetExtras.levels[p['Index']] = p['Level'] end
    elseif id == 0x00B then
        TargetExtras.clear()
    end
end)

windower.register_event('zone change', function() TargetExtras.clear() end)
