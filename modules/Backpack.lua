local Hub = _G.MarcoHUB
local Log, running, starters, stoppers, tabList, StartScript = Hub.Log, Hub.running, Hub.starters, Hub.stoppers, Hub.tabList, Hub.StartScript
local StopScript, WL_ID, DL_ID, Alive, Count, SendDialog = Hub.StopScript, Hub.WL_ID, Hub.DL_ID, Hub.Alive, Hub.Count, Hub.SendDialog
local CollectObject, ObjSnap, InputInt = Hub.CollectObject, Hub.ObjSnap, Hub.InputInt

local dropCfg = { id = 20585, amount = 50000 }
local wlCfg = { dl = 1 }
local wlInfo = { done = 0, total = 0, status = "Idle" }

local DropIDAlive = Alive("DropByID")
local WlAlive = Alive("WlToDl")

local WL_PER_DL = 100
local WL_HOOK = "WlToDlBlockDialog"

local function DropByIDLoop()
    while DropIDAlive() do
        SendDialog("dropbp_menu", "drop_amt_" .. dropCfg.id .. "|" .. dropCfg.amount)
        Sleep(1000)
    end

    running["DropByID"] = false
end

local function NewestWL()
    local ok, objs = pcall(GetObjectList)

    if not ok or type(objs) ~= "table" then return nil end

    local best

    for _, o in pairs(objs) do
        if o.id == WL_ID and (not best or o.oid > best.oid) then best = o end
    end

    return best
end

local function TakeWLFromBackpack(amount)
    if not WlAlive() then return false end

    SendDialog("dropbp_menu", "drop_amt_" .. WL_ID .. "|" .. amount)
    Sleep(1)

    local o = NewestWL()
    if o then
        local s = ObjSnap(o)
        CollectObject(s.oid, s.x, s.y)
    end

    return true
end

local function WlToDlLoop()
    local total = wlCfg.dl

    wlInfo.done, wlInfo.total, wlInfo.status = 0, total, "Running"

    AddHook("OnVariant", WL_HOOK, function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    for i = 1, total do
        if not WlAlive() then break end

        local need = WL_PER_DL - Count(WL_ID)

        if need > 0 then
            wlInfo.status = "Taking WL from backpack " .. i .. "/" .. total
            TakeWLFromBackpack(need)
        end

        wlInfo.status = "Converting " .. i .. "/" .. total
        SendPacketRaw(false, { type = 10, value = WL_ID })

        wlInfo.done = i
        Sleep(1)
    end

    RemoveHook(WL_HOOK)

    if WlAlive() then
        wlInfo.status = "Done"
        Log("WlToDl Done: " .. wlInfo.done .. " DL")
    else
        wlInfo.status = "Stopped"
    end

    running["WlToDl"] = false
end

starters.DropByID = function()
    RunThread(DropByIDLoop)
end

starters.WlToDl = function()
    RunThread(WlToDlLoop)
end

stoppers.WlToDl = function()
    pcall(RemoveHook, WL_HOOK)
end

local function DrawBackpack()
    ImGui.SeparatorText("Drop Backpack")

    InputInt("Item ID", dropCfg, "id", 0)
    InputInt("Drop amount", dropCfg, "amount", 1)

    local on = running["DropByID"] == true
    local changed, v = ImGui.Checkbox("Drop backpack by ID", on)

    if changed then
        if v then StartScript("DropByID") else StopScript("DropByID") end
    end

    ImGui.SeparatorText("WL to DL")

    local isRunning = running["WlToDl"] == true

    ImGui.TextWrapped("Takes 100 WL from the backpack for every DL, then converts them to DL (delay 1ms, no waiting).")
    ImGui.Text("WL: " .. Count(WL_ID) .. "   DL: " .. Count(DL_ID))

    ImGui.BeginDisabled(isRunning)
    InputInt("DL to make", wlCfg, "dl", 1)
    ImGui.EndDisabled()

    ImGui.Text("Status: " .. wlInfo.status .. "  (" .. wlInfo.done .. "/" .. wlInfo.total .. ")")
    ImGui.Spacing()

    ImGui.BeginDisabled(isRunning)
    if ImGui.Button("Start WL to DL", ImVec2(-1, 60)) then
        StartScript("WlToDl")
    end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(not isRunning)
    if ImGui.Button("Stop WL to DL", ImVec2(-1, 60)) then
        StopScript("WlToDl")
    end
    ImGui.EndDisabled()
end

tabList[#tabList + 1] = { "Backpack", DrawBackpack }
