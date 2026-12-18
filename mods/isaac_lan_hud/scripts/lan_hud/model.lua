-- GetHUDPlayers gives half hearts, except for the independent special-heart counts.
local M = {}

local function amount(halves)
    return tostring(halves // 2) .. (halves % 2 == 1 and ".5" or "")
end

local function badge(badges, icon, count)
    if count and count > 0 then
        badges[#badges + 1] = { icon = icon, count = count }
    end
end

function M.health(body)
    if body.isGhost then return { status = "GHOST" } end
    local h, kind = body.health, body.playerType
    if body.unknown or not h then return { status = "?" } end
    if kind == PlayerType.PLAYER_THELOST or kind == PlayerType.PLAYER_THELOST_B then
        return { status = "LOST" }
    end

    local coin = kind == PlayerType.PLAYER_KEEPER or kind == PlayerType.PLAYER_KEEPER_B
    -- GetHearts already includes red health inside bone shells and rotten hearts.
    local red, capacity = h.red, h.maxRed + 2 * h.bone
    local hp = {
        red = red, capacity = capacity, coin = coin, bone = h.bone,
        onlyShells = h.bone > 0 and red + h.soul == 0,
        total = amount(red + h.soul), souls = {}, badges = {},
        low = red + h.soul <= 2 and h.bone == 0,
    }
    if capacity > 0 or red > 0 then
        hp.current, hp.maximum = amount(red), "/" .. amount(capacity)
    end
    -- One mask bit per soul heart, least significant first. Only the final icon can be half.
    for i = 0, (h.soul + 1) // 2 - 1 do
        hp.souls[i + 1] = {
            black = h.blackMask & (1 << i) ~= 0,
            half = 2 * i + 1 == h.soul,
        }
    end
    badge(hp.badges, "BoneHeartEmpty", h.bone)
    badge(hp.badges, "RottenHeartFull", h.rotten)
    badge(hp.badges, "WhiteHeartHalf", h.eternal)
    badge(hp.badges, "GoldHeartOverlay", h.golden)
    badge(hp.badges, coin and "BrokenCoinHeart" or "BrokenHeart", h.broken)
    return hp
end

local function filled(item)
    return item and item.id > 0 and item.kind ~= "empty"
end

local function panel(body)
    local p = {
        owner = body.ownerId, id = body.playerId, kind = body.playerType,
        mine = body.isLocal, hp = M.health(body), actives = {}, pockets = {}, trinkets = {},
        inventory = body.playerType == PlayerType.PLAYER_ISAAC_B,
        nativePocket = body.playerType == PlayerType.PLAYER_CAIN_B
            or body.playerType == PlayerType.PLAYER_BLUEBABY_B,
    }
    for _, item in ipairs(body.activeItems) do
        if filled(item) then
            if item.slot <= 1 then p.actives[#p.actives + 1] = item end
            if item.id == CollectibleType.COLLECTIBLE_BAG_OF_CRAFTING then
                if item.slot > 1 then p.nativePocket = true else p.nativeBag = item.slot end
            end
        end
    end
    -- The first occupied pocket is the current Q action. Slot 2/3 by itself
    -- says nothing about selection after the player cycles their pockets.
    for _, item in ipairs(body.pocketItems) do
        if filled(item) then
            local active = item.activeSlot and body.activeItems[item.activeSlot + 1]
            p.pockets[#p.pockets + 1] = { kind = item.kind, id = item.id, active = active }
            -- The stock CardFronts animation has no frame for a custom card.
            if item.kind == "card" and item.id >= Card.NUM_CARDS then p.nativePocket = true end
        end
    end
    for _, item in ipairs(body.trinkets) do
        if filled(item) then p.trinkets[#p.trinkets + 1] = item.id end
    end
    return p
end

-- The health field never moves. Collapse only the unused right end of the
-- local panel. Two trinkets share a column, leaving the Q slot room to grow.
local function equipmentWidth(p)
    if p.alternate then return 0 end
    local w = #p.trinkets > 0 and 15 or 0
    for _, a in ipairs(p.actives) do
        if a.slot ~= p.nativeBag then w = w + (a.slot == 0 and 24 or 17) end
    end
    if not p.nativePocket and #p.pockets > 0 then
        if #p.pockets == 1 then w = w + (p.pockets[1].kind == "card" and 48 or 22)
        else w = w + 42 end
    end
    return w
end

function M.roster(bodies)
    local team = { players = {}, byId = {}, byOwner = {} }
    for _, body in ipairs(bodies) do
        local p = panel(body)
        team.players[#team.players + 1] = p
        team.byId[p.id] = p
    end
    table.sort(team.players, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        if a.owner ~= b.owner then return a.owner < b.owner end
        return a.id < b.id
    end)
    if not team.players[1] or not team.players[1].mine then return nil end
    for _, p in ipairs(team.players) do
        if team.byOwner[p.owner] then p.second = true else team.byOwner[p.owner] = p end
    end
    return team
end

-- Mantle state and the inactive form of The Forgotten are local-only. Neither
-- the entity nor its effects object can be retained across network commits.
function M.localDetails(team, players, lan)
    for _, player in ipairs(players) do
        local p = team.byId[lan:GetPlayerId(player)]
        if p and p.hp.status == "LOST" then
            p.hp.mantle = player:GetEffects():HasCollectibleEffect(CollectibleType.COLLECTIBLE_HOLY_MANTLE)
        elseif p and not p.hp.status and
            (p.kind == PlayerType.PLAYER_THEFORGOTTEN or p.kind == PlayerType.PLAYER_THESOUL) then
            local sub = player:GetSubPlayer()
            if sub and not (team.players[2] and team.players[2].mine) then
                local hp = M.health({
                    playerType = sub:GetPlayerType(),
                    health = {
                        red = sub:GetHearts(), maxRed = sub:GetMaxHearts(), bone = sub:GetBoneHearts(),
                        soul = sub:GetSoulHearts(), blackMask = sub:GetBlackHearts(),
                        golden = sub:GetGoldenHearts(), eternal = sub:GetEternalHearts(),
                        rotten = sub:GetRottenHearts(), broken = sub:GetBrokenHearts(),
                    },
                })
                table.insert(team.players, 2, {
                    mine = true, second = true, alternate = true, owner = p.owner,
                    hp = hp, kind = sub:GetPlayerType(),
                })
            end
        end
    end
end

-- Match by body, including both twins. Never suppress a panel for a player
-- that did not make it into a successfully rendered roster.
function M.replaces(team, native)
    local p = team and team.byId[native.playerId]
    if not p or p.kind ~= native.playerType or p.owner ~= native.ownerId then return false end
    if native.component == "pocketItems" then return not (p.mine and p.nativePocket) end
    if native.component == "activeItem" then
        return not (p.mine and native.activeItem.id == CollectibleType.COLLECTIBLE_BAG_OF_CRAFTING)
    end
    return true
end

-- Keep the top right, resource counters and both lower corners free.
function M.layout(team, width, offset)
    local x, y = 5 + math.floor(offset * 6), 3 + math.floor(offset * 5)
    local first = team.players[1]
    local start = 41 + math.floor(offset * 20)
    local mainWidth = math.max(181, math.min(202, width // 2 - x - 17))
    local nextPlayer, top = 1, y
    for i, p in ipairs(team.players) do
        if not p.mine then break end
        p.x = (i > 1 or p.nativeBag) and start or x
        local gear = equipmentWidth(p)
        p.w = gear == 0 and 106 or math.min(109 + gear, mainWidth, width - 76 - p.x)
        p.y, p.h = top, 26
        top, nextPlayer = top + p.h + 2, i + 1
    end
    -- These extra rows have no public selected-item / recipe data. Leave room
    -- for the game's own inventory, crafting and poop queues, including Birthright.
    if first.inventory then start = start + 87
    elseif first.nativePocket or first.nativeBag then start = start + 56
    elseif first.kind == PlayerType.PLAYER_BETHANY or first.kind == PlayerType.PLAYER_BETHANY_B then
        start = start + 20
    end
    local n = #team.players - nextPlayer + 1
    local maxRight = math.min(width - 82, math.max(238, start + 112))
    local cols = math.min(n > 9 and 4 or 3, math.max(1, (maxRight - start) // 45))
    local w = math.min(62, (maxRight - start) // cols - 2)
    for i = nextPlayer, #team.players do
        local p, j = team.players[i], i - nextPlayer
        p.x, p.y = start + (j % cols) * (w + 2), top + (j // cols) * 19
        p.w, p.h = w, 17
    end
end
return M
