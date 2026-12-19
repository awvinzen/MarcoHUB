local Hub = _G.MarcoHUB
local find = { query = "", results = {}, status = "" }
Hub.tabList[#Hub.tabList + 1] = { "Find Item ID", function()
    ImGui.SetNextItemWidth(250); local _, t = ImGui.InputText("Item name", find.query); find.query = t
    if ImGui.Button("Search", ImVec2(250, 50)) then
        local list, err = Hub.QueryItems(find.query, 100); find.results = list; find.status = err or (#list .. " found.")
    end
    if find.status ~= "" then ImGui.TextWrapped(find.status) end
    for _, item in ipairs(find.results) do
        if ImGui.Selectable(item.name .. " [" .. item.id .. "]", false) then ImGui.SetClipboardText(tostring(item.id)) end
    end
end }
