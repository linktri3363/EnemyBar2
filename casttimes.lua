--[[
    Learned casting times for EnemyBar2's final alert.

    Times every enemy spell from "starts casting" to "casts", and every TP move from "readies" to
    "uses", and remembers the result per enemy (zone + name). That drives the countdown bar:

        learned     this enemy has finished this move before: the middle of its last 5 times
        estimated   a spell it hasn't finished yet: the spell's listed cast time, scaled by how fast
                    this enemy has cast its other spells (its Fast Cast)
        nothing     a TP move never seen before (the game data lists no ready times)

    The middle value (not the average) is used so one odd cast, like a Quick Magic proc, changes nothing.
    Interrupted casts and casts under Chainspell are never counted.

    Passive: only reads actions the game already sends. Saved per character in data/cast_times_<Name>.txt.
    Commands: //eb cast
]]

local res = require('resources')

CastTimes = {
    active = {},        -- actor id -> {kind=, id=, key=, start=, secs=, known=}
    learned = {},       -- enemy key -> {['m144'] = {newest, ..., oldest}, ['t500'] = {...}}
    owner = nil,        -- whose file is loaded
    dirty = false, last_save = 0,
}

local KEEP = 5              -- samples kept per move
local MAX_SECONDS = 30      -- longer than this means the ending was missed
local INTERRUPTED = 28787
local SAVE_EVERY = 60

-- Wall clock with fractions of a second
local ok_socket, socket = pcall(require, 'socket')
local gettime = ok_socket and type(socket) == 'table' and type(socket.gettime) == 'function' and socket.gettime or os.clock
function CastTimes.now() return gettime() end

local function cfg() return settings and settings.general or {} end

-- ---------------------------------------------------------------------------
-- Saving
-- ---------------------------------------------------------------------------
local function path(name) return windower.addon_path .. 'data/cast_times_' .. name .. '.txt' end

function CastTimes:load()
    local me = windower.ffxi.get_player()
    if not me or not me.name or self.owner == me.name then return end
    self:save()
    self.owner, self.learned, self.active, self.dirty = me.name, {}, {}, false
    local f = io.open(path(me.name), 'r')
    if not f then return end
    for line in f:lines() do
        local key, move, list = line:match('^(%d+|[^|]+)|([mt]%d+)|([%d%.,]+)')
        if key then
            local t = {}
            for n in list:gmatch('[%d%.]+') do
                n = tonumber(n)
                if n and n > 0 and n <= MAX_SECONDS and #t < KEEP then t[#t + 1] = n end
            end
            if #t > 0 then
                self.learned[key] = self.learned[key] or {}
                self.learned[key][move] = t
            end
        end
    end
    f:close()
end

function CastTimes:save()
    if not self.dirty or not self.owner then return end
    local f = io.open(path(self.owner), 'w')
    if not f then return end
    f:write('# EnemyBar2 learned cast times: zone|enemy|move|seconds, newest first (m = spell id, t = TP move id)\n')
    for key, moves in pairs(self.learned) do
        for move, t in pairs(moves) do
            local s = {}
            for i, v in ipairs(t) do s[i] = ('%.2f'):format(v) end
            f:write(key, '|', move, '|', table.concat(s, ','), '\n')
        end
    end
    f:close()
    self.dirty, self.last_save = false, self.now()
end

-- ---------------------------------------------------------------------------
-- Learning
-- ---------------------------------------------------------------------------
local function median(t)
    if not t or #t == 0 then return nil end
    local s = {}
    for i, v in ipairs(t) do s[i] = v end
    table.sort(s)
    local n = #s
    return n % 2 == 1 and s[(n + 1) / 2] or (s[n / 2] + s[n / 2 + 1]) / 2
end

local function listed(id)
    local sp = res.spells[id]
    return sp and tonumber(sp.cast_time) or nil
end

