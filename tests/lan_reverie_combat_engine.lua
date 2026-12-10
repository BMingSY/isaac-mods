-- Run with CuerLib, Reverie and the base Reverie adapter on both peers.
local cfg, net, previous = _IsaacLanTest, _IsaacLan, _IsaacLanFrame
local phases = net.net_phases()
local joined, chosen, started, equipped, moved, finished
local tick, seen = 0, {}
local pad = { left = 0x4000, down = 0x1000, right = 0x2000, up = 0x8000 }
local shots = {
    { start = 35, release = 105, button = pad.left, x = -1, y = 0 },
    { start = 155, release = 240, button = pad.down, x = 0, y = 1 },
    { start = 345, release = 435, button = pad.right, x = 1, y = 0 },
}

local function checkDirection(vector, sample)
    return vector.X * sample.x + vector.Y * sample.y > 0.9
end

local function observeCombat()
    local eika, eye = Reverie.Players.Eika, Reverie.Familiars.PsycheEye
    if cfg.host then
        local attack = eika.ThrowRockAttack
        function eika:ThrowRockAttack(player, rock, direction, ...)
            for i, sample in ipairs(shots) do
                if tick >= sample.release - 3 and tick <= sample.release + 22 then
                    assert(checkDirection(direction, sample), "Eika threw in the other player's direction")
                    seen[i] = true
                    return attack(self, player, rock, direction, ...)
                end
            end
            error("Eika threw without a release from her owner at tick " .. tick)
        end
        local guest = Isaac.GetPlayer(1)
        guest:AddCollectible(Reverie.Collectibles.PsycheEye.Item, 0, true)
        guest:SetMinDamageCooldown(1000)
    end
    local position = CuerLib.Screen.GetEntityOffsetedRenderPosition
    CuerLib.Screen.GetEntityOffsetedRenderPosition = function(entity, ...)
        if entity.Type == EntityType.ENTITY_FAMILIAR and entity.Variant == eye.Variant then
            local familiar = entity:ToFamiliar()
            local data = eye.GetFamiliarTempData(familiar, false)
            local bar = data and data.ChargeBarSprite
            if bar and bar:GetAnimation() == "Charging" and bar:GetFrame() > 10 then
                local satori = familiar.Player:GetPlayerType() == Reverie.Players.Satori.Type
                if tick >= 105 and tick < 155 and satori then seen.satori = true end
                if tick >= 55 and tick < 95 and not satori then seen.guestEye = true end
                if tick >= 375 and tick < 417 and not satori then seen.splitEye = true end
                assert(not (tick >= 275 and tick < 290), "stale charge bar after release")
            end
        end
        return position(entity, ...)
    end
end

local function moveGuest()
    local origin = net.rooms_positions()["0"].index
    local rooms = Game():GetLevel():GetRooms()
    for i = 0, rooms.Size - 1 do
        local room = rooms:Get(i)
        if room.Data and room.Data.Type == RoomType.ROOM_DEFAULT and room.SafeGridIndex ~= origin then
            assert(net.rooms_move(1, room.SafeGridIndex, 0, -1))
            return
        end
    end
    error("No room for the separated guest")
end

function _IsaacLanFrame(...)
    local status = previous(...)
    assert(status.phase ~= phases.failed, status.error)
    if not joined and status.scene == 1 then
        joined = true
        _IsaacLanCommand(cfg.host and "host" or "join", cfg.host and cfg.port or "127.0.0.1:" .. cfg.port)
        Isaac.DebugString("LAN_NETWORK MENU_READY")
    end
    if not chosen and status.phase == phases.lobby then
        chosen = true
        local character = cfg.host and Reverie.Players.Satori or Reverie.Players.Eika
        _IsaacLanCommand("choose", character.Type .. ":1")
    end
    if cfg.host and not started and status.phase == phases.lobby and status.ready0 == 1 and status.ready1 == 1 then
        started = true
        _IsaacLanCommand("start", ("N024KHNP:0:%d:%d:0:0"):format(Reverie.Players.Satori.Type, Reverie.Players.Eika.Type))
    end
    if finished or not status.prepared or status.connected ~= 3 or not net.rooms_ready() then return status end
    tick = status.verified
    if not equipped and tick >= 12 then
        equipped = true
        Options.ChargeBars = true
        observeCombat()
    end
    local buttons = 0
    if cfg.host then
        if tick >= 90 and tick < 165 or tick >= 215 and tick < 260 then
            buttons = pad.up
        end
        if tick >= 135 and tick < 148 then
            local stack = Reverie.Players.Eika:GetStackingRocks(Isaac.GetPlayer(1))
            assert(not stack or #stack == 0, "host fire stacked rocks for the idle guest")
        end
        if not moved and tick >= 295 then
            moved = true
            moveGuest()
        end
    else
        for i, sample in ipairs(shots) do
            if tick >= sample.start and tick < sample.release then buttons = sample.button end
            if tick >= sample.release - 3 and tick <= sample.release + 25 then
                for _, rock in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR, TearVariant.ROCK)) do
                    if checkDirection(rock.Velocity, sample) then seen[i] = true end
                end
            end
        end
    end
    net.test_gamepad(buttons)
    if tick >= 470 then
        local rooms = net.rooms_positions()
        assert(rooms["0"].index ~= rooms["1"].index, "guest did not reach a separate room")
        for i in ipairs(shots) do assert(seen[i], "missing released rock " .. i) end
        assert(seen.satori and seen.guestEye and (cfg.host or seen.splitEye), "missing Psychic Eye charge on screen")
        finished = true
        Isaac.DebugString("LAN_NETWORK REVERIE COMBAT PASS")
    end
    return status
end
