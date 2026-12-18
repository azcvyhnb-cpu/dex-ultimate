--!strict

local Query = require("../src/Apps/AssetManager/AssetQuery").Main()
local records = {}
for i = 1, 20000 do
	records[i] = {
		Key = tostring(i),
		Name = "Asset " .. tostring(i),
		URI = "rbxassetid://" .. i,
		Id = tostring(i),
		Kind = i % 2 == 0 and "Images" or "Sounds",
		Uses = { 1 },
	}
end
local function baseline(term, key, desc, category)
	local out = {}
	for _, r in ipairs(records) do
		if (category == "All" or r.Kind == category) and (r.Name .. " " .. r.URI):lower():find(term, 1, true) then
			out[#out + 1] = r
		end
	end
	table.sort(out, function(a, b)
		local av = key == "ID" and tonumber(a.Id) or key == "References" and #a.Uses or a.Name:lower()
		local bv = key == "ID" and tonumber(b.Id) or key == "References" and #b.Uses or b.Name:lower()
		if av == bv then
			return a.Key < b.Key
		end
		if desc then
			return av > bv
		end
		return av < bv
	end)
	return out
end
local index = Query.Create()
for _, key in ipairs({ "Name", "ID", "References" }) do
	for _, desc in ipairs({ false, true }) do
		for _, category in ipairs({ "All", "Images" }) do
			for _, term in ipairs({ "", "asset 1", "asset 12", "asset 123", "asset 1", "999", "" }) do
				local literal = if term == "" then "" else '"' .. term .. '"'
				local actual = index.Filter(records, category, literal, key, desc)
				local expected = baseline(term, key, desc, category)
				assert(#actual == #expected)
				for i, r in ipairs(expected) do
					assert(actual[i] == r, "ordering mismatch")
				end
			end
		end
	end
end
assert(index.Stats.Sorts == 6, "queries reuse all six orderings")
assert(index.Filter(records, "All", "", "Name", false, function()
	return false
end) == nil, "cancelled queries never publish")
local changed = table.clone(records)
changed[1] = { Key = "new", Name = "New", URI = "new", Id = "new", Kind = "Images", Uses = {} }
assert(index.Filter(changed, "All", "new", "Name", false)[1] == changed[1], "new scans invalidate cache")
do
	local samples = {}
	for index, name in { "Door", "Door Red", "Door Blue", "Red Door", "asset_id:1", "Red Door Blue" } do
		local id = tostring(index)
		samples[index] = {
			Name = name, Id = id, URI = "rbxassetid://" .. id, Key = id,
			Kind = if index == 1 then "Sounds" else "Images", Uses = {},
		}
	end
	local search = Query.Create()
	local function Check(term: string, expected: string, _category: string?): ()
		local category = _category or "All"
		local result = assert(search.Filter(samples, category, term, "ID", false))
		local ids = {}
		for i, record in result do ids[i] = record.Id end
		assert(table.concat(ids) == expected, term .. " returned " .. table.concat(ids))
	end
	Check("door red", "246")
	Check('"door red"', "2")
	Check('"red door" "door blue"', "6")
	Check('"asset_id:1"', "5")
	Check("asset_id:1", "1")
	Check("assetId=[1, 4]", "14")
	Check("1 4", "14")
	Check("asset_id:1", "", "Images")
	Check("door -blue", "124")
	Check("door exclude:[blue, red]", "1")
	Check("door RED?", "24613")
	Check("door OPTIONAL=red blue!", "62341")
	Check("door asset_id:3", "31246")
	Check("door red?", "2463", "Images")
	Check("door -red -blue", "1")
	Check("door blue", "36")
	Check("door blue?", "36124")
	Check("door", "12346")
	Check("doo", "12346")
	Check("DOOR", "12346")
	Check("asset_id:99", "")
	Check("door exclude:blue optional:red", "241")
	Check("rbxassetid://2", "2")
	Check("[", "")
	Check('"red door', "46")
	assert(search.Stats.Sorts == 1, "ranking does not sort the inventory again")
end

local terms = { "a", "as", "ass", "asse", "asset", "asset 1", "asset 12", "asset 123" }
local start = os.clock()
for _, term in ipairs(terms) do
	baseline(term, "Name", false, "All")
end
local before = os.clock() - start
local warm = Query.Create()
warm.Filter(records, "All", "", "Name", false)
start = os.clock()
for _, term in ipairs(terms) do
	warm.Filter(records, "All", term, "Name", false)
end
local after = os.clock() - start
print(
	string.format(
		"PASS: exact order/filter equivalence, invalidation and cancellation; 20k assets baseline %.1f ms, optimized warm %.1f ms (%.1fx)",
		before * 1000,
		after * 1000,
		before / after
	)
)
