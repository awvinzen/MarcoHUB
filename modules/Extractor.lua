local Hub = _G.MarcoHUB
local ext = { query = "", ids = {}, status = "", all = false, busy = false, byId = 0 }
local function ExtCollect(list)
    if ext.busy or #list == 0 then return end
    ext.busy = true
    RunThread(function()
        for _, o in ipairs(list) do Hub.CollectObject(o.oid, o.x, o.y); Sleep(5) end
        ext.busy = false
    end)
end
Hub.tabList[#Hub.tabList + 1] = { "Extractor", function()
    ImGui.SetNextItemWidth(250); local _, t = ImGui.InputText("Item name", ext.query); ext.query = t
    if ImGui.Button("Search", ImVec2(250, 50)) then
        local list, err = Hub.QueryItems(ext.query, 500); ext.ids = {}
        for _, it in ipairs(list) do ext.ids[it.id] = true end
        ext.status = err or (#list .. " item(s) matched.")
    end
    Hub.Checkbox("Show all floating items", ext, "all")
    Hub.InputInt("Item ID", ext, "byId", 0)
    local ok, objs = pcall(GetObjectList); local rows = {}
    if ok and type(objs) == "table" then
        for _, o in pairs(objs) do if ext.all or ext.ids[o.id] or (ext.byId > 0 and o.id == ext.byId) then rows[#rows + 1] = o end end
    end
    if ImGui.Button("Collect all (" .. #rows .. ")", ImVec2(250, 50)) then
        local snap = {}; for _, o in ipairs(rows) do snap[#snap + 1] = Hub.ObjSnap(o) end; ExtCollect(snap)
    end
end }
