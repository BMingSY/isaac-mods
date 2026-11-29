-- Health is measured in half-heart units. Timing is measured in unpaused simulation steps.
local Deck = include("scripts/deck")
return function(timeline, mechanics, skills)
    local Encounter = {
        seats = 4,
        maxHealth = 12,
        bossHealth = 24500,
        baseSpeed = 1.20,
        sprintMultiplier = 1.30,
        reviveFrames = 3 * timeline.hz // 2,
        cooldown = 120 * timeline.hz,
        raiseHealth = 6,
        countdown = 5 * timeline.hz,
    }
    function Encounter.new(order, rotation, seed, guided)
        local state = {
            mode = "countdown",
            frame = -Encounter.countdown,
            order = order,
            rotation = rotation,
            seed = seed or rotation,
            guided = guided ~= false,
            floor = "Full",
            moves = {},
            miss = 0,
            boss = Encounter.bossHealth,
            index = 1,
            cast = 0,
            party = {},
            puddles = {},
            raid = {},
            last = 0,
            revives = 0,
        }
        for i = 1, Encounter.seats do
            state.party[i] = {
                hp = Encounter.maxHealth,
                ion = 0,
                spark = 0,
                sparkEnd = 0,
                maxHp = Encounter.maxHealth,
                cd = 0,
                held = 0,
                target = 0,
                x = 0,
                y = 0,
            }
            skills.initialize(state.party[i])
        end
        return state
    end
    function Encounter.damage(state, id, cost, body)
        local member = state.party[id]
        if state.mode ~= "fight" or member.hp == 0 then
            return
        end
        member.hp = math.max(0, member.hp - cost)
        if member.hp == 0 then
            if state.moves then
                state.moves[id] = nil
            end
            skills.down(member, state.frame)
            mechanics.raid.down(state, id)
            member.sparkEnd, member.ion = 0, 0
            member.x, member.y, member.held, member.target = body.x, body.y, 0, 0
        end
    end
    local bleedTick = 3 * timeline.hz
    function Encounter.mistake(state, id, body, fatal, bleed)
        local p = state.party[id]
        if state.mode ~= "fight" or p.hp == 0 then
            return
        end
        Encounter.damage(state, id, fatal and p.hp or (p.maxHp + 1) // 2, body)
        if p.hp > 0 then
            p.damageDownUntil = state.frame + 30 * timeline.hz
            if bleed and bleed > 0 then
                if p.bleedUntil <= state.frame then
                    p.bleedNext, p.bleedStacks = state.frame + bleedTick, 0
                end
                p.bleedStacks = p.bleedStacks + bleed
                p.bleedUntil = state.frame + 15 * timeline.hz
            end
        end
    end
    function Encounter.targetable(state)
        return state.mode == "fight"
            and (
                state.frame < timeline.shift * timeline.hz
                or state.frame >= timeline.secondForm * timeline.hz
            )
    end
    -- The NPC owns its hit points. The encounter publishes the engine's result to the party.
    function Encounter.observeBoss(state, hp)
        if state.mode ~= "fight" then
            return
        end
        state.boss = math.max(0, hp)
        if state.boss == 0 then
            state.mode, state.cast, state.last = "victory", 0, state.frame
        end
    end
    local function raise(state, bodies)
        for id, member in ipairs(state.party) do
            local body = bodies[id]
            local target
            if member.hp > 0 and state.frame >= member.cd and not body.busy then
                for i, dead in ipairs(state.party) do
                    if
                        dead.hp == 0
                        and ((dead.x - body.x) * body.rx) ^ 2 + ((dead.y - body.y) * body.ry) ^ 2 <= 24 ^ 2
                    then
                        target = i
                        break
                    end
                end
            end
            if target then
                if member.target ~= target then
                    member.target, member.held, member.originX, member.originY =
                        target, 0, body.x, body.y
                end
                if
                    ((member.originX - body.x) * body.rx) ^ 2 + ((member.originY - body.y) * body.ry) ^ 2
                    > 2 ^ 2
                then
                    member.held, member.originX, member.originY = 0, body.x, body.y
                end
                member.held = member.held + 1
                if member.held >= Encounter.reviveFrames then
                    state.party[target].hp, member.cd, member.held, member.target =
                        Encounter.raiseHealth, state.frame + Encounter.cooldown, 0, 0
                    skills.raise(state.party[target], state.frame)
                    state.revives = state.revives + 1
                end
            else
                member.held, member.target = 0, 0
            end
        end
    end
    local P = mechanics.pattern
    function Encounter.cinematic(frame)
        return frame >= timeline.shift * timeline.hz and frame < timeline.secondForm * timeline.hz
    end
    function Encounter.landingPoint(x, y, seat)
        local tx, ty = P.push(x, y, 0, 0, 0.79)
        -- Leave space between party members who took the cannon from the same point.
        local column = seat % 2 == 1 and -1 or 1
        local row = seat <= 2 and -1 or 1
        return math.max(-0.80, math.min(0.80, tx)) + column * 0.065,
            math.max(-0.78, math.min(-0.20, ty - 1.71)) + row * 0.075
    end
    local function motionPoint(move, frame)
        local t = math.min(1, math.max(0, (frame - move.start) / move.duration))
        local ease = 1 - (1 - t) ^ 2
        return move.x + (move.tx - move.x) * ease, move.y + (move.ty - move.y) * ease
    end
    function Encounter.motion(state, id)
        if state.landings and state.frame >= timeline.landing * timeline.hz then
            return table.unpack(state.landings[id])
        end
        local m = state.moves and state.moves[id]
        if not m then
            return
        end
        if state.frame >= m.start + m.duration then
            state.moves[id] = nil
        end
        return motionPoint(m, state.frame)
    end
    local function fall(state, id, body, x, y, fromX, fromY, knockback)
        local radius = body.footRadius or Deck.isaacFootRadius
        if
            not Deck.touchesGap(state.floor, x, y, radius, fromX, fromY)
            and not (knockback and not P.walkable("Full", x, y, 0.045))
        then
            return 0
        end
        local member = state.party[id]
        local sx, sy = Deck.recovery(state.floor, x, y, radius, fromX)
        if member.hp > 0 then
            Encounter.damage(state, id, member.hp, { x = sx, y = sy })
            return 1 << (id - 1)
        end
        member.x, member.y = sx, sy
        return 0
    end
    local function displace(s, e, pos)
        if not (e.kind == "launch" or e.kind == "tail" and P.tail(s, e)) then
            return
        end
        if e.kind == "launch" then
            s.landings = {}
            for i, member in ipairs(s.party) do
                s.landings[i] = { Encounter.landingPoint(member.x, member.y, i) }
            end
        end
        for i, p in ipairs(pos) do
            if #p > 0 then
                local x, y = p[1], p[2]
                local tx, ty
                if e.kind == "launch" then
                    tx, ty = P.push(x, y, 0, 0, 0.79)
                    tx, ty = P.ledge(s.floor, tx, ty)
                else
                    local _, ox, oy = P.tail(s, e)
                    tx, ty = P.tailLanding(x, y, ox, oy)
                end
                if s.party[i].hp > 0 then
                    s.moves[i] = {
                        start = s.frame,
                        duration = e.kind == "launch" and 23 or 13,
                        water = e.kind == "tail",
                        x = x,
                        y = y,
                        tx = tx,
                        ty = ty,
                    }
                elseif e.kind == "launch" then
                    s.party[i].x, s.party[i].y = tx, ty
                end
            end
        end
    end
    function Encounter.step(state, bodies)
        if state.mode == "wipe" or state.mode == "victory" then
            state.frame = state.frame + 1
            return
        end
        state.moves = state.moves or {}
        state.frame = state.frame + 1
        if state.frame >= timeline.secondForm * timeline.hz then
            state.landings = nil
        end
        local falls = 0
        for i, b in ipairs(bodies) do
            local member = state.party[i]
            if
                state.mode == "fight"
                and state.floor ~= "Full"
                and member.hp > 0
                and not state.moves[i]
                and not Encounter.cinematic(state.frame)
            then
                falls = falls | fall(state, i, b, b.x, b.y, member.x, member.y)
            end
            if state.landings and state.frame >= timeline.landing * timeline.hz then
                state.party[i].x, state.party[i].y = table.unpack(state.landings[i])
            elseif state.party[i].hp > 0 then
                state.party[i].x, state.party[i].y = b.x, b.y
            end
        end
        if state.frame < 0 then
            return
        end
        state.mode = "fight"
        local event = timeline.events[state.index]
        if event and state.frame >= event.start and state.cast == 0 then
            state.cast = state.index
            mechanics.raid.begin(mechanics, state, event)
        end
        mechanics.raid.update(mechanics, state, event)
        local miss, fatal, bleed, bleedCount = 0, 0, 0, 1
        local fireAge = state.frame - P.fireStart
        if
            fireAge >= 0
            and fireAge < P.fireInterval * P.fireSteps
            and fireAge % P.fireInterval == 0
        then
            local beat = fireAge // P.fireInterval
            for i, b in ipairs(bodies) do
                if not P.fireSafe(state, beat, b.x, b.y) then
                    miss = miss | (1 << (i - 1))
                end
            end
            state.fireMiss, state.fireAt = miss, state.frame
        end
        local hit = event and state.frame >= event.hit
        if hit then
            state.resolved, state.locked = state.index, {}
            for i, body in ipairs(bodies) do
                state.locked[i] = state.party[i].hp > 0 and { body.x, body.y } or {}
            end
            if event.kind == "bait" then
                state.puddles = {}
                for _, p in ipairs(state.locked) do
                    if #p > 0 then
                        state.puddles[#state.puddles + 1] = { p[1], p[2] }
                    end
                end
            elseif event.kind == "enrage" then
                for i, body in ipairs(bodies) do
                    Encounter.damage(state, i, state.party[i].hp, body)
                end
            else
                local floorMiss, floorFatal, floorBleed, towers =
                    mechanics.resolve(state, event, state.locked)
                local raidMiss, raidFatal, raidBleed = mechanics.raid.hit(mechanics, state, event)
                miss = miss | floorMiss | raidMiss
                fatal, bleed, bleedCount =
                    floorFatal | raidFatal, floorBleed | raidBleed, math.max(1, towers)
            end
            state.last, state.cast, state.index, state.miss = state.frame, 0, state.index + 1, miss
        end
        local collider = mechanics.raid.pending(state)
        miss, bleed = miss | collider, bleed | collider
        for i, b in ipairs(bodies) do
            local p, mask = state.party[i], 1 << (i - 1)
            if (miss & mask) ~= 0 then
                Encounter.mistake(
                    state,
                    i,
                    b,
                    (fatal & mask) ~= 0,
                    (bleed & mask) ~= 0 and bleedCount
                )
            end
            if p.bleedNext and state.frame >= p.bleedNext then
                Encounter.damage(state, i, p.bleedStacks, b)
                if p.hp > 0 then
                    p.bleedNext = p.bleedNext + bleedTick
                    if p.bleedNext > p.bleedUntil then
                        p.bleedNext, p.bleedUntil, p.bleedStacks = nil, 0, 0
                    end
                end
            end
        end
        local oldFloor = state.floor
        if hit then
            displace(state, event, state.locked)
            if event.name == "Azure Thunder" then
                state.floor = "Circle"
            elseif event.name == "Wicked Thunder" or (event.kind == "sunrise" and event.pattern == 1) then
                state.floor = "Full"
            elseif event.kind == "collapse" then
                state.floor = P.strip(state) < 0 and "West" or "East"
            elseif event.kind == "split" then
                state.floor = "Split"
            elseif event.kind == "restore" then
                state.floor = "Full"
            end
        end
        for i, body in ipairs(bodies) do
            local member, move = state.party[i], state.moves[i]
            if move and move.water then
                local x, y = motionPoint(move, state.frame)
                local fromX, fromY = motionPoint(move, state.frame - 1)
                falls = falls | fall(state, i, body, x, y, fromX, fromY, true)
            elseif oldFloor ~= state.floor and state.floor ~= "Full" then
                -- The tile can disappear underneath a living player or a waiting corpse.
                falls = falls | fall(state, i, body, member.x, member.y)
            end
        end
        state.miss = state.miss | falls
        local alive = false
        for _, member in ipairs(state.party) do
            if member.hp > 0 then
                alive = true
                break
            end
        end
        if not alive then
            state.mode, state.cast, state.last = "wipe", 0, state.frame
            return
        end
        if not Encounter.cinematic(state.frame) then
            raise(state, bodies)
        else
            for _, m in ipairs(state.party) do
                m.held, m.target = 0, 0
            end
        end
    end
    return Encounter
end
