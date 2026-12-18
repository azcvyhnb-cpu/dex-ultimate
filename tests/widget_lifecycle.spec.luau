--!strict

local function Press(button: GuiButton): ()
	button.MouseButton1Up:Fire()
	button.Activated:Fire({ UserInputType = Enum.UserInputType.Touch })
end

local box = Lib.Checkbox.new(1)
local paints, edits = 0, 0
local paint = box.Paint
box.Paint = function(self)
	paints += 1
	paint(self)
end
box.OnInput:Connect(function() edits += 1 end)
box.Disabled = true
box:SetState(nil)
Press(box.Gui)
assert(edits == 0 and box.Toggled == nil, "disabled mixed values never request an edit")
assert(box.GuiElems.StateImage.Image == Main.GetStudioAsset("prop/checkbox_mix_disabled"))
box.Disabled = false
box:SetState(nil)
assert(box.GuiElems.StateImage.Image == Main.GetStudioAsset("prop/checkbox_mix"))
Press(box.Gui)
assert(edits == 1 and box.Toggled and box.GuiElems.StateImage.Visible)
local before = paints
for _ = 1, 10000 do box:SetState(true) end
assert(paints == before, "unchanged property updates skip checkbox paints")
box:SetState(false)
box.Colors.Highlight = Color3.fromRGB(100, 90, 80)
box:SetState(false)
assert(box.GuiElems.TLH.BackgroundColor3 == box.Colors.Highlight and not box.GuiElems.StateImage.Visible)
local getAsset = Main.GetStudioAsset
Main.GetStudioAsset = function() return nil end
box:SetState(true)
before = paints
box:SetState(true)
assert(box.PendingImage == "prop/checkbox_on" and paints == before)
Main.GetStudioAsset = getAsset
box:SetState(true)
assert(not box.PendingImage and box.GuiElems.StateImage.Image == getAsset("prop/checkbox_on"))
local animated = Lib.Checkbox.new()
animated:SetState(true, true)
animated:SetState(false)
flushTasks()
assert(animated.GuiElems.Checkmark.Size.X.Offset == 0 and animated.GuiElems.Left.Size.X.Offset == 0)
animated:SetState(true, true)
flushTasks()
assert(animated.GuiElems.Checkmark.Size.X.Offset == 14 and animated.GuiElems.Left.Size.X.Offset == 14)
animated:SetState(false, true)
flushTasks()
assert(animated.GuiElems.Checkmark.Size.X.Offset == 0 and animated.GuiElems.Top.Size.Y.Offset == 0)

local list = Instance.new("ScrollingFrame")
list.UIListLayout = { AbsoluteContentSize = Vector2.new(0, 70) }
local menu = setmetatable({
	Width = 120, Updated = true, SearchEnabled = true, FocusSearchOnShow = true, ReverseYOffset = 4,
	Gui = Instance.new("ScreenGui"),
	GuiElems = { Main = Instance.new("Frame"), SearchFrame = {}, SearchBar = Instance.new("TextBox"), List = list },
}, { __index = menuFuncs })
local function Open(x: number, y: number)
	local resume = coroutine.wrap(function() menu:Show(x, y) end)
	resume()
	return resume
end
local other = Instance.new("TextBox")
local resume = Open(20, 10)
menu:Hide()
other:CaptureFocus()
resume()
assert(service.UserInputService.Focus == other, "a hidden menu cannot take focus back")
local first = Open(10, 5)
local last = Open(490, 380)
first()
assert(service.UserInputService.Focus == other, "reopening cancels the previous focus request")
last()
assert(service.UserInputService.Focus == menu.GuiElems.SearchBar)
assert(menu.GuiElems.Main.Size == UDim2.fromOffset(120, 114))
assert(menu.GuiElems.Main.Position == UDim2.fromOffset(380, 262))
local input = service.UserInputService.InputBegan
input:Fire({ UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(390, 320, 0) })
assert(menu.Gui.Parent, "tapping inside keeps the menu open even when the mouse is elsewhere")
input:Fire({ UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(1, 1, 0) })
assert(not menu.Gui.Parent and not menu.CloseEvent and not menu.OpenTween)
menu.GuiElems.SearchBar:ReleaseFocus()

