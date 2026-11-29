-- Shared arena geometry. Coordinates run from -1 to 1 on the metal platform.
local P = {}
local platform = include("scripts/platform")
local sin, cos, abs, sqrt, pi = math.sin, math.cos, math.abs, math.sqrt, math.pi
-- Positions normalize each axis separately. Measure physical radii in half-depths.
P.arenaAspect = platform.columns / platform.rows
local southHalfRows = platform.southRows / 2
P.splitInnerEdge = 1 - 2 / platform.raidColumns
local bankCenter = (P.splitInnerEdge + 1) / 2
function P.worldDistanceSquared(x, y, u, v)
    return ((x - u) * P.arenaAspect) ^ 2 + (y - v) ^ 2
end
function P.roll(s, key, n)
    local h = ((s.seed or 0) ~ (key * 2654435761)) & 0xffffffff
    h = ((h ~ (h >> 16)) * 0x45d9f3b) & 0xffffffff
    h = ((h ~ (h >> 16)) * 0x45d9f3b) & 0xffffffff
    return (h ~ (h >> 16)) % n
end
function P.pulseDegrees(s, e)
    return P.roll(s, e.group, 24) * 15 + (e.pattern % 2) * 4
end
function P.distance(x, y, u, v)
    return sqrt((x - u) ^ 2 + (y - v) ^ 2)
end
-- Flight burns five channels into the floor. The middle three and the outer two
-- erupt on opposite beats, independently of the horizontal emitter alignment.
P.huntThin, P.huntWide = 0.095, 0.32
local huntColumns = {
    { -0.85, -0.45, -0.05, 0.35, 0.75 },
    { -0.75, -0.35, 0.05, 0.45, 0.85 },
}
local huntRows = {
    { -0.875, -0.375, 0.125, 0.625 },
    { -0.625, -0.125, 0.375, 0.875 },
}
function P.huntColumns(s)
    return huntColumns[1 + P.roll(s, 38, 2)]
end
function P.huntRows(s, flight)
    return huntRows[1 + P.roll(s, flight and 39 or 48, 2)]
end
function P.huntMiddle(s, followup)
    return (P.roll(s, 50, 2) == 0) ~= followup
end
function P.huntSafe(s, kind, x, y)
    local flight, followup = kind == "flight", kind == "fork"
    local middle = P.huntMiddle(s, followup)
    for j, col in ipairs(P.huntColumns(s)) do
        if flight or (j >= 2 and j <= 4) == middle then
            if abs(x - col) <= (flight and P.huntThin or P.huntWide) then
                return false
            end
        end
    end
    if not followup then
        if not flight and abs(x) <= P.huntThin then
            return false
        end
        for _, row in ipairs(P.huntRows(s, flight)) do
            if abs(y - row) <= P.huntThin then
                return false
            end
        end
    end
    return true
end
function P.turn(x, y, quarters)
    local n = quarters % 4
    if n == 1 then
        return -y, x
    end
    if n == 2 then
        return -x, -y
    end
    if n == 3 then
        return y, -x
    end
    return x, y
end
function P.strip(s)
    return P.roll(s, 230, 2) == 0 and -1 or 1
end
function P.walkable(floor, x, y, margin)
    local m = margin or 0
    if abs(x) > 1 - m or abs(y) > 1 - m then
        return false
    end
    if floor == "Circle" then
        return P.worldDistanceSquared(x, y, 0, 0) <= (1 - m) ^ 2
    end
    if floor == "West" then
        return x <= -0.5 - m
    end
    if floor == "East" then
        return x >= 0.5 + m
    end
    return floor ~= "Split" or abs(x) >= P.splitInnerEdge + m
end
function P.ledge(floor, x, y)
    x, y = math.max(-0.92, math.min(0.92, x)), math.max(-0.92, math.min(0.92, y))
    if floor == "Circle" and P.worldDistanceSquared(x, y, 0, 0) > 0.87 ^ 2 then
        local d = sqrt(P.worldDistanceSquared(x, y, 0, 0))
        return x * 0.87 / d, y * 0.87 / d
    end
    if floor == "West" then
        x = math.min(-0.56, x)
    elseif floor == "East" then
        x = math.max(0.56, x)
    elseif floor == "Split" and abs(x) < P.splitInnerEdge + 0.06 then
        x = (x < 0 and -1 or 1) * (P.splitInnerEdge + 0.06)
    end
    return x, y
end
function P.waveAngle(s, e)
    return ((e.pattern - 1 + P.roll(s, 310 + e.group, 2)) % 2) * pi / 8
end
function P.waveSafe(s, e, x, y)
    local d = P.distance(x, y, 0, 0)
    local a = (math.atan(y, x) - P.waveAngle(s, e) + pi / 8) % (pi / 4) - pi / 8
    return d > 0.09 and abs(a) > pi / 16
end
function P.marked(s, e, seat)
    local pair = (seat - 1) % 2
    return (seat - 1) // 2 == P.roll(s, 812 + e.group * 2 + pair, 2)
end
function P.partner(i)
    return (i + 1) % 4 + 1
end
function P.wing(s, e)
    return P.roll(s, 5471 + e.pattern, 2) == 1
end
function P.midStack(s, e)
    return (P.roll(s, 5473, 2) + e.pattern) % 2 == 0
end
function P.clone(s, e, i)
    local a = (i - 1) * pi / 2 + ((P.roll(s, 5474, 2) + e.pattern) % 2) * pi / 4
    return 0.80 * cos(a) / P.arenaAspect, 0.80 * sin(a)
