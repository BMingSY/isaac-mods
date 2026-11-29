-- Lua 5.3, from the repository root.
local root = "mods/m4s_storm_circuit/scripts/"
function include(name)
    return dofile("mods/m4s_storm_circuit/" .. name .. ".lua")
end
local T = dofile(root .. "timeline.lua")
local M = dofile(root .. "mechanics.lua")
local S = dofile(root .. "skills.lua")(T.hz)
local E = dofile(root .. "encounter.lua")(T, M, S)
local function bodies()
    local r = {}
    for i = 1, 4 do
        r[i] = { x = (i - 2.5) * 0.35, y = 0.4, rx = 320, ry = 240, busy = false }
    end
    return r
end
local function pull()
    local s = E.new(0, 0)
    s.mode, s.frame = "fight", 0
    return s, bodies()
end
local s, b = pull()
s.party[2].hp = 8
E.damage(s, 2, 6, b[2])
assert(s.party[2].hp == 2)
E.damage(s, 2, 6, b[2])
assert(s.party[2].hp == 0 and s.party[2].x == b[2].x)
b[1].x, b[1].y = b[2].x, b[2].y
assert(E.reviveFrames == 45)
for i = 1, 20 do
    E.step(s, b)
end
b[1].busy = true
E.step(s, b)
assert(s.party[1].held == 0 and s.party[1].cd == 0)
b[1].busy = false
for i = 1, E.reviveFrames - 1 do
    E.step(s, b)
end
assert(s.party[1].held == 44 and s.party[2].hp == 0)
E.step(s, b)
assert(s.party[2].hp == 6 and s.party[1].cd == s.frame + 3600)
E.damage(s, 2, 6, b[2])
b[3].x, b[3].y = b[2].x, b[2].y
for i = 1, E.reviveFrames do
    E.step(s, b)
end
assert(s.party[2].hp == 6 and s.party[1].held == 0 and s.party[3].cd == s.frame + 3600)
local recharge = s.party[1].cd
s.frame = recharge - 2
E.damage(s, 2, 6, b[2])
E.step(s, b)
assert(s.party[1].held == 0)
E.step(s, b)
assert(s.party[1].held == 1)
-- Competing rescuers cannot both spend their cooldown.
s, b = pull()
E.damage(s, 4, 12, b[4])
b[1].x, b[1].y = b[4].x, b[4].y
b[2].x, b[2].y = b[4].x, b[4].y
for i = 1, E.reviveFrames do
    E.step(s, b)
