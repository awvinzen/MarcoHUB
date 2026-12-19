local Hub = _G.MarcoHUB
local Log, running, starters, tabList, StartScript, StopScript = Hub.Log, Hub.running, Hub.starters, Hub.tabList, Hub.StartScript, Hub.StopScript
local MAG_STACK, Alive, Count, SendDialog, Path, ItemName = Hub.MAG_STACK, Hub.Alive, Hub.Count, Hub.SendDialog, Hub.Path, Hub.ItemName
local Trim, CollectObject, InputInt, Checkbox = Hub.Trim, Hub.CollectObject, Hub.InputInt, Hub.Checkbox

local cw = {
    file = "",
    delay = 100,
    step = "Idle",
    label = "",
    done = 0,
    total = 0,
    status = "",
    need = {},
    missing = {},
    keepBg = true,
    fromBackpack = false,
}

local BEDROCK = 8
local CW_SKIP = { [0] = true, [6] = true, [8] = true }
local SONG_TYPE = 28
local RenderAlive = Alive("RenderWorld")

local typeCache = {}

local function ItemType(id)
    local t = typeCache[id]
    if t ~= nil then return t end

    local ok, info = pcall(GetItemInfo, id)

    t = (ok and type(info) == "table" and info.type) or -1
    typeCache[id] = t

    return t
end

local function WorldFilePath(name)
    local safe = (tostring(name):gsub("[^%w_%-]", "_"))
    return GetAbsolutePath("MarcoWorld_" .. safe .. ".txt")
end

