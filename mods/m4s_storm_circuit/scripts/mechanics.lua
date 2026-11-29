local P = include("scripts/patterns")
local Deck = include("scripts/deck")
local M = { pattern = P, raid = include("scripts/raid_status") }
local abs, pi, sin, cos = math.abs, math.pi, math.sin, math.cos
local function side(i)
    return i % 2 == 1 and -1 or 1
end
function M.role(s, i)
    return (i - 1 + s.order) % 4
end
M.sunrise = P.sun
function M.mine(s, i)
    local r = (P.roll(s, 110, 4) + i) % 4
    return (r % 2 == 0 and -1 or 1) * 0.5, (r < 2 and -1 or 1) * 0.5
end
function M.mineBeam(s, tile, beat)
    local x, y = M.mine(s, tile)
    local safeX, safeY = M.mine(s, 0)
    local weak = x * safeX > 0 and y * safeY > 0 or x * safeX < 0 and y * safeY < 0
    -- One weak mine per side. Only the western weak mine receives the last pair of rays.
    local weakBeat = x < 0 and 3 or (1 + P.roll(s, 117, 2))
    return weak == (beat == weakBeat)
end
function M.charged(s, e, i)
    return M.role(s, i) // 2 == ((e.pattern + P.roll(s, e.kind == "bomb" and 453 or 179, 2)) % 2)
end
function M.outer(s, e)
    return (P.roll(s, 74, 2) + e.pattern) % 2 == 0
end
function M.near(s, e)
    return (P.roll(s, 75, 2) + e.pattern) % 2 == 0
end
function M.clawMiddle(s, e)
    return P.roll(s, e.group, 2) == 0
end
function M.cleave(s, e)
    return P.roll(s, e.group, 2) == 0 and -1 or 1
end
local function strip(s)
    return s.floor == "West" or s.floor == "East"
end
function M.stack(s, e)
    return e.kind == "pair"
        or e.kind == "swordPair"
        or e.kind == "exaflare"
        or (e.kind == "replicas" and P.midStack(s, e))
        or (e.kind == "mine" and P.roll(s, 134, 2) == 0)
        or (e.kind == "halve" and P.roll(s, 189, 2) == 0)
end
function M.anchor(s, e)
    if strip(s) and e.kind ~= "restore" then
        return P.strip(s) * 0.74, 0
    end
    return 0, e.anchor == "north" and -0.73 or 0
end
function M.polarity(s, e, i)
    local lane = P.roll(s, 249 + e.pattern, 2) == 0 and -1 or 1
    return M.raid.positive(M, s, i) and lane or -lane
end
function M.swordAngle(s, e)
    return (P.roll(s, 743, 3) + e.pattern) % 3 * pi / 3
