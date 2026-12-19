local Hub = _G.MarcoHUB
local tabList, QueryItems = Hub.tabList, Hub.QueryItems

local find = { query = "", results = {}, status = "" }
local FIND_MAX = 100

local function SearchItems(q)
    local list, err = QueryItems(q, FIND_MAX)

    find.results = list
    find.status = err or ((#list == 0) and "No items found." or (#list .. " found. Tap to copy ID."))
end

local function DrawFindItem()
    ImGui.SeparatorText("Find Item ID")

    ImGui.SetNextItemWidth(250)
    local _, text = ImGui.InputText("Item name", find.query)
    find.query = text

    ImGui.BeginDisabled(find.query == "")
    if ImGui.Button("Search", ImVec2(250, 50)) then
        SearchItems(find.query)
    end
    ImGui.EndDisabled()

    if find.status ~= "" then
        ImGui.TextWrapped(find.status)
    end

    if ImGui.BeginChild("results", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        for _, item in ipairs(find.results) do
            ImGui.PushID(item.id)
            if ImGui.Selectable(item.name .. "  [" .. item.id .. "]", false) then
                ImGui.SetClipboardText(tostring(item.id))
            end
            ImGui.PopID()
        end
    end
    ImGui.EndChild()
end

tabList[#tabList + 1] = { "Find Item ID", DrawFindItem }
