local platform = include("scripts/platform")
local Arena = {}
local entryRetryTicks = 30
local nextEntryTick, layoutFailed = 0, false

local function isLayout(descriptor)
    local data = descriptor and descriptor.Data
    return data ~= nil
        and data.Type == RoomType.ROOM_SUPERSECRET
        and data.Variant == platform.variant
        and data.Shape == RoomShape.ROOMSHAPE_2x2
        and data.Name == platform.name
end

function Arena.reset()
    nextEntryTick, layoutFailed = 0, false
end

function Arena.canEnter(request)
    local level = Game():GetLevel()
    return request.fromDimension == 0
        and request.dimension == 0
        and request.fromRoom == level:GetStartingRoomIndex()
        and request.room == GridRooms.ROOM_DEBUG_IDX
        and isLayout(level:GetRoomByIdx(request.room, 0))
end

-- Executed by the host only. LAN replicates its native room descriptor and grid to each seat.
function Arena.assemble(game, players, tick)
    local level, destination = game:GetLevel(), GridRooms.ROOM_DEBUG_IDX
    local here = {}
    if level:GetCurrentRoomIndex() == destination and isLayout(level:GetCurrentRoomDesc()) then
        for _, entity in ipairs(Isaac.GetRoomEntities()) do
            if entity.Type == EntityType.ENTITY_PLAYER then
                here[GetPtrHash(entity)] = true
            end
        end
        local together = true
        for _, player in ipairs(players) do
            together = together and here[GetPtrHash(player)]
        end
        if together then
            return true
        end
    end
    if tick < nextEntryTick then
        return false
    end
    nextEntryTick = tick + entryRetryTicks
    if not isLayout(level:GetRoomByIdx(destination, 0)) then
        Isaac.ExecuteCommand("goto s.supersecret." .. platform.variant)
        if not isLayout(level:GetRoomByIdx(destination, 0)) then
            if not layoutFailed then
                Isaac.DebugString(
                    "M4S: could not load " .. platform.name .. " from 00.special rooms.stb"
                )
            end
            layoutFailed = true
            return false
        end
    end
    layoutFailed = false
    for _, player in ipairs(players) do
        if not here[GetPtrHash(player)] then
            game:StartRoomTransition(
                destination,
                Direction.NO_DIRECTION,
                RoomTransitionAnim.FADE,
                player,
                0
            )
        end
    end
    return false
end

function Arena.bounds()
    local game = Game()
    local room = game:GetRoom()
    if
        game:GetLevel():GetCurrentRoomIndex() ~= GridRooms.ROOM_DEBUG_IDX
        or room:GetRoomShape() ~= RoomShape.ROOMSHAPE_2x2
    then
        return
    end
    -- Grid positions are tile centers. Use tile edges in world space, independent of the camera.
    local width, height = room:GetGridWidth(), room:GetGridHeight()
    local col, row = (width - platform.columns) // 2, (height - platform.rows) // 2
    local first = row * width + col
    local lo = room:GetGridPosition(first)
    local hi = room:GetGridPosition(first + (platform.rows - 1) * width + platform.columns - 1)
    local tile = room:GetGridPosition(first + width + 1) - lo
    return {
        c = (lo + hi) * 0.5,
        rx = (hi.X - lo.X + tile.X) * 0.5,
        ry = (hi.Y - lo.Y + tile.Y) * 0.5,
        columns = platform.columns,
        rows = platform.rows,
    }
end

function Arena.point(bounds, x, y)
    return bounds.c + Vector(x * bounds.rx, y * bounds.ry)
end

function Arena.relative(bounds, position)
    return (position.X - bounds.c.X) / bounds.rx, (position.Y - bounds.c.Y) / bounds.ry
end

function Arena.clamp(bounds, position, inset)
    local dx, dy = bounds.rx - inset, bounds.ry - inset
    return Vector(
        math.max(bounds.c.X - dx, math.min(bounds.c.X + dx, position.X)),
        math.max(bounds.c.Y - dy, math.min(bounds.c.Y + dy, position.Y))
    )
end

function Arena.confine(bounds, player)
    local p, radius = player.Position, player.Size
    if
        math.abs(p.X - bounds.c.X) <= bounds.rx - radius
        and math.abs(p.Y - bounds.c.Y) <= bounds.ry - radius
    then
        return
    end
    local edge, velocity = Arena.clamp(bounds, p, radius), player.Velocity
    player.Position = edge
    player.Velocity = Vector(edge.X == p.X and velocity.X or 0, edge.Y == p.Y and velocity.Y or 0)
end

return Arena
