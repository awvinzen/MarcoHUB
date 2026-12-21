local Hub = _G.MarcoHUB
local Log, running, starters, stoppers, panels = Hub.Log, Hub.running, Hub.starters, Hub.stoppers, Hub.panels
local Alive, Path, Trim, JoinWorld, InputInt = Hub.Alive, Hub.Path, Hub.Trim, Hub.JoinWorld, Hub.InputInt
local CollectObject, ObjSnap, ItemName = Hub.CollectObject, Hub.ObjSnap, Hub.ItemName

local teCfg = {
    base = "",
    count = 1,
    item = 874,
}

local teInfo = { world = "", index = 0, total = 0, left = 0, taken = 0, step = "Idle" }

local TE_NAME = "RotationTakeEgg"
local TE_FAST = 1
local TE_RESEND = 400
local TE_CONFIRM = 600
local TE_STALL = 15000
local TE_TRIES = 6

local TeAlive = Alive(TE_NAME)

local function TeFloating(item)
    local list = {}
    local ok, objs = pcall(GetObjectList)

    if not ok or type(objs) ~= "table" then return list end

    for _, o in pairs(objs) do
        if o.id == item then
            local snap = ObjSnap(o)
            snap.amount = tonumber(o.amount) or 1
            list[#list + 1] = snap
        end
    end

    table.sort(list, function(a, b) return a.oid < b.oid end)

    return list
end

local function TeTakeWorld(item)
    local sent, tries, known = {}, {}, {}
    local curX, curY
    local best, progressAt, emptySince = nil, GetTick(), nil

    while TeAlive() do
        local list = TeFloating(item)
        local now = GetTick()
        local present = {}

        for _, o in ipairs(list) do present[o.oid] = true end

        for oid, amount in pairs(known) do
            if not present[oid] then
                teInfo.taken = teInfo.taken + amount
                known[oid] = nil
            end
        end

        if #list == 0 then
            teInfo.left = 0
            emptySince = emptySince or now

            if now - emptySince >= TE_CONFIRM then return true end

            Sleep(TE_FAST)
        else
            emptySince = nil

            local left, exhausted = 0, true

            for _, o in ipairs(list) do
                known[o.oid] = o.amount
                left = left + o.amount

                if (tries[o.oid] or 0) < TE_TRIES then exhausted = false end
            end

            teInfo.left = left

            if exhausted then
                Log("Could not take " .. left .. " item(s) in this world, moving on.")
                return false
            end

            if best == nil or left < best then
                best, progressAt = left, now
            elseif now - progressAt >= TE_STALL then
                Log("No progress taking items (" .. left .. " left), moving on.")
                return false
            end

            teInfo.step = "Taking items (" .. left .. " left)"

            local fresh = {}

            for _, o in ipairs(list) do
                local t = sent[o.oid]

                if (tries[o.oid] or 0) < TE_TRIES and (not t or now - t >= TE_RESEND) then
                    fresh[#fresh + 1] = o
                end
            end

            table.sort(fresh, function(a, b)
                local ta, tb = tries[a.oid] or 0, tries[b.oid] or 0

                if ta ~= tb then return ta < tb end

                return a.oid < b.oid
            end)

            for _, o in ipairs(fresh) do
                if not TeAlive() then return false end

                sent[o.oid] = GetTick()
                tries[o.oid] = (tries[o.oid] or 0) + 1

                if o.x ~= curX or o.y ~= curY then
                    Path(o.x, o.y, 32)
                    curX, curY = o.x, o.y
                    Sleep(TE_FAST)
                end

                CollectObject(o.oid, o.x, o.y)
                Sleep(TE_FAST)
            end

            Sleep(TE_FAST)
        end
    end

    return false
end

local function TeLoop()
    local base = Trim(teCfg.base)
    local total = math.max(1, teCfg.count)
    local item = teCfg.item
    local valid = true

    if base == "" then
        Log("Enter a base world name.")
        valid = false
    end

    if item <= 0 then
        Log("Enter a valid Item ID.")
        valid = false
    end

    if valid then
        local worlds = {}

        for i = 0, total - 1 do
            worlds[#worlds + 1] = (i == 0) and base or (base .. tostring(i))
        end

        teInfo.total = #worlds

        for i, name in ipairs(worlds) do
            if not TeAlive() then break end

            teInfo.index, teInfo.world, teInfo.left = i, name, 0

            if JoinWorld(name, TeAlive, function(s) teInfo.step = s end) then
                local before = teInfo.taken

                teInfo.step = "Taking items"

                if TeTakeWorld(item) then
                    Log(name .. ": took " .. (teInfo.taken - before) .. " item(s).")
                end
            else
                Log("Could not enter world: " .. name)
            end
        end

        if TeAlive() then Log(TE_NAME .. " Done") end
    end

    teInfo.step = "Idle"
    running[TE_NAME] = false
end

starters.RotationTakeEgg = function()
    teInfo.world, teInfo.index, teInfo.total = "", 0, 0
    teInfo.left, teInfo.taken, teInfo.step = 0, 0, "Starting"
    RunThread(TeLoop)
end

stoppers.RotationTakeEgg = function()
    teInfo.step = "Idle"
end

panels.RotationTakeEgg = function()
    ImGui.Text("World: " .. (teInfo.world ~= "" and teInfo.world or "-") .. "  (" .. teInfo.index .. "/" .. teInfo.total .. ")")
    ImGui.Text("Step: " .. teInfo.step)
    ImGui.Text("Taken: " .. teInfo.taken)
    ImGui.Spacing()

    ImGui.PushStyleVar(ImGui.StyleVar.FramePadding, ImVec2(12, 14))

    ImGui.SeparatorText("Worlds (Increment)")
    ImGui.SetNextItemWidth(300)
    local _, v = ImGui.InputText("Base world name", teCfg.base)
    teCfg.base = v
    InputInt("Total worlds", teCfg, "count", 1, 300)

    local previewBase = Trim(teCfg.base)

    if previewBase ~= "" then
        local lastIdx = math.max(1, teCfg.count) - 1
        local ex = previewBase

        if lastIdx >= 1 then ex = ex .. ", " .. previewBase .. "1" end
        if lastIdx >= 2 then ex = ex .. " ... " .. previewBase .. tostring(lastIdx) end

        ImGui.TextDisabled("Preview: " .. ex)
    end

    ImGui.SeparatorText("Settings")

    InputInt("Item ID", teCfg, "item", 0, 300)

    if teCfg.item > 0 then
        ImGui.TextDisabled("Item: " .. ItemName(teCfg.item))
    end

    ImGui.PopStyleVar()
    ImGui.Spacing()
end
