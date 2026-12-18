--!strict

local Main, Lib, Apps, service

------------------------------ Initialization ------------------------------

local function InitDeps(d)
	Main, Lib, Apps, service = d.Main, d.Lib, d.Apps, d.service
end
------------------------------ Module ------------------------------

local DropdownHover = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local DropdownSurface = Color3.fromRGB(25, 26, 31)
local DropdownHighlight = Color3.fromRGB(32, 34, 39)

local function CreateModule()
	local Module = {}
	function Module.Create(Properties, ctx)
		local viewList, expanded, checkboxes = ctx.ViewList, ctx.Expanded, ctx.Checkboxes
		local function createRow(index)
			local newEntry = Properties.EntryTemplate:Clone()
			local nameFrame = newEntry.NameFrame
			local valueFrame = newEntry.ValueFrame
			local row = { Gui = newEntry }
			local gutter = Instance.new("Frame")
			gutter.Name = "ReadOnlyHover"
			gutter.BackgroundColor3 = Color3.fromRGB(53, 55, 65)
			gutter.BorderSizePixel = 0
			gutter.Size = UDim2.new(0, 20, 1, -1)
			gutter.Visible = false
			gutter.Parent = newEntry
			local hovered = false
			local valueHovered = false
			local outline: UIStroke?
			local hoverTween: Tween?
			local function PaintDropdown(animate: boolean): ()
				if hoverTween then
					hoverTween:Cancel()
					hoverTween = nil
				end
				if not row.Editing or not valueFrame.EnumArrow.Visible then
					if outline then outline.Enabled = false end
					return
				end
				if not outline then
					outline = Instance.new("UIStroke")
					outline.Color = Color3.fromRGB(40, 41, 49)
					outline.BorderStrokePosition = Enum.BorderStrokePosition.Inner
					outline.Parent = valueFrame
				end
				outline.Enabled = true
				local color = if valueHovered then DropdownHighlight else DropdownSurface
				if animate then
					hoverTween = service.TweenService:Create(valueFrame, DropdownHover, { BackgroundColor3 = color })
					hoverTween:Play()
				else
					valueFrame.BackgroundColor3 = color
				end
			end
			valueFrame.ValueBox.MouseEnter:Connect(function(): ()
				valueHovered = true
				if row.Editing then PaintDropdown(true) end
			end)
			valueFrame.ValueBox.MouseLeave:Connect(function(): ()
				valueHovered = false
				if row.Editing then PaintDropdown(true) end
			end)
			function row.PaintHover()
				if row.Editing or hoverTween or (outline and outline.Enabled) then PaintDropdown(false) end
				local base = row.BaseColor
				local prop = viewList[index + Properties.Index]
				local readOnly = prop and prop.Tags and prop.Tags.ReadOnly
				gutter.Visible = hovered and not row.Editing and not not readOnly
				if base and prop and (prop.FontRoot or Apps.PropertyDropdown.Supports(prop)) and not row.Editing and not readOnly then
					newEntry.BackgroundColor3 = if hovered then Color3.fromRGB(53, 55, 65) else base
					valueFrame.BackgroundColor3 = Color3.fromRGB(40, 41, 49)
					valueFrame.BackgroundTransparency = if hovered then 0 else 1
					return
				end
				if base then
					newEntry.BackgroundColor3 = hovered
							and not row.Editing
							and not readOnly
							and Color3.new(
								base.R + (1 - base.R) * 0.045,
								base.G + (1 - base.G) * 0.045,
								base.B + (1 - base.B) * 0.045
							)
						or base
				end
			end
			newEntry.MouseEnter:Connect(function()
				hovered = true
				if not row.Editing then row.PaintHover() end
			end)
			newEntry.MouseLeave:Connect(function()
				hovered = false
				if not row.Editing then row.PaintHover() end
			end)
			newEntry:GetPropertyChangedSignal("Visible"):Connect(function()
				if not newEntry.Visible then
					hovered, valueHovered = false, false
				end
			end)
			Lib.StudioTooltip(nameFrame, function()
				local prop = viewList[index + Properties.Index]
				if not prop or prop.CategoryName or prop.SpecialRow or prop.IsAttribute then
					return nil
				end
				return Apps.ReflectionService.GetSummary(prop.Class, prop.Name)
			end)
			local newCheckbox = Lib.Checkbox.new(1)
			newCheckbox.Gui.AnchorPoint = Vector2.new(0, 0.5)
			newCheckbox.Gui.Position = UDim2.new(0, 5, 0.5, 0)
			newCheckbox.Gui.Parent = valueFrame
			newCheckbox.OnInput:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop or not prop.ValueType or (prop.Tags and prop.Tags.ReadOnly) then
					return
				end

				if prop.ValueType.Name == "PhysicalProperties" then
					Properties.SetProp(prop, newCheckbox.Toggled and true or nil)
				elseif prop.ValueType.Name == "bool" then
					Properties.SetProp(prop, newCheckbox.Toggled)
				end
			end)
			checkboxes[index] = newCheckbox

			local iconFrame = Main.MiscIcons:GetLabel()
			iconFrame.Position = UDim2.new(0, 2, 0, 3)
			iconFrame.Parent = newEntry.ValueFrame.RightButton

			newEntry.Position = UDim2.fromOffset(0, 0)

			nameFrame.Expand.InputBegan:Connect(function(input)
				local prop = viewList[index + Properties.Index]
				if not prop or input.UserInputType ~= Enum.UserInputType.MouseMovement then
					return
				end

				local fullName = (prop.CategoryName and "CAT_" .. prop.CategoryName)
					or prop.Class .. "." .. prop.Name .. (prop.SubName or "")

				Lib.StudioChevron(newEntry.NameFrame.Expand, expanded[fullName], true, prop.CategoryName ~= nil)
			end)

			nameFrame.Expand.InputEnded:Connect(function(input)
				local prop = viewList[index + Properties.Index]
				if not prop or input.UserInputType ~= Enum.UserInputType.MouseMovement then
					return
				end

				local fullName = (prop.CategoryName and "CAT_" .. prop.CategoryName)
					or prop.Class .. "." .. prop.Name .. (prop.SubName or "")

				Lib.StudioChevron(newEntry.NameFrame.Expand, expanded[fullName], false, prop.CategoryName ~= nil)
			end)

			nameFrame.Expand.MouseButton1Down:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop then
					return
				end

				local fullName = (prop.CategoryName and "CAT_" .. prop.CategoryName)
					or prop.Class .. "." .. prop.Name .. (prop.SubName or "")
				if
					not prop.CategoryName
					and not Properties.ExpandableTypes[prop.ValueType and prop.ValueType.Name]
					and not Properties.ExpandableProps[fullName]
				then
					return
				end

				expanded[fullName] = not expanded[fullName]
				Properties.Update()
				Properties.Refresh()
			end)

			nameFrame.PropName.InputBegan:Connect(function(input)
				local prop = viewList[index + Properties.Index]
				if not prop then
					return
				end
				if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch)
					and Apps.PropertyDropdown.Supports(prop) and ctx.GetInputProp() ~= prop then
					Properties.SetInputProp(prop, index)
					return
				end
				if input.UserInputType == Enum.UserInputType.MouseMovement and not nameFrame.PropName.TextFits then
					local fullNameFrame = Properties.FullNameFrame
					local label = nameFrame.PropName
					local dispName = label.Text
					local sizeX = service.TextService:GetTextSize(
						dispName, label.TextSize, label.Font, Vector2.new(math.huge, 20)
					).X

					fullNameFrame.TextLabel.Text = dispName
					fullNameFrame.Size = UDim2.new(0, sizeX + 4, 0, 22)
					fullNameFrame.Visible = true
					Properties.FullNameFrameIndex = index
					Properties.FullNameFrameAttach.SetData(fullNameFrame, { Target = nameFrame })
					Properties.FullNameFrameAttach.Enable()
				end
			end)

			nameFrame.PropName.InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseMovement
					and Properties.FullNameFrameIndex == index
				then
					Properties.FullNameFrame.Visible = false
					Properties.FullNameFrameAttach.Disable()
				end
			end)

			valueFrame.ValueBox.MouseButton1Down:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop then
					return
				end
				if prop.Name == "Source" and Apps.ScriptViewer then
					local selected = Apps.Explorer.Selection.List[1]
					if selected and selected.Obj:IsA("LuaSourceContainer") then
						Apps.ScriptViewer.ViewScript(selected.Obj)
						return
					end
				end
				Properties.SetInputProp(prop, index)
			end)

			valueFrame.ColorButton.MouseButton1Down:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop then
					return
				end

				Properties.SetInputProp(prop, index, "color")
			end)

			valueFrame.RightButton.MouseButton1Click:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop then
					return
				end

				local fullName = prop.Class .. "." .. prop.Name .. (prop.SubName or "")
				local inputFullName = ctx.GetInputProp()
					and (
						ctx.GetInputProp().Class
						.. "."
						.. ctx.GetInputProp().Name
						.. (ctx.GetInputProp().SubName or "")
					)

				if fullName == inputFullName and ctx.GetInputProp().ValueType.Category == "Class" then
					ctx.SetInputProp(nil)
					Properties.SetProp(prop, nil)
				else
					Properties.SetInputProp(prop, index, "right")
				end
			end)

			Lib.StudioTooltip(nameFrame.ToggleAttributes, "Add")
			nameFrame.ToggleAttributes.Activated:Connect(function()
				local prop = viewList[index + Properties.Index]
				if prop and prop.CategoryName == "Tags" then
					Properties.DisplayTagMenu(nameFrame.ToggleAttributes)
					return
				end
				Properties.DisplayAddAttributeWindow()
			end)

			newEntry.TagRemove.Activated:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop or not prop.TagName then
					return
				end
				Apps.History.Run("Remove tag", function()
					for _, node in ipairs(Apps.Explorer.Selection.List) do
						Apps.History.Tag(node.Obj, prop.TagName, false)
					end
				end)
				Properties.ShowExplorerProps()
			end)

			newEntry.EditAttributeButton.Activated:Connect(function()
				local prop = viewList[index + Properties.Index]
				if not prop then
					return
				end

				Properties.DisplayAttributeContext(prop, newEntry.EditAttributeButton)
			end)

			newEntry.Parent = ctx.GetFrame()

			row.GuiElems = {
				NameFrame = nameFrame,
				ValueFrame = valueFrame,
				PropName = nameFrame.PropName,
				ValueBox = valueFrame.ValueBox,
				Expand = nameFrame.Expand,
				ColorButton = valueFrame.ColorButton,
				ColorPreview = valueFrame.ColorButton.ColorPreview,
				Gradient = valueFrame.ColorButton.ColorPreview.UIGradient,
				EnumArrow = valueFrame.EnumArrow,
				Checkbox = valueFrame.Checkbox,
				RightButton = valueFrame.RightButton,
				RightButtonIcon = iconFrame,
				RowButton = newEntry.RowButton,
				EmptyAttributes = newEntry.EmptyAttributes,
				TagRemove = newEntry.TagRemove,
				EditAttributeButton = newEntry.EditAttributeButton,
				ToggleAttributes = nameFrame.ToggleAttributes,
				SoundPreview = valueFrame.SoundPreview,
				SoundPreviewSlider = valueFrame.SoundPreview.TimeLine.Travel.Slider,
			}
			return row
		end

		return createRow
	end
	return Module
end
return { InitDeps = InitDeps, Main = CreateModule }
