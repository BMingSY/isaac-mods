-- lua tests/lan_repentogon.lua /path/to/isaac-lan
local root = assert(arg[1], "provide the Isaac LAN checkout with RegisterState")
local runtime = dofile(root .. "/tests/fixtures/api_runtime.lua")(root)
local codec = dofile(root .. "/src/bridge/sync/codec.lua")
local directories = {
    "isaac_lan_lazy_mattpack", "isaac_lan_repentance_plus_mod", "isaac_lan_unique_progress_bar_icon",
    "isaac_lan_ambush_spawn_indicators", "isaac_lan_bael", "isaac_lan_last_judgement", "isaac_lan_reverie_mgo",
}
local function loadAdapter(env, name)
    local root = "mods/" .. name .. "/"
    env.include = function(path)
        assert(path:match("^scripts/" .. name .. "/") and not path:find("..", 1, true), "external Mod dependency")
        return assert(loadfile(root .. path .. ".lua", "t", env))()
    end
    return assert(loadfile(root .. "main.lua", "t", env))()
end
local function setup(slot, lockstep)
    local peer = runtime.peer(slot)
    peer.lockstep = lockstep
    local env, callbacks = peer.env, {}
    env.REPENTOGON = true
    env.ModCallbacks = { MC_POST_GAME_STARTED = 15, MC_PRE_MOD_UNLOAD = 17, MC_PRE_PLAYER_RENDER = 41, MC_PRE_PLAYERHUD_RENDER_ACTIVE_ITEM = 52 }
    env.Isaac.GetCallbacks = function(id)
        callbacks[id] = callbacks[id] or {}
        return callbacks[id]
    end
    function env.RegisterMod(name)
        return { Name = name, AddCallback = function(self, id, fn, param)
            table.insert(env.Isaac.GetCallbacks(id), { Mod = self, Function = fn, Param = param })
        end, AddPriorityCallback = function() end, RemoveCallback = function(self, id, fn)
            local list = env.Isaac.GetCallbacks(id)
            for i = #list, 1, -1 do
                if list[i].Mod == self and list[i].Function == fn then table.remove(list, i) end
            end
        end }
    end
    local function body(i)
        local p = { hash = 100 * (1 + slot) + i, data = {} }
        function p:GetData() return self.data end
        function p:GetPlayerType() return 0 end
        function p:GetPlayerIndex() return self.hash end
        return p
    end
    peer.actors = { body(1), body(2) }
    local function observe(mod, id)
        peer.modInfo = { directory = id, workshopId = id, metadataVersion = "test", sourceHash = "" }
        peer.bridge.registry.observeMod(mod, "@" .. id .. "/main.lua")
    end
    local bael = env.RegisterMod("Bael")
    peer.save = { PrideValue = -1, PurpleMask = {}, settings = "local" }
    function bael.GetPData() return peer.save end
    function bael.GetID(p) return tostring(p.hash) end
    local matt = env.RegisterMod("MattPack")
    matt.animData, matt.dlTransformHud = {}, function() end
    function matt:tech5090Costume(p, fail)
        local v = p:GetData().tech5090Percent
        p:GetData().tech5090Percent = -3
        if fail then error("renderer failed") end
        return v, nil, 9
    end
    function matt:displayBelial(p) return p:GetData().passiveBelial end
    matt:AddCallback(52, matt.displayBelial)
    matt:AddCallback(env.ModCallbacks.MC_PRE_PLAYER_RENDER, matt.tech5090Costume)
    local saves = 0
    matt:AddCallback(env.ModCallbacks.MC_PRE_MOD_UNLOAD, function() saves = saves + 1 end)
    matt:AddCallback(env.ModCallbacks.MC_POST_GAME_STARTED, function() end)
    if slot == 0 then for _, name in ipairs(directories) do loadAdapter(env, name) end end
    observe(bael, "3086775418"); observe(matt, "3408993906")
    if slot == 1 then for _, name in ipairs(directories) do loadAdapter(env, name) end end
    if lockstep then
        local ids = env.ModCallbacks
        ids.MC_POST_NPC_RENDER, ids.MC_NPC_UPDATE, ids.MC_POST_PEFFECT_UPDATE, ids.MC_POST_RENDER = 83, 84, 85, 86
        env.EffectVariant.TARGET = 30
        env.Vector = { Zero = {} }
        local function noop() end
        local function constant(x) return function() return x end end
        local ok = constant(true)
        local game = env.Game()
        local desc = { SpawnSeed = 250, GetDimension = constant(0), SafeGridIndex = 84 }
        game.GetLevel = constant({ GetCurrentRoomDesc = constant(desc), GetStage = constant(1), GetStageType = constant(0) })
        game.GetRoom = constant({ IsAmbushActive = constant(false) })
        game.IsGreedMode = constant(false)
        env.Game = constant(game)

        local ambush = env.RegisterMod("Ambush Spawn Indicators")
        ambush.QueueWaveSpawns, ambush.CreateMarker, ambush.EventSpawn = ok, noop, noop
        peer.advances = 0
        function ambush:UpdateSpawnManager() peer.advances = peer.advances + 1 end
        observe(ambush, "3445014938")
        ambush:AddCallback(ids.MC_POST_RENDER, ambush.UpdateSpawnManager)
        peer.ambush = ambush

        local judgement = env.RegisterMod("Last Judgement")
        judgement.ENT = { MamaPlum = { ID = 920, Var = 30 }, Aids = { ID = 910, Var = 35 } }
        judgement.GetEntityData = constant({})
        local plum = judgement.ENT.MamaPlum
        local npc = { Type = plum.ID, Variant = plum.Var, InitSeed = 452, State = 18 }
        npc.ToNPC = constant(npc)
        env.Isaac.GetRoomEntities = constant({ npc })
        observe(judgement, "3343815332")
        judgement:AddCallback(ids.MC_NPC_UPDATE, ok, plum.ID)
        peer.deaths = 0
        judgement:AddCallback(ids.MC_POST_NPC_RENDER, function() peer.deaths = peer.deaths + 1 end, plum.ID)
        peer.judgement, peer.npc = judgement, npc

        env.CustomHealthAPI = { Helper = { RenderPlayerHPBar = function(player)
            return player:GetData().localHP
        end } }
        local plus = env.RegisterMod("Repentance Plus")
        plus.vaultOfHavocPostRender = noop
        function plus:OnGameRender(p) return p:GetData().magicPenCooldown end
        observe(plus, "2627014611")
        plus:AddCallback(ids.MC_POST_RENDER, plus.OnGameRender)
        peer.plus = plus

        local mgo = env.RegisterMod("Reverie+")
        mgo.CuerLibAddon = { ModComponents = { ModPart = {} } }
        mgo.GetPlayerData = constant({})
        mgo.Collectibles = { Megrez = { GetPlayerField = noop }, SaigyouAyakashi = {},
            Alioth = { GetGlobalField = noop, GetRoomMetCollectiblesNum = constant(4) } }
        observe(mgo, "3387954355")
        peer.mgo = mgo
        local bar = env.RegisterMod("UniqueProgressBarIcon")
        bar.SaveManager = { Save = noop }
        bar.OnNightmareShow, bar.LoadIsaacIcons = noop, ok
        observe(bar, "3228200009")
        peer.bar = bar
    end
    peer.bridge.registry.poll(peer.bridge.info())
    peer.bael, peer.matt, peer.callbacks = bael, matt, callbacks
    peer.saves = function() return saves end
    return peer
