-- Dex Ultimate: Token-Safe Luau Formatter (Beautify & Minify)
-- Powered by NewDex Luau/Lexer.luau + Luau/Format.luau (preserves all strings & comments)

local plugin = ...
local Format = (function()
--[[
	Beautify and Minify for the Script Editor. Both work on the Lexer's tokens and never change one, other
	than Minify's names for locals, so strings and comments are never changed inside. Both refuse code with
	an unfinished string or comment, as where it ends can't be known.

	Beautify lays the code out again from its tokens, whatever its lines were: a statement per line,
	indented by its blocks, with spaces around operators and after commas. Tables that are long, hold
	functions or comments or were written over several lines get an entry per line. Comments stay, and so does one blank line where there
	were blank lines. So minified code comes back readable.
	Minify takes out comments, puts the code on one line with a space between tokens only where they
	would otherwise run together, and gives locals the shortest names free where they're used.

	Both understand Luau: type annotations and aliases (left as they are), if-expressions, compound
	assignment, continue and interpolated strings.
]]

local Lexer = (function()
--[[
	Tokens are { Kind, Text, Start, Finish, Line, Column, Unfinished? }
	Kind is Name, Keyword, Number, String, Comment or Symbol

	Interpolated strings are split at their braces. OpensExpression is set on parts that end with {
]]

local Lexer = {}

--- Words that can't be used as names. continue is contextual in Luau, but is treated as one.
Lexer.Keywords = {}
for word in
	string.gmatch(
		"and break continue do else elseif end false for function if in local nil not or repeat return then true until while",
		"%a+"
	)
do
	Lexer.Keywords[word] = true
end

-- Symbols of more than one character, by length
local SYMBOLS = { [2] = {}, [3] = {} }
for _, symbol in { "...", "..=", "//=", "..", "==", "~=", "<=", ">=", "+=", "-=", "*=", "/=", "%=", "^=", "//", "->", "::", "!=", "&&", "||" } do
	SYMBOLS[#symbol][symbol] = true
end

--- Splits code into tokens, comments included. Whitespace isn't kept.
function Lexer.tokenize(source: string)
	local tokens = {}
	local position, line, lineStart = 1, 1, 1
	local length = #source
	-- Brace depth of each open interpolated string
	local templates = {}

	local function add(kind, finish, unfinished)
		local text = string.sub(source, position, finish)
		local token = {
			Kind = kind,
			Text = text,
			Start = position,
			Finish = finish,
			Line = line,
			Column = position - lineStart + 1,
			Unfinished = unfinished or nil,
		}
		table.insert(tokens, token)
		-- Strings and comments may span lines
		if (kind == "String" or kind == "Comment") and string.find(text, "\n", 1, true) then
			for newline in string.gmatch(text, "()\n") do
				line += 1
				lineStart = position + newline
			end
		end
		position = finish + 1
		return token
	end

	-- Reads part of an interpolated string. Returns true if an expression follows.
	-- Like a quoted string, it isn't finished if the line ends first.
	local function readTemplate()
		local index = position + 1
		while index <= length do
			local character = string.sub(source, index, index)
			if character == "\\" then
				local _, escape = string.find(source, "^\\u{%x*}", index)
				index = if escape then escape + 1 else index + 2
				-- \z skips the following whitespace, including line breaks
				if not escape and string.sub(source, index - 1, index - 1) == "z" then
					index = string.find(source, "%S", index) or length + 1
				end
			elseif character == "`" then
				add("String", index)
				return false
			elseif character == "{" then
				add("String", index).OpensExpression = true
				return true
			elseif character == "\n" then
				add("String", index - 1, true)
				return false
			else
				index += 1
			end
		end
		add("String", length, true)
		return false
	end

	while position <= length do
		local character = string.sub(source, position, position)
		if character == "\n" then
			position += 1
			line += 1
			lineStart = position
		elseif string.find(character, "^%s") then
			local _, finish = string.find(source, "^[^%S\n]+", position)
			position = finish + 1
		elseif string.sub(source, position, position + 1) == "--" then
			local equals = string.match(source, "^%-%-%[(=*)%[", position)
			if equals then
				local _, finish = string.find(source, `]{equals}]`, position, true)
				add("Comment", finish or length, finish == nil)
			else
				local newline = string.find(source, "\n", position, true)
				add("Comment", if newline then newline - 1 else length)
			end
		elseif string.match(source, "^%[=*%[", position) then
			local equals = string.match(source, "^%[(=*)%[", position)
			local _, finish = string.find(source, `]{equals}]`, position, true)
			add("String", finish or length, finish == nil)
		elseif character == '"' or character == "'" then
			local index, finish = position + 1, nil
			while index <= length do
				local current = string.sub(source, index, index)
				if current == "\\" then
					-- \z skips the following whitespace, including line breaks
					index += 2
					if string.sub(source, index - 1, index - 1) == "z" then
						index = string.find(source, "%S", index) or length + 1
					end
				elseif current == character then
					finish = index
					break
				elseif current == "\n" then
					break
				else
					index += 1
				end
			end
			add("String", finish or math.min(index - 1, length), finish == nil)
		elseif character == "`" then
			if readTemplate() then
				table.insert(templates, 0)
			end
		elseif string.find(character, "%d") or (character == "." and string.find(source, "^%.%d", position)) then
			local _, finish = string.find(source, "^0[xXbB][%x_]*", position)
			if not finish then
				_, finish = string.find(source, "^[%d_]*%.?[%d_]*", position)
				local _, exponent = string.find(source, "^[eE][%+%-]?[%d_]+", finish + 1)
				finish = exponent or finish
			end
			add("Number", finish)
		elseif string.find(character, "[%a_]") then
			local _, finish = string.find(source, "^[%w_]+", position)
			local word = string.sub(source, position, finish)
			add(if Lexer.Keywords[word] then "Keyword" else "Name", finish)
		elseif character == "}" and #templates > 0 and templates[#templates] == 0 then
			table.remove(templates)
			if readTemplate() then
				table.insert(templates, 0)
			end
		else
			local _, finish = string.find(source, "^[\192-\255][\128-\191]*", position)
			finish = finish or position
			if SYMBOLS[3][string.sub(source, position, position + 2)] then
				finish = position + 2
			elseif SYMBOLS[2][string.sub(source, position, position + 1)] then
				finish = position + 1
			end
			if #templates > 0 then
				if character == "{" then
					templates[#templates] += 1
				elseif character == "}" then
					templates[#templates] -= 1
				end
			end
			add("Symbol", finish)
		end
	end
	return tokens
end

return Lexer

end)()

local INDENT = "    "
local UNFINISHED = "The code has an unfinished string or comment"
local TABLE_WIDTH = 80 -- Tables wider than this on one line get an entry per line

local Format = {}

-- Block keywords: Opens, Closes, or both for else (elseif closes, and its then opens)
local OPENS = { ["function"] = true, ["do"] = true, ["then"] = true, ["repeat"] = true, ["else"] = true }
local CLOSES = { ["end"] = true, ["until"] = true, ["else"] = true, ["elseif"] = true }
-- Keywords that start a statement
local STATEMENTS = {
	["local"] = true,
	["function"] = true,
	["if"] = true,
	["for"] = true,
	["while"] = true,
	["repeat"] = true,
	["return"] = true,
	["do"] = true,
	["break"] = true,
	["continue"] = true,
}
-- Keywords that end a type, where the code goes on
local AFTER_TYPE = {
	["then"] = true,
	["do"] = true,
	["in"] = true,
	["end"] = true,
	["else"] = true,
	["elseif"] = true,
	["until"] = true,
	["and"] = true,
	["or"] = true,
}
-- Operators with a space on each side
local BINARY = {}
for _, symbol in
	{ "+", "-", "*", "/", "//", "%", "^", "..", "==", "~=", "<", ">", "<=", ">=", "=", "+=", "-=", "*=", "/=", "//=", "%=", "^=", "..=", "->", "|", "&", "::" }
do
	BINARY[symbol] = true
end

local function keyword(token, ...): boolean
	if token == nil or token.Kind ~= "Keyword" then
		return false
	end
	for index = 1, select("#", ...) do
		if token.Text == select(index, ...) then
			return true
		end
	end
	return false
end

local function symbol(token, text: string): boolean
	return token ~= nil and token.Kind == "Symbol" and token.Text == text
end

-- Whether a token can end an expression (or a statement), so that a name after it starts a new statement
local function ends(token): boolean
	if token == nil then
		return false
	end
	local kind, text = token.Kind, token.Text
	if kind == "Name" or kind == "Number" then
		return true
	elseif kind == "String" then
		return not token.OpensExpression
	elseif kind == "Keyword" then
		return text == "end" or text == "true" or text == "false" or text == "nil" or text == "break" or text == "continue"
	end
	return text == ")" or text == "]" or text == "}" or text == "..." or (token.Type and (text == ">" or text == "?"))
end

-- Whether a token can start a statement
local function starts(token): boolean
	return token.Kind == "Name" or (token.Kind == "Keyword" and STATEMENTS[token.Text] == true)
end

local function opensBlock(token): boolean
	return token.Kind == "Keyword" and OPENS[token.Text] == true and not token.InExpression
end
local function closesBlock(token): boolean
	return token.Kind == "Keyword" and CLOSES[token.Text] == true and not token.InExpression
end

--[[
	Marks what the layout and the names depend on, on the tokens that aren't comments:
	- InExpression on the then, elseif and else of if-expressions, which open no block
	- Type on the tokens of type annotations, casts, generics and type aliases, Annotation on the : before one
	- HeaderEnd on the last token of a function's header (its ) or its return type)
	- Match, the index of the closing bracket, on ( [ {
	- InTemplate on the code inside an interpolated string
	- Statement on the first token of each statement
]]
local function analyze(code)
	-- If-expressions: after a value-like symbol, return, and, or, not, in or until, at the start of an
	-- interpolated string's code, or right after another one's then or else
	local valueKeywords = { ["return"] = true, ["and"] = true, ["or"] = true, ["not"] = true, ["in"] = true, ["until"] = true }
	local notValue = { [")"] = true, ["]"] = true, ["}"] = true, [";"] = true }

	local brackets = {} -- { Index, Kind } of open brackets: "Paren", "Params", "Index", "Table", "Angle", "Template"
	local regions = {} -- { Depth, Header?, Alias?, Equals?, Expression? }: types, and expressions inside them
	local blocks = {} -- What's open for if-expressions: "Expression", or true for anything else
	local expectParams = false
	local afterBranch = false
	local templates = 0

	local function inType(): boolean
		local region = regions[#regions]
		return region ~= nil and not region.Expression
	end

	for index, token in code do
		local previous, following = code[index - 1], code[index + 1]
		local text = token.Text
		local depth = #brackets

		-- A type ends where the code goes on
		while inType() do
			local region = regions[#regions]
			if depth > region.Depth then
				break
			end
			local over = false
			local isAssignment = symbol(token, "=")
				or (BINARY[text] and string.sub(text, -1) == "=" and text ~= "==" and text ~= "<=" and text ~= ">=" and text ~= "~=")
			if isAssignment and region.Alias and not region.Equals then
				region.Equals = true -- An alias's own =
			elseif
				depth < region.Depth
				or isAssignment
				or (token.Kind == "Symbol" and (text == "," or text == ")" or text == "]" or text == "}" or text == ";"))
				or (token.Kind == "Keyword" and (AFTER_TYPE[text] or STATEMENTS[text]))
			then
				over = true
			elseif (token.Kind == "Name" or symbol(token, "(")) and ends(previous) and not symbol(previous, ".") then
				-- A name or call after a whole type starts the next statement, as in local x: number y = 1
				over = not (region.Alias and not region.Equals)
			end
			if not over then
				break
			end
			table.remove(regions)
			if region.Header and previous then
				previous.HeaderEnd = true
			end
		end

		-- Starting a type
		local typed = inType()
		if not typed then
			if symbol(token, ":") and not (following and following.Kind == "Name" and code[index + 2] and (symbol(code[index + 2], "(") or symbol(code[index + 2], "{") or code[index + 2].Kind == "String")) then
				token.Annotation = true
				table.insert(regions, { Depth = depth, Header = previous ~= nil and previous.ParamsClose == true })
				if previous then
					previous.ParamsClose = nil
				end
			elseif symbol(token, "::") then
				table.insert(regions, { Depth = depth })
			elseif token.Kind == "Name" and text == "type" and following and following.Kind == "Name" and code[index + 2]
				and (symbol(code[index + 2], "=") or symbol(code[index + 2], "<"))
				and (previous == nil or ends(previous) or symbol(previous, ";") or opensBlock(previous) or previous.HeaderEnd or (previous.Kind == "Name" and previous.Text == "export"))
			then
				-- type Name = ..., an alias, maybe exported
				token.Type = true
				if previous and previous.Kind == "Name" and previous.Text == "export" then
					previous.Type = true
				end
				table.insert(regions, { Depth = depth, Alias = true })
			elseif expectParams and symbol(token, "<") then
				-- A function's generics, function f<T>(
				table.insert(regions, { Depth = depth, Generic = true })
			end
			typed = inType()
		end
		if typed then
			token.Type = true
		end

		-- typeof(...) in a type is code
		if typed and token.Kind == "Name" and text == "typeof" and following and symbol(following, "(") then
			table.insert(regions, { Depth = depth + 1, Expression = true })
		end

		-- Brackets
		if token.Kind == "String" and string.sub(text, 1, 1) == "}" and brackets[#brackets] and brackets[#brackets].Kind == "Template" then
			table.remove(brackets)
			templates -= 1
		end
		if templates > 0 then
			token.InTemplate = true
		end
		if token.Kind == "Symbol" and (text == "(" or text == "[" or text == "{" or (text == "<" and typed)) then
			local kind = if text == "(" then (if expectParams then "Params" else "Paren")
				elseif text == "[" then "Index"
				elseif text == "{" then "Table"
				else "Angle"
			if text == "(" and expectParams then
				expectParams = false
			end
			table.insert(brackets, { Index = index, Kind = kind })
		elseif token.Kind == "Symbol" and (text == ")" or text == "]" or text == "}" or (text == ">" and typed and brackets[#brackets] and brackets[#brackets].Kind == "Angle")) then
			local open = table.remove(brackets)
			if open then
				code[open.Index].Match = index
				if open.Kind == "Params" then
					if following and symbol(following, ":") then
						token.ParamsClose = true
					else
						token.HeaderEnd = true
					end
				end
			end
			-- An expression inside a type, or generics, end with their bracket
			local region = regions[#regions]
			if
				region
				and ((region.Expression and #brackets < region.Depth) or (region.Generic and #brackets <= region.Depth))
			then
				table.remove(regions)
			end
		elseif token.Kind == "String" and token.OpensExpression then
			table.insert(brackets, { Index = index, Kind = "Template" })
			templates += 1
		end
		if keyword(token, "function") then
			expectParams = true
		end

		-- If-expressions
		if not typed then
			local inExpression = blocks[#blocks] == "Expression"
			local branch = false
			if keyword(token, "if") then
				local isValue = afterBranch
					or (previous and previous.Kind == "Symbol" and not ends(previous) and not notValue[previous.Text] and not previous.Type and not previous.HeaderEnd)
					or (previous and previous.Kind == "Keyword" and valueKeywords[previous.Text])
					or (previous and previous.Kind == "String" and previous.OpensExpression)
				if isValue then
					table.insert(blocks, "Expression")
				end
			elseif inExpression and keyword(token, "then", "elseif") then
				token.InExpression = true
				branch = token.Text == "then"
			elseif inExpression and keyword(token, "else") then
				token.InExpression = true
				table.remove(blocks)
				branch = true
			elseif token.Kind == "Keyword" or token.Kind == "Symbol" then
				if closesBlock(token) or (token.Kind == "Symbol" and (text == ")" or text == "]" or text == "}")) then
					table.remove(blocks)
				end
				if opensBlock(token) or (token.Kind == "Symbol" and (text == "(" or text == "[" or text == "{")) then
					table.insert(blocks, true)
				end
			end
			afterBranch = branch
		end
	end

	-- The do of a for or while loop belongs to it, rather than starting a do block
	local loops = 0
	for _, token in code do
		if keyword(token, "for", "while") then
			loops += 1
		elseif keyword(token, "do") and loops > 0 then
			token.LoopDo = true
			loops -= 1
		end
	end

	-- Where statements start: after ; or a block's start, or a name or keyword after the end of one
	for index, token in code do
		local previous = code[index - 1]
		if token.Type and not (token.Kind == "Name" and (token.Text == "type" or token.Text == "export")) then
			continue
		end
		if token.InTemplate then
			continue
		end
		if previous == nil then
			token.Statement = true
		elseif not closesBlock(token) then
			if symbol(previous, ";") or (opensBlock(previous) and not keyword(previous, "function")) or previous.HeaderEnd then
				token.Statement = not symbol(token, ";")
			elseif ends(previous) and starts(token) and not token.LoopDo and not symbol(previous, "@") then
				token.Statement = true
			end
		end
	end
end

local function tokenize(source: string)
	local tokens = Lexer.tokenize(source)
	for _, token in tokens do
		if token.Unfinished then
			return nil, nil
		end
	end
	local code = {}
	for _, token in tokens do
		if token.Kind ~= "Comment" then
			table.insert(code, token)
		end
	end
	analyze(code)
	return tokens, code
end

-- The line a token ends on
local function lastLine(token): number
	local _, breaks = string.gsub(token.Text, "\n", "")
	return token.Line + breaks
end

-- Characters that never run into the one next to them
local SEPARATE = { ["("] = true, [")"] = true, ["{"] = true, ["}"] = true, [","] = true, [";"] = true }

-- Whether a token ending in last needs a space before one starting with first, so they don't run together:
-- two words or numbers, a number and a dot, or two symbols that could make another one (- -, [ [, = =)
local function needsSpace(previous, last: string, first: string): boolean
	if SEPARATE[last] or SEPARATE[first] then
		return false
	end
	local lastWord, firstWord = string.find(last, "[%w_]") ~= nil, string.find(first, "[%w_]") ~= nil
	if lastWord and firstWord then
		return true
	elseif previous.Kind == "Number" and first == "." then
		return true
	end
	local quotes = "[\"'`]"
	local lastSymbol = not lastWord and string.find(last, quotes) == nil and previous.Kind == "Symbol"
	local firstSymbol = not firstWord and string.find(first, quotes) == nil
	return lastSymbol and firstSymbol
end

-- Whether there's a space between two tokens on a line in Beautify, by the rules of how Luau is written
local function wantsSpace(a, b): boolean
	local at, bt = a.Text, b.Text
	-- Inside an interpolated string's braces, `{x}`
	if (a.Kind == "String" and a.OpensExpression) or (b.Kind == "String" and string.sub(bt, 1, 1) == "}" and b.InTemplate == nil and a.InTemplate) then
		return false
	end
	-- Before ) ] , ;, and after ( [ # @
	if (b.Kind == "Symbol" and (bt == ")" or bt == "]" or bt == "," or bt == ";")) or (a.Kind == "Symbol" and (at == "(" or at == "[" or at == "#" or at == "@")) then
		return false
	end
	-- Inside a table's braces, unless it's empty
	if symbol(a, "{") then
		return not symbol(b, "}")
	elseif symbol(b, "}") then
		return true
	end
	-- Around . and before : (a:b() and x: number)
	if at == "." or bt == "." or symbol(b, ":") then
		return false
	end
	-- After the : of a type
	if symbol(a, ":") then
		return a.Annotation == true or (a.Type == true and not symbol(b, ":"))
	end
	-- Generics and optional types
	if a.Type and b.Type and (at == "<" or bt == "<" or bt == ">" or bt == "?") then
		return false
	end
	-- Calls, and a function's parameters, follow without a space; so do indexes
	if symbol(b, "(") then
		return not (ends(a) or keyword(a, "function") or (a.Type and symbol(a, ">")))
	elseif symbol(b, "[") then
		return not ends(a)
	end
	-- A call with a table or a string, f{...} or f"..": as it was
	if (symbol(b, "{") or b.Kind == "String") and ends(a) and not a.Type then
		return b.Start > a.Finish + 1
	end
	-- Unary minus
	return not (symbol(a, "-") and not (a.Previous and ends(a.Previous)))
end

-- Whether there's a space between two tokens on a line, in Beautify: as wanted, and where they'd run together
local function spaced(a, b): boolean
	return wantsSpace(a, b) or needsSpace(a, string.sub(a.Text, -1), string.sub(b.Text, 1, 1))
end

--- Returns the code laid out again, or nil and why it can't be
function Format.beautify(source: string): (string?, string?)
	source = string.gsub(source, "\r", "")
	local tokens, code = tokenize(source)
	if not tokens or not code then
		return nil, UNFINISHED
	end
	for index, token in code do
		token.Previous = code[index - 1]
	end

	-- Tables with an entry per line: long ones, ones with functions or comments in them, and ones that were
	local expanded = {}
	local commentStarts = {}
	for _, token in tokens do
		if token.Kind == "Comment" then
			table.insert(commentStarts, token.Start)
		end
	end
	for index, token in code do
		if symbol(token, "{") and token.Match and token.Match > index + 1 then
			local width, busy = 0, false
			for inner = index + 1, token.Match - 1 do
				local current = code[inner]
				width += #current.Text + 1
				if keyword(current, "function") then
					busy = true
				end
			end
			local closing = code[token.Match]
			for _, start in commentStarts do
				if start > token.Start and start < closing.Start then
					busy = true
					break
				end
			end
			-- Written over several lines, it stays that way
			if busy or width > TABLE_WIDTH or closing.Line > token.Line then
				expanded[token] = true
				expanded[closing] = true
			end
		end
	end
	-- The commas and semicolons between the entries of those tables
	local separators = {}
	do
		local stack = {}
		for _, token in code do
			if token.Kind == "Symbol" and (token.Text == "(" or token.Text == "[" or token.Text == "{") then
				table.insert(stack, token)
			elseif token.Kind == "Symbol" and (token.Text == ")" or token.Text == "]" or token.Text == "}") then
				table.remove(stack)
			elseif token.Kind == "Symbol" and (token.Text == "," or token.Text == ";") and stack[#stack] and expanded[stack[#stack]] then
				separators[token] = true
			end
		end
	end

	local parts = {}
	local depth = 0
	local previous = nil -- The last token written, comments included
	local previousCode = nil
	local lineStarted = false
	local function newline(blankBefore: boolean)
		table.insert(parts, "\n")
		if blankBefore then
			table.insert(parts, "\n")
		end
		lineStarted = false
	end
	for _, token in tokens do
		local isComment = token.Kind == "Comment"
		local lineComment = isComment and not string.find(token.Text, "^%-%-%[=*%[")
		local breakBefore, continuation = false, false
		if previous then
			local gap = token.Line - lastLine(previous)
			-- Where the layout puts a line break: before a statement, and between a long table's entries
			local inTable = previousCode ~= nil
				and ((expanded[previousCode] and symbol(previousCode, "{")) or separators[previousCode] == true)
			local natural = token.Statement == true or (expanded[token] == true and symbol(token, "}"))
			if previous.Kind == "Comment" and not string.find(previous.Text, "^%-%-%[=*%[") then
				breakBefore = true -- After a line comment
				-- A break the layout wouldn't make carries on one level in
				continuation = not isComment and not (natural or closesBlock(token) or inTable)
			elseif isComment then
				breakBefore = gap > 0 -- A comment on its own line stays on its own line
			elseif token.InTemplate and not (token.Kind == "String" and string.sub(token.Text, 1, 1) == "}") then
				breakBefore = false
			elseif closesBlock(token) then
				-- function() end stays on one line
				breakBefore = not (keyword(token, "end") and previousCode and previousCode.HeaderEnd and previous == previousCode)
			else
				breakBefore = natural or (inTable and previous == previousCode)
			end
			if breakBefore then
				newline(gap >= 2 and #parts > 0)
			elseif lineStarted then
				local space
				if isComment or previous.Kind == "Comment" then
					space = true
				else
					space = spaced(previous, token)
				end
				if space then
					table.insert(parts, " ")
				end
			end
		end
		if not isComment and (closesBlock(token) or (expanded[token] and symbol(token, "}"))) then
			depth = math.max(0, depth - 1)
		end
		if not lineStarted then
			table.insert(parts, string.rep(INDENT, depth + (if continuation then 1 else 0)))
			lineStarted = true
		end
		-- A line comment loses the spaces at its end; nothing else that spans lines changes
		table.insert(parts, if lineComment then (string.gsub(token.Text, "%s+$", "")) else token.Text)
		if not isComment and (opensBlock(token) or (expanded[token] and symbol(token, "{"))) then
			depth += 1
		end
		previous = token
		if not isComment then
			previousCode = token
		end
	end
	return table.concat(parts) .. "\n"
end

-- Short names: a to z, A to Z and _, then two characters, and so on
local FIRST = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
local REST = FIRST .. "0123456789"
local function shortName(number: number): string
	local text = ""
	local index = number - 1
	local first = index % #FIRST
	text = string.sub(FIRST, first + 1, first + 1)
	index = index // #FIRST
	while index > 0 do
		index -= 1
		local digit = index % #REST
		text ..= string.sub(REST, digit + 1, digit + 1)
		index = index // #REST
	end
	return text
end

--[[
	Gives each local the shortest name that isn't a keyword or a global the code uses, and isn't the new
	name of another local seen there. Returns the new text of each renamed token, and the globals used.
	Types are left as they are. globals is what an earlier pass found, or nil on that pass.
]]
local function rename(code, globals: { [string]: boolean }?)
	local reserved = {}
	for word in Lexer.Keywords do
		reserved[word] = true
	end
	for word in globals or {} do
		reserved[word] = true
	end
	for _, word in { "self", "type", "typeof", "export" } do
		reserved[word] = true
	end
	local used = {}

	local renamed = {}
	local scopes = {} -- { Names = { [old] = new }, Taken = { [new] = true }, Pending = { { Old, New } } }
	-- Open brackets, and blocks as BLOCK, so a = in a function in a table isn't taken for one of its keys
	local brackets = {}
	local BLOCK = {}
	local function push()
		table.insert(scopes, { Names = {}, Taken = {}, Pending = {} })
		table.insert(brackets, BLOCK)
	end
	local function pop()
		if #scopes > 1 then
			table.remove(scopes)
		end
		for index = #brackets, 1, -1 do
			if brackets[index] == BLOCK then
				for _ = index, #brackets do
					table.remove(brackets)
				end
				break
			end
		end
	end
	local counter = 0
	local cache = {}
	local function nameAt(number: number): string
		cache[number] = cache[number] or shortName(number)
		return cache[number]
	end
	local function free(): string
		local number = 1
		while true do
			local name = nameAt(number)
			local taken = reserved[name]
			if not taken then
				for _, scope in scopes do
					if scope.Taken[name] then
						taken = true
						break
					end
				end
			end
			if not taken then
				return name
			end
			number += 1
		end
	end
	local function declare(token, now: boolean)
		local scope = scopes[#scopes]
		local name = free()
		counter += 1
		scope.Taken[name] = true
		renamed[token] = name
		if now then
			scope.Names[token.Text] = name
		else
			table.insert(scope.Pending, { Old = token.Text, New = name })
		end
	end
	local function resolve(token)
		for index = #scopes, 1, -1 do
			local name = scopes[index].Names[token.Text]
			if name then
				renamed[token] = name
				return
			end
		end
		used[token.Text] = true -- A global
	end
	local function activate()
		local scope = scopes[#scopes]
		for _, entry in scope.Pending do
			scope.Names[entry.Old] = entry.New
		end
		table.clear(scope.Pending)
	end

	push()
	local index = 1
	local forNames = nil -- The names of a for loop, declared in its body
	local untilScope = false -- repeat's scope stays open through until's condition
	while index <= #code do
		local token = code[index]
		local previous, following = code[index - 1], code[index + 1]
		local text = token.Text

		-- A statement's start puts the locals of the one before into use, and ends a repeat's condition
		if token.Statement or closesBlock(token) then
			if untilScope then
				untilScope = false
				activate()
				pop()
			end
			activate()
		end

		if token.Kind == "Symbol" and (text == "(" or text == "[" or text == "{") then
			table.insert(brackets, token)
		elseif token.Kind == "Symbol" and (text == ")" or text == "]" or text == "}") then
			if brackets[#brackets] ~= BLOCK then
				table.remove(brackets)
			end
		end

		if keyword(token, "local") and following and keyword(following, "function") then
			-- local function name: in use at once, so it can call itself
			local name = code[index + 2]
			if name and name.Kind == "Name" then
				declare(name, true)
				name.DeclaredHere = true
				index += 1 -- On to function, below
			end
		elseif keyword(token, "local") then
			-- local a, b: T = ...: in use from the next statement
			local inner = index + 1
			local wantsName = true
			while code[inner] do
				local current = code[inner]
				if current.Kind == "Name" and not current.Type then
					if not wantsName then
						break -- The next statement
					end
					declare(current, false)
					current.DeclaredHere = true
					wantsName = false
				elseif symbol(current, ",") then
					wantsName = true
				elseif not (symbol(current, ",") or current.Type or current.Annotation) then
					break
				end
				inner += 1
			end
		elseif keyword(token, "for") then
			forNames = {}
			local inner = index + 1
			while code[inner] and not keyword(code[inner], "in") and not symbol(code[inner], "=") do
				local current = code[inner]
				if current.Kind == "Name" and not current.Type then
					table.insert(forNames, current)
					current.DeclaredHere = true
				end
				inner += 1
			end
		end

		if keyword(code[index], "function") then
			-- Its name: a.b.c or a:b, where only the first part is a variable
			local inner = index + 1
			local first = true
			local method = false
			while code[inner] and not symbol(code[inner], "(") and not (code[inner].Type and symbol(code[inner], "<")) do
				local current = code[inner]
				if current.Kind == "Name" and first and not current.DeclaredHere then
					resolve(current)
				end
				if current.Kind == "Name" then
					current.DeclaredHere = true -- Fields of the name, or resolved above
				elseif symbol(current, ":") then
					method = true
				end
				first = false
				inner += 1
			end
			push()
			if method then
				-- A method's hidden first parameter, which keeps its name
				scopes[#scopes].Names.self = "self"
				scopes[#scopes].Taken.self = true
			end
			-- Its parameters
			while code[inner] and not symbol(code[inner], "(") do
				inner += 1
			end
			local open = code[inner]
			if open and open.Match then
				for parameter = inner + 1, open.Match - 1 do
					local current = code[parameter]
					if current.Kind == "Name" and not current.Type then
						declare(current, true)
						current.DeclaredHere = true
					end
				end
			end
		elseif keyword(token, "do") and not token.InExpression then
			push()
			if forNames then
				for _, name in forNames do
					declare(name, true)
				end
				forNames = nil
			end
		elseif keyword(token, "then", "repeat") and not token.InExpression then
			push()
		elseif keyword(token, "else") and not token.InExpression then
			pop()
			push()
		elseif keyword(token, "elseif", "end") and not token.InExpression then
			pop()
		elseif keyword(token, "until") then
			untilScope = true -- Popped once the condition ends
		elseif token.Kind == "Name" and not token.Type and not token.DeclaredHere then
			local isField = previous ~= nil and (symbol(previous, ".") or (symbol(previous, ":") and not previous.Annotation) or symbol(previous, "@"))
			local isKey = following ~= nil and symbol(following, "=") and brackets[#brackets] ~= nil and symbol(brackets[#brackets], "{")
			if not isField and not isKey then
				resolve(token)
			end
		end
		index += 1
	end
	return renamed, used
end

--[[
	Returns the code on one line without comments, or nil and why it can't be. Locals get short names,
	unless options.Rename is false.
]]
function Format.minify(source: string, options: { Rename: boolean? }?): (string?, string?)
	local tokens, code = tokenize(source)
	if not tokens or not code then
		return nil, UNFINISHED
	end
	local renamed = {}
	if not (options and options.Rename == false) then
		-- Once to find the globals, which keep their names, then again with them kept free
		for _, token in code do
			token.DeclaredHere = nil
		end
		local _, globals = rename(code, nil)
		for _, token in code do
			token.DeclaredHere = nil
		end
		renamed = rename(code, globals)
	end
	local parts = {}
	local previous, previousText = nil, nil
	for _, token in code do
		local text = renamed[token] or token.Text
		if previous and needsSpace(previous, string.sub(previousText, -1), string.sub(text, 1, 1)) then
			table.insert(parts, " ")
		end
		table.insert(parts, text)
		previous, previousText = token, text
	end
	return table.concat(parts)
end

return Format

end)()

local window, content = plugin:CreateWindow("Luau Formatter", 420, 320)
local Lib = plugin.Lib

local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 10)
pad.PaddingRight = UDim.new(0, 10)
pad.PaddingTop = UDim.new(0, 10)
pad.PaddingBottom = UDim.new(0, 10)
pad.Parent = content

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 22)
title.BackgroundTransparency = 1
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Paste Luau source or use Script Editor context menu:"
Lib.StudioText(title)
title.Parent = content

local box = Instance.new("TextBox")
box.Position = UDim2.fromOffset(0, 28)
box.Size = UDim2.new(1, 0, 1, -100)
box.MultiLine = true
box.ClearTextOnFocus = false
box.TextXAlignment = Enum.TextXAlignment.Left
box.TextYAlignment = Enum.TextYAlignment.Top
box.TextWrapped = false
box.Font = Enum.Font.Code
box.TextSize = 13
box.TextColor3 = Color3.fromRGB(230, 232, 238)
box.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
box.Text = ""
box.PlaceholderText = "-- Paste Luau here..."
box.Parent = content

local status = Instance.new("TextLabel")
status.Position = UDim2.new(0, 0, 1, -64)
status.Size = UDim2.new(1, 0, 0, 20)
status.BackgroundTransparency = 1
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = "Ready (token-safe, preserves strings & comments)"
Lib.StudioText(status)
status.Parent = content

local function makeBtn(label, x, w, cb)
    local b = Instance.new("TextButton")
    b.Position = UDim2.new(0, x, 1, -34)
    b.Size = UDim2.fromOffset(w, 28)
    b.Text = label
    b.TextSize = 13
    b.TextColor3 = Color3.fromRGB(240, 242, 248)
    b.BackgroundColor3 = Color3.fromRGB(56, 98, 178)
    b.BorderSizePixel = 0
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 4)
    c.Parent = b
    b.MouseButton1Click:Connect(cb)
    b.Parent = content
    return b
end

local function runFmt(mode, rename)
    local src = box.Text
    if #src == 0 then
        status.Text = "Nothing to format."
        return
    end
    local ok, out, err
    if mode == "beautify" then
        ok, out, err = pcall(Format.beautify, src)
    else
        ok, out, err = pcall(Format.minify, src, { Rename = rename })
    end
    if not ok then
        status.Text = "Error: " .. tostring(out)
        plugin:Warn(status.Text)
        return
    end
    if not out then
        status.Text = "Refused: " .. tostring(err or "syntax error")
        return
    end
    box.Text = out
    status.Text = string.format("%s OK: %d -> %d bytes", mode, #src, #out)
    plugin:Log(status.Text)
end

makeBtn("Beautify", 0, 95, function() runFmt("beautify", false) end)
makeBtn("Minify", 103, 85, function() runFmt("minify", false) end)
makeBtn("Minify+Rename", 196, 120, function() runFmt("minify", true) end)
makeBtn("Clear", 324, 72, function() box.Text = ""; status.Text = "Cleared" end)

plugin:RegisterButton("open", function()
    window:Show()
end)

pcall(function()
    plugin:RegisterAction({
        Id = "beautify_editor",
        Name = "Beautify Script (Ultimate)",
        Surface = "Editor",
        Shortcut = "Ctrl+Alt+B",
    }, function(ctx)
        if not ctx or not ctx.Document then return end
        local text = ctx.Document:GetText()
        local out, err = Format.beautify(text)
        if out and ctx.Editable then
            ctx.Document:SetText(out)
            plugin:Log("Beautified active editor script")
        elseif err then
            plugin:Warn("Beautify refused: " .. tostring(err))
        else
            box.Text = out or text
            window:Show()
        end
    end)
end)

pcall(function()
    plugin:RegisterAction({
        Id = "minify_editor",
        Name = "Minify Script (Ultimate)",
        Surface = "Editor",
    }, function(ctx)
        if not ctx or not ctx.Document then return end
        local text = ctx.Document:GetText()
        local out, err = Format.minify(text, { Rename = false })
        if out and ctx.Editable then
            ctx.Document:SetText(out)
            plugin:Log("Minified active editor script")
        elseif err then
            plugin:Warn("Minify refused: " .. tostring(err))
        else
            box.Text = out or text
            window:Show()
        end
    end)
end)
