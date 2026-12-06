-- J835 + REPENTOGON, the original Terra Workshop mod and its LAN adapter.
local test, native, previous = _IsaacLanTest, _IsaacLan, _IsaacLanFrame
local phases = native.net_phases()
local joined, chosen, started, observed, signed, moved, ended, finished
local sawContract, sawBar, sawSplit, sawClear, sawSelection
local closure, tainted, contract

local function hasContract(player, id)
    local all = ATJ.SaveManager.GetSession("Closure_Contracts", {})
    local record = all[tostring(player:GetPlayerIndex())]
    for index, slot in ipairs(record and record.Slots or {}) do
        if slot.Contract == id then return index end
    end
end

local function watchBar(_, player)
    if player:GetPlayerType() ~= tainted then return end
    local state = player:GetData().ATJ_ClosureBloodMistAttack
    local bar = state and state.ChargeBar
    if bar and bar:GetAnimation() == "Charging" and bar:GetFrame() > 0 then
        if not sawBar then Isaac.DebugString("TERRA HUD blood mist drawn frame=" .. bar:GetFrame()) end
        sawBar = true
    end
end

function _IsaacLanFrame()
    local status = previous()
    assert(status.phase ~= phases.failed, tostring(status.error))
    if not joined and status.scene == 1 then
        joined = true
        closure, tainted = Isaac.GetPlayerTypeByName("Closure", false), Isaac.GetPlayerTypeByName("Closure", true)
        assert(closure > 0 and tainted > 0 and closure ~= tainted and REPENTOGON)
        _IsaacLanCommand(test.host and "host" or "join", test.host and test.port or "127.0.0.1:" .. test.port)
        Isaac.DebugString("LAN_NETWORK MENU_READY")
    end
    if not chosen and status.phase == phases.lobby then
        chosen = true
        _IsaacLanCommand("choose", (test.host and closure or tainted) .. ":1")
    end
    if test.host and not started and status.phase == phases.lobby and status.ready0 == 1 and status.ready1 == 1 then
        started = true
        _IsaacLanCommand("start", "N024KHNP:0:" .. closure .. ":" .. tainted .. ":0:0")
    end
    if finished or not status.prepared or status.connected ~= 3 or not native.rooms_ready() then return status end
    local tick = status.verified
    if not observed then
        observed = true
        contract = assert(ATJ.ClosureContracts.SwireGroupContract)
        -- Called after Terra's own player renderer. The original only creates
        -- and advances this sprite when the blood-mist charge bar is drawn.
        ATJ:AddCallback(ModCallbacks.MC_POST_PLAYER_RENDER, watchBar)
    end
    native.test_gamepad(not test.host and tick >= 50 and tick < 365 and 0x2000 or 0, 0, not test.host and tick >= 245 and tick < 251 and 255 or 0)
    if test.host and not signed and tick >= 30 then
        signed = true
        local player = Isaac.GetPlayer(1)
        player:AddCollectible(Isaac.GetItemIdByName("Special Order"), 0, true)
        assert(ATJ.ClosureContracts.InstallContract(player, contract))
        assert(ATJ.ClosureContracts.GetActiveSlotCount(player) >= 2)
    end
    local player = Isaac.GetPlayer(1)
    if player and hasContract(player, contract) then sawContract = true end
    if test.host and not moved and tick >= 185 then
        local origin = native.rooms_positions()["1"].index
        local rooms = Game():GetLevel():GetRooms()
        for i = 0, rooms.Size - 1 do
            local r = rooms:Get(i)
            if r.Data and r.Data.Type == RoomType.ROOM_DEFAULT and r.SafeGridIndex ~= origin then
                assert(native.rooms_move(1, r.SafeGridIndex, 0, -1)); moved = true; break
            end
        end
        assert(moved)
    end
    local rooms = native.rooms_positions()
    if rooms["0"] and rooms["1"] and rooms["0"].index ~= rooms["1"].index and player and hasContract(player, contract) then
        sawSplit = true
    end
    if tick > 250 and tick < 370 and player then
        local row = ATJ.SaveManager.GetSession("Closure_Contracts", {})[tostring(player:GetPlayerIndex())]
        if row and row.Selected == 2 then sawSelection = true end
    end
    if test.host and not ended and tick >= 370 then
        ended = true
        native.rooms_with_player(1, function()
            local p = Isaac.GetPlayer(1)
            local index = assert(hasContract(p, contract))
            assert(ATJ.ClosureContracts.EndContract(p, index, "expired", contract))
        end)
    end
    if tick >= 390 and player and not hasContract(player, contract) then sawClear = true end
    if tick >= 430 then
        assert(sawContract and sawSplit and sawClear and sawBar and sawSelection,
            "Terra HUD contract/split/cleared/bar=" .. tostring(sawContract) .. "/" .. tostring(sawSplit)
            .. "/" .. tostring(sawClear) .. "/" .. tostring(sawBar) .. "/selection=" .. tostring(sawSelection))
        finished = true
        Isaac.DebugString("LAN_NETWORK TERRA HUD PASS")
    end
    return status
end
