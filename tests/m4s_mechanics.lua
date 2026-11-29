-- Mechanic resolution, presentation-independent variants, native deck ownership and motion.
local root = "mods/m4s_storm_circuit/"
function include(name)
    return dofile(root .. name .. ".lua")
end
local T, M = include("scripts/timeline"), include("scripts/mechanics")
local P = M.pattern
local E = include("scripts/encounter")(T, M, include("scripts/skills")(T.hz))
local codec = dofile(arg[1] or "../isaac-lan/src/bridge/api/codec.lua")
local snap = include("scripts/snapshot")
local function cast(kind, beat, group)
    for _, e in ipairs(T.events) do
        if
            e.kind == kind
            and (not beat or e.pattern == beat)
            and (not group or e.group == group)
        then
            return e
        end
    end
    error(kind)
end
local function formations(s, e)
    local positions = {}
    for seat = 1, 4 do
        local x, y = M.marker(s, e, seat)
        positions[seat] = { x or (seat - 2.5) * 0.3, y or 0.4 }
    end
    return positions
end
local function bodyPositions(pos)
    local bodies = {}
    for i, p in ipairs(pos) do
        bodies[i] = { x = p[1], y = p[2], rx = 320, ry = 240, busy = false }
    end
    return bodies
end
local function impact(s, e, pos)
    for i, v in ipairs(T.events) do
        if v == e then
            s.index, s.cast = i, i
            break
        end
    end
    s.mode, s.frame = "fight", e.hit - 1
    E.step(s, bodyPositions(pos))
end
local function has(mask, i)
    return (mask & (1 << (i - 1))) ~= 0
