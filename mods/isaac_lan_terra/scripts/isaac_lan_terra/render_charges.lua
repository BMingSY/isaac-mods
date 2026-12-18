-- These two Terra callbacks advance a weapon and fire it on release *during*
-- rendering. Advance them in the owning room on the host, and draw the same
-- charge-bar resource from the resulting value on the guest.
local aegirKey = "ATJ_AegirsWaves_ChargeFrames"
local aegirBar = "ATJ_AegirsWaves_ChargeBar"
local frostKey = "ATJ_LemuelFrostMoonSwordChargeFrames"
local frostBar = "ATJ_LemuelFrostMoonSwordChargeBar"
local chargeFrames = 120
local function noop() end
local silent = { SetFrame = noop, Play = noop, GetAnimation = function() return "Charged" end,
    IsFinished = function() return false end, Update = noop, Render = noop }

return function(target, lan)
    local mod = target.mod
    if not mod.TrueNoAttack or type(Isaac.GetEntityVariantByName) ~= "function" then return end
    local item = Isaac.GetItemIdByName("Aegir's Waves")
    local frost = Isaac.GetEntityVariantByName("Lemuel Combine Spirit Sword + Uranus Gun")
    local callbacks = ModCallbacks
    local aegirRender, frostRender
    for _, record in ipairs(target.callbacks or {}) do
        if record.id == callbacks.MC_POST_PLAYER_RENDER and record.script == "scripts/items/collectibles/passive/aegirs_waves.lua" then
            aegirRender = record.original
        elseif record.id == callbacks.MC_POST_FAMILIAR_RENDER and record.param == frost then
            frostRender = record.original
        end
    end
    local rows, last = {}, {}
    local function collect(ctx)
        local p, row = ctx.player, {}
        local charge = p:GetData()[aegirKey]
        if charge and charge > 0 then row.aegir = charge end
        if frost >= 0 and p:GetData().ATJ_Lemuel_FireState then
            local guns, count = {}, 0
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, frost)) do
                local gun = e:ToFamiliar()
                local value = gun:GetData()[frostKey]
                if gun.Player and GetPtrHash(gun.Player) == GetPtrHash(p) and value and value > 0 and count < 32 then
                    guns[tostring(gun.InitSeed)] = value
                    count = count + 1
                end
            end
            if count > 0 then row.guns = guns end
        end
        if next(row) then return row end
    end
    lan:RegisterState({ id = "weapon-release", scope = "player", capture = collect,
        apply = function(value, ctx) rows[ctx.playerId] = value end })
    for _, name in ipairs({ "Aegir Spear", "Aegir Chain Link", "Lemuel Frost Moon Slash" }) do
        local variant = Isaac.GetEntityVariantByName(name)
        if variant > 0 then lan:RequireEffectSync(variant, 0) end
    end
    local function advance(fn, ent, barKey)
        local data = ent:GetData()
        local original = data[barKey]
        data[barKey] = silent
        local ok, reason = pcall(fn, mod, ent, Vector.Zero, RenderMode.RENDER_NORMAL)
        data[barKey] = original
        if not ok then error(reason, 0) end
    end
    local function remote(_, p)
        if not lan:IsActive() or not lan:IsReady() then return end
        -- Charge and release must run once per game tick even during replay.
        if not (lan.IsLockstep and lan:IsLockstep()) then
            if not lan:IsAuthority() or lan:IsLocalPlayer(p) then return end
            local own = lan:GetLocalRoom()
            local desc = Game():GetLevel():GetCurrentRoomDesc()
            if not own or own.index == desc.SafeGridIndex and own.dimension == desc:GetDimension() then return end
        end
        local id, frame = lan:GetPlayerId(p), Game():GetFrameCount()
        if not id or last[id] == frame then return end
        last[id] = frame
        if aegirRender and item > 0 and p:HasCollectible(item) then advance(aegirRender, p, aegirBar) end
        if frostRender and p:GetData().ATJ_Lemuel_FireState then
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, frost)) do
                local gun = e:ToFamiliar()
                if gun.Player and GetPtrHash(gun.Player) == GetPtrHash(p) then advance(frostRender, gun, frostBar) end
            end
        end
    end
    mod:AddCallback(callbacks.MC_POST_PEFFECT_UPDATE, remote)
    target.addCleanup(function() mod:RemoveCallback(callbacks.MC_POST_PEFFECT_UPDATE, remote) end)
    lan:On("StateReset", function() last = {} end)

    local function draw(ent, frames, barKey)
        if not frames or frames <= 0 or Game():GetRoom():GetRenderMode() == RenderMode.RENDER_WATER_REFLECT then return end
        local data = ent:GetData()
        local bar = data[barKey]
        if not bar then
            bar = Sprite()
            bar:Load("gfx/chargebar.anm2", true)
            data[barKey] = bar
        end
        if frames < chargeFrames then bar:SetFrame("Charging", math.floor(100 * frames / chargeFrames))
        elseif bar:IsFinished("StartCharged") then bar:Play("Charged", true)
        elseif bar:GetAnimation() ~= "Charged" and bar:GetAnimation() ~= "StartCharged" then bar:Play("StartCharged", true)
        elseif Game():GetFrameCount() % 2 == 0 then bar:Update() end
        bar:Render(Isaac.WorldToScreen(ent.Position + Vector(-5, -41)), Vector.Zero, Vector.Zero)
    end
    return function(record, nextRender, self, ent, ...)
        if not lan:IsActive() then return nextRender(record.original, self, ent, ...) end
        local frames = lan.IsLockstep and lan:IsLockstep()
        if record.id == callbacks.MC_POST_FAMILIAR_RENDER and record.param == frost then
            frostRender = record.original
            if frames then return draw(ent, ent:GetData()[frostKey], frostBar) end
            if not lan:IsAuthority() then
                local owner = ent.Player
                local row = owner and rows[lan:GetPlayerId(owner)]
                return draw(ent, row and row.guns and row.guns[tostring(ent.InitSeed)], frostBar)
            end
        elseif record.id == callbacks.MC_POST_PLAYER_RENDER then
            if record.script == "scripts/items/collectibles/passive/aegirs_waves.lua" then aegirRender = record.original end
            if not aegirRender then
                -- Older SDKs do not report the script. The original callback
                -- initializes or advances this item-specific counter, even on
                -- an empty starting inventory. Observe that write once.
                local data = ent:GetData()
                local before = data[aegirKey]
                local result = table.pack(nextRender(record.original, self, ent, ...))
                if data[aegirKey] ~= before then aegirRender = record.original end
                return table.unpack(result, 1, result.n)
            elseif record.original == aegirRender and frames then
                return draw(ent, ent:GetData()[aegirKey], aegirBar)
            elseif record.original == aegirRender and not lan:IsAuthority() then
                local row = rows[lan:GetPlayerId(ent)]
                return draw(ent, row and row.aegir, aegirBar)
            end
        end
        return nextRender(record.original, self, ent, ...)
    end
end
