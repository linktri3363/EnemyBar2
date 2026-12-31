--------------------------------------------------------------------------------------------------
-- config_ui.lua - EnemyBar2's settings window (//eb config), built on LinkUI like MacroBuilder.
--
-- Components down the left; the chosen component's settings on the right. Every change applies
-- right away and is saved. Hover a setting to see what it does on the help line at the bottom.
--   On/off:   click it (or its name)
--   Numbers:  click - or +
--   Choices, fonts, colors: click for the next one, right-click for the previous one
--
-- Anything changed here is remembered as "yours" (settings.custom_keys), and job profiles skip it
-- from then on. "Let profiles set everything again" on the General tab forgets that list.
--
-- The "EB2" button (same shape, size and font as Hub's button) opens and closes the window:
-- drag it to move it (unless locked), click it to open. //eb button, //eb button lock|unlock|reset.
--------------------------------------------------------------------------------------------------
local ui = require('linkui')

ConfigUI = {}

-- Layout (pixels, relative to the window's top-left corner)
local PAD, GAP = 8, 3
local W = 600
local ROW_H = 20
local TAB_W = 128
local TITLE_H = 22
local Y_BODY = TITLE_H + 6
local PANE_X = PAD + TAB_W + 8
local SCROLL_W = 8
local PANE_W = W - PANE_X - PAD - SCROLL_W - 4
local CTRL_W = 150
local LABEL_W = PANE_W - CTRL_W - 6
local VIS_ROWS = 17
local HELP_H = 34

local C = ui.palette({on = {255, 52, 96, 64}, off = {255, 46, 50, 60}})
local WHITE, DIM, GOLD, GREEN = ui.WHITE, ui.DIM, ui.GOLD, ui.GREEN

local function cfg() return settings.config_ui end

local FONTS = {'Arial', 'Grammara', 'Consolas', 'Tahoma', 'Verdana', 'Trebuchet MS', 'Segoe UI'}

-- Bar color presets {name, r, g, b}
local COLORS = {
    {'Red', 255, 0, 0}, {'Crimson', 200, 100, 100}, {'Orange', 255, 140, 0}, {'Gold', 230, 190, 40},
    {'Green', 0, 150, 50}, {'Lime', 100, 200, 100}, {'Teal', 40, 150, 120}, {'Cyan', 0, 180, 220},
    {'Blue', 40, 90, 220}, {'Navy', 12, 50, 101}, {'Purple', 93, 0, 255}, {'Pink', 230, 90, 180},
    {'Grey', 120, 120, 130}, {'White', 235, 235, 235},
    {'Red-orange', 255, 85, 30}, {'Yellow', 255, 225, 60}, {'Violet', 190, 120, 255}, {'Mint', 150, 255, 150},
    {'Coral', 255, 110, 60}, {'Light green', 110, 220, 110}, {'Light blue', 100, 170, 255},
    {'Light orange', 255, 150, 100}, {'Ruby', 255, 0, 100},
}

--------------------------------------------------------------------------------------------------
-- What each tab shows. Row fields:
--   t = 'bool' | 'num' | 'choice' | 'font' | 'color' | 'action'
--   k = key in the tab's settings table (tab.s), or get/set functions for anything else
--   min/max/step for numbers; zero = text shown for 0 (e.g. 'auto'); opts for choices
--   apply = 'bars' (default: rebuild bars/modules), 'tracking', 'live' (read live, just save)
--------------------------------------------------------------------------------------------------
-- Parts that can leave their bar (target, subtarget and focus target tabs)
local COUPLE_ROWS = {
    {t = 'bool', k = 'alert_coupled', label = 'Final alert on bar', help = "On: the move name and countdown sit on the bar. Off: their own spot - drag them in //eb setup."},
    {t = 'bool', k = 'sp_coupled', label = 'SP timer on bar', help = "On: the SP ability timer follows the HP%. Off: its own spot - drag it in //eb setup."},
}

local function bar_rows(extra)
    local rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Show this bar at all.'},
        {t = 'num', k = 'width', label = 'Width', min = 80, max = 1400, step = 10, help = 'Bar width in pixels.'},
        {t = 'color', k = 'color', label = 'Bar color', help = 'Color of the HP fill. Not used while "Color the bar too" is on (Target colors tab).'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the name and HP%. Click for the next font, right-click for the previous.'},
        {t = 'num', k = 'font_size', label = 'Font size', min = 6, max = 30, step = 1, help = 'Size of the name and HP% text.'},
        {t = 'bool', k = 'show_target', label = "Show who it's targeting", help = "Name of whoever the monster is attacking, at the right end of the bar."},
        {t = 'bool', k = 'show_target_icon', label = 'Target indicator icon', help = 'Small arrow icon next to the targeted name.'},
        {t = 'bool', k = 'show_dist', label = 'Distance', help = 'Distance to the monster in yalms, left of the bar.'},
        {t = 'bool', k = 'show_debuff', label = 'Status icons', help = 'Sleep / bind / petrify / terror icons on the bar.'},
        {t = 'bool', k = 'show_prediction', label = 'Death countdown', help = 'Seconds until the monster dies, worked out from how fast its HP is falling.'},
        {t = 'bool', k = 'show_kill_timer', label = 'Last kill timer', help = 'Time since your last kill (for chains).'},
        {t = 'bool', k = 'show_alerts', label = 'Final alert', help = 'Show the move name when this monster readies a TP move or starts casting. Colors and sounds: Final alert tab.'},
    }
    -- This tab's own settings, then the target extras
    for _, r in ipairs(extra or {}) do rows[#rows + 1] = r end
    for _, r in ipairs({
        {t = 'bool', k = 'show_sp', label = 'SP ability timer', help = 'Countdown after the HP% while Mighty Strikes, Hundred Fists, Perfect Dodge... is up. Ends early on Larceny.'},
        {t = 'bool', k = 'show_job', label = 'Monster job', help = 'Job of Dynamis-Divergence, Orb BCNM, Master Trial and Sinister Reign monsters, after the name.'},
        {t = 'bool', k = 'show_level', label = 'Monster level', help = "Level after the name, for monsters you've widescanned."},
        {t = 'bool', k = 'show_facing', label = 'Facing arrows', help = 'Left of the distance. 1st: is it in front of you (green). 2nd: are you behind it (green) - for Sneak/Trick Attack and avoiding front cones.'},
    }) do rows[#rows + 1] = r end
    return rows
end

local function auto_size(label, help)
    return {t = 'num', k = 'font_size', label = label or 'Font size', min = 0, max = 30, step = 1, zero = 'auto',
            help = help or 'Text size. auto (0) matches the target bar.'}
end

-- Rows for the Final alert and Target colors tabs
local function alert_bool(label, field, saved, help)
    return {t = 'bool', label = label, mark = false, help = help,
        get = function() return ActionTracker.alert_system[field] end,
        set = function(v) ActionTracker.alert_system[field] = v; settings.general[saved] = v end}
end

local function general_bool(label, key, help)
    return {t = 'bool', label = label, mark = false, help = help,
        get = function() return settings.general[key] ~= false end,
        set = function(v) settings.general[key] = v end}
end

local function test_alert(label, name, kind)
    return {t = 'action', label = label, mark = false, momentary = true, get = function() return false end,
        set = function()
            local t = windower.ffxi.get_mob_by_target('t')
            if not t then ConfigUI:message('Target something first, so there is a bar to show it on.') return end
            if not ActionTracker.alert_system.enabled then ConfigUI:message('Turn Final alert on first.') return end
            if settings.target_bar.show_alerts == false then ConfigUI:message('Final alert is off on the Target bar tab.') return end
            if kind == 'interrupt' then CastTimes.active[t.id] = nil
            else CastTimes:preview(t.id, kind == 'magic' and 'm' or 't', 4) end
            ActionTracker:triggerActionAlert(name, kind, t.id, 4)
        end,
        help = 'Shows a sample on your target bar for 4 seconds. Target anything first.'}
end

local function reset_colors(kinds)
    return {t = 'action', label = 'Default colors', mark = false, momentary = true, get = function() return false end,
        set = function()
            BarColors.reset(kinds)
            ConfigUI:message('These colors are back to the defaults.')
        end,
        help = 'Put every color on this tab back to its default.'}
end

local TABS = {
    {name = 'General', s = nil, rows = {
        {t = 'action', label = 'Setup mode (drag things)', get = function() return ConfigUI.ctx.eb.state.setup end,
         set = function(v) ConfigUI.ctx.eb.state.setup = v end, apply = 'live',
         help = 'Shows sample bars so you can drag every bar and module where you want it. Click again to finish.'},
        {t = 'bool', label = 'One-Touch Button (EB2)', mark = false,
         get = function() return cfg().show_button ~= false end,
         set = function(v) cfg().show_button = v; ConfigUI:buildButton() end, apply = 'live',
         help = 'The gold EB2 button that opens this window. Drag it anywhere; it snaps to the other One-Touch Buttons. //eb config still works without it.'},
        {t = 'bool', label = 'Lock the One-Touch Button', mark = false,
         get = function() return cfg().button_locked == true end,
         set = function(v) cfg().button_locked = v; ConfigUI:buildButton() end, apply = 'live',
         help = 'Stop the EB2 button from being dragged. Clicking it still opens this window.'},
        {t = 'bool', label = 'Switch profiles on job change', key = 'general.auto_profiles',
         get = function() return ConfigUI.ctx.profiles().auto_switch end,
         set = function(v) ConfigUI.ctx.profiles().auto_switch = v; settings.general.auto_profiles = v end, apply = 'live',
         help = 'Tank/Healer/DPS/Support layouts on job change. They never undo what you changed in this window.'},
        {t = 'bool', label = 'Kill timer', key = 'kill_timer.enabled',
         get = function() return ActionTracker.kill_timer.enabled end,
         set = function(v) ActionTracker.kill_timer.enabled = v; settings.general.kill_timer = v end, apply = 'live',
         help = 'Time since your last kill that gave points: follows Exemplar, else Capacity, else Limit, else Experience points.'},
        {t = 'bool', label = 'Chain saver', key = 'kill_timer.chain_saver_enabled',
         get = function() return ActionTracker.kill_timer.chain_saver_enabled end,
         set = function(v) ActionTracker.kill_timer.chain_saver_enabled = v; settings.general.chain_saver = v end, apply = 'live',
         help = 'Marks the chain window (26-31s after a kill) on the kill timer. Needs "Last kill timer" on the target bar.'},
        {t = 'choice', label = 'Chain saver weapon skill', key = 'kill_timer.chain_saver_ws',
         opts = function() return ConfigUI.weaponskill_options() end,
         get = function() return ActionTracker.kill_timer.chain_saver_ws or 'NONE' end,
         set = function(v) ActionTracker.kill_timer.chain_saver_ws = v; settings.general.chain_saver_ws = v end, apply = 'live',
         help = 'Used automatically in the chain window if you have 1000+ TP. NONE = just mark the window.'},
        {t = 'bool', label = 'Track alliance aggro', key = 'tracking.alliance', get = function() return settings.tracking.alliance end,
         set = function(v) settings.tracking.alliance = v end, apply = 'tracking',
         help = "Monsters attacking anyone in your alliance, not just your party."},
        {t = 'bool', label = 'Track pets', key = 'tracking.pets', get = function() return settings.tracking.pets end,
         set = function(v) settings.tracking.pets = v end, apply = 'tracking',
         help = "Monsters attacking your party's pets."},
        {t = 'bool', label = 'Track players outside party', key = 'tracking.outside', get = function() return settings.tracking.outside end,
         set = function(v) settings.tracking.outside = v end, apply = 'tracking',
         help = 'Also monsters attacking players who are not in your party or alliance.'},
        {t = 'action', label = 'Let profiles set everything again', mark = false, momentary = true,
         get = function() return false end,
         set = function() settings.custom_keys = 'none'; ConfigUI:message('Profiles can change every setting again.') end, apply = 'live',
         help = 'Forget which settings you changed here, so job profiles can change all of them again.'},
    }},
    {name = 'Target colors', s = 'bar_colors', apply = 'live', rows = {
        {t = 'bool', k = 'enabled', label = 'Color names by target type', help = "On: the name's color shows what you're looking at. Off: names show claim, as in older versions."},
        {t = 'bool', k = 'bar', label = 'Color the bar too', help = 'Also use these colors for the HP bar. Off: each bar keeps its own Bar color.'},
        {t = 'bool', k = 'claim', label = 'Show claim on enemy names', help = 'Use the three claim colors below for enemies. Off: every enemy uses the Enemies color.'},
        {t = 'color', k = 'unclaimed', label = 'Unclaimed enemies', help = 'Name color when nobody has claim.'},
        {t = 'color', k = 'claimed', label = 'Claimed by us', help = 'Name color when you, your party or your alliance has claim.'},
        {t = 'color', k = 'others', label = 'Claimed by others', help = 'Name color when someone outside your party and alliance has claim.'},
        {t = 'color', k = 'enemy', label = 'Enemies (claim off)', help = 'Name color for monsters when claim colors are off, and for the bar if it is colored too. Click for the next color, right-click for the previous one.'},
        {t = 'color', k = 'npc', label = 'NPCs', help = 'Name color for NPCs, doors and other objects.'},
        {t = 'color', k = 'player', label = 'Players', help = 'Name color for players and trusts.'},
        {t = 'color', k = 'pet', label = 'Pets', help = 'Name color for pets: avatars, wyverns, automatons, jugs, charmed pets and luopans.'},
        reset_colors({'enemy', 'npc', 'player', 'pet', 'unclaimed', 'claimed', 'others'}),
    }},
    {name = 'Final alert', s = 'bar_colors', apply = 'live', rows = {
        alert_bool('Final alert', 'enabled', 'alerts', "Show a monster's TP move or spell on its bar until it lands or is interrupted. Each bar also has its own switch on its tab."),
        {t = 'color', k = 'tp', label = 'TP move color', help = 'Color of the name when a monster readies a TP move or weapon skill.'},
        {t = 'color', k = 'sp', label = 'SP countdown color', help = 'Color of the SP ability countdown after the HP% (Mighty Strikes 27).'},
        {t = 'color', k = 'magic', label = 'Magic color', help = 'Color of the name when a monster casts a spell.'},
        {t = 'color', k = 'critical', label = 'Critical flash color', help = 'Flash behind the deadliest moves (Meteor, Death, Self-Destruct...) and the ones you emphasize.'},
        {t = 'color', k = 'interrupt', label = 'Interrupted color', help = 'Color of "Interrupted!" when a move or cast is stopped.'},
        alert_bool('Flash behind the name', 'flash', 'alert_flash', 'The colored flash around the bar. Off: just the name.'),
        {t = 'bool', label = 'SP countdown (all bars)', mark = false, apply = 'bars',
         get = function() return settings.target_bar.show_sp ~= false end,
         set = function(v) for _, b in ipairs({'target_bar', 'subtarget_bar', 'focustarget_bar', 'aggro_bar'}) do settings[b].show_sp = v end end,
         help = 'Seconds left on Mighty Strikes, Perfect Dodge and other SP abilities. Each bar also has its own switch on its tab.'},
        general_bool('Countdown bar', 'cast_bar', 'Shrinking bar above the HP bar, with seconds left, while an enemy casts or readies a TP move. ~ means an estimate.'),
        general_bool('Learn casting times', 'cast_learn', 'Time enemy spells and TP moves and remember them per enemy, so the countdown gets accurate.'),
        alert_bool('Sounds', 'sounds_enabled', 'alert_sounds', 'Sound for critical and dangerous moves by the monster you are fighting.'),
        alert_bool('Chat warnings', 'chat_enabled', 'alert_chat', 'A chat line for critical and dangerous moves by the monster you are fighting.'),
        {t = 'num', label = 'Time limit (seconds)', min = 3, max = 30, step = 1, key = 'alert.duration',
         get = function() return ActionTracker.alert_system.alert_duration end,
         set = function(v) ActionTracker.alert_system.alert_duration = v; settings.general.alert_duration = v end,
         help = 'An alert ends when the move lands or is interrupted; this is the most it can stay up.'},
        test_alert('Test a TP move', 'Bomb Toss', 'weapon_skill'),
        test_alert('Test a spell', 'Fire IV', 'magic'),
        test_alert('Test a critical spell', 'Meteor', 'magic'),
        test_alert('Test an interrupt', 'Interrupted!', 'interrupt'),
        {t = 'action', label = 'Forget learned times', mark = false, momentary = true, get = function() return false end,
         set = function() CastTimes:forget('all'); ConfigUI:message('All learned casting times were cleared.') end,
         help = 'Start learning from scratch. For one enemy: //eb cast forget <name>.'},
        reset_colors({'tp', 'sp', 'magic', 'critical', 'interrupt'}),
    }},
    {name = 'Target bar', s = 'target_bar', rows = bar_rows(COUPLE_ROWS)},
    {name = 'Subtarget bar', s = 'subtarget_bar', rows = bar_rows(COUPLE_ROWS)},
    {name = 'Focus target', s = 'focustarget_bar', rows = bar_rows(COUPLE_ROWS)},
    {name = 'Aggro list', s = 'aggro_bar', rows = bar_rows({
        {t = 'num', k = 'count', label = 'How many bars', min = 1, max = 12, step = 1, help = 'Most monsters shown in the aggro list.'},
        {t = 'bool', k = 'skip_target', label = 'Skip your target', help = "Leave out the mob you're targeting (it's already on the target bar); the list still fills with others."},
        {t = 'choice', k = 'stack_dir', label = 'Stack direction', opts = {'down', 'up'}, help = 'Which way the list grows from the first bar.'},
        {t = 'num', k = 'stack_padding', label = 'Space between bars', min = 10, max = 60, step = 1, help = 'Pixels from one aggro bar to the next.'},
    })},
    {name = 'Pet bar', s = 'pet_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = "Your pet's HP / MP / TP bar."},
        {t = 'num', k = 'width', label = 'Width', min = 80, max = 800, step = 10, help = 'Bar width in pixels.'},
        {t = 'color', k = 'color', label = 'Bar color', help = 'Color of the HP fill. Not used while "Color the bar too" is on (Target colors tab).'},
        {t = 'font', k = 'font', label = 'Font', help = "Font for the pet's name."},
        {t = 'num', k = 'font_size', label = 'Font size', min = 6, max = 30, step = 1, help = "Size of the pet's name."},
        {t = 'font', k = 'info_font', label = 'Info font', help = 'Font for the MP / TP line.'},
        {t = 'num', k = 'info_size', label = 'Info size', min = 6, max = 20, step = 1, help = 'Size of the MP / TP line.'},
    }},
    {name = 'Debuff icons', s = 'debuffs', apply = 'live', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = "Your party's debuffs on the target, as icons (their own spot, or on the target bar)."},
        {t = 'num', k = 'icon_size', label = 'Icon size', min = 10, max = 40, step = 1, help = 'Icon size in pixels.'},
        {t = 'num', k = 'spacing', label = 'Space between icons', min = 0, max = 20, step = 1, help = 'Pixels between icons.'},
        {t = 'num', k = 'max_icons', label = 'Most icons', min = 1, max = 20, step = 1, help = 'Most icons shown at once (newest first).'},
        {t = 'bool', k = 'attach', label = 'Stick to target bar', help = 'Off (default): the icons have their own spot; drag them anywhere in //eb setup. On: they sit on the target bar.'},
        {t = 'choice', k = 'anchor', label = 'Start from', opts = {'left', 'right'}, help = 'Which end the icons start from; the newest is at that end.'},
        {t = 'bool', k = 'timers', label = 'Timers', help = 'Seconds left under each icon.'},
        {t = 'font', k = 'timer_font', label = 'Timer font', help = 'Font for the timers.'},
        {t = 'num', k = 'timer_size', label = 'Timer size', min = 6, max = 16, step = 1, help = 'Size of the timers.'},
        {t = 'bool', k = 'badges', label = 'Tier badges', help = 'Small tier mark on each icon: III for Dia III, F/D for Frazzle/Distract.'},
        {t = 'bool', k = 'show_th', label = 'Treasure Hunter level', help = 'TH level on the target bar.'},
        {t = 'bool', k = 'keep_buff_after_timer', label = 'Keep after timer ends', help = "Keep an icon after its timer runs out, until the game says it wore off."},
        {t = 'bool', k = 'auto_update_enabled', label = 'Learn durations', help = 'Adjust debuff timers from how long they really last.'},
        {t = 'bool', k = 'auto_profiles_enabled', label = 'Durations per job', help = 'Keep separate learned durations for each job.'},
        {t = 'num', k = 'learn_window', label = 'Learn from last N', min = 1, max = 20, step = 1, help = 'How many recent casts the learned duration averages.'},
    }},
    {name = 'Debuff details', s = 'debuff_details', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Panel for Helix/Kaustra damage and elemental damage bonuses.'},
        {t = 'bool', k = 'show_shots', label = 'Elemental shots', help = "Show COR elemental shots in the panel."},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the panel.'},
        auto_size(),
    }},
    {name = 'pDIF', s = 'pdif_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Whether your melee hits on the target are at the pDIF cap.'},
        {t = 'num', k = 'min_samples', label = 'Hits before a verdict', min = 10, max = 80, step = 5, help = 'Normal hits collected before it gives an answer. More = steadier, slower.'},
        {t = 'bool', k = 'gs_autoswap', label = 'GearSwap PDL auto-swap', help = 'Tell GearSwap to use sets.PDL for weapon skills when fully capped (needs EB2-GearSwap.lua).'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the pDIF line.'},
        auto_size(),
    }},
    {name = 'TargetInfo', s = 'targetinfo_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = "Target's ID, hex ID and speed."},
        {t = 'bool', k = 'show_full_id', label = 'Full ID', help = 'The full mob ID.'},
        {t = 'bool', k = 'show_hex_id', label = 'Hex ID', help = 'The hex index (the ID used for NM placeholders).'},
        {t = 'bool', k = 'show_speed', label = 'Speed', help = 'Movement speed difference from normal.'},
        {t = 'bool', k = 'show_target_name', label = 'Claim / target name', help = 'Who has claim, or who it is targeting.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for TargetInfo.'},
        auto_size(),
    }},
    {name = 'Points', s = 'points_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'XP / merits / JP / EP line with per-hour rates.'},
        {t = 'choice', k = 'layout', label = 'Layout', opts = {'line', 'stack'}, help = 'One line across, or stacked rows.'},
        {t = 'bool', k = 'show_xp', label = 'XP', help = 'Experience points.'},
        {t = 'bool', k = 'show_merits', label = 'Merits', help = 'Limit points and merits.'},
        {t = 'bool', k = 'show_cp', label = 'Job points', help = 'Capacity points and job points.'},
        {t = 'bool', k = 'show_ep', label = 'Exemplar points', help = 'Exemplar points and Master Level.'},
        {t = 'bool', k = 'show_sparks', label = 'Sparks', help = 'Sparks of Eminence.'},
        {t = 'bool', k = 'show_accolades', label = 'Accolades', help = 'Unity accolades.'},
        {t = 'choice', k = 'muffins', label = 'Sortie muffins', opts = {'sortie', 'always', 'off'}, help = 'Gallimaufry tracker: only in Sortie, always, or off.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the Points line.'},
        auto_size(nil, 'Text size. auto (0) matches the target bar.'),
    }},
    {name = 'Gil', s = 'gil_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Your gil with a coin icon.'},
        {t = 'bool', k = 'masked', label = 'Hide the amount', apply = 'live', mark = false,
         set = function(v) Gil:setMasked(v) end, help = 'Coin only (for streaming). Same as clicking the coin.'},
        {t = 'choice', k = 'separator', label = 'Thousands separator', opts = {'comma', 'period', 'space', 'none'}, help = '1,234,567 / 1.234.567 / 1 234 567 / 1234567'},
        {t = 'bool', k = 'hide_key', label = 'Scroll Lock hides it', help = 'Scroll Lock hides and shows the gil display.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the amount.'},
        auto_size(nil, 'Text size. auto (0) matches the Points line.'),
    }},
    {name = 'Scoreboard', s = 'scoreboard_bar', rows = {
        {t = 'bool', k = 'show', label = 'On', help = 'The damage meter. Off = no parsing at all.'},
        {t = 'bool', k = 'hidden', label = 'Hide (keep parsing)', help = 'Keep counting damage without drawing the meter.'},
        {t = 'num', k = 'numplayers', label = 'Players shown', min = 1, max = 18, step = 1, help = 'How many players are listed.'},
        {t = 'num', k = 'width', label = 'Width', min = 150, max = 800, step = 10, help = 'Meter width in pixels.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the meter.'},
        {t = 'num', k = 'font_size', label = 'Font size', min = 6, max = 24, step = 1, help = 'Size of the meter text.'},
        {t = 'choice', k = 'box', label = 'Dark box behind', opts = {0, 10, 25, 50, 75, 100}, suffix = '%', help = 'How dark the box behind the meter is (0 = no box).'},
        {t = 'bool', k = 'box_autohide', label = 'Box hides when idle', help = 'Hide the dark box when nothing is being parsed.'},
        {t = 'bool', k = 'idle_hide', label = 'Hide when idle', help = 'Hide the meter after a while with no new damage.'},
        {t = 'num', k = 'idle_minutes', label = 'Idle minutes', min = 1, max = 10, step = 1, help = 'Minutes with no new damage before it hides.'},
        {t = 'choice', k = 'pets', label = 'Pet damage', opts = {'combine', 'owner', 'separate'}, help = 'Add pets to their owner, show owner only, or list pets on their own.'},
        {t = 'bool', k = 'compact_sc', label = 'Compact skillchains', help = 'Count skillchain damage on one line.'},
        {t = 'bool', k = 'fellow', label = 'Adventuring fellow/Trusts', help = 'Count damage from your adventuring fellow and trusts.'},
        {t = 'bool', k = 'alli_dps', label = 'Alliance DPS', help = 'Show total alliance DPS.'},
        {t = 'action', label = 'Reset the scoreboard', mark = false, momentary = true, apply = 'live',
         get = function() return false end,
         set = function() if Scoreboard then Scoreboard:resetNow(true) end; ConfigUI:message('Scoreboard reset.') end,
         help = 'Clear all damage and the DPS clock (same as //eb sb reset or the Reset button on the meter).'},
        {t = 'action', label = 'Report to party', mark = false, momentary = true, apply = 'live',
         get = function() return false end,
         set = function() if Scoreboard then Scoreboard:reportToParty() end end,
         help = 'Send the damage summary to party chat (same as the Report button on the meter).'},
        {t = 'choice', label = 'Display mode', key = 'scoreboard_bar.mode', opts = {'dps', 'acc', 'crit', 'ws', 'racc'},
         get = function() return Scoreboard and Scoreboard.cfg and Scoreboard.cfg.mode or 'dps' end,
         set = function(v) if Scoreboard then Scoreboard:setMode(v, true) end end, apply = 'live',
         help = 'What the meter shows: DPS, accuracy, crit rate, weapon skills or ranged accuracy (also the Mode button).'},
        {t = 'bool', k = 'show_button', label = 'One-Touch Button (SB)',
         help = 'Floating button that shows or hides the meter (gold = showing, dim = hidden). Drag it anywhere.'},
        {t = 'bool', k = 'reset_filters', label = 'Reset clears filters', help = 'Resetting the meter also clears any mob filters.'},
        {t = 'bool', k = 'one_per_line', label = 'One player per line', help = 'Each player on their own line.'},
    }},
    {name = 'COR rolls', s = 'rolls_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = "The Phantom Rolls you're under: number, lucky/unlucky, bonus and time left."},
        {t = 'bool', k = 'show_others', label = "Other CORs' rolls", help = "Also rolls from other CORs that land on you (shows who rolled)."},
        {t = 'bool', k = 'show_double_up', label = 'Double-Up help', help = 'For your own roll: seconds left to Double-Up and the chance it busts.'},
        {t = 'bool', k = 'show_track', label = '1-11 strip', help = 'Every number: lucky green, unlucky orange, 11 gold, yours boxed.'},
        {t = 'bool', k = 'bolter_announce', label = "Bolter's missed callout", help = "Your Bolter's Roll missed someone in your party: a /p line for each (edit it: //eb rolls bolter msg <text>)."},
        {t = 'bool', k = 'chat', label = 'Rolls in chat', help = 'A chat line per roll / Double-Up: who got it, the number, lucky/unlucky, the bonus (like RollTracker).'},
        {t = 'num', k = 'roll_plus', label = 'Your Phantom Roll +', min = 0, max = 20, step = 1, help = 'Phantom Roll+ from your gear, added to your own rolls (0 shows the listed values).'},
        {t = 'num', k = 'duration', label = 'Roll lasts (seconds)', min = 60, max = 900, step = 30, help = 'Only used until the game reports the real time left (it does for rolls on you). It also leaves the panel when the effect wears off.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the panel.'},
        auto_size(nil, 'Text size. auto (0) matches the Points line.'),
    }},
    {name = 'Procs', s = 'abyssea_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Abyssea weakness hints and procs, Voidwatch Blue/Red gauges, Vagary key to victory.'},
        {t = 'num', k = 'duration', label = 'Lines stay (seconds)', min = 10, max = 600, step = 10, help = 'How long each hint or proc line stays on screen.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the panel.'},
        auto_size(nil, 'Text size. auto (0) matches the Points line.'),
    }},
    {name = 'Odyssey', s = 'odyssey_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Segments, moglophones, amplifiers and target resistances, in Rabao and Odyssey.'},
        {t = 'bool', k = 'show_rabao', label = 'Show in Rabao', help = 'Also show it in Rabao (where the Odyssey moogle is).'},
        {t = 'bool', k = 'show_anywhere', label = 'Show everywhere', help = 'Show it in every zone.'},
        {t = 'bool', k = 'show_res', label = 'Target resistances', help = "Inside Sheol: your target's slashing / piercing / blunt resistances and weak / strong elements."},
        {t = 'bool', k = 'mog_alert', label = 'Moglophone ready alert', help = 'A chat note when your next moglophone can be picked up.'},
        {t = 'choice', k = 'layout', label = 'Panel layout', opts = {'stacked', 'line'}, help = 'stacked: heading, segments and moglophones on 3 lines. line: all on one line.'},
        {t = 'choice', k = 'res_layout', label = 'Target layout', opts = {'rows', 'list'}, help = 'rows: the target and its numbers on one line, elements on the next. list: one item per line.'},
        {t = 'bool', k = 'res_attach', label = 'Target stuck to panel', help = 'Off (default): the target part is its own box; drag it anywhere in //eb setup. On: it sits under the panel and moves with it.'},
        {t = 'bool', k = 'show_run', label = 'Show this run', help = 'Segments earned since you entered Odyssey.'},
        {t = 'bool', k = 'show_best', label = 'Show best run', help = 'Your best run so far.'},
        {t = 'bool', k = 'show_elements', label = 'Weak / strong elements', help = "Your target's weak and strong elements."},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the panel.'},
        auto_size(nil, 'Text size. auto (0) matches the Points line.'),
    }},
    {name = 'Limbus', s = 'limbus_bar', rows = {
        {t = 'bool', k = 'show', label = 'Show', help = 'Apollyon / Temenos chest tracker.'},
        {t = 'bool', k = 'show_anywhere', label = 'Show outside Limbus', help = 'Also show it outside Apollyon and Temenos.'},
        {t = 'font', k = 'font', label = 'Font', help = 'Font for the tracker.'},
        {t = 'num', k = 'font_size', label = 'Font size', min = 6, max = 20, step = 1, help = 'Size of the tracker text.'},
        {t = 'num', k = 'row_spacing', label = 'Row spacing', min = 8, max = 30, step = 1, help = 'Pixels between rows.'},
    }},
}
ConfigUI.TABS = TABS

