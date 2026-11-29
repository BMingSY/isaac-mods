-- Lua 5.3, from the mod repository root. Exercise each local HUD transition.
local root = "mods/m4s_storm_circuit/"
function include(name)
    return dofile(root .. name .. ".lua")
end
local function noop() end
function Vector(x, y)
    return { X = x, Y = y }
end
function KColor(r, g, b, a)
    return { Red = r, Green = g, Blue = b, Alpha = a }
end
Color = KColor
Options, ActiveSlot = { Language = "en" }, { SLOT_PRIMARY = 0, SLOT_SECONDARY = 1, SLOT_POCKET = 2 }
local text, rects, statuses, fonts, labels = {}, {}, {}, {}, {}
function Font()
    return {
        Load = function(self, path)
            self.path = path
            fonts[#fonts + 1] = path
        end,
        IsLoaded = function(self)
            return self.path ~= nil
        end,
        GetStringWidthUTF8 = function(_, s)
            return #s * 6
        end,
        DrawStringScaledUTF8 = function(_, s, x, y, scale, _, color)
            text[s] = { x = x, y = y, scale = scale, alpha = color.Alpha }
            labels[s] = labels[s] or {}
            table.insert(labels[s], text[s])
        end,
    }
end
function Sprite()
    return {
        Scale = Vector(1, 1),
        Load = function(self, path)
            self.path = path
        end,
        Play = noop,
        SetFrame = function(self, name)
            self.frame = name
        end,
        Render = function(self, pos)
            if self.path == "gfx/m4s/statuses.anm2" then
                statuses[self.frame] = { pos = pos, scale = self.Scale.X }
            end
            if self.Color then
                table.insert(rects, { pos = pos, width = self.Scale.X, height = self.Scale.Y, color = self.Color })
            end
        end,
    }
end
local visible, inArena, track, plays = true, false, 3, 0
local volumes = {}
local musicIDs = {
    ["Storm Circuit - Give it All"] = 9,
    ["Storm Circuit - A Risky Bet"] = 10,
    ["Storm Circuit - Standby"] = 11,
}
function Game()
    return {
        GetNumPlayers = function()
            return 4
        end,
        GetHUD = function()
            return {
                IsVisible = function()
                    return visible
                end,
            }
        end,
    }
end
function MusicManager()
    return {
        GetCurrentMusicID = function()
            return track
        end,
        Play = function(_, id)
            track = id
            plays = plays + 1
        end,
        VolumeSlide = function(_, value)
            volumes[#volumes + 1] = value
        end,
    }
end
Isaac = {
    GetScreenWidth = function()
        return 480
    end,
    GetScreenHeight = function()
        return 270
    end,
    GetMusicIdByName = function(name)
        return musicIDs[name] or 0
    end,
    GetSoundIdByName = function()
        return 0
    end,
    WorldToScreen = function(pos)
        return pos
    end,
}
local regs, total = {}, 0
local function register(key, value)
    assert(not regs[key], "duplicate HUD registration: " .. key)
    regs[key], total = value, total + 1
    return function()
        assert(regs[key])
        regs[key] = nil
    end
end
local lan = {
    GetOwnerId = function(_, actor)
        return actor.seat
    end,
    HideHUD = function(_, component, audience)
        return register(component .. "/" .. audience, true)
    end,
    OnHUDRender = function(_, component, audience, draw)
        return register(component .. "/" .. audience, draw)
    end,
}
local timeline = include("scripts/timeline")
local S = include("scripts/skills")(timeline.hz)
local encounter = include("scripts/encounter")(timeline, include("scripts/mechanics"), S)
local arena = {
    bounds = function()
        return inArena and { columns = 16, rows = 12 }
    end,
    point = function(_, x, y)
        return Vector(240 + 160 * x, 135 + 100 * y)
    end,
}
local saved, command, menuOption
ModCallbacks = { MC_EXECUTE_CMD = 1 }
local mod = {
    AddCallback = function(_, _, fn)
        command = fn
    end,
    HasData = function()
        return saved ~= nil
    end,
    LoadData = function()
        return saved
    end,
    SaveData = function(_, value)
        saved = value
    end,
}
Isaac.ConsoleOutput = noop
local makeSettings = include("scripts/settings")
local settings = makeSettings(mod)
local function registerLanguage(_, option)
    assert(not menuOption)
    menuOption = option
    return function()
        menuOption = nil
    end
end
settings.attach({ RegisterMenuSetting = registerLanguage })
local display = include("scripts/display")(
    timeline,
    include("scripts/mechanics"),
    encounter,
    arena,
    lan,
    settings
)
local state = encounter.new(0, 0)
local function render(value, seat)
    text, rects, statuses, labels = {}, {}, {}, {}
    display.render(value, seat or 2)
end
render(state)
assert(total == 0 and track == 3 and not next(text) and not next(rects))
inArena, REPENTANCE_PLUS = true, true
render(state)
assert(total == 4 and text["5"] and text["5"].scale > 2 and track == 11 and plays == 1)
for _, r in ipairs(rects) do
    assert(r.pos.Y ~= 270 / 2 - 17, "central numeral must have no backdrop")
end
assert(fonts[#fonts] == "font/TeamMeatEx/TeamMeatEx10.fnt")
command(nil, "m4slang", "en")
render(state)
assert(text["5"] and text["5"].y > 100 and fonts[#fonts] == "font/pftempestasevencondensed.fnt")
assert(saved == "en" and menuOption.selected == 2)
local stored = makeSettings({ HasData = mod.HasData, LoadData = mod.LoadData, AddCallback = noop })
assert(stored.language == "en")
menuOption.onChange(1)
render(state)
assert(saved == "zh" and text["复活就绪"])
menuOption.onChange(2)
REPENTANCE_PLUS = false
state.mode, state.frame = "fight", 120
state.party[1].maxHp, state.party[1].hp = 14, 0
state.party[2].hp, state.party[2].sprintUntil, state.party[2].sprintReady = 7, 420, 1920
render(state)
assert(
    track == 9
        and total == 4
        and regs["hearts/all"]
        and regs["activeItem/teammates"]
        and regs["ping/all"]
)
assert(text.P1 and text.P2 and text.P3 and text.P4 and not text["Sprint READY"])
assert(statuses.sprint_up and statuses.sprint_up.scale == 0.36)
local d1, d2 = text.P1.y + 4, text.P2.y + 4
local d1filled, d2fill, d1empty = 0, 0, 0
for _, r in ipairs(rects) do
    if r.pos.Y == d1 and r.color.Red == 0.90 then
        d1filled = d1filled + 1
    end
    if r.pos.Y == d1 and r.color.Red == 0.06 then
        d1empty = d1empty + 1
    end
    if r.pos.Y == d2 and r.color.Red == 0.90 then
        d2fill = d2fill + r.width
    end
end
assert(d1filled == 0 and d1empty == 7 and d2fill == 3.5 * (87 / 6 - 1))
-- Local hands and pocket are rendered in full by the native HUD.
assert(
    not regs["activeItem/local"] and not regs["pocketItems/local"] and regs["pocketItems/teammates"]
)
assert(S.use(state, 2, S.personal) and S.use(state, 2, S.team))
state.party[2].weakTier, state.party[2].weakUntil = 2, state.frame + 3000
render(state)
assert(statuses.brink and statuses.lance_up and statuses.litany_up and text["100"])
assert(
    statuses.brink.pos.X < statuses.lance_up.pos.X
        and statuses.lance_up.pos.X < statuses.litany_up.pos.X
)
REPENTANCE_PLUS = true
render(state)
for own = 1, 4 do
    render(state, own)
    local function hudLabels(i)
        local rows = {}
        for _, item in ipairs(labels["P" .. i]) do
            if item.x == 61 or item.y == 254 then
                rows[#rows + 1] = item
            end
        end
        return rows
    end
    local mine = hudLabels(own)
    assert(#mine == 2 and mine[1].x >= 60 and mine[1].y >= 65 and mine[2].y > 245)
    local last = mine[1].y
    for i = 1, 4 do
        if i ~= own then
            local row = hudLabels(i)
            assert(#row == 1 and row[1].x == mine[1].x and row[1].y > last)
            last = row[1].y
        end
    end
end
render(state)
assert(statuses.brink.pos.X == 480 / 2 - 87 / 2 + 4)
REPENTANCE_PLUS = false
visible = false
render(state)
assert(not text.P2 and not next(rects) and track == 9)
state.frame = timeline.transplant * timeline.hz - 2 * timeline.hz
render(state)
render(state)
assert(track == 9 and plays == 2 and #volumes == 1 and math.abs(volumes[1] - 0.4) < 0.001)
state.frame = timeline.transplant * timeline.hz - 1
render(state)
assert(track == 9 and volumes[2] > 0 and volumes[2] < 0.01)
state.frame = timeline.transplant * timeline.hz
render(state)
assert(track == 10 and plays == 3)
state.frame = timeline.secondForm * timeline.hz
render(state)
render(state)
assert(track == 10 and plays == 3)
display.reset()
display.reset()
assert(not next(regs) and not visible and track == 3)
visible = true
render(encounter.new(0, 0))
assert(total == 8 and track == 11)
inArena = false
render(state)
assert(not next(regs) and track == 3)
inArena = true
render(state)
render(nil)
assert(not next(regs))
-- Both challenge entries use identical tell geometry. Only easy paints the answer.
for _, guided in ipairs({ true, false }) do
    local pull = encounter.new(0, 0, 9, guided)
    for i, e in ipairs(timeline.events) do
        if e.kind == "fork" then
            pull.mode, pull.frame, pull.cast = "fight", e.start + 1, i
            pull.raid.forkMask, pull.raid.forkEnd = 3, e.hit
            break
        end
    end
    for i, m in ipairs(pull.party) do
        m.x, m.y = (i - 2.5) * 0.26, 0.2
    end
    render(pull)
    local shaded, marker, telegraph = false, false, false
    for _, r in ipairs(rects) do
        local c = r.color
        if c.Red == 0.96 and c.Green == 0.25 then
            shaded = true
        end
        if c.Red == 0.23 and c.Green == 0.91 then
            marker = true
        end
        if c.Red == 0.98 and c.Blue == 0.78 then
            telegraph = true
        end
    end
    assert(
        shaded == guided
            and marker == guided
            and (
                    text[include("scripts/mechanics").hint(pull, timeline.events[pull.cast], 2)]
                    ~= nil
                )
                == guided
    )
    assert(text["Witch Hunt + Forked Lightning"] and telegraph)
end
local jolt = encounter.new(0, 0, 9, true)
for i, e in ipairs(timeline.events) do
    if e.kind == "jolt" then
        jolt.mode, jolt.frame, jolt.cast = "fight", e.start + 1, i
        break
    end
end
local coords = { { -0.15, 0 }, { -0.17, 0 }, { 0.62, 0.35 }, { 0.66, -0.35 } }
for seat, point in ipairs(coords) do
    jolt.party[seat].x, jolt.party[seat].y = point[1], point[2]
end
local function shaded(x, y)
    local pt = arena.point(nil, x, y)
    for _, r in ipairs(rects) do
        if r.color.Red == 0.96 and r.color.Green == 0.25
            and pt.X >= r.pos.X and pt.X < r.pos.X + r.width
            and pt.Y >= r.pos.Y and pt.Y < r.pos.Y + r.height then
            return true
        end
    end
    return false
end
for seat = 1, 4 do
    render(jolt, seat)
    assert(not shaded(coords[seat][1], coords[seat][2]))
    assert(shaded(-0.8, 0) and not shaded(0.7, 0.6))
    for _, r in ipairs(rects) do
        assert(r.color.Red ~= 0.23 or r.color.Green ~= 0.91, "fixed Jolt marker")
    end
end
jolt.guided = false
render(jolt)
assert(not shaded(-0.8, 0))

local injured = encounter.new(0, 0)
injured.mode, injured.frame = "fight", 450
injured.party[2].damageDownUntil, injured.party[2].bleedUntil, injured.party[2].bleedStacks =
    1350, 900, 2
injured.raid.joltUntil = { 0, 600, 0, 0 }
render(injured, 2)
assert(
    statuses.DamageDown
        and statuses.Bleed
        and statuses.MagicVulnerable
        and text["30"]
        and text["15"]
)
injured.frame = 1350
render(injured, 2)
assert(not statuses.DamageDown and not statuses.MagicVulnerable and not statuses.Bleed)
print(
    "PASS direct countdown HUD, native active meters and compact buffs, downed and half-heart bars, HUD visibility and release"
)

Isaac.GetPlayer = function(index)
    return { GetSprite = Sprite, seat = index + 1 }
end
local drawMechanic = include("scripts/mechanics")
local localize = include("scripts/locale")
for _, guided in ipairs({ true, false }) do
    local raid = encounter.new(0, 0, 19, guided)
    raid.mode = "fight"
    for index, event in ipairs(timeline.events) do
        raid.cast, raid.frame, raid.resolved = index, event.start + 1, nil
        assert(
            localize(event.name, "zh") ~= event.name and localize(event.name, "en") == event.name
        )
        for i, p in ipairs(raid.party) do
            local hint = drawMechanic.hint(raid, event, i)
            assert(localize(hint, "zh") ~= hint and localize(hint, "en") == hint)
            local x, y = drawMechanic.marker(raid, event, i)
            p.x, p.y = x or (i - 2.5) * 0.30, y or 0.27
        end
        render(raid)
        raid.locked = {}
        for i, p in ipairs(raid.party) do
            raid.locked[i] = { p.x, p.y }
        end
        raid.frame, raid.last, raid.cast, raid.resolved = event.hit + 2, event.hit, 0, index
        raid.miss = index % 16
        render(raid)
        if event.kind == "collapse" then
            raid.floor = drawMechanic.pattern.strip(raid) < 0 and "West" or "East"
        elseif event.kind == "split" then
            raid.floor = "Split"
        elseif event.kind == "restore" then
            raid.floor = "Full"
        end
    end
    raid.frame, raid.resolved = math.floor(timeline.landing * timeline.hz) + 10, nil
    render(raid)
end
print(
    "PASS tells, directional weapons and impact effects for every cast in both modes, including the landing cutscene"
)

-- A hard-mode player can count each actual hit without seeing advance rays or a blast footprint.
do
    local C = drawMechanic.raid.capacitors
    local segments, struck = {}, {}
    local arena = { point = function(_, x, y) return Vector(x * 320, y * 240) end }
    local fx = include("scripts/stage_fx")(timeline, drawMechanic, arena, {
        Render = function(sprite) segments[#segments + 1] = sprite.Scale.X end,
    }, function(name, pos)
        if name == "LightningImpact" then struck[("%.3f,%.3f"):format(pos.X, pos.Y)] = true end
    end, noop)
    local function capture(s, e, hit)
        segments, struck = {}, {}
        fx.draw(s, e, {}, hit, 1)
        local longest = 0
        for _, length in ipairs(segments) do longest = math.max(longest, length) end
        return longest
    end
    local grant, beam, drop
    for _, e in ipairs(timeline.events) do
        if e.kind == "capacitors" then grant = e end
        if e.kind == "chargeRay" and e.pattern == 0 then beam = e end
        if e.kind == "chargeDrop" and e.pattern == 0 then drop = e end
    end
    for _, guided in ipairs({false, true}) do
        local s = encounter.new(0, 0, 1, guided)
        s.frame, s.last, s.locked = beam.hit - 5, beam.hit, {}
        drawMechanic.raid.hit(drawMechanic, s, grant)
        for i,p in ipairs(s.party) do
            p.x,p.y = drawMechanic.marker(s,beam,i)
            s.locked[i] = {p.x,p.y}
        end
        -- Give a nominally unmarked seat a collateral hit past P2, away from P3's ray.
        local p=s.party[1]
        p.x,p.y=s.party[2].x*1.25,s.party[2].y*1.25
        s.locked[1]={p.x,p.y}
        assert((capture(s,beam,false)>350)==guided)
        drawMechanic.raid.hit(drawMechanic,s,beam)
        s.frame=beam.hit+2
        assert(capture(s,beam,true)>350)
        for i, player in ipairs(s.party) do
            local at = ("%.3f,%.3f"):format(player.x * 320, player.y * 240)
            assert((struck[at] == true) == (i <= 3))
        end
        assert(not C.target(s,0,1))
        for i,m in ipairs(s.party) do
            m.spark = i == 1 and 3 or 2
            m.x,m.y = drawMechanic.marker(s,drop,i)
            s.locked[i]={m.x,m.y}
        end
        s.frame,s.last=drop.hit-2,drop.hit
        assert((capture(s,drop,false)>110)==guided)
        drawMechanic.raid.hit(drawMechanic,s,drop)
        s.frame=drop.hit+2
        assert(capture(s,drop,true)>110)
    end
end

-- Read the endpoints the renderer actually draws and replay them against the encounter.
do
    local rods, targets, paths = {}, {}, {}
    local function key(x, y)
        return ("%d,%d"):format(math.floor(x + 0.5), math.floor(y + 0.5))
    end
    local function drawIcon(name, pos)
        local at = key(pos.X, pos.Y)
        if name == "Sword" then rods[at] = true end
        if name == "Spark" then targets[at] = true end
    end
    local function segment(sprite, pos)
        local dx = sprite.Scale.X * math.cos(math.rad(sprite.Rotation))
        local dy = sprite.Scale.X * math.sin(math.rad(sprite.Rotation))
        local dest = key(pos.X + dx, pos.Y + dy)
        if rods[dest] and sprite.Scale.X > 110 then
            paths[dest] = key(pos.X, pos.Y)
        end
    end
    local arena = { point = function(_, x, y) return Vector(x * 320, y * 240) end }
    local fx = include("scripts/stage_fx")(timeline, drawMechanic, arena, { Render = segment }, drawIcon, noop)
    local windup, hits
    hits = {}
    for _, e in ipairs(timeline.events) do
        if e.kind == "chainTell" then windup = e end
        if e.kind == "chain" then hits[#hits + 1] = e end
    end
    for seed = 0, 1 do
        local state = encounter.new(0, 0, seed, false)
        state.floor, state.frame, state.locked = "Split", windup.start, { {}, {}, {}, {} }
        fx.swords(state, {})
        local count = 0
        for _ in pairs(rods) do count = count + 1 end
        assert(count == 8)
        local ox, oy = drawMechanic.anchor(state, windup)
        local prior = { [key(320 * ox, 240 * oy)] = true }
        local previews = {}
        for beat = 1, 8 do
            targets, paths = {}, {}
            state.frame = windup.start + (beat - 1) * 60 + 15
            fx.draw(state, windup, {}, false, 1)
            local used, n = {}, 0
            for at in pairs(targets) do
                n = n + 1
                local from = paths[at]
                assert(rods[at] and prior[from] and (beat == 1 or not used[from]))
                used[from] = true
            end
            assert(n == 3)
            for at in pairs(prior) do assert(used[at]) end
            previews[beat], prior = targets, targets
        end
        for beat, e in ipairs(hits) do
            targets = {}
            state.frame, state.last = e.hit - 2, e.hit
            fx.draw(state, e, {}, false, 1)
            assert(next(targets) == nil)
            state.frame = e.hit + 2
            fx.draw(state, e, {}, true, 1)
            for at in pairs(previews[beat]) do assert(targets[at]) end
            for at in pairs(targets) do assert(previews[beat][at]) end
        end
    end
    print("PASS first arrows from the boss, seven sword-to-sword relays and eight matching three-circle impacts")
end

-- The native camera may expose only one Isaac while all four party members are in the shot.
local shot = {}
local function shotSprite(name)
    return {
        Scale = Vector(1, 1),
        SetFrame = function(self, animation)
            self.animation = animation
        end,
        Render = function(self, pos)
            local key = self.animation or name
            shot[key] = shot[key] or {}
            table.insert(shot[key], pos)
        end,
    }
end
Game = function()
    return {
        GetNumPlayers = function()
            return 1
        end,
    }
end
local actor = {
    seat = 2,
    GetSprite = function()
        return shotSprite("Isaac")
    end,
}
Isaac.GetPlayer = function(index)
    assert(index == 0)
    return actor
end
local transfer =
    include("scripts/cinematic")(shotSprite, noop, encounter, arena, lan, timeline, drawMechanic)
local raid = encounter.new(0, 0, 19, true)
raid.locked = {}
for i, member in ipairs(raid.party) do
    raid.locked[i] = { 0, 0.6 }
    member.x, member.y = encounter.landingPoint(0, 0.6, i)
end
for i, event in ipairs(timeline.events) do
    if event.name == "Cross Tail Switch" then
        raid.index = i
    end
end
raid.mode, raid.floor = "fight", "Fractured"
for _, second in ipairs({ timeline.shift + 1, timeline.landing + 1, timeline.arrival + 2 }) do
    shot = {}
    raid.frame = math.floor(second * timeline.hz)
    transfer(raid, arena.bounds())
    assert(#shot.Idle == 1 and #shot.Fractured == 1)
    assert(#shot.Isaac == 4 and (shot.EmergeII ~= nil) == (second >= timeline.arrival))
    local unique = {}
    for _, pos in ipairs(shot.Isaac) do
        local key = ("%f,%f"):format(pos.X, pos.Y)
        assert(not unique[key], "Party members overlap in the shared shot")
        unique[key] = true
    end
    if shot.EmergeII then
        assert(#shot.EmergeII == 1 and shot.EmergeII[1].Y < shot.Isaac[1].Y)
    end
end
raid.party[3].hp, shot = 0, {}
transfer(raid, arena.bounds())
assert(#shot.Isaac == 3 and #shot.Corpse == 1)
print(
    "PASS four-party transfer, empty south deck, delayed north entrance and corpse in a single-player view"
)
