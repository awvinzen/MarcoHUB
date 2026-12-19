local Hub = _G.MarcoHUB
local Log, loopPos, running, starters, stoppers, panels = Hub.Log, Hub.loopPos, Hub.running, Hub.starters, Hub.stoppers, Hub.panels
local MAG_STACK, Alive, Count, SetLoopPos, SendDialog, Path = Hub.MAG_STACK, Hub.Alive, Hub.Count, Hub.SetLoopPos, Hub.SendDialog, Hub.Path
local RemoveItems, StoreBackpack, SendTakeMagplant, MagInfoAt, NextAmount, Trim = Hub.RemoveItems, Hub.StoreBackpack, Hub.SendTakeMagplant, Hub.MagInfoAt, Hub.NextAmount, Hub.Trim
local WaitUntil, JoinWorld, InputInt, DrawWorldList, DrawMagList = Hub.WaitUntil, Hub.JoinWorld, Hub.InputInt, Hub.DrawWorldList, Hub.DrawMagList
local CollectObject, ObjSnap, ItemName = Hub.CollectObject, Hub.ObjSnap, Hub.ItemName

local pvCfg = {
    worlds = { "" },
    mags = { { x = 0, y = 1 }, { x = 1, y = 1 } },
    remote = 5640,
    item = 872,
    delay = 1,
}

local pvInfo = { world = "", index = 0, total = 0, step = "Idle" }
local pv = { idx = 1, empty = false, ignore = false, allEmpty = false, item = 872 }

local PV_NAME = "PlaceProviderRotation"
local PV_MAG = 25004
local PV_FAR = 6
local PV_DROP = 50000
local PV_DROPS = 2
local PV_NEED = 65000
local PV_EXTRA = 3
local PV_WAIT = 20000
local PV_TRIES = 5
local PV_INV_MAX = 250
local PV_FAST = 1
local PV_ARRIVE = 1500
local PV_STORE_WAIT = 250
local PV_TAKE_WAIT = 220
local PV_RESEND = 300
local PV_COLLECT_TRIES = 6
local PV_CONFIRM = 350
local PV_STALL = 12000
local PV_BREAK_HITS = 25
local PV_HOOK = "ProviderRotBubble"
local PV_DIALOG = "ProviderRotDialog"

local PvAlive = Alive(PV_NAME)
local hooked = false

local function OnPvBubble(var)
    if PvAlive() and not pv.ignore and var[0] == "OnTalkBubble" then
        for _, v in pairs(var) do
            if type(v) == "string" and v:lower():find("empty") then
                pv.empty = true
                break
            end
        end
    end
    return false
end

