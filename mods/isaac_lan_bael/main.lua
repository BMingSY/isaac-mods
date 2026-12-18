local packageMod = RegisterMod("Isaac LAN - Bael", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.bael"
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

local baelRun = { "PrideValue", "PrideCulling", "SurgicalSpeed" }
local baelBody = { "PurpleMask", "CatBoyDMG", "CatMushroom", "CatPact" }
local baelKeys = { table.unpack(baelRun) }
for _, key in ipairs(baelBody) do baelKeys[#baelKeys + 1] = key end

local function available(m)
    return type(m.GetPData) == "function" and type(m.GetID) == "function"
end

local function captureRun(m)
    local data = m.GetPData()
    return data and (fields(data, baelRun) or {})
end

local function capturePlayer(m, p)
    local data, row, id = m.GetPData(), {}, m.GetID(p)
    for _, key in ipairs(baelBody) do
        local value = data and data[key] and data[key][id]
        if type(value) == "number" then row[key] = value end
    end
    if next(row) then return row end
end

local function connect(m, view, target)
    method(target, m, "GetPData", function(original)
        local data = original()
        if not guest(view) then return data end
        if not view.run() then return nil end
        local values = fields(view.run(), baelRun) or {}
        for _, key in ipairs(baelBody) do values[key] = {} end
        for i = 0, Game():GetNumPlayers() - 1 do
            local p = Isaac.GetPlayer(i)
            local row, id = view.body(p), m.GetID(p)
            if row then
                for _, key in ipairs(baelBody) do values[key][id] = row[key] end
            end
        end
        return projected(data, baelKeys, values)
    end)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 3, modName = "Bael",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "3086775418" } },
    probe = function(target)
        if available(target.mod) then return "ready" end
        return "pending"
    end,
    install = function(target, sdk)
        local mod = target.mod
        local lan = sdk:Attach(mod, namespace)
        local shared
        lan:RegisterState({
            id = "run", scope = "run",
            capture = function() return captureRun(mod) end,
            apply = function(value) shared = value end,
        })
        local players = {}
        lan:RegisterState({
            id = "player", scope = "player",
            capture = function(ctx) return capturePlayer(mod, ctx.player) end,
            apply = function(value, ctx) players[ctx.playerId] = value end,
        })
        local view = {
            lan = lan,
            run = function() return shared end,
            body = function(p) return players[lan:GetPlayerId(p)] end,
        }
        connect(mod, view, target)
    end,
})
