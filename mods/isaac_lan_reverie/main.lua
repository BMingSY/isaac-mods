local packageMod = RegisterMod("Isaac LAN - Reverie", 1)
local api = IsaacLAN
if not api or not api.RegisterAdapter then return end

local namespace = "isaac-mods.reverie"
local packageHandle = api:Attach(packageMod, namespace .. ".package")
local supportsState = type(packageHandle.RegisterState) == "function"
packageHandle:Close()
if not supportsState then return end

local render = include("scripts/isaac_lan_reverie/render")
local eikaInput = include("scripts/isaac_lan_reverie/eika_input")
local psychicEye = include("scripts/isaac_lan_reverie/psychic_eye")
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

-- Replacing a cycling pedestal removes its old drawing on a replica.
-- In lockstep both copies simulate a real removal and need the original grant.
local function voidSwordRewards(target, lan)
    local items = target.mod.Collectibles
    local sword = items and items.VoidSword
    if type(sword) ~= "table" or type(sword.AddToPlayers) ~= "function" then return end
    local grant, prior = sword.AddToPlayers, rawget(sword, "AddToPlayers")
    local function award(self, ...)
        if lan:IsActive() and not lan:IsAuthority() and not (lan.IsLockstep and lan:IsLockstep()) then return end
        return grant(self, ...)
    end
    sword.AddToPlayers = award
    target.addCleanup(function()
        if sword.AddToPlayers == award then sword.AddToPlayers = prior end
    end)
end

local function install(target, api)
    local lan = api:Attach(target.mod, namespace)
    voidSwordRewards(target, lan)
    local bodyBudget = records(target, lan, names)
    target.reverieRender = render(target, lan)
    target.eikaUpdate = eikaInput(target.mod, lan)
    target.eyeRender = psychicEye(target.mod, lan, bodyBudget)
    target.addCleanup(function()
        target.reverieRender, target.eikaUpdate, target.eyeRender = nil, nil, nil
    end)
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 5, modName = "Reverie",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "2538556220" } }, probe = probe, install = install,
    callbackIds = { ModCallbacks.MC_POST_PLAYER_RENDER, ModCallbacks.MC_POST_PEFFECT_UPDATE,
        ModCallbacks.MC_POST_FAMILIAR_RENDER },
    dispatch = function(target, record, ...)
        if record.id == ModCallbacks.MC_POST_PLAYER_RENDER and target.reverieRender then
            return target.reverieRender(record.original, ...)
        elseif record.id == ModCallbacks.MC_POST_PEFFECT_UPDATE and target.eikaUpdate then
            return target.eikaUpdate(record.original, ...)
        elseif record.id == ModCallbacks.MC_POST_FAMILIAR_RENDER and target.eyeRender then
            return target.eyeRender(record, ...)
        end
        return record.original(...)
    end,
})
