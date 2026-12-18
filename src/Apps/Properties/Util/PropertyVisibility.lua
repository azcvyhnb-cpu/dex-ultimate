--!strict

type Predicate = (any) -> boolean
type Conditions = { [string]: boolean | string | Predicate }
type Rule = { Conditions: Conditions, Service: string?, WithoutChild: string?, Any: boolean? }
local Rules: { [string]: { [string]: Rule } } = {}

local Categories: { [string]: { [string]: Rule } } = {}
local Fallbacks: { [string]: { [string]: Rule } } = {}

local function WhenCategory(class: string, category: string, fields: string, conditions: Conditions, anyMatch: boolean?): ()
	local rule: Rule = { Conditions = conditions, Any = anyMatch }
	local categories = Categories[class] or {}
	categories[category] = rule
	Categories[class] = categories
	local fallback = Fallbacks[class] or {}
	for field in string.gmatch(fields, "%S+") do
		fallback[field] = rule
	end
	Fallbacks[class] = fallback
end

local function OneOf(...: string): Predicate
	local values = { ... }
	return function(value: any): boolean
		return value == nil or table.find(values, value) ~= nil
	end
end

local function Except(...: string | number): Predicate
	local values = { ... }
	return function(value: any): boolean
		return value == nil or table.find(values, value) == nil
	end
end

local function When(class: string, fields: string, conditions: Conditions, service: string?, withoutChild: string?, anyMatch: boolean?): ()
	local group = Rules[class] or {}
	Rules[class] = group
	local rule: Rule = { Conditions = conditions, Service = service, WithoutChild = withoutChild, Any = anyMatch }
	for field in string.gmatch(fields, "%S+") do
		group[field] = rule
	end
end

local DefaultExceptions: { [string]: { string } } = {}

local function DefaultHidden(field: string, exceptions: string): ()
	DefaultExceptions[field] = string.split(exceptions, " ")
end

local OmittedGroups: { [string]: { [string]: boolean } } = {}

local function OmitGroup(class: string, name: string): ()
	local groups = OmittedGroups[class] or {}
	groups[name] = true
	OmittedGroups[class] = groups
end

local Omitted: { [string]: { [string]: boolean } } = {}
local Preferred: { [string]: { [string]: string } } = {}
local Attachments: { [string]: Conditions } = {}

local function Omit(class: string, fields: string): ()
	for field in string.gmatch(fields, "%S+") do
		local classes = Omitted[field] or {}
		classes[class] = true
		Omitted[field] = classes
	end
end

local function Prefer(class: string, replacement: string, legacy: string): ()
	local fields = Preferred[class] or {}
	fields[legacy] = replacement
	Preferred[class] = fields
end

local function Attachment(class: string, conditions: Conditions): ()
	Attachments[class] = conditions
end

local function OutsideViewport(parent: Instance?): boolean
	return parent == nil or parent.ClassName ~= "ViewportFrame"
end

local function StrokeParent(parent: Instance?): boolean
	if not parent then return true end
	local name = parent.ClassName
	return name ~= "TextBox" and name ~= "TextLabel" and name ~= "TextButton"
end

local function Unset(value: any): boolean
	return value == nil
end

local function SurfaceRows(): ()
	local conditions: Conditions = {}
	for _, face in { "Top", "Bottom", "Front", "Back", "Left", "Right" } do
		conditions[face .. "Surface"] = Except("Smooth")
	end
	WhenCategory("BasePart", "Surface", "TopSurface BottomSurface FrontSurface BackSurface LeftSurface RightSurface", conditions, true)
	WhenCategory("BasePart", "Surface Inputs", "", conditions, true)
end

