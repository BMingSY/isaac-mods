local localize = include("scripts/locale")
return function(Timeline, Mechanics, Encounter, Arena, lan, settings)
    local display = {}
    local font, fontLanguage, pixel, icons, statuses, effects, flight, countdownSecond
    local combatState, releaseHUD, previousMusic, playing, lastCast, lastHit, lastRise
    local fadeFrame
    local songVolume, fadeFrames = 0.8, 4 * Timeline.hz
    local music, sounds = {}, {}
    local function translate(text)
        return localize(text, settings.language)
    end
    local white = KColor(0.96, 0.96, 1, 1)
    local mint = KColor(0.55, 1, 0.89, 1)
    local gold = KColor(1, 0.80, 0.43, 1)
    local function sprite(file)
        local loaded = Sprite()
        loaded:Load("gfx/m4s/" .. file .. ".anm2", true)
        return loaded
    end
    local function init()
        if fontLanguage ~= settings.language then
            fontLanguage = settings.language
            font = Font()
            if fontLanguage == "zh" then
                font:Load(
                    REPENTANCE_PLUS and "font/TeamMeatEx/TeamMeatEx10.fnt"
                        or "resources-dlc3.zh/font/TeamMeatFontExtended10.fnt"
                )
            end
            if not font:IsLoaded() then
                font:Load("font/pftempestasevencondensed.fnt")
            end
        end
        if not pixel then
            pixel, icons = sprite("pixel"), sprite("signals")
            statuses = sprite("statuses")
            pixel:Play("Idle", true)
            music = {
                Isaac.GetMusicIdByName("Storm Circuit - Give it All"),
                Isaac.GetMusicIdByName("Storm Circuit - A Risky Bet"),
                Isaac.GetMusicIdByName("Storm Circuit - Standby"),
            }
            sounds = {
                Isaac.GetSoundIdByName("Storm Circuit Charge"),
                Isaac.GetSoundIdByName("Storm Circuit Impact"),
                Isaac.GetSoundIdByName("Storm Circuit Revive"),
                Isaac.GetSoundIdByName("Storm Circuit Clear"),
                Isaac.GetSoundIdByName("Storm Circuit Fault"),
                Isaac.GetSoundIdByName("Storm Circuit Tick"),
            }
        end
    end
    function display.reset()
        combatState, countdownSecond = nil, nil
        if releaseHUD then
            for _, release in ipairs(releaseHUD) do
                release()
            end
            releaseHUD = nil
        end
        if
            playing
            and previousMusic
            and previousMusic > 0
            and MusicManager():GetCurrentMusicID() == playing
        then
            MusicManager():Play(previousMusic, 1)
        end
        previousMusic, playing, fadeFrame, lastCast, lastHit, lastRise =
            nil, nil, nil, nil, nil, nil
    end
    local function rect(x, y, w, h, color)
        if w <= 0 or h <= 0 then
            return
        end
        pixel.Scale = Vector(w, h)
        pixel.Color = color
        pixel:Render(Vector(x, y))
    end
    local function label(t, x, y, c, scale, center)
        t = translate(t)
        scale = scale or 0.8
        if center then
            x = x - font:GetStringWidthUTF8(t) * scale / 2
        end
        font:DrawStringScaledUTF8(t, x, y, scale, scale, c or white, 0, false)
    end
    local function enterCombat(state)
        combatState = state
        if releaseHUD then
            return
        end
        previousMusic = MusicManager():GetCurrentMusicID()
        releaseHUD = {}
        if lan.HideHUD then
            table.insert(releaseHUD, lan:HideHUD("hearts", "all"))
            table.insert(releaseHUD, lan:HideHUD("activeItem", "teammates"))
            table.insert(releaseHUD, lan:HideHUD("pocketItems", "teammates"))
            table.insert(releaseHUD, lan:HideHUD("ping", "all"))
        end
    end
    local function icon(n, pos, size, flip, frame)
        icons:SetFrame(n, frame or 0)
        icons.Scale = Vector(flip and -size or size, size)
        icons:Render(pos)
    end
    local function memberStatuses(state, seat, left, y, own)
        local member, now = state.party[seat], math.max(0, state.frame)
        if member.hp == 0 then
            return
        end
        local rows = {}
        local function add(name, ends, stacks)
            if ends and ends > now then
                rows[#rows + 1] = { name, math.ceil((ends - now) / Timeline.hz), stacks }
            end
        end
        Mechanics.raid.statuses(Mechanics, Timeline, state, seat, add)
        add("DamageDown", member.damageDownUntil)
        add("Bleed", member.bleedUntil, member.bleedStacks)
        add(member.weakTier == 2 and "brink" or "weak", member.weakUntil)
        add("lance_up", member.personalUntil)
        add("litany_up", member.teamUntil)
        add("sprint_up", member.sprintUntil)
        add("grace", member.graceUntil)
        local spacing = own and 17 or 13
        for j, entry in ipairs(rows) do
            local x = left + (j - 1) * spacing
            statuses:SetFrame(entry[1], 0)
            statuses.Scale = Vector(0.36, 0.36)
            statuses:Render(Vector(x, y))
            label(tostring(entry[2]), x, y + 4, white, 0.52, true)
            if entry[3] then
                label(tostring(entry[3]), x + 4, y - 9, gold, 0.57)
            end
        end
    end
    local bg = Color(0.06, 0.05, 0.10, 0.89)
    local bad = Color(0.96, 0.25, 0.30, 0.28)
    local safe = Color(0.23, 0.91, 0.84, 0.30)
    local purple = Color(0.66, 0.39, 0.91, 1)
    local amber = Color(0.98, 0.70, 0.32, 1)
    local function board(state, event, seat, bounds)
        local function screen(x, y)
            return Isaac.WorldToScreen(Arena.point(bounds, x, y))
        end
        local origin, br = screen(-1, -1), screen(1, 1)
        local nx, ny = bounds.columns * 2, bounds.rows * 2
        local cw, ch = (br.X - origin.X) / nx, (br.Y - origin.Y) / ny
        local firstRow = math.max(0, math.floor(-origin.Y / ch))
        local lastRow = math.min(ny - 1, math.floor((Isaac.GetScreenHeight() - origin.Y) / ch))
        local firstCol = math.max(0, math.floor(-origin.X / cw))
        local lastCol = math.min(nx - 1, math.floor((Isaac.GetScreenWidth() - origin.X) / cw))
        local mx, my, r, joltGuide
        if event.kind == "jolt" then
            if state.party[seat].hp <= 0 then
                return
            end
            joltGuide = Mechanics.raid.joltGuide(Mechanics, state, event, seat)
        else
            mx, my, r = Mechanics.marker(state, event, seat)
        end
        -- Coalesce adjacent cells into horizontal runs; all peers render only their own assignment.
        for row = firstRow, lastRow do
            local y = (row + 0.5) * 2 / ny - 1
            local start
            for col = firstCol, lastCol + 1 do
                local danger = col <= lastCol
                    and not Mechanics.guidance(
                        state,
                        event,
                        seat,
                        (col + 0.5) * 2 / nx - 1,
                        y,
                        mx,
                        my,
                        joltGuide
                    )
                if danger and not start then
                    start = col
                end
                if start and not danger then
                    rect(
                        origin.X + start * cw,
                        origin.Y + row * ch,
                        (col - start) * cw,
                        ch + 0.1,
                        bad
                    )
                    start = nil
                end
            end
        end
        if mx then
            local pos = screen(mx, my)
            local sz = r and math.min(cw * 2, ch * 2) or 5
            rect(pos.X - sz, pos.Y - 1, 2 * sz, 2, safe)
            rect(pos.X - 1, pos.Y - sz, 2, 2 * sz, safe)
            label("P" .. seat, pos.X, pos.Y - 13, mint, 0.72, true)
        end
    end
    function display.render(state, seat)
        local bounds = state and Arena.bounds()
        if combatState and not bounds then
            display.reset()
        end
        if not bounds then
            return
        end
        init()
        enterCombat(state)
        local preparing = state.mode == "countdown"
            or state.mode == "waiting"
            or state.mode == "wipe"
        local remaining = Timeline.transplant * Timeline.hz - state.frame
        local track = music[preparing and 3 or remaining <= 0 and 2 or 1]
        if track and track > 0 and playing ~= track then
            MusicManager():Play(track, songVolume)
            playing, fadeFrame = track, nil
        end
        if
            playing == music[1]
            and remaining > 0
            and remaining <= fadeFrames
            and fadeFrame ~= state.frame
        then
            MusicManager():VolumeSlide(songVolume * remaining / fadeFrames, 1)
            fadeFrame = state.frame
        end
        for i, member in ipairs(state.party) do
            if member.hp == 0 then
                local pos = Isaac.WorldToScreen(Arena.point(bounds, member.x, member.y))
                icon("Corpse", pos, 0.9)
                label("P" .. i, pos.X, pos.Y - 17, gold, 0.7, true)
            end
        end
        local w, h = Isaac.GetScreenWidth(), Isaac.GetScreenHeight()
        local x = w / 2
        local intermission = state.mode == "fight" and Encounter.cinematic(state.frame)
        local event = not intermission and Timeline.events[state.cast]
        effects = effects
            or include("scripts/stage_fx")(Timeline, Mechanics, Arena, pixel, icon, label)
        if intermission then
            flight = flight
                or include("scripts/cinematic")(
                    sprite,
                    rect,
                    Encounter,
                    Arena,
                    lan,
                    Timeline,
                    Mechanics
                )
            flight(state, bounds)
        elseif state.mode == "fight" then
            if event and state.guided then
                board(state, event, seat, bounds)
            end
            effects.huntTraces(state, bounds)
            effects.swords(state, bounds)
            if event then
                effects.draw(state, event, bounds, false, seat)
            end
            effects.fire(state, bounds)
            effects.brands(state, bounds)
            if state.resolved then
                effects.draw(state, Timeline.events[state.resolved], bounds, true, seat)
            end
        end
        local sound
        if state.cast ~= 0 and lastCast ~= state.cast then
            sound = sounds[1]
        end
        if lastHit and state.last ~= lastHit then
            local failed = ((state.miss or 0) & (1 << (seat - 1))) ~= 0
            sound = failed and sounds[5] or sounds[2]
            if state.resolved and Timeline.events[state.resolved].kind == "chargeRay" then
                local struck = ((state.raid.beamHit or 0) & (1 << (seat - 1))) ~= 0
                sound = struck and sounds[2] or nil
            end
            if
                not failed
                and state.resolved
                and (
                    Timeline.events[state.resolved].kind == "tower"
                    or Timeline.events[state.resolved].kind == "sunrise"
                    or Timeline.events[state.resolved].kind == "wave"
                )
            then
                sound = sounds[4]
            end
        end
        if lastRise and lastRise ~= state.revives then
            sound = sounds[3]
        end
        local count = state.mode == "countdown" and math.ceil(-state.frame / Timeline.hz) or nil
        if count and count ~= countdownSecond then
            sound = sounds[6]
        end
        countdownSecond = count
        if sound and sound > 0 then
            SFXManager():Play(sound, 0.45)
        end
        lastCast, lastHit, lastRise = state.cast, state.last, state.revives
        if not Game():GetHUD():IsVisible() or intermission then
            return
        end
        local bossWidth = math.min(164, w * 0.45)
        local bossLeft = x - bossWidth / 2
        rect(bossLeft, 5, bossWidth, 24, bg)
        rect(
            bossLeft + 3,
            20,
            (bossWidth - 6) * math.max(0, state.boss / Encounter.bossHealth),
            3,
            purple
        )
        label(
            string.format(
                translate("WICKED THUNDER   %02d:%02d    %d%%"),
                math.max(0, state.frame) // Timeline.hz // 60,
                math.max(0, state.frame) // Timeline.hz % 60,
                math.ceil(100 * state.boss / Encounter.bossHealth)
            ),
            bossLeft + bossWidth / 2,
            7,
            white,
            0.8,
            true
        )
        local now = math.max(0, state.frame)
        -- Keep all four rows to the right of the native counter digits and below the pocket item name.
        local left, top = math.max(61, w * 0.095), math.max(69, h * 0.26)
        local health = Color(0.90, 0.19, 0.30, 1)
        local function healthBar(i, barX, y, width, personal)
            local m = state.party[i]
            label("P" .. i, barX - 14, y - 2, i == seat and mint or white, 0.72)
            local hearts = math.max(1, math.ceil(m.maxHp / 2))
            local cell = width / hearts
            for j = 1, hearts do
                local offset = barX + (j - 1) * cell
                rect(offset, y + 2, cell - 1, personal and 6 or 5, bg)
                local fill = math.min(2, math.max(0, m.hp - (j - 1) * 2)) / 2
                rect(offset, y + 2, (cell - 1) * fill, personal and 6 or 5, health)
            end
            if personal then
                -- Sprites are center-pivoted: four pixels put the icon's left edge on the HP bar.
                memberStatuses(state, i, barX + 4, y - 11, true)
            else
                memberStatuses(state, i, barX + width + 7, y + 1, false)
            end
        end
        healthBar(seat, left + 14, top, 36, false)
        local row = 1
        for i, m in ipairs(state.party) do
            local lamp = (bossWidth - 9) / 4
            rect(
                bossLeft + 3 + (i - 1) * (lamp + 1),
                25,
                lamp,
                2,
                m.teamUntil > now and amber or Color(0.28, 0.25, 0.33, 1)
            )
            if i ~= seat then
                healthBar(i, left + 14, top + row * 17, 36, false)
                row = row + 1
            end
        end
        healthBar(seat, x - 43.5, h - 14, 87, true)
        local member = state.party[seat]
        local status
        if state.mode == "wipe" then
            status = "PARTY DOWN   /   RETRY"
        elseif state.mode == "waiting" then
            status = "Waiting for all four players"
        elseif state.mode == "victory" then
            status = "DUTY COMPLETE"
        elseif state.mode == "countdown" then
            label(tostring(math.ceil(-state.frame / Timeline.hz)), x, h / 2 - 17, gold, 2.4, true)
        elseif member.hp == 0 then
            status = "DOWN   /   A teammate can raise you"
        elseif member.held > 0 then
            status = string.format(
                translate("Raising P%d    %.1fs"),
                member.target,
                (Encounter.reviveFrames - member.held) / Timeline.hz
            )
        end
        if event and event.kind ~= "restore" then
            rect(x - 87, h - (state.guided and 79 or 68), 174, state.guided and 28 or 17, bg)
            local name = Mechanics.castName(state, event, seat)
            label(name, x, h - (state.guided and 78 or 67), gold, 0.86, true)
            if state.guided then
                label(Mechanics.hint(state, event, seat), x, h - 67, white, 0.72, true)
            end
            rect(
                x - 84,
                h - 54,
                168 * (state.frame - event.start) / math.max(1, event.hit - event.start),
                2,
                amber
            )
        end
        if status then
            local y = event and h - 95 or h - 54
            rect(x - 84, y, 168, 14, bg)
            label(status, x, y + 1, mint, 0.80, true)
        end
        local cd = math.ceil(math.max(0, member.cd - math.max(0, state.frame)) / Timeline.hz)
        label(
            cd > 0 and string.format(translate("Raise %ds"), cd) or "Raise READY",
            8,
            h - 14,
            cd > 0 and gold or mint,
            0.7
        )
    end
    return display
end
