local function Log(msg)
    LogToConsole(tostring(msg))
end

-- SHARED STATE

local scripts = { "AutoPTHT", "AutoSPTHT", "HTProvider", "ChickenRotation", "PlaceProviderRotation", "RotationTakeEgg", "AutoRetriveMag", "AutoExchange", "AutoPutPlat", "AutoPNB" }
local extraKeys = { "DropByID", "WlToDl", "ExchangeList", "CopyWorld", "CopySong", "RenderWorld", "PlayRecord" }

-- ACCESS TIER

local access = _G.MarcoHUBAuth
local fullAccess = type(access) ~= "table" or (access.passed == true and access.allowedScripts == nil)
local allowedScripts = type(access) == "table" and type(access.allowedScripts) == "table" and access.allowedScripts or {}

if not fullAccess then
    for i = #scripts, 1, -1 do
        if not allowedScripts[scripts[i]] then table.remove(scripts, i) end
    end
end
local showPos = { AutoPTHT = true, AutoSPTHT = true, HTProvider = true, ChickenRotation = true, PlaceProviderRotation = true, AutoPutPlat = true }
local loopPos = {}
local selected = nil
local running = {}
local starters, stoppers, panels, tabList = {}, {}, {}, {}
local StartScript, StopScript

local magLoops = { 220, 100, 30 }
local MAG_STACK = 250
local UWS_ID, WL_ID, DL_ID, BGL_ID = 12600, 242, 1796, 7188
local UWS_COST = 15

-- SHARED HELPERS

local function Alive(name)
    return function() return running[name] == true end
end

local function Count(id)
    return GetItemCount(id) or 0
end

local function PlayerTile()
    local p = GetLocal().pos
    return math.floor(p.x / 32), math.floor(p.y / 32)
end

local function SetLoopPos(name, x, y)
    loopPos[name] = { x = x, y = y }
end

local function SendDialog(name, fields)
    SendPacket(2, "action|dialog_return\ndialog_name|" .. name .. "\n" .. fields)
end

local function Path(x, y, state)
    SendPacketRaw(false, { state = state, px = x, py = y, x = x * 32, y = y * 32 })
end

local function RemoveItems(x, y, amount)
    SendDialog("itemsucker_block", "tilex|" .. x .. "|\ntiley|" .. y .. "|\nitemtoremove|" .. amount .. "|")
end

local function StoreBackpack(id, count)
    SendDialog("manoProfile", "storeItemid|" .. id .. "|\nverify|1|\ncount|" .. count)
end

local function SendTakeMagplant(x, y)
    SendDialog("itemsucker_block",
        "tilex|" .. x .. "|\ntiley|" .. y .. "|\nbuttonClicked|getplantationdevice\nchk_enablesucking|1")
end

local function MagInfoAt(x, y)
    local t = GetTile(x, y)

    if t and t.extra and t.extra.magplant then
        return t.extra.magplant
    end

    return nil
end

local function NextAmount(x, y, amt, take)
    local info = MagInfoAt(x, y)
    local n = info and info.amount

    if n ~= nil and n < amt then return n end

    return amt - take
end

local function ForEachTile(alive, fn)
    local w = GetWorld()
    for y = 0, w.height - 1 do
        for x = 0, w.width - 1 do
            if not alive() then return "dead" end
            if fn(x, y, GetTile(x, y)) then return "stopped" end
        end
    end
end

local ItemName

do
    local cache = {}

    ItemName = function(id)
        local n = cache[id]
        if n then return n end

        local ok, info = pcall(GetItemInfo, id)

        if ok and type(info) == "table" and info.name then
            n = info.name
        else
            n = "Item " .. tostring(id)
        end

        cache[id] = n
        return n
    end
end

