local mod = RegisterMod("M4S - Storm Circuit", 1)
local settings = include("scripts/settings")(mod)
local Timeline = include("scripts/timeline")
local Mechanics = include("scripts/mechanics")
local Skills = include("scripts/skills")(Timeline.hz)
local Encounter = include("scripts/encounter")(Timeline, Mechanics, Skills)
local ShotArt = include("scripts/shot_art")
local Snapshot = include("scripts/snapshot")
local Ordnance = include("scripts/ordnance")
local Arena = include("scripts/arena")
local Entry = include("scripts/entry")
local Terrain = include("scripts/terrain")
local poseLengths = include("scripts/rig_poses")
local P = Mechanics.pattern
local preparePlayer = include("scripts/loadout")
local makeDisplay = include("scripts/display")
local lan, display, state, boss, dais
local pose, poseStart
local challenges = {}
local ids, byItem, volley = {}, {}, {}
local readyBodies, owners, invulnerable, collisions = {}, {}, {}, {}
local appliedHearts = {}
local game = Game()
local function active()
    return state ~= nil
end
local function valid(e)
    return e and e:Exists() and not e:IsDead()
end
local function idOf(player)
    return owners[GetPtrHash(player)] or (lan and lan:GetOwnerId(player))
end
local function reset()
    if state and lan:IsAuthority() then
        local bounds = Arena.bounds()
        if bounds then
            Terrain.apply(bounds, "Full")
        end
    end
    Terrain.reset()
    state = nil
    volley = {}
    for i, player in pairs(readyBodies) do
        if valid(player) then
            player.Visible = true
            player.ControlsCooldown = 0
            if collisions[i] then
                player.EntityCollisionClass = collisions[i]
            end
            player:AddCacheFlags(CacheFlag.CACHE_SPEED)
            player:EvaluateItems()
        end
    end
    for _, e in pairs({ boss, dais }) do
        if valid(e) then
            e:Remove()
        end
    end
    boss, dais = nil, nil
    appliedHearts = {}
    readyBodies, owners, invulnerable, collisions = {}, {}, {}, {}
    Entry.reset()
    Arena.reset()
    display.reset()
end
local function refreshSpeed(player)
    player:AddCacheFlags(CacheFlag.CACHE_SPEED)
    player:EvaluateItems()
end
local function clearShots(includeRaid)
    volley = {}
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PROJECTILE, -1, -1, false, false)) do
        if e:GetData().stormShot or includeRaid and e:GetData().stormRing then
            e:Remove()
        end
    end
end
local function spawn(bounds)
    local room = game:GetRoom()
    for door = 0, DoorSlot.NUM_DOOR_SLOTS - 1 do
        local entity = room:GetDoor(door)
        if entity then
            entity:Close(true)
        end
    end
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        if e.Type == EntityType.ENTITY_PICKUP or e:IsActiveEnemy(false) then
            e:Remove()
        end
    end
    if not valid(dais) then
        dais = Isaac.Spawn(EntityType.ENTITY_EFFECT, ids.dais, 0, bounds.c, Vector.Zero, nil)
            :ToEffect()
        dais.Timeout = -1
        -- A persistent world sprite stays available to late replicas and to the second-form animation.
        dais.DepthOffset = -1000
    end
    boss = Isaac.Spawn(ids.type, ids.boss, 0, Arena.point(bounds, 0, -0.57), Vector.Zero, nil)
        :ToNPC()
    pose = nil
    boss:ClearEntityFlags(EntityFlag.FLAG_APPEAR)
    boss:AddEntityFlags(
        EntityFlag.FLAG_NO_KNOCKBACK
            | EntityFlag.FLAG_NO_PHYSICS_KNOCKBACK
            | EntityFlag.FLAG_NO_STATUS_EFFECTS
    )
    boss.EntityCollisionClass = EntityCollisionClass.ENTCOLL_PLAYEROBJECTS
    boss.GridCollisionClass = EntityGridCollisionClass.GRIDCOLL_NONE
    boss.CollisionDamage = 0
    boss.SpriteScale = Vector(0.56, 0.56)
    boss.MaxHitPoints = Encounter.bossHealth
    boss.HitPoints = state.boss