-- NONE plus the weapon skills you have right now (and the saved one, if your weapon can't use it)
function ConfigUI.weaponskill_options()
    local list, seen = {}, {}
    local ok, ab = pcall(windower.ffxi.get_abilities)
    if ok and ab and ab.weapon_skills then
        for _, id in ipairs(ab.weapon_skills) do
            local ws = require('resources').weapon_skills[id]
            if ws and ws.en and not seen[ws.en] then list[#list + 1] = ws.en; seen[ws.en] = true end
        end
    end
    table.sort(list)
    local cur = ActionTracker and ActionTracker.kill_timer and ActionTracker.kill_timer.chain_saver_ws
    if cur and cur ~= 'NONE' and cur ~= '' and not seen[cur] then table.insert(list, 1, cur) end
    table.insert(list, 1, 'NONE')
    return list
end

--------------------------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------------------------
local state = {tab = 1, hover_row = nil, msg = nil, msg_until = 0}
ConfigUI.state = state
-- Set by enemybar2.lua: eb = EnemyBar, profiles() = ProfileManager, apply_tracking()
ConfigUI.ctx = {eb = nil, profiles = function() return {} end, apply_tracking = function() end}

local render, build

local win = ui.window{
    pos = function() return cfg().pos end,
    save = function() settings:save() end,
    width = W,
    height = function() return ConfigUI.height() end,
    font = function() return cfg().font, cfg().font_size end,
    title_h = TITLE_H,
    render = function() render() end,
    on_hover = function(id) state.hover_id = id end,
    on_wheel = function(x, y, delta) return ConfigUI.wheel(delta) end,
}
ConfigUI.win = win

local scroller = ui.scroller{
    count = function() return #TABS[state.tab].rows end,
    visible = VIS_ROWS, step = 3,
    key = function() return state.tab end,
}
ConfigUI.scroller = scroller

function ConfigUI.height()
    local body = math.max(#TABS * (ROW_H + GAP), VIS_ROWS * (ROW_H + GAP))
    return Y_BODY + body + GAP + HELP_H + PAD
end

--------------------------------------------------------------------------------------------------
-- Values
--------------------------------------------------------------------------------------------------
local function tab_settings(tab) return tab.s and settings[tab.s] or nil end

local function get_value(tab, row)
    if row.get then return row.get() end
    local s = tab_settings(tab)
    return s and s[row.k]
end

-- Remember that the player chose this setting, so job profiles leave it alone.
local function mark_custom(tab, row)
    if row.mark == false then return end
    local key = row.key or (tab.s and row.k and (tab.s .. '.' .. row.k))
    if not key then return end
    local set = ui.keyset_decode(settings.custom_keys)
    if not set[key] then
        set[key] = true
        settings.custom_keys = ui.keyset_encode(set)
    end
end

function ConfigUI.is_custom(key) return ui.keyset_decode(settings.custom_keys)[key] == true end

local function apply(tab, row)
    local how = row.apply or tab.apply or 'bars'
    settings:save()
    if how == 'tracking' then
        ConfigUI.ctx.apply_tracking()
    elseif how == 'bars' then
        ConfigUI.ctx.eb:initializeBars()   -- also rebuilds this window (on top of the new bars)
        return
    elseif how == 'live' and tab.s == 'debuffs' then
        if Debuffs then Debuffs.built_for = nil end
    end
    render()
end

local function set_value(tab, row, v)
    if row.set then row.set(v)
    else
        local s = tab_settings(tab)
        if not s then return end
        s[row.k] = v
    end
    mark_custom(tab, row)
    apply(tab, row)
end
ConfigUI.set_value = function(tab_i, row_i, v) set_value(TABS[tab_i], TABS[tab_i].rows[row_i], v) end

local function index_of(list, v)
    for i, x in ipairs(list) do if x == v or tostring(x) == tostring(v) then return i end end
    return nil
end

local function nearest_color(c)
    if type(c) ~= 'table' then return 1 end
    local best, bd = 1, math.huge
    for i, p in ipairs(COLORS) do
        local d = (p[2] - (c.red or 0)) ^ 2 + (p[3] - (c.green or 0)) ^ 2 + (p[4] - (c.blue or 0)) ^ 2
        if d < bd then best, bd = i, d end
    end
    return best, bd == 0
end

local function step(tab, row, dir)
    local v = get_value(tab, row)
    if row.t == 'bool' or row.t == 'action' then
        if row.momentary then set_value(tab, row, true) else set_value(tab, row, not v) end
    elseif row.t == 'num' then
        local n = tonumber(v) or row.min
        local nv = math.max(row.min, math.min(row.max, n + dir * (row.step or 1)))
        if nv ~= n then set_value(tab, row, nv) end
    elseif row.t == 'choice' or row.t == 'font' then
        local list = row.t == 'font' and FONTS or (type(row.opts) == 'function' and row.opts() or row.opts)
        local i = index_of(list, v)
        if not i then i = dir > 0 and 0 or 1 end
        set_value(tab, row, list[(i - 1 + dir) % #list + 1])
    elseif row.t == 'color' then
        local i, exact = nearest_color(v)
        if not exact and dir > 0 then i = i - 1 end   -- a custom color steps to the nearest preset first
        local p = COLORS[(i - 1 + dir) % #COLORS + 1]
        local alpha = type(v) == 'table' and v.alpha or 255
        set_value(tab, row, {alpha = alpha, red = p[2], green = p[3], blue = p[4]})
    end
end
ConfigUI.step = function(tab_i, row_i, dir) step(TABS[tab_i], TABS[tab_i].rows[row_i], dir) end

local function show_value(tab, row)
    local v = get_value(tab, row)
    if row.t == 'bool' then return v and (GREEN .. 'ON') or (DIM .. 'OFF') end
    if row.t == 'action' then
        if row.momentary then return GOLD .. 'Do it' end
        return v and (GREEN .. 'ON') or (DIM .. 'OFF')
    end
    if row.t == 'num' then
        if v == 0 and row.zero then return DIM .. row.zero end
        return WHITE .. tostring(v)
    end
    if row.t == 'color' then
        local i, exact = nearest_color(v)
        return WHITE .. (exact and COLORS[i][1] or 'Custom')
    end
    return WHITE .. ui.short(tostring(v) .. (row.suffix or ''), 16)
end

--------------------------------------------------------------------------------------------------
-- Building the widgets (rebuilt on open, tab change, scroll, and after the bars are rebuilt so the
-- window is drawn on top of them: Windower draws newer images/texts over older ones)
--------------------------------------------------------------------------------------------------
build = function()
    win:clear()
    if not ConfigUI.open_ then return end
    local tab = TABS[state.tab]
    local H = ConfigUI.height()

    win:add('bg', 0, 0, W, H, {color = C.window, label = false})
    win:add('title', 0, 0, W, TITLE_H, {color = C.bar, text = GOLD .. 'EnemyBar2 Settings' .. DIM .. '   drag this bar to move'})
    win:add('close', W - 24, 2, 22, TITLE_H - 4, {text = 'X', text_dy = 1, on_click = function() ConfigUI:close() end})

    for i, t in ipairs(TABS) do
        local y = Y_BODY + (i - 1) * (ROW_H + GAP)
        win:add('tab:' .. i, PAD, y, TAB_W, ROW_H, {text = t.name, data = {tab = i},
            on_click = function() state.tab = i; state.hover_row = nil; build(); render() end})
    end

    local first = scroller:get()
    for vi = 1, math.min(VIS_ROWS, #tab.rows - first) do
        local ri = first + vi
        local row = tab.rows[ri]
        local y = Y_BODY + (vi - 1) * (ROW_H + GAP)
        local d = {row = ri}
        local click = function() step(tab, row, 1) end
        local rclick = function() step(tab, row, -1) end
        local toggles = row.t == 'bool' or row.t == 'action'
        win:add('lbl:' .. ri, PANE_X, y, LABEL_W, ROW_H, {color = C.entry, text = row.label, data = d,
            on_click = toggles and click or function() end})
        local cx = PANE_X + LABEL_W + 6
        if row.t == 'num' then
            win:add('minus:' .. ri, cx, y, 26, ROW_H, {text = ' -', data = d, on_click = rclick})
            win:add('val:' .. ri, cx + 29, y, CTRL_W - 58, ROW_H, {color = C.slot, text = '', data = d, on_click = function() end})
            win:add('plus:' .. ri, cx + CTRL_W - 26, y, 26, ROW_H, {text = ' +', data = d, on_click = click})
        elseif row.t == 'color' then
            win:add('swatch:' .. ri, cx, y, 22, ROW_H, {color = C.slot, label = false, data = d, on_click = click, on_right = rclick})
            win:add('val:' .. ri, cx + 25, y, CTRL_W - 25, ROW_H, {text = '', data = d, on_click = click, on_right = rclick})
        else
            win:add('val:' .. ri, cx, y, CTRL_W, ROW_H, {text = '', data = d, on_click = click,
                on_right = (not toggles) and rclick or nil})
        end
    end

    -- Scroll bar (only when this tab has more rows than fit)
    if #tab.rows > VIS_ROWS then
        local track_h = VIS_ROWS * (ROW_H + GAP) - GAP
        local ty, th = scroller:thumb(track_h)
        win:add('track', W - PAD - SCROLL_W, Y_BODY, SCROLL_W, track_h, {color = C.track, label = false})
        win:add('thumb', W - PAD - SCROLL_W, Y_BODY + ty, SCROLL_W, th, {color = C.thumb, label = false})
    end

    win:add('help', PAD, H - PAD - HELP_H, W - 2 * PAD, HELP_H, {color = C.help, text = ''})
    win:place()
end

local function widget_row(id)
    local w = id and win:get(id)
    return w and w.data and w.data.row
end

render = function()
    if not ConfigUI.open_ then return end
    local tab = TABS[state.tab]
    for i in ipairs(TABS) do
        local w = win:get('tab:' .. i)
        if w then ui.set_color(w, i == state.tab and C.active or win:hover_color(w, C.button)) end
    end
    for ri, row in ipairs(tab.rows) do
        local val = win:get('val:' .. ri)
        if val then
            val.label:text(show_value(tab, row))
            local base = C.slot
            if row.t == 'bool' or (row.t == 'action' and not row.momentary) then
                base = get_value(tab, row) and C.on or C.off
            end
            ui.set_color(val, (row.t ~= 'num') and win:hover_color(val, base) or base)
        end
        local sw = win:get('swatch:' .. ri)
        if sw then
            local c = get_value(tab, row)
            if type(c) == 'table' then ui.set_color(sw, {255, c.red or 0, c.green or 0, c.blue or 0}) end
        end
        for _, part in ipairs({'minus:', 'plus:', 'lbl:'}) do
            local w = win:get(part .. ri)
            if w then ui.set_color(w, win:hover_color(w, part == 'lbl:' and C.entry or C.button)) end
        end
    end
    local close = win:get('close')
    if close then ui.set_color(close, win:hover_color(close, C.button)) end

    -- Help line: the hovered setting, or a recent message, or how to use the window
    local help
    local hr = widget_row(state.hover_id)
    if state.msg and os.clock() < state.msg_until then
        help = GOLD .. state.msg
    elseif hr and tab.rows[hr] then
        local row = tab.rows[hr]
        local key = row.key or (tab.s and row.k and (tab.s .. '.' .. row.k))
        local mine = key and ConfigUI.is_custom(key) and (DIM .. '  (yours: profiles leave it alone)') or ''
        help = WHITE .. (row.help or row.label) .. mine
    else
        help = DIM .. 'Click a setting to change it. Choices, fonts and colors: click = next, right-click = previous. Mouse wheel scrolls.'
    end
    win:set_text('help', ui.wrap(help, ui.chars(W - 2 * PAD, cfg().font_size), 2))
    win:apply_visibility()
end

--------------------------------------------------------------------------------------------------
-- Public
--------------------------------------------------------------------------------------------------
function ConfigUI:message(s) state.msg = s; state.msg_until = os.clock() + 4 end

function ConfigUI.wheel(delta)
    local tab = TABS[state.tab]
    if #tab.rows <= VIS_ROWS then return true end
    local before = scroller:get()
    scroller:wheel(delta)
    if scroller:get() ~= before then build(); render() end
    return true
end

function ConfigUI:isOpen() return self.open_ == true end

-- Keep the window reachable: if it was dragged off-screen (or the resolution changed), pull it back.
local function clamp_on_screen()
    local p = cfg().pos
    local ws = windower.get_windower_settings and windower.get_windower_settings() or {}
    local sw, sh = ws.ui_x_res or 1920, ws.ui_y_res or 1080
    local nx = math.max(0, math.min(tonumber(p.x) or 0, sw - W))
    local ny = math.max(0, math.min(tonumber(p.y) or 0, sh - TITLE_H))
    if nx ~= p.x or ny ~= p.y then cfg().pos = {x = nx, y = ny}; settings:save() end
end

function ConfigUI:open()
    clamp_on_screen()
    self.open_ = true
    win:open()
    build()
    render()
end

function ConfigUI:close()
    self.open_ = false
    win:close()
    win:clear()
end

function ConfigUI:toggle() if self.open_ then self:close() else self:open() end end

-- After EnemyBar:initializeBars(): recreate the button and window so they draw over the new bars.
function ConfigUI:rebuild()
    self:buildButton()
    if not self.open_ then return end
    build()
    render()
end

--------------------------------------------------------------------------------------------------
-- The "EB2" button: the same shape, size, colors and font as Hub's "Hub" button.
-- Drag it to move it (unless locked); a click (less than 3 pixels of movement) opens the window.
--------------------------------------------------------------------------------------------------
local BW, BH = ui.BUTTON_W, ui.BUTTON_H   -- the size every launcher button shares (LinkUI)
local DOCK_NAME = 'EB2'
local press_pos
local button
button = ui.window{
    pos = function() return cfg().button end,
    width = BW, height = BH,
    font = function() return 'Consolas', 10 end,
    title_h = BH,
    render = function()
        local b = button:get('b')
        if b then button:set_color(b, ConfigUI.button_hover and C.hover or C.bar) end
    end,
    on_moved = function()
        local p = cfg().button
        if press_pos and math.abs(p.x - press_pos.x) < 3 and math.abs(p.y - press_pos.y) < 3 then
            p.x, p.y = press_pos.x, press_pos.y   -- a click, not a drag
            button:place()
            ConfigUI:toggle()
        else
            -- snap flush to a nearby Hub/SB/Trust/DI button (LinkUI's button dock)
            p.x, p.y = ui.dock.snap(DOCK_NAME, p.x, p.y, BW, BH)
            button:place()
            ui.dock.set(DOCK_NAME, p.x, p.y, BW, BH)
            settings:save()
        end
    end,
}
ConfigUI.button = button

-- Starting spot: just right of Hub's default button (bottom-left, above the compass). The row is
-- Hub 110, EB2 160, SB 210, Trust 260, DI 310 (46 wide, 4 apart).
function ConfigUI.default_button_pos()
    local ws = windower.get_windower_settings and windower.get_windower_settings() or {}
    return {x = 160, y = math.max(100, (ws.ui_y_res or 1080) - 340)}
end

function ConfigUI:buildButton()
    button:clear()
    local c = settings and settings.config_ui
    if not c then return end
    if not c.button or not c.button.x or c.button.x < -5000 then c.button = ConfigUI.default_button_pos() end
    -- the old default (x 154, 40 wide) would now overlap Hub's wider button: move it to the new one
    if c.button.x == 154 and c.button.y == ConfigUI.default_button_pos().y then c.button = ConfigUI.default_button_pos(); settings:save() end
    if c.show_button == false then button:close(); ui.dock.set(DOCK_NAME); return end
    local info = windower.ffxi.get_info()
    if not (info and info.logged_in) then button:close(); ui.dock.set(DOCK_NAME); return end
    button:add('b', 0, 0, BW, BH, {color = C.bar, text = GOLD .. 'EB2', center = true,
        on_click = c.button_locked and function() ConfigUI:toggle() end or nil})
    button:open()
    button:apply_visibility()
    ui.dock.set(DOCK_NAME, c.button.x, c.button.y, BW, BH)
end

function ConfigUI:hideButton() button:close(); ui.dock.set(DOCK_NAME) end

function ConfigUI:buttonCommand(args)
    local c = cfg()
    local sub = (args[1] or ''):lower()
    local function say(m) windower.add_to_chat(207, 'EnemyBar: ' .. m) end
    if sub == 'lock' or sub == 'unlock' then
        c.button_locked = (sub == 'lock')
        say('EB2 button ' .. (c.button_locked and 'locked (click opens the settings).' or 'unlocked (drag to move, click to open).'))
    elseif sub == 'reset' then
        c.button = ConfigUI.default_button_pos()
        say('EB2 button moved back to its starting spot.')
    else
        c.show_button = c.show_button == false
        say('EB2 button ' .. (c.show_button and 'shown.' or 'hidden. //eb config still opens the settings; //eb button brings it back.'))
    end
    settings:save()
    self:buildButton()
    self:refresh()
end

-- Feed Windower mouse events here first. Returns true when the button or window used the event.
function ConfigUI:mouse(kind, x, y, delta)
    if kind == 1 and cfg().button then press_pos = {x = cfg().button.x, y = cfg().button.y} end
    -- Hover highlight. (LinkUI only tracks hover over widgets with a click action, and an unlocked
    -- button has none - dragging handles it - so check the button's area here.)
    if kind == 0 then
        local over = button:is_open() and button:inside(x, y) or false
        if over ~= (self.button_hover or false) then
            self.button_hover = over
            local b = button:get('b')
            if b then button:set_color(b, over and C.hover or C.bar) end
        end
    end
    if button:mouse(kind, x, y, delta) then return true end
    if not self.open_ then return false end
    return win:mouse(kind, x, y, delta) == true
end

function ConfigUI:refresh() if self.open_ then render() end end

return ConfigUI
