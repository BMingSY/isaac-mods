-- Used by the four virtual gamepads in the recording fixture. Units are native world pixels.
local aim = {}

function aim.lane(bounds, arena, patterns, state, boss, axisX, axisY)
    local reach = 82
    local offset = Vector(axisX * reach, axisY * reach)
    local goal = boss + offset
    local x, y = arena.relative(bounds, goal)
    if not patterns.walkable(state.floor, x, y, 0.06) then goal = boss - offset end
    return goal
end

function aim.fire(boss, player)
    if not boss or not boss.Visible then return 0 end
    local d = boss.Position - player.Position
    local speed = 10 * (player.ShotSpeed or 1)
    local ticks = math.min(20, math.max(math.abs(d.X), math.abs(d.Y)) / speed)
    local target = d
    if player.Velocity and boss.Velocity then
        target = d + (boss.Velocity - player.Velocity * 0.55) * ticks
    end
    -- Either the near or the far edge of the tear can make contact.
    local radius = boss.Size + 5
    local function canCross(now, projected)
        return math.abs(projected) <= radius or math.abs(now) <= radius
            or (now < 0) ~= (projected < 0)
    end
    if math.abs(target.X) > math.abs(target.Y) then
        if canCross(d.Y, target.Y) then return target.X > 0 and 8192 or 16384 end
    elseif canCross(d.X, target.X) then
        return target.Y > 0 and 4096 or 32768
    end
    return 0
end

return aim
