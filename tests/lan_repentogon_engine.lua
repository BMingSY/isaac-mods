-- Run with isaac-lan/tools/run_network_engine.py, an original J835 game,
-- REPENTOGON 1.0.12e and the installed target mods on both peers.
local cfg, native, previous = _IsaacLanTest, _IsaacLan, _IsaacLanFrame
local phases = native.net_phases()
local joined, chosen, started, done = false, false, false, false
local stage, origin, destination = 0, nil, nil
local saw, marker, plum = {}, nil, nil
local lastReport = 0
local delayedSeed, remoteBossSeed, aidsSeed = 1345683, 1345684, 1345685
local queuedFly, remotePlum = false, nil
local pinkySeed = 1345686
local groups = {
    { "mattpack", "MattPack" }, { "repentance-plus-mod", "RepentancePlusMod" },
    { "progress-icon", "UniqueProgressBarIcon" }, { "bael", "BaelMOD" }, { "ambush-indicators", "AmbushSpawnIndicators" },
    { "last-judgement", "LastJudgement" }, { "reverie-mgo", "ReverieMGO" },
}

local function installed()
    local actual, count = {}, 0
    for _, row in ipairs(IsaacLAN:GetAdapters()) do actual[row.id] = row end
    for _, group in ipairs(groups) do
        if _G[group[2]] then
            local row = assert(actual["isaac-mods.rgon." .. group[1]], group[1] .. " missing")
            assert(row.state == "active", group[1] .. " " .. row.state .. " " .. row.reason)
            count = count + 1
        end
    end
    assert(count >= 1 and REPENTOGON and not REPENTANCE_PLUS, "wrong game or empty test group")
end