end
function M.safe(s, e, i, x, y)
    local k, n = e.kind, e.pattern
    if not P.walkable("Full", x, y) or Deck.touchesGap(s.floor, x, y) then
        return false
    end
    if e.name == "Azure Thunder" and Deck.touchesGap("Circle", x, y, Deck.isaacFootRadius) then
        return false
    end
    if k == "cage" then
        return M.raid.capacitors.cageSafe(s, n, x, y)
    elseif k == "wave" then
        return P.waveSafe(s, e, x, y)
    elseif k == "flight" or k == "electrifying" or k == "fork" then
        return P.huntSafe(s, k, x, y)
    elseif k == "ring" then
        local d = P.distance(x, y, 0, 0)
        return M.outer(s, e) and d > 0.59 or not M.outer(s, e) and d < 0.53
    elseif k == "mine" then
        local a, b = M.mine(s, 0)
        return x * a > 0.012 and y * b > 0.012
    elseif k == "halve" then
        return x * M.cleave(s, e) > 0.035
    elseif k == "clones" or k == "puddles" then
        local sx, sy = P.twilight(s, e.pattern)
        if x * sx < 0.035 or y * sy < 0.035 then
            return false
        end
        if
            k == "clones"
            and (M.clawMiddle(s, e) and abs(x) < 0.34 or not M.clawMiddle(s, e) and abs(x) > 0.35)
        then
            return false
        end
        if k == "puddles" then
            for _, p in ipairs(s.puddles) do
                if P.distance(x, y, p[1], p[2]) < 0.26 then
                    return false
                end
            end
        end
    elseif k == "barrage" or k == "collapse" then
        return x * P.strip(s) > 0.50
    elseif k == "polarity" then
        return y * M.polarity(s, e, i) > 0.15
    elseif k == "claw" then
        return M.clawMiddle(s, e) and abs(x) > 0.34 or not M.clawMiddle(s, e) and abs(x) < 0.35
    elseif k == "replicas" then
        return P.midSafe(s, e, x, y)
    elseif k == "split" then
        return not Deck.touchesGap("Split", x, y, Deck.isaacFootRadius)
    elseif k == "tower" then
        for j = 1, 4 do
            local u, v = P.swordTower(j)
            if P.distance(x, y, u, v) < 0.24 then
                return true
            end
        end
        return false
    elseif k == "chain" then
        local step = P.chainStep(s, n)
        if x * step.side > 0 then
            for _, row in ipairs(step.charged) do
                local u, v = P.chainRod(step.side, row)
                if P.worldDistanceSquared(x, y, u, v) <= P.chainRadius ^ 2 then
                    return false
                end
            end
        end
        return true
    elseif k == "sword" or k == "swordPair" then
        local a = M.swordAngle(s, e)
        local d = abs(x * cos(a) + y * sin(a))
        return d > 0.12 and abs(d - 0.66) > 0.13
    elseif k == "sunrise" then
        local task, u, v, tx, ty = P.sun(s, e, i)
        if task == "cannon" then
            local dx, dy = x - u, y - v
            if dx * u + dy * v <= 0.035 then
                return false
            end
            for j = 1, 4 do
                local other, px, py = P.sun(s, e, j)
                if other == "tower" and P.rayHits(u, v, dx, dy, px, py, 0.25) then
                    return false
                end
            end
            return true
        end
        for j = 1, 4 do
            local other, px, py = P.sun(s, e, j)
            if other == "tower" and P.distance(x, y, px, py) < 0.225 then
                return true
            end
        end
        return false
    elseif k == "launch" then
        return y > 0.40 and abs(x) < y * 0.74
    elseif k == "tail" then
        local water, u, v = P.tail(s, e)
        if not water then
            return P.worldDistanceSquared(x, y, u, v) > P.tailFireRadius ^ 2
        end
        local tx, ty = P.tailLanding(x, y, u, v)
        return P.walkable("Full", tx, ty, 0.045)
            and not Deck.touchesGap(s.floor, tx, ty, Deck.isaacFootRadius, x, y)
    elseif k == "exaflare" then
        return P.fireSafe(s, P.fireBeat(e.hit), x, y)
    end
    return true
end
function M.guidance(s, e, i, x, y, u, v, joltGuide)
    if not M.safe(s, e, i, x, y) then
        return false
    end
    local k = e.kind
    if k == "pulse" then
        local ox, oy = M.anchor(s, e)
        local dx, dy = (x - ox) * P.arenaAspect, y - oy
        if dx * dx + dy * dy < 0.15 ^ 2 then
            return false
        end
        local phase = P.pulseDegrees(s, e)
        local degrees = (math.deg(math.atan(dy, dx)) - phase) % 90
        local lane = math.floor(degrees / 10 + 0.5) % 9
        return lane < 2 or math.abs((degrees + 5) % 10 - 5) > 3.8
    end
    if k == "bombLine" or k == "bombPass" then
        return M.raid.bombGuidance(s, k, i, x, y)
    end
    if k == "raidStack" and s.raid.stack then
        local t = s.party[s.raid.stack]
        return P.distance(x, y, t.x, t.y) < 0.23 or u and P.distance(x, y, u, v) < 0.14
    end
    if k == "jolt" then
        return (joltGuide or M.raid.joltGuide(M, s, e, i))(x, y)
    end
    if k == "electron" or k == "electrifying" or k == "fork" then
        return u and P.distance(x, y, u, v) < 0.17
    end
    if k == "chargeDrop" then
        return u and M.raid.capacitors.cellRange(x, y, u, v) == 0
    end
    if k == "halve" then
        return M.raid.capacitors.starGuidance(s, e, i, M.stack(s, e), x, y, u, v)
    end
    if M.stack(s, e) then
        local p = s.party[P.partner(i)]
        -- Show both the formation and where a partner has actually moved.
        return p.hp > 0 and P.distance(x, y, p.x, p.y) < 0.235
            or (u and P.distance(x, y, u, v) < 0.22)
    elseif k == "spread" or k == "replicas" or k == "wave" and e.pattern == 5 then
        for j, p in ipairs(s.party) do
            local marked = k ~= "wave" or P.marked(s, e, i) or P.marked(s, e, j)
            if marked and j ~= i and p.hp > 0 and P.distance(x, y, p.x, p.y) < 0.265 then
                return false
            end
        end
    elseif k == "wave" and e.pattern == 6 then
        local partner = s.party[P.partner(i)]
        if u and P.distance(x, y, u, v) < 0.13 then
            return true
        end
        if partner.hp <= 0 then
            return false
        end
        local fx, fy, bx, by = x, y, partner.x, partner.y
        if P.marked(s, e, i) then
            fx, fy, bx, by = bx, by, fx, fy
        end
        return P.rayHits(0, 0, bx, by, fx, fy, 0.14)
            and P.distance(fx, fy, 0, 0) + 0.055 < P.distance(bx, by, 0, 0)
    end
    return true
