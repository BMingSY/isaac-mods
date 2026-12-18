-- Psychic Eye stores its bar on each familiar. Copies belonging to the same
-- player can charge independently, and the guest does not run their updates.
-- Each entry uses four SDK table slots and at most 64 bytes for its seed,
-- upstream animation (Charging/StartCharged/Charged/Disappear), frame and charge.
local maxEyesPerValue, bytesPerEye = 255, 64

return function(mod, lan, bodyBudget)
    local rows, sprite = {}, nil
    lan:RegisterState({
        id = "psychic-eye", scope = "player",
        capture = function(ctx)
            local eye = mod.Familiars and mod.Familiars.PsycheEye
            if not eye then return end
            local result, count = {}, 0
            local limit = math.min(maxEyesPerValue, math.floor(bodyBudget() / bytesPerEye))
            local owner = GetPtrHash(ctx.player)
            for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, eye.Variant)) do
                local familiar = entity:ToFamiliar()
                if familiar.Player and GetPtrHash(familiar.Player) == owner then
                    local data = eye:GetTempEntityField(familiar)
                    local bar = data and data.ChargeBarSprite
                    if bar and not bar:IsFinished("Disappear") then
                        result[tostring(familiar.InitSeed)] = { bar:GetAnimation(), bar:GetFrame(), data.MindControlCharge }
                        count = count + 1
                        if count >= limit then break end
                    end
                end
            end
            if count > 0 then return result end
        end,
        apply = function(value, ctx) rows[ctx.playerId] = value end,
    })

    return function(record, self, familiar, ...)
        local eye = mod.Familiars and mod.Familiars.PsycheEye
        if not eye or record.param ~= eye.Variant or not lan:IsActive() or not lan:IsReady() or lan:IsAuthority()
            or (lan.IsLockstep and lan:IsLockstep()) then
            return record.original(self, familiar, ...)
        end
        local owner = familiar.Player and lan:GetPlayerId(familiar.Player)
        if not owner then return record.original(self, familiar, ...) end
        local row = rows[owner]
        local frame = row and row[tostring(familiar.InitSeed)]
        -- The upstream renderer handles placement, sprite scale and water reflections.
        local data, namespace = familiar:GetData(), mod.CuerLibAddon.DataName
        local previous = data[namespace]
        local localEye = previous and previous[eye.DataName]
        local projected = false
        if frame then
            if not sprite then
                sprite = Sprite()
                sprite:Load("gfx/chargebar.anm2", true)
            end
            sprite:SetFrame(frame[1], frame[2])
            projected = setmetatable({ ChargeBarSprite = sprite, MindControlCharge = frame[3] }, { __index = localEye })
        elseif not localEye then
            return record.original(self, familiar, ...)
        end
        data[namespace] = setmetatable({ [eye.DataName] = projected }, { __index = previous })
        local result = table.pack(pcall(record.original, self, familiar, ...))
        data[namespace] = previous
        if not result[1] then error(result[2], 0) end
        return table.unpack(result, 2, result.n)
    end
end
