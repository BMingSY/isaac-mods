-- Positions and transfers are resolved on the host. The HUD reads the same state on every peer.
local P = include("scripts/patterns")
local C = include("scripts/capacitors")(P)
local R = {
    capacitors = C,
    huntRadius = 0.27, joltShareRadius = 0.24, joltLineWidth = 0.125,
    bombSpreadRadius = 0.30, bombBlastRadius = 0.34,
}
local hz = 30
local function bit(i)
    return 1 << (i - 1)
end
local function alive(s, i)
    return i and s.party[i] and s.party[i].hp > 0
end
local function livingMask(s)
    local mask = 0
    for i = 1, 4 do
        if alive(s, i) then
            mask = mask | bit(i)
        end
    end
    return mask
end
local function distanceSquared(x, y, p)
    return P.worldDistanceSquared(x, y, p.x, p.y)
end
local function distance(a, b)
    return distanceSquared(a.x, a.y, b)
end
local function ranked(s, origin, far, exclude)
    local seats = {}
    for i, p in ipairs(s.party) do
        if alive(s, i) and i ~= exclude then
            seats[#seats + 1] = i
        end
    end
    table.sort(seats, function(i, j)
        local a, b = distance(s.party[i], origin), distance(s.party[j], origin)
        if a == b then
            return i < j
        end
        if far then
            return a > b
        end
        return a < b
    end)
    return seats
end
local function corridorAt(origin, target, x, y, width)
    local dx, dy = (target.x - origin.x) * P.arenaAspect, target.y - origin.y
    x, y = (x - origin.x) * P.arenaAspect, y - origin.y
    local norm = math.sqrt(dx * dx + dy * dy)
    if norm < 0.001 then
        return false, 0
    end
    local along = (x * dx + y * dy) / norm
    return along > 0 and math.abs(x * dy - y * dx) <= width * norm, along
end
local function corridor(origin, target, p, width)
    return corridorAt(origin, target, p.x, p.y, width)
end
local function touches(s, who, radius)
    local mask = 0
    if not alive(s, who) then
        return mask
    end
    for i, p in ipairs(s.party) do
        if i ~= who and alive(s, i) and distance(s.party[who], p) < radius ^ 2 then
            mask = mask | bit(i)
        end
    end
    return mask
end
local function pick(s, roll, salt, exclude)
    local list = {}
    for i = 1, 4 do
        if alive(s, i) and i ~= exclude then
            list[#list + 1] = i
        end
    end
    return #list > 0 and list[1 + roll(s, salt, #list)] or nil
end
local center = { x = 0, y = 0 }
function R.source(M, s, e)
    local x, y = M.anchor(s, e)
    return { x = x, y = y }
end
function R.joltTargets(M, s, e)
    local seats = ranked(s, R.source(M, s, e), false)
    return seats[1], seats[2]
end
function R.joltEndpoint(origin, lead, mate)
    local target = distance(origin, lead) < 0.000001 and mate or lead
    local dx, dy = target.x - origin.x, target.y - origin.y
    if dx * dx + dy * dy < 0.000001 then
        return { x = origin.x, y = -1 }
    end
    local function toEdge(at, delta)
        if delta > 0 then
            return (1 - at) / delta
        elseif delta < 0 then
            return (-1 - at) / delta
        end
        return math.huge
    end
    local t = math.min(toEdge(origin.x, dx), toEdge(origin.y, dy))
    return { x = origin.x + t * dx, y = origin.y + t * dy }
end
local function sharesJolt(x, y, partner)
    return distanceSquared(x, y, partner) <= R.joltShareRadius ^ 2
end
-- Hold the other three feet still. Inserting this seat at a proposed tile either puts
-- it in the nearest pair, or leaves the other two players aiming the line.
function R.joltGuide(M, s, e, seat)
    local origin = R.source(M, s, e)
    local others = ranked(s, origin, false, seat)
    local partner, second = s.party[others[1]], s.party[others[2]]
    if not partner then
        return function()
            return false
        end
    end
    local threshold = second and distance(origin, second) or math.huge
    local tip = R.joltEndpoint(origin, partner, second)
    local untilFrame = s.raid and s.raid.joltUntil
    local vulnerable = untilFrame and (untilFrame[seat] or 0) > e.hit
    return function(x, y)
        local d = distanceSquared(x, y, origin)
        if d < threshold or (d == threshold and seat < others[2]) then
            return not vulnerable and sharesJolt(x, y, partner)
        end
        return not corridorAt(origin, tip, x, y, R.joltLineWidth)
    end
end
local function jolt(M, s, e)
    local q, origin = s.raid, R.source(M, s, e)
    local lead, mate = R.joltTargets(M, s, e)
    q.joltLead, q.joltMate = lead, mate
    if not lead then
        return 0, 0
    end
    local recipients = bit(lead) | (mate and bit(mate) or 0)
    local shared = mate and sharesJolt(s.party[lead].x, s.party[lead].y, s.party[mate])
    local miss, fatal = shared and 0 or recipients, 0
    local tip = R.joltEndpoint(origin, s.party[lead], s.party[mate])
    q.joltUntil = q.joltUntil or { 0, 0, 0, 0 }
    for i, p in ipairs(s.party) do
        local named = (recipients & bit(i)) ~= 0
        if alive(s, i) and (named or corridor(origin, tip, p, R.joltLineWidth)) then
            if not named then
                miss = miss | bit(i)
            end
            if q.joltUntil[i] > e.hit then
                fatal = fatal | bit(i)
            end
            q.joltUntil[i] = e.hit + 5 * hz
        end
    end
    return miss | fatal, fatal
end
function R.forked(s, i)
    return ((s.raid and s.raid.forkMask or 0) & bit(i)) ~= 0
end
local function witchHunt(M, s, e)
    local q, followup = s.raid, e.kind == "fork"
    local first, second
    if followup then
        local baits = ranked(s, center, M.pattern.roll(s, 57, 2) == 1)
        first, second = baits[1], baits[2]
    else
        first = pick(s, M.pattern.roll, e.hit)
        second = pick(s, M.pattern.roll, e.hit + 1, first)
    end
    q.huntDive = (first and bit(first) or 0) | (second and bit(second) or 0)
    q.forkBlast = followup and q.forkMask or 0
    q.huntEnd = q.huntEnd or { 0, 0, 0, 0 }
    local struck, miss, fatal = 0, 0, 0
    for i = 1, 4 do
        local mask = bit(i)
        local diving = (q.huntDive & mask) ~= 0
        if alive(s, i) and (diving or ((q.forkBlast or 0) & mask) ~= 0) then
            local splash = touches(s, i, R.huntRadius)
            miss = miss | splash
            if diving then
                local victims = mask | splash
                fatal = fatal | (struck & victims)
                struck = struck | victims
            end
            if (q.forkBlast & mask) ~= 0 then
                fatal = fatal | splash
            end
        end
    end
    for i = 1, 4 do
        if (struck & bit(i)) ~= 0 then
            if q.huntEnd[i] > e.hit then
                fatal = fatal | bit(i)
            end
            q.huntEnd[i] = e.hit + 12 * hz
        end
    end
    q.forkMask = followup and 0 or struck
    if not followup then
        q.forkEnd = e.hit + 8 * hz
    end
    return miss | fatal, fatal
end
function R.down(s, i)
    local q = s.raid
    if q.colliderSeat == i then
        q.colliderBurst, q.colliderSpent, q.colliderSeat = true, true, nil
    end
    if q.sunStacks then
        q.sunStacks[i] = 0
    end
    if q.forkMask then
        q.forkMask = q.forkMask & ~bit(i)
    end
    if q.huntEnd then
        q.huntEnd[i] = 0
    end
    if q.joltUntil then
        q.joltUntil[i] = 0
    end
    if q.fireMask then
        q.fireMask = q.fireMask & ~bit(i)
    end
    if q.waveMask then
        q.waveMask = q.waveMask & ~bit(i)
    end
end
function R.pending(s)
    if s.raid.colliderBurst then
        s.raid.colliderBurst = nil
        return livingMask(s)
    end
    return 0
end
function R.begin(M, s, e)
    local q, k, roll = s.raid, e.kind, M.pattern.roll
    if k == "bombLine" then
        q.spread = pick(s, roll, e.hit + 1)
        q.line = pick(s, roll, e.hit, q.spread)
        q.bombEnd, q.carrier, q.fireMask, q.passed = e.hit + math.floor(9.5 * hz), nil, 0, false
    elseif k == "raidStack" and e.pattern == 0 then
        q.stack = pick(s, roll, e.group)
    elseif k == "collapse" or k == "polarity" and e.pattern == 0 and not q.ionsAssigned then
        q.ionsAssigned = true
        for i, p in ipairs(s.party) do
            p.ion = alive(s, i) and 3 or 0
        end
    end
end
function R.update(M, s, e)
    local q = s.raid
    if e and s.cast > 0 and e.kind == "bombLine" then
        local origin = R.source(M, s, e)
        if not alive(s, q.line) then
            q.line = pick(s, M.pattern.roll, e.hit, q.spread)
        end
        if q.line then
            local target, closest = s.party[q.line], q.line
            local best = math.sqrt(distance(target, origin))
            for i, p in ipairs(s.party) do
                if i ~= q.line and alive(s, i) then
                    local within, along = corridor(origin, target, p, 0.068)
                    if within and along < best - 0.05 then
                        best, closest = along, i
                    end
                end
            end
            -- The spread is assigned among the non-tethered at resolution. Keep that true after an intercept.
            if closest == q.spread then
                q.spread = q.line
            end
            q.line = closest
        end
    elseif q.carrier and not q.passed and s.frame <= q.bombEnd and alive(s, q.carrier) then
        local near = ranked(s, s.party[q.carrier], false, q.carrier)
        for _, i in ipairs(near) do
            if
                (q.fireMask & bit(i)) == 0
                and distance(s.party[q.carrier], s.party[i]) <= 0.103 ^ 2
            then
                q.carrier, q.passed = i, true
                break
            end
        end
    end
end
function R.electronRole(M, s, wave, i)
    local offset = (M.role(s, i) + M.pattern.roll(s, 253, 4) + wave) % 4
    if offset == 0 then
        return M.pattern.roll(s, 255 + wave, 2) == 0 and "Near" or "Far"
    end
    if offset == 1 then
        return "Collider"
    end
    return offset == 2 and "Circle" or "Donut"
end
function R.positive(M, s, i)
    return (M.role(s, i) + M.pattern.roll(s, 248, 2)) % 2 == 0
end
local function electron(M, s, e)
    local miss, emitter, receiver, far = 0
    local hits, fatal = 0, 0
    local function strike(i)
        fatal = fatal | (hits & bit(i))
        hits = hits | bit(i)
    end
    for i, p in ipairs(s.party) do
        local role = R.electronRole(M, s, e.pattern, i)
        if role == "Near" or role == "Far" then
            emitter, far = i, role == "Far"
        elseif role == "Collider" then
            receiver = i
        elseif alive(s, i) then
            strike(i)
            for j, m in ipairs(s.party) do
                if j ~= i and alive(s, j) then
                    local d = distance(p, m)
                    if
                        role == "Circle" and d < 0.26 ^ 2
                        or role == "Donut" and d > 0.31 ^ 2 and d < 0.70 ^ 2
                    then
                        miss = miss | bit(j)
                        strike(j)
                    end
                end
            end
        end
    end
    local cleared = false
    if alive(s, emitter) then
        local source = s.party[emitter]
        local target = ranked(s, source, far, emitter)[1]
        s.raid.ray = target
        if target then
            for j, p in ipairs(s.party) do
                if j ~= emitter and alive(s, j) then
                    local within = corridor(source, s.party[target], p, 0.10)
                    if within then
                        strike(j)
                        if j == receiver then
                            cleared = true
                        else
                            miss = miss | bit(j)
                        end
                    end
                end
            end
        end
    end
    local blast = not cleared and s.raid.colliderSeat and not s.raid.colliderSpent and livingMask(s)
        or 0
    s.raid.colliderSeat = nil
    return miss | fatal | blast, fatal, blast
end
-- Compare the proposed position with the same moving blast centers used at impact.
function R.bombGuidance(s, k, seat, x, y)
    local q = s.raid
    local first = k == "bombLine"
    local holder = first and q.line or q.carrier
    if not first and not q.passed then
        -- Both clean players can approach to receive, regardless of the suggested volunteer.
        if seat == holder or ((q.fireMask or 0) & bit(seat)) == 0 then return true end
    end
    local marked = seat == holder or first and seat == q.spread
    local radius = first and R.bombSpreadRadius or R.bombBlastRadius
    for other, p in ipairs(s.party) do
        if other ~= seat and alive(s, other) and (marked or other == holder or first and other == q.spread)
            and distanceSquared(x, y, p) < radius ^ 2 then
            return false
        end
    end
    return true
end
function R.hit(M, s, e)
    local q, k, miss = s.raid, e.kind, 0
    local fatal, bleed = 0, 0
    if k == "bombLine" then
        local carrier = q.line
        if carrier then
            q.carrier, q.original, q.fireMask = carrier, carrier, 0
            for _, i in pairs({ carrier, q.spread }) do
                local splash = touches(s, i, R.bombSpreadRadius)
                local struck = bit(i) | splash
                miss = miss | splash
                fatal = fatal | (q.fireMask & struck)
                q.fireMask = q.fireMask | struck
            end
            q.fireEnd = e.hit + 11 * hz
        end
        q.line = nil
    elseif k == "bombPass" then
        if alive(s, q.carrier) then
            local splash = touches(s, q.carrier, R.bombBlastRadius)
            miss = splash
            if not q.passed then
                miss = miss | bit(q.carrier)
            end
            if (q.fireEnd or 0) > e.hit then
                fatal = (splash | bit(q.carrier)) & (q.fireMask or 0)
            end
        end
        q.blast, q.carrier, q.spread, q.original = q.carrier, nil, nil, nil
    elseif k == "jolt" then
        miss, fatal = jolt(M, s, e)
    elseif k == "raidStack" and alive(s, q.stack) then
        local together = touches(s, q.stack, 0.30) | bit(q.stack)
        for i = 1, 4 do
            if not alive(s, i) or (together & bit(i)) == 0 then
                miss = miss | bit(q.stack) | bit(i)
            end
        end
    elseif k == "polarity" then
        q.colliderSeat, q.colliderSpent = nil, nil
        for i, p in ipairs(s.party) do
            if alive(s, i) then
                if R.electronRole(M, s, e.pattern, i) == "Collider" then
                    q.colliderSeat = i
                end
                local ok = M.safe(s, e, i, p.x, p.y)
                p.ion = math.max(0, (p.ion or 3) + (ok and -1 or 1))
                if not ok then
                    miss = miss | bit(i)
                end
            end
        end
        q.ionWave, q.statusEnd, q.ray = e.pattern, e.hit + math.floor(5.1 * hz + 0.5), nil
    elseif k == "electron" then
        miss, fatal, bleed = electron(M, s, e)
        if e.pattern == 2 then
            for i, p in ipairs(s.party) do
                if (p.ion or 0) > 0 then
                    fatal = fatal | bit(i)
                end
            end
        end
    elseif k == "brand" then
        q.sunStacks = {}
        for i = 1, 4 do
            q.sunStacks[i] = alive(s, i) and 1 or 0
        end
    elseif k == "capacitors" then
        for i, p in ipairs(s.party) do
            p.spark = 0
            p.sparkEnd = alive(s, i) and (C.short(s, i) and e.shortEnd or e.longEnd) or 0
        end
    elseif k == "chargeRay" then
        local struck, twice = 0, 0
        for i, target in ipairs(s.party) do
            if alive(s, i) and C.target(s, e.pattern, i) then
                for j, p in ipairs(s.party) do
                    if alive(s, j) and (j == i or corridor(center, target, p, 0.085)) then
                        twice, struck = twice | (struck & bit(j)), struck | bit(j)
                        if (p.sparkEnd or 0) > e.hit then p.spark = p.spark + 1 end
                    end
                end
            end
        end
        q.beamHit, q.beamTwice = struck, twice
    elseif k == "cageTell" then
        q.beamHit, q.beamTwice = nil, nil
    elseif k == "halve" then
        miss, fatal = C.sidewise(M, s, e)
    elseif k == "cage" then
        q.discharged = nil
        for i, p in ipairs(s.party) do
            if alive(s, i) and not M.safe(s, e, i, p.x, p.y) then
                bleed = bleed | bit(i)
                if (p.sparkEnd or 0) > e.hit then p.spark = p.spark + 1 end
            end
        end
    elseif k == "chargeDrop" then
        q.starMarks, q.discharged = nil, 0
        for i, p in ipairs(s.party) do
            if alive(s, i) and p.sparkEnd == e.hit then
                q.discharged = q.discharged | bit(i)
                local charge = p.spark or 0
                if charge >= 4 then fatal = livingMask(s) end
                for j, other in ipairs(s.party) do
                    if j ~= i and alive(s, j) and (charge >= 4 or
                        C.cellRange(other.x, other.y, p.x, p.y) <= math.max(0, charge - 1)) then
                        bleed = bleed | bit(j)
                        if (other.sparkEnd or 0) > e.hit then other.spark = other.spark + 1 end
                    end
                end
                p.sparkEnd = 0
            end
        end
    elseif k == "wave" and e.pattern == 5 then
        q.waveMask, q.waveEnd = 0, e.hit + 6 * hz
        for i = 1, 4 do
            if alive(s, i) and M.pattern.marked(s, e, i) then
                local struck = bit(i) | touches(s, i, 0.27)
                fatal = fatal | (q.waveMask & struck)
                q.waveMask = q.waveMask | struck
            end
        end
    elseif k == "ring" and s.bait then
        q.huntEnd = q.huntEnd or { 0, 0, 0, 0 }
        local splash = touches(s, s.bait, R.huntRadius)
        miss = miss | splash
        for i = 1, 4 do
            if i == s.bait or (splash & bit(i)) ~= 0 then
                if q.huntEnd[i] > e.hit then
                    fatal = fatal | bit(i)
                end
                q.huntEnd[i] = e.hit + 12 * hz
            end
        end
    elseif k == "electrifying" or k == "fork" then
        miss, fatal = witchHunt(M, s, e)
    end
    return miss | fatal | bleed, fatal, bleed
end
-- Suggested positions are restricted to easy-mode guidance. Hit tests always use actual bodies.
function R.suggest(M, s, e, i)
    local q, k = s.raid or {}, e.kind
    if k == "chargeDrop" or k == "cage" or k == "cageTell" then
        return C.dropSpot(s, e, i)
    elseif k == "chargeRay" or k == "capacitors" then
        return i % 2 == 1 and -0.64 or 0.64, i <= 2 and -0.64 or 0.64
    elseif k == "halve" then
        return C.starSpot(s, i, M.stack(s, e), M.cleave(s, e))
    end
    if k == "electrifying" or k == "fork" then
        local followup = k == "fork"
        local col = M.pattern.huntMiddle(s, followup) and 0.875 or 0.27
        local side, row = i <= 2 and -1 or 1, i % 2 == 1 and -1 or 1
        if followup then
            local baitFar = M.pattern.roll(s, 57, 2) == 1
            local near = R.forked(s, i) == baitFar
            return side * col, row * (near and 0.17 or 0.74)
        end
        local offset = M.pattern.huntRows(s, false)[1] + 0.75
        return side * col, row * 0.5 + offset
    end
    if k == "raidStack" then
        return 0.07, 0.38
    end
    if k == "jolt" then
        local origin = R.source(M, s, e)
        local near
        if e.pattern == 1 then
            near = not q.joltUntil or q.joltUntil[i] <= e.hit
        else
            near = M.role(s, i) // 2 == M.pattern.roll(s, e.group, 2)
        end
        local side = e.pattern == 0 and -1 or 1
        return origin.x + side * (near and 0.22 or -0.52),
            origin.y + (i - 2.5) * (near and 0.025 or 0.15)
    end
    if k == "electron" then
        local role = R.electronRole(M, s, e.pattern, i)
        local far = M.pattern.roll(s, 255 + e.pattern, 2) == 1
        local col, row
        if role == "Far" or role == "Near" then
            col, row = 0.57, -0.79
        elseif role == "Collider" then
            col, row = 0.57, far and 0.30 or -0.55
        elseif role == "Circle" then
            col, row = 0.71, 0
        else
            col, row = 0.71, far and -0.79 or 0.79
        end
        return M.pattern.strip(s) * col, row
    end
    if k == "bombLine" or k == "bombPass" then
        local r = (M.role(s, i) + M.pattern.roll(s, 157, 4)) % 4
        local x, y = r % 2 == 0 and -0.81 or 0.81, r < 2 and -0.81 or 0.81
        if k == "bombPass" and q.passed then
            return x * 0.88, y * 0.82
        end
        local holder = q.line or q.carrier
        if not holder then
            return x, y
        end
        if i == holder then
            return 0, -0.05
        end
        if i == q.spread then
            return -0.67, 0.56
        end
        local receiver
        for j = 1, 4 do
            if
                j ~= holder
                and j ~= q.spread
                and alive(s, j)
                and ((q.fireMask or 0) & bit(j)) == 0
            then
                receiver = j
                break
            end
        end
        if i == receiver then
            if k == "bombPass" then
                return s.party[holder].x, s.party[holder].y
            end
            return 0.70, -0.10
        end
        return 0.66, 0.67
    end
end
function R.statuses(M, T, s, i, show)
    local p, q, now = s.party[i], s.raid or {}, s.frame
    if not alive(s, i) then
        return
    end
    if q.waveEnd and q.waveEnd > now and ((q.waveMask or 0) & bit(i)) ~= 0 then
        show("MagicVulnerable", q.waveEnd)
    end
    if q.huntEnd and q.huntEnd[i] > now then
        show("Vulnerable", q.huntEnd[i])
    end
    if q.forkEnd and q.forkEnd > now and R.forked(s, i) then
        show("Fork", q.forkEnd)
    end
    if q.joltUntil and q.joltUntil[i] > now then
        show("MagicVulnerable", q.joltUntil[i])
    end
    if q.carrier == i then
        show("Bomb", q.bombEnd)
    end
    if q.passed and q.original == i and q.carrier then
        show("Resist", q.bombEnd)
    end
    if ((q.fireMask or 0) & bit(i)) ~= 0 then
        show("Burn", q.fireEnd or 0)
    end
    if (p.sparkEnd or 0) > now then
        show("Charge", p.sparkEnd)
    end
    local endIon = math.floor(280.4 * hz + 0.5)
    if q.ionsAssigned and now < endIon then
        show(R.positive(M, s, i) and "Plus" or "Minus", endIon, p.ion or 3)
        if q.statusEnd and q.statusEnd > now then
            show(R.electronRole(M, s, q.ionWave, i), q.statusEnd)
        end
    elseif
        now >= T.sunrise.brand * hz
        and now < T.sunrise.second * hz
        and (not q.sunStacks or q.sunStacks[i] > 0)
    then
        local _, _, _, _, _, positive, short = M.pattern.sun(s, { pattern = 0 }, i)
        show(
            positive and "Plus" or "Minus",
            (short and T.sunrise.first or T.sunrise.second) * hz,
            q.sunStacks and q.sunStacks[i] > 1 and q.sunStacks[i] or nil
        )
    end
end
return R