end
local function bestPoint(s, e, i, x, y)
    if M.safe(s, e, i, x, y) then
        return x, y
    end
    local score, bx, by = math.huge, x, y
    for col = -8, 8 do
        for row = -8, 8 do
            local u, v = col / 9, row / 9
            local d = (x - u) ^ 2 + (y - v) ^ 2
            if
                d < score
                and M.safe(s, e, i, u, v)
                and M.safe(s, e, i, u + 0.035, v)
                and M.safe(s, e, i, u - 0.035, v)
                and M.safe(s, e, i, u, v + 0.035)
                and M.safe(s, e, i, u, v - 0.035)
            then
                bx, by, score = u, v, d
            end
        end
    end
    return bx, by
end
-- One suggested formation for learning. Resolution always uses actual positions.
function M.marker(s, e, i)
    local k, n, sg = e.kind, e.pattern, side(i)
    local sx, sy = M.raid.suggest(M, s, e, i)
    if sx then
        return sx, sy, 0.14
    end
    local row = i <= 2 and -1 or 1
    local x, y = sg * 0.57, row * 0.52
    if e.name == "Azure Thunder" then
        -- Use the open projectile lane nearest this seat on the surviving round deck.
        local ox, oy = M.anchor(s, e)
        local gap = P.pulseDegrees(s, e) + 5
        local facing = 90 - sg * 12
        local angle = math.rad(gap + 90 * math.floor((facing - gap) / 90 + 0.5))
        local distance = i <= 2 and 0.54 or 0.76
        return ox + cos(angle) * distance / P.arenaAspect, oy + sin(angle) * distance, 0.12
    end
    if
        k == "pulse"
        or k == "charge"
        or k == "shift"
        or k == "restore"
        or k == "tailTell"
        or k == "midnightTell"
        or k == "twilightTell"
        or k == "brand"
        or k == "mineTell"
        or k == "enrage"
    then
        return
    end
    if k == "sunrise" then
        local _, _, _, tx, ty = P.sun(s, e, i)
        return tx, ty, 0.22
    end
    if k == "replicas" and P.wing(s, e) then
        local index = M.stack(s, e) and (i % 2 == 1 and 1 or 3) or i
        local u, v = P.clone(s, e, index)
        return u, v, 0.15
    end
    if k == "wave" then
        local a = P.waveAngle(s, e) + pi / 8 + (sg == -1 and pi or 0)
        local r = P.marked(s, e, i) and 0.70 or 0.37
        return cos(a) * r, sin(a) * r, 0.12
    elseif k == "ring" then
        local bait = M.role(s, i) == n
        local r = M.outer(s, e) and (M.near(s, e) == bait and 0.65 or 0.86)
            or (M.near(s, e) == bait and 0.25 or 0.47)
        return sg * r * 0.707, row * r * 0.707, 0.12
    elseif k == "polarity" then
        x, y = P.strip(s) * 0.75, M.polarity(s, e, i) * 0.5
    elseif k == "chain" or k == "chainTell" then
        local member = s.party and s.party[i]
        if member and abs(member.x) > P.splitInnerEdge then
            sg = member.x < 0 and -1 or 1
        end
        local beat = P.chainStep(s, n).side == sg and n or n + 1
        local step = P.chainStep(s, beat)
        if not step or (k == "chainTell" and P.chainPreview(e, s.frame or e.hit) < beat) then
            return
        end
        local _, y = P.chainRod(step.side, step.safe)
        return sg * 0.875, y, 0.12
    elseif k == "tower" or k == "split" then
        x, y = P.swordTower(i)
        return x, y, 0.24
    elseif k == "barrage" or k == "collapse" then
        x = P.strip(s) * (i <= 2 and 0.62 or 0.85)
    elseif k == "launch" then
        x, y = sg * 0.24, 0.72
    elseif k == "exaflare" then
        x, y = P.firePath(s, i, e.hit)
    elseif k == "mine" then
        local u, v = M.mine(s, 0)
        x, y = u + (i % 2 == 0 and 0.17 or -0.17), v + (M.stack(s, e) and 0 or row * 0.16)
    elseif k == "bomb" then
        x, y =
            sg * (M.charged(s, e, i) and 0.74 or 0.24), row * (M.charged(s, e, i) and 0.65 or 0.22)
    elseif k == "tail" then
        local water, u, v = P.tail(s, e)
        -- Stand just inside the lit emitter to cross the south deck on the push.
        x, y = water and u * 0.79 or -u, water and v or 0.55
    elseif M.stack(s, e) then
        x, y = sg * 0.60, 0.12
    end
    if strip(s) then
        x = P.strip(s) * (M.stack(s, e) and 0.74 or (i <= 2 and 0.59 or 0.89))
        if k ~= "polarity" then
            y = sg * 0.53
        end
    end
    x, y = bestPoint(s, e, i, x, y)
    return x, y, 0.16
