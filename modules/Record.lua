local Hub = _G.MarcoHUB
local recCfg = { packet = true, raw = false, loop = false, custom = false, delay = 100 }
local rec = { recording = false, entries = {}, lines = {}, last = 0, playIndex = 0 }
Hub.starters.PlayRecord = function()
    RunThread(function()
        repeat
            for i, e in ipairs(rec.entries) do
                if not Hub.Alive("PlayRecord")() then break end
                rec.playIndex = i
                local d = recCfg.custom and recCfg.delay or e.dt; if d > 0 then Sleep(d) end
                if e.kind == "packet" then SendPacket(e.ptype, e.data) else SendPacketRaw(false, e.pkt) end
            end
        until not Hub.Alive("PlayRecord")() or not recCfg.loop
        rec.playIndex = 0; Hub.running["PlayRecord"] = false
    end)
end
Hub.tabList[#Hub.tabList + 1] = { "Record", function()
    Hub.Checkbox("Loop playback", recCfg, "loop"); Hub.Checkbox("Custom delay", recCfg, "custom")
    Hub.InputInt("Delay (ms)", recCfg, "delay", 0)
    if ImGui.Button("Play Record", ImVec2(-1, 50)) then Hub.StartScript("PlayRecord") end
    if ImGui.Button("Stop Play", ImVec2(-1, 50)) then Hub.StopScript("PlayRecord") end
end }