local function StudioFilters(): ()
	Attachment("AlignOrientation", { Mode = "TwoAttachment" })
	Attachment("AlignPosition", { Mode = "TwoAttachment" })
	Attachment("AngularVelocity", { RelativeTo = "Attachment1" })
	Attachment("LinearVelocity", { RelativeTo = "Attachment1" })
	Attachment("Torque", { RelativeTo = "Attachment1" })
	Attachment("VectorForce", { RelativeTo = "Attachment1" })
	DefaultHidden("Capabilities", "Actor AuroraScript BaseRemoteEvent BaseScript BindableEvent BindableFunction Folder GeneratedFolder IntersectOperation Model ModuleScript NegateOperation PartOperation ProceduralModel RemoteEvent RemoteFunction StatusInstance UnionOperation UnreliableRemoteEvent WorldRoot")
	DefaultHidden("Sandboxed", "Actor AuroraScript BaseRemoteEvent BaseScript BindableEvent BindableFunction Folder GeneratedFolder IntersectOperation Model ModuleScript NegateOperation PartOperation ProceduralModel RemoteEvent RemoteFunction StatusInstance UnionOperation UnreliableRemoteEvent WorldRoot")
	Omit("AudioDeviceInput", "AccessType")
	Omit("BillboardGui", "DistanceLowerLimit DistanceStep DistanceUpperLimit")
	Omit("CanvasGroup", "ClipsDescendants")
	Omit("CoreScript", "Disabled")
	Omit("HapticEffect", "WaveformData")
	Omit("Humanoid", "CollisionType")
	Omit("HumanoidDescription", "EmotesDataInternal EquippedEmotesDataInternal")
	Omit("IKControl", "EndEffectorOffset")
	Omit("Lighting", "ExtendLightRangeTo120 Technology")
	Omit("LocalScript", "RunContext")
	Omit("Path2D", "Transparency")
	Omit("PhysicsActivitySensor", "Position Size UpdateType")
	Omit("Player", "HasVerifiedBadge")
	Omit("Script", "LinkedSource")
	Omit("SoundService", "DiffractionEnabled OcclusionEnabled ReverbEnabled")
	Omit("SwimController", "AccelerationTime BalanceRigidityEnabled")
	Omit("TestService", "IsPhysicsEnvironmentalThrottled")
	Omit("Texture", "UVOffset UVScale")
	Omit("Workspace", "CollisionGroupData CollisionGroups LevelOfDetail")
	Omit("WorldModel", "CollisionGroupData")
	OmitGroup("DigitsRigDescription", "Range")
	OmitGroup("DigitsRigDescription", "Size")
	OmitGroup("HumanoidRigDescription", "Range")
	OmitGroup("HumanoidRigDescription", "Size")
	Prefer("AdGui", "FallbackImageContent", "FallbackImage")
	Prefer("Animation", "AnimationContent", "AnimationId")
	Prefer("AudioPlayer", "AudioContent", "Asset")
	Prefer("BackpackItem", "TextureContent", "TextureId")
	Prefer("BaseScript", "Enabled", "Disabled")
	Prefer("BaseWrap", "CageMeshContent", "CageMeshId")
	Prefer("Beam", "TextureContent", "Texture")
	Prefer("CharacterMesh", "BaseTextureContent", "BaseTextureId")
	Prefer("CharacterMesh", "MeshContent", "MeshId")
	Prefer("CharacterMesh", "OverlayTextureContent", "OverlayTextureId")
	Prefer("ClickDetector", "CursorIconContent", "CursorIcon")
	Prefer("Decal", "ColorMapContent", "ColorMap")
	Prefer("Decal", "ColorMapContent", "Texture")
	Prefer("Decal", "ColorMapContent", "TextureContent")
	Prefer("Decal", "MetalnessMapContent", "MetalnessMap")
	Prefer("Decal", "NormalMapContent", "NormalMap")
	Prefer("Decal", "RoughnessMapContent", "RoughnessMap")
	Prefer("DragDetector", "ActivatedCursorIconContent", "ActivatedCursorIcon")
	Prefer("FileMesh", "MeshContent", "MeshId")
	Prefer("FileMesh", "TextureContent", "TextureId")
	Prefer("Flag", "TextureContent", "TextureId")
	Prefer("HopperBin", "TextureContent", "TextureId")
	Prefer("ImageButton", "HoverImageContent", "HoverImage")
	Prefer("ImageButton", "ImageContent", "Image")
	Prefer("ImageButton", "PressedImageContent", "PressedImage")
	Prefer("ImageHandleAdornment", "ImageContent", "Image")
	Prefer("ImageLabel", "ImageContent", "Image")
	Prefer("MaterialVariant", "ColorMapContent", "ColorMap")
	Prefer("MaterialVariant", "MetalnessMapContent", "MetalnessMap")
	Prefer("MaterialVariant", "NormalMapContent", "NormalMap")
	Prefer("MaterialVariant", "RoughnessMapContent", "RoughnessMap")
	Prefer("MeshPart", "MeshContent", "MeshID")
	Prefer("MeshPart", "MeshContent", "MeshId")
	Prefer("MeshPart", "TextureContent", "TextureID")
	Prefer("Mouse", "IconContent", "Icon")
	Prefer("Pants", "PantsTemplateContent", "PantsTemplate")
	Prefer("ParticleEmitter", "TextureContent", "Texture")
	Prefer("PlayerMouse", "IconContent", "Icon")
	Prefer("PluginMouse", "IconContent", "Icon")
	Prefer("PluginToolbarButton", "IconContent", "Icon")
	Prefer("ScreenshotHud", "CameraButtonIconContent", "CameraButtonIcon")
	Prefer("ScrollingFrame", "BottomImageContent", "BottomImage")
	Prefer("ScrollingFrame", "MidImageContent", "MidImage")
	Prefer("ScrollingFrame", "TopImageContent", "TopImage")
	Prefer("Shirt", "ShirtTemplateContent", "ShirtTemplate")
	Prefer("ShirtGraphic", "TextureContent", "Graphic")
	Prefer("Sky", "MoonTextureContent", "MoonTextureId")
	Prefer("Sky", "SkyboxBackContent", "SkyboxBk")
	Prefer("Sky", "SkyboxDownContent", "SkyboxDn")
	Prefer("Sky", "SkyboxFrontContent", "SkyboxFt")
	Prefer("Sky", "SkyboxLeftContent", "SkyboxLf")
	Prefer("Sky", "SkyboxRightContent", "SkyboxRt")
	Prefer("Sky", "SkyboxUpContent", "SkyboxUp")
	Prefer("Sky", "SunTextureContent", "SunTextureId")
	Prefer("Sound", "AudioContent", "SoundId")
	Prefer("SpecialMesh", "MeshContent", "MeshId")
	Prefer("SpecialMesh", "TextureContent", "TextureId")
	Prefer("SurfaceAppearance", "ColorMapContent", "ColorMap")
	Prefer("SurfaceAppearance", "MetalnessMapContent", "MetalnessMap")
	Prefer("SurfaceAppearance", "NormalMapContent", "NormalMap")
	Prefer("SurfaceAppearance", "RoughnessMapContent", "RoughnessMap")
	Prefer("TerrainDetail", "ColorMapContent", "ColorMap")
	Prefer("TerrainDetail", "MetalnessMapContent", "MetalnessMap")
	Prefer("TerrainDetail", "NormalMapContent", "NormalMap")
	Prefer("TerrainDetail", "RoughnessMapContent", "RoughnessMap")
	Prefer("Texture", "ColorMapContent", "ColorMap")
	Prefer("Texture", "ColorMapContent", "Texture")
	Prefer("Texture", "ColorMapContent", "TextureContent")
	Prefer("Texture", "MetalnessMapContent", "MetalnessMap")
	Prefer("Texture", "NormalMapContent", "NormalMap")
	Prefer("Texture", "RoughnessMapContent", "RoughnessMap")
	Prefer("Tool", "TextureContent", "TextureId")
	Prefer("Trail", "TextureContent", "Texture")
	Prefer("UIDragDetector", "ActivatedCursorIconContent", "ActivatedCursorIcon")
	Prefer("UIDragDetector", "CursorIconContent", "CursorIcon")
	Prefer("UserInputService", "MouseIconContent", "MouseIcon")
	Prefer("WrapLayer", "ReferenceMeshContent", "ReferenceMeshId")
	SurfaceRows()
	When("AirController", "BalanceMaxTorque BalanceSpeed", { BalanceRigidityEnabled = false })
	When("AngularVelocity", "ReactionTorqueEnabled", { RelativeTo = "Attachment1" })
	When("AudioEmitter", "DistanceAttenuation", { DistanceAttenuationMode = "Custom" })
	When("AudioEmitter", "DistanceAttenuationBounds", { DistanceAttenuationMode = Except("Custom") })
	When("AudioEmitter", "PositionInstance", { PositionType = "Instance" })
	When("AudioFilter", "Gain", { FilterType = OneOf("Peak", "LowShelf", "HighShelf") })
	When("AudioFilter", "Q", { FilterType = Except("LowShelf", "HighShelf", "Lowpass6dB") })
	When("AudioListener", "PositionInstance", { PositionType = "Instance" })
	When("BasePart", "CanQuery", { CanCollide = false })
	When("Beam", "Brightness", { LightInfluence = Except(1) })
	When("BillboardGui", "Brightness", { AlwaysOnTop = false, LightInfluence = Except(1) })
	When("Camera", "DiagonalFieldOfView FieldOfView FieldOfViewMode MaxAxisFieldOfView", { ProjectionType = Except("Orthographic") })
	When("Camera", "OrthographicMode OrthographicSize", { ProjectionType = "Orthographic" })
	When("ClimbController", "BalanceMaxTorque BalanceSpeed", { BalanceRigidityEnabled = false })
	When("ControllerPartSensor", "LadderSearchHeight LadderSearchOffset", { SensorMode = OneOf("Ladder", "ClassicLadder") })
	When("DragDetector", "TrackballRadialPullFactor TrackballRollFactor", { DragStyle = "RotateTrackball" })
	When("FollowTwistBoneBehavior", "Axis", { AxisMode = Except("StartToEndBone") })
	When("FollowTwistBoneBehavior", "EndBone StartBone", { AxisMode = "StartToEndBone" })
	When("GroundController", "BalanceMaxTorque BalanceSpeed", { BalanceRigidityEnabled = false })
	When("GuiBase2d", "SelectionBehaviorDown SelectionBehaviorLeft SelectionBehaviorRight SelectionBehaviorUp", { SelectionGroup = true })
	When("Humanoid", "JumpHeight", { UseJumpPower = false })
	When("Humanoid", "JumpPower", { UseJumpPower = true })
	When("ImageButton", "SliceCenter SliceScale", { ScaleType = "Slice" })
	When("ImageButton", "TileSize", { ScaleType = "Tile" })
	When("ImageLabel", "SliceCenter SliceScale", { ScaleType = "Slice" })
	When("ImageLabel", "TileSize", { ScaleType = "Tile" })
	When("Lighting", "FogColor FogEnd FogStart", {  }, nil, "Atmosphere")
	When("Lighting", "ShadowSoftness", { LightingStyle = "Realistic" })
	When("LineForce", "MaxForce", { InverseSquareLaw = true })
	When("LinearVelocity", "ReactionForceEnabled", { RelativeTo = "Attachment1" })
	When("Model", "WorldPivot", { PrimaryPart = Unset })
	When("ParticleEmitter", "BaseWarpStrength WarpContent WarpRotSpeed WarpRotation WarpScrollSpeedX WarpScrollSpeedY WarpSize WarpSquash", { WarpEnabled = true })
	When("ParticleEmitter", "Brightness", { LightInfluence = Except(1) })
	When("ParticleEmitter", "DetailContent DetailRotSpeed DetailRotation DetailScrollSpeedX DetailScrollSpeedY DetailSize DetailSquash", { DetailEnabled = true })
	When("ParticleEmitter", "DetailWarpStrength", { DetailEnabled = true, WarpEnabled = true })
	When("ParticleEmitter", "ShapePartial", { Shape = Except("Box") })
	When("ParticleEmitter2D", "BaseWarpStrength WarpContent WarpRotSpeed WarpRotation WarpScrollSpeedX WarpScrollSpeedY WarpSize WarpSquash", { WarpEnabled = true })
	When("ParticleEmitter2D", "DetailContent DetailRotSpeed DetailRotation DetailScrollSpeedX DetailScrollSpeedY DetailSize DetailSquash", { DetailEnabled = true })
	When("ParticleEmitter2D", "DetailWarpStrength", { DetailEnabled = true, WarpEnabled = true })
	When("Sky", "CelestialBodiesShown MoonAngularSize MoonTextureContent SkyboxOrientation StarCount SunAngularSize SunTextureContent", { Parent = OutsideViewport })
	When("Sound", "LoopRegion PlaybackRegion", { PlaybackRegionsEnabled = true })
	When("StarterPlayer", "CharacterJumpHeight", { CharacterUseJumpPower = false })
	When("StarterPlayer", "CharacterJumpPower", { CharacterUseJumpPower = true })
	When("SurfaceGui", "Brightness", { AlwaysOnTop = false, LightInfluence = Except(1) })
	When("SurfaceGui", "CanvasSize", { SizingMode = "FixedSize" })
	When("SurfaceGui", "PixelsPerStud", { SizingMode = "PixelsPerStud" })
	When("Trail", "Brightness", { LightInfluence = Except(1) })
	When("UIDragDetector", "DragAxis", { DragStyle = "TranslateLine" })
	When("UIFlexItem", "GrowRatio ShrinkRatio", { FlexMode = "Custom" })
	When("UIShadow", "Inset Spread", { Mode = "Shape" })
	When("UIShadow", "ShowBehindParent", { Inset = false, Mode = "Shape" })
	When("UIStroke", "BorderOffset BorderStrokePosition ZIndex", { ApplyStrokeMode = "Border", Parent = StrokeParent }, nil, nil, true)
	When("VideoDisplay", "SliceCenter SliceScale", { ScaleType = "Slice" })
	When("VideoDisplay", "TileSize", { ScaleType = "Tile" })
	When("VideoPlayer", "AutoPlayInStudio", { AutoLoadInStudio = true })
	When("ViewportCamera", "DiagonalFieldOfView FieldOfView FieldOfViewMode MaxAxisFieldOfView", { ProjectionType = Except("Orthographic") })
	When("ViewportCamera", "OrthographicMode OrthographicSize", { ProjectionType = "Orthographic" })
	When("Workspace", "EnableSLIMAvatars ModelStreamingBehavior StreamingAdaptiveRadius StreamingIntegrityMode StreamingMinRadius", { StreamingEnabled = true })
	When("Workspace", "StreamOutBehavior StreamingTargetRadius", { StreamingAdaptiveRadius = false, StreamingEnabled = true })
	WhenCategory("BallSocketConstraint", "Limits", "Restitution UpperAngle TwistLimitsEnabled", { LimitsEnabled = true })
	WhenCategory("BallSocketConstraint", "TwistLimits", "TwistLowerAngle TwistUpperAngle", { LimitsEnabled = true, TwistLimitsEnabled = true })
	WhenCategory("CylindricalConstraint", "AngularLimits", "LowerAngle UpperAngle AngularRestitution", { AngularLimitsEnabled = true })
	WhenCategory("CylindricalConstraint", "AngularMotor", "MotorMaxAngularAcceleration MotorMaxTorque AngularVelocity", { AngularActuatorType = "Motor" })
	WhenCategory("CylindricalConstraint", "AngularServo", "AngularResponsiveness AngularSpeed ServoMaxTorque TargetAngle", { AngularActuatorType = "Servo" })
	WhenCategory("HingeConstraint", "Limits", "LowerAngle UpperAngle Restitution", { LimitsEnabled = true })
	WhenCategory("HingeConstraint", "Motor", "MotorMaxAcceleration MotorMaxTorque AngularVelocity", { ActuatorType = "Motor" })
	WhenCategory("HingeConstraint", "Servo", "AngularResponsiveness AngularSpeed ServoMaxTorque TargetAngle", { ActuatorType = "Servo" })
	WhenCategory("RodConstraint", "Limits", "LimitAngle0 LimitAngle1", { LimitsEnabled = true })
	WhenCategory("RopeConstraint", "Winch", "WinchForce WinchResponsiveness WinchSpeed WinchTarget", { WinchEnabled = true })
	WhenCategory("SlidingBallConstraint", "Limits", "LowerLimit UpperLimit Restitution", { LimitsEnabled = true })
	WhenCategory("SlidingBallConstraint", "Motor", "MotorMaxAcceleration MotorMaxForce Velocity", { ActuatorType = "Motor" })
	WhenCategory("SlidingBallConstraint", "Servo", "LinearResponsiveness ServoMaxForce Speed TargetPosition", { ActuatorType = "Servo" })
	WhenCategory("SpringConstraint", "Limits", "MinLength MaxLength", { LimitsEnabled = true })
	WhenCategory("TorsionSpringConstraint", "Limits", "MaxAngle Restitution", { LimitsEnabled = true })
	WhenCategory("UniversalConstraint", "Limits", "MaxAngle Restitution", { LimitsEnabled = true })
