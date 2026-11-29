-- Run from the mod repository root. Exercise real encounter hits and the public LAN codec.
function include(name)
    return dofile("mods/m4s_storm_circuit/" .. name .. ".lua")
end
local T, M, S =
    include("scripts/timeline"), include("scripts/mechanics"), include("scripts/skills")(30)
local E, view = include("scripts/encounter")(T, M, S), include("scripts/snapshot")
local P, R, codec = M.pattern, M.raid, dofile("../isaac-lan/src/bridge/api/codec.lua")
local function bit(i)
    return 1 << (i - 1)
end
local function state(seed, guided)
    local s = E.new(seed % 4, 0, seed, guided)
    s.mode, s.frame = "fight", 0
    return s
end
local function cast(kind, beat, after)
    for i, e in ipairs(T.events) do
        if e.kind == kind and e.pattern == (beat or 0) and e.hit > (after or 0) then
            return e, i
        end
    end
    error(kind)
end
local function step(s, overrides)
    local bodies = {}
    for i, p in ipairs(s.party) do
        bodies[i] = { x = p.x, y = p.y, rx = 320, ry = 240, busy = true }
        if overrides and overrides[i] then
            for key, value in pairs(overrides[i]) do
                bodies[i][key] = value
            end
        end
    end
    E.step(s, bodies)
end
local function impact(s, kind, beat, after)
    local e, ix = cast(kind, beat, after)
    s.frame, s.index, s.cast = e.hit - 1, ix, 0
    step(s)
    return e
end
local function formation(s, e)
    for i, p in ipairs(s.party) do
        p.x, p.y = M.marker(s, e, i)
    end
end
local function peer(s)
    return view.apply(codec.decode(codec.encode(view.capture(s))))
end
local function statuses(s, i)
    local result = {}
    R.statuses(M, T, s, i, function(n, ends)
        if ends > s.frame then
            result[n] = ends
        end
    end)
    return result
end

local variations, forkPairs = {}, {}
for seed = 0, 39 do
    for _, guided in ipairs({ true, false }) do
        local s = state(seed, guided)
        local flight, first, second = cast("flight"), cast("electrifying"), cast("fork")
        assert(first.hit - flight.hit == 342 and second.hit - first.hit == 240)
        local inner, far = P.huntMiddle(s, false), P.roll(s, 57, 2) == 1
        variations[tostring(inner) .. tostring(far)] = true
        -- Test the outer lanes, central cube, incoming east rows and their removal.
        local safeX = inner and 0.88 or 0.28
        assert(M.safe(s, first, 1, safeX, 0) and not M.safe(s, second, 1, safeX, 0))
        assert(not M.safe(s, first, 1, 0, 0))
        for _, row in ipairs(P.huntRows(s, false)) do
            assert(not M.safe(s, first, 1, safeX, row))
            assert(M.safe(s, second, 1, inner and 0.28 or 0.88, row))
        end
        for _, col in ipairs(P.huntColumns(s)) do
            assert(not M.safe(s, flight, 1, col, 0))
        end
        formation(s, first)
        local stacked = state(seed, guided)
        for _, p in ipairs(stacked.party) do
            p.x, p.y = s.party[1].x, s.party[1].y
        end
        impact(stacked, "electrifying")
        assert(stacked.miss == 15 and stacked.mode == "wipe", "two overlapping physical dives")
        impact(s, "electrifying")
        local marked = s.raid.forkMask
        forkPairs[marked] = true
        assert(s.miss == 0 and marked == s.raid.huntDive)
        local copy = peer(s)
        for i = 1, 4 do
            local st = statuses(copy, i)
            if (marked & bit(i)) ~= 0 then
                assert(st.Fork == second.hit and st.Vulnerable == first.hit + 360)
            else
                assert(not st.Fork and not st.Vulnerable)
            end
        end
        formation(s, second)
        local wrong = peer(s)
        -- Reverse the distance order without putting anyone on a dangerous rail.
        for i, p in ipairs(wrong.party) do
            local sign = p.y < 0 and -1 or 1
            p.y = sign * (math.abs(p.y) < 0.5 and 0.74 or 0.17)
        end
        impact(wrong, "fork")
        assert(wrong.raid.huntDive == marked and wrong.miss == marked)
        for i, p in ipairs(wrong.party) do
            assert(p.hp == ((marked & bit(i)) ~= 0 and 0 or 12))
        end
        impact(s, "fork")
        assert(s.miss == 0 and s.raid.huntDive == (15 ~ marked) and s.raid.forkBlast == marked)
        assert(s.raid.forkMask == 0)
    end