-- How fast this enemy casts compared to the listed times (1 = normal), or nil if unknown
function CastTimes:speed(key)
    local r = {}
    for move, t in pairs(self.learned[key] or {}) do
        local id = tonumber(move:match('^m(%d+)$'))
        local base = id and listed(id)
        if base and base >= 1 then r[#r + 1] = median(t) / base end
    end
    return median(r)
end

-- seconds, known. nil when there's nothing to go on.
function CastTimes:estimate(key, kind, id)
    local own = self.learned[key] and self.learned[key][kind .. id]
    if own then return median(own), true end
    if kind ~= 'm' then return nil end
    local base = listed(id)
    if not base or base <= 0 then return nil end
    return base * (self:speed(key) or 1), false
end

function CastTimes:learn(key, kind, id, secs)
    if secs <= 0.05 or secs > MAX_SECONDS then return false end
    local base = kind == 'm' and listed(id)
    if base and base > 0 and secs > base * 2 + 1 then return false end   -- far too slow: an ending was missed
    local m = self.learned[key] or {}
    self.learned[key] = m
    local t = m[kind .. id] or {}
    m[kind .. id] = t
    table.insert(t, 1, secs)
    t[KEEP + 1] = nil
    self.dirty = true
    return true
end

local function chainspell(actor_id)
    local e = TargetExtras and TargetExtras.sp[actor_id]
    return e and e.name == 'Chainspell' and e.ends > os.clock()
end

function CastTimes:handleAction(ai)
    local cat = ai and ai.category
    if cat ~= 8 and cat ~= 7 and cat ~= 4 and cat ~= 11 and cat ~= 3 then return end
    local id = ai.actor_id
    if not id then return end

    if cat == 7 or cat == 8 then
        self.active[id] = nil
        if ai.param == INTERRUPTED then return end
        local mob = windower.ffxi.get_mob_by_id(id)
        if not mob or mob.spawn_type ~= 16 or not mob.name then return end
        local a = ai.targets and ai.targets[1] and ai.targets[1].actions and ai.targets[1].actions[1]
        if not a or not a.param or a.param == 0 then return end
        self:load()
        local kind = cat == 8 and 'm' or 't'
        if kind == 'm' and chainspell(id) then return end
        local info = windower.ffxi.get_info()
        local key = (info and info.zone or 0) .. '|' .. mob.name:gsub('|', '')
        local secs, known = self:estimate(key, kind, a.param)
        self.active[id] = {kind = kind, id = a.param, key = key, start = self.now(), secs = secs, known = known}
        return
    end

    -- Finished: 4 = spell, 11 = monster TP move, 3 = weapon skill
    local c = self.active[id]
    if not c then return end
    self.active[id] = nil
    if (cat == 4) == (c.kind == 'm') and ai.param == c.id and cfg().cast_learn ~= false then
        self:learn(c.key, c.kind, c.id, self.now() - c.start)
    end
end

-- A sample for the Test buttons and setup mode
function CastTimes:preview(actor_id, kind, secs)
    self.active[actor_id] = {kind = kind, id = 0, key = '', start = self.now(), secs = secs, known = true}
end

-- What's left of an enemy's cast: fraction (1 -> 0), seconds, known. nil when there's no countdown.
function CastTimes:remaining(actor_id)
    if cfg().cast_bar == false then return nil end
    local c = self.active[actor_id]
    if not c or not c.secs or c.secs <= 0 then return nil end
    local left = math.max(0, c.secs - (self.now() - c.start))
    return left / c.secs, left, c.known
end

-- Full length of the cast in progress, if known or estimated
function CastTimes:length(actor_id)
    local c = self.active[actor_id]
    return c and c.secs or nil
end

-- Called from EB2's update loop
function CastTimes:update()
    local now = self.now()
    for id, c in pairs(self.active) do
        if now - c.start > MAX_SECONDS then self.active[id] = nil end
    end
    if self.dirty and now - self.last_save > SAVE_EVERY then self:save() end
end

windower.register_event('zone change', function() CastTimes.active = {}; CastTimes:save() end)
windower.register_event('logout', function() CastTimes:save(); CastTimes.owner, CastTimes.learned, CastTimes.active = nil, {}, {} end)
windower.register_event('unload', function() CastTimes:save() end)

-- ---------------------------------------------------------------------------
-- Commands: //eb cast [on|off|learn on|off|list [enemy]|forget <enemy|all>]
-- ---------------------------------------------------------------------------
local function say(s) windower.add_to_chat(207, 'EnemyBar: ' .. s) end

function CastTimes:forget(name)
    self:load()
    local n = 0
    for key in pairs(self.learned) do
        if name == 'all' or key:match('|(.+)$'):lower() == name then self.learned[key] = nil; n = n + 1 end
    end
    if n > 0 then self.dirty = true; self:save() end
    return n
end

function CastTimes:handleCommand(args)
    local sub = args[1] and args[1]:lower() or 'list'
    local rest = table.concat(args, ' ', 2):lower()
    if sub == 'on' or sub == 'off' then
        settings.general.cast_bar = sub == 'on'; settings:save()
        say('countdown bar ' .. sub)
    elseif sub == 'learn' and (rest == 'on' or rest == 'off') then
        settings.general.cast_learn = rest == 'on'; settings:save()
        say('learning cast times ' .. rest)
    elseif sub == 'list' then
        self:load()
        if rest == '' then
            local t = windower.ffxi.get_mob_by_target('t')
            rest = t and t.name and t.name:lower() or ''
        end
        if rest == '' then say('target an enemy, or use //eb cast list <enemy>') return end
        local found = false
        for key, moves in pairs(self.learned) do
            local zone, name = key:match('^(%d+)|(.+)$')
            if name:lower() == rest then
                found = true
                local z = res.zones[tonumber(zone)]
                local speed = self:speed(key)
                say(name .. ' (' .. (z and (z.name or z.en) or 'zone ' .. zone) .. ')'
                    .. (speed and (' - casts in %d%% of the listed time'):format(math.floor(speed * 100 + 0.5)) or ''))
                for move, t in pairs(moves) do
                    local k, id = move:match('^(%a)(%d+)$')
                    id = tonumber(id)
                    local d = k == 'm' and res.spells[id] or (k == 't' and (res.monster_abilities[id] or res.weapon_skills[id]))
                    windower.add_to_chat(207, ('  %s: %.1fs (seen %d%s)'):format(d and (d.name or d.en) or move, median(t), #t, #t == KEEP and '+' or ''))
                end
            end
        end
        if not found then say('nothing learned yet for ' .. rest) end
    elseif sub == 'forget' and rest ~= '' then
        local n = self:forget(rest)
        say(n > 0 and ('forgot the cast times of ' .. rest) or ('nothing learned for ' .. rest))
    else
        windower.add_to_chat(207, 'EnemyBar cast times: //eb cast on|off, learn on|off, list [enemy], forget <enemy|all>')
    end
end
