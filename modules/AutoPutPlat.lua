local Hub = _G.MarcoHUB
local Log, running, starters, panels, Alive, SetLoopPos = Hub.Log, Hub.running, Hub.starters, Hub.panels, Hub.Alive, Hub.SetLoopPos
local Path, InputInt = Hub.Path, Hub.InputInt

local putPlatCfg = { delay = 1 }
local PutPlatAlive = Alive("AutoPutPlat")

local function AutoPutPlatLoop()
    local world = GetWorld()

    if not world then
        Log("World not found.")
        running["AutoPutPlat"] = false
        return
    end

    for y = world.height - 2, 0, -2 do
        if not PutPlatAlive() then break end

        for x = 0, world.width - 1 do
            if not PutPlatAlive() then break end

            SetLoopPos("AutoPutPlat", x, y)

            local tile = GetTile(x, y)

            if tile and tile.fg == 0 then
                Path(x, y, 32)
                Sleep(10)

                while PutPlatAlive() do
                    local current = GetTile(x, y)
                    if not current or current.fg ~= 0 then break end

                    SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 })
                    Sleep(10)

                    SendPacketRaw(false, { type = 3, value = 5640, px = x, py = y, x = x * 32, y = y * 32 })
                    Sleep(putPlatCfg.delay)
                end
            end
        end
    end

    Log(PutPlatAlive() and "PUT PLAT DONE" or "AutoPutPlat stopped.")
    running["AutoPutPlat"] = false
end

starters.AutoPutPlat = function()
    RunThread(AutoPutPlatLoop)
end

panels.AutoPutPlat = function()
    InputInt("Delay (ms)", putPlatCfg, "delay", 0)
end