end
local function drawSlot(id, player, member, bounds)
    local hp = math.max(1, member.hp) -- reserve the native body so co-op cannot turn it into a mobile ghost
    if player:GetHearts() ~= hp then
        player:AddHearts(hp - player:GetHearts())
    end
    appliedHearts[id] = player:GetHearts()
    player.Visible = member.hp > 0
    if member.hp == 0 then
        collisions[id] = collisions[id] or player.EntityCollisionClass
        player.EntityCollisionClass = EntityCollisionClass.ENTCOLL_NONE
        player.Position = Arena.point(bounds, member.x, member.y)
        player.Velocity = Vector.Zero
        player:AddControlsCooldown(2)
    elseif collisions[id] then
        player.EntityCollisionClass = collisions[id]
        collisions[id] = nil
        player.Position = Arena.point(bounds, member.x, member.y)
        player.Velocity = Vector.Zero
    end
    if member.sprintUntil > 0 and (member.hp == 0 or state.frame >= member.sprintUntil) then
        member.sprintUntil = 0
        refreshSpeed(player)
    end
    for slot = ActiveSlot.SLOT_PRIMARY, ActiveSlot.SLOT_POCKET do
        local skill = byItem[player:GetActiveItem(slot)]
        if skill then
            local charge = Skills.charge(member, state.frame, skill)
            if player:GetActiveCharge(slot) ~= charge then
                player:SetActiveCharge(charge, slot)
            end
        end
    end
end
local function ordinaryAttack(bounds, players)
    local rng = boss:GetDropRNG()
    local seat, kind, fire = Ordnance.step(volley, state, function(limit)
        return rng:RandomInt(limit)
    end)
    if not seat then
        return false
    end
    local delta = players[seat].Position - boss.Position
    if delta:Length() > 58 then
        boss.Position = Arena.clamp(bounds, boss.Position + delta:Resized(1.05), boss.Size)
    end
    if fire then
        local direction = delta:LengthSquared() > 0 and delta:Resized(fire.speed)
            or Vector(0, fire.speed)
        for _, angle in ipairs(fire.angles) do
            local tracking = kind == "homing"
            local shot = Isaac.Spawn(
                EntityType.ENTITY_PROJECTILE,
                ProjectileVariant.PROJECTILE_TEAR,
                0,
                boss.Position,
                direction:Rotated(angle),
                boss
            ):ToProjectile()
            local data = shot:GetData()
            data.stormShot = true
            if tracking then
                data.stormTarget = seat
            end
            shot.FallingAccel = -0.065
            if tracking then
                ShotArt.mark(shot, "ring")
            else
                shot.Color = Color(0.65, 0.82, 1, 1, 0.12, 0, 0.18)
            end
        end
    end
    return kind ~= nil
end
local function raidRing(event)
    -- Three lanes in each quadrant stay readable while consecutive waves overlap.
    local phase = P.pulseDegrees(state, event)
    for i = 0, 35 do
        if i % 9 ~= 0 and i % 9 ~= 1 then
            local direction = Vector.FromAngle(phase + i * 10)
            local shot = Isaac.Spawn(
                EntityType.ENTITY_PROJECTILE,
                ProjectileVariant.PROJECTILE_TEAR,
                0,
                boss.Position + direction * 12,
                direction * 4.8,
                boss
            ):ToProjectile()
            shot:GetData().stormRing = state.resolved
            shot.Color = Color(0.80, 0.55, 1, 1, 0.19, 0.10, 0.30)
            shot.Height, shot.FallingSpeed, shot.FallingAccel = -12, 0, -0.1
        end
    end
