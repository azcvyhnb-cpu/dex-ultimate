--!strict

do
	cf.ViewX, cf.ViewY = 0, 0
	cf.SearchVisible = false
	cf.FoldModel = nil
	cf.SyntaxRanges = nil
	cf.AdditionalSelections = {}
	cf.SelectionRange = { { -1, -1 }, { -1, -1 } }
	cf.CursorX, cf.CursorY = 0, 0
	cf.PreHighlight = function() end
	cf.UpdateCursor = actualCursorUpdate
	frame.Size = UDim2.fromOffset(180, 68)
	local paints = 0
	cf.Refresh = function(self: any): ()
		paints += 1
		funcs.Refresh(self, syntax)
	end
	local longLine = "local " .. string.rep("a", 65)
	local source = table.create(30, longLine)
	cf:SetText(table.concat(source, "\n"))
	assert(cf.GuiElems.Cursor.Visible and cf.ViewX == 0 and cf.ViewY == 0)

	cf:MoveCursor(#longLine, 19, true)
	assert(cf.ViewX > 0 and cf.ViewY > 0 and cf.GuiElems.Cursor.Visible, "keyboard navigation reveals both axes")
	local farX, farY = cf.ViewX, cf.ViewY
	cf:Refresh()
	assert(cf.ViewX == farX and cf.ViewY == farY, "refresh keeps the current viewport when it already shows the caret")

	cf.ScrollV:ScrollTo(0, true)
	cf.ScrollH:ScrollTo(0, true)
	cf.ViewX, cf.ViewY = 0, 0
	cf:Refresh()
	assert(cf.ViewX == 0 and cf.ViewY == 0 and not cf.GuiElems.Cursor.Visible, "manual scrolling can leave the caret behind")

	cf:MoveCursor(0, 0, true)
	local previousPaints = paints
	cf:AppendText(string.rep("\n", 8) .. "local " .. string.rep("b", 65))
	assert(cf.CursorY == 8 and cf.CursorX == 71, "multi-line insertion positions the caret at the end of the insert")
	assert(cf.ViewX > 0 and cf.ViewY > 0 and cf.GuiElems.Cursor.Visible, "insertion reveals the new caret")
	assert(paints == previousPaints + 1, "insertion paints with the new caret on its first refresh")
	local active = cf.LineFrames[cf:SourceToDisplay(cf.CursorY) - cf.ViewY + 1]
	assert(active.ActiveLine.Visible, "the active row follows multi-line insertion on its first refresh")
end
print("PASS: keyboard caret visibility, manual scrolling, and single-paint insertion on the correct active row")