local function BuildNeed(tiles)
    local fgc, bgc = {}, {}

    for _, t in ipairs(tiles) do
        if t.fg ~= 0 then fgc[t.fg] = (fgc[t.fg] or 0) + 1 end
        if t.bg ~= 0 then bgc[t.bg] = (bgc[t.bg] or 0) + 1 end
    end

    local list = {}

    for id, n in pairs(fgc) do
        list[#list + 1] = { id = id, name = ItemName(id), kind = "FG", count = n }
    end

    for id, n in pairs(bgc) do
        list[#list + 1] = { id = id, name = ItemName(id), kind = "BG", count = n }
    end

    table.sort(list, function(a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.name < b.name
    end)

    return list
end

local function LogNeed(list, title)
    Log(title)

    for _, n in ipairs(list) do
        Log("[" .. n.kind .. "] " .. n.name .. " (" .. n.id .. ") x" .. n.count)
    end

    if #list == 0 then Log("(nothing to place)") end
end

local function DoCopy(key, song)
    local alive = Alive(key)

    cw.done, cw.total, cw.status = 0, 0, ""

    local w = GetWorld()

    if not w or not w.name then
        cw.status = "World not found."
        running[key] = false
        return
    end

    if type(io) ~= "table" then
        cw.status = "File access (io) is not available."
        running[key] = false
        return
    end

    cw.step = song and "Scanning songs (item type 28)" or "Reading tiles"
    cw.total = w.height

    local lines = { "MARCOWORLD1|" .. w.name .. "|" .. w.width .. "|" .. w.height }
    local tiles = {}

    for y = 0, w.height - 1 do
        if not alive() then
            cw.step, cw.status = "Idle", "Copy stopped."
            return
        end

        for x = 0, w.width - 1 do
            local t = GetTile(x, y)

            if t then
                local fg, bg = t.fg or 0, t.bg or 0

                if fg == BEDROCK then
                    fg, bg = 0, 0
                elseif song then
                    fg = 0
                    if bg ~= 0 and ItemType(bg) ~= SONG_TYPE then bg = 0 end
                elseif CW_SKIP[fg] then
                    fg = 0
                end

                if fg ~= 0 or bg ~= 0 then
                    lines[#lines + 1] = string.format("%d,%d,%d,%d", x, y, fg, bg)
                    tiles[#tiles + 1] = { x = x, y = y, fg = fg, bg = bg }
                end
            end
        end

        cw.done = y + 1

        if y % 10 == 0 then Sleep(1) end
    end

    if song and #tiles == 0 then
        cw.status = "No song tiles (item type 28) found in this world."
        cw.step = "Idle"
        running[key] = false
        return
    end

    cw.step = "Saving file"

    local fileName = song and (tostring(w.name) .. "_song") or tostring(w.name)
    local path = WorldFilePath(fileName)
    local ok, f = pcall(io.open, path, "w")

    if not ok or not f then
        cw.status = "Cannot write file: " .. path
    else
        f:write(table.concat(lines, "\n"))
        f:close()

        cw.file = fileName
        cw.status = "Saved " .. #tiles .. (song and " song tiles to " or " tiles to ") .. path
        Log(cw.status)

        cw.need = BuildNeed(tiles)
        LogNeed(cw.need, "Required items to render " .. fileName .. ":")
    end

    cw.step = "Idle"
    running[key] = false
end

local function LoadWorldFile(name)
    if type(io) ~= "table" then return nil, "File access (io) is not available." end

    local path = WorldFilePath(name)
    local ok, f = pcall(io.open, path, "r")

    if not ok or not f then return nil, "File not found: " .. path end

    local tiles, first = {}, true

    for line in f:lines() do
        if first then
            first = false

            if not line:find("^MARCOWORLD1|") then
                f:close()
                return nil, "Invalid world file."
            end
        else
            local x, y, fg, bg = line:match("^(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+)$")

            if x then
                tiles[#tiles + 1] = { x = tonumber(x), y = tonumber(y), fg = tonumber(fg), bg = tonumber(bg) }
            end
        end
    end

    f:close()

    return tiles, path
end

local function NewestObject(id)
    local ok, objs = pcall(GetObjectList)

    if not ok or type(objs) ~= "table" then return nil end

    local best

    for _, o in pairs(objs) do
        if o.id == id and (not best or o.oid > best.oid) then best = o end
    end

    return best
end

local function TakeFromBackpack(id)
    for _ = 1, 3 do
        if not RenderAlive() then return false end

        local old = NewestObject(id)
        local oldOid = old and old.oid or 0

        SendDialog("dropbp_menu", "drop_amt_" .. id .. "|" .. MAG_STACK)

        local waited = 0

        while waited < 3000 and RenderAlive() do
            Sleep(150)
            waited = waited + 150

            local o = NewestObject(id)

            if o and o.oid > oldOid then
                local x, y = math.floor(o.pos.x / 32), math.floor(o.pos.y / 32)

                CollectObject(o.oid, x, y)

                for _ = 1, 5 do
                    Sleep(200)
                    if Count(id) > 0 then return true end
                end

                break
            end
        end
    end

    return Count(id) > 0
end

local function EnsureItem(id)
    if Count(id) > 0 then return true end
    if cw.missing[id] then return false end

    if cw.fromBackpack then
        cw.step = "Taking " .. ItemName(id) .. " from backpack"

        local ok = TakeFromBackpack(id)

        cw.step = cw.label

        if ok then return true end
    end

    cw.missing[id] = true
    Log("Missing " .. ItemName(id) .. " (" .. id .. "): not in inventory, skipping its tiles.")

    return false
end

local function PlaceTile(x, y, id, width)
    local sx, sy = x, y - 1

    if y <= 0 then
        sx, sy = ((x + 1 <= width - 1) and (x + 1) or (x - 1)), y
    end

    local d = cw.delay

    Path(sx, sy, 32)
    Sleep(d)

    SendPacketRaw(false, { type = 3, value = id, px = x, py = y, x = sx * 32, y = sy * 32 })
    Sleep(d)
end

local function RenderPass(tiles, kind, width, height)
    local placed = 0

    for i, t in ipairs(tiles) do
        if not RenderAlive() then return placed end

        local id = t[kind]

        if id ~= 0 and t.x < width and t.y < height then
            local cur = GetTile(t.x, t.y)

            local blocked = kind == "bg" and cw.keepBg and cur and (cur.bg or 0) ~= 0

            if cur and not blocked and cur[kind] ~= id and EnsureItem(id) then
                PlaceTile(t.x, t.y, id, width)
                placed = placed + 1
            end
        end

        cw.done = i
    end

    return placed
end

local function RenderWorldLoop()
    cw.done, cw.total, cw.status = 0, 0, ""
    cw.missing = {}

    local tiles, info = LoadWorldFile(Trim(cw.file))

    if not tiles then
        cw.status = info
        running["RenderWorld"] = false
        return
    end

    local world = GetWorld()

    if not world then
        cw.status = "World not found."
        running["RenderWorld"] = false
        return
    end

    cw.need = BuildNeed(tiles)
    LogNeed(cw.need, "Required items to render " .. Trim(cw.file) .. ":")

    table.sort(tiles, function(a, b)
        if a.y ~= b.y then return a.y > b.y end
        return a.x < b.x
    end)

    cw.total = #tiles

    local placed = { bg = 0, fg = 0 }
    local labels = { bg = "Placing background", fg = "Placing foreground" }

    for _, kind in ipairs({ "bg", "fg" }) do
        for round = 1, 3 do
            if not RenderAlive() then break end

            cw.label = labels[kind] .. " (round " .. round .. "/3)"
            cw.step = cw.label
            cw.done = 0

            local n = RenderPass(tiles, kind, world.width, world.height)
            placed[kind] = placed[kind] + n

            if n == 0 then break end

            Sleep(500)
        end
    end

    if RenderAlive() then
        cw.status = "Done. Placed " .. placed.bg .. " background and " .. placed.fg .. " foreground."
        Log(cw.status)
    else
        cw.status = "Render stopped."
    end

    cw.step = "Idle"
    running["RenderWorld"] = false
end

starters.CopyWorld = function()
    RunThread(function() DoCopy("CopyWorld", false) end)
end

starters.CopySong = function()
    RunThread(function() DoCopy("CopySong", true) end)
end

starters.RenderWorld = function()
    RunThread(RenderWorldLoop)
end

local function DrawCopyWorld()
    local copying = running["CopyWorld"] == true
    local songing = running["CopySong"] == true
    local rendering = running["RenderWorld"] == true
    local busy = copying or songing or rendering

    local w = GetWorld()
    ImGui.Text("Current world: " .. ((w and w.name) and tostring(w.name) or "-"))

    ImGui.SetNextItemWidth(250)
    local _, text = ImGui.InputText("World file name", cw.file)
    cw.file = text

    InputInt("Delay (ms)", cw, "delay", 0)
    Checkbox("Keep existing background", cw, "keepBg")
    Checkbox("Take from backpack when out of items", cw, "fromBackpack")

    ImGui.Spacing()
    ImGui.Text("Step: " .. cw.step)
    ImGui.Text("Progress: " .. cw.done .. " / " .. cw.total)

    if cw.status ~= "" then
        ImGui.TextWrapped(cw.status)
    end

    ImGui.Spacing()

    ImGui.BeginDisabled(busy)
    if ImGui.Button("Copy World", ImVec2(-1, 60)) then
        StartScript("CopyWorld")
    end

    if ImGui.Button("Copy Song", ImVec2(-1, 60)) then
        StartScript("CopySong")
    end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(busy or Trim(cw.file) == "")
    if ImGui.Button("Render World", ImVec2(-1, 60)) then
        StartScript("RenderWorld")
    end

    if ImGui.Button("Show required items", ImVec2(-1, 50)) then
        local tiles, info = LoadWorldFile(Trim(cw.file))

        if tiles then
            cw.need = BuildNeed(tiles)
            LogNeed(cw.need, "Required items to render " .. Trim(cw.file) .. ":")
            cw.status = #cw.need .. " item type(s) needed."
        else
            cw.status = info
        end
    end
    ImGui.EndDisabled()

    ImGui.BeginDisabled(not busy)
    if ImGui.Button("Stop", ImVec2(-1, 60)) then
        if copying then StopScript("CopyWorld") end
        if songing then StopScript("CopySong") end
        if rendering then StopScript("RenderWorld") end
    end
    ImGui.EndDisabled()

    ImGui.SeparatorText("Required items")

    if ImGui.BeginChild("cwneed", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        if #cw.need == 0 then
            ImGui.TextDisabled("Copy a world or press Show required items")
        else
            for _, n in ipairs(cw.need) do
                ImGui.TextWrapped("[" .. n.kind .. "] " .. n.name .. " (" .. n.id .. ")  need " .. n.count .. "  /  inventory " .. Count(n.id))
            end
        end
    end
    ImGui.EndChild()
end

tabList[#tabList + 1] = { "Copy World", DrawCopyWorld }