end
local function step(ctx, guided)
    if not ctx.players[1] or not ctx.players[2] or not ctx.players[3] or not ctx.players[4] then
        if state and state.mode ~= "lobby" and state.mode ~= "waiting" then
            clearShots(true)
            state.mode, state.cast = "waiting", 0
            if valid(boss) then
                boss:Remove()
            end
        end
        return
    end
    if not state then
        local rng = RNG()
        rng:SetSeed(math.max(1, (game:GetSeeds():GetStartSeed() ~ ctx.tick) & 0x7fffffff), 35)
        state = Encounter.new(rng:RandomInt(4), rng:RandomInt(4), rng:RandomInt(0x3fffffff), guided)
        state.mode = "lobby"
        for i, player in ipairs(ctx.players) do
            owners[GetPtrHash(player)], readyBodies[i] = i, player
            preparePlayer(player, Encounter.maxHealth, ids, byItem)
        end
    end
    if state.mode == "lobby" then
        if not Entry.prepare(game, ctx.players, ids.portal) then
            return
        end
        state.mode = "entering"
    end
    local starting = state.mode == "entering" or state.mode == "waiting"
    if starting and not Arena.assemble(game, ctx.players, ctx.tick) then
        return
    end
    local bounds = Arena.bounds()
    if not bounds then
        return
    end
    if starting or (state.mode == "wipe" and state.frame - state.last >= 4 * Timeline.hz) then
        if state.mode ~= "entering" then
            local rng = RNG()
            rng:SetSeed(math.max(1, (game:GetSeeds():GetStartSeed() ~ ctx.tick) & 0x7fffffff), 35)
            state =
                Encounter.new(rng:RandomInt(4), rng:RandomInt(4), rng:RandomInt(0x3fffffff), guided)
        end
        state.mode = "countdown"
        Terrain.apply(bounds, state.floor)
        clearShots(true)
        spawn(bounds)
        invulnerable = {}
        for i, player in ipairs(ctx.players) do
            owners[GetPtrHash(player)], readyBodies[i] = i, player
            local member = state.party[i]
            preparePlayer(player, Encounter.maxHealth, ids, byItem)
            member.maxHp, member.hp = player:GetMaxHearts(), player:GetHearts()
            appliedHearts[i] = member.hp
            player.Visible = true
            player.ControlsCooldown = 0
            if collisions[i] then
                player.EntityCollisionClass = collisions[i]
                collisions[i] = nil
            end
            player.Position =
                Arena.point(bounds, (i % 2 == 1 and -1 or 1) * 0.36, i <= 2 and 0.33 or 0.65)
            player.Velocity = Vector.Zero
        end
    end
    if game:IsPaused() then
        return
    end
    local bodies = {}
    for i, player in ipairs(ctx.players) do
        owners[GetPtrHash(player)], readyBodies[i] = i, player
        Arena.confine(bounds, player)
        local pressing = player:GetMovementInput():LengthSquared() > 0.015
            or player:GetShootingInput():LengthSquared() > 0.015
        local slot = state.party[i]
        -- A native heal can arrive between two writes of the encounter's health.
        -- Apply only that delta so a pending mechanic hit cannot be undone by stale body HP.
        slot.maxHp = player:GetMaxHearts()
        if slot.hp > 0 then
            local healed = math.max(0, player:GetHearts() - appliedHearts[i])
            slot.hp = math.min(slot.maxHp, slot.hp + healed)
        end
        if slot.held > 0 and not pressing then
            local anchor = Arena.point(bounds, slot.originX, slot.originY)
            if (player.Position - anchor):LengthSquared() < 16 ^ 2 then
                player.Position = anchor
                player.Velocity = Vector.Zero
            end
        end
        local x, y = Arena.relative(bounds, player.Position)
        bodies[i] = {
            x = x,
            y = y,
            rx = bounds.rx,
            ry = bounds.ry,
            footRadius = player.Size * bounds.columns / (2 * bounds.rx),
            busy = pressing or player.Velocity:LengthSquared() > 0.15,
        }
    end
    if state.mode == "fight" and boss and boss:Exists() then
        Encounter.observeBoss(state, boss:IsDead() and 0 or boss.HitPoints)
    end
    local prevCast, prevMode = state.cast, state.mode
    Encounter.step(state, bodies)
    if
        state.mode == "fight"
        and state.last == state.frame
        and state.resolved
        and Timeline.events[state.resolved].kind == "pulse"
        and valid(boss)
    then
        raidRing(Timeline.events[state.resolved])
    end
    Terrain.apply(bounds, state.floor)
    for i, player in ipairs(ctx.players) do
        local x, y = Encounter.motion(state, i)
        if x then
            player.Position = Arena.point(bounds, x, y)
            player.Velocity = Vector.Zero
            player:AddControlsCooldown(2)
        end
        if Encounter.cinematic(state.frame) then
            player.Velocity = Vector.Zero
            player:AddControlsCooldown(2)
        end
        drawSlot(i, player, state.party[i], bounds)
    end
    if state.mode == "victory" then
        clearShots(true)
        if valid(boss) then
            boss:Remove()
        end
        Entry.prize(state, bounds, ctx.players, function()
            return challenges[state.guided and "easy" or "hard"]:Finish()
        end)
        return
    end
    if state.mode == "wipe" then
        if prevMode ~= "wipe" then
            clearShots(true)
        end
        return
    end
    if not valid(boss) then
        spawn(bounds)
    end
    local two = state.frame >= Timeline.secondForm * Timeline.hz
    local event = Timeline.events[state.index]
    local southDeck = state.frame >= Timeline.landing * Timeline.hz
    local stage = state.floor ~= "Full" and state.floor or (southDeck and "Fractured" or "Idle")
    if dais:GetSprite():GetAnimation() ~= stage then
        dais:GetSprite():Play(stage, true)
    end
    if Encounter.cinematic(state.frame) then
        if state.frame == Timeline.shift * Timeline.hz then
            clearShots(true)
        end
        local x, y = Mechanics.anchor(state, event)
        boss.Position, boss.Velocity = Arena.point(bounds, x, y), Vector.Zero
        local elapsed = state.frame - Timeline.arrival * Timeline.hz
        boss.Visible = elapsed >= 0
        if boss.Visible then
            local sprite = boss:GetSprite()
            sprite.FlipX = false
            pose = "EmergeII"
            sprite:SetFrame(pose, math.min(elapsed, poseLengths[pose] - 1))
        end
        return
    end
    boss.Visible = true
    local suffix = two and "II" or ""
    local anim = "Idle" .. suffix
    local returning = false
    if state.mode == "fight" and event and state.cast == 0 and state.frame >= event.start - 40 then
        local x, y = Mechanics.anchor(state, event)
        local dest = Arena.point(bounds, x, y)
        local delta = dest - boss.Position
        local time = math.max(1, event.start - state.frame)
        if delta:Length() > time * 3 or volley.returning then
            returning = true
            if not volley.returning then
                clearShots()
                volley.returning = true
            end
        end
    end
    if state.cast > 0 or returning then
        if prevCast ~= state.cast and state.cast ~= 0 then
            clearShots()
        end
        local x, y = Mechanics.anchor(state, event)
        local delta = Arena.point(bounds, x, y) - boss.Position
        local distance = delta:Length()
        local sprite = boss:GetSprite()
        if distance > 0.15 then
            boss.Position = boss.Position + delta:Resized(math.min(distance, 18))
            if math.abs(delta.X) > 3 then
                sprite.FlipX = delta.X < 0
            end
        end
        boss.Velocity = Vector.Zero
        if distance > 5 or returning then
            anim = "Dash" .. suffix
        else
            local k = event.kind
            anim = "Cast" .. suffix
            if k == "collapse" or k == "barrage" then
                sprite.FlipX = P.strip(state) > 0
                anim = "Cannon"
            elseif
                k == "flight"
                or k == "electrifying"
                or k == "fork"
                or k == "wave"
                or k == "ring"
            then
                anim = "Wings"
            elseif k == "tail" or k == "tailTell" then
                local water, ox = P.tail(state, event)
                anim = water and "WaterTail" or "FireTail"
                sprite.FlipX = ox < 0
            elseif k == "claw" then
                anim = Mechanics.clawMiddle(state, event) and "SwordII" or "SweepII"
            elseif k == "launch" then
                anim = "Cannon"
            end
        end
    elseif
        state.mode == "fight" and (not two or state.frame >= Timeline.crossTail * Timeline.hz)
    then
        if state.frame - state.last < 9 and state.index > 1 then
            anim = "Strike" .. suffix
        end
        if ordinaryAttack(bounds, ctx.players) then
            anim = "Strike" .. suffix
        end
    end
    local sprite = boss:GetSprite()
    if pose ~= anim then
        pose, poseStart = anim, state.frame
        sprite:Play(anim, true)
    end
    sprite:SetFrame(anim, (state.frame - poseStart) % poseLengths[anim])
