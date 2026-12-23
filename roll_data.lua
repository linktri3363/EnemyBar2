--[[
    Corsair Phantom Roll data for EnemyBar2's COR rolls panel.

    Per roll: bonus for totals 1-11, bust penalty, what it boosts, lucky and unlucky numbers, and how
    much each point of Phantom Roll+ adds. Values for Chaos, Beast and Gallant's are in 1/1024ths;
    Bolter's is movement speed on a 5.0 scale (rolls.lua turns both into percentages).

    Data from RollTracker by Balloon (Thomas Rogers), Windower addons, BSD 3-Clause
    (licenses/RollTracker-LICENSE.txt). Lucky/unlucky numbers match Bars by Key.
]]

return {
    ["Allies' Roll"] = {values = {6, 7, 17, 9, 11, 13, 15, 17, 17, 5, 17}, bust = "?", effect = "% Skillchain Damage", lucky = 3, unlucky = 10, plus = 1},
    ["Avenger's Roll"] = {values = {"?", "?", "?", "?", "?", "?", "?", "?", "?", "?", "?"}, bust = "?", effect = " Counter Rate", lucky = 4, unlucky = 8, plus = 0},
    ["Beast Roll"] = {values = {64, 80, 96, 256, 112, 128, 160, 32, 176, 192, 320}, bust = "0", effect = "% Pet: Attack Bonus", lucky = 4, unlucky = 8, plus = 32},
    ["Blitzer's Roll"] = {values = {2, 3.4, 4.5, 11.3, 5.3, 6.4, 7.2, 8.3, 1.5, 10.2, 12.1}, bust = "-3", effect = "% Attack delay reduction", lucky = 4, unlucky = 9, plus = 1},
    ["Bolter's Roll"] = {values = {0.3, 0.3, 0.8, 0.4, 0.4, 0.5, 0.5, 0.6, 0.2, 0.7, 1.0}, bust = "0", effect = "% Movement Speed", lucky = 3, unlucky = 9, plus = 0.2},
    ["Caster's Roll"] = {values = {6, 15, 7, 8, 9, 10, 5, 11, 12, 13, 20}, bust = "-10", effect = "% Fast Cast", lucky = 2, unlucky = 7, plus = 3},
    ["Chaos Roll"] = {values = {64, 80, 96, 256, 112, 128, 160, 32, 176, 192, 320}, bust = "-9.76", effect = "% Attack!", lucky = 4, unlucky = 8, plus = 32},
    ["Choral Roll"] = {values = {8, 42, 11, 15, 19, 4, 23, 27, 31, 35, 50}, bust = "+25", effect = "- Spell Interruption Rate", lucky = 2, unlucky = 6, plus = 4},
    ["Companion's Roll"] = {values = {{4,20}, {20,50}, {6,20}, {8,20}, {10,30}, {12,30}, {14,30}, {16,40}, {18,40}, {3,10}, {25,60}}, bust = "0", effect = " Pet: Regen/Regain", lucky = 2, unlucky = 10, plus = {2,5}},
    ["Corsair's Roll"] = {values = {10, 11, 11, 12, 20, 13, 15, 16, 8, 17, 24}, bust = "-6", effect = "% Experience Bonus", lucky = 5, unlucky = 9, plus = 2},
    ["Courser's Roll"] = {values = {"?", "?", "?", "?", "?", "?", "?", "?", "?", "?", "?"}, bust = "?", effect = " Snapshot", lucky = 3, unlucky = 9, plus = 0},
    ["Dancer's Roll"] = {values = {3, 4, 12, 5, 6, 7, 1, 8, 9, 10, 16}, bust = "-4", effect = " Regen", lucky = 3, unlucky = 7, plus = 2},
    ["Drachen Roll"] = {values = {10, 13, 15, 40, 18, 20, 25, 5, 28, 30, 50}, bust = "0", effect = " Pet: Accuracy Bonus", lucky = 4, unlucky = 8, plus = 5},
    ["Evoker's Roll"] = {values = {1, 1, 1, 1, 3, 2, 2, 2, 1, 3, 4}, bust = "-1", effect = " Refresh!", lucky = 5, unlucky = 9, plus = 1},
    ["Fighter's Roll"] = {values = {2, 2, 3, 4, 12, 5, 6, 7, 1, 9, 18}, bust = "-4", effect = "% Double-Attack!", lucky = 5, unlucky = 9, plus = 1},
    ["Gallant's Roll"] = {values = {48, 60, 200, 72, 88, 104, 32, 120, 140, 160, 240}, bust = "-11.72", effect = "% Defense Bonus", lucky = 3, unlucky = 7, plus = 24},
    ["Healer's Roll"] = {values = {3, 4, 12, 5, 6, 7, 1, 8, 9, 10, 16}, bust = "-4", effect = "% Cure Potency Received", lucky = 3, unlucky = 7, plus = 1},
    ["Hunter's Roll"] = {values = {10, 13, 15, 40, 18, 20, 25, 5, 28, 30, 50}, bust = "-15", effect = " Accuracy Bonus", lucky = 4, unlucky = 8, plus = 5},
    ["Magus's Roll"] = {values = {5, 20, 6, 8, 9, 3, 10, 13, 14, 15, 25}, bust = "-8", effect = " Magic Defense Bonus", lucky = 2, unlucky = 6, plus = 2},
    ["Miser's Roll"] = {values = {30, 50, 70, 90, 200, 110, 20, 130, 150, 170, 250}, bust = "0", effect = " Save TP", lucky = 5, unlucky = 7, plus = 15},
    ["Monk's Roll"] = {values = {8, 10, 32, 12, 14, 15, 4, 20, 22, 24, 40}, bust = "-?", effect = " Subtle Blow", lucky = 3, unlucky = 7, plus = 4},
    ["Naturalist's Roll"] = {values = {6, 7, 15, 8, 9, 10, 5, 11, 12, 13, 20}, bust = "-5", effect = "% Enhancing Magic Duration", lucky = 3, unlucky = 7, plus = 1},
    ["Ninja Roll"] = {values = {10, 13, 15, 40, 18, 20, 25, 5, 28, 30, 50}, bust = "-15", effect = " Evasion Bonus", lucky = 4, unlucky = 8, plus = 5},
    ["Puppet Roll"] = {values = {5, 8, 35, 11, 14, 18, 2, 22, 26, 30, 40}, bust = "-8", effect = " Pet: MAB/MAcc", lucky = 3, unlucky = 7, plus = 3},
    ["Rogue's Roll"] = {values = {2, 2, 3, 4, 12, 5, 6, 6, 1, 8, 14}, bust = "-6", effect = "% Critical Hit Rate!", lucky = 5, unlucky = 9, plus = 1},
    ["Runeist's Roll"] = {values = {10, 13, 15, 40, 18, 20, 25, 5, 28, 30, 50}, bust = "-15", effect = " Magic Evasion Bonus", lucky = 4, unlucky = 8, plus = 5},
    ["Samurai Roll"] = {values = {8, 32, 10, 12, 14, 4, 16, 20, 22, 24, 40}, bust = "-10", effect = " Store TP Bonus", lucky = 2, unlucky = 6, plus = 4},
    ["Scholar's Roll"] = {values = {2, 10, 3, 4, 4, 1, 5, 6, 7, 7, 12}, bust = "-3", effect = "% Conserve MP", lucky = 2, unlucky = 6, plus = 1},
    ["Tactician's Roll"] = {values = {10, 10, 10, 10, 30, 10, 10, 0, 20, 20, 40}, bust = "-10", effect = " Regain", lucky = 5, unlucky = 8, plus = 2},
    ["Warlock's Roll"] = {values = {10, 13, 15, 40, 18, 20, 25, 5, 28, 30, 50}, bust = "-15", effect = " Magic Accuracy Bonus", lucky = 4, unlucky = 8, plus = 5},
    ["Wizard's Roll"] = {values = {4, 6, 8, 10, 25, 12, 14, 17, 2, 20, 30}, bust = "-10", effect = " MAB", lucky = 5, unlucky = 9, plus = 2},
}
