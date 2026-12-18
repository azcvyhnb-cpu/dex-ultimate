--!strict

local Main, Lib, Apps, Services, Create

------------------------------ Initialization ------------------------------

local function InitDeps(deps: any): ()
	Main, Lib, Apps, Services, Create = deps.Main, deps.Lib, deps.Apps, deps.service, deps.createSimple
end

------------------------------ Constants ------------------------------

local Selected = Color3.fromRGB(19, 35, 93)
local SlideInfo = TweenInfo.new(0.15, Enum.EasingStyle.Linear)
local FooterHeight = 20
local MaxRows = 21

------------------------------ Module ------------------------------

local function Supports(prop: any): boolean
	local valueType = prop.ValueType
	return valueType ~= nil and (valueType.Category == "Enum" or valueType.Name == "Font"
		or (prop.FontRoot ~= nil and valueType.Name == "FontWeight"))
end

local function CreateMenu(colors: any): any
	local fonts = Apps.PropertyFontFace
	local gui = Create("ScreenGui", {
		DisplayOrder = Main.DisplayOrders.Menu,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
	})
	local menu = { Gui = gui }
	local reveal = Create("Frame", {
		Name = "Reveal", Parent = gui, BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true,
	})
	local panel = Create("Frame", {
		Name = "PropertyDropdown", Parent = reveal, Active = true, BackgroundColor3 = colors.Surface,
		Size = UDim2.fromScale(1, 1),
		BorderColor3 = colors.Grid, BorderSizePixel = 1, BorderMode = Enum.BorderMode.Inset,
	})
	local list = Create("ScrollingFrame", {
		Name = "Choices", Parent = panel, BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(1, 1), ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
	})
	local scroll = Lib.ScrollBar.new()
	scroll:UseLegacyStudioStyle()
	scroll.Gui.Parent = panel
	scroll.Gui.Position = UDim2.new(1, -16, 0, 1)
	scroll.Scrolled:Connect(function(): ()
		list.CanvasPosition = Vector2.new(0, scroll.Index)
	end)
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function(): ()
		scroll:ScrollTo(list.CanvasPosition.Y, true)
	end)

	local footer = Create("TextButton", {
		Name = "AddMoreFonts", Parent = panel, AutoButtonColor = false, BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -FooterHeight), Size = UDim2.new(1, 0, 0, FooterHeight),
		BackgroundColor3 = colors.Outline, Font = Enum.Font.SourceSans, TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1), Text = "    Add More Fonts",
	})
	local bag = Create("Frame", {
		Parent = footer, Position = UDim2.new(0.5, -48, 0, 8), Size = UDim2.fromOffset(10, 8),
		BorderSizePixel = 0, BackgroundColor3 = footer.TextColor3,
	})
	Lib.StudioCorner(bag, 2)
	local handle = Create("Frame", {
		Parent = bag, Position = UDim2.fromOffset(3, -3), Size = UDim2.fromOffset(4, 5), BackgroundTransparency = 1,
	})
	Lib.StudioCorner(handle, 2)
	Create("UIStroke", { Parent = handle, Color = footer.TextColor3, Thickness = 1 })
	local asset = Create("TextBox", {
		Name = "FontAsset", Parent = panel, Position = footer.Position, Size = footer.Size, Visible = false,
		BackgroundColor3 = colors.Category, BorderSizePixel = 0, TextColor3 = colors.Text,
		Font = Enum.Font.SourceSans, TextSize = 14, Text = "", PlaceholderText = "Font asset ID",
		ClearTextOnFocus = false,
	})

	local connections, buttons, changes = {}, {}, {}
	local choose, cancel, owner
	local slide: Tween?
	local request = 0
	local highlight, selected, rowHeight = 0, 0, 0
	local function Current(): number
		return if highlight > 0 then highlight else selected
	end

	local function Paint(i: number): ()
		local button = buttons[i]
		if not button then return end
		button.BackgroundColor3 = if i ~= Current() then colors.Surface
			elseif i == selected and rowHeight == 16 then Selected
			else colors.Outline
	end

	local function Highlight(index: number): ()
		local old = Current()
		highlight = index
		Paint(old)
		Paint(Current())
	end

	local function Select(index: number): ()
		if choose and changes[index] then choose(changes[index]) end
	end

	local function Row(index: number): TextButton
		if buttons[index] then return buttons[index] end
		local button = Create("TextButton", {
			Name = "Choice", Parent = list, AutoButtonColor = false, BorderSizePixel = 0,
			TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = colors.Text, TextSize = 14,
		})
		Create("UIPadding", { Parent = button, PaddingLeft = UDim.new(0, 3) })
		button.MouseEnter:Connect(function(): ()
			Highlight(index)
		end)
		button.MouseLeave:Connect(function(): ()
			if highlight == index then Highlight(0) end
		end)
		button.Activated:Connect(function(): () Select(index) end)
		buttons[index] = button
		return button
	end

	local function Reveal(index: number): ()
		local top = (index - 1) * rowHeight
		local offset = math.clamp(list.CanvasPosition.Y, top + rowHeight - scroll.VisibleSpace, top)
		scroll:ScrollTo(offset)
	end

	footer.Activated:Connect(function(): ()
		footer.Visible, asset.Visible = false, true
		asset.PlaceholderText, asset.Text = "Font asset ID", ""
		asset:CaptureFocus()
	end)
	asset.Focused:Connect(function(): ()
		request += 1
	end)
	asset.FocusLost:Connect(function(enter: boolean): ()
		if not choose or not asset.Visible then return end
		if not enter then
			asset.Visible, footer.Visible = false, true
			return
		end
		local text = string.match(asset.Text, "^%s*(.-)%s*$") or ""
		local id = string.match(text, "^%d+$")
		local font = Apps.PropertyValueCodec.Parse("Font", if id then "rbxassetid://" .. id else text)
		asset.Text = ""
		if not font then
			asset.PlaceholderText = "Invalid font asset ID"
			return
		end
		local submit, token = choose, request
		asset.PlaceholderText = "Loading font…"
		fonts.Resolve(font.Family, function(family: any): ()
			if choose ~= submit or token ~= request or not asset.Visible then return end
			if not family then
				asset.PlaceholderText = "Font unavailable"
			elseif string.find(text, ",", 1, true) or (not id and not string.find(text, "://", 1, true)) then
				submit(font)
			else
				submit({ Family = family.Path })
			end
		end)
	end)

	function menu:Hide(): ()
		choose, cancel, owner = nil, nil, nil
		if slide then
			slide:Cancel()
			slide = nil
		end
		for _, connection in connections do connection:Disconnect() end
		table.clear(connections)
		if Services.UserInputService:GetFocusedTextBox() == asset then asset:ReleaseFocus() end
		gui.Enabled = false
	end

	local function Input(input: InputObject): ()
		if not cancel then return end
		local key = input.KeyCode
		local kind = input.UserInputType
		if key == Enum.KeyCode.Escape then
			cancel()
		elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
			if not Lib.CheckMouseInGui(reveal, input.Position) and not Lib.CheckMouseInGui(owner, input.Position) then
				cancel()
			end
		elseif not asset.Visible and not Services.UserInputService:GetFocusedTextBox() then
			local current = Current()
			if key == Enum.KeyCode.Up or key == Enum.KeyCode.Down then
				Highlight(math.clamp(current + (if key == Enum.KeyCode.Up then -1 else 1), 1, #changes))
				Reveal(highlight)
			elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
				Select(current)
			end
		end
	end

	function menu:Show(
		anchor: Frame,
		valueType: any,
		_current: any,
		_family: string?,
		onChoose: (any) -> (),
		onCancel: () -> ()
	): ()
		self:Hide()
		choose, cancel, owner = onChoose, onCancel, anchor
		local familyMenu = valueType.Category ~= "Enum" and valueType.Name == "Font"
		rowHeight = if familyMenu then 16 else 15
		highlight, selected = 0, 0
		footer.Visible, asset.Visible = familyMenu, false
		table.clear(changes)
		local function Add(label: string, change: any, current: boolean): ()
			local index = #changes + 1
			changes[index] = change
			local button = Row(index)
			button.Position = UDim2.fromOffset(0, (index - 1) * rowHeight)
			button.Size = UDim2.new(1, 0, 0, rowHeight)
			if familyMenu then
				local family = fonts.Lookup(change.Family)
				button.FontFace = Font.new(change.Family)
				button.TextSize = if family then family.TextSize else 14
			else
				button.Font = Enum.Font.SourceSans
				button.TextSize = 14
			end
			button.Text, button.Visible = label, true
			if current then selected = index end
			Paint(index)
		end
		local path = _family or ""
		if valueType.Category == "Enum" then
			local items = Enum[valueType.Name]:GetEnumItems()
			table.sort(items, function(left: EnumItem, right: EnumItem): boolean
				return left.Name < right.Name
			end)
			for _, item in items do
				Add(item.Name, item, item == _current)
			end
		elseif not familyMenu then
			for _, item in fonts.Weights(path, _current) do
				Add(fonts.WeightName(item), { Weight = item }, item == _current)
			end
		else
			local current = fonts.Lookup(path)
			if _family and not current then
				Add(fonts.DisplayName(path), { Family = path }, true)
			end
			for _, family in fonts.Families() do
				Add(family.Name, { Family = if family == current then path else family.Path }, family == current)
			end
		end
		for i = #changes + 1, #buttons do buttons[i].Visible = false end
		if not gui.Parent then Lib.ShowGui(gui) end
		local pos, size, screen = anchor.AbsolutePosition, anchor.AbsoluteSize, gui.AbsoluteSize
		local extra = 2 + (if familyMenu then FooterHeight else 0)
		local below = screen.Y - pos.Y - size.Y
		local rows = math.min(#changes, MaxRows)
		local above = rows * rowHeight + extra > below and pos.Y > below
		local available = if above then pos.Y else below
		rows = math.clamp((available - extra) // rowHeight, 1, rows)
		local height = rows * rowHeight + extra
		local x = math.clamp(pos.X, 0, math.max(0, screen.X - size.X))
		local y = if above then pos.Y - height else pos.Y + size.Y
		reveal.Position = UDim2.fromOffset(x, math.max(0, y))
		reveal.Size = UDim2.fromOffset(size.X, height)
		panel.Position = UDim2.fromScale(0, if above then 1 else -1)
		gui.Enabled = true
		scroll.Gui.Visible = rows < #changes
		scroll.Gui.Size = UDim2.fromOffset(16, rows * rowHeight)
		scroll.Increment, scroll.WheelIncrement = rowHeight, rowHeight * 3
		scroll.TotalSpace, scroll.VisibleSpace = #changes * rowHeight, rows * rowHeight
		list.Size = UDim2.new(1, if scroll.Gui.Visible then -16 else -2, 0, scroll.VisibleSpace)
		list.CanvasSize = UDim2.fromOffset(0, scroll.TotalSpace)
		scroll:ScrollTo(math.max(0, selected - rows) * rowHeight)
		slide = Services.TweenService:Create(panel, SlideInfo, { Position = UDim2.fromOffset(0, 0) })
		slide:Play()
		table.insert(connections, Services.UserInputService.InputBegan:Connect(Input))
		table.insert(connections, anchor:GetPropertyChangedSignal("AbsolutePosition"):Connect(onCancel))
		table.insert(connections, anchor:GetPropertyChangedSignal("AbsoluteSize"):Connect(onCancel))
	end

	return menu
end

local function CreateModule(): any
	return table.freeze({ Create = CreateMenu, Supports = Supports })
end

return table.freeze({ InitDeps = InitDeps, Main = CreateModule })
