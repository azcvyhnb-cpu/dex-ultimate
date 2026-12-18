--!strict

local pending: { [thread]: boolean } = {}
local task = {
	delay = function(_seconds: number, callback: () -> ()): thread
		local handle = coroutine.create(callback)
		pending[handle] = true
		return handle
	end,
	wait = coroutine.yield,
	cancel = function(handle: thread): ()
		assert(pending[handle], "cancellation targets a live blink task")
		pending[handle] = nil
		coroutine.close(handle)
	end,
}
local tweenService = {
	Create = function(_self: any, cursor: Frame, _info: TweenInfo, goals: { BackgroundTransparency: number })
		return {
			Cancel = function() end,
			Play = function()
				cursor.BackgroundTransparency = goals.BackgroundTransparency
			end,
		}
	end,
}
installCursorAnim()

local function CreateEditor(): any
	local host = Instance.new("Frame")
	local cursor = Instance.new("Frame", host)
	cursor.Visible = true
	cursor.BackgroundTransparency = 0
	return setmetatable({ GuiElems = { Cursor = cursor }, Editable = true, Editing = true }, { __index = funcs })
end

local function Advance(handle: thread): ()
	assert(pending[handle], "the blink task is scheduled")
	local ok, problem = coroutine.resume(handle)
	assert(ok, problem)
	if coroutine.status(handle) == "dead" then
		pending[handle] = nil
	end
end

local editor, other = CreateEditor(), CreateEditor()
local cursor, otherCursor = editor.GuiElems.Cursor, other.GuiElems.Cursor
editor:CursorAnim(true)
other:CursorAnim(true)
Advance(editor.CursorBlinkTask)
assert(cursor.BackgroundTransparency == 1 and otherCursor.BackgroundTransparency == 0, "the first caret still owns its fade")
Advance(editor.CursorBlinkTask)
assert(cursor.BackgroundTransparency == 0, "the original caret fades back in")
Advance(other.CursorBlinkTask)
assert(otherCursor.BackgroundTransparency == 1 and cursor.BackgroundTransparency == 0, "each caret blinks independently")

local initial = editor.CursorBlinkTask
for _ = 1, 100 do
	editor:CursorAnim(true)
end
assert(not pending[initial] and pending[editor.CursorBlinkTask], "rapid caret motion replaces its pending blink")
editor.Editing = false
editor:CursorAnim(false)
assert(editor.CursorBlinkTask == nil and cursor.BackgroundTransparency == 0, "losing focus leaves a steady caret")
local otherTask = other.CursorBlinkTask
otherCursor.Parent = nil
Advance(otherTask)
assert(other.CursorBlinkTask == nil and not next(pending), "discarded editors leave no scheduled blink")
print("PASS: per-editor cursor tweens, cancellable blink, focus loss and disposal")