end
local function count(t)
    local n = 0
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end
assert(count(variations) == 4 and count(forkPairs) == 6)

local function joltPositions(s, pair, side)
    for i, p in ipairs(s.party) do
        local near = (pair & bit(i)) ~= 0
        p.x = side * (near and 0.22 or -0.60)
        p.y = (i - 2.5) * (near and 0.035 or 0.19)
    end
end
for pair in pairs(forkPairs) do
    for _, after in ipairs({ 0, 200 * T.hz }) do
        local s = state(pair, false)
        joltPositions(s, pair, -1)
        local first = impact(s, "jolt", 0, after)
        assert(s.miss == 0 and (bit(s.raid.joltLead) | bit(s.raid.joltMate)) == pair)
        local base = peer(s)
        for i = 1, 4 do
            assert(
                statuses(base, i).MagicVulnerable
                    == ((pair & bit(i)) ~= 0 and first.hit + 150 or nil)
            )
        end
        for nextPair in pairs(forkPairs) do
            s = peer(base)
            joltPositions(s, nextPair, 1)
            local second = impact(s, "jolt", 1, after)
            assert(s.miss == (pair & nextPair))
            for i, p in ipairs(s.party) do
                if (s.miss & bit(i)) ~= 0 then
                    assert(p.hp == 0 and not statuses(s, i).MagicVulnerable)
                else
                    local ends = (nextPair & bit(i)) ~= 0 and second.hit + 150
                        or (pair & bit(i)) ~= 0 and first.hit + 150
                        or nil
                    assert(p.hp == 12 and statuses(s, i).MagicVulnerable == ends)
                end
            end
        end
    end
end
local j = state(0, true)
joltPositions(j, 3, -1)
j.party[1].x, j.party[1].y, j.party[2].x, j.party[2].y = 0, -0.18, 0, 0.18
impact(j, "jolt")
assert(j.miss == 3 and j.party[1].hp == 6 and j.party[2].damageDownUntil == j.frame + 900)
j = state(0, false)
joltPositions(j, 3, -1)
j.party[1].x, j.party[1].y, j.party[2].x, j.party[2].y = -0.10, 0, -0.13, 0
j.party[4].x, j.party[4].y = -0.80, 0
impact(j, "jolt")
assert(j.miss == 8 and j.party[4].hp == 6)
j = state(0, false)
for i = 2, 4 do
    j.party[i].hp = 0
end
impact(j, "jolt")
assert(j.miss == 1 and j.raid.joltLead == 1 and not j.raid.joltMate)

-- Move each viewer through the platform while their teammates stay put. Compare
-- their personal overlay directly with the actual impact, including rank ties.
local function checkJoltGuide(coords, dead, vuln)
    local s = state(9, true)
    local e = cast("jolt", 1)
    for i, p in ipairs(s.party) do
        p.x, p.y = coords[i][1], coords[i][2]
        p.hp = (dead & bit(i)) == 0 and 12 or 0
    end
    for seat, p in ipairs(s.party) do
        if p.hp > 0 then
            local function resetHit()
                s.raid = { joltUntil = {} }
                for j = 1, 4 do
                    s.raid.joltUntil[j] = e.hit + ((vuln & bit(j)) == 0 and 0 or 1)
                end
            end
            resetHit()
            local guide = R.joltGuide(M, peer(s), e, seat)
            local function check(x, y)
                resetHit()
                p.x, p.y = x, y
                local safe = (R.hit(M, s, e) & bit(seat)) == 0
                assert(M.guidance(s, e, seat, x, y, nil, nil, guide) == safe,
                    ("Jolt P%d at %.3f, %.3f"):format(seat, x, y))
            end
            for row = -9, 9 do
                for col = -12, 12 do
                    check(col / 13, row / 10)
                end
            end
            for _, other in ipairs(coords) do
                check(other[1], other[2])
                check(other[1], other[2] + R.joltShareRadius)
            end
            p.x, p.y = coords[seat][1], coords[seat][2]
        end
    end
end
local spread = { { -0.12, 0 }, { -0.18, 0.05 }, { 0.6, 0.35 }, { 0.6, -0.35 } }
checkJoltGuide(spread, 0, 0)
checkJoltGuide(spread, 0, 3)
checkJoltGuide(spread, 10, 0)
checkJoltGuide(spread, 14, 0)
checkJoltGuide({ { 0, 0 }, { 0, 0 }, { 0, 0.6 }, { 0, -0.6 } }, 0, 5)

