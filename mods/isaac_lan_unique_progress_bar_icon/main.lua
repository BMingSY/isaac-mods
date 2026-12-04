local packageMod = RegisterMod("Isaac LAN - Unique Progress Bar Icon", 1)
local api = IsaacLAN
if not REPENTOGON or REPENTANCE_PLUS or not api or not api.RegisterAdapter then return end
local namespace = "isaac-mods.rgon.progress-icon"

-- The J835 version reads Game():GetFrameCount() from its unload save after
-- the process has destroyed the world. Normal run saves are handled upstream.

local function available(m)
    return m.SaveManager and type(m.SaveManager.Save) == "function" and type(m.OnNightmareShow) == "function"
end

local playedLan

api:RegisterAdapter({
    id = namespace, adapterVersion = 1, modName = "UniqueProgressBarIcon",
    targets = { { workshopId = "3228200009" } },
    probe = function(target)
        if available(target.mod) then return "ready" end
        return "pending"
    end,
    install = function(target, sdk)
        local mod = target.mod
        local lan = sdk:Attach(mod, namespace)
        playedLan = lan:IsActive()
        local function nextGame() playedLan = false end
        mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, nextGame)
        target.addCleanup(function() mod:RemoveCallback(ModCallbacks.MC_POST_GAME_STARTED, nextGame) end)
        lan:On("SessionReady", function() playedLan = true end)
        target.addCleanup(function() playedLan = nil end)
    end,
    dispatch = function(target, record, ...)
        -- J835 emits this after destroying the world on process shutdown.
        -- The original MC_PRE_GAME_EXIT remains responsible for run saves.
        if record.id == ModCallbacks.MC_PRE_MOD_UNLOAD and playedLan and select(2, ...) == target.mod then return end
        return record.original(...)
    end,
})
