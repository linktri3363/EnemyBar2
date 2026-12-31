--[[
Enhanced EnemyBar2 with HP Prediction, Smart Filtering, Profile System, and Kill Timer
See README.md ("Version History") for what changed in each version
--]]

_addon.name = 'enemybar2'
_addon.author = 'Mmckee, Akaden, Twisted, Linktri, Claude'
_addon.version = '2.26.4'
_addon.language = 'English'
_addon.commands = {'enemybar','eb'}

-- External dependencies
local config = require('config')
local images = require('images')
local texts = require('texts')
local table = require('table')
local packets = require('packets')

-- Internal modules
require('barcolors')
require('bars')
require('actionTracking')
require('limbus')
require('odyssey')
require('targetextras')
require('rolls')
require('abyssea')
require('casttimes')
require('targetinfo')
require('pdif')
require('petbar')
require('debuffs')
require('points')
require('gil')
require('scoreboard')
require('config_ui')

-- Aggro tracking scope. Loaded from settings.tracking (see defaults below)
-- and applied by cachePartyMembers / scanClaimedMobs / the threat score.
--   alliance: include alliance parties 2 and 3
--   pets:     include party members' pets
--   outside:  include mobs on players outside your party/alliance
local tracking_settings = {alliance = true, pets = true, outside = false}

-- Constants
local UPDATE_INTERVAL = 0.1  -- 10 FPS instead of 60+
local CACHE_DURATION = 0.5   -- Player position cache duration
local MAX_DISTANCE = 50      -- Maximum aggro distance
local MIN_THREAT_SCORE = 0.1 -- Minimum threat to display
local CLEANUP_INTERVAL = 150 -- Frames between cleanup (2 seconds at 75fps)

-- Core state management
local EnemyBar = {
    player_id = nil,
    party_members = {},
    state = {
        setup = false,
        focustarget = nil,
        in_cs = false,
        last_update = 0,
        last_claim_scan = 0,
        cleanup_counter = 0
    },
    cache = {
        player_pos = nil,
        player_pos_time = 0
    },
    bars = {
        target = nil,
        subtarget = nil,
        focustarget = nil,
        aggro = {}
    }
}

-- Profile Management System
local ProfileManager = {
    current_profile = nil,
    auto_switch = true,
    profiles = {}
}

-- Initialize job-specific profiles
function ProfileManager:initializeProfiles()
    self.profiles = {
        tank = {
            name = "Tank",
            jobs = {'PLD', 'NIN', 'RUN'},
            description = "Optimized for threat management and party protection",
            settings = {
                target_bar = {
                    show_target = true,
                    show_debuff = true,
                    show_dist = true,
                    show_prediction = true,
                    show_kill_timer = false,
                    width = 600,
                    font_size = 12
                },
                aggro_bar = {
                    count = 8,
                    show_target = true,
                    show_debuff = true,
                    show_dist = true,
                    show_prediction = true,
                    show_kill_timer = false,
                    stack_dir = 'down'
                },
                subtarget_bar = {
                    show_kill_timer = false
                },
                focustarget_bar = {
                    show_target = true,
                    show_debuff = true,
                    show_prediction = true,
                    show_kill_timer = false
                },
                kill_timer = {
                    enabled = true,
                    chain_saver_enabled = false,
                    chain_saver_ws = "NONE"
                }
            }
        },
        
        healer = {
            name = "Healer",
            jobs = {'WHM', 'RDM', 'SCH', 'GEO'},
            description = "Focused on party safety and dangerous enemy actions",
            settings = {
                target_bar = {
                    show_target = true,
                    show_debuff = false,
                    show_dist = true,
                    show_prediction = true,
                    show_kill_timer = true
                },
                aggro_bar = {
                    count = 4,
                    show_target = true,
                    show_debuff = false,
                    show_prediction = true,
                    show_kill_timer = false
                },
                subtarget_bar = {
                    show_kill_timer = false
                },
                kill_timer = {
                    enabled = true,
                    chain_saver_enabled = false,
                    chain_saver_ws = "NONE"
                }
            }
        },
        
        dps = {
            name = "DPS",
            jobs = {'WAR', 'MNK', 'THF', 'DRK', 'BST', 'RNG', 'SAM', 'DRG', 'BLM', 'SMN', 'BLU', 'PUP', 'DNC'},
            description = "Optimized for target efficiency and damage dealing",
            settings = {
                target_bar = {
                    show_target = false,
                    show_debuff = true,
                    show_dist = false,
                    show_prediction = true,
                    show_kill_timer = true,
                    width = 800
                },
                aggro_bar = {
                    count = 6,
                    show_target = false,
                    show_debuff = true,
                    show_prediction = true,
                    show_kill_timer = false
                },
                subtarget_bar = {
                    show_debuff = true,
                    show_prediction = true,
                    show_kill_timer = false
                },
                kill_timer = {
                    enabled = true,
                    chain_saver_enabled = true,
                    chain_saver_ws = "NONE"
                }
            }
        },
        
        support = {
            name = "Support",
            jobs = {'BRD', 'COR', 'GEO', 'RDM'},
            description = "Maximum battlefield awareness for support roles",
            settings = {
                target_bar = {
                    show_target = true,
                    show_debuff = true,
                    show_dist = true,
                    show_prediction = true,
                    show_kill_timer = true,
                },
                aggro_bar = {
                    count = 10,
                    show_target = true,
                    show_debuff = true,
                    show_dist = true,
                    show_prediction = true,
                    show_kill_timer = false
                },
                subtarget_bar = {
                    show_target = true,
                    show_prediction = true,
                    show_kill_timer = false
                },
                kill_timer = {
                    enabled = true,
                    chain_saver_enabled = false,
                    chain_saver_ws = "NONE"
                }
            }
        }
    }
end

-- Optimized distance calculation with caching
function EnemyBar:getDistanceOptimized(target)
    if not target or not target.x or not target.y then 
        return 999
    end
    
    local current_time = os.clock()
    
    -- Update cached player position periodically
    if not self.cache.player_pos or current_time - self.cache.player_pos_time > CACHE_DURATION then
        local player = windower.ffxi.get_mob_by_target('me')
        if player and player.x and player.y then
            self.cache.player_pos = {x = player.x, y = player.y}
            self.cache.player_pos_time = current_time
        else
            return 999
        end
    end
    
    local dx = self.cache.player_pos.x - target.x
    local dy = self.cache.player_pos.y - target.y
    return math.sqrt(dx*dx + dy*dy)
end

-- Initialize all bars with error handling
function EnemyBar:initializeBars()
    local success, err = pcall(function()
        -- Destroy existing bars
        if self.bars.target then 
            bars.destroy(self.bars.target) 
            self.bars.target = nil
        end
        if self.bars.subtarget then 
            bars.destroy(self.bars.subtarget)
            self.bars.subtarget = nil 
        end
        if self.bars.focustarget then 
            bars.destroy(self.bars.focustarget) 
            self.bars.focustarget = nil
        end
        if self.bars.aggro then
            for i, bar in ipairs(self.bars.aggro) do
                bars.destroy(bar)
            end
        end

        -- Create new bars
        self.bars.target = bars.new(settings.target_bar)
        self.bars.subtarget = bars.new(settings.subtarget_bar)
        self.bars.focustarget = bars.new(settings.focustarget_bar)
        
        local y = settings.aggro_bar.pos.y
        self.bars.aggro = {}
        for i = 1, settings.aggro_bar.count do
            self.bars.aggro[i] = bars.new(settings.aggro_bar)
            bars.move(self.bars.aggro[i], settings.aggro_bar.pos.x, y)
            if settings.aggro_bar.stack_dir == 'down' then
                y = y + settings.aggro_bar.stack_padding
            elseif settings.aggro_bar.stack_dir == 'up' then
                y = y - settings.aggro_bar.stack_padding
            end
        end

        -- Text modules (limbus.lua, targetinfo.lua)
        Limbus:initialize(settings.limbus_bar)
        Odyssey:initialize(settings.odyssey_bar)
        Rolls:initialize(settings.rolls_bar)
        Abyssea:initialize(settings.abyssea_bar)
        TargetInfo:initialize(settings.targetinfo_bar)
        Pdif:initialize(settings.pdif_bar)
        Pet:initialize(settings.pet_bar)
        Points:initialize(settings.points_bar)
        Gil:initialize(settings.gil_bar)
        Scoreboard:initialize(settings.scoreboard_bar)

        -- Windower draws images/texts in creation order, newest on top. The bars
        -- were just recreated (profile switch on job change, bar setting change,
        -- settings reload), so they now cover the older debuff icons and timers.
        -- Clearing built_for makes debuffs.lua rebuild them on its next update,
        -- putting them back on top of the bar.
        if Debuffs then Debuffs.built_for = nil end
        if DebuffDetails then DebuffDetails.built_for = nil end

        -- Same reason: recreate the settings window (if open) so it stays above the new bars
        if ConfigUI then ConfigUI:rebuild() end
    end)
    
    if not success then
        windower.add_to_chat(123, 'EnemyBar: Error initializing bars - ' .. tostring(err))
    end
