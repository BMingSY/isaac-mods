-- Run from the repository root with lua tests/lan_hud.lua.
function include(name) return dofile("mods/isaac_lan_hud/" .. name .. ".lua") end
PlayerType = {
    PLAYER_ISAAC = 0, PLAYER_MAGDALENE = 1, PLAYER_THELOST = 10, PLAYER_KEEPER = 14,
    PLAYER_THEFORGOTTEN = 16, PLAYER_THESOUL = 17,
    PLAYER_JACOB = 19, PLAYER_ESAU = 20, PLAYER_ISAAC_B = 21, PLAYER_CAIN_B = 23,
    PLAYER_BLUEBABY_B = 25, PLAYER_THELOST_B = 31, PLAYER_KEEPER_B = 33, PLAYER_THESOUL_B = 40,
}
CollectibleType = { COLLECTIBLE_BAG_OF_CRAFTING = 710, COLLECTIBLE_HOLY_MANTLE = 313 }
Card = {
    CARD_STARS = 18, CARD_CRACKED_KEY = 78, CARD_QUEEN_OF_HEARTS = 79, CARD_WILD = 80,
    RUNE_HAGALAZ = 32, RUNE_BLANK = 40, RUNE_BLACK = 41, RUNE_SHARD = 55,
    CARD_SOUL_ISAAC = 81, CARD_SOUL_JACOB = 97, CARD_REVERSE_FOOL = 56, CARD_REVERSE_WORLD = 77, NUM_CARDS = 98,
}
PillColor = { PILL_GIANT_FLAG = 2048, PILL_COLOR_MASK = 2047 }
TrinketType = { TRINKET_GOLDEN_FLAG = 32768, TRINKET_ID_MASK = 32767 }
ItemConfig = { CHARGE_NORMAL = 0 }
local M = include("scripts/lan_hud/model")
local function body(owner, kind, mine, sub)
    local p = {
        ownerId = owner, playerId = "p" .. owner .. ":" .. (sub or 1),
        isLocal = mine or false, playerType = kind or 0,
        health = {
            red = 24, maxRed = 24, bone = 0, rotten = 0, golden = 0, eternal = 0,
            broken = 0, blackMask = 0, soul = 0,
        },
        activeItems = {}, trinkets = {}, pocketItems = {},
    }
    for i = 0, 3 do
        p.activeItems[i + 1] = { slot = i, id = 0, charge = i, maxCharge = 6, chargeType = 0, batteryCharge = 0 }
        p.pocketItems[i + 1] = { slot = i, kind = "empty", id = 0 }
        if i < 2 then p.trinkets[i + 1] = { slot = i, id = 0 } end
    end
    return p
end