local function QueryItems(q, max)
    local out = {}

    if type(GetItemsByPartialName) ~= "function" then
        return out, "GetItemsByPartialName is not available."
    end

    local ok, res = pcall(GetItemsByPartialName, q)

    if not ok or type(res) ~= "table" then
        return out, "Search failed."
    end

    for _, v in pairs(res) do
        local info = v

        if type(v) == "number" and type(GetItemInfo) == "function" then
            local ok2, r = pcall(GetItemInfo, v)
            info = ok2 and r or nil
        end

        if type(info) == "table" and info.name and info.id then
            out[#out + 1] = { id = info.id, name = info.name }
            if #out >= max then break end
        end
    end

    table.sort(out, function(a, b) return a.id < b.id end)

    return out
end

local function MoveRightWait()
    local x, y = PlayerTile()
    FindPath(x + 1, y, 500)

    local t = 0

    while t < 3000 do
        if (PlayerTile()) == x + 1 then
            Sleep(500)
            return true
        end

        Sleep(100)
        t = t + 100
    end

    return false
end

local function Trim(s)
    local t = tostring(s or ""):gsub("^%s+", "")
    return (t:gsub("%s+$", ""))
end

local function WaitCount(id, min, alive)
    local t = 0

    while t < 3000 and alive() do
        if Count(id) >= min then return true end
        Sleep(100)
        t = t + 100
    end

    return Count(id) >= min
end

local function WaitUntil(cond, timeout, alive)
    local t = 0

    while t < timeout and alive() do
        if cond() then return true end
        Sleep(100)
        t = t + 100
    end

    return cond() and true or false
end

local function BreakLock(id)
    SendPacketRaw(false, { type = 10, value = id })
end

local function EnsureDL(min, alive)
    if Count(DL_ID) >= min then return true end
    if Count(BGL_ID) < 1 then return false end

    BreakLock(BGL_ID)
    return WaitCount(DL_ID, min, alive)
end

local function EnsureWL(min, alive)
    if Count(WL_ID) >= min then return true end
    if not EnsureDL(1, alive) then return false end

    BreakLock(DL_ID)
    return WaitCount(WL_ID, min, alive)
end

local function InWorld(name)
    local w = GetWorld()
    return w ~= nil and w.name ~= nil and tostring(w.name):upper() == name:upper()
end

local function JoinWorld(name, alive, onStep)
    if InWorld(name) then return true end

    for _ = 1, 3 do
        if not alive() then return false end

        if onStep then onStep("Warping to " .. name) end
        RequestJoinWorld(name)

        if WaitUntil(function() return InWorld(name) end, 15000, alive) then
            WaitUntil(function() return GetLocal() ~= nil end, 5000, alive)
            Sleep(1500)
            return true
        end
    end

    return false
end

local function CollectObject(oid, x, y)
    SendPacketRaw(false, { type = 0, state = 0, value = 0, px = x, py = y, x = x * 32, y = y * 32 })
    Sleep(1)

    SendPacketRaw(false, { type = 11, value = oid, px = x, py = y, x = x * 32, y = y * 32 })
end

local function ObjSnap(o)
    return { oid = o.oid, x = math.floor(o.pos.x / 32), y = math.floor(o.pos.y / 32) }
end

local function ProviderPass(id, d, alive, name)
    local world = GetWorld()

    if not world then return false end

    for y = world.height - 1, 0, -1 do
        if not alive() then return true end

        for x = 1, world.width - 1, 6 do
            if not alive() then return true end

            SetLoopPos(name, x, y)

            local t = GetTile(x, y)

            if t and t.fg == id and t.extra and t.extra.progress >= 1 then
                Path(x, y, 32)
                Sleep(d)

                SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 })
                Sleep(d)

                SendPacketRaw(false, { type = 3, value = 18, px = x, py = y, x = x * 32, y = y * 32 })
                Sleep(d)
            end
        end
    end

    return true
end

local function DrawLoopPos(name)
    local p = loopPos[name]

    if running[name] and p then
        ImGui.Text("Tile: X " .. p.x .. ", Y " .. p.y)
    else
        ImGui.TextDisabled("Tile: -")
    end
end

local function WindowTitle()
    local ok, x, y = pcall(PlayerTile)

    if ok and x then
        return "Marco HUB   [X: " .. x .. ", Y: " .. y .. "]###MarcoHUB"
    end

    return "Marco HUB   [X: -, Y: -]###MarcoHUB"
