local Hub = _G.MarcoHUB
local providerCfg = { id = 872, delay = 1 }
local ProviderAlive = Hub.Alive("HTProvider")

Hub.starters.HTProvider = function()
    RunThread(function()
        if not Hub.ProviderPass(providerCfg.id, providerCfg.delay, ProviderAlive, "HTProvider") then
            Hub.Log("World not found.")
        else
            Hub.Log(ProviderAlive() and "HTProvider Done" or "HTProvider stopped.")
        end
        Hub.running["HTProvider"] = false
    end)
end

Hub.panels.HTProvider = function()
    Hub.HowToUse("1. Harvests all ripe providers in the world, then stops by itself.")
    Hub.InputInt("Provider ID", providerCfg, "id", 0)
    Hub.InputInt("Delay (ms)", providerCfg, "delay", 0)
end
