--!strict

do
	local sidesGui = Instance.new("ScreenGui")
	local leftSide = { Hidden = false, Width = 340, Windows = {} }
	local rightSide = { Hidden = false, Width = 340, Windows = {} }
	local alignIndicator = Instance.new("ScreenGui")
	local indicator = Instance.new("Frame", alignIndicator)
	indicator.Name = "Indicator"
	local sideDisplayOrder = 1
	local tweenService = service.TweenService
	local holdSlides, slides = false, {}
	service.TweenService = {
		Create = function(_, main, info, goals)
			local tween = { Start = main.Position, Goal = goals.Position, Info = info, Completed = signal() }
			tween.Completed.Once = tween.Completed.Connect
			function tween:Play()
				table.insert(slides, self)
				if not holdSlides then self:Finish() end
			end
			function tween:Finish()
				if not self.Cancelled then main.Position = self.Goal end
				self.Completed:Fire()
			end
			function tween:Cancel()
				self.Cancelled = true
				self.Completed:Fire()
			end
			return tween
		end,
	}
	local function updateWindows() end
	local funcs = {}

	local visibleWindows, resizeTargets = {}, {}
	local function updateSideSeams() end
	local function sideResizerHook() end
	local function clearResizeCursor() end
	local panelAsset, displayOrder = Lib.PanelAsset, Main.DisplayOrders.SideWindow
	Lib.PanelAsset = function(name) return name end
	Main.DisplayOrders.SideWindow = sideDisplayOrder
	for _, side in { leftSide, rightSide } do
		side.Frame = Instance.new("Frame", sidesGui)
		side.WindowResizer = Instance.new("Frame")
		side.WindowResizer.Name = "WindowResizer"
		side.ResizeCons = {}
	end