local controls = { Enable = function() end, Disable = function() end }
local w = setmetatable({
	SizeX = 320, SizeY = 270, PosX = 50, PosY = 100, TitleBarHeight = 24,
	Closed = true, Minimized = false, Tweens = {},
	OnMinimize = signal(), OnRestore = signal(), OnActivate = signal(), OnDeactivate = signal(),
	SetResizableInternal = function() end, MinimizeAnim = controls, CloseAnim = controls,
	Gui = Instance.new("ScreenGui", game),
	GuiElems = {
		Main = { Outlines = {} }, Title = {}, Minimize = { ImageLabel = {} }, Close = { ImageLabel = {} },
		TopBar = {}, Outlines = {}, ResizeControls = Instance.new("Frame"),
	},
}, { __index = funcs })
w:Show({ Size = 310 })
assert(w.GuiElems.Main.Size == UDim2.fromOffset(320, 310))
local behind = { Gui = { DisplayOrder = 20 } }
local middle = { Gui = { DisplayOrder = 21 } }
w.Gui.DisplayOrder = 22
table.insert(visibleWindows, middle)
table.insert(visibleWindows, behind)
local beforeFocus = rebuilds
for _ = 1, 100 do w:Focus() end
moveToTop(behind)
moveToTop({})
assert(visibleWindows[1] == behind and visibleWindows[2] == w and visibleWindows[3] == middle)
assert(rebuilds == beforeFocus, "focusing floating windows must not rebuild the docks")
assert(behind.Gui.DisplayOrder == 22 and w.Gui.DisplayOrder == 21 and middle.Gui.DisplayOrder == 20)
w:Focus()
assert(behind.Gui.DisplayOrder == 21 and w.Gui.DisplayOrder == 22 and middle.Gui.DisplayOrder == 20)
w:SetMinimized(true, 2)
assert(#w.Tweens == 1 and w.GuiElems.Main.Position.Y.Offset == 386 and w.GuiElems.Main.Size.Y.Offset == 24)
w.PosY = 386
w:SetMinimized(false, 2)
assert(w.GuiElems.Main.Position.Y.Offset == 100 and w.GuiElems.Main.Size.Y.Offset == 310)
w:SetMinimized(true)
w:Resize(410, 350)
assert(w.GuiElems.Main.Size == UDim2.fromOffset(410, 24) and w.SizeY == 350,
	"viewport changes must keep the minimized title bar collapsed")
w:Resize(320, 310)
w:SetMinimized(false, 3)
assert(#w.Tweens == 0 and w.GuiElems.Main.Size.Y.Offset == 310)
local deactivations = 0
w.OnDeactivate:Connect(function() deactivations += 1 end)
local close = coroutine.wrap(function() w:Close() end)
close()
local closing = w.CloseToken
coroutine.wrap(function() w:Close() end)()
assert(w.CloseToken == closing and deactivations == 1, "closing twice cannot restart an in-flight close")
close()
w:Show()
close()
assert(w.Gui.Parent and not w.Closed and w.GuiElems.TopBar.BackgroundTransparency == 0)
local destroy = coroutine.wrap(function() w:Destroy() end)
destroy()
w:Show()
destroy()
assert(not w.Gui.Destroyed and not w.Closed, "reopened windows survive pending destruction")
w.OnDeactivate:Connect(function() w:Show() end)
w:Close(true)
assert(w.Gui.Parent and not w.Closed, "a reentrant show supersedes an instant close")
w.Gui:Destroy()
print("PASS: checkbox repaint suppression, disabled edits, rapid toggles, touch hit testing, dropdown focus and window reopen races")
