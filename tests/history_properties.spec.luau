--!strict

local H = Apps.History
H.Entries = {}
H.Index = 0
local a = Instance.new("Part", workspace)
a.Name = "HistoryA"
a.Anchored = false
a.Position = Vector3.new(1, 2, 3)
local b = Instance.new("Part", workspace)
b.Name = "HistoryB"
b.Anchored = true
b.Position = Vector3.new(4, 5, 6)
Explorer.SyncHistoryObject(a)
Explorer.SyncHistoryObject(b)
Explorer.Selection:SetTable({ nodes[a], nodes[b] })
Properties.SetProp({ Name = "Anchored", Class = "BasePart", ValueType = { Name = "bool" } }, false)
assert(not a.Anchored and not b.Anchored and #H.Entries == 1, "multi-property change grouped, no-op target omitted")
assert(H.Undo() and not a.Anchored and b.Anchored, "each object's distinct prior property restored")
assert(H.Redo() and not b.Anchored, "property redo")
Properties.SetProp({
	Name = "Position",
	Class = "BasePart",
	SubName = ".X",
	ValueType = { Name = "float" },
	RootType = {
		Name = "Vector3",
	},
}, 20)
assert(a.Position.X == 20 and b.Position.X == 20)
assert(
	H.Undo() and a.Position.X == 1 and b.Position.X == 4 and b.Position.Y == 5,
	"component undo restores complete per-object vectors"
)
local attr = {
	IsAttribute = true,
	Name = "ATTR_Enabled",
	AttributeName = "Enabled",
	Class = "Instance",
	ValueType = {
		Name = "bool",
	},
}
Properties.SetProp(attr, false)
assert(a:GetAttribute("Enabled") == false and b:GetAttribute("Enabled") == false)
assert(
	H.Undo() and a:GetAttribute("Enabled") == nil and b:GetAttribute("Enabled") == nil,
	"undo added attributes removes them"
)
H.Redo()
local renamed = {
	IsAttribute = true,
	Name = "ATTR_Visible",
	AttributeName = "Visible",
	Class = "Instance",
	ValueType = {
		Name = "bool",
	},
}
Properties.SetProp(renamed, true, true, attr)
assert(a:GetAttribute("Enabled") == nil and a:GetAttribute("Visible") == false)
assert(
	H.Undo() and a:GetAttribute("Enabled") == false and a:GetAttribute("Visible") == nil,
	"undo actual attribute rename"
)
H.Redo()
Properties.SetProp(renamed, nil, true)
assert(a:GetAttribute("Visible") == nil)
assert(H.Undo() and a:GetAttribute("Visible") == false, "undo actual attribute deletion restores false")
assert(H.Redo() and a:GetAttribute("Visible") == nil, "redo attribute deletion")

do
	local fields = { "Density", "Friction", "Elasticity", "FrictionWeight", "ElasticityWeight", "AcousticAbsorption" }
	local function Create(...: number): { [string]: number }
		local result = {}
		for i, v in { ... } do result[fields[i]] = v end
		return result
	end
	local previous = PhysicalProperties
	PhysicalProperties = { new = Create }
	Properties.SupportsAcoustics = true
	for _, object in { a, b } do
		object.CustomPhysicalProperties = Create(1, 0.4, 0.25, 1, 1, if object == a then 0.75 else 0)
	end
	for _, key in fields do
		local before = a.CustomPhysicalProperties
		Properties.SetProp({ Name = "CustomPhysicalProperties", Class = "BasePart", SubName = "." .. key,
			RootType = { Name = "PhysicalProperties" }, ValueType = { Name = "float" } }, 0.8)
		assert(a.CustomPhysicalProperties[key] == 0.8)
		if key ~= "AcousticAbsorption" then
			assert(a.CustomPhysicalProperties.AcousticAbsorption == 0.75 and b.CustomPhysicalProperties.AcousticAbsorption == 0)
		end
		assert(H.Undo() and a.CustomPhysicalProperties == before)
	end
	PhysicalProperties = previous
	local original = methods.SetAttribute
	local selected = Explorer.Selection.List
	local index = H.Index
	for _, rename in { false, true } do
		a:SetAttribute("Enabled", false)
		b:SetAttribute("Enabled", true)
		methods.SetAttribute = function(self: any, key: string, value: any): ()
			if self == b and key == (if rename then "Enabled" else "Visible") then error("rejected") end
			original(self, key, value)
		end
		local ok, result = pcall(Properties.SetProp, renamed, true, true, if rename then attr else nil)
		methods.SetAttribute = original
		assert(not ok and string.find(result, b.Name, 1, true))
		assert(H.Index == index and Explorer.Selection.List == selected)
		assert(a:GetAttribute("Enabled") == false and b:GetAttribute("Enabled") == true)
		assert(a:GetAttribute("Visible") == nil and b:GetAttribute("Visible") == nil)
	end
end
b:SetAttribute("Mixed", "second value")
a:SetAttribute("Mixed", false)
local untouched = Instance.new("Part", workspace)
Explorer.SyncHistoryObject(untouched)
Explorer.Selection:SetTable({ nodes[a], nodes[b], nodes[untouched] })
local mixed = {
	IsAttribute = true,
	Name = "ATTR_Mixed",
	AttributeName = "Mixed",
	Class = "Instance",
	MultiType = true,
	ValueType = { Name = "string" },
}
local newMixed = table.clone(mixed)
newMixed.Name = "ATTR_NewMixed"
newMixed.AttributeName = "NewMixed"
Properties.SetProp(newMixed, "", true, mixed)
assert(a:GetAttribute("Mixed") == nil and a:GetAttribute("NewMixed") == false)
assert(b:GetAttribute("Mixed") == nil and b:GetAttribute("NewMixed") == "second value")
assert(untouched:GetAttribute("NewMixed") == nil, "renaming does not create attributes on unrelated selected objects")
assert(H.Undo() and a:GetAttribute("Mixed") == false and b:GetAttribute("Mixed") == "second value")
assert(a:GetAttribute("NewMixed") == nil and b:GetAttribute("NewMixed") == nil)
untouched:Destroy()
Explorer.SyncHistoryObject(untouched)
Explorer.Selection:SetTable({ nodes[a], nodes[b] })
print(
	"PASS: actual Properties writes undo/redo multi-object values, vector components, attribute creation, mixed-type rename, deletion and false values"
)
