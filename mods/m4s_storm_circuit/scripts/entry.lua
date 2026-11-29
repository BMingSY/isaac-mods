-- Only the host creates these objects. Their native entities are replicated by Isaac LAN.
local Entry = {}
local portal, trophy, awarded, cleaned
function Entry.reset()
    for _, entity in pairs({ gate = portal, prize = trophy }) do
        if entity and entity:Exists() then
            entity:Remove()
        end
    end
    portal, trophy, awarded, cleaned = nil, nil, false, false
end

function Entry.seal(room)
    for i = 0, DoorSlot.NUM_DOOR_SLOTS - 1 do
        if room:GetDoor(i) then
            room:RemoveDoor(i)
        end
    end
end

function Entry.prepare(game, players, variant)
    local room, level = game:GetRoom(), game:GetLevel()
    if level:GetCurrentRoomIndex() ~= level:GetStartingRoomIndex() then
        return false
    end
    Entry.seal(room)
    if not cleaned then
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            if
                e.Type == EntityType.ENTITY_PICKUP
                or e.Type == EntityType.ENTITY_SLOT
                or e.Type == EntityType.ENTITY_FIREPLACE
                or e:IsActiveEnemy(false)
            then
                e:Remove()
            end
        end
        cleaned = true
    end
    if not portal or not portal:Exists() then
        local pos = room:GetCenterPos() + Vector(0, -82)
        portal = Isaac.Spawn(EntityType.ENTITY_EFFECT, variant, 0, pos, Vector.Zero, nil):ToEffect()
        portal.Timeout, portal.DepthOffset = -1, -15
        portal:GetSprite():Play("Idle", true)
    end
    for _, body in pairs(players) do
        if not body:IsDead() and (body.Position - portal.Position):LengthSquared() <= 19 ^ 2 then
            return true
        end
    end
    return false
end

function Entry.prize(state, bounds, players, finish)
    if awarded then
        return
    end
    if not trophy or not trophy:Exists() then
        local side = ({ West = -1, East = 1, Split = -1 })[state.floor] or 0
        local pos = bounds.c + Vector(side * 0.74 * bounds.rx, 0)
        trophy = Isaac.Spawn(
            EntityType.ENTITY_PICKUP,
            PickupVariant.PICKUP_TROPHY,
            0,
            pos,
            Vector.Zero,
            nil
        )
            :ToPickup()
        trophy.Wait = 20
    end
    if trophy.Wait > 0 then
        return
    end
    for i, body in pairs(players) do
        if
            state.party[i].hp > 0
            and not body:IsDead()
            and (body.Position - trophy.Position):LengthSquared()
                <= (body.Size + trophy.Size) ^ 2
        then
            -- Finish may be rejected during a room transition. Retry on the next authoritative tick.
            awarded = finish() == true
            if awarded and trophy:Exists() then
                trophy:Remove()
            end
            return
        end
    end
end
return Entry