end

-- Safe bar update with error handling
function EnemyBar:updateBarSafe(bar, target, show, threat_data)
    if not bar then return end
    
    local success, err = pcall(function()
        self:updateBar(bar, target, show, threat_data)
    end)
    
    if not success then
        windower.add_to_chat(123, 'EnemyBar: Bar update error - ' .. tostring(err))
    end
end

-- Main bar update logic
function EnemyBar:updateBar(bar, target, show, threat_data)
    if self.state.setup then
        self:updateDemoBar(bar, show)
    else
        self:updateLiveBar(bar, target, show, threat_data)
    end
end

-- Demo mode bar updates
function EnemyBar:updateDemoBar(bar, show)
    if show then
        bars.show(bar)
        if bar == self.bars.target then 
            bars.update_target(bar, "Target Name", 79, 12.1, 1, 15.3, 2.1)
        elseif bar == self.bars.subtarget then 
            bars.update_target(bar, "Subtarget Name", 53, 11.4, 2, 8.7, 1.2)
        elseif bar == self.bars.focustarget then 
            bars.update_target(bar, "Focus Target Name", 36, 8.6, 1, 22.1, 1.8)
        else 
            bars.update_target(bar, "Aggro Target Name", 47, 6.6, 1, 5.2, 3.1) 
        end
        bars.update_extras(bar, nil, true)
        -- Samples: target = enemy, subtarget = NPC, focus = player; magic on the target, a TP move on the rest
        bars.set_fill_color(bar, BarColors.fillKind(bar == self.bars.subtarget and 'npc'
            or bar == self.bars.focustarget and 'player' or 'enemy'))
        bars.update_enmity(bar, "Party Member", {red=102, green=255, blue=255})
        bars.update_status(bar, {})
        bars.set_name_color(bar, BarColors.get(bar == self.bars.subtarget and 'npc'
            or bar == self.bars.focustarget and 'player' or 'enemy'))
        bars.update_kill_timer(bar, true)
        bars.update_alerts(bar, 12345)
        bars.alert_sample(bar)
    else
        bars.hide(bar)
    end
end

-- Live mode bar updates
function EnemyBar:updateLiveBar(bar, target, show, threat_data)
    -- valid_target == false means the mob despawned (fled / fetter removed);
    -- its stale entry keeps the last HP%, so hide on that too. Only the
    -- valid_target flag is checked here (not hpp), so 0% bars behave as before.
    if not target or not target.name or not target.hpp or not show or self.state.in_cs
       or target.valid_target == false then
        bars.hide(bar)
        return
    end
    
    bars.set_fill_color(bar, BarColors.fill(target))
    bars.show(bar)

    local dist = self:getDistanceOptimized(target)
    local death_prediction = ActionTracker:getDeathPrediction(target.id)
    local threat_score = threat_data and threat_data.threat_score or nil

    local target_type = self:getTargetType(target)
    
    -- Safety check for hpp
    local hpp = math.max(0, math.min(100, target.hpp or 0))
    
    bars.update_target(bar, target.name, hpp, dist, target_type, death_prediction, threat_score)
    bars.update_extras(bar, target)


    local enmity_data = self:getEnmityData(target)
    bars.update_enmity(bar, enmity_data.name, enmity_data.color)

    bars.update_status(bar, ActionTracker:getTrackedDebuff(target.id))
    bars.set_name_color(bar, self:getTintByTarget(target))
    
    bars.update_kill_timer(bar)
    if target then
        bars.update_alerts(bar, target.id)
    end
end

-- Get target type (1=target, 2=subtarget, nil=other)
function EnemyBar:getTargetType(target)
    local t = windower.ffxi.get_mob_by_target('t')
    local st = windower.ffxi.get_mob_by_target('st')
    
    if t and t.id == target.id then 
        return 1
    elseif st and st.id == target.id then
        return 2
    end
    return nil
end

-- Get enmity display data
function EnemyBar:getEnmityData(target)
    local enmity_target = ActionTracker:getTrackedEnmity(target.id)
    
    if enmity_target and enmity_target.pc then
        local pc = windower.ffxi.get_mob_by_id(enmity_target.pc)
        if pc then
            return {name = pc.name, color = self:getTintByTarget(pc)}
        end
    elseif not target.is_npc then
        local target_target = windower.ffxi.get_mob_by_index(target.target_index)
        if target_target then
            return {name = target_target.name, color = self:getTintByTarget(target_target)}
        end
    end
    
    return {name = nil, color = nil}
end

-- Update aggro bars with smart filtering
function EnemyBar:updateAggroBars(show)
    if self.state.setup then
        for i = 1, #self.bars.aggro do
            self:updateBarSafe(self.bars.aggro[i], nil, show)
        end
    else
        local filter_settings = self:getContextAppropriateFilter()
        -- Your current target already has the target bar: leave it out of the list (ask for one extra so
        -- the list still fills)
        local skip_id
        if settings.aggro_bar.skip_target ~= false then
            local t = windower.ffxi.get_mob_by_target('t')
            skip_id = t and t.id
        end
        local smart_aggro = ActionTracker:getSmartAggroList(settings.aggro_bar.count + (skip_id and 1 or 0), filter_settings, self.party_members)

        local bar_index = 1
        if show and not self.state.in_cs then
            for i, threat_data in ipairs(smart_aggro or {}) do
                if bar_index > settings.aggro_bar.count then
                    break
                end
                local bar = self.bars.aggro[bar_index]
                if bar and threat_data.mob_id and threat_data.mob_id ~= skip_id then
                    local target = windower.ffxi.get_mob_by_id(threat_data.mob_id)
                    self:updateBarSafe(bar, target, show, threat_data)
                    bar_index = bar_index + 1
                end
            end
        end
        
        -- Hide unused bars
        for i = bar_index, #self.bars.aggro do
            local bar = self.bars.aggro[i]
            if bar then
                bars.hide(bar)
            end
        end
    end
end

-- Enhanced claim checking
function EnemyBar:checkClaim(claim_id)
    if not claim_id then return 0 end
    
    if self.player_id == claim_id then
        return 1
    else
        local member_data, party_num = self:isPartyMemberOrPet(claim_id)
        if member_data and party_num == 1 then
            return 2
        elseif member_data and party_num and party_num > 1 then
            return 3
        end
    end
    return 0
end

-- Get color tint for target based on status
function EnemyBar:getTintByTarget(target)
    if not target then
        return {red=255, green=255, blue=255}
    end
    
    local hpp = target.hpp or 0
    local claim_id = target.claim_id or 0
    local claim_status = self:checkClaim(claim_id)
    
    if hpp == 0 then
        return {red=155, green=155, blue=155}
    end

    -- Color by target type (barcolors.lua); nil = show claim, below
    local type_color = BarColors.name(target)
    if type_color then return type_color end

    if claim_status == 1 or claim_status == 2 then
        return {red=255, green=130, blue=130}
    elseif claim_status == 3 then
        return {red=255, green=142, blue=205}
    elseif self:isPartyMemberOrPet(target.id) and target.id ~= self.player_id then
        return {red=102, green=255, blue=255}
    elseif not target.is_npc then
        return {red=255, green=255, blue=255}
    elseif target.spawn_type == 2 or target.spawn_type == 34 then
        return {red=150, green=225, blue=150}
    elseif claim_id == 0 then
        return {red=230, green=230, blue=138} 
    elseif claim_id ~= 0 then
        return {red=153, green=102, blue=255}
    end    
    return {red=255, green=255, blue=255}
end

-- Check if mob is party member or pet - FIXED VERSION
function EnemyBar:isPartyMemberOrPet(mob_id)
    if not mob_id then return false end
    
    if mob_id == self.player_id then return true, 1 end

    -- Check if it's an NPC first
    if ActionTracker:isNPC(mob_id) then return false end

    -- Check our cached party members
    if self.party_members[mob_id] then
        local member_info = self.party_members[mob_id]
        return member_info, member_info.party or 1
    end

    return false
end

-- Handle party packet updates
function EnemyBar:handlePartyPackets(id, data)
    if id == 0x0DD then
        self:cachePartyMembers()
    elseif id == 0x067 then
        local p = packets.parse('incoming', data)
        if tracking_settings.pets and p['Owner Index'] > 0 then
            local owner = windower.ffxi.get_mob_by_index(p['Owner Index'])
            if owner and self:isPartyMemberOrPet(owner.id) then
                self.party_members[p['Pet ID']] = {is_pet = true, owner = owner.id}
            end
        end
    end
end

