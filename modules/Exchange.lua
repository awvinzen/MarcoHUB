local Hub = _G.MarcoHUB
local exCfg, exInfo = { trade = 1, times = 1 }, { done = 0, total = 0, status = "Idle" }
local EX_TRADES = {
    { id = 4, name = "Rayman Box (15 WL)", wl = 15 },
    { id = 5, name = "Magplant Box (1 DL)", dl = 1 },
    { id = 11, name = "The Dark Stone x4 (50 WL)", wl = 50 },
    { id = 21, name = "Wooden Platform x1000 (10 WL)", wl = 10 },
    { id = 1, name = "Ultra World Spray (" .. Hub.UWS_COST .. " WL)", wl = Hub.UWS_COST },
}
Hub.starters.ExchangeList = function()
    RunThread(function()
        local t = EX_TRADES[exCfg.trade]; exInfo.done, exInfo.total, exInfo.status = 0, exCfg.times, "Running"
        AddHook("OnVariant", "ExchangeListBlock", function(var) if var[0] == "OnDialogRequest" then return true end end)
        for _ = 1, exCfg.times do
            if not Hub.Alive("ExchangeList")() then break end
            local ok = t.dl and Hub.EnsureDL(t.dl, Hub.Alive("ExchangeList")) or Hub.EnsureWL(t.wl, Hub.Alive("ExchangeList"))
            if not ok then exInfo.status = "Not enough WL / DL / BGL"; break end
            Hub.SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. t.id); Sleep(300)
            exInfo.done = exInfo.done + 1
        end
        RemoveHook("ExchangeListBlock")
        if exInfo.status == "Running" then exInfo.status = "Done" end
        Hub.running["ExchangeList"] = false
    end)
end
Hub.tabList[#Hub.tabList + 1] = { "Exchange", function()
    local isRunning = Hub.running["ExchangeList"] == true
    ImGui.BeginDisabled(isRunning)
    for i, t in ipairs(EX_TRADES) do if ImGui.Selectable(t.name, exCfg.trade == i, 0, ImVec2(0, 40)) then exCfg.trade = i end end
    Hub.InputInt("Exchange amount", exCfg, "times", 1, 300)
    ImGui.EndDisabled()
    ImGui.Text("Status: " .. exInfo.status .. " (" .. exInfo.done .. "/" .. exInfo.total .. ")")
    if ImGui.Button("Start Exchange", ImVec2(-1, 60)) then Hub.StartScript("ExchangeList") end
    if ImGui.Button("Stop Exchange", ImVec2(-1, 60)) then Hub.StopScript("ExchangeList") end
end }
