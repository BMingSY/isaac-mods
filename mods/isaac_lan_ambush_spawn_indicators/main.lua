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

local function available(m)
    return type(m.QueueWaveSpawns) == "function" and type(m.CreateMarker) == "function"
        and type(m.UpdateSpawnManager) == "function" and type(m.EventSpawn) == "function"
end

local function captureRoom()
    local markers, count = {}, 0
    for _, ent in ipairs(Isaac.GetRoomEntities()) do
        if ent.Type == EntityType.ENTITY_EFFECT and ent.Variant == EffectVariant.TARGET
            and ent:GetData().AmbushMarker then
            local sprite = ent:GetSprite()
            for size, name in ipairs(markerLayers) do
                local layer = sprite:GetLayer(name)
                if layer and layer:IsVisible() then
                    markers[tostring(ent.InitSeed)] = size
                    break
                end
            end
            count = count + 1
            if count == maxMarkersPerRoom then break end
        end
    end
    if next(markers) then return markers end
end

local function connect(m, view, target)
    view.lan:RequireEffectSync(EffectVariant.TARGET, 0)
    view.lan:On("ViewUpdated", function()
        if not guest(view) then return end
        local markers = view.room()
        if not markers then return end
        for _, ent in ipairs(Isaac.GetRoomEntities()) do
            local size = markers[tostring(ent.InitSeed)]
            if size and ent.Type == EntityType.ENTITY_EFFECT and ent.Variant == EffectVariant.TARGET then
                local sprite = ent:GetSprite()
                for i, name in ipairs(markerLayers) do
                    local layer = sprite:GetLayer(name)
                    if layer then layer:SetVisible(i == size) end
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
    id = namespace, adapterVersion = 1, modName = "Ambush Spawn Indicators",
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
            id = "room", scope = "player",
            capture = function(ctx)
                -- Twin bodies share their owner's room record.
                if ctx.playerId == "p" .. ctx.ownerId .. ":1" then return captureRoom(mod) end
            end,
            apply = function(value, ctx) players[ctx.playerId] = value end,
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