end
StudioFilters()

for _, class in { "Sound", "AudioEmitter", "AudioListener" } do
	When(class, "AcousticSimulationEnabled", { AcousticSimulationEnabled = true }, "SoundService")
end

When("StarterPlayer", "CreateDefaultPlayerModule", { PlayerScriptsUseInputActionSystem = "Enabled" }, "Workspace")

WhenCategory("DragDetector", "Physics Response", "ApplyAtCenterOfMass MaxForce MaxTorque Responsiveness", {
	ResponseStyle = "Physical",
})
When("ParticleEmitter", "FlipbookMode FlipbookStartRandom FlipbookBlendFrames", { FlipbookLayout = Except("None") })
When("ParticleEmitter", "FlipbookFramerate", { FlipbookLayout = Except("None"), FlipbookMode = Except("OneShot") })
When("ParticleEmitter", "FlipbookSizeX FlipbookSizeY", { FlipbookLayout = "Custom" })

WhenCategory("AlignOrientation", "Compliance", "MaxAngularVelocity MaxTorque Responsiveness", { RigidityEnabled = false })
When("AlignOrientation", "CFrame PrimaryAxis SecondaryAxis", { Mode = "OneAttachment" })
When("AlignOrientation", "LookAtPosition", { Mode = "OneAttachment", AlignType = "PrimaryAxisLookAt" })
When("AlignPosition", "Position", { Mode = "OneAttachment" })
WhenCategory("AlignPosition", "Compliance", "ForceLimitMode MaxVelocity Responsiveness", { RigidityEnabled = false })
When("AlignPosition", "MaxAxesForce ForceRelativeTo", { RigidityEnabled = false, ForceLimitMode = "PerAxis" })
When("AlignPosition", "MaxForce", { RigidityEnabled = false, ForceLimitMode = "Magnitude" })
WhenCategory("LinearVelocity", "Line", "LineDirection LineVelocity", { VelocityConstraintMode = "Line" })
WhenCategory("LinearVelocity", "Plane", "PlaneVelocity PrimaryTangentAxis SecondaryTangentAxis", { VelocityConstraintMode = "Plane" })
WhenCategory("LinearVelocity", "Vector", "VectorVelocity", { VelocityConstraintMode = "Vector" })
WhenCategory("LinearVelocity", "Limits", "ForceLimitMode", { ForceLimitsEnabled = true })
When("LinearVelocity", "MaxForce", { ForceLimitsEnabled = true, ForceLimitMode = "Magnitude" })
When("LinearVelocity", "MaxAxesForce", {
	ForceLimitsEnabled = true, ForceLimitMode = "PerAxis", VelocityConstraintMode = "Vector",
})
When("LinearVelocity", "MaxPlanarAxesForce", {
	ForceLimitsEnabled = true, ForceLimitMode = "PerAxis", VelocityConstraintMode = "Plane",
})

