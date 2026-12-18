-- From the repository root: lua tests/lan_large_mods.lua ISAAC_LAN TERRA REVERIE CUERLIB
-- The last three paths are unpacked upstream mods. Load their real data accessors
-- and our packaged entry points in two separate Lua environments.
local lanRoot, terraRoot, reverieRoot, cuerRoot = table.unpack(arg)
assert(cuerRoot, "expected paths to isaac-lan, Terra, Reverie and CuerLib")
local runtime = dofile(lanRoot .. "/tests/fixtures/api_runtime.lua")(lanRoot)
local codec = dofile(lanRoot .. "/src/bridge/sync/codec.lua")
local function noop() end
local function enumerators()
    local index = 0
    return setmetatable({}, { __index = function(tbl, key)
        index = index + 1
        tbl[key] = index
        return index
    end })
end

local function setup(slot)
    local peer = runtime.peer(slot)
    local env = peer.env
    local function module(root, path)
        return assert(loadfile(root .. "/" .. path .. ".lua", "t", env))()
    end
    env.include = function(name)
        local dir = assert(name:match("^scripts/(isaac_lan_[%w_]+)/"))
        assert(not name:find("..", 1, true))
        return module("mods/" .. dir, name)
    end
    env.REPENTOGON = true
    env.RegisterMod = function(name)
        return { Name = name, AddCallback = noop, AddPriorityCallback = noop, RemoveCallback = noop }
    end
    for _, name in ipairs({
        "ModCallbacks", "CallbackPriority", "PlayerType", "CollectibleType", "TrinketType", "CacheFlag",
        "PickupPrice", "PillEffect", "ActiveSlot", "EntityType", "PickupVariant", "SlotVariant", "ItemConfig", "ItemType",
    }) do env[name] = enumerators() end
    local function id() return 1 end
    setmetatable(env.Isaac, { __index = { GetPlayerTypeByName = id, GetItemIdByName = id, GetCardIdByName = id,
        GetCostumeIdByPath = id, GetItemConfig = function() return {} end } })
    local oldGame = env.Game
    env.Game = function()
        local game = oldGame()
        game.GetSeeds = function() return { GetStartSeed = function() return 901 end } end
        game.GetRoom = function() return { GetFrameCount = function() return 1 end } end
        return game
    end
    local function body(seed)
        return {
            hash = seed, rngSeed = seed, GetPlayerType = id, ToPlayer = function(self) return self end,
            Exists = function() return true end, AddCustomCacheTag = noop, AddCacheFlags = noop, EvaluateItems = noop,
            GetPlayerIndex = function() return seed end, GetCollectibleNum = function() return 0 end,
            GetCollectibleRNG = function(self) return { GetSeed = function() return self.rngSeed end } end,
            IsSubPlayer = function() return false end, GetData = function(self)
                self.data = self.data or {}
                return self.data
            end,
        }
    end
    -- Different native indices and different collectible RNG seeds on each peer.
    peer.actors = slot == 0 and { body(12), body(11), body(13) } or { body(81), body(83), body(82) }
    local indices = slot == 0 and { 1, 0, 2 } or { 0, 2, 1 }
    env._IsaacLan.api_actors = function()
        return { { index = indices[1], owner = 1, role = 1 }, { index = indices[2], owner = 2, role = 1 },
            { index = indices[3], owner = 2, role = 2 } }
    end
    peer.byBody = { peer.actors[indices[1] + 1], peer.actors[indices[2] + 1], peer.actors[indices[3] + 1] }

    local terra = env.RegisterMod("Arknights : Terra, a Journey", 1)
    env.ATJ = terra
    local callbacks, saveWrites, resourceEvents = {}, 0, 0
    local event = { Add = noop, Run = function() resourceEvents = resourceEvents + 1 end }
    terra.Callbacks = { Callbacks = { EvaluateHeartLimit = event } }
    terra.AddPriorityCallback = function(_, name, order, fn)
        if order == -10000000 then callbacks[name] = fn end
    end
    peer.slotInit = {}
    terra.AddCallback = function(_, name, fn, param)
        if name == env.ModCallbacks.MC_POST_SLOT_INIT then peer.slotInit[param or false] = fn end
        if name == env.ModCallbacks.MC_POST_PLAYER_RENDER then peer.terraDraw = fn end
        if name == env.ModCallbacks.MC_POST_GLOWING_HOURGLASS_SAVE
            or name == env.ModCallbacks.MC_POST_GLOWING_HOURGLASS_LOAD then callbacks[name] = fn end
    end
    terra.HasData = function() return false end
    terra.SaveData = function() saveWrites = saveWrites + 1 end
    peer.hud = {}
    terra.ExtraResourceHUD = { Register = function(key, row) peer.hud[key] = row end }
    local cache = { json = { encode = function() return "{}" end } }
    env.require = function(name)
        if not cache[name] then
            if name:match("^scripts%.callbacks%.") or name:match("^scripts%.effects%.") then return event end
            cache[name] = module(terraRoot, name:gsub("%.", "/"))
        end
        return cache[name]
    end
    local save = env.require("scripts.mechanics.sl_savedata")
    terra.SaveManager = save
    terra.ExtraResources = env.require("scripts.mechanics.extra_resources")
    module(terraRoot, "scripts/mechanics/stats")
    module(terraRoot, "scripts/characters/mostima")
    callbacks[env.ModCallbacks.MC_POST_GAME_STARTED](terra, false)
    peer.terra, peer.saveWrites, peer.resourceEvents = terra,
        function() return saveWrites end, function() return resourceEvents end
    peer.hourglass = function(name) callbacks[env.ModCallbacks[name]](terra, 1) end

    local reverie = env.RegisterMod("Reverie", 1)
    local lib = { GlobalData = {}, PlayersData = {}, TempGlobalData = {}, NewClass = function() return {} end }
    env.LIB, env.CuerLib, env.Reverie, env.THI = lib, lib, reverie, reverie
    lib.Table = module(cuerRoot, "cuerlib/class/helpers/table")
    lib.Players = { GetPlayerId = function(player) return player:GetCollectibleRNG(1):GetSeed() end }
    lib.Savedata = { SetModConfig = function(_, _, config) peer.saveConfig = config end }
    local addon = { Mod = reverie, DataName = "REVERIE" }
    reverie.CuerLibAddon = addon
    module(cuerRoot, "cuerlib/mod_addon/classes")(addon)
    module(cuerRoot, "cuerlib/mod_addon/data")(addon)
    addon.ModComponents = module(cuerRoot, "cuerlib/mod_addon/class/mod_components")(addon)
    env.ModCard = function(...) return addon.ModComponents.ModCard:New(...) end
    env.ModItem = function(...) return addon.ModComponents.ModItem:New(...) end
    peer.stone = module(reverieRoot, "scripts/pockets/a_small_stone")
    peer.fury = module(reverieRoot, "scripts/items/th14/wild_fury")
    peer.satori = addon.ModComponents.ModPlayer:New("Satori", true, "SatoriB")
    peer.book = addon.ModComponents.ModPart:New("Empty Book", "EMPTY_BOOK")
    reverie.Collectibles = { EmptyBook = peer.book }
    peer.reverie = reverie
    peer.reverieCallbacks = {}
    reverie.AddCallback = function(_, kind, fn) peer.reverieCallbacks[kind] = fn end
    lib.Rewind = {}
    lib.Players.GetPlayers = function() return peer.byBody end
    reverie.Collectibles.VoidSword = module(reverieRoot, "scripts/items/th19/void_sword")

    local function observe(mod, workshopId)
        peer.modInfo = { directory = workshopId, workshopId = workshopId, metadataVersion = "test", sourceHash = "" }
        peer.bridge.registry.observeMod(mod, "@" .. workshopId .. "/main.lua")
    end
    local function packages()
        module(".", "mods/isaac_lan_terra/main")
        module(".", "mods/isaac_lan_reverie/main")
    end
    if slot == 0 then packages() end
    observe(terra, "3631023221")
    observe(reverie, "2538556220")
    if slot == 1 then packages() end
    peer.bridge.registry.poll()
    for _, entry in ipairs(peer.api:GetAdapters()) do assert(entry.state == "active", entry.reason) end
    assert(#peer.api:GetAdapters() == 2)
    return peer
end

local host, guest = setup(0), setup(1)
local function checkBeggars(peer, canReplace)
    local variants = peer.env.SlotVariant
    local init = peer.env.ModCallbacks.MC_POST_SLOT_INIT
    local function replace(_, slot) slot.replaced = true end
    local function initialize(_, slot) slot.initialized = true end
    peer.terra:AddCallback(init, initialize)
    for _, variant in ipairs({ variants.KEY_MASTER, variants.BEGGAR, variants.BLOOD_DONATION_MACHINE }) do
        peer.terra:AddCallback(init, replace, variant)
        local slot = { Variant = variant }
        peer.slotInit[false](peer.terra, slot)
        peer.slotInit[variant](peer.terra, slot)
        assert(slot.initialized)
        assert((slot.replaced == true) == (canReplace or variant == variants.BLOOD_DONATION_MACHINE),
            "Terra must leave replicated beggars intact")
    end
end
checkBeggars(host, true)
checkBeggars(guest, false)
local function checkSwordRemoval(peer, shouldGrant)
    local sword = peer.reverie.Collectibles.VoidSword
    local pickup = { Variant = peer.env.PickupVariant.PICKUP_COLLECTIBLE, SubType = sword.Item,
        ToPickup = function(self) return self end, Timeout = -1 }
    local grants = {}
    for _, player in ipairs(peer.byBody) do
        player.AddCollectible = function(self, item)
            assert(item == sword.Item)
            grants[self] = (grants[self] or 0) + 1
        end
    end
    peer.reverieCallbacks[peer.env.ModCallbacks.MC_POST_ENTITY_REMOVE](peer.reverie, pickup)
    for _, player in ipairs(peer.byBody) do
        player.AddCollectible = nil
        assert((grants[player] or 0) == (shouldGrant and 1 or 0), "unexpected Void Sword grant")
    end
end
-- Repeated pedestal swaps remove only the guest's copy. Real removal runs on both peers.
checkSwordRemoval(guest, false)
checkSwordRemoval(guest, false)
checkSwordRemoval(host, true)
checkSwordRemoval(guest, false)
-- A real removal and an upstream resource write must run on each simulator.
for slot = 0, 1 do
    local peer = setup(slot)
    peer.lockstep = true
    peer.bridge.poll()
    peer.bridge.commit()
    checkSwordRemoval(peer, true)
    checkBeggars(peer, true)
    local resources = peer.terra.ExtraResources
    resources.Set("Arcane", 5)
    assert(resources.Get("Arcane") == 5)
end

local function transfer()
    host.bridge.commit()
    local data = host.bridge.states.capture()
    guest.bridge.commit(codec.decode(codec.encode(data)))
    for _, peer in ipairs({ host, guest }) do
        for _, line in ipairs(peer.logs) do
            assert(not line:find("state_disabled=") and not line:find("state_clear_error="), line)
        end
    end
end
local hostSave, guestSave = host.terra.SaveManager, guest.terra.SaveManager
local hostAddon, guestAddon = host.reverie.CuerLibAddon, guest.reverie.CuerLibAddon
local resourceHost, resourceGuest = host.terra.ExtraResources, guest.terra.ExtraResources
do
    -- The two native controller queries can disagree. Only Eika's own read
    -- within Reverie's player update should observe her network input.
    local p, other = host.byBody[2], host.byBody[1]
    local physical = function() return false end
    host.reverie.Players = { Eika = { Type = p:GetPlayerType() } }
    host.reverie.Lib = { Inputs = { IsPressingShoot = physical } }
    host.env.Options = { MouseControl = false }
    p.AreControlsEnabled = function() return true end
    p.GetShootingJoystick = function() return { LengthSquared = function() return 1 end } end
    host.reverie:AddCallback(host.env.ModCallbacks.MC_POST_PEFFECT_UPDATE, function(_, player, fail)
        local pressed = host.reverie.Lib.Inputs.IsPressingShoot
        assert(pressed(player) and not pressed(other))
        if fail then error("failed player update") end
        return false, nil, 17
    end)
    local update = host.reverieCallbacks[host.env.ModCallbacks.MC_POST_PEFFECT_UPDATE]
    transfer()
    local first, second, third = update(host.reverie, p)
    assert(first == false and second == nil and third == 17)
    assert(host.reverie.Lib.Inputs.IsPressingShoot == physical)
    assert(not pcall(update, host.reverie, p, true) and host.reverie.Lib.Inputs.IsPressingShoot == physical)
end

do
    local function sprite()
        return {
            Load = noop, IsFinished = function() return false end,
            SetFrame = function(self, anim, frame) self.anim, self.frame = anim, frame end,
            GetAnimation = function(self) return self.anim end, GetFrame = function(self) return self.frame end,
        }
    end
    local function eyes(peer)
        local addon = peer.reverie.CuerLibAddon
        local eye = addon.ModComponents.ModPart:New("Psychic Eye Familiar", "PsycheEye")
        eye.Variant = 71
        peer.reverie.Familiars = { PsycheEye = eye }
        local copies = {}
        for i, owner in ipairs({ 1, 2, 2 }) do
            local familiar = { InitSeed = i == 3 and 90 or 80, Player = peer.byBody[owner], data = {} }
            function familiar:GetData() return self.data end
            function familiar:ToFamiliar() return self end
            function familiar:ToPlayer() return nil end
            local bar = sprite()
            bar:SetFrame("Charging", peer == host and 10 * i or 1)
            eye:SetTempEntityField(familiar, { ChargeBarSprite = bar, MindControlCharge = i })
            copies[i] = familiar
        end
        peer.env.Sprite = sprite
        peer.env.Isaac.FindByType = function(_, variant) return variant == eye.Variant and copies or {} end
        return eye, copies
    end
    local hostEye, originals = eyes(host)
    local guestEye, replicas = eyes(guest)
    local renderId = guest.env.ModCallbacks.MC_POST_FAMILIAR_RENDER
    guest.reverie:AddCallback(renderId, function(_, familiar, fail)
        local data = guestEye:GetTempData(familiar, false)
        if fail then error("failed eye render") end
        return data and data.ChargeBarSprite:GetFrame(), nil, "rendered"
    end, guestEye.Variant)
    local draw = guest.reverieCallbacks[renderId]
    transfer()
    for i, familiar in ipairs(replicas) do
        local frame, gap, tag = draw(guest.reverie, familiar)
        assert(frame == 10 * i and gap == nil and tag == "rendered")
        assert(guestEye:GetTempData(familiar, false).ChargeBarSprite:GetFrame() == 1)
    end
    local oldRoot = replicas[2]:GetData().REVERIE
    assert(not pcall(draw, guest.reverie, replicas[2], true) and replicas[2]:GetData().REVERIE == oldRoot)
    hostEye:SetTempEntityField(originals[2], nil)
    transfer()
    assert(not draw(guest.reverie, replicas[2]) and draw(guest.reverie, replicas[3]) == 30)
end

local contractKey, attackKey = "Closure_Contracts", "ATJ_ClosureBloodMistAttack"
local contracts = {}
for i, body in ipairs(host.byBody) do
    contracts[tostring(body:GetPlayerIndex())] = {
        Slots = { {}, { Contract = 17 + i, Number = i * -2, Item = i } }, Selected = 2,
    }
    body:GetData()[attackKey] = { ChargeProgress = i / 4 }
end
hostSave.SetSession(contractKey, contracts)
transfer()
local guestData = guest.byBody[2]:GetData()
local old = { ChargeProgress = .99, AttackDirection = "local" }
guestData[attackKey] = old
guest.terra:AddCallback(guest.env.ModCallbacks.MC_POST_PLAYER_RENDER, function(_, body, fail)
    if fail then error("test render failure") end
    local attack = body:GetData()[attackKey]
    return attack and attack.ChargeProgress, nil, 13
end)
for i, body in ipairs(guest.byBody) do
    local key = tostring(body:GetPlayerIndex())
    local row = guestSave.GetSession(contractKey)[key]
    assert(row.Selected == 2 and row.Slots[2].Contract == 17 + i and row.Slots[2].Number == i * -2)
    row.Slots[2].Contract = 999
    guestSave.SetSession(contractKey, { [key] = row })
    assert(guestSave.GetSession(contractKey)[key].Slots[2].Contract == 17 + i)
    local charge, gap, token = guest.terraDraw(guest.terra, body)
    assert(charge == i / 4 and gap == nil and token == 13)
end
assert(not pcall(guest.terraDraw, guest.terra, guest.byBody[2], true) and guestData[attackKey] == old)
hostSave.SetSession(contractKey, nil)
for _, body in ipairs(host.byBody) do body:GetData()[attackKey] = nil end
transfer()
assert(next(guestSave.GetSession(contractKey, {})) == nil and guestSave.GetBatch("Session")[contractKey] == nil)
assert(guest.terraDraw(guest.terra, guest.byBody[2]) == nil and guestData[attackKey] == old)
local function setHost()
    host.book:SetGlobalField({ [2] = false, [9] = { Right = "Spring" } }, "Choices")
    host.book:SetPlayerField(host.byBody[2], { [0] = 7, [3] = false }, "Finished")
    host.stone:SetUsedTimes(7)
    hostAddon:SetGlobalField(false, "RAINBOW_CARD", "HasEffect")
    hostSave.SetSession("Mostima_DelayQueue", { ["1"] = { { delay = 3 } }, ["0"] = { { delay = 4 } } })
    hostSave.SetSession("PlayerStatsData", { ["11"] = { dmg = 2 }, ["13"] = { luck = 4 } })
    for i, player in ipairs(host.byBody) do
        host.terra.StatsManager.PersistentIntelligence(player, i * 3, false)
        hostAddon:SetPlayerField(player, -i, "SatoriB", "Addiction")
        host.fury:SetEffectTimeout(player, i * 9)
    end
    for _, key in pairs(resourceHost.Type) do resourceHost.Set(key, 1) end
end
guestAddon:SetGlobalField(-9, "A_SMALL_STONE", "Times")
guestAddon:SetPlayerField(guest.byBody[2], 72, "SatoriB", "Addiction")
setHost()
local writes, events = guest.saveWrites(), guest.resourceEvents()
transfer()
transfer()
assert(guest.stone:GetUsedTimes() == 7)
assert(guest.book:GetGlobalField("Choices", 2) == false)
assert(guest.book:GetGlobalField("Choices", 9, "Right") == "Spring")
local detached = guest.book:GetData(guest.byBody[2]).Finished
detached[0] = 99
assert(guest.book:GetPlayerField(guest.byBody[2], "Finished", 0) == 7)
assert(guest.book:GetPlayerField(guest.byBody[2], "Finished", 3) == false)
host.book:SetGlobalField({ bad = function() end }, "Native")
guestAddon:SetGlobalField(41, "EMPTY_BOOK", "Local")
transfer()
assert(guest.book:GetGlobalField("Local") == 41)
host.book:SetGlobalField(nil, "Native")
transfer()
assert(guest.book:GetGlobalField("Local") == nil)
assert(guestAddon.ModComponents.ModPart:New("Rainbow", "RAINBOW_CARD"):GetGlobalField("HasEffect") == false)
assert(guest.saveConfig.GetGlobalData().A_SMALL_STONE.Times == -9)
assert(guest.saveConfig.GetPlayerData(guest.byBody[2]).SatoriB.Addiction == 72)
for i, player in ipairs(guest.byBody) do
    assert(guest.terra.StatsManager.GetPersistentIntelligence(player) == i * 3)
    assert(guest.fury:GetEffectTimeout(player) == i * 9)
    assert(guest.satori:GetData(player, false).Addiction == -i)
    guest.satori:GetData(player, true).Addiction = 87
    assert(guest.satori:GetPlayerField(player, "Addiction") == -i)
end
assert(guest.terra.Characters.Mostima.GetDelayCounts(guest.byBody[1])[3] == 1)
assert(guest.terra.Characters.Mostima.GetDelayCounts(guest.byBody[2])[4] == 1)
assert(guestSave.GetSession("PlayerStatsData")["83"].luck == 4)
for _, key in pairs(resourceGuest.Type) do
    resourceGuest.Add(key, 8)
    assert(resourceGuest.Get(key) == 1)
end
assert(guest.hud.Miracle.GetValue(guest.byBody[2]) == 1)
guest.byBody[3].rngSeed = 333
assert(guestSave.GetSession("PlayerStatsData")["333"].luck == 4)
assert(guestSave.GetSession("PlayerStatsData")["83"] == nil)
assert(guest.saveWrites() == writes and guest.resourceEvents() == events)
guest.stone:SetUsedTimes(100)
assert(guest.stone:GetUsedTimes() == 7)
guestSave.SetSession("ATJ_PlayerIntelligence", {})
assert(next(guestSave.GetBatch("Session").ATJ_PlayerIntelligence or {}) == nil)
guestSave.SetSession("Unrelated", 51)
assert(guestSave.GetSession("Unrelated") == 51)

host.hourglass("MC_POST_GLOWING_HOURGLASS_SAVE")
resourceHost.Set("Miracle", 16)
transfer()
assert(guest.hud.Miracle.GetValue(guest.byBody[2]) == 16)
host.hourglass("MC_POST_GLOWING_HOURGLASS_LOAD")
host.epoch, guest.epoch = 2, 2
hostSave.SetSession("Mostima_DelayQueue", nil)
hostSave.SetSession("ATJ_PlayerIntelligence", nil)
hostAddon:SetGlobalField(nil, "A_SMALL_STONE")
hostAddon:SetPlayerField(host.byBody[2], nil, "SatoriB")
transfer()
assert(guest.hud.Miracle.GetValue(guest.byBody[2]) == 1)
assert(guest.stone:GetUsedTimes() == 0)
assert(guest.terra.Characters.Mostima.GetDelayCounts(guest.byBody[1])[3] == 0)
assert(guest.terra.StatsManager.GetPersistentIntelligence(guest.byBody[2]) == 0)
assert(guest.satori:GetData(guest.byBody[2], false) == nil)
guest.api:SetAdapterEnabled("isaac-mods.reverie", false)
guest.api:SetAdapterEnabled("isaac-mods.terra", false)
checkBeggars(guest, true)
checkSwordRemoval(guest, true)
assert(guest.stone:GetUsedTimes() == -9 and guest.satori:GetPlayerField(guest.byBody[2], "Addiction") == 72)
assert(resourceGuest.Get("Arcane") == 0)
guest.api:SetAdapterEnabled("isaac-mods.reverie", true)
guest.api:SetAdapterEnabled("isaac-mods.terra", true)
checkBeggars(guest, false)
checkSwordRemoval(guest, false)
transfer()
assert(guest.stone:GetUsedTimes() == 0 and resourceGuest.Get("Arcane") == 1)
guest.active, guest.networked = 0, 0
checkBeggars(guest, true)
checkSwordRemoval(guest, true)
assert(guest.stone:GetUsedTimes() == -9)
resourceGuest.Set("Arcane", 5)
assert(resourceGuest.Get("Arcane") == 5 and guest.resourceEvents() == events + 1)
for _, mod in ipairs({ "isaac_lan_terra", "isaac_lan_reverie" }) do
    local function startWith(api)
        local env = setmetatable({ IsaacLAN = api, RegisterMod = function() return {} end }, { __index = _G })
        assert(loadfile("mods/" .. mod .. "/main.lua", "t", env))()
    end
    startWith(nil)
    local closed = false
    startWith({ Attach = function() return { Close = function() closed = true end } end,
        RegisterAdapter = function() error("old LAN registered an unusable adapter") end })
    assert(closed)
end
print("PASS large mod adapters: upstream accessors, LAN codec, three bodies, resets, save isolation and solo")
