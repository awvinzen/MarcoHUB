local Hub = _G.MarcoHUB
local pvCfg = { worlds = { "" }, mags = { { x = 0, y = 1 }, { x = 1, y = 1 } }, remote = 5640, delay = 1 }
local pvInfo = { world = "", index = 0, total = 0, step = "Idle" }
local pv = { idx = 1, empty = false, ignore = false, allEmpty = false }
local PV_NAME, PV_MAG, PV_CHICKEN, PV_DROP, PV_DROPS, PV_NEED, PV_EXTRA, PV_WAIT, PV_BLIND, PV_TRIES, PV_BREAK_HITS =
    "PlaceProviderRotation", 25004, 872, 50000, 2, 65000, 3, 20000, 400, 5, 25
local PvAlive = Hub.Alive(PV_NAME)
local hooked = false

local function PvHookOn()
    if hooked then return end
    AddHook("call", "ProviderRotBubble", function(var)
        if PvAlive() and not pv.ignore and var[0] == "OnTalkBubble" then
            for _, v in pairs(var) do if type(v) == "string" and v:lower():find("empty") then pv.empty = true; break end end
        end
        return false
    end)
    AddHook("OnVariant", "ProviderRotDialog", function(var) if var[0] == "OnDialogRequest" then return true end end)
    hooked = true
end
local function PvHookOff() if hooked then RemoveHook("ProviderRotBubble"); RemoveHook("ProviderRotDialog"); hooked = false end end
local function Wait(min) Sleep(math.max(pvCfg.delay, min)) end
local function PvStand(m) Hub.Path(m.x, m.y - 1, 32); Wait(100) end
local function PvHasMag(m) local t = GetTile(m.x, m.y); return t ~= nil and t.fg == PV_MAG end

local function PvEnsureMag(m)
    for _ = 1, 4 do
        if not PvAlive() then return false end
        if PvHasMag(m) then return true end
        PvStand(m)
        SendPacketRaw(false, { type = 3, value = PV_MAG, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })
        if Hub.WaitUntil(function() return PvHasMag(m) end, 1500, PvAlive) then return true end
    end
    return false
end

local function PvSet(m) PvStand(m); Hub.SendDialog("itemsucker_block", "tilex|" .. m.x .. "|\ntiley|" .. m.y .. "|\nselectitem|" .. PV_CHICKEN .. "|"); Wait(300) end
local function PvDrop() PvStand(pvCfg.mags[1]); Hub.SendDialog("dropbp_menu", "drop_amt_" .. PV_CHICKEN .. "|" .. PV_DROP); Wait(1000) end
local function PvTakeRemote(m) Hub.SendTakeMagplant(m.x, m.y); Sleep(2000) end

local function PvPlace(x, y)
    local d = pvCfg.delay
    Hub.Path(x, y, 32); Sleep(d)
    SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 }); Sleep(d)
    SendPacketRaw(false, { type = 3, value = pvCfg.remote, px = x, py = y, x = x * 32, y = y * 32 }); Sleep(d)
end

local function PvBreak(m)
    PvStand(m)
    for _ = 1, 3 do
        for _ = 1, PV_BREAK_HITS do
            if not PvAlive() or not PvHasMag(m) then return end
            SendPacketRaw(false, { type = 3, value = 18, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 }); Sleep(pvCfg.delay)
        end
        Sleep(300)
    end
end

local function PvRunWorld(mags)
    local placed = {}
    pv.ignore, pv.empty, pv.allEmpty, pv.idx = true, false, false, 1
    for _, m in ipairs(mags) do if not PvAlive() then return end; if PvEnsureMag(m) then placed[#placed + 1] = m end end
    if #placed == 0 then return end
    for _, m in ipairs(placed) do if not PvAlive() then return end; PvSet(m) end
    for _ = 1, PV_DROPS do if not PvAlive() then return end; PvDrop() end
    local world = GetWorld()
    if world then
        Sleep(800); PvTakeRemote(placed[1]); pv.empty, pv.ignore = false, false
        for y = world.height - 1, 0, -1 do
            for x = 0, world.width - 1 do
                if not PvAlive() or pv.allEmpty then break end
                Hub.SetLoopPos(PV_NAME, x, y)
                if pv.empty then pv.idx = pv.idx + 1; if pv.idx > #placed then pv.allEmpty = true else Sleep(800); PvTakeRemote(placed[pv.idx]); pv.empty = false end end
                if not pv.allEmpty and GetTile(x, y) and GetTile(x, y).fg == 0 then PvPlace(x, y) end
            end
        end
    end
    pv.ignore = true
    for _, m in ipairs(placed) do if not PvAlive() then return end; PvBreak(m) end
end

local function PvLoop()
    local worlds = {}
    for _, w in ipairs(pvCfg.worlds) do local n = Hub.Trim(w); if n ~= "" then worlds[#worlds + 1] = n end end
    if #worlds > 0 then
        PvHookOn(); pvInfo.total = #worlds
        for i, name in ipairs(worlds) do
            if not PvAlive() then break end
            pvInfo.index, pvInfo.world = i, name
            if Hub.JoinWorld(name, PvAlive, function(s) pvInfo.step = s end) then PvRunWorld(pvCfg.mags) end
        end
    end
    PvHookOff(); pvInfo.step = "Idle"; Hub.running[PV_NAME] = false
end

Hub.starters.PlaceProviderRotation = function() pvInfo.world, pvInfo.index, pvInfo.total, pvInfo.step = "", 0, 0, "Starting"; RunThread(PvLoop) end
Hub.stoppers.PlaceProviderRotation = function() PvHookOff(); pvInfo.step = "Idle" end
Hub.panels.PlaceProviderRotation = function()
    Hub.HowToUse("1. Place & set magplants to Chicken (872), drop, then place providers.")
    ImGui.Text("World: " .. (pvInfo.world ~= "" and pvInfo.world or "-") .. "  (" .. pvInfo.index .. "/" .. pvInfo.total .. ")")
    ImGui.Text("Step: " .. pvInfo.step)
    Hub.DrawWorldList(pvCfg.worlds); Hub.DrawMagList(pvCfg.mags)
    Hub.InputInt("Remote ID", pvCfg, "remote", 0, 300); Hub.InputInt("Delay (ms)", pvCfg, "delay", 0, 300)
end
