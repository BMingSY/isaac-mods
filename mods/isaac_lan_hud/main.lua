local mod = RegisterMod("Isaac LAN HUD", 1)
local api = rawget(_G, "IsaacLAN")
if not api or api.API_VERSION ~= 2 or not api.Attach then return end
local lan = api:Attach(mod, "isaac-mods.lan-hud")
if not (lan.GetHUDPlayers and lan.OnHUDRender and lan.OnLocalRender) then return end

local model = include("scripts/lan_hud/model")
local createDraw = include("scripts/lan_hud/draw")
local game = Game()
local enabled = not mod:HasData() or mod:LoadData() ~= "native"
local drawn, revision, draw, failed
local latency = {}

local function reset()
    drawn, revision, failed = nil, nil, nil
    latency = {}
end
lan:On("StateReset", reset)
lan:On("LocalPlayersChanged", reset)

if lan.RegisterMenuSetting then
    lan:RegisterMenuSetting({
        id = "hud", name = "队伍面板", choices = { "红心计数", "原版" },
        selected = enabled and 1 or 2,
        onChange = function(index)
            enabled = index == 1
            reset()
            mod:SaveData(enabled and "count" or "native")
        end,
    })
end

local function replace(panel)
    return model.replaces(drawn, panel)
end
for _, component in ipairs({ "hearts", "activeItem", "trinket", "pocketItems" }) do
    lan:OnHUDRender(component, "all", replace)
end

lan:OnHUDRender("ping", "all", function(panel)
    if not drawn or not drawn.byOwner[panel.ownerId] then return false end
    local n, s = panel.networkMs or "-", panel.syncMs or "-"
    latency[panel.ownerId] = { short = n .. "ms", detail = n .. "/" .. s .. "ms" }
    return true
end)

local function render(view)
    if not enabled or failed or not view.networked or not game:GetHUD():IsVisible() then
        drawn, revision = nil, nil
        return
    end
    -- A network commit can be drawn several times. Keep only copied display values.
    local team = drawn
    if not team or not view.revision or revision ~= view.revision then
        team = model.roster(lan:GetHUDPlayers())
        if team then model.localDetails(team, view.players, lan) end
    end
    if not team then drawn, revision = nil, nil return end
    model.layout(team, Isaac.GetScreenWidth(), Options.HUDOffset or 0)
    draw = draw or createDraw()
    draw(team, latency)
    drawn, revision = team, view.revision
end

lan:OnLocalRender(function(view)
    -- OnLocalRender and OnHUDRender have separate lifetimes. On an error
    -- release the native panels as well, even if this draw failed halfway.
    local ok, err = pcall(render, view)
    if not ok then
        drawn, failed = nil, true
        Isaac.DebugString("Isaac LAN HUD: " .. tostring(err))
    end
end)
