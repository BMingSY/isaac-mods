-- One windup, target and recovery per volley. A cast interrupts the entire sequence.
local ordnance = {}
local patterns = {
    single = { windup = 7, speed = 6.4, angles = { 0 }, gapMin = 36, gapMax = 51 },
    fan = { windup = 9, speed = 4.9, angles = { -23, 0, 23 }, gapMin = 54, gapMax = 69 },
    homing = { windup = 12, speed = 3.8, angles = { 0 }, gapMin = 72, gapMax = 90 },
}
ordnance.trackingFrames = 24

function ordnance.step(cycle, state, random)
    local now = state.frame
    if cycle.target and state.party[cycle.target].hp == 0 then
        cycle.target, cycle.fireAt = nil, nil
    end
    if not cycle.target or (not cycle.fireAt and now >= cycle.nextAt - patterns.homing.windup) then
        local living = {}
        for seat, member in ipairs(state.party) do
            if member.hp > 0 then
                living[#living + 1] = seat
            end
        end
        if #living == 0 then
            return
        end
        cycle.target = living[1 + random(#living)]
        local roll = random(100)
        cycle.kind = roll < 50 and "single" or roll < 85 and "fan" or "homing"
        cycle.fireAt = math.max(cycle.nextAt or now, now + patterns[cycle.kind].windup)
    end
    local spec = patterns[cycle.kind]
    if cycle.fireAt and now >= cycle.fireAt then
        cycle.fireAt = nil
        cycle.nextAt = now + spec.gapMin + random(1 + spec.gapMax - spec.gapMin)
        return cycle.target, cycle.kind, spec
    end
    return cycle.target, cycle.fireAt and now >= cycle.fireAt - spec.windup and cycle.kind or nil
end

function ordnance.steer(current, desired)
    local difference = (desired - current + 180) % 360 - 180
    return current + math.max(-4.5, math.min(4.5, difference))
end
return ordnance
