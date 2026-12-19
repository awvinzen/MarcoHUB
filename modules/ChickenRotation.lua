local Hub = _G.MarcoHUB
local chCfg = {
    worlds = { "" },
    mags = { { x = 0, y = 1 } },
    harvest = 1,
    delay = 10,
    incMode = false,
    incBase = "",
    incCount = 1,
}
local chInfo = { world = "", index = 0, total = 0, step = "Idle" }
local CH_MAG, CH_ITEM, CH_PROVIDER, CH_TRADE, CH_EXCHANGE_AMOUNT, CH_BREAK_HITS = 25004, 874, 872, 13, 250, 25
local CH_CLEAN = { 128, 64, 32, 16, 8, 4, 2, 1 }
local ChickenAlive = Hub.Alive("ChickenRotation")
local CH_HOOK, ch_hooked = "ChickenBlockDialog", false

local function ChickenHookOn()
    if ch_hooked then return end
    AddHook("OnVariant", CH_HOOK, function(var) if var[0] == "OnDialogRequest" then return true end end)
    ch_hooked = true
end
local function ChickenHookOff() if ch_hooked then RemoveHook(CH_HOOK); ch_hooked = false end end
local function Wait(min) Sleep(math.max(chCfg.delay, min)) end
local function ChickenStand(m) Hub.Path(m.x, m.y - 1, 32); Wait(100) end
local function ChickenHasMag(m) local t = GetTile(m.x, m.y); return t ~= nil and t.fg == CH_MAG end
local function MagAmount(m) local info = Hub.MagInfoAt(m.x, m.y); return info and info.amount or nil end

local function ChickenPlace(m)
    for _ = 1, 4 do
        if not ChickenAlive() then return false end
        if ChickenHasMag(m) then return true end
        ChickenStand(m)
        SendPacketRaw(false, { type = 3, value = CH_MAG, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })
        if Hub.WaitUntil(function() return ChickenHasMag(m) end, 1500, ChickenAlive) then return true end
    end
    return false
end

local function ChickenSetting(m)
    ChickenStand(m)
    Hub.SendDialog("itemsucker_block", "tilex|" .. m.x .. "|\ntiley|" .. m.y .. "|\nselectitem|" .. CH_ITEM .. "|")
    Wait(300)
end

local function ChickenAddItems(m, count)
    ChickenStand(m)
    Hub.SendDialog("itemsucker_block", "tilex|" .. m.x .. "|\ntiley|" .. m.y .. "|\nitemtoadd|" .. count .. "|")
    Wait(500)
end

local function ChickenExchangeFixed(m)
    for _ = 1, Hub.magLoops[1] do
        if not ChickenAlive() then return end
        Hub.RemoveItems(m.x, m.y, CH_EXCHANGE_AMOUNT); Sleep(chCfg.delay)
        Hub.SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. CH_TRADE); Sleep(chCfg.delay)
    end
end

local function ChickenExchange(m)
    ChickenStand(m)
    local first = MagAmount(m)
    if first == nil then ChickenExchangeFixed(m); return end
    local loops = 0
    while loops < Hub.magLoops[1] and ChickenAlive() do
        local amt = MagAmount(m)
        if amt ~= nil and amt <= 0 then break end
        Hub.RemoveItems(m.x, m.y, math.min(CH_EXCHANGE_AMOUNT, amt or CH_EXCHANGE_AMOUNT)); Sleep(chCfg.delay)
        Hub.SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. CH_TRADE); Sleep(chCfg.delay)
        loops = loops + 1
    end
end

local function ChickenCleanFixed(m)
    for _ = 1, 2 do
        for _, amt in ipairs(CH_CLEAN) do
            if not ChickenAlive() then return end
            Hub.RemoveItems(m.x, m.y, amt); Sleep(chCfg.delay)
        end
    end
end

local function ChickenClean(m)
    ChickenStand(m)
    if MagAmount(m) == nil then ChickenCleanFixed(m); return end
    for _ = 1, 20 do
        if not ChickenAlive() then return end
        local amt = MagAmount(m)
        if amt == nil or amt <= 0 then return end
        Hub.RemoveItems(m.x, m.y, math.min(amt, CH_EXCHANGE_AMOUNT)); Wait(300)
        if MagAmount(m) == amt then ChickenCleanFixed(m); return end
    end
end

local function ChickenBreak(m)
    ChickenStand(m)
    for _ = 1, 3 do
        for _ = 1, CH_BREAK_HITS do
            if not ChickenAlive() or not ChickenHasMag(m) then return end
            SendPacketRaw(false, { type = 3, value = 18, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })
            Sleep(chCfg.delay)
        end
        Sleep(300)
    end
end

