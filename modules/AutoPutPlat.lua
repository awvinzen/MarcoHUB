local Hub = _G.MarcoHUB
local putPlatCfg = { delay = 1 }
local PutPlatAlive = Hub.Alive("AutoPutPlat")

Hub.starters.AutoPutPlat = function()
    RunThread(function()
        local world = GetWorld()
        if not world then Hub.running["AutoPutPlat"] = false; return end
        for y = world.height - 2, 0, -2 do
            if not PutPlatAlive() then break end
            for x = 0, world.width - 1 do
                if not PutPlatAlive() then break end
                Hub.SetLoopPos("AutoPutPlat", x, y)
                local tile = GetTile(x, y)
                if tile and tile.fg == 0 then
                    Hub.Path(x, y, 32); Sleep(10)
                    while PutPlatAlive() do
                        local cur = GetTile(x, y)
                        if not cur or cur.fg ~= 0 then break end
                        SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 }); Sleep(10)
                        SendPacketRaw(false, { type = 3, value = 5640, px = x, py = y, x = x * 32, y = y * 32 }); Sleep(putPlatCfg.delay)
                    end
                end
            end
        end
        Hub.running["AutoPutPlat"] = false
    end)
end

Hub.panels.AutoPutPlat = function()
    Hub.HowToUse("1. Take magplant remote manually.")
    Hub.InputInt("Delay (ms)", putPlatCfg, "delay", 0)
end