end
function M.castName(s, e, i)
    local k = e.kind
    if k == "ring" then
        if e.pattern == 0 then
            return M.outer(s, e) and "Widening Witch Hunt" or "Narrowing Witch Hunt"
        end
        return M.outer(s, e) and "Lightning Vortex" or "Thundering"
    elseif k == "tail" then
        return P.tail(s, e) and "Switch of Tides" or "Tail Thrust (fire)"
    elseif k == "replicas" then
        return M.stack(s, e) and "Wicked Flare" or "Wicked Spark"
    elseif k == "electron" then
        local role = M.raid.electronRole(M, s, e.pattern, i)
        return role == "Donut" and "Roundhouse Current"
            or role == "Circle" and "Spinning Current"
            or "Axe Current"
    elseif k == "sunrise" then
        local task, _, _, _, _, positive = P.sun(s, e, i)
        return task == "tower" and "Soaring Soulpress"
            or (positive and "Negatron Stream" or "Positron Stream")
    end
    return e.name
end
function M.hint(s, e, i)
    local k = e.kind
    if k == "chainTell" then
        return "Remember the unlinked swords on your side"
    elseif k == "chain" then
        return "Move beside each unlinked sword in order"
    end
    if k == "bombLine" then
        return "Intercept the line; spread the blasts"
    end
    if k == "bombPass" then
        return "Receive by touch, then move out"
    end
    if k == "jolt" then
        return e.pattern == 0 and "Closest two stack" or "First pair out, new pair stack"
    end
    if k == "chargeRay" or k == "capacitors" then
        return "Count the beams that hit you"
    elseif k == "chargeDrop" then
        return "Two hits close, three hits far"
    elseif k == "halve" then
        return M.stack(s, e) and "Pair one short with one long" or "Spread on the safe half"
    end
    if k == "electron" then
        return "Read your electrical status"
    end
    if k == "raidStack" then
        return "Group up on the marked player"
    end
    if k == "pulse" then
        return "Dodge through the gaps"
    end
    if k == "electrifying" then
        return "Dodge the lit lines and spread"
    end
    if k == "fork" then
        local far = P.roll(s, 57, 2) == 1
        if M.raid.forked(s, i) then
            return far and "Carry lightning close and spread" or "Carry lightning far and spread"
        end
        return far and "Bait far and spread" or "Bait close and spread"
    end
    if k == "wave" then
        if e.pattern == 5 then
            return "Spread for the marks"
        end
        if e.pattern == 6 then
            return P.marked(s, e, i) and "Behind your partner" or "Intercept in front"
        end
        return "Sidestep the fan"
    end
    if k == "sunrise" then
        return P.sun(s, e, i) == "tower" and "SOAK your single tower" or "BAIT your cannon outwards"
    end
    if k == "ring" then
        return M.outer(s, e) and "OUT of the ring" or "IN to the center"
    end
    if k == "exaflare" then
        return "Move with your partner"
    end
    if k == "launch" then
        return "Aim for the south platform"
    end
    if k == "tail" then
        return P.tail(s, e) and "Ride the water knockback" or "Avoid the fire tail"
    end
    if M.stack(s, e) then
        return "Stack with your partner"
    end
    if k == "replicas" or k == "spread" then
        return "Spread apart"
    end
    return "Read the arena"