end
assert(s.revives == 1 and s.party[1].cd > s.frame and s.party[2].cd == 0)
local codec = arg[1] and dofile(arg[1])
local snapshot = dofile(root .. "snapshot.lua")
local largest = 0
-- Every cast for every assignment has usable geometry. Hit each timestamp once
-- in a continuous real-tick simulation, preserving HP through all three swords.
for variation = 0, 3 do
    s, b = pull()
    s.order, s.rotation = variation, variation
    local seen = {}
    for ix, e in ipairs(T.events) do
        assert(e.start < e.hit and (ix == 1 or T.events[ix - 1].hit < e.start))
        -- Check cast ordering independently of the changing arena.
    end
    while s.mode == "fight" do
        local e = T.events[s.index]
        if s.frame + 1 == e.hit or (e.kind == "bombPass" and s.cast > 0) then
            for i, p in ipairs(b) do
                local x, y = M.marker(s, e, i)
                if x then
                    p.x, p.y = x, y
                end
            end
            if s.frame + 1 == e.hit and (e.kind == "sword" or e.kind == "sunrise") then
                seen[e.kind] = (seen[e.kind] or 0) + 1
            end
        end
        local age = s.frame + 1 - M.pattern.fireStart
        if age >= 0 and age < M.pattern.fireSteps * M.pattern.fireInterval then
            for i, p in ipairs(b) do
                p.x, p.y = M.pattern.firePath(s, i, s.frame + 1)
            end
        end
        E.step(s, b)
        for i, body in ipairs(b) do
            local x, y = E.motion(s, i)
            if x then
                body.x, body.y = x, y
            end
        end
        if codec and variation == 0 and s.frame == e.hit then
            local bytes = codec.encode(snapshot.capture(s))
            assert(#bytes <= codec.MAX_BYTES)
            largest = math.max(largest, #bytes)
            local received = snapshot.apply(codec.decode(bytes))
            for i, m in ipairs(s.party) do
                assert(received.party[i].x == m.x and received.party[i].hp == m.hp)
            end
        end
        if s.mode == "fight" then
            for _, p in ipairs(s.party) do
                assert(p.hp == 12, e.name .. " damaged a correct seat")
            end
        end
    end
    assert(s.mode == "wipe" and s.frame == 24135 and seen.sword == 3 and seen.sunrise == 2)
end
s, b = pull()
s.frame = math.floor(T.shift * T.hz + 0.5)
assert(not E.targetable(s))
s.frame = T.secondForm * T.hz
assert(E.targetable(s))
E.observeBoss(s, E.bossHealth - 0.7)
assert(s.boss == E.bossHealth - 0.7)
s.frame = 24134
E.observeBoss(s, 0)
E.step(s, b)
assert(s.mode == "victory")
s, b = pull()
s.party[1].maxHp, s.party[1].hp = 14, 14
local spread
for i, event in ipairs(T.events) do
    if event.kind == "raidStack" then
        spread = i
        break
    end
end
s.frame, s.index, s.cast = T.events[spread].hit - 1, spread, spread
s.raid.stack = 1
E.step(s, b)
assert(s.party[1].hp == 7)
assert(S.use(s, 1, S.sprint) and not S.use(s, 1, S.sprint) and S.use(s, 2, S.sprint))
assert(s.party[1].sprintUntil == s.frame + 300 and s.party[1].sprintReady == s.frame + 1800)
s.frame = s.party[1].sprintReady - 1
assert(not S.use(s, 1, S.sprint))
s.frame = s.frame + 1
assert(S.use(s, 1, S.sprint))
s.party[3].hp = 0
assert(not S.use(s, 3, S.sprint))
s.frame, s.index, s.cast = T.events[#T.events].hit - 1, #T.events, #T.events
s.party[1].hp = 14
E.step(s, b)
assert(s.mode == "wipe" and s.party[1].hp == 0)
print(
    "PASS four-seat timeline, assignments, half-max-health penalties, revives, Sprint, native boss HP and enrage"
)

-- Misses count at emission, allocation is per owner, and all four Litany windows expire separately.
s, b = pull()
for seat = 1, 4 do
    s.frame = seat
    assert(S.use(s, seat, S.team))
end
assert(S.use(s, 1, S.personal) and S.use(s, 3, S.personal))
for i = 1, 11 do
    local factor, charged = S.fire(s, 1, true)
    assert(
        charged == (i % 5 == 0) and math.abs(3.5 * factor - (charged and 13.86 or 4.62)) < 0.0001
    )
    local _, familiarCrit = S.fire(s, 1, false)
    assert(not familiarCrit and s.party[1].shots == i)
end
assert(s.party[3].shots == 0)
s.frame = 602
assert(math.abs(S.fire(s, 2, true) - 1.16) < 0.0001)
s.frame = 604
assert(S.fire(s, 1, true) == 1)

-- The next tier is set on death. A long wait for a raise does not consume or lower its penalty.
s, b = pull()
local m = s.party[2]
assert(S.use(s, 2, S.personal) and S.use(s, 2, S.team))
E.damage(s, 2, 12, b[2])
assert(m.weakTier == 1 and m.personalUntil == 0 and m.teamUntil == 600)
b[1].x, b[1].y = b[2].x, b[2].y
for i = 1, E.reviveFrames do
    E.step(s, b)
end
assert(m.weakUntil == s.frame + 3000 and m.graceUntil == s.frame + 90)
assert(math.abs(S.fire(s, 2, false) - 0.75 * 1.08) < 1e-6 and m.graceUntil > s.frame)
S.fire(s, 2, true)
assert(m.graceUntil == 0)
E.damage(s, 2, m.hp, b[2])
s.frame = s.frame + 3300
b[3].x, b[3].y = b[2].x, b[2].y
-- Set the next ordinary timeline cast beyond the assisted revival in this fixture.
s.index = #T.events
for i = 1, E.reviveFrames do
    E.step(s, b)
end
assert(
    m.hp == 6 and m.weakTier == 2 and m.weakUntil == s.frame + 3000 and S.fire(s, 2, false) == 0.5
)
assert(S.use(s, 2, S.personal) and m.graceUntil == 0)
for i = 1, 5 do
    local f, crit = S.fire(s, 2, true)
    assert(f == (i == 5 and 1.5 or 0.5) and crit == (i == 5))
end
E.damage(s, 2, 6, b[2])
assert(m.weakTier == 2)
m.hp = 6
S.raise(m, s.frame)
s.frame = m.weakUntil
assert(S.fire(s, 2, false) == 1)
E.damage(s, 2, 6, b[2])
assert(m.weakTier == 1)
s.puddles = { { 0.2, 0.2 }, { 0.4, 0.4 }, { 0.6, 0.6 }, { 0.8, 0.8 } }
s.resolved, s.locked = 7, { { 0.2, 0.2 }, { 0.4, 0.4 }, { 0.6, 0.6 }, { 0.8, 0.8 } }
local packed = snapshot.capture(s)
if codec then
    local bytes = codec.encode(packed)
    assert(#bytes < codec.MAX_BYTES)
    packed = codec.decode(bytes)
    print("Largest four-seat encounter view: " .. math.max(largest, #bytes) .. " bytes")
end
local view = snapshot.apply(packed)
assert(
    view.party[2].weakTier == 1 and view.party[2].shots == nil and view.party[1].cd == s.party[1].cd
)
assert(
    view.locked[4][1] == 0.8
        and #view.puddles == 4
        and view.resolved == 7
        and not snapshot.apply(false)
)
local O = dofile(root .. "ordnance.lua")
for _, case in ipairs({ { 49, "single", 1, 36 }, { 50, "fan", 3, 54 }, { 85, "homing", 1, 72 } }) do
    s, b = pull()
    s.party[1].hp = 0
    local function random(limit)
        return limit == 100 and case[1] or 0
    end
    local cycle, last, fired = {}, nil, 0
    for now = 0, 220 do
        s.frame = now
        local seat, kind, fire = O.step(cycle, s, random)
        assert(seat == 2)
        if fire then
            assert(
                kind == case[2] and #fire.angles == case[3] and (not last or now - last == case[4])
            )
            last, fired = now, fired + 1
        end
    end
    assert(fired >= 3)
end
assert(O.steer(179, -179) == 181 and O.steer(0, 90) == 4.5 and O.steer(0, -90) == -4.5)
print(
    "PASS personal shots, overlapping raid buffs, death/raise tiers, snapshot and three volley patterns"
)

-- XML drives the native timed bar. The host clock restores the same amount after a swap.
local xmlFile = assert(io.open("mods/m4s_storm_circuit/content/items.xml"))
local xml = xmlFile:read("*a")
xmlFile:close()
s, b = pull()
local timedItems = { ["Lance Charge"] = S.personal, ["Battle Litany"] = S.team, Sprint = S.sprint }
for name, skill in pairs(timedItems) do
    local declaration = assert(xml:match('<active [^>]-name="Storm Circuit ' .. name .. '"[^>]*>'))
    assert(
        declaration:match('chargetype="timed"')
            and tonumber(declaration:match('maxcharges="(%d+)"')) == skill.cooldown
    )
    assert(tonumber(declaration:match('initcharge="(%d+)"')) == skill.cooldown)
    assert(S.charge(s.party[1], -100, skill) == skill.cooldown)
    s.frame = 10
    assert(S.use(s, 1, skill))
    for _, elapsed in ipairs({
        0,
        1,
        30,
        skill.cooldown // 2,
        skill.cooldown - 1,
        skill.cooldown,
        skill.cooldown + 1,
    }) do
        assert(S.charge(s.party[1], 10 + elapsed, skill) == math.min(skill.cooldown, elapsed))
    end
end
print("PASS native timed charge configuration, intermediate fill and full-charge boundaries")
