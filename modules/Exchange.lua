local Hub = _G.MarcoHUB
local Log, running, starters, tabList, StartScript, StopScript = Hub.Log, Hub.running, Hub.starters, Hub.tabList, Hub.StartScript, Hub.StopScript
local WL_ID, DL_ID, BGL_ID, UWS_COST, Alive, Count = Hub.WL_ID, Hub.DL_ID, Hub.BGL_ID, Hub.UWS_COST, Hub.Alive, Hub.Count
local SendDialog, EnsureDL, EnsureWL, InputInt = Hub.SendDialog, Hub.EnsureDL, Hub.EnsureWL, Hub.InputInt

local exCfg = { trade = 1, times = 1 }
local exInfo = { done = 0, total = 0, status = "Idle" }

local EX_DELAY = 300
local EX_HOOK = "ExchangeListBlock"
local EX_TRADES = {
    { id = 4, name = "Rayman Box  (15 WL)", wl = 15 },
    { id = 5, name = "Magplant Box  (1 DL)", dl = 1 },
    { id = 11, name = "The Dark Stone x4  (50 WL)", wl = 50 },
    { id = 21, name = "Wooden Platform x1000  (10 WL)", wl = 10 },
    { id = 1, name = "Ultra World Spray  (" .. UWS_COST .. " WL)", wl = UWS_COST },
}

local ExListAlive = Alive("ExchangeList")

local function EnsureFunds(t, alive)
    if t.dl then return EnsureDL(t.dl, alive) end
    return EnsureWL(t.wl, alive)
end

local function ExchangeListLoop()
    local trade = EX_TRADES[exCfg.trade]
    local times = exCfg.times

    exInfo.done, exInfo.total, exInfo.status = 0, times, "Running"

    AddHook("OnVariant", EX_HOOK, function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    for _ = 1, times do
        if not ExListAlive() then break end

        if not EnsureFunds(trade, ExListAlive) then
            if ExListAlive() then
                exInfo.status = "Not enough WL / DL / BGL"
                Log("Exchange stopped: not enough WL, DL or BGL.")
            end
            break
        end

        SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. trade.id)
        Sleep(EX_DELAY)

        exInfo.done = exInfo.done + 1
    end

    RemoveHook(EX_HOOK)

    if exInfo.status == "Running" then
        exInfo.status = (exInfo.done >= times) and "Done" or "Stopped"
    end

    running["ExchangeList"] = false
end

starters.ExchangeList = function()
    RunThread(ExchangeListLoop)
end

local function DrawExchange()
    local isRunning = running["ExchangeList"] == true

    ImGui.Text("WL: " .. Count(WL_ID) .. "   DL: " .. Count(DL_ID) .. "   BGL: " .. Count(BGL_ID))

    ImGui.SeparatorText("Exchange list")

    ImGui.BeginDisabled(isRunning)

    for i, t in ipairs(EX_TRADES) do
        ImGui.PushID(i)
        if ImGui.Selectable(t.name, exCfg.trade == i, 0, ImVec2(0, 40)) then
            exCfg.trade = i
        end
        ImGui.PopID()
    end

    ImGui.Spacing()
    InputInt("Exchange amount", exCfg, "times", 1, 300)

    ImGui.EndDisabled()

    ImGui.Spacing()
    ImGui.Text("Status: " .. exInfo.status .. "  (" .. exInfo.done .. "/" .. exInfo.total .. ")")
    ImGui.Spacing()

    ImGui.BeginDisabled(isRunning)
    if ImGui.Button("Start Exchange", ImVec2(-1, 60)) then
        StartScript("ExchangeList")
    end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(not isRunning)
    if ImGui.Button("Stop Exchange", ImVec2(-1, 60)) then
        StopScript("ExchangeList")
    end
    ImGui.EndDisabled()
end

tabList[#tabList + 1] = { "Exchange", DrawExchange }