end
local variations = {}
local largest = 0
for seed = 1, 40 do
    local s = E.new(seed % 4, 0, seed, true)
    local hard = E.new(seed % 4, 0, seed, false)
    for _, k in ipairs({ "wave", "sunrise", "replicas", "exaflare", "tail", "mine" }) do
        for _, e in ipairs(T.events) do
            if e.kind == k then
                local pos = formations(s, e)
                local result = M.resolve(s, e, pos)
                assert(
                    result == 0,
                    ("recommended %s/%d seed %d mask %d"):format(k, e.pattern, seed, result)
                )
                assert(M.resolve(hard, e, pos) == result)
            end
        end
    end
    local e = cast("wave", 6, 1)
    local pos = formations(s, e)
    local mark = P.marked(s, e, 1) and 1 or 3
    local front = P.partner(mark)
    pos[front], pos[mark] = pos[mark], pos[front]
    local miss = M.resolve(s, e, pos)
    assert(has(miss, front) and has(miss, mark) and not has(miss, 2) and not has(miss, 4))
    for _, kind in ipairs({ "sunrise", "replicas" }) do
        local first, second = cast(kind, 0), cast(kind, 1)
        if kind == "sunrise" then
            for i = 1, 4 do
                local a, _, _, _, _, color, short = P.sun(s, first, i)
                local b, _, _, _, _, c2, s2 = P.sun(s, second, i)
                assert(a ~= b and color == c2 and short == s2)
            end
            pos = formations(s, first)
            local bait, tower
            for i = 1, 4 do
                if P.sun(s, first, i) == "cannon" then
                    bait = i
                else
                    tower = i
                end
            end
            pos[bait], pos[tower] = pos[tower], pos[bait]
            assert(has(M.resolve(s, first, pos), bait))
        else
            assert(P.midStack(s, first) ~= P.midStack(s, second))
            variations[tostring(P.wing(s, first)) .. tostring(P.wing(s, second))] = true
        end
    end
    e = cast("tail", 0, 479)
    local water, ox, oy = P.tail(s, e)
    local positions = formations(s, e)
    impact(s, e, positions)
    if water then
        assert(s.moves[1] and s.moves[1].tx ~= positions[1][1])
        local m = s.moves[1]
        local function largeTiles(x, y, tx, ty)
            return math.sqrt(((tx - x) * 320) ^ 2 + ((ty - y) * 240) ^ 2) / 160
        end
        assert(math.abs(largeTiles(m.x, m.y, m.tx, m.ty) - 2.5) < 1e-8)
        for _, offset in ipairs({{0, 0}, {0.04, 0}, {0, 0.12}, {-0.03, 0.06}}) do
            local px, py = ox + offset[1], oy + offset[2]
            local tx, ty = P.tailLanding(px, py, ox, oy)
            assert(math.abs(largeTiles(px, py, tx, ty) - 2.5) < 1e-8)
            assert(M.safe(s, e, 1, px, py) == P.walkable(s.floor, tx, ty, 0.045))
        end
        local secondWater, nextX, nextY = P.tail(s, cast("tail", 1, 479))
        assert(secondWater and nextX == -ox and nextY == oy and oy == 0)
        local begin = E.motion(s, 1)
        assert(begin == positions[1][1])
        local finish = s.moves[1].tx
        s.frame = s.frame + 13
        assert(math.abs(E.motion(s, 1) - finish) < 0.001 and not s.moves[1])
        local x = ox < 0 and -0.93 or 0.93
        assert(not M.safe(s, e, 1, x, oy))
    else
        assert(not s.moves[1] and not M.safe(s, e, 1, ox, oy))
    end
    s.puddles = { { 0.1, 0.2 }, { 0.3, 0.4 }, { 0.5, 0.6 }, { 0.7, 0.8 } }
    s.hunted, s.bait, s.fireMiss, s.fireAt = 15, 1, 7, P.fireStart
    local raw = codec.encode(snap.capture(s))
    largest = math.max(largest, #raw)
    local copy = snap.apply(codec.decode(raw))
    assert(
        copy.guided == s.guided
            and copy.seed == s.seed
            and copy.miss == s.miss
            and copy.moves == nil
            and #copy.locked == 4
    )
end
local count = 0
for _ in pairs(variations) do
    count = count + 1
end
assert(count == 4)
local s = E.new(0, 0, 0, false)
local stack = cast("raidStack", 0)
M.raid.begin(M, s, stack)
local target = s.raid.stack
for _, m in ipairs(s.party) do
    m.x, m.y = 0.32, 0.43
end
assert(M.raid.hit(M, s, stack) == 0)
local out = target % 4 + 1
s.party[out].y = -0.73
assert(M.raid.hit(M, s, stack) == (1 << (out - 1) | 1 << (target - 1)))
local p
local wave = cast("wave", 5, 1)
p = formations(s, wave)
local target = P.marked(s, wave, 1) and 1 or 3
p[P.partner(target)] = p[target]
assert(has(M.resolve(s, wave, p), target))
local flare = cast("exaflare", 2)
p = formations(s, flare)
p[3] = { -0.1, 0.8 }
assert(has(M.resolve(s, flare, p), 1))
for i = 1, 7 do
    assert(cast("wave", i, 1) and cast("wave", i, 2))
end
local launch = cast("launch")
p = { { -0.1, 0.7 }, { 0.1, 0.7 }, { -0.3, 0.7 }, { 0.7, -0.4 } }
impact(s, launch, p)
assert(s.party[4].hp == 0 and s.party[1].hp == 12 and s.moves[1] and s.landings[4])
assert(s.moves[1].ty > p[1][2] and s.landings[1][2] < s.moves[1].ty)
-- A corpse already on the old deck transfers along with the living players.
local transit = E.new(0, 0, 0, false)
transit.party[3].hp, transit.party[3].x, transit.party[3].y = 0, -0.4, 0.2
impact(transit, launch, p)
local bodies = { {}, {}, {}, {} }
for i, b in ipairs(bodies) do
    b.x, b.y, b.rx, b.ry = p[i][1], p[i][2], 320, 240
end
for frame = launch.hit + 1, T.secondForm * T.hz - 1 do
    E.step(transit, bodies)
    assert(not E.targetable(transit) and E.cinematic(frame) and transit.cast == 0)
    for i, b in ipairs(bodies) do
        local x, y = E.motion(transit, i)
        if x then
            b.x, b.y = x, y
        end
        if frame >= T.landing * T.hz then
            assert(x == transit.landings[i][1] and y == transit.landings[i][2])
            assert(transit.party[i].x == x and transit.party[i].y == y)
        end
    end
end
E.step(transit, bodies)
assert(E.targetable(transit) and not transit.landings and not E.motion(transit, 1))
local split = cast("split")
assert(M.resolve(s, split, { { -0.7, 0 }, { 0.7, 0 }, { -0.6, 0.4 }, { 0.6, 0.4 } }) == 0)
assert(M.resolve(s, split, { { -0.7, 0 }, { -0.65, 0 }, { -0.6, 0.4 }, { 0.6, 0.4 } }) == 7)
local miss, fatal = M.resolve(s, split, { { -0.7, 0 }, { 0.45, 0 }, { -0.6, 0.4 }, { 0.6, 0.4 } })
assert(miss == 2 and fatal == 2)
do
    local windup, hits = cast("chainTell"), {}
    for _, event in ipairs(T.events) do
        if event.kind == "chain" then
            hits[#hits + 1] = event
        end
    end
    assert(#hits == 8 and windup.hit - windup.start == 16 * T.hz and hits[1].hit - windup.hit == 24)
    local starts, orders = {}, { [-1] = {}, [1] = {} }
    for seed = 0, 127 do
        local state = E.new(0, 0, seed, seed % 2 == 1)
        state.floor = "Split"
        local client = snap.apply(codec.decode(codec.encode(snap.capture(state))))
        local rows, previous = { [-1] = {}, [1] = {} }
        for i, e in ipairs(hits) do
            local step = P.chainStep(state, e.pattern)
            local shore, safe = step.side, step.safe
            assert(e.pattern == i - 1 and #step.charged == 3 and not rows[shore][safe])
            rows[shore][safe] = tostring(i)
            if previous then
                assert(shore == -previous and e.hit - hits[i - 1].hit == 81)
            else
                starts[shore] = true
            end
            previous = shore
            local _, y = P.chainRod(shore, safe)
            -- P1 deliberately takes the wrong row. P2 stays beside the unlinked sword,
            -- P3 and P4 stand directly opposite charged swords on the idle bank.
            for _, rod in ipairs(step.charged) do
                local u, v = P.chainRod(shore, rod)
                assert(rod ~= safe and M.safe(state, windup, 1, u, v))
                local positions = { { u, v }, { shore * 0.875, y }, { -u, v }, { -u, y } }
                for _, peer in ipairs({ state, client }) do
                    assert(M.resolve(peer, e, positions) == 1)
                    assert(M.guidance(peer, e, 1, -u, v) and not M.guidance(peer, e, 1, u, v))
                    peer.party[1].x = shore * 0.75
                    local mx, my = M.marker(peer, e, 1)
                    assert(mx * shore > 0 and my == y and M.safe(peer, e, 1, mx, my))
                end
            end
        end
        for shore = -1, 1, 2 do
            assert(#rows[shore] == 4)
            orders[shore][table.concat(rows[shore])] = true
        end
    end
    assert(starts[-1] and starts[1])
    for _, permutations in pairs(orders) do
        local count = 0
        for _ in pairs(permutations) do count = count + 1 end
        assert(count >= 20)
    end
    print("PASS eight alternating Chain Lightning strikes, four safe rows per bank, real hit masks and LAN snapshots")
end
assert(
    not E.cinematic(launch.hit - 1)
        and E.cinematic(T.secondForm * 30 - 1)
        and not E.cinematic(T.secondForm * 30)
)
print(
    "PASS both modes, 40 seeds, all midnight weapon orders, four-seat stacks, intercepts, moving fire, physical knockbacks and snapshot "
        .. largest
        .. " bytes"
)
