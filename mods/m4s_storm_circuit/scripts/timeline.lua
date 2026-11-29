-- Times are impact seconds relative to pull. Closely spaced follow-ups get their
-- own tells. Resolve the current cast before opening the next telegraph.
local timeline = {
    hz = 30,
    transplant = 313.7,
    shift = 383.9,
    landing = 387,
    arrival = 391.5,
    secondForm = 396,
    crossTail = 408.1,
    enrage = 804.5,
    events = {},
}
timeline.sunrise = { brand = 684.7, first = 704, second = 720.6 }
timeline.chain = { swords = 589, links = 8, firstHit = 610.1, interval = 2.7 }
local function cast(at, lead, name, kind, pattern, anchor, group)
    local events = timeline.events
    local previous = events[#events]
    local hit = math.floor(at * timeline.hz + 0.5)
    events[#events + 1] = {
        start = math.max(
            previous and previous.hit + 1 or 0,
            hit - math.floor(lead * timeline.hz + 0.5)
        ),
        hit = hit,
        name = name,
        kind = kind,
        pattern = pattern or 0,
        anchor = anchor or (at >= timeline.secondForm and "north" or "center"),
        group = group or hit,
    }
    return events[#events]
end
cast(15.6, 5, "Wrath of Zeus", "pulse")
cast(38.2, 7.3, "Bewitching Flight", "flight", 0, "north")
cast(49.6, 7, "Electrifying Witch Hunt", "electrifying")
cast(57.6, 6, "Witch Hunt + Forked Lightning", "fork")
for i, t in ipairs({ 74.7, 78.1, 81.5, 84.9 }) do
    cast(t, i == 1 and 7 or 3.3, "Witch Hunt", "ring", i - 1, "center", 74)
end
cast(98.4, 5, "Wrath of Zeus", "pulse")
cast(109.7, 4, "Electrope Edge", "charge")
for i, t in ipairs({ 117.9, 119.4, 120.9 }) do
    cast(t, i == 1 and 4 or 1.4, "Witchgleam", "mineTell", i)
end
cast(134.4, 8, "Sidewise Spark", "mine", 0, "center", 110)
cast(142.6, 5, "Wicked Jolt", "jolt", 0)
cast(145.7, 3, "Wicked Jolt", "jolt", 1)
local condenser = cast(157, 4, "Electrope Edge", "capacitors")
for i, t in ipairs({ 164.2, 165.7, 167.2, 168.7 }) do
    cast(t, i == 1 and 5 or 1.45, "Witchgleam", "chargeRay", i - 1)
end
cast(172.1, 3.3, "Lightning Cage", "cageTell")
condenser.shortEnd = cast(179.9, 5, "Spark", "chargeDrop", 0).hit
cast(180.57, 0.6, "Lightning Cage", "cage")
cast(189.2, 6, "Sidewise Spark", "halve", 0)
condenser.longEnd = cast(199.8, 6, "Spark", "chargeDrop", 1).hit
cast(200.47, 0.6, "Lightning Cage", "cage", 1)
for i = 0, 5 do
    cast(206.4 + i, i == 0 and 5 or 0.95, "Wicked Bolt", "raidStack", i, "center", 206)
end
cast(230, 8, "Stampeding Thunder", "barrage", 0, "north")
for i, t in ipairs({ 232, 233, 234, 235, 236 }) do
    cast(t, 0.95, "Stampeding Thunder", "barrage", i, "north")
end
cast(239, 2.9, "Stampeding Thunder", "collapse", 0, "north")
for i, t in ipairs({ 249.2, 262.3, 275.3 }) do
    cast(t, 6, "Electron Stream", "polarity", i - 1)
    cast(t + 5.1, 4, "Axe Current", "electron", i - 1)
end
cast(284, 3, "Platform restored", "restore")
cast(288.7, 5, "Wicked Jolt", "jolt", 0)
cast(291.8, 3, "Wicked Jolt", "jolt", 1)
cast(timeline.transplant, 9, "Electrope Transplant", "shift")
for wave, first in ipairs({ 323.9, 349.9 }) do
    for beat = 1, 7 do
        local name = beat == 5 and "Conduction Point"
            or beat == 6 and "Forked Fissures"
            or "Fulminous Field"
        cast(
            first + ({ 0, 3, 6, 7.5, 9, 12, 15 })[beat],
            beat == 1 and 5 or 2.9,
            name,
            "wave",
            beat,
            "center",
            wave
        )
    end
end
cast(375.2, 5, "Soulshock", "pulse")
cast(378.5, 2, "Impact", "pulse")
cast(381.2, 2, "Impact", "pulse")
cast(timeline.shift, 2.6, "Cannonbolt", "launch")
for i, offset in ipairs({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9.5 }) do
    cast(
        timeline.crossTail + offset,
        i == 1 and 5 or 0.95,
        "Cross Tail Switch",
        "pulse",
        i - 1,
        "north",
        408
    )
end
for beat, at in ipairs({ 426, 427.6, 429, 430.6 }) do
    cast(at, beat == 1 and 7 or 1.5, "Wicked Blaze", "exaflare", beat, "north", 426)
end
cast(437.2, 6, "Wicked Special", "claw", 0, "north")
for i, t in ipairs({ 453.1, 462.6 }) do
    cast(t, 6, "Mustard Bomb", i == 1 and "bombLine" or "bombPass", 0)
end
cast(470.7, 4, "Aetherial Conversion", "tailTell", 0, "north", 479)
for i, t in ipairs({ 479.8, 483.8 }) do
    cast(t, i == 1 and 8 or 3.9, "Tail Thrust", "tail", i - 1, "north", 479)
end
cast(500.9, 5, "Azure Thunder", "pulse")
cast(507, 4, "Twilight Sabbath", "twilightTell", 0)
cast(515.1, 6, "Wicked Fire", "bait")
cast(518.1, 2.9, "Sidewise Spark", "puddles", 0)
cast(526.2, 6, "Wicked Special", "clones", 1)
cast(536.4, 5, "Midnight Sabbath", "midnightTell")
cast(547.5, 7, "Wicked Flare", "replicas", 0, "north", 547)
cast(551.5, 3.9, "Wicked Spark", "replicas", 1, "north", 547)
cast(556.5, 4.9, "Wicked Special", "claw", 1, "north")
cast(563.6, 5, "Wicked Thunder", "pulse")
cast(574, 5, "Aetherial Conversion", "tailTell", 0, "north", 637)
cast(583.9, 7, "Flame Slash", "split")
local chain = timeline.chain
cast(chain.swords, 4.9, "Raining Swords", "tower")
cast(chain.firstHit - 0.8, 16, "Chain Lightning", "chainTell")
timeline.events[#timeline.events].links = chain.links
for beat = 0, chain.links - 1 do
    cast(chain.firstHit + beat * chain.interval, chain.interval, "Chain Lightning", "chain", beat)
end
cast(chain.firstHit + (chain.links - 1) * chain.interval + 1, 1, "Platform restored", "restore")
for i, t in ipairs({ 637.2, 641.2 }) do
    cast(t, i == 1 and 5 or 3.9, "Tail Thrust", "tail", i - 1, "north", 637)
end
for i, t in ipairs({ 653.1, 662.8 }) do
    cast(t, 6, "Mustard Bomb", i == 1 and "bombLine" or "bombPass", 1)
end
cast(671, 5, "Aetherial Conversion", "tailTell", 0, "north", 727)
cast(678.6, 5, "Azure Thunder", "pulse")
cast(timeline.sunrise.brand, 4, "Ion Cluster", "brand")
cast(690.8, 4, "Sunrise Sabbath", "charge")
cast(timeline.sunrise.first, 10, "Soaring Soulpress", "sunrise", 0)
cast(711.8, 5, "Wicked Special", "claw", 0, "north")
cast(timeline.sunrise.second, 8, "Soaring Soulpress", "sunrise", 1)
for i, t in ipairs({ 727.9, 731.9 }) do
    cast(t, i == 1 and 5 or 3.9, "Tail Thrust", "tail", i - 1, "north", 727)
end
for i, t in ipairs({ 743.1, 760, 776.9 }) do
    cast(t, 6, "Sword Quiver", "sword", i - 1, "north")
    cast(t + ({ 8.7, 8.8, 8.7 })[i], 4.5, "Burst / Laceration", "swordPair", i - 1, "north")
end
cast(timeline.enrage, 12, "Wicked Thunder / ENRAGE", "enrage", 0, "north")
return timeline
