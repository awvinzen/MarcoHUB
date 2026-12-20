local Hub = _G.MarcoHUB
local Log, loopPos, running, starters, stoppers, panels = Hub.Log, Hub.loopPos, Hub.running, Hub.starters, Hub.stoppers, Hub.panels
local magLoops, Alive, Count, SendDialog, Path, RemoveItems = Hub.magLoops, Hub.Alive, Hub.Count, Hub.SendDialog, Hub.Path, Hub.RemoveItems
local MagInfoAt, Trim, WaitUntil, JoinWorld, ProviderPass, InputInt = Hub.MagInfoAt, Hub.Trim, Hub.WaitUntil, Hub.JoinWorld, Hub.ProviderPass, Hub.InputInt
local Checkbox, DrawWorldList, DrawMagList = Hub.Checkbox, Hub.DrawWorldList, Hub.DrawMagList
local InWorld = Hub.InWorld

local chCfg = {
    worlds = { "" },
    mags = { { x = 0, y = 1 } },
    harvest = 1,
    delay = 10,
    incMode = false,
    rotation = false,
    incBase = "",
    incCount = 1,
}
local chInfo = { world = "", index = 0, total = 0, round = 0, step = "Idle" }

local CH_MAG = 25004
local CH_ITEM = 874
local CH_PROVIDER = 872
local CH_TRADE = 13
local CH_EXCHANGE_AMOUNT = 250
local CH_BREAK_HITS = 25
local CH_BREAK_MAX_ROUNDS = 40
local CH_CLEAN = { 128, 64, 32, 16, 8, 4, 2, 1 }

local ChickenAlive = Alive("ChickenRotation")

local CH_HOOK = "ChickenBlockDialog"
local ch_hooked = false

local function ChickenHookOn()
    if ch_hooked then return end

    AddHook("OnVariant", CH_HOOK, function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    ch_hooked = true
end

local function ChickenHookOff()
    if not ch_hooked then return end
    RemoveHook(CH_HOOK)
    ch_hooked = false
end

local function Wait(min)
    Sleep(math.max(chCfg.delay, min))
end

local function ChickenStand(m)
    Path(m.x, m.y - 1, 32)
    Wait(100)
end

local function ChickenHasMag(m)
    local t = GetTile(m.x, m.y)
    return t ~= nil and t.fg == CH_MAG
end

local function MagAmount(m)
    local info = MagInfoAt(m.x, m.y)
    return info and info.amount or nil
end

local function ChickenPlace(m)
    for _ = 1, 4 do
        if not ChickenAlive() then return false end
        if ChickenHasMag(m) then return true end

        ChickenStand(m)
        SendPacketRaw(false, { type = 3, value = CH_MAG, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })

        if WaitUntil(function() return ChickenHasMag(m) end, 1500, ChickenAlive) then return true end
    end

    return false
end

local function ChickenSetting(m)
    ChickenStand(m)
    SendDialog("itemsucker_block", "tilex|" .. m.x .. "|\ntiley|" .. m.y .. "|\nselectitem|" .. CH_ITEM .. "|")
    Wait(300)
end

local function ChickenAddItems(m, count)
    ChickenStand(m)
    SendDialog("itemsucker_block", "tilex|" .. m.x .. "|\ntiley|" .. m.y .. "|\nitemtoadd|" .. count .. "|")
    Wait(500)
end

local function ChickenExchangeFixed(m)
    for _ = 1, magLoops[1] do
        if not ChickenAlive() then return end

        RemoveItems(m.x, m.y, CH_EXCHANGE_AMOUNT)
        Sleep(chCfg.delay)

        SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. CH_TRADE)
        Sleep(chCfg.delay)
    end
end

local function ChickenExchange(m)
    ChickenStand(m)

    local first = MagAmount(m)

    if first == nil then
        Log("Cannot read magplant " .. m.x .. "," .. m.y .. ", using fixed loops.")
        ChickenExchangeFixed(m)
        return
    end

    Log("Magplant " .. m.x .. "," .. m.y .. " amount: " .. first)

    local loops = 0

    while loops < magLoops[1] and ChickenAlive() do
        local amt = MagAmount(m)

        if amt ~= nil and amt <= 0 then break end

        RemoveItems(m.x, m.y, math.min(CH_EXCHANGE_AMOUNT, amt or CH_EXCHANGE_AMOUNT))
        Sleep(chCfg.delay)

        SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. CH_TRADE)
        Sleep(chCfg.delay)

        loops = loops + 1
    end
