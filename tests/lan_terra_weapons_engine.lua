-- Real J835 + Terra: a guest holds and releases fire after moving away from the host.
local cfg, net, previous = _IsaacLanTest, _IsaacLan, _IsaacLanFrame
local phases, seen = net.net_phases(), {}
local joined, chosen, started, equipped, moved, finished, guestType
local chargeKey, barKey = "ATJ_AegirsWaves_ChargeFrames", "ATJ_AegirsWaves_ChargeBar"
local milkKey = "ATJ_LemuelChocolateMilkGunChargeBar"

local function sample(_, ent)
    local bar = ent:GetData()[barKey]
    if bar and bar:GetAnimation() == "Charging" and bar:GetFrame() > 4 then seen.bar = true end
end
local function sampleGun(_, fam)
    local bar = fam:GetData()[milkKey]
    if bar and bar:GetAnimation() == "Charging" and bar:GetFrame() > 0 then seen.milk = true end
end

_IsaacLanFrame = function(...)
    local s = previous(...)
    if not s then return s end
    if not joined and s.scene == 1 then
        joined, guestType = true, Isaac.GetPlayerTypeByName("Lemuel", false)
        assert(guestType > 0)
        _IsaacLanCommand(cfg.host and "host" or "join", cfg.host and cfg.port or "127.0.0.1:" .. cfg.port)
        Isaac.DebugString("LAN_NETWORK MENU_READY")
    end
    if not chosen and s.phase == phases.lobby then
        chosen = true
        _IsaacLanCommand("choose", (cfg.host and 0 or guestType) .. ":1")
    end
    if cfg.host and not started and s.phase == phases.lobby and s.ready0 == 1 and s.ready1 == 1 then
        started = true
        _IsaacLanCommand("start", "N024KHNP:0:0:" .. guestType .. ":0:0")
    end
    if finished or not s.prepared or s.connected ~= 3 or not net.rooms_ready() then return s end
    local tick = s.verified
    if not equipped and tick >= 20 then
        equipped = true
        if cfg.host then
            local player = Isaac.GetPlayer(1)
            player:AddCollectible(Isaac.GetItemIdByName("Aegir's Waves"), 0, true)
            player:AddCollectible(CollectibleType.COLLECTIBLE_CHOCOLATE_MILK, 0, true)
            player:AddCacheFlags(CacheFlag.CACHE_FAMILIARS)
            player:EvaluateItems()
        end
        ATJ:AddCallback(ModCallbacks.MC_POST_PLAYER_RENDER, sample)
        ATJ:AddCallback(ModCallbacks.MC_POST_FAMILIAR_RENDER, sampleGun)
    end
    if cfg.host and not moved and tick >= 85 then
        local rooms = Game():GetLevel():GetRooms()
        local origin = net.rooms_positions()["0"].index
        for i = 0, rooms.Size - 1 do
            local r = rooms:Get(i)
            if r.Data and r.Data.Type == RoomType.ROOM_DEFAULT and r.SafeGridIndex ~= origin then
                assert(net.rooms_move(1, r.SafeGridIndex, 0, -1)); moved = true; break
            end
        end
        assert(moved)
    end
    net.test_gamepad(not cfg.host and tick >= 110 and tick < 310 and 0x2000 or 0)
    local positions = net.rooms_positions()
    if positions["0"] and positions["1"] and positions["0"].index ~= positions["1"].index then
        local function inspect()
            local p = Isaac.GetPlayer(1)
            if p and (p:GetData()[chargeKey] or 0) == 120 then seen.full = true end
            if #Isaac.FindByType(EntityType.ENTITY_EFFECT, Isaac.GetEntityVariantByName("Aegir Spear")) > 0 then seen.spear = true end
        end
        if cfg.host then net.rooms_with_player(1, inspect) else inspect() end
    end
    if tick >= 380 then
        assert(seen.spear and (cfg.host and seen.full or not cfg.host and seen.bar and seen.milk),
            "Terra remote weapon full/bar/milk/spear = " .. tostring(seen.full) .. "/" .. tostring(seen.bar) .. "/"
                .. tostring(seen.milk) .. "/" .. tostring(seen.spear))
        finished = true
        Isaac.DebugString("LAN_NETWORK TERRA WEAPONS PASS")
    end
    return s
end
