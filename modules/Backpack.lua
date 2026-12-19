local Hub = _G.MarcoHUB
local dropCfg, wlCfg, wlInfo = { id = 20585, amount = 50000 }, { dl = 1 }, { done = 0, total = 0, status = "Idle" }
local WL_PER_DL, WL_HOOK = 100, "WlToDlBlockDialog"

local function NewestWL()
    local ok, objs = pcall(GetObjectList); if not ok or type(objs) ~= "table" then return nil end
    local best
    for _, o in pairs(objs) do if o.id == Hub.WL_ID and (not best or o.oid > best.oid) then best = o end end
    return best
end

local function TakeWLFromBackpack(amount)
    if not Hub.Alive("WlToDl")() then return false end
    Hub.SendDialog("dropbp_menu", "drop_amt_" .. Hub.WL_ID .. "|" .. amount)
    Sleep(1)
    local o = NewestWL()
    if o then local s = Hub.ObjSnap(o); Hub.CollectObject(s.oid, s.x, s.y) end
    return true
end

Hub.starters.DropByID = function()
    RunThread(function()
        while Hub.Alive("DropByID")() do
            Hub.SendDialog("dropbp_menu", "drop_amt_" .. dropCfg.id .. "|" .. dropCfg.amount); Sleep(1000)
        end
        Hub.running["DropByID"] = false
    end)
end

Hub.starters.WlToDl = function()
    RunThread(function()
        local total = wlCfg.dl; wlInfo.done, wlInfo.total, wlInfo.status = 0, total, "Running"
        AddHook("OnVariant", WL_HOOK, function(var) if var[0] == "OnDialogRequest" then return true end end)
        for i = 1, total do
            if not Hub.Alive("WlToDl")() then break end
            local need = WL_PER_DL - Hub.Count(Hub.WL_ID)
            if need > 0 then wlInfo.status = "Taking WL " .. i .. "/" .. total; TakeWLFromBackpack(need) end
            wlInfo.status = "Converting " .. i .. "/" .. total
            SendPacketRaw(false, { type = 10, value = Hub.WL_ID })
            wlInfo.done = i; Sleep(1)
        end
        RemoveHook(WL_HOOK); wlInfo.status = "Done"; Hub.running["WlToDl"] = false
    end)
end

Hub.stoppers.WlToDl = function() pcall(RemoveHook, WL_HOOK) end

Hub.tabList[#Hub.tabList + 1] = { "Backpack", function()
    ImGui.SeparatorText("Drop Backpack")
    Hub.InputInt("Item ID", dropCfg, "id", 0); Hub.InputInt("Drop amount", dropCfg, "amount", 1)
    local on = Hub.running["DropByID"] == true
    local changed, v = ImGui.Checkbox("Drop backpack by ID", on)
    if changed then if v then Hub.StartScript("DropByID") else Hub.StopScript("DropByID") end end
    ImGui.SeparatorText("WL to DL")
    ImGui.TextWrapped("Delay 1ms, tanpa waiting.")
    Hub.InputInt("DL to make", wlCfg, "dl", 1)
    ImGui.Text("Status: " .. wlInfo.status .. " (" .. wlInfo.done .. "/" .. wlInfo.total .. ")")
    if ImGui.Button("Start WL to DL", ImVec2(-1, 60)) then Hub.StartScript("WlToDl") end
    if ImGui.Button("Stop WL to DL", ImVec2(-1, 60)) then Hub.StopScript("WlToDl") end
end }
