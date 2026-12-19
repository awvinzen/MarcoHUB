local Hub = _G.MarcoHUB
local Log, running, starters, panels, Alive, ProviderPass = Hub.Log, Hub.running, Hub.starters, Hub.panels, Hub.Alive, Hub.ProviderPass
local InputInt = Hub.InputInt

local providerCfg = { id = 872, delay = 1 }
local ProviderAlive = Alive("HTProvider")

local function HTProviderLoop()
    if not ProviderPass(providerCfg.id, providerCfg.delay, ProviderAlive, "HTProvider") then
        Log("World not found.")
    else
        Log(ProviderAlive() and "HTProvider Done" or "HTProvider stopped.")
    end

    running["HTProvider"] = false
end

starters.HTProvider = function()
    RunThread(HTProviderLoop)
end

panels.HTProvider = function()

    InputInt("Provider ID", providerCfg, "id", 0)
    InputInt("Delay (ms)", providerCfg, "delay", 0)
end
