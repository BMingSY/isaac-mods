local createIcons = include("scripts/lan_hud/icons")
local colors = {
    { 1, .59, .52 }, { .54, .85, 1 }, { 1, .85, .41 }, { .61, .93, .60 },
    { 1, .68, .46 }, { .85, .65, 1 }, { .47, .94, .88 }, { 1, .58, .77 },
}
local white, muted, warning = { 1, .95, .84 }, { .79, .68, .59 }, { 1, .38, .32 }
local gold, red, blue, black = { 1, .83, .29 }, { 1, .26, .30 }, { .50, .80, 1 }, { .50, .42, .66 }
local bg, empty, dark = { .08, .045, .06 }, { .30, .18, .20 }, { .04, .02, .03 }
local green, ready = { .32, .78, .36 }, { .55, 1, .24 }

local function round(x)
    return math.floor(x + .5)
end

local function font(file)
    local f = Font()
    f:Load(file)
    return f
end

return function()
    local icons = createIcons()
    local digits = font("font/pftempestasevencondensed.fnt")
    local title = font(REPENTANCE_PLUS and "font/TeamMeatEx/TeamMeatEx10.fnt"
        or "resources-dlc3.zh/font/TeamMeatFontExtended10.fnt")
    local dot = Sprite()
    dot:Load("gfx/lan_hud/pixel.anm2", true)
    dot:Play("Idle", true)

    local function rect(x, y, w, h, c, a)
        if w <= 0 or h <= 0 then return end
        dot.Color = Color(c[1], c[2], c[3], a or 1)
        dot.Scale = Vector(w, h)
        dot:Render(Vector(x, y))
    end

    local function text(s, x, y, color, size, limit, f)
        f = f or digits
        local width = math.max(1, f:GetStringWidthUTF8(s))
        if limit then size = math.min(size, limit / width) end
        f:DrawStringScaledUTF8(s, round(x - width * size / 2), round(y - (f == title and 8 or 7.2) * size),
            size, size, KColor(color[1], color[2], color[3], 1), 0, false)
    end

    local function backing(p, color, full)
        local x, y, w, h = p.x, p.y, p.w, p.h
        rect(x + 1, y + 1, w - 2, h - 2, bg, full and .84 or .73)
        rect(x, y + 2, 2, h - 4, color)
        rect(x + 2, y, w - 4, 1, full and color or bg, full and .53 or .6)
        rect(x + 2, y + h - 1, w - 4, 1, full and color or bg, full and .53 or .6)
        rect(x + w - 1, y + 2, 1, h - 4, full and color or bg, .65)
    end

    local function specials(hp, x, y, width)
        local step = math.min(14, width / #hp.badges)
        x = x - (step * (#hp.badges - 1)) / 2
        for _, b in ipairs(hp.badges) do
            icons.heart(b.icon, x - (b.count > 1 and 2 or 0), y, math.min(.78, step / 16))
            if b.count > 1 then text(tostring(b.count), x + 4, y, white, .65, 6) end
            x = x + step
        end
    end

    local function health(hp, x, y)
        if hp.status then
            if hp.status == "?" then icons.heart("CurseHeart", x, y, 1.15)
            elseif hp.mantle then icons.heart("HolyMantle", x, y, 1.1)
            else text(hp.status, x, y, white, 1) end
            return
        end
        local n, extra = #hp.souls, #hp.badges > 0
        local compact = n > 0 or extra
        if hp.current then
            local cy = compact and y - 5 or y
            local scale = compact and 1.07 or 1.34
            local cur, cap = digits:GetStringWidth(hp.current), digits:GetStringWidth(hp.maximum)
            scale = math.min(scale, 43 / (cur + cap))
            local left = x - (cur + cap) * scale / 2 + 7
            icons.heart(hp.coin and "CoinHeartFull" or "RedHeartFull", left - 8, cy,
                compact and .91 or 1.07)
            text(hp.current, left + cur * scale / 2, cy, hp.low and warning or white, scale)
            text(hp.maximum, left + (cur + cap / 2) * scale, cy, muted, scale)
        end
        local badgeWidth = extra and hp.current and n > 0
            and math.min(math.max(12, #hp.badges * 11), math.max(18, 54 - n * 3)) or 0
        if n > 0 then
            local two = not hp.current and not extra and n > 6
            local cols = two and (n + 1) // 2 or n
            local width = 60 - badgeWidth
            local step = math.min(11, width / cols)
            local cx = x - (60 - width) / 2
            for i, item in ipairs(hp.souls) do
                local row = (i - 1) // cols
                local count = math.min(cols, n - row * cols)
                local dx = ((i - 1) % cols - (count - 1) / 2) * step
                local dy = two and (row * 10 - 5) or (hp.current and 6 or (extra and -5 or 0))
                local icon = (item.black and "BlackHeart" or "BlueHeart") .. (item.half and "Half" or "Full")
                icons.heart(icon, cx + dx, y + dy, math.min(.94, step / 12))
            end
        end
        if extra then
            local width = badgeWidth > 0 and badgeWidth or 60
            specials(hp, x + (60 - width) / 2, y + ((n > 0 or hp.current) and 6 or 0), width)
        elseif not hp.current and n == 0 then text("0", x, y, warning, 1) end
    end

    local function bar(hp, x, y, w)
        local steps = hp.capacity + #hp.souls * 2
        if steps <= 0 then return end
        local unit = w / steps
        rect(x, y, w, 3, empty)
        rect(x, y, hp.red * unit, 3, hp.coin and gold or red)
        local at = x + hp.capacity * unit
        if hp.bone > 0 then
            local shells = hp.bone * 2 * unit
            rect(at - shells, y, shells, .65, white)
            rect(at - shells, y + 2.35, shells, .65, white)
        end
        for _, heart in ipairs(hp.souls) do
            rect(at, y, unit * (heart.half and 1 or 2), 3, heart.black and black or blue)
            at = at + unit * 2
        end
        if unit >= 2 then
            for i = 2, steps - 1, 2 do rect(x + unit * i - .4, y, .45, 3, dark, .7) end
        end
    end

    local function charge(item, x, y, h, w)
        local capacity = item and item.maxCharge or 0
        if capacity <= 0 then return end
        local n = math.min(capacity, math.max(0, item.charge))
        local bonus = math.min(capacity, item.batteryCharge or 0)
        rect(x - .5, y - .5, w + 1, h + 1, dark)
        rect(x, y, w, h, empty)
        rect(x, y + h * (1 - n / capacity), w, h * n / capacity, n == capacity and ready or green)
        rect(x, y + h * (1 - bonus / capacity), w, h * bonus / capacity, gold)
        if item.chargeType == ItemConfig.CHARGE_NORMAL and capacity <= h / 2 then
            for j = 1, capacity - 1 do rect(x, y + h * j / capacity - .25, w, .5, dark) end
        end
    end

    local function active(item, cx, cy, size)
        if not icons.item(item.id, false, cx, cy, size) then text("?", cx, cy, white, 1) end
        charge(item, cx + size * .43, cy - size * .4, size * .8, size >= 19 and 3 or 1.8)
    end

    local function pocket(item, cx, cy, size)
        if not icons.pocket(item, cx, cy, size) then text("#" .. item.id, cx, cy, white, .85, size) end
        if item.active then charge(item.active, cx + size * .43, cy - size * .4, size * .8, 2) end
    end

    local function equipment(p, x, cy)
        local right = p.x + p.w - 3
        for i, id in ipairs(p.trinkets) do
            local pair = #p.trinkets == 2
            local ty = pair and cy + (i == 1 and -5 or 5) or cy
            if icons.item(id, true, right - 7, ty, pair and 12 or 15)
                and id & TrinketType.TRINKET_GOLDEN_FLAG ~= 0 then
                rect(right - 12, ty + 5, 10, 1, gold)
            end
        end
        if #p.trinkets > 0 then right = right - 15 end
        for _, a in ipairs(p.actives) do
            if a.slot ~= p.nativeBag then
                local main = a.slot == 0
                active(a, x + (main and 10 or 7), cy + (main and 0 or 2), main and 22 or 15)
                if not main then text("II", x + 7, cy - 8, muted, .58) end
                x = x + (main and 24 or 17)
            end
        end
        if p.nativePocket or #p.pockets == 0 then return end
        local n = #p.pockets
        local grid = n > 2
        local step = math.min(21, (right - x) / (grid and 2 or n))
        local width = math.min(step - 1, grid and 10 or 18)
        for i, item in ipairs(p.pockets) do
            local cx = x + step * ((i - 1) % 2 + .5)
            local py = grid and cy + (i <= 2 and -5 or 5) or cy + 1
            pocket(item, cx, py, i == 1 and width or width * .85)
            if i == 1 then
                if grid then
                    rect(x + 1, cy - 10, 1, 9, gold)
                elseif n > 1 then
                    rect(x + 1, cy + 9, step - 2, 1, gold)
                    rect(x + 1, cy + 7, 1, 2, gold)
                    rect(x + step - 2, cy + 7, 1, 2, gold)
                elseif item.kind == "card" and title:IsLoaded() then
                    local name = icons.cardName(item.id)
                    local free = right - x - step
                    if name and free > 13 then text(name, x + step + free / 2, cy, white, .9, free, title) end
                end
            end
        end
    end

    local function ownerLabel(p)
        if p.kind == PlayerType.PLAYER_ESAU then return p.owner .. "E" end
        return p.owner .. (p.second and "B" or "P")
    end

    local function localPanel(p, color, ping)
        local x, cy = p.x, p.y + 13
        local face = icons.portrait(p.kind, x + 14, cy, 22)
        local cx = x + (face and 32 or 22)
        text(ownerLabel(p), cx, cy - (ping and 4 or 0), color, 1.15, 17)
        if ping then text(ping, cx, cy + 5, muted, .66, 21) end
        health(p.hp, x + 73, cy)
        if p.w > 106 then
            rect(x + 104, cy - 8, .6, 16, muted, .46)
            equipment(p, x + 106, cy)
        end
    end

    local function compactPanel(p, color, ping, details)
        local x, y, w, hp = p.x, p.y, p.w, p.hp
        local slots = math.min(28, w * .47)
        local left = w - slots
        text(ownerLabel(p), x + 9, y + 6, color, .82, 11)
        local center = x + (15 + left) / 2
        if hp.onlyShells then
            -- An empty bone shell can still absorb a hit. Zero would read like a death.
            icons.heart("BoneHeartEmpty", center - 3, y + 5, .62)
            text(tostring(hp.bone), center + 4, y + 6, white, .74, 7)
        else
            text(hp.status or hp.total, center, y + 6, hp.low and warning or white, .84, left - 16)
        end
        if details and ping then
            text(ping, x + left / 2 + 1, y + 12, muted, .62, left - 3)
        elseif not hp.status then
            bar(hp, x + 4, y + 11, left - 5)
        end
        local size = math.min(13, slots / 2 - 1)
        if p.actives[1] then active(p.actives[1], x + left + slots * .22, y + 8, size) end
        if p.pockets[1] then pocket(p.pockets[1], x + left + slots * .71, y + 9, size * .93) end
        if #p.actives > 1 then rect(x + left + 2, y + 14, 5, 1, muted) end
        if #p.pockets > 1 then rect(x + w - 10, y + 14, 5, 1, gold) end
    end

    return function(team, latency)
        local details = Input.IsActionPressed(ButtonAction.ACTION_MAP, 0)
        for _, p in ipairs(team.players) do
            local color = colors[p.owner] or white
            local ping = not p.second and latency[p.owner]
            local label = ping and (details and ping.detail or ping.short)
            backing(p, color, p.mine)
            if p.mine then localPanel(p, color, label)
            else compactPanel(p, color, label, details) end
        end
    end
end