end

-- Lockstep has no replicated Mod state. Both simulators must read their
-- own values and run gameplay once per tick, independent of draw count.
for _, peer in ipairs({ setup(0, true), setup(1, true) }) do
    for _, entry in ipairs(peer.api:GetAdapters()) do assert(entry.state == "active", entry.id) end
    assert(#peer.api:GetAdapters() == #directories)
    peer.bridge.commit()
    local ids, player = peer.env.ModCallbacks, peer.actors[2]
    local function invoke(mod, id, ...)
        for _, record in ipairs(peer.callbacks[id]) do
            if record.Mod == mod then return record.Function(mod, ...) end
        end
        error("missing callback for " .. mod.Name)
    end
    peer.save.PrideValue = 7
    assert(peer.bael.GetPData().PrideValue == 7)
    player:GetData().tech5090Percent = 76
    player:GetData().magicPenCooldown = 4
    player:GetData().localHP = 6
    assert(peer.env.CustomHealthAPI.Helper.RenderPlayerHPBar(player) == 6)
    assert(invoke(peer.matt, ids.MC_PRE_PLAYER_RENDER, player) == 76)
    assert(peer.ambush:QueueWaveSpawns())
    assert(invoke(peer.judgement, ids.MC_NPC_UPDATE, peer.npc))
    assert(invoke(peer.plus, ids.MC_POST_RENDER, player) == 4)
    assert(peer.mgo.Collectibles.Alioth:GetRoomMetCollectiblesNum() == 4)
    assert(peer.bar:LoadIsaacIcons())
    for _, actor in ipairs(peer.actors) do
        invoke(peer.ambush, ids.MC_POST_PEFFECT_UPDATE, actor)
        invoke(peer.judgement, ids.MC_POST_PEFFECT_UPDATE, actor)
    end
    assert(peer.advances == 1 and peer.deaths == 1)
    for _ = 1, 2 do
        invoke(peer.ambush, ids.MC_POST_RENDER)
        invoke(peer.judgement, ids.MC_POST_NPC_RENDER, peer.npc)
    end
    assert(peer.advances == 1 and peer.deaths == 1)
end

local host, guest = setup(0), setup(1)
local function transfer()
    host.bridge.commit()
    guest.bridge.commit(codec.decode(codec.encode(host.bridge.states.capture())))
    for _, peer in ipairs({host, guest}) do
        for _, line in ipairs(peer.logs) do assert(not line:find("state_disabled="), line) end
    end
end
host.save.PrideValue, host.save.CatPact = 0, {}
for i, p in ipairs(host.actors) do
    host.save.PurpleMask[host.bael.GetID(p)] = i * 5
    host.save.CatPact[host.bael.GetID(p)] = i - 2
    p:GetData().passiveBelial = i == 2
    p:GetData().tech5090Percent = i
end
guest.actors[2]:GetData().tech5090Percent = 99
transfer()
local raw = guest.bael.GetPData()
assert(raw.PrideValue == 0 and raw.PurpleMask[guest.bael.GetID(guest.actors[2])] == 10)
assert(raw.CatPact[guest.bael.GetID(guest.actors[1])] == -1 and raw.CatPact[guest.bael.GetID(guest.actors[2])] == 0)
assert(guest.callbacks[52][1].Function(guest.matt, guest.actors[2]) and not guest.actors[2]:GetData().passiveBelial)
raw.PrideValue, raw.settings = 50, "mine"
raw.PurpleMask[guest.bael.GetID(guest.actors[2])] = 0
assert(guest.save.PrideValue == -1 and guest.save.settings == "mine")
assert(guest.bael.GetPData().PurpleMask[guest.bael.GetID(guest.actors[2])] == 10)
local function render(fail)
    return guest.callbacks[41][1].Function(guest.matt, guest.actors[2], fail)
end
local a, b, c = render(false)
assert(a == 2 and b == nil and c == 9 and guest.actors[2]:GetData().tech5090Percent == 99)
assert(not pcall(render, true) and guest.actors[2]:GetData().tech5090Percent == 99)
transfer()
host.save, host.actors[2].data = nil, {}
host.epoch, guest.epoch = 2, 2
transfer()
assert(guest.bael.GetPData() == nil and render(false) == nil)
assert(guest.actors[2]:GetData().tech5090Percent == 99)
guest.callbacks[17][1].Function(guest.matt, guest.matt)
assert(guest.saves() == 0)
guest.callbacks[17][1].Function(guest.matt, guest.bael)
for _, cb in ipairs(guest.callbacks[15]) do cb.Function(guest.matt) end
guest.callbacks[17][1].Function(guest.matt, guest.matt)
assert(guest.saves() == 2)
guest.api:SetAdapterEnabled("isaac-mods.rgon.bael", false)
assert(guest.bael.GetPData() == guest.save)
for _, flags in ipairs({ { REPENTANCE_PLUS = true, REPENTOGON = true }, {} }) do
    local env = setmetatable(flags, { __index = _G })
    env.IsaacLAN = { RegisterAdapter = true, Attach = function() error("unsupported game attached") end }
    env.RegisterMod = function() return {} end
    for _, name in ipairs(directories) do loadAdapter(env, name) end
end
-- Each folder loads on its own and registers exactly one distinct Workshop
-- target. Catch a shared runtime dependency or an accidentally bundled target.
local known = {}
for _, name in ipairs(directories) do
    local only
    local api = {
        Attach = function() return { RegisterState = function() end, Close = function() end } end,
        RegisterAdapter = function(_, def) assert(not only); only = def end,
    }
    local env = setmetatable({ REPENTOGON = true, IsaacLAN = api, RegisterMod = function() return {} end }, { __index = _G })
    loadAdapter(env, name)
    assert(only and #only.targets == 1 and not known[only.targets[1].workshopId])
    known[only.targets[1].workshopId] = name

    -- The shutdown fix only needs callback dispatch. All data adapters need
    -- RegisterState and must leave earlier LAN versions free of partial hooks.
    only = nil
    api.Attach = function() return { Close = function() end } end
    loadAdapter(env, name)
    assert((only ~= nil) == (name == "isaac_lan_unique_progress_bar_icon"))
end

-- Fill all eight remote rooms with warning markers, including seeds above the
-- signed 32-bit boundary. Exercise the actual capture, codec and guest drawer.
local function fullAmbushRooms()
    local state, refresh, adapter, owner
    local lan = {
        RegisterState = function(_, value) state = value end, Close = function() end,
        On = function(_, event, fn) if event == "ViewUpdated" then refresh = fn end end,
        IsActive = function() return true end, IsReady = function() return true end,
        IsAuthority = function() return false end, RequireEffectSync = function() end,
        GetLocalPlayers = function() return { {} } end, GetOwnerId = function() return owner end,
    }
    local desc = { SpawnSeed = 200, SafeGridIndex = 70, GetDimension = function() return 1 end }
    local level = { GetCurrentRoomDesc = function() return desc end }
    local entities = {}
    local env = setmetatable({
        REPENTOGON = true, ModCallbacks = {}, EntityType = { ENTITY_EFFECT = 1000 }, EffectVariant = { TARGET = 30 },
        RegisterMod = function() return {} end,
        Isaac = { GetRoomEntities = function() return entities end },
        IsaacLAN = { Attach = function() return lan end, RegisterAdapter = function(_, def) adapter = def end },
        Game = function() return { GetLevel = function() return level end } end,
        Vector = function(x, y) return { X = x, Y = y } end,
    }, { __index = _G })
    loadAdapter(env, "isaac_lan_ambush_spawn_indicators")
    adapter.install({ mod = { AddCallback = function() end }, addCleanup = function() end }, env.IsaacLAN)
    for i = 1, 64 do
        local layer = { visible = true }
        function layer:IsVisible() return self.visible end
        function layer:SetVisible(v) self.visible = v end
        local sprite = { GetLayer = function(_, name) if name == "big" then return layer end end }
        entities[i] = { Type = 1000, Variant = 30, InitSeed = -i, SpriteScale = env.Vector(1.75, 1.75),
            GetSprite = function() return sprite end, GetData = function() return { AmbushMarker = true } end }
    end
    local wire = dofile(root .. "/src/bridge/api/codec.lua")
    local limits = { bytes = 16 * 1024, entries = 1024, depth = 8, stringBytes = 8192 }
    local bytes = 0
    for seat = 1, 8 do
        desc.SpawnSeed = 200 + seat
        local ctx = { ownerId = seat, playerId = "p" .. seat .. ":1" }
        local encoded = wire.encode(state.capture(ctx), limits)
        bytes = bytes + #encoded
        state.apply(wire.decode(encoded, limits), ctx)
    end
    assert(bytes <= limits.bytes, "crowded rooms exceed the state group budget")
    owner = 1
    for _, marker in ipairs(entities) do
        marker.InitSeed = marker.InitSeed & 0xffffffff
        marker.SpriteScale = env.Vector(0, 0)
        marker:GetSprite():GetLayer("big"):SetVisible(false)
    end
    refresh()
    assert(entities[1].SpriteScale.X == 0, "another room's warnings were applied")
    desc.SpawnSeed = 201
    refresh()
    for _, marker in ipairs(entities) do
        assert(marker.SpriteScale.X == 1.75 and marker:GetSprite():GetLayer("big"):IsVisible())
    end
end
fullAmbushRooms()
print("PASS RGON adapters: real SDK/codec, stable bodies, reset, detached reads, failed draw, teardown and version gates")
