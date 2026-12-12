--[[
    pdif_math.lua - estimates melee pDIF state from observed non-crit hit damage.
    Part of EnemyBar2's pDIF module. Pure Lua (no Windower calls) so it can be tested on its own.

    Model (BG-Wiki "PDIF", Motenten's melee model with the 2/2016 changes):
      cRatio  = Attack / Defense (minus 0.05 per level the target is above you)
      qRatio  = random between LL(cRatio) and UL(cRatio); a "spike" at 1.0 when cRatio is 0.5-1.5
      pDIF    = min(qRatio, cap) * random(1.00 - 1.05)
      damage  = base damage * pDIF
    Base damage and the exact cap (base cap raised by PDL) are unknown, so we fit cRatio, the cap
    and base damage together by maximum likelihood over the observed hits.

    What the data can and can't tell:
      * The share of hits sitting at the cap is measured well (about +-5 points at 40 hits).
      * cRatio is measured well when you are NOT capped (about +-0.15 at 40 hits).
      * Once fully capped, every higher cRatio gives identical damage, so cRatio is unknowable;
        that is reported as "fully capped" rather than a number.
]]

local M = {}

-- Pre-randomizer non-crit caps by weapon skill (resources skill id), BG-Wiki.
M.BASE_CAP = {
    [1] = 3.5,                          -- Hand-to-Hand
    [2] = 3.25, [3] = 3.25, [5] = 3.25, -- Dagger, Sword, Axe
    [9] = 3.25, [11] = 3.25,            -- Katana, Club
    [10] = 3.5,                         -- Great Katana
    [4] = 3.75, [6] = 3.75, [8] = 3.75, [12] = 3.75, -- Great Sword, Great Axe, Polearm, Staff
    [7] = 4.0,                          -- Scythe
}
M.DEFAULT_CAP = 3.25

local log, floor, huge = math.log, math.floor, math.huge

function M.UL(w)
    if w < 0.5 then return w + 0.5 end
    if w < 0.7 then return 1.0 end
    if w < 1.2 then return w + 0.3 end
    if w < 1.5 then return w * 1.25 end
    return w + 0.375
end

function M.LL(w)
    if w < 0.38 then return 0 end
    if w < 1.25 then return w * 1176 / 1024 - 448 / 1024 end
    if w < 1.51 then return 1.0 end
    if w < 2.44 then return w * 1176 / 1024 - 755 / 1024 end
    return w - 0.375
end

function M.spike(w)
    local s = (0.5 - math.abs(w - 1)) * 1.2
    if s < 0 then return 0 end
    if s > 1 / 3 then return 1 / 3 end
    return s
end

-- Share of hits whose qRatio is at or above the cap K (K = nil means no binding cap).
function M.capped_fraction(c, K)
    local L, U = M.LL(c), M.UL(c)
    if not K or K >= U then return 0 end
    if K <= L then return 1 end
    return (U - K) / (U - L)
end

-- A small share of hits may not follow the model at all: a party member's Defense Down landing or
-- wearing off mid-group, a mob buff, a mis-tagged hit. Without this, ONE such hit made every fit
-- impossible and the module sat on "working..." until it left the 80-hit window. Each hit gets a
-- floor density OUT_EPS / OUT_RANGE (spread over x = 0..OUT_RANGE) so a stray hit only costs a
-- little likelihood instead of ruling the fit out.
local OUT_EPS, OUT_RANGE = 0.03, 8
M.OUT_EPS = OUT_EPS

local C_MIN, C_TRUST = 0.5, 0.6   -- lowest ratio searched / lowest ratio believed

-- Did the recent hits shift away from the older ones? (Defense changed without EB2 seeing it:
-- a GEO bubble, a mob buff, Defense Down from someone EB2 doesn't track.)
-- Mann-Whitney rank test of the last `recent` hits against everything before them. Returns true
-- with the z score when the difference is far beyond chance (|z| >= limit, ~1 in 2,000).
function M.shifted(damages, recent, limit)
    local n = #damages
    recent, limit = recent or 15, limit or 3.5
    local older = n - recent
    if older < recent then return false, 0 end
    local all = {}
    for i = 1, n do all[i] = {v = damages[i], new = i > older} end
    table.sort(all, function(a, b) return a.v < b.v end)
    -- average ranks for ties
    local rank_sum, i = 0, 1
    while i <= n do
        local j = i
        while j < n and all[j + 1].v == all[i].v do j = j + 1 end
        local r = (i + j) / 2
        for k = i, j do if all[k].new then rank_sum = rank_sum + r end end
        i = j + 1
    end
    local u = rank_sum - recent * (recent + 1) / 2
    local mu = recent * older / 2
    local sd = math.sqrt(recent * older * (n + 1) / 12)
    if sd <= 0 then return false, 0 end
    local z = (u - mu) / sd
    return math.abs(z) >= limit, z
end

-- Sum of log-density of x[i]/B under (c, K); hits outside the model fall back to the outlier floor.
-- Also returns how many hits only the floor explained.
local function loglik(xs, n, B, c, K, L, U, s)
    local Ue = (K and K < U) and K or U
    local cont = (1 - s) * 20 / (U - L)
    local pK = (K and K < U) and (1 - s) * (U - K) / (U - L) or 0
    local atomK = pK * 20 / (K or 1)
    local sv = (K and K < 1) and K or 1.0
    local atomS = s * 20 / sv
    local total, outliers = 0, 0
    local floor_d = OUT_EPS / OUT_RANGE
    for i = 1, n do
        local x = xs[i] / B
        local f = 0
        local qmin = x / 1.05
        if qmin < L then qmin = L end
        local qmax = x
        if qmax > Ue then qmax = Ue end
        if qmax > qmin then f = cont * log(qmax / qmin) end
        if pK > 0 and x >= K and x <= 1.05 * K then f = f + atomK end
        if s > 0 and x >= sv and x <= 1.05 * sv then f = f + atomS end
        if f <= 0 then outliers = outliers + 1 end
        total = total + log((1 - OUT_EPS) * f + floor_d)
    end
    return total - n * log(B), outliers
end

-- Best (loglik, B) for one (c, K) over a log grid of base damage values.
-- dmin/dmax here are TRIMMED extremes (see M.estimate), so the window still contains the true base
-- damage when a few hits are outliers.
local function best_B(xs, n, dmin, dmax, c, K, nB)
    local L, U = M.LL(c), M.UL(c)
    if K and K >= U then K = nil end
    local Ue = K or U
    if Ue <= L then return -huge end
    local Bmin = dmax / (Ue * 1.05)
    local Bmax = L > 0 and dmin / L or Bmin * 4
    if Bmax < Bmin * 0.999 then return -huge end
    if Bmax < Bmin * 1.0001 then Bmax = Bmin * 1.0001 end
    local s = M.spike(c)
    local best, bestB, bestOut = -huge, nil, nil
    local step = (Bmax / Bmin) ^ (1 / (nB - 1))
    local B = Bmin
    for _ = 1, nB do
        local ll, out = loglik(xs, n, B, c, K, L, U, s)
        if ll > best then best, bestB, bestOut = ll, B, out end
        B = B * step
    end
    return best, bestB, bestOut
end

local function search(xs, n, dmin, dmax, c_lo, c_hi, c_step, k_list, nB, best)
    local c = c_lo
    while c <= c_hi + 1e-9 do
        for _, K in ipairs(k_list) do
            local ll, B, out = best_B(xs, n, dmin, dmax, c, K ~= false and K or nil, nB)
            if ll > best.ll then
                best.ll, best.c, best.K, best.B, best.out = ll, c, (K ~= false and K or nil), B, out
            end
        end
        c = c + c_step
    end
end

-- damages: array of non-crit hit damage (same attack, same target state).
-- cap0: base cap for the weapon type. Returns a result table or nil if too few hits.
function M.estimate(damages, cap0)
    local n = #damages
    if n < 5 then return nil end
    cap0 = cap0 or M.DEFAULT_CAP
    local dmin, dmax = huge, 0
    for i = 1, n do
        local d = damages[i]
        if d < dmin then dmin = d end
        if d > dmax then dmax = d end
    end
    if dmin <= 0 then return nil end

    -- Trimmed extremes (drop up to 10% of hits at each end) bound the base-damage search, so a few
    -- stray hits can't push the window off the real answer.
    local sorted = {}
    for i = 1, n do sorted[i] = damages[i] end
    table.sort(sorted)
    local trim = floor(n * 0.1)
    local tmin, tmax = sorted[1 + trim], sorted[n - trim]

    -- The cap can only be the base cap or higher (PDL raises it, up to ~+50% here). false = no binding cap.
    local coarseK = {false}
    for k = cap0, cap0 * 1.5 + 1e-9, 0.1 do coarseK[#coarseK + 1] = k end
    local best = {ll = -huge}
    -- cRatio from 0.5: hard targets (high Defense, or well above your level) sit below 1.0. Coarse
    -- pass in 0.2 steps, then a fine pass around the best one (about 3x faster than 0.1 steps).
    search(damages, n, tmin, tmax, C_MIN, 5.6, 0.2, coarseK, 10, best)
    if not best.c then return nil end

    -- Refine around the best coarse fit.
    local fineK = {false}
    local kc = best.K or cap0
    for k = math.max(cap0, kc - 0.1), math.min(cap0 * 1.5, kc + 0.1) + 1e-9, 0.025 do fineK[#fineK + 1] = k end
    search(damages, n, tmin, tmax, math.max(C_MIN, best.c - 0.2), best.c + 0.2, 0.02, fineK, 14, best)

    -- Too many hits that fit nothing: the group is mixed (Defense changed partway) - no honest answer.
    local outliers = best.out or 0
    if outliers > n * 0.2 then return {n = n, failed = true, outliers = outliers} end
    -- Below ~0.6 the model allows so wide a spread of damage that almost any mix of hits "fits"
    -- (two unrelated groups of hits came back as ratio 0.50). Real melee ratios that low are very
    -- rare, so treat it as "hits don't agree" rather than report a number we can't trust.
    if best.c < C_TRUST then return {n = n, failed = true, outliers = outliers, low = true} end

    local frac = M.capped_fraction(best.c, best.K)
    return {
        outliers = outliers,
        n = n,
        cratio = best.c,
        cap = best.K,              -- nil = no hits capped
        base = best.B,
        capped_fraction = frac,
    }
end

-- Plain-language verdict from an estimate.
--   'full'    >= 90% of hits capped: more Attack does nothing, PDL adds damage
--   'partial' 25-90% capped: both Attack and PDL help
--   'near'    10-25% capped
--   'none'    < 10% capped: more Attack adds damage
function M.verdict(est)
    if not est or est.failed then return nil end
    local f = est.capped_fraction
    if f >= 0.9 then return 'full' end
    if f >= 0.25 then return 'partial' end
    if f >= 0.10 then return 'near' end
    return 'none'
end

-- Attack needed (approximately) for hits to START reaching the base cap, i.e. cRatio = cap0 - 0.375.
-- Uses the ratio of cRatios, which absorbs the target's level penalty approximately.
function M.attack_to_cap(attack, est, cap0)
    if not attack or attack <= 0 or not est or est.cratio <= 0 then return nil end
    local target = (cap0 or M.DEFAULT_CAP) - 0.375
    if est.cratio >= target then return 0 end
    return floor(attack * (target / est.cratio) - attack + 0.5)
end

return M
