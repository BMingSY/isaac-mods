-- Terra normally advances the selected slot in its HUD callback. The host
-- still receives each guest's real drop button when it cannot draw that HUD.
return function(target, lan, save, key)
    local mod, pending, previous = target.mod, {}, {}
    local contracts = mod.ClosureContracts
    if not contracts or type(contracts.GetActiveSlotCount) ~= "function" or type(contracts.IsSlotAvailable) ~= "function" then return end
    local function sample(_, player)
        if not lan:IsActive() or not lan:IsReady() then return end
        local frames = lan.IsLockstep and lan:IsLockstep()
        if not frames and (not lan:IsAuthority() or lan:IsLocalPlayer(player)) then return end
        local id = lan:GetPlayerId(player)
        if not id then return end
        if not save.IsSessionReady() or (not frames and Game():IsPaused()) or not player.ControlsEnabled or player:IsCoopGhost() then
            pending[id], previous[id] = nil, nil
            return
        end
        local all = save.GetSession(key, {})
        local state = all[tostring(player:GetPlayerIndex())]
        if not state or not state.Slots or not state.Selected then pending[id], previous[id] = nil, nil; return end
        local selected, frame = state.Selected, Game():GetFrameCount()
        local press = pending[id]
        if Input.IsActionPressed(ButtonAction.ACTION_DROP, player.ControllerIndex) then
            if not press then
                local index = previous[id] or selected
                local slot = state.Slots[index]
                local definition = slot and contracts.Contracts and contracts.Contracts[slot.Contract]
                pending[id] = { from = index, frame = frame, hold = definition and definition.DropHoldFrames }
            end
        elseif press then
            pending[id] = nil
            -- Upstream may already have consumed this press in a shared room.
            -- Long holds retain their original contract-specific action.
            if selected == press.from and (not press.hold or frame - press.frame < press.hold) then
                local count, visible = contracts.GetActiveSlotCount(player), false
                for index = 1, count do
                    local slot = state.Slots[index]
                    if slot and slot.Contract ~= 0 then visible = true; break end
                end
                if visible or player:GetPlayerType() == Isaac.GetPlayerTypeByName("Closure", false) then
                    for offset = 1, count - 1 do
                        local index = (selected + offset - 1) % count + 1
                        if state.Slots[index] and contracts.IsSlotAvailable(state, index, count) then
                            state.Selected = index
                            save.SetSession(key, all)
                            break
                        end
                    end
                end
            end
        end
        previous[id] = state.Selected
    end
    mod:AddCallback(ModCallbacks.MC_POST_PEFFECT_UPDATE, sample)
    target.addCleanup(function() mod:RemoveCallback(ModCallbacks.MC_POST_PEFFECT_UPDATE, sample) end)
    lan:On("StateReset", function() pending, previous = {}, {} end)
end
