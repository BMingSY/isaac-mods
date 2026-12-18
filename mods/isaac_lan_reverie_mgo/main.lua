local packageMod = RegisterMod("Isaac LAN - Reverie Make Good Omissions", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.reverie-mgo"
local check = api:Attach(packageMod, namespace .. ".package")
local supported = type(check.RegisterState) == "function"
check:Close()
if not supported then return end

local records = include("scripts/isaac_lan_reverie_mgo/cuer_records")
-- These records belong to MGOPlayerSave. Settings, milestones and the entity
-- cache have different roots in the upstream data helper.
local direct = { root = "MGOPlayerSave", names = {} }
for _, name in ipairs({ "Mantra", "ApocalypseTwilight", "SonicScrewdriver", "BurntBread", "HandofCreation",
    "BloodGem", "BloodofVampire", "BustlingFungus", "DonationBox", "Flapple", "ImpulseToDestroy", "LunaDial",
    "Atomization", "BeakofPunishment", "InfiniteSpiral", "TeacherQualificationCertificate", "PeerlessWindGod",
    "ScytheoftheApprenticeReaper", "CucumberBattery", "ProhibitorySignboard", "AtypusDelude", "GrudgeReturning",
    "SightofLamp", "LoadFailure", "HeadbandHeadphones", "SlipperLobster", "Yatsuhashi", "ScalesofJudgement",
    "ReturnByDeath", "CannedCoffee", "ToxicWastepack", "Flandre", "FlandreB", "Reimu", "ReimuB", "ShionBeggar" }) do
    direct.names[name] = true
end

local function method(target, owner, name, replacement)
    local old = owner[name]
    local wrapped = function(...) return replacement(old, ...) end
    owner[name] = wrapped
    target.addCleanup(function()
        if owner[name] == wrapped then owner[name] = old end
    end)
end

local function available(m)
    local items = m.Collectibles
    return items and items.Megrez and items.SaigyouAyakashi and items.Alioth
        and m.CuerLibAddon and m.CuerLibAddon.ModComponents and type(m.GetPlayerData) == "function"
        and type(items.Megrez.GetPlayerField) == "function" and type(items.Alioth.GetGlobalField) == "function"
end

api:RegisterAdapter({
    id = namespace, adapterVersion = 3, modName = "Reverie+",
    syncModes = { "state", "lockstep" },
    targets = { { workshopId = "3387954355" } },
    probe = function(target)
        if available(target.mod) then return "ready" end
        return "pending"
    end,
    install = function(target, sdk)
        local mod = target.mod
        local lan = sdk:Attach(mod, namespace)
        records(target, lan, nil, direct)
        local rooms, alioth = {}, mod.Collectibles.Alioth
        lan:RegisterState({
            id = "room-count", scope = "player",
            capture = function()
                local seen = alioth:GetGlobalField("MetCollectibles")
                return seen and seen[tostring(Game():GetLevel():GetCurrentRoomDesc().SafeGridIndex)]
            end,
            apply = function(value, ctx) rooms[ctx.playerId] = value end,
        })
        method(target, alioth, "GetRoomMetCollectiblesNum", function(original, self)
            if not lan:IsActive() or not lan:IsReady() or lan:IsAuthority()
                or (lan.IsLockstep and lan:IsLockstep()) then return original(self) end
            local player = lan:GetLocalPlayers()[1]
            return player and rooms[lan:GetPlayerId(player)]
        end)
    end,
})
