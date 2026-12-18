-- Dex Ultimate: Global Command Palette (Ctrl+Alt+P)
-- Inspired by OpenDex CommandPalette.lua

local plugin = ...
local window, content = plugin:CreateWindow("Command Palette", 420, 320)
local Lib = plugin.Lib
local Apps = plugin.Apps

local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
pad.Parent = content

local search = Instance.new("TextBox")
search.Size = UDim2.new(1, 0, 0, 32)
search.PlaceholderText = "Type a Dex command or app (Explorer, Properties, Console, Save...)..."
search.Text = ""
search.ClearTextOnFocus = false
search.TextSize = 14
search.TextColor3 = Color3.fromRGB(240, 242, 248)
search.BackgroundColor3 = Color3.fromRGB(32, 35, 44)
search.BorderSizePixel = 0
local sc = Instance.new("UICorner")
sc.CornerRadius = UDim.new(0, 6)
sc.Parent = search
search.Parent = content

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(0, 40)
list.Size = UDim2.new(1, 0, 1, -40)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.ScrollBarThickness = 5
list.Parent = content

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 4)
layout.Parent = list

local function openApp(name)
    if Apps and Apps[name] and type(Apps[name].Open) == "function" then
        Apps[name].Open()
    elseif Apps and Apps[name] and Apps[name].Window and type(Apps[name].Window.Show) == "function" then
        Apps[name].Window:Show()
    else
        plugin:Warn("App unavailable: " .. tostring(name))
    end
end

local commands = {
    { label = "Open Explorer", cat = "App", run = function() openApp("Explorer") end },
    { label = "Open Properties", cat = "App", run = function() openApp("Properties") end },
    { label = "Open Script Viewer", cat = "App", run = function() openApp("ScriptViewer") end },
    { label = "Open Console", cat = "App", run = function() openApp("Console") end },
    { label = "Open Save Instance (RuStudio XML)", cat = "App", run = function() openApp("SaveInstance") end },
    { label = "Open AI Bridge (MCP)", cat = "App", run = function() openApp("AIBridge") end },
    { label = "Open Asset Manager", cat = "App", run = function() openApp("AssetManager") end },
    { label = "Open Reference Finder", cat = "App", run = function() openApp("ReferenceFinder") end },
    { label = "Open Activity Viewer", cat = "App", run = function() openApp("ActivityViewer") end },
    { label = "Open Model Viewer", cat = "App", run = function() openApp("ModelViewer") end },
    { label = "Open Transform Tools", cat = "App", run = function() openApp("TransformTools") end },
    { label = "Open Input Macros", cat = "App", run = function() openApp("InputMacros") end },
    { label = "Open Plugin Manager", cat = "App", run = function() openApp("PluginManager") end },
    { label = "Open Reconstructor", cat = "App", run = function() openApp("Reconstructor") end },
    { label = "Clear Output (Console)", cat = "Action", run = function()
        if Apps and Apps.Console and type(Apps.Console.Clear) == "function" then Apps.Console.Clear() end
    end },
    { label = "Explorer: Copy Selected Path", cat = "Action", run = function()
        local sel = Apps and Apps.Explorer and Apps.Explorer.Selection and Apps.Explorer.Selection.List
        if sel and sel[1] and sel[1].Obj and setclipboard then
            setclipboard(sel[1].Obj:GetFullName())
            plugin:Log("Copied: " .. sel[1].Obj:GetFullName())
        end
    end },
}

local function render(query)
    for _, c in ipairs(list:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local q = tostring(query or ""):lower()
    for _, item in ipairs(commands) do
        local hay = (item.label .. " " .. item.cat):lower()
        if q == "" or hay:find(q, 1, true) then
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1, -4, 0, 30)
            b.TextXAlignment = Enum.TextXAlignment.Left
            b.Text = string.format("  [%s] %s", item.cat, item.label)
            b.TextSize = 13
            b.TextColor3 = Color3.fromRGB(235, 238, 245)
            b.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
            b.BorderSizePixel = 0
            local bc = Instance.new("UICorner")
            bc.CornerRadius = UDim.new(0, 4)
            bc.Parent = b
            b.MouseButton1Click:Connect(function()
                window:Hide()
                local ok, err = pcall(item.run)
                if not ok then plugin:Warn(tostring(err)) end
            end)
            b.Parent = list
        end
    end
end

search:GetPropertyChangedSignal("Text"):Connect(function() render(search.Text) end)
render("")

plugin:RegisterButton("open", function()
    window:Show()
    search:CaptureFocus()
end)

pcall(function()
    plugin:RegisterAction({
        Id = "open_palette",
        Name = "Command Palette",
        Surface = "Global",
        Shortcut = "Ctrl+Alt+P",
    }, function()
        window:Show()
        search:CaptureFocus()
    end)
end)