local function PvHookOn()
    if hooked then return end

    AddHook("call", PV_HOOK, OnPvBubble)

    AddHook("OnVariant", PV_DIALOG, function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    hooked = true
end

local function PvHookOff()
    if not hooked then return end
    RemoveHook(PV_HOOK)
    RemoveHook(PV_DIALOG)
    hooked = false
end

local function Wait(min)
    Sleep(math.max(pvCfg.delay, min))
end

local function PvStand(m)
    Path(m.x, m.y - 1, 32)
    Wait(60)
end

local function PvHasMag(m)
    local t = GetTile(m.x, m.y)
    return t ~= nil and t.fg == PV_MAG
end

local function PvEnsureMag(m)
    for _ = 1, 4 do
        if not PvAlive() then return false end
        if PvHasMag(m) then return true end

        PvStand(m)
        SendPacketRaw(false, { type = 3, value = PV_MAG, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })

        if WaitUntil(function() return PvHasMag(m) end, 1500, PvAlive) then return true end
    end

    return false
end

local function PvSet(m)
    PvStand(m)
    SendDialog("itemsucker_block", "tilex|" .. m.x .. "|\ntiley|" .. m.y .. "|\nselectitem|" .. pv.item .. "|")
    Wait(200)
end

local function PvTotal(mags)
    local sum, readable = 0, false

    for _, m in ipairs(mags) do
        local info = MagInfoAt(m.x, m.y)

        if info and info.amount ~= nil then
            sum = sum + info.amount
            readable = true
        end
    end

    return sum, readable
end

local function PvDrop(m)
    PvStand(m)
    SendDialog("dropbp_menu", "drop_amt_" .. pv.item .. "|" .. PV_DROP)
    Wait(700)
end

local function PvWaitFilled(mags)
    local _, readable = PvTotal(mags)

    if not readable then
        WaitUntil(function() return false end, PV_WAIT, PvAlive)
        return nil
    end

    return WaitUntil(function()
        local s = PvTotal(mags)
        return s >= PV_NEED
    end, PV_WAIT, PvAlive)
end

local function PvInvMax()
    return PV_INV_MAX
end

local function PvWaitCount(cond, timeout)
    local t0 = GetTick()
    local limit = timeout or PV_ARRIVE

    while PvAlive() and GetTick() - t0 < limit do
        if cond(Count(pv.item)) then return true end
        Sleep(PV_FAST)
    end

    return cond(Count(pv.item)) and true or false
end

local function PvStore(all)
    local keep = all and 0 or 1
    local have = Count(pv.item)

    if have <= keep then return false end

    StoreBackpack(pv.item, have - keep)
    PvWaitCount(function(n) return n <= keep end, PV_STORE_WAIT)

    return true
end

local function PvStoreKeepOne(id)
    local itemId = id or pv.item
    local have = Count(itemId)

    if have > 1 then
        StoreBackpack(itemId, have - 1)
        Sleep(100)
        return true
    end

    return false
end

local function PvFloating(item)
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

local function PvRestoreOne()
    if not PvAlive() or Count(pv.item) >= 1 then return end

    local known = {}

    for _, o in ipairs(PvFloating(pv.item)) do known[o.oid] = true end

    SendDialog("dropbp_menu", "drop_amt_" .. pv.item .. "|1")

    local t0 = GetTick()

    while PvAlive() and GetTick() - t0 < PV_ARRIVE do
        for _, o in ipairs(PvFloating(pv.item)) do
            if not known[o.oid] then
                CollectObject(o.oid, o.x, o.y)
                PvWaitCount(function(n) return n >= 1 end, PV_TAKE_WAIT)
                return
            end
        end

        Sleep(PV_FAST)
    end
end

local function PvCollectFloating(mags)
    local item = pv.item
    local max = PvInvMax()
    local sent, tries = {}, {}
    local curX, curY
    local best, progressAt, emptySince = nil, GetTick(), nil
    local emptied = false

    while PvAlive() do
        local list = PvFloating(item)
        local now = GetTick()

        if #list == 0 then
            emptySince = emptySince or now

            if now - emptySince >= PV_CONFIRM then break end

            if Count(item) > 1 then PvStore() end
            Sleep(PV_FAST)
        else
            emptySince = nil

            local left = 0

            for _, o in ipairs(list) do left = left + o.amount end

            local exhausted = true

            for _, o in ipairs(list) do
                if (tries[o.oid] or 0) < PV_COLLECT_TRIES then
                    exhausted = false
                    break
                end
            end

            if exhausted then
                Log("Could not collect " .. left .. " floating item(s).")
                break
            end

            if best == nil or left < best then
                best, progressAt = left, now
            elseif now - progressAt >= PV_STALL then
                Log("Could not collect " .. left .. " floating item(s).")
                break
            end

            pvInfo.step = "Collecting floating items (" .. left .. " left)"

            local have = Count(item)
            local room = max - have
            local batch, fresh, used = {}, {}, 0

            for _, o in ipairs(list) do
                local t = sent[o.oid]

                if (tries[o.oid] or 0) < PV_COLLECT_TRIES and (not t or now - t >= PV_RESEND) then
                    fresh[#fresh + 1] = o
                end
            end

            table.sort(fresh, function(a, b)
                local ta, tb = tries[a.oid] or 0, tries[b.oid] or 0

                if ta ~= tb then return ta < tb end

                return a.oid < b.oid
            end)

            for _, o in ipairs(fresh) do
                if used + o.amount <= room then
                    batch[#batch + 1] = o
                    used = used + o.amount
                end
            end

            if #batch == 0 and #fresh > 0 then
                if have > 1 then
                    PvStore()
                elseif have == 1 then
                    emptied = PvStore(true) or emptied
                else
                    batch[1], used = fresh[1], fresh[1].amount
                end
            end

            if #batch > 0 then
                for _, o in ipairs(batch) do
                    if not PvAlive() then return end

                    sent[o.oid] = GetTick()
                    tries[o.oid] = (tries[o.oid] or 0) + 1

                    if o.x ~= curX or o.y ~= curY then
                        Path(o.x, o.y, 32)
                        curX, curY = o.x, o.y
                    end

                    CollectObject(o.oid, o.x, o.y)
                    Sleep(PV_FAST)
                end

                local target = have + used
                PvWaitCount(function(n) return n >= target end, PV_TAKE_WAIT)
                if Count(item) > 1 then PvStore() end
            elseif #fresh == 0 then
                Sleep(PV_FAST)
            end
        end
    end

    if Count(item) > 1 then PvStore() end

    if emptied and Count(item) == 0 then PvRestoreOne() end

    PvStand(mags[1])
end

local function PvLoadChickens(mags)
    for i = 1, PV_DROPS do
        if not PvAlive() then return false end

        pvInfo.step = "Dropping chickens (" .. i .. "/" .. PV_DROPS .. ")"
        PvDrop(mags[1])
    end

    pvInfo.step = "Checking magplants"

    local ok = PvWaitFilled(mags)
    local extra = 0

    while ok == false and extra < PV_EXTRA and PvAlive() do
        extra = extra + 1

        pvInfo.step = "Dropping extra chickens (" .. extra .. "/" .. PV_EXTRA .. ")"
        PvDrop(mags[1])

        pvInfo.step = "Checking magplants"
        ok = PvWaitFilled(mags)
    end

    if ok == false then
        local s = PvTotal(mags)

        Log("Magplants hold " .. s .. " / " .. PV_NEED .. " chickens.")

        return s > 0
    end

    if ok then PvCollectFloating(mags) end

    return true
end

local function PvTakeRemote(m)
    SendTakeMagplant(m.x, m.y)
    Sleep(900)
end

local function PvNext(mags)
    pv.ignore = true
    pv.idx = pv.idx + 1

    if pv.idx > #mags then
        pv.allEmpty = true
    else
        Sleep(350)
        PvTakeRemote(mags[pv.idx])
    end

    Sleep(200)
    pv.empty = false
    pv.ignore = false
end

local function PvFarStep()
    return PV_FAR
end

local function PvPlace(x, y)
    local d = pvCfg.delay

    Path(x, y, 32)
    if d > 0 then Sleep(d) end

    SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 })
    if d > 0 then Sleep(d) end

    SendPacketRaw(false, { type = 3, value = pvCfg.remote, px = x, py = y, x = x * 32, y = y * 32 })
    if d > 0 then Sleep(d) end
end

local function PvPlacePass(mags, world, step, maxTries)
    local left = 0
    local stride = math.max(1, step or 1)
    local triesLimit = math.max(1, maxTries or 1)

    for y = world.height - 1, 0, -1 do
        for x = 0, world.width - 1, stride do
            if not PvAlive() or pv.allEmpty then return left end

            SetLoopPos(PV_NAME, x, y)

            if pv.empty then PvNext(mags) end
            if pv.allEmpty then return left end

            local tries = 0

            while PvAlive() and not pv.allEmpty and tries < triesLimit do
                local t = GetTile(x, y)

                if not t or t.fg ~= 0 then break end

                PvPlace(x, y)

                if pv.empty then PvNext(mags) end

                tries = tries + 1
            end

            local t = GetTile(x, y)
            if t and t.fg == 0 then left = left + 1 end
        end
    end

    return left
end

local function PvRetrieve(mags)
    PvCollectFloating(mags)

    local max = PvInvMax()

    for i, m in ipairs(mags) do
        if not PvAlive() then return end

        pvInfo.step = "Retrieving chickens " .. i .. "/" .. #mags

        PvStand(m)

        local info = MagInfoAt(m.x, m.y)
        local id = (info and info.id and info.id ~= 0) and info.id or pv.item

        PvStoreKeepOne(id)

        local stale = 0
        local maxStale = 12

        while PvAlive() do
            if not PvHasMag(m) then break end

            info = MagInfoAt(m.x, m.y)
            if info and info.id and info.id ~= 0 then id = info.id end

            local amt = info and info.amount

            if amt ~= nil and amt <= 0 then
                break
            end

            local have = Count(id)
            local room = math.max(0, max - have)

            if room <= 0 then
                PvStoreKeepOne(id)
                have = Count(id)
                room = math.max(0, max - have)
                if room <= 0 then
                    Sleep(50)
                end
            end

            local take = amt ~= nil
                and math.min(MAG_STACK, room, amt)
                or math.min(MAG_STACK, room)

            if take > 0 then
                RemoveItems(m.x, m.y, take)
                Sleep(10)

                local after = Count(id)
                PvStoreKeepOne(id)
                Sleep(10)

                local nextInfo = MagInfoAt(m.x, m.y)
                local nextAmt = nextInfo and nextInfo.amount

                if nextAmt ~= nil then
                    if nextAmt <= 0 then break end
                    if amt ~= nil and nextAmt >= amt and after <= have then
                        stale = stale + 1
                    else
                        stale = 0
                    end
                else
                    if after > have then
                        stale = 0
                    else
                        stale = stale + 1
                    end
                end
            else
                stale = stale + 1
                Sleep(30)
            end

            if stale >= maxStale then
                local check = MagInfoAt(m.x, m.y)
                if not check or check.amount == nil or check.amount <= 0 then
                    break
                end
                stale = 0
            end
        end

        PvStoreKeepOne(id)
    end
end

local function PvMagStillHasItems(m)
    local info = MagInfoAt(m.x, m.y)
    if info and info.amount ~= nil and info.amount > 0 then
        return true, info.amount
    end
    return false, 0
end

local function PvBreak(m)
    local hasLeft, rem = PvMagStillHasItems(m)
    if hasLeft then
        Log("Skipping break magplant at " .. m.x .. "," .. m.y .. " (still has " .. tostring(rem) .. " items).")
        return
    end

    PvStand(m)

    for _ = 1, 3 do
        for _ = 1, PV_BREAK_HITS do
            if not PvAlive() then return end
            if not PvHasMag(m) then return end

            SendPacketRaw(false, { type = 3, value = 18, px = m.x, py = m.y, x = m.x * 32, y = (m.y - 1) * 32 })
            if pvCfg.delay > 0 then Sleep(pvCfg.delay) end
        end

        Sleep(200)
    end
end

local function PvRunWorld(mags)
    local placed = {}

    pv.ignore, pv.empty, pv.allEmpty, pv.idx = true, false, false, 1

    pvInfo.step = "Preparing magplants"

    for i, m in ipairs(mags) do
        if not PvAlive() then return end

        if PvEnsureMag(m) then
            placed[#placed + 1] = m
        else
            Log("Failed to prepare magplant " .. i .. " at " .. m.x .. "," .. m.y)
        end
    end

    if #placed == 0 then
        Log("No magplant available, skipping world.")
        return
    end

    pvInfo.step = "Setting magplants"

    for _, m in ipairs(placed) do
        if not PvAlive() then return end
        PvSet(m)
    end

    local ready = PvLoadChickens(placed)
    if not PvAlive() then return end

    local world = GetWorld()

    if ready and world then
        pvInfo.step = "Taking remote"
        Sleep(400)
        PvTakeRemote(placed[1])

        pv.empty, pv.ignore = false, false

        local farStep = PvFarStep()

        for pass = 1, 3 do
            if not PvAlive() or pv.allEmpty then break end

            pvInfo.step = "Placing providers (pass " .. pass .. "/3)"
            PvPlacePass(placed, world, farStep, 1)

            if not PvAlive() or pv.allEmpty then break end

            pvInfo.step = "Filling empty slots (pass " .. pass .. "/3)"
            local left = PvPlacePass(placed, world, 1, PV_TRIES)

            if left == 0 then break end
        end

        loopPos[PV_NAME] = nil

        if pv.allEmpty and PvAlive() then
            Log("All magplants are empty before the world was full.")
        end
    else
        Log("No chickens in the magplants, skipping placing.")
    end

    pv.ignore = true

    if not PvAlive() then return end

    PvRetrieve(placed)
    if not PvAlive() then return end

    for i, m in ipairs(placed) do
        if not PvAlive() then return end

        pvInfo.step = "Breaking magplant " .. i .. "/" .. #placed
        PvBreak(m)
    end
end

local function PvLoop()
    local worlds, mags = {}, {}

    for _, w in ipairs(pvCfg.worlds) do
        local n = Trim(w)
        if n ~= "" then worlds[#worlds + 1] = n end
    end

    for _, m in ipairs(pvCfg.mags) do
        mags[#mags + 1] = { x = m.x, y = m.y }
    end

    local valid = true

    pv.item = pvCfg.item

    if #worlds == 0 then
        Log("Enter at least one world name.")
        valid = false
    end

    if pv.item <= 0 then
        Log("Enter a valid Item ID.")
        valid = false
    end

    for i, m in ipairs(mags) do
        if m.y < 1 then
            Log("Magplant " .. i .. ": Y must be at least 1.")
            valid = false
        end
    end

    if valid then
        PvHookOn()
        pvInfo.total = #worlds

        for i, name in ipairs(worlds) do
            if not PvAlive() then break end

            pvInfo.index, pvInfo.world = i, name

            if JoinWorld(name, PvAlive, function(s) pvInfo.step = s end) then
                PvRunWorld(mags)
            else
                Log("Could not enter world: " .. name)
            end
        end

        if PvAlive() then Log(PV_NAME .. " Done") end
    end

    PvHookOff()
    pvInfo.step = "Idle"
    loopPos[PV_NAME] = nil
    running[PV_NAME] = false
end

starters.PlaceProviderRotation = function()
    pvInfo.world, pvInfo.index, pvInfo.total, pvInfo.step = "", 0, 0, "Starting"
    RunThread(PvLoop)
end

stoppers.PlaceProviderRotation = function()
    PvHookOff()
    pvInfo.step = "Idle"
end

panels.PlaceProviderRotation = function()
    ImGui.Text("World: " .. (pvInfo.world ~= "" and pvInfo.world or "-") .. "  (" .. pvInfo.index .. "/" .. pvInfo.total .. ")")
    ImGui.Text("Step: " .. pvInfo.step)
    ImGui.Spacing()

    ImGui.PushStyleVar(ImGui.StyleVar.FramePadding, ImVec2(12, 14))

    DrawWorldList(pvCfg.worlds)
    DrawMagList(pvCfg.mags)

    ImGui.SeparatorText("Settings")

    InputInt("Remote ID", pvCfg, "remote", 0, 300)
    InputInt("Item ID", pvCfg, "item", 0, 300)

    if pvCfg.item > 0 then
        ImGui.TextDisabled("Item: " .. ItemName(pvCfg.item))
    end

    InputInt("Delay (ms)", pvCfg, "delay", 0, 300)

    ImGui.PopStyleVar()
    ImGui.Spacing()
end