local function Read(object: any, key: string): any
	return object[key]
end

local function FindChild(object: any, class: string): Instance?
	return object:FindFirstChildOfClass(class)
end

local function Matches(object: any, rule: Rule): boolean
	if rule.WithoutChild then
		local ok, child = pcall(FindChild, object, rule.WithoutChild)
		if ok and child then return false end
	end
	for key, expected in rule.Conditions do
		local ok, value = pcall(Read, object, key)
		if not ok then
			if rule.Any then return true end
			continue
		end
		if typeof(value) == "EnumItem" then value = value.Name end
		local matches = if type(expected) == "function" then expected(value) else value == nil or value == expected
		if rule.Any then
			if matches then return true end
		elseif not matches then
			return false
		end
	end
	return not rule.Any
end

local function ConnectFields(object: any, changed: (string) -> ()): RBXScriptConnection
	return object.Changed:Connect(changed)
end

local function Connect(object: any, key: string, changed: () -> ()): RBXScriptConnection
	return object:GetPropertyChangedSignal(key):Connect(changed)
end

local function Create(services: any, refresh: () -> ()): any
	local hidden, connections = {}, {}
	local generation = 0

	local function Clear(): ()
		generation += 1
		for _, connection in connections do connection:Disconnect() end
		table.clear(connections)
		table.clear(hidden)
	end

	local function Bind(props: { any }, classLists: any, showDeprecated: boolean?): ()
		local groups, dependencies, present = {}, {}, {}
		local function Watch(class: string, objects: { any }, conditions: Conditions): ()
			local dependency = dependencies[class] or { Objects = objects, Keys = {} }
			dependencies[class] = dependency
			for key in conditions do dependency.Keys[key] = true end
		end
		for _, prop in props do
			if Preferred[prop.Class] and not prop.IsAttribute and not prop.SpecialRow then
				local fields = present[prop.Class] or {}
				fields[prop.Name] = true
				present[prop.Class] = fields
			end
		end
		for _, prop in props do
			if prop.IsAttribute or prop.SpecialRow then continue end
			local exceptions = DefaultExceptions[prop.Name]
			if exceptions and prop.Class == "Instance" then
				local hide = true
				for _, class in exceptions do
					if classLists[class] then
						hide = false
						break
					end
				end
				if hide then
					hidden[prop] = true
					continue
				end
			end
			local omittedGroups = OmittedGroups[prop.Class]
			if omittedGroups and omittedGroups[prop.Category] then
				hidden[prop] = true
				continue
			end
			local omitted = Omitted[prop.Name]
			if omitted and not (showDeprecated and prop.Tags and prop.Tags.Deprecated) then
				local objects = classLists[prop.Class]
				for class in omitted do
					if class == prop.Class or (objects and objects == classLists[class]) then
						hidden[prop] = true
						break
					end
				end
				if hidden[prop] then continue end
			end
			local preferred = Preferred[prop.Class]
			local replacement = preferred and preferred[prop.Name]
			if replacement and not showDeprecated and present[prop.Class][replacement] then
				hidden[prop] = true
				continue
			end
			local rules = Rules[prop.Class]
			local rule = rules and rules[prop.Name]
			if not rule then
				local categories = Categories[prop.Class]
				if categories then
					local category = prop.Category
					rule = categories[category]
					if not rule and (not category or category == "" or category == "Other") then
						rule = Fallbacks[prop.Class][prop.Name]
					end
				end
			end
			if prop.Name == "Attachment1" and prop.Class == "Constraint" then
				local objects = classLists.Constraint
				if objects and #objects > 0 then
					local count = 0
					for class in Attachments do
						local list = classLists[class]
						if list then count += #list end
					end
					if count == #objects then
						local attachmentRule: Rule = { Conditions = {} }
						local candidates = {}
						for class, conditions in Attachments do
							local list = classLists[class]
							if not list then continue end
							table.insert(candidates, { Objects = list, Rule = { Conditions = conditions } })
							Watch(class, list, conditions)
						end
						groups[attachmentRule] = { Candidates = candidates, Fields = { prop } }
					end
				end
				continue
			end
			if not rule then continue end
			local group = groups[rule]
			if not group then
				local objects = classLists[prop.Class]
				if rule.Service then
					local ok, service = pcall(Read, services, rule.Service)
					if not ok or not service then continue end
					objects = { service }
				end
				if not objects or #objects == 0 then continue end
				group = { Candidates = { { Objects = objects, Rule = rule } }, Fields = {} }
				groups[rule] = group
				Watch(rule.Service or prop.Class, objects, rule.Conditions)
			end
			table.insert(group.Fields, prop)
		end
		if not next(groups) then return end

		local function Evaluate(): boolean
			local changed = false
			for rule, group in groups do
				local hide = true
				for _, candidate in group.Candidates do
					for _, object in candidate.Objects do
						if Matches(object, candidate.Rule) then
							hide = false
							break
						end
					end
					if not hide then break end
				end
				for _, prop in group.Fields do
					if hidden[prop] ~= hide then
						hidden[prop] = hide
						changed = true
					end
				end
			end
			return changed
		end

		local current, queued = generation, false
		local function Changed(): ()
			if queued or current ~= generation then return end
			queued = true
			task.defer(function()
				queued = false
				if current == generation and Evaluate() then refresh() end
			end)
		end

		for rule, group in groups do
			local class = rule.WithoutChild
			if not class then continue end
			local function ChildChanged(child: Instance): ()
				if child.ClassName == class then Changed() end
			end
			for _, object in group.Candidates[1].Objects do
				table.insert(connections, object.ChildAdded:Connect(ChildChanged))
				table.insert(connections, object.ChildRemoved:Connect(ChildChanged))
			end
		end

		for class, dependency in dependencies do
			local function FieldChanged(key: string): ()
				if dependency.Keys[key] then Changed() end
			end
			for _, object in dependency.Objects do
				if class == "BasePart" and dependency.Keys.TopSurface then
					local ok, connection = pcall(ConnectFields, object, FieldChanged)
					if ok and connection then
						table.insert(connections, connection)
						continue
					end
				end
				for key in dependency.Keys do
					local ok, connection = pcall(Connect, object, key, Changed)
					if ok and connection then table.insert(connections, connection) end
				end
			end
		end
		Evaluate()
	end

	return table.freeze({ Hidden = hidden, Bind = Bind, Clear = Clear })
end

local function Main()
	return table.freeze({ Create = Create })
end

return table.freeze({ Main = Main })