end
local function attach()
    if lan then
        return
    end
    local api = rawget(_G, "IsaacLAN")
    if not api or api.API_VERSION ~= 2 then
        return
    end
    local handle = api:Attach(mod, "isaac-mods.storm-circuit")
    if not handle.RegisterChallenge then
        mod:RemoveCallback(ModCallbacks.MC_POST_RENDER, attach)
        return
    end
    lan = handle
    settings.attach(lan)
    ids.type = Isaac.GetEntityTypeByName("Storm Circuit Conductor")
    ids.boss = Isaac.GetEntityVariantByName("Storm Circuit Conductor")
    ids.dais = Isaac.GetEntityVariantByName("Storm Circuit Dais")
    ids.portal = Isaac.GetEntityVariantByName("Storm Circuit Gate")
    ids.sprint = Isaac.GetItemIdByName("Storm Circuit Sprint")
    ids.personal = Isaac.GetItemIdByName("Storm Circuit Lance Charge")
    ids.team = Isaac.GetItemIdByName("Storm Circuit Battle Litany")
    byItem =
        { [ids.personal] = Skills.personal, [ids.team] = Skills.team, [ids.sprint] = Skills.sprint }
    display = makeDisplay(Timeline, Mechanics, Encounter, Arena, lan, settings)
    for _, mode in ipairs({ "easy", "hard" }) do
        local guided = mode == "easy"
        challenges[mode] = lan:RegisterChallenge({
            id = guided and "m4s" or "m4s-hard",
            version = 14,
            name = guided and "M4S 狡雷（简单）" or "M4S 狡雷（困难）",
            players = 4,
            character = PlayerType.PLAYER_ISAAC,
            step = function(ctx)
                step(ctx, guided)
            end,
            canEnter = Arena.canEnter,
            capture = function()
                return Snapshot.capture(state)
            end,
            apply = function(snapshot)
                state = Snapshot.apply(snapshot)
            end,
            reset = reset,
        })
    end
    lan:RequireEffectSync(ids.dais)
    lan:RequireEffectSync(ids.portal)
    lan:On("StateReset", display.reset)
    lan:OnLocalRender(function(view)
        local ours = view.challengeId == challenges.easy.id
            or view.challengeId == challenges.hard.id
        display.render(ours and state or nil, view.ownerId)
    end)
