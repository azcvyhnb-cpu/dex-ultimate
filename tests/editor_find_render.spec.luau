--!strict

do
	cf.Lines = { "alpha alpha alpha" }
	for index = 2, 100 do
		cf.Lines[index] = "alpha"
	end
	cf.Text = table.concat(cf.Lines, "\n")
	cf.MaxTextCols = 17
	cf.ViewX = 0
	cf.ViewY = 0
	cf.CursorX = 0
	cf.CursorY = 0
	cf.SelectionRange = { { 0, 0 }, { 5, 0 } }
	cf.AdditionalSelections = {}
	frame.Size = UDim2.fromOffset(340, 98)
	cf:ResetFolds()
	cf:UpdateView()
	cf.SearchVisible = true
	cf.SearchActiveIndex = 1
	cf.SearchMatches = {
		{ Start = 1, Finish = 6 },
		{ Start = 7, Finish = 12 },
		{ Start = 13, Finish = 18 },
		{
			Start = 19,
			Finish = 24,
		},
	}
	funcs.Refresh(cf, syntax)
	local first = cf.LineFrames[1]
	local label = first.Label
	local spans = first:FindFirstChild("SearchMatches")
	assert(spans and #spans:GetChildren() == 2, "secondary matches render while active match keeps ordinary selection")
	local span = spans:FindFirstChild("1")
	assert(span.Position.X.Offset == cf:GetColumnPixelX(6, 0), "match spans use measured insertion geometry")
	assert(
		span.Size.X.Offset == cf:GetColumnPixelX(11, 0) - cf:GetColumnPixelX(6, 0),
		"exclusive match end paints exact matching bytes"
	)
	assert(
		span.ZIndex < first.SelectionHighlight.ZIndex and first.SelectionHighlight.ZIndex < label.ZIndex,
		"selection and glyphs paint above gold matches"
	)
	local markers = cf.SearchMarkerHost
	assert(markers.Visible and #markers:GetChildren() > 0, "search adds overview marks to scrollbar")
	local all = Apps.EditorFindModel.Search(cf.Text, "alpha").Matches
	cf.SearchMatches = all
	funcs.Refresh(cf, syntax)
	local expected = {}
	local height = math.floor(cf.ScrollV.Gui.AbsoluteSize.Y)
	for line = 1, #cf.Lines do
		expected[(line - 1) * height // #cf.Lines] = true
	end
	for _, marker in markers:GetChildren() do
		assert(expected[marker.Position.Y.Offset], "each occupied scrollbar pixel has one marker")
		expected[marker.Position.Y.Offset] = nil
	end
	assert(not next(expected), "dense results retain every occupied scrollbar pixel")
	cf.SearchMatches = table.move(all, 1, 4, 1, {})
	funcs.Refresh(cf, syntax)
	funcs.Refresh(cf, syntax)
	assert(first.Label == label and spans:FindFirstChild("1") == span, "unchanged search retains text and span widgets")
	cf.SelectionRange = { { 1, 0 }, { 1, 0 } }
	funcs.Refresh(cf, syntax)
	assert(#spans:GetChildren() == 3, "moving away from the active result restores its gold match highlight")
	cf.SelectionRange = { { 5, 0 }, { 0, 0 } }
	funcs.Refresh(cf, syntax)
	assert(#spans:GetChildren() == 2, "reverse selection of the active match also preserves the blue selection")
	cf.SearchVisible = false
	funcs.Refresh(cf, syntax)
	assert(
		#spans:GetChildren() == 0 and not markers.Visible and #markers:GetChildren() == 0,
		"closing Find clears spans and overview marks"
	)
	cf.SearchVisible = true
	cf.SearchActiveIndex = 0
	cf.SearchMatches = { { Start = 2, Finish = 2 } }
	funcs.Refresh(cf, syntax)
	assert(
		#spans:GetChildren() == 1 and spans:FindFirstChild("1").Size.X.Offset == 1,
		"zero-width matches receive a one-pixel span"
	)
	cf.SearchMatches = {}
	funcs.Refresh(cf, syntax)
	assert(#spans:GetChildren() == 0 and not markers.Visible, "empty query results remove previous match decorations")
	cf.SearchVisible = false
	cf.SearchActiveIndex = nil
	cf.HighlightOccurrences = true
	cf.Colors.MatchingWord = Color3.fromRGB(85, 85, 85)
	cf.Lines = { "alpha alphaBeta alpha", "ALPHA alpha", "   " }
	cf.Text = table.concat(cf.Lines, "\n")
	cf.CursorX, cf.CursorY = 2, 0
	cf.ViewX, cf.ViewY = 0, 0
	cf.SelectionRange = { { 2, 0 }, { 2, 0 } }
	cf:ResetFolds()
	cf:UpdateView()
	funcs.Refresh(cf, syntax)
	local firstRow = cf.LineFrames[1]:FindFirstChild("WordMatches")
	local secondRow = cf.LineFrames[2]:FindFirstChild("WordMatches")
	assert(
		#firstRow:GetChildren() == 2 and #secondRow:GetChildren() == 1,
		"caret highlights case-sensitive whole words only"
	)
	local lastWord = firstRow:FindFirstChild("2")
	assert(lastWord.Position.X.Offset == cf:GetColumnPixelX(16, 0), "word box follows glyph geometry")
	cf.CursorX, cf.CursorY = 1, 2
	funcs.Refresh(cf, syntax)
	assert(not lastWord.Visible, "moving to whitespace clears occurrence highlights")
	cf.CursorX, cf.CursorY = 5, 0
	cf.SelectionRange = { { 0, 0 }, { 5, 0 } }
	funcs.Refresh(cf, syntax)
	assert(lastWord.Visible, "selecting one complete word still highlights its other occurrences")
	cf.SearchVisible = true
	funcs.Refresh(cf, syntax)
	assert(not lastWord.Visible, "Find highlights take precedence over caret occurrences")
	cf.HighlightOccurrences = false
	cf.SearchVisible = false
	cf.Lines = {string.rep("ab ", 2000), "end"}
	cf.Text = table.concat(cf.Lines, "\n")
	cf.MaxTextCols = #cf.Lines[1]
	cf.SearchVisible = true
	cf.SearchActiveIndex = 0
	cf.SearchMatches = Apps.EditorFindModel.Search(cf.Text, "ab").Matches
	cf:ResetFolds()
	cf.ViewX = 1200
	cf:UpdateView()
	funcs.Refresh(cf, syntax)
	local host = cf.LineFrames[1].SearchMatches
	local width = cf.Frame.Lines.AbsoluteSize.X
	local scroll = cf:ScrollPixelX()
	local visible = 0
	for _, match in cf.SearchMatches do
		local left = math.clamp(math.round(cf:GetColumnPixelX(match.Start - 1, 0) - scroll), 0, width)
		local right = math.clamp(math.round(cf:GetColumnPixelX(match.Finish - 1, 0) - scroll), 0, width)
		if right > left then
			visible += 1
			local span = host[tostring(visible)]
			assert(span.Position.X.Offset == left and span.Size.X.Offset == right - left)
		end
	end
	assert(visible > 0 and #host:GetChildren() == visible)
end
print(
	"PASS: visible search spans, measured byte ranges, active selection layering, retained widgets and scrollbar marker cleanup"
)

do
	local advance = 7.125
	local originalMeasure = service.TextService.GetTextSize
	service.TextService.GetTextSize = function(_, text: string, size: number): Vector2
		return Vector2.new(math.round(#text * advance), size)
	end
	local word = "PromptGamePassPurchaseFinished"
	local prefix = string.rep(" ", 28)
	local first, last = #prefix, #prefix + #word
	local line = prefix .. word .. string.rep(" + 1", 30)
	cf.Lines = { line, line }
	cf.Text = table.concat(cf.Lines, "\n")
	cf.MaxTextCols = #line
	cf.GeometryFontSize = nil
	cf.ViewY = 0
	cf.CursorX, cf.CursorY = first, 0
	cf.SelectionRange = { { first, 0 }, { first, 0 } }
	cf.AdditionalSelections = {}
	cf.UpdateCursor = actualCursorUpdate
	cf.HighlightOccurrences = true
	cf:ResetFolds()
	frame.Size = UDim2.fromOffset(520, 98)

	for _, scrollColumn in { 0, 19 } do
		cf.ViewX = scrollColumn
		cf.SearchVisible = false
		cf.CursorX = first
		cf.SelectionRange = { { first, 0 }, { first, 0 } }
		cf:UpdateView()
		funcs.Refresh(cf, syntax)
		local current, other = cf.LineFrames[1], cf.LineFrames[2]
		local startColumn = if scrollColumn == 0 then 0 else 18
		local labelX = if scrollColumn == 0 then 0 else -7
		local left = labelX + math.round((first - startColumn) * advance)
		local right = labelX + math.round((last - startColumn) * advance)
		assert(current.Label.Position.X.Offset == labelX, "cropped text anchors at the visible glyph run")
		assert(current.Label.Size.X.Offset == -labelX, "cropped text still reaches the viewport's right edge")
		local occurrence = current.WordMatches:FindFirstChild("1")
		assert(
			occurrence.Position.X.Offset == left and occurrence.Size.X.Offset == right - left,
			"long identifiers get an occurrence highlight matching both rendered ends"
		)
		assert(cf.GuiElems.Cursor.Position.X.Offset == cf.GutterWidth + left, "caret starts at the same glyph")
		assert(cf.GuiElems.Cursor.Size.Y.Offset == cf.FontSize, "caret stays inside its row")
		local hit = funcs.ScreenToEditorPoint(cf, lines.AbsolutePosition.X + left, lines.AbsolutePosition.Y)
		assert(hit == first, "clicking the glyph boundary returns the same insertion column")

		cf.SearchVisible = true
		cf.SearchActiveIndex = 1
		cf.SearchMatches = Apps.EditorFindModel.Search(cf.Text, word).Matches
		cf.CursorX = last
		cf.SelectionRange = { { first, 0 }, { last, 0 } }
		funcs.Refresh(cf, syntax)
		local selected, match = current.SelectionHighlight, other.SearchMatches:FindFirstChild("1")
		assert(selected.Visible and selected.Position.X.Offset == left and selected.Size.X.Offset == right - left)
		assert(match.Position.X.Offset == left and match.Size.X.Offset == right - left)
		assert(cf.GuiElems.Cursor.Position.X.Offset == cf.GutterWidth + right, "active Find selection ends at its caret")
		funcs.Refresh(cf, syntax)
		assert(other.Label.Size.X.Offset == -labelX, "cached redraw keeps the full width of the cropped label")
	end
	service.TextService.GetTextSize = originalMeasure
end
print("PASS: fractional font advances align caret, occurrence highlights and Find with the rendered text while scrolling")

do
	cf.GeometryFontSize = nil
	cf.HighlightOccurrences = false
	cf.SearchVisible = false
	cf.ViewX, cf.ViewY = 0, 0
	cf.CursorX, cf.CursorY = 1, 0
	cf.SelectionRange = { { 0, 0 }, { 1, 0 } }
	cf.Lines = table.create(2000, string.rep("alpha ", 60))
	cf.Text = table.concat(cf.Lines, "\n")
	cf.MaxTextCols = #cf.Lines[1]
	frame.Size = UDim2.fromOffset(360, 98)
	cf.FoldModel = Apps.EditorFolding.Build(cf.Lines, { [2] = 1990 }, { [2] = true })
	cf.FoldLines, cf.FoldLineCount = cf.Lines, #cf.Lines
	cf:UpdateView()
	cf.AdditionalSelections = {
		{ { 0, 80 }, { 5, 80 } },
		{ { 1, 100 }, { 4, 1990 }, Caret = { 1, 100 } },
		{ { 6, 1990 }, { 11, 1990 }, Caret = { 6, 1990 } },
		{ { 18, 1990 }, { 18, 1990 } },
	}
	for column = 72, 350, 6 do
		table.insert(cf.AdditionalSelections, { { column, 1990 }, { column + 5, 1990 } })
	end
	funcs.Refresh(cf, syntax)
	local row = cf.LineFrames[3]
	local rectangles, carets = row.ExtraSelections, row.ExtraCarets
	assert(#rectangles:GetChildren() == 2 and #carets:GetChildren() == 2, "hidden and offscreen selections allocate no widgets")
	assert(rectangles["2"].Position.X.Offset == 0 and rectangles["2"].Size.X.Offset == cf:GetColumnPixelX(4, 1990))
	assert(carets["1"].Position.X.Offset == cf:GetColumnPixelX(6, 1990), "reverse caret survives folded rows")
	assert(carets["2"].Position.X.Offset == cf:GetColumnPixelX(18, 1990), "empty selection still paints its caret")
	funcs.SetDefinitionLink(cf, { Row = 1990, First = 6, Last = 11 })
	assert(row.Label.Text:find("<u>" .. cf.RichTemplates.Selection .. "alpha</font></u>", 1, true))
	funcs.SetDefinitionLink(cf, nil)
	assert(not row.Label.Text:find("<u>", 1, true) and row.Label.Text:find(cf.RichTemplates.Selection .. "alpha", 1, true))
	cf.ViewX = 74
	funcs.Refresh(cf, syntax)
	assert(rectangles["2"].Position.X.Offset == 0 and rectangles["2"].Size.X.Offset == cf:GetColumnPixelX(3, 1990))
	assert(carets["1"].Position.X.Offset == cf:GetColumnPixelX(3, 1990), "partially visible range retains the right endpoint")
	cf.ViewY = 3
	funcs.Refresh(cf, syntax)
	assert(not rectangles["2"].Visible and not carets["1"].Visible, "scrolling away clears recycled selections")

	cf.ViewX, cf.ViewY = 20, 0
	cf.HighlightOccurrences = true
	cf.SelectionRange = { { 2, 0 }, { 2, 0 } }
	cf.AdditionalSelections = {}
	cf.CursorX = 2
	local columns = math.floor(cf.Frame.Lines.AbsoluteSize.X / cf:ColumnWidth())
	local prefix = string.rep(" ", 16)
	local suffix = string.rep(" ", columns - 3)
	local long = prefix .. "alpha" .. suffix .. "alpha" .. string.rep(" ", 1000)
	cf.Lines = { "alpha", long, "x" .. long:sub(2, 15) .. "_alpha" .. suffix .. "alpha_" }
	for i = 4, 12 do
		cf.Lines[i] = "other"
	end
	cf.MaxTextCols = #long
	cf.Text = table.concat(cf.Lines, "\n")
	cf:ResetFolds()
	cf:UpdateView()
	funcs.Refresh(cf, syntax)
	local function VisibleMatches(line: number): number
		local host = cf.LineFrames[line]:FindFirstChild("WordMatches")
		local count = 0
		if host then
			for _, match in host:GetChildren() do
				if match.Visible then count += 1 end
			end
		end
		return count
	end
	assert(VisibleMatches(2) == 2 and VisibleMatches(3) == 0, "cropped words honor boundaries outside both viewport edges")
	cf.Colors.MatchingWord = Color3.fromRGB(65, 55, 45)
	funcs.Refresh(cf, syntax)
	assert(cf.LineFrames[2].WordMatches["1"].BackgroundColor3 == cf.Colors.MatchingWord, "theme changes invalidate cached occurrences")
	cf.ViewX = 120
	funcs.Refresh(cf, syntax)
	assert(VisibleMatches(2) == 0, "moving beyond a match clears occurrence widgets")
	cf.ViewX = 20
	funcs.Refresh(cf, syntax)
	assert(VisibleMatches(2) == 2, "scrolling back restores highlights after a miss")
	cf.SelectionRange = { { 0, 0 }, { 2, 0 } }
	funcs.Refresh(cf, syntax)
	assert(VisibleMatches(2) == 0, "partial selection suppresses cached word matches")
	cf.SelectionRange = { { 2, 0 }, { 2, 0 } }
	cf.Lines[1] = "1alpha"
	cf.Text = table.concat(cf.Lines, "\n")
	funcs.Refresh(cf, syntax)
	assert(VisibleMatches(2) == 0, "names starting with a digit are not identifiers")
	cf.Lines[1] = "alpha"
	cf.Text = table.concat(cf.Lines, "\n")
	funcs.Refresh(cf, syntax)
	assert(VisibleMatches(2) == 2, "source edits invalidate cached word boundaries")
end
print("PASS: folded and clipped multi-caret ranges, definition links, word boundaries, recoloring and widget reuse")
