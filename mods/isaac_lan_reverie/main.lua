local packageMod = RegisterMod("Isaac LAN - Reverie", 1)
local api = IsaacLAN
if not api or not api.RegisterAdapter then return end

local namespace = "isaac-mods.reverie"
local packageHandle = api:Attach(packageMod, namespace .. ".package")
local supportsState = type(packageHandle.RegisterState) == "function"
packageHandle:Close()
if not supportsState then return end

local render = include("scripts/isaac_lan_reverie/render")
local records = include("scripts/isaac_lan_reverie/cuer_records")
-- Some CuerLib parts are local to the script that creates them.
local names = { "A_SMALL_STONE", "COCKCROW_WINGS", "DELUSION_PIPE", "HOURAI", "MaidSuit", "Pagota",
    "RAINBOW_CARD", "SEIJA", "SatoriB", "DOWSING_RODS", "Eika", "WILD_FURY", "WOLF_EYE" }

local accessors = {
    "GetGlobalData", "SetGlobalData", "GetData", "SetData",
    "GetGlobalField", "SetGlobalField", "GetPlayerField", "SetPlayerField",
}
local function probe(target)
    local addon = target.mod.CuerLibAddon
    local part = addon and addon.ModComponents and addon.ModComponents.ModPart
    if not part then return "pending" end
    if addon.DataName ~= "REVERIE" or type(addon.GetGlobalField) ~= "function"
        or type(addon.GetPlayerField) ~= "function" then
        return "unsupported", "missing_reverie_namespace"
    end
    for _, name in ipairs(accessors) do
        if type(part[name]) ~= "function" then return "unsupported", "missing_component_accessors" end
    end
    return "ready"
end

local function install(target, api)
    local lan = api:Attach(target.mod, namespace)
    records(target, lan, names)
    target.reverieRender = render(target, lan)
    target.addCleanup(function() target.reverieRender = nil end)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 2, modName = "Reverie",
    targets = { { workshopId = "2538556220" } }, probe = probe, install = install,
    callbackIds = { ModCallbacks.MC_POST_PLAYER_RENDER },
    dispatch = function(target, record, ...)
        if record.id == ModCallbacks.MC_POST_PLAYER_RENDER and target.reverieRender then
            return target.reverieRender(record.original, ...)
        end
        return record.original(...)
    end,
})
