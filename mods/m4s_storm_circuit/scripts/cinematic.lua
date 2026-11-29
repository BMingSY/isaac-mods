-- Follow the party between the two decks, then hand the shot back to each native camera.
return function(sprite, rect, encounter, arena, lan, timeline, mechanics)
    local deck, corpse, boss = sprite("dais"), sprite("signals"), sprite("conductor")
    local halfWidth, halfHeight = 208, 156 -- pixel extents of the dais sprite
    local function lerp(a, b, t)
        return a + (b - a) * t
    end
    local launch, land = timeline.shift * timeline.hz, timeline.landing * timeline.hz
    local arrival, engage = timeline.arrival * timeline.hz, timeline.secondForm * timeline.hz
    local handoffFrames = 20
    return function(state, bounds)
        local flight = math.min(1, (state.frame - launch) / (land - launch))
        local handoff = math.max(0, 1 - (engage - state.frame) / handoffFrames)
        local w, h = Isaac.GetScreenWidth(), Isaac.GetScreenHeight()
        local arc = math.sin(math.pi * flight)
        local travel = flight * flight * (3 - 2 * flight)
        local opacity = 1 - handoff
        local center = Isaac.WorldToScreen(arena.point(bounds, 0, 0))
        local edge = Isaac.WorldToScreen(arena.point(bounds, 1, 0))
        local scale = lerp(
            math.min(w / 466, h / 355) * (1 - 0.42 * arc),
            (edge.X - center.X) / halfWidth,
            handoff
        )
        local cx = lerp(w / 2, center.X, handoff)
        local gap = (2 * halfHeight + 90) * scale
        local top = lerp(h * (0.49 + 0.06 * travel), center.Y, handoff) - travel * gap
        local south = top + gap

        rect(0, 0, w, h, Color(0.045, 0.037, 0.09, opacity))
        for i = 1, 22 do
            local y = (i * 37 - travel * (38 + i * 5)) % h
            rect((i * 197) % w, y, 2, 2 + i % 4, Color(0.23, 0.23, 0.33, opacity))
        end
        deck:SetFrame("Idle", 0)
        deck.Scale = Vector(scale, scale)
        deck.Color = Color(0.76, 0.65, 0.83, opacity)
        deck:Render(Vector(cx, top))
        deck:SetFrame("Fractured", 0)
        deck.Color = Color(1, 1, 1, opacity)
        deck:Render(Vector(cx, south))

        if state.frame >= arrival then
            local x, y = mechanics.anchor(state, timeline.events[state.index])
            boss:SetFrame("EmergeII", state.frame - arrival)
            boss.Scale = Vector(0.56 * scale, 0.56 * scale)
            boss.Color = Color(1, 1, 1, opacity)
            boss:Render(Vector(cx + x * halfWidth * scale, south + y * halfHeight * scale))
        end
        if flight < 0.58 then
            local pulse = math.min(1, flight / 0.58)
            for j = 0, 31 do
                local a = j * math.pi / 16
                local radius = (12 + 220 * pulse) * scale
                local px, py = cx + math.cos(a) * radius, top + math.sin(a) * radius * 0.72
                rect(
                    px - 1.5 * scale,
                    py - 1.5 * scale,
                    3 * scale,
                    3 * scale,
                    Color(0.77, 0.90, 1, 1 - pulse)
                )
            end
        end
        local actors = {}
        for index = 0, Game():GetNumPlayers() - 1 do
            local actor = Isaac.GetPlayer(index)
            local seat = lan:GetOwnerId(actor)
            if seat then
                actors[seat] = actor
            end
        end
        -- Some local views expose only their own body. Every seat in this challenge is Isaac.
        local isaac = Isaac.GetPlayer(0)
        for seat, member in ipairs(state.party) do
            local origin = state.locked and state.locked[seat] or {}
            local x, y = origin[1] or member.x, origin[2] or member.y
            local tx, ty = encounter.landingPoint(x, y, seat)
            if flight == 1 then
                tx, ty = member.x, member.y
            end
            local px = cx + lerp(x, tx, travel) * halfWidth * scale
            local floorY =
                lerp(top + y * halfHeight * scale, south + ty * halfHeight * scale, travel)
            local py = floorY - arc * h * 0.21
            rect(px - 4 * scale, floorY + 2, 8 * scale, 2, Color(0.08, 0.06, 0.12, opacity * 0.75))
            if member.hp > 0 then
                local body = (actors[seat] or isaac):GetSprite()
                local previousScale = Vector(body.Scale.X, body.Scale.Y)
                body.Scale = Vector(scale, scale)
                body:Render(Vector(px, py))
                body.Scale = previousScale
            else
                corpse:SetFrame("Corpse", 0)
                corpse.Scale = Vector(scale, scale)
                corpse.Color = Color(1, 1, 1, opacity)
                corpse:Render(Vector(px, py))
            end
        end
    end
end