end
mod:AddCallback(ModCallbacks.MC_POST_RENDER, attach)
mod:AddCallback(ModCallbacks.MC_EVALUATE_CACHE, function(_, player, flag)
    if active() and flag == CacheFlag.CACHE_SPEED then
        local member = state.party[idOf(player)]
        player.MoveSpeed = player.MoveSpeed + (Encounter.baseSpeed - 1)
        if member and member.hp > 0 and member.sprintUntil > math.max(0, state.frame) then
            player.MoveSpeed = player.MoveSpeed * Encounter.sprintMultiplier
        end
    end
end)
mod:AddCallback(ModCallbacks.MC_USE_ITEM, function(_, item, _, player)
    if not active() then
        return
    end
    local skill = byItem[item]
    if not skill then
        return
    end
    local used = lan:IsAuthority()
        and not Encounter.cinematic(state.frame)
        and not (state.moves or {})[idOf(player)]
        and Skills.use(state, idOf(player), skill)
    if used and item == ids.sprint then
        refreshSpeed(player)
    end
    return { Discharge = used == true, Remove = false, ShowAnim = false }
end)
mod:AddCallback(ModCallbacks.MC_POST_FIRE_TEAR, function(_, tear)
    if not active() or not lan:IsAuthority() then
        return
    end
    local spawner = tear.SpawnerEntity
    if not spawner then
        return
    end
    local direct, familiar = spawner:ToPlayer(), spawner:ToFamiliar()
    local player = direct or (familiar and familiar.Player)
    local seat = player and idOf(player)
    if not seat then
        return
    end
    if Encounter.cinematic(state.frame) or (state.moves or {})[seat] then
        tear:Remove()
        return
    end
    local nativeDamage = tear.CollisionDamage
    local factor, charged = Skills.fire(state, seat, direct ~= nil)
    if charged then
        ShotArt.mark(tear, "crystal")
    end
    tear.CollisionDamage = nativeDamage * factor
end)
mod:AddCallback(ModCallbacks.MC_POST_PROJECTILE_UPDATE, function(_, shot)
    if not active() or not lan:IsAuthority() then
        return
    end
    local seat = shot:GetData().stormTarget
    if not seat or shot.FrameCount > Ordnance.trackingFrames then
        return
    end
    local target = readyBodies[seat]
    if not valid(target) or state.party[seat].hp == 0 then
        return
    end
    local delta = target.Position - shot.Position
    if delta:LengthSquared() > 0 then
        local direction = Ordnance.steer(shot.Velocity:GetAngleDegrees(), delta:GetAngleDegrees())
        shot.Velocity = Vector.FromAngle(direction) * shot.Velocity:Length()
    end
end)
mod:AddCallback(ModCallbacks.MC_PRE_PROJECTILE_COLLISION, function(_, shot, other)
    if not active() or not lan:IsAuthority() then
        return
    end
    local ring, player = shot:GetData().stormRing, other:ToPlayer()
    if not ring or not player then
        return
    end
    local id = idOf(player)
    if id and state.mode == "fight" then
        local member = state.party[id]
        if
            member.hp > 0
            and not (member.ringHits and member.ringHits[ring])
            and state.frame >= member.graceUntil
        then
            local bounds = Arena.bounds()
            if bounds then
                local x, y = Arena.relative(bounds, player.Position)
                Encounter.mistake(state, id, { x = x, y = y })
                member.ringHits = member.ringHits or {}
                member.ringHits[ring] = true
            end
        end
    end
    shot:Remove()
    return true
end)
mod:AddCallback(ModCallbacks.MC_POST_TEAR_RENDER, function(_, tear, offset)
    if active() then
        ShotArt.draw(game, tear, offset, "crystal")
    end
end)
mod:AddCallback(ModCallbacks.MC_POST_PROJECTILE_RENDER, function(_, shot, offset)
    if active() and shot.Variant == ProjectileVariant.PROJECTILE_TEAR then
        ShotArt.draw(game, shot, offset, "ring")
    end
end)
mod:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    if
        state
        and (state.mode == "lobby" or state.mode == "entering")
        and game:GetLevel():GetCurrentRoomIndex() == game:GetLevel():GetStartingRoomIndex()
    then
        Entry.seal(game:GetRoom())
    end
