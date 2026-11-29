-- Play representative casts through the authoritative update and compare both peer views.
local root = "mods/m4s_storm_circuit/"
function include(name)
    return dofile(root .. name .. ".lua")
end
local T, M = include("scripts/timeline"), include("scripts/mechanics")
local R, P = M.raid, M.pattern
local E = include("scripts/encounter")(T, M, include("scripts/skills")(T.hz))
local S, codec = include("scripts/snapshot"), dofile("../isaac-lan/src/bridge/api/codec.lua")
local function event(kind, n)
    for i, e in ipairs(T.events) do
        if e.kind == kind and e.pattern == (n or 0) then
            return e, i
        end
    end
    error(kind)
end
local function pos(s, i, x, y)
    s.party[i].x, s.party[i].y = x, y
end
local function step(s)
    local b = {}
    for i, p in ipairs(s.party) do
        b[i] = { x = p.x, y = p.y, rx = 320, ry = 240, busy = false }
    end
    E.step(s, b)
end
local function snapshot(s)
    local wire = codec.encode(S.capture(s))
    assert(#wire <= 2048)
    return S.apply(codec.decode(wire))
end
for seed = 0, 15 do
    for _, guided in ipairs({ true, false }) do
        local s = E.new(seed % 4, 1, seed, guided)
        s.mode = "fight"
        local line, index = event("bombLine")
        s.index, s.frame = index, line.start - 1
        for i = 1, 4 do
            pos(s, i, i % 2 == 0 and 0.72 or -0.72, i < 3 and 0.5 or -0.5)
        end
        step(s)
        local first, spread = s.raid.line, s.raid.spread
        assert(first ~= spread)
        local cut, spare
        for i = 1, 4 do
            if i ~= first and i ~= spread then
                if cut then
                    spare = i
                else
                    cut = i
                end
            end
        end
        pos(s, first, 0, 0.85)
        pos(s, spread, -0.74, 0.62)
        pos(s, cut, 0, -0.16)
        pos(s, spare, 0.75, 0.53)
        step(s)
        assert(s.raid.line == cut and snapshot(s).raid.line == cut)
        -- A spare can wait on either side of the deck. Only a moving blast (or clipping
        -- another player with your own blast) makes a walkable cell dangerous.
        local function ground(e, seat, x, y)
            local u, v = M.marker(s, e, seat)
            return M.guidance(s, e, seat, x, y, u, v)
        end
        assert(ground(line, spare, -0.7, -0.65) and ground(line, spare, 0.75, 0.53))
        assert(not ground(line, spare, 0.22, -0.16) and ground(line, spare, 0.24, -0.16))
        assert(not ground(line, cut, 0.75, 0.53) and ground(line, cut, 0, -0.16))
        s.frame = line.hit - 1
        step(s)
        assert(s.miss == 0 and s.raid.carrier == cut and not s.raid.passed)
        local transfer = event("bombPass")
        assert(ground(transfer, spare, 0, -0.16) and ground(transfer, first, 0, -0.16))
        pos(s, spread, 0, -0.16)
        step(s)
        assert(s.raid.carrier == cut)
        pos(s, spread, -0.74, 0.62)
        pos(s, spare, 0, -0.16)
        step(s)
        assert(s.raid.carrier == spare and snapshot(s).raid.passed)
        assert(not ground(transfer, cut, 0.25, -0.16) and ground(transfer, cut, 0.27, -0.16))
        pos(s, first, 0, -0.16)
        step(s)
        assert(s.raid.carrier == spare)
        pos(s, first, 0, 0.85)
        pos(s, spare, 0.75, 0.53)
        local pass = event("bombPass")
        s.frame = pass.hit - 1
        step(s)
        assert(s.miss == 0 and s.party[spare].hp == 12 and not s.raid.carrier)
        s.raid.carrier, s.raid.passed, s.raid.original = cut, false, cut
        assert(R.hit(M, s, pass) == 1 << (cut - 1))
        s.raid.carrier, s.raid.passed = spare, true
        pos(s, first, 0.75, 0.53)
        local clipped, lethal = R.hit(M, s, pass)
        assert(clipped == 1 << (first - 1) and lethal == 0)
        s.raid.carrier = spare
        pos(s, first, 0, 0.85)
        pos(s, cut, 0.75, 0.53)
        clipped, lethal = R.hit(M, s, pass)
        assert(clipped == 1 << (cut - 1) and lethal == clipped)
        s.raid = {}
        s.floor = P.strip(s) < 0 and "West" or "East"
        R.begin(M, s, event("collapse"))
        for _, player in ipairs(s.party) do
            assert(player.ion == 3)
        end
        local receiver
        for beat = 0, 2 do
            local stream = event("polarity", beat)
            R.begin(M, s, stream)
            for i = 1, 4 do
                local x, y = M.marker(s, stream, i)
                pos(s, i, x, y)
            end
            assert(R.hit(M, s, stream) == 0)
            local debuff = event("electron", beat)
            for i = 1, 4 do
                local x, y = M.marker(s, debuff, i)
                pos(s, i, x, y)
                if R.electronRole(M, s, beat, i) == "Collider" then
                    receiver = i
                end
            end
            assert(R.hit(M, s, debuff) == 0)
        end
        assert(s.party[1].ion == 0 and snapshot(s).raid.ray == receiver)
        local emitter
        for i = 1, 4 do
            local k = R.electronRole(M, s, 2, i)
            if k == "Near" or k == "Far" then
                emitter = i
            end
        end
        local sign = P.strip(s)
        pos(s, emitter, sign * 0.59, -0.76)
        pos(s, receiver, sign * 0.91, -0.53)
        local first = true
        for i = 1, 4 do
            if i ~= emitter and i ~= receiver then
                pos(s, i, sign * 0.59, first and -0.70 or 0.79)
                first = false
            end
        end
        s.raid.colliderSeat = receiver
        local raidwide, _, bleed = R.hit(M, s, event("electron", 2))
        assert(raidwide == 15 and bleed == 15)
        s.floor = "Full"
        s.raid = {}
        R.hit(M, s, event("capacitors"))
        for beat = 0, 3 do
            local ray = event("chargeRay", beat)
            for i = 1, 4 do
                local x, y = M.marker(s, ray, i)
                pos(s, i, x, y)
            end
            R.hit(M, s, ray)
        end
        local counts = {}
        for i, p in ipairs(s.party) do
            counts[#counts + 1] = p.spark
        end
        table.sort(counts)
        assert(table.concat(counts) == "1223")
        for i = 1, 4 do
            pos(s, i, 0, 0)
        end
        assert(R.hit(M, s, event("chargeDrop")) == 15)
    end
end
print(
    "PASS 32 four-player assignments: intercepted tethers, eligible touch and single transfer, two-hit swap, three polarity stacks, conductor geometry, timed capacitor damage and LAN round-trip"
)
