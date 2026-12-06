-- CustomHealthAPI draws from two ordered lists of masks. Preserve their slots
-- and play the original heart animations without applying HP to the guest.
local kinds = { HEART_ZEALOT = true, HEART_MISER = true, HEART_DAUNTLESS = true, HEART_SOILED = true }
local overlays = { "HEART_BALEFUL", "HEART_EMPTY" }

local function capture(player, budget, tracked)
    local data = player:GetData().CustomHealthAPISavedata
    if not data or not data.RedHealthMasks or not data.OtherHealthMasks then return end
    local result, custom = {}, false
    for _, key in ipairs(overlays) do
        local n = data.Overlays and data.Overlays[key]
        if n and n > 0 then result[key], custom = n, true end
    end
    local limits = 120
    for _, key in ipairs({ "RedHealthMasks", "OtherHealthMasks" }) do
        local groups = data[key]
        if #groups > 64 then return end
        local packed = { #groups }
        for i, mask in ipairs(groups) do
            for _, heart in ipairs(mask) do
                if type(heart.Key) ~= "string" or #heart.Key > 64 then return end
                limits = limits + #heart.Key + 43
                if limits > budget then return end
                custom = custom or kinds[heart.Key]
                packed[#packed + 1] = { i, heart.Key, heart.HP or 0, heart.HalfCapacity == true }
            end
        end
        result[key] = packed
    end
    if custom or tracked then return result end
end

return function(target, lan, withFields, budget)
    local helper = CustomHealthAPI and CustomHealthAPI.Helper
    if not helper or type(helper.RenderPlayerHPBar) ~= "function" then return end
    local players, tracked = {}, {}
    lan:On("StateReset", function() tracked = {} end)
    lan:RegisterState({
        id = "hearts", scope = "player",
        capture = function(ctx)
            local value = capture(ctx.player, budget(), tracked[ctx.playerId])
            if value then tracked[ctx.playerId] = true end
            return value
        end,
        apply = function(value, ctx) players[ctx.playerId] = value end,
    })
    local original = helper.RenderPlayerHPBar
    local function render(player, ...)
        if not lan:IsActive() or not lan:IsReady() or lan:IsAuthority() then return original(player, ...) end
        local row = players[lan:GetPlayerId(player)]
        if not row then return original(player, ...) end
        local definitions = CustomHealthAPI.PersistentData.HealthDefinitions
        local health = player:GetData().CustomHealthAPISavedata
        if not health then return original(player, ...) end
        local masks = {}
        for _, key in ipairs({ "RedHealthMasks", "OtherHealthMasks" }) do
            local groups, packed = {}, row[key]
            for i = 1, packed[1] do groups[i] = {} end
            for i = 2, #packed do
                local cell = packed[i]
                if not definitions[cell[2]] then return original(player, ...) end
                local group = groups[cell[1]]
                group[#group + 1] = { Key = cell[2], HP = cell[3], HalfCapacity = cell[4] }
            end
            masks[key] = groups
        end
        return withFields(function(set)
            set(health, "Cached", {})
            set(health, "RedHealthMasks", masks.RedHealthMasks)
            set(health, "OtherHealthMasks", masks.OtherHealthMasks)
            if not health.Overlays then set(health, "Overlays", {}) end
            for _, key in ipairs(overlays) do set(health.Overlays, key, row[key]) end
        end, original, player, ...)
    end
    helper.RenderPlayerHPBar = render
    target.addCleanup(function() if helper.RenderPlayerHPBar == render then helper.RenderPlayerHPBar = original end end)
end
