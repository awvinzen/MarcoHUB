local Hub = _G.MarcoHUB
local magCfg = { autoMove = true }
local MagAlive = Hub.Alive("AutoRetriveMag")

Hub.starters.AutoRetriveMag = function()
    RunThread(function()
        while MagAlive() do
            local x, y = Hub.PlayerTile()
            local mx, my = x, y + 1
            local info = Hub.MagInfoAt(mx, my)
            if not info or not info.id or info.id == 0 then Hub.Log("No magplant found under the player."); break end
            local id, amt = info.id, info.amount or 0
            local have = Hub.Count(id)
            if have > 0 then Hub.StoreBackpack(id, have); Sleep(100) end
            while amt > 0 and MagAlive() do
                local take = math.min(Hub.MAG_STACK, amt)
                Hub.RemoveItems(mx, my, take); Sleep(10)
                local got = Hub.Count(id); if got <= 0 then got = take end
                Hub.StoreBackpack(id, got); Sleep(10)
                amt = Hub.NextAmount(mx, my, amt, take)
            end
            if not (magCfg.autoMove and MagAlive()) or not Hub.MoveRightWait() then break end
        end
        Hub.running["AutoRetriveMag"] = false
    end)
end

Hub.panels.AutoRetriveMag = function()
    Hub.HowToUse("1. Stand above the magplant.")
    Hub.Checkbox("Auto move to right side", magCfg, "autoMove")
end
