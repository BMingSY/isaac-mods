local packageMod = RegisterMod("Isaac LAN - Ambush Spawn Indicators", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.ambush-indicators"
local check = api:Attach(packageMod, namespace .. ".package")
local supported = type(check.RegisterState) == "function"
check:Close()
if not supported then return end

local function guest(view)
    return view.lan:IsActive() and view.lan:IsReady() and not view.lan:IsAuthority()
        and not (view.lan.IsLockstep and view.lan:IsLockstep())
end

local function withFields(prepare, original, ...)
    local saved = {}
    local function set(root, key, value)
        if type(root) ~= "table" then return end
        saved[#saved + 1] = { root, key, root[key] }
        root[key] = value
    end
    local function run(...)
        prepare(set)
        return original(...)
    end
    local result = table.pack(pcall(run, ...))
    for i = #saved, 1, -1 do
        local entry = saved[i]
        entry[1][entry[2]] = entry[3]
    end
    if not result[1] then error(result[2], 0) end
    return table.unpack(result, 2, result.n)
end

local ambushRooms = include("scripts/isaac_lan_ambush_spawn_indicators/rooms")
local maxMarkersPerRoom = 64
local markerLayers = { "small", "default", "big" }
-- Nine bytes per marker keeps eight occupied rooms within the state budget.
local markerFormat = ">I4Bf"
local markerBytes = string.packsize(markerFormat)
local seedMask = 0xffffffff

local function available(m)
    return type(m.QueueWaveSpawns) == "function" and type(m.CreateMarker) == "function"
        and type(m.UpdateSpawnManager) == "function" and type(m.EventSpawn) == "function"
end

local function captureRoom()
    local markers = {}
    for _, ent in ipairs(Isaac.GetRoomEntities()) do
        if ent.Type == EntityType.ENTITY_EFFECT and ent.Variant == EffectVariant.TARGET
            and ent:GetData().AmbushMarker then
            local sprite = ent:GetSprite()
            for size, name in ipairs(markerLayers) do
                local layer = sprite:GetLayer(name)
                if layer and layer:IsVisible() then
                    markers[#markers + 1] = string.pack(markerFormat, ent.InitSeed & seedMask, size, ent.SpriteScale.X)
                    break
                end
            end
            if #markers == maxMarkersPerRoom then break end
        end
    end
    if #markers > 0 then
        local desc = Game():GetLevel():GetCurrentRoomDesc()
        table.sort(markers)
        return { desc.SpawnSeed, desc.SafeGridIndex, desc:GetDimension(), table.concat(markers) }
    end
end

local function readRoom(value)
    if not value then return end
    local bytes = value[4]
    if type(bytes) ~= "string" or #bytes % markerBytes ~= 0 or #bytes > maxMarkersPerRoom * markerBytes then return end
    local bySeed = {}
    for offset = 1, #bytes, markerBytes do
        local seed, size, scale = string.unpack(markerFormat, bytes, offset)
        bySeed[seed] = { size, scale }
    end
    return { value[1], value[2], value[3], bySeed }
end

local function connect(m, view, target)
    view.lan:RequireEffectSync(EffectVariant.TARGET, 0)
    view.lan:On("ViewUpdated", function()
        if not guest(view) then return end
        local markers = view.room()
        if not markers then return end
        local desc = Game():GetLevel():GetCurrentRoomDesc()
        if desc.SpawnSeed ~= markers[1] or desc.SafeGridIndex ~= markers[2] or desc:GetDimension() ~= markers[3] then return end
        for _, ent in ipairs(Isaac.GetRoomEntities()) do
            local marker = markers[4][ent.InitSeed & seedMask]
            if marker and ent.Type == EntityType.ENTITY_EFFECT and ent.Variant == EffectVariant.TARGET then
                ent.SpriteScale = Vector(marker[2], marker[2])
                local sprite = ent:GetSprite()
                for i, name in ipairs(markerLayers) do
                    local layer = sprite:GetLayer(name)
                    if layer then layer:SetVisible(i == marker[1]) end
                end
            end
        end
    end)
    local hostCallbacks = {}
    for _, name in ipairs({ "WaveManager", "GideonUpdate", "PressurePlateUpdate", "PreEventSpawn",
        "EventSpawn", "UpdateSpawnManager", "DoorLockerUpdate", "DoorLockerInit", "StopSummondSound" }) do
        if m[name] then hostCallbacks[m[name]] = true end
    end
    return ambushRooms(m, view, target, hostCallbacks)
end

local active, playedLan

api:RegisterAdapter({
    id = namespace, adapterVersion = 3, modName = "Ambush Spawn Indicators",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "3445014938" } },
    probe = function(target)
        if available(target.mod) then return "ready" end
        return "pending"
    end,
    install = function(target, sdk)
        local mod = target.mod
        local lan = sdk:Attach(mod, namespace)
        local players = {}
        lan:RegisterState({
            id = "room", version = 2, scope = "player",
            capture = function(ctx)
                -- Twin bodies share their owner's room record.
                if ctx.playerId == "p" .. ctx.ownerId .. ":1" then return captureRoom() end
            end,
            apply = function(value, ctx) players[ctx.playerId] = readRoom(value) end,
        })
        playedLan = lan:IsActive()
        local function nextGame() playedLan = false end
        mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, nextGame)
        target.addCleanup(function() mod:RemoveCallback(ModCallbacks.MC_POST_GAME_STARTED, nextGame) end)
        lan:On("SessionReady", function() playedLan = true end)
        local view = {
            lan = lan,
            room = function()
                local p = lan:GetLocalPlayers()[1]
                local owner = p and lan:GetOwnerId(p)
                return owner and players["p" .. owner .. ":1"]
            end,
            fields = withFields,
        }
        active = connect(mod, view, target)
        target.addCleanup(function() active, playedLan = nil, nil end)
    end,
    dispatch = function(target, record, ...)
        -- J835 emits this after destroying the world on process shutdown.
        -- The original MC_PRE_GAME_EXIT remains responsible for run saves.
        if record.id == ModCallbacks.MC_PRE_MOD_UNLOAD and playedLan and select(2, ...) == target.mod then return end
        if active then return active(record, ...) end
        return record.original(...)
    end,
})
