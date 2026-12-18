-- The upstream wave queue and its door locker are room-local. Its single
-- MC_POST_UPDATE only runs in the host's own room when the party splits.
return function(mod, view, target, hostCallbacks)
    local rooms, bodyRooms, current = {}, {}, nil
    local function lockstep()
        return view.lan.IsLockstep and view.lan:IsLockstep()
    end
    local function identify()
        local level = Game():GetLevel()
        local desc = level:GetCurrentRoomDesc()
        return level:GetStage() .. "/" .. level:GetStageType() .. "/" .. desc.SpawnSeed
            .. "/" .. desc:GetDimension() .. "/" .. desc.SafeGridIndex, desc
    end
    local function roomState(key)
        if not rooms[key] then
            rooms[key] = { manager = { Waves = {} }, wave = 0, plates = {} }
        end
        return rooms[key]
    end
    local function inRoom(key, room, fn, ...)
        if key == current then return fn(...) end
        local caller = current
        current = key
        local function call(...)
            local result = table.pack(pcall(fn, ...))
            room.manager, room.wave, room.silent = mod.SpawnManager, mod.WaveCounter, mod.StopNextSummonSound
            current = caller
            if not result[1] then error(result[2], 0) end
            return table.unpack(result, 2, result.n)
        end
        return view.fields(function(set)
            set(mod, "SpawnManager", room.manager)
            set(mod, "WaveCounter", room.wave)
            set(mod, "StopNextSummonSound", room.silent)
        end, call, ...)
    end
    local originalQueue = mod.QueueWaveSpawns
    local function queue(self, ...)
        if not view.lan:IsActive() then return originalQueue(self, ...) end
        if not (view.lan:IsAuthority() or lockstep()) then return end
        local key = identify()
        return inRoom(key, roomState(key), originalQueue, self, ...)
    end
    mod.QueueWaveSpawns = queue
    target.addCleanup(function()
        if mod.QueueWaveSpawns == queue then mod.QueueWaveSpawns = originalQueue end
    end)
    local function advance(room)
        local frame = Game():GetFrameCount()
        if room.updated == frame then return end
        room.updated = frame
        mod:UpdateSpawnManager()
    end
    local function actorTick(_, player)
        if not view.lan:IsActive() or not (view.lan:IsAuthority() or lockstep()) then return end
        local key, desc = identify()
        local id = view.lan:GetPlayerId(player)
        if not id then return end
        local previous = bodyRooms[id]
        bodyRooms[id] = key
        if previous and previous ~= key then
            local occupied = false
            for _, other in pairs(bodyRooms) do if other == previous then occupied = true end end
            if not occupied then rooms[previous] = nil end
        end
        if not lockstep() then
            local own = view.lan:GetLocalRoom()
            if not own or own.index == desc.SafeGridIndex and own.dimension == desc:GetDimension() then return end
        end
        local room = roomState(key)
        if room.updated == Game():GetFrameCount() then return end
        inRoom(key, room, function()
            -- Use simulation time for all lockstep rooms, including hidden and replayed rooms.
            if Game():GetRoom():IsAmbushActive() or Game():IsGreedMode() then
                for _, entity in ipairs(Isaac.GetRoomEntities()) do
                    if mod:IsWaveSpawn(entity) and mod:WaveManager(entity) then break end
                end
            end
            advance(room)
        end)
    end
    mod:AddCallback(ModCallbacks.MC_POST_PEFFECT_UPDATE, actorTick)
    target.addCleanup(function() mod:RemoveCallback(ModCallbacks.MC_POST_PEFFECT_UPDATE, actorTick) end)
    view.lan:On("StateReset", function() rooms, bodyRooms, current = {}, {}, nil end)

    return function(record, ...)
        if not hostCallbacks[record.original] and record.original ~= mod.ResetEverything then return record.original(...) end
        if not view.lan:IsActive() then return record.original(...) end
        if not (view.lan:IsAuthority() or lockstep()) then return end
        local key = identify()
        local room = roomState(key)
        if lockstep() and (record.original == mod.WaveManager or record.original == mod.UpdateSpawnManager) then
            -- The actor tick already observes waves and advances the manager.
            return
        end
        if record.original == mod.ResetEverything then
            -- Joining an occupied room must keep its live wave. A fresh room
            -- starts empty, matching ResetEverything without removing a peer's locker.
            return
        end
        if record.original == mod.UpdateSpawnManager then return inRoom(key, room, advance, room) end
        if record.original == mod.PressurePlateUpdate then
            local grid = select(2, ...)
            if grid:GetVariant() == PressurePlateVariant.REWARD and mod.SavedData.EventSpawns then
                local index = grid:GetGridIndex()
                if grid.State < 1 and not grid:GetSprite():IsPlaying("Switched") then
                    room.plates[index] = nil
                elseif room.plates[index] == "armed" and grid.State >= 1 then
                    room.plates[index] = "fired"
                    inRoom(key, room, mod.QueueWaveSpawns, mod)
                elseif not room.plates[index] and grid:GetSprite():IsPlaying("Switched") then
                    room.plates[index] = "armed"
                end
            end
            return
        end
        return inRoom(key, room, record.original, ...)
    end
end
