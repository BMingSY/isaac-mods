-- Only the central metal deck belongs to the encounter. Keep its decorative
-- grid entries so the native floor can be restored after each collapse.
local Deck = include("scripts/deck")
local T = {}
local applied, pending, decorations
function T.reset()
    applied, pending, decorations = nil, {}, {}
end
T.reset()

function T.apply(bounds, shape)
    if not applied and shape == "Full" then
        applied = shape
        return
    end
    if applied == shape and not next(pending) then
        return
    end
    local room = Game():GetRoom()
    if applied ~= shape then
        for row = 0, bounds.rows - 1 do
            for col = 0, bounds.columns - 1 do
                local x = (col + 0.5) * 2 / bounds.columns - 1
                local y = (row + 0.5) * 2 / bounds.rows - 1
                local index = room:GetGridIndex(bounds.c + Vector(x * bounds.rx, y * bounds.ry))
                pending[index] = not Deck.intact(shape, col, row)
            end
        end
        applied = shape
    end
    -- RemoveGridEntity may finish on the next game tick.
    for index, hole in pairs(pending) do
        local grid = room:GetGridEntity(index)
        local kind = grid and grid:GetType()
        if hole and kind == GridEntityType.GRID_DECORATION then
            local desc = grid.Desc
            decorations[index] =
                { variant = desc.Variant, seed = desc.SpawnSeed, data = desc.VarData }
            room:RemoveGridEntity(index, 0, false)
        elseif hole and not grid then
            room:SpawnGridEntity(index, GridEntityType.GRID_PIT, 0, 41190 + index, 0)
            grid = room:GetGridEntity(index)
            if grid and grid:GetType() == GridEntityType.GRID_PIT then
                grid.CollisionClass = GridCollisionClass.COLLISION_NONE
            end
        elseif hole and kind == GridEntityType.GRID_PIT then
            -- Keep the native pit sprite. The encounter owns contact and falling on these tiles.
            grid.CollisionClass = GridCollisionClass.COLLISION_NONE
            pending[index] = nil
        elseif not hole and kind == GridEntityType.GRID_PIT then
            room:RemoveGridEntity(index, 0, false)
        elseif not hole and not grid and decorations[index] then
            local old = decorations[index]
            room:SpawnGridEntity(
                index,
                GridEntityType.GRID_DECORATION,
                old.variant,
                old.seed,
                old.data
            )
        else
            if not hole then
                decorations[index] = nil
            end
            pending[index] = nil
        end
    end
end
return T
