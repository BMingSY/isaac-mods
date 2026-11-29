local function prepare(player, maxHealth, ids, byItem)
    if player:HasCollectible(CollectibleType.COLLECTIBLE_D6) then
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_D6)
    end
    if not player:HasCollectible(CollectibleType.COLLECTIBLE_SCHOOLBAG) then
        player:AddCollectible(CollectibleType.COLLECTIBLE_SCHOOLBAG)
    end
    local primary, secondary, pocket =
        ActiveSlot.SLOT_PRIMARY, ActiveSlot.SLOT_SECONDARY, ActiveSlot.SLOT_POCKET
    if
        player:GetActiveItem(primary) ~= ids.personal
        or player:GetActiveItem(secondary) ~= ids.team
    then
        for slot = secondary, primary, -1 do
            local item = player:GetActiveItem(slot)
            if item == ids.personal or item == ids.team or item == ids.sprint then
                player:RemoveCollectible(item, true, slot)
            end
        end
        player:AddCollectible(ids.personal, byItem[ids.personal].cooldown, false, primary)
        player:AddCollectible(ids.team, byItem[ids.team].cooldown, false, secondary)
    end
    if player:GetActiveItem(pocket) ~= ids.sprint then
        player:SetPocketActiveItem(ids.sprint, pocket, true)
    end
    for slot = primary, pocket do
        player:SetActiveCharge(byItem[player:GetActiveItem(slot)].cooldown, slot)
    end
    player:AddSoulHearts(-player:GetSoulHearts())
    player:AddMaxHearts(maxHealth - player:GetMaxHearts(), false)
    player:AddHearts(maxHealth - player:GetHearts())
    player:AddBombs(-player:GetNumBombs())
    player:AddCacheFlags(CacheFlag.CACHE_SPEED)
    player:EvaluateItems()
end
return prepare
