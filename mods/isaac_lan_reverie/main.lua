local packageMod = RegisterMod("Isaac LAN - Reverie", 1)
local api = IsaacLAN
if not api or not api.RegisterAdapter then return end

local namespace = "isaac-mods.reverie"
local packageHandle = api:Attach(packageMod, namespace .. ".package")
local supportsState = type(packageHandle.RegisterState) == "function"
packageHandle:Close()
if not supportsState then return end

-- Persisted CuerLib component names and fields. These records contain only
-- numbers and flags. Entity, temporary and account data use different accessors.
local sharedFields = {
    A_SMALL_STONE = { "Times" },
    COCKCROW_WINGS = { "Time", "ApplyDarkness" },
    DELUSION_PIPE = { "SeeingQuad" },
    HOURAI = { "BirthrightUsed" },
    MaidSuit = { "Chance", "WorldSpawned" },
    Pagota = { "Golden", "GoldenBelial" },
    RAINBOW_CARD = { "UsedCount", "HasEffect" },
    SEIJA = { "BloodMoonPhase", "BloodMoonLevel", "TeleportBuffLevel", "BeanDropChance" },
}
local playerFields = {
    SatoriB = { "Addiction" },
    DELUSION_PIPE = { "LuckUp", "JudasDamageUp" },
    DOWSING_RODS = { "RadarTimer" },
    Eika = { "ThrowIndex" },
    HOURAI = { "Revived", "DeathReasonMask", "LostCurse", "LastDamageTimeout", "LastDeathReason" },
    RAINBOW_CARD = { "JudasDamageUp" },
    WILD_FURY = { "Growth", "Timeout" },
    WOLF_EYE = { "HasEffect" },
}

local function capture(root, schema)
    if type(root) ~= "table" then return nil end
    local result = {}
    for name, fields in pairs(schema) do
        local source = root[name]
        if type(source) == "table" then
            local record = {}
            for _, key in ipairs(fields) do
                local value = source[key]
                if type(value) == "boolean" or (type(value) == "number" and math.abs(value) < math.huge) then
                    record[key] = value
                end
            end
            result[name] = record
        end
    end
    if next(result) then return result end
end

-- Older CuerLib consumers edit the returned table directly. Give each read a
-- detached record so their writes cannot alter the next read or enter a save.
local function readRecord(root, name, create, default)
    local record = root and root[name]
    if record then
        local result = {}
        for key, value in pairs(record) do result[key] = value end
        return result
    end
    if create then
        if type(default) == "function" then return default() end
        return default
    end
end

local accessors = {
    "GetGlobalData", "SetGlobalData", "GetData", "SetData",
    "GetGlobalField", "SetGlobalField", "GetPlayerField", "SetPlayerField",
}
local function probe(target)
    local addon = target.mod.CuerLibAddon
    local part = addon and addon.ModComponents and addon.ModComponents.ModPart
    if not part then return "pending" end
    if addon.DataName ~= "REVERIE" or type(addon.GetGlobalField) ~= "function"
        or type(addon.GetPlayerField) ~= "function" then
        return "unsupported", "missing_reverie_namespace"
    end
    for _, name in ipairs(accessors) do
        if type(part[name]) ~= "function" then return "unsupported", "missing_component_accessors" end
    end
    return "ready"
end

local function install(target, api)
    local lan = api:Attach(target.mod, namespace)
    local addon = target.mod.CuerLibAddon
    local part = addon.ModComponents.ModPart
    local shared, players = nil, {}
    lan:RegisterState({
        id = "shared", scope = "run",
        capture = function() return capture(addon:GetGlobalField(), sharedFields) end,
        apply = function(value) shared = value end,
    })
    lan:RegisterState({
        id = "players", scope = "player",
        capture = function(ctx) return capture(addon:GetPlayerField(ctx.player), playerFields) end,
        apply = function(value, ctx) players[ctx.playerId] = value end,
    })

    -- Patch only this ModPart prototype. CuerLib's save callbacks read from
    -- the addon itself and therefore never serialize a LAN mirror.
    local function patch(name, schema, mirror, read)
        local original = part[name]
        local function wrapped(component, ...)
            if schema[component.DataName] and lan:IsActive() and not lan:IsAuthority() then
                return mirror(original, read, component, ...)
            end
            return original(component, ...)
        end
        part[name] = wrapped
        target.addCleanup(function()
            if part[name] == wrapped then part[name] = original end
        end)
    end
    local function sharedRecord(_, read, component, ...)
        if read then return read(shared, component.DataName, ...) end
    end
    local function playerRecord(original, read, component, entity, ...)
        local player = entity:ToPlayer()
        if not player then return original(component, entity, ...) end
        if read then return read(players[lan:GetPlayerId(player)], component.DataName, ...) end
    end
    local function readPlayerData(root, name, create, default)
        if create == nil then create = true end
        return readRecord(root, name, create, default or {})
    end
    local function readField(root, name, key, ...)
        if key == nil then return readRecord(root, name) end
        local record = root and root[name]
        if record and select("#", ...) == 0 then return record[key] end
    end
    patch("GetGlobalData", sharedFields, sharedRecord, readRecord)
    patch("SetGlobalData", sharedFields, sharedRecord)
    patch("GetGlobalField", sharedFields, sharedRecord, readField)
    patch("SetGlobalField", sharedFields, sharedRecord)
    patch("GetData", playerFields, playerRecord, readPlayerData)
    patch("SetData", playerFields, playerRecord)
    patch("GetPlayerField", playerFields, playerRecord, readField)
    patch("SetPlayerField", playerFields, playerRecord)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 1, modName = "Reverie",
    targets = { { workshopId = "2538556220" } }, probe = probe, install = install,
})
