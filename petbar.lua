--[[
    Pet bar module for EnemyBar2.

    Your pet's HP as an EnemyBar2 bar (automaton, avatar, wyvern, jug pet, luopan...), with a small
    line under it in EB2's bold stroked font: HP numbers (automatons), TP and MP.
    TP turns gold at 1000+. Replaces the PetTP addon.

    Data: name and HP% from the pet's mob entry; TP and MP% from pet status packets (0x067/0x068);
    automaton HP/MP numbers from the automaton packet (0x044).

    Commands: //eb pet [on|off|toggle|width <n>|size <n>]
    Move it in setup mode (//eb setup) like the other bars.
]]

local texts   = require('texts')
local packets = require('packets')

local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local DEFAULT_CFG = {pos = {x = 680, y = 640}, width = 250, color = {alpha = 255, red = 40, green = 150, blue = 120},
    font = 'Arial', font_size = 12, info_font = 'Grammara', info_size = 8, show = true}

Pet = {
    bar = nil, info = nil, cfg = nil, x = 0, y = 0,
    data = {tp = nil, mpp = nil, hp = nil, max_hp = nil, mp = nil, max_mp = nil, name = nil},
}

local function bar_settings(cfg)
    -- Only the plain bar: no distance, target, action, kill timer or alert extras.
    return {pos = cfg.pos, width = cfg.width, color = cfg.color, font = cfg.font, font_size = cfg.font_size,
        show_dist = false, show_target = false, show_target_icon = false, show_action = false, show_debuff = false,
        show_kill_timer = false, show_alerts = false}
end

function Pet:destroyDisplay()
    if self.bar then bars.destroy(self.bar); self.bar = nil end
    if self.info then self.info:destroy(); self.info = nil end
end

function Pet:initialize(cfg)
    self:destroyDisplay()
    if not cfg then return end
    self.cfg = cfg
    self.x, self.y = cfg.pos.x or 0, cfg.pos.y or 0
    self.bar = bars.new(bar_settings(cfg))
    self.info = texts.new('', {
        pos = {x = 0, y = 0},
        text = {size = cfg.info_size or 8, font = cfg.info_font or 'Grammara', stroke = STROKE},
        flags = {bold = true, draggable = false, italic = false},
        bg = {visible = false},
    })
    self:place()
end

function Pet:place()
    if self.bar then bars.move(self.bar, self.x, self.y) end
    -- Under the name text, which itself hangs below the bar (EB2 draws it a few px down at the name font size)
    local name_bottom = 3 + (14 - (self.cfg and self.cfg.font_size or 12)) / 4 + (self.cfg and self.cfg.font_size or 12) * 1.4
    if self.info then self.info:pos(self.x + 2, self.y + math.floor(name_bottom + 3)) end
end

function Pet:hide()
    if self.bar then bars.hide(self.bar) end
    if self.info then self.info:hide() end
end

local function info_line(d)
    local parts = {}
    if d.hp and d.max_hp and d.max_hp > 0 then
        parts[#parts + 1] = '\\cs(235,235,235)' .. d.hp .. '/' .. d.max_hp .. '\\cr'
    end
    if d.tp then
        local col = d.tp >= 1000 and '\\cs(255,215,0)' or '\\cs(200,220,255)'
        parts[#parts + 1] = '\\cs(150,160,180)TP \\cr' .. col .. d.tp .. '\\cr'
    end
    if d.max_mp and d.max_mp > 0 and d.mp then
        parts[#parts + 1] = '\\cs(150,160,180)MP \\cr\\cs(120,195,255)' .. d.mp .. '/' .. d.max_mp .. '\\cr'
    elseif d.mpp and d.mpp > 0 then
        parts[#parts + 1] = '\\cs(150,160,180)MP \\cr\\cs(120,195,255)' .. d.mpp .. '%\\cr'
    end
    return table.concat(parts, '  ')
end

function Pet:update(setup_mode)
    if not self.bar then
        if settings and not settings.pet_bar then settings.pet_bar = DEFAULT_CFG end
        self:initialize(settings and settings.pet_bar or DEFAULT_CFG)
    end
    if not self.bar or not self.cfg then return end
    if not self.cfg.show or (EnemyBar and EnemyBar.state and EnemyBar.state.in_cs) then self:hide(); return end

    local name, hpp, d
    if setup_mode then
        name, hpp = 'Pet Name', 82
        d = {hp = 2864, max_hp = 3493, tp = 1250, mp = 40, max_mp = 120}
    else
        local pet = windower.ffxi.get_mob_by_target('pet')
        if not pet or not pet.hpp or pet.hpp == 0 or pet.valid_target == false then
            self.data = {}
            self:hide()
            return
        end
        if self.data.name ~= pet.name then self.data = {name = pet.name} end
        name, hpp, d = pet.name, pet.hpp, self.data
        if d.max_hp and d.max_hp > 0 then d.hp = math.floor(d.max_hp * pet.hpp / 100 + 0.5) end
    end

    bars.set_fill_color(self.bar, BarColors.fillKind('pet'))
    bars.show(self.bar)
    bars.update_target(self.bar, name, hpp, 0, nil, nil, nil)
    self.info:text(info_line(d))
    self.info:show()
end

function Pet:hover(x, y)
    if not self.bar or not self.bar.is_visible then return false end
    return bars.hover(self.bar, x, y) or (self.info and self.info:visible() and self.info:hover(x, y)) or false
end

function Pet:move(x, y)
    self.x, self.y = x, y
    if self.cfg then self.cfg.pos = {x = x, y = y} end
    self:place()
end

-- Pet status packets
windower.register_event('incoming chunk', function(id, original, modified, injected)
    if injected then return end
    local player = windower.ffxi.get_player()
    if not player then return end
    if id == 0x067 or id == 0x068 then
        local p = packets.parse('incoming', original)
        local msg_type = p['Message Type']
        local pet_idx, own_idx = p['Pet Index'], p['Owner Index']
        if msg_type == 0x04 and id == 0x067 then pet_idx, own_idx = own_idx, pet_idx end
        if msg_type == 0x04 and own_idx == player.index and pet_idx ~= 0 then
            Pet.data.tp = p['Pet TP']
            Pet.data.mpp = p['Current MP%']
            if Pet.data.max_mp and Pet.data.max_mp > 0 and Pet.data.mpp then
                Pet.data.mp = math.floor(Pet.data.max_mp * Pet.data.mpp / 100 + 0.5)
            end
        end
    elseif id == 0x044 and original:byte(0x05) == 0x12 then   -- automaton
        local hp, max_hp, mp, max_mp = original:unpack('HHHH', 0x069)
        Pet.data.hp, Pet.data.max_hp, Pet.data.mp, Pet.data.max_mp = hp, max_hp, mp, max_mp
    end
end)

windower.register_event('zone change', function() Pet.data = {} end)

-- ---------------------------------------------------------------------------
-- Commands: //eb pet ...
-- ---------------------------------------------------------------------------
function Pet:handleCommand(args)
    local cmd = (args[1] or 'toggle'):lower()
    local cfg = settings.pet_bar
    if cmd == 'on' or cmd == 'show' then cfg.show = true
    elseif cmd == 'off' or cmd == 'hide' then cfg.show = false
    elseif cmd == 'toggle' then cfg.show = not cfg.show
    elseif cmd == 'width' and tonumber(args[2]) then cfg.width = math.max(80, tonumber(args[2]))
    elseif cmd == 'size' and tonumber(args[2]) then cfg.font_size = math.max(6, tonumber(args[2]))
    else
        windower.add_to_chat(207, 'EnemyBar pet bar: //eb pet [on|off|toggle|width <n>|size <n>]. Move it with //eb setup.')
        return
    end
    settings:save()
    self:initialize(cfg)
    windower.add_to_chat(207, 'EnemyBar: pet bar ' .. (cfg.show and 'on' or 'off') .. ', width ' .. cfg.width .. ', size ' .. cfg.font_size .. '.')
end
