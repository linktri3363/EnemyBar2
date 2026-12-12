--[[
    Static data for the Points module (points.lua).

    Master Level table, Dynamis time extensions and Abyssea message offsets come from
    PointWatch by Byrthnoth (Copyright (c) 2014, Byrthnoth; BSD 3-clause license,
    see licenses/PointWatch-LICENSE.txt).
]]

PointsData = {}

-- Required Exemplar Points -> current Master Level
PointsData.tnml = {
    [2500] = 0, [5550] = 1, [8721] = 2, [11919] = 3, [15122] = 4, [18327] = 5,
    [21532] = 6, [24737] = 7, [27942] = 8, [31147] = 9, [41205] = 10, [48130] = 11,
    [53677] = 12, [58618] = 13, [63292] = 14, [67848] = 15, [72353] = 16, [76835] = 17,
    [81307] = 18, [85775] = 19, [109112] = 20, [127014] = 21, [141329] = 22, [153277] = 23,
    [163663] = 24, [173018] = 25, [181692] = 26, [189917] = 27, [197845] = 28, [205578] = 29,
    [258409] = 30, [307400] = 31, [353012] = 32, [395651] = 33, [435673] = 34, [473392] = 35,
    [509085] = 36, [542995] = 37, [575336] = 38, [606296] = 39, [769426] = 40, [951369] = 41,
    [1154006] = 42, [1379407] = 43, [1629848] = 44, [1907833] = 45, [2216116] = 46,
    [2557728] = 47, [2936001] = 48, [3354601] = 49, [3817561] = 50,
}

-- Dynamis: minutes added by each granule key item
local city_table  = {Crimson = 10, Azure = 10, Amber = 10, Alabaster = 15, Obsidian = 15}
local other_table = {Crimson = 10, Azure = 10, Amber = 10, Alabaster = 10, Obsidian = 20}
PointsData.dynamis_map = {
    [185] = city_table, [186] = city_table, [187] = city_table, [188] = city_table,
    [134] = other_table, [135] = other_table, [39] = other_table, [40] = other_table,
    [41] = other_table, [42] = other_table,
}

-- Sortie zones (Outer Ra'Kaznar U1/U2/U3) and the zones you prepare / spend muffins in
PointsData.sortie_zones  = {[133] = true, [189] = true, [275] = true}
PointsData.muffin_zones  = {[133] = true, [189] = true, [275] = true, [267] = true, [281] = true, [283] = true}

-- Abyssea: message offsets per zone. 'offset' is corrected from the zone's dialog DAT on zone-in.
local ABYSSEA_MSGS = {
    pearl_ebon_gold_silvery = 0, azure_ruby_amber = 1,
    visitant_status_update = 9, visitant_status_wears_off = 10, visitant_status_extend = 12,
    visitant_status_gain = 45,
    pearlescent_light = 183, golden_light = 184, silvery_light = 185, ebon_light = 186,
    azure_light = 187, ruby_light = 188, amber_light = 189,
}
local ABYSSEA_OFFSETS = {[15] = 7315, [132] = 7315, [45] = 7315, [215] = 7215, [216] = 7315,
    [217] = 7315, [218] = 7315, [254] = 7315, [253] = 7215}

PointsData.abyssea = {}
for zone, offset in pairs(ABYSSEA_OFFSETS) do
    PointsData.abyssea[zone] = {offset = offset, checked = false, msgs = ABYSSEA_MSGS}
end

-- Finds the real message offset in the zone's dialog file (same search PointWatch uses).
-- Only reads the local game files; nothing is sent to the server.
function PointsData.update_abyssea_offset(zone_id)
    local z = PointsData.abyssea[zone_id]
    if not z or z.checked then return end
    z.checked = true
    local ok, err = pcall(function()
        local dialog = require('dialog')
        local search_phrase = string.char(
            158,133,214,233,243,233,244,225,238,244,160,204,233,231,232,
            244,160,201,238,244,229,238,243,233,244,249,158,129,135,208,
            229,225,242,236,229,243,227,229,238,244,186,160,138,128,160,
            175,160,197,226,239,238,186,160,138,129,135,199,239,236,228,
            229,238,186,160,138,130,160,175,160,211,233,236,246,229,242,
            249,186,160,138,131,255,177,128,135
        )
        local f = dialog.open_dat_by_zone_id(zone_id, 'english')
        if not f then return end
        local dat = f:read('*a')
        f:close()
        local res = dialog.get_ids_matching_entry(dat, search_phrase)
        if #res == 1 then z.offset = res[1] end
    end)
    if not ok then
        windower.add_to_chat(123, 'EnemyBar Points: could not read Abyssea message IDs (' .. tostring(err) .. '). Using defaults.')
    end
end
