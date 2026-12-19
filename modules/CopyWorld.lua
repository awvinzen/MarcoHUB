local Hub = _G.MarcoHUB
local cw = { file = "", delay = 100, step = "Idle", done = 0, total = 0, status = "", keepBg = true }
local function FilePath(name) return GetAbsolutePath("MarcoWorld_" .. tostring(name):gsub("[^%w_%-]", "_") .. ".txt") end
local function DoCopy(key, song)
    local w = GetWorld(); if not w or type(io) ~= "table" then Hub.running[key] = false; return end
    local lines = { "MARCOWORLD1|" .. w.name .. "|" .. w.width .. "|" .. w.height }
    for y = 0, w.height - 1 do
        for x = 0, w.width - 1 do
            local t = GetTile(x, y)
            if t then
                local fg, bg = t.fg or 0, t.bg or 0
                if fg == 8 then fg, bg = 0, 0 elseif song then fg = 0 elseif fg == 6 then fg = 0 end
                if fg ~= 0 or bg ~= 0 then lines[#lines + 1] = string.format("%d,%d,%d,%d", x, y, fg, bg) end
            end
        end
    end
    local name = song and (w.name .. "_song") or w.name
    local f = io.open(FilePath(name), "w")
    if f then f:write(table.concat(lines, "\n")); f:close(); cw.file, cw.status = name, "Saved " .. name end
    Hub.running[key] = false
end
Hub.starters.CopyWorld = function() RunThread(function() DoCopy("CopyWorld", false) end) end
Hub.starters.CopySong = function() RunThread(function() DoCopy("CopySong", true) end) end
Hub.tabList[#Hub.tabList + 1] = { "Copy World", function()
    ImGui.SetNextItemWidth(250); local _, t = ImGui.InputText("World file name", cw.file); cw.file = t
    Hub.InputInt("Delay (ms)", cw, "delay", 0); Hub.Checkbox("Keep existing background", cw, "keepBg")
    if cw.status ~= "" then ImGui.TextWrapped(cw.status) end
    if ImGui.Button("Copy World", ImVec2(-1, 50)) then Hub.StartScript("CopyWorld") end
    if ImGui.Button("Copy Song", ImVec2(-1, 50)) then Hub.StartScript("CopySong") end
end }
