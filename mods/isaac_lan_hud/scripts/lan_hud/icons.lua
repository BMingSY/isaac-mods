-- Only the pixel and the 32x32 sprite definition belong to this mod.
-- Everything else comes from the active game's resources and item configuration.
local pillColors = {
    "Blue-Blue", "White-Blue", "Orange-Orange", "White-White", "Dots-Red",
    "Pink-Red", "Blue-Cadetblue", "Yellow-Orange", "Dots-White", "White-Azure",
    "Black-Yellow", "White-Black", "White-Yellow", "Gold-Gold",
}
local souls = {
    "isaac", "magdalene", "cain", "judas", "blue baby", "eve", "samson", "azazel",
    "lazarus", "eden", "the lost", "lilith", "the keeper", "apollyon", "the forgotten",
    "bethany", "jacob",
}
local cardNames = {
    "愚者", "魔术师", "女祭司", "皇后", "皇帝", "教皇", "恋人", "战车", "正义", "隐者",
    "命运轮", "力量", "倒吊人", "死神", "节制", "恶魔", "高塔", "星星", "月亮", "太阳",
    "审判", "世界", "梅花2", "方片2", "黑桃2", "红桃2", "梅花A", "方片A", "黑桃A", "红桃A",
    "小丑", "冰雹", "收获", "马", "黎明", "诸神", "骰子", "桦木", "保护", "空白", "黑符文",
    "混沌", "信用卡", "规则", "反人类", "自杀王", "越狱", "问号", "骰子片", "紧急", "神圣",
    "巨大化", "先祖", "时空", "符文片",
    [Card.CARD_CRACKED_KEY] = "红钥匙",
    [Card.CARD_QUEEN_OF_HEARTS] = "红桃Q",
    [Card.CARD_WILD] = "万用牌",
}
local soulNames = {
    "以撒", "小美", "该隐", "犹大", "蓝宝", "夏娃", "参孙", "阿撒", "拉撒路",
    "伊甸", "游魂", "莉莉丝", "店主", "亚玻伦", "骨哥", "伯大尼", "双子",
}

local function pickupPath(item)
    local id = item.id
    if item.kind == "pill" then
        local i = id & PillColor.PILL_COLOR_MASK
        if not pillColors[i] then return end
        local size = id & PillColor.PILL_GIANT_FLAG ~= 0 and "Horse " or ""
        return string.format("005.%03d_%sPill %s", 70 + i, size, pillColors[i])
    end
    if id >= Card.CARD_SOUL_ISAAC and id <= Card.CARD_SOUL_JACOB then
        local i = id - Card.CARD_SOUL_ISAAC + 1
        return "005.300." .. (17 + i) .. "_soul of " .. souls[i]
    elseif id == Card.RUNE_BLACK then return "005.307_BlackRune"
    elseif id == Card.RUNE_SHARD then return "005.313_Rune Shard"
    elseif id == Card.CARD_CRACKED_KEY then return "005.300.15_Cracked Key"
    elseif id == Card.CARD_QUEEN_OF_HEARTS then return "005.300.16_Treasure Card"
    elseif id == Card.CARD_WILD then return "005.300.17_Unus Card"
    elseif id >= Card.RUNE_HAGALAZ and id <= Card.RUNE_BLANK then
        return id % 2 == 0 and "005.303_Rune1" or "005.304_Rune2"
    end
end

local function sprite(file, sheet)
    local s = Sprite()
    s:Load(file, not sheet)
    if sheet then
        s:ReplaceSpritesheet(0, sheet)
        s:LoadGraphics()
    end
    return s
end

local function draw(s, name, frame, x, y, scale)
    s:SetFrame(name, frame)
    s.Scale = Vector(scale, scale)
    s:Render(Vector(x, y))
end

return function()
    local config, cache = Isaac.GetItemConfig(), {}
    local hearts = sprite("gfx/ui/ui_hearts.anm2")
    local cards = sprite("gfx/ui/ui_cardspills.anm2")
    local faces = sprite("gfx/ui/coop menu.anm2")
    local normal, blue, black = Color(1, 1, 1, 1), Color(1.18, 1.24, 1.28, 1, .03, .08, .1),
        Color(1.08, 1.1, 1.16, 1, .12, .10, .18)
    local icons = {}

    function icons.heart(name, x, y, scale)
        hearts.Color = name:sub(1, 5) == "Black" and black or name:sub(1, 4) == "Blue" and blue or normal
        draw(hearts, name, 0, x, y + scale, scale)
    end

    function icons.portrait(kind, x, y, size)
        if kind < 0 or kind > PlayerType.PLAYER_THESOUL_B then return false end
        if kind == PlayerType.PLAYER_LAZARUS2_B then kind = PlayerType.PLAYER_LAZARUS_B end
        if kind == PlayerType.PLAYER_JACOB2_B then kind = PlayerType.PLAYER_JACOB_B end
        if kind == PlayerType.PLAYER_THESOUL_B then kind = PlayerType.PLAYER_THEFORGOTTEN_B end
        faces:SetFrame("Main", kind + 1)
        faces.Scale = Vector(size / 32, size / 32)
        faces:RenderLayer(0, Vector(x, y))
        return true
    end

    function icons.item(id, trinket, x, y, size)
        local key = trinket and -id or id
        local icon = cache[key]
        if not icon then
            local data
            if trinket then data = config:GetTrinket(id & TrinketType.TRINKET_ID_MASK)
            else data = config:GetCollectible(id) end
            if not data or not data.GfxFileName or data.GfxFileName == "" then return false end
            icon = sprite("gfx/lan_hud/icon.anm2", data.GfxFileName)
            cache[key] = icon
        end
        draw(icon, "Idle", 0, x, y, size / 32)
        return true
    end

    function icons.pocket(item, x, y, size)
        if item.kind == "activeItem" then return icons.item(item.id, false, x, y, size) end
        local path = pickupPath(item)
        if path then
            if not cache[path] then cache[path] = sprite("gfx/" .. path .. ".anm2") end
            draw(cache[path], "HUD", 0, x, y, size / 32)
        elseif item.kind == "card" and item.id <= Card.CARD_REVERSE_WORLD then
            draw(cards, "CardFronts", item.id, x, y, size / 24)
        else
            return false
        end
        return true
    end

    function icons.cardName(id)
        if id >= Card.CARD_REVERSE_FOOL and id <= Card.CARD_REVERSE_WORLD then
            return "逆" .. cardNames[id - Card.CARD_REVERSE_FOOL + 1]
        end
        return cardNames[id] or soulNames[id - Card.CARD_SOUL_ISAAC + 1]
    end
    return icons
end
