-- The original gun renderer compares Lemuel's volley counter with a cursor on
-- each individual familiar. Multiple copies of a gun can have different cursors.
local fireKey = "ATJ_Lemuel_FireState"
local milkKey = "ATJ_LemuelChocolateMilkGunChargeFrames"
local shotsKey = "ATJ_LemuelEuthanasiaGunShotsFired"

local function isCursor(key)
    return type(key) == "string" and #key <= 64 and key:match("^ATJ_[%w_]+ShootSequence$") ~= nil
end
local function gunKey(familiar) return familiar.Variant .. "/" .. familiar.InitSeed end

return function(lan, budget)
    local players = {}
    lan:RegisterState({
        id = "gun-bars", scope = "player",
        capture = function(ctx)
            local p, data = ctx.player, ctx.player:GetData()
            local state, milk = data[fireKey], data[milkKey]
            if not state and not milk then return end
            local row = { volley = state and state.FamiliarShootAnimationSequence, milk = milk }
            local guns, bytes, limit = {}, 60, math.min(6800, budget())
            for _, ent in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, -1, -1, false, false)) do
                local fam = ent:ToFamiliar()
                if fam and fam.Player and GetPtrHash(fam.Player) == GetPtrHash(p) then
                    local fields
                    for key, value in pairs(fam:GetData()) do
                        if (isCursor(key) or key == shotsKey) and type(value) == "number" then
                            fields = fields or {}
                            fields[key] = value
                        end
                    end
                    if fields then
                        local id, cost = gunKey(fam), 24
                        for key in pairs(fields) do cost = cost + #key + 12 end
                        if bytes + cost <= limit then guns[id], bytes = fields, bytes + cost end
                    end
                end
            end
            if next(guns) then row.guns = guns end
            if next(row) then return row end
        end,
        apply = function(value, ctx) players[ctx.playerId] = value end,
    })
    return function(original, self, fam, ...)
        if not lan:IsActive() or not lan:IsReady() or lan:IsAuthority() or (lan.IsLockstep and lan:IsLockstep()) or not fam or not fam.Player then
            return original(self, fam, ...)
        end
        local row = players[lan:GetPlayerId(fam.Player)]
        if not row then return original(self, fam, ...) end
        local pData, fData = fam.Player:GetData(), fam:GetData()
        local state, previousMilk = pData[fireKey], pData[milkKey]
        local values = row.guns and row.guns[gunKey(fam)]
        local saved = {}
        if values then
            for key, value in pairs(values) do
                saved[#saved + 1] = { key, fData[key] }
                fData[key] = value
            end
        end
        local previousVolley = state and state.FamiliarShootAnimationSequence
        if not state then pData[fireKey] = {} end
        pData[fireKey].FamiliarShootAnimationSequence = row.volley
        pData[milkKey] = row.milk
        local result = table.pack(pcall(original, self, fam, ...))
        pData[milkKey] = previousMilk
        pData[fireKey].FamiliarShootAnimationSequence = previousVolley
        pData[fireKey] = state
        for _, entry in ipairs(saved) do fData[entry[1]] = entry[2] end
        if not result[1] then error(result[2], 0) end
        return table.unpack(result, 2, result.n)
    end
end
