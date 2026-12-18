-- Terra indexes contracts by a process-local REPENTOGON player index. Its
-- render callbacks also read combat tables containing sprites and entities.
-- Only the values used for display cross the network.
local mistKey = "ATJ_ClosureBloodMistAttack"
local phaseKey = "ATJ_ClosureBPhasing"
local moltenKey = "ATJ_MoltenGiant"
local meleeKey = "ATJ_ClosureMelee"
local weaponFields = {
    ClosureMomsKnife = "MomsKnifeCharge",
    ClosureDeathsTouch = "DeathsTouchCharge",
    ClosureEpicFetus = "EpicFetusCharge",
}

local function packContracts(state)
    if type(state) ~= "table" or type(state.Slots) ~= "table" then return end
    local result = { state.Selected or 1 }
    for i, slot in ipairs(state.Slots) do
        if slot.Contract and slot.Contract ~= 0 then
            local unlocked = state.UnlockedContracts and state.UnlockedContracts[tostring(i)] == slot.Contract
            result[#result + 1] = { i, slot.Contract, slot.Number or 0, slot.Item or 0, unlocked or false }
        end
    end
    if #result > 1 or result[1] ~= 1 then return result end
end

local function unpackContracts(wire)
    local slots, unlocked = {}, {}
    for i = 2, #wire do
        local slot = wire[i]
        if slot[5] then unlocked[tostring(slot[1])] = slot[2] end
        slots[slot[1]] = { Contract = slot[2], Number = slot[3], Item = slot[4] }
    end
    return { Selected = wire[1], Slots = slots, UnlockedContracts = unlocked }
end

local function progress(value)
    if type(value) == "number" and value > 0 then return math.min(1, value) end
end

local function charges(mod, player)
    local data, row = player:GetData(), {}
    local mist, phase, molten = data[mistKey], data[phaseKey], data[moltenKey]
    if mist and not mist.MeleeMode then row.mist = progress(mist.ChargeProgress) end
    if phase and phase.CooldownStart and phase.CooldownEnd then
        local frame = Game():GetFrameCount()
        if phase.CooldownEnd > frame then
            row.phaseElapsed = frame - phase.CooldownStart
            row.phaseRemaining = phase.CooldownEnd - frame
        end
    end
    local melee = data[meleeKey]
    local dispatcher = mod.MeleeWeaponDispatcher
    if (molten or melee) and dispatcher and dispatcher.GetSelectedId then
        local selected = dispatcher.GetSelectedId(player)
        if selected == "MoltenGiant" and molten then
            row.molten = progress(molten.ChargeProgress)
        elseif weaponFields[selected] and melee then
            local charge = melee[weaponFields[selected]]
            row[selected] = charge and progress(charge.Progress)
        end
    end
    if type(data.LavishHoldFrames) == "number" and data.LavishHoldFrames > 0 then
        row.lavish = data.LavishHoldFrames
    end
    if next(row) then return row end
end

return function(lan, mod, contractsKey)
    local contracts, bars, visuals = {}, {}, {}
    lan:RegisterState({
        id = "contracts", scope = "player",
        capture = function(ctx)
            if mod.SaveManager.IsSessionReady() then
                local all = mod.SaveManager.GetSession(contractsKey, {})
                return packContracts(all[tostring(ctx.player:GetPlayerIndex())])
            end
        end,
        apply = function(value, ctx) contracts[ctx.playerId] = value end,
    })
    lan:RegisterState({
        id = "charge-bars", scope = "player",
        capture = function(ctx) return charges(mod, ctx.player) end,
        apply = function(value, ctx)
            bars[ctx.playerId] = value
            if not value then visuals[ctx.playerId] = nil end
        end,
    })

    local function readContracts(default)
        local result = {}
        for i = 0, Game():GetNumPlayers() - 1 do
            local p = Isaac.GetPlayer(i)
            local wire = contracts[lan:GetPlayerId(p)]
            if wire then result[tostring(p:GetPlayerIndex())] = unpackContracts(wire) end
        end
        if next(result) then return result end
        return default
    end

    local mistFields = { ChargeProgress = true, MeleeMode = true, ChargeBar = true, BarUpdateFrame = true }
    local phaseFields = { CooldownStart = true, CooldownEnd = true, Bar = true, BarUpdateFrame = true }
    local moltenFields = { ChargeProgress = true, ChargeBar = true, BarUpdateFrame = true }
    local meleeFields = { MomsKnifeCharge = true, DeathsTouchCharge = true, EpicFetusCharge = true }
    local function overlay(localState, visual, keys)
        if not localState then return visual end
        return setmetatable({}, {
            __index = function(_, key)
                if keys[key] then return visual and visual[key] end
                return localState[key]
            end,
            __newindex = function(_, key, value)
                if keys[key] then
                    if visual then visual[key] = value end
                else localState[key] = value end
            end,
        })
    end
    local function render(original, self, p, ...)
        if not p or not lan:IsActive() or lan:IsAuthority() or (lan.IsLockstep and lan:IsLockstep()) or not lan:IsReady() then
            return original(self, p, ...)
        end
        local id = lan:GetPlayerId(p)
        if not id then return original(self, p, ...) end
        local row, data = bars[id], p:GetData()
        if not row and not (data[mistKey] or data[phaseKey] or data[moltenKey] or data[meleeKey]
            or data.LavishHoldFrames) then return original(self, p, ...) end
        local visual = visuals[id]
        if row and not visual then
            visual = { mist = {}, phase = {}, molten = {}, melee = {} }
            visuals[id] = visual
        end
        local mist, phase, molten, melee, lavish =
            data[mistKey], data[phaseKey], data[moltenKey], data[meleeKey], data.LavishHoldFrames
        if row then
            visual.mist.ChargeProgress = row.mist
            visual.molten.ChargeProgress = row.molten
            if row.phaseRemaining then
                local frame = Game():GetFrameCount()
                visual.phase.CooldownStart = frame - row.phaseElapsed
                visual.phase.CooldownEnd = frame + row.phaseRemaining
            end
            for weapon, field in pairs(weaponFields) do
                if row[weapon] then
                    visual.melee[field] = visual.melee[field] or {}
                    visual.melee[field].Progress = row[weapon]
                else
                    visual.melee[field] = nil
                end
            end
        end
        data[mistKey] = overlay(mist, row and row.mist and visual.mist, mistFields)
        data[phaseKey] = overlay(phase, row and row.phaseRemaining and visual.phase, phaseFields)
        data[moltenKey] = overlay(molten, row and row.molten and visual.molten, moltenFields)
        data[meleeKey] = overlay(melee, row and next(visual.melee) and visual.melee, meleeFields)
        data.LavishHoldFrames = row and row.lavish
        local result = table.pack(pcall(original, self, p, ...))
        data[mistKey], data[phaseKey], data[moltenKey], data[meleeKey], data.LavishHoldFrames =
            mist, phase, molten, melee, lavish
        if not result[1] then error(result[2], 0) end
        return table.unpack(result, 2, result.n)
    end
    return { contracts = readContracts, render = render }
end