end)
mod:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION, function(_, pickup, other)
    if active() and other:ToPlayer() and Arena.bounds() then
        return true
    end
end, PickupVariant.PICKUP_TROPHY)
mod:AddCallback(ModCallbacks.MC_PRE_NPC_UPDATE, function(_, npc)
    if active() and npc.Variant == ids.boss then
        return true
    end
end, EntityType.ENTITY_GAPER)
mod:AddCallback(ModCallbacks.MC_PRE_NPC_COLLISION, function(_, npc, other)
    if active() and npc.Variant == ids.boss and other:ToPlayer() then
        return true
    end
end, EntityType.ENTITY_GAPER)
mod:AddCallback(ModCallbacks.MC_POST_ENTITY_KILL, function(_, entity)
    if
        active()
        and entity.Variant == ids.boss
        and lan:IsAuthority()
        and boss
        and GetPtrHash(entity) == GetPtrHash(boss)
    then
        Encounter.observeBoss(state, 0)
    end
end, EntityType.ENTITY_GAPER)
local applyingDamageDown = false
mod:AddCallback(
    ModCallbacks.MC_ENTITY_TAKE_DMG,
    function(_, entity, amount, flags, source, countdown)
        if not active() then
            return
        end
        if entity.Type == ids.type and entity.Variant == ids.boss then
            if not lan:IsAuthority() or not Encounter.targetable(state) then
                return false
            end
            local actor = source.Entity
            if actor then
                local spawner = actor.SpawnerEntity
                local familiar = actor:ToFamiliar() or (spawner and spawner:ToFamiliar())
                local owner = actor:ToPlayer()
                    or (familiar and familiar.Player)
                    or (spawner and spawner:ToPlayer())
                local seat = owner and idOf(owner)
                if seat and state.party[seat].hp == 0 then
                    return false
                end
                -- Fired tears carry their multiplier from the firing frame. Bombs, lasers
                -- and contact damage have no tear callback and use the impact frame.
                if seat and actor.Type ~= EntityType.ENTITY_TEAR and not applyingDamageDown then
                    local factor = Skills.damageDown(state.party[seat], state.frame)
                    if factor ~= 1 then
                        applyingDamageDown = true
                        entity:TakeDamage(amount * factor, flags, source, countdown)
                        applyingDamageDown = false
                        return false
                    end
                end
            end
            -- The engine applies the original damage, tear flags, familiar effects and hit cooldown.
            return
        end
        local player = entity:ToPlayer()
        if not player then
            return
        end
        if
            lan:IsAuthority()
            and source.Type == EntityType.ENTITY_PROJECTILE
            and source.Entity
            and source.Entity:GetData().stormShot
        then
            local id = idOf(player)
            if
                id
                and state.mode == "fight"
                and not Encounter.cinematic(state.frame)
                and state.cast == 0
                and state.frame >= state.party[id].graceUntil
                and state.frame >= (invulnerable[id] or 0)
            then
                local bounds = Arena.bounds()
                if bounds then
                    local x, y = Arena.relative(bounds, player.Position)
                    Encounter.damage(state, id, 1, { x = x, y = y })
                    invulnerable[id] = state.frame + 30
                end
            end
        end
        return false
    end
)
mod:AddCallback(ModCallbacks.MC_POST_GAME_END, function()
    if active() then
        reset()
    end
end)
attach()