local me = body(2, PlayerType.PLAYER_MAGDALENE, true)
local h = me.health
assert(M.health(me).current == "12" and M.health(me).maximum == "/12")
h.red, h.maxRed = 35, 36
assert(M.health(me).current == "17.5" and M.health(me).maximum == "/18")
h.red, h.maxRed, h.soul, h.blackMask = 11, 14, 9, 0x18
local hp = M.health(me)
assert(hp.total == "10" and hp.maximum == "/7" and hp.current == "5.5")
assert(#hp.souls == 5 and not hp.souls[3].black and hp.souls[4].black and hp.souls[5].half)
h.red, h.maxRed, h.soul, h.blackMask = 0, 0, 36, 1 << 17
hp = M.health(me)
assert(not hp.current and #hp.souls == 18 and hp.souls[18].black)
h.red, h.maxRed, h.soul, h.bone, h.rotten, h.golden = 7, 6, 0, 1, 1, 1
hp = M.health(me)
assert(hp.maximum == "/4" and hp.current == "3.5" and hp.total == "3.5" and #hp.badges == 3)
assert(not hp.onlyShells)
h.red, h.maxRed = 0, 0
assert(M.health(me).onlyShells and M.health(me).bone == 1)
me.unknown = true
assert(M.health(me).status == "?" and not M.health(me).total)
me.unknown, me.isGhost = false, true
assert(M.health(me).status == "GHOST")
assert(M.health(body(1, PlayerType.PLAYER_THELOST)).status == "LOST")
assert(M.health(body(1, PlayerType.PLAYER_KEEPER)).coin)
assert(not M.roster({ body(1) }))

me = body(2, PlayerType.PLAYER_ISAAC_B, true)
me.activeItems[1].id, me.activeItems[2].id, me.activeItems[3].id = 105, 34, 45
me.pocketItems[1] = { slot = 0, id = 18, kind = "card" }
me.pocketItems[2] = { slot = 1, id = 45, kind = "activeItem", activeSlot = 2 }
me.trinkets[1].id = 32769
local team = { body(1), me, body(4), body(3) }
local model = M.roster(team)
local p = model.players[1]
assert(p.owner == 2 and model.players[2].owner == 1 and model.players[3].owner == 3)
assert(p.inventory and #p.actives == 2 and p.actives[2].charge == 1)
assert(#p.pockets == 2 and p.pockets[1].kind == "card" and p.pockets[2].active.charge == 2)
me.pocketItems[1], me.pocketItems[2] = me.pocketItems[2], me.pocketItems[1]
assert(M.roster(team).players[1].pockets[1].id == 45)
local cain = body(1, PlayerType.PLAYER_CAIN_B, true)
cain.component = "pocketItems"
assert(not M.replaces(M.roster({ cain }), cain))
local ordinary = body(1, 0, true)
ordinary.component = "pocketItems"
ordinary.pocketItems[1] = { kind = "card", slot = 0, id = 200 }
assert(not M.replaces(M.roster({ ordinary }), ordinary))
ordinary.activeItems[1].id = CollectibleType.COLLECTIBLE_BAG_OF_CRAFTING
ordinary.component, ordinary.activeItem = "activeItem", ordinary.activeItems[1]
assert(not M.replaces(M.roster({ ordinary }), ordinary))
local jacob, esau = body(1, 19, true), body(1, 20, true, 2)
local pair = M.roster({ esau, jacob })
M.layout(pair, 426, 1)
assert(pair.players[2].second and pair.players[2].h == pair.players[1].h)
assert(pair.players[2].w == 106 and pair.players[2].y > pair.players[1].y + pair.players[1].h)
assert(not M.replaces(model, jacob))

local api = { GetPlayerId = function() return "p1:1" end }
local sub = setmetatable({
    GetPlayerType = function() return PlayerType.PLAYER_THESOUL end,
    GetSoulHearts = function() return 7 end,
}, { __index = function() return function() return 0 end end })
local forgotten = body(1, PlayerType.PLAYER_THEFORGOTTEN, true)
local player = { GetSubPlayer = function() return sub end }
local forms = M.roster({ forgotten })
M.localDetails(forms, { player }, api)
assert(forms.players[2].alternate and forms.players[2].hp.total == "3.5")
forgotten.unknown = true
forms = M.roster({ forgotten })
M.localDetails(forms, { player }, api)
assert(#forms.players == 1 and forms.players[1].hp.status == "?")
local lost = M.roster({ body(1, PlayerType.PLAYER_THELOST, true) })
function player:GetEffects() return { HasCollectibleEffect = function(_, id) return id == 313 end } end
M.localDetails(lost, { player }, api)
assert(lost.players[1].hp.mantle)
for _, size in ipairs({ 4, 8, 16 }) do
    local roster = { me }
    for i = 1, size - 1 do roster[i + 1] = body((i % 8) + 1, 20, false, i + 1) end
    for _, width in ipairs({ 320, 426, 512 }) do
        for _, offset in ipairs({ 0, 1 }) do
            local m = M.roster(roster)
            M.layout(m, width, offset)
            for i, a in ipairs(m.players) do
                assert(a.x >= 0 and a.x + a.w <= width - 80 and a.w > 30)
                for j = i + 1, #m.players do
                    local b = m.players[j]
                    assert(a.x + a.w <= b.x or a.y + a.h <= b.y or b.x + b.w <= a.x or b.y + b.h <= a.y)
                end
            end
        end
    end
end

-- Exercise the real entry point and drawing code with fake engine primitives.
local callbacks, labels, events, visible, stored, reads = {}, {}, {}, true, nil, 0
local lan, mod = {}, {}
function RegisterMod() return mod end
function mod:HasData() return stored ~= nil end
function mod:LoadData() return stored end
function mod:SaveData(value) stored = value end
dofile("mods/isaac_lan_hud/main.lua") -- No LAN installed.
IsaacLAN = { API_VERSION = 2, Attach = function() return lan end }
function lan:On(key, f) events[key] = f end
function lan:OnLocalRender(f) callbacks.render = f end
function lan:OnHUDRender(k, audience, f) assert(audience == "all") callbacks[k] = f end
function lan:RegisterMenuSetting(s) callbacks.setting = s end
function lan:GetHUDPlayers() reads = reads + 1 return team end
function Game() return { GetHUD = function() return { IsVisible = function() return visible end } end } end
function Vector(x, y) return { X = x, Y = y } end
function Color() return {} end
KColor = Color
local function nop() end
local fail, err
function Sprite()
    return {
        Load = nop, Play = nop, SetFrame = nop, ReplaceSpritesheet = nop, LoadGraphics = nop, RenderLayer = nop,
        Render = function(_, v) assert(not fail and v.X > 0 and v.Y > 0) end,
    }
end
function Font()
    return {
        Load = nop, IsLoaded = function() return true end,
        GetStringWidthUTF8 = function(_, s) return #s * 5 end,
        GetStringWidth = function(_, s) return #s * 5 end,
        DrawStringScaledUTF8 = function(_, s) labels[s] = true end,
    }
end
Input, ButtonAction, Options = { IsActionPressed = nop }, { ACTION_MAP = 1 }, { HUDOffset = 0 }
local function item() return { GfxFileName = "gfx/a.png" } end
Isaac = {
    GetScreenWidth = function() return 426 end,
    DebugString = function(s) err = s end,
    GetItemConfig = function() return { GetCollectible = item, GetTrinket = item } end,
}
dofile("mods/isaac_lan_hud/main.lua")
me.component = "hearts"
local function render(n)
    callbacks.render({ revision = n, networked = true, players = {} })
    if not fail then assert(not err, err) end
end
callbacks.render({ networked = false })
assert(not callbacks.hearts(me) and reads == 0)
render(1)
render(1)
assert(callbacks.hearts(me) and labels["/12"] and reads == 1)
assert(callbacks.ping({ ownerId = 2, networkMs = 15, syncMs = 33 }))
me.health.red, me.health.maxRed = 35, 36
render(2)
assert(labels["17.5"] and labels["/18"])
visible = false
render(3)
assert(not callbacks.hearts(me))
visible = true
render(4)
events.StateReset()
assert(not callbacks.hearts(me))
callbacks.setting.onChange(2)
render(5)
assert(not callbacks.hearts(me) and stored == "native")
callbacks.setting.onChange(1)
render(6)
assert(callbacks.hearts(me))
fail = true
render(7)
assert(err and not callbacks.hearts(me))
print("LAN HUD model, layout, rendering and fallback passed")
