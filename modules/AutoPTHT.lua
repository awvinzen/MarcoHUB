local Hub = _G.MarcoHUB
local Log, running, starters, stoppers, panels, magLoops = Hub.Log, Hub.running, Hub.starters, Hub.stoppers, Hub.panels, Hub.magLoops
local MAG_STACK, UWS_ID, UWS_COST, Alive, Count, PlayerTile = Hub.MAG_STACK, Hub.UWS_ID, Hub.UWS_COST, Hub.Alive, Hub.Count, Hub.PlayerTile
local SetLoopPos, SendDialog, Path, RemoveItems, StoreBackpack, SendTakeMagplant = Hub.SetLoopPos, Hub.SendDialog, Hub.Path, Hub.RemoveItems, Hub.StoreBackpack, Hub.SendTakeMagplant
local MagInfoAt, NextAmount, ForEachTile, EnsureWL, InputInt, Checkbox = Hub.MagInfoAt, Hub.NextAmount, Hub.ForEachTile, Hub.EnsureWL, Hub.InputInt, Hub.Checkbox

local cfg = {
    id = 5640,
    seed = 20585,
    delay = 1,
    sizeX = 100,
    sizeY = 240,
    autoSize = true,
    autoRet = false,
    autoUws = false,
    dropSeed = false,
    dropAmount = 50000,
    far = 8,
}

local SP_ID = 5640
local SPLICE_SKIP = 20585
local spCfg = { seed = 20585, swap = false, target = 1 }
local UWS_MIN, UWS_BUYS = 5, 3
local UWS_HOOK = "UwsBlockDialog"

local magplantEmpty = false
local retrieving = false
local pthtCount = 0
local remotes = {}
local magIndex = 0
local spliceMode = false
local spMags = {}
local activeMag = 0

local PthtAlive = Alive("AutoPTHT")
local SpthtAlive = Alive("AutoSPTHT")

local function PlantAlive()
    return running["AutoPTHT"] == true or running["AutoSPTHT"] == true
end

local function UpdateWorldSize()
    local w = GetWorld()
    if w and w.width and w.width > 0 then
        cfg.sizeX, cfg.sizeY = w.width, w.height
    end
end

UpdateWorldSize()

local function IsRemoteMagplant(t)
    return t ~= nil and t.fg == 25004 and t.bg == 682
end