end

local function ChickenCleanFixed(m)
    for _ = 1, 2 do
        for _, amt in ipairs(CH_CLEAN) do
            if not ChickenAlive() then return end
            RemoveItems(m.x, m.y, amt)
            Sleep(chCfg.delay)
        end
    end
end

local function ChickenClean(m)
    ChickenStand(m)

    if MagAmount(m) == nil then
        Log("Cannot read magplant " .. m.x .. "," .. m.y .. ", using blind removal.")
        ChickenCleanFixed(m)
        return
    end

    for _ = 1, 20 do
        if not ChickenAlive() then return end

        local amt = MagAmount(m)

        if amt == nil or amt <= 0 then return end

        RemoveItems(m.x, m.y, math.min(amt, CH_EXCHANGE_AMOUNT))
        Wait(300)

        if MagAmount(m) == amt then
            Log("Magplant amount is not updating, using blind removal.")
            ChickenCleanFixed(m)
            return
        end
    end
end

local function ChickenBreak(m)
    ChickenStand(m)

    local round = 0

    while ChickenAlive() and ChickenHasMag(m) do
        if not InWorld(chInfo.world) then
            Log("Left the world before magplant " .. m.x .. "," .. m.y .. " was broken.")
            return false
        end

        round = round + 1

        if round > CH_BREAK_MAX_ROUNDS then
            Log("Magplant " .. m.x .. "," .. m.y .. " still not broken after " .. CH_BREAK_MAX_ROUNDS .. " rounds.")
            return false
        end

        if round > 1 then
            Log("Magplant " .. m.x .. "," .. m.y .. " still there, breaking again (" .. round .. ").")
            ChickenStand(m)
        end

        for _ = 1, CH_BREAK_HITS do
            if not ChickenAlive() then return false end
            if not ChickenHasMag(m) then break end

            SendPacketRaw(false, { type = 3, value = 18, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })
            Sleep(chCfg.delay)
        end

        Sleep(300)
    end

    return not ChickenHasMag(m)
end

