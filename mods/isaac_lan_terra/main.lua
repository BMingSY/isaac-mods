local packageMod = RegisterMod("Isaac LAN - Terra, a Journey", 1)
local api = IsaacLAN
if not api or not api.RegisterAdapter then return end

local namespace = "isaac-mods.terra"
local packageHandle = api:Attach(packageMod, namespace .. ".package")
local supportsState = type(packageHandle.RegisterState) == "function"
packageHandle:Close()
if not supportsState then return end

local statsKey = "PlayerStatsData"
local intelligenceKey = "ATJ_PlayerIntelligence"
local resourcesKey = "ExtraResources"
local statFields = { "spd", "tears", "tearsMulti", "dmg", "range", "sspd", "luck", "heartLimit" }

local function copy(record)
    local result = {}
    for key, value in pairs(record or {}) do result[key] = value end
    return result
end

local function statSeed(player)
    return tostring(player:GetCollectibleRNG(1):GetSeed())
end

local function probe(target)
    if not REPENTOGON then return "unsupported", "requires_repentogon" end
    local mod = target.mod
    local save, resources = mod.SaveManager, mod.ExtraResources
    local mostima = mod.Characters and mod.Characters.Mostima
    if not (save and resources and mostima) then return "pending" end
    if type(save.GetSession) ~= "function" or type(save.SetSession) ~= "function"
        or type(save.IsSessionReady) ~= "function" or type(resources.Type) ~= "table"
        or type(resources.Get) ~= "function" or type(resources.Set) ~= "function"
        or type(resources.Add) ~= "function" or type(mostima.GetDelayCounts) ~= "function" then
        return "unsupported", "missing_terra_data_accessors"
    end
    return "ready"
end

local function install(target, api)
    local lan = api:Attach(target.mod, namespace)
    local save, resources = target.mod.SaveManager, target.mod.ExtraResources
    local mostima = target.mod.Characters.Mostima
    local amounts, delays, bodies = nil, {}, {}
    local function isGuest()
        return lan:IsActive() and not lan:IsAuthority()
    end
    -- Restore only a method we still own. A later wrapper can keep calling this
    -- one after uninstall: the closed LAN handle then selects the original.
    local function guestMethod(owner, name, guest)
        local original = owner[name]
        local function wrapped(...)
            if isGuest() then return guest(original, ...) end
            return original(...)
        end
        owner[name] = wrapped
        target.addCleanup(function()
            if owner[name] == wrapped then owner[name] = original end
        end)
    end

    lan:RegisterState({
        id = "resources", scope = "run",
        capture = function()
            if not save.IsSessionReady() then return nil end
            local source = save.GetSession(resourcesKey)
            if type(source) ~= "table" then return nil end
            local result = {}
            for _, key in pairs(resources.Type) do
                if source[key] ~= nil then result[key] = resources.Get(key) end
            end
            return result
        end,
        apply = function(value) amounts = value end,
    })
    lan:RegisterState({
        id = "persistent-stats", scope = "player",
        capture = function(ctx)
            if not save.IsSessionReady() then return nil end
            local seed = statSeed(ctx.player)
            local stats = (save.GetSession(statsKey, {}) or {})[seed]
            local intelligence = (save.GetSession(intelligenceKey, {}) or {})[seed]
            local row = {}
            if type(stats) == "table" then
                row.stats = {}
                for _, key in ipairs(statFields) do
                    local value = stats[key]
                    if type(value) == "number" and math.abs(value) < math.huge then row.stats[key] = value end
                end
            end
            if type(intelligence) == "number" and math.abs(intelligence) < math.huge then
                row.intelligence = intelligence
            end
            if next(row) then return row end
        end,
        apply = function(value, ctx)
            bodies[ctx.playerId] = value and { seed = statSeed(ctx.player), values = value }
        end,
    })
    -- The upstream queue is indexed by full-roster position. Sample its public
    -- HUD reader outside a player scope, then transmit only counts keyed by body.
    lan:RegisterState({
        id = "mostima-delay-counts", scope = "run",
        capture = function()
            if not save.IsSessionReady() then return nil end
            local queue = save.GetSession("Mostima_DelayQueue")
            if type(queue) ~= "table" or not next(queue) then return nil end
            local result = {}
            for i = 0, Game():GetNumPlayers() - 1 do
                local player = Isaac.GetPlayer(i)
                local id = lan:GetPlayerId(player)
                if id then result[id] = mostima.GetDelayCounts(player) end
            end
            return result
        end,
        apply = function(value) delays = value or {} end,
    })
    guestMethod(mostima, "GetDelayCounts", function(_, player)
        return copy(delays[lan:GetPlayerId(player)] or { 0, 0, 0, 0 })
    end)
    guestMethod(resources, "Get", function(original, key)
        if resources.Type[key] then return (amounts and amounts[key]) or 0 end
        return original(key)
    end)
    guestMethod(resources, "Set", function() end)
    guestMethod(resources, "Add", function() end)
    guestMethod(save, "GetSession", function(original, key, default)
        if key == resourcesKey then
            if amounts then return copy(amounts) end
            return default
        end
        if key ~= statsKey and key ~= intelligenceKey then return original(key, default) end
        -- Upstream indexes by a collectible RNG seed. Its stream can advance
        -- between two identical LAN snapshots, including inside a room view.
        for i = 0, Game():GetNumPlayers() - 1 do
            local player = Isaac.GetPlayer(i)
            local body = bodies[lan:GetPlayerId(player)]
            if body then body.seed = statSeed(player) end
        end
        local result = {}
        for _, body in pairs(bodies) do
            if key == statsKey then
                if body.values.stats then result[body.seed] = copy(body.values.stats) end
            else
                result[body.seed] = body.values.intelligence
            end
        end
        if next(result) then return result end
        return default
    end)
    guestMethod(save, "SetSession", function(original, key, value)
        if key ~= resourcesKey and key ~= statsKey and key ~= intelligenceKey then
            return original(key, value)
        end
    end)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 1, modName = "Arknights : Terra, a Journey",
    targets = { { workshopId = "3631023221" } }, probe = probe, install = install,
})
