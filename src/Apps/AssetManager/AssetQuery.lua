--!strict

type SearchTerms = {
	Required: {string},
	Excluded: {string},
	Optional: {string},
	IDs: {[string]: boolean},
}

local function ParseQuery(term: string, ids: {[string]: boolean}): SearchTerms?
	if not string.find(term, '[%s"?!:=]') and string.sub(term, 1, 1) ~= "-" and not ids[term] then
		return nil
	end
	local terms: SearchTerms = { Required = {}, Excluded = {}, Optional = {}, IDs = {} }
	local function Add(token: string): ()
		local tag, value = string.match(token, "^([%a_]+)[:=](.+)$")
		if tag == "exclude" or tag == "optional" or tag == "asset_id" or tag == "assetid" then
			local values = string.match(value, "^%[(.*)%]$") or value
			local idTag = tag == "asset_id" or tag == "assetid"
			if not idTag or not string.find(values, "[^%d,%s]") then
				for entry in string.gmatch(values, "[^,]+") do
					local word = string.match(entry, "^%s*(.-)%s*$")
					if not word or word == "" then continue end
					if idTag then
						terms.IDs[word] = true
					else
						table.insert(if tag == "exclude" then terms.Excluded else terms.Optional, word)
					end
				end
				return
			end
		end
		if #token > 1 and string.sub(token, 1, 1) == "-" then
			table.insert(terms.Excluded, string.sub(token, 2))
		elseif #token > 1 and string.find(token, "[!?]$") then
			table.insert(terms.Optional, string.sub(token, 1, -2))
		elseif ids[token] then
			terms.IDs[token] = true
		else
			table.insert(terms.Required, token)
		end
	end

	local start = string.find(term, "%S")
	while start do
		local stop
		if string.sub(term, start, start) == '"' then
			stop = string.find(term, '"', start + 1, true) or #term + 1
			if stop > start + 1 then table.insert(terms.Required, string.sub(term, start + 1, stop - 1)) end
		else
			stop = string.find(term, "%s", start) or #term + 1
			if string.find(string.sub(term, start, stop - 1), "^%a[%a_]*[:=]%[") then
				local close = string.find(term, "]", start, true)
				if close then stop = close + 1 end
			end
			Add(string.sub(term, start, stop - 1))
		end
		start = string.find(term, "%S", stop + 1)
	end
	return terms
end

local function Rank(terms: SearchTerms, search: string, _id: string?): number?
	for _, word in terms.Excluded do
		if string.find(search, word, 1, true) then return nil end
	end
	if _id and terms.IDs[_id] then return #terms.Optional + 2 end
	if #terms.Required == 0 and next(terms.IDs) then return nil end
	for _, word in terms.Required do
		if not string.find(search, word, 1, true) then return nil end
	end
	local score = 1
	for _, word in terms.Optional do
		if string.find(search, word, 1, true) then score += 1 end
	end
	return score
end

------------------------------ Module ------------------------------

local function Main()
	local Query = {}
	function Query.Create()
		local snapshot, prepared, orders = nil, {}, {}
		local previous
		local ids = {}
		local stats = { Sorts = 0, Candidates = 0, Normalizations = 0 }
		local query = { Stats = stats }
		function query.Filter(records, category, term, key, descending, checkpoint)
			if snapshot ~= records then
				local nextPrepared, nextIDs = table.create(#records), {}
				for i, r in records do
					if r.Id then nextIDs[r.Id] = true end
					nextPrepared[i] = {
						Record = r,
						Search = r.Search or (r.Name .. " " .. r.URI):lower(),
						Name = r.Name:lower(),
						ID = r.Id or r.URI,
						References = #r.Uses,
					}
					stats.Normalizations += 1
					if checkpoint and i % 256 == 0 and not checkpoint() then
						return nil
					end
				end
				snapshot, prepared, orders, previous, ids = records, nextPrepared, {}, nil, nextIDs
			end
			local orderKey = key .. (descending and ":desc" or ":asc")
			local ordered = orders[orderKey]
			if not ordered then
				ordered = table.clone(prepared)
				table.sort(ordered, function(a, b)
					local av, bv = a[key], b[key]
					if av == bv then
						return a.Record.Key < b.Record.Key
					end
					if key == "ID" then
						local aId, bId = a.Record.Id, b.Record.Id
						if (aId ~= nil) ~= (bId ~= nil) then
							return aId ~= nil
						end
						if aId and bId and #aId ~= #bId then
							if descending then
								return #aId > #bId
							end
							return #aId < #bId
						end
					end
					if descending then
						return av > bv
					end
					return av < bv
				end)
				orders[orderKey] = ordered
				stats.Sorts += 1
			end
			term = string.lower(term)
			local terms = ParseQuery(term, ids)
			local candidates = ordered
			if
				not terms and previous
				and previous.Category == category
				and previous.Order == orderKey
				and term:sub(1, #previous.Term) == previous.Term
			then
				candidates = previous.Rows
			end
			local rows, result = {}, {}
			local buckets = {}
			for i, item in candidates do
				stats.Candidates += 1
				local r = item.Record
				if category == "All" or r.Kind == category then
					if terms then
						local rank = Rank(terms, item.Search, r.Id)
						if rank then
							local bucket = buckets[rank]
							if not bucket then
								bucket = {}
								buckets[rank] = bucket
							end
							bucket[#bucket + 1] = r
						end
					elseif string.find(item.Search, term, 1, true) then
						rows[#rows + 1] = item
						result[#result + 1] = r
					end
				end
				if checkpoint and i % 256 == 0 and not checkpoint() then return nil end
			end
			if checkpoint and not checkpoint() then return nil end
			if terms then
				for rank = #terms.Optional + 2, 1, -1 do
					local bucket = buckets[rank]
					if bucket then table.move(bucket, 1, #bucket, #result + 1, result) end
				end
				previous = nil
			else
				previous = { Category = category, Order = orderKey, Term = term, Rows = rows }
			end
			return result
		end
		return query
	end
	return Query
end
return { Main = Main }