local function ChickenRunWorld(mags)
    local placed = {}

    chInfo.step = "Placing magplants"

    for i, m in ipairs(mags) do
        if not ChickenAlive() then return end

        if ChickenPlace(m) then
            placed[#placed + 1] = m
        else
            Log("Failed to place magplant " .. i .. " at " .. m.x .. "," .. m.y)
        end
    end

    if #placed == 0 then
        Log("No magplant placed, skipping world.")
        return
    end

    chInfo.step = "Setting magplants"

    for _, m in ipairs(placed) do
        if not ChickenAlive() then return end
        ChickenSetting(m)
    end

    chInfo.step = "Adding eggs"

    local count = Count(CH_ITEM)

    if count > 0 then
        ChickenAddItems(placed[1], count)
    else
        Log("No item " .. CH_ITEM .. " in inventory.")
    end

    for i = 1, chCfg.harvest do
        if not ChickenAlive() then return end

        chInfo.step = "Harvest " .. i .. "/" .. chCfg.harvest
        ProviderPass(CH_PROVIDER, chCfg.delay, ChickenAlive, "ChickenRotation")
        loopPos["ChickenRotation"] = nil
    end

    chInfo.step = "Collecting items"
    Sleep(1000)

    for i, m in ipairs(placed) do
        if not ChickenAlive() then return end
        chInfo.step = "Exchange " .. i .. "/" .. #placed
        ChickenExchange(m)
    end

    for i, m in ipairs(placed) do
        if not ChickenAlive() then return end
        chInfo.step = "Removing leftovers " .. i .. "/" .. #placed
        ChickenClean(m)
    end

    for i, m in ipairs(placed) do
        if not ChickenAlive() then return end
        chInfo.step = "Breaking magplant " .. i .. "/" .. #placed
        ChickenBreak(m)
    end
end

local function ChickenLoop()
    local worlds, mags = {}, {}

    if chCfg.incMode then
        local base = Trim(chCfg.incBase)
        local total = math.max(1, chCfg.incCount)

        if base ~= "" then
            for i = 0, total - 1 do
                if i == 0 then
                    worlds[#worlds + 1] = base
                else
                    worlds[#worlds + 1] = base .. tostring(i)
                end
            end
        end
    else
        for _, w in ipairs(chCfg.worlds) do
            local n = Trim(w)
            if n ~= "" then worlds[#worlds + 1] = n end
        end
    end

    for _, m in ipairs(chCfg.mags) do
        mags[#mags + 1] = { x = m.x, y = m.y }
    end

    local valid = true

    if #worlds == 0 then
        Log("Enter at least one world name.")
        valid = false
    end

    for i, m in ipairs(mags) do
        if m.y < 1 then
            Log("Magplant " .. i .. ": Y must be at least 1.")
            valid = false
        end
    end

    if valid then
        ChickenHookOn()
        chInfo.total = #worlds
        chInfo.round = 0

        repeat
            chInfo.round = chInfo.round + 1

            if chCfg.rotation then Log("Rotation round " .. chInfo.round) end

            local entered = 0

            for i, name in ipairs(worlds) do
                if not ChickenAlive() then break end

                chInfo.index, chInfo.world = i, name

                if JoinWorld(name, ChickenAlive, function(s) chInfo.step = s end) then
                    entered = entered + 1
                    ChickenRunWorld(mags)
                else
                    Log("Could not enter world: " .. name)
                end
            end

            if chCfg.rotation and ChickenAlive() then
                if entered == 0 then
                    Log("No world could be entered, stopping rotation.")
                    break
                end

                chInfo.step = "Next round"
                Sleep(1000)
            end
        until not chCfg.rotation or not ChickenAlive()

        if ChickenAlive() then Log("ChickenRotation Done") end
    end

    ChickenHookOff()
    chInfo.step = "Idle"
    loopPos["ChickenRotation"] = nil
    running["ChickenRotation"] = false
end

starters.ChickenRotation = function()
    chInfo.world, chInfo.index, chInfo.total, chInfo.round, chInfo.step = "", 0, 0, 0, "Starting"
    RunThread(ChickenLoop)
end

stoppers.ChickenRotation = function()
    ChickenHookOff()
    chInfo.step = "Idle"
end

panels.ChickenRotation = function()
    ImGui.Text("World: " .. (chInfo.world ~= "" and chInfo.world or "-") .. "  (" .. chInfo.index .. "/" .. chInfo.total .. ")")

    if chCfg.rotation then
        ImGui.Text("Round: " .. chInfo.round)
    end

    ImGui.Text("Step: " .. chInfo.step)
    ImGui.Spacing()

    ImGui.PushStyleVar(ImGui.StyleVar.FramePadding, ImVec2(12, 14))

    ImGui.PushStyleVar(ImGui.StyleVar.FramePadding, ImVec2(6, 6))
    Checkbox("Increment mode", chCfg, "incMode")
    ImGui.SameLine()
    Checkbox("Rotation mode", chCfg, "rotation")
    ImGui.PopStyleVar()

    if chCfg.incMode then
        ImGui.SeparatorText("Worlds (Increment)")
        ImGui.SetNextItemWidth(300)
        local _, v = ImGui.InputText("Base world name", chCfg.incBase)
        chCfg.incBase = v
        InputInt("Total worlds", chCfg, "incCount", 1, 300)

        local previewBase = Trim(chCfg.incBase)
        if previewBase ~= "" then
            local lastIdx = math.max(1, chCfg.incCount) - 1
            local ex = previewBase
            if lastIdx >= 1 then ex = ex .. ", " .. previewBase .. "1" end
            if lastIdx >= 2 then ex = ex .. " ... " .. previewBase .. tostring(lastIdx) end
            ImGui.TextDisabled("Preview: " .. ex)
        end
    else
        DrawWorldList(chCfg.worlds)
    end

    DrawMagList(chCfg.mags)

    ImGui.SeparatorText("Settings")

    InputInt("Harvest loops per world", chCfg, "harvest", 1, 300)
    InputInt("Delay (ms)", chCfg, "delay", 0, 300)

    ImGui.PopStyleVar()
    ImGui.Spacing()
end
