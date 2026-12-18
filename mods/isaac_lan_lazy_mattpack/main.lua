local packageMod = RegisterMod("Isaac LAN - Lazy MattPack", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.mattpack"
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

local function lend(set, dest, row, keys)
    for _, key in ipairs(keys) do set(dest, key, row and row[key]) end
end

local function guest(view)
    return view.lan:IsActive() and view.lan:IsReady() and not view.lan:IsAuthority()
        and not (view.lan.IsLockstep and view.lan:IsLockstep())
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

local techFields = { "tech5090Percent" }
local belialFields = { "passiveBelial" }

local function available(m)
    return type(m.tech5090Costume) == "function" and type(m.dlTransformHud) == "function"
        and type(m.animData) == "table"
end

local function capturePlayer(m, p)
    local data = fields(p:GetData(), techFields) or {}
    data.passiveBelial = p:GetData().passiveBelial == true or nil
    local anim = m.animData[p:GetPlayerIndex()]
    if anim then data.fade, data.scale = anim[1], anim[2] end
    if next(data) then return data end
end

local function connect(m, view)
    return function(record, ...)
        if (record.original ~= m.tech5090Costume and record.original ~= m.dlTransformHud and record.original ~= m.displayBelial)
            or not guest(view) then return record.original(...) end
        local _, player = ...
        local row = view.body(player)
        return view.fields(function(set)
            if record.original == m.dlTransformHud then
                set(m.animData, player:GetPlayerIndex(), row and row.fade and { row.fade, row.scale })
            elseif record.original == m.displayBelial then
                lend(set, player:GetData(), row, belialFields)
            else
                lend(set, player:GetData(), row, techFields)
            end
        end, record.original, ...)
    end
end

local active, playedLan

api:RegisterAdapter({
    id = namespace, adapterVersion = 3, modName = "MattPack",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "3408993906" } },
    probe = function(target)
        if available(target.mod) then return "ready" end
        return "pending"
    end,
    install = function(target, sdk)
        local mod = target.mod
        local lan = sdk:Attach(mod, namespace)
        local players = {}
        lan:RegisterState({
            id = "player", scope = "player",
            capture = function(ctx) return capturePlayer(mod, ctx.player) end,
            apply = function(value, ctx) players[ctx.playerId] = value end,
        })
        playedLan = lan:IsActive()
        local function nextGame() playedLan = false end
        mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, nextGame)
        target.addCleanup(function() mod:RemoveCallback(ModCallbacks.MC_POST_GAME_STARTED, nextGame) end)
        lan:On("SessionReady", function() playedLan = true end)
        local view = {
            lan = lan,
            body = function(p) return players[lan:GetPlayerId(p)] end,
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
