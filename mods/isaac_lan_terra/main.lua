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
local contractsKey = "Closure_Contracts"
local renderCharges = include("scripts/isaac_lan_terra/render_charges")
local selectContracts = include("scripts/isaac_lan_terra/selection")
local familiarBars = include("scripts/isaac_lan_terra/familiars")
local presentation = include("scripts/isaac_lan_terra/presentation")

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
    selectContracts(target, lan, save, contractsKey)
    local hud = presentation(lan, target.mod, contractsKey)
    target.terraHud = hud
    local bodyCount = 16
    hud.weapons = renderCharges(target, lan)
    hud.familiar = familiarBars(lan, function() return math.floor(14500 / bodyCount) end)
    local function isGuest()
        return lan:IsActive() and not lan:IsAuthority() and not (lan.IsLockstep and lan:IsLockstep())
    end
    target.terraGuest = isGuest
    target.addCleanup(function()
        target.terraHud, target.terraGuest = nil, nil
    end)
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
        id = "00-resources", version = 2, scope = "run",
        capture = function()
            bodyCount = math.max(1, Game():GetNumPlayers())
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
        if key == contractsKey then return hud.contracts(default) end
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
        if key == contractsKey then return end
        if key ~= resourcesKey and key ~= statsKey and key ~= intelligenceKey then
            return original(key, value)
        end
    end)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 4, modName = "Arknights : Terra, a Journey",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "3631023221" } }, probe = probe, install = install,
    callbackIds = {
        ModCallbacks.MC_POST_PLAYER_RENDER, ModCallbacks.MC_POST_FAMILIAR_RENDER, ModCallbacks.MC_POST_SLOT_INIT,
    },
    dispatch = function(target, record, ...)
        -- State replicas must not replace a beggar while applying its snapshot.
        -- Lockstep runs the original spawn callback on each simulation.
        if record.id == ModCallbacks.MC_POST_SLOT_INIT
            and (record.param == SlotVariant.KEY_MASTER or record.param == SlotVariant.BEGGAR)
            and target.terraGuest and target.terraGuest() then
            return
        end
        local hud = target.terraHud
        if hud then
            local render = record.id == ModCallbacks.MC_POST_PLAYER_RENDER and hud.render
                or record.id == ModCallbacks.MC_POST_FAMILIAR_RENDER and hud.familiar
            if render then
                if hud.weapons then return hud.weapons(record, render, ...) end
                return render(record.original, ...)
            end
        end
        return record.original(...)
    end,
})
