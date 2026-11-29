-- Run with Lua 5.3 from the mod repository. Read the same room file the game loads.
local root = "mods/m4s_storm_circuit/"
local function read(path)
    local file = assert(io.open(root .. path, "rb"))
    local bytes = file:read("*a")
    file:close()
    return bytes
end
function include(name)
    return dofile(root .. name .. ".lua")
end
local data, offset = read("content/rooms/00.special rooms.stb"), 1
local function unpackRoom(format)
    local v = table.pack(string.unpack("<" .. format, data, offset))
    offset = v[v.n]
    return table.unpack(v, 1, v.n - 1)
end
local header, count = unpackRoom("c4I4")
assert(header == "STB1" and count == 1)
local typ, variant, subtype, _, length = unpackRoom("I4I4I4BI2")
local name = unpackRoom("c" .. length)
local weight, width, height, shape, doors, slots = unpackRoom("fBBBBI2")
local platform = include("scripts/platform")
assert(
    typ == 8
        and shape == 8
        and subtype == 0
        and variant == platform.variant
        and name == platform.name
)
assert(weight == 0 and width == 26 and height == 14 and doors == 8 and slots == 172)
local entrances = 0
for _ = 1, doors do
    local x, y, open = unpackRoom("i2i2B")
    assert(x == -1 or x == width or y == -1 or y == height)
    if open == 1 then
        assert(x == 6 and y == -1)
        entrances = entrances + 1
    end
end
assert(entrances == 1, "an off-grid room must provide a native entrance")
local pits = {}
for _ = 1, slots do
    local x, y, count, kind, v, sub, chance = unpackRoom("i2i2BI2I2I2f")
    local key = y * width + x
    assert(x >= 0 and x < width and y >= 0 and y < height and not pits[key])
    assert(count == 1 and kind == 3000 and v == 0 and sub == 0 and chance == 1)
    pits[key] = true
