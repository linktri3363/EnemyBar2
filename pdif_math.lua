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

-- Sum of log-density of x[i]/B under (c, K); returns -inf if any hit is impossible.
local function loglik(xs, n, B, c, K, L, U, s)
    local Ue = (K and K < U) and K or U
    local cont = (1 - s) * 20 / (U - L)
    local pK = (K and K < U) and (1 - s) * (U - K) / (U - L) or 0
    local atomK = pK * 20 / (K or 1)
    local sv = (K and K < 1) and K or 1.0
    local atomS = s * 20 / sv
    local total = 0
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
        if f <= 0 then return -huge end
        total = total + log(f)
    end
    return total - n * log(B)
end

-- Best (loglik, B) for one (c, K) over a log grid of base damage values.
local function best_B(xs, n, dmin, dmax, c, K, nB)
    local L, U = M.LL(c), M.UL(c)
    if K and K >= U then K = nil end
    local Ue = K or U
    if Ue <= L then return -huge end
    local Bmin = dmax / (Ue * 1.05)
    local Bmax = L > 0 and dmin / L or Bmin * 3
    if Bmax < Bmin * 0.999 then return -huge end
    if Bmax < Bmin * 1.0001 then Bmax = Bmin * 1.0001 end
    local s = M.spike(c)
    local best, bestB = -huge, nil
    local step = (Bmax / Bmin) ^ (1 / (nB - 1))
    local B = Bmin
    for _ = 1, nB do
        local ll = loglik(xs, n, B, c, K, L, U, s)
        if ll > best then best, bestB = ll, B end
        B = B * step
    end
    return best, bestB
end

local function search(xs, n, dmin, dmax, c_lo, c_hi, c_step, k_list, nB, best)
    local c = c_lo
    while c <= c_hi + 1e-9 do
        for _, K in ipairs(k_list) do
            local ll, B = best_B(xs, n, dmin, dmax, c, K ~= false and K or nil, nB)
            if ll > best.ll then
                best.ll, best.c, best.K, best.B = ll, c, (K ~= false and K or nil), B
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

    -- The cap can only be the base cap or higher (PDL raises it, up to ~+50% here). false = no binding cap.
    local coarseK = {false}
    for k = cap0, cap0 * 1.5 + 1e-9, 0.1 do coarseK[#coarseK + 1] = k end
    local best = {ll = -huge}
    search(damages, n, dmin, dmax, 1.0, 5.6, 0.1, coarseK, 8, best)
    if not best.c then return nil end

    -- Refine around the best coarse fit.
    local fineK = {false}
    local kc = best.K or cap0
    for k = math.max(cap0, kc - 0.1), math.min(cap0 * 1.5, kc + 0.1) + 1e-9, 0.025 do fineK[#fineK + 1] = k end
    search(damages, n, dmin, dmax, math.max(1.0, best.c - 0.1), best.c + 0.1, 0.02, fineK, 12, best)

    local frac = M.capped_fraction(best.c, best.K)
    return {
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
