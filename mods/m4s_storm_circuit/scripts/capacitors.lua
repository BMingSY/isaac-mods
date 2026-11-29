-- Electrope Edge 2. One four-DPS party receives half of each eight-player volley.
return function(P)
    local C = { stackRadius = 0.235, spreadRadius = 0.265 }
    local function bit(i)
        return 1 << (i - 1)
    end
    local cachedSeed, shortMask, volleys
    local function assign(s)
        local seed = s.seed or 0
        if seed == cachedSeed then
            return
        end
        cachedSeed, volleys = seed, {}
        local seats = { 1, 2, 3, 4 }
        local permutation = P.roll(s, 157, 24)
        for i = 4, 2, -1 do
            local j = permutation % i + 1
            seats[i], seats[j] = seats[j], seats[i]
            permutation = permutation // i
        end
        shortMask = bit(seats[1]) | bit(seats[2])
        local left = {}
        for rank, count in ipairs({ 3, 2, 2, 1 }) do
            left[seats[rank]] = count
        end
        for beat = 0, 3 do
            local required, choices = 0, {}
            for i, count in ipairs(left) do
                if count == 4 - beat then
                    required = required | bit(i)
                end
            end
            for i = 1, 3 do
                for j = i + 1, 4 do
                    local pair = bit(i) | bit(j)
                    if left[i] > 0 and left[j] > 0 and (pair & required) == required then
                        choices[#choices + 1] = pair
                    end
                end
            end
            local pair = choices[1 + P.roll(s, 164 + beat, #choices)]
            volleys[beat] = pair
            for i = 1, 4 do
                if (pair & bit(i)) ~= 0 then
                    left[i] = left[i] - 1
                end
            end
        end
    end
    function C.short(s, i)
        assign(s)
        return (shortMask & bit(i)) ~= 0
    end
    function C.target(s, beat, i)
        assign(s)
        return (volleys[beat] & bit(i)) ~= 0
    end
    function C.cell(v)
        return math.max(0, math.min(4, math.floor((v + 1) * 2.5)))
    end
    function C.cellRange(x, y, u, v)
        return math.max(math.abs(C.cell(x) - C.cell(u)), math.abs(C.cell(y) - C.cell(v)))
    end
    -- The single safe cardinal is south in this orientation. Rotate the same stencil
    -- for tells, damage and suggested positions, independently on the two cages.
    local cage = { ".###.", "#.#.#", "..#..", "..#..", "##.##" }
    function C.cageSafe(s, wave, x, y)
        local col, row = P.turn(C.cell(x) - 2, C.cell(y) - 2, -P.roll(s, 172 + wave, 4))
        return cage[row + 3]:sub(col + 3, col + 3) == "."
    end
    function C.dropSpot(s, e, i)
        local p = s.party[i]
        local x, y = 0, 0.8
        if e.kind == "cage" and C.cageSafe(s, e.pattern, p.x, p.y) then
            return p.x, p.y
        elseif
            p.sparkEnd == e.hit
            or (e.kind == "cageTell" and (p.sparkEnd or 0) > e.hit and C.short(s, i))
        then
            x, y = 0.8, (p.spark or 0) >= 3 and -0.8 or 0.4
        end
        return P.turn(x, y, P.roll(s, 172 + e.pattern, 4))
    end
    function C.starMarked(s, e, i, stacked)
        local p = s.party[i]
        return p.hp > 0 and (not stacked or (p.sparkEnd or 0) > e.hit)
    end
    function C.starSpot(s, i, stacked, side)
        if not stacked then
            return side * (i <= 2 and 0.30 or 0.77), i % 2 == 1 and -0.48 or 0.48
        end
        local p = s.party[i]
        local final = (p.spark or 0) + (C.short(s, i) and 0 or 1)
        return side * 0.55, final >= 3 and -0.48 or 0.48
    end
    function C.starGuidance(s, e, i, stacked, x, y, u, v)
        local radius = stacked and C.stackRadius or C.spreadRadius
        local marked = C.starMarked(s, e, i, stacked)
        local neighbors = 0
        for j, other in ipairs(s.party) do
            if
                j ~= i
                and other.hp > 0
                and P.worldDistanceSquared(x, y, other.x, other.y) < radius ^ 2
            then
                if not stacked or C.starMarked(s, e, j, true) == marked then
                    return false
                end
                neighbors = neighbors + 1
            end
        end
        return not stacked
            or neighbors == 1
            or (neighbors == 0 and u and P.worldDistanceSquared(x, y, u, v) < 0.17 ^ 2)
    end
    function C.sidewise(M, s, e)
        local stacked = M.stack(s, e)
        local radius = stacked and C.stackRadius or C.spreadRadius
        local hits, marks, miss, fatal = { 0, 0, 0, 0 }, 0, 0, 0
        for i, p in ipairs(s.party) do
            if C.starMarked(s, e, i, stacked) then
                marks = marks | bit(i)
                local members, count = 0, 0
                for j, other in ipairs(s.party) do
                    if
                        other.hp > 0
                        and P.worldDistanceSquared(p.x, p.y, other.x, other.y) < radius ^ 2
                    then
                        hits[j] = hits[j] + 1
                        members, count = members | bit(j), count + 1
                    end
                end
                if stacked and count ~= 2 then
                    miss = miss | members
                end
            end
        end
        s.raid.starMarks = marks
        for i, p in ipairs(s.party) do
            if p.hp > 0 then
                if hits[i] > 1 then
                    fatal = fatal | bit(i)
                end
                if (p.sparkEnd or 0) > e.hit then
                    local cleave = not M.safe(s, e, i, p.x, p.y)
                    p.spark = (p.spark or 0) + hits[i] + (cleave and 1 or 0)
                end
            end
        end
        return miss | fatal, fatal
    end
    return C
end
