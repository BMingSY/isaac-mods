-- CuerLib stores component run data in a namespace distinct from settings and
-- unlocks. Encode integer keys explicitly: a sparse CuerLib table is not an SDK array.
local function encode(value, space, depth, parents)
    local kind = type(value)
    if kind == "boolean" then space.bytes = space.bytes - 1; return value end
    if kind == "number" and math.abs(value) < math.huge then space.bytes = space.bytes - 9; return value end
    if kind == "string" and #value <= 512 then space.bytes = space.bytes - 3 - #value; return value end
    if kind ~= "table" or depth >= 5 or getmetatable(value) or parents[value] then return nil end
    parents[value] = true
    local result = {}
    space.bytes = space.bytes - 3
    for key, entry in pairs(value) do
        local name
        if type(key) == "string" then name = "=" .. key
        elseif math.type(key) == "integer" then name = "#" .. key end
        if not name or #name > 64 then return nil end
        space.entries = space.entries - 1
        space.bytes = space.bytes - 3 - #name
        if space.entries < 0 or space.bytes < 0 then return nil end
        result[name] = encode(entry, space, depth + 1, parents)
        if result[name] == nil then return nil end
    end
    parents[value] = nil
    return result
end

local function decode(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, entry in pairs(value) do
        local name = key:sub(2)
        if key:sub(1, 1) == "#" then name = tonumber(name) end
        result[name] = decode(entry)
    end
    return result
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, entry in pairs(value) do result[key] = copy(entry) end
    return result
end

local function capture(root, names, bytes)
    if type(root) ~= "table" then return end
    local keys = {}
    for key in pairs(root) do
        if names[key] then keys[#keys + 1] = key end
    end
    if #keys == 0 then return end
    table.sort(keys)
    local rows, entries = {}, 980
    for _, key in ipairs(keys) do
        -- Keep complete records. A component with native references or an
        -- unusually large run record continues to use its own local accessor.
        local space = { bytes = bytes - #key - 3, entries = entries - 1 }
        local value = encode(root[key], space, 0, {})
        if value ~= nil and space.bytes >= 0 and space.entries >= 0 then
            rows[key] = { value }
            bytes, entries = space.bytes - 3, space.entries - 1
        elseif bytes >= #key + 12 and entries > 3 then
            rows[key] = false
            bytes, entries = bytes - #key - 4, entries - 1
        else
            return { rows = rows, stop = key }
        end
    end
    return { rows = rows }
end

local function unpackRows(wire)
    if not wire then return end
    for key, row in pairs(wire.rows) do
        if row then row[1] = decode(row[1]) end
    end
    return wire
end

local function lookup(wire, key)
    if wire then
        local row = wire.rows[key]
        if row == false or wire.stop and key >= wire.stop then return false end
        return true, row and row[1]
    end
    return true, nil
end

local function field(value, ...)
    for i = 1, select("#", ...) do
        if type(value) ~= "table" then return nil end
        value = value[select(i, ...)]
    end
    return copy(value)
end

return function(target, lan, initial, extraPlayer)
    local mod, names = target.mod, {}
    for _, key in ipairs(initial or {}) do names[key] = true end
    for _, group in ipairs({ "Players", "Collectibles", "Trinkets", "Cards", "Pills", "Challenges" }) do
        for _, component in pairs(mod[group] or {}) do
            if type(component) == "table" and type(component.DataName) == "string" and #component.DataName <= 64 then
                names[component.DataName] = true
            end
        end
    end
    local addon, shared, players = mod.CuerLibAddon, nil, {}
    local part = addon.ModComponents.ModPart
    -- Run capture sees the full roster, before the SDK enters an owner's room.
    local count = 16
    local function bodyBudget() return math.floor(15000 / count) end
    lan:RegisterState({
        id = "00-shared", version = 2, scope = "run",
        capture = function()
            count = math.max(1, Game():GetNumPlayers())
            return capture(addon:GetGlobalField(), names, 14500)
        end,
        apply = function(value) shared = unpackRows(value) end,
    })
    lan:RegisterState({
        id = "players", version = 2, scope = "player",
        capture = function(ctx) return capture(addon:GetPlayerField(ctx.player), names, bodyBudget()) end,
        apply = function(value, ctx) players[ctx.playerId] = unpackRows(value) end,
    })

    local function guest()
        return lan:IsActive() and lan:IsReady() and not lan:IsAuthority()
            and not (lan.IsLockstep and lan:IsLockstep())
    end
    local function patch(owner, key, fn)
        local original, prior = owner[key], rawget(owner, key)
        local function wrapped(...) return fn(original, ...) end
        owner[key] = wrapped
        target.addCleanup(function() if owner[key] == wrapped then owner[key] = prior end end)
    end
    local function readData(value, defaultCreate, create, default)
        if value ~= nil then return copy(value) end
        if create or create == nil and defaultCreate then
            if type(default) == "function" then return default() end
            return copy(default or (defaultCreate and {} or nil))
        end
    end
    for _, key in ipairs({ "GetGlobalData", "SetGlobalData", "GetGlobalField", "SetGlobalField",
        "GetData", "SetData", "GetPlayerField", "SetPlayerField" }) do
        local isGlobal = key:find("Global", 1, true)
        local isRead = key:sub(1, 3) == "Get"
        local isField = key:find("Field", 1, true)
        patch(part, key, function(original, component, ...)
            local name = component.DataName
            if not names[name] or not guest() then return original(component, ...) end
            local wire, start = shared, 1
            if not isGlobal then
                local entity = ...
                local player = entity and entity:ToPlayer()
                local id = player and lan:GetPlayerId(player)
                if not id then return original(component, ...) end
                wire, start = players[id], 2
            end
            local managed, value = lookup(wire, name)
            if not managed then return original(component, ...) end
            if isRead then
                if isField then return field(value, select(start, ...)) end
                return readData(value, not isGlobal, select(start, ...))
            end
        end)
    end
    if extraPlayer then
        local overflow = {}
        lan:RegisterState({
            id = "character-items", version = 2, scope = "player",
            capture = function(ctx)
                return capture(addon:GetPlayerField(ctx.player, extraPlayer.root), extraPlayer.names, bodyBudget())
            end,
            apply = function(value, ctx) overflow[ctx.playerId] = unpackRows(value) end,
        })
        patch(mod, "GetPlayerData", function(original, self, player)
            if not guest() then return original(self, player) end
            local id = lan:GetPlayerId(player)
            if not id then return original(self, player) end
            local source = addon:GetPlayerField(player, extraPlayer.root) or {}
            local selected = {}
            local function projected(key)
                if not extraPlayer.names[key] then return end
                if selected[key] == nil then
                    local managed, value = lookup(overflow[id], key)
                    selected[key] = managed and { copy(value) } or false
                end
                return selected[key]
            end
            return setmetatable({}, {
                __index = function(_, key)
                    local row = projected(key)
                    if row then return row[1] end
                    return source[key]
                end,
                __newindex = function(_, key, value)
                    local row = projected(key)
                    if row then row[1] = value
                    else original(self, player)[key] = value end
                end,
                __pairs = function()
                    local all = {}
                    for key, value in pairs(source) do if not projected(key) then all[key] = value end end
                    for key in pairs(extraPlayer.names) do
                        local row = projected(key)
                        if row then all[key] = row[1] end
                    end
                    return next, all, nil
                end,
            })
        end)
    end
    return bodyBudget
end