local function ChickenRunWorld(mags)
    local placed = {}
    chInfo.step = "Placing magplants"
    for i, m in ipairs(mags) do
        if not ChickenAlive() then return end
        if ChickenPlace(m) then placed[#placed + 1] = m end
    end
    if #placed == 0 then return end
    chInfo.step = "Setting magplants"
    for _, m in ipairs(placed) do if not ChickenAlive() then return end; ChickenSetting(m) end
    chInfo.step = "Adding eggs"
    local count = Hub.Count(CH_ITEM)
    if count > 0 then ChickenAddItems(placed[1], count) end
    for i = 1, chCfg.harvest do
        if not ChickenAlive() then return end
        chInfo.step = "Harvest " .. i .. "/" .. chCfg.harvest
        Hub.ProviderPass(CH_PROVIDER, chCfg.delay, ChickenAlive, "ChickenRotation")
    end
    chInfo.step = "Collecting items"; Sleep(1000)
    for i, m in ipairs(placed) do if not ChickenAlive() then return end; chInfo.step = "Exchange " .. i .. "/" .. #placed; ChickenExchange(m) end
    for i, m in ipairs(placed) do if not ChickenAlive() then return end; chInfo.step = "Removing leftovers " .. i .. "/" .. #placed; ChickenClean(m) end
    for i, m in ipairs(placed) do if not ChickenAlive() then return end; chInfo.step = "Breaking magplant " .. i .. "/" .. #placed; ChickenBreak(m) end
end

local function ChickenLoop()
    local worlds, mags = {}, {}
    if chCfg.incMode then
        local base = Hub.Trim(chCfg.incBase)
        local total = math.max(1, chCfg.incCount)
        if base ~= "" then
            for i = 0, total - 1 do
                worlds[#worlds + 1] = (i == 0) and base or (base .. tostring(i))
            end
        end
    else
        for _, w in ipairs(chCfg.worlds) do
            local n = Hub.Trim(w)
            if n ~= "" then worlds[#worlds + 1] = n end
        end
    end
    for _, m in ipairs(chCfg.mags) do mags[#mags + 1] = { x = m.x, y = m.y } end

    if #worlds > 0 then
        ChickenHookOn()
        chInfo.total = #worlds
        for i, name in ipairs(worlds) do
            if not ChickenAlive() then break end
            chInfo.index, chInfo.world = i, name
            if Hub.JoinWorld(name, ChickenAlive, function(s) chInfo.step = s end) then
                ChickenRunWorld(mags)
            else
                Hub.Log("Could not enter world: " .. name)
            end
        end
        if ChickenAlive() then Hub.Log("ChickenRotation Done") end
    end
    ChickenHookOff()
    chInfo.step = "Idle"
    Hub.running["ChickenRotation"] = false
end

Hub.starters.ChickenRotation = function() chInfo.world, chInfo.index, chInfo.total, chInfo.step = "", 0, 0, "Starting"; RunThread(ChickenLoop) end
Hub.stoppers.ChickenRotation = function() ChickenHookOff(); chInfo.step = "Idle" end

Hub.panels.ChickenRotation = function()
    Hub.HowToUse("1. Keep Magplants & Eggs (874).", "2. Enable Increment world name mode for Bigchicken, Bigchicken1, Bigchicken2, ...")
    ImGui.Text("World: " .. (chInfo.world ~= "" and chInfo.world or "-") .. "  (" .. chInfo.index .. "/" .. chInfo.total .. ")")
    ImGui.Text("Step: " .. chInfo.step)
    ImGui.PushStyleVar(ImGui.StyleVar.FramePadding, ImVec2(12, 14))
    Hub.Checkbox("Increment world name mode", chCfg, "incMode")
    if chCfg.incMode then
        ImGui.SeparatorText("Worlds (Increment)")
        ImGui.SetNextItemWidth(300)
        local _, v = ImGui.InputText("Base world name", chCfg.incBase)
        chCfg.incBase = v
        Hub.InputInt("Total worlds", chCfg, "incCount", 1, 300)
        local b = Hub.Trim(chCfg.incBase)
        if b ~= "" then
            local lastIdx = math.max(1, chCfg.incCount) - 1
            local preview = b .. (lastIdx >= 1 and (", " .. b .. "1") or "") .. (lastIdx >= 2 and (" ... " .. b .. tostring(lastIdx)) or "")
            ImGui.TextDisabled("Preview: " .. preview)
        end
    else
        Hub.DrawWorldList(chCfg.worlds)
    end
    Hub.DrawMagList(chCfg.mags)
    ImGui.SeparatorText("Settings")
    Hub.InputInt("Harvest loops per world", chCfg, "harvest", 1, 300)
    Hub.InputInt("Delay (ms)", chCfg, "delay", 0, 300)
    ImGui.PopStyleVar()
end
