--!strict

local Main, Apps, Lib, Settings, env, service

------------------------------ Initialization ------------------------------

local function InitDeps(d)
	Main, Apps, Lib, Settings, env, service = d.Main, d.Apps, d.Lib, d.Settings, d.env, d.service
end
------------------------------ Module ------------------------------

local function CreateModule()
	local queryIndex = Apps.AssetQuery.Create()
	local Manager = {}
	local window, preview, results, uses, search, status, detail, mediaTime
	local records, filtered = {}, {}
	local selected
	local category = "All"
	local revision = 0
	local filtering = 0
	local downloading = false
	local running = false
	local needsScan = true
	local suspended = false
	local assetList, useList
	local refreshList, choose, clearSelection
	local tabs = {}
	local sortKey = "Name"
	local descending = false
	local grid = false
	local function node(class, props)
		local item = Instance.new(class)
		for key, value in pairs(props) do
			item[key] = value
		end
		return item
	end
	local function report(text)
		if status and Main.Alive ~= false then
			status.Text = tostring(text)
		end
	end
	local function path(object)
		local ok, value = pcall(function()
			return object:GetFullName()
		end)
		return ok and value or "Removed object"
	end
	function Manager.Refresh()
		if not window then
			return
		end
		needsScan = true
		revision += 1
		local token = revision
		running = true
		report("Scanning assets...")
		task.spawn(function()
			local deadline = os.clock() + 0.002
			local nextProgress = os.clock() + 0.25
			local ok, found, stats = pcall(Apps.AssetCatalog.Scan, Apps.Explorer.GetNodes(), function(count, total)
				if token ~= revision or Main.Alive == false then
					return false
				end
				local now = os.clock()
				if now >= nextProgress then
					report(string.format("Scanning assets... %d objects, %d assets", count, total))
					nextProgress = now + 0.25
				end
				if now >= deadline then
					task.wait()
					deadline = os.clock() + 0.002
				end
				return token == revision and Main.Alive ~= false
			end, true)
			if token ~= revision or Main.Alive == false then
				return
			end
			running = false
			if not ok or not found then
				report("Scan failed: " .. tostring(ok and stats or found))
				return
			end
			records = found
			needsScan = false
			local oldKey = selected and selected.Key
			local replacement
			if oldKey then
				for _, record in ipairs(records) do
					if record.Key == oldKey then
						replacement = record
						break
					end
				end
			end
			if replacement then
				choose(replacement, true)
			elseif selected then
				clearSelection()
			end
			refreshList()
			report(#records .. " assets")
		end)
	end
	local mediaConnection
	local function SyncMediaClock(): ()
		local needed = not suspended and selected and (selected.Kind == "Sounds" or selected.Kind == "Animations")
		if not needed then
			if mediaConnection then
				mediaConnection:Disconnect()
				mediaConnection = nil
			end
			return
		end
		if mediaConnection then return end
		local elapsed = 0
		mediaConnection = service.RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 0.2 then return end
			elapsed = 0
			local pos, length = preview:Time()
			local text = length > 0 and string.format("%.1f / %.1f s", pos, length) or "—"
			if mediaTime.Text ~= text then mediaTime.Text = text end
		end)
	end
	local function resume()
		if Main.Alive == false or window.Minimized or not window:IsVisible() then
			return
		end
		if suspended then
			suspended = false
			if selected then
				preview:Show(selected)
				SyncMediaClock()
			end
			refreshList(true)
		end
		if needsScan and not running then
			Manager.Refresh()
		end
	end
	local function create()
		window = Lib.Window.new()
		Manager.Window = window
		window:SetTitle("Asset Manager")
		window.MinX = 800
		window.MinY = 500
		window:Resize(1040, 620)
		if window.SetResizeHandleStyle then
			window:SetResizeHandleStyle("Dock")
		end
		local theme = Settings.Theme
		local content = window.GuiElems.Content
		content.BackgroundColor3 = theme.Menu
		local function label(parent, text, position, size)
			return node("TextLabel", {
				Parent = parent,
				Text = text,
				Position = position,
				Size = size,
				Font = Lib.StudioFont,
				TextSize = 12,
				TextColor3 = theme.Text,
				BackgroundTransparency = 1,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
		end
		local function button(parent, text, position, size, callback)
			local b = node("TextButton", {
				Parent = parent,
				Text = text,
				Position = position,
				Size = size,
				Font = Lib.StudioFont,
				TextSize = 12,
				TextColor3 = theme.Text,
				BackgroundColor3 = theme.TextBox,
				BorderSizePixel = 0,
				AutoButtonColor = false,
			})
			node("UICorner", { Parent = b, CornerRadius = UDim.new(0, 3) })
			b.MouseEnter:Connect(function()
				b.BackgroundColor3 = theme.Focus
			end)
			b.MouseLeave:Connect(function()
				b.BackgroundColor3 = theme.TextBox
			end)
			b.Activated:Connect(callback)
			return b
		end
		local function box(parent, hint, position, size)
			local b = node("TextBox", {
				Parent = parent,
				Text = "",
				PlaceholderText = hint,
				Position = position,
				Size = size,
				Font = Lib.StudioFont,
				TextSize = 12,
				TextColor3 = theme.Text,
				PlaceholderColor3 = theme.PlaceholderText,
				ClearTextOnFocus = false,
				MultiLine = false,
				BackgroundColor3 = theme.TextBox,
				BorderSizePixel = 0,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
			node("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) })
			return b
		end
		local function scroller(parent, position, size)
			return node("ScrollingFrame", {
				Parent = parent,
				Position = position,
				Size = size,
				CanvasSize = UDim2.new(),
				ScrollBarThickness = 5,
				ScrollBarImageColor3 = theme.PlaceholderText,
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				ClipsDescendants = true,
			})
		end
		local right
		local assetActions = {}
		local toolbar = node("Frame", {
			Name = "Toolbar",
			Parent = content,
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = theme.Main2 or theme.Menu,
			BorderSizePixel = 0,
		})
		local collapsed = false
		local compactSidebar = false
		local applySidebar
		local sidebarToggle = button(toolbar, "", UDim2.fromOffset(8, 6), UDim2.fromOffset(28, 28), function()
			if content.AbsoluteSize.X < 680 and selected then
				clearSelection()
			elseif content.AbsoluteSize.X < 680 then
				compactSidebar = not compactSidebar
				applySidebar()
			else
				collapsed = not collapsed
				applySidebar()
			end
		end)
		sidebarToggle.Name = "ToggleSidebar"
		node("ImageLabel", {
			Parent = sidebarToggle,
			Image = Main.GetStudioAsset("native/asset-manager/Menu") or "",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(16, 16),
		})
		search = box(toolbar, "Search assets", UDim2.fromOffset(44, 6), UDim2.new(1, -204, 0, 28))
		button(toolbar, "Refresh", UDim2.new(1, -152, 0, 6), UDim2.fromOffset(68, 28), Manager.Refresh)
		local updateView
		local view = button(toolbar, "", UDim2.new(1, -76, 0, 6), UDim2.fromOffset(28, 28), function()
			grid = not grid
			updateView()
		end)
		view.Name = "ViewMode"
		Lib.StudioTooltip(view, "List / Grid")
		node("ImageLabel", {
			Parent = view,
			Image = Main.GetStudioAsset("native/asset-manager/List") or "",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(16, 16),
		})
		view.TextXAlignment = Enum.TextXAlignment.Right
		local sortMenu, columnMenu, rowMenu
		local sort = button(toolbar, "", UDim2.new(1, -40, 0, 6), UDim2.fromOffset(28, 28), function()
			sortMenu = sortMenu or Apps.ContextMenu.new()
			sortMenu:Clear()
			sortMenu.Width = 180
			for _, key in ipairs({ "Name", "ID", "References" }) do
				sortMenu:Add({
					Name = key,
					OnClick = function()
						sortKey = key
						refreshList()
					end,
				})
			end
			sortMenu:Add({
				Name = descending and "Ascending" or "Descending",
				OnClick = function()
					descending = not descending
					refreshList()
				end,
			})
			sortMenu:Show(content.AbsolutePosition.X + content.AbsoluteSize.X - 188, content.AbsolutePosition.Y + 40)
		end)
		node("ImageLabel", {
			Parent = sort,
			Image = Main.GetStudioAsset("native/asset-manager/Sort") or "",
			BackgroundTransparency = 1,
			Position = UDim2.new(0.5, -8, 0.5, -8),
			Size = UDim2.fromOffset(16, 16),
		})
		Main.AddCleanup(function()
			if sortMenu then sortMenu:Destroy() end
			if columnMenu then columnMenu:Destroy() end
			if rowMenu then rowMenu:Destroy() end
		end)
		local sidebar = node("Frame", {
			Name = "Sidebar",
			Parent = content,
			Position = UDim2.fromOffset(0, 40),
			Size = UDim2.new(0, 144, 1, -82),
			BackgroundColor3 = theme.Main2 or theme.Menu,
			BorderSizePixel = 0,
		})
		local folderKeys =
			{ All = "ExperienceFolder", Images = "ImagesFolder", Sounds = "AudioFolder", Meshes = "MeshesFolder" }
		local function paintTabs()
			for name, b in pairs(tabs) do
				b.BackgroundColor3 = name == category and theme.Focus or theme.Main2 or theme.Menu
			end
		end
		for i, kind in ipairs({ "All", "Images", "Sounds", "Meshes", "Animations" }) do
			local b = button(
				sidebar,
				kind == "All" and "All assets" or kind,
				UDim2.fromOffset(6, 8 + (i - 1) * 30),
				UDim2.new(1, -12, 0, 28),
				function()
					category = kind
					compactSidebar = false
					if selected and kind ~= "All" and selected.Kind ~= kind then
						clearSelection()
					end
					applySidebar()
					paintTabs()
					refreshList()
				end
			)
			tabs[kind] = b
			b.TextXAlignment = Enum.TextXAlignment.Left
			node("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 32) })
			node("ImageLabel", {
				Parent = b,
				Image = Main.GetStudioAsset(
					folderKeys[kind] and "native/asset-manager/" .. folderKeys[kind] or "class/Animation"
				) or "",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(-26, 6),
				Size = UDim2.fromOffset(16, 16),
			})
			b.MouseLeave:Connect(paintTabs)
		end
		paintTabs()
		local browser = node("Frame", {
			Name = "Browser",
			Parent = content,
			Position = UDim2.fromOffset(152, 48),
			Size = UDim2.new(1, -472, 1, -90),
			BackgroundTransparency = 1,
		})
		applySidebar = function()
			local width = content.AbsoluteSize.X
			local compact = width < 680
			sidebar.Visible = compact and compactSidebar or not compact and not collapsed
			local x = sidebar.Visible and 152 or 8
			local inspectorWidth = compact and math.max(280, width - 16) or 300
			browser.Visible = not (compact and selected ~= nil)
			browser.Position = UDim2.fromOffset(x, 48)
			browser.Size = UDim2.new(1, -(x + (selected and not compact and 320 or 8)), 1, -90)
			if right then
				right.Visible = selected ~= nil
				right.Position = UDim2.new(1, -inspectorWidth - 8, 0, 48)
				right.Size = UDim2.new(0, inspectorWidth, 1, -96)
			end
			for _, action in ipairs(assetActions) do
				action.Visible = selected ~= nil
			end
		end
		local heading = node("Frame", {
			Name = "Columns",
			Parent = browser,
			Size = UDim2.new(1, -8, 0, 26),
			BackgroundColor3 = theme.Main2 or theme.Menu,
			BorderSizePixel = 0,
		})
		local columns = {
			{ Key = "Name", Label = "Name", Field = "Caption", Weight = 0.57 },
			{ Key = "ID", Label = "Asset ID", Field = "Meta", Weight = 0.28 },
			{ Key = "References", Label = "Uses", Field = "Uses", Weight = 0.15 },
		}
		local visible = table.clone(columns)
		local resizeInput, resizeColumn
		local function CancelResize(): ()
			resizeInput, resizeColumn = nil, nil
		end
		local function LayoutColumns(): ()
			local total, left = 0, 0
			for _, column in columns do
				column.Button.Visible = false
				column.Grip.Visible = false
			end
			for _, column in visible do total += column.Weight end
			for index, column in visible do
				local width = column.Weight / total
				column.Button.Visible = true
				column.Button.Position = UDim2.fromScale(left, 0)
				column.Button.Size = UDim2.new(width, 0, 1, 0)
				left += width
				column.Grip.Position = UDim2.new(left, -5, 0, 0)
				column.Grip.Visible = index < #visible
			end
			if assetList then assetList.ResizeColumns() end
		end
		local function LayoutRow(row: any): ()
			for _, column in columns do
				local header, field = column.Button, row[column.Field]
				local inset = if column.Key == "Name" then 32 else 8
				field.Visible = header.Visible
				field.Position = UDim2.new(header.Position.X.Scale, inset, 0, 0)
				field.Size = UDim2.new(header.Size.X.Scale, -inset - 6, 1, 0)
			end
			row.Icon.Visible = row.Caption.Visible
			row.Icon.Position = UDim2.new(row.Caption.Position.X.Scale, 8, 0, 7)
			row.Icon.Size = UDim2.fromOffset(16, 16)
		end
		local function ShowColumns(x: number, y: number): ()
			columnMenu = columnMenu or Apps.ContextMenu.new()
			columnMenu:Clear()
			columnMenu.Width = 170
			for _, column in columns do
				local index = table.find(visible, column)
				columnMenu:Add({
					Name = column.Label,
					Checked = index ~= nil,
					Disabled = index ~= nil and #visible == 1,
					OnClick = function(): ()
						CancelResize()
						if index then
							if #visible == 1 then return end
							table.remove(visible, index)
						else
							table.insert(visible, column)
						end
						LayoutColumns()
					end,
				})
			end
			columnMenu:Show(x, y)
		end
		for _, column in columns do
			local held = false
			local header = button(heading, column.Label, UDim2.new(), UDim2.new(), function(): ()
				if held then
					held = false
					return
				end
				if sortKey == column.Key then descending = not descending end
				sortKey = column.Key
				refreshList()
			end)
			column.Button = header
			header.Name = column.Key
			header.TextXAlignment = Enum.TextXAlignment.Left
			header.TextTruncate = Enum.TextTruncate.AtEnd
			node("UIPadding", { Parent = header, PaddingLeft = UDim.new(0, if column.Key == "Name" then 32 else 8) })
			header.MouseButton2Click:Connect(ShowColumns)
			header.InputBegan:Connect(function(): () held = false end)
			header.TouchLongPress:Connect(function(points: {Vector2}, state: Enum.UserInputState): ()
				if state == Enum.UserInputState.Begin and #points == 1 then
					held = true
					ShowColumns(points[1].X, points[1].Y)
				end
			end)
			local grip = node("TextButton", {
				Name = column.Key .. "Divider", Parent = heading, ZIndex = 2, Text = "",
				BackgroundTransparency = 1, Size = UDim2.new(0, 10, 1, 0),
			})
			column.Grip = grip
			local line = node("Frame", {
				Parent = grip, ZIndex = 2, BorderSizePixel = 0, BackgroundColor3 = theme.Outline2,
				Position = UDim2.fromOffset(5, 3), Size = UDim2.new(0, 1, 1, -6),
			})
			grip.MouseEnter:Connect(function(): () line.BackgroundColor3 = theme.Focus end)
			grip.MouseLeave:Connect(function(): () line.BackgroundColor3 = theme.Outline2 end)
			grip.MouseButton2Click:Connect(ShowColumns)
			grip.InputBegan:Connect(function(input: InputObject): ()
				if resizeInput or grid or not grip.Visible then return end
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					resizeInput, resizeColumn = input, table.find(visible, column)
				end
			end)
		end
		LayoutColumns()
		local sizing = node("Frame", {
			Name = "TileSize", Parent = browser, Visible = false, BackgroundTransparency = 1,
			Size = UDim2.new(1, -8, 0, 26),
		})
		label(sizing, "Tile size", UDim2.fromOffset(8, 0), UDim2.fromOffset(56, 26))
		local slider = node("TextButton", {
			Name = "Slider", Parent = sizing, Text = "", BackgroundTransparency = 1,
			Position = UDim2.fromOffset(74, 0), Size = UDim2.new(1, -90, 1, 0),
		})
		local track = node("Frame", {
			Parent = slider, BackgroundColor3 = theme.Outline2, BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 3),
		})
		local fill = node("Frame", {
			Parent = track, BackgroundColor3 = theme.Focus, BorderSizePixel = 0, Size = UDim2.fromScale(0.25, 1),
		})
		local thumb = node("Frame", {
			Parent = fill, BackgroundColor3 = theme.Text, BorderSizePixel = 0,
			Position = UDim2.new(1, -6, 0, -5), Size = UDim2.fromOffset(12, 12),
		})
		node("UICorner", { Parent = thumb, CornerRadius = UDim.new(0.5, 0) })
		local function ResizeAt(x: number): ()
			if grid then
				local fraction = math.clamp((x - slider.AbsolutePosition.X) / math.max(1, slider.AbsoluteSize.X), 0, 1)
				local step = math.round(fraction * 32)
				fill.Size = UDim2.fromScale(step / 32, 1)
				assetList:SetTileSize(64 + step * 4)
			elseif resizeColumn then
				local left, right = visible[resizeColumn], visible[resizeColumn + 1]
				if not left or not right then return end
				local width = left.Button.AbsoluteSize.X + right.Button.AbsoluteSize.X
				if width <= 0 then return end
				local minimum = math.min(56, width / 2)
				local offset = math.clamp(x - left.Button.AbsolutePosition.X, minimum, width - minimum)
				local total = left.Weight + right.Weight
				left.Weight = total * offset / width
				right.Weight = total - left.Weight
				LayoutColumns()
			end
		end
		slider.InputBegan:Connect(function(input: InputObject): ()
			if resizeInput or not grid then return end
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				resizeInput = input
				ResizeAt(input.Position.X)
			end
		end)
		Main.TrackSignal(service.UserInputService.InputChanged, function(input: InputObject): ()
			if not resizeInput then return end
			if resizeInput.UserInputType == Enum.UserInputType.Touch then
				if input ~= resizeInput then return end
			elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end
			if input.UserInputState == Enum.UserInputState.Cancel then CancelResize() return end
			ResizeAt(input.Position.X)
		end)
		Main.TrackSignal(service.UserInputService.InputEnded, function(input: InputObject): ()
			if not resizeInput then return end
			if input == resizeInput or (resizeInput.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseButton1) then
				CancelResize()
			end
		end)
		Main.TrackSignal(service.UserInputService.WindowFocusReleased, CancelResize)
		updateView = function(): ()
			CancelResize()
			if columnMenu then columnMenu:Hide() end
			heading.Visible, sizing.Visible = not grid, grid
			assetList:SetGrid(grid)
		end
		results = scroller(browser, UDim2.fromOffset(0, 28), UDim2.new(1, 0, 1, -28))
		results.Name = "Assets"
		local empty = label(browser, "No assets found", UDim2.fromOffset(12, 42), UDim2.new(1, -24, 0, 50))
		empty.TextWrapped = true
		empty.Visible = false
		right = node("Frame", {
			Name = "Inspector",
			Parent = content,
			Position = UDim2.new(1, -308, 0, 48),
			Size = UDim2.new(0, 300, 1, -96),
			BackgroundTransparency = 1,
		})
		detail = label(right, "Select an asset", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 38))
		detail.TextWrapped = true
		local stage = node("Frame", {
			Name = "PreviewStage",
			Parent = right,
			Position = UDim2.fromOffset(0, 42),
			Size = UDim2.new(1, 0, 1, -230),
			BackgroundColor3 = theme.Main2 or theme.TextBox,
			BorderSizePixel = 0,
			ClipsDescendants = true,
		})
		local hint = label(stage, "Select an asset", UDim2.fromOffset(16, 16), UDim2.new(1, -32, 1, -32))
		hint.TextXAlignment = Enum.TextXAlignment.Center
		hint.TextWrapped = true
		local image = node("ImageLabel", {
			Parent = stage,
			Visible = false,
			Image = "",
			ScaleType = Enum.ScaleType.Fit,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
		})
		local viewport = node("ViewportFrame", {
			Parent = stage,
			Visible = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Ambient = Color3.fromRGB(180, 180, 180),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(-1, -1, -1),
		})
		preview = Apps.AssetPreview.Create(viewport, image, function(text)
			hint.Text = text
			hint.Visible = (not viewport.Visible and not image.Visible)
				or text:find("failed", 1, true) ~= nil
				or text:find("not loaded", 1, true) ~= nil
			if hint.Visible then
				hint.ZIndex = viewport.ZIndex + 1
			end
		end)
		local drag, last
		local function CancelDrag(): ()
			drag, last = nil, nil
		end
		stage.InputBegan:Connect(function(input: InputObject): ()
			if drag or suspended or not stage.Visible then return end
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				drag = input
				last = input.Position
			end
		end)
		Main.TrackSignal(service.UserInputService.InputChanged, function(input: InputObject): ()
			if not drag then return end
			if drag.UserInputType == Enum.UserInputType.Touch then
				if input ~= drag then return end
			elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end
			if input.UserInputState == Enum.UserInputState.Cancel then
				CancelDrag()
				return
			end
			local delta = input.Position - last
			last = input.Position
			preview:Orbit(delta.X, delta.Y)
		end)
		Main.TrackSignal(service.UserInputService.InputEnded, function(input: InputObject): ()
			if not drag then return end
			local mouse = drag.UserInputType == Enum.UserInputType.MouseButton1
			if input == drag or (mouse and input.UserInputType == Enum.UserInputType.MouseButton1) then
				CancelDrag()
			end
		end)
		Main.TrackSignal(service.UserInputService.WindowFocusReleased, CancelDrag)
		stage.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				preview:Zoom(input.Position.Z)
			end
		end)
		local play = button(right, "Play / Pause", UDim2.new(0, 0, 1, -182), UDim2.fromOffset(78, 26), function()
			preview:Toggle()
		end)
		play.Name = "Playback"
		local loop
		loop = button(right, "Loop: On", UDim2.new(0, 84, 1, -182), UDim2.fromOffset(70, 26), function()
			preview:SetLoop(not preview.Looped)
			loop.Text = preview.Looped and "Loop: On" or "Loop: Off"
		end)
		local stopPlayback = button(right, "Stop", UDim2.new(0, 160, 1, -182), UDim2.fromOffset(46, 26), function()
			preview:ResetPlayback()
			report("Stopped")
		end)
		loop.Name = "LoopPlayback"
		stopPlayback.Name = "StopPlayback"
		local rig, rigMenu
		rig = button(right, "Rig: R15", UDim2.new(0, 212, 1, -182), UDim2.fromOffset(88, 26), function()
			rigMenu = rigMenu or Apps.ContextMenu.new()
			rigMenu:Clear()
			rigMenu.Width = 170
			for _, kind in ipairs({ "R15", "R6", "Selection" }) do
				rigMenu:Add({
					Name = kind == "Selection" and "Selected rig" or kind,
					OnClick = function()
						preview.Rig = kind
						rig.Text = kind == "Selection" and "Selected rig" or "Rig: " .. kind
						if selected and selected.Kind == "Animations" then
							CancelDrag()
							preview:Show(selected)
						end
					end,
				})
			end
			rigMenu:Show(rig.AbsolutePosition.X, rig.AbsolutePosition.Y + rig.AbsoluteSize.Y + 2)
		end)
		rig.Name = "RigPicker"
		Main.AddCleanup(function()
			if rigMenu then
				rigMenu:Destroy()
			end
		end)
		local volume = box(right, "Volume %", UDim2.new(0, 0, 1, -150), UDim2.fromOffset(78, 24))
		volume.Text = "50%"
		volume.Name = "Volume"
		volume.FocusLost:Connect(function()
			local text = volume.Text:gsub("%%$", "")
			local value = tonumber(text)
			if value then
				preview:SetVolume(value / 100)
			end
			volume.Text = tostring(math.floor(preview.Volume * 100)) .. "%"
		end)
		local speed = box(right, "Speed", UDim2.new(0, 84, 1, -150), UDim2.fromOffset(60, 24))
		speed.Text = "1x"
		speed.Name = "Speed"
		speed.FocusLost:Connect(function()
			local text = speed.Text:gsub("x$", "")
			local value = tonumber(text)
			if value then
				preview:SetSpeed(value)
			end
			speed.Text = tostring(preview.Speed) .. "x"
		end)
		local seek = box(right, "Seek (s)", UDim2.new(0, 150, 1, -150), UDim2.fromOffset(66, 24))
		seek.Name = "Seek"
		seek.FocusLost:Connect(function(enter)
			if enter then
				local value = tonumber(seek.Text)
				if value then
					pcall(preview.Seek, preview, value)
				end
			end
		end)
		mediaTime = label(right, "", UDim2.new(0, 222, 1, -150), UDim2.new(1, -222, 0, 24))
		local usedBy = label(right, "Objects", UDim2.new(0, 0, 1, -120), UDim2.new(1, 0, 0, 22))
		uses = scroller(right, UDim2.new(0, 0, 1, -94), UDim2.new(1, 0, 0, 94))
		useList = Apps.AssetRows.Create(uses, function(use)
			if selected and Apps.AssetCatalog.IsCurrent(selected, use) and Apps.Explorer.GetNodes()[use.Object] then
				Apps.Explorer.SelectService(use.Object)
				Apps.Explorer.ViewObj(use.Object)
			else
				report("That reference changed. Refresh the asset list.")
			end
		end, function(b, use)
			if not use then
				return
			end
			b.BackgroundTransparency = 1
			b.Caption.Size = UDim2.new(1, -40, 1, 0)
			b.Meta.Text = ""
			b.Caption.Text = path(use.Object) .. " · " .. use.Property
			b.Icon.Image = Main.GetStudioAsset("class/" .. use.Object.ClassName) or ""
		end)
		local function layoutPreview(record)
			local audio = record ~= nil and record.Kind == "Sounds"
			local animation = record ~= nil and record.Kind == "Animations"
			local media = audio or animation
			for _, control in ipairs({ play, loop, stopPlayback, speed, seek, mediaTime }) do
				control.Visible = media
			end
			volume.Visible = audio
			rig.Visible = animation
			stage.Visible = record ~= nil and not audio
			stage.Size = UDim2.new(1, 0, 1, animation and -230 or -166)
			local y = audio and UDim.new(0, 54) or UDim.new(1, -182)
			for _, control in ipairs({ play, loop, stopPlayback, rig }) do
				control.Position = UDim2.new(control.Position.X.Scale, control.Position.X.Offset, y.Scale, y.Offset)
			end
			local secondY = audio and UDim.new(0, 88) or UDim.new(1, -150)
			for _, control in ipairs({ volume, speed, seek, mediaTime }) do
				control.Position =
					UDim2.new(control.Position.X.Scale, control.Position.X.Offset, secondY.Scale, secondY.Offset)
			end
			usedBy.Position = audio and UDim2.fromOffset(0, 126) or UDim2.new(0, 0, 1, -120)
			uses.Position = audio and UDim2.fromOffset(0, 152) or UDim2.new(0, 0, 1, -94)
			uses.Size = audio and UDim2.new(1, 0, 1, -152) or UDim2.new(1, 0, 0, 94)
		end
		clearSelection = function()
			CancelDrag()
			selected = nil
			SyncMediaClock()
			applySidebar()
			preview:Stop()
			layoutPreview(nil)
			useList:Set({})
			detail.Text = "Select an asset"
			assetList.Paint()
		end
		layoutPreview(nil)
		choose = function(record, preservePreview)
			selected = record
			applySidebar()
			layoutPreview(record)
			detail.Text = record.Name .. "\n" .. (record.Id or record.URI)
			if not preservePreview then
				CancelDrag()
				hint.Visible = true
				hint.Text = "Loading..."
				uses.CanvasPosition = Vector2.new(0, 0)
			end
			useList:Set(record.Uses)
			if not preservePreview then
				mediaTime.Text = ""
				preview:Show(record)
			end
			SyncMediaClock()
			assetList.Paint()
		end
		local function CopyID(record: any): ()
			if env.setclipboard then
				env.setclipboard(record.Id or record.URI)
				report("Copied.")
			end
		end
		local function CopyLink(record: any): ()
			if env.setclipboard then
				env.setclipboard(if record.Id then "https://www.roblox.com/library/" .. record.Id else record.URI)
				report("Link copied.")
			end
		end
		local download
		local function Download(record: any): ()
			if downloading then return end
			downloading = true
			download.Text = "Saving..."
			report("Downloading " .. (record.Id or record.URI) .. "...")
			task.spawn(function()
				local ok, result = pcall(Apps.AssetDownload.Save, record)
				downloading = false
				if Main.Alive ~= false then
					download.Text = "Download"
					report(ok and "Saved: " .. result or tostring(result))
				end
			end)
		end
		local function ShowActions(record: any, x: number, y: number): ()
			rowMenu = rowMenu or Apps.ContextMenu.new()
			rowMenu:Clear()
			rowMenu.Width = 180
			local canCopy = type(env.setclipboard) == "function"
			rowMenu:Add({
				Name = if record.Id then "Copy Asset ID" else "Copy URI",
				Disabled = not canCopy,
				OnClick = function(): () CopyID(record) end,
			})
			if record.Id then
				rowMenu:Add({
					Name = "Copy Link", Disabled = not canCopy,
					OnClick = function(): () CopyLink(record) end,
				})
				rowMenu:AddDivider()
				rowMenu:Add({
					Name = "Download",
					Disabled = downloading or type(env.request) ~= "function" or type(env.writefile) ~= "function",
					OnClick = function(): () Download(record) end,
				})
			end
			rowMenu:Show(x, y)
		end
		assetList = Apps.AssetRows.Create(results, choose, function(b, record, isGrid)
			if not record then
				return
			end
			b.BackgroundColor3 = theme.Focus
			b.BackgroundTransparency = selected == record and 0.2 or 1
			b.Caption.Text = record.Name
			local id = record.Id or record.URI
			b.Meta.Text = if isGrid then id .. "  ·  " .. #record.Uses else id
			if not isGrid then b.Uses.Text = tostring(#record.Uses) end
			if isGrid and record.Kind == "Images" then
				b.Icon.Image = record.URI
			elseif isGrid and record.Id and record.Kind ~= "Sounds" then
				b.Icon.Image = "rbxthumb://type=Asset&id=" .. record.Id .. "&w=150&h=150"
			else
				b.Icon.Image = Main.GetStudioAsset(
					"class/"
						.. ({ Images = "Decal", Sounds = "Sound", Meshes = "MeshPart", Animations = "Animation" })[record.Kind]
				) or ""
			end
		end, { Layout = LayoutRow, Context = ShowActions })
		refreshList = function(preserveScroll)
			if rowMenu then rowMenu:Hide() end
			filtering += 1
			local token = filtering
			local query = search.Text
			task.spawn(function()
				local deadline = os.clock() + 0.002
				local nextItems = queryIndex.Filter(records, category, query, sortKey, descending, function()
					if token ~= filtering or Main.Alive == false then
						return false
					end
					if os.clock() >= deadline then
						task.wait()
						deadline = os.clock() + 0.002
					end
					return token == filtering and Main.Alive ~= false
				end)
				if not nextItems or token ~= filtering or Main.Alive == false then
					return
				end
				filtered = nextItems
				empty.Visible = #filtered == 0
				empty.Text = #records == 0 and "No assets found. Refresh to try again." or "No matching assets"
				if not preserveScroll then
					results.CanvasPosition = Vector2.new(0, 0)
				end
				assetList:Set(filtered)
			end)
		end
		search:GetPropertyChangedSignal("Text"):Connect(refreshList)
		assetActions[1] = button(content, "Copy ID", UDim2.new(1, -270, 1, -36), UDim2.fromOffset(76, 26), function(): ()
			if selected then CopyID(selected) end
		end)
		assetActions[2] = button(content, "Copy link", UDim2.new(1, -188, 1, -36), UDim2.fromOffset(78, 26), function(): ()
			if selected then CopyLink(selected) end
		end)
		download = button(content, "Download", UDim2.new(1, -104, 1, -36), UDim2.fromOffset(78, 26), function(): ()
			if selected then Download(selected) end
		end)
		Main.TrackSignal(content:GetPropertyChangedSignal("AbsoluteSize"), applySidebar)
		content.ClipsDescendants = true
		browser.ClipsDescendants = true
		right.ClipsDescendants = true
		assetActions[3] = download
		applySidebar()
		status = label(content, "Ready", UDim2.new(0, 10, 1, -36), UDim2.new(1, -288, 0, 28))
		Lib.StudioTooltip(status, function()
			return status.Text
		end)
		Lib.StudioTooltip(volume, "Volume (%)")
		Lib.StudioTooltip(speed, "Playback speed")
		Lib.StudioTooltip(seek, "Seek to time (seconds)")
		local function stop()
			if suspended then
				return
			end
			suspended = true
			SyncMediaClock()
			revision += 1
			filtering += 1
			running = false
			CancelDrag()
			CancelResize()
			if columnMenu then columnMenu:Hide() end
			if rowMenu then rowMenu:Hide() end
			if sortMenu then sortMenu:Hide() end
			preview:Stop()
			if rigMenu then
				rigMenu:Hide()
			end
		end
		Main.TrackSignal(window.OnDeactivate, function()
			CancelDrag()
			CancelResize()
			if window.Closed or not window:IsVisible() then
				stop()
			end
		end)
		Main.TrackSignal(window.OnMinimize, stop)
		Main.TrackSignal(window.OnRestore, resume)
		Main.TrackSignal(window.OnActivate, function()
			if suspended then
				resume()
			end
		end)
		Main.AddCleanup(stop)
	end
	function Manager.Open()
		if not window then
			create()
		end
		window:Show()
		resume()
	end
	function Manager.Hide()
		if window then
			window:Close()
		end
	end
	return Manager
end
return { InitDeps = InitDeps, Main = CreateModule }
