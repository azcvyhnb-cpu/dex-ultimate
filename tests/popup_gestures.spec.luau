--!strict

do
	local input = service.UserInputService
	local popup = Apps.StudioPopup.Open("Test", 220)
	local holder = popup.panel.Parent
	local close
	for _, item in popup.gui:GetDescendants() do
		if item.Name == "Close" then close = item break end
	end
	assert(close)
	local title = close.Parent
	local function pointer(kind: string, x: number, y: number): any
		return { UserInputType = Enum.UserInputType[kind], Position = vector.create(x, y, 0) }
	end
	local finger = pointer("Touch", 100, 100)
	local other = pointer("Touch", 220, 100)
	title.InputBegan:Fire(finger)
	title.InputBegan:Fire(other)
	input.InputChanged:Fire(pointer("MouseMovement", 440, 295))
	input.InputEnded:Fire(other)
	assert(holder.Position == UDim2.fromScale(0.5, 0.5), "only the original touch can move a dialog")
	finger.Position = vector.create(140, 120, 0)
	input.InputChanged:Fire(finger)
	local at = UDim2.new(0.5, 40, 0.5, 20)
	assert(holder.Position == at)
	input.WindowFocusReleased:Fire()
	finger.Position = vector.create(230, 210, 0)
	input.InputChanged:Fire(finger)
	assert(holder.Position == at, "focus loss cancels a popup drag")
	title.InputBegan:Fire(pointer("MouseButton1", 100, 50))
	input.InputChanged:Fire(pointer("MouseMovement", -3000, 4000))
	local size = holder.Parent.AbsoluteSize
	assert(holder.Position.X.Offset >= -(size.X - 520) / 2 and holder.Position.Y.Offset <= (size.Y - 220) / 2)
	input.InputEnded:Fire(pointer("MouseButton1", 200, 200))
	local released = holder.Position
	input.InputChanged:Fire(pointer("MouseMovement", 400, 400))
	assert(holder.Position == released, "mouse releases may have a different input object")
	popup.gui.ViewportSize = Vector2.new(320, 240)
	holder.Parent:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	assert(math.abs(holder.Position.X.Offset) <= 6 and math.abs(holder.Position.Y.Offset) <= 55,
		"resizing the viewport keeps the scaled dialog on screen")
	title.InputBegan:Fire(finger)
	local before = holder.Position
	local nextPopup = Apps.StudioPopup.Open("New", 182, true)
	finger.Position = vector.create(200, 200, 0)
	input.InputChanged:Fire(finger)
	assert(holder.Position == before, "dismissed popup releases global input before deferred destruction")
	close.Activated:Fire()
	assert(nextPopup.isOpen(), "queued close from a previous popup cannot dismiss its replacement")
	nextPopup.close()
	print("PASS: popup input ownership, focus loss, viewport bounds, drag teardown and stale close")
end