end

local function AnyScriptRunning()
    for _, name in ipairs(scripts) do
        if running[name] then return true end
    end

    for _, name in ipairs(extraKeys) do
        if running[name] then return true end
    end

    return false
end

-- UI HELPERS

local function InputInt(label, tbl, key, min, width)
    ImGui.SetNextItemWidth(width or 250)
    local _, v = ImGui.InputInt(label, tbl[key])
    if min and v < min then v = min end
    tbl[key] = v
end

local function Checkbox(label, tbl, key)
    local _
    _, tbl[key] = ImGui.Checkbox(label, tbl[key])
end

local function DrawWorldList(worlds)
    ImGui.SeparatorText("Worlds")

    for i = 1, #worlds do
        ImGui.PushID(i)
        ImGui.SetNextItemWidth(300)
        local _, v = ImGui.InputText("World " .. i, worlds[i])
        worlds[i] = v
        ImGui.PopID()
    end

    if ImGui.Button("Add world") then
        worlds[#worlds + 1] = ""
    end

    ImGui.SameLine()

    ImGui.BeginDisabled(#worlds <= 1)
    if ImGui.Button("Remove world") then
        table.remove(worlds)
    end
    ImGui.EndDisabled()
end

local function DrawMagList(mags)
    ImGui.SeparatorText("Magplants")

    for i, m in ipairs(mags) do
        ImGui.PushID(1000 + i)
        ImGui.Text("Magplant " .. i)
        InputInt("X", m, "x", 0, 300)
        InputInt("Y", m, "y", 1, 300)
        ImGui.Spacing()
        ImGui.PopID()
    end

    if ImGui.Button("Add magplant") then
        mags[#mags + 1] = { x = 0, y = 1 }
    end

    ImGui.SameLine()

    ImGui.BeginDisabled(#mags <= 1)
    if ImGui.Button("Remove magplant") then
        table.remove(mags)
    end
    ImGui.EndDisabled()
end

-- START / STOP

StartScript = function(name)
    if running[name] then return end

    if not fullAccess and not allowedScripts[name] then
        Log("Locked: " .. name .. " is not available on your access tier.")
        return
    end

    if (name == "AutoPTHT" and running["AutoSPTHT"]) or (name == "AutoSPTHT" and running["AutoPTHT"]) then
        Log("Stop AutoPTHT / AutoSPTHT first before starting the other one.")
        return
    end

    running[name] = true
    loopPos[name] = nil
    Log("Start: " .. name)
    if starters[name] then starters[name]() end
end

StopScript = function(name)
    running[name] = false
    loopPos[name] = nil
    Log("Stop: " .. name)

    if stoppers[name] then stoppers[name]() end
end

-- SHARED API FOR MODULES

_G.MarcoHUB = {
    Log = Log, loopPos = loopPos, scripts = scripts, extraKeys = extraKeys,
    running = running, starters = starters, stoppers = stoppers, panels = panels,
    tabList = tabList, StartScript = StartScript, StopScript = StopScript, magLoops = magLoops,
    MAG_STACK = MAG_STACK, UWS_ID = UWS_ID, WL_ID = WL_ID, DL_ID = DL_ID,
    BGL_ID = BGL_ID, UWS_COST = UWS_COST, Alive = Alive, Count = Count,
    PlayerTile = PlayerTile, SetLoopPos = SetLoopPos, SendDialog = SendDialog, Path = Path,
    RemoveItems = RemoveItems, StoreBackpack = StoreBackpack, SendTakeMagplant = SendTakeMagplant, MagInfoAt = MagInfoAt,
    NextAmount = NextAmount, ForEachTile = ForEachTile, ItemName = ItemName, QueryItems = QueryItems,
    MoveRightWait = MoveRightWait, Trim = Trim, WaitCount = WaitCount, WaitUntil = WaitUntil,
    BreakLock = BreakLock, EnsureDL = EnsureDL, EnsureWL = EnsureWL, InWorld = InWorld,
    JoinWorld = JoinWorld, CollectObject = CollectObject, ObjSnap = ObjSnap, ProviderPass = ProviderPass,
    AnyScriptRunning = AnyScriptRunning, InputInt = InputInt, Checkbox = Checkbox, DrawWorldList = DrawWorldList,
    DrawMagList = DrawMagList,
}

-- MODULE LOADER

local BASE_URL = "https://raw.githubusercontent.com/awvinzen/MarcoHUB/main/modules/"

local loadOrder = {
    "AutoPTHT",
    "HTProvider",
    "ChickenRotation",
    "PlaceProviderRotation",
    "RotationTakeEgg",
    "AutoRetriveMag",
    "AutoExchange",
    "AutoPutPlat",
    "AutoPNB",
    "Exchange",
    "Extractor",
    "CopyWorld",
    "Backpack",
    "Record",
    "FindItemID",
}

local function FetchCode(url)
    local ok, res = pcall(MakeRequest, url, "GET")

    if not ok or not res then return nil end

    if type(res) == "table" then
        if res.error or (res.status and res.status ~= 200) then return nil end
        return res.content or res.body
    end

    if type(res) == "string" then return res end

    return nil
end

local function LoadModule(name)
    local url = BASE_URL .. name .. ".lua?t=" .. tostring(os.time and os.time() or 0)
    local code = FetchCode(url)

    if not code or code == "" then
        Log("Failed to fetch module: " .. name)
        return
    end

    local fn, err = load(code, "@" .. name .. ".lua")

    if not fn then
        Log("Syntax error in " .. name .. ": " .. tostring(err))
        return
    end

    local ok, runErr = pcall(fn)

    if not ok then
        Log("Error running " .. name .. ": " .. tostring(runErr))
    end
end

for _, name in ipairs(loadOrder) do
    if fullAccess or allowedScripts[name] then
        LoadModule(name)
    end
end

-- MAIN SCRIPT TAB

local function DrawMainScript()
    if ImGui.BeginChild("list", ImVec2(200, 0), ImGui.ChildFlags.Borders) then
        for _, name in ipairs(scripts) do
            if ImGui.Selectable(name, selected == name) then
                selected = name
            end
        end
    end
    ImGui.EndChild()

    ImGui.SameLine()

    if ImGui.BeginChild("detail", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        if selected then
            local isRunning = running[selected] == true

            ImGui.Text(selected)
            ImGui.Separator()
            ImGui.Text("Status: " .. (isRunning and "Running" or "Stopped"))

            if showPos[selected] then DrawLoopPos(selected) end

            ImGui.Spacing()

            if panels[selected] then
                panels[selected]()
            else
                ImGui.TextDisabled("Module not loaded.")
            end

            ImGui.Spacing()

            ImGui.BeginDisabled(isRunning)
            if ImGui.Button("Start " .. selected, ImVec2(-1, 60)) then
                StartScript(selected)
            end
            ImGui.EndDisabled()

            ImGui.BeginDisabled(not isRunning)
            if ImGui.Button("Stop " .. selected, ImVec2(-1, 60)) then
                StopScript(selected)
            end
            ImGui.EndDisabled()
        else
            ImGui.TextDisabled("Select a script on the left")
        end
    end
    ImGui.EndChild()
end

-- MAIN RENDER

local function Render()
    ImGui.SetNextWindowPos(ImVec2(50, 50), ImGui.Cond.FirstUseEver)
    ImGui.SetNextWindowSize(ImVec2(680, 520), ImGui.Cond.FirstUseEver)

    local visible = ImGui.Begin(WindowTitle())

    if visible then
        if ImGui.BeginTabBar("tabs", ImGui.TabBarFlags.FittingPolicyScroll or 0) then
            if ImGui.BeginTabItem("Main Script") then
                DrawMainScript()
                ImGui.EndTabItem()
            end

            for _, tab in ipairs(tabList) do
                if ImGui.BeginTabItem(tab[1]) then
                    tab[2]()
                    ImGui.EndTabItem()
                end
            end

            ImGui.EndTabBar()
        end
    end

    ImGui.End()
end

AddHook("OnDraw", "ScriptManagerUI", Render)
