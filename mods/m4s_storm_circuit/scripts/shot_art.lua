-- Carry the accent on the original tear/projectile. The LAN entity snapshot already
-- replicates its color; the decorative sprites belong to each local renderer.
local art = {}
local accents = {
    crystal = { 0.30, 0.76, 1, 0.65, 0.10, 0.15, 0.20 },
    ring = { 1, 0.58, 0.28, 1, 0.22, 0.05, 0 },
}
local sheets = { crystal = { "fulminant", "Bolt" }, ring = { "ordnance", "Ring" } }
local sprites = {}

function art.mark(entity, key)
    entity.Color = Color(table.unpack(accents[key]))
end

function art.matches(entity, key)
    local c, match = entity.Color, accents[key]
    -- Some game builds quantize color components to bytes.
    return math.abs(c.R - match[1]) < 0.01
        and math.abs(c.G - match[2]) < 0.01
        and math.abs(c.B - match[3]) < 0.01
        and math.abs(c.A - match[4]) < 0.01
end

function art.draw(game, entity, offset, key)
    if not art.matches(entity, key) then
        return
    end
    local sprite = sprites[key]
    if not sprite then
        local source = sheets[key]
        sprite = Sprite()
        sprite:Load("gfx/m4s/" .. source[1] .. ".anm2", true)
        sprite:Play(source[2], true)
        sprites[key] = sprite
    end
    if key == "crystal" then
        sprite.Rotation = entity.Velocity:GetAngleDegrees()
    end
    local ground = Isaac.WorldToScreen(entity.Position)
        + offset
        - game:GetRoom():GetRenderScrollOffset()
        - game.ScreenShakeOffset
    sprite:Render(ground + Vector(0, entity.Height * 0.65))
end
return art
