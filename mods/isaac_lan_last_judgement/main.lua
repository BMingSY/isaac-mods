local packageMod = RegisterMod("Isaac LAN - Last Judgement", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.last-judgement"
local check = api:Attach(packageMod, namespace .. ".package")
local supported = type(check.RegisterState) == "function"
check:Close()
if not supported then return end

local function fields(source, names)
    if type(source) ~= "table" then return nil end
    local result = {}
    for _, key in ipairs(names) do
        local value = source[key]
        if type(value) == "boolean" or type(value) == "number" and math.abs(value) < math.huge
            or type(value) == "string" and #value <= 128 then
            result[key] = value
        end
    end
    if next(result) then return result end
end

local function method(target, owner, name, replacement)
    local old = owner[name]
    local wrapped = function(...) return replacement(old, ...) end
    owner[name] = wrapped
    target.addCleanup(function()
        if owner[name] == wrapped then owner[name] = old end
    end)
end

local function guest(view)
    return view.lan:IsActive() and view.lan:IsReady() and not view.lan:IsAuthority()
        and not (view.lan.IsLockstep and view.lan:IsLockstep())
end

local function projected(source, keys, values)
    source = source or {}
    local owned = {}
    for _, key in ipairs(keys) do owned[key] = true end
    return setmetatable({}, {
        __index = function(_, key)
            if owned[key] then return values[key] end
            return source[key]
        end,
        __newindex = function(_, key, value)
            if not owned[key] then source[key] = value end
        end,
        __pairs = function()
            local result = {}
            for key, value in pairs(source) do if not owned[key] then result[key] = value end end
            for _, key in ipairs(keys) do result[key] = values[key] end
            return next, result, nil
        end,
    })
end

-- Eight seats may occupy eight different rooms. Leave room for every seat
-- in the SDK's 16 KiB group limit, even for mod-generated boss swarms.
local roomByteBudget = 1900
local plumFields = { "SpareTime", "DoTheWorm", "ThoseWhoShow", "MollyWomped", "SackBursted" }
local aidsFields = { "State", "SubState", "NextAidsAttack", "LastAidsAttack", "NextNextAidsAttack",
    "CreepStatus", "MoveFrames", "BloodWaves", "AidsBleedDeath", "BloodExploded" }

-- These upstream draw handlers also advance collision or spawn real entities.
local remoteRenders = {
    Pinky = { method = "PinkyRender", fields = { "State", "CurrentAttack", "RollBounceSpeed", "RollBounceHeight", "DidDeathRing" } },
    Haemotoxia = { method = "HaemotoxiaRender", fields = { "State", "SubState", "AppearAnimationed", "Watered", "WaterAmount", "WaterFrames" } },
    CyabinGoo = { method = "CyabinGooRender", fields = { "Init", "State", "LaunchFrame", "AirTime", "MaxHeight" } },
}
local topsyFields = { "Anchored", "RenderDirtSprite" }
local function match(kind, ent)
    return kind and ent.Type == kind.ID and ent.Variant == kind.Var
end
local function bossFields(m, ent)
    local plum, aids = m.ENT.MamaPlum, m.ENT.Aids
    if ent.Type == plum.ID and ent.Variant == plum.Var then return plumFields end
    if ent.Type == aids.ID and ent.Variant == aids.Var then return aidsFields end
    for name, rule in pairs(remoteRenders) do
        if match(m.ENT[name], ent) then return rule.fields, rule.method end
    end
    if match(m.ENT.TopsyGut, ent) then return topsyFields end
end

local function bossKey(ent)
    return ent.Type .. "/" .. ent.Variant .. "/" .. ent.InitSeed
end

local function available(m)
    return m.ENT and m.ENT.MamaPlum and m.ENT.Aids and type(m.GetEntityData) == "function"
end

local function captureRoom(m)
    local result, bytes = {}, 3
    for _, ent in ipairs(Isaac.GetRoomEntities()) do
        local keys = bossFields(m, ent)
        if keys then
            local data = fields(m:GetEntityData(ent), keys)
            if data then
                local key = bossKey(ent)
                local cost = #key + 8
                for field, value in pairs(data) do
                    cost = cost + #field + 4 + (type(value) == "string" and #value + 3 or 9)
                end
                if bytes + cost <= roomByteBudget then
                    bytes = bytes + cost
                    result[key] = data
                end
            end
        end
    end
    if next(result) then return result end
end

local function connect(m, view, target)
    method(target, m, "GetEntityData", function(original, self, ent)
        local localData = original(self, ent)
        local keys = bossFields(m, ent)
        if not keys or not guest(view) then return localData end
        local room = view.room()
        local row = room and room[bossKey(ent)]
        if row then return projected(localData, keys, row) end
        return localData
    end)
    -- A boss in another participant's room receives AI updates on the
    -- host but has no host render pass. These two workshop callbacks
    -- advance death events and create real entities during rendering.
    local seen, lastFrame = {}, nil
    local advancing = false
    local function lockstep()
        return view.lan.IsLockstep and view.lan:IsLockstep()
    end
    local function simulateRender(fn, npc)
        advancing = true
        local ok, err = pcall(fn, m, npc, Vector.Zero)
        advancing = false
        if not ok then error(err, 0) end
    end
    local function remoteDeathEvents()
        if not view.lan:IsActive() or not (view.lan:IsAuthority() or lockstep()) then return end
        local own = view.lan:GetLocalRoom()
        local desc = Game():GetLevel():GetCurrentRoomDesc()
        if not lockstep() and (not own or own.index == desc.SafeGridIndex and own.dimension == desc:GetDimension()) then return end
        local key, frame = desc.SpawnSeed .. "/" .. desc:GetDimension() .. "/" .. desc.SafeGridIndex, Game():GetFrameCount()
        if frame ~= lastFrame then seen, lastFrame = {}, frame end
        if seen[key] then return end
        seen[key] = true
        for _, entity in ipairs(Isaac.GetRoomEntities()) do
            local keys, method = bossFields(m, entity)
            if keys and keys ~= topsyFields then
                local npc = entity:ToNPC()
                if npc and method and type(m[method]) == "function" then
                    m[method](m, npc, npc:GetSprite(), m:GetEntityData(npc))
                elseif npc and (npc.State == 1 or npc.State == 18 or npc:GetSprite():IsPlaying("Death")) then
                    for _, cb in ipairs(Isaac.GetCallbacks(ModCallbacks.MC_POST_NPC_RENDER)) do
                        if cb.Mod == m and cb.Param == npc.Type then simulateRender(cb.Function, npc) end
                    end
                end
            end
        end
    end
    m:AddCallback(ModCallbacks.MC_POST_PEFFECT_UPDATE, remoteDeathEvents)
    target.addCleanup(function() m:RemoveCallback(ModCallbacks.MC_POST_PEFFECT_UPDATE, remoteDeathEvents) end)
    view.lan:On("StateReset", function() seen, lastFrame = {}, nil end)
    return function(record, ...)
        local ent = select(2, ...)
        -- State replicas consume host results. In lockstep keep NPC updates and
        -- run death effects only in the simulation pass, never a second time on draw.
        if ent and not advancing and view.lan:IsActive()
            and (record.id == ModCallbacks.MC_POST_NPC_RENDER or record.id == ModCallbacks.MC_NPC_UPDATE) then
            local keys = bossFields(m, ent)
            if keys and keys ~= topsyFields then
                if lockstep() then
                    if record.id == ModCallbacks.MC_POST_NPC_RENDER then return end
                elseif not view.lan:IsAuthority() then
                    return
                end
            end
        end
        return record.original(...)
    end
end

local active, playedLan

api:RegisterAdapter({
    id = namespace, adapterVersion = 3, modName = "Last Judgement",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "3343815332" } },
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
