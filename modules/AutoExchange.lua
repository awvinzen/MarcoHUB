local Hub = _G.MarcoHUB
local exchangeCfg = { type = 1, autoMove = true }
local exchangeTypes = { "Egg to WL", "Chand to POG", "POG to Cloud", "POG to Rubber", "POG to Cloud & Rubber" }
local exchangeTrades = { { 13 }, { 3 }, { 24 }, { 25 }, { 24, 25 } }
local ExchangeAlive = Hub.Alive("AutoExchange")

Hub.starters.AutoExchange = function()
    RunThread(function()
        AddHook("OnVariant", "block_dialog", function(var) if var[0] == "OnDialogRequest" then return true end end)
        while ExchangeAlive() do
            local x, y = Hub.PlayerTile()
            local mx, my = x, y + 1
            local info = Hub.MagInfoAt(mx, my)
            if not info or not info.id or info.id == 0 then break end
            local amt = info.amount
            local trades = exchangeTrades[exchangeCfg.type]
            local rounds = 0
            while ExchangeAlive() and ((amt == nil and rounds < Hub.magLoops[1]) or (amt ~= nil and amt > 0)) do
                for _, trade in ipairs(trades) do
                    if not ExchangeAlive() then break end
                    local take = amt and math.min(Hub.MAG_STACK, amt) or Hub.MAG_STACK
                    if take <= 0 then break end
                    Hub.RemoveItems(mx, my, take); Sleep(10)
                    Hub.SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. trade); Sleep(10)
                    if amt then amt = Hub.NextAmount(mx, my, amt, take) end
                end
                rounds = rounds + 1
            end
            if not (exchangeCfg.autoMove and ExchangeAlive()) or not Hub.MoveRightWait() then break end
        end
        RemoveHook("block_dialog")
        Hub.running["AutoExchange"] = false
    end)
end

Hub.panels.AutoExchange = function()
    ImGui.SetNextItemWidth(250)
    local changed, idx = ImGui.Combo("Exchange Type", exchangeCfg.type - 1, exchangeTypes)
    if changed then exchangeCfg.type = idx + 1 end
    Hub.Checkbox("Auto move to right side", exchangeCfg, "autoMove")
end
