local packageMod = RegisterMod("Isaac LAN - Reverie Make Good Omissions", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.reverie-mgo"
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
end

local mgoFields = {
    Megrez = { "SwingCharge", "SwingDelay", "NextSwingAnm", "MegrezBookCharge", "TryHoldMegrezDelay", "DuringDouble" },
    SaigyouAyakashi = { "CherryPoint" },
}

local function available(m)
    local items = m.Collectibles
    return items and items.Megrez and items.SaigyouAyakashi and items.Alioth
        and type(items.Megrez.GetPlayerField) == "function" and type(items.Alioth.GetGlobalField) == "function"
end

local function capturePlayer(m, p)
    local row = {}
    for name, keys in pairs(mgoFields) do
        local value = fields(m.Collectibles[name]:GetPlayerField(p), keys)
        if value then row[name] = value end
    end
    -- Alioth indexes a floor map by room index. Sample in the owner's room.
    local alioth = m.Collectibles.Alioth
    local rooms = alioth:GetGlobalField("MetCollectibles")
    if rooms then
        row.met = rooms[tostring(Game():GetLevel():GetCurrentRoomDesc().SafeGridIndex)]
    end
    if next(row) then return row end
end

local function connect(m, view, target)
    for name, keys in pairs(mgoFields) do
        local selected = {}
        for _, key in ipairs(keys) do selected[key] = true end
        local owner = m.Collectibles[name]
        method(target, owner, "GetPlayerField", function(original, component, p, key, ...)
            if not selected[key] or not guest(view) then return original(component, p, key, ...) end
            local body = view.body(p)
            local group = body and body[name]
            return group and group[key]
        end)
        method(target, owner, "SetPlayerField", function(original, component, p, value, key, ...)
            if not selected[key] or not guest(view) then return original(component, p, value, key, ...) end
        end)
    end
    method(target, m.Collectibles.Alioth, "GetRoomMetCollectiblesNum", function(original, self)
        if not guest(view) then return original(self) end
        local p = view.lan:GetLocalPlayers()[1]
        local row = p and view.body(p)
        return row and row.met
    end)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 1, modName = "Reverie+",
    targets = { { workshopId = "3387954355" } },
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
        local view = {
            lan = lan,
            body = function(p) return players[lan:GetPlayerId(p)] end,
        }
        connect(mod, view, target)
    end,
})
