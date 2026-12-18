-- Isolated isaac-lan run_network_engine.py scenario. Use --automatic --frontend
-- --menu-start --native-record-both --mod .../isaac_lan_hud with 2 or 4 labs.
local test, native = _IsaacLanTest, _IsaacLan
local frame, gate, phases = _IsaacLanFrame, native.net_gate, native.net_phases()
local watch = IsaacLAN:Attach({ Name = "HUD test reader" }, "test.team-hud")
local joined, chosen, started, last, finished, split
local C, P = CollectibleType, PlayerType
local function report(t) Isaac.DebugString("LAN_NETWORK " .. t) end

function _IsaacLanFrame()
    local status = frame()
    assert(status.phase ~= phases.failed, tostring(status.error))
    if not joined and status.scene == 1 then
        joined = true
        _IsaacLanCommand(test.host and "host" or "join", test.host and test.port or "127.0.0.1:" .. test.port)
        report("MENU_READY")
    end
    if not chosen and status.phase == phases.lobby then
        chosen = true
        _IsaacLanCommand("choose", "0:1")
    end
    if test.host and not started and status.phase == phases.lobby and status.players == test.players then
        local ready = true
        for i = 0, test.players - 1 do ready = ready and status["ready" .. i] == 1 end
        if ready then
            started = true
            _IsaacLanCommand("start", "N024KHNP:0:0:0:0:0")
        end
    end
    if not finished and status.prepared and watch:IsReady() then
        local tick = status.verified
        local phase = (tick - 60) // 80
        if phase >= 0 and last ~= phase then
            last = phase
            local bodies = watch:GetHUDPlayers()
            assert(#bodies >= test.players)
            local matches = {}
            for _, b in ipairs(bodies) do
                matches[b.playerId] = b
                local h = b.health
                report(string.format("HUD phase=%d %s type=%d local=%s health=%s/%s soul=%s second=%d Q=%s",
                    phase, b.playerId, b.playerType, tostring(b.isLocal), h and h.red or "?",
                    h and h.maxRed or "?", h and h.soul or "?", b.activeItems[2].id, b.pocketItems[1].kind))
            end
            local a, b = matches["p1:1"], matches["p2:1"]
            if phase == 0 then
                assert(a.health.red == 36 and a.health.maxRed == 36)
                assert(b.health.red == 11 and b.health.soul == 9 and b.activeItems[2].id == C.COLLECTIBLE_BOOK_OF_BELIAL)
            elseif phase == 1 then
                assert(a.health.red == 35 and b.pocketItems[1].kind == "activeItem")
            elseif phase == 2 then
                assert(b.playerType == P.PLAYER_CAIN_B)
            elseif phase == 3 then
                assert(a.health.red == 24 and b.health.soul == 24)
            elseif phase == 4 then
                assert(matches["p2:2"] and a.health.bone == 2)
            elseif phase == 5 then
                assert(a.unknown and not a.health and b.unknown and not b.health)
            elseif phase == 6 then
                assert(a.health and a.trinkets[2].id > 0 and a.activeItems[2].id > 0)
            end
        end
        if test.host and tick >= 600 and not split then
            local positions = native.rooms_positions()
            if positions["0"] and positions["1"] and positions["0"].index ~= positions["1"].index then
                split = true
                report("HUD rooms split")
            end
        end
        if tick >= 725 then
            assert(not test.host or split)
            finished = true
            report("PASS team hud")
        end
    end
    return status
end

local function mixed(p)
    p:AddSoulHearts(-99)
    p:AddMaxHearts(14 - p:GetMaxHearts())
    p:AddHearts(11 - p:GetHearts())
    p:AddSoulHearts(6)
    p:AddBlackHearts(3)
end

native.net_gate = function(capture, before, ...)
    return gate(function() return _IsaacLanTestInput.neutral end, function(t, n, input)
        before(t, n, input)
        local a, b = Isaac.GetPlayer(0), Isaac.GetPlayer(1)
        if t == 22 then
            a:ChangePlayerType(P.PLAYER_MAGDALENE)
            a:AddCollectible(C.COLLECTIBLE_BIRTHRIGHT)
            a:AddMaxHearts(36 - a:GetMaxHearts())
            a:AddHearts(36)
            a:AddCollectible(C.COLLECTIBLE_YUM_HEART, 4, false)
            a:SetCard(0, Card.CARD_STARS)
            a:AddTrinket(TrinketType.TRINKET_PAPER_CLIP)
            b:ChangePlayerType(P.PLAYER_ISAAC_B)
            b:AddCollectible(C.COLLECTIBLE_SCHOOLBAG)
            b:AddCollectible(C.COLLECTIBLE_D6, 5, false)
            b:AddCollectible(C.COLLECTIBLE_BOOK_OF_BELIAL, 2, false, ActiveSlot.SLOT_SECONDARY)
            b:AddCollectible(C.COLLECTIBLE_SAD_ONION)
            b:AddCollectible(C.COLLECTIBLE_SPOON_BENDER)
            b:SetCard(0, Card.CARD_STARS)
            mixed(b)
            for i = 2, Game():GetNumPlayers() - 1 do
                local peer = Isaac.GetPlayer(i)
                peer:AddCollectible(C.COLLECTIBLE_BOOK_OF_BELIAL, i, false)
                peer:SetPill(0, PillColor.PILL_WHITE_BLUE)
                peer:AddSoulHearts(i - 1)
            end
        elseif t == 100 then
            a:AddHearts(-1)
            b:AddCollectible(C.COLLECTIBLE_BIRTHRIGHT)
            b:SetPocketActiveItem(C.COLLECTIBLE_RED_KEY, ActiveSlot.SLOT_POCKET, true)
        elseif t == 180 then
            a:ChangePlayerType(P.PLAYER_ISAAC)
            mixed(a)
            a:AddCollectible(C.COLLECTIBLE_SCHOOLBAG)
            a:AddCollectible(C.COLLECTIBLE_D6, 3, false, ActiveSlot.SLOT_SECONDARY)
            b:ChangePlayerType(P.PLAYER_CAIN_B)
            b:SetPocketActiveItem(C.COLLECTIBLE_BAG_OF_CRAFTING, ActiveSlot.SLOT_POCKET, true)
        elseif t == 260 then
            a:AddSoulHearts(-99)
            a:AddMaxHearts(24 - a:GetMaxHearts())
            a:AddHearts(24)
            a:SetPill(0, PillColor.PILL_WHITE_BLUE | PillColor.PILL_GIANT_FLAG)
            b:ChangePlayerType(P.PLAYER_BLUEBABY)
            b:AddSoulHearts(24)
        elseif t == 340 then
            a:AddMaxHearts(-12)
            a:AddBoneHearts(2)
            a:AddHearts(3)
            a:AddGoldenHearts(1)
            a:AddEternalHearts(1)
            a:AddBrokenHearts(1)
            b:ChangePlayerType(P.PLAYER_JACOB)
        elseif t == 420 then
            Game():GetLevel():AddCurse(LevelCurse.CURSE_OF_THE_UNKNOWN, false)
        elseif t == 500 then
            Game():GetLevel():RemoveCurses(LevelCurse.CURSE_OF_THE_UNKNOWN)
            a:AddCollectible(C.COLLECTIBLE_MOMS_PURSE)
            a:AddTrinket(TrinketType.TRINKET_CURVED_HORN | TrinketType.TRINKET_GOLDEN_FLAG)
            a:AddCollectible(C.COLLECTIBLE_POLYDACTYLY)
            a:SetCard(0, Card.CARD_MOON)
            a:SetCard(1, Card.RUNE_DAGAZ)
            a:SetPocketActiveItem(C.COLLECTIBLE_DARK_ARTS, ActiveSlot.SLOT_POCKET, true)
            a:SetPocketActiveItem(C.COLLECTIBLE_RED_KEY, ActiveSlot.SLOT_POCKET2, true)
            b:ChangePlayerType(P.PLAYER_THEFORGOTTEN)
        elseif t == 580 then
            local rooms = Game():GetLevel():GetRooms()
            local origin = native.rooms_positions()["1"].index
            for i = 0, rooms.Size - 1 do
                local r = rooms:Get(i)
                if r.Data and r.Data.Type == RoomType.ROOM_DEFAULT and r.SafeGridIndex ~= origin then
                    assert(native.rooms_move(1, r.SafeGridIndex, 0, -1))
                    break
                end
            end
        elseif t == 655 then
            a:ChangePlayerType(P.PLAYER_THELOST)
            a:GetEffects():AddCollectibleEffect(C.COLLECTIBLE_HOLY_MANTLE, false)
        end
    end, ...)
end
