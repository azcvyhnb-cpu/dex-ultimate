--!strict

do
	local originalFont, originalWeights = Font, Enum.FontWeight
	local weights, values = {}, {}
	for index, name in { "Thin", "ExtraLight", "Light", "Regular", "Medium", "SemiBold", "Bold", "ExtraBold", "Heavy" } do
		local item = { Name = name, Value = index * 100 }
		weights[name] = item
		table.insert(values, item)
	end
	function weights:GetEnumItems(): any return values end
	Enum.FontWeight = weights
	Font = {
		new = function(path: string, _weight: any, _style: any): any
			local weight = _weight or weights.Regular
			return { Family = path, Style = _style or Enum.FontStyle.Normal, Weight = weight, Bold = weight.Value >= 600 }
		end,
	}
	local fonts = Apps.PropertyFontFace
	local source = "rbxasset://fonts/families/SourceSansPro.json"
	local custom = "rbxassetid://123456"
	assert(#fonts.Families() == 38 and fonts.DisplayName(source) == "Source Sans Pro")
	assert(fonts.DisplayName("rbxasset://fonts/families/GothamSSm.json") == "Montserrat")
	assert(fonts.DisplayName(custom) == custom)
	local names = {}
	for _, weight in fonts.Weights(source) do table.insert(names, fonts.WeightName(weight)) end
	assert(table.concat(names, ", ") == "Extra Light, Light, Regular, Semi Bold, Bold, Black")
	assert(#fonts.Weights(source, weights.Medium) == 7, "retain a weight outside the installed variants")
	local other = Font.new(custom, weights.Light, Enum.FontStyle.Italic)
	local changed = fonts.Apply(other, { Weight = weights.Bold })
	assert(changed.Family == custom and changed.Style == other.Style and changed.Bold)
	assert(fonts.Apply(changed, { Style = Enum.FontStyle.Normal }).Weight == weights.Bold)
	assert(fonts.Apply(other, { Family = source }).Weight == weights.Light)

	local colors = {
		Surface = Color3.fromRGB(25, 26, 31), Category = Color3.fromRGB(32, 34, 39),
		Grid = Color3.fromRGB(32, 34, 39), Outline = Color3.fromRGB(53, 55, 65),
		Text = Color3.fromRGB(188, 190, 200), ReadOnly = Color3.fromRGB(73, 77, 90),
	}
	local root = { Class = "TextLabel", Name = "FontFace", Tags = {}, ValueType = { Name = "Font" } }
	local Properties = {}
	-- Expanded rows
	local children = Properties.GetExpandedProps(root)
	local style, weight = children[1], children[2]
	assert(#children == 2 and style.SubName == ".Style" and weight.SubName == ".Weight")
	assert(style.FontRoot == root and weight.FontRoot == root)
	local object = { FontFace = Font.new(source) }
	local key = "TextLabel.FontFace"
	local auto = {}
	for _, sub in { "", ".Family", ".Weight", ".Bold", ".Style" } do auto[key .. sub] = object end
	local gui = {}
	for _, name in { "ValueFrame", "ValueBox", "ColorButton", "ColorPreview", "EnumArrow", "Checkbox",
		"RightButton", "RightButtonIcon", "SoundPreview" } do
		gui[name] = Instance.new("Frame")
	end
	local frame = gui.ValueFrame
	frame.Size = UDim2.fromOffset(182, 21)
	local row = { GuiElems = gui, BoundProperty = root }
	local inputProp, inputSelection
	local Explorer = { Selection = { List = { object } } }
	local autoUpdateObjs = auto
	local valueEditors
	Properties.GetPropVal = Apps.PropertyReader.Create({ TypeNames = {} }).Read
	Properties.Refresh = function(): () end
	-- Focus and open
	local function Commit(prop: any, change: any): ()
		assert(prop == row.BoundProperty)
		if prop.ValueType.Category == "Enum" then
			object[prop.Name] = change
		else
			object.FontFace = fonts.Apply(object.FontFace, change)
		end
	end
	local opts = {
		Entries = { row }, Colors = colors, Checkboxes = {}, AutoUpdateObjs = auto,
		GetInputProp = function(): any return inputProp end,
		SetInputProp = function(value: any): () inputProp = value end,
		CommitStyle = Commit, Commit = Commit, Refresh = function(): () end,
		ReadValue = Apps.PropertyReader.Create({ TypeNames = {} }).Read,
	}
	local render = Apps.PropertyValueCell.Create(opts)
	render(root, 1)
	assert(gui.ValueBox.Text == "Source Sans Pro" and not gui.RightButton.Visible and not gui.EnumArrow.Visible)
	valueEditors = Apps.PropertyValueEditors.Create(opts)
	Properties.SetInputProp(root, 1)
	assert(inputProp == root and not valueEditors.DropdownOpen(), "first click focuses the family text")
	render(root, 1)
	assert(gui.EnumArrow.Visible)
	local padding = gui.DropdownPadding
	assert(padding.Parent == gui.ValueBox and padding.PaddingLeft.Offset == 4 and padding.PaddingRight.Offset == 18)
	assert(gui.ValueBox.Size == UDim2.fromScale(1, 1) and gui.ValueBox.Position == UDim2.fromOffset(0, 0))
	row.BoundProperty = style
	render(style, 1)
	assert(not padding.Parent and gui.ValueBox.Position.X.Offset == 4, "recycled rows restore their normal text bounds")
	local buttons = gui.FontStyle.Frame
	assert(buttons.Visible and not gui.ValueBox.Visible and buttons.Italic.Position.X.Offset == 24)
	buttons.Bold.Activated:Fire()
	render(style, 1, true)
	buttons.Italic.Activated:Fire()
	render(style, 1, true)
	assert(object.FontFace.Bold and object.FontFace.Style == Enum.FontStyle.Italic)
	assert(buttons.Bold.BackgroundColor3 == colors.Text and buttons.Italic.BackgroundColor3 == colors.Text)
	style.Tags.ReadOnly = true
	render(style, 1)
	buttons.Bold.Activated:Fire()
	assert(object.FontFace.Bold, "read-only styles ignore clicks")
	style.Tags.ReadOnly = nil
	row.BoundProperty, inputProp = weight, nil
	render(weight, 1)
	assert(not buttons.Visible and gui.ValueBox.Text == "Bold" and not gui.EnumArrow.Visible)
	buttons.Italic.Activated:Fire()
	assert(object.FontFace.Style == Enum.FontStyle.Italic, "reused row ignores hidden style controls")
	auto[key] = nil
	render(root, 1)
	assert(gui.ValueBox.Text == "Source Sans Pro", "shared family stays visible when weight differs")
	auto[key .. ".Family"] = nil
	render(root, 1)
	assert(gui.ValueBox.Text == "")

	local menu = Apps.PropertyDropdown.Create(colors)
	opts.Factories = { Dropdown = function(): any return menu end }
	valueEditors.Destroy()
	local editors = Apps.PropertyValueEditors.Create(opts)
	valueEditors = editors
	auto[key .. ".Family"] = object
	Properties.SetInputProp(weight, 1)
	render(weight, 1)
	assert(not editors.DropdownOpen() and gui.EnumArrow.Visible, "the first click reveals the Weight arrow")
	Properties.SetInputProp(weight, 1)
	assert(editors.DropdownOpen(), "the second click opens Weight")
	local reveal = menu.Gui.Reveal
	local panel = reveal.PropertyDropdown
	assert(reveal.ClipsDescendants and panel.Position == UDim2.fromOffset(0, 0))
	assert(panel.AbsoluteSize.X == 182 and panel.AbsoluteSize.Y == 92)
	assert(not panel.AddMoreFonts.Visible and editors.DropdownOpen())
	local choices = panel.Choices:GetChildren()
	assert(#choices == 6 and choices[6].Text == "Black")
	choices[6].Activated:Fire()
	assert(not editors.DropdownOpen() and object.FontFace.Weight == weights.Heavy and object.FontFace.Style == Enum.FontStyle.Italic)
	row.BoundProperty = root
	Properties.SetInputProp(root, 1)
	assert(not editors.DropdownOpen())
	Properties.SetInputProp(root, 1)
	assert(editors.DropdownOpen(), "second click opens the family list")
	Properties.SetInputProp(root, 1)
	assert(not editors.DropdownOpen() and inputProp == root, "clicking the anchor closes the list and retains focus")
	Properties.SetInputProp(root, 1)
	assert(panel.AbsoluteSize.Y == 358 and panel.AddMoreFonts.Visible)
	assert(panel.Choices.CanvasPosition.Y == 208 and #panel.Choices:GetChildren() == 38)
	local first = panel.Choices:GetChildren()[1]
	assert(first.FontFace.Family == fonts.Families()[1].Path)
	local family = panel.Choices:GetChildren()[34]
	local selectedColor = family.BackgroundColor3
	assert(selectedColor ~= colors.Surface)
	first.MouseEnter:Fire()
	assert(first.BackgroundColor3 == colors.Outline and family.BackgroundColor3 == colors.Surface)
	first.MouseLeave:Fire()
	assert(first.BackgroundColor3 == colors.Surface and family.BackgroundColor3 == selectedColor)
	row.BoundProperty = weight
	first.Activated:Fire()
	assert(object.FontFace.Family == source and not editors.DropdownOpen(), "recycled target cancels the selection")
	row.BoundProperty, inputProp = root, root
	editors.ShowDropdown(root, 1, nil, source)
	service.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.Touch, Position = Vector2.new(900, 700) })
	assert(not editors.DropdownOpen() and not menu.Gui.Enabled)
	inputProp = root
	editors.ShowDropdown(root, 1, nil, source)
	panel.AddMoreFonts.Activated:Fire()
	assert(panel.FontAsset.Visible and service.UserInputService:GetFocusedTextBox() == panel.FontAsset)
	service.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Escape })
	assert(not editors.DropdownOpen() and not service.UserInputService:GetFocusedTextBox())
	inputProp = root
	editors.ShowDropdown(root, 1, nil, source)
	first.Activated:Fire()
	assert(object.FontFace.Family == first.FontFace.Family and object.FontFace.Weight == weights.Heavy)
	assert(object.FontFace.Style == Enum.FontStyle.Italic)
	local previous = rawget(Enum, "TextYAlignment")
	local top, center, bottom = { Name = "Top" }, { Name = "Center" }, { Name = "Bottom" }
	Enum.TextYAlignment = { GetEnumItems = function() return { top, bottom, center } end }
	local alignment = { Class = "TextLabel", Name = "TextYAlignment", Tags = {}, ValueType = { Name = "TextYAlignment", Category = "Enum" } }
	row.BoundProperty, object.TextYAlignment = alignment, center
	auto["TextLabel.TextYAlignment"] = object
	render(alignment, 1)
	assert(not gui.EnumArrow.Visible and gui.ValueBox.Text == "Center")
	Properties.SetInputProp(alignment, 1)
	render(alignment, 1)
	assert(inputProp == alignment and gui.EnumArrow.Visible and not editors.DropdownOpen())
	assert(gui.DropdownPadding == padding and padding.Parent == gui.ValueBox and gui.ValueBox.Size == UDim2.fromScale(1, 1),
		"the same button covers both the text and the selected arrow")
	Properties.SetInputProp(alignment, 1)
	assert(editors.DropdownOpen() and panel.AbsoluteSize.X == 182 and panel.AbsoluteSize.Y == 47)
	assert(not panel.AddMoreFonts.Visible and not panel:FindFirstChildOfClass("UICorner"))
	local rows = panel.Choices:GetChildren()
	assert(rows[1].Text == "Bottom" and rows[2].Text == "Center" and rows[3].Text == "Top" and not rows[4].Visible)
	assert(rows[2].BackgroundColor3 == colors.Outline and rows[2].Font == Enum.Font.SourceSans)
	assert(rows[1].Size.Y.Offset == 15 and rows[1].BackgroundColor3 == colors.Surface and not rows[1]:FindFirstChildOfClass("UICorner"))
	rows[1].MouseEnter:Fire()
	assert(rows[1].BackgroundColor3 == colors.Outline and rows[2].BackgroundColor3 == colors.Surface)
	rows[3].MouseEnter:Fire()
	rows[1].MouseLeave:Fire()
	assert(rows[1].BackgroundColor3 == colors.Surface and rows[3].BackgroundColor3 == colors.Outline)
	rows[3].MouseLeave:Fire()
	assert(rows[2].BackgroundColor3 == colors.Outline and rows[3].BackgroundColor3 == colors.Surface)
	assert(object.TextYAlignment == center, "moving the highlight never commits a value")
	service.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Down })
	assert(rows[2].BackgroundColor3 == colors.Surface and rows[3].BackgroundColor3 == colors.Outline)
	service.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Return })
	render(alignment, 1)
	assert(object.TextYAlignment == top and not gui.EnumArrow.Visible and not editors.DropdownOpen())
	auto["TextLabel.TextYAlignment"] = nil
	Properties.SetInputProp(alignment, 1)
	Properties.SetInputProp(alignment, 1)
	assert(rows[3].BackgroundColor3 == colors.Surface, "mixed values have no highlighted choice")
	rows[1].Activated:Fire()
	assert(object.TextYAlignment == bottom)
	alignment.Tags.ReadOnly = true
	Properties.SetInputProp(alignment, 1)
	render(alignment, 1)
	assert(not inputProp and not gui.EnumArrow.Visible and not editors.DropdownOpen())
	local tweens, slide = service.TweenService, nil
	service.TweenService = {
		Create = function(_, target, info, goal)
			assert(target == panel and info[1] == 0.15 and goal.Position == UDim2.fromOffset(0, 0))
			slide = {
				Start = target.Position,
				Play = function(self) self.Playing = true end,
				Cancel = function(self) self.Playing = false end,
			}
			return slide
		end,
	}
	local function Ignore(): () end
	menu:Show(frame, alignment.ValueType, center, nil, Ignore, Ignore)
	assert(slide.Playing and slide.Start.Y.Scale == -1 and reveal.AbsolutePosition.Y == 21)
	local opening = slide
	frame.Position = UDim2.fromOffset(0, 760)
	menu:Show(frame, root.ValueType, nil, source, Ignore, Ignore)
	assert(not opening.Playing and slide.Playing and slide.Start.Y.Scale == 1)
	assert(reveal.AbsolutePosition.Y + reveal.AbsoluteSize.Y == 760 and panel.AddMoreFonts.Visible)
	menu:Hide()
	assert(not slide.Playing and not menu.Gui.Enabled)
	service.TweenService = tweens
	print("PASS: dropdown slides from either edge, cancels on reopen and uses one moving highlight")
	Enum.TextYAlignment = previous
	print("PASS: shared square dropdown, two-click selection, current and mixed values, keyboard and read-only rows")
	editors.Destroy()
	Font, Enum.FontWeight = originalFont, originalWeights
	print("PASS: FontFace previews, supported weights, style controls, mixed edits, menus and row reuse")
end