-- Cache party member information
function EnemyBar:cachePartyMembers()
    self.party_members = {}
    local party = windower.ffxi.get_party()
    if not party then return end
    
    for i = 0, (party.party1_count or 0) - 1 do
        self:cachePartyMember(party['p'..i], 1)            
    end
    if tracking_settings.alliance then
        for i = 0, (party.party2_count or 0) - 1 do
            self:cachePartyMember(party['a1'..i], 2)            
        end
        for i = 0, (party.party3_count or 0) - 1 do
            self:cachePartyMember(party['a2'..i], 3)            
        end
    end
end

-- Cache individual party member
function EnemyBar:cachePartyMember(member, party_number)
    if member and member.mob then
        self.party_members[member.mob.id] = {is_pc = true, party = party_number}
        if tracking_settings.pets and member.mob.pet_index then
            local pet = windower.ffxi.get_mob_by_index(member.mob.pet_index)
            if pet then
                self.party_members[pet.id] = {is_pet = true, owner = member.mob.id, party = party_number}
            end
        end
    end
end

-- Scan mob array for mobs that are a threat to the player or party.
-- Supplements packet-driven enmity tracking for mobs that are purely
-- meleeing without using abilities (which generate no 0x028 packets).
-- Catches two cases:
--   1. Mobs with claim_id matching the player or a party member (normal claim)
--   2. Mobs with no claim but actively targeting the player or a party member
--      (e.g. linked mobs, mobs engaged before the addon loaded)
-- Throttled to run at most once every 0.5 seconds.
local CLAIM_SCAN_INTERVAL = 0.5

function EnemyBar:scanClaimedMobs()
    local current_time = os.clock()
    if current_time - self.state.last_claim_scan < CLAIM_SCAN_INTERVAL then return end
    self.state.last_claim_scan = current_time

    if not self.player_id then return end

    -- Build a set of party member mob indexes for target_index comparison
    local party_indexes = {}
    local player_mob = windower.ffxi.get_mob_by_target('me')
    if player_mob then
        party_indexes[player_mob.index] = self.player_id
    end
    for member_id, _ in pairs(self.party_members) do
        local member_mob = windower.ffxi.get_mob_by_id(member_id)
        if member_mob then
            party_indexes[member_mob.index] = member_id
        end
    end

    local success, err = pcall(function()
        for _, mob in pairs(windower.ffxi.get_mob_array()) do
            -- isMobActive excludes despawned mobs, which keep their old
            -- claim_id and would otherwise be re-injected/refreshed forever.
            if mob and mob.id and ActionTracker:isMobActive(mob)
            and mob.is_npc and not mob.charmed then

                local aggressor_pc = nil

                -- Case 1: mob is claimed by player or party member
                if mob.claim_id and mob.claim_id ~= 0 then
                    if mob.claim_id == self.player_id or self.party_members[mob.claim_id]
                    or tracking_settings.outside then
                        aggressor_pc = mob.claim_id
                    end
                end

                -- Case 2: mob is actively targeting player or party member
                -- (catches unclaimed links and mobs engaged before addon load)
                if not aggressor_pc and mob.target_index and mob.target_index ~= 0 then
                    aggressor_pc = party_indexes[mob.target_index]
                end

                if aggressor_pc then
                    if not ActionTracker.tracked_enmity[mob.id] then
                        -- New entry — inject it
                        ActionTracker.tracked_enmity[mob.id] = {
                            mob = mob.id,
                            pc = aggressor_pc,
                            time = os.time()
                        }
                    else
                        -- Existing entry — refresh timestamp so it doesn't age out
                        -- while the mob is still actively threatening us.
                        -- Preserve pc from packet-driven data if present.
                        ActionTracker.tracked_enmity[mob.id].time = os.time()
                    end
                end
            end
        end
    end)

    if not success then
        windower.add_to_chat(123, 'EnemyBar: scanClaimedMobs error - ' .. tostring(err))
    end
end


-- Get context-appropriate filtering settings
function EnemyBar:getContextAppropriateFilter()
    local player = windower.ffxi.get_player()
    if not player then return {} end
    
    local in_combat = player.in_combat or false
    local low_hp = (player.hpp or 100) < 25
    
    local filter_settings = {
        max_distance = MAX_DISTANCE,
        min_threat = MIN_THREAT_SCORE,
        show_debuffed = true
    }
    
    if low_hp then
        filter_settings.min_threat = 0.5
        filter_settings.max_distance = 25
    end
    
    if not in_combat then
        filter_settings.show_debuffed = false
        filter_settings.min_threat = 0.3
    end
    
    return filter_settings
end

-- Profile management functions
function ProfileManager:updateProfile()
    if not self.auto_switch then return end
    
    local player = windower.ffxi.get_player()
    if not player or not player.main_job then return end
    
    local main_job = player.main_job
    local new_profile = nil
    
    for profile_name, profile_data in pairs(self.profiles) do
        if profile_data.jobs then
            for _, job in ipairs(profile_data.jobs) do
                if job == main_job then
                    new_profile = profile_name
                    break
                end
            end
        end
        if new_profile then break end
    end
    
    if not new_profile then
        new_profile = 'dps'
    end
    
    if new_profile ~= self.current_profile then
        self:applyProfile(new_profile)
    end
end

