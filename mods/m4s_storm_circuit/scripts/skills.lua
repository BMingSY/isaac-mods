-- Deadlines use encounter frames. Only the host counts fired tears and starts timers.
return function(hz)
    local skills = {
        personal = {
            ready = "personalReady",
            ends = "personalUntil",
            cooldown = 60 * hz,
            duration = 20 * hz,
        },
        team = { ready = "teamReady", ends = "teamUntil", cooldown = 120 * hz, duration = 20 * hz },
        sprint = {
            ready = "sprintReady",
            ends = "sprintUntil",
            cooldown = 60 * hz,
            duration = 10 * hz,
        },
    }
    local weakenedFor, protectedFor = 100 * hz, 3 * hz

    function skills.initialize(member)
        for _, skill in ipairs({ skills.personal, skills.team, skills.sprint }) do
            member[skill.ready], member[skill.ends] = 0, 0
        end
        member.shots, member.weakTier, member.weakUntil, member.graceUntil = 0, 0, 0, 0
        member.damageDownUntil, member.bleedUntil, member.bleedStacks = 0, 0, 0
    end

    function skills.charge(member, frame, skill)
        local remaining = math.max(0, member[skill.ready] - math.max(0, frame))
        return skill.cooldown - math.min(skill.cooldown, remaining)
    end

    function skills.use(state, seat, skill)
        local member = state.party[seat]
        if
            state.mode ~= "fight"
            or not member
            or member.hp == 0
            or member[skill.ready] > state.frame
        then
            return false
        end
        member[skill.ready] = state.frame + skill.cooldown
        member[skill.ends] = state.frame + skill.duration
        member.graceUntil = 0
        if skill == skills.personal then
            member.shots = 0
        end
        return true
    end

    function skills.down(member, now)
        member.weakTier = member.weakUntil > now and 2 or 1
        member.personalUntil, member.weakUntil, member.graceUntil, member.shots = 0, 0, 0, 0
        member.damageDownUntil, member.bleedUntil, member.bleedStacks, member.bleedNext =
            0, 0, 0, nil
    end

    function skills.raise(member, now)
        member.weakUntil, member.graceUntil = now + weakenedFor, now + protectedFor
    end
    function skills.damageDown(member, now)
        return (member.damageDownUntil or 0) > math.max(0, now) and 0.75 or 1
    end

    function skills.fire(state, seat, personalTear)
        local member = state.party[seat]
        if state.mode ~= "fight" or not member or member.hp == 0 then
            return 1, false
        end
        local proc = false
        if personalTear then
            member.graceUntil = 0
            if member.personalUntil > state.frame then
                member.shots = member.shots + 1
                proc = member.shots % 5 == 0
            end
        end
        local stacks = 0
        for _, ally in ipairs(state.party) do
            if ally.teamUntil > state.frame then
                stacks = stacks + 1
            end
        end
        local weakness = member.weakUntil > state.frame and (1 - 0.25 * member.weakTier) or 1
        return (proc and 3 or 1) * weakness * (1 + 0.08 * stacks) * skills.damageDown(
            member,
            state.frame
        ),
            proc
    end

    return skills
end