end
function P.midSafe(s, e, x, y)
    local wing = P.wing(s, e)
    for i = 1, 4 do
        local u, v = P.clone(s, e, i)
        if wing then
            if P.worldDistanceSquared(x, y, u, v) < 0.26 ^ 2 then
                return true
            end
        elseif abs(x * v - y * u) * P.arenaAspect / 0.80 < 0.14 then
            return false
        end
    end
    return not wing
end
function P.twilight(s, beat)
    return P.roll(s, 5070 + beat * 2, 2) == 0 and -1 or 1,
        P.roll(s, 5071 + beat * 2, 2) == 0 and -1 or 1
end
function P.sun(s, e, seat)
    local r = (seat - 1 + (s.order or 0)) % 4
    local first = P.roll(s, 7041, 2)
    -- One yellow and one blue player in each duration group.
    local short = (r // 2 == first)
    local positive = (r % 2 == P.roll(s, 7042 + r // 2, 2))
    local index = positive and 1 or -1
    local quarter = P.roll(s, 7043 + e.pattern, 4)
    if short == (e.pattern == 0) then
        local x, y = P.turn(index * 0.54, index * 0.47, quarter)
        -- Leave room for Isaac's feet next to the stepped edge in either orientation.
        local tx, ty = P.turn(index * 0.65, index * 0.55, quarter)
        return "cannon", x / P.arenaAspect, y, tx / P.arenaAspect, ty, positive, short
    end
    local x, y = P.turn(index * 0.68, 0, quarter)
    return "tower", x / P.arenaAspect, y, x / P.arenaAspect, y, positive, short
end
function P.rayHits(x, y, dx, dy, px, py, width)
    local length = P.distance(dx, dy, 0, 0)
    if length < 0.015 then
        return false
    end
    local u, v = (px - x), (py - y)
    return u * dx + v * dy >= 0 and abs(u * dy - v * dx) < width * length
end
function P.tail(s, e)
    local side = (P.roll(s, e.group + 1, 2) + e.pattern) % 2 == 0 and -1 or 1
    return P.roll(s, e.group + 2, 2) == 1, side * 0.50, 0
end
-- A large tile is 10 yalms. Switch of Tides pushes 25 yalms in the world direction.
local tailPush = 2.5 / southHalfRows
P.tailFireRadius = 1.8 / southHalfRows
function P.tailLanding(x, y, ox, oy)
    if x == ox and y == oy then
        return x + (ox < 0 and tailPush or -tailPush) / P.arenaAspect, y
    end
    local dx, dy = x - ox, y - oy
    local scale = tailPush / sqrt(P.worldDistanceSquared(x, y, ox, oy))
    return x + dx * scale, y + dy * scale
end
function P.push(x, y, ox, oy, strength)
    local dx, dy = x - ox, y - oy
    local d = math.max(0.001, P.distance(dx, dy, 0, 0))
    return x + dx / d * strength, y + dy / d * strength
end
-- Four independent trains. East and west each get a lane in which fire moves away.
P.fireStart = 426 * 30
P.fireInterval = 20
P.fireSteps = 8
function P.fire(s, row, beat)
    local out = (row - 1 + P.roll(s, 4261, 4)) % 4 < 2
    local dx = out and 1 or -1
    return dx * (-0.91 + 0.26 * beat), -0.72 + (row - 1) * 0.48, dx
end
function P.firePath(s, seat, frame)
    local side = seat % 2 == 1 and -1 or 1
    for row = 1, 3 do
        local _, a, da = P.fire(s, row, 0)
        local _, b, db = P.fire(s, row + 1, 0)
        if da ~= db then
            if da ~= side then
                a, b = b, a
            end
            local t = math.min(1, math.max(0, (frame - P.fireStart - 44) / 44))
            return side * 0.76, a + (b - a) * t
        end
    end
end
function P.fireSafe(s, beat, x, y)
    for row = 1, 4 do
        local u, v = P.fire(s, row, beat)
        if P.distance(x, y, u, v) < 0.245 then
            return false
        end
    end
    return true
end
function P.fireBeat(frame)
    return math.max(0, math.min(P.fireSteps - 1, (frame - P.fireStart) // P.fireInterval))
end
-- Each outer column is one large tile wide. Chain Lightning has a 7-yalm radius.
P.chainRadius = 0.7 / southHalfRows
function P.chainRod(side, row)
    return side * bankCenter, (row - 2.5) * 0.5
end
function P.swordTower(seat)
    return P.chainRod(seat % 2 == 1 and -1 or 1, seat <= 2 and 1 or 4)
end
function P.chainPreview(e, frame)
    return math.min(e.links - 1, math.max(0, (frame - e.start) * e.links // (e.hit - e.start)))
end
local chainSeed, chainSteps
function P.chainStep(s, beat)
    local seed = s.seed or 0
    if seed ~= chainSeed then
        chainSeed, chainSteps = seed, {}
        local first = P.roll(s, 594, 2) == 0 and -1 or 1
        for offset = 0, 1 do
            local side = offset == 0 and first or -first
            local key = side < 0 and 6100 or 6160
            local rows = { 1, 2, 3, 4 }
            for i = #rows, 2, -1 do
                local j = 1 + P.roll(s, key + i, i)
                rows[i], rows[j] = rows[j], rows[i]
            end
            for round, safe in ipairs(rows) do
                local charged = {}
                for row = 1, #rows do
                    if row ~= safe then
                        charged[#charged + 1] = row
                    end
                end
                chainSteps[(round - 1) * 2 + offset] = { side = side, safe = safe, charged = charged }
            end
        end
    end
    return chainSteps[beat]
end
return P
