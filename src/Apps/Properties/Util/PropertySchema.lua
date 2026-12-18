--!strict

local Exclusions: { [string]: { [string]: boolean } } = {
	BaseScript = { Disabled = true },
	Instance = { RobloxLocked = true, Sandboxed = true, SecurityCapabilities = true, SourceAssetId = true },
	Script = { Source = true },
	GuiObject = { BackgroundColor = true, BorderColor = true },
	MeshPart = { MeshId = true },
}

local function ValueType(info: any, fallback: any): any
	if type(info) ~= "table" then return fallback end
	if type(info.EnumType) == "string" and info.EnumType ~= "" then
		return { Name = info.EnumType, Category = "Enum" }
	end
	if type(info.InstanceType) == "string" and info.InstanceType ~= "" then
		return { Name = info.InstanceType, Category = "Class" }
	end
	local engine, scriptType = info.EngineType, info.ScriptType
	if engine == "UniqueId" then return { Name = "UniqueId", Category = "DataType" } end
	if scriptType == "boolean" then return { Name = "bool", Category = "Primitive" } end
	if scriptType == "number" then
		if engine == "float" or engine == "double" or engine == "int" or engine == "int64" then
			return { Name = engine, Category = "Primitive" }
		end
		return fallback or { Name = "double", Category = "Primitive" }
	end
	if scriptType == "Instance" then return fallback or { Name = "Instance", Category = "Class" } end
	if scriptType == "EnumItem" then return fallback end
	if scriptType == "string" then
		if engine == "ContentId" or engine == "ProtectedString" then
			return { Name = engine, Category = "DataType" }
		end
		return { Name = "string", Category = "Primitive" }
	end
	if type(scriptType) ~= "string" or scriptType == "" then return fallback end
	return { Name = scriptType, Category = "DataType" }
end

local function DeclaredProperties(services: any, name: string): { any }
	return services.ReflectionService:GetPropertiesOfClass(name, { ExcludeInherited = true })
end

local function ResolveProperties(services: any, classData: any): { any }
	local name, fallback = classData.Name, classData.Properties
	if not services or not name then return fallback end
	local ok, records = pcall(DeclaredProperties, services, name)
	if not ok or type(records) ~= "table" or #records == 0 then return fallback end

	local byName, seen, result = {}, {}, {}
	for _, item in fallback do
		byName[item.Name] = item
	end
	for _, record in records do
		if type(record) ~= "table" or type(record.Name) ~= "string" then continue end
		if record.Owner and record.Owner ~= name then continue end
		local key = record.Name
		if seen[key] then continue end
		local original = byName[key]
		local permits = record.Permits
		seen[key] = true
		if type(permits) ~= "table" then
			if original then table.insert(result, original) end
			continue
		end
		if not permits.Read then continue end
		local kind = ValueType(record.Type, original and original.ValueType)
		if not kind then continue end
		local display = if type(record.Display) == "table" then record.Display else nil
		local category = display and display.Category
		if type(category) == "string" then category = string.match(category, "^%s*(.-)%s*$") end
		local item: any = if original then table.clone(original) else { Name = key, Class = name }
		local tags = if original and original.Tags then table.clone(original.Tags) else {}
		tags.ReadOnly = not permits.Write
		if display then tags.Deprecated = not not display.DeprecationMessage end
		item.Tags = tags
		item.Reflected = display ~= nil
		item.ValueType = kind
		item.Category = if type(category) == "string" and category ~= "" then category else item.Category or "Other"
		table.insert(result, item)
	end
	if not next(seen) then return fallback end
	for _, item in fallback do
		if not seen[item.Name] and (item.Tags.Hidden or item.Tags.Deprecated) then
			table.insert(result, item)
		end
	end
	return result
end

local function Read(object: any, name: string): any
	return object[name]
end

local function Main()
	local PropertySchema = {}
	local extraClasses: { [string]: any } = {}

	function PropertySchema.ResolveClass(services: any, classes: any, name: string): any
		if classes[name] then return classes[name] end
		if extraClasses[name] ~= nil then return extraClasses[name] or nil end
		local ok, info = pcall(function()
			return services.ReflectionService:GetClass(name)
		end)
		if not ok or type(info) ~= "table" or info.Name ~= name then return nil end
		local class: any = { Name = name, Properties = {} }
		extraClasses[name] = false
		local parent = info.Superclass
		if type(parent) == "string" and parent ~= name then
			class.Superclass = PropertySchema.ResolveClass(services, classes, parent)
		end
		extraClasses[name] = class
		return class
	end

	function PropertySchema.GetReadableProperties(object: any, classData: any, ignoredProperties: any, services: any?): { any }
		local properties = ResolveProperties(services, classData)
		local result, names = {}, {}
		local exclusions = Exclusions[classData.Name]
		for _, property in properties do
			if property.Name:match("^%u") then
				names[string.lower(property.Name)] = property
			end
		end
		for _, property in properties do
			local canonical = names[string.lower(property.Name)]
			local isLegacyAlias = canonical ~= nil
				and canonical.Name ~= property.Name
				and canonical.ValueType.Name == property.ValueType.Name
			if not ignoredProperties[property.Name] and not isLegacyAlias and pcall(Read, object, property.Name) then
				local item = property
				if exclusions and exclusions[property.Name] and not property.Tags.Hidden then
					item = table.clone(property)
					item.Tags = table.clone(property.Tags)
					item.Tags.Hidden = true
				end
				table.insert(result, item)
			end
		end
		return result
	end

	return table.freeze(PropertySchema)
end

return table.freeze({ Main = Main })
