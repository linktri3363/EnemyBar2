-- Enhanced Bars System with Optimizations and Error Handling
-- Version 2.2 - Performance Optimized and SYNTAX FIXED

-- Required libraries
local images = require('images')
local texts = require('texts')

-- Constants
local BAR_HEIGHT = 12
local FONT_SIZE_MULTIPLIER = 0.8
local ALERT_FADE_DURATION = 0.5
local UPDATE_INTERVAL = 0.1

-- Bar system module
bars = {
    x_res = windower.get_windower_settings().ui_x_res,
    y_res = windower.get_windower_settings().ui_y_res,
    update_batch = {},
    last_batch_update = 0
}

-- Create new bar with enhanced error handling
function bars.new(bar_settings)
    if not bar_settings then
        windower.add_to_chat(123, 'Bars: Cannot create bar - missing settings')
        return nil
    end
    
    local success, result = pcall(function()
        local bar = {
            -- Core properties
            width = bar_settings.width or 300,
            color = bar_settings.color or {alpha=255, red=255, green=255, blue=255},
            font = bar_settings.font or 'Arial',
            font_size = bar_settings.font_size or 12,
            
            -- Display flags
            show_dist = bar_settings.show_dist or false,
            show_target = bar_settings.show_target or false,
            show_target_icon = bar_settings.show_target_icon or false,
            show_action = bar_settings.show_action or false,
            show_debuff = bar_settings.show_debuff or false,
            show_prediction = bar_settings.show_prediction ~= false,
            -- Death prediction x position (pixels from the bar's left edge; nil = centered)
            prediction_x = tonumber(bar_settings.prediction_x),
            show_kill_timer = bar_settings.show_kill_timer or false,
            show_alerts = bar_settings.show_alerts ~= false,
            -- Target extras (targetextras.lua): on unless turned off; facing arrows only when turned on
            show_level = bar_settings.show_level ~= false,
            show_job = bar_settings.show_job ~= false,
            show_sp = bar_settings.show_sp ~= false,
            show_facing = bar_settings.show_facing == true,
            -- Parts that can leave the bar ("coupled" off = their own spot, dragged in setup mode)
            cfg = bar_settings,
            alert_coupled = bar_settings.alert_coupled ~= false,
            action_coupled = bar_settings.action_coupled ~= false,
            sp_coupled = bar_settings.sp_coupled ~= false,
            
            -- State tracking
            last_update = 0,
            alert_flash_time = 0,
            is_visible = false,
            x = 0,
            y = 0
        }
        
        bars.initialize(bar)
        bars.move(bar, bar_settings.pos.x or 0, bar_settings.pos.y or 0)
        return bar
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error creating bar - ' .. tostring(result))
        return nil
    end
    
    return result
end

-- Destroy bar and cleanup resources
function bars.destroy(bar)
    if not bar then return end
    
    local success, err = pcall(function()
        -- Destroy all UI elements
        local elements = {
            'target_indicator_image', 'left_cap_image', 'background_body_image',
            'foreground_body_image', 'right_cap_image', 'name_text', 'action_text',
            'attention_arrow_image', 'target_name_text', 'distance_text',
            'target_status_image', 'prediction_text', 'threat_indicator_image',
            'kill_timer_text', 'chain_saver_indicator', 'alert_overlay',
            'alert_text', 'critical_flash', 'cast_track', 'cast_fill', 'sp_text'
        }
        
        for _, element in ipairs(elements) do
            if bar[element] and bar[element].destroy then
                bar[element]:destroy()
            end
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error destroying bar - ' .. tostring(err))
    end
end

-- Initialize bar UI elements
function bars.initialize(bar)
    if not bar then return end
    
    local success, err = pcall(function()
        -- Target indicator
        bar.target_indicator_image = images.new({
            pos = {x=0, y=0},
            visible = false,
            color = {alpha=bar.color.alpha, red=255, green=50, blue=50},
            size = {width=BAR_HEIGHT, height=BAR_HEIGHT},
            texture = {path=windower.addon_path.. 'target.png', fit=true},
            repeatable = {x=1, y=1},
            draggable = false
        })
        
        -- Background elements
        bar.left_cap_image = bars.createCapImage(bar, true)
        bar.right_cap_image = bars.createCapImage(bar, false)
        bar.background_body_image = bars.createBodyImage(bar, true)
        bar.foreground_body_image = bars.createBodyImage(bar, false)
        
        -- Text elements
        bar.name_text = bars.createNameText(bar)
        bar.action_text = bars.createActionText(bar)
        bar.target_name_text = bars.createTargetNameText(bar)
        bar.distance_text = bars.createDistanceText(bar)
        bar.prediction_text = bars.createPredictionText(bar)
        bar.kill_timer_text = bars.createKillTimerText(bar)
        bar.alert_text = bars.createAlertText(bar)
        bar.sp_text = bars.createSPText(bar)
        
        -- Status and effect images
        bar.attention_arrow_image = bars.createAttentionArrow(bar)
        bar.target_status_image = bars.createStatusImage(bar)
        bar.threat_indicator_image = bars.createThreatIndicator(bar)
        bar.chain_saver_indicator = bars.createChainSaverIndicator(bar)
        
        -- Alert overlays
        bar.alert_overlay = bars.createAlertOverlay(bar)
        bar.critical_flash = bars.createCriticalFlash(bar)
        -- Cast countdown: after the overlay, so it's drawn on top of it
        bar.cast_track = bars.createCastImage(bar, 170)
        bar.cast_fill = bars.createCastImage(bar, 255)
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error initializing bar - ' .. tostring(err))
    end
end

-- Helper functions for creating UI elements
function bars.createCapImage(bar, is_left)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {
            alpha = bar.color.alpha,
            red = is_left and bar.color.red or bar.color.red/2,
            green = is_left and bar.color.green or bar.color.green/2,
            blue = is_left and bar.color.blue or bar.color.blue/2
        },
        size = {width=1, height=BAR_HEIGHT},
        texture = {path=windower.addon_path.. 'bg_cap.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createBodyImage(bar, is_background)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {
            alpha = is_background and bar.color.alpha or bar.color.alpha,
            red = bar.color.red,
            green = bar.color.green,
            blue = bar.color.blue
        },
        size = {width=bar.width, height=BAR_HEIGHT},
        texture = {path=windower.addon_path.. (is_background and 'bg_body.png' or 'fg_body.png'), fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createNameText(bar)
    return texts.new('${name|(Name)}${tag|}: ${hpp|(100)}%${sp|}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false, italic=false},
        bg = {visible=false}
    })
end

-- The SP ability timer when it's in its own spot (otherwise it's part of the name line)
function bars.createSPText(bar)
    return texts.new('${sp|}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false},
        bg = {visible=false}
    })
end

function bars.createActionText(bar)
    return texts.new('${action|(Action)}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size * FONT_SIZE_MULTIPLIER,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false, right=true},
        bg = {visible=false}
    })
end

function bars.createTargetNameText(bar)
    return texts.new('${pc|(Target)}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false},
        bg = {visible=false}
    })
