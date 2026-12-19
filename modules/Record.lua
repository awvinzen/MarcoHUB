local Hub = _G.MarcoHUB
local Log, running, starters, tabList, StartScript, StopScript = Hub.Log, Hub.running, Hub.starters, Hub.tabList, Hub.StartScript, Hub.StopScript
local Alive, AnyScriptRunning, InputInt, Checkbox = Hub.Alive, Hub.AnyScriptRunning, Hub.InputInt, Hub.Checkbox

local recCfg = { packet = true, raw = false, loop = false, custom = false, delay = 100 }
local rec = { recording = false, entries = {}, lines = {}, last = 0, playIndex = 0 }
local REC_SHOW = 200

local PlayAlive = Alive("PlayRecord")

local REC_HOOK_PACKET = "RecSendPacket"
local REC_HOOK_RAW = "RecSendPacketRaw"
local recHooks = {}

local function RecCanCapture()
    return rec.recording and not PlayAlive() and not AnyScriptRunning()
end

local function RecPush(entry, line)
    local t = GetTick()
    entry.dt = (rec.last > 0) and math.max(0, math.floor(t - rec.last)) or 0
    rec.last = t

    rec.entries[#rec.entries + 1] = entry
    rec.lines[#rec.lines + 1] = "[" .. #rec.entries .. "] +" .. entry.dt .. "ms  " .. line
end

local function OnRecPacket(pType, pkt)
    if RecCanCapture() and recCfg.packet then
        local text = tostring(pkt)
        RecPush({ kind = "packet", ptype = pType, data = text },
            "SendPacket(" .. tostring(pType) .. "): " .. text:gsub("\n", " | "))
    end
    return false
end

local function OnRecRaw(pkt)
    if RecCanCapture() and recCfg.raw and type(pkt) == "table" then
        local copy = {}
        for k, v in pairs(pkt) do
            local tv = type(v)
            if tv == "number" or tv == "string" or tv == "boolean" then copy[k] = v end
        end

        RecPush({ kind = "raw", pkt = copy },
            "Raw: type " .. tostring(copy.type) ..
            " state " .. tostring(copy.state) ..
            " value " .. tostring(copy.value) ..
            " tile " .. tostring(copy.px) .. "," .. tostring(copy.py) ..
            " pos " .. tostring(copy.x) .. "," .. tostring(copy.y))
    end
    return false
end

local function RecHooksOff()
    if recHooks.packet then RemoveHook(REC_HOOK_PACKET) end
    if recHooks.raw then RemoveHook(REC_HOOK_RAW) end
    recHooks.packet, recHooks.raw = false, false
end

local function StartRecord()
    if rec.recording or PlayAlive() then return end

    if not recCfg.packet and not recCfg.raw then
        Log("Select SendPacket and/or SendPacketRaw first.")
        return
    end

    rec.entries, rec.lines, rec.last = {}, {}, 0

    if recCfg.packet then
        AddHook("OnSendPacket", REC_HOOK_PACKET, OnRecPacket)
        recHooks.packet = true
    end

    if recCfg.raw then
        AddHook("OnSendPacketRaw", REC_HOOK_RAW, OnRecRaw)
        recHooks.raw = true
    end

    rec.recording = true
    Log("Start record")
end

local function StopRecord()
    if not rec.recording then return end

    RecHooksOff()
    rec.recording = false
    Log("Stop record: " .. #rec.entries .. " packets")
end

local function PlayRecordLoop()
    repeat
        for i, e in ipairs(rec.entries) do
            if not PlayAlive() then break end

            rec.playIndex = i

            local d = recCfg.custom and recCfg.delay or e.dt
            if d > 0 then Sleep(d) end
            if not PlayAlive() then break end

            if e.kind == "packet" then
                SendPacket(e.ptype, e.data)
            else
                local copy = {}
                for k, v in pairs(e.pkt) do copy[k] = v end
                SendPacketRaw(false, copy)
            end
        end
    until not PlayAlive() or not recCfg.loop

    rec.playIndex = 0
    running["PlayRecord"] = false
    Log("Play record finished")
end

starters.PlayRecord = function()
    RunThread(PlayRecordLoop)
end

local function DrawRecord()
    local playing = PlayAlive()

    ImGui.BeginDisabled(rec.recording or playing)
    Checkbox("Record SendPacket", recCfg, "packet")
    Checkbox("Record SendPacketRaw", recCfg, "raw")
    ImGui.EndDisabled()

    Checkbox("Loop playback", recCfg, "loop")
    Checkbox("Custom delay", recCfg, "custom")

    ImGui.BeginDisabled(not recCfg.custom)
    InputInt("Delay (ms)", recCfg, "delay", 0)
    ImGui.EndDisabled()

    if not recCfg.custom then
        ImGui.TextDisabled("Using recorded delays")
    end

    local status = "Idle"
    if rec.recording then status = "Recording..." end
    if playing then status = "Playing " .. rec.playIndex .. "/" .. #rec.entries end

    ImGui.Text("Status: " .. status)
    ImGui.Text("Recorded: " .. #rec.entries .. " packets")
    ImGui.Spacing()

    ImGui.BeginDisabled(rec.recording or playing)
    if ImGui.Button("Start Record", ImVec2(-1, 50)) then StartRecord() end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(not rec.recording)
    if ImGui.Button("Stop Record", ImVec2(-1, 50)) then StopRecord() end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(rec.recording or playing or #rec.entries == 0)
    if ImGui.Button("Play Record", ImVec2(-1, 50)) then StartScript("PlayRecord") end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(not playing)
    if ImGui.Button("Stop Play", ImVec2(-1, 50)) then StopScript("PlayRecord") end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(rec.recording or playing or #rec.entries == 0)
    if ImGui.Button("Clear Record", ImVec2(-1, 40)) then
        rec.entries, rec.lines, rec.last = {}, {}, 0
    end
    ImGui.EndDisabled()

    ImGui.SeparatorText("Recorded activity")

    if ImGui.BeginChild("reclist", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        local first = math.max(1, #rec.lines - REC_SHOW + 1)

        if first > 1 then
            ImGui.TextDisabled("Showing last " .. REC_SHOW .. " of " .. #rec.lines)
        end

        for i = first, #rec.lines do
            ImGui.TextWrapped(rec.lines[i])
        end

        if rec.recording then ImGui.SetScrollHereY(1.0) end
    end
    ImGui.EndChild()
end

tabList[#tabList + 1] = { "Record", DrawRecord }
