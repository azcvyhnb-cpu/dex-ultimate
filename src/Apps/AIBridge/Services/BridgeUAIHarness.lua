--!strict
------------------------------ Module ------------------------------
local function Main()
    local Harness = {}
    local MAX_DEPTH, MAX_VALUES, MAX_ERRORS = 32, 8192, 16

    local function codec(opts, name, text)
        if opts and type(opts[name]) == "function" then
            local ok, result = pcall(opts[name], text)
            if ok then return result end
        end
        local okService, service = pcall(function() return game:GetService("HttpService") end)
        if okService and service then
            local ok, result = pcall(function()
                if name == "decode" then return service:JSONDecode(text) end
                return service:JSONEncode(text)
            end)
            if ok then return result end
        end
        return nil
    end

    local function outsideStrings(text, fn)
        local out, quoted, escaped = {}, false, false
        for i = 1, #text do
            local c = text:sub(i, i)
            if quoted then
                out[i] = c
                if escaped then escaped = false elseif c == "\\" then escaped = true elseif c == '"' then quoted = false end
            elseif c == '"' then quoted = true; out[i] = c
            else out[i] = fn(c, i, text) or c end
        end
        return table.concat(out)
    end

    local function scanBalance(text)
        local stack, quoted, escaped = {}, false, false
        for i = 1, #text do
            local c = text:sub(i, i)
            if quoted then
                if escaped then escaped = false elseif c == "\\" then escaped = true elseif c == '"' then quoted = false end
            elseif c == '"' then quoted = true
            elseif c == "{" or c == "[" then stack[#stack + 1] = c
            elseif c == "}" or c == "]" then
                local top = stack[#stack]
                if (c == "}" and top == "{") or (c == "]" and top == "[") then table.remove(stack) end
            end
        end
        return stack, quoted
    end

    function Harness.RepairJson(raw: string, opts: any): (any, string?)
        opts = opts or {}
        local text = tostring(raw):gsub("^%s+", ""):gsub("%s+$", "")
        text = text:gsub("^```[%w_-]*%s*", ""):gsub("%s*```$", "")
        text = outsideStrings(text, function(c, i, source)
            if c == "," and source:sub(i + 1):match("^%s*[}%]]") then return "" end
            return c
        end)
        text = outsideStrings(text, function(c, i, source)
            for _, pair in ipairs({ {"None", "null"}, {"True", "true"}, {"False", "false"} }) do
                local word, a, b = pair[1], i, i + #pair[1] - 1
                if source:sub(a, b) == word and not source:sub(a - 1, a - 1):match("[%w_]") and not source:sub(b + 1, b + 1):match("[%w_]") then
                    return word == "None" and "null" or word == "True" and "true" or "false"
                end
            end
            return c
        end)
        local value = codec(opts, "decode", text)
        if value ~= nil then return value, nil end
        if opts.allowTruncated ~= false then
            local stack, quoted = scanBalance(text)
            if quoted then text = text .. '"' end
            local close = ""
            for i = #stack, 1, -1 do close = close .. (stack[i] == "{" and "}" or "]") end
            value = codec(opts, "decode", text .. close)
            if value == nil then
                local shortened = text:gsub("[, ]*[%w_\"']+%s*:%s*[^,}]*$", "")
                local s = scanBalance(shortened)
                local ending = ""
                for i = #s, 1, -1 do ending = ending .. (s[i] == "{" and "}" or "]") end
                value = codec(opts, "decode", shortened .. ending)
            end
            if value ~= nil then return value, nil end
        end
        return nil, "invalid JSON"
    end

    local function kind(v)
        if type(v) == "table" then return next(v) == nil and "array" or "object" end
        if type(v) == "number" and v % 1 == 0 then return "integer" end
        return type(v)
    end
    local function clone(v)
        if type(v) ~= "table" then return v end
        local out = {}; for k, x in pairs(v) do out[k] = clone(x) end; return out
    end

    function Harness.Validate(schema: any, value: any): (any, {string}, {string})
        local errors, coercions, count = {}, {}, 0
        local function err(path, message) if #errors < MAX_ERRORS then errors[#errors + 1] = path .. ": " .. message end end
        local function visit(s, v, path, depth)
            count += 1
            if depth > MAX_DEPTH or count > MAX_VALUES then err(path, "validation limit exceeded"); return v end
            local expected = s and s.type
            if type(expected) == "table" then
                local matched = false
                for _, t in ipairs(expected) do if kind(v) == t or (t == "number" and kind(v) == "integer") then matched = true end end
                if not matched then err(path, "type mismatch"); return v end
            elseif expected then
                local actual = kind(v)
                local ok = actual == expected or (expected == "number" and actual == "integer")
                if not ok then
                    local converted
                    if expected == "number" or expected == "integer" then
                        if type(v) == "string" and v:match("^%-?%d+%.?%d*$") then converted = tonumber(v) end
                    elseif expected == "string" and (type(v) == "number" or type(v) == "boolean") then converted = tostring(v)
                    elseif expected == "boolean" then
                        if v == "true" or v == 1 then converted = true elseif v == "false" or v == 0 then converted = false end
                    elseif expected == "array" and type(v) ~= "table" then converted = {v}
                    elseif expected == "object" and type(v) == "table" and next(v) == nil then converted = {} end
                    if converted ~= nil then v = converted; coercions[#coercions + 1] = path .. " coerced to " .. expected
                    else err(path, "expected " .. tostring(expected)); return v end
                end
            end
            if s and s.enum then local found = false; for _, x in ipairs(s.enum) do if x == v then found = true end end; if not found then err(path, "not in enum") end end
            if type(v) == "number" and s then
                if s.minimum and v < s.minimum then err(path, "below minimum") end
                if s.maximum and v > s.maximum then err(path, "above maximum") end
            elseif type(v) == "string" and s then
                if s.minLength and #v < s.minLength then err(path, "too short") end
                if s.maxLength and #v > s.maxLength then err(path, "too long") end
            elseif type(v) == "table" and s then
                local n = #v
                if s.minItems and n < s.minItems then err(path, "too few items") end
                if s.maxItems and n > s.maxItems then err(path, "too many items") end
                if s.items then for i, x in ipairs(v) do v[i] = visit(s.items, x, path .. "[" .. i .. "]", depth + 1) end end
                if s.properties then
                    for _, key in ipairs(s.required or {}) do if v[key] == nil then err(path .. "." .. key, "required") end end
                    for key, sub in pairs(s.properties) do if v[key] ~= nil then v[key] = visit(sub, v[key], path .. "." .. key, depth + 1) end end
                end
            end
            return v
        end
        return visit(schema or {}, clone(value), "$", 0), errors, coercions
    end

    function Harness.EstimateTokens(text: string): number
        local bytes, multibyte = #text, 0
        for i = 1, #text do local b = string.byte(text, i); if b >= 128 then multibyte += 1 end end
        return math.ceil((bytes + multibyte * 1.5) / 4)
    end

    function Harness.RepairToolPairing(messages: {any}): ({any}, number, number)
        local out, pending, dropped, added = {}, {}, 0, 0
        for _, msg in ipairs(messages) do
            if msg.role == "tool" then
                local id = msg.toolCallId or msg.tool_call_id or msg.id
                if id and pending[id] then pending[id] = nil; out[#out + 1] = msg else dropped += 1 end
            else
                if msg.role == "assistant" then
                    local calls = msg.toolCalls or msg.tool_calls
                    if type(calls) == "table" then for _, call in ipairs(calls) do local id = call.id or (call["function"] and call["function"].id); if id then pending[id] = true end end end
                end
                out[#out + 1] = msg
            end
        end
        for id in pairs(pending) do out[#out + 1] = {role = "tool", toolCallId = id, content = "Error: tool result missing"}; added += 1 end
        return out, dropped, added
    end

    function Harness.CompactContext(messages: {any}, tokenBudget: number, keepRecentBlocks: number?): ({any}, string?, number)
        local out, summary, blocks = {}, {}, {}
        for _, m in ipairs(messages) do
            if m.role == "user" then blocks[#blocks + 1] = {m} elseif #blocks > 0 then blocks[#blocks][#blocks[#blocks] + 1] = m else blocks[#blocks + 1] = {m} end
        end
        local keep = math.max(0, keepRecentBlocks or 3)
        local cut = math.max(0, #blocks - keep)
        for i, block in ipairs(blocks) do
            if i <= cut then for _, m in ipairs(block) do summary[#summary + 1] = tostring(m.role) .. ": " .. tostring(m.content or "[tool exchange]") end
            else for _, m in ipairs(block) do out[#out + 1] = m end end
        end
        local note = #summary > 0 and table.concat(summary, "\n") or nil
        local used = 0; for _, m in ipairs(out) do used += Harness.EstimateTokens(tostring(m.content or "")) end
        while #out > 1 and used > tokenBudget do local removed = table.remove(out, 1); used -= Harness.EstimateTokens(tostring(removed.content or "")); note = (note or "") .. "\n" .. tostring(removed.content or "") end
        return out, note, used
    end

    function Harness.DescribeSchema(schema: any): string
        if type(schema) ~= "table" then return tostring(schema) end
        local parts = {"type=" .. tostring(schema.type or "any")}
        if schema.enum then parts[#parts + 1] = "enum=" .. table.concat(schema.enum, ",") end
        if schema.minimum then parts[#parts + 1] = "min=" .. tostring(schema.minimum) end
        if schema.maximum then parts[#parts + 1] = "max=" .. tostring(schema.maximum) end
        if schema.required then parts[#parts + 1] = "required=" .. table.concat(schema.required, ",") end
        return table.concat(parts, " ")
    end
    return Harness
end
return { Main = Main }
