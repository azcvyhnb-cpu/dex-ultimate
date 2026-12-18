-- Dex Ultimate: GotoNext Part/Model/Folder Sequential Navigator
-- Clean .dexplugin port of user's gotopartnext.iy

local plugin = ...
local Players = game:GetService("Players")
local window, content = plugin:CreateWindow("GotoNext", 340, 220)
local Lib = plugin.Lib

local running = false
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 12), UDim.new(0, 12)
pad.Parent = content

local function makeBox(placeholder, val, y)
    local tb = Instance.new("TextBox")
    tb.Position = UDim2.fromOffset(0, y)
    tb.Size = UDim2.new(1, 0, 0, 28)
    tb.PlaceholderText = placeholder
    tb.Text = val
    tb.ClearTextOnFocus = false
    tb.TextSize = 13
    tb.TextColor3 = Color3.fromRGB(238, 240, 246)
    tb.BackgroundColor3 = Color3.fromRGB(32, 34, 42)
    tb.Parent = content
    return tb
end

local containerBox = makeBox("Container path or Explorer selection (e.g. Workspace.Stages)", "", 0)
local prefixBox = makeBox("Optional name prefix filter (blank = all)", "", 36)
local delayBox = makeBox("Delay seconds between stops (default 1.0)", "1.0", 72)

local status = Instance.new("TextLabel")
status.Position = UDim2.fromOffset(0, 108)
status.Size = UDim2.new(1, 0, 0, 24)
status.BackgroundTransparency = 1
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = "Idle. Select a Folder/Model in Explorer or enter path."
Lib.StudioText(status)
status.Parent = content

local function resolveTarget()
    local raw = containerBox.Text:match("^%s*(.-)%s*$")
    if raw == "" then
        local sel = plugin.Apps and plugin.Apps.Explorer and plugin.Apps.Explorer.Selection and plugin.Apps.Explorer.Selection.List
        return sel and sel[1] and sel[1].Obj or nil
    end
    local cur = game
    for seg in raw:gmatch("[^%.]+") do
        cur = (cur == game and pcall(function() return game:GetService(seg) end) and game:GetService(seg)) or cur:FindFirstChild(seg)
        if not cur then return nil end
    end
    return cur
end

local function partCFrame(obj)
    if obj:IsA("BasePart") then return obj.CFrame end
    if obj:IsA("Model") then return obj:GetPivot() end
    local p = obj:FindFirstChildWhichIsA("BasePart", true)
    return p and p.CFrame or nil
end

local function startNav()
    if running then return end
    local container = resolveTarget()
    if not container then
        status.Text = "Target container not found."
        return
    end
    local prefix = prefixBox.Text:lower()
    local waitSec = math.max(0.05, tonumber(delayBox.Text) or 1.0)
    local targets = {}
    for _, ch in ipairs(container:GetChildren()) do
        if prefix == "" or ch.Name:lower():sub(1, #prefix) == prefix then
            if partCFrame(ch) then table.insert(targets, ch) end
        end
    end
    table.sort(targets, function(a, b) return a.Name < b.Name end)
    if #targets == 0 then
        status.Text = "No matching Parts/Models found."
        return
    end
    running = true
    plugin:Log(string.format("GotoNext started: %d targets in %s", #targets, container:GetFullName()))
    task.spawn(function()
        for i, item in ipairs(targets) do
            if not running then break end
            local cf = partCFrame(item)
            local char = Players.LocalPlayer and Players.LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if cf and hrp then
                hrp.CFrame = cf + Vector3.new(0, 3, 0)
                status.Text = string.format("(%d/%d) %s", i, #targets, item.Name)
            end
            if i < #targets then task.wait(waitSec) end
        end
        running = false
        status.Text = "Done."
    end)
end

local bStart = Instance.new("TextButton")
bStart.Position = UDim2.fromOffset(0, 142)
bStart.Size = UDim2.fromOffset(145, 32)
bStart.Text = "Start"
bStart.TextColor3 = Color3.fromRGB(245, 248, 255)
bStart.BackgroundColor3 = Color3.fromRGB(48, 138, 86)
bStart.BorderSizePixel = 0
bStart.MouseButton1Click:Connect(startNav)
bStart.Parent = content

local bStop = Instance.new("TextButton")
bStop.Position = UDim2.fromOffset(158, 142)
bStop.Size = UDim2.fromOffset(145, 32)
bStop.Text = "Stop"
bStop.TextColor3 = Color3.fromRGB(245, 248, 255)
bStop.BackgroundColor3 = Color3.fromRGB(168, 56, 56)
bStop.BorderSizePixel = 0
bStop.MouseButton1Click:Connect(function() running = false; status.Text = "Stopped." end)
bStop.Parent = content

plugin:RegisterButton("open", function()
    window:Show()
end)
