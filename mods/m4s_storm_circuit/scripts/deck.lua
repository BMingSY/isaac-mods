local platform = include("scripts/platform")
local pattern = include("scripts/patterns")
local cols, rows = platform.columns, platform.rows
local abs, max, min = math.abs, math.max, math.min
local Deck = { isaacFootRadius = 10 / 40 }

local function center(col, row)
    return (col + 0.5) * 2 / cols - 1, (row + 0.5) * 2 / rows - 1
end

function Deck.intact(shape, col, row)
    local x, y = center(col, row)
    return pattern.walkable(shape, x, y)
end

-- Distance from the player's swept footprint to a missing unit tile, in native tile widths.
local function reachesTile(ax, ay, bx, by, col, row, radius)
    local x, y = col + 0.5, row + 0.5
    local function withinFoot(px, py)
        local dx, dy = max(abs(px - x) - 0.5, 0), max(abs(py - y) - 0.5, 0)
        return dx * dx + dy * dy <= radius * radius
    end
    if withinFoot(bx, by) then
        return true
    end
    local dx, dy = bx - ax, by - ay
    if dx == 0 and dy == 0 then
        return false
    end
    if withinFoot(ax, ay) then
        return true
    end
    -- Separating axes for the segment and the unexpanded tile.
    local mx, my = (ax + bx) / 2 - x, (ay + by) / 2 - y
    if
        abs(mx) <= (1 + abs(dx)) / 2
        and abs(my) <= (1 + abs(dy)) / 2
        and abs(mx * dy - my * dx) <= (abs(dx) + abs(dy)) / 2
    then
        return true
    end
    -- A corner can also touch the side of the moving disc between two simulation ticks.
    local lengthSq = dx * dx + dy * dy
    for u = col, col + 1 do
        for v = row, row + 1 do
            local t = min(1, max(0, ((u - ax) * dx + (v - ay) * dy) / lengthSq))
            local ex, ey = ax + dx * t - u, ay + dy * t - v
            if ex * ex + ey * ey <= radius * radius then
                return true
            end
        end
    end
    return false
end

function Deck.touchesGap(shape, x, y, radius, fromX, fromY)
    if not shape or shape == "Full" then
        return false
    end
    local bx, by = (x + 1) * cols / 2, (y + 1) * rows / 2
    local ax = fromX and (fromX + 1) * cols / 2 or bx
    local ay = fromY and (fromY + 1) * rows / 2 or by
    radius = radius or 0
    for row = max(0, math.ceil(min(ay, by) - radius) - 1), min(rows - 1, math.floor(max(ay, by) + radius)) do
        for col = max(0, math.ceil(min(ax, bx) - radius) - 1), min(cols - 1, math.floor(max(ax, bx) + radius)) do
            if
                not Deck.intact(shape, col, row) and reachesTile(ax, ay, bx, by, col, row, radius)
            then
                return true
            end
        end
    end
    return false
end

function Deck.recovery(shape, x, y, radius, fromX)
    local bank = shape == "Split" and fromX and abs(fromX) >= pattern.splitInnerEdge and fromX
    local best, sx, sy = math.huge
    for row = 0, rows - 1 do
        for col = 0, cols - 1 do
            local u, v = center(col, row)
            local distance = ((u - x) * cols) ^ 2 + ((v - y) * rows) ^ 2
            if
                distance < best
                and (not bank or u * bank > 0)
                and Deck.intact(shape, col, row)
                and not Deck.touchesGap(shape, u, v, radius)
            then
                best, sx, sy = distance, u, v
            end
        end
    end
    if not sx and radius and radius > 0 then
        return Deck.recovery(shape, x, y, 0, fromX)
    end
    return sx, sy
end

return Deck
