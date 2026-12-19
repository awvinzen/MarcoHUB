local Hub = _G.MarcoHUB
local Log, running, starters, panels, magLoops, MAG_STACK = Hub.Log, Hub.running, Hub.starters, Hub.panels, Hub.magLoops, Hub.MAG_STACK
local Alive, PlayerTile, SendDialog, RemoveItems, MagInfoAt, NextAmount = Hub.Alive, Hub.PlayerTile, Hub.SendDialog, Hub.RemoveItems, Hub.MagInfoAt, Hub.NextAmount
local MoveRightWait, Checkbox = Hub.MoveRightWait, Hub.Checkbox

local exchangeCfg = { type = 1, autoMove = true }
local exchangeTypes = { "Egg to WL", "Chand to POG", "POG to Cloud", "POG to Rubber", "POG to Cloud & Rubber" }
local exchangeTrades = { { 13 }, { 3 }, { 24 }, { 25 }, { 24, 25 } }
local ExchangeAlive = Alive("AutoExchange")

local function ExchangeLoop()
    AddHook("OnVariant", "block_dialog", function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    while ExchangeAlive() do
        local x, y = PlayerTile()
        local mx, my = x, y + 1
        local info = MagInfoAt(mx, my)

        if not info or not info.id or info.id == 0 then
            Log("No magplant found under the player.")
            break
        end

        local amt = info.amount
        local trades = exchangeTrades[exchangeCfg.type]
        local rounds = 0

        while ExchangeAlive() and ((amt == nil and rounds < magLoops[1]) or (amt ~= nil and amt > 0)) do
            for i, trade in ipairs(trades) do
                if not ExchangeAlive() then break end

                local take = amt and math.min(MAG_STACK, amt) or MAG_STACK

                if take <= 0 then break end

                if i > 1 then Sleep(10) end

                RemoveItems(mx, my, take)
                Sleep(10)

                SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. trade)
                Sleep(10)

                if amt then amt = NextAmount(mx, my, amt, take) end
            end

            rounds = rounds + 1
        end

        if not (exchangeCfg.autoMove and ExchangeAlive()) then break end

        if not MoveRightWait() then
            Log("Cannot move to the right side.")
            break
        end
    end

    RemoveHook("block_dialog")
    running["AutoExchange"] = false
end

starters.AutoExchange = function()
    RunThread(ExchangeLoop)
end

panels.AutoExchange = function()

    ImGui.SetNextItemWidth(250)
    local changed, idx = ImGui.Combo("Exchange Type", exchangeCfg.type - 1, exchangeTypes)
    if changed then exchangeCfg.type = idx + 1 end

    Checkbox("Auto move to right side", exchangeCfg, "autoMove")
end
