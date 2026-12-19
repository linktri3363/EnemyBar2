--[[
    Bar colors for EnemyBar2.

    The HP bar's color says what you're looking at:
        enemy = red-orange, NPC = green, player = white, pet = blue
    and the color of a move's name (on the bar and in the final alert) says what kind it is:
        TP move and SP ability = yellow, magic = purple

    Settings: settings.bar_colors (the Target colors and Final alert tabs in //eb config, or //eb colors).
    With bar_colors.enabled off, every bar goes back to its own "Bar color".
]]

BarColors = {}

BarColors.DEFAULTS = {
    enemy  = {alpha = 255, red = 255, green = 85,  blue = 30},
    npc    = {alpha = 255, red = 0,   green = 150, blue = 50},
    player = {alpha = 255, red = 235, green = 235, blue = 235},
    pet    = {alpha = 255, red = 40,  green = 90,  blue = 220},
    tp     = {alpha = 255, red = 255, green = 225, blue = 60},
    magic  = {alpha = 255, red = 190, green = 120, blue = 255},
    sp     = {alpha = 255, red = 255, green = 225, blue = 60},   -- SP ability countdown
    critical  = {alpha = 255, red = 255, green = 0,   blue = 0},     -- flash behind critical moves
    interrupt = {alpha = 255, red = 150, green = 255, blue = 150},   -- "Interrupted!"
}
local ORDER = {'enemy', 'npc', 'player', 'pet', 'tp', 'sp', 'magic', 'critical', 'interrupt'}
local ALIAS = {
    enemies = 'enemy', monster = 'enemy', mob = 'enemy', npcs = 'npc', players = 'player', pc = 'player',
    pets = 'pet', ws = 'tp', tpmove = 'tp', tpmoves = 'tp', spell = 'magic', spells = 'magic',
    crit = 'critical', interrupted = 'interrupt',
}

-- "\cs(r,g,b)" for use inside a text
function BarColors.cs(kind)
    local c = BarColors.get(kind)
    return ('\\cs(%d,%d,%d)'):format(c.red, c.green, c.blue)
end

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

-- The fill color for a mob, or nil to use the bar's own color
function BarColors.fill(mob) return BarColors.fillKind(BarColors.classify(mob)) end

function BarColors.fillKind(kind)
    local c = cfg()
    if c and c.enabled == false then return nil end
    return BarColors.get(kind)
end

-- ---------------------------------------------------------------------------
-- Commands: //eb colors [on|off|reset] | <enemy|npc|player|pet|tp|sp|magic|critical|interrupt> <R G B|reset>
-- ---------------------------------------------------------------------------
local function say(s) windower.add_to_chat(207, 'EnemyBar: ' .. s) end
local function copy(c) return {alpha = c.alpha, red = c.red, green = c.green, blue = c.blue} end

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
        windower.add_to_chat(207, '  //eb colors on|off|reset, or //eb colors <enemy|npc|player|pet|tp|sp|magic|critical|interrupt> <R G B|reset>')
        return
    elseif sub == 'on' or sub == 'off' then
        c.enabled = sub == 'on'
        say(c.enabled and 'bars are colored by target type.' or 'each bar uses its own color.')
    elseif sub == 'reset' then
        c.enabled = true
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
        windower.add_to_chat(123, 'EnemyBar: use //eb colors on|off|reset, or //eb colors <enemy|npc|player|pet|tp|sp|magic|critical|interrupt> <R G B|reset>')
        return
    end
    settings:save()
end
