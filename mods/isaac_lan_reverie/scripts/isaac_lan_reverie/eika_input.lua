-- CuerLib polls physical buttons to decide when to stack or release rocks.
-- LAN delivers the owning player's directions to the body on the authority.
return function(mod, lan)
    return function(original, self, player, ...)
        local lockstep = lan.IsLockstep and lan:IsLockstep()
        local eika = mod.Players and mod.Players.Eika
        local inputs = mod.Lib and mod.Lib.Inputs
        if not eika or player:GetPlayerType() ~= eika.Type or not inputs or type(inputs.IsPressingShoot) ~= "function"
            or not lan:IsActive() or not lan:IsReady() or not (lan:IsAuthority() or lockstep) then
            return original(self, player, ...)
        end

        local previous = inputs.IsPressingShoot
        local body = GetPtrHash(player)
        local function pressingShoot(p)
            if GetPtrHash(p) ~= body then return previous(p) end
            if not p:AreControlsEnabled() then return false end
            if not lockstep and Options.MouseControl and p.ControllerIndex == 0 and lan:IsLocalPlayer(p)
                and Input.IsMouseBtnPressed(0) then return true end
            return p:GetShootingJoystick():LengthSquared() > 0 or p:AreOpposingShootDirectionsPressed()
        end
        inputs.IsPressingShoot = pressingShoot
        local result = table.pack(pcall(original, self, player, ...))
        if inputs.IsPressingShoot == pressingShoot then inputs.IsPressingShoot = previous end
        if not result[1] then error(result[2], 0) end
        return table.unpack(result, 2, result.n)
    end
end
