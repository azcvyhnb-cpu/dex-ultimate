--!strict

do
	cf.ViewX, cf.ViewY = 0, 0
	cf.SearchVisible = false
	cf.CursorX, cf.CursorY = 0, 0
	cf.AdditionalSelections = {}
	cf.SelectionRange = { { -1, -1 }, { -1, -1 } }
	cf.RichTemplates = { Text = "", Selection = "<font color=\"#FFFFFF\">" }
	cf.ShowIndentGuides = true
	frame.Size = UDim2.fromOffset(260, 130)
	local source = "local answer = 1\n\t\treturn 'a\tb'"
	cf:SetText(source)
	assert(cf:GetText() == source, "rendering preserves the source bytes")
	local row = cf.LineFrames[2]
	assert(row.Label.Text == "        return &apos;a    b&apos;", "source tabs render as four spaces")
	local advance = cf:ColumnWidth()
	assert(cf:GetColumnPixelX(2, 1) == 8 * advance, "geometry expands each tab glyph using its display width")
	assert(cf:GetPixelColumn(4 * advance, 1) == 1, "hit-testing counts a tab as one source byte")
	assert(row.IndentGuides["1"].Visible and row.IndentGuides["2"].Visible, "indent guides count expanded columns")

	local wide = string.rep("\t", 25) .. "p"
	cf:SetText(wide)
	assert(cf.ScrollH.Gui.Visible and cf.MaxTextCols == 101, "tab-heavy lines can scroll to their ends")
	cf:SetText("p")
	assert(not cf.ScrollH.Gui.Visible and cf.MaxTextCols == 1, "replacing the longest line drops the excess scroll range")

	local oldText = "before\n" .. string.rep("line with \ttab\n", 6000) .. "after\nend"
	cf:SetText(oldText)
	cf.SelectionRange = { { 3, 0 }, { 2, 6001 } }
	local expected = "ore\n" .. string.rep("line with \ttab\n", 6000) .. "af"
	assert(cf:GetSelectionText() == expected, "large selections copy both partial endpoints and all middle lines")
	cf.SelectionRange = { cf.SelectionRange[2], cf.SelectionRange[1] }
	assert(cf:GetSelectionText() == expected, "copy normalizes a selection made backwards")
	cf.CursorX, cf.CursorY = 3, 0
	cf:AppendText("1\t2\r3\n\t4")
	assert(cf:GetText() == "bef1\t2\n3\n\t4ter\nend", "replacing many rows preserves the suffix and inserted tabs")
end
print("PASS: source tab geometry, scrolling, exact large selections, and bulk multiline replacement")

do
	cf.ViewX, cf.ViewY, cf.CursorX, cf.CursorY = 0, 0, 0, 0
	cf.SelectionRange = { { 0, 0 }, { 0, 0 } }
	local source = string.rep("abcdef", 15) .. "\n\t" .. string.rep(utf8.char(0x754c), 38) .. "\nend"
	frame.Size = UDim2.fromOffset(182, 240)
	cf:SetText(source)
	funcs.SetTextWrapping(cf, true)
	local model = funcs.Model(cf)
	local split = model.starts[2]
	assert(split and cf:SourceToDisplay(0, split) == 1 and cf:DisplayToSource(1) == 0)
	assert(not cf.ScrollH.Gui.Visible and cf:GetText() == source and cf.ViewX == 0)
	assert(cf.LineFrames[1].Label.Text == source:sub(1, split) and cf.NumberFrames[cf.LineFrames[2]].Text == "")
	assert(cf:GetColumnPixelX(split, 0) == 0 and cf:GetPixelColumn(0, 0, 1) == split)
	local x, y = cf:ScreenToEditorPoint(lines.AbsolutePosition.X, lines.AbsolutePosition.Y + cf.FontSize + 2)
	assert(x == split and y == 0, "clicking a continuation maps back to the original source byte")
	for index, start in model.starts do
		if model.display[index] == 2 then assert((start - 1) % 3 == 0, "wide UTF-8 glyphs never split") end
	end
	cf:MoveCursor(split + 1, 0, true)
	assert(cf.GuiElems.Cursor.Visible and cf.GuiElems.Cursor.Position.Y.Offset == cf.FontSize)
	cf.SelectionRange = { { split - 1, 0 }, { split + 2, 0 } }
	cf.AdditionalSelections = { { { 1, 0 }, { 2, 0 } }, { { split + 3, 0 }, { split + 5, 0 } } }
	cf.SearchMatches = { { Start = split, Finish = split + 4 } }
	cf.SearchVisible, cf.SearchActiveIndex = true, 0
	cf:Refresh()
	assert(cf:GetSelectionText() == source:sub(split, split + 2))
	for i = 1, 2 do
		local row = cf.LineFrames[i]
		assert(row.SearchMatches["1"].Visible and row.ExtraSelections["2"].Visible)
	end
	frame.Size = UDim2.fromOffset(345, 240)
	cf:UpdateView()
	cf:Refresh()
	assert(funcs.Model(cf).starts[2] > split and cf:GetText() == source)
	funcs.SetTextWrapping(cf, false)
	assert(cf.ScrollH.Gui.Visible and cf:SourceToDisplay(1) == 1 and cf:GetText() == source)
	print("PASS: wrapping, UTF-8, selection, search, hit testing, caret and reflow")
end
