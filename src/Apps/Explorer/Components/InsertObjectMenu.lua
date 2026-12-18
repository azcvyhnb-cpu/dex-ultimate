--!strict

local Apps, Settings, RMD

------------------------------ Initialization ------------------------------

local function InitDeps(dependencies)
	Apps, Settings, RMD = dependencies.Apps, dependencies.Settings, dependencies.RMD
end

------------------------------ Module ------------------------------

local function Main()
	local InsertObjectMenu = {}

	function InsertObjectMenu.Create(options)
		local menu = Apps.ContextMenu.new()
		menu.SearchEnabled = true
		menu.MaxHeight = 400
		menu.Width = 280
		menu:ApplyTheme({
			ContentColor = Settings.Theme.Main2,
			OutlineColor = Settings.Theme.Outline1,
			DividerColor = Settings.Theme.Outline1,
			TextColor = Settings.Theme.Text,
			HighlightColor = Settings.Theme.ButtonHover,
		})

		local catalog, frequency = {}, {}
		local function insert(className: string): { Instance }
			local target = options.GetTarget() or options.GetSelection()[1]
			if not target or target.Del then return {} end
			local created = Apps.InsertionService.Insert(className, { target }, {
				DefaultProperties = options.DefaultProperties,
				GetName = options.GetName,
				Reveal = options.Reveal,
				Select = options.Select,
			})
			if #created > 0 then
				local parent = target.Obj.ClassName
				local counts = frequency[parent] or {}
				counts[className] = (counts[className] or 0) + 1
				frequency[parent] = counts
			end
			return created
		end

		local iconData = options.GetIconData()
		for _, entry in Apps.ReflectionService.GetCreatableClasses() do
			local class, category = entry[1], entry[2]
			local metadata = RMD.Classes[class.Name]
			local icon = metadata and tonumber(metadata.ExplorerImageIndex) or 0
			if iconData then icon = iconData.Icons[class.Name] or iconData.Icons.Placeholder end
			table.insert(catalog, {
				Name = class.Name,
				ClassName = class.Name,
				Category = category,
				Description = Apps.ReflectionService.GetSummary(class.Name),
				IconMap = options.ClassIcons,
				Icon = icon,
				OnClick = insert,
			})
		end

		local function Suggestions(parent: Instance): { string }
			if parent:IsA("BasePart") then
				return { "Attachment", "Decal", "Texture", "SurfaceGui", "PointLight", "ParticleEmitter", "WeldConstraint", "Sound", "Script" }
			elseif parent:IsA("GuiObject") or parent:IsA("LayerCollector") then
				return { "Frame", "TextLabel", "TextButton", "ImageLabel", "ImageButton", "ScrollingFrame", "TextBox", "UIListLayout", "UIPadding", "UICorner", "UIStroke", "LocalScript" }
			elseif parent:IsA("Attachment") then
				return { "ParticleEmitter", "PointLight", "Trail", "Beam", "Sound" }
			elseif parent:IsA("StarterGui") or parent:IsA("PlayerGui") then
				return { "ScreenGui", "LocalScript", "Folder" }
			elseif parent:IsA("ServerScriptService") then
				return { "Script", "ModuleScript", "Folder" }
			elseif parent:IsA("Model") or parent:IsA("Workspace") then
				return { "Part", "Model", "Folder", "MeshPart", "Script", "Configuration" }
			end
			return { "Folder", "ModuleScript", "Configuration" }
		end

		local function Populate(parent: Instance?): ()
			menu:Clear()
			local suggested = if parent then Suggestions(parent) else {}
			local counts = if parent then frequency[parent.ClassName] or {} else {}
			local frequent, recommended, remaining = {}, {}, {}
			for _, item in catalog do
				if counts[item.Name] then
					table.insert(frequent, item)
				elseif table.find(suggested, item.Name) then
					table.insert(recommended, item)
				else
					table.insert(remaining, item)
				end
			end
			table.sort(frequent, function(a: any, b: any): boolean
				if counts[a.Name] == counts[b.Name] then return a.Name < b.Name end
				return counts[a.Name] > counts[b.Name]
			end)
			local function Section(name: string, rows: { any }): ()
				if #rows == 0 then return end
				if #menu.Items == 0 then
					table.insert(menu.Items, { Divider = true, Text = name })
				else
					menu:AddDivider(name)
				end
				for _, row in rows do menu:Add(row) end
			end
			Section("Frequently Used", frequent)
			Section("Recommended", recommended)
			local lastCategory
			for _, item in remaining do
				if item.Category ~= lastCategory then
					menu:AddDivider(item.Category)
					lastCategory = item.Category
				end
				menu:Add(item)
			end
		end
		Populate(nil)
		local show = menu.Show
		function menu:Show(x: number?, y: number?): ()
			local target = options.GetTarget() or options.GetSelection()[1]
			Populate(target and target.Obj)
			show(self, x, y)
		end

		local hide = menu.Hide
		function menu:Hide()
			hide(self)
			options.OnClosed()
		end
		return menu
	end

	return InsertObjectMenu
end

return { InitDeps = InitDeps, Main = Main }
