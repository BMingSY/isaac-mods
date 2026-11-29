-- Play both discharges either side of the star attack, with independently decoded peer views.
function include(path)
    return dofile("mods/m4s_storm_circuit/" .. path .. ".lua")
end
local T, M = include("scripts/timeline"), include("scripts/mechanics")
local E = include("scripts/encounter")(T, M, include("scripts/skills")(T.hz))
local snapshot = include("scripts/snapshot")
local codec = dofile("../isaac-lan/src/bridge/api/codec.lua")
local function cast(kind, pattern)
    for index, e in ipairs(T.events) do
        if e.kind == kind and e.pattern == (pattern or 0) then
            return e, index
        end
    end
    error(kind)
end
local function impact(s, kind, n)
    local e, index = cast(kind, n)
    local bodies = {}
    for i, p in ipairs(s.party) do
        bodies[i] = { x = p.x, y = p.y, rx = 320, ry = 240, busy = false }
    end
    s.frame, s.cast, s.index = e.hit - 1, index, index
    E.step(s, bodies)
    assert(s.resolved == index)
    local wire = codec.encode(snapshot.capture(s))
    assert(#wire <= 2048)
    return snapshot.apply(codec.decode(wire))
end
local function form(s, e)
    local positions = {}
    for i = 1, 4 do
        positions[i] = { M.marker(s, e, i) }
    end
    for i, p in ipairs(s.party) do
        p.x, p.y = positions[i][1], positions[i][2]
    end
end
local function count(set)
    local n = 0
    for _ in pairs(set) do
        n = n + 1
    end
    return n
end
local function has(mask, i)
    return mask & (1 << (i - 1)) ~= 0
end
local C = M.raid.capacitors
local first, half, second = cast("chargeDrop"), cast("halve"), cast("chargeDrop", 1)
local groups, variants, orientations, stackPairs = {}, {}, {}, {}
local wavePairs = { {}, {}, {}, {} }
local function clock(s)
    s.mode = "fight"
    impact(s, "capacitors")
    form(s, cast("chargeRay"))
end
for seed = 0, 255 do
    for _, guided in ipairs({ false, true }) do
        local s = E.new(0, 0, seed, guided)
        clock(s)
        local shorts, rayCounts, volleys = 0, { 0, 0, 0, 0 }, {}
        for i, p in ipairs(s.party) do
            assert(p.sparkEnd == first.hit or p.sparkEnd == second.hit)
            if p.sparkEnd == first.hit then
                shorts = shorts | (1 << (i - 1))
            end
        end
        groups[shorts] = true
        for beat = 0, 3 do
            local peer = impact(s, "chargeRay", beat)
            local mask = peer.raid.beamHit
            assert(peer.raid.beamTwice == 0 and peer.miss == 0)
            local named = 0
            for i, p in ipairs(peer.party) do
                if has(mask, i) then
                    named = named + 1
                    rayCounts[i] = rayCounts[i] + 1
                end
                assert(has(mask, i) == C.target(peer, beat, i) and p.spark == rayCounts[i])
                local timed
                M.raid.statuses(M, T, peer, i, function(name, ending, stacks)
                    if name == "Charge" then
                        assert(stacks == nil)
                        timed = ending
                    end
                end)
                assert(timed == p.sparkEnd)
            end
            assert(named == 2)
            wavePairs[beat + 1][mask] = true
            volleys[#volleys + 1] = mask
        end
        variants[shorts .. "/" .. table.concat(volleys, "/")] = true
        local short, long = {}, {}
        for i, p in ipairs(s.party) do
            local list = has(shorts, i) and short or long
            assert(not list[p.spark])
            list[p.spark] = i
        end
        assert(short[2] and short[3] and long[1] and long[2])
        for wave = 0, 1 do
            local signature = ""
            for row = 0, 4 do
                for col = 0, 4 do
                    signature = signature
                        .. (C.cageSafe(s, wave, (col - 2) * 0.4, (row - 2) * 0.4) and "." or "#")
                end
            end
            orientations[signature] = true
        end
        form(s, first)
        local near, far, wait = s.party[short[2]], s.party[short[3]], s.party[long[1]]
        assert(
            C.cellRange(near.x, near.y, wait.x, wait.y) == 2
                and C.cellRange(far.x, far.y, wait.x, wait.y) > 2
        )
        assert(impact(s, "chargeDrop").raid.discharged == shorts and s.miss == 0)
        assert(impact(s, "cage").miss == 0)
        form(s, half)
        local stacked = M.stack(s, half)
        if stacked then
            stackPairs[shorts] = true
            -- Both possible bijections of long markers to short helpers must work.
            if not guided then
                near.x, near.y, far.x, far.y = far.x, far.y, near.x, near.y
            end
            for i, p in ipairs(s.party) do
                assert(M.guidance(s, half, i, p.x, p.y, M.marker(s, half, i)))
            end
        end
        local stars = impact(s, "halve")
        assert(stars.miss == 0 and stars.raid.starMarks == (stacked and (15 ~ shorts) or 15))
        for i, p in ipairs(stars.party) do
            assert(p.spark == rayCounts[i] + (has(shorts, i) and 0 or 1))
        end
        form(s, second)
        assert(impact(s, "chargeDrop", 1).raid.discharged == (15 ~ shorts) and s.miss == 0)
        assert(impact(s, "cage", 1).miss == 0)
        for _, p in ipairs(s.party) do
            assert(p.hp == 12 and p.sparkEnd == 0)
        end
    end
end
assert(
    count(groups) == 6
        and count(stackPairs) == 6
        and count(orientations) == 4
        and count(variants) > 150
)
for _, set in ipairs(wavePairs) do
    assert(count(set) == 6)
end
-- Seed 1 starts with rays on P2 and P3. P1 can stand in P2's ray past its nominal target.
local s = E.new(0, 0, 1, false)
clock(s)
local a, b = s.party[1], s.party[2]
a.x, a.y = b.x * 1.25, b.y * 1.25
local peer = impact(s, "chargeRay", 0)
assert(peer.raid.beamHit == 7 and peer.party[1].spark == 1)
-- Two collinear beams give two hits to everyone they pass through, including the marked players.
s = E.new(0, 0, 1, false)
clock(s)
for i, p in ipairs(s.party) do
    p.x, p.y = i * 0.19, 0
end
peer = impact(s, "chargeRay", 0)
assert(peer.raid.beamHit == 15 and peer.raid.beamTwice == 15 and peer.party[1].spark == 2)
-- Swap 2 and 3 in the first discharge: the large blast hits both waiting longs and charges them.
local function throughRays()
    local s = E.new(0, 0, 1, false)
    clock(s)
    for beat = 0, 3 do
        impact(s, "chargeRay", beat)
    end
    form(s, first)
    return s
end
s = throughRays()
a, b = s.party[1], s.party[2]
a.x, a.y, b.x, b.y = b.x, b.y, a.x, a.y
local previous = s.party[3].spark
peer = impact(s, "chargeDrop")
assert(peer.miss == 12 and peer.party[3].spark == previous + 1 and peer.party[4].bleedStacks == 1)
-- Resolve all four in one puddle: two actual simultaneous stars on each long, both are lethal.
s = throughRays()
impact(s, "chargeDrop")
for _, p in ipairs(s.party) do
    p.x, p.y = M.cleave(s, half) * 0.55, 0
end
local prior = s.party[3].spark
local miss, fatal = M.raid.hit(M, s, half)
assert(miss == 15 and fatal == 15 and s.party[3].spark == prior + 2)
-- Death at grant and death/raise between waves cannot create phantom long markers.
s = E.new(0, 0, 1, false)
s.party[3].hp = 0
clock(s)
assert(s.party[3].sparkEnd == 0)
s = throughRays()
impact(s, "chargeDrop")
E.damage(s, 3, 12, s.party[3])
s.party[3].hp = 6
form(s, half)
for i, p in ipairs(s.party) do
    p.x, p.y = M.cleave(s, half) * 0.56, ({ -0.5, 0.5, 0, 0.5 })[i]
end
peer = impact(s, "halve")
assert(peer.raid.starMarks == 8 and peer.miss == 0 and peer.party[3].sparkEnd == 0)
print(
    ("PASS 512 four-seat pulls, %d distinct assignments, both star branches, voluntary partners, clipped beams, overload geometry, death/raise and LAN snapshots"):format(
        count(variants)
    )
)
