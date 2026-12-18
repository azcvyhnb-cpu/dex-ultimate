--!strict

local Main, Apps, service
local KeyboardClearance = 8

local function InitDeps(dependencies): ()
	Main, Apps, service = dependencies.Main, dependencies.Apps, dependencies.service
end

local function KeyboardArea(gui: ScreenGui, keyboardPosition: Vector2, keyboardSize: Vector2): (number, number, number, number)
	local originX, originY, screenHeight = 0, 0, nil
	local ok, full, safe = pcall(function(): (Rect, Rect)
		local guiService = service.GuiService
		return guiService:GetInsetArea(Enum.ScreenInsets.None), guiService:GetInsetArea(gui.ScreenInsets)
	end)
	if ok then
		originX, originY = safe.Min.X - full.Min.X, safe.Min.Y - full.Min.Y
		screenHeight = full.Height
	end
	local top = keyboardPosition.Y
	if top <= 0 and screenHeight and keyboardSize.Y > 0 then
		top = screenHeight - keyboardSize.Y
	end
	return keyboardPosition.X - originX, top - originY, keyboardSize.X, keyboardSize.Y
end

local function CreateModule()
	return table.freeze({
		Attach = function(window, codeFrame, findBar: GuiObject, setCompact: (boolean) -> (), compactHeight: number)
			local input = service.UserInputService
			local gui, root = window.Gui, window.GuiElems.Main
			local editBox = codeFrame.GuiElems.EditBox
			local session, queued, caretQueued
			local lastCursorX, lastCursorY, lastSource = codeFrame.CursorX, codeFrame.CursorY, codeFrame.Text
			local function OwnsFocus(focused: TextBox?): boolean
				return focused == editBox or (focused ~= nil and focused:IsDescendantOf(findBar))
			end

			local function RevealCaret(): ()
				local row = codeFrame:SourceToDisplay(codeFrame.CursorY, codeFrame.CursorX)
				local lines = codeFrame.GuiElems.LinesFrame or codeFrame.Frame
				local rows = math.floor(lines.AbsoluteSize.Y / codeFrame.FontSize)
				if row == nil or rows < 1 then return end
				local margin = if rows > 3 then 1 else 0
				local viewY = math.clamp(codeFrame.ViewY, math.max(0, row - rows + 1 + margin), math.max(0, row - margin))
				local view = Apps.CodeViewport
				local pixel = codeFrame:GetColumnPixelX(codeFrame.CursorX, codeFrame.CursorY)
				local scroll = view.ScrollPixelX(codeFrame)
				local width = lines.AbsoluteSize.X
				local viewX = codeFrame.ViewX
				if width > 0 and (pixel < scroll or pixel >= scroll + width) then
					local column = view.ColumnWidth(codeFrame)
					viewX = math.max(0, if pixel < scroll then math.floor(pixel / column)
						else math.ceil((pixel - width + 1) / column))
				end
				if viewY ~= codeFrame.ViewY then codeFrame.ScrollV:ScrollTo(viewY) end
				if viewX ~= codeFrame.ViewX then codeFrame.ScrollH:ScrollTo(viewX) end
			end

			local function QueueCaret(): ()
				if caretQueued or codeFrame.TouchScrolling then return end
				caretQueued = true
				local scrollRevision = codeFrame.TouchScrollRevision
				task.defer(function()
					caretQueued = false
					if Main.Alive and window:IsVisible() and not window.Minimized
						and scrollRevision == codeFrame.TouchScrollRevision and not codeFrame.TouchScrolling then
						RevealCaret()
					end
				end)
			end

			local function Restore(reveal: boolean): ()
				local previous = session
				if not previous then return end
				session = nil
				if previous.Compact then setCompact(false) end
				window.TemporaryGeometry = nil
				if not window.Minimized then
					root.Position, root.Size = previous.Position, previous.Size
				end
				if reveal then QueueCaret() end
			end

			local function Update(): ()
				local focused = input:GetFocusedTextBox()
				if not window:IsVisible() or window.Minimized or not input.OnScreenKeyboardVisible
					or (not OwnsFocus(focused) and (focused ~= nil or not session)) then
					Restore(true)
					return
				end
				local viewport = gui.AbsoluteSize
				if viewport.X < 1 or viewport.Y < 1 then return end
				local left, top, keyboardWidth, keyboardHeight = KeyboardArea(gui, input.OnScreenKeyboardPosition,
					input.OnScreenKeyboardSize)
				local bottom = viewport.Y
				if keyboardHeight > 0 and top >= 0 and top < bottom
					and (keyboardWidth <= 0 or (left < viewport.X and left + keyboardWidth > 0)) then
					local below = top + keyboardHeight
					if bottom - below > top then
						top = math.min(bottom, below + KeyboardClearance)
					else
						bottom, top = math.max(0, top - KeyboardClearance), 0
					end
				else
					top = 0
				end
				local available = math.floor(bottom - top)
				if available < 1 then return end
				local compact = available < compactHeight
				if not session then
					if window.StopTweens then window:StopTweens() end
					session = {
						Position = root.Position,
						Size = UDim2.fromOffset(window.SizeX or root.AbsoluteSize.X, window.SizeY or root.AbsoluteSize.Y),
						Compact = false,
					}
					window.TemporaryGeometry = true
				end
				local previousPosition, previousSize = session.Position, session.Size
				local width = if compact then viewport.X else math.min(previousSize.X.Offset, viewport.X)
				local height = if compact then available else math.min(previousSize.Y.Offset, available)
				local x = math.clamp(previousPosition.X.Offset + viewport.X * previousPosition.X.Scale, 0, viewport.X - width)
				local y = math.clamp(previousPosition.Y.Offset + viewport.Y * previousPosition.Y.Scale, top, bottom - height)
				local position, size = UDim2.fromOffset(x, y), UDim2.fromOffset(width, height)
				local changed = position ~= root.Position or size ~= root.Size or compact ~= session.Compact
				if not changed then return end
				root.Position, root.Size = position, size
				if compact ~= session.Compact then
					session.Compact = compact
					setCompact(compact)
				end
				if focused == editBox then QueueCaret() end
			end

			local function Schedule(): ()
				if queued or (not session and not input.OnScreenKeyboardVisible) then return end
				queued = true
				task.defer(function()
					queued = false
					if Main.Alive then Update() end
				end)
			end

			for _, property in { "OnScreenKeyboardVisible", "OnScreenKeyboardPosition", "OnScreenKeyboardSize" } do
				Main.TrackSignal(input:GetPropertyChangedSignal(property), Schedule)
			end
			Main.TrackSignal(input.TextBoxFocused, Schedule)
			Main.TrackSignal(input.TextBoxFocusReleased, Schedule)
			Main.TrackSignal(codeFrame.Frame:GetPropertyChangedSignal("AbsoluteSize"), function()
				if session and input:GetFocusedTextBox() == editBox then QueueCaret() end
			end)
			for _, property in { "Position", "Size" } do
				Main.TrackSignal(root:GetPropertyChangedSignal(property), function()
					if session then Schedule() end
				end)
			end
			Main.TrackSignal(window.OnDeactivate, function() Restore(false) end)
			Main.TrackSignal(window.OnMinimize, function() Restore(false) end)
			Main.AddCleanup(function() Restore(false) end)
			Schedule()
			return {
				ViewportChanged = function(): boolean
					if session or (input.OnScreenKeyboardVisible and OwnsFocus(input:GetFocusedTextBox())) then
						Schedule()
						return true
					end
					return false
				end,
				CaretChanged = function(): ()
					local x, y, source = codeFrame.CursorX, codeFrame.CursorY, codeFrame.Text
					if x == lastCursorX and y == lastCursorY and source == lastSource then return end
					lastCursorX, lastCursorY, lastSource = x, y, source
					if session and input:GetFocusedTextBox() == editBox then QueueCaret() end
				end,
				Dismiss = function(): ()
					local focused = input:GetFocusedTextBox()
					if focused and OwnsFocus(focused) then focused:ReleaseFocus() end
				end,
			}
		end,
	})
end

return { InitDeps = InitDeps, Main = CreateModule }