local s = state(4, true)
local p = s.party[1]
E.mistake(s, 1, p)
assert(p.hp == 6 and S.fire(s, 1, false) == 0.75)
s.frame, p.hp = 95, 12
E.mistake(s, 1, p)
assert(p.damageDownUntil == 995 and S.fire(s, 1, false) == 0.75)
assert(S.use(s, 1, S.personal) and S.use(s, 2, S.team))
p.shots, p.weakTier, p.weakUntil = 4, 1, 250
assert(math.abs(S.fire(s, 1, true) - 3 * 1.08 * 0.75 * 0.75) < 1e-10)
s.frame = 995
assert(S.fire(s, 1, false) == 1)
s = state(5, false)
s.floor = "Split"
formation(s, cast("tower"))
s.party[4].y = 0
impact(s, "tower")
local checked = peer(s)
for _, m in ipairs(checked.party) do
    assert(m.hp == 6 and m.bleedStacks == 1 and m.damageDownUntil == s.frame + 900)
end
for _ = 1, 90 do
    step(s)
end
assert(s.party[1].hp == 5)
E.damage(s, 1, 5, s.party[1])
assert(s.party[1].bleedStacks == 0 and s.party[1].damageDownUntil == 0)
s = state(1, true)
local dropped = cast("chargeDrop")
s.party[1].sparkEnd, s.party[1].spark = dropped.hit, 4
impact(s, "chargeDrop")
assert(s.mode == "wipe" and s.miss == 15)
s = state(1, true)
formation(s, cast("collapse"))
s.party[3].x = -P.strip(s) * 0.7
impact(s, "collapse")
assert(s.party[3].hp == 0 and s.party[1].hp == 12)
-- Colors, personal timers and group explosions have independent failure conditions.
s = state(1, false)
local sunrise = cast("sunrise")
s.floor = "Circle"
R.hit(M, s, cast("brand"))
formation(s, sunrise)
local cannons = {}
for i = 1, 4 do
    if P.sun(s, sunrise, i) == "cannon" then
        cannons[#cannons + 1] = i
    end
end
local left, right = s.party[cannons[1]], s.party[cannons[2]]
left.x, left.y, right.x, right.y = right.x, right.y, left.x, left.y
impact(s, "sunrise")
assert(left.hp == 0 and right.hp == 0)
for i, m in ipairs(s.party) do
    if P.sun(s, sunrise, i) == "tower" then
        assert(m.hp == 12)
    end
end
s = state(2, false)
s.floor = P.strip(s) < 0 and "West" or "East"
local e = cast("electron", 2)
formation(s, e)
s.party[2].ion = 1
impact(s, "electron", 2)
assert(s.party[2].hp == 0 and s.miss == 2)
s = state(5, false)
e = cast("cage")
formation(s, e)
s.party[1].x = s.party[1].x > 0 and s.party[1].x - 0.4 or s.party[1].x + 0.4
impact(s, "cage")
assert(s.party[1].hp == 6 and s.party[1].bleedStacks == 1)
s = state(3, false)
for i, m in ipairs(s.party) do
    m.x, m.y = (i - 2.5) * 0.40, i <= 2 and -0.6 or 0.6
end
local bomb = cast("bombLine")
R.begin(M, s, bomb)
R.hit(M, s, bomb)
local carrier = s.raid.carrier
impact(s, "bombPass")
assert(s.party[carrier].hp == 0 and s.miss == bit(carrier))
for seed = 0, 15 do
    s = state(seed, false)
    local tail = cast("tail")
    local water, ox, oy = P.tail(s, tail)
    formation(s, tail)
    s.party[1].x, s.party[1].y = water and -0.91 or ox, water and 0.91 or oy
    impact(s, "tail")
    if water then
        assert(s.party[1].hp == 12 and s.moves[1])
        for _ = 1, 13 do
            step(s)
            E.motion(s, 1)
        end
        assert(s.party[1].hp == 0 and not s.moves[1])
    else
        assert(s.party[1].hp == 6)
    end
end
local Deck = include("scripts/deck")
for _, guided in ipairs({ true, false }) do
    for _, case in ipairs({
        { "East", 0.67, 0, 0.525, 0 },
        { "West", -0.67, 0, -0.525, 0 },
        { "Split", -0.65, 0, 0.65, 0 }, -- a single tick crosses both missing columns
        { "Circle", 0.52, 0.59, 0.60, 0.72 },
    }) do
        local shape, x, y, tx, ty = table.unpack(case)
        s = state(1, guided)
        s.floor = shape
        for _, m in ipairs(s.party) do
            m.x, m.y = x, y
        end
        local down = s.party[1]
        down.graceUntil = 200
        step(s, { { x = tx, y = ty, footRadius = 0.25 } })
        assert(s.miss == 1 and down.hp == 0 and down.damageDownUntil == 0, shape)
        assert(not Deck.touchesGap(shape, down.x, down.y, 0.25))
        if shape == "Split" then
            assert(down.x < -0.5)
        end
        local cx, cy = down.x, down.y
        local other = peer(s).party[1]
        assert(other.hp == 0 and other.x == cx and other.y == cy)
        step(s, { { x = tx, y = ty } })
        assert(down.x == cx and down.y == cy)
        s.party[2].x, s.party[2].y = cx, cy
        for _ = 1, E.reviveFrames - 1 do
            step(s, { [2] = { busy = false } })
        end
        assert(down.hp == 0 and s.party[2].target == 1)
        step(s, { [2] = { busy = false } })
        assert(down.hp == E.raiseHealth and s.revives == 1 and down.weakUntil > s.frame)
        step(s)
        assert(down.hp == E.raiseHealth and down.x == cx and down.y == cy)
    end
    -- Existing corpses and living players can both lose the tile underneath them.
    s = state(8, guided)
    s.party[1].x, s.party[4].x = -0.7, 0.7
    s.party[2].x, s.party[2].y = 0.02, -0.6
    E.damage(s, 3, 12, { x = -0.05, y = 0.6 })
    impact(s, "split")
    assert(s.floor == "Split" and s.party[2].hp == 0 and s.party[3].hp == 0)
    assert(s.party[2].x > 0.5 and s.party[3].x < -0.5)
    impact(s, "restore", 0, 600 * T.hz)
    step(s, { { x = 0.12, y = 0 } })
    assert(s.floor == "Full" and s.party[1].hp == 12 and s.party[2].hp == 0)
end
-- A stepped round platform has both intact cells outside the circle and gaps inside it.
assert(not P.walkable("Circle", 0.18, 0.98) and not Deck.touchesGap("Circle", 0.18, 0.98, 0.25))
assert(P.walkable("Circle", 0.64, 0.46) and Deck.touchesGap("Circle", 0.64, 0.46, 0))
for seed = 0, 39 do
    s = state(seed, true)
    s.floor = "Circle"
    for phase = 0, 1 do
        for i = 1, 4 do
            local x, y = M.marker(s, cast("sunrise", phase), i)
            assert(not Deck.touchesGap("Circle", x, y, 0.30))
        end
    end
    formation(s, cast("sunrise", 1))
    impact(s, "sunrise", 1)
    assert(s.floor == "Full")
end
-- Even if a push ends on intact floor, the path across the two missing columns is lethal.
s = state(1, true)
s.floor = "Split"
for i, m in ipairs(s.party) do
    m.x, m.y = -0.625, 0
    s.moves[i] = { x = m.x, y = m.y, tx = 0.625, ty = 0, start = s.frame, duration = 13, water = true }
end
assert(not Deck.touchesGap("Split", 0.625, 0, 0.25))
for _ = 1, 13 do step(s) end
assert(s.mode == "wipe" and s.miss == 15)
for i, m in ipairs(s.party) do
    assert(m.hp == 0 and not s.moves[i] and m.x < -0.5 and not Deck.touchesGap("Split", m.x, m.y, 0.25))
end
print(
    "PASS four broken floors, swept feet, same-bank corpses, safe raises, water knockback, wipe and restoration"
)
-- Pre-compact snapshots remain readable after the three graded-penalty fields were added.
s = state(1, true)
local raw = view.capture(s)
local legacySize = 19 * 8
local legacy = raw.party[1]:sub(1, legacySize)
raw.party[1] = legacy
raw.party[2] = { 9, 12, 0, 0, 0, 0.125, -0.25, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
local restored = view.apply(raw)
assert(restored.party[1].hp == 12 and restored.party[1].damageDownUntil == 0)
assert(
    restored.party[2].hp == 9
        and restored.party[2].y == -0.25
        and restored.party[2].bleedStacks == 0
)
print(
    "PASS hunt lines, four tell combinations, six dive pairs, all handovers at both tankbusters, personal/party penalties, timed outgoing damage and four-seat LAN views"
)
