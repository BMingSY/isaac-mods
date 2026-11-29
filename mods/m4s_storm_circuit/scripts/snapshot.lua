-- Only publish the view that clients draw. Ordered fields keep the four-player payload bounded.
local memberFields = {
    "hp",
    "maxHp",
    "cd",
    "held",
    "target",
    "x",
    "y",
    "personalUntil",
    "personalReady",
    "teamUntil",
    "teamReady",
    "sprintUntil",
    "sprintReady",
    "weakTier",
    "weakUntil",
    "graceUntil",
    "ion",
    "spark",
    "sparkEnd",
    "damageDownUntil",
    "bleedUntil",
    "bleedStacks",
}
-- Keep all four positions lossless and leave room in the LAN codec for stacked raid statuses.
local formats, originalFormat = { ">" }
for _, key in ipairs(memberFields) do
    formats[#formats + 1] = (key == "x" or key == "y") and "d" or "i8"
    if key == "sparkEnd" then
        originalFormat = table.concat(formats)
    end
end
local memberFormat = table.concat(formats)
local originalSize = string.packsize(originalFormat)
local fields = {
    "mode",
    "frame",
    "order",
    "rotation",
    "seed",
    "guided",
    "floor",
    "miss",
    "hunted",
    "bait",
    "fireAt",
    "fireMiss",
    "index",
    "cast",
    "boss",
    "last",
    "revives",
    "resolved",
    "locked",
    "puddles",
    "raid",
}
local function transfer(state, capture)
    if not state then
        return false
    end
    local view = { party = {} }
    for _, key in ipairs(fields) do
        view[key] = state[key]
    end
    for seat, member in ipairs(state.party) do
        if not capture and type(member) == "string" then
            local format = #member == originalSize and originalFormat or memberFormat
            member = table.pack(string.unpack(format, member))
            member[member.n] = nil -- unpack also returns the next byte offset
        end
        local copy = {}
        for index, key in ipairs(memberFields) do
            if capture then
                copy[index] = member[key]
            else
                copy[key] = member[index] or 0
            end
        end
        view.party[seat] = capture and string.pack(memberFormat, table.unpack(copy)) or copy
    end
    return view
end
return {
    capture = function(state)
        return transfer(state, true)
    end,
    apply = function(view)
        return transfer(view, false) or nil
    end,
}
