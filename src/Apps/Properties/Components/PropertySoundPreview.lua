--!strict

local STEPS = 1000
local HANDLE_WIDTH = 9
local HANDLE_SPAN = HANDLE_WIDTH + 2
local HANDLE_CENTER = math.floor(HANDLE_SPAN / 2)
local IDLE_COLOR = Color3.fromRGB(53, 55, 65)
local HELD_COLOR = Color3.fromRGB(51, 95, 255)

local function Disconnect(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function Create(properties: any, main: any, services: any): any
	local preview = {}
	local row, source, sound
	local playing = false
	local pendingSeek: number? = nil
	local lastStep: number? = nil
	local frame: RBXScriptConnection? = nil
	local rowConnections, sourceConnections, dragConnections = {}, {}, {}
	local drag
	local inputService = services.UserInputService

	local function Position(): number
		if drag then return drag.Step end
		if pendingSeek then return pendingSeek end
		if not sound or sound.TimeLength <= 0 then return 0 end
		return math.clamp(math.floor(STEPS * sound.TimePosition / sound.TimeLength), 0, STEPS)
	end

	local function PaintPosition(): ()
		if not row then return end
		local step = Position()
		if step == lastStep then return end
		lastStep = step
		row.GuiElems.SoundPreviewSlider.Position = UDim2.fromScale(step / STEPS, 0)
	end

	local function Sync(): ()
		if row and playing and not drag and sound.IsLoaded then
			if not frame then
				frame = services.RunService.RenderStepped:Connect(function()
					if not row or not playing or drag then return end
					if not sound.Playing and not sound.IsPlaying then
						playing = false
						pendingSeek = nil
						sound.TimePosition = 0
						Sync()
						return
					end
					PaintPosition()
				end)
			end
		elseif frame then
			frame:Disconnect()
			frame = nil
		end
		if row then
			row.GuiElems.SoundPreviewSlider.BackgroundColor3 = if drag then HELD_COLOR else IDLE_COLOR
			local icon = row.GuiElems.SoundPreview.ControlButton.Icon
			main.MiscIcons:DisplayByKey(icon, playing and "Pause" or "Play")
			PaintPosition()
		end
	end

	local function ApplySeek(): ()
		if pendingSeek and sound.TimeLength > 0 then
			sound.TimePosition = pendingSeek / STEPS * sound.TimeLength
			pendingSeek = nil
		end
	end

	local function Resume(): ()
		if pendingSeek == STEPS or (sound.TimeLength > 0 and sound.TimePosition >= sound.TimeLength) then
			pendingSeek = nil
			sound.TimePosition = 0
		end
		if sound.TimePosition == 0 then
			sound:Play()
		else
			sound:Resume()
		end
	end

	local function FinishDrag(commit: boolean): ()
		if not drag then return end
		local step = drag.Step
		drag = nil
		Disconnect(dragConnections)
		if commit then
			pendingSeek = step
			ApplySeek()
		end
		if playing and commit and step == STEPS then
			playing = false
			pendingSeek = nil
			sound:Stop()
		elseif playing then
			Resume()
		end
		Sync()
	end

	function preview.Reset(): ()
		drag = nil
		playing = false
		pendingSeek = nil
		Disconnect(dragConnections)
		Disconnect(sourceConnections)
		local old = sound
		source, sound = nil, nil
		properties.PreviewSound = nil
		if old then old:Destroy() end
		Sync()
	end

	local function Prepare(target: Sound): boolean
		if source == target and sound.SoundId == target.SoundId then return true end
		preview.Reset()
		if target.SoundId == "" then return false end
		local player = Instance.new("Sound")
		player.Name = "Preview"
		source, sound = target, player
		properties.PreviewSound = player

		local function UpdateSettings(): ()
			if sound ~= player then return end
			player.Volume = target.Volume
			player.PlaybackSpeed = target.PlaybackSpeed
		end
		local function Invalidate(): ()
			if sound == player then preview.Reset() end
		end
		local function Finished(): ()
			if sound ~= player or drag then return end
			playing = false
			pendingSeek = nil
			if player.Playing then player:Stop() end
			player.TimePosition = 0
			Sync()
		end
		sourceConnections = {
			target.Destroying:Connect(Invalidate),
			target:GetPropertyChangedSignal("SoundId"):Connect(Invalidate),
			target:GetPropertyChangedSignal("Volume"):Connect(UpdateSettings),
			target:GetPropertyChangedSignal("PlaybackSpeed"):Connect(UpdateSettings),
			player.Ended:Connect(Finished),
			player.Stopped:Connect(function()
				if not player.Playing then Finished() end
			end),
			player.Loaded:Connect(function()
				if sound ~= player then return end
				ApplySeek()
				Sync()
			end),
			player.Paused:Connect(function()
				if sound == player and playing and not drag and not player.Playing then
					playing = false
					Sync()
				end
			end),
		}
		UpdateSettings()
		player.SoundId = target.SoundId
		player.Parent = properties.Window.Gui
		if not player.IsLoaded then
			local provider, id = services.ContentProvider, target.SoundId
			local function CheckStatus(status: Enum.AssetFetchStatus): ()
				if not player.IsLoaded and (status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut) then
					Invalidate()
				end
			end
			local ok, signal = pcall(function()
				return provider:GetAssetFetchStatusChangedSignal(id)
			end)
			if ok and signal then
				table.insert(sourceConnections, signal:Connect(CheckStatus))
			end
		end
		return sound == player
	end

	function preview.Set(target: any, noPlay: boolean?): ()
		if not target then
			playing = false
			FinishDrag(false)
			if sound then sound:Pause() end
		elseif Prepare(target) and not noPlay and not drag and not playing then
			playing = true
			Resume()
		end
		Sync()
	end

	local function BeginDrag(input: InputObject): ()
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if drag or not row or (not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1) then return end
		local line = row.GuiElems.SoundPreview.TimeLine
		local width = line.AbsoluteSize.X - HANDLE_SPAN
		local x = input.Position.X - line.AbsolutePosition.X
		if width <= 0 or x < 0 or x >= line.AbsoluteSize.X then return end
		local relative = x - HANDLE_CENTER
		local target = properties.FindFirstObjWhichIsA("Sound")
		if not target or not Prepare(target) then return end
		local step = Position()
		local offset = relative - step / STEPS * width
		if math.abs(offset) > HANDLE_WIDTH / 2 then offset = 0 end
		local gesture = { Step = step }
		drag = gesture
		if playing then sound:Pause() end

		local function Move(point: InputObject): ()
			local span = line.AbsoluteSize.X - HANDLE_SPAN
			if span <= 0 then return end
			local fraction = (point.Position.X - line.AbsolutePosition.X - HANDLE_CENTER - offset) / span
			gesture.Step = math.round(math.clamp(fraction, 0, 1) * STEPS)
			PaintPosition()
		end
		Move(input)
		Sync()
		dragConnections = {
			inputService.InputChanged:Connect(function(changed)
				if drag ~= gesture then return end
				if (touch and changed == input) or (not touch and changed.UserInputType == Enum.UserInputType.MouseMovement) then
					Move(changed)
				end
			end),
			inputService.InputEnded:Connect(function(ended)
				if drag ~= gesture then return end
				if touch and ended ~= input then return end
				if not touch and ended.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
				local commit = ended.UserInputState ~= Enum.UserInputState.Cancel
				if commit and touch then Move(ended) end
				FinishDrag(commit)
			end),
			inputService.WindowFocusReleased:Connect(function()
				if drag == gesture then FinishDrag(false) end
			end),
		}
	end

	function preview.Bind(entry: any?): ()
		if row == entry then return end
		Disconnect(rowConnections)
		if row and drag then row.GuiElems.SoundPreviewSlider.BackgroundColor3 = IDLE_COLOR end
		row = nil
		FinishDrag(false)
		row = entry
		lastStep = nil
		if entry then
			local controls = entry.GuiElems.SoundPreview
			rowConnections = {
				controls.ControlButton.Activated:Connect(function()
					if row ~= entry or drag then return end
					if playing then
						preview.Set(false)
					else
						preview.Set(properties.FindFirstObjWhichIsA("Sound"))
					end
				end),
				controls.InputBegan:Connect(function(input)
					if row == entry then BeginDrag(input) end
				end),
			}
		end
		Sync()
	end

	function preview.GetEntry(): any?
		return row
	end

	function preview.Select(target: Sound?): ()
		if source and source ~= target then preview.Reset() end
	end

	return table.freeze(preview)
end

local function CreateModule()
	return table.freeze({ Create = Create })
end

return table.freeze({ Main = CreateModule })
