-- Temporary CuerLib records may include live entities, vectors and sprites.
-- The original HUDs only need the following fields and three animation frames.
local components = {
    BRUTAL_HORSESHOE = { "ChargeUp", "IsCharging", "DashCountdown", "DashTimeout" },
    Eika = { "AnimName", "AnimFrame" },
    FORTUNATE_COIN = { "FlippingCoinState", "FlippingCoinFrame" },
    GAMBLING_D6 = { "Choice" },
    RUBBLEMAKER = { "LastDirection" },
    SWORD_OF_HISOU = { "TryHardTimeout" },
    _OPTION_ACTIVE = { "ChooseVariant", "RemainChooseCount", "DischargeTimes" },
}
local sprites = {
    BRUTAL_HORSESHOE = { key = "ChargeBarSprite", path = "gfx/reverie/horseshoe_chargebar.anm2" },
    FORTUNATE_COIN = { key = "CoinSprite", path = "gfx/coin_flipper.anm2" },
    SWORD_OF_HISOU = { key = "PointDownSprite", path = "gfx/reverie/point_down.anm2" },
}

return function(target, lan)
    local addon = target.mod.CuerLibAddon
    local holding = CuerLib and CuerLib.HoldingActive
    local items = {}
    for _, component in pairs(target.mod.Collectibles or {}) do
        if type(component) == "table" and type(component.Item) == "number" and component.Item > 0 then
            items[component.Item] = true
        end
    end
    local rows, images = {}, {}
    lan:RegisterState({
        id = "render", scope = "player",
        capture = function(ctx)
            local root = addon:GetTempEntityField(ctx.player)
            local result = {}
            if holding and holding.GetHoldingItem then
                local id = holding:GetHoldingItem(ctx.player)
                if items[id] then result.held = id end
            end
            for name, keys in pairs(components) do
                local data = root and root[name]
                if data then
                    local group = {}
                    for _, key in ipairs(keys) do
                        local v = data[key]
                        if type(v) == "number" and math.abs(v) < math.huge or type(v) == "boolean" or
                            type(v) == "string" and #v <= 64 then group[key] = v end
                    end
                    local def = sprites[name]
                    local sprite = def and data[def.key]
                    if sprite and sprite.GetAnimation then
                        local anim = sprite:GetAnimation()
                        if anim ~= "" and #anim <= 64 then group.image = { anim, sprite:GetFrame() } end
                    end
                    if next(group) then result[name] = group end
                end
            end
            if next(result) then return result end
        end,
        apply = function(value, ctx)
            rows[ctx.playerId] = value
            if not value then images[ctx.playerId] = nil end
        end,
    })
    return function(original, self, player, ...)
        if not lan:IsActive() or not lan:IsReady() or lan:IsAuthority()
            or (lan.IsLockstep and lan:IsLockstep()) then return original(self, player, ...) end
        local id = lan:GetPlayerId(player)
        local row = rows[id]
        if not row then return original(self, player, ...) end
        local entity = player:GetData()
        local oldRoot = entity[addon.DataName]
        local root = setmetatable({}, { __index = oldRoot })
        for name, keys in pairs(components) do
            local group = row[name]
            local localData = oldRoot and oldRoot[name]
            if group then
                local values = {}
                for _, key in ipairs(keys) do values[key] = group[key] end
                local def = sprites[name]
                if def and group.image then
                    images[id] = images[id] or {}
                    local sprite = images[id][name]
                    if not sprite then
                        sprite = Sprite()
                        sprite:Load(def.path, true)
                        images[id][name] = sprite
                    end
                    sprite:SetFrame(group.image[1], group.image[2])
                    values[def.key] = sprite
                end
                -- Horseshoe renders this member unconditionally once a record exists.
                if name ~= "BRUTAL_HORSESHOE" or values.ChargeBarSprite then
                    root[name] = setmetatable(values, { __index = localData })
                end
            end
        end
        local getter = holding and holding.GetHoldingItem
        if getter then
            local hash = GetPtrHash(player)
            holding.GetHoldingItem = function(lib, p)
                if GetPtrHash(p) == hash then
                    if row.held then return row.held end
                    local localId = getter(lib, p)
                    if items[localId] then return -1 end
                    return localId
                end
                return getter(lib, p)
            end
        end
        entity[addon.DataName] = root
        local result = table.pack(pcall(original, self, player, ...))
        entity[addon.DataName] = oldRoot
        if getter then holding.GetHoldingItem = getter end
        if not result[1] then error(result[2], 0) end
        return table.unpack(result, 2, result.n)
    end
end
