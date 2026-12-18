--!strict

	local dock
	updateWindows = function()
		updateSide(leftSide, true)
		updateSide(rightSide, true)
		if dock then dock:PositionEdges() end
	end
	local function makeWindow()
		local gui = Instance.new("ScreenGui")
		local main = Instance.new("Frame", gui)
		main.Name = "Main"
		main.Position = UDim2.fromOffset(400, 100)
		main.Size = UDim2.fromOffset(400, 240)
		Instance.new("Frame", main).Name = "Outlines"
		local top = Instance.new("Frame", main)
		local minimize = Instance.new("ImageButton", top)
		Instance.new("ImageLabel", minimize)
		local win = setmetatable(
			{
				Gui = gui,
				GuiElems = {
					Main = main, TopBar = top, Minimize = minimize, Close = Instance.new("ImageButton", top),
					Content = Instance.new("Frame", main), Title = Instance.new("TextLabel", top),
					ResizeControls = Instance.new("Frame", main),
				},
				Closed = false, Minimized = false, Tweens = {},
				OnActivate = signal(), OnDeactivate = signal(),
				SizeX = 400, MinX = 200, PosX = 400,
				Draggable = true,
				Alignable = true,
				Resizable = false,
				SizeY = 240,
				MinY = 100,
				PosY = 0,
			},
			{ __index = funcs }
		)
		installDrag(win)
		return win
	end
	local win = makeWindow()
	local function press(w, x, y)
		w.GuiElems.TopBar.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(
			x,
			y
		) })
	end
	local function move(x, y)
		service.UserInputService.InputChanged:Fire({
			UserInputType = Enum.UserInputType.MouseMovement,
			Position = Vector2.new(x, y),
		})
	end
	local function release()
		service.UserInputService.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	end
	local threshold = makeWindow()
	local initial = threshold.GuiElems.Main.Position
	press(threshold, 450, 110)
	move(454, 113)
	assert(
		threshold.GuiElems.Main.Position == initial and not threshold.Dragging,
		"pointer movement at the Manhattan threshold remains a click"
	)
	move(455, 113)
	assert(threshold.Dragging, "pointer movement beyond the Manhattan threshold begins dragging")
	release()
	assert(not threshold.Dragging, "release clears drag ownership")
	press(win, 450, 110)
	move(20, 120)
	assert(alignIndicator.Parent and indicator.Size.X.Offset == 340, "preview appears over full left dock area")
	local previewPos, previewSize = indicator.Position, indicator.Size
	release()
	assert(
		win.GuiElems.Main.Position == previewPos and win.GuiElems.Main.Size == previewSize,
		"empty dock preview matches committed position and size"
	)
	assert(
		win.Aligned and win.Side == leftSide and leftSide.Windows[1] == win and not alignIndicator.Parent,
		"release docks non-resizable alignable window and hides preview"
	)
	local other = makeWindow()
	press(other, 450, 110)
	move(200, 750)
	previewPos, previewSize = indicator.Position, indicator.Size
	release()
	assert(
		other.GuiElems.Main.Position == previewPos and other.GuiElems.Main.Size == previewSize,
		"split dock preview exactly matches resulting bounds"
	)
	assert(leftSide.Windows[2] == other, "lower drop inserts below existing window")
	press(win, 200, 20)
	move(500, 120)
	move(1080, 120)
	assert(not win.Aligned and alignIndicator.Parent, "detached window can preview opposite side")
	previewPos, previewSize = indicator.Position, indicator.Size
	release()
	assert(
		win.GuiElems.Main.AbsolutePosition.X == previewPos.X.Offset and win.GuiElems.Main.Size == previewSize,
		"right preview has no invented 24px inset"
	)
	assert(
		win.Side == rightSide and rightSide.Windows[1] == win and #leftSide.Windows == 1,
		"moving between docks removes old membership"
	)
	local floating = makeWindow()
	press(floating, 450, 110)
	move(200, 100)
	move(550, 100)
	release()
	assert(not floating.Aligned and not alignIndicator.Parent, "leaving dock area cancels pending snap")
	rightSide.Hidden = true
	press(floating, 450, 110)
	move(1070, 650)
	release()
	assert(floating.Side == rightSide and not rightSide.Hidden, "screen edge reopens hidden dock")
	local noDock = makeWindow()
	noDock.Alignable = false
	press(noDock, 450, 110)
	move(20, 100)
	release()
	assert(not noDock.Aligned, "non-alignable dialogs remain floating")
	local b = Instance.new("TextButton")
	Lib.SetSidebarIcon(b, false, false)
	assert(b.DockChevron.Rotation == 0, "left expanded chevron")
	Lib.SetSidebarIcon(b, true, false)
	assert(b.DockChevron.Rotation == 180, "left collapsed chevron")
	Lib.SetSidebarIcon(b, false, true)
	assert(b.DockChevron.Rotation == 180, "right expanded chevron")
	Lib.SetSidebarIcon(b, true, true)
	assert(b.DockChevron.Rotation == 0, "right collapsed chevron")
	assert(#b:GetChildren() == 1, "sidebar updates reuse one icon")
	assert(
		b.DockChevron:IsA("ImageLabel") and b.DockChevron.Image == "mockasset://native/sidebar/left",
		"sidebar uses the original Studio chevron"
	)
	print(
		"PASS: actual titlebar drag and AlignTo handlers, dock preview, both sides, insertion, hidden dock reopening, cancellation and sidebar icon states"
	)
	leftSide.Windows, rightSide.Windows = {}, {}
	leftSide.Hidden, rightSide.Hidden = false, false
	local explorer, properties, editor = makeWindow(), makeWindow(), makeWindow()
	local windows = { Explorer = explorer, Properties = properties, ScriptViewer = editor }
	local sides = { left = leftSide, right = rightSide }
	local layout = Apps.WindowLayout
	dock = layout.ConnectPanels(windows, sides, updateWindows, sidesGui, function() end)
	editor:Resize(860, 540)
	editor:SetTitle("LoadingView - Script Editor")
	press(explorer, 450, 110)
	move(1068, 400)
	assert(indicator.Visible and alignIndicator.Right.Visible)
	release()
	assert(explorer.Side == rightSide and explorer.SizeY == 800)
	press(properties, 450, 110)
	move(850, 400)
	assert(alignIndicator.Group.Visible and not indicator.Visible)
	release()
	assert(not properties.Aligned, "passing over Explorer away from the guide leaves the panel floating")
	press(properties, properties.PosX + 50, properties.PosY + 10)
	move(930, 436)
	previewPos, previewSize = indicator.Position, indicator.Size
	release()
	assert(properties.Side == rightSide and properties.GuiElems.Main.Size == previewSize)
	assert(properties.GuiElems.Main.AbsolutePosition.Y == previewPos.Y.Offset and properties.SizeY == 398)
	assert(explorer.SizeY == 398 and rightSide.Windows[2] == properties, "split preview and committed heights agree")

	do
		explorer.MinY, properties.MinY, editor.MinY = 200, 200, 260
		local original = layout.Capture(windows, sides)
		press(editor, 450, 110)
		move(930, 163)
		assert(alignIndicator.Group.Above.Visible and indicator.Visible and indicator.AbsolutePosition.Y == 0,
			"the full dock has room for a third window even when neither half can split alone")
		move(930, 637)
		assert(alignIndicator.Group.Below.Visible and indicator.Visible)
		assert(indicator.AbsolutePosition.Y + indicator.AbsoluteSize.Y == 800)
		assert(explorer.SizeY == 398 and properties.SizeY == 398, "preview leaves the existing windows in place")
		move(930, 565)
		previewPos, previewSize = indicator.Position, indicator.Size
		release()
		assert(#rightSide.Windows == 3 and #rightSide.Dividers == 2 and rightSide.Windows[2] == editor)
		assert(editor.GuiElems.Main.AbsolutePosition.Y == previewPos.Y.Offset and editor.GuiElems.Main.Size == previewSize)
		local saved = layout.Capture(windows, sides)
		assert(layout.Apply(saved, windows, sides, updateWindows))
		local top = 0
		for index, id in { "Explorer", "ScriptViewer", "Properties" } do
			local panel = windows[id]
			assert(rightSide.Windows[index] == panel and panel.GuiElems.Main.Visible and panel.SizeY >= panel.MinY)
			assert(panel.GuiElems.Main.AbsolutePosition.Y == top and panel.SizeY == saved.Panels[id].Height)
			top += panel.SizeY + 4
		end
		assert(top - 4 == sidesGui.AbsoluteSize.Y)
		local fourth = makeWindow()
		local center = editor.GuiElems.Main.AbsolutePosition.Y + math.floor(editor.SizeY / 2)
		press(fourth, 450, 110)
		move(930, center - 36)
		local guide = alignIndicator.Group
		assert(guide.Visible and not guide.Above.Visible and not guide.Below.Visible and not indicator.Visible,
			"a fourth pane is unavailable even with vertical space to spare")
		move(930, center)
		release()
		assert(#rightSide.Windows == 3 and fourth.DockSlot == editor.DockSlot and fourth.TabStrip)
		fourth:SetAligned(false)
		fourth:AlignTo(rightSide, 4, 100, true)
		assert(#rightSide.Windows == 3 and fourth.DockSlot == properties.DockSlot and fourth.TabStrip)
		dock:Pin(fourth)
		local replacement = makeWindow()
		replacement:AlignTo(rightSide, 3, 100, true)
		dock:Pin(fourth)
		assert(#rightSide.Windows == 3 and #fourth.DockSlot.Tabs == 3 and fourth.DockSlot == replacement.DockSlot,
			"pinning a group on a full side preserves all tabs and the three-pane limit")
		fourth:SetAligned(false)
		replacement:SetAligned(false)
		assert(layout.Apply(original, windows, sides, updateWindows))
		explorer.MinY, properties.MinY, editor.MinY = 100, 100, 100
		print("PASS: three visible dock windows, split previews, minimum heights, dividers and restored order")
	end

	press(editor, 450, 110)
	move(930, 199)
	assert(indicator.Visible and indicator.Size.Y.Offset == explorer.SizeY)
	release()
	assert(editor.DockSlot and editor.DockSlot.Active == editor and not explorer.GuiElems.Main.Visible)
	assert(editor.TabStrip.Parent == editor.GuiElems.Main and editor.TabStrip.AbsolutePosition.Y == 376)
	assert(editor.GuiElems.Content.Size.Y.Offset == -50 and editor.GuiElems.TopBar.Visible)
	editor.TabStrip.Explorer.Activated:Fire()
	assert(explorer.TabStrip and not editor.TabStrip and editor.GuiElems.Content.Size.Y.Offset == -28)
	explorer.TabStrip["Script Editor"].Activated:Fire()
	assert(editor.TabStrip and rightSide.Windows[1] == editor)
	do
		local inactive = editor.TabStrip.Explorer
		local active = editor.TabStrip["Script Editor"]
		assert(active.Position.Y.Offset == 0 and inactive.Position.Y.Offset == 2)
		local divider = editor.TabStrip.TabDivider
		assert(divider.Size == UDim2.new(1, 0, 0, 1) and divider.Position.Y.Offset == 1)
		assert(divider.ZIndex < active.ZIndex and divider.Position.Y.Offset < inactive.Position.Y.Offset,
			"the horizontal divider runs above inactive tabs and behind the raised tab")
		assert(active.BackgroundColor3 == layout.PanelStyle.Header and inactive.BackgroundColor3 == layout.PanelStyle.Surface)
		inactive.MouseEnter:Fire()
		assert(inactive.BackgroundColor3 == layout.PanelStyle.Header and inactive.Position.Y.Offset == 2)
		inactive.MouseLeave:Fire()
		assert(inactive.BackgroundColor3 == layout.PanelStyle.Surface)
		local function pressTab(button, kind)
			local event = { UserInputType = kind, Position = Vector2.new(button.AbsolutePosition.X + 6, button.AbsolutePosition.Y + 8) }
			button.InputBegan:Fire(event)
			return event
		end
		local first = pressTab(inactive, Enum.UserInputType.MouseButton1)
		move(1010, 385)
		assert(inactive.Position.X.Offset > 0 and active.Position.X.Offset == 0 and not explorer.Dragging)
		assert(editor.DockSlot.Tabs[1] == explorer and not alignIndicator.Parent)
		editor.TabStrip.MouseWheelForward:Fire()
		assert(editor.DockSlot.Active == editor, "wheel input cannot replace a tab during a drag")
		release()
		inactive.Activated:Fire(first)
		assert(explorer.DockSlot.Tabs[1] == editor and explorer.DockSlot.Active == explorer)
		assert(explorer.TabStrip.Explorer.Position.Y.Offset == 0)
		service.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(240, 170) })
		assert(explorer.GuiElems.Main.Visible and explorer.TabStrip, "outside clicks leave the selected bottom tab open")
		pressTab(explorer.TabStrip.Explorer, Enum.UserInputType.MouseButton1)
		move(764, 385)
		service.UserInputService.InputBegan:Fire({ KeyCode = Enum.KeyCode.Escape })
		release()
		assert(explorer.DockSlot.Tabs[1] == editor and explorer.TabStrip.Explorer.Position.X.Offset > 0)
		local touch = pressTab(explorer.TabStrip.Explorer, Enum.UserInputType.Touch)
		touch.Position = Vector2.new(764, 385)
		service.UserInputService.InputChanged:Fire(touch)
		service.UserInputService.InputEnded:Fire(touch)
		assert(explorer.DockSlot.Tabs[1] == explorer and explorer.DockSlot.Active == explorer)
		explorer.TabStrip["Script Editor"].Activated:Fire()

		local tool = makeWindow()
		tool:SetTitle("Tool")
		press(tool, 450, 110)
		move(930, 163)
		local cross = alignIndicator.Group
		assert(tool.Dock == dock and cross.Visible and cross.Above.Visible and cross.Below.Visible)
		assert(cross.AbsoluteSize.X == 112 and cross.AbsoluteSize.Y == 112 and indicator.Visible)
		assert(indicator.AbsolutePosition.Y == 0 and indicator.AbsoluteSize.Y == 197)
		move(930, 235)
		assert(indicator.Visible and indicator.AbsolutePosition.Y == 201)
		tool.MinY = 600
		move(930, 163)
		assert(cross.Visible and not cross.Above.Visible and not cross.Below.Visible and not indicator.Visible)
		move(930, 199)
		assert(indicator.Visible and indicator.AbsoluteSize.Y == 398)
		tool.MinY = 300
		local previous = editor.DockSlot.Active
		local resize = previous.TabStrip:GetPropertyChangedSignal("AbsoluteSize")
		local pendingTabs = editor.DockSlot.Tabs
		table.insert(pendingTabs, tool)
		resize:Fire()
		table.remove(pendingTabs)
		release()
		assert(#tool.DockSlot.Tabs == 3 and tool.TabStrip and tool.DockSlot.Active == tool)
		resize:Fire()
		assert(tool.TabStrip.Tool.Size.X.Offset > 0 and not previous.TabStrip,
			"resize during a join and after strip replacement only lays out measured tabs")
		local lastStrip = tool.TabStrip
		lastStrip.MouseWheelBackward:Fire()
		assert(tool.TabStrip == lastStrip, "wheel stops at the last tab")
		lastStrip.MouseWheelForward:Fire()
		assert(dock:IsVisible(editor) and editor.TabStrip and not tool.GuiElems.Main.Visible)
		lastStrip.MouseWheelForward:Fire()
		assert(dock:IsVisible(editor), "a stale wheel event cannot move the new strip")
		editor.TabStrip.MouseWheelForward:Fire()
		explorer.TabStrip.MouseWheelForward:Fire()
		assert(dock:IsVisible(explorer) and explorer.DockSlot.Tabs[1] == explorer)
		explorer.TabStrip.MouseWheelBackward:Fire()
		editor.TabStrip.MouseWheelBackward:Fire()
		assert(dock:IsVisible(tool) and tool.DockSlot.Tabs[3] == tool)
		local saved = layout.Capture(windows, sides)
		assert(layout.Validate(saved) and saved.Panels.Explorer.Tabs[2] == "ScriptViewer")
		tool:SetAligned(false)
		assert(editor.TabStrip and #editor.DockSlot.Tabs == 2)
	end

	dock:Pin(editor)
	local slot = editor.DockSlot
	assert(#rightSide.Edges == 2 and rightSide.Edges[1] == explorer.DockSlot and rightSide.Edges[2] == slot)
	assert(not editor.TabStrip and not explorer.TabStrip and slot ~= explorer.DockSlot)
	assert(rightSide.SelectedEdge == slot and #rightSide.Windows == 1)
	explorer.DockSlot.Button.Activated:Fire()
	assert(dock:IsVisible(explorer) and not dock:IsVisible(editor) and not explorer.TabStrip)
	dock:Collapse()
	local button = slot.Button
	assert(button.AbsolutePosition.X == 1078 and button.Caption.Rotation == -90 and button.Caption.Text == editor.GuiElems.Title.Text)
	assert(properties.GuiElems.Main.AbsolutePosition.X == 736 and properties.SizeY == 800)
	assert(not editor.GuiElems.Main.Visible and editor.GuiElems.Minimize.ImageLabel.Image == "pinned")
	button.Activated:Fire()
	assert(button.AbsolutePosition.X == 1076 and editor.GuiElems.Main.Visible and editor.GuiElems.Main.AbsolutePosition.X == 736)
	assert(editor.GuiElems.Main.AbsoluteSize.Y == 800 and editor.Gui.DisplayOrder > properties.Gui.DisplayOrder)
	assert(editor.GuiElems.Minimize.ImageLabel.Image == "pin")
	local function click(x, y)
		service.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(x, y) })
	end
	click(1080, 10)
	button.Activated:Fire()
	assert(not editor.GuiElems.Main.Visible, "clicking the same edge tab closes its overlay")
	button.Activated:Fire()
	click(820, 450)
	assert(editor.GuiElems.Main.Visible, "interacting inside the overlay leaves it open")
	click(500, 300)
	assert(not editor.GuiElems.Main.Visible)
	editor:SetTitle("Script Editor")
	assert(button.Caption.Text == "Script Editor" and button == slot.Button)
	local parked = layout.Capture(windows, sides)
	assert(layout.Apply(parked, windows, sides, updateWindows))
	assert(editor.DockSlot.Edge and not editor.GuiElems.Main.Visible and editor.FloatSize.X == 860)
	assert(#rightSide.Edges == 2 and editor.DockSlot.EdgeGroup == explorer.DockSlot.EdgeGroup)
	assert(not editor.TabStrip and not explorer.TabStrip, "restored sidebar tabs never retain a bottom strip")
	editor.DockSlot.Button.Activated:Fire()
	dock:Pin(editor)
	assert(not rightSide.Rail.Visible and rightSide.EdgeInset == 0 and editor.SizeY == 398 and properties.SizeY == 398)
	assert(editor.GuiElems.Main.AbsolutePosition.X == 760 and editor.GuiElems.Content.Size.Y.Offset == -50)
	local saved = layout.Capture(windows, sides)
	assert(layout.Apply(saved, windows, sides, updateWindows))
	assert(editor.SizeY == 398 and properties.SizeY == 398 and editor.TabStrip, "restoring a split group preserves heights")

	editor.TabStrip.Explorer.Activated:Fire()
	local touch = { UserInputType = Enum.UserInputType.Touch, Position = Vector2.new(880, 385) }
	explorer.TabStrip["Script Editor"].InputBegan:Fire(touch)
	move(200, 100)
	release()
	assert(editor.Aligned and not editor.Dragging, "unrelated mouse input cannot seize a touch drag")
	touch.Position = Vector2.new(520, 150)
	service.UserInputService.InputChanged:Fire(touch)
	assert(editor.Dragging and not editor.Aligned and not explorer.TabStrip and not editor.TabStrip)
	assert(editor.SizeX == 860 and editor.SizeY == 540 and editor.GuiElems.Main.AbsolutePosition.Y == 136)
	service.UserInputService.InputEnded:Fire(touch)
	assert(not editor.Dragging and not editor.Aligned and not alignIndicator.Parent)
	press(properties, 820, 420)
	move(32, 400)
	service.UserInputService.InputBegan:Fire({ KeyCode = Enum.KeyCode.Escape })
	release()
	assert(properties.Side == rightSide and properties.SizeY == 398 and explorer.SizeY == 398)
	assert(#leftSide.Windows == 0 and not alignIndicator.Parent, "Escape restores the split without committing a preview")
	press(properties, 820, 420)
	move(32, 400)
	release()
	dock:Pin(properties)
	properties.DockSlot.Button.Activated:Fire()
	assert(properties.GuiElems.Main.AbsolutePosition.X == 24 and properties.DockSlot.Button.Caption.Rotation == 90)
	service.UserInputService.InputBegan:Fire({ KeyCode = Enum.KeyCode.Escape })
	assert(not properties.GuiElems.Main.Visible, "Escape dismisses a left edge overlay")
	properties.DockSlot.Button.Activated:Fire()
	press(properties, 150, 10)
	move(550, 240)
	assert(not properties.Aligned and leftSide.EdgeInset == 0)
	service.UserInputService.WindowFocusReleased:Fire()
	assert(properties.DockSlot.Edge and properties.GuiElems.Main.Visible and leftSide.EdgeInset == 24)
	assert(properties.GuiElems.Main.AbsolutePosition.X == 24 and not properties.Dragging, "focus loss restores the pinned overlay")
	local legacy = layout.Capture(windows, sides)
	for _, panel in legacy.Panels do panel.FloatWidth, panel.FloatHeight = nil, nil end
	assert(layout.Validate(legacy) and layout.Apply(legacy, windows, sides, updateWindows))
	assert(properties.DockSlot.Edge and explorer.Side == rightSide and not editor.Aligned)
	legacy.Panels.Explorer.FloatWidth = 420
	assert(not layout.Validate(legacy), "incomplete floating bounds are rejected")
	holdSlides = true
	local main = properties.GuiElems.Main
	local edge = properties.DockSlot
	local activation, suspension = 0, 0
	properties.OnActivate:Connect(function() activation += 1 end)
	properties.OnDeactivate:Connect(function() suspension += 1 end)
	properties:SetTitle("Properties - A")
	local text = edge.Button.Caption
	assert(text.Font == Enum.Font.SourceSans and text.TextSize == 14 and text.TextColor3 == layout.PanelStyle.Text)
	assert(edge.Button.BackgroundColor3 == layout.PanelStyle.Header and leftSide.Rail.BackgroundColor3 == layout.PanelStyle.Surface)
	assert(edge.Button.Size.Y.Offset % 2 == 0 and text.Size.X.Offset % 2 == 0)
	edge.Button.Activated:Fire()
	local opening = slides[#slides]
	assert(main.Visible and opening.Start.X.Offset == -316 and opening.Goal.X.Offset == 24)
	main.Position = UDim2.fromOffset(-180, 0)
	properties:SetTitle("Properties - AB")
	assert(main.Position.X.Offset == -180 and not opening.Cancelled and text.Size.X.Offset % 2 == 0)
	edge.Button.Activated:Fire()
	local closing = slides[#slides]
	assert(opening.Cancelled and closing.Start.X.Offset == -180 and closing.Goal.X.Offset == -316)
	assert(main.Visible and suspension == 0, "collapse keeps the rows rendered while the window slides out")
	main.Position = UDim2.fromOffset(-250, 0)
	edge.Button.Activated:Fire()
	local reopened = slides[#slides]
	assert(closing.Cancelled and reopened.Start.X.Offset == -250 and activation == 1)
	closing:Finish()
	assert(main.Visible and edge.Slide == reopened, "stale completion cannot close a reopened panel")
	reopened:Finish()
	dock:Collapse()
	slides[#slides]:Finish()
	assert(not main.Visible and suspension == 1 and not edge.Slide)
	edge.Button.Activated:Fire()
	local pending = slides[#slides]
	local count = #slides
	properties:SetAligned(false)
	main.Position = UDim2.fromOffset(100, 120)
	pending:Finish()
	assert(pending.Cancelled and main.Visible and main.Position.X.Offset == 100 and #slides == count, "undocking cancels motion immediately")
	properties:AlignTo(rightSide, 1)
	dock:Pin(properties)
	local parkedSlide = slides[#slides]
	assert(parkedSlide.Goal.X.Scale == 1 and parkedSlide.Goal.X.Offset == -24 and main.Visible)
	parkedSlide:Finish()
	assert(not main.Visible and not properties.DockSlot.Slide)
	dock:Peek(properties.DockSlot)
	assert(slides[#slides].Start.X.Offset == -24 and slides[#slides].Goal.X.Offset == -364)
	dock:Pin(properties)
	assert(slides[#slides].Cancelled and main.Visible and properties.Side == rightSide)
	holdSlides = false
	explorer:SetTitle("Explorer")
	properties:SetTitle('Properties - ServerStorage "ServerStorage"')
	dock:Pin(explorer)
	dock:Pin(properties)
	local first, second = explorer.DockSlot, properties.DockSlot
	local function CheckSelection(selected, inactive)
		assert(rightSide.SelectedEdge == selected)
		assert(selected.Button.BackgroundColor3 == layout.PanelStyle.Header and selected.Button.BorderSizePixel == 0)
		assert(inactive.Button.BackgroundColor3 == layout.PanelStyle.Surface and inactive.Button.BorderSizePixel == 1)
		assert(selected.Button.AbsolutePosition.X == 1076 and inactive.Button.AbsolutePosition.X == 1078)
		assert(selected.Button.Size.X.Offset == 24 and inactive.Button.Size.X.Offset == 22)
	end
	CheckSelection(first, second)
	local rail = rightSide.Rail
	rail.MouseWheelForward:Fire()
	CheckSelection(first, second)
	rail.MouseWheelBackward:Fire()
	rail.MouseWheelBackward:Fire()
	CheckSelection(second, first)
	assert(not dock:IsVisible(properties) and not dock:IsVisible(explorer), "sidebar wheel only selects")
	assert(layout.Capture(windows, sides).Sides.right.SelectedEdge == "Properties")
	rail.MouseWheelForward:Fire()
	CheckSelection(first, second)
	local recessed = second.Button.Position
	second.Button.MouseEnter:Fire()
	assert(second.Button.BackgroundColor3 == layout.PanelStyle.Header and second.Button.Position == recessed)
	assert(rightSide.SelectedEdge == first and not dock:IsVisible(properties))
	second.Button.MouseLeave:Fire()
	CheckSelection(first, second)
	second.Button.Activated:Fire()
	CheckSelection(second, first)
	second.Button.Activated:Fire()
	assert(not dock:IsVisible(properties) and rightSide.Edges[1] == first)
	CheckSelection(second, first)
	local state = layout.Capture(windows, sides)
	assert(state.Sides.right.SelectedEdge == "Properties")
	assert(layout.Apply(state, windows, sides, updateWindows))
	first, second = explorer.DockSlot, properties.DockSlot
	CheckSelection(second, first)
	assert(not dock:IsVisible(properties), "restoring the selected tab leaves the overlay collapsed")
	local function begin(slot, kind)
		local button = slot.Button
		local point = Vector2.new(button.AbsolutePosition.X + 8, button.AbsolutePosition.Y + 12)
		local event = { UserInputType = kind, Position = point }
		service.UserInputService.InputBegan:Fire(event)
		button.InputBegan:Fire(event)
		return event
	end
	local mouseDrag = begin(first, Enum.UserInputType.MouseButton1)
	move(1082, 18)
	assert(first.Button.Position.Y.Offset == 0)
	move(1082, 255)
	assert(first.Button.Position.Y.Offset > 200 and second.Button.Position.Y.Offset == 0)
	assert(rightSide.Edges[1] == first, "only the preview order changes during a drag")
	rail.MouseWheelForward:Fire()
	assert(rightSide.SelectedEdge == second, "wheel input does not change a sidebar drag")
	release()
	first.Button.Activated:Fire(mouseDrag)
	assert(rightSide.Edges[1] == second and rightSide.Edges[2] == first and dock:IsVisible(explorer))
	CheckSelection(first, second)
	rail.MouseWheelForward:Fire()
	CheckSelection(second, first)
	assert(dock:IsVisible(explorer) and not dock:IsVisible(properties), "sidebar wheel leaves any open panel alone")
	rail.MouseWheelBackward:Fire()
	CheckSelection(first, second)
	local stored = layout.Capture(windows, sides)
	assert(stored.Sides.right.Edges[1] == "Properties" and stored.Sides.right.SelectedEdge == "Explorer")
	assert(layout.Apply(stored, windows, sides, updateWindows))
	first, second = explorer.DockSlot, properties.DockSlot
	CheckSelection(first, second)
	assert(first.Button.Position.Y.Offset > 200)
	local reorderTouch = begin(first, Enum.UserInputType.Touch)
	move(1080, 3)
	release()
	assert(first.Button.Position.Y.Offset > 200)
	reorderTouch.Position = Vector2.new(1080, 3)
	service.UserInputService.InputChanged:Fire(reorderTouch)
	assert(first.Button.Position.Y.Offset == 0)
	service.UserInputService.InputEnded:Fire(reorderTouch)
	assert(rightSide.Edges[1] == first and dock:IsVisible(explorer))
	begin(second, Enum.UserInputType.MouseButton1)
	move(1082, 1)
	service.UserInputService.InputBegan:Fire({ KeyCode = Enum.KeyCode.Escape })
	release()
	assert(rightSide.Edges[1] == first and first.Button.Position.Y.Offset == 0 and dock:IsVisible(explorer))
	dock:Pin(explorer)
	assert(rightSide.SelectedEdge == second and second.Button.Position.X.Offset == 0)
	stored.Sides.right.SelectedEdge = "ScriptViewer"
	assert(not layout.Validate(stored))
	stored.Sides.right.SelectedEdge = nil
	assert(layout.Apply(stored, windows, sides, updateWindows))
	CheckSelection(properties.DockSlot, explorer.DockSlot)
	dock:Pin(properties)
	dock:Pin(explorer)
	explorer:SetAligned(false)
	properties:SetAligned(false)
	explorer:AlignTo(leftSide)
	properties:AlignTo(leftSide)
	dock:Pin(explorer)
	dock:Pin(properties)
	assert(properties.DockSlot.Button.Position.X.Offset == 0 and properties.DockSlot.Button.Size.X.Offset == 22)
	leftSide.Rail.MouseWheelBackward:Fire()
	assert(leftSide.SelectedEdge == properties.DockSlot and not dock:IsVisible(properties))
	properties.DockSlot.Button.Activated:Fire()
	assert(properties.DockSlot.Button.Size.X.Offset == 24 and explorer.DockSlot.Button.Size.X.Offset == 22)
	print("PASS: dock wheel navigation, bounds, drag isolation and highlight-only sidebar selection")
	dock:Collapse()
	print("PASS: edge tab selection, hover, mouse and touch reorder, cancellation, persistence and mirrored tabs")
	service.TweenService = tweenService
	Lib.PanelAsset, Main.DisplayOrders.SideWindow = panelAsset, displayOrder
	print("PASS: dock guides, tab tear-off, touch ownership, pinned overlays, split restore and cancellation")
end
