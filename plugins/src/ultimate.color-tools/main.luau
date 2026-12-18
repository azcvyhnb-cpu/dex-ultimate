-- Dex Ultimate: ColorSpace (sRGB / Linear / XYZ / OKLAB / OKLCH) & WCAG Contrast
-- Powered by EthosDex colorSpace

local plugin = ...
local LPH_OBFUSCATED = false
local ColorSpace = (function()
--!strict

if not LPH_OBFUSCATED then
	local env = getfenv()
	env.LPH_ATTRIBUTES = env.LPH_ATTRIBUTES
		or function()
		end
	env.VM = env.VM
		or function(...)
			return ...
		end
	env.PRESET = env.PRESET
		or function(...)
			return ...
		end
	env.ERROR_HANDLING = env.ERROR_HANDLING
		or function(...)
			return ...
		end
end

local Contrast = (function()
--!strict

export type Result = {
	ratio: number,
	normalTextAA: boolean,
	normalTextAAA: boolean,
	largeTextAA: boolean,
	largeTextAAA: boolean,
	uiAA: boolean,
}

local NORMAL_TEXT_AA_RATIO = 4.5
local NORMAL_TEXT_AAA_RATIO = 7
local LARGE_TEXT_AA_RATIO = 3
local LARGE_TEXT_AAA_RATIO = 4.5
local UI_AA_RATIO = 3

local function RelativeLuminance(red: number, green: number, blue: number): number
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return 0.2126 * red + 0.7152 * green + 0.0722 * blue
end

local function Check(firstLuminance: number, secondLuminance: number): Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local lighter = math.max(firstLuminance, secondLuminance)
	local darker = math.min(firstLuminance, secondLuminance)
	local ratio = (lighter + 0.05) / (darker + 0.05)

	return {
		ratio = ratio,
		normalTextAA = ratio >= NORMAL_TEXT_AA_RATIO,
		normalTextAAA = ratio >= NORMAL_TEXT_AAA_RATIO,
		largeTextAA = ratio >= LARGE_TEXT_AA_RATIO,
		largeTextAAA = ratio >= LARGE_TEXT_AAA_RATIO,
		uiAA = ratio >= UI_AA_RATIO,
	}
end

return {
	RelativeLuminance = RelativeLuminance,
	Check = Check,
}

end)()

local COLOR_SPACE_KIND_PREFIX = "ColorSpace:"
local COLOR_SPACE_KIND_PREFIX_LEN = #COLOR_SPACE_KIND_PREFIX

local COLOR_SPACE_CONSTR_KIND_PREFIX = "ColorSpaceConstr:"
local COLOR_SPACE_CONSTR_KIND_PREFIX_LEN = #COLOR_SPACE_CONSTR_KIND_PREFIX

local function singleton<T>(value: T | ""): T
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return value
end

local function srgbToLinear(channel: number): number
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	if channel <= 0.04045 then
		return channel / 12.92
	else
		return ((channel + 0.055) / 1.055) ^ 2.4
	end
end

local function linearToSrgb(channel: number): number
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	if channel <= 0.0031308 then
		return channel * 12.92
	else
		return 1.055 * channel ^ (1 / 2.4) - 0.055
	end
end

local DARK_LIGHTNESS_THRESHOLD = 0.5
local GAMUT_SEARCH_ITERATIONS = 12

-- Srgb

local Srgb = {
	kind = singleton("ColorSpaceConstr:Srgb"),
}
Srgb.__index = Srgb

export type Srgb = {
	red: number,
	green: number,
	blue: number,
	kind: "ColorSpace:Srgb",
}

export type SrgbClass = setmetatable<Srgb, typeof(Srgb)>

function Srgb.new(red: number, green: number, blue: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return setmetatable(
		{
			red = red,
			green = green,
			blue = blue,
			kind = singleton("ColorSpace:Srgb"),
		},
		Srgb
	)
end

-- LinearRgb

local LinearRgb = {
	kind = singleton("ColorSpaceConstr:LinearRgb"),
}
LinearRgb.__index = LinearRgb

export type LinearRgb = {
	red: number,
	green: number,
	blue: number,
	kind: "ColorSpace:LinearRgb",
}

export type LinearRgbClass = setmetatable<LinearRgb, typeof(LinearRgb)>

function LinearRgb.new(red: number, green: number, blue: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return setmetatable(
		{
			red = red,
			green = green,
			blue = blue,
			kind = singleton("ColorSpace:LinearRgb"),
		},
		LinearRgb
	)
end

-- Xyz

local Xyz = {
	kind = singleton("ColorSpaceConstr:Xyz"),
}
Xyz.__index = Xyz

export type Xyz = { x: number, y: number, z: number, kind: "ColorSpace:Xyz" }

export type XyzClass = setmetatable<Xyz, typeof(Xyz)>

function Xyz.new(x: number, y: number, z: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return setmetatable(
		{
			x = x,
			y = y,
			z = z,
			kind = singleton("ColorSpace:Xyz"),
		},
		Xyz
	)
end

-- Oklab

local Oklab = {
	kind = singleton("ColorSpaceConstr:Oklab"),
}
Oklab.__index = Oklab

export type Oklab = {
	lightness: number,
	a: number,
	b: number,
	kind: "ColorSpace:Oklab",
}

export type OklabClass = setmetatable<Oklab, typeof(Oklab)>

function Oklab.new(lightness: number, a: number, b: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return setmetatable(
		{
			lightness = lightness,
			a = a,
			b = b,
			kind = singleton("ColorSpace:Oklab"),
		},
		Oklab
	)
end

-- Oklch

local Oklch = {
	kind = singleton("ColorSpaceConstr:Oklch"),
}
Oklch.__index = Oklch

export type Oklch = {
	lightness: number,
	chroma: number,
	hue: number,
	kind: "ColorSpace:Oklch",
}

export type OklchClass = setmetatable<Oklch, typeof(Oklch)>

function Oklch.new(lightness: number, chroma: number, hue: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return setmetatable(
		{
			lightness = lightness,
			chroma = chroma,
			hue = hue,
			kind = singleton("ColorSpace:Oklch"),
		},
		Oklch
	)
end

-- Direct conversions: Srgb <-> LinearRgb

function Srgb.ToLinearRgb(self: SrgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return LinearRgb.new(srgbToLinear(self.red), srgbToLinear(self.green), srgbToLinear(self.blue))
end

function LinearRgb.ToSrgb(self: LinearRgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Srgb.new(
		math.clamp(linearToSrgb(self.red), 0, 1),
		math.clamp(linearToSrgb(self.green), 0, 1),
		math.clamp(linearToSrgb(self.blue), 0, 1)
	)
end

-- Direct conversions: LinearRgb <-> Xyz

function LinearRgb.ToXyz(self: LinearRgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local r: number = self.red
	local g: number = self.green
	local b: number = self.blue

	return Xyz.new(
		0.4124564 * r + 0.3575761 * g + 0.1804375 * b,
		0.2126729 * r + 0.7151522 * g + 0.0721750 * b,
		0.0193339 * r + 0.1191920 * g + 0.9503041 * b
	)
end

function Xyz.ToLinearRgb(self: XyzClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return LinearRgb.new(
		3.2404542 * self.x - 1.5371385 * self.y - 0.4985314 * self.z,
		-0.9692660 * self.x + 1.8760108 * self.y + 0.0415560 * self.z,
		0.0556434 * self.x - 0.2040259 * self.y + 1.0572252 * self.z
	)
end

-- Direct conversions: LinearRgb <-> Oklab

function LinearRgb.ToOklab(self: LinearRgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local r: number = self.red
	local g: number = self.green
	local b: number = self.blue

	local l: number = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ^ (1 / 3)
	local m: number = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ^ (1 / 3)
	local s: number = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ^ (1 / 3)

	return Oklab.new(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
	)
end

function Oklab.ToLinearRgb(self: OklabClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local l: number = (self.lightness + 0.3963377774 * self.a + 0.2158037573 * self.b) ^ 3
	local m: number = (self.lightness - 0.1055613458 * self.a - 0.0638541728 * self.b) ^ 3
	local s: number = (self.lightness - 0.0894841775 * self.a - 1.2914855480 * self.b) ^ 3

	return LinearRgb.new(
		4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
	)
end

-- Direct conversions: Oklab <-> Oklch

function Oklab.ToOklch(self: OklabClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Oklch.new(self.lightness, math.sqrt(self.a ^ 2 + self.b ^ 2), math.atan2(self.b, self.a))
end

function Oklch.ToOklab(self: OklchClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Oklab.new(
		self.lightness,
		self.chroma * math.cos(self.hue),
		self.chroma * math.sin(self.hue)
	)
end

-- Chained conversions: Srgb

function Srgb.ToXyz(self: SrgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToXyz()
end

function Srgb.ToOklab(self: SrgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToOklab()
end

function Srgb.ToOklch(self: SrgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToOklab():ToOklch()
end

-- Chained conversions: LinearRgb

function LinearRgb.ToOklch(self: LinearRgbClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():ToOklch()
end

-- Chained conversions: Xyz

function Xyz.ToSrgb(self: XyzClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToSrgb()
end

function Xyz.ToOklab(self: XyzClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToOklab()
end

function Xyz.ToOklch(self: XyzClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToOklab():ToOklch()
end

-- Chained conversions: Oklab

function Oklab.ToSrgb(self: OklabClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToSrgb()
end

function Oklab.ToXyz(self: OklabClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToLinearRgb():ToXyz()
end

-- Chained conversions: Oklch

function Oklch.ToLinearRgb(self: OklchClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():ToLinearRgb()
end

function Oklch.ToSrgb(self: OklchClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():ToLinearRgb():ToSrgb()
end

function Oklch.ToXyz(self: OklchClass)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():ToLinearRgb():ToXyz()
end

-- Lerp

function Srgb.Lerp(self: SrgbClass, other: SrgbClass, alpha: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Srgb.new(
		self.red + (other.red - self.red) * alpha,
		self.green + (other.green - self.green) * alpha,
		self.blue + (other.blue - self.blue) * alpha
	)
end

function LinearRgb.Lerp(self: LinearRgbClass, other: LinearRgbClass, alpha: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return LinearRgb.new(
		self.red + (other.red - self.red) * alpha,
		self.green + (other.green - self.green) * alpha,
		self.blue + (other.blue - self.blue) * alpha
	)
end

function Xyz.Lerp(self: XyzClass, other: XyzClass, alpha: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Xyz.new(
		self.x + (other.x - self.x) * alpha,
		self.y + (other.y - self.y) * alpha,
		self.z + (other.z - self.z) * alpha
	)
end

function Oklab.Lerp(self: OklabClass, other: OklabClass, alpha: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Oklab.new(
		self.lightness + (other.lightness - self.lightness) * alpha,
		self.a + (other.a - self.a) * alpha,
		self.b + (other.b - self.b) * alpha
	)
end

function Oklch.Lerp(self: OklchClass, other: OklchClass, alpha: number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local tau: number = 2 * math.pi
	local delta: number = (other.hue - self.hue) % tau
	if delta > math.pi then
		delta -= tau
	end

	return Oklch.new(
		self.lightness + (other.lightness - self.lightness) * alpha,
		self.chroma + (other.chroma - self.chroma) * alpha,
		self.hue + delta * alpha
	)
end

-- Components

function Srgb.Components(self: SrgbClass): (number, number, number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self.red, self.green, self.blue
end

function LinearRgb.Components(self: LinearRgbClass): (number, number, number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self.red, self.green, self.blue
end

function Xyz.Components(self: XyzClass): (number, number, number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self.x, self.y, self.z
end

function Oklab.Components(self: OklabClass): (number, number, number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self.lightness, self.a, self.b
end

function Oklch.Components(self: OklchClass): (number, number, number)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self.lightness, self.chroma, self.hue
end

-- Color3 interop

function Srgb.ToColor3(self: SrgbClass): Color3
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Color3.new(self.red, self.green, self.blue)
end

function LinearRgb.ToColor3(self: LinearRgbClass): Color3
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToColor3()
end

function Xyz.ToColor3(self: XyzClass): Color3
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToColor3()
end

function Oklab.ToColor3(self: OklabClass): Color3
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToColor3()
end

function Oklch.ToColor3(self: OklchClass): Color3
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToColor3()
end

-- Stringification

function Srgb.ToHexString(self: SrgbClass): string
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return string.format(
		"#%02X%02X%02X",
		math.round(self.red * 255),
		math.round(self.green * 255),
		math.round(self.blue * 255)
	)
end

function LinearRgb.ToHexString(self: LinearRgbClass): string
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToHexString()
end

function Xyz.ToHexString(self: XyzClass): string
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToHexString()
end

function Oklab.ToHexString(self: OklabClass): string
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToHexString()
end

function Oklch.ToHexString(self: OklchClass): string
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToSrgb():ToHexString()
end

-- Appearance

function Oklab.IsDark(self: OklabClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self.lightness <= DARK_LIGHTNESS_THRESHOLD
end

function Oklab.IsLight(self: OklabClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return not self:IsDark()
end

function Srgb.IsDark(self: SrgbClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():IsDark()
end

function Srgb.IsLight(self: SrgbClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return not self:IsDark()
end

function LinearRgb.IsDark(self: LinearRgbClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():IsDark()
end

function LinearRgb.IsLight(self: LinearRgbClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return not self:IsDark()
end

function Xyz.IsDark(self: XyzClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():IsDark()
end

function Xyz.IsLight(self: XyzClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return not self:IsDark()
end

function Oklch.IsDark(self: OklchClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return self:ToOklab():IsDark()
end

function Oklch.IsLight(self: OklchClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return not self:IsDark()
end

export type ColorSpace = SrgbClass | LinearRgbClass | XyzClass | OklabClass | OklchClass
export type AnyColor = ColorSpace | Color3
export type AnyColorConstructor = typeof(Srgb) | typeof(LinearRgb) | typeof(Xyz) | typeof(Oklab) | typeof(Oklch) | "Color3"
export type ContrastResult = Contrast.Result

local function from(color: AnyColor, targetSpace: AnyColorConstructor)
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local colorName: string = if typeof(color) == "Color3" then "Color3"
		else string.sub((color :: any).kind, COLOR_SPACE_KIND_PREFIX_LEN + 1)

	local targetSpaceName: string = if targetSpace == "Color3" then "Color3"
		else string.sub((targetSpace :: any).kind, COLOR_SPACE_CONSTR_KIND_PREFIX_LEN + 1)

	if colorName == targetSpaceName then
		return color
	end

	local source: any = color

	if colorName == "Color3" then
		source = Srgb.new((color :: Color3).R, (color :: Color3).G, (color :: Color3).B)

		if targetSpaceName == "Srgb" then
			return source
		end
	end

	if targetSpaceName == "Color3" then
		return source:ToColor3()
	end

	return source["To" .. targetSpaceName](source)
end

function Srgb.From(color: AnyColor): SrgbClass
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return from(color, Srgb) :: SrgbClass
end

function LinearRgb.From(color: AnyColor): LinearRgbClass
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return from(color, LinearRgb) :: LinearRgbClass
end

function Xyz.From(color: AnyColor): XyzClass
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return from(color, Xyz) :: XyzClass
end

function Oklab.From(color: AnyColor): OklabClass
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return from(color, Oklab) :: OklabClass
end

function Oklch.From(color: AnyColor): OklchClass
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return from(color, Oklch) :: OklchClass
end

-- Oklch colors can fall outside sRGB. Direct channel clipping changes their
-- hue and relative lightness, so reduce chroma until the color fits instead.
local function IsInSrgbGamut(color: OklchClass): boolean
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local linear = LinearRgb.From(color)
	local red, green, blue = linear:Components()

	return red >= 0 and red <= 1 and green >= 0 and green <= 1 and blue >= 0 and blue <= 1
end

local function ToGamutMappedColor3(color: OklabClass | OklchClass): Color3
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local oklch = Oklch.From(color)
	local lightness, chroma, hue = oklch:Components()
	lightness = math.clamp(lightness, 0, 1)
	chroma = math.max(chroma, 0)

	local requested = Oklch.new(lightness, chroma, hue)
	if IsInSrgbGamut(requested) then
		return requested:ToColor3()
	end

	local low = 0
	local high = chroma
	local bestChroma = 0

	for _ = 1, GAMUT_SEARCH_ITERATIONS do
		local midpoint = (low + high) / 2
		local candidate: OklchClass = Oklch.new(lightness, midpoint, hue)

		if IsInSrgbGamut(candidate) then
			low = midpoint
			bestChroma = midpoint
		else
			high = midpoint
		end
	end

	return Oklch.new(lightness, bestChroma, hue):ToColor3()
end

local function relativeLuminance(color: AnyColor): number
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local linearColor = LinearRgb.From(color)

	return Contrast.RelativeLuminance(linearColor.red, linearColor.green, linearColor.blue)
end

local function checkContrast(first: AnyColor, second: AnyColor): Contrast.Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return Contrast.Check(relativeLuminance(first), relativeLuminance(second))
end

local function bestContrast(reference: ColorSpace, firstCandidate: ColorSpace, ...: ColorSpace): ColorSpace
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	local bestCandidate = firstCandidate
	local bestContrastRatio = checkContrast(reference, firstCandidate).ratio

	for _, candidate in { ... } do
		local contrastRatio = checkContrast(reference, candidate).ratio

		if contrastRatio > bestContrastRatio then
			bestCandidate = candidate
			bestContrastRatio = contrastRatio
		end
	end

	return bestCandidate
end

function Srgb.CheckContrast(self: SrgbClass, other: AnyColor): Contrast.Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return checkContrast(self, other)
end

function LinearRgb.CheckContrast(self: LinearRgbClass, other: AnyColor): Contrast.Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return checkContrast(self, other)
end

function Xyz.CheckContrast(self: XyzClass, other: AnyColor): Contrast.Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return checkContrast(self, other)
end

function Oklab.CheckContrast(self: OklabClass, other: AnyColor): Contrast.Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return checkContrast(self, other)
end

function Oklch.CheckContrast(self: OklchClass, other: AnyColor): Contrast.Result
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return checkContrast(self, other)
end

function Srgb.BestContrast(self: SrgbClass, firstCandidate: ColorSpace, ...: ColorSpace): ColorSpace
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return bestContrast(self, firstCandidate, ...)
end

function LinearRgb.BestContrast(self: LinearRgbClass, firstCandidate: ColorSpace, ...: ColorSpace): ColorSpace
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return bestContrast(self, firstCandidate, ...)
end

function Xyz.BestContrast(self: XyzClass, firstCandidate: ColorSpace, ...: ColorSpace): ColorSpace
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return bestContrast(self, firstCandidate, ...)
end

function Oklab.BestContrast(self: OklabClass, firstCandidate: ColorSpace, ...: ColorSpace): ColorSpace
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return bestContrast(self, firstCandidate, ...)
end

function Oklch.BestContrast(self: OklchClass, firstCandidate: ColorSpace, ...: ColorSpace): ColorSpace
	LPH_ATTRIBUTES(VM(NONE), ERROR_HANDLING(false))
	return bestContrast(self, firstCandidate, ...)
end

return {
	Srgb = Srgb,
	LinearRgb = LinearRgb,
	Xyz = Xyz,
	Oklab = Oklab,
	Oklch = Oklch,
	ToGamutMappedColor3 = ToGamutMappedColor3,
}

end)()

local window, content = plugin:CreateWindow("Color & Contrast", 360, 260)
local Lib = plugin.Lib

local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 12), UDim.new(0, 12)
pad.Parent = content

local function makeInput(placeholder, defaultVal, y)
    local tb = Instance.new("TextBox")
    tb.Position = UDim2.fromOffset(0, y)
    tb.Size = UDim2.new(1, -60, 0, 28)
    tb.PlaceholderText = placeholder
    tb.Text = defaultVal
    tb.ClearTextOnFocus = false
    tb.Font = Enum.Font.Code
    tb.TextSize = 13
    tb.TextColor3 = Color3.fromRGB(238, 240, 246)
    tb.BackgroundColor3 = Color3.fromRGB(32, 34, 42)
    tb.Parent = content
    local sw = Instance.new("Frame")
    sw.Position = UDim2.new(1, -52, 0, y)
    sw.Size = UDim2.fromOffset(52, 28)
    sw.BorderSizePixel = 0
    sw.Parent = content
    return tb, sw
end

local fgBox, fgSw = makeInput("Foreground hex (#FFFFFF)", "#FFFFFF", 0)
local bgBox, bgSw = makeInput("Background hex (#1E1F26)", "#1E1F26", 36)

local report = Instance.new("TextLabel")
report.Position = UDim2.fromOffset(0, 74)
report.Size = UDim2.new(1, 0, 1, -78)
report.BackgroundTransparency = 1
report.TextXAlignment = Enum.TextXAlignment.Left
report.TextYAlignment = Enum.TextYAlignment.Top
report.TextWrapped = true
report.Font = Enum.Font.Code
report.TextSize = 12
report.TextColor3 = Color3.fromRGB(220, 226, 240)
report.Parent = content

local function parseHex(s)
    local h = tostring(s or ""):gsub("#", ""):gsub("%s+", "")
    if #h ~= 6 then return nil end
    local r = tonumber(h:sub(1, 2), 16)
    local g = tonumber(h:sub(3, 4), 16)
    local b = tonumber(h:sub(5, 6), 16)
    if not r or not g or not b then return nil end
    return r / 255, g / 255, b / 255
end

local function update()
    local r1, g1, b1 = parseHex(fgBox.Text)
    local r2, g2, b2 = parseHex(bgBox.Text)
    if not r1 or not r2 then
        report.Text = "Enter valid 6-digit hex colors (e.g. #4F8CFF)."
        return
    end
    fgSw.BackgroundColor3 = Color3.new(r1, g1, b1)
    bgSw.BackgroundColor3 = Color3.new(r2, g2, b2)
    local fg = ColorSpace.Srgb.new(r1, g1, b1)
    local bg = ColorSpace.Srgb.new(r2, g2, b2)
    local lab = fg:ToOklab()
    local lch = fg:ToOklch()
    local okR, ratio = pcall(function() return fg:Contrast(bg) end)
    local ratioNum = (okR and type(ratio) == "number") and ratio or 0
    local grade = ratioNum >= 7 and "AAA (excellent)" or (ratioNum >= 4.5 and "AA (pass)" or (ratioNum >= 3 and "AA Large only" or "FAIL (low contrast)"))
    report.Text = string.format(
        "FG RGB:   %d, %d, %d\n" ..
        "FG OKLAB: L=%.3f  a=%.3f  b=%.3f\n" ..
        "FG OKLCH: L=%.3f  C=%.3f  H=%.1f°\n" ..
        "Color3:   Color3.fromRGB(%d, %d, %d)\n\n" ..
        "WCAG Contrast Ratio: %.2f : 1\n" ..
        "Grade: %s",
        math.round(r1 * 255), math.round(g1 * 255), math.round(b1 * 255),
        lab.lightness or 0, lab.a or 0, lab.b or 0,
        lch.lightness or 0, lch.chroma or 0, math.deg(lch.hue or 0),
        math.round(r1 * 255), math.round(g1 * 255), math.round(b1 * 255),
        ratioNum, grade
    )
end

fgBox:GetPropertyChangedSignal("Text"):Connect(update)
bgBox:GetPropertyChangedSignal("Text"):Connect(update)
update()

plugin:RegisterButton("open", function()
    window:Show()
end)
