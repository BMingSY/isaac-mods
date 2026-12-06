-- Scenario for isaac-lan/tools/run_network_engine.py with the two Workshop
-- originals, CuerLib and the two adapters installed on both peers.
local config, native = assert(_IsaacLanTest), assert(_IsaacLan)
local phases = native.net_phases()
local previousFrame = _IsaacLanFrame
local joined, chosen, started, finished = false, false, false, false
local stage, sawInitial = 0, false
local destination, horseFrame

local function assertActive(id)
    for _, adapter in ipairs(IsaacLAN:GetAdapters()) do
        if adapter.id == id then
            assert(adapter.state == "active", id .. " " .. adapter.state .. " " .. adapter.reason)
            return
        end
    end
    error("Adapter not registered: " .. id)
end

local function writeHost(second)
    local addon = Reverie.CuerLibAddon
    local stone = Reverie.Cards.ASmallStone
    if second then
        addon:SetGlobalField(nil, "A_SMALL_STONE")
    else
        stone:SetUsedTimes(36)
        Isaac.GetPlayer(0):UseCard(stone.ID, UseFlag.USE_NOANIM)
        assert(stone:GetUsedTimes() == 37, "the actual card use must advance the counter")
    end
    local intelligence, queue = {}, {}
    for _, actor in ipairs(native.api_actors()) do
        local player = Isaac.GetPlayer(actor.index)
        local n = actor.owner * (second and 17 or 11)
        Reverie.Players.SatoriB:GetPlayerData(player, true).Addiction = -n
        Reverie.Players.Eika:SetPlayerField(player, n + 1, "ThrowIndex")
        intelligence[tostring(player:GetCollectibleRNG(1):GetSeed())] = n
        queue[tostring(actor.index)] = { { id = 1, delay = actor.owner, active = false } }
    end
    if REPENTOGON then
        if not second then
            local key = ATJ.ExtraResources.Type.HighCapacityUrsusBattery
            ATJ.ExtraResources.Set(key, 0)
            Isaac.GetPlayer(0):AddCollectible(Isaac.GetItemIdByName("High Capacity Ursus Battery"), 0, true)
            assert(ATJ.ExtraResources.Get(key) == 10, "the original collectible callback must grant ten stacks")
        end
        ATJ.ExtraResources.Set("Arcane", second and 3 or 2)
        ATJ.SaveManager.SetSession("ATJ_PlayerIntelligence", intelligence)
        ATJ.SaveManager.SetSession("Mostima_DelayQueue", second and {} or queue)
    end
end

local function checkGuest(second)
    local stone = Reverie.Cards.ASmallStone
    local wanted = second and 0 or 37
    if stone:GetUsedTimes() ~= wanted then return false end
    if not horseFrame or math.abs(horseFrame - (second and 45 or 19)) > 3 then return false end
    for _, actor in ipairs(native.api_actors()) do
        local player = Isaac.GetPlayer(actor.index)
        local n = actor.owner * (second and 17 or 11)
        if Reverie.Players.SatoriB:GetAddiction(player) ~= -n
            or Reverie.Players.Eika:GetPlayerField(player, "ThrowIndex") ~= n + 1 then return false end
        if REPENTOGON then
            local count = ATJ.Characters.Mostima.GetDelayCounts(player)[actor.owner]
            if count ~= (second and 0 or 1) or ATJ.StatsManager.GetPersistentIntelligence(player) ~= n then
                return false
            end
        end
    end
    if REPENTOGON then
        local resources = ATJ.ExtraResources
        if resources.Get("Arcane") ~= (second and 3 or 2) then return false end
        if resources.Get(resources.Type.HighCapacityUrsusBattery) ~= 10 then return false end
        resources.Add("Arcane", 19)
        assert(resources.Get("Arcane") == (second and 3 or 2))
    end
    stone:SetUsedTimes(999)
    assert(stone:GetUsedTimes() == wanted)
    assert(Reverie.CuerLibAddon:GetGlobalField("A_SMALL_STONE", "Times") ~= 37)
    return true
end

function _IsaacLanFrame()
    local status = previousFrame()
    assert(status.phase ~= phases.failed, status.error)
    if not joined and status.scene == 1 then
        joined = true
        _IsaacLanCommand(config.host and "host" or "join", config.host and config.port or "127.0.0.1:" .. config.port)
        Isaac.DebugString("LAN_NETWORK MENU_READY")
    end
    if not chosen and status.phase == phases.lobby then
        chosen = true
        _IsaacLanCommand("choose", "0:1")
    end
    if config.host and not started and status.players == 2 and status.ready0 == 1 and status.ready1 == 1 then
        started = true
        _IsaacLanCommand("start", "N024KHNP:0:0:0:0:0")
    end
    if finished or not status.prepared or status.connected ~= 3 or status.verified < 15 then return status end
    if stage == 0 then
        assertActive("isaac-mods.reverie")
        if REPENTOGON then assertActive("isaac-mods.terra") end
        stage = 1
        Options.ChargeBars = true
        local horse = Reverie.Collectibles.BrutalHorseshoe
        if config.host then
            local p = Isaac.GetPlayer(1)
            p:AddCollectible(horse.Item, 0, true)
            -- Let the upstream component allocate its full combat record and sprite.
            horse:StartDash(p, Vector(1, 0))
            local data = horse:GetTempData(p, false)
            data.DashTimeout = -1
            writeHost(false)
        else
            local original = CuerLib.Screen.GetEntityOffsetedRenderPosition
            CuerLib.Screen.GetEntityOffsetedRenderPosition = function(player, offset, extra, ...)
                if extra and extra.X == -24 and extra.Y == 0 then
                    local data = horse:GetTempData(player, false)
                    if data and data.ChargeBarSprite:GetAnimation() == "Charging" then
                        horseFrame = data.ChargeBarSprite:GetFrame()
                    end
                end
                return original(player, offset, extra, ...)
            end
        end
    end
    if config.host then
        local p = Isaac.GetPlayer(1)
        local data = Reverie.Collectibles.BrutalHorseshoe:GetTempData(p, false)
        if data then
            data.ChargeUp = stage == 1 and 22 or 54
            data.ChargeBarSprite:SetFrame("Charging", stage == 1 and 19 or 45)
        end
        if stage == 1 and status.verified >= 125 then
            local origin = native.rooms_positions()["0"].index
            local rooms = Game():GetLevel():GetRooms()
            for index = 0, rooms.Size - 1 do
                local room = rooms:Get(index)
                if room.Data and room.Data.Type == RoomType.ROOM_DEFAULT and room.SafeGridIndex ~= origin then
                    destination = room.SafeGridIndex
                    break
                end
            end
            assert(destination and native.rooms_move(1, destination, 0, -1))
            writeHost(true)
            stage = 2
        end
        finished = stage == 2 and status.verified >= 180 and native.rooms_positions()["1"].index == destination
    elseif not sawInitial then
        sawInitial = checkGuest(false)
    else
        local rooms = native.rooms_positions()
        finished = rooms["0"].index ~= rooms["1"].index and checkGuest(true)
    end
    if finished then
        Isaac.DebugString("LAN_NETWORK LARGE MODS PASS Reverie" .. (REPENTOGON and " Terra" or "") .. " " .. _VERSION)
    end
    return status
end
