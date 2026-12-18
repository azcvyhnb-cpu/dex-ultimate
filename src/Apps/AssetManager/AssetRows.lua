--!strict

local Main, Lib, Settings

------------------------------ Initialization ------------------------------

local function InitDeps(d)
	Main, Lib, Settings = d.Main, d.Lib, d.Settings
end
------------------------------ Types ------------------------------

type Options = {
	Layout: (TextButton) -> (),
	Context: (any, number, number) -> (),
}

------------------------------ Module ------------------------------

local function CreateModule()
	local Rows = {}
	function Rows.Create(
		list: ScrollingFrame,
		clicked: (any) -> (),
		render: (TextButton, any, boolean) -> (),
		_options: Options?
	): any
		local options = _options
		local items, pool, bindings = {}, {}, setmetatable({}, { __mode = "k" })
		local grid = false
		local tileSize = 96
		local function node(class, props)
			local item = Instance.new(class)
			for key, value in pairs(props) do
				item[key] = value
			end
			return item
		end
		local lastWidth, lastHeight, lastFirst, lastCount, lastCanvasHeight
		local function Dimensions(width: number): (number, number)
			if not grid then return 1, 30 end
			return math.max(1, width // (tileSize + 32)), tileSize + 50
		end
		local function paint(force: boolean): ()
			local width = math.max(1, list.AbsoluteSize.X - 6)
			local columns, height = Dimensions(width)
			local cell = grid and width / columns or width
			local canvasHeight = math.ceil(#items / columns) * height
			local bottom = math.max(0, canvasHeight - list.AbsoluteSize.Y)
			local scroll = math.clamp(list.CanvasPosition.Y, 0, bottom)
			local firstRow = math.floor(scroll / height)
			local capacity = (math.ceil(list.AbsoluteSize.Y / height) + 1) * columns
			local count = math.min(capacity, math.max(0, #items - firstRow * columns))
			if
				not force
				and lastWidth == width
				and lastHeight == list.AbsoluteSize.Y
				and lastFirst == firstRow
				and lastCount == count
			then
				return
			end
			local previousCount = lastCount or 0
			lastWidth, lastHeight, lastFirst, lastCount = width, list.AbsoluteSize.Y, firstRow, count
			if lastCanvasHeight ~= canvasHeight then
				lastCanvasHeight = canvasHeight
				list.CanvasSize = UDim2.fromOffset(0, canvasHeight)
			end
			if force and list.CanvasPosition.Y > bottom then
				list.CanvasPosition = Vector2.new(0, bottom)
			end
			for slot = 1, count do
				local button = pool[slot]
				if not button then
					button = node("TextButton", {
						Parent = list,
						Text = "",
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						AutoButtonColor = false,
					})
					node(
						"ImageLabel",
						{ Name = "Icon", Parent = button, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit }
					)
					node("TextLabel", {
						Name = "Caption",
						Parent = button,
						Text = "",
						Font = Lib.StudioFont,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextColor3 = Settings.Theme.Text,
						BackgroundTransparency = 1,
					})
					node("TextLabel", {
						Name = "Meta",
						Parent = button,
						Text = "",
						Font = Lib.StudioFont,
						TextSize = 11,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextColor3 = Settings.Theme.PlaceholderText,
						BackgroundTransparency = 1,
					})
					local held, pressed = false, nil
					if options then
						local uses = button.Meta:Clone()
						uses.Name, uses.Parent = "Uses", button
						button.MouseButton2Click:Connect(function(x: number, y: number): ()
							local item = bindings[button]
							if item then options.Context(item, x, y) end
						end)
						button.InputBegan:Connect(function(input: InputObject): ()
							if input.UserInputType == Enum.UserInputType.Touch then
								pressed, held = bindings[button], false
							elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
								held = false
							end
						end)
						button.TouchLongPress:Connect(function(points: {Vector2}, state: Enum.UserInputState): ()
							if state ~= Enum.UserInputState.Begin or #points ~= 1 or not pressed or pressed ~= bindings[button] then return end
							held = true
							options.Context(pressed, points[1].X, points[1].Y)
						end)
					end
					button.Activated:Connect(function(): ()
						if held then
							held = false
							return
						end
						local item = bindings[button]
						if item then
							clicked(item)
						end
					end)
					button.MouseEnter:Connect(function()
						button.BackgroundTransparency = 0.55
						button.BackgroundColor3 = Settings.Theme.Focus
					end)
					button.MouseLeave:Connect(function()
						render(button, bindings[button], grid)
					end)
					pool[slot] = button
				end
				local index = firstRow * columns + slot
				local item = items[index]
				bindings[button] = item
				button.Visible = item ~= nil
				button.Position =
					UDim2.fromOffset(((index - 1) % columns) * cell, math.floor((index - 1) / columns) * height)
				button.Size = UDim2.fromOffset(cell - 2, height - 2)
				if grid then
					button.Icon.Visible, button.Caption.Visible, button.Meta.Visible = true, true, true
					if options then button.Uses.Visible = false end
					button.Icon.Position = UDim2.fromOffset(12, 6)
					button.Icon.Size = UDim2.new(1, -24, 0, tileSize)
					button.Caption.Position = UDim2.fromOffset(8, tileSize + 10)
					button.Caption.Size = UDim2.new(1, -16, 0, 18)
					button.Meta.Position = UDim2.fromOffset(8, tileSize + 28)
					button.Meta.Size = UDim2.new(1, -16, 0, 18)
				elseif options then
					options.Layout(button)
				else
					button.Icon.Position = UDim2.fromOffset(8, 7)
					button.Icon.Size = UDim2.fromOffset(16, 16)
					button.Caption.Position = UDim2.fromOffset(32, 0)
					button.Caption.Size = UDim2.new(0.57, -36, 1, 0)
					button.Meta.Position = UDim2.new(0.57, 0, 0, 0)
					button.Meta.Size = UDim2.new(0.43, -8, 1, 0)
				end
				if item then
					render(button, item, grid)
				end
			end
			for slot = count + 1, previousCount do
				pool[slot].Visible = false
				bindings[pool[slot]] = nil
			end
		end
		Main.TrackSignal(list:GetPropertyChangedSignal("CanvasPosition"), function()
			paint(false)
		end)
		Main.TrackSignal(list:GetPropertyChangedSignal("AbsoluteSize"), function()
			paint(false)
		end)
		return {
			Set = function(_, nextItems)
				items = nextItems
				paint(true)
			end,
			SetGrid = function(_, value)
				grid = value
				list.CanvasPosition = Vector2.new(0, 0)
				paint(true)
			end,
			ResizeColumns = function(): ()
				if grid or not options then return end
				for slot = 1, lastCount or 0 do options.Layout(pool[slot]) end
			end,
			SetTileSize = function(_: any, value: number): ()
				if value == tileSize then return end
				local width = math.max(1, list.AbsoluteSize.X - 6)
				local columns, height = Dimensions(width)
				local first = (list.CanvasPosition.Y // height) * columns
				tileSize = value
				local count, size = Dimensions(width)
				paint(true)
				list.CanvasPosition = Vector2.new(0, math.min((first // count) * size, math.max(0, lastCanvasHeight - list.AbsoluteSize.Y)))
			end,
			Paint = function()
				paint(true)
			end,
		}
	end
	return Rows
end
return { InitDeps = InitDeps, Main = CreateModule }
