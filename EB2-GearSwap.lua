--[[
    EB2-GearSwap.lua - connects EnemyBar2 (EB2) to your GearSwap lua.

    Works with Mote's framework, Selindrile's (Sel) framework, or a lua with no framework.
    You add ONE line to your GearSwap lua and every EB2 GearSwap feature works:

        include('EB2-GearSwap.lua')

    Put it at the end of a job lua, or in your globals file (Mote: user-globals.lua or
    <Name>-globals.lua; Sel: <Name>-Globals.lua). Including it more than once is harmless.
    Install the file with  //eb gs install  (it copies this file into GearSwap\libs\).

    Features:
      * pDIF auto-swap: when EB2 says your hits on the target are capped, your weapon skill gets
        your PDL pieces on top of its normal set. Define them in your lua:
            sets.PDL = { ...pieces for every weapon skill... }
            sets.PDL['Savage Blade'] = { ...pieces for just this weapon skill... }   (optional)
            sets.PDL['Aeolian Edge'] = false     (never swap for this weapon skill, e.g. magical ones)
        Turn auto-swap on in EB2 with  //eb pdif autoswap on

    For lua writers:
      function eb2_pdl_filter(spell, set) ... end   adjust the PDL pieces (return set) or skip (return nil)
      EB2GS.pdif_decided(spell)                     true when EB2 has a verdict for this target

    Commands:  //gs c eb2 status      what's connected and what it will do
               //gs c eb2 pdif off    stop pDIF swaps until you reload GearSwap (on = start again)

    How it works (for lua writers): every GearSwap lua ends up with global functions named
    precast and self_command, whatever framework it uses. This file wraps them. The original
    always runs first, so your framework and your own code keep working exactly as before;
    features then add to the result. Features are written against the small adapter below,
    never against Mote or Sel directly, so each one works in all three.
]]

if _G.EB2GS then return end   -- already included

EB2GS = {
    version = 1,
    framework = 'none',
    hooks = {precast = {}, command = {}, ready = {}},
    wrapped = {},
}
local A = EB2GS

local function say(msg) add_to_chat(207, 'EB2-GearSwap: ' .. msg) end
A.say = say

-- ---------------------------------------------------------------------------
-- Adapter: framework detection
-- ---------------------------------------------------------------------------
function A.detect()
    if rawget(_G, 'mote_vars') then
        -- Sel-Include grew out of Mote-Include; these helpers exist only in Sel's.
        if rawget(_G, 'can_use') or rawget(_G, 'check_ammo') then return 'Sel' end
        return 'Mote'
    end
    return 'none'
end

-- ---------------------------------------------------------------------------
-- Adapter: hooks for features
--   A.on_precast(fn)          fn(spell) runs after your normal precast; equip() from it to add gear
--   A.on_command(word, fn)    //gs c eb2 <word> ...   fn(args) where args = list of the words after it
--   A.on_ready(fn)            runs once your gear sets exist
-- ---------------------------------------------------------------------------
function A.on_precast(fn) table.insert(A.hooks.precast, fn) end
function A.on_command(word, fn) A.hooks.command[word] = fn end
function A.on_ready(fn) table.insert(A.hooks.ready, fn) end

local function run_all(list, ...)
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then say('error: ' .. tostring(err)) end
    end
end

