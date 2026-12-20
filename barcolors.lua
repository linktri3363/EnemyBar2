--[[
    Target and move colors for EnemyBar2.

    The color of the target's name says what you're looking at:
        enemy = red-orange, NPC = green, player = white, pet = blue
    The HP bar keeps its own "Bar color" unless bar_colors.bar is on.
    and the color of a move's name (on the bar and in the final alert) says what kind it is:
        TP move and SP ability = yellow, magic = purple

    Settings: settings.bar_colors (the Target colors and Final alert tabs in //eb config, or //eb colors).
    With bar_colors.claim on (default), enemy names show claim instead of the enemy color:
        unclaimed = yellow, claimed by you, your party or alliance = red, claimed by anyone else = purple
    With bar_colors.enabled off, names go back to EB2's original claim-based colors.
]]

BarColors = {}

BarColors.TARGET_BAR = {alpha = 255, red = 255, green = 150, blue = 100}   -- orange

BarColors.DEFAULTS = {
    enemy  = {alpha = 255, red = 255, green = 110, blue = 60},
    npc    = {alpha = 255, red = 110, green = 220, blue = 110},
    player = {alpha = 255, red = 235, green = 235, blue = 235},
    pet    = {alpha = 255, red = 100, green = 170, blue = 255},
    unclaimed = {alpha = 255, red = 255, green = 225, blue = 60},    -- enemy names, by claim
    claimed   = {alpha = 255, red = 255, green = 0,   blue = 100},   -- you, your party or alliance
    others    = {alpha = 255, red = 190, green = 120, blue = 255},   -- anyone else
    tp     = {alpha = 255, red = 255, green = 225, blue = 60},
    magic  = {alpha = 255, red = 190, green = 120, blue = 255},
    sp     = {alpha = 255, red = 255, green = 225, blue = 60},   -- SP ability countdown
    critical  = {alpha = 255, red = 255, green = 0,   blue = 0},     -- flash behind critical moves
    interrupt = {alpha = 255, red = 150, green = 255, blue = 150},   -- "Interrupted!"
}
local ORDER = {'enemy', 'npc', 'player', 'pet', 'unclaimed', 'claimed', 'others', 'tp', 'sp', 'magic', 'critical', 'interrupt'}
local ALIAS = {
    enemies = 'enemy', monster = 'enemy', mob = 'enemy', npcs = 'npc', players = 'player', pc = 'player',
    pets = 'pet', ws = 'tp', tpmove = 'tp', tpmoves = 'tp', spell = 'magic', spells = 'magic',
    ours = 'claimed', mine = 'claimed', other = 'others', outside = 'others',
    crit = 'critical', interrupted = 'interrupt',
}

-- "\cs(r,g,b)" for use inside a text
function BarColors.cs(kind)
    local c = BarColors.get(kind)
    return ('\\cs(%d,%d,%d)'):format(c.red, c.green, c.blue)
end

local function copy(c) return {alpha = c.alpha, red = c.red, green = c.green, blue = c.blue} end
local function cfg() return settings and settings.bar_colors or nil end

function BarColors.get(kind)
    local c = cfg()
    return c and c[kind] or BarColors.DEFAULTS[kind]
end

-- True if this mob is the pet of you or someone in your party/alliance
local function is_party_pet(mob)
    if not mob.index or mob.index == 0 then return false end
    for _, m in pairs(windower.ffxi.get_party() or {}) do
        if type(m) == 'table' and m.mob and m.mob.pet_index == mob.index then return true end
    end
    return false
end

-- 'enemy', 'npc', 'player' or 'pet'.
-- spawn_type 16 = monster, 14 = trust. Players' pets get a dynamic index of 0x700 or higher.
function BarColors.classify(mob)
    if not mob or not mob.id then return 'enemy' end
    if mob.id < 0x01000000 then return 'player' end
    if mob.spawn_type == 14 then return 'player' end            -- trusts are party members
    if mob.charmed or is_party_pet(mob) then return 'pet' end
    if mob.spawn_type == 16 then return 'enemy' end
    if mob.id % 0x1000 >= 0x700 then return 'pet' end
    return 'npc'
end

-- 'unclaimed', 'claimed' (you, your party or alliance, or their pets) or 'others'.
-- Looks at the whole alliance even when aggro tracking leaves parties 2 and 3 out.
local group, group_time = {}, nil
function BarColors.claim(mob)
    local id = mob.claim_id
    if not id or id == 0 then return 'unclaimed' end
    local now = os.clock()
    if not group_time or now - group_time > 0.5 or now < group_time then
        group, group_time = {}, now
        local me = windower.ffxi.get_player()
        if me and me.id then group[me.id] = true end
        for _, m in pairs(windower.ffxi.get_party() or {}) do
            if type(m) == 'table' and m.mob and m.mob.id then
                group[m.mob.id] = true
                if m.mob.pet_index and m.mob.pet_index ~= 0 then
                    local pet = windower.ffxi.get_mob_by_index(m.mob.pet_index)
                    if pet then group[pet.id] = true end
                end
            end
        end
    end
    return group[id] and 'claimed' or 'others'
end

-- The name color for a mob, or nil to use the original claim-based colors
function BarColors.name(mob)
    local c = cfg()
    if c and c.enabled == false then return nil end
    local kind = BarColors.classify(mob)
    if kind == 'enemy' and c and c.claim ~= false then kind = BarColors.claim(mob) end
    return BarColors.get(kind)
end

-- The first version (2.18) colored the bar, with darker defaults that are hard to read as text.
-- Once: swap any color still at its old default for the new one.
local OLD = {enemy = {255, 85, 30}, npc = {0, 150, 50}, pet = {40, 90, 220}}
function BarColors.migrate()
    local c = cfg()
    if not c or (c.version or 0) >= 3 then return end
    if not c.version then
        for k, o in pairs(OLD) do
            if c[k].red == o[1] and c[k].green == o[2] and c[k].blue == o[3] then BarColors.reset({k}) end
        end
    end
    -- v2.21: claim colors on by default, and the target bar back to orange. Its saved color could be wrong
    -- (see ProfileManager:applyProfile). A color picked in //eb config is left alone.
    c.claim = true
    if not ('|' .. tostring(settings.custom_keys or '') .. '|'):find('|target_bar.color|', 1, true) then
        settings.target_bar.color = copy(BarColors.TARGET_BAR)
    end
    c.version = 3
    settings:save()
end

-- The fill color for a mob, or nil to use the bar's own color
function BarColors.fill(mob) return BarColors.fillKind(BarColors.classify(mob)) end

function BarColors.fillKind(kind)
    local c = cfg()
    if not c or c.enabled == false or not c.bar then return nil end
    return BarColors.get(kind)
end

-- ---------------------------------------------------------------------------
-- Commands: //eb colors [on|off|reset] | bar [on|off] | claim [on|off] | <enemy|npc|player|pet|unclaimed|claimed|others|tp|sp|magic|critical|interrupt> <R G B|reset>
-- ---------------------------------------------------------------------------
local function say(s) windower.add_to_chat(207, 'EnemyBar: ' .. s) end

-- Put some colors (or all of them) back to their defaults
function BarColors.reset(kinds)
    local c = cfg()
    for _, k in ipairs(kinds or ORDER) do c[k] = copy(BarColors.DEFAULTS[k]) end
end

function BarColors:handleCommand(args)
    local c = cfg()
    local sub = args[1] and args[1]:lower()
    local kind = sub and (ALIAS[sub] or sub)
    if not sub then
        say('colors by type ' .. (c.enabled and 'on' or 'off'))
        for _, k in ipairs(ORDER) do
            local v = self.get(k)
            windower.add_to_chat(207, ('  %s: %d %d %d'):format(k, v.red, v.green, v.blue))
        end
        windower.add_to_chat(207, '  color the bar too: ' .. (c.bar and 'on' or 'off') .. ', claim on enemy names: ' .. (c.claim ~= false and 'on' or 'off'))
        windower.add_to_chat(207, '  //eb colors on|off|reset, //eb colors bar|claim on|off, or //eb colors <enemy|npc|player|pet|unclaimed|claimed|others|tp|sp|magic|critical|interrupt> <R G B|reset>')
        return
    elseif sub == 'on' or sub == 'off' then
        c.enabled = sub == 'on'
        say(c.enabled and 'names are colored by target type.' or 'names use the claim colors.')
    elseif sub == 'bar' or sub == 'claim' then
        local v = args[2] and args[2]:lower()
        if v == 'on' or v == 'off' then c[sub] = v == 'on' elseif sub == 'claim' then c.claim = c.claim == false
        else c.bar = not c.bar end
        if sub == 'bar' then say(c.bar and 'the bar is colored by target type too.' or 'each bar uses its own color.')
        else say(c.claim and 'enemy names show claim.' or 'enemy names use the enemy color.') end
    elseif sub == 'reset' then
        c.enabled, c.bar, c.claim = true, false, true
        self.reset()
        say('colors are back to the defaults.')
    elseif self.DEFAULTS[kind] then
        if args[2] and args[2]:lower() == 'reset' then
            c[kind] = copy(self.DEFAULTS[kind])
        else
            local v = {}
            for i = 1, 3 do
                local n = tonumber(args[i + 1])
                if not n or n < 0 or n > 255 then
                    windower.add_to_chat(123, 'EnemyBar: ' .. kind .. ' needs R G B, each 0-255 (or reset)')
                    return
                end
                v[i] = math.floor(n)
            end
            c[kind] = {alpha = 255, red = v[1], green = v[2], blue = v[3]}
        end
        say(('%s color = %d %d %d'):format(kind, c[kind].red, c[kind].green, c[kind].blue))
    else
        windower.add_to_chat(123, 'EnemyBar: use //eb colors on|off|reset, or //eb colors <enemy|npc|player|pet|unclaimed|claimed|others|tp|sp|magic|critical|interrupt> <R G B|reset>')
        return
    end
    settings:save()
end
