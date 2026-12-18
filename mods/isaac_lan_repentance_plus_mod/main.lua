local packageMod = RegisterMod("Isaac LAN - Repentance Plus!", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.repentance-plus-mod"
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

local function replica(lan)
    return lan:IsActive() and lan:IsReady() and not lan:IsAuthority()
        and not (lan.IsLockstep and lan:IsLockstep())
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

local connectHearts = include("scripts/isaac_lan_repentance_plus_mod/hearts")
local plusFields = { "angelsWingsCooldown", "angelsWingsNextAttack", "enragedSoulCooldown", "magicPenCooldown" }

local function available(m)
    return type(m.vaultOfHavocPostRender) == "function" and type(m.OnGameRender) == "function"
end

local function captureRun()
    local data = RPCustomData and RPCustomData.Data
    if not data or not data.Trinkets or not data.Items then return end
    local vault = data.Items.VAULT_OF_HAVOC
    return { coinHeart = data.Trinkets.GREEDS_HEART, enemies = vault and vault.enemyList and math.min(12, #vault.enemyList) }
end

local function capturePlayer(_, player)
    return fields(player:GetData(), plusFields)
end

local function connect(m, view)
    return function(record, ...)
        if record.original ~= m.OnGameRender or not replica(view.lan) then return record.original(...) end
        local args = table.pack(...)
        return view.lan:WithLocalView(function()
            return view.fields(function(set)
                local row, data = view.run(), RPCustomData and RPCustomData.Data
                if row and data and data.Items then
                    set(data.Trinkets, "GREEDS_HEART", row.coinHeart)
                    local vault = data.Items.VAULT_OF_HAVOC
                    if vault and row.enemies then
                        -- This HUD only reads the length. The host owns the stored NPCs.
                        local counted = {}
                        for i = 1, row.enemies do counted[i] = true end
                        set(vault, "enemyList", counted)
                    end
                end
                for i = 0, Game():GetNumPlayers() - 1 do
                    local p = Isaac.GetPlayer(i)
                    lend(set, p:GetData(), view.body(p), plusFields)
                end
            end, record.original, table.unpack(args, 1, args.n))
        end)
    end
end

local active

api:RegisterAdapter({
    id = namespace, adapterVersion = 3, modName = "Repentance Plus",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "2627014611" } },
    probe = function(target)
        if available(target.mod) then return "ready" end
        return "pending"
    end,
    install = function(target, sdk)
        local mod = target.mod
        local lan = sdk:Attach(mod, namespace)
        local bodies = 16
        connectHearts(target, lan, replica, withFields, function() return math.floor(14500 / bodies) end)
        local shared
        lan:RegisterState({
            id = "00-run", version = 2, scope = "run",
            capture = function()
                bodies = math.max(1, Game():GetNumPlayers())
                return captureRun(mod)
            end,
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
            fields = withFields,
        }
        active = connect(mod, view, target)
        target.addCleanup(function() active = nil end)
    end,
    dispatch = function(_, record, ...)
        if active then return active(record, ...) end
        return record.original(...)
    end,
})
