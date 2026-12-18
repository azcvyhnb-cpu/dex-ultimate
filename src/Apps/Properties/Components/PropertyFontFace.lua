--!strict

local Lib, Services, Create

------------------------------ Initialization ------------------------------

local function InitDeps(deps: any): ()
	Lib, Services, Create = deps.Lib, deps.service, deps.createSimple
end

------------------------------ Types ------------------------------

type Family = {
	Path: string,
	Name: string,
	Weights: { number },
	TextSize: number,
}

------------------------------ Constants ------------------------------

local Prefix = "rbxasset://fonts/families/"
local WeightLabels = {
	ExtraLight = "Extra Light",
	SemiBold = "Semi Bold",
	ExtraBold = "Extra Bold",
	Heavy = "Black",
}

------------------------------ Module ------------------------------

local function CreateModule(): any
	local FontFace = {}
	local families: { Family } = {}
	local byPath: { [string]: Family } = {}
	local pending: { [string]: { (Family?) -> () } } = {}

	local function Register(path: string, name: string, weights: { number }, size: number): Family
		local family = { Path = path, Name = name, Weights = weights, TextSize = size }
		byPath[path] = family
		table.insert(families, family)
		return family
	end

	-- Match Studio's 12px family labels using Roblox's per-face line heights.
	local function Builtin(name: string, weights: { number }, size: number): ()
		Register(Prefix .. string.gsub(name, " ", "") .. ".json", name, weights, size)
	end
	Builtin("Accanthis ADF Std", { 400 }, 13)
	Builtin("Amatic SC", { 400, 700 }, 14)
	Builtin("Arimo", { 400, 500, 600, 700 }, 13)
	Builtin("Balthazar", { 400 }, 12)
	Builtin("Bangers", { 400 }, 12)
	Builtin("Builder Sans", { 100, 300, 400, 500, 600, 700, 800 }, 14)
	Builtin("Comic Neue Angular", { 400 }, 14)
	Builtin("Creepster", { 400 }, 15)
	Builtin("Denk One", { 400 }, 14)
	Builtin("Fondamento", { 400 }, 16)
	Builtin("Fredoka One", { 400 }, 16)
	Builtin("Grenze Gotisch", { 100, 200, 300, 400, 500, 600, 700, 800, 900 }, 18)
	Builtin("Guru", { 400 }, 13)
	Builtin("Highway Gothic", { 400 }, 13)
	Builtin("Inconsolata", { 200, 300, 400, 500, 600, 700, 800, 900 }, 12)
	Builtin("Indie Flower", { 400 }, 16)
	Builtin("Josefin Sans", { 100, 200, 300, 400, 500, 600, 700 }, 12)
	Builtin("Jura", { 300, 400, 500, 600, 700 }, 14)
	Builtin("Kalam", { 300, 400, 700 }, 18)
	Builtin("Luckiest Guy", { 400 }, 11)
	Builtin("Merriweather", { 300, 400, 700, 900 }, 15)
	Builtin("Michroma", { 400 }, 16)
	Builtin("Montserrat", { 100, 200, 300, 400, 500, 600, 700, 800, 900 }, 13)
	Builtin("Nunito", { 200, 300, 400, 600, 700, 800, 900 }, 16)
	Builtin("Oswald", { 200, 300, 400, 500, 600, 700 }, 16)
	Builtin("Patrick Hand", { 400 }, 16)
	Builtin("Permanent Marker", { 400 }, 17)
	Builtin("Press Start 2P", { 400 }, 12)
	Builtin("Roboto", { 100, 300, 400, 500, 700, 900 }, 13)
	Builtin("Roboto Condensed", { 300, 400, 700 }, 13)
	Builtin("Roboto Mono", { 100, 200, 300, 400, 500, 600, 700 }, 14)
	Builtin("Roman Antique", { 400 }, 12)
	Builtin("Sarpanch", { 400, 500, 600, 700, 800, 900 }, 16)
	Builtin("Source Sans Pro", { 200, 300, 400, 600, 700, 900 }, 14)
	Builtin("Special Elite", { 400 }, 11)
	Builtin("Titillium Web", { 200, 300, 400, 600, 700, 900 }, 18)
	Builtin("Ubuntu", { 300, 400, 500, 700 }, 13)
	Builtin("Zekton", { 400 }, 13)
	byPath[Prefix .. "Arial.json"] = byPath[Prefix .. "Arimo.json"]
	byPath[Prefix .. "GothamSSm.json"] = byPath[Prefix .. "Montserrat.json"]

	function FontFace.Families(): { Family }
		return families
	end

	function FontFace.Lookup(path: string): Family?
		return byPath[path]
	end

	function FontFace.DisplayName(path: string): string
		local family = byPath[path]
		return if family then family.Name else string.match(path, "([^/]+)%.json$") or path
	end

	function FontFace.Resolve(path: string, complete: (Family?) -> ()): ()
		if byPath[path] then
			complete(byPath[path])
			return
		end
		if pending[path] then
			table.insert(pending[path], complete)
			return
		end
		pending[path] = { complete }
		task.defer(function(): ()
			local ok, info = pcall(function(): any
				return Services.TextService:GetFamilyInfoAsync(path)
			end)
			local family
			if ok and info and info.Name and info.Faces and #info.Faces > 0 then
				local weights = {}
				for _, face in info.Faces do
					if not table.find(weights, face.Weight.Value) then
						table.insert(weights, face.Weight.Value)
					end
				end
				table.sort(weights)
				family = Register(path, info.Name, weights, 14)
				table.sort(families, function(a: Family, b: Family): boolean
					return string.lower(a.Name) < string.lower(b.Name)
				end)
			end
			local callbacks = pending[path]
			pending[path] = nil
			for _, callback in callbacks do
				callback(family)
			end
		end)
	end

	function FontFace.WeightName(weight: Enum.FontWeight): string
		return WeightLabels[weight.Name] or weight.Name
	end

	function FontFace.Weights(path: string, _current: Enum.FontWeight?): { Enum.FontWeight }
		local family = byPath[path]
		local choices = {}
		for _, weight in Enum.FontWeight:GetEnumItems() do
			if not family or weight == _current or table.find(family.Weights, weight.Value) then
				table.insert(choices, weight)
			end
		end
		return choices
	end

	function FontFace.Apply(font: Font, change: any): Font
		return Font.new(change.Family or font.Family, change.Weight or font.Weight, change.Style or font.Style)
	end

	function FontFace.Preview(gui: any, _font: Font?): ()
		local box = gui.ValueBox
		local font = _font
		gui.PreviewFamily = if font then font.Family else nil
		if not font then
			box.Font = Enum.Font.SourceSans
			box.TextSize = 14
			box.Text = ""
			return
		end
		local path = font.Family
		box.FontFace = font
		box.TextSize = if byPath[path] then byPath[path].TextSize else 14
		box.Text = FontFace.DisplayName(path)
		if not byPath[path] and gui.RequestedFamily ~= path then
			gui.RequestedFamily = path
			FontFace.Resolve(path, function(family: Family?): ()
				if family and gui.PreviewFamily == path and box.Parent then
					box.Text = family.Name
				end
			end)
		end
	end

	local function StyleButton(frame: Frame, bold: boolean, colors: any, commit: (any) -> ()): any
		local button = Create("TextButton", {
			Parent = frame,
			Name = if bold then "Bold" else "Italic",
			Position = UDim2.fromOffset(if bold then 0 else 24, 0),
			Size = UDim2.fromOffset(20, 20),
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSansItalic,
			Text = if bold then "B" else "I",
			TextSize = 14,
		})
		Lib.StudioCorner(button, 4)
		Lib.StudioTooltip(button, if bold then "Whether the text should be displayed emboldened."
			else "Whether the text should be displayed in an italicized font.")
		local selected, readOnly, hovered = false, false, false
		local function Paint(): ()
			button.BackgroundColor3 = if selected then colors.Text elseif hovered and not readOnly then colors.Outline else colors.Category
			button.TextColor3 = if readOnly then colors.ReadOnly elseif selected then colors.Surface else colors.Text
		end
		button.MouseEnter:Connect(function(): ()
			hovered = true
			Paint()
		end)
		button.MouseLeave:Connect(function(): ()
			hovered = false
			Paint()
		end)
		button.Activated:Connect(function(): ()
			if readOnly or not frame.Visible then return end
			if bold then
				commit({ Weight = if selected then Enum.FontWeight.Regular else Enum.FontWeight.Bold })
			else
				commit({ Style = if selected then Enum.FontStyle.Normal else Enum.FontStyle.Italic })
			end
		end)
		return function(active: boolean, disabled: boolean): ()
			selected, readOnly = active, disabled
			if not frame.Visible then hovered = false end
			Paint()
		end
	end

	function FontFace.CreateStyle(parent: Frame, colors: any, commit: (any) -> ()): any
		local frame = Create("Frame", {
			Name = "FontStyle", Parent = parent, BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, 0), Size = UDim2.fromOffset(44, 20),
		})
		return {
			Frame = frame,
			Bold = StyleButton(frame, true, colors, commit),
			Italic = StyleButton(frame, false, colors, commit),
		}
	end

	return table.freeze(FontFace)
end

return table.freeze({ InitDeps = InitDeps, Main = CreateModule })
