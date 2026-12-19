local Hub = _G.MarcoHUB
local pnbCfg = { bg = 5272, facing = 0 }
local pnb = { world = "", x = 0, y = 0, state = 32, netid = nil, mags = {}, index = 1, status = "Idle", on = false }
local pnbEmpty, pnbBusy, pnbHooked = false, false, false
local PnbAlive = Hub.Alive("AutoPNB")

local function PnbHookOn()
    if pnbHooked then return end
    AddHook("call", "PnbBubble", function(var)
        if not pnbBusy and pnb.on and var[0] == "OnTalkBubble" then
            for _, v in pairs(var) do if type(v) == "string" and v:lower():find("empty") then pnbEmpty = true; break end end
        end
        return false
    end)
    pnbHooked = true
end
local function PnbHookOff() if pnbHooked then RemoveHook("PnbBubble"); pnbHooked = false end end

local function PnbCheats(enabled)
    local lp = GetLocal(); if not lp then return end
    local v = enabled and 1 or 0
    Hub.SendDialog("cheats", "netID|" .. lp.netid .. "|\nflags|9|\ncheck_autofarm|" .. v .. "\ncheck_lock_autofarm|" .. v .. "\ncheck_gems|" .. v .. "\n")
end

local function PnbTakeMagplant()
    local m = pnb.mags[pnb.index]; if not m then pnbEmpty = false; return end
    pnbBusy, pnbEmpty = true, false
    PnbCheats(false); Sleep(300)
    Hub.SendTakeMagplant(m.x, m.y); Sleep(2000)
    pnb.index = (pnb.index % #pnb.mags) + 1
    PnbCheats(true); Sleep(500)
    pnbBusy, pnbEmpty = false, false
end

Hub.starters.AutoPNB = function()
    RunThread(function()
        local w, lp = GetWorld(), GetLocal()
        if not w or not lp then Hub.running["AutoPNB"] = false; return end
        pnb.world = tostring(w.name)
        pnb.x, pnb.y = math.floor(lp.pos.x / 32), math.floor(lp.pos.y / 32)
        pnb.state = (pnbCfg.facing == 0) and 48 or 32
        pnb.index, pnb.netid, pnb.on = 1, nil, false
        PnbHookOn()
        while PnbAlive() do
            local cur = GetLocal()
            if not cur or not Hub.InWorld(pnb.world) then
                pnb.on = false
                Hub.JoinWorld(pnb.world, PnbAlive, function(s) pnb.status = s end)
                Sleep(2000)
            else
                if cur.netid ~= pnb.netid then
                    pnb.mags = {}
                    local gw = GetWorld()
                    for y = 0, gw.height - 1 do
                        for x = 0, gw.width - 1 do
                            local t = GetTile(x, y)
                            if t and (t.fg == 25004 or t.fg == 20590) and t.bg == pnbCfg.bg then pnb.mags[#pnb.mags + 1] = { x = x, y = y } end
                        end
                    end
                    PnbTakeMagplant()
                    pnb.netid, pnb.on, pnb.status = cur.netid, true, "Running"
                end
                if pnbEmpty and not pnbBusy then PnbTakeMagplant() end
                Sleep(500)
            end
        end
        if pnb.on then pcall(PnbCheats, false) end
        PnbHookOff(); pnb.on, pnb.status = false, "Idle"; Hub.running["AutoPNB"] = false
    end)
end

Hub.stoppers.AutoPNB = function() PnbHookOff(); pnb.status = "Idle" end
Hub.panels.AutoPNB = function()
    ImGui.Text("World: " .. (pnb.world ~= "" and pnb.world or "-") .. " | Status: " .. pnb.status)
    Hub.InputInt("Background ID", pnbCfg, "bg", 0)
    ImGui.SetNextItemWidth(250)
    local changed, idx = ImGui.Combo("Facing", pnbCfg.facing, { "Left", "Right" })
    if changed then pnbCfg.facing = idx end
end
