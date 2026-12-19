local Hub = _G.MarcoHUB
local Log, running, starters, panels, MAG_STACK, Alive = Hub.Log, Hub.running, Hub.starters, Hub.panels, Hub.MAG_STACK, Hub.Alive
local Count, PlayerTile, RemoveItems, StoreBackpack, MagInfoAt, NextAmount = Hub.Count, Hub.PlayerTile, Hub.RemoveItems, Hub.StoreBackpack, Hub.MagInfoAt, Hub.NextAmount
local MoveRightWait, Checkbox = Hub.MoveRightWait, Hub.Checkbox

local magCfg = { autoMove = true }
local MagAlive = Alive("AutoRetriveMag")

local function RetriveMagLoop()
    while MagAlive() do
        local x, y = PlayerTile()
        local mx, my = x, y + 1
        local info = MagInfoAt(mx, my)

        if not info or not info.id or info.id == 0 then
            Log("No magplant found under the player.")
            break
        end

        local id = info.id
        local amt = info.amount or 0

        local have = Count(id)

        if have > 0 then
            StoreBackpack(id, have)
            Sleep(100)
        end

        while amt > 0 and MagAlive() do
            local take = math.min(MAG_STACK, amt)

            RemoveItems(mx, my, take)
            Sleep(10)

            local got = Count(id)
            if got <= 0 then got = take end

            StoreBackpack(id, got)
            Sleep(10)

            amt = NextAmount(mx, my, amt, take)
        end

        if not (magCfg.autoMove and MagAlive()) then break end

        if not MoveRightWait() then
            Log("Cannot move to the right side.")
            break
        end
    end

    running["AutoRetriveMag"] = false
end

starters.AutoRetriveMag = function()
    RunThread(RetriveMagLoop)
end

panels.AutoRetriveMag = function()

    Checkbox("Auto move to right side", magCfg, "autoMove")
end