function ProfileManager:applyProfile(profile_name)
    local profile = self.profiles[profile_name]
    if not profile then return end
    
    -- Merge profile settings with current settings. Settings the player changed in the
    -- //eb config window are theirs (settings.custom_keys) and are never overridden.
    local custom = {}
    for key in tostring(settings.custom_keys or ''):gmatch('[^|]+') do custom[key] = true end
    for bar_type, bar_settings in pairs(profile.settings) do
        if settings[bar_type] then
            for setting, value in pairs(bar_settings) do
                -- Never override whether a bar is shown: that's the player's
                -- choice (//eb set show <bar> on/off) and must survive job changes
                if setting ~= 'show' and not custom[bar_type .. '.' .. setting] then
                    -- Copy tables: sharing them lets a settings reload write into the profile itself
                    settings[bar_type][setting] = type(value) == 'table' and table.copy(value) or value
                end
            end
        end
    end
    
    -- Apply kill timer settings
    if profile.settings.kill_timer then
        for setting, value in pairs(profile.settings.kill_timer) do
            if not custom['kill_timer.' .. setting] then
                ActionTracker.kill_timer[setting] = value
            end
        end
    end
    
    self.current_profile = profile_name
    settings:save()
    EnemyBar:initializeBars()
    
    windower.add_to_chat(207, 'EnemyBar: Applied ' .. profile.name .. ' profile (' .. (profile.description or 'No description') .. ')')
end

-- Command handlers
local CommandHandlers = {}

function CommandHandlers.handleProfile(args)
    if args[1] == 'list' then
        windower.add_to_chat(207, 'Available profiles:')
        for name, profile in pairs(ProfileManager.profiles) do
            local current = ProfileManager.current_profile == name and " (CURRENT)" or ""
            windower.add_to_chat(207, '  ' .. name .. ' - ' .. profile.name .. current)
            if profile.description then
                windower.add_to_chat(207, '    ' .. profile.description)
            end
        end
    elseif args[1] == 'auto' then
        if args[2] then
            ProfileManager.auto_switch = EnemyBar:normalizeBoolean(args[2])
        else
            ProfileManager.auto_switch = not ProfileManager.auto_switch
        end
        settings.general.auto_profiles = ProfileManager.auto_switch
        settings:save()
        windower.add_to_chat(207, 'Auto profile switching: ' .. (ProfileManager.auto_switch and 'ON' or 'OFF'))
    elseif ProfileManager.profiles[args[1]] then
        ProfileManager:applyProfile(args[1])
    else
        windower.add_to_chat(123, 'Unknown profile: ' .. (args[1] or 'nil'))
        windower.add_to_chat(207, 'Use "//eb profile list" to see available profiles')
    end
end

function CommandHandlers.handleKillTimer(args)
    ActionTracker:handleKillTimerCommand(args)
end

function CommandHandlers.handleAlert(args)
    ActionTracker:handleAlertCommand(args)
end

-- Main command handler
function EnemyBar:handleCommand(c, ...)
    if not c then return end
    local args = {...}
    c = c:lower()
    
    local success, err = pcall(function()
        if c == 'alert' or c == 'alerts' or c == 'fa' then
            CommandHandlers.handleAlert(args)
        elseif c == 'profile' or c == 'p' then
            CommandHandlers.handleProfile(args)
        elseif c == 'killtimer' or c == 'kt' or c == 'kill' then
            CommandHandlers.handleKillTimer(args)
        elseif c == 'set' or c == 's' then
            self:handleSetCommand(args)
        elseif c == 'focustarget' or c == 'ft' or c == 'f' then
            self:handleFocusTargetCommand(args)
        elseif c == 'demo' or c == 'setup' or c == 'debug' or c == 'test' then
            self:handleDemoCommand(args)
        elseif c == 'scan' then
            self:handleScanDebug()
        elseif c == 'help' or c == 'h' or c == 'man' or c == 'manual' then
            self:showHelp()
        elseif c == 'tracking' or c == 'track' then
            self:handleTrackingCommand(args)
        elseif c == 'colors' or c == 'color' or c == 'colours' or c == 'colour' then
            BarColors:handleCommand(args)
        elseif c == 'cast' or c == 'casts' or c == 'casttimes' then
            CastTimes:handleCommand(args)
        elseif c == 'pet' then
            Pet:handleCommand(args)
        elseif c == 'pw' or c == 'points' or c == 'pointwatch' or c == 'muffins' then
            if c == 'muffins' then table.insert(args, 1, 'muffins') end
            Points:handleCommand(args)
        elseif c == 'limbus' or c == 'lh' then
            Limbus:handleCommand(args)
        elseif c == 'ody' or c == 'odyssey' then
            Odyssey:handleCommand(args)
        elseif c == 'rolls' or c == 'roll' or c == 'cor' then
            Rolls:handleCommand(args)
        elseif c == 'aby' or c == 'abyssea' then
            Abyssea:handleCommand(args)
        elseif c == 'config' or c == 'ui' or c == 'settings' or c == 'menu' then
            ConfigUI:toggle()
        elseif c == 'button' then
            ConfigUI:buttonCommand(args)
        elseif c == 'gil' or c == 'giltracker' then
            Gil:handleCommand(args)
        elseif c == 'sb' or c == 'scoreboard' then
            Scoreboard:handleCommand(args)
        elseif c == 'targetinfo' or c == 'ti' then
            TargetInfo:handleCommand(args)
        elseif c == 'pdif' or c == 'pd' then
            Pdif:handleCommand(args)
        elseif c == 'gs' then
            EnemyBar:gearswapCommand(args)
        elseif c == 'df' or c == 'debuffs' or c == 'debuffing' then
            Debuffs:handleCommand(args)
        else
            windower.add_to_chat(123, 'Unknown command: ' .. c .. '. Use //eb help for available commands.')
        end
    end)
    
    if not success then
        windower.add_to_chat(123, 'EnemyBar: Command error - ' .. tostring(err))
    end
end

-- Additional command handlers
function EnemyBar:handleSetCommand(args)
    if #args < 3 then
        self:showSetHelp()
        return
    end
    
    local setting = args[1]:lower()
    local bar = self:normalizeBarName(args[2])
    local value = args[3]
    
    if not bar then
        windower.add_to_chat(123, 'EnemyBar: Unknown bar "' .. args[2] .. '". Use target/t, subtarget/st, focustarget/ft, aggro/a or all')
        return
    end
    
    self:setSetting(bar, setting, value, args)
end

function EnemyBar:handleFocusTargetCommand(args)
    if args[1] then
        if args[1]:lower() == "clear" then
            self.state.focustarget = nil
            windower.add_to_chat(207, 'EnemyBar: focus target cleared')
        else
            local target = self:getMobByName(args[1])
            if target then
                self.state.focustarget = target.id
                windower.add_to_chat(207, 'EnemyBar: focus target set to "' .. target.name .. '"')
            else
                windower.add_to_chat(123, 'EnemyBar: could not find target')
            end
        end
    else 
        local t = windower.ffxi.get_mob_by_target('t')
        if t then
            self.state.focustarget = t.id
            windower.add_to_chat(207, 'EnemyBar: focus target set to "' .. t.name .. '"')
        else
            windower.add_to_chat(123, 'EnemyBar: no target selected')
        end
    end
end

function EnemyBar:handleDemoCommand(args)
    if args[1] then
        self.state.setup = self:normalizeBoolean(args[1])
    else
        self.state.setup = not self.state.setup
    end
    windower.add_to_chat(207, 'EnemyBar: setup mode is now "' .. (self.state.setup and 'on' or 'off') .. '"')
end

-- Push tracking_settings into everything that uses them
function EnemyBar:applyTrackingSettings()
    ActionTracker.track_outside_players = tracking_settings.outside
    self:cachePartyMembers()
    -- Drop enmity entries that no longer qualify; the claim scan re-adds valid ones
    for mob_id, data in pairs(ActionTracker.tracked_enmity) do
        if data.pc and data.pc ~= self.player_id and not self.party_members[data.pc]
        and not tracking_settings.outside then
            ActionTracker.tracked_enmity[mob_id] = nil
        end
    end
end

function EnemyBar:handleTrackingCommand(args)
    local opt = args[1] and args[1]:lower()
    local function onoff(v) return v and 'ON' or 'OFF' end

    if not opt then
        windower.add_to_chat(207, 'Aggro tracking:')
        windower.add_to_chat(207, '  Party/alliance only: ' .. onoff(not tracking_settings.outside))
        windower.add_to_chat(207, '  Alliance (parties 2-3): ' .. onoff(tracking_settings.alliance))
        windower.add_to_chat(207, '  Pets: ' .. onoff(tracking_settings.pets))
        windower.add_to_chat(207, '  Outside players: ' .. onoff(tracking_settings.outside))
        windower.add_to_chat(207, 'Commands (each takes optional on/off, otherwise toggles):')
        windower.add_to_chat(207, '  //eb tracking party    - Party/alliance only (turns outside players off)')
        windower.add_to_chat(207, '  //eb tracking alliance - Include alliance parties 2 and 3')
        windower.add_to_chat(207, '  //eb tracking pets     - Include party pets')
        windower.add_to_chat(207, '  //eb tracking outside  - Include mobs on players outside your party')
        return
    end

    local explicit = self:normalizeBoolean(args[2])
    local function set(key, current)
        if explicit == nil then return not current end
        return explicit
    end

    if opt == 'party' then
        -- "party only" is the opposite of tracking outside players
        tracking_settings.outside = not set('party', not tracking_settings.outside)
        windower.add_to_chat(207, 'Party/alliance only: ' .. onoff(not tracking_settings.outside))
    elseif opt == 'alliance' then
        tracking_settings.alliance = set('alliance', tracking_settings.alliance)
        windower.add_to_chat(207, 'Track alliance members: ' .. onoff(tracking_settings.alliance))
    elseif opt == 'pets' or opt == 'pet' then
        tracking_settings.pets = set('pets', tracking_settings.pets)
        windower.add_to_chat(207, 'Track pets: ' .. onoff(tracking_settings.pets))
    elseif opt == 'outside' then
        tracking_settings.outside = set('outside', tracking_settings.outside)
        windower.add_to_chat(207, 'Track outside players: ' .. onoff(tracking_settings.outside))
    else
        windower.add_to_chat(123, 'Unknown tracking option: ' .. opt .. '. Use party, alliance, pets or outside.')
        return
    end

    settings.tracking = {alliance = tracking_settings.alliance, pets = tracking_settings.pets, outside = tracking_settings.outside}
    settings:save()
    self:applyTrackingSettings()
end

function EnemyBar:handleScanDebug()
    local player_mob = windower.ffxi.get_mob_by_target('me')
    local player_obj = windower.ffxi.get_player()

    windower.add_to_chat(207, '=== EnemyBar Scan Debug ===')
    windower.add_to_chat(207, 'player_id: ' .. tostring(self.player_id))
    windower.add_to_chat(207, 'player mob index: ' .. tostring(player_mob and player_mob.index or 'nil'))
    windower.add_to_chat(207, 'get_player().id: ' .. tostring(player_obj and player_obj.id or 'nil'))

    -- Dump tracked_enmity
    local enmity_count = 0
    for id, data in pairs(ActionTracker.tracked_enmity) do
        local mob = windower.ffxi.get_mob_by_id(id)
        windower.add_to_chat(207, 'enmity: ' .. tostring(mob and mob.name or id) .. 
            ' pc=' .. tostring(data.pc) .. ' age=' .. tostring(os.time() - data.time) .. 's')
        enmity_count = enmity_count + 1
    end
    if enmity_count == 0 then
        windower.add_to_chat(207, 'tracked_enmity: EMPTY')
    end

    -- Dump nearby NPCs with their claim_id and target_index
    windower.add_to_chat(207, '--- Nearby NPCs (within 20) ---')
    local player_pos = player_mob and {x=player_mob.x, y=player_mob.y} or nil
    for _, mob in pairs(windower.ffxi.get_mob_array()) do
        if mob and mob.id and mob.hpp and mob.hpp > 0 and mob.is_npc then
            local dist = 999
            if player_pos and mob.x and mob.y then
                local dx = player_pos.x - mob.x
                local dy = player_pos.y - mob.y
                dist = math.sqrt(dx*dx + dy*dy)
            end
            if dist < 20 then
                windower.add_to_chat(207, mob.name .. 
                    ' idx=' .. tostring(mob.index) ..
                    ' claim=' .. tostring(mob.claim_id) ..
                    ' target_idx=' .. tostring(mob.target_index) ..
                    ' status=' .. tostring(mob.status) ..
                    ' valid=' .. tostring(mob.valid_target))
            end
        end
    end
end

function EnemyBar:showHelp()
    local helptext = {
        'Enemy Bar Enhanced v' .. _addon.version .. ' - Command List:',
        '1. profile/p [tank/healer/dps/support/list/auto] - Manage job profiles',
        '2. set/s [setting] [target/t/subtarget/st/focustarget/ft/aggro/a/all] [value] - Configure bars (//eb set for list)',
        '3. focustarget/ft/f [name/id/clear] - Set focus target',
        '4. setup/demo/debug/test - Toggle setup mode with drag functionality',
        '5. killtimer/kt/kill [toggle/reset/chainsaver/status] - Kill timer controls',
        '6. alert/alerts/fa [toggle/sounds/duration/emphasize/test/status] - Action alert system',
        '7. tracking [party/alliance/pets/outside] [on/off] - Aggro tracking scope',
        '8. limbus/lh [reset/sector/show/hide/toggle/on/off/pos/debug] - Limbus chest tracker (//eb lh help)',
        '9. targetinfo/ti [on/off/id/hex/speed/name] - Target ID, hex ID and speed (//eb ti help)',
        '10. df/debuffs [help] - Debuff icons and timers on the target bar (//eb df help)',
        '11. pdif/pd [on/off/reset/status] - Are your hits at the pDIF cap? (//eb pdif help)',
        '12. gs install - Copy EB2-GearSwap.lua into GearSwap so your lua can use EB2 features',
        '13. pet [on/off/width <n>/size <n>] - Your pet\'s HP bar with TP and MP (replaces PetTP)',
        '14. pw/points [help] - XP/merits/CP/EP rates, Dynamis, Abyssea and Sortie muffins (replaces PointWatch)',
        '15. gil [on/off/sep/hidekey/size/reset] - Your gil with a coin icon (replaces giltracker)',
        '16. sb/scoreboard [help] - Alliance damage meter with DPS, stats and chat reports (replaces Scoreboard)',
        '17. config (or ui) - Settings window for every component',
        '18. button [lock/unlock/reset] - Show/hide the EB2 button (opens the settings); lock or move it back',
        '19. ody/odyssey [help] - Odyssey panel in Rabao and Sheol: segments, moglophones, amps, target resistances',
        '20. rolls [help] - COR rolls panel: your rolls, lucky/unlucky, bonus, time left, Double-Up help',
        '21. aby [help] - Procs panel: Abyssea hints/procs, Voidwatch Blue/Red, Vagary key to victory',
        '20. colors [on/off/reset] or colors <enemy/npc/player/pet/unclaimed/claimed/others/tp/sp/magic/critical/interrupt> <R G B> - Bar and move colors',
        '21. cast [on/off], cast learn [on/off], cast list [enemy], cast forget <enemy/all> - Cast countdown bar and learned times',
        '',
        'Modules:',
        '• Scoreboard damage meter (formerly the Scoreboard addon)',
        '• Gil display with coin icon (formerly giltracker)',
        '• Points: XP/CP/EP rates, Dynamis, Abyssea and Sortie muffins (formerly PointWatch)',
        '• Limbus chest tracker for Apollyon and Temenos (formerly LimbusHelper)',
        '• TargetInfo: target ID, hex ID and speed (formerly the TargetInfo addon)',
        '• Debuff icons with timers on the target bar (formerly the Debuffing addon)'
    }
    for _, line in ipairs(helptext) do
        windower.add_to_chat(207, line)
    end
end

-- Utility functions
function EnemyBar:getMobByName(name)
    if not name then return nil end
    name = name:lower()
    local worse_match = nil
    local worser_match = nil
    
    for _, mob in pairs(windower.ffxi.get_mob_array()) do
        if mob and mob.name then
            local mobname = mob.name:lower()
            if name == mobname then
                return mob
            elseif not worse_match and mobname:sub(1, #name) == name then
                worse_match = mob
            elseif not worser_match and mobname:match(name) then
                worser_match = mob
            end
        end
    end
    return worse_match or worser_match
end

function EnemyBar:normalizeBarName(name)
    if not name then return nil end
    name = name:lower()
    
    local bar_mapping = {
        t = 'target', target = 'target',
        st = 'subtarget', subtarget = 'subtarget',
        a = 'aggro', aggro = 'aggro',
        f = 'focustarget', ft = 'focustarget', focustarget = 'focustarget', focus = 'focustarget',
        all = 'all',
    }
    return bar_mapping[name]
end

function EnemyBar:normalizeBoolean(value)
    if not value then return nil end
    value = value:lower()
    
    local true_values = {['true']=true, ['t']=true, ['yes']=true, ['y']=true, ['on']=true}
    local false_values = {['false']=true, ['f']=true, ['no']=true, ['n']=true, ['off']=true}
    
    if true_values[value] then
        return true
    elseif false_values[value] then
        return false
    else 
        return nil 
    end
end

-- Settings that //eb set can change, by type. 'aggro' marks aggro-only settings.
local SETTABLE = {
    show = 'bool', show_target = 'bool', show_target_icon = 'bool',
    show_dist = 'bool', show_debuff = 'bool', show_prediction = 'bool',
    show_kill_timer = 'bool', show_alerts = 'bool',
    show_level = 'bool', show_job = 'bool', show_sp = 'bool', show_facing = 'bool',
    alert_coupled = 'bool', sp_coupled = 'bool',
    width = 'number', font_size = 'number', x = 'number', y = 'number', prediction_x = 'number',
    font = 'string', color = 'color',
    count = 'aggro_number', stack_padding = 'aggro_number', stack_dir = 'aggro_dir',
}
-- Short names: //eb set dist t on  ==  //eb set show_dist t on
local SETTING_ALIASES = {
    target = 'show_target', icon = 'show_target_icon', target_icon = 'show_target_icon',
    dist = 'show_dist', distance = 'show_dist', debuff = 'show_debuff',
    prediction = 'show_prediction', killtimer = 'show_kill_timer', kill_timer = 'show_kill_timer',
    alerts = 'show_alerts', size = 'font_size',
    level = 'show_level', job = 'show_job', sp = 'show_sp', facing = 'show_facing',
    alertonbar = 'alert_coupled', sponbar = 'sp_coupled', padding = 'stack_padding', dir = 'stack_dir',
}

function EnemyBar:showSetHelp()
    local names = {}
    for k in pairs(SETTABLE) do names[#names+1] = k end
    table.sort(names)
    windower.add_to_chat(207, 'Usage: //eb set <setting> <target|subtarget|focustarget|aggro|all> <value>')
    windower.add_to_chat(207, '  Settings: ' .. table.concat(names, ', '))
    windower.add_to_chat(207, '  On/off settings take on/off (or toggle); color takes R G B [alpha] (0-255)')
    windower.add_to_chat(207, '  Aggro only: count, stack_padding, stack_dir (up/down)')
    windower.add_to_chat(207, '  Short names: dist, target, icon, debuff, prediction, killtimer, alerts, size, level, job, sp, facing, alertonbar, sponbar')
end

function EnemyBar:setSetting(bar, setting, value, args)
    setting = SETTING_ALIASES[setting] or setting
    local kind = SETTABLE[setting]
    if not kind then
        windower.add_to_chat(123, 'EnemyBar: Unknown setting "' .. setting .. '"')
        self:showSetHelp()
        return
    end

    local bar_names = bar == 'all' and {'target', 'subtarget', 'focustarget', 'aggro'} or {bar}
    if kind:sub(1, 6) == 'aggro_' then
        if bar ~= 'aggro' then
            windower.add_to_chat(123, 'EnemyBar: "' .. setting .. '" only applies to the aggro bars')
            return
        end
        kind = kind:sub(7)
    end

    -- Validate and convert the value once
    local parsed
    if kind == 'bool' then
        if value:lower() ~= 'toggle' then
            parsed = self:normalizeBoolean(value)
            if parsed == nil then
                windower.add_to_chat(123, 'EnemyBar: "' .. setting .. '" needs on/off or toggle')
                return
            end
        end
    elseif kind == 'number' then
        parsed = tonumber(value)
        if not parsed or (setting ~= 'x' and setting ~= 'y' and setting ~= 'prediction_x' and parsed <= 0)
        or (setting == 'prediction_x' and parsed < 0) then
            windower.add_to_chat(123, 'EnemyBar: "' .. setting .. '" needs a positive number')
            return
        end
    elseif kind == 'dir' then
        parsed = value:lower()
        if parsed ~= 'up' and parsed ~= 'down' then
            windower.add_to_chat(123, 'EnemyBar: stack_dir must be up or down')
            return
        end
    elseif kind == 'color' then
        local r, g, b, a = tonumber(args[3]), tonumber(args[4]), tonumber(args[5]), tonumber(args[6] or 255)
        local function ok(v) return v and v >= 0 and v <= 255 end
        if not (ok(r) and ok(g) and ok(b) and ok(a)) then
            windower.add_to_chat(123, 'EnemyBar: color needs R G B [alpha], each 0-255')
            return
        end
        parsed = {red = r, green = g, blue = b, alpha = a}
    else
        parsed = value
    end

    for _, name in ipairs(bar_names) do
        local bs = settings[name .. '_bar']
        if setting == 'x' or setting == 'y' then
            bs.pos = {x = bs.pos.x, y = bs.pos.y}
            bs.pos[setting] = parsed
        elseif kind == 'bool' and parsed == nil then
            bs[setting] = not bs[setting]
        else
            bs[setting] = parsed
        end
    end

    local shown = kind == 'color' and table.concat({args[3], args[4], args[5], args[6] or '255'}, ' ')
        or (kind == 'bool' and parsed == nil) and 'toggled' or tostring(parsed)
    windower.add_to_chat(207, 'EnemyBar: ' .. setting .. ' = ' .. shown .. ' for ' .. (bar == 'all' and 'all bars' or bar .. ' bar'))
    if ProfileManager.auto_switch then
        windower.add_to_chat(207, 'EnemyBar: note - auto profile switching can override this on job change (//eb profile auto off)')
    end
    settings:save()
    self:initializeBars()
end

-- Main update loop with proper timing
local function mainUpdate()
    local current_time = os.clock()
    
    if current_time - EnemyBar.state.last_update < UPDATE_INTERVAL then
        return
    end
    EnemyBar.state.last_update = current_time

    local ok, lerr = pcall(Limbus.update, Limbus, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: Limbus update error - ' .. tostring(lerr))
    end
    for _, m in ipairs({{Rolls, 'COR rolls'}, {Abyssea, 'Abyssea'}}) do
        local mok, merr = pcall(m[1].update, m[1], EnemyBar.state.setup)
        if not mok then windower.add_to_chat(123, 'EnemyBar: ' .. m[2] .. ' update error - ' .. tostring(merr)) end
    end
    ok, lerr = pcall(Odyssey.update, Odyssey, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: Odyssey update error - ' .. tostring(lerr))
    end
    ok, lerr = pcall(TargetInfo.update, TargetInfo, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: TargetInfo update error - ' .. tostring(lerr))
    end
    ok, lerr = pcall(Pdif.update, Pdif, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: pDIF update error - ' .. tostring(lerr))
    end
    pcall(CastTimes.update, CastTimes)
    ok, lerr = pcall(Pet.update, Pet, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: pet bar update error - ' .. tostring(lerr))
    end
    ok, lerr = pcall(Points.update, Points, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: Points update error - ' .. tostring(lerr))
    end
    ok, lerr = pcall(Gil.update, Gil, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: Gil update error - ' .. tostring(lerr))
    end
    ok, lerr = pcall(Scoreboard.update, Scoreboard, EnemyBar.state.setup)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar: Scoreboard update error - ' .. tostring(lerr))
    end
    if ConfigUI and ConfigUI:isOpen() then
        local now = os.clock()
        if now - (EnemyBar.config_refresh or 0) >= 1 then
            EnemyBar.config_refresh = now
            pcall(ConfigUI.refresh, ConfigUI)
        end
    end
    
    if EnemyBar.player_id then
        EnemyBar:scanClaimedMobs()
        EnemyBar:updateBarSafe(EnemyBar.bars.target, windower.ffxi.get_mob_by_target('t'), settings.target_bar.show)
        EnemyBar:updateBarSafe(EnemyBar.bars.subtarget, windower.ffxi.get_mob_by_target('st'), settings.subtarget_bar.show)
        EnemyBar:updateBarSafe(EnemyBar.bars.focustarget, 
            EnemyBar.state.focustarget and windower.ffxi.get_mob_by_id(EnemyBar.state.focustarget) or nil, 
            settings.focustarget_bar.show)
        EnemyBar:updateAggroBars(settings.aggro_bar.show)
    else
        EnemyBar:updateBarSafe(EnemyBar.bars.target, nil, false)
        EnemyBar:updateBarSafe(EnemyBar.bars.subtarget, nil, false)
        EnemyBar:updateBarSafe(EnemyBar.bars.focustarget, nil, false)
        EnemyBar:updateAggroBars(false)
    end

    -- Debuff icons ride on the target bar, so draw them after it updates
    local dok, derr = pcall(Debuffs.update, Debuffs, EnemyBar.state.setup, EnemyBar.bars.target)
    if not dok then
        windower.add_to_chat(123, 'EnemyBar: Debuffs update error - ' .. tostring(derr))
    end
    
    -- Periodic cleanup
    EnemyBar.state.cleanup_counter = EnemyBar.state.cleanup_counter + 1
    if EnemyBar.state.cleanup_counter >= CLEANUP_INTERVAL then
        ActionTracker:cleanupTrackedData()
        EnemyBar.state.cleanup_counter = 0
    end
end

-- Event handlers
windower.register_event('prerender', mainUpdate)


-- //eb gs install : copy EB2-GearSwap.lua into Windower/addons/GearSwap/libs/
function EnemyBar:gearswapCommand(args)
    local sub = (args[1] or 'help'):lower()
    if sub ~= 'install' then
        windower.add_to_chat(207, 'EnemyBar: //eb gs install  - copies EB2-GearSwap.lua into GearSwap\\libs\\')
        windower.add_to_chat(207, 'Then add this line to your GearSwap lua:  include(\'EB2-GearSwap.lua\')')
        return
    end
    local src = windower.addon_path .. 'EB2-GearSwap.lua'
    local dest_dir = windower.windower_path .. 'addons/GearSwap/libs/'
    local f = io.open(src, 'rb')
    if not f then windower.add_to_chat(123, 'EnemyBar: EB2-GearSwap.lua is missing from the EnemyBar2 folder. Re-download EB2.') return end
    local data = f:read('*a'); f:close()
    if not windower.dir_exists(dest_dir) then
        windower.add_to_chat(123, 'EnemyBar: GearSwap\'s libs folder was not found: ' .. dest_dir)
        return
    end
    local dest = dest_dir .. 'EB2-GearSwap.lua'
    local old = io.open(dest, 'rb')
    if old then
        local existing = old:read('*a'); old:close()
        if not existing:find('EB2-GearSwap.lua - connects EnemyBar2', 1, true) then
            windower.add_to_chat(123, 'EnemyBar: a different file named EB2-GearSwap.lua is already in GearSwap\\libs. Not replacing it.')
            return
        end
        if existing == data then
            windower.add_to_chat(207, 'EnemyBar: EB2-GearSwap.lua is already installed and up to date.')
            return
        end
    end
    local out = io.open(dest, 'wb')
    if not out then windower.add_to_chat(123, 'EnemyBar: could not write ' .. dest) return end
    out:write(data); out:close()
    windower.add_to_chat(207, 'EnemyBar: installed EB2-GearSwap.lua into GearSwap\\libs.')
    windower.add_to_chat(207, 'Next: add this line to your GearSwap lua, then //gs reload :  include(\'EB2-GearSwap.lua\')')
end

windower.register_event('incoming chunk', function(id, data)
    ActionTracker:handleActionPacket(id, data)
    EnemyBar:handlePartyPackets(id, data)
    if id == 0x061 then
        local ok, perr = pcall(Pdif.handlePacket, Pdif, id, data)
        if not ok then windower.add_to_chat(123, 'EnemyBar: pDIF packet error - ' .. tostring(perr)) end
    end
end)

windower.register_event('zone change', function()
    ActionTracker:resetTrackedData()
    Pdif:reset()
end)

windower.register_event('addon command', function(...)
    EnemyBar:handleCommand(...)
end)

windower.register_event('logout', function()
    if ConfigUI then ConfigUI:close(); ConfigUI:hideButton() end
    EnemyBar.player_id = nil    
    EnemyBar.state = {setup = false, focustarget = nil, in_cs = false, last_update = 0, last_claim_scan = 0, cleanup_counter = 0}      
end)

windower.register_event('login', function()
    if windower.ffxi.get_info().logged_in then
        EnemyBar.player_id = windower.ffxi.get_player().id
    end
    EnemyBar.state = {setup = false, focustarget = nil, in_cs = false, last_update = 0, last_claim_scan = 0, cleanup_counter = 0}
    EnemyBar:cachePartyMembers()
    if ConfigUI then ConfigUI:buildButton() end
    
    -- Auto-apply profile after login with delay
    coroutine.wrap(function()
        coroutine.sleep(2)
        ProfileManager:updateProfile()
    end)()
end)

windower.register_event('job change', function()
    coroutine.wrap(function()
        coroutine.sleep(1)
        ProfileManager:updateProfile()
    end)()
end)

windower.register_event('status change', function(new_status_id)
    EnemyBar.state.in_cs = (new_status_id == 4)
end)

-- Enhanced drag and drop
local dragged = nil
local drag_snap_key_down = false

-- Take the EB2 and SB buttons out of LinkUI's button dock so other buttons don't snap to them
windower.register_event('unload', function()
    local ok, ui = pcall(require, 'linkui')
    if ok and ui.dock then ui.dock.set('EB2'); ui.dock.set('SB') end
end)

windower.register_event('mouse', function(type, x, y, delta, blocked)
    if blocked or not EnemyBar.bars then return end

    -- The EB2 button and settings window (//eb config) get the mouse first, in and out of setup mode
    if ConfigUI and ConfigUI:mouse(type, x, y, delta) then return true end

    -- Outside setup mode, a click on the gil coin/number hides or shows the amount (for streaming).
    if not EnemyBar.state.setup and Gil and Gil:handleClick(type, x, y) then return true end
    -- ...and the Scoreboard's Reset button clears the meter.
    if not EnemyBar.state.setup and Scoreboard and Scoreboard:handleClick(type, x, y, delta) then return true end

    if type == 0 then -- Mouse move
        if dragged then
            -- Anchor = whatever is being dragged: the first bar of a set, or the Limbus module
            local anchor = dragged.module or dragged.bars[1]
            if dragged.prediction then
                anchor = {x = dragged.bars[1].x + (dragged.bars[1].prediction_x or math.floor(dragged.bars[1].width/2)), y = 0}
            end
            local d_x, d_y = 0, 0
            if drag_snap_key_down then
                d_x = math.floor(((x - dragged.x) + anchor.x)/10)*10 - anchor.x
                d_y = math.floor(((y - dragged.y) + anchor.y)/10)*10 - anchor.y
            else
                d_x = x - dragged.x
                d_y = y - dragged.y
            end

            if dragged.prediction then
                -- Death prediction: slides along its bar only (y is ignored)
                for _, bar in ipairs(dragged.bars) do
                    local px = bar.prediction_x or math.floor(bar.width/2)
                    bar.prediction_x = math.max(0, math.min(bar.width, px + d_x))
                    bars.move(bar, bar.x, bar.y)
                end
            elseif dragged.module then
                dragged.module:move(dragged.module.x + d_x, dragged.module.y + d_y)
            else
                for i, bar in ipairs(dragged.bars) do
                    bars.move(bar, bar.x + d_x, bar.y + d_y)
                end
            end
            dragged.x = dragged.x + d_x
            dragged.y = dragged.y + d_y
            return true
        end

    elseif type == 1 then -- Mouse down
        if not EnemyBar.state.setup then return false end
        
        local bar_sets = {
            {EnemyBar.bars.target}, 
            {EnemyBar.bars.subtarget}, 
            {EnemyBar.bars.focustarget}, 
            EnemyBar.bars.aggro
        }
        
        -- Bar parts in their own spot (Final alert, current action, SP timer): before the bars and
        -- modules, since they're small and may sit on top of either
        for _, bar in ipairs({EnemyBar.bars.target, EnemyBar.bars.subtarget, EnemyBar.bars.focustarget}) do
            for _, part in ipairs(bars.PARTS) do
                if bar and bar[part .. '_coupled'] == false then
                    local h = bars.part_handle(bar, part)
                    if h:hover(x, y) then
                        dragged = {module = h, x = x, y = y}
                        return true
                    end
                end
            end
        end

        -- Modules first: the debuff icons sit on top of the target bar, so they
        -- must win the click (they only slide sideways along the bar)
        for _, module in ipairs({DebuffTH, Debuffs, DebuffDetails, Limbus, OdysseyTarget, Odyssey, Rolls, Abyssea, TargetInfo, Pdif, Pet, Points, Gil, Scoreboard}) do
            if module:hover(x, y) then
                dragged = {module = module, x = x, y = y}
                return true
            end
        end

        -- Death prediction text: grab it to slide it along its bar
        local set_keys = {'target_bar', 'subtarget_bar', 'focustarget_bar', 'aggro_bar'}
        for i, bar_set in ipairs(bar_sets) do
            for _, bar in ipairs(bar_set) do
                local pt = bar and bar.prediction_text
                if pt and pt:visible() and pt:hover(x, y) then
                    dragged = {bars = bar_set, prediction = set_keys[i], x = x, y = y}
                    return true
                end
            end
        end

        for _, bar_set in ipairs(bar_sets) do
            for _, bar in ipairs(bar_set) do
                if bar and bars.hover(bar, x, y) then
                    dragged = {bars = bar_set, x = x, y = y}
                    return true
                end
            end
        end


    elseif type == 2 then -- Mouse up
        if dragged then
            if dragged.prediction then
                settings[dragged.prediction].prediction_x = dragged.bars[1].prediction_x
            end
            settings.target_bar.pos = {x=EnemyBar.bars.target.x, y=EnemyBar.bars.target.y}
            settings.subtarget_bar.pos = {x=EnemyBar.bars.subtarget.x, y=EnemyBar.bars.subtarget.y}
            settings.focustarget_bar.pos = {x=EnemyBar.bars.focustarget.x, y=EnemyBar.bars.focustarget.y}
            settings.aggro_bar.pos = {x=EnemyBar.bars.aggro[1].x, y=EnemyBar.bars.aggro[1].y}
            settings.limbus_bar.pos = {x=Limbus.x, y=Limbus.y}
            settings.odyssey_bar.pos = {x=Odyssey.x, y=Odyssey.y}
            settings.rolls_bar.pos = {x=Rolls.x, y=Rolls.y}
            settings.abyssea_bar.pos = {x=Abyssea.x, y=Abyssea.y}
            settings.odyssey_bar.res_pos = {x=OdysseyTarget.x, y=OdysseyTarget.y}
            settings.targetinfo_bar.pos = {x=TargetInfo.x, y=TargetInfo.y}
            settings.pdif_bar.pos = {x=Pdif.x, y=Pdif.y}
            settings.pet_bar.pos = {x=Pet.x, y=Pet.y}
            settings.points_bar.pos = {x=Points.x, y=Points.y}
            settings.gil_bar.pos = {x=Gil.x, y=Gil.y}
            settings.scoreboard_bar.pos = {x=Scoreboard.x, y=Scoreboard.y}
            settings.debuff_details.pos = {x=DebuffDetails.x, y=DebuffDetails.y}
            settings:save()
            dragged = nil
            return true
        end
    end

    return false
end)

windower.register_event('keyboard', function(dik, down)
    if dik == 29 then -- Ctrl key
        drag_snap_key_down = down
    end
    if Gil then Gil:handleKey(dik, down) end
end)

-- Initialize
if windower.ffxi.get_info().logged_in then
    EnemyBar.player_id = windower.ffxi.get_player().id
    EnemyBar.party_members = {}
end

ProfileManager:initializeProfiles()

-- Enhanced default settings
local defaults = {
    target_bar = {
        pos={x=650,y=750}, width=600,
        color=BarColors.TARGET_BAR,
        font='Arial', font_size=14,
        show=true, show_target=false, show_target_icon=false,
        show_dist=false, show_debuff=false, 
        show_prediction=true, show_kill_timer=false, show_alerts=true,
        show_level=true, show_job=true, show_sp=true, show_facing=true,
        alert_coupled=true, sp_coupled=true
    },
    subtarget_bar = {
        pos={x=680,y=700}, width=300,
        color={alpha=255,red=12,green=50,blue=101},
        font='Arial', font_size=12,
        show=true, show_target=false, show_target_icon=false,
        show_dist=false, show_debuff=false, 
        show_prediction=true, show_kill_timer=false, show_alerts=true,
        show_level=true, show_job=true, show_sp=true, show_facing=false,
        alert_coupled=true, sp_coupled=true
    },
    focustarget_bar = {
        pos={x=680,y=670}, width=250,
        color={alpha=255,red=93,green=0,blue=255},
        font='Arial', font_size=12,
        show=true, show_target=false, show_target_icon=false,
        show_dist=false, show_debuff=false, 
        show_prediction=true, show_kill_timer=false, show_alerts=true,
        show_level=true, show_job=true, show_sp=true, show_facing=false,
        alert_coupled=true, sp_coupled=true
    },
    aggro_bar = {
        pos={x=350,y=550}, width=180,
        color={alpha=255,red=0,green=150,blue=50},
        font='Arial', font_size=9,
        show=false, show_target=false, show_target_icon=false,
        show_dist=false, show_debuff=false, 
        show_prediction=true, show_kill_timer=false, show_alerts=true, show_level=true, show_job=true, show_sp=true, show_facing=false,
        count=6, stack_dir='down', stack_padding=27,
        skip_target=true                -- leave out the mob you're targeting (it has the target bar)
    },
    tracking = {alliance=true, pets=true, outside=false},
    bar_colors = {                      -- barcolors.lua; names colored by target type
        enabled=true, bar=false, claim=true,    -- bar: color the HP bar too; claim: enemy names show claim
        enemy=BarColors.DEFAULTS.enemy, npc=BarColors.DEFAULTS.npc,
        player=BarColors.DEFAULTS.player, pet=BarColors.DEFAULTS.pet,
        tp=BarColors.DEFAULTS.tp, magic=BarColors.DEFAULTS.magic,
        unclaimed=BarColors.DEFAULTS.unclaimed, claimed=BarColors.DEFAULTS.claimed, others=BarColors.DEFAULTS.others,
        sp=BarColors.DEFAULTS.sp, critical=BarColors.DEFAULTS.critical, interrupt=BarColors.DEFAULTS.interrupt
    },
    debuffs = {
        show=true, icon_size=20, spacing=6, max_icons=10, anchor='left', x=0, offset_y=0,
        timers=true, timer_font='Grammara', timer_size=8, show_th=true, badges=true,
        keep_buff_after_timer=false, auto_update_enabled=false, auto_profiles_enabled=false,
        learn_window=5
    },
    debuff_details = {
        pos={x=1300,y=120}, font='Grammara', font_size=0,   -- 0 = match the target bar
        show=true, show_shots=true
    },
    pdif_bar = {
        pos={x=1500,y=135},
        font='Grammara', font_size=0,   -- 0 = match the target bar's font size
        show=true, min_samples=30,
        gs_autoswap=false   -- //eb pdif autoswap on: GearSwap puts on sets.PDL when capped
    },
    targetinfo_bar = {
        pos={x=1500,y=65},
        font='Grammara', font_size=0,   -- 0 = match the target bar's font size
        show=true, show_full_id=true, show_hex_id=true, show_speed=true, show_target_name=false
    },
    pet_bar = {
        pos={x=680,y=640}, width=250,
        color={alpha=255,red=40,green=150,blue=120},
        font='Arial', font_size=12, info_font='Grammara', info_size=8,
        show=true
    },
    points_bar = {
        pos={x=172,y=-4},               -- top of the screen, above the menu bar
        font='Grammara', font_size=9,   -- 0 = match the target bar's font size
        show=true, layout='line',       -- 'line' or 'stack'
        show_xp=true, show_merits=true, show_cp=true, show_ep=true,
        show_sparks=false, show_accolades=false,
        muffins='sortie',               -- 'sortie', 'always' or 'off'
        muffin_msg=7238, muffin_total=0, muffin_record=0, muffin_run=0, muffin_run_start=0
    },
    gil_bar = {
        pos={x=-9999,y=-9999},          -- placed bottom-right on first load; drag in //eb setup
        font='Grammara', font_size=0,   -- 0 = match the Points line's font size
        show=true, separator='comma',   -- comma, period, space, none, or any character
        hide_key=true,                  -- Scroll Lock hides/shows it (as in giltracker)
        text_dy=0,                      -- //eb gil nudge: px down (+) / up (-) from centred on the coin
        masked=false,                   -- amount hidden, coin only (click the coin to toggle)
        coin_right=false                -- set once older (coin-on-the-left) positions are converted
    },
    scoreboard_bar = {
        pos={x=500,y=100}, width=300,
        font='Arial', font_size=10,
        show=true,                      -- false = off (no parsing at all)
        hidden=false,                   -- true = keep parsing, don't draw
        numplayers=8,
        box=0, box_autohide=false,      -- dark box behind it: 0/10/25/50/75/100 (% opaque)
        idle_hide=true, idle_minutes=2, -- hide after this many minutes (1-10) with no new damage
        pets='combine',                 -- 'combine', 'owner' or 'separate'
        compact_sc=false, fellow=true, alli_dps=true,
        reset_filters=true, one_per_line=false
    },
    config_ui = {
        pos={x=300,y=150}, font='Consolas', font_size=10,  -- //eb config window
        button={x=-9999,y=-9999},       -- EB2 button; placed next to Hub's button on first load
        show_button=true, button_locked=false
    },
    general = {
        auto_profiles=true,             -- job profiles switch on job change
        kill_timer=true, alerts=true, alert_sounds=true, alert_chat=true, alert_flash=true,
        cast_bar=true, cast_learn=true, -- countdown bar for enemy casts (casttimes.lua)
        chain_saver=false, chain_saver_ws='NONE',
        alert_duration=10, alert_emphasize='none'
    },
    custom_keys='none',                 -- settings changed in //eb config; job profiles skip them
    limbus_bar = {
        pos={x=150,y=500},
        font='Grammara', font_size=8, row_spacing=14,
        show=true, show_anywhere=false
    },
    rolls_bar = {
        pos={x=150,y=600}, font='Grammara', font_size=0,
        show=true, show_others=true, show_double_up=true, show_track=true,
        duration=300, roll_plus=0, chat=true,
        bolter_announce=true,
        bolter_message="%s missed Bolter's Roll. Get sexxxtra close for double up! Time to dangle those dice!"
    },
    abyssea_bar = {
        pos={x=150,y=680}, font='Grammara', font_size=0, show=true, duration=90
    },
    odyssey_bar = {
        pos={x=150,y=320},
        font='Grammara', font_size=0,   -- 0 = match the Points line's font size
        show=true, show_rabao=true, show_anywhere=false, show_res=true, mog_alert=true,
        layout='stacked', res_layout='rows', res_attach=false, res_pos={x=150,y=400},   -- (ody_v: set once by odyssey.lua, not a default)
        show_run=true, show_best=true, show_elements=true,
        seg_msg=7249, seg_total=0, seg_record=0, run=0, run_start=0
    }
}

-- Load settings with backwards compatibility
local settings_old = config.load({})
if settings_old.pos then
    defaults.target_bar.pos = settings_old.pos
    defaults.target_bar.font = settings_old.font
    defaults.subtarget_bar.font = settings_old.font
    defaults.target_bar.font_size = settings_old.font_size
    defaults.subtarget_bar.font_size = settings_old.font_size
end

settings = config.load(defaults)

-- Once (v2.18): a bar's "Final alert" switch used to be ignored, so the aggro list showed alerts even though
-- its saved setting said off. The switch works now; turn it on so nothing changes until you choose.
if not settings.general.alerts_v then   -- (alerts_v: set here once, not a default)
    settings.aggro_bar.show_alerts = true
    settings.general.alerts_v = 1
    settings:save()
end
BarColors.migrate()
config.register(settings, function()
    BarColors.migrate()     -- each character has its own saved settings
    tracking_settings.alliance = settings.tracking.alliance
    tracking_settings.pets     = settings.tracking.pets
    tracking_settings.outside  = settings.tracking.outside
    ActionTracker.track_outside_players = tracking_settings.outside
    EnemyBar:initializeBars()
end)

-- General toggles (remembered since v2.9)
ProfileManager.auto_switch = settings.general.auto_profiles ~= false
ActionTracker.kill_timer.enabled = settings.general.kill_timer ~= false
ActionTracker.alert_system.enabled = settings.general.alerts ~= false
ActionTracker.alert_system.sounds_enabled = settings.general.alert_sounds ~= false
ActionTracker.alert_system.chat_enabled = settings.general.alert_chat ~= false
ActionTracker.alert_system.flash = settings.general.alert_flash ~= false
ActionTracker.alert_system.alert_duration = tonumber(settings.general.alert_duration) or 10
ActionTracker:loadEmphasized(settings.general.alert_emphasize)
ActionTracker.kill_timer.chain_saver_enabled = settings.general.chain_saver == true
ActionTracker.kill_timer.chain_saver_ws = settings.general.chain_saver_ws or 'NONE'

-- The settings window reaches EB2's internals through this
ConfigUI.ctx = {
    eb = EnemyBar,
    profiles = function() return ProfileManager end,
    apply_tracking = function()
        tracking_settings.alliance = settings.tracking.alliance
        tracking_settings.pets     = settings.tracking.pets
        tracking_settings.outside  = settings.tracking.outside
        EnemyBar:applyTrackingSettings()
    end,
}

EnemyBar:cachePartyMembers()

-- The EB2 button (also rebuilt with the bars; built here too in case that callback runs later)
ConfigUI:buildButton()

-- Welcome message
windower.add_to_chat(207, 'EnemyBar Enhanced v' .. _addon.version .. ' loaded! Limbus (//eb lh), TargetInfo (//eb ti), Debuffs (//eb df), pDIF (//eb pdif), Points (//eb pw), Gil (//eb gil), Scoreboard (//eb sb), COR rolls (//eb rolls) and Procs (//eb aby) included.')
windower.add_to_chat(207, 'Use //eb config for the settings window, //eb help for commands.')