local function FindRemoteMagplants()
    local list = {}
    ForEachTile(PthtAlive, function(x, y, t)
        if IsRemoteMagplant(t) then list[#list + 1] = { x = x, y = y } end
    end)
    return list
end

local function FindSpliceMagplants()
    local list = {}
    ForEachTile(SpthtAlive, function(x, y, t)
        if t ~= nil and t.fg == 25004 and t.bg == 14 then
            list[#list + 1] = { x = x, y = y }
            if #list >= 2 then return true end
        end
    end)
    return list
end

local function TakeRemote(pos)
    SendTakeMagplant(pos.x, pos.y)
    Sleep(2000)
end

local function Find20kMagplants()
    local list = {}
    ForEachTile(PthtAlive, function(x, y, t)
        if t ~= nil and t.fg == 20590 and t.bg ~= 682 then
            list[#list + 1] = { x = x, y = y }
        end
    end)
    return list
end

local function Retrieve20kMagplants()
    local seedBlock = cfg.seed - 1

    retrieving = true

    local left = Count(seedBlock)

    if left > 0 then
        StoreBackpack(seedBlock, left)
        Sleep(300)
    end

    for _, pos in ipairs(Find20kMagplants()) do
        if not PthtAlive() then break end

        local info = MagInfoAt(pos.x, pos.y)
        local id = (info and info.id and info.id ~= 0) and info.id or seedBlock
        local amt = info and info.amount

        if amt == nil then
            for _ = 1, magLoops[2] do
                if not PthtAlive() then break end

                RemoveItems(pos.x, pos.y, MAG_STACK)
                Sleep(10)

                local have = Count(id)
                if have > 0 then StoreBackpack(id, have) end
                Sleep(10)
            end
        else
            while amt > 0 and PthtAlive() do
                local take = math.min(MAG_STACK, amt)

                RemoveItems(pos.x, pos.y, take)
                Sleep(10)

                local have = Count(id)
                if have > 0 then StoreBackpack(id, have) end
                Sleep(10)

                amt = NextAmount(pos.x, pos.y, amt, take)
            end
        end
    end

    Sleep(300)
    retrieving = false
end

local function TakeAllMagplantRemote()
    Sleep(800)
    remotes = FindRemoteMagplants()

    for _, pos in ipairs(remotes) do
        if not PthtAlive() then return end
        TakeRemote(pos)
    end

    magplantEmpty = false
    Sleep(500)
end

local function DropSeedBackpack()
    Sleep(1000)
    SendDialog("dropbp_menu", "drop_amt_" .. cfg.seed .. "|" .. cfg.dropAmount)
    Sleep(1000)
end

local function HandleEmpty()
    if #remotes == 0 then
        remotes = FindRemoteMagplants()
        magIndex = 0
    end

    if #remotes == 0 then return end

    magIndex = magIndex + 1

    if magIndex <= #remotes then
        Sleep(800)
        TakeRemote(remotes[magIndex])
        return
    end

    if cfg.dropSeed then
        DropSeedBackpack()
        if not PthtAlive() then return end
    end

    TakeAllMagplantRemote()
    if not PthtAlive() then return end

    magIndex = 1
    if remotes[1] then TakeRemote(remotes[1]) end
end

local function HandleEmptySplice()
    Sleep(800)
    if spMags[activeMag] then TakeRemote(spMags[activeMag]) end
    magplantEmpty = false
    Sleep(500)
end

local function AutoBuyUWS(alive)
    if not cfg.autoUws or Count(UWS_ID) >= UWS_MIN then return end

    retrieving = true

    AddHook("OnVariant", UWS_HOOK, function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    for _ = 1, UWS_BUYS do
        if not alive() then break end

        if not EnsureWL(UWS_COST, alive) then
            if alive() then Log("Auto buy UWS: not enough WL, DL or BGL.") end
            break
        end

        SendDialog("nv_exchange_list", "buttonClicked|nv_trade_1")
        Sleep(500)
    end

    RemoveHook(UWS_HOOK)
    Sleep(300)

    retrieving = false
end

local PTHT_HOOK = "PTHTBubble"
local ptht_hooked = false

local function OnBubble(var)
    if PlantAlive() and not retrieving and var[0] == "OnTalkBubble" then
        for _, v in pairs(var) do
            if type(v) == "string" and v:lower():find("empty") then
                magplantEmpty = true
                break
            end
        end
    end
    return false
end

local function HookOn()
    if ptht_hooked then return end
    AddHook("call", PTHT_HOOK, OnBubble)
    ptht_hooked = true
end

local function HookOff()
    if not ptht_hooked then return end
    RemoveHook(PTHT_HOOK)
    ptht_hooked = false
end

local function CheckAndTake()
    if not magplantEmpty then return false end

    retrieving = true

    if spliceMode then
        HandleEmptySplice()
    else
        HandleEmpty()
    end

    Sleep(500)
    magplantEmpty = false
    retrieving = false

    return true
end

local function Act(x, y, value)
    local d = cfg.delay

    Path(x, y, 32)
    Sleep(d)

    SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 })
    Sleep(d)

    SendPacketRaw(false, { type = 3, value = value, px = x, py = y, x = x * 32, y = y * 32 })
    Sleep(d)
end

local function Plant(x, y)
    Act(x, y, spliceMode and SP_ID or cfg.id)
end

local function Harvest(x, y) Act(x, y, 18) end

local function FarStep()
    return math.max(1, cfg.far)
end

local function IsRipe(x, y)
    local t = GetTile(x, y)
    local seed = spliceMode and spCfg.seed or cfg.seed
    return t.fg == seed and t.extra.progress >= 1
end

local function Sweep(step, fn, minY)
    local name = spliceMode and "AutoSPTHT" or "AutoPTHT"

    for y = cfg.sizeY - 1, minY or 0, -1 do
        for x = 0, cfg.sizeX - 1, step do
            if not PlantAlive() then return end
            SetLoopPos(name, x, y)
            CheckAndTake()
            if not PlantAlive() then return end
            if fn(x, y) then return end
        end
    end
end

local function PT()
    Sweep(FarStep(), function(x, y)
        if GetTile(x, y).fg == 0 then Plant(x, y) end
    end)
end

local function FillEmptySpace()
    Sweep(1, function(x, y)
        while PlantAlive() and GetTile(x, y).fg == 0 do
            CheckAndTake()
            Plant(x, y)
        end
    end)
end

local function HT()
    Sweep(6, function(x, y)
        if IsRipe(x, y) then Harvest(x, y) end
    end)
end

local function HTSisa()
    Sweep(1, function(x, y)
        while PlantAlive() and IsRipe(x, y) do
            CheckAndTake()
            Harvest(x, y)
        end
    end)
end

local function PTHTLoop()
    remotes = FindRemoteMagplants()
    magIndex = 1
    if remotes[1] then TakeRemote(remotes[1]) end

    while PthtAlive() do
        if cfg.autoRet then Retrieve20kMagplants() end
        if not PthtAlive() then break end

        AutoBuyUWS(PthtAlive)
        if not PthtAlive() then break end

        CheckAndTake()

        HT()
        HTSisa()
        Sleep(500)
        PT()
        FillEmptySpace()
        Sleep(500)

        if PthtAlive() then
            AutoBuyUWS(PthtAlive)
        end

        if PthtAlive() then
            local x, y = PlayerTile()
            SendDialog("world_spray", "tilex|" .. x .. "|\ntiley|" .. y .. "|\nusingid|12600|")
            Sleep(500)
            HT()
            HTSisa()

            if PthtAlive() then
                pthtCount = pthtCount + 1
            end
        end
    end

    retrieving = false
    running["AutoPTHT"] = false
    HookOff()
end

local function NeedSplice(t)
    if t == nil or t.fg == 0 or t.fg == SPLICE_SKIP or t.fg == spCfg.seed then return false end
    if t.extra == nil or type(t.extra.progress) ~= "number" then return false end
    return t.extra.progress ~= 1
end

local function UseMagplant(i)
    retrieving = true
    activeMag = i
    Sleep(800)
    if spMags[i] then TakeRemote(spMags[i]) end
    Sleep(500)
    magplantEmpty = false
    retrieving = false
end

local function PlantFirstSeed()
    local step = FarStep()

    for y = cfg.sizeY - 1, 0, -1 do
        for x = 0, cfg.sizeX - 1, step do
            if not SpthtAlive() then return 0 end
            SetLoopPos("AutoSPTHT", x, y)
            if magplantEmpty then return y end
            if GetTile(x, y).fg == 0 then Plant(x, y) end
        end
    end

    for y = cfg.sizeY - 1, 0, -1 do
        for x = 0, cfg.sizeX - 1 do
            while SpthtAlive() and GetTile(x, y).fg == 0 do
                SetLoopPos("AutoSPTHT", x, y)
                if magplantEmpty then return y end
                Plant(x, y)
            end

            if not SpthtAlive() then return 0 end
        end
    end

    return 0
end

local function SplicePass(lastY)
    Sweep(FarStep(), function(x, y)
        if NeedSplice(GetTile(x, y)) then Plant(x, y) end
    end, lastY)
end

local function SplicePassSisa(lastY)
    Sweep(1, function(x, y)
        local tries = 0

        while SpthtAlive() and tries < 3 do
            if not NeedSplice(GetTile(x, y)) then break end
            CheckAndTake()
            Plant(x, y)
            tries = tries + 1
        end
    end, lastY)
end

local function SPTHTLoop()
    spMags = FindSpliceMagplants()

    if #spMags < 2 then
        Log("Splice magplants not found (need 2 magplants with bg 14).")
        running["AutoSPTHT"] = false
        HookOff()
        if not PthtAlive() then spliceMode = false end
        return
    end

    if spCfg.swap then spMags[1], spMags[2] = spMags[2], spMags[1] end

    while SpthtAlive() and pthtCount < spCfg.target do
        activeMag = 0

        AutoBuyUWS(SpthtAlive)
        if not SpthtAlive() then break end

        HT()
        HTSisa()
        Sleep(500)
        if not SpthtAlive() then break end

        UseMagplant(1)
        local lastY = PlantFirstSeed()
        if not SpthtAlive() then break end

        UseMagplant(2)
        SplicePass(lastY)
        if not SpthtAlive() then break end

        SplicePassSisa(lastY)
        if not SpthtAlive() then break end

        activeMag = 0
        Sleep(500)

        AutoBuyUWS(SpthtAlive)
        if not SpthtAlive() then break end

        local x, y = PlayerTile()
        SendDialog("world_spray", "tilex|" .. x .. "|\ntiley|" .. y .. "|\nusingid|12600|")
        Sleep(500)
        HT()
        HTSisa()

        if SpthtAlive() then pthtCount = pthtCount + 1 end
    end

    if SpthtAlive() then
        Log("SPTHT finished: " .. pthtCount .. "/" .. spCfg.target)
    end

    retrieving = false
    running["AutoSPTHT"] = false
    HookOff()
    if not PthtAlive() then spliceMode = false end
end

starters.AutoPTHT = function()
    magplantEmpty = false
    retrieving = false
    spliceMode = false
    pthtCount = 0
    if cfg.autoSize then UpdateWorldSize() end
    HookOn()
    RunThread(PTHTLoop)
end

starters.AutoSPTHT = function()
    magplantEmpty = false
    retrieving = false
    spliceMode = true
    activeMag = 0
    pthtCount = 0
    if cfg.autoSize then UpdateWorldSize() end
    HookOn()
    RunThread(SPTHTLoop)
end

stoppers.AutoPTHT = function()
    retrieving = false
    HookOff()
end

stoppers.AutoSPTHT = stoppers.AutoPTHT

panels.AutoPTHT = function()
    ImGui.Text("PTHT count: " .. pthtCount)
    ImGui.Spacing()

    InputInt("Remote ID", cfg, "id")
    InputInt("Seed ID", cfg, "seed")
    InputInt("Delay (ms)", cfg, "delay", 0)
    InputInt("Far", cfg, "far", 1)

    Checkbox("Auto retrieve 20k magplant", cfg, "autoRet")
    Checkbox("Auto buy UWS", cfg, "autoUws")
    Checkbox("Auto drop seed backpack", cfg, "dropSeed")

    ImGui.BeginDisabled(not cfg.dropSeed)
    InputInt("Drop amount", cfg, "dropAmount", 1)
    ImGui.EndDisabled()

    Checkbox("Auto world size", cfg, "autoSize")
    if cfg.autoSize then UpdateWorldSize() end

    ImGui.BeginDisabled(cfg.autoSize)
    InputInt("Size X", cfg, "sizeX", 1)
    InputInt("Size Y", cfg, "sizeY", 1)
    ImGui.EndDisabled()
end

panels.AutoSPTHT = function()
    ImGui.Text("SPTHT count: " .. pthtCount .. " / " .. spCfg.target)
    ImGui.Spacing()

    InputInt("SPTHT amount", spCfg, "target", 1)
    InputInt("Result seed ID", spCfg, "seed")
    InputInt("Delay (ms)", cfg, "delay", 0)
    InputInt("Far", cfg, "far", 1)

    Checkbox("Auto buy UWS", cfg, "autoUws")
    Checkbox("Swap magplant order", spCfg, "swap")

    Checkbox("Auto world size", cfg, "autoSize")
    if cfg.autoSize then UpdateWorldSize() end

    ImGui.BeginDisabled(cfg.autoSize)
    InputInt("Size X", cfg, "sizeX", 1)
    InputInt("Size Y", cfg, "sizeY", 1)
    ImGui.EndDisabled()
end
