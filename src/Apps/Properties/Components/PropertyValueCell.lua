--!strict

local Main, Lib, Settings, Apps

------------------------------ Initialization ------------------------------

local function InitDeps(dependencies)
	Main, Lib, Settings, Apps = dependencies.Main, dependencies.Lib, dependencies.Settings, dependencies.Apps
end
------------------------------ Module ------------------------------

local function CreateModule()
	local PropertyValueCell = {}
	function PropertyValueCell.PreviewText(text)
		if type(text) ~= "string" then
			return text
		end
		local preview = text:sub(1, 2048)
		local _, invalid = utf8.len(preview)
		if invalid then
			preview = preview:sub(1, invalid - 1)
		end
		preview = preview:gsub("[\r\n\t]+", " ")
		return preview .. (#text > 2048 and "…" or "")
	end
	function PropertyValueCell.Create(options)
		local propEntries = options.Entries
		local checkboxes = assert(options.Checkboxes, "PropertyValueCell requires checkbox controllers")
		local autoUpdateObjs = options.AutoUpdateObjs
		local Colors = options.Colors
		local function ConfigureCell(prop: any, entryIndex: number, guiElems: any, gName: string): ()
			local inputProp = options.GetInputProp()
			local typeData = prop.ValueType
			local typeName = typeData.Name
			local tags = prop.Tags
			local valueFrame = guiElems.ValueFrame
			local valueBox = guiElems.ValueBox
			valueFrame.ClipsDescendants = true
			valueBox.TextWrapped = false
			valueBox.TextTruncate = Enum.TextTruncate.AtEnd
			local colorButton = guiElems.ColorButton
			local colorPreview = guiElems.ColorPreview
			local enumArrow = guiElems.EnumArrow
			local checkbox = guiElems.Checkbox
			local rightButton = guiElems.RightButton
			local soundPreview = guiElems.SoundPreview

			local inputFullName = inputProp and (inputProp.Class .. "." .. inputProp.Name .. (inputProp.SubName or ""))

			local offset = 4
			local endOffset = 6
			local dropdown = Apps.PropertyDropdown.Supports(prop)

			if typeName == "Color3" or typeName == "BrickColor" or typeName == "ColorSequence" then
				colorButton.Visible = true
				enumArrow.Visible = false
				colorPreview.BorderColor3 = (typeName == "ColorSequence" and Color3.new(1, 1, 1) or Color3.new(0, 0, 0))
				offset = 22
				endOffset = 24 + (typeName == "ColorSequence" and 20 or 0)
			elseif dropdown then
				colorButton.Visible = false
				enumArrow.Visible = inputProp == prop and not tags.ReadOnly and not prop.MultiType
				local padding = guiElems.DropdownPadding
				if not padding then
					padding = Instance.new("UIPadding")
					padding.PaddingLeft = UDim.new(0, 4)
					guiElems.DropdownPadding = padding
				end
				padding.PaddingRight = UDim.new(0, if enumArrow.Visible then 18 else 2)
				padding.Parent = valueBox
				offset, endOffset = 0, 0
			elseif (gName == inputFullName and typeData.Category == "Class") or typeName == "NumberSequence" then
				colorButton.Visible = false
				enumArrow.Visible = false
				endOffset = 26
			else
				colorButton.Visible = false
				enumArrow.Visible = false
			end

			if not dropdown and guiElems.DropdownPadding then guiElems.DropdownPadding.Parent = nil end
			valueBox.Position = UDim2.new(0, offset, 0, 0)
			valueBox.Size = UDim2.new(1, -endOffset, 1, 0)

			local pickingObject = inputFullName == gName and typeData.Category == "Class"
			local sequence = typeName == "NumberSequence" or typeName == "ColorSequence"
			local native = guiElems.RightButtonNative
			if not native or native.Parent ~= rightButton then
				native = rightButton:FindFirstChild("Native")
				if native and not native:IsA("ImageLabel") then
					native:Destroy()
					native = nil
				end
				if not native then
					native = Instance.new("ImageLabel")
					native.Name = "Native"
					native.BackgroundTransparency = 1
					native.Visible = false
					native.AnchorPoint = Vector2.new(0.5, 0.5)
					native.Position = UDim2.fromScale(0.5, 0.5)
					native.Size = UDim2.fromOffset(16, 16)
					native.ScaleType = Enum.ScaleType.Fit
					native.Image = Main.GetStudioAsset and Main.GetStudioAsset("explorer/options") or ""
					native.ImageColor3 = Settings.Theme.Text
					native.ZIndex = rightButton.ZIndex + 1
					native.Parent = rightButton
				end
				guiElems.RightButtonNative = native
			end
			local ellipsis = sequence and not pickingObject
			local hasImage = type(native.Image) == "string" and native.Image ~= ""
			native.Visible = ellipsis and hasImage
			guiElems.RightButtonIcon.Visible = pickingObject
			rightButton.Text = ellipsis and not hasImage and "…" or ""
			if pickingObject then
				Main.MiscIcons:DisplayByKey(guiElems.RightButtonIcon, "Delete")
				rightButton.Visible = true
			elseif sequence then
				rightButton.Visible = true
			else
				rightButton.Visible = false
			end

			local isCheckbox = typeName == "bool" or typeName == "PhysicalProperties"
			checkbox.Visible = isCheckbox
			soundPreview.Visible = typeName == "SoundPlayer"
			local styleRow = prop.FontRoot and typeName == "FontStyle"
			if guiElems.FontStyle and not styleRow then guiElems.FontStyle.Frame.Visible = false end
			if typeName ~= "Font" then guiElems.PreviewFamily = nil end
			valueBox.Visible = not isCheckbox and typeName ~= "SoundPlayer" and not styleRow
			if isCheckbox then
				checkboxes[entryIndex].Disabled = tags.ReadOnly
			elseif typeName ~= "SoundPlayer" then
				valueBox.TextColor3 = tags.ReadOnly and Colors.ReadOnly or Colors.Text
			end
		end

		local function RenderValue(prop: any, entryIndex: number, valueOnly: boolean?): ()
			local gName = prop.Class .. "." .. prop.Name .. (prop.SubName or "")
			local guiElems = propEntries[entryIndex].GuiElems
			if not valueOnly then
				ConfigureCell(prop, entryIndex, guiElems, gName)
			end
			local typeName = prop.ValueType.Name
			if typeName == "SoundPlayer" then return end
			local propObj = autoUpdateObjs[gName]
			local propVal = options.ReadValue(prop, propObj)
			if typeName == "Font" and prop.ValueType.Category ~= "Enum" and not prop.MultiType then
				if not propVal then
					local shared = options.ReadValue(prop, autoUpdateObjs[gName .. ".Family"])
					if shared then propVal = Font.new(shared.Family) end
				end
				Apps.PropertyFontFace.Preview(guiElems, propVal)
				return
			elseif prop.FontRoot and typeName == "FontStyle" then
				local style = guiElems.FontStyle
				if not style then
					style = Apps.PropertyFontFace.CreateStyle(guiElems.ValueFrame, Colors, function(change: any): ()
						local entry = propEntries[entryIndex]
						local bound = entry and entry.BoundProperty
						if entry and entry.GuiElems == guiElems and bound and bound.FontRoot and bound.SubName == ".Style" then
							options.CommitStyle(bound, change)
						end
					end)
					guiElems.FontStyle = style
				end
				local key = prop.Class .. "." .. prop.Name .. ".Bold"
				local font = options.ReadValue(prop.FontRoot, autoUpdateObjs[key])
				local disabled = prop.Tags.ReadOnly == true
				style.Bold(font ~= nil and font.Bold, disabled)
				style.Italic(propVal == Enum.FontStyle.Italic, disabled)
				style.Frame.Visible = true
				return
			elseif prop.FontRoot and typeName == "FontWeight" then
				guiElems.ValueBox.Text = if propVal then Apps.PropertyFontFace.WeightName(propVal) else ""
				return
			end
			if typeName == "bool" or typeName == "PhysicalProperties" then
				if typeName == "PhysicalProperties" and propObj then
					checkboxes[entryIndex]:SetState(propVal and true or false)
				else
					checkboxes[entryIndex]:SetState(propVal)
				end
				return
			end
			if typeName == "Color3" or typeName == "BrickColor" or typeName == "ColorSequence" then
				if propVal then
					guiElems.Gradient.Color = (typeName == "Color3" and ColorSequence.new(propVal))
						or (typeName == "BrickColor" and ColorSequence.new(propVal.Color))
						or propVal
				else
					guiElems.Gradient.Color = ColorSequence.new(Color3.new(1, 1, 1))
				end
			end

			local text = ""
			if propVal ~= nil then
				if typeName == "Color3" then
					text = "[" .. Lib.ColorToBytes(propVal) .. "]"
				elseif prop.ValueType.Category == "Enum" then
					text = propVal.Name
				elseif options.RoundableTypes[typeName] and Settings.Properties.NumberRounding then
					local format = "%." .. Settings.Properties.NumberRounding .. "f"
					text = options.FormatValue(prop, propVal):gsub("-?%d+%.%d+", function(num: string): string
						return tostring(tonumber(format:format(num)))
					end)
				else
					text = PropertyValueCell.PreviewText(options.FormatValue(prop, propVal))
				end
			end
			if guiElems.ValueBox.Text ~= text then
				guiElems.ValueBox.Text = text
			end
		end

		return RenderValue
	end
	return PropertyValueCell
end
return { InitDeps = InitDeps, Main = CreateModule }