local function checkTransitionIcons()
    local icon = UniqueProgressBarIcon
    if not icon then return end
    icon:LoadIsaacIcons()
    local settings = assert(icon.SaveManager.GetSettingsSave())
    local saved = settings["DisplayCo-opPlayers"]
    local bodies, expected = {}, nil
    for _, actor in ipairs(native.api_actors()) do
        if actor.owner == (cfg.host and 1 or 2) then expected = GetPtrHash(Isaac.GetPlayer(actor.index)) end
    end
    local function created(_, _, player) bodies[#bodies + 1] = GetPtrHash(player) end
    local event = icon.Callbacks.POST_CREATE_ICON
    icon:AddCallback(event, created)
    local ok, reason = pcall(function()
        settings["DisplayCo-opPlayers"] = true
        icon:LoadIsaacIcons()
        assert(#bodies == 2, "team transition icons: " .. #bodies)
        bodies = {}
        settings["DisplayCo-opPlayers"] = false
        icon:LoadIsaacIcons()
        assert(#bodies == 1 and bodies[1] == expected, "local transition icon: " .. #bodies)
    end)
    settings["DisplayCo-opPlayers"] = saved
    icon:RemoveCallback(event, created)
    assert(ok, reason)
    Isaac.DebugString("RGON transition icons confirmed with both co-op settings")
end

local function observe()
    if RepentancePlusMod then
        -- Called from the workshop mod's real OnGameRender, inside its HUD scope.
        local getOther = CustomHealthAPI.Helper.GetCurrentOtherHealthForRendering
        CustomHealthAPI.Helper.GetCurrentOtherHealthForRendering = function(player, ...)
            local health = player:GetData().CustomHealthAPISavedata
            if health and health.Overlays then
                local index = GetPtrHash(player)
                saw.heartOverlays = saw.heartOverlays or {}
                saw.heartOverlays[index] = health.Overlays.HEART_EMPTY
            end
            return getOther(player, ...)
        end
        local original = RepentancePlusMod.vaultOfHavocPostRender
        RepentancePlusMod.vaultOfHavocPostRender = function(self, player, ...)
            local vault = RPCustomData.Data.Items.VAULT_OF_HAVOC
            saw.vault = #vault.enemyList
            saw.cooldown = player:GetData().magicPenCooldown
            return original(self, player, ...)
        end
    end
    if MattPack then
        local original = MattPack.isNormalRender
        MattPack.isNormalRender = function(...)
            for i = 0, Game():GetNumPlayers() - 1 do
                local v = Isaac.GetPlayer(i):GetData().tech5090Percent
                if v and v >= 1 then saw.tech = v end
            end
            return original(...)
        end
    end
end

local function setHost(second)
    if BaelMOD then
        local save = BaelMOD.GetSaveData()
        save.persistentPlayerData = save.persistentPlayerData or {}
        local data = BaelMOD.GetPData()
        data.PrideValue, data.PrideCulling = second and 72 or 51, 90
        data.PurpleMask = data.PurpleMask or {}
        for _, actor in ipairs(native.api_actors()) do
            local p = Isaac.GetPlayer(actor.index)
            data.CatPact = data.CatPact or {}
            data.CatPact[BaelMOD.GetID(p)] = actor.owner + (second and 4 or 1)
            data.PurpleMask[BaelMOD.GetID(p)] = (second and 9 or 5) * actor.owner
        end
    end
    if RepentancePlusMod then
        local vault = assert(RPCustomData.Data.Items.VAULT_OF_HAVOC)
        vault.enemyList = {}
        for i = 1, second and 3 or 7 do vault.enemyList[i] = { Type = 10, Variant = 0, SubType = 0 } end
    end
    for _, actor in ipairs(native.api_actors()) do
        local p = Isaac.GetPlayer(actor.index)
        if RepentancePlusMod then p:GetData().magicPenCooldown = actor.owner * (second and 23 or 11) end
        if ReverieMGO then
            local items = ReverieMGO.Collectibles
            local battery = ReverieMGO:GetPlayerData(p)
            battery.CucumberBattery = { charge = actor.owner * (second and 17 or 13), textTimeout = 80, lastCharges = {} }
            items.Megrez:SetMegrezBookCharge(p, actor.owner * (second and 7 or 4))
            items.SaigyouAyakashi:SetPlayerField(p, actor.owner * (second and 12 or 8), "CherryPoint")
        end
        if MattPack and actor.owner == 2 and not p:HasCollectible(MattPack.Items.Tech5090) then
            p:AddCollectible(MattPack.Items.Tech5090, 0, true)
        end
    end
    if AmbushSpawnIndicators and not second then
        local p = Isaac.GetPlayer(0)
        marker = AmbushSpawnIndicators:CreateMarker(p, Game():GetRoom():GetCenterPos())
        marker.Timeout = 400
        marker.SpriteScale = Vector(1.75, 1.75)
    end
    if LastJudgement and not second then
        local t = LastJudgement.ENT.MamaPlum
        local p = Isaac.GetPlayer(0)
        plum = Game():Spawn(t.ID, t.Var, Game():GetRoom():FindFreePickupSpawnPosition(p.Position), Vector.Zero, nil, 0, 1345682)
        assert(plum and plum:ToNPC())
    end
end

local function guestMatches(second)
    if BaelMOD then
        local data = BaelMOD.GetPData()
        if not data or data.PrideValue ~= (second and 72 or 51) then return false end
        data.PrideValue = 666
        assert(BaelMOD.GetPData().PrideValue ~= 666)
        for _, actor in ipairs(native.api_actors()) do
            local p = Isaac.GetPlayer(actor.index)
            if not data.CatPact or data.CatPact[BaelMOD.GetID(p)] ~= actor.owner + (second and 4 or 1) then return false end
            if data.PurpleMask[BaelMOD.GetID(p)] ~= (second and 9 or 5) * actor.owner then return false end
        end
    end
    if RepentancePlusMod then
        if saw.vault ~= (second and 3 or 7) or not saw.cooldown or math.abs(saw.cooldown - (second and 46 or 22)) > 1 then return false end
        assert(#RPCustomData.Data.Items.VAULT_OF_HAVOC.enemyList ~= saw.vault, "guest HUD leaked into save")
        for _, actor in ipairs(native.api_actors()) do
            if actor.owner == 2 then
                local p = Isaac.GetPlayer(actor.index)
                local expected = second and 2 or 1
                if not saw.heartOverlays or saw.heartOverlays[GetPtrHash(p)] ~= expected then return false end
                local data = p:GetData().CustomHealthAPISavedata
                assert(not data or (data.Overlays.HEART_EMPTY or 0) == 0, "health display leaked into guest data")
            end
        end
    end
    if MattPack and (not saw.tech or math.abs(saw.tech - (second and 1.8 or 1.3)) > .09) then return false end
    if ReverieMGO then
        for _, actor in ipairs(native.api_actors()) do
            local p = Isaac.GetPlayer(actor.index)
            local items = ReverieMGO.Collectibles
            local charge = items.CucumberBattery:GetCucumberCharge(p)
            if charge ~= actor.owner * (second and 17 or 13) then return false end
            local battery = ReverieMGO:GetPlayerData(p).CucumberBattery
            battery.charge = 999
            if items.CucumberBattery:GetCucumberCharge(p) ~= charge then error("battery read aliases host state") end
            if items.Megrez:GetMegrezBookCharge(p) ~= (second and 7 or 4) * actor.owner
                or items.SaigyouAyakashi:GetPlayerField(p, "CherryPoint") ~= (second and 12 or 8) * actor.owner then return false end
        end
    end
    if AmbushSpawnIndicators or LastJudgement then
        local foundMarker, foundPlum, remoteBurst, delayed = false, false, false, 0
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            if AmbushSpawnIndicators and e.Type == EntityType.ENTITY_EFFECT and e.Variant == EffectVariant.TARGET
                and e:GetSprite():GetFilename():lower():find("ambush_marker", 1, true) then
                local visible = 0
                for _, name in ipairs({ "small", "default", "big" }) do
                    if e:GetSprite():GetLayer(name):IsVisible() then visible = visible + 1 end
                end
                foundMarker = visible == 1 and math.abs(e.SpriteScale.X - 1.75) < .03
            end
            if e.Type == EntityType.ENTITY_FLY and e.InitSeed == delayedSeed then delayed = delayed + 1 end
            if LastJudgement and e.InitSeed == aidsSeed and e.Type == LastJudgement.ENT.Aids.ID then
                local data = LastJudgement:GetEntityData(e)
                if data.AidsBleedDeath or data.BloodExploded then saw.aidsDeath = true end
            end
            if LastJudgement and e.Type == LastJudgement.ENT.MamaPlum.ID and e.Variant == LastJudgement.ENT.MamaPlum.Var then
                if e.InitSeed == remoteBossSeed then
                    remoteBurst = LastJudgement:GetEntityData(e).SackBursted == true
                elseif e.InitSeed == 1345682 then
                    foundPlum = (LastJudgement:GetEntityData(e).SpareTime or 0) >= 75
                end
            end
        end
        if second and AmbushSpawnIndicators and delayed ~= 1 then return false end
        if remoteBurst then saw.remoteBurst = true end
        if second and LastJudgement and not (saw.remoteBurst and saw.aidsDeath) then return false end
        if AmbushSpawnIndicators and foundMarker == second or LastJudgement and foundPlum == second then return false end
    end
    return true
end

function _IsaacLanFrame()
    local s = previous()
    assert(s.phase ~= phases.failed, s.error)
    if not joined and s.scene == 1 then
        joined = true
        _IsaacLanCommand(cfg.host and "host" or "join", cfg.host and cfg.port or "127.0.0.1:" .. cfg.port)
        Isaac.DebugString("LAN_NETWORK MENU_READY")
    end
    if not chosen and s.phase == phases.lobby then chosen = true; _IsaacLanCommand("choose", "0:1") end
    if cfg.host and not started and s.players == 2 and s.ready0 == 1 and s.ready1 == 1 then
        started = true
        _IsaacLanCommand("start", "N024KHNP:0:0:0:0:0")
    end
    if done or not s.prepared or s.connected ~= 3 or s.verified < 15 then return s end
    if stage == 0 then
        installed()
        origin = native.rooms_positions()["0"].index
        if cfg.host then
            setHost(false)
            if AmbushSpawnIndicators or LastJudgement then
                Isaac.AddCallback({ Name = "Remote room test" }, ModCallbacks.MC_POST_PEFFECT_UPDATE, function(_, player)
                    if stage ~= 2 or Game():GetLevel():GetCurrentRoomIndex() ~= destination then return end
                    local room = Game():GetRoom()
                    if AmbushSpawnIndicators and not queuedFly then
                        queuedFly = true
                        Game():Spawn(EntityType.ENTITY_FLY, 0, room:GetCenterPos(), Vector.Zero, nil, 0, delayedSeed)
                        assert(AmbushSpawnIndicators:QueueWaveSpawns(), "real remote-room spawn did not enter queue")
                    elseif AmbushSpawnIndicators and not saw.delayedRespawn then
                        for _, ent in ipairs(Isaac.GetRoomEntities()) do
                            if ent.Type == EntityType.ENTITY_FLY and ent.InitSeed == delayedSeed
                                and ent:GetData().DelayedSpawn then
                                saw.delayedRespawn = true
                                break
                            end
                        end
                    end
                    if LastJudgement and not remotePlum then
                        local t = LastJudgement.ENT.MamaPlum
                        remotePlum = Game():Spawn(t.ID, t.Var, room:GetCenterPos() + Vector(65, 0), Vector.Zero, nil, 0, remoteBossSeed):ToNPC()
                        remotePlum.State = 18
                        remotePlum:GetSprite():Play("Death", true)
                        local aids = LastJudgement.ENT.Aids
                        local other = Game():Spawn(aids.ID, aids.Var, room:GetCenterPos() - Vector(65, 0), Vector.Zero, nil, 0, aidsSeed):ToNPC()
                        other:Update()
                        other.State = NpcState.STATE_UNIQUE_DEATH
                        LastJudgement:GetEntityData(other).State = "Death"
                        other:GetSprite():Play("Death", true)
                        local kind = LastJudgement.ENT.Pinky
                        local pinky = Game():Spawn(kind.ID, kind.Var, room:GetCenterPos() + Vector(0,60), Vector.Zero, nil, 0, pinkySeed):ToNPC()
                        pinky:Update()
                        local state = LastJudgement:GetEntityData(pinky)
                        state.RollBounceHeight, state.RollBounceSpeed = -3, 2
                    elseif LastJudgement then
                        for _, entity in ipairs(Isaac.GetRoomEntities()) do
                            if entity.InitSeed == pinkySeed and entity:ToNPC() then
                                local state = LastJudgement:GetEntityData(entity)
                                if state.RollBounceHeight == 0 and not state.RollBounceSpeed then saw.pinkyBounce = true end
                            elseif entity.InitSeed == aidsSeed and entity:ToNPC() then
                                local npc = entity:ToNPC()
                                local data, sprite = LastJudgement:GetEntityData(npc), npc:GetSprite()
                                if data.AidsBleedDeath and not saw.aidsDeath then
                                    saw.aidsDeath = true
                                    Isaac.DebugString("RGON host observed remote AIDS death event at frame " .. sprite:GetFrame())
                                end
                            elseif entity.InitSeed == remoteBossSeed and entity:ToNPC() then
                                local npc = entity:ToNPC()
                                local data, sprite = LastJudgement:GetEntityData(npc), npc:GetSprite()
                                if data.SackBursted and not saw.remoteBurst then
                                    saw.remoteBurst = true
                                    Isaac.DebugString("RGON host observed remote Mama Plum burst at frame " .. sprite:GetFrame())
                                end
                            end
                        end
                    end
                end)
            end
        else observe() end
        checkTransitionIcons()
        stage = 1
    end
    if cfg.host then
        if plum and plum:Exists() then LastJudgement:GetEntityData(plum).SpareTime = 75 end
        for _, actor in ipairs(native.api_actors()) do
            local data = Isaac.GetPlayer(actor.index):GetData()
            if MattPack and actor.owner == 2 then data.tech5090Percent = stage == 1 and 1.3 or 1.8 end
            if RepentancePlusMod then
                data.magicPenCooldown = actor.owner * (stage == 1 and 11 or 23)
                local health = data.CustomHealthAPISavedata
                if health and health.Overlays then health.Overlays.HEART_EMPTY = actor.owner == 2 and (stage == 1 and 1 or 2) or nil end
            end
        end
        if stage == 1 and s.verified >= 140 then
            local rooms = Game():GetLevel():GetRooms()
            for i = 0, rooms.Size - 1 do
                local r = rooms:Get(i)
                if r.Data and r.Data.Type == RoomType.ROOM_DEFAULT and r.SafeGridIndex ~= origin then
                    destination = r.SafeGridIndex
                    break
                end
            end
            assert(destination and native.rooms_move(1, destination, 0, -1))
            setHost(true)
            stage = 2
        end
        -- The host can subsequently enter the guest's room. While the peers are
        -- apart, check the original host room even after the queued fly respawns.
        if queuedFly and native.rooms_positions()["0"].index == origin
            and Game():GetLevel():GetCurrentRoomIndex() == origin then
            for _, ent in ipairs(Isaac.GetRoomEntities()) do
                assert(ent.Type ~= EntityType.ENTITY_FLY or ent.InitSeed ~= delayedSeed,
                    "distant player's delayed enemy spawned in the host room")
            end
            if saw.delayedRespawn then saw.isolatedRespawn = true end
        end
        done = stage == 2 and s.verified >= 330 and (not AmbushSpawnIndicators or saw.isolatedRespawn)
            and (not LastJudgement or (saw.remoteBurst and saw.aidsDeath and saw.pinkyBounce))
    elseif stage == 1 and guestMatches(false) then
        stage = 2
        Isaac.DebugString("RGON original reads matched before split")
    elseif stage == 2 and native.rooms_positions()["1"].index ~= origin and guestMatches(true) then
        done = true
    end
    if not cfg.host and not done and s.verified >= lastReport + 55 then
        lastReport = s.verified
        local bael = BaelMOD and BaelMOD.GetPData()
        local detail = {}
        for _, actor in ipairs(native.api_actors()) do
            local p = Isaac.GetPlayer(actor.index)
            detail[#detail+1] = tostring(bael and bael.PurpleMask and bael.PurpleMask[BaelMOD.GetID(p)])
                .. "/" .. tostring(ReverieMGO and ReverieMGO.Collectibles.Megrez:GetMegrezBookCharge(p))
        end
        local entities = {}
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            if LastJudgement and e.Type == LastJudgement.ENT.MamaPlum.ID then
                entities[#entities+1] = e.InitSeed .. ":" .. tostring(LastJudgement:GetEntityData(e).SpareTime)
                    .. "/" .. tostring(LastJudgement:GetEntityData(e).SackBursted) .. "/" .. e:GetSprite():GetAnimation()
            elseif LastJudgement and e.InitSeed == aidsSeed and e:ToNPC() then
                local d = LastJudgement:GetEntityData(e)
                entities[#entities+1] = e.InitSeed .. ":" .. tostring(d.State) .. "/" .. tostring(d.AidsBleedDeath)
                    .. "/" .. e:GetSprite():GetAnimation() .. "/" .. e:GetSprite():GetFrame()
            elseif AmbushSpawnIndicators and e.Type == EntityType.ENTITY_EFFECT and e.Variant == EffectVariant.TARGET then
                entities[#entities+1] = e.InitSeed .. ":" .. e:GetSprite():GetFilename()
            end
        end
        Isaac.DebugString("RGON observations t=" .. s.verified .. " stage=" .. stage
            .. " pride=" .. tostring(bael and bael.PrideValue) .. " vault=" .. tostring(saw.vault)
            .. " cooldown=" .. tostring(saw.cooldown) .. " tech=" .. tostring(saw.tech)
            .. " bodies=" .. table.concat(detail, ",") .. " entities=" .. table.concat(entities,","))
    end
    if done then Isaac.DebugString("LAN_NETWORK RGON STATES PASS " .. _VERSION) end
    return s
end