end
assert(offset == #data + 1)

local mt = {}
mt.__index = {
    Length = function(v)
        return math.sqrt(v.X ^ 2 + v.Y ^ 2)
    end,
    Resized = function(v, length)
        return v * (length / v:Length())
    end,
    LengthSquared = function(v)
        return v.X ^ 2 + v.Y ^ 2
    end,
}
function Vector(x, y)
    return setmetatable({ X = x, Y = y }, mt)
end
mt.__add = function(a, b)
    return Vector(a.X + b.X, a.Y + b.Y)
end
mt.__sub = function(a, b)
    return Vector(a.X - b.X, a.Y - b.Y)
end
mt.__mul = function(a, n)
    return Vector(a.X * n, a.Y * n)
end
GridRooms, RoomShape, RoomType =
    { ROOM_DEBUG_IDX = -3 }, { ROOMSHAPE_2x2 = 8 }, { ROOM_SUPERSECRET = 8 }
Direction, RoomTransitionAnim, EntityType =
    { NO_DIRECTION = -1 }, { FADE = 1 }, { ENTITY_PLAYER = 1 }
local start, index, descriptor = 84, 84, {}
local level = {
    GetStartingRoomIndex = function()
        return start
    end,
    GetCurrentRoomIndex = function()
        return index
    end,
    GetCurrentRoomDesc = function()
        return index == -3 and descriptor or {}
    end,
    GetRoomByIdx = function(_, i, dimension)
        assert(i == -3 and dimension == 0)
        return descriptor
    end,
}
local room = {
    GetRoomShape = function()
        return index == -3 and shape or 1
    end,
    GetGridWidth = function()
        return width + 2
    end,
    GetGridHeight = function()
        return height + 2
    end,
    GetGridPosition = function(_, i)
        return Vector(40 + (i % (width + 2)) * 40, 120 + (i // (width + 2)) * 40)
    end,
}
local players, arrivals, moves, lookups = {}, {}, {}, 0
for seat = 1, 4 do
    players[seat] = { Type = 1, seat = seat }
end
GetPtrHash = function(e)
    return e.seat or e
end
Isaac = {
    GetRoomEntities = function()
        return arrivals
    end,
    ExecuteCommand = function(command)
        assert(command == "goto s.supersecret." .. variant)
        lookups = lookups + 1
        descriptor.Data = { Type = typ, Variant = variant, Shape = shape, Name = name }
    end,
}
local game = {
    GetLevel = function()
        return level
    end,
    GetRoom = function()
        return room
    end,
    StartRoomTransition = function(_, i, direction, anim, player, dimension)
        assert(i == -3 and direction == -1 and anim == 1 and dimension == 0)
        moves[#moves + 1] = player.seat
    end,
}
Game = function()
    return game
end
local A = include("scripts/arena")
local entry = { fromRoom = start, fromDimension = 0, room = -3, dimension = 0 }
assert(not A.bounds() and not A.canEnter(entry))
assert(not A.assemble(game, players, 1) and lookups == 1 and table.concat(moves) == "1234")
assert(
    A.canEnter(entry)
        and not A.canEnter({ fromRoom = -3, fromDimension = 0, room = start, dimension = 0 })
)
index, arrivals = -3, { players[1], players[3], players[4] }
assert(not A.assemble(game, players, 2) and #moves == 4)
assert(not A.assemble(game, players, 31) and table.concat(moves) == "12342")
arrivals[4] = players[2]
assert(A.assemble(game, players, 32) and lookups == 1)
A.reset()
assert(A.assemble(game, players, 0) and #moves == 5)
local a = A.bounds()
assert(a.rx == 320 and a.ry == 240)
do
    local deck = include("scripts/deck")
    assert(platform.raidColumns == 4 and platform.southRows == 3)
    assert(2 * a.rx / platform.raidColumns == 2 * a.ry / platform.southRows)
    for row = 0, a.rows - 1 do
        for col = 0, a.columns - 1 do
            local x, y = (col + 0.5) * 40 - a.rx, (row + 0.5) * 40 - a.ry
            assert(deck.intact("Split", col, row) == (math.abs(x) > 160))
            assert(deck.intact("Circle", col, row) == (x * x + y * y <= 240 ^ 2))
        end
    end
end
do
    local aim = dofile("assets/m4s_storm_circuit/recording_aim.lua")
    local pattern = include("scripts/patterns")
    local boss = { Position = a.c, Size = 21, Visible = true }
    local player = { Position = boss.Position + Vector(-74, 67) }
    assert(aim.fire(boss, player) == 0, "a cardinal shot from this diagonal misses")
    player.Position, player.Velocity = a.c + Vector(-90, 39), Vector(0, -4)
    boss.Velocity = Vector(0, 0)
    assert(aim.fire(boss, player) == 8192, "sideways movement can carry a shot into the target")
    player.Velocity = Vector(0, 4)
    assert(aim.fire(boss, player) == 0, "movement away from the firing lane carries the shot wide")
    player.Velocity = Vector(0, 0)
    for _, lane in ipairs({ { -1, 0, 8192 }, { 1, 0, 16384 }, { 0, -1, 4096 }, { 0, 1, 32768 } }) do
        player.Position =
            aim.lane(a, A, pattern, { floor = "Full" }, boss.Position, lane[1], lane[2])
        assert(aim.fire(boss, player) == lane[3])
    end
    boss.Visible = false
    assert(aim.fire(boss, player) == 0)
    boss.Position = A.point(a, -0.92, 0)
    player.Position = aim.lane(a, A, pattern, { floor = "West" }, boss.Position, -1, 0)
    local x, y = A.relative(a, player.Position)
    assert(player.Position.X > boss.Position.X and pattern.walkable("West", x, y, 0.06))
end
for y = 0, height - 1 do
    for x = 0, width - 1 do
        local center = room:GetGridPosition((y + 1) * (width + 2) + x + 1)
        local u, v = A.relative(a, center)
        local inner = math.abs(u) < 1 and math.abs(v) < 1
        assert(inner == not pits[y * width + x])
        local p = A.point(a, u, v)
        assert(p.X == center.X and p.Y == center.Y)
    end
end
local p = { Position = A.point(a, 1.1, 0), Size = 12, Velocity = Vector(6, 2) }
A.confine(a, p)
assert(p.Position.X == a.c.X + a.rx - 12 and p.Velocity.X == 0 and p.Velocity.Y == 2)

-- Enter through the registered challenge, with room transfers staggered across host ticks.
do
    local def, spawns, callbacks = nil, {}, {}
    local function noop() end
    local function zero()
        return 0
    end
    ModCallbacks = {
        MC_ENTITY_TAKE_DMG = 1,
        MC_POST_ENTITY_KILL = 2,
        MC_EVALUATE_CACHE = 3,
        MC_USE_ITEM = 4,
        MC_POST_FIRE_TEAR = 5,
    }
    RegisterMod = function()
        return {
            HasData = function()
                return false
            end,
            AddCallback = function(_, kind, f)
                if kind then
                    callbacks[kind] = f
                end
            end,
        }
    end
    KColor = noop
    Color = function(r, g, b, a)
        return { R = r, G = g, B = b, A = a }
    end
    PickupVariant = { PICKUP_TROPHY = 370 }
    PlayerType, DoorSlot = { PLAYER_ISAAC = 0 }, { NUM_DOOR_SLOTS = 8 }
    CacheFlag = { CACHE_SPEED = 1, CACHE_DAMAGE = 2, CACHE_FIREDELAY = 4 }
    CollectibleType, ActiveSlot =
        { COLLECTIBLE_D6 = 105, COLLECTIBLE_SCHOOLBAG = 534 },
        { SLOT_PRIMARY = 0, SLOT_SECONDARY = 1, SLOT_POCKET = 2 }
    EntityCollisionClass, EntityGridCollisionClass = {}, {}
    EntityFlag = {
        FLAG_APPEAR = 1,
        FLAG_NO_KNOCKBACK = 2,
        FLAG_NO_PHYSICS_KNOCKBACK = 4,
        FLAG_NO_STATUS_EFFECTS = 8,
    }
    EntityType.ENTITY_GAPER, EntityType.ENTITY_EFFECT, EntityType.ENTITY_PICKUP = 10, 1000, 5
    local sprint, lance, litany = 735, 736, 737
    local activeIds = {
        ["Storm Circuit Sprint"] = sprint,
        ["Storm Circuit Lance Charge"] = lance,
        ["Storm Circuit Battle Litany"] = litany,
    }
    Isaac.GetItemIdByName = function(name)
        return assert(activeIds[name])
    end
    Isaac.GetEntityTypeByName = function()
        return 10
    end
    Isaac.GetEntityVariantByName = function()
        return 4304
    end
    Isaac.FindByType = function()
        return {}
    end
    local actorMethods = {
        GetMaxHearts = function(p)
            return p.max
        end,
        GetHearts = function(p)
            return p.hp
        end,
        GetSoulHearts = zero,
        GetNumBombs = zero,
        AddHearts = function(p, add)
            p.hp = math.min(p.max, p.hp + add)
        end,
        AddSoulHearts = noop,
        AddMaxHearts = function(p, add)
            p.max = p.max + add
        end,
        AddBombs = noop,
        HasCollectible = function(p, id)
            return p.items[id] ~= nil
        end,
        AddCollectible = function(p, id, charge, first, slot)
            p.items[id] = (p.items[id] or 0) + 1
            if slot then
                p.slots[slot] = id
            end
        end,
        RemoveCollectible = function(p, id, _, slot)
            p.items[id] = nil
            if slot then
                p.slots[slot] = nil
            end
        end,
        SetPocketActiveItem = function(p, id, slot)
            p.slots[slot] = id
        end,
        GetActiveItem = function(p, slot)
            return p.slots[slot] or 0
        end,
        SetActiveCharge = function(p, charge, slot)
            p.charges[slot] = charge
        end,
        GetActiveCharge = function(p, slot)
            return p.charges[slot]
        end,
        GetMovementInput = function()
            return Vector.Zero
        end,
        GetShootingInput = function()
            return Vector.Zero
        end,
        GetSprite = function()
            return {
                GetAnimation = function()
                    return "Idle"
                end,
                Play = noop,
                SetFrame = noop,
            }
        end,
        AddControlsCooldown = noop,
        AddCacheFlags = noop,
        EvaluateItems = noop,
        IsActiveEnemy = function()
            return false
        end,
        Exists = function(e)
            return not e.removed
        end,
        IsDead = function()
            return false
        end,
        ClearEntityFlags = noop,
        AddEntityFlags = noop,
        Remove = function(e)
            e.removed = true
        end,
        ToEffect = function(e)
            return e
        end,
        ToNPC = function(e)
            return e
        end,
    }
    for _, player in ipairs(players) do
        player.slots, player.charges = {}, {}
        player.items, player.max, player.hp, player.Size, player.Position =
            { [CollectibleType.COLLECTIBLE_D6] = 1 }, 6, 6, 12, Vector(320, 280)
        setmetatable(player, { __index = actorMethods })
    end
    Vector = setmetatable({ Zero = Vector(0, 0) }, {
        __call = function(_, x, y)
            return setmetatable({ X = x, Y = y }, mt)
        end,
    })
    Isaac.Spawn = function(kind, variant, subtype, pos)
        local e = setmetatable(
            { Type = kind, Variant = variant, SubType = subtype, Position = pos },
            { __index = actorMethods }
        )
        spawns[#spawns + 1] = e
        return e
    end
    room.GetCenterPos = function()
        return Vector(320, 280)
    end
    room.GetDoor = noop
    game.GetSeeds = function()
        return {
            GetStartSeed = function()
                return 4119
            end,
        }
    end
    game.IsPaused = function()
        return index == -3
    end
    RNG = function()
        return { SetSeed = noop, RandomInt = zero }
    end
    local handle = {
        IsAuthority = function()
            return true
        end,
        On = noop,
        OnLocalRender = noop,
        RequireEffectSync = noop,
        RegisterChallenge = function(_, definition)
            def = definition
            return { id = "test:m4s" }
        end,
    }
    IsaacLAN = {
        API_VERSION = 2,
        Attach = function()
            return handle
        end,
    }
    index, descriptor, arrivals, moves = start, {}, {}, {}
    dofile(root .. "main.lua")
    assert(def.players == 4 and def.version == 14 and def.capture() == false)
    local function step(tick, bodies)
        def.step({ players = bodies or players, tick = tick })
    end
    step(10, { players[1], players[2], players[3] })
    assert(#moves == 0 and #spawns == 0 and def.capture() == false)
    step(11)
    assert(#moves == 0 and #spawns == 1 and def.capture().mode == "lobby")
    step(12)
    assert(#moves == 0 and #spawns == 1)
    local portal = table.remove(spawns)
    players[3].Position = portal.Position
    step(13)
    assert(table.concat(moves) == "1234" and def.capture().mode == "entering")
    index, arrivals = -3, { players[4], players[1], players[2] }
    step(14)
    assert(#spawns == 0 and def.capture().mode == "entering")
    arrivals[4] = players[3]
    step(15)
    assert(#spawns == 2 and spawns[1].Type == EntityType.ENTITY_EFFECT and spawns[2].Type == 10)
    local snapshot = include("scripts/snapshot")
    local function authoritative()
        for i = 1, 64 do
            local _, inner = debug.getupvalue(def.step, 1)
            local name, value = debug.getupvalue(inner, i)
            if name == "state" then
                return value
            end
        end
    end
    local function checkPull()
        local state = snapshot.apply(def.capture())
        assert(state.mode == "countdown" and state.frame == -150)
        for i, player in ipairs(players) do
            local x, y = A.relative(a, player.Position)
            assert(math.abs(x) < 1 and math.abs(y) < 1)
            assert(state.party[i].maxHp == 12 and state.party[i].hp == 12)
            assert(player.max == 12 and player.hp == 12)
            assert(
                player:GetActiveItem(0) == lance
                    and player:GetActiveItem(1) == litany
                    and player:GetActiveItem(2) == sprint
            )
            for slot = 0, 2 do
                assert(player:GetActiveCharge(slot) == (slot == 1 and 3600 or 1800))
            end
            assert(
                player.items[CollectibleType.COLLECTIBLE_SCHOOLBAG] == 1
                    and player.items[lance] == 1
                    and player.items[litany] == 1
            )
            assert(not player.items[CollectibleType.COLLECTIBLE_D6])
        end
    end
    checkPull()
    step(18, { players[1], players[2], players[3] })
    assert(def.capture().mode == "waiting" and spawns[2].removed)
    arrivals[1] = players[3] -- the fourth seat is connected but still in the starting room
    step(19)
    assert(def.capture().mode == "waiting" and #spawns == 2)
    arrivals[1] = players[4]
    players[4].slots, players[4].charges = {}, {}
    players[4].items, players[4].max, players[4].hp = {}, 6, 6 -- a reconnect can supply a fresh body
    step(20)
    assert(#spawns == 3 and spawns[3].Type == 10)
    checkPull()
    local live, npc = authoritative(), spawns[3]
    local damage = callbacks[ModCallbacks.MC_ENTITY_TAKE_DMG]
    local familiar = {
        Player = players[4],
        ToPlayer = noop,
        ToFamiliar = function(e)
            return e
        end,
    }
    EntityType.ENTITY_TEAR = 2
    local tear = {
        Type = EntityType.ENTITY_TEAR,
        SpawnerEntity = familiar,
        ToPlayer = noop,
        ToFamiliar = noop,
    }
    assert(damage(nil, npc, 3.5, 0, { Entity = tear }) == false)
    live.mode, live.frame = "fight", 0
    assert(damage(nil, npc, 3.5, 0, { Entity = tear }) == nil and live.boss == npc.HitPoints)
    live.party[4].damageDownUntil = 900
    local bomb = { Type = 4, SpawnerEntity = familiar, ToPlayer = noop, ToFamiliar = noop }
    local calls = 0
    npc.TakeDamage = function(self, amount, flags, source, countdown)
        calls = calls + 1
        assert(amount == 7.5 and flags == 4 and source.Entity == bomb and countdown == 3)
        assert(damage(nil, self, amount, flags, source, countdown) == nil)
    end
    assert(damage(nil, npc, 10, 4, { Entity = bomb }, 3) == false and calls == 1)
    assert(damage(nil, npc, 3.5, 0, { Entity = tear }) == nil and calls == 1)
    live.party[4].damageDownUntil = 0
    assert(damage(nil, npc, 0.7, 0, {}) == nil and live.boss == npc.HitPoints)
    live.party[4].hp = 0
    assert(damage(nil, npc, 3.5, 0, { Entity = tear }) == false)
    local shooter = players[3]
    shooter.Damage, shooter.MaxFireDelay = 0.7, 1
    callbacks[ModCallbacks.MC_EVALUATE_CACHE](nil, shooter, CacheFlag.CACHE_DAMAGE)
    callbacks[ModCallbacks.MC_EVALUATE_CACHE](nil, shooter, CacheFlag.CACHE_FIREDELAY)
    assert(shooter.Damage == 0.7 and shooter.MaxFireDelay == 1)
    game.IsPaused = function()
        return false
    end
    local use = callbacks[ModCallbacks.MC_USE_ITEM]
    assert(use(nil, lance, nil, shooter).Discharge)
    assert(use(nil, litany, nil, players[1]).Discharge)
    assert(not use(nil, lance, nil, shooter).Discharge)
    shooter.ToPlayer = function(p)
        return p
    end
    shooter.ToFamiliar = noop
    for n = 1, 10 do
        local shot = {
            SpawnerEntity = shooter,
            CollisionDamage = 0.7,
            ChangeVariant = function(t, v)
                t.Variant = v
            end,
        }
        callbacks[ModCallbacks.MC_POST_FIRE_TEAR](nil, shot)
        local charged = n % 5 == 0
        assert((shot.Color ~= nil) == charged)
        assert(math.abs(shot.CollisionDamage - 0.7 * 1.08 * (charged and 3 or 1)) < 1e-6)
    end
    shooter.slots[0], shooter.slots[1] = shooter.slots[1], shooter.slots[0]
    live.cast = 1
    npc.HitPoints = npc.MaxHitPoints - 5.84
    live.party[1].hp = 8
    step(21)
    assert(
        shooter:GetActiveCharge(0) == 3600
            and shooter:GetActiveCharge(1) == 1
            and shooter:GetActiveCharge(2) == 1800
    )
    assert(players[1].hp == 8 and live.boss == npc.MaxHitPoints - 5.84)
    players[1]:AddHearts(1)
    step(22)
    assert(live.party[1].hp == 9 and players[1].hp == 9)
    live.party[1].hp = 2 -- damage already resolved, but the body still shows the previous HP
    players[1]:AddHearts(1)
    step(23)
    assert(live.party[1].hp == 3 and players[1].hp == 3)
    live.party[1].hp = 0
    step(24)
    players[1]:AddHearts(1)
    step(25)
    assert(live.party[1].hp == 0 and players[1].hp == 1)
    for _, member in ipairs(live.party) do
        member.hp = 0
    end
    step(26)
    assert(live.mode == "wipe")
    for tick = 27, 146 do
        step(tick)
    end
    game.IsPaused = function()
        return true
    end
    step(147)
    checkPull()
    assert(#spawns == 4 and spawns[4].Type == 10 and #moves == 4)
    live, npc = authoritative(), spawns[4]
    live.mode = "fight"
    callbacks[ModCallbacks.MC_POST_ENTITY_KILL](nil, npc)
    assert(live.mode == "victory" and live.boss == 0)
    def.reset()
    assert(def.capture() == false and spawns[1].removed and npc.removed)
end

-- Walk between successive personal tells in world units. Allow a 0.3 s reaction and
-- aim 8 units inside the safe zone. No movement during downtime is needed by this route.
local T, M = include("scripts/timeline"), include("scripts/mechanics")
local stepDistance, reaction, clearance = 4, 9, 8
local worst, tightest = 0, math.huge
for rotation = 0, 3 do
    for order = 0, 3 do
        local state = { order = order, rotation = rotation, puddles = {}, party = {} }
        local party = {}
        for seat = 1, 4 do
            party[seat] = { seat % 2 == 1 and -0.36 or 0.36, seat <= 2 and 0.33 or 0.65 }
        end
        for _, event in ipairs(T.events) do
            for seat, previous in ipairs(party) do
                state.party[seat] = { hp = 12, x = previous[1], y = previous[2], spark = 0, sparkEnd = 0 }
                local mx, my = M.marker(state, event, seat)
                if mx then
                    assert(math.abs(mx) * a.rx + 12 <= a.rx and math.abs(my) * a.ry + 12 <= a.ry)
                end
                local function safe(x, y)
                    -- The electric cage is visible during the preceding discharge.
                    if event.kind == "chargeDrop" and not M.raid.capacitors.cageSafe(state, event.pattern, x, y) then
                        return false
                    end
                    return M.safe(state, event, seat, x, y)
                        and M.safe(state, event, seat, x - clearance / a.rx, y)
                        and M.safe(state, event, seat, x + clearance / a.rx, y)
                        and M.safe(state, event, seat, x, y - clearance / a.ry)
                        and M.safe(state, event, seat, x, y + clearance / a.ry)
                end
                local x, y = previous[1], previous[2]
                if not safe(x, y) then
                    local best, gx, gy = math.huge
                    for ix = -9, 9 do
                        for iy = -9, 9 do
                            local nx, ny = ix / 10, iy / 10
                            local dist = ((x - nx) * a.rx) ^ 2 + ((y - ny) * a.ry) ^ 2
                            if dist < best and safe(nx, ny) then
                                best, gx, gy = dist, nx, ny
                            end
                        end
                    end
                    local ticks = reaction + math.ceil(math.sqrt(best) / stepDistance)
                    local spare = event.hit - event.start - ticks
                    assert(
                        spare >= 0,
                        string.format("%s D%d needs %d more ticks", event.name, seat, -spare)
                    )
                    worst, tightest = math.max(worst, math.sqrt(best)), math.min(tightest, spare)
                    party[seat] = { gx, gy }
                end
            end
            if event.kind == "bait" then
                state.puddles = { table.unpack(party) }
            end
        end
    end
end
print(
    string.format(
        "PASS native 2x2 layout, 192 floor / 172 pit tiles, four-seat entry, %d casts, 16 assignments; longest route %.0f units, minimum margin %d ticks",
        #T.events,
        worst,
        tightest
    )
)

-- The native generator places decorative grid entities on otherwise empty metal tiles.
-- Model its deferred removals, including a rebuild over a previously decorated tile.
do
    GridEntityType = { GRID_PIT = 7, GRID_DECORATION = 1 }
    GridCollisionClass = { COLLISION_PIT = 1, COLLISION_NONE = 0 }
    local cells, removed, unchanged = {}, {}, {}
    local room = {}
    function room:GetGridIndex(v)
        return math.floor(v.Y + 6) * 16 + math.floor(v.X + 8)
    end
    function room:GetGridEntity(index)
        return cells[index]
    end
    function room:SpawnGridEntity(index, kind, variant, seed, data)
        assert(not cells[index])
        cells[index] = {
            GetType = function()
                return kind
            end,
            CollisionClass = kind == GridEntityType.GRID_PIT and GridCollisionClass.COLLISION_PIT
                or 0,
            Desc = { Variant = variant, SpawnSeed = seed, VarData = data },
        }
    end
    function room:RemoveGridEntity(index)
        removed[index] = true
    end
    for i = 0, 191, 13 do
        room:SpawnGridEntity(i, 1, 2, 11 + i, 3)
        unchanged[i] = cells[i].Desc
    end
    room:SpawnGridEntity(193, 7, 0, 1, 0)
    Game = function()
        return {
            GetRoom = function()
                return room
            end,
        }
    end
    local deck = { c = Vector(0, 0), rx = 8, ry = 6, rows = 12, columns = 16 }
    local terrain = include("scripts/terrain")
    local function settle(shape, expected)
        for _ = 1, 4 do
            terrain.apply(deck, shape)
            for i in pairs(removed) do
                cells[i], removed[i] = nil, nil
            end
        end
        local count = 0
        for i = 0, 191 do
            if cells[i] and cells[i]:GetType() == 7 then
                assert(cells[i].CollisionClass == GridCollisionClass.COLLISION_NONE)
                count = count + 1
            end
        end
        assert(count == expected and cells[193]:GetType() == 7)
        assert(cells[193].CollisionClass == GridCollisionClass.COLLISION_PIT)
    end
    settle("Full", 0)
    settle("East", 144)
    settle("West", 144)
    settle("Split", 96)
    settle("Circle", 80)
    settle("Full", 0)
    for i, old in pairs(unchanged) do
        local d = assert(cells[i]).Desc
        assert(
            d.Variant == old.Variant and d.SpawnSeed == old.SpawnSeed and d.VarData == old.VarData
        )
    end
end
print("PASS native deck mutations, deferred removals and restoration of floor decorations")

-- A downed player on the trophy cannot finish for the party. A rejected finish is retried once accepted.
do
    local entry = include("scripts/entry")
    local bounds = { c = Vector(320, 280), rx = 320 }
    local state = { floor = "Split", party = { { hp = 0 }, { hp = 12 }, { hp = 0 }, { hp = 0 } } }
    local party = {}
    for i = 1, 4 do
        party[i] = {
            Size = 12,
            Position = Vector(600, 400),
            IsDead = function()
                return false
            end,
        }
    end
    local prize, count, submissions = nil, 0, 0
    Isaac.Spawn = function(kind, variant, _, pos)
        assert(kind == EntityType.ENTITY_PICKUP and variant == PickupVariant.PICKUP_TROPHY)
        count = count + 1
        prize = {
            Position = pos,
            Size = 14,
            Exists = function(e)
                return not e.removed
            end,
            ToPickup = function(e)
                return e
            end,
            Remove = function(e)
                e.removed = true
            end,
        }
        return prize
    end
    local function finish()
        submissions = submissions + 1
        return submissions == 2
    end
    entry.prize(state, bounds, party, finish)
    assert(prize.Position.X < bounds.c.X - bounds.rx * 0.25)
    party[1].Position, prize.Wait = prize.Position, 0
    for _ = 1, 150 do
        entry.prize(state, bounds, party, finish)
    end
    assert(count == 1 and submissions == 0)
    party[2].Position = prize.Position
    for _ = 1, 10 do
        entry.prize(state, bounds, party, finish)
    end
    assert(count == 1 and submissions == 2 and prize.removed)
end
print(
    "PASS physical trophy, safe placement on split floor, living contact and idempotent completion"
)
