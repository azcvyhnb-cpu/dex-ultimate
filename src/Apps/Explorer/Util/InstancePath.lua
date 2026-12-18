--!strict

local Lib, API, Settings, LocalPlayer

local ReservedWords = table.freeze({
	["and"] = true,
	["break"] = true,
	["do"] = true,
	["else"] = true,
	["elseif"] = true,
	["end"] = true,
	["false"] = true,
	["for"] = true,
	["function"] = true,
	["if"] = true,
	["in"] = true,
	["local"] = true,
	["nil"] = true,
	["not"] = true,
	["or"] = true,
	["repeat"] = true,
	["return"] = true,
	["then"] = true,
	["true"] = true,
	["until"] = true,
	["while"] = true,
})

local function ReadMember(object: Instance, name: string): any
	return (object :: any)[name]
end

------------------------------ Initialization ------------------------------

local function InitDeps(dependencies)
	Lib, API, Settings, LocalPlayer = dependencies.Lib, dependencies.API, dependencies.Settings, dependencies.plr
end
------------------------------ Module ------------------------------

local function Main()
	local InstancePath = {}
	InstancePath.Build = function(obj: Instance, _useShortcuts: boolean?): string
		local ffc = game.FindFirstChild
		local getCh = game.GetChildren
		local path = ""
		local curObj: Instance? = obj
		local match = string.match
		local tableFind = table.find
		local useGetCh = Settings.Explorer.CopyPathUseGetChildren
		local formatLuaString = Lib.FormatLuaString

		while curObj do
			if _useShortcuts and curObj == workspace then
				path = "workspace" .. path
				break
			end
			if curObj == game then
				path = "game" .. path
				break
			end

			local className = curObj.ClassName
			local curName = curObj.Name
			local indexName
			if not ReservedWords[curName] and match(curName, "^[%a_][%w_]*$") then
				indexName = "." .. curName
			else
				local cleanName = formatLuaString(curName)
				indexName = '["' .. cleanName .. '"]'
			end

			local parObj = curObj.Parent
			if parObj then
				local fc = ffc(parObj, curName)
				local fcInd = useGetCh and fc ~= curObj and tableFind(getCh(parObj), curObj)
				if _useShortcuts and curObj == LocalPlayer and parObj.ClassName == "Players" then
					indexName = ".LocalPlayer"
				elseif fcInd then
					indexName = ":GetChildren()[" .. fcInd .. "]"
				elseif parObj == game and API.Classes[className] and API.Classes[className].Tags.Service then
					indexName = ':GetService("' .. className .. '")'
				else
					local ok, value = pcall(ReadMember, parObj, curName)
					if not ok or value ~= fc or not fc then
						indexName = ':FindFirstChild("' .. formatLuaString(curName) .. '")'
					end
				end
			elseif parObj == nil then
				local getnil =
					"local getNil = function(name, class) for _, v in next, getnilinstances() do if v.ClassName == class and v.Name == name then return v end end end"
				local gotnil = '\n\ngetNil("%s", "%s")'
				indexName = getnil .. gotnil:format(curObj.Name, className)
			end

			path = indexName .. path
			curObj = parObj
		end

		return path
	end

	return InstancePath
end
return { InitDeps = InitDeps, Main = Main }