end

function bars.createDistanceText(bar)
    return texts.new('${facing|}${dist|}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size * FONT_SIZE_MULTIPLIER,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false, right=true},
        bg = {visible=false}
    })
end

function bars.createPredictionText(bar)
    return texts.new('${time|(0.0s)}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size * 0.7,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false},
        bg = {visible=false}
    })
end

function bars.createKillTimerText(bar)
    return texts.new('${kill_time|Last Kill: 0s}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size * 0.9,
            font = bar.font,
            stroke = {width=2, alpha=180, red=50, green=50, blue=50}
        },
        flags = {bold=true, draggable=false},
        bg = {visible=false}
    })
end

function bars.createAlertText(bar)
    return texts.new('${alert_action|DANGER}', {
        pos = {x=0, y=0},
        text = {
            size = bar.font_size * 1.1,
            font = bar.font,
            stroke = {width=3, alpha=255, red=0, green=0, blue=0}
        },
        flags = {bold=true, draggable=false},
        bg = {visible=false}
    })
end

function bars.createAttentionArrow(bar)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {alpha=bar.color.alpha, red=bar.color.red, green=bar.color.green, blue=bar.color.blue},
        size = {width=BAR_HEIGHT, height=BAR_HEIGHT},
        texture = {path=windower.addon_path.. 'attention.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createStatusImage(bar)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        size = {width=18, height=BAR_HEIGHT},
        texture = {path=windower.addon_path.. 'icons/sleep.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createThreatIndicator(bar)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {alpha=200, red=255, green=200, blue=50},
        size = {width=4, height=BAR_HEIGHT},
        texture = {path=windower.addon_path.. 'bg_body.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createChainSaverIndicator(bar)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {alpha=150, red=255, green=255, blue=100},
        size = {width=6, height=BAR_HEIGHT},
        texture = {path=windower.addon_path.. 'bg_body.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createAlertOverlay(bar)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {alpha=200, red=255, green=0, blue=0},
        size = {width=bar.width+100, height=50},
        texture = {path=windower.addon_path.. 'bg_body.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

-- Thin countdown strip just above the HP bar (casttimes.lua)
local CAST_HEIGHT = 4
function bars.createCastImage(bar, alpha)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {alpha=alpha, red=0, green=0, blue=0},
        size = {width=bar.width, height=CAST_HEIGHT},
        texture = {path=windower.addon_path.. 'fg_body.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

function bars.createCriticalFlash(bar)
    return images.new({
        pos = {x=0, y=0},
        visible = false,
        color = {alpha=255, red=255, green=0, blue=0},
        size = {width=bar.width+20, height=30},
        texture = {path=windower.addon_path.. 'bg_body.png', fit=true},
        repeatable = {x=1, y=1},
        draggable = false
    })
end

-- Move bar to new position
function bars.move(bar, x, y)
    if not bar then return end
    
    local success, err = pcall(function()
        bar.x = x
        bar.y = y
        
        -- Position main elements
        if bar.target_indicator_image then bar.target_indicator_image:pos(x-16, y) end
        if bar.left_cap_image then bar.left_cap_image:pos(x, y) end
        if bar.background_body_image then bar.background_body_image:pos(x+1, y) end
        if bar.foreground_body_image then bar.foreground_body_image:pos(x+1, y) end
        if bar.right_cap_image then bar.right_cap_image:pos(x+1+bar.width, y) end
        
        -- Position text elements
        local text_y_offset = 3 + (14 - bar.font_size) / 4
        if bar.name_text then bar.name_text:pos(x + math.floor(bar.width/100), y + text_y_offset) end
        if bar.action_text then bar.action_text:pos(-(bars.x_res - (x + bar.width - math.floor(bar.width/100))), y - bar.font_size + 2) end
        
        -- Position target elements
        if bar.attention_arrow_image then bar.attention_arrow_image:pos(x + bar.width + 8, y) end
        if bar.target_name_text then bar.target_name_text:pos(x + bar.width + 24, y - math.floor(bar.font_size/2) + 2) end
        if bar.distance_text then bar.distance_text:pos(-(bars.x_res - (x - 20)), y - math.floor(bar.font_size/2) + 4) end
        if bar.target_status_image then bar.target_status_image:pos(x + bar.width + 4, y) end
        
        -- Position enhanced elements
        if bar.prediction_text then
            local px = bar.prediction_x and math.max(0, math.min(bar.width, bar.prediction_x)) or math.floor(bar.width/2)
            bar.prediction_text:pos(x + px, y - math.floor(bar.font_size/2) - 2)
        end
        if bar.threat_indicator_image then bar.threat_indicator_image:pos(x - 6, y) end
        if bar.kill_timer_text then bar.kill_timer_text:pos(x - 56, y - math.floor(bar.font_size) - 8) end
        if bar.chain_saver_indicator then bar.chain_saver_indicator:pos(x - 12, y) end
        
        -- Position alert elements
        if bar.alert_overlay then bar.alert_overlay:pos(x - 50, y - 19) end
        if bar.alert_text then bar.alert_text:pos(x + math.floor(bar.width/2) - 30, y + 1) end
        if bar.critical_flash then bar.critical_flash:pos(x - 10, y - 9) end
        if bar.cast_track then bar.cast_track:pos(x + 1, y - CAST_HEIGHT - 1) end
        if bar.cast_fill then bar.cast_fill:pos(x + 1, y - CAST_HEIGHT - 1) end

        -- Uncoupled parts: their own spot (set the first time from where they sat on the bar)
        bars.place_parts(bar)
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error moving bar - ' .. tostring(err))
    end
end

-- ---------------------------------------------------------------------------
-- Parts that can leave their bar: 'alert' (Final alert: move name + countdown strip), 'action'
-- (the current action name) and 'sp' (SP ability timer). Each has <part>_coupled and <part>_pos
-- in the bar's settings. The alert's flash stays behind the bar it's about.
-- ---------------------------------------------------------------------------
bars.PARTS = {'alert', 'action', 'sp'}

-- Where a part sits on its bar: alert = top-left of the countdown strip, action = its right edge,
-- sp = just under the bar's left end (open space; past the right end it got lost among other text)
local function coupled_spot(bar, part)
    local x, y = bar.x or 0, bar.y or 0
    if part == 'alert' then return x + 1, y - CAST_HEIGHT - 1 end
    if part == 'action' then return x + bar.width - math.floor(bar.width/100), y - bar.font_size + 2 end
    return x + math.floor(bar.width/100), y + BAR_HEIGHT + 4
end

function bars.part_pos(bar, part)
    local cfg = bar.cfg or {}
    local p = cfg[part .. '_pos']
    -- v2.22.0 put the SP timer past the bar's right end, where it was hard to see: if it's still
    -- exactly there (never dragged), use the new spot under the bar
    if part == 'sp' and type(p) == 'table' and p.x == (bar.x or 0) + bar.width + 24 and p.y == (bar.y or 0) + bar.font_size + 4 then
        p = nil
    end
    if type(p) ~= 'table' or not p.x then
        local px, py = coupled_spot(bar, part)
        p = {x = math.floor(px), y = math.floor(py)}
        cfg[part .. '_pos'] = p
    end
    return p.x, p.y
end

function bars.place_parts(bar)
    if not bar.alert_coupled then
        local ax, ay = bars.part_pos(bar, 'alert')
        if bar.cast_track then bar.cast_track:pos(ax, ay) end
        if bar.cast_fill then bar.cast_fill:pos(ax, ay) end
        if bar.alert_text then bar.alert_text:pos(ax + math.floor(bar.width/2) - 31, ay + CAST_HEIGHT + 2) end
    end
    if not bar.action_coupled and bar.action_text then
        local ax, ay = bars.part_pos(bar, 'action')
        bar.action_text:pos(-(bars.x_res - ax), ay)
    end
    if bar.sp_text then
        if bar.sp_coupled then
            bar.sp_text:hide()
        else
            bar.sp_text:pos(bars.part_pos(bar, 'sp'))
        end
    end
end

-- A drag handle for EB2's setup mode (same shape as the modules: x, y, hover, move)
function bars.part_handle(bar, part)
    local h = {bar = bar, part = part}
    h.x, h.y = bars.part_pos(bar, part)
    function h:hover(mx, my)
        local b = self.bar
        local list = part == 'alert' and {b.alert_text, b.cast_track} or {part == 'action' and b.action_text or b.sp_text}
        for _, e in ipairs(list) do
            if e and e:visible() and e:hover(mx, my) then return true end
        end
        return false
    end
    function h:move(nx, ny)
        self.x, self.y = math.floor(nx), math.floor(ny)
        self.bar.cfg[part .. '_pos'] = {x = self.x, y = self.y}
        bars.move(self.bar, self.bar.x, self.bar.y)
    end
    return h
end

-- Setup mode: show an uncoupled Final alert so it can be grabbed
function bars.alert_sample(bar)
    if bar.alert_coupled or not bar.alert_text then return end
    bar.alert_text.alert_action = 'Final alert  2.4'
    local c = BarColors.get('tp')
    bar.alert_text:color(c.red, c.green, c.blue)
    bar.alert_text:show()
    if bar.cast_track and bar.cast_fill then
        bar.cast_track:show()
        bar.cast_fill:color(c.red, c.green, c.blue)
        bar.cast_fill:width(math.max(1, math.floor(bar.width * 0.6)))
        bar.cast_fill:show()
    end
end

-- Show bar with error handling
function bars.show(bar)
    if not bar then return end
    
    local success, err = pcall(function()
        bar.is_visible = true
        
        -- Show core elements
        if bar.left_cap_image then bar.left_cap_image:show() end
        if bar.background_body_image then bar.background_body_image:show() end
        if bar.foreground_body_image then bar.foreground_body_image:show() end
        if bar.right_cap_image then bar.right_cap_image:show() end
        if bar.name_text then bar.name_text:show() end
        
        -- Show optional elements
        if (bar.show_dist or bar.show_facing) and bar.distance_text then
            bar.distance_text:show()
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error showing bar - ' .. tostring(err))
    end
end

-- Hide bar with cleanup
function bars.hide(bar)
    if not bar then return end
    
    local success, err = pcall(function()
        bar.is_visible = false
        
        -- Hide all elements
        local elements = {
            'distance_text', 'target_indicator_image', 'left_cap_image',
            'background_body_image', 'foreground_body_image', 'right_cap_image',
            'name_text', 'action_text', 'attention_arrow_image', 'target_name_text',
            'target_status_image', 'prediction_text', 'threat_indicator_image',
            'kill_timer_text', 'chain_saver_indicator', 'alert_overlay',
            'alert_text', 'critical_flash', 'cast_track', 'cast_fill', 'sp_text'
        }
        
        for _, element in ipairs(elements) do
            if bar[element] and bar[element].hide then
                bar[element]:hide()
            end
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error hiding bar - ' .. tostring(err))
    end
end

-- Set HP bar value with bounds checking
function bars.set_value(bar, value)
    if not bar or not bar.foreground_body_image or not bar.background_body_image then return end
    
    local success, err = pcall(function()
        -- Clamp value between 0 and 1
        value = math.max(0, math.min(1, value or 0))
        
        local new_width = math.floor(value * bar.width)
        bar.foreground_body_image:width(new_width)
        bar.background_body_image:width(bar.width)
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error setting bar value - ' .. tostring(err))
    end
end

-- Color the HP bar. color = nil goes back to the bar's own color.
function bars.set_fill_color(bar, color)
    if not bar then return end
    color = color or bar.color
    local r, g, b = color.red or 255, color.green or 255, color.blue or 255
    local f = bar.fill
    if f and f[1] == r and f[2] == g and f[3] == b then return end
    bar.fill = {r, g, b}
    if bar.left_cap_image then bar.left_cap_image:color(r, g, b) end
    if bar.right_cap_image then bar.right_cap_image:color(r / 2, g / 2, b / 2) end
    if bar.background_body_image then bar.background_body_image:color(r, g, b) end
    if bar.foreground_body_image then bar.foreground_body_image:color(r, g, b) end
end

-- Set name text color safely
function bars.set_name_color(bar, color)
    if not bar or not color then return end
    
    local success, err = pcall(function()
        -- Provide default color values
        local r = color.red or 255
        local g = color.green or 255
        local b = color.blue or 255
        
        if bar.name_text then bar.name_text:color(r, g, b) end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error setting name color - ' .. tostring(err))
    end
end

-- Update target information with validation
function bars.update_target(bar, name, hpp, dist, target_type, death_prediction, threat_score)
    if not bar then return end
    
    local success, err = pcall(function()
        -- Validate and set name and HP
        if bar.name_text then
            bar.name_text.name = name or "Unknown"
            bar.name_text.hpp = math.max(0, math.min(100, hpp or 0))
        end
        
        -- Set HP bar value
        bars.set_value(bar, (hpp or 0) / 100)

        -- Update distance display
        if bar.distance_text then
            bar.distance_text.dist = bar.show_dist and (string.format('%.1f', dist or 0) .. "'") or ''
        end

        -- Update target type indicator
        bars.update_target_indicator(bar, target_type)
        
        -- Update death prediction
        bars.update_prediction_display(bar, death_prediction)
        
        -- Update threat indicator
        bars.update_threat_display(bar, threat_score)
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error updating target - ' .. tostring(err))
    end
end

-- Level or job after the name, SP ability countdown after the HP%, facing arrows by the distance.
-- preview = setup mode: sample text so you can see where everything goes.
function bars.update_extras(bar, target, preview)
    if not bar or not bar.name_text then return end
    local tag, sp, facing = '', '', ''
    if TargetExtras then
        if preview then
            local s = TargetExtras.SAMPLE
            tag = (bar.show_job or bar.show_level) and s.tag or ''
            sp = bar.show_sp and ('  ' .. BarColors.cs('sp') .. 'Mighty Strikes 27\\cr') or ''
            facing = bar.show_facing and s.facing or ''
        elseif target then
            tag = TargetExtras.tag(target, bar.show_job, bar.show_level)
            sp = bar.show_sp and TargetExtras.spText(target) or ''
            facing = bar.show_facing and TargetExtras.facing(target) or ''
        end
    end
    if bar.extras_tag ~= tag then bar.extras_tag = tag; bar.name_text.tag = tag end
    -- SP timer: after the HP% (coupled), or in its own text box
    if not bar.sp_coupled then
        if bar.extras_sp ~= '' then bar.extras_sp = ''; bar.name_text.sp = '' end
        if bar.sp_text then
            local own = sp:gsub('^%s+', '')
            if bar.extras_sp_own ~= own then bar.extras_sp_own = own; bar.sp_text.sp = own end
            if own ~= '' and bar.is_visible then bar.sp_text:show() else bar.sp_text:hide() end
        end
    elseif bar.extras_sp ~= sp then bar.extras_sp = sp; bar.name_text.sp = sp end
    if bar.distance_text and bar.extras_facing ~= facing then bar.extras_facing = facing; bar.distance_text.facing = facing end
end

-- Update target type indicator
function bars.update_target_indicator(bar, target_type)
    if not bar or not bar.target_indicator_image or not bar.show_target_icon then return end
    
    if target_type == 1 then
        bar.target_indicator_image:color(255, 100, 100, 255)
        bar.target_indicator_image:show()
    elseif target_type == 2 then
        bar.target_indicator_image:color(100, 100, 255, 255)
        bar.target_indicator_image:show()
    else
        bar.target_indicator_image:hide()
    end
end

-- Update death prediction display
function bars.update_prediction_display(bar, death_prediction)
    if not bar or not bar.prediction_text or not bar.show_prediction then return end
    
    if death_prediction and death_prediction < 60 then
        local time_text = death_prediction < 1 and "<1s" or string.format('%.0fs', death_prediction)
        bar.prediction_text.time = time_text
        
        local pred_color = get_death_prediction_color and get_death_prediction_color(death_prediction)
        if pred_color then
            bar.prediction_text:color(pred_color.red, pred_color.green, pred_color.blue)
            bars.set_name_color(bar, pred_color)
        end
        bar.prediction_text:show()
    else
        bar.prediction_text:hide()
    end
end

-- Update threat level indicator
function bars.update_threat_display(bar, threat_score)
    if not bar or not bar.threat_indicator_image then return end
    
    if threat_score and threat_score > 2.0 then
        bar.threat_indicator_image:color(255, 100, 100, 200)
        bar.threat_indicator_image:show()
    elseif threat_score and threat_score > 1.0 then
        bar.threat_indicator_image:color(255, 200, 100, 150)
        bar.threat_indicator_image:show()
    else
        bar.threat_indicator_image:hide()
    end
end

-- Update kill timer display
function bars.update_kill_timer(bar, preview)
    if not bar or not bar.show_kill_timer or not bar.kill_timer_text then 
        if bar.kill_timer_text then bar.kill_timer_text:hide() end
        if bar.chain_saver_indicator then bar.chain_saver_indicator:hide() end
        return 
    end
    
    local success, err = pcall(function()
        local time_since_kill = get_time_since_kill and get_time_since_kill() or nil

        -- Nothing to count (no kill yet, or none in 5 minutes): hide it, except in setup mode
        if not time_since_kill or type(time_since_kill) == "string" then
            if bar.chain_saver_indicator then bar.chain_saver_indicator:hide() end
            if preview then
                bar.kill_timer_text.kill_time = "Last Kill: --"
                bar.kill_timer_text:color(150, 150, 150)
                bar.kill_timer_text:show()
            else
                bar.kill_timer_text:hide()
            end
            return
        end

        if time_since_kill then
            do
                local kind = ActionTracker and ActionTracker.pointKindLabel and ActionTracker:pointKindLabel()
                bar.kill_timer_text.kill_time = kind and string.format("Last Kill (%s): %ds", kind, time_since_kill)
                                                     or string.format("Last Kill: %ds", time_since_kill)
                
                local timer_color = get_kill_timer_color and get_kill_timer_color(time_since_kill)
                if timer_color then
                    bar.kill_timer_text:color(timer_color.red, timer_color.green, timer_color.blue)
                end
                
                -- Chain saver indicator
                if bar.chain_saver_indicator and ActionTracker and ActionTracker.kill_timer then
                    local kt = ActionTracker.kill_timer
                    if kt.chain_saver_enabled and 
                       time_since_kill >= kt.chain_saver_window_start and 
                       time_since_kill <= kt.chain_saver_window_end then
                        bar.chain_saver_indicator:show()
                    else
                        bar.chain_saver_indicator:hide()
                    end
                end
            end
            
            bar.kill_timer_text:show()
        else
            bar.kill_timer_text.kill_time = "Last Kill: --"
            bar.kill_timer_text:color(150, 150, 150)
            bar.kill_timer_text:show()
            if bar.chain_saver_indicator then bar.chain_saver_indicator:hide() end
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error updating kill timer - ' .. tostring(err))
    end
end

-- Enhanced alert display system
function bars.update_alerts(bar, target_id)
    if not bar or not bar.show_alerts then return end
    
    local success, err = pcall(function()
        local current_alert = get_current_alert and get_current_alert(target_id) or nil
        
        if not current_alert then
            bars.hide_all_alerts(bar)
            return
        end
        
        -- Only show alerts for the correct target
        if not bars.should_show_alert(current_alert, target_id) then
            bars.hide_all_alerts(bar)
            return
        end
        
        -- Show alert text
        if bar.alert_text then
            bar.alert_text.alert_action = current_alert.action_name .. bars.update_cast(bar, current_alert)
            bar.alert_text:show()
        end
        
        -- Apply alert-specific styling
        bars.apply_alert_styling(bar, current_alert)
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error updating alerts - ' .. tostring(err))
    end
end

-- Countdown strip for the alert's cast. Returns the seconds to show after the name ("  2.4", "  ~2.4"
-- when it's an estimate), or '' when there's no countdown.
function bars.update_cast(bar, alert)
    local frac, left, known
    if CastTimes and alert.alert_type ~= 'interrupt' then frac, left, known = CastTimes:remaining(alert.actor_id) end
    if not bar.cast_track or not bar.cast_fill then return '' end
    if not frac then
        bar.cast_track:hide(); bar.cast_fill:hide()
        return ''
    end
    local c = BarColors.get(alert.alert_type == 'magic' and 'magic' or 'tp')
    local w = math.floor(bar.width * frac)
    bar.cast_track:show()
    bar.cast_fill:color(c.red, c.green, c.blue)
    bar.cast_fill:width(math.max(1, w))
    if w > 0 then bar.cast_fill:show() else bar.cast_fill:hide() end
    return left > 0 and ('  %s%.1f'):format(known and '' or '~', left) or ''
end

-- Check if alert should be shown for this target
function bars.should_show_alert(current_alert, target_id)
    -- Test alerts (ID 12345) only show on target bar
    if current_alert.actor_id == 12345 then
        local current_target = windower.ffxi.get_mob_by_target('t')
        return current_target and target_id == current_target.id
    end
    
    -- Real alerts only show for the specific enemy
    return current_alert.actor_id == target_id
end

-- Apply alert-specific visual styling: yellow for TP moves, purple for magic
function bars.apply_alert_styling(bar, current_alert)
    local interrupted = current_alert.alert_type == 'interrupt'
    local critical = current_alert.is_critical or current_alert.is_emphasized
    local c = BarColors.get(interrupted and 'interrupt' or current_alert.alert_type == 'magic' and 'magic' or 'tp')
    local flash = ActionTracker.alert_system.flash ~= false
    if bar.alert_text then bar.alert_text:color(c.red, c.green, c.blue) end

    if interrupted or not flash then
        -- Text only: "Interrupted!", or the flash is turned off
        if bar.alert_overlay then bar.alert_overlay:hide() end
    elseif critical then
        -- Critical alert - red overlay by default (the text keeps its TP move / magic color)
        if bar.alert_overlay then
            local r = BarColors.get('critical')
            bar.alert_overlay:color(r.red, r.green, r.blue); bar.alert_overlay:alpha(200)
            bar.alert_overlay:show()
        end
    else
        -- TP move or magic - overlay in a darker shade of the same color
        if bar.alert_overlay then
            bar.alert_overlay:color(c.red * 0.8, c.green * 0.8, c.blue * 0.8); bar.alert_overlay:alpha(150)
            bar.alert_overlay:show()
        end
    end
end

-- Hide all alert elements
function bars.hide_all_alerts(bar)
    if bar.alert_overlay then bar.alert_overlay:hide() end
    if bar.alert_text then bar.alert_text:hide() end
    if bar.cast_track then bar.cast_track:hide() end
    if bar.cast_fill then bar.cast_fill:hide() end
    if bar.critical_flash then bar.critical_flash:hide() end
end

-- Update action display with enhanced formatting
function bars.update_action(bar, action_data, debug)
    if not bar or not bar.action_text then return end
    
    local success, err = pcall(function()
        if action_data and bar.show_action then
            local action_name = action_data.ability and 
                               (action_data.ability.name or action_data.ability.en) or "Unknown"
            
            -- Yellow for TP moves, purple for magic; dangerous ones also get a warning sign
            local c = BarColors.get(action_data.kind == 'magic' and 'magic' or 'tp')
            bar.action_text:color(c.red, c.green, c.blue)
            if action_data.is_dangerous then action_name = "⚠ " .. action_name end
            
            bar.action_text.action = action_name
            bar.action_text:show()
        else
            bar.action_text:hide()
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error updating action - ' .. tostring(err))
    end
end

-- Update enmity display
function bars.update_enmity(bar, name, color)
    if not bar then return end
    
    local success, err = pcall(function()
        if name and bar.show_target then
            if color and bar.attention_arrow_image and bar.target_name_text then
                bar.attention_arrow_image:color(color.red, color.green, color.blue)
                bar.target_name_text:color(color.red, color.green, color.blue)
            end
            if bar.target_name_text then
                bar.target_name_text.pc = name
                bar.target_name_text:show()
            end
            if bar.attention_arrow_image then
                bar.attention_arrow_image:show()
            end
        else
            if bar.target_name_text then bar.target_name_text:hide() end
            if bar.attention_arrow_image then bar.attention_arrow_image:hide() end
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error updating enmity - ' .. tostring(err))
    end
end

-- Update status effect display with priority system
function bars.update_status(bar, status)
    if not bar or not bar.target_status_image or not bar.show_debuff then 
        if bar.target_status_image then bar.target_status_image:hide() end
        return 
    end
    
    local success, err = pcall(function()
        if not status then
            bar.target_status_image:hide()
            return
        end
        
        -- Priority order: Sleep > Petrify > Terror > Bind
        local status_priority = {
            {ids = {2, 19}, icon = 'sleep.png'},
            {ids = {7}, icon = 'petrified.png'},
            {ids = {28}, icon = 'terror.png'},
            {ids = {11}, icon = 'bound.png'}
        }
        
        for _, status_type in ipairs(status_priority) do
            for _, id in ipairs(status_type.ids) do
                if status[id] then
                    bar.target_status_image:path(windower.addon_path.. 'icons/' .. status_type.icon)
                    bar.target_status_image:show()
                    if bar.attention_arrow_image then bar.attention_arrow_image:hide() end
                    if bar.target_name_text then bar.target_name_text:hide() end
                    return
                end
            end
        end
        
        bar.target_status_image:hide()
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Error updating status - ' .. tostring(err))
    end
end

-- Enhanced hover detection
function bars.hover(bar, x, y)
    if not bar then return false end
    
    local success, result = pcall(function()
        local elements = {
            bar.foreground_body_image, bar.background_body_image,
            bar.left_cap_image, bar.right_cap_image,
            bar.distance_text, bar.target_indicator_image,
            bar.name_text, bar.action_text,
            bar.attention_arrow_image, bar.target_name_text,
            bar.target_status_image, bar.prediction_text,
            bar.threat_indicator_image, bar.kill_timer_text,
            bar.chain_saver_indicator, bar.alert_overlay, bar.alert_text
        }
        
        for _, element in ipairs(elements) do
            if element and element.hover and element:hover(x, y) then
                return true
            end
        end
        return false
    end)
    
    if not success then
        return false
    end
    
    return result
end

-- Performance optimization: check if update is needed
function bars.needs_update(bar, current_time)
    if not bar then return true end
    
    current_time = current_time or os.clock()
    
    if current_time - bar.last_update < UPDATE_INTERVAL then
        return false
    end
    
    bar.last_update = current_time
    return true
end

-- Batch update system for performance
function bars.add_to_batch(bar, update_func)
    if not bars.update_batch then
        bars.update_batch = {}
    end
    
    table.insert(bars.update_batch, {bar = bar, func = update_func})
end

function bars.process_batch()
    local current_time = os.clock()
    
    if current_time - bars.last_batch_update < UPDATE_INTERVAL then
        return
    end
    
    if bars.update_batch and #bars.update_batch > 0 then
        for _, update_item in ipairs(bars.update_batch) do
            local success, err = pcall(update_item.func)
            if not success then
                windower.add_to_chat(123, 'Bars: Batch update error - ' .. tostring(err))
            end
        end
        bars.update_batch = {}
    end
    
    bars.last_batch_update = current_time
end

-- Utility function for safe color application
function bars.safe_color(element, r, g, b, a)
    if not element or not element.color then return end
    
    local success, err = pcall(function()
        element:color(r or 255, g or 255, b or 255, a or 255)
    end)
    
    if not success then
        windower.add_to_chat(123, 'Bars: Color error - ' .. tostring(err))
    end
end

-- Get bar state for debugging
function bars.get_state(bar)
    if not bar then return nil end
    
    return {
        visible = bar.is_visible,
        position = {x = bar.x, y = bar.y},
        width = bar.width,
        last_update = bar.last_update,
        show_flags = {
            dist = bar.show_dist,
            target = bar.show_target,
            action = bar.show_action,
            debuff = bar.show_debuff,
            prediction = bar.show_prediction,
            kill_timer = bar.show_kill_timer,
            alerts = bar.show_alerts
        }
    }
end