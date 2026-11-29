-- Local stage lighting. World coordinates and the order of hits come from the host's cast.
return function(T, M, A, pixel, icon, label)
    local P, C = M.pattern, M.raid.capacitors
    local pi, sin, cos, abs = math.pi, math.sin, math.cos, math.abs
    local teal = { 0.25, 0.97, 0.86 }
    local ice = { 0.56, 0.76, 1 }
    local amber = { 1, 0.71, 0.23 }
    local flame = { 1, 0.34, 0.16 }
    local pink = { 0.98, 0.35, 0.78 }
    local white = { 0.94, 1, 1 }
    local good = { 0.46, 1, 0.69 }
    local F = {}
    local bounds
    local function screen(x, y)
        return Isaac.WorldToScreen(A.point(bounds, x, y))
    end
    local function tint(c, a)
        return Color(c[1], c[2], c[3], a or 1)
    end
    local function stroke(a, b, c, w, opacity)
        local dx, dy = b.X - a.X, b.Y - a.Y
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 0.1 then
            return
        end
        pixel.Color = tint(c, opacity)
        pixel.Rotation = math.deg(math.atan(dy, dx))
        pixel.Scale = Vector(len, w)
        pixel:Render(a)
        pixel.Rotation = 0
    end
    local function line(x, y, u, v, c, w, a)
        stroke(screen(x, y), screen(u, v), c, w, a)
    end
    local function arc(x, y, r, c, w, alpha, start, span, aspect)
        start, span, aspect = start or 0, span or 2 * pi, aspect or 1
        local steps = math.max(4, math.ceil(abs(span) * 4))
        local u, v = x + r * aspect * cos(start), y + r * sin(start)
        for i = 1, steps do
            local a = start + span * i / steps
            local nx, ny = x + r * aspect * cos(a), y + r * sin(a)
            line(u, v, nx, ny, c, w, alpha)
            u, v = nx, ny
        end
    end
    local function ray(x, y, u, v, c, width, clock)
        local dx, dy = u - x, v - y
        line(x, y, u, v, c, width * 2.4, 0.42)
        line(x, y, u, v, c, width, 0.92)
        local a, b = x, y
        for j = 1, 8 do
            local f = j / 8
            local q = j == 8 and 0 or sin(j * 9 + math.floor(clock / 3)) * 0.039
            local nx, ny = x + f * dx - q * dy, y + f * dy + q * dx
            line(a, b, nx, ny, white, 1.5, 0.95)
            a, b = nx, ny
        end
    end
    local function spark(x, y, c, size, time)
        for j = 0, 5 do
            local a = j * pi / 3 + time * 0.027
            line(
                x + cos(a) * size * 0.32,
                y + sin(a) * size * 0.32,
                x + cos(a) * size,
                y + sin(a) * size,
                c,
                2,
                0.9
            )
        end
    end
    local function glyph(name, x, y, scale)
        icon(name, screen(x, y), scale or 0.65)
    end
    function F.swords(s, b)
        if s.floor ~= "Split" or s.frame < T.chain.swords * T.hz then
            return
        end
        bounds = b
        for side = -1, 1, 2 do
            for row = 1, 4 do
                local x, y = P.chainRod(side, row)
                glyph("Sword", x, y, 0.58)
            end
        end
    end
    local function chainArrow(x, y, u, v, frame)
        ray(x, y, u, v, ice, 1.35, frame)
        local a, b = screen(x, y), screen(u, v)
        local dx, dy = b.X - a.X, b.Y - a.Y
        local length = math.max(1, math.sqrt(dx * dx + dy * dy))
        local progress = 0.2 + (frame % 24) / 30
        local tip = Vector(a.X + dx * progress, a.Y + dy * progress)
        dx, dy = dx / length, dy / length
        for sign = -1, 1, 2 do
            stroke(Vector(tip.X - 9 * dx - sign * 5 * dy, tip.Y - 9 * dy + sign * 5 * dx), tip, white, 2.5)
        end
        glyph("Spark", u, v, 0.60)
    end
    local function tagAt(name, x, y)
        local pos = screen(x, y)
        -- Keep a distant weapon's tell on the edge of every local camera.
        pos = Vector(
            math.max(15, math.min(Isaac.GetScreenWidth() - 15, pos.X)),
            math.max(40, math.min(Isaac.GetScreenHeight() - 42, pos.Y))
        )
        icon(name, pos, 0.57)
    end
    local function body(s, i, hit)
        if hit then
            local q = s.locked[i]
            if q and #q > 0 then
                return q[1], q[2]
            end
        else
            local q = s.party[i]
            if q.hp > 0 then
                return q.x, q.y
            end
        end
    end
    local function stack(x, y, clock, c)
        local r = 0.19 + 0.02 * sin(clock * 0.14)
        for j = 0, 3 do
            local a = j * pi / 2
            local u, v = x + r * cos(a), y + r * sin(a)
            line(u + cos(a) * 0.08, v + sin(a) * 0.08, u, v, c, 2)
            line(u + cos(a + 0.75) * 0.06, v + sin(a + 0.75) * 0.06, u, v, c, 2)
            line(u + cos(a - 0.75) * 0.06, v + sin(a - 0.75) * 0.06, u, v, c, 2)
        end
    end
    local function tower(s, e, x, y, hit, age)
        local occupants, correct = 0, true
        if hit then
            for i = 1, 4 do
                local u, v = body(s, i, true)
                if u and P.distance(u, v, x, y) < 0.225 then
                    occupants = occupants + 1
                    if e.kind == "sunrise" and P.sun(s, e, i) ~= "tower" then
                        correct = false
                    end
                end
            end
        end
        local broken = hit and (occupants ~= 1 or not correct)
        local color = broken and flame or teal
        glyph("Tower", x, y, 0.75)
        arc(
            x,
            y,
            hit and (broken and 0.18 + age * 0.012 or 0.23 * (1 - age / 20)) or 0.215,
            color,
            hit and 3 or 1.6
        )
        if hit then
            spark(x, y, color, broken and 0.29 or 0.15, age)
            if broken then
                glyph("Fault", x, y - 0.13, 0.53)
            end
        end
    end
    local sunAssignment = { pattern = 0 }
    function F.brands(s, b)
        bounds = b
        local time = s.frame / T.hz
        if time < T.sunrise.brand or time >= T.sunrise.second then
            return
        end
        for i, p in ipairs(s.party) do
            local _, _, _, _, _, positive, short = P.sun(s, sunAssignment, i)
            local remaining = (short and T.sunrise.first or T.sunrise.second) - time
            if p.hp > 0 and remaining > 0 and (not s.raid.sunStacks or s.raid.sunStacks[i] > 0) then
                glyph(positive and "Plus" or "Minus", p.x, p.y - 0.12, 0.44)
                local pos = screen(p.x, p.y - 0.12)
                label(tostring(math.ceil(remaining)), pos.X + 10, pos.Y - 4, nil, 0.59, true)
            end
        end
    end
    local function fireball(x, y, clock, c)
        local p = screen(x, y)
        for j = 0, 4 do
            local a = j * 2 * pi / 5 + clock * 0.065
            local u, v = x + cos(a) * 0.11, y + sin(a) * 0.11
            local q = screen(u, v)
            stroke(q, Vector(q.X + cos(a) * 4, q.Y - 8 - 3 * sin(a)), c, 4, 0.75)
        end
        arc(x, y, 0.17 + 0.018 * sin(clock), c, 3, 0.85)
        spark(x, y, amber, 0.10, clock)
        stroke(p, Vector(p.X, p.Y - 8), white, 2, 0.9)
    end
    function F.fire(s, b)
        bounds = b
        if s.fireAt and s.frame - s.fireAt >= 0 and s.frame - s.fireAt < 12 then
            for i, m in ipairs(s.party) do
                if ((s.fireMiss or 0) & (1 << (i - 1))) ~= 0 then
                    spark(m.x, m.y, flame, 0.18, s.frame)
                    glyph("Fault", m.x, m.y - 0.13, 0.56)
                end
            end
        end
        local age = s.frame - P.fireStart
        if age < -6 * T.hz or age >= P.fireInterval * P.fireSteps then
            return
        end
        for j = 1, 4 do
            local x, y, dx = P.fire(s, j, P.fireBeat(s.frame))
            if age < 0 then
                glyph("Spark", x, y, 0.6)
                line(x, y, x + dx * 0.15, y, amber, 2)
                line(x + dx * 0.1, y - 0.04, x + dx * 0.15, y, amber, 2)
                line(x + dx * 0.1, y + 0.04, x + dx * 0.15, y, amber, 2)
            else
                local t = (age % P.fireInterval) / P.fireInterval
                local nx, ny = P.fire(s, j, P.fireBeat(s.frame) + 1)
                fireball(x, y, s.frame + j, flame)
                line(x, y, x + (nx - x) * t, ny, amber, 3, 0.7)
            end
        end
    end
    local function personal(s, e, hit, clock)
        local k = e.kind
        for i = 1, 4 do
            local x, y = body(s, i, hit)
            if x then
                if k == "polarity" then
                    glyph(M.raid.positive(M, s, i) and "Plus" or "Minus", x, y - 0.12, 0.48)
                elseif k == "halve" then
                    local stacked = M.stack(s, e)
                    local mask = 1 << (i - 1)
                    local marked = hit and ((s.raid.starMarks or 0) & mask) ~= 0
                        or not hit and C.starMarked(s, e, i, stacked)
                    if marked then
                        local color = stacked and amber or pink
                        local radius = stacked and C.stackRadius or C.spreadRadius
                        if stacked then stack(x, y, clock, color) end
                        arc(x, y, radius, color, hit and 3 or 1.4, 0.9, nil, nil, 1 / P.arenaAspect)
                        if hit then spark(x, y, color, 0.22, clock) end
                    end
                elseif M.stack(s, e) then
                    if i <= 2 or k == "exaflare" then
                        if k ~= "exaflare" and i <= 2 or k == "exaflare" and P.marked(s, e, i) then
                            stack(x, y, clock, amber)
                            if hit then
                                arc(x, y, 0.17 + clock * 0.007, amber, 3, 0.9)
                            end
                        end
                    end
                elseif
                    k == "spread"
                    or k == "replicas"
                    or k == "mine"
                    or k == "bomb" and M.charged(s, e, i)
                then
                    arc(
                        x,
                        y,
                        0.13 + (hit and clock * 0.005 or 0),
                        hit and flame or pink,
                        hit and 3 or 1,
                        0.90
                    )
                    if hit then
                        spark(x, y, amber, 0.21, clock)
                    end
                end
            end
        end
    end
    function F.huntTraces(s, b)
        local last = T.events[s.resolved]
        if not last or (last.kind ~= "flight" and last.kind ~= "electrifying") then
            return
        end
        bounds = b
        local middle = P.huntMiddle(s, true)
        for j, col in ipairs(P.huntColumns(s)) do
            if last.kind == "flight" or (j >= 2 and j <= 4) == middle then
                line(col, -1, col, 1, pink, 2.3, 0.40)
                line(col, -1, col, 1, ice, 0.8, 0.58)
            end
        end
    end
    local function huntBeam(s, x, y, u, v, radius, color, hit)
        if hit then
            local a = screen(x, y)
            local w = x == u and abs(screen(x + radius, y).X - a.X)
                or abs(screen(x, y + radius).Y - a.Y)
            line(x, y, u, v, color, w * 2, 0.32)
            ray(x, y, u, v, color, 3.6, s.frame)
        else
            glyph("Spark", x * 0.96, y * 0.96, 0.55)
            local t = (s.frame % 33) / 33
            line(x, y, x + 0.13 * (u - x), y + 0.13 * (v - y), color, 2, 0.82)
            spark(x + t * (u - x), y + t * (v - y), color, 0.035, s.frame)
        end
    end
    local function hunt(s, k, hit, age)
        local flight, followup = k == "flight", k == "fork"
        local middle = P.huntMiddle(s, followup)
        for j, col in ipairs(P.huntColumns(s)) do
            if flight then
                huntBeam(s, col, -1, col, 1, P.huntThin, teal, hit)
            elseif (j >= 2 and j <= 4) == middle then
                if hit then
                    huntBeam(s, col, -1, col, 1, P.huntWide, pink, true)
                else
                    local glow = 0.5 + 0.5 * sin(s.frame * 0.17)
                    line(col, -1, col, 1, pink, 3 + 3 * glow, 0.75)
                    line(col, -1, col, 1, white, 1, 0.90)
                end
            end
        end
        if not followup then
            local edge = flight and -1 or 1
            for _, row in ipairs(P.huntRows(s, flight)) do
                huntBeam(s, edge, row, -edge, row, P.huntThin, ice, hit)
            end
            if not flight then
                huntBeam(s, 0, -1, 0, 1, P.huntThin, ice, hit)
            end
        elseif not hit then
            tagAt(P.roll(s, 57, 2) == 1 and "Far" or "Near", 0, -0.18)
        end
        if flight then
            return
        end
        local q = s.raid
        for i = 1, 4 do
            local x, y = body(s, i, hit)
            local mask = 1 << (i - 1)
            local diving = hit and ((q.huntDive or 0) & mask) ~= 0
            local discharging = followup
                and (((hit and q.forkBlast or q.forkMask or 0) & mask) ~= 0)
            if x and (diving or discharging) then
                if diving then
                    local t = math.min(1, age / 6)
                    local u, v = x * (0.72 + 0.28 * t), y * (0.72 + 0.28 * t)
                    glyph("Clone", u, v - 0.16 * (1 - t), 0.64)
                    ray(x * 0.72, y * 0.72 - 0.16, x, y, ice, 3, s.frame)
                end
                arc(
                    x,
                    y,
                    M.raid.huntRadius,
                    discharging and pink or ice,
                    hit and 3 or 1.5,
                    0.92,
                    nil,
                    nil,
                    0.75
                )
                if discharging then
                    glyph("Spark", x, y - 0.15, 0.5)
                end
                if hit then
                    icon("LightningImpact", screen(x, y), 1.5, false, age * 8 // 20)
                    spark(x, y, discharging and pink or ice, 0.16 + age * 0.004, s.frame)
                end
            end
        end
    end
    local function cageTiles(s, wave, impact)
        for col = 0, 4 do
            for row = 0, 4 do
                local x, y = col * 0.4 - 0.8, row * 0.4 - 0.8
                if not C.cageSafe(s, wave, x, y) then
                    if impact then
                        ray(x, y - 0.18, x, y + 0.18, ice, 5, s.frame)
                    else
                        spark(x, y, ice, 0.065, s.frame)
                    end
                end
            end
        end
    end
    function F.draw(s, e, b, hit, seat)
        bounds = b
        local age = hit and (s.frame - s.last) or (s.frame - e.start)
        if hit and (age < 0 or age >= 20) then
            return
        end
        local k, n = e.kind, e.pattern
        local ox, oy = M.anchor(s, e)
        local pulse = 0.5 + 0.5 * sin(s.frame * 0.18)
        local q = s.raid or {}
        if k == "jolt" then
            local lead, mate = q.joltLead, q.joltMate
            if not hit then
                lead, mate = M.raid.joltTargets(M, s, e)
            end
            if lead then
                local x, y = body(s, lead, hit)
                local u, v
                if mate then
                    u, v = body(s, mate, hit)
                end
                local tip = M.raid.joltEndpoint(
                    { x = ox, y = oy },
                    { x = x, y = y },
                    u and { x = u, y = v }
                )
                local cx, cy = x, y
                if not hit and seat == lead and u then
                    cx, cy = u, v
                end
                if hit then
                    ray(ox, oy, tip.x, tip.y, ice, 11, s.frame)
                else
                    line(ox, oy, tip.x, tip.y, amber, 1.8, 0.84)
                    stack(cx, cy, s.frame, amber)
                    if u then
                        line(x, y, u, v, amber, 1.3, 0.88)
                    end
                end
                arc(
                    cx, cy, M.raid.joltShareRadius, amber, hit and 3 or 1.2, 0.85,
                    nil, nil, 1 / P.arenaAspect
                )
                glyph("Near", x, y - 0.14, 0.48)
                if u then
                    glyph("Near", u, v - 0.14, 0.48)
                end
            end
        elseif k == "flight" or k == "electrifying" or k == "fork" then
            hunt(s, k, hit, age)
        elseif k == "bombLine" or k == "bombPass" then
            local holder = k == "bombLine" and (q.line or q.original) or (q.carrier or q.blast)
            if holder then
                local x, y = body(s, holder, hit)
                if x then
                    if k == "bombLine" then
                        ray(ox, oy, x, y, amber, 2.2, s.frame)
                    end
                    glyph("Fire", x, y - 0.14, 0.58)
                    local r = k == "bombLine" and M.raid.bombSpreadRadius or M.raid.bombBlastRadius
                    arc(x, y, r, flame, hit and 4 or 1.4, 0.88, 0, 2 * pi, 1 / P.arenaAspect)
                    if hit then icon("BombFlash", screen(x, y), 1.8, false, age * 8 // 20) end
                end
            end
            if k == "bombLine" and q.spread then
                local x, y = body(s, q.spread, hit)
                if x then
                    arc(x, y, M.raid.bombSpreadRadius, pink, 2.4, 1, 0, 2 * pi, 1 / P.arenaAspect)
                    if hit then icon("BombFlash", screen(x, y), 1.8, false, age * 8 // 20) end
                    glyph("Spark", x, y - 0.13, 0.45)
                end
            end
        elseif k == "raidStack" then
            if q.stack then
                local x, y = body(s, q.stack, hit)
                if x then
                    stack(x, y, s.frame, amber)
                    if hit then
                        ray(ox, oy, x, y, amber, 4, s.frame)
                        arc(x, y, 0.12 + age * 0.011, flame, 3)
                    end
                end
            end
        elseif k == "electron" then
            for i, m in ipairs(s.party) do
                if m.hp > 0 then
                    local role = M.raid.electronRole(M, s, n, i)
                    local x, y = body(s, i, hit)
                    if role == "Near" or role == "Far" then
                        glyph(role, x, y - 0.15, 0.61)
                        if hit and q.ray then
                            local u, v = body(s, q.ray, true)
                            if u then
                                ray(x, y, x + (u - x) * 2, y + (v - y) * 2, ice, 5, s.frame)
                            end
                        end
                    elseif role == "Collider" then
                        glyph("Spark", x, y - 0.14, 0.55)
                    else
                        arc(
                            x,
                            y,
                            role == "Donut" and 0.31 or 0.24,
                            role == "Donut" and ice or pink,
                            hit and 5 or 1.6
                        )
                        if role == "Donut" then
                            arc(x, y, 0.65, ice, hit and 3 or 1.1)
                        end
                    end
                end
            end
        elseif k == "chargeRay" or k == "chargeDrop" then
            for i, m in ipairs(s.party) do
                local x, y = body(s, i, hit)
                if x and k == "chargeRay" and C.target(s, n, i) then
                    local length = math.max(abs(x), abs(y), 0.001)
                    if hit then
                        ray(ox, oy, x / length, y / length, ice, 4, s.frame)
                    elseif s.guided then
                        line(ox, oy, x / length, y / length, ice, 1.4, 0.85)
                    end
                end
                local mask = 1 << (i - 1)
                if x and k == "chargeRay" and hit and ((q.beamHit or 0) & mask) ~= 0 then
                    icon("LightningImpact", screen(x, y), 1.25, false, age * 8 // 20)
                    arc(x, y, 0.105, ice, 2.6)
                    if ((q.beamTwice or 0) & mask) ~= 0 then arc(x, y, 0.19, amber, 3) end
                end
                if x and k == "chargeDrop" and (hit and ((q.discharged or 0) & mask) ~= 0
                    or not hit and s.guided and m.sparkEnd == e.hit) then
                    local cells = math.max(0, (m.spark or 0) - 1)
                    local col, row = C.cell(x), C.cell(y)
                    local u, v = math.max(-1, (col - cells) * 0.4 - 1), math.max(-1, (row - cells) * 0.4 - 1)
                    local r, bottom = math.min(1, (col + cells + 1) * 0.4 - 1), math.min(1, (row + cells + 1) * 0.4 - 1)
                    if cells >= 3 then u, v, r, bottom = -1, -1, 1, 1 end
                    line(u, v, r, v, ice, 2)
                    line(r, v, r, bottom, ice, 2)
                    line(r, bottom, u, bottom, ice, 2)
                    line(u, bottom, u, v, ice, 2)
                    if hit then spark(x, y, ice, 0.3, age) end
                end
            end
            if k == "chargeDrop" then cageTiles(s, n, false) end
        elseif k == "cage" or k == "cageTell" then
            cageTiles(s, n, hit and k == "cage")
        elseif k == "pulse" then
            if e.name == "Azure Thunder" then
                arc(0, 0, 1, pink, hit and 5 or 2, 0.85, 0, 2 * pi, 1 / P.arenaAspect)
            end
            tagAt("Spark", ox, oy - 0.18)
            arc(ox, oy, 0.13 + pulse * 0.06, ice, 2)
            if not hit then
                local a = math.rad(P.pulseDegrees(s, e))
                for j = 0, 35 do
                    if j % 9 >= 2 then
                        local d = a + math.rad(j * 10)
                        line(
                            ox + 0.14 * cos(d),
                            oy + 0.19 * sin(d),
                            ox + 0.20 * cos(d),
                            oy + 0.27 * sin(d),
                            pink,
                            1,
                            0.87
                        )
                    end
                end
            end
        elseif k == "wave" then
            local a = P.waveAngle(s, e)
            for j = 0, 7 do
                local t = a + j * pi / 4
                if hit then
                    ray(0, 0, cos(t), sin(t), ice, 5 * (1 - age / 24), s.frame + j)
                    for _, d in ipairs({ -pi / 16, pi / 16 }) do
                        line(0, 0, cos(t + d), sin(t + d), teal, 1, 0.62)
                    end
                elseif n == 1 then
                    line(0, 0, cos(t) * 0.78, sin(t) * 0.78, ice, 1.5, 0.7)
                else
                    line(0, 0, cos(t) * 0.18, sin(t) * 0.18, ice, 2, 0.75)
                end
            end
            if n == 5 or n == 6 then
                for i = 1, 4 do
                    if P.marked(s, e, i) then
                        local x, y = body(s, i, hit)
                        if x then
                            glyph("Spark", x, y - 0.13, 0.6)
                            if n == 5 then
                                arc(x, y, 0.22, pink, 3)
                            elseif hit then
                                local d = math.max(0.01, P.distance(x, y, 0, 0))
                                ray(0, 0, x / d, y / d, amber, 7, s.frame)
                            end
                        end
                    end
                end
            end
        elseif k == "sunrise" then
            for j = 1, 4 do
                local task, x, y, _, _, positive = P.sun(s, e, j)
                if task == "cannon" then
                    glyph("Cannon", x, y, 0.83)
                    glyph(positive and "Minus" or "Plus", x, y - 0.13, 0.52)
                    local nearest, bestX, bestY = math.huge
                    for i = 1, 4 do
                        local u, v = body(s, i, hit)
                        if u and P.distance(x, y, u, v) < nearest then
                            nearest, bestX, bestY = P.distance(x, y, u, v), u, v
                        end
                    end
                    if bestX and nearest > 0.012 then
                        local dx, dy = (bestX - x) / nearest, (bestY - y) / nearest
                        if hit then
                            ray(
                                x,
                                y,
                                x + dx * 1.4,
                                y + dy * 1.4,
                                positive and ice or amber,
                                6,
                                s.frame
                            )
                        else
                            line(x, y, x + dx * 0.19, y + dy * 0.19, positive and ice or amber, 3)
                        end
                    end
                else
                    tower(s, e, x, y, hit, age)
                end
            end
        elseif k == "replicas" or k == "midnightTell" then
            local info = k == "midnightTell" and { pattern = 0 } or e
            for j = 1, 4 do
                local x, y = P.clone(s, info, j)
                local wing = P.wing(s, info)
                glyph(wing and "Wing" or "Cannon", x, y, 0.79)
                if hit and k == "replicas" then
                    if wing then
                        arc(x, y, 0.26 + 0.44 * age / 20, pink, 5, 0.90, 0, 2 * pi, 1 / P.arenaAspect)
                    else
                        ray(x, y, -x, -y, ice, 5, s.frame)
                    end
                elseif not wing then
                    line(x, y, x * 0.76, y * 0.76, ice, 2)
                end
            end
        elseif k == "tail" or k == "tailTell" then
            local info = e
            if k == "tailTell" then
                info = {
                    group = e.group,
                    pattern = math.min(1, age * 2 // math.max(1, e.hit - e.start)),
                }
            end
            local water, u, v = P.tail(s, info)
            local c = water and ice or flame
            tagAt(water and "Water" or "Fire", u, v)
            if water and k == "tail" and not hit and s.guided and seat and s.party[seat].hp > 0 then
                local p = s.party[seat]
                local tx, ty = P.tailLanding(p.x, p.y, u, v)
                local cue = M.safe(s, e, seat, p.x, p.y) and good or flame
                line(p.x, p.y, tx, ty, cue, 1.4, 0.75)
                arc(tx, ty, 0.035, cue, 2)
            end
            if hit and k == "tail" then
                if not water then
                    arc(u, v, P.tailFireRadius, c, 3, 1 - age / 20, 0, 2 * pi, 1 / P.arenaAspect)
                end
                arc(u, v, (water and 0.16 or 0.3) + age * 0.034, c, 5, 0.9, 0, 2 * pi, 1 / P.arenaAspect)
                spark(u, v, c, 0.28, age)
            else
                spark(u, v, c, 0.10 + 0.035 * pulse, s.frame)
            end
        elseif k == "ring" then
            tagAt(M.near(s, e) and "Near" or "Far", 0, -0.25)
            local r = M.outer(s, e) and 0.12 + pulse * 0.18 or 0.42 - pulse * 0.12
            arc(
                0,
                0,
                hit and (M.outer(s, e) and 0.58 * age / 20 or 0.54 + 0.42 * age / 20) or r,
                pink,
                hit and 6 or 2
            )
            if hit and s.bait then
                local x, y = body(s, s.bait, true)
                if x then
                    ray(0, 0, x, y, amber, 3, s.frame)
                end
            end
        elseif k == "barrage" or k == "collapse" or k == "split" then
            local strip = P.strip(s)
            if k ~= "split" then
                tagAt("Cannon", -strip * 0.3, -0.72)
            end
            if hit or k == "collapse" then
                for j = 0, 5 do
                    local x = k == "split" and P.splitInnerEdge * (2 * (j + 0.5) / 6 - 1)
                        or -strip * (0.94 - j * 0.25)
                    local y = -0.92 + ((age * 0.09 + j * 0.37) % 1.84)
                    ray(x, -0.91, x, y, k == "split" and flame or ice, 3, s.frame + j)
                    spark(x, y, amber, 0.15, age + j)
                end
            elseif k == "split" then
                for sign = -1, 1, 2 do
                    local x = sign * P.splitInnerEdge
                    line(x, -1, x, 1, flame, 2, 0.8)
                end
            end
        elseif k == "mineTell" or k == "mine" then
            if k == "mine" then
                local x = M.mine(s, 0)
                tagAt("Cannon", -x * 1.7, 0)
            end
            for j = 0, 3 do
                local x, y = M.mine(s, j)
                glyph("Spark", x, y, 0.5)
                local charges = 0
                for beat = 1, (k == "mine" and 3 or n - (hit and 0 or 1)) do
                    if M.mineBeam(s, j, beat) then
                        charges = charges + 1
                    end
                end
                for tick = 1, charges do
                    arc(x, y, 0.06 + tick * 0.04, amber, 1.6, 0.9)
                end
                if k == "mineTell" and M.mineBeam(s, j, n) then
                    if hit then
                        ray(0, 0, x, y, ice, 3, s.frame)
                    else
                        line(0, 0, x, y, ice, 1.4, 0.8)
                    end
                elseif k == "mine" and hit and j > 0 then
                    arc(x, y, 0.2 + age * 0.023, pink, 5)
                end
            end
        elseif
            k == "claw"
            or k == "halve"
            or k == "twilightTell"
            or k == "clones"
            or k == "puddles"
        then
            if k == "claw" or k == "clones" then
                local mid = M.clawMiddle(s, e)
                tagAt(mid and "Sword" or "Wing", 0, -0.72)
                if hit then
                    for j = -1, 1 do
                        if (j == 0) == mid then
                            ray(j * 0.64, -1, j * 0.64, 1, mid and flame or pink, 13, s.frame)
                        end
                    end
                end
            end
            if k ~= "claw" then
                local sx, sy = P.twilight(s, n)
                if k == "halve" then
                    sx, sy = M.cleave(s, e), nil
                end
                tagAt(k == "halve" and "Cannon" or "Clone", -sx * 0.87, 0)
                if sy then
                    tagAt("Clone", 0, -sy * 0.87)
                end
                if hit and k ~= "twilightTell" then
                    for j = -2, 2 do
                        ray(-sx, j * 0.4, 0, j * 0.4, pink, 4, s.frame)
                        if sy then
                            ray(j * 0.4, -sy, j * 0.4, 0, pink, 4, s.frame)
                        end
                    end
                end
                if k == "puddles" then
                    for _, p in ipairs(s.puddles) do
                        arc(p[1], p[2], 0.255, flame, 3)
                        if hit then
                            fireball(p[1], p[2], age, flame)
                        end
                    end
                end
            end
        elseif k == "tower" then
            for i = 1, 4 do
                local x, y = P.swordTower(i)
                tower(s, e, x, y, hit, age)
            end
        elseif k == "chainTell" then
            if hit then
                return
            end
            local beat = P.chainPreview(e, s.frame)
            local step, prev = P.chainStep(s, beat), P.chainStep(s, beat - 1)
            for j, row in ipairs(step.charged) do
                local x, y = ox, oy
                if prev then
                    x, y = P.chainRod(prev.side, prev.charged[(j + beat - 1) % 3 + 1])
                end
                local u, v = P.chainRod(step.side, row)
                chainArrow(x, y, u, v, s.frame)
            end
        elseif k == "chain" then
            if hit then
                local step = P.chainStep(s, n)
                for _, row in ipairs(step.charged) do
                    local x, y = P.chainRod(step.side, row)
                    local aspect = 1 / P.arenaAspect
                    arc(x, y, P.chainRadius, ice, 3.5, 1 - age / 25, 0, 2 * pi, aspect)
                    arc(x, y, P.chainRadius * (age + 1) / 20, pink, 4, 0.80, 0, 2 * pi, aspect)
                    spark(x, y, white, 0.17, age)
                    glyph("Spark", x, y, 0.90)
                end
            end
        elseif k == "sword" or k == "swordPair" then
            local a = M.swordAngle(s, e)
            for j = -1, 1 do
                local x, y = cos(a) * j * 0.66, sin(a) * j * 0.66
                local dx, dy = -sin(a), cos(a)
                if hit then
                    ray(x - dx, y - dy, x + dx, y + dy, flame, 6, s.frame)
                else
                    glyph("Sword", x - dx * 0.72, y - dy * 0.72, 0.61)
                end
            end
        elseif k == "polarity" then
            for _, sign in ipairs({ -1, 1 }) do
                local x = P.strip(s) * 0.74
                local positive = sign == (P.roll(s, 249 + n, 2) == 0 and 1 or -1)
                glyph(positive and "Plus" or "Minus", x, sign * 0.58, 0.74)
                if hit then
                    ray(x, 0, x, sign, positive and amber or ice, 9, s.frame)
                end
            end
        elseif k == "launch" then
            if hit then
                arc(0, 0, 0.08 + age * 0.065, ice, 6)
            else
                for j = -1, 1 do
                    glyph("Spark", j * 0.22, 0.93, 0.45)
                end
            end
        elseif
            k == "exaflare"
            or k == "spread"
            or k == "pair"
            or k == "bomb"
            or k == "brand"
        then
            if hit and k == "brand" then
                arc(0, 0, 0.16 + age * 0.05, ice, 3)
            end
        elseif hit then
            arc(ox, oy, 0.09 + age * 0.055, k == "shift" and teal or pink, 4, 0.86)
            spark(ox, oy, white, 0.17 + age * 0.011, age)
        else
            spark(ox, oy, ice, 0.07 + 0.035 * pulse, s.frame)
        end
        personal(s, e, hit, hit and age or s.frame)
        if hit and k ~= "chargeRay" and k ~= "pulse" and k ~= "charge" and k ~= "restore" and age < 17 then
            for i = 1, 4 do
                local x, y = body(s, i, true)
                if x and (k ~= "chain" or x * P.chainStep(s, n).side > 0) then
                    local missed = ((s.miss or 0) & (1 << (i - 1))) ~= 0
                    if missed then
                        spark(x, y, flame, 0.12 + age * 0.006, age)
                        glyph("Fault", x, y - 0.13, 0.56)
                    else
                        arc(x, y, 0.17 - age * 0.006, good, 1.8, 1 - age / 20, pi * 0.1, pi * 0.8)
                    end
                end
            end
        end
    end
    return F
end
