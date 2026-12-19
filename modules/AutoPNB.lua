local Hub = _G.MarcoHUB
local Log, running, starters, stoppers, panels, Alive = Hub.Log, Hub.running, Hub.starters, Hub.stoppers, Hub.panels, Hub.Alive
local SendDialog, SendTakeMagplant, InWorld, JoinWorld, InputInt = Hub.SendDialog, Hub.SendTakeMagplant, Hub.InWorld, Hub.JoinWorld, Hub.InputInt

local pnbCfg = { bg = 5272, facing = 0 }
local pnb = {
    world = "",
    x = 0,
    y = 0,
    state = 32,
    netid = nil,
    mags = {},
    index = 1,
    status = "Idle",
    on = false,
}

local pnbEmpty = false
local pnbBusy = false
local PNB_HOOK = "PnbBubble"
local pnbHooked = false
local PnbAlive = Alive("AutoPNB")

local function PnbHookOn()
    if pnbHooked then return end

    AddHook("call", PNB_HOOK, function(var)
        if pnbBusy or not pnb.on then return false end

        if var[0] == "OnTalkBubble" then
            for _, v in pairs(var) do
                if type(v) == "string" and v:lower():find("empty") then
                    pnbEmpty = true
                    break
                end
            end
        end

        return false
    end)

    pnbHooked = true
end

local function PnbHookOff()
    if not pnbHooked then return end
    RemoveHook(PNB_HOOK)
    pnbHooked = false
end

local function PnbFindMagplants()
    local list = {}
    local w = GetWorld()

    if not w then return list end

    for y = 0, w.height - 1 do
        for x = 0, w.width - 1 do
            if not PnbAlive() then return list end

            local t = GetTile(x, y)

            if t ~= nil and (t.fg == 25004 or t.fg == 20590) and t.bg == pnbCfg.bg then
                list[#list + 1] = { x = x, y = y }
            end
        end
    end

    return list
end

local function GoPath(t, s, v, x, y)
    if GetWorld() == nil then return end

    SendPacketRaw(false, {
        type = t,
        state = s,
        value = v,
        px = x,
        py = y,
        x = x * 32,
        y = y * 32
    })

    if t == nil then
        local lp = GetLocal()
        if not lp then return end

        SendVariantList({
            [0] = "OnSetPos",
            [1] = { x = x * 32, y = y * 32, state = s }
        }, lp.netid)

        -- Apply facing explicitly after teleport.
        if type(SetFacingLeft) == "function" then
            SetFacingLeft(s == 48)
        end
    end
end

local function PnbCheats(enabled)
    local lp = GetLocal()

    if not lp then return end

    local v = enabled and 1 or 0

    SendDialog("cheats",
        "netID|" .. lp.netid .. "|\n" ..
        "flags|9|\n" ..
        "check_autofarm|" .. v .. "\n" ..
        "check_lock_autofarm|" .. v .. "\n" ..
        "check_autospam|0\n" ..
        "check_autopull|0\n" ..
        "check_autofish|0\n" ..
        "check_antibounce|0\n" ..
        "check_speed|0\n" ..
        "check_gravity|0\n" ..
        "check_fastdrop|0\n" ..
        "check_fasttrash|0\n" ..
        "check_gems|" .. v .. "\n"
    )
end

local PnbTakeMagplant

local function PnbSetup()
    pnb.on = false
    pnbEmpty = false

    Sleep(1000)

    pnb.mags = PnbFindMagplants()
    if pnb.index > #pnb.mags then pnb.index = 1 end

    Log("AutoPNB: found " .. #pnb.mags .. " magplant(s) with background " .. pnbCfg.bg)

    for i, m in ipairs(pnb.mags) do
        Log("  [" .. i .. "] " .. m.x .. "," .. m.y)
    end

    -- Return to the recorded position first.
    GoPath(nil, pnb.state, nil, pnb.x, pnb.y)
    Sleep(500)

    -- Take the current magplant remote before enabling the cheat menu.
    PnbTakeMagplant()
    Sleep(500)

    PnbCheats(true)
    Sleep(500)

    local lp = GetLocal()
    pnb.netid = lp and lp.netid or nil
    pnb.on = true
end

PnbTakeMagplant = function()
    local m = pnb.mags[pnb.index]

    if not m then
        pnbEmpty = false
        return
    end

    pnbBusy = true
    pnbEmpty = false

    pnb.status = "Taking magplant " .. pnb.index .. "/" .. #pnb.mags
    Log("AutoPNB: take magplant [" .. pnb.index .. "] at " .. m.x .. "," .. m.y)

    -- Disable cheat menu before taking the next remote.
    PnbCheats(false)
    Sleep(300)

    SendTakeMagplant(m.x, m.y)
    Sleep(2000)

    pnb.index = pnb.index + 1
    if pnb.index > #pnb.mags then pnb.index = 1 end

    Sleep(300)
    -- Re-enable cheats only after the remote take is complete.
    PnbCheats(true)
    Sleep(500)

    pnbEmpty = false
    pnbBusy = false
    pnb.status = "Running"
end

local function PnbLoop()
    local w, lp = GetWorld(), GetLocal()

    if not w or not w.name or not lp then
        Log("AutoPNB: join a world first.")
        running["AutoPNB"] = false
        return
    end

    local p = lp.pos

    pnb.world = tostring(w.name)
    pnb.x, pnb.y = math.floor(p.x / 32), math.floor(p.y / 32)
    pnb.state = (pnbCfg.facing == 0) and 48 or 32
    pnb.index, pnb.netid, pnb.on = 1, nil, false
    pnbEmpty, pnbBusy = false, false

    Log("AutoPNB: recorded " .. pnb.world .. " at " .. pnb.x .. "," .. pnb.y)

    PnbHookOn()

    local ready = false

    while PnbAlive() do
        local cur = GetLocal()
        local inWorld = cur ~= nil and InWorld(pnb.world)

        if not inWorld then
            ready = false
            pnb.on = false
            pnb.status = "Returning to " .. pnb.world

            if not JoinWorld(pnb.world, PnbAlive, function(s) pnb.status = s end) then
                pnb.status = "Cannot join, retrying"
                Sleep(5000)
            end
        else
            if not ready or cur.netid ~= pnb.netid then
                pnb.status = "Setting up"
                PnbSetup()
                ready = true
                pnb.status = "Running"
            end

            if pnbEmpty and not pnbBusy then PnbTakeMagplant() end

            Sleep(500)
        end
    end

    if pnb.on and GetLocal() then
        pcall(PnbCheats, false)
    end

    PnbHookOff()
    pnb.on = false
    pnb.status = "Idle"
    running["AutoPNB"] = false
end

starters.AutoPNB = function()
    pnb.status = "Starting"
    RunThread(PnbLoop)
end

stoppers.AutoPNB = function()
    pnb.status = "Idle"
end

panels.AutoPNB = function()

    ImGui.Text("World: " .. (pnb.world ~= "" and pnb.world or "-"))
    ImGui.Text("Position: " .. pnb.x .. ", " .. pnb.y)
    ImGui.Text("Magplants: " .. #pnb.mags .. "   Current: " .. pnb.index)
    ImGui.Text("Status: " .. pnb.status)
    ImGui.Spacing()

    InputInt("Background ID", pnbCfg, "bg", 0)

    ImGui.SetNextItemWidth(250)
    local changed, idx = ImGui.Combo("Facing", pnbCfg.facing, { "Left", "Right" })
    if changed then pnbCfg.facing = idx end
end