end
-- Inspect one snapshot of all four players before applying any damage.
function M.resolve(s, e, pos)
    local failed = {}
    local fatal, live, bleed, emptyTowers = 0, 0, 0, 0
    local function fail(i)
        if i and #pos[i] > 0 then
            failed[i] = true
        end
    end
    local function near(i, j, r)
        return #pos[i] > 0
            and #pos[j] > 0
            and P.distance(pos[i][1], pos[i][2], pos[j][1], pos[j][2]) < r
    end
    local k = e.kind
    local waterTail = k == "tail" and P.tail(s, e)
    local fall = k == "collapse" or k == "split" or k == "launch" or e.name == "Azure Thunder"
    for i, p in ipairs(pos) do
        if #p > 0 then
            local mask = 1 << (i - 1)
            live = live | mask
            -- A water knockback resolves its fall when the moving feet actually reach the void.
            if not waterTail and not M.safe(s, e, i, p[1], p[2]) then
                fail(i)
                if fall then
                    fatal = fatal | mask
                end
            end
        end
    end
    local spreads = k == "spread"
        or (k == "replicas" or k == "mine") and not M.stack(s, e)
    -- The live long timers select the marked stars in the capacitor resolver.
    local fixedStacks = k ~= "halve" and M.stack(s, e)
    local hits = 0
    for i, p in ipairs(pos) do
        if #p > 0 then
            -- Two simultaneous marked stacks/spreads carry the same vulnerability.
            local marked = spreads
                or (
                    fixedStacks
                    and (k ~= "exaflare" and i <= 2 or k == "exaflare" and P.marked(s, e, i))
                )
            if marked then
                local radius = spreads and 0.265 or 0.235
                for j = 1, 4 do
                    if i == j or near(i, j, radius) then
                        local mask = 1 << (j - 1)
                        fatal = fatal | (hits & mask)
                        hits = hits | mask
                    end
                end
            end
            if k == "exaflare" then
                local group = {}
                for j = 1, 4 do
                    if j == i or near(i, j, 0.235) then
                        group[#group + 1] = j
                    end
                end
                if
                    #group ~= 2
                    or P.marked(s, e, group[1]) == P.marked(s, e, group[2] or group[1])
                then
                    fail(i)
                end
            elseif fixedStacks then
                if not near(i, P.partner(i), 0.235) then
                    fail(i)
                end
                for j = 1, 4 do
                    if j ~= i and j ~= P.partner(i) and near(i, j, 0.28) then
                        fail(i)
                        fail(j)
                    end
                end
            elseif
                spreads
                or (k == "wave" and e.pattern == 5 and P.marked(s, e, i))
                or (k == "bomb" and M.charged(s, e, i))
            then
                for j = 1, 4 do
                    if j ~= i and near(i, j, 0.265) then
                        fail(i)
                        fail(j)
                    end
                end
            elseif k == "wave" and e.pattern == 6 and P.marked(s, e, i) then
                local d = P.distance(p[1], p[2], 0, 0)
                local guard, nearest = nil, d - 0.055
                for j, v in ipairs(pos) do
                    if j ~= i and #v > 0 and P.rayHits(0, 0, p[1], p[2], v[1], v[2], 0.14) then
                        local range = P.distance(v[1], v[2], 0, 0)
                        if range < nearest then
                            guard, nearest = j, range
                        end
                    end
                end
                if not guard or P.marked(s, e, guard) then
                    fail(i)
                    if guard then
                        fail(guard)
                    end
                end
                -- Only the front body takes the unshared hit. A marked player behind
                -- a guard survives even when that guard is also vulnerable.
                local front = 1 << ((guard or i) - 1)
                if s.raid and s.raid.waveEnd and s.raid.waveEnd > e.hit then
                    fatal = fatal | (front & (s.raid.waveMask or 0))
                end
                for j, v in ipairs(pos) do
                    if
                        j ~= i
                        and j ~= guard
                        and #v > 0
                        and P.rayHits(0, 0, p[1], p[2], v[1], v[2], 0.14)
                    then
                        fail(j)
                    end
                end
            end
        end
    end
    if k == "split" then
        local sides = { [-1] = {}, [1] = {} }
        for i, p in ipairs(pos) do
            if #p > 0 and not Deck.touchesGap("Split", p[1], p[2], Deck.isaacFootRadius) then
                local members = sides[p[1] < 0 and -1 or 1]
                members[#members + 1] = i
            end
        end
        for _, members in pairs(sides) do
            if #members > 2 then
                for _, i in ipairs(members) do
                    fail(i)
                end
            end
        end
    elseif k == "tower" or k == "sunrise" then
        local beams, expiring, charges = 0, 0, { 0, 0, 0, 0 }
        for j = 1, 4 do
            local task, u, v
            if k == "tower" then
                task = "tower"
                u, v = P.swordTower(j)
            else
                task, u, v = P.sun(s, e, j)
            end
            if task == "tower" then
                local occupants = {}
                for i, p in ipairs(pos) do
                    if #p > 0 and P.distance(p[1], p[2], u, v) < 0.225 then
                        occupants[#occupants + 1] = i
                    end
                end
                if #occupants == 0 then
                    emptyTowers = emptyTowers + 1
                elseif #occupants > 1 then
                    for _, i in ipairs(occupants) do
                        fail(i)
                    end
                elseif k == "sunrise" and P.sun(s, e, occupants[1]) ~= "tower" then
                    fail(occupants[1])
                    fail(j)
                end
            else
                expiring = expiring | (1 << (j - 1))
                local _, _, _, _, _, assignedPositive = P.sun(s, e, j)
                local target, d = nil, math.huge
                for i, p in ipairs(pos) do
                    if #p > 0 then
                        local dist = P.distance(p[1], p[2], u, v)
                        if dist < d then
                            target, d = i, dist
                        end
                    end
                end
                if target ~= j then
                    fail(j)
                    fail(target)
                end
                if target then
                    local p = pos[target]
                    for i, q in ipairs(pos) do
                        if
                            #q > 0
                            and (
                                i == target or P.rayHits(u, v, p[1] - u, p[2] - v, q[1], q[2], 0.14)
                            )
                        then
                            local mask = 1 << (i - 1)
                            fatal = fatal | (beams & mask)
                            beams = beams | mask
                            local _, _, _, _, _, victimPositive = P.sun(s, e, i)
                            charges[i] = charges[i]
                                + (victimPositive == assignedPositive and -1 or 1)
                            if i ~= target then
                                fail(target)
                                fail(i)
                            end
                        end
                    end
                end
            end
        end
        if emptyTowers > 0 then
            bleed = live
        end
        if k == "sunrise" then
            local stacks = s.raid.sunStacks or { 1, 1, 1, 1 }
            for i = 1, 4 do
                if stacks[i] > 0 then
                    stacks[i] = math.max(0, stacks[i] + charges[i])
                    if stacks[i] > 0 then
                        fatal = fatal | (expiring & live & (1 << (i - 1)))
                    end
                end
            end
            s.raid.sunStacks = stacks
        end
    elseif k == "ring" then
        local bait, score = nil, -math.huge
        for i, p in ipairs(pos) do
            if #p > 0 then
                local d = (p[1] ^ 2 + p[2] ^ 2) * (M.near(s, e) and -1 or 1)
                if d > score then
                    bait, score = i, d
                end
            end
        end
        if bait then
            if e.pattern == 0 then
                s.hunted = 0
            end
            local bit = 1 << (bait - 1)
            s.hunted = (s.hunted or 0) | bit
            for j = 1, 4 do
                if j ~= bait and near(bait, j, 0.235) then
                    fail(j)
                end
            end
            s.bait = bait
        end
    end
    local mask = 0
    for i in pairs(failed) do
        mask = mask | (1 << (i - 1))
    end
    return mask | fatal | bleed, fatal, bleed, emptyTowers
end
return M
