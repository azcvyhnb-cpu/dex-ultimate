--!strict

local Main, Lib, service, env, Settings

------------------------------ Initialization ------------------------------

local function InitDeps(d)
	Main, Lib, service, env, Settings = d.Main, d.Lib, d.service, d.env, d.Settings
end
------------------------------ Module ------------------------------

local function CreateModule()
	local Layout = { MaxPanes = 3 }
	local function finite(value, min, max)
		return type(value) == "number" and value == value and value >= min and value <= max
	end
	function Layout.Validate(data)
		if
			type(data) ~= "table"
			or data.Version ~= 1
			or type(data.Panels) ~= "table"
			or type(data.Sides) ~= "table"
		then
			return false
		end
		local seen = {}
		for id, panel in pairs(data.Panels) do
			if
				type(id) ~= "string"
				or type(panel) ~= "table"
				or not finite(panel.X, -100000, 100000)
				or not finite(panel.Y, -100000, 100000)
				or not finite(panel.Width, 1, 100000)
				or not finite(panel.Height, 1, 100000)
				or (panel.Placed ~= nil and type(panel.Placed) ~= "boolean")
				or type(panel.Closed) ~= "boolean"
				or type(panel.Minimized) ~= "boolean"
				or (panel.Dock ~= nil and panel.Dock ~= "left" and panel.Dock ~= "right")
				or (panel.FloatWidth == nil) ~= (panel.FloatHeight == nil)
				or (panel.FloatWidth ~= nil and not finite(panel.FloatWidth, 1, 100000))
				or (panel.FloatHeight ~= nil and not finite(panel.FloatHeight, 1, 100000))
				or (panel.Tabs ~= nil and type(panel.Tabs) ~= "table")
				or (panel.EdgeGroup ~= nil and type(panel.EdgeGroup) ~= "string")
				or (panel.Order ~= nil and (not finite(panel.Order, 1, 10000) or panel.Order % 1 ~= 0))
			then
				return false
			end
		end
		for _, name in ipairs({ "left", "right" }) do
			local side = data.Sides[name]
			if
				type(side) ~= "table"
				or not finite(side.Width, 200, 100000)
				or type(side.Hidden) ~= "boolean"
				or type(side.Panels) ~= "table"
				or (side.Edges ~= nil and type(side.Edges) ~= "table")
				or (side.SelectedEdge ~= nil and (not side.Edges or not table.find(side.Edges, side.SelectedEdge)))
			then
				return false
			end
			for _, list in { side.Panels, side.Edges or {} } do
				for index, id in list do
					local panel = data.Panels[id]
					if not finite(index, 1, #list) or index % 1 ~= 0 or seen[id] or not panel or panel.Closed then
						return false
					end
					seen[id] = true
					if panel.EdgeGroup and (list ~= side.Edges or not table.find(list, panel.EdgeGroup) or panel.Tabs) then
						return false
					end
					if panel.Tabs then
						local active = false
						for position, member in panel.Tabs do
							local tab = data.Panels[member]
							if not finite(position, 1, #panel.Tabs) or position % 1 ~= 0 or not tab or tab.Closed then
								return false
							end
							if member == id and not active then
								active = true
							elseif seen[member] or tab.Tabs then
								return false
							else
								seen[member] = true
							end
						end
						if not active then return false end
					end
				end
			end
		end
		for id, panel in data.Panels do
			if panel.Tabs and not seen[id] then return false end
		end
		return true
	end
	function Layout.Capture(windows, sides)
		local data = { Version = 1, Panels = {}, Sides = {} }
		local ids = {}
		for id, window in pairs(windows) do
			ids[window] = id
			data.Panels[id] = {
				X = window.PosX or 0,
				Y = window.PosY or 0,
				Width = window.SizeX,
				Height = window.SizeY,
				FloatWidth = window.FloatSize and window.FloatSize.X,
				FloatHeight = window.FloatSize and window.FloatSize.Y,
				Closed = window.Closed,
				Placed = window.Placed,
				Minimized = window.Minimized,
			}
			local dock = window.Side or window.ClosedSide
			if dock then
				data.Panels[id].Dock = dock == sides.left and "left" or "right"
				data.Panels[id].Order = window.SidePos or 1
			end
		end
		for name, side in pairs(sides) do
			local children = {}
			for _, window in ipairs(side.Windows) do
				local id = ids[window]
				local slot = window.DockSlot
				if slot then
					local tabs = {}
					for _, member in slot.Tabs do
						if ids[member] then table.insert(tabs, ids[member]) end
					end
					-- A temporary tool can be active while a saved panel shares its dock.
					id = id or tabs[1]
					if id then
						local panel = data.Panels[id]
						panel.Height, panel.Width, panel.Order = window.SizeY, window.SizeX, window.SidePos
						if #tabs > 1 then panel.Tabs = tabs end
					end
				end
				if id then table.insert(children, id) end
			end
			local edges, groups = {}, {}
			for _, slot in side.Edges or {} do
				local id = ids[slot.Active]
				if id then table.insert(edges, id) end
				if id and slot.EdgeGroup then
					groups[slot.EdgeGroup] = groups[slot.EdgeGroup] or id
					data.Panels[id].EdgeGroup = groups[slot.EdgeGroup]
				end
			end
			data.Sides[name] = {
				Width = side.Width,
				Hidden = side.Hidden,
				Panels = children,
				Edges = edges,
				SelectedEdge = side.SelectedEdge and ids[side.SelectedEdge.Active],
			}
		end
		return data
	end
	function Layout.Apply(data, windows, sides, update)
		if not Layout.Validate(data) then
			return false
		end
		for id, panel in pairs(data.Panels) do
			local window = windows[id]
			if window then
				if window.DockSlot then window.Dock:Detach(window, true) end
				window:StopTweens()
				if window.Aligned then
					window:SetAligned(false)
				end
				window.ClosedSide = nil
				if panel.FloatWidth and panel.FloatHeight then
					window.FloatSize = Vector2.new(panel.FloatWidth, panel.FloatHeight)
				elseif panel.Dock and not window.FloatSize then
					window.FloatSize = Vector2.new(window.SizeX, window.SizeY)
				end
				local placed = not panel.Closed or panel.Placed or panel.Dock ~= nil or panel.X ~= 0 or panel.Y ~= 0
				if panel.Closed then
					if not window.Closed then
						window:Close(true)
					end
					window.ClosedSide = panel.Dock and sides[panel.Dock] or nil
					window.SidePos = panel.Order or 1
				elseif window.Closed then
					window:Show({ Align = false, Silent = true })
					window:StopTweens()
				end
				window:Resize(math.max(window.MinX, panel.Width), math.max(window.MinY, panel.Height))
				window.Placed = placed
				if placed then
					window.PosX, window.PosY = math.max(0, panel.X), math.max(0, panel.Y)
					window:MoveInBoundary()
				end
				if not panel.Closed then
					window:SetMinimized(panel.Minimized, 3)
				end
			end
		end
		for name, side in pairs(sides) do
			local saved = data.Sides[name]
			local camera = service.Workspace and service.Workspace.CurrentCamera
			local screen = camera and camera.ViewportSize
			side.Width = math.clamp(saved.Width, 200, screen and math.max(200, screen.X * 0.45) or saved.Width)
			for _, id in ipairs(saved.Panels) do
				local window = windows[id]
				if window and window.Alignable then
					window:AlignTo(side, #side.Windows + 1, data.Panels[id].Height, true)
				end
			end
			local groups = {}
			for _, id in saved.Edges or {} do
				local window = windows[id]
				if window and window.Alignable and window.Dock then
					window:SetAligned(true)
					window.Side = side
					window.SidePos = data.Panels[id].Order or 1
					window.Dock:Park(window, true)
					local group = data.Panels[id].EdgeGroup
					if group then
						groups[group] = groups[group] or {}
						window.DockSlot.EdgeGroup = groups[group]
					end
					if id == saved.SelectedEdge then side.SelectedEdge = window.DockSlot end
				end
			end
			side.Hidden = saved.Hidden
		end
		for id, panel in data.Panels do
			local window = windows[id]
			if panel.Tabs and window and window.Dock and window.Side then
				local edgeIndex = table.find(window.Side.Edges, window.DockSlot)
				for index, member in panel.Tabs do
					local tab = windows[member]
					if tab and tab ~= window and tab.Alignable then
						if edgeIndex then
							-- Older layouts represented a collapsed group with one sidebar entry.
							local slot = window.DockSlot
							slot.EdgeGroup = slot.EdgeGroup or {}
							tab:SetAligned(true)
							tab.Side, tab.SidePos = window.Side, window.SidePos
							window.Dock:Park(tab, true, edgeIndex + index - 1)
							tab.DockSlot.EdgeGroup = slot.EdgeGroup
						else
							window.Dock:Join(tab, window, index, true)
						end
					end
				end
			end
		end
		for id, window in windows do
			local panel = data.Panels[id]
			if panel and window.Aligned then
				window.SizeY = panel.Height
			end
		end
		update(true)
		for _, window in pairs(windows) do
			if not window.Closed then
				if window.Side and (window.Side.Hidden or (window.DockSlot and (window.DockSlot.Edge or window.DockSlot.Active ~= window))) then
					window.OnDeactivate:Fire()
				elseif window.Minimized then
					window.OnMinimize:Fire()
				else
					window.OnActivate:Fire()
				end
			end
		end
		return true
	end

	local PanelNames = table.freeze({ ScriptViewer = "Script Editor", SaveInstance = "Save Instance", ModelViewer = "3D Preview" })

	local function GetSlot(window: any): any
		if not window.DockSlot then
			window.DockSlot = { Active = window, Tabs = { window } }
		end
		return window.DockSlot
	end

	local function SetPanelVisible(window: any, visible: boolean): ()
		if window.GuiElems then window.GuiElems.Main.Visible = visible end
	end

	local RailWidth, TabHeight = 24, 22
	local PanelStyle = table.freeze({
		Header = Color3.fromRGB(32, 34, 39),
		Surface = Color3.fromRGB(25, 26, 31),
		Text = Color3.fromRGB(188, 190, 200),
		Font = Enum.Font.SourceSans,
		TextSize = 14,
		TitleHeight = 24,
	})
	Layout.PanelStyle = PanelStyle
	local SlideInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

	-- Qtitan draws the guide as an 80% opaque path with 20px arms and 10px bevels.
	function Layout.CreateDockGuide(parent: ScreenGui, name: string): any
		local group = name == "Group"
		local extent = if group then 112 else 40
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromOffset(extent, extent)
		frame.ZIndex = 3
		local line = Color3.fromRGB(23, 23, 23)
		local surface = Color3.fromRGB(59, 59, 59)
		local glyph = Color3.fromRGB(152, 152, 152)
		local function Rect(host: Frame, x: number, y: number, width: number, height: number, color: Color3): Frame
			local part = Instance.new("Frame")
			part.BorderSizePixel = 0
			part.BackgroundColor3 = color
			part.BackgroundTransparency = if color == surface then 0.2 else 0
			part.Position = UDim2.fromOffset(x, y)
			part.Size = UDim2.fromOffset(width, height)
			part.ZIndex = host.ZIndex
			part.Parent = host
			return part
		end
		local function Band(x: number, y: number, width: number, height: number): ()
			Rect(frame, x, y, 1, height, line)
			Rect(frame, x + 1, y, width - 2, height, surface)
			Rect(frame, x + width - 1, y, 1, height, line)
		end
		if group then
			Band(0, 37, 112, 39)
			for _, bottom in { false, true } do
				Rect(frame, 36, if bottom then 111 else 0, 41, 1, line)
				Band(36, if bottom then 86 else 1, 41, if bottom then 25 else 26)
				for i = 1, 9 do
					Band(36 - i, if bottom then 86 - i else 26 + i, 41 + 2 * i, 1)
				end
				local y = if bottom then 76 else 36
				Rect(frame, 0, y, 27, 1, line)
				Rect(frame, 27, y, 59, 1, surface)
				Rect(frame, 86, y, 26, 1, line)
			end
		else
			Rect(frame, 0, 0, extent, 1, line)
			Band(0, 1, extent, extent - 2)
			Rect(frame, 0, extent - 1, extent, 1, line)
		end

		local function Window(key: string, y: number, height: number): Frame
			local icon = Rect(frame, (extent - 24) / 2, y, 24, height, line)
			icon.Name = key
			icon.BackgroundTransparency = 1
			icon.ZIndex = 4
			Rect(icon, 0, 0, 24, 3, line)
			Rect(icon, 0, 3, 1, height - 4, line)
			Rect(icon, 23, 3, 1, height - 4, line)
			Rect(icon, 0, height - 1, 24, 1, line)
			local fill = Rect(icon, 1, 3, 22, height - 4, glyph)
			fill.BackgroundTransparency = 0.2
			fill.Name = "Fill"
			return icon
		end
		local center = Window("Center", (extent - 24) / 2, 24)
		local above, below
		if group then
			above, below = Window("Above", 8, 12), Window("Below", 92, 12)
			for i = 0, 3 do
				Rect(above, 11 - i, 18 + i, 2 + 2 * i, 1, glyph)
				Rect(below, 11 - i, -7 - i, 2 + 2 * i, 1, glyph)
			end
		end
		frame.Parent = parent
		local function Highlight(icon: any, hovered: boolean): ()
			icon.Fill.BackgroundColor3 = if hovered then Color3.new(1, 1, 1) else glyph
		end
		return function(x: number, y: number, px: number, py: number, split: boolean): number?
			frame.Visible = true
			frame.Position = UDim2.fromOffset(x - extent / 2, y - extent / 2)
			local dy = py - y
			local inside = math.abs(px - x) < 20
			local middle = inside and math.abs(dy) < 20
			Highlight(center, middle)
			if group then
				above.Visible, below.Visible = split, split
				local top = split and inside and dy >= -56 and dy <= -20
				local bottom = split and inside and dy >= 20 and dy < 56
				Highlight(above, top)
				Highlight(below, bottom)
				if top or bottom then return if top then -1 else 1 end
			end
			return if middle then 0 else nil
		end
	end

	local function BindTabWheel(strip: Frame, step: (number) -> ()): ()
		strip.MouseWheelForward:Connect(function(): () step(-1) end)
		strip.MouseWheelBackward:Connect(function(): () step(1) end)
	end

	local function ClearTabs(window: any): ()
		local strip = window.TabStrip
		if not strip then return end
		window.TabStrip, window.MoveTab, window.FinishTab, window.TabMoved = nil, nil, nil, nil
		strip:Destroy()
		window.GuiElems.Content.Size = UDim2.new(1, 0, 1, -(window.TitleBarHeight or 28))
	end

	local function SetPeekState(window: any, open: boolean): ()
		if not window.GuiElems then return end
		window.Gui.DisplayOrder = Main.DisplayOrders.SideWindow + (if open then 2 else 0)
		window.GuiElems.Main.Active = open
		window.GuiElems.Minimize.ImageLabel.Image = if open then Lib.PanelAsset("pin") or "rbxassetid://5034768003"
			else Lib.PanelAsset("pinned") or "rbxassetid://5448127505"
	end

	function Layout.ConnectPanels(windows: any, sides: any, update: (boolean) -> (), screen: ScreenGui?, schedule: () -> ()): any
		local dock = {}
		local layer, peeking
		local function DrawTabs(slot: any): ()
			local active = slot.Active
			ClearTabs(active)
			if not screen or slot.Edge or #slot.Tabs < 2 then return end
			local strip = Instance.new("Frame")
			strip.Name = "PanelTabs"
			strip.BackgroundColor3 = PanelStyle.Surface
			strip.BorderSizePixel = 0
			strip.Position = UDim2.new(0, 0, 1, -TabHeight)
			strip.Size = UDim2.new(1, 0, 0, TabHeight)
			strip.ZIndex = active.GuiElems.TopBar.ZIndex + 1
			strip.ClipsDescendants = true
			strip.Parent = active.GuiElems.Main
			local divider = Instance.new("Frame")
			divider.Name = "TabDivider"
			divider.BackgroundColor3 = Color3.fromRGB(58, 60, 71)
			divider.BorderSizePixel = 0
			divider.Position = UDim2.fromOffset(0, 1)
			divider.Size = UDim2.new(1, 0, 0, 1)
			divider.ZIndex = strip.ZIndex
			divider.Parent = strip
			active.TabStrip = strip
			active.GuiElems.Content.Size = UDim2.new(1, 0, 1, -(active.TitleBarHeight or 28) - TabHeight)
			local buttons, widths, total = {}, {}, 0
			local tabs = table.clone(slot.Tabs)
			local drag
			local function Arrange(): ()
				if active.TabStrip ~= strip or slot.Active ~= active then return end
				local order = if drag then drag.Order else tabs
				local available = math.max(0, strip.AbsoluteSize.X - #order + 1)
				local ratio = math.min(1, available / total)
				local x = 0
				for _, tab in order do
					local button = buttons[tab]
					local moving = drag and drag.Tab == tab
					local inset = if tab == active or moving then 0 else 2
					local finish = x + widths[tab] * ratio
					local width = math.round(finish) - math.round(x)
					button.Position = UDim2.fromOffset(if moving then drag.X else math.round(x), inset)
					button.Size = UDim2.fromOffset(width, TabHeight - inset)
					button.ZIndex = strip.ZIndex + (if moving then 2 else 1)
					x = finish + 1
				end
			end
			for _, tab in tabs do
				local button = Instance.new("TextButton")
				button.Name = tab.PanelName
				button.Text = tab.PanelName
				button.Font = PanelStyle.Font
				button.TextSize = PanelStyle.TextSize
				button.TextColor3 = PanelStyle.Text
				button.TextTruncate = Enum.TextTruncate.AtEnd
				button.AutoButtonColor = false
				button.BorderColor3 = PanelStyle.Header
				button.BorderMode = Enum.BorderMode.Inset
				button.BorderSizePixel = if tab == active then 0 else 1
				button.BackgroundColor3 = if tab == active then PanelStyle.Header else PanelStyle.Surface
				button.MouseEnter:Connect(function(): ()
					button.BackgroundColor3 = PanelStyle.Header
				end)
				button.MouseLeave:Connect(function(): ()
					if tab ~= active and (not drag or drag.Tab ~= tab) then button.BackgroundColor3 = PanelStyle.Surface end
				end)
				button.InputBegan:Connect(function(input: InputObject): ()
					if tab.DockSlot == slot and tab.BeginTabDrag then
						active.TabMoved = false
						tab:BeginTabDrag(input, active)
					end
				end)
				button.Activated:Connect(function(input: InputObject?): ()
					if active.TabStrip ~= strip or drag or tab.Dragging or tab.DockSlot ~= slot then return end
					if active.TabMoved then
						active.TabMoved = nil
						local kind = input and input.UserInputType
						if not kind or kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then return end
					end
					dock:Select(tab)
				end)
				button.Parent = strip
				buttons[tab] = button
				local bounds = service.TextService:GetTextSize(tab.PanelName, PanelStyle.TextSize, PanelStyle.Font, Vector2.new(100000, TabHeight))
				widths[tab] = 2 * math.ceil(bounds.X / 2) + 12
				total += widths[tab]
			end
			active.MoveTab = function(tab: any, delta: number): ()
				local button = buttons[tab]
				if not drag then
					drag = { Tab = tab, Order = table.clone(tabs), Origin = button.Position.X.Offset }
					active.TabMoved = true
					button.BackgroundColor3 = PanelStyle.Header
					button.BorderSizePixel = 0
				end
				local order = drag.Order
				table.remove(order, table.find(order, tab))
				local left = drag.Origin + delta
				local index, x = 1, 0
				for _, peer in order do
					local width = buttons[peer].Size.X.Offset
					if left > x + width / 2 then index += 1 end
					x += width + 1
				end
				table.insert(order, index, tab)
				drag.X = math.clamp(math.round(left), 0, x)
				Arrange()
			end
			active.FinishTab = function(cancelled: boolean): ()
				if not drag then return end
				local tab, order = drag.Tab, drag.Order
				drag = nil
				if cancelled then
					local button = buttons[tab]
					button.BorderSizePixel = if tab == active then 0 else 1
					button.BackgroundColor3 = if tab == active then PanelStyle.Header else PanelStyle.Surface
					Arrange()
					return
				end
				slot.Tabs = order
				if tab == active then
					tabs = table.clone(order)
					Arrange()
					schedule()
				else
					dock:Select(tab)
				end
			end
			BindTabWheel(strip, function(delta: number): ()
				if drag or active.TabStrip ~= strip then return end
				local index = table.find(slot.Tabs, active)
				local tab = index and slot.Tabs[index + delta]
				if tab then dock:Select(tab) end
			end)
			strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(Arrange)
			Arrange()
		end

		local edgeDrag

		local function PaintEdge(side: any, slot: any): ()
			local button = slot.Button
			if not button then return end
			local selected = side.SelectedEdge == slot
			button.BackgroundColor3 = if selected or slot.Hovered then PanelStyle.Header else PanelStyle.Surface
			button.BorderSizePixel = if selected then 0 else 1
		end

		local function ArrangeEdges(side: any): ()
			local drag = if edgeDrag and edgeDrag.Side == side and edgeDrag.Moved then edgeDrag else nil
			local y = 0
			for _, slot in (if drag then drag.Order else side.Edges) do
				local inset = if slot == side.SelectedEdge then 0 else 2
				local moving = drag and drag.Slot == slot
				local button = slot.Button
				button.ZIndex = if moving then 2 else 1
				button.Position = UDim2.fromOffset(if side == sides.left then 0 else inset, if moving then drag.Y else y)
				button.Size = UDim2.fromOffset(RailWidth - inset, slot.Height)
				y += slot.Height + 1
			end
		end

		local function ToggleEdge(slot: any): ()
			if peeking == slot then dock:Collapse() else dock:Peek(slot) end
		end

		local function EndEdgeDrag(cancelled: boolean): ()
			local drag = edgeDrag
			if not drag then return end
			edgeDrag = nil
			for _, connection in drag.Connections do connection:Disconnect() end
			local slot, side = drag.Slot, drag.Side
			if cancelled then slot.SuppressClick = true end
			if not drag.Moved then return end
			if not cancelled then
				side.Edges = drag.Order
				ToggleEdge(slot)
				schedule()
			end
			ArrangeEdges(side)
		end

		local function MoveEdgeDrag(pointerY: number): ()
			local drag = edgeDrag
			local delta = pointerY - drag.Start
			if not drag.Moved then
				if math.abs(delta) <= (Settings.Window.DragThreshold or Lib.Window.DragThreshold or 7) then return end
				drag.Moved = true
				drag.Slot.SuppressClick = true
				drag.Order = table.clone(drag.Side.Edges)
			end
			local order, slot = drag.Order, drag.Slot
			table.remove(order, table.find(order, slot))
			local top = drag.Origin + delta
			local index, y = 1, 0
			for _, peer in order do
				if top > y + peer.Height / 2 then index += 1 end
				y += peer.Height + 1
			end
			table.insert(order, index, slot)
			drag.Y = math.clamp(math.round(top), 0, y)
			ArrangeEdges(drag.Side)
		end

		local function BeginEdgeDrag(side: any, slot: any, input: InputObject): ()
			local touch = input.UserInputType == Enum.UserInputType.Touch
			if not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
			if edgeDrag then return end
			slot.SuppressClick = false
			if #side.Edges < 2 then return end
			local inputService = service.UserInputService
			local drag = {
				Side = side,
				Slot = slot,
				Start = input.Position.Y,
				Origin = slot.Button.Position.Y.Offset,
				Connections = {},
			}
			edgeDrag = drag
			drag.Connections[1] = Main.TrackSignal(inputService.InputChanged, function(moved: InputObject)
				if edgeDrag ~= drag then return end
				if (touch and moved == input) or (not touch and moved.UserInputType == Enum.UserInputType.MouseMovement) then
					MoveEdgeDrag(moved.Position.Y)
				end
			end)
			drag.Connections[2] = Main.TrackSignal(inputService.InputEnded, function(ended: InputObject)
				if edgeDrag ~= drag then return end
				if ended == input or (not touch and ended.UserInputType == Enum.UserInputType.MouseButton1) then
					EndEdgeDrag(ended.UserInputState == Enum.UserInputState.Cancel)
				end
			end)
			drag.Connections[3] = Main.TrackSignal(inputService.WindowFocusReleased, function()
				if edgeDrag == drag then EndEdgeDrag(true) end
			end)
		end

		local function GetEdgeButton(side: any, slot: any): TextButton
			local button = slot.Button
			if button and button.Parent == side.Rail then return button end
			local left = side == sides.left
			if not side.Rail then
				local rail = Instance.new("Frame")
				rail.Name = if left then "LeftRail" else "RightRail"
				rail.BackgroundColor3 = PanelStyle.Surface
				rail.BorderSizePixel = 0
				rail.Size = UDim2.new(0, RailWidth, 1, 0)
				rail.Position = if left then UDim2.fromOffset(0, 0) else UDim2.new(1, -RailWidth, 0, 0)
				BindTabWheel(rail, function(delta: number): ()
					if edgeDrag or not side.SelectedEdge then return end
					local index = table.find(side.Edges, side.SelectedEdge)
					local nextSlot = index and side.Edges[index + delta]
					if not nextSlot then return end
					local previous = side.SelectedEdge
					side.SelectedEdge = nextSlot
					PaintEdge(side, previous)
					PaintEdge(side, nextSlot)
					ArrangeEdges(side)
					schedule()
				end)
				rail.Parent = layer
				side.Rail = rail
			end
			button = Instance.new("TextButton")
			button.Name = "EdgeTab"
			button.Text = ""
			button.AutoButtonColor = false
			button.BorderColor3 = PanelStyle.Header
			button.BorderMode = Enum.BorderMode.Inset
			local label = Instance.new("TextLabel")
			label.Name = "Caption"
			label.Font = PanelStyle.Font
			label.TextSize = PanelStyle.TextSize
			label.TextColor3 = PanelStyle.Text
			label.Rotation = if left then 90 else -90
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.new(0.5, if left then 1 else -1, 0.5, 0)
			label.BackgroundTransparency = 1
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.Parent = button
			button.MouseEnter:Connect(function()
				slot.Hovered = true
				PaintEdge(side, slot)
			end)
			button.MouseLeave:Connect(function()
				slot.Hovered = false
				PaintEdge(side, slot)
			end)
			button.InputBegan:Connect(function(input: InputObject)
				BeginEdgeDrag(side, slot, input)
			end)
			button.Activated:Connect(function(input: InputObject?)
				if not slot.Edge or (edgeDrag and edgeDrag.Slot ~= slot) then return end
				if slot.SuppressClick then
					slot.SuppressClick = false
					local kind = input and input.UserInputType
					if not kind or kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then return end
				end
				ToggleEdge(slot)
			end)
			slot.Button = button
			button.Parent = side.Rail
			return button
		end

		local slidingOut

		local function CancelSlide(slot: any): ()
			local tween = slot.Slide
			if not tween then return end
			if slidingOut == slot then slidingOut = nil end
			slot.Slide, slot.Destination = nil, nil
			tween:Cancel()
		end

		local function Hide(slot: any, silent: boolean?): ()
			CancelSlide(slot)
			local window = slot.Active
			SetPanelVisible(window, false)
			SetPeekState(window, false)
			if not silent then window.OnDeactivate:Fire() end
		end

		local function Slide(slot: any, destination: UDim2, opening: boolean): ()
			local window = slot.Active
			local main = window.GuiElems.Main
			CancelSlide(slot)
			if not opening then
				if slidingOut then Hide(slidingOut) end
				slidingOut = slot
				window.Gui.DisplayOrder = Main.DisplayOrders.SideWindow + 2
				main.Active = false
			end
			local tween = service.TweenService:Create(main, SlideInfo, { Position = destination })
			slot.Slide, slot.Destination = tween, destination
			tween.Completed:Once(function()
				if slot.Slide ~= tween then return end
				slot.Slide, slot.Destination = nil, nil
				if not opening then
					slidingOut = nil
					Hide(slot)
				end
			end)
			tween:Play()
		end

		local function HiddenPosition(window: any): UDim2
			local main = window.GuiElems.Main
			local left = window.Side == sides.left
			local x = if left then RailWidth - main.Size.X.Offset else -RailWidth
			return UDim2.new(if left then 0 else 1, x, 0, main.Position.Y.Offset)
		end

		local function SlideOut(slot: any, silent: boolean?): ()
			if not screen or silent or not slot.Active.GuiElems.Main.Visible then
				Hide(slot, silent)
				return
			end
			Slide(slot, HiddenPosition(slot.Active), false)
		end

		function dock:PositionEdges(): ()
			if not layer then return end
			for _, side in sides do
				if #side.Edges == 0 then continue end
				local left = side == sides.left
				local height = math.max(2, 2 * math.floor((screen.AbsoluteSize.Y / #side.Edges - 1) / 2))
				for _, slot in side.Edges do
					local button = GetEdgeButton(side, slot)
					local label = button.Caption
					local active = slot.Active
					local title = active.GuiElems.Title.Text
					if title == "" then title = active.PanelName end
					if label.Text ~= title or not slot.Extent then
						label.Text = title
						local bounds = service.TextService:GetTextSize(title, label.TextSize, label.Font, Vector2.new(100000, RailWidth))
						slot.Extent = 2 * math.ceil(bounds.X / 2) + 12
					end
					slot.Height = math.min(height, slot.Extent)
					label.Size = UDim2.fromOffset(math.max(2, slot.Height - 8), RailWidth)
					PaintEdge(side, slot)
					if slot == peeking then
						local main = active.GuiElems.Main
						local width = math.min(side.Width, math.max(1, screen.AbsoluteSize.X - RailWidth))
						local position = UDim2.new(if left then 0 else 1, if left then RailWidth else -RailWidth - width, 0, 0)
						main.Size = UDim2.new(0, width, 1, 0)
						if slot.Destination ~= position then
							CancelSlide(slot)
							main.Position = position
						end
					end
				end
				ArrangeEdges(side)
			end
		end

		function dock:Collapse(silent: boolean?): ()
			if not peeking then return end
			local slot = peeking
			peeking = nil
			SlideOut(slot, silent)
		end

		function dock:Peek(slot: any): ()
			if peeking == slot or not slot.Edge then return end
			self:Collapse()
			if slidingOut and slidingOut ~= slot then Hide(slidingOut) end
			local window = slot.Active
			local reversing = slidingOut == slot
			local current = reversing and window.GuiElems.Main.Position
			CancelSlide(slot)
			peeking = slot
			if window.Side.SelectedEdge ~= slot then
				window.Side.SelectedEdge = slot
				schedule()
			end
			SetPeekState(window, true)
			self:PositionEdges()
			SetPanelVisible(window, true)
			if screen then
				local main = window.GuiElems.Main
				local destination = main.Position
				main.Position = current or HiddenPosition(window)
				Slide(slot, destination, true)
			end
			if not reversing then window.OnActivate:Fire() end
		end

		function dock:IsVisible(window: any): boolean
			local slot = window.DockSlot
			return slot.Active == window and (if slot.Edge then peeking == slot else not window.Side.Hidden)
		end

		function dock:Select(window: any, silent: boolean?): ()
			local slot = window.DockSlot
			local active = slot.Active
			if active == window then
				if slot.Edge and not silent then self:Peek(slot) end
				return
			end
			if slidingOut == slot then Hide(slot, silent) else CancelSlide(slot) end
			local side = active.Side
			local index = table.find(side.Windows, active)
			if index then side.Windows[index] = window end
			window.SidePos, window.SizeX, window.SizeY = active.SidePos, active.SizeX, active.SizeY
			if window.Gui then window.Gui.DisplayOrder = active.Gui.DisplayOrder end
			if peeking == slot then
				SetPeekState(active, false)
				SetPeekState(window, true)
			end
			ClearTabs(active)
			SetPanelVisible(active, false)
			slot.Active = window
			DrawTabs(slot)
			SetPanelVisible(window, not slot.Edge or peeking == slot)
			if silent then return end
			if not slot.Edge or peeking == slot then
				update(true)
				active.OnDeactivate:Fire()
				if self:IsVisible(window) then window.OnActivate:Fire() end
			else
				self:Peek(slot)
			end
			schedule()
		end

		function dock:Join(window: any, target: any, position: number?, silent: boolean?): ()
			if window == target or window.Closed or not target.Side or window.Aligned then return end
			local slot = GetSlot(target)
			window:StopTweens()
			if not silent then window.FloatSize = Vector2.new(window.SizeX, window.SizeY) end
			window:SetAligned(true)
			window.Side, window.DockSlot = target.Side, slot
			table.insert(slot.Tabs, math.min(position or math.huge, #slot.Tabs + 1), window)
			if silent then
				SetPanelVisible(window, false)
				DrawTabs(slot)
			else
				self:Select(window)
			end
		end

		local function RemoveEdge(slot: any): ()
			if edgeDrag and edgeDrag.Side == slot.Active.Side then EndEdgeDrag(true) end
			CancelSlide(slot)
			local edges = slot.Active.Side.Edges
			local index = table.find(edges, slot)
			if index then table.remove(edges, index) end
			if slot.Button then
				slot.Button:Destroy()
				slot.Button = nil
				slot.Hovered, slot.SuppressClick = nil, nil
			end
			local side = slot.Active.Side
			if side.SelectedEdge == slot then side.SelectedEdge = edges[1] end
			if #edges == 0 then
				side.EdgeInset = 0
				if side.Rail then side.Rail.Visible = false end
			end
			SetPeekState(slot.Active, false)
			if peeking == slot then peeking = nil end
			slot.Edge = nil
		end

		function dock:Detach(window: any, silent: boolean?): ()
			local slot = window.DockSlot
			local index = table.find(slot.Tabs, window)
			if slot.Edge and window.GuiElems then
				window.GuiElems.Main.Size = UDim2.fromOffset(window.SizeX, window.SizeY)
			end
			table.remove(slot.Tabs, index)
			if #slot.Tabs == 0 then
				if slot.Edge then RemoveEdge(slot) end
			elseif slot.Active == window then
				self:Select(slot.Tabs[math.min(index, #slot.Tabs)], true)
				if not silent and self:IsVisible(slot.Active) then slot.Active.OnActivate:Fire() end
			else
				DrawTabs(slot)
			end
			if #slot.Tabs == 1 and not slot.Edge then slot.Active.DockSlot = nil end
			window.DockSlot = nil
			ClearTabs(window)
			SetPanelVisible(window, true)
			if not silent then schedule() end
		end

		function dock:Park(window: any, silent: boolean?, position: number?): ()
			if screen and not layer then
				layer = Instance.new("ScreenGui")
				layer.DisplayOrder = Main.DisplayOrders.SideWindow + 3
				layer.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
				Lib.ShowGui(layer)
			end
			local side = window.Side
			if not side or window.Closed then return end
			local slot = GetSlot(window)
			if slot.Edge then return end
			if #slot.Tabs > 1 then
				local active, group = slot.Active, {}
				ClearTabs(active)
				for index, member in slot.Tabs do
					member.DockSlot = nil
					member.SidePos, member.SizeX, member.SizeY = active.SidePos, active.SizeX, active.SizeY
					self:Park(member, true, if position then position + index - 1 else nil)
					member.DockSlot.EdgeGroup = group
				end
				side.SelectedEdge = active.DockSlot
				if not silent then
					SetPanelVisible(active, true)
					update(true)
					SlideOut(active.DockSlot)
					schedule()
				end
				return
			end
			if edgeDrag and edgeDrag.Side == side then EndEdgeDrag(true) end
			if screen then
				GetEdgeButton(side, slot)
				side.Rail.Visible = true
			end
			local index = table.find(side.Windows, window)
			if index then table.remove(side.Windows, index) end
			slot.Edge = true
			side.EdgeInset = RailWidth
			table.insert(side.Edges, math.min(position or math.huge, #side.Edges + 1), slot)
			side.SelectedEdge = side.SelectedEdge or side.Edges[1]
			if silent then
				SetPanelVisible(window, false)
			else
				update(true)
				SlideOut(slot)
				schedule()
			end
		end

		function dock:InsertPane(window: any, index: number): ()
			local panes = window.Side.Windows
			if #panes < Layout.MaxPanes then
				table.insert(panes, index, window)
				return
			end

			local target = panes[math.min(index, #panes)]
			if not target.Dock then self:Attach(target) end
			local group = GetSlot(target)
			local tabs = if window.DockSlot then window.DockSlot.Tabs else { window }
			for _, member in tabs do
				if not member.Dock then self:Attach(member) end
				member.DockSlot = group
				table.insert(group.Tabs, member)
			end
			self:Select(window, true)
			target.OnDeactivate:Fire()
		end

		function dock:Pin(window: any): ()
			local slot = window.DockSlot
			if not slot or not slot.Edge then
				self:Park(window)
				return
			end
			local side = window.Side
			if side.Hidden and not Lib.Window.SetSideVisible(side, true) then return end
			local wasVisible = peeking == slot
			if slot.EdgeGroup then
				local tabs = {}
				for _, peer in table.clone(side.Edges) do
					if peer.EdgeGroup ~= slot.EdgeGroup then continue end
					local member = peer.Active
					table.insert(tabs, member)
					if peer == slot then continue end
					if peeking == peer or slidingOut == peer then Hide(peer) end
					RemoveEdge(peer)
					member.DockSlot = slot
				end
				slot.Tabs, slot.EdgeGroup = tabs, nil
			end
			RemoveEdge(slot)
			if #slot.Tabs == 1 then
				window.DockSlot = nil
			elseif #side.Windows < Layout.MaxPanes then
				DrawTabs(slot)
			end
			SetPanelVisible(window, true)
			local index = math.min(window.SidePos or 1, #side.Windows + 1)
			if screen and #side.Windows < Layout.MaxPanes then
				local available = screen.AbsoluteSize.Y - 4 * #side.Windows
				local total = 0
				for _, peer in side.Windows do total += peer.SizeY end
				local ratio = math.max(0, available - window.SizeY) / math.max(1, total)
				for _, peer in side.Windows do peer.SizeY *= ratio end
			end
			self:InsertPane(window, index)
			update(true)
			if not wasVisible then window.OnActivate:Fire() end
			schedule()
		end

		function dock:Attach(window: any, _id: string?): ()
			local title = if _id then PanelNames[_id] or _id else window.GuiElems.Title.Text
			window.PanelName = if title == "" then "Window" else title
			window.Dock = dock
		end

		for id, window in windows do
			dock:Attach(window, id)
		end
		for _, side in sides do
			side.Dock = dock
			side.Edges = {}
			side.SelectedEdge = nil
			side.EdgeInset = 0
		end
		if screen then
			Main.TrackSignal(service.UserInputService.InputBegan, function(input: InputObject)
				if edgeDrag and input.KeyCode == Enum.KeyCode.Escape then
					EndEdgeDrag(true)
					return
				end
				if not peeking then return end
				local kind = input.UserInputType
				if input.KeyCode == Enum.KeyCode.Escape and not service.UserInputService:GetFocusedTextBox() then
					dock:Collapse()
				elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
					local main = peeking.Active.GuiElems.Main
					local point = input.Position
					for _, side in sides do
						if not side.Rail or not side.Rail.Visible then continue end
						local x = point.X - side.Rail.AbsolutePosition.X
						if x < 0 or x >= RailWidth then continue end
						for _, slot in side.Edges do
							local button = slot.Button
							local y = point.Y - button.AbsolutePosition.Y
							if y >= 0 and y < button.AbsoluteSize.Y then return end
						end
					end
					local pos, size = main.AbsolutePosition, main.AbsoluteSize
					if point.X < pos.X or point.Y < pos.Y or point.X >= pos.X + size.X or point.Y >= pos.Y + size.Y then
						dock:Collapse()
					end
				end
			end)
		end
		return dock
	end

	function Layout.Create(windows, sides, update)
		local self = { Path = "dex-explorer/window-layout.json", Restoring = false }
		local previous, scheduled, stopped = nil, false, false
		function self:Save()
			if stopped or self.Restoring or not env.writefile then
				return false
			end
			local data = Layout.Capture(windows, sides)
			if not Layout.Validate(data) then
				return false
			end
			local ok, json = pcall(service.HttpService.JSONEncode, service.HttpService, data)
			if not ok then
				return false
			end
			if json == previous then
				return true
			end
			local written = pcall(env.writefile, self.Path, json)
			if written then
				previous = json
			end
			return written
		end
		function self:Restore()
			if not env.readfile then
				return false
			end
			local ok, json = pcall(env.readfile, self.Path)
			if not ok then
				return false
			end
			local decoded, data = pcall(service.HttpService.JSONDecode, service.HttpService, json)
			if not decoded or not Layout.Validate(data) then
				return false
			end
			self.Restoring = true
			local applied, result = pcall(Layout.Apply, data, windows, sides, update)
			self.Restoring = false
			return applied and result
		end
		function self:Schedule()
			if stopped or self.Restoring or scheduled then
				return
			end
			scheduled = true
			task.delay(0.6, function()
				scheduled = false
				if not stopped then
					self:Save()
				end
			end)
		end
		for _, window in pairs(windows) do
			for _, property in ipairs({ "Position", "Size" }) do
				Main.TrackSignal(window.GuiElems.Main:GetPropertyChangedSignal(property), function()
					if window.DockSlot and window.DockSlot.Edge then return end
					self:Schedule()
				end)
			end
			for _, signal in ipairs({ window.OnActivate, window.OnDeactivate, window.OnMinimize, window.OnRestore }) do
				Main.TrackSignal(signal, function()
					self:Schedule()
				end)
			end
		end
		Main.AddCleanup(function()
			self:Save()
			stopped = true
		end)
		return self
	end
	return Layout
end
return { InitDeps = InitDeps, Main = CreateModule }
