local Hub = _G.MarcoHUB
local tabList, ItemName, QueryItems, CollectObject, ObjSnap, InputInt = Hub.tabList, Hub.ItemName, Hub.QueryItems, Hub.CollectObject, Hub.ObjSnap, Hub.InputInt
local Checkbox = Hub.Checkbox

local ext = { query = "", ids = {}, status = "", all = false, busy = false, byId = 0 }
local EXT_MAX = 300

local function ExtCollect(list)
    if ext.busy or #list == 0 then return end

    ext.busy = true

    RunThread(function()
        for _, o in ipairs(list) do
            CollectObject(o.oid, o.x, o.y)
            Sleep(5)
        end

        ext.busy = false
    end)
end

local function ExtSearch()
    local list, err = QueryItems(ext.query, 500)

    ext.ids = {}

    for _, it in ipairs(list) do
        ext.ids[it.id] = true
    end

    ext.status = err or ((#list == 0) and "No items found." or (#list .. " item(s) matched."))
end

local function ExtRows()
    local rows = {}
    local ok, objs = pcall(GetObjectList)

    if not ok or type(objs) ~= "table" then return rows end

    for _, o in pairs(objs) do
        if ext.all or ext.ids[o.id] then
            rows[#rows + 1] = o
            if #rows >= EXT_MAX then break end
        end
    end

    table.sort(rows, function(a, b) return a.oid < b.oid end)

    return rows
end

local function ExtByIdList(id)
    local list = {}
    local ok, objs = pcall(GetObjectList)

    if not ok or type(objs) ~= "table" then return list end

    for _, o in pairs(objs) do
        if o.id == id then list[#list + 1] = ObjSnap(o) end
    end

    table.sort(list, function(a, b) return a.oid < b.oid end)

    return list
end

local function DrawExtractor()

    ImGui.SetNextItemWidth(250)
    local _, text = ImGui.InputText("Item name", ext.query)
    ext.query = text

    ImGui.BeginDisabled(ext.query == "")
    if ImGui.Button("Search", ImVec2(250, 50)) then
        ExtSearch()
    end
    ImGui.EndDisabled()

    Checkbox("Show all floating items", ext, "all")

    if ext.status ~= "" then
        ImGui.TextWrapped(ext.status)
    end

    ImGui.SeparatorText("Collect all by ID")

    InputInt("Item ID", ext, "byId", 0)

    local idList = (ext.byId > 0) and ExtByIdList(ext.byId) or {}

    if ext.byId > 0 then
        ImGui.Text(ItemName(ext.byId) .. ": " .. #idList .. " floating item(s)")
    end

    ImGui.BeginDisabled(#idList == 0 or ext.busy)
    if ImGui.Button("Collect all by ID", ImVec2(250, 50)) then
        ExtCollect(idList)
    end
    ImGui.EndDisabled()

    ImGui.SeparatorText("Floating items")

    local rows = ExtRows()

    ImGui.Text("Floating items: " .. #rows)

    ImGui.BeginDisabled(#rows == 0 or ext.busy)
    if ImGui.Button("Collect all", ImVec2(250, 50)) then
        local list = {}

        for _, o in ipairs(rows) do
            list[#list + 1] = ObjSnap(o)
        end

        ExtCollect(list)
    end
    ImGui.EndDisabled()

    if ImGui.BeginChild("extlist", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        if next(ext.ids) == nil and not ext.all then
            ImGui.TextDisabled("Search an item name or tick Show all floating items")
        elseif ImGui.BeginTable("extractor", 5, ImGui.TableFlags.RowBg | ImGui.TableFlags.Borders) then
            ImGui.TableSetupColumn("OID")
            ImGui.TableSetupColumn("ID")
            ImGui.TableSetupColumn("Name")
            ImGui.TableSetupColumn("Amount")
            ImGui.TableSetupColumn("")
            ImGui.TableHeadersRow()

            for _, o in ipairs(rows) do
                ImGui.TableNextRow()

                ImGui.TableNextColumn()
                ImGui.TextUnformatted(tostring(o.oid))

                ImGui.TableNextColumn()
                ImGui.TextUnformatted(tostring(o.id))

                ImGui.TableNextColumn()
                ImGui.TextUnformatted(ItemName(o.id))

                ImGui.TableNextColumn()
                ImGui.TextUnformatted(tostring(o.amount))

                ImGui.TableNextColumn()
                ImGui.PushID(o.oid)
                if ImGui.Button("Collect") then
                    ExtCollect({ ObjSnap(o) })
                end
                ImGui.PopID()
            end

            ImGui.EndTable()
        end
    end
    ImGui.EndChild()
end

tabList[#tabList + 1] = { "Extractor", DrawExtractor }