local function split(cmd)
    if type(cmd) == 'table' then
        local t = {}
        for i, v in ipairs(cmd) do t[i] = tostring(v) end
        return t
    end
    local t = {}
    for w in tostring(cmd or ''):gmatch('%S+') do t[#t + 1] = w end
    return t
end

-- ---------------------------------------------------------------------------
-- Adapter: wrapping (original first, then features)
-- ---------------------------------------------------------------------------
local WRAPPERS = {}

WRAPPERS.precast = function(orig)
    return function(spell, ...)
        local r = orig and orig(spell, ...)
        if spell then run_all(A.hooks.precast, spell) end
        return r
    end
end

WRAPPERS.self_command = function(orig)
    return function(command, ...)
        local args = split(command)
        if args[1] and args[1]:lower() == 'eb2' then
            local word = (args[2] or 'status'):lower()
            local rest = {}
            for i = 3, #args do rest[#rest + 1] = args[i] end
            local fn = A.hooks.command[word]
            if fn then
                local ok, err = pcall(fn, rest)
                if not ok then say('error: ' .. tostring(err)) end
            else
                say('Unknown command "' .. word .. '". Try  //gs c eb2 status')
            end
            return
        end
        if orig then return orig(command, ...) end
    end
end

local ready_done = false
local ensure_ready   -- defined below (needs wrap)

WRAPPERS.get_sets = function(orig)
    return function(...)
        local r = orig and orig(...)
        ensure_ready()
        return r
    end
end

local function wrap(name)
    local current = rawget(_G, name)
    if A.wrapped[name] and A.wrapped[name] == current then return end
    local w = WRAPPERS[name](current)
    A.wrapped[name] = w
    rawset(_G, name, w)
end

-- Wrap what already exists, and catch the rest the moment they're defined
-- (frameworks define them while they load, which may be after this file).
local mt = getmetatable(_G) or {}
local prev_newindex = mt.__newindex
mt.__newindex = function(t, k, v)
    if WRAPPERS[k] and type(v) == 'function' and v ~= A.wrapped[k] then
        rawset(t, k, v)
        wrap(k)
        return
    end
    if type(prev_newindex) == 'function' then return prev_newindex(t, k, v) end
    if type(prev_newindex) == 'table' then prev_newindex[k] = v; return end
    rawset(t, k, v)
end
setmetatable(_G, mt)

-- "Ready" = your lua and its framework have finished loading. Normally that's right after get_sets;
-- if this file was included from inside get_sets (a globals file), a short timer catches it instead.
ensure_ready = function()
    if ready_done then return end
    ready_done = true
    A.framework = A.detect()
    -- A lua without these still gets them, so //gs c eb2 ... and the features always work.
    if not rawget(_G, 'self_command') then wrap('self_command') end
    if not rawget(_G, 'precast') then wrap('precast') end
    run_all(A.hooks.ready)
end

for name in pairs(WRAPPERS) do
    if rawget(_G, name) then wrap(name) end
end
if coroutine and coroutine.schedule then coroutine.schedule(ensure_ready, 2) end

-- ---------------------------------------------------------------------------
-- Feature: pDIF auto-swap
--   EB2 sends:  gs c eb2 pdif 1 <yes|no|unknown> <target id> <verdict>
--   "yes" means: put PDL pieces on for a weapon skill on that target.
--   The decision (which verdicts mean "yes") lives in EB2, so changes there never need this file.
-- ---------------------------------------------------------------------------
local P = {use = false, target = 0, verdict = 'unknown', enabled = true, from_eb2 = false}
A.pdif = P

local SLOTS = {main = true, sub = true, range = true, ranged = true, ammo = true, head = true, neck = true,
    ear1 = true, ear2 = true, left_ear = true, right_ear = true, lear = true, rear = true,
    body = true, hands = true, ring1 = true, ring2 = true, left_ring = true, right_ring = true,
    lring = true, rring = true, back = true, waist = true, legs = true, feet = true}

-- Only the gear slots of a set (sets.PDL may also hold per-weapon-skill sets).
local function slots_only(set)
    local out, any = {}, false
    if type(set) ~= 'table' then return nil end
    for k, v in pairs(set) do
        if type(k) == 'string' and SLOTS[k:lower()] then out[k] = v; any = true end
    end
    return any and out or nil
end

local function pdl_set_for(spell)
    local base = rawget(_G, 'sets') and sets.PDL
    if type(base) ~= 'table' then return nil end
    local own = base[spell.english]
    if own == nil and spell.name then own = base[spell.name] end
    if own == false then return nil end                  -- sets.PDL['<WS>'] = false: never for this WS
    local general = slots_only(base)
    local specific = slots_only(own)
    local set
    if general and specific then set = set_combine(general, specific) else set = specific or general end
    -- Optional hook for lua writers: function eb2_pdl_filter(spell, set) return set (changed) or nil (skip)
    local filter = rawget(_G, 'eb2_pdl_filter')
    if set and type(filter) == 'function' then set = filter(spell, set) end
    return set
end

-- For lua writers: true when EB2 has a verdict (capped or not) for this spell's target, so your
-- own fallback logic (e.g. "PDL in Sortie") can step aside and let EB2 decide.
function A.pdif_decided(spell)
    return P.enabled and P.from_eb2 and P.target ~= 0 and spell and spell.target ~= nil
        and spell.target.id == P.target and P.verdict ~= 'unknown' and P.verdict ~= 'off'
end

A.on_command('pdif', function(args)
    local a1 = (args[1] or ''):lower()
    if a1 == 'off' then P.enabled = false; say('pDIF swaps off until GearSwap reloads.') return end
    if a1 == 'on' then P.enabled = true; say('pDIF swaps on.') return end
    if a1 ~= '1' then return end            -- unknown message version: ignore safely
    P.from_eb2 = true
    P.use = (args[2] == 'yes')
    P.target = tonumber(args[3]) or 0
    P.verdict = args[4] or 'unknown'
end)

A.on_precast(function(spell)
    if not (P.enabled and P.use) or spell.type ~= 'WeaponSkill' then return end
    if not spell.target or spell.target.id ~= P.target then return end   -- only the target EB2 measured
    local set = pdl_set_for(spell)
    if set then equip(set) end
end)

A.on_command('status', function()
    local has_pdl = rawget(_G, 'sets') and type(sets.PDL) == 'table'
    say(('v%d  framework: %s'):format(A.version, A.framework))
    say('pDIF: ' .. (not P.enabled and 'off (//gs c eb2 pdif on)'
        or not P.from_eb2 and 'waiting for EB2 (is EB2 loaded, and autoswap on? //eb pdif autoswap on)'
        or (P.use and ('swapping PDL in on target ' .. P.target .. ' (' .. P.verdict .. ')')
            or ('not swapping (' .. P.verdict .. ')'))))
    say('sets.PDL: ' .. (has_pdl and 'found' or 'missing - add sets.PDL to this lua')
        .. (rawget(_G, 'eb2_pdl_filter') and ' (eb2_pdl_filter active)' or ''))
end)

A.on_ready(function()
    -- Ask EB2 to send its current verdict (GearSwap reloads on every job change).
    send_command('eb pdif resend')
end)
