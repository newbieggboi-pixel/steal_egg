--!strict
-- ModelBuilder.lua
-- Standalone procedural 3D voxel/stylized model generator for "Steal a Pokemon Egg"
-- Supports:
--   ModelBuilder.BuildPokeball(tierId, pos, parent) -> (Model, BasePart)
--   ModelBuilder.BuildPokemon(pokemonId, pos, scale, parent) -> (Model, BasePart)
--   ModelBuilder.BuildProps(propType, pos, parent) -> Model

local ModelBuilder = {}

-- ============================================================================
-- TYPES
-- ============================================================================

type BuilderContext = {
	Model: Model,
	Root: Part,
	Scale: number,
}

type PokeballSpec = {
	Id: string,
	TopColor: Color3,
	BandColor: Color3,
	BottomColor: Color3,
	ButtonGlow: Color3,
	PedestalOuter: Color3,
	PedestalGlow: Color3,
	Diameter: number,
}

type ArchTheme = {
	Key: string,
	Label: string,
	PillarMain: Color3,
	PillarTrim: Color3,
	BaseColor: Color3,
	AccentNeon: Color3,
	SignColor: Color3,
	Material: Enum.Material,
}

type PokemonBuilderFn = (ctx: BuilderContext) -> ()

-- ============================================================================
-- EMBEDDED CONFIG TABLES (MIRRORED FROM GameConfig.lua)
-- ============================================================================

local POKEBALL_SPECS: { [string]: PokeballSpec } = {
	PokeBall = {
		Id = "PokeBall",
		TopColor = Color3.fromRGB(239, 68, 68),
		BandColor = Color3.fromRGB(15, 23, 42),
		BottomColor = Color3.fromRGB(248, 250, 252),
		ButtonGlow = Color3.fromRGB(224, 242, 254),
		PedestalOuter = Color3.fromRGB(217, 167, 74),
		PedestalGlow = Color3.fromRGB(254, 240, 138),
		Diameter = 2.6,
	},
	GreatBall = {
		Id = "GreatBall",
		TopColor = Color3.fromRGB(37, 99, 235),
		BandColor = Color3.fromRGB(239, 68, 68),
		BottomColor = Color3.fromRGB(248, 250, 252),
		ButtonGlow = Color3.fromRGB(125, 211, 252),
		PedestalOuter = Color3.fromRGB(148, 197, 235),
		PedestalGlow = Color3.fromRGB(186, 230, 253),
		Diameter = 2.9,
	},
	UltraBall = {
		Id = "UltraBall",
		TopColor = Color3.fromRGB(30, 41, 59),
		BandColor = Color3.fromRGB(250, 204, 21),
		BottomColor = Color3.fromRGB(248, 250, 252),
		ButtonGlow = Color3.fromRGB(253, 224, 71),
		PedestalOuter = Color3.fromRGB(180, 130, 50),
		PedestalGlow = Color3.fromRGB(250, 204, 21),
		Diameter = 3.2,
	},
	PremierBall = {
		Id = "PremierBall",
		TopColor = Color3.fromRGB(250, 204, 21),
		BandColor = Color3.fromRGB(234, 88, 12),
		BottomColor = Color3.fromRGB(254, 249, 195),
		ButtonGlow = Color3.fromRGB(251, 146, 60),
		PedestalOuter = Color3.fromRGB(234, 88, 12),
		PedestalGlow = Color3.fromRGB(253, 224, 71),
		Diameter = 3.5,
	},
	MasterBall = {
		Id = "MasterBall",
		TopColor = Color3.fromRGB(147, 51, 234),
		BandColor = Color3.fromRGB(236, 72, 153),
		BottomColor = Color3.fromRGB(248, 250, 252),
		ButtonGlow = Color3.fromRGB(244, 114, 182),
		PedestalOuter = Color3.fromRGB(168, 85, 247),
		PedestalGlow = Color3.fromRGB(244, 114, 182),
		Diameter = 3.9,
	},
}

local TREADMILL_COLORS: { [number]: Color3 } = {
	[1] = Color3.fromRGB(148, 163, 184),
	[2] = Color3.fromRGB(56, 189, 248),
	[3] = Color3.fromRGB(192, 132, 252),
	[4] = Color3.fromRGB(250, 204, 21),
	[5] = Color3.fromRGB(244, 63, 94),
}

local ARCH_THEMES: { [string]: ArchTheme } = {
	meadow = {
		Key = "Meadow",
		Label = "Stage 1: Pallet Meadow",
		PillarMain = Color3.fromRGB(74, 222, 128),
		PillarTrim = Color3.fromRGB(180, 120, 60),
		BaseColor = Color3.fromRGB(148, 163, 184),
		AccentNeon = Color3.fromRGB(163, 230, 53),
		SignColor = Color3.fromRGB(34, 197, 94),
		Material = Enum.Material.SmoothPlastic,
	},
	glacier = {
		Key = "Glacier",
		Label = "Stage 2: Frost Glacier",
		PillarMain = Color3.fromRGB(186, 230, 253),
		PillarTrim = Color3.fromRGB(56, 189, 248),
		BaseColor = Color3.fromRGB(224, 242, 254),
		AccentNeon = Color3.fromRGB(125, 211, 252),
		SignColor = Color3.fromRGB(2, 132, 199),
		Material = Enum.Material.Ice,
	},
	magma = {
		Key = "Magma",
		Label = "Stage 3: Magma Crater",
		PillarMain = Color3.fromRGB(51, 65, 85),
		PillarTrim = Color3.fromRGB(30, 41, 59),
		BaseColor = Color3.fromRGB(28, 25, 23),
		AccentNeon = Color3.fromRGB(249, 115, 22),
		SignColor = Color3.fromRGB(154, 52, 18),
		Material = Enum.Material.Slate,
	},
	goldenruins = {
		Key = "GoldenRuins",
		Label = "Stage 4: Golden Ruins",
		PillarMain = Color3.fromRGB(234, 179, 8),
		PillarTrim = Color3.fromRGB(161, 98, 7),
		BaseColor = Color3.fromRGB(217, 167, 74),
		AccentNeon = Color3.fromRGB(254, 240, 138),
		SignColor = Color3.fromRGB(180, 120, 24),
		Material = Enum.Material.SmoothPlastic,
	},
}

-- ============================================================================
-- CORE PROCEDURAL PRIMITIVE & WELD HELPERS
-- ============================================================================

local function createContext(modelName: string, rootName: string, pos: Vector3, scale: number): BuilderContext
	local safeScale = if scale > 0 then scale else 1
	local model = Instance.new("Model")
	model.Name = modelName

	local root = Instance.new("Part")
	root.Name = rootName
	root.Size = Vector3.new(2, 2, 2) * safeScale
	root.CFrame = CFrame.new(pos)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = true
	root.CanQuery = true
	root.CastShadow = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model

	model.PrimaryPart = root

	return {
		Model = model,
		Root = root,
		Scale = safeScale,
	}
end

local function finalizeSubPart(
	ctx: BuilderContext,
	part: BasePart,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): BasePart
	local s = ctx.Scale
	local scaledLocalCF = CFrame.new(localCF.Position * s) * localCF.Rotation

	part.Name = name
	part.Size = size * s
	part.CFrame = ctx.Root.CFrame * scaledLocalCF
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = (transparency or 0) < 0.5
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = ctx.Model

	local weld = Instance.new("WeldConstraint")
	weld.Name = name .. "_Weld"
	weld.Part0 = ctx.Root
	weld.Part1 = part
	weld.Parent = part

	return part
end

local function addBlock(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Block
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)
	return part
end

local function addSphere(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Block
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1, 1)
	mesh.Parent = part

	return part
end

local function addCylinder(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)
	return part
end

local function addWedge(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): WedgePart
	local part = Instance.new("WedgePart")
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)
	return part
end

local function addCornerWedge(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): CornerWedgePart
	local part = Instance.new("CornerWedgePart")
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)
	return part
end

local function cfPos(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function cfRot(x: number, y: number, z: number, rx: number, ry: number, rz: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

-- ============================================================================
-- 1. POKEBALL BUILDER (5 TIERS)
-- ============================================================================

local POKEBALL_LOOKUP: { [string]: string } = {}
for id in pairs(POKEBALL_SPECS) do
	POKEBALL_LOOKUP[string.lower(id)] = id
end

function ModelBuilder.BuildPokeball(tierId: string, pos: Vector3, parent: Instance): (Model, BasePart)
	local canonicalTier = POKEBALL_LOOKUP[string.lower(tierId)] or "PokeBall"
	local spec = POKEBALL_SPECS[canonicalTier] or POKEBALL_SPECS.PokeBall
	local d = spec.Diameter
	local r = d * 0.5
	local ctx = createContext(spec.Id, "Core", pos, 1)
	ctx.Root.Size = Vector3.new(d, d, d)

	-- Center vertical axis for Roblox Cylinder is X, so rotate Z by 90 deg for upright discs
	local upright = CFrame.Angles(0, 0, math.rad(90))
	-- Front-facing cylinder along -Z rotates Y by 90 deg
	local forwardCyl = CFrame.Angles(0, math.rad(90), 0)

	local centerBandColor = if spec.Id == "PremierBall"
		then spec.BandColor
		else Color3.fromRGB(15, 23, 42)

	-- Top Hemisphere (layered stylized spherical-voxel dome)
	addCylinder(ctx, "TopSliceLower", Vector3.new(r * 0.28, d * 0.98, d * 0.98), CFrame.new(0, r * 0.22, 0) * upright, spec.TopColor)
	addCylinder(ctx, "TopSliceMid", Vector3.new(r * 0.26, d * 0.89, d * 0.89), CFrame.new(0, r * 0.46, 0) * upright, spec.TopColor)
	addCylinder(ctx, "TopSliceUpper", Vector3.new(r * 0.24, d * 0.74, d * 0.74), CFrame.new(0, r * 0.68, 0) * upright, spec.TopColor)
	addSphere(ctx, "TopCrownDome", Vector3.new(d * 0.68, r * 0.56, d * 0.68), cfPos(0, r * 0.72, 0), spec.TopColor)

	-- Bottom Hemisphere (layered stylized spherical-voxel dome)
	addCylinder(ctx, "BottomSliceUpper", Vector3.new(r * 0.28, d * 0.98, d * 0.98), CFrame.new(0, -r * 0.22, 0) * upright, spec.BottomColor)
	addCylinder(ctx, "BottomSliceMid", Vector3.new(r * 0.26, d * 0.89, d * 0.89), CFrame.new(0, -r * 0.46, 0) * upright, spec.BottomColor)
	addCylinder(ctx, "BottomSliceLower", Vector3.new(r * 0.24, d * 0.74, d * 0.74), CFrame.new(0, -r * 0.68, 0) * upright, spec.BottomColor)
	addSphere(ctx, "BottomBaseDome", Vector3.new(d * 0.68, r * 0.56, d * 0.68), cfPos(0, -r * 0.72, 0), spec.BottomColor)

	-- Equatorial Center Band
	addCylinder(ctx, "CenterBand", Vector3.new(r * 0.20, d * 1.03, d * 1.03), CFrame.new(0, 0, 0) * upright, centerBandColor)

	-- Front Button Assembly (facing -Z)
	addCylinder(ctx, "OuterButtonRing", Vector3.new(r * 0.18, d * 0.34, d * 0.34), CFrame.new(0, 0, -r * 0.96) * forwardCyl, centerBandColor)
	addCylinder(ctx, "MiddleButtonRing", Vector3.new(r * 0.16, d * 0.24, d * 0.24), CFrame.new(0, 0, -r * 1.01) * forwardCyl, Color3.fromRGB(241, 245, 249))
	addCylinder(ctx, "InnerButtonGlow", Vector3.new(r * 0.14, d * 0.16, d * 0.16), CFrame.new(0, 0, -r * 1.05) * forwardCyl, spec.ButtonGlow, Enum.Material.Neon)

	-- Tiered Pedestal Ring Underneath
	addCylinder(ctx, "PedestalBaseRing", Vector3.new(r * 0.18, d * 1.24, d * 1.24), CFrame.new(0, -r * 1.08, 0) * upright, spec.PedestalOuter)
	addCylinder(ctx, "PedestalGlowRing", Vector3.new(r * 0.12, d * 1.02, d * 1.02), CFrame.new(0, -r * 0.98, 0) * upright, spec.PedestalGlow, Enum.Material.Neon)
	addCylinder(ctx, "PedestalInnerPad", Vector3.new(r * 0.14, d * 0.78, d * 0.78), CFrame.new(0, -r * 0.97, 0) * upright, Color3.fromRGB(248, 250, 252))

	-- Tier-Specific Sculpted Accents
	if spec.Id == "GreatBall" then
		-- Iconic angled crimson stripes flanking the blue top dome
		addWedge(ctx, "GreatStripeLeft", Vector3.new(r * 0.28, r * 0.26, r * 0.76), cfRot(-r * 0.54, r * 0.54, -r * 0.22, -26, -24, 34), spec.BandColor)
		addWedge(ctx, "GreatStripeRight", Vector3.new(r * 0.28, r * 0.26, r * 0.76), cfRot(r * 0.54, r * 0.54, -r * 0.22, -26, 24, -34), spec.BandColor)
		addBlock(ctx, "GreatStripeBackLeft", Vector3.new(r * 0.24, r * 0.14, r * 0.52), cfRot(-r * 0.52, r * 0.58, r * 0.22, 24, 22, 32), spec.BandColor)
		addBlock(ctx, "GreatStripeBackRight", Vector3.new(r * 0.24, r * 0.14, r * 0.52), cfRot(r * 0.52, r * 0.58, r * 0.22, 24, -22, -32), spec.BandColor)
	elseif spec.Id == "UltraBall" then
		-- Signature yellow H-band across dark slate upper hemisphere
		addBlock(ctx, "UltraHLeft", Vector3.new(r * 0.22, r * 0.78, d * 0.88), cfPos(-r * 0.42, r * 0.54, 0), spec.BandColor)
		addBlock(ctx, "UltraHRight", Vector3.new(r * 0.22, r * 0.78, d * 0.88), cfPos(r * 0.42, r * 0.54, 0), spec.BandColor)
		addBlock(ctx, "UltraHBridgeFront", Vector3.new(r * 0.94, r * 0.22, r * 0.24), cfRot(0, r * 0.58, -r * 0.68, -28, 0, 0), spec.BandColor)
		addBlock(ctx, "UltraHBridgeTop", Vector3.new(r * 0.94, r * 0.18, r * 0.28), cfPos(0, r * 0.94, 0), spec.BandColor)
	elseif spec.Id == "PremierBall" then
		-- Luxury gold/orange double trim rings and radiant crown crest
		addCylinder(ctx, "PremierUpperTrim", Vector3.new(r * 0.08, d * 1.05, d * 1.05), CFrame.new(0, r * 0.14, 0) * upright, Color3.fromRGB(254, 240, 138), Enum.Material.Neon)
		addCylinder(ctx, "PremierLowerTrim", Vector3.new(r * 0.08, d * 1.05, d * 1.05), CFrame.new(0, -r * 0.14, 0) * upright, Color3.fromRGB(254, 240, 138), Enum.Material.Neon)
		addCylinder(ctx, "PremierCrownHalo", Vector3.new(r * 0.10, d * 0.46, d * 0.46), CFrame.new(0, r * 0.95, 0) * upright, spec.BandColor)
		addSphere(ctx, "PremierCrownGem", Vector3.new(r * 0.26, r * 0.18, r * 0.26), cfPos(0, r * 1.02, 0), Color3.fromRGB(254, 240, 138), Enum.Material.Neon)
	elseif spec.Id == "MasterBall" then
		-- Twin pink/magenta top bumps + glowing Neon "M" emblem on upper front face
		addSphere(ctx, "MasterBumpLeft", Vector3.new(r * 0.58, r * 0.46, r * 0.58), cfRot(-r * 0.54, r * 0.62, -r * 0.10, 0, 0, 26), spec.BandColor)
		addSphere(ctx, "MasterBumpRight", Vector3.new(r * 0.58, r * 0.46, r * 0.58), cfRot(r * 0.54, r * 0.62, -r * 0.10, 0, 0, -26), spec.BandColor)

		local mColor = Color3.fromRGB(255, 255, 255)
		local mZ = -r * 0.80
		local mY = r * 0.56
		addBlock(ctx, "MasterMLeftLeg", Vector3.new(r * 0.09, r * 0.36, r * 0.08), cfRot(-r * 0.17, mY, mZ, -26, 0, 0), mColor, Enum.Material.Neon)
		addBlock(ctx, "MasterMRightLeg", Vector3.new(r * 0.09, r * 0.36, r * 0.08), cfRot(r * 0.17, mY, mZ, -26, 0, 0), mColor, Enum.Material.Neon)
		addBlock(ctx, "MasterMDiagLeft", Vector3.new(r * 0.08, r * 0.24, r * 0.08), cfRot(-r * 0.08, mY + r * 0.04, mZ - r * 0.02, -26, 0, -34), mColor, Enum.Material.Neon)
		addBlock(ctx, "MasterMDiagRight", Vector3.new(r * 0.08, r * 0.24, r * 0.08), cfRot(r * 0.08, mY + r * 0.04, mZ - r * 0.02, -26, 0, 34), mColor, Enum.Material.Neon)
	end

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model, ctx.Root
end

-- ============================================================================
-- 2. POKEMON BUILDERS (18 MODELS, 12-25 PARTS EACH, FACING -Z)
-- ============================================================================

local POKEMON_BUILDERS: { [string]: PokemonBuilderFn } = {}

-- ----------------------------------------------------------------------------
-- GUARDIAN 1: SNORLAX
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Snorlax = function(ctx: BuilderContext)
	local teal = Color3.fromRGB(38, 78, 98)
	local cream = Color3.fromRGB(245, 232, 199)
	local dark = Color3.fromRGB(15, 23, 42)
	local claw = Color3.fromRGB(248, 250, 252)

	addSphere(ctx, "Torso", Vector3.new(4.4, 4.1, 3.8), cfPos(0, 2.3, 0.2), teal)
	addSphere(ctx, "Belly", Vector3.new(3.7, 3.3, 1.4), cfPos(0, 2.1, -1.35), cream)
	addSphere(ctx, "Head", Vector3.new(2.5, 2.2, 2.2), cfPos(0, 4.6, -0.2), teal)
	addSphere(ctx, "FaceMask", Vector3.new(1.9, 1.5, 0.7), cfPos(0, 4.45, -1.05), cream)
	addWedge(ctx, "LeftEar", Vector3.new(0.55, 0.85, 0.65), cfRot(-0.95, 5.75, -0.1, 0, 0, 18), teal)
	addWedge(ctx, "RightEar", Vector3.new(0.55, 0.85, 0.65), cfRot(0.95, 5.75, -0.1, 0, 0, -18), teal)

	-- Sleeping closed eye slits & sleepy grin with tiny fangs
	addBlock(ctx, "LeftEye", Vector3.new(0.52, 0.12, 0.14), cfRot(-0.46, 4.65, -1.38, 0, 0, 8), dark)
	addBlock(ctx, "RightEye", Vector3.new(0.52, 0.12, 0.14), cfRot(0.46, 4.65, -1.38, 0, 0, -8), dark)
	addBlock(ctx, "Mouth", Vector3.new(0.75, 0.10, 0.12), cfPos(0, 4.15, -1.38), dark)
	addWedge(ctx, "LeftFang", Vector3.new(0.14, 0.18, 0.14), cfRot(-0.24, 4.24, -1.40, 0, 180, 0), claw)
	addWedge(ctx, "RightFang", Vector3.new(0.14, 0.18, 0.14), cfRot(0.24, 4.24, -1.40, 0, 180, 0), claw)

	-- Chunky Arms & Claws
	addBlock(ctx, "LeftArm", Vector3.new(1.15, 2.1, 1.15), cfRot(-2.25, 2.8, -0.35, -14, 0, 26), teal)
	addBlock(ctx, "RightArm", Vector3.new(1.15, 2.1, 1.15), cfRot(2.25, 2.8, -0.35, -14, 0, -26), teal)
	addBlock(ctx, "LeftHandClaws", Vector3.new(0.8, 0.28, 0.4), cfRot(-2.7, 1.85, -0.65, 0, 0, 26), claw)
	addBlock(ctx, "RightHandClaws", Vector3.new(0.8, 0.28, 0.4), cfRot(2.7, 1.85, -0.65, 0, 0, -26), claw)

	-- Big Feet, Cream Pads & Toe Claws
	addBlock(ctx, "LeftLeg", Vector3.new(1.45, 1.15, 1.9), cfPos(-1.35, 0.58, -0.35), teal)
	addBlock(ctx, "RightLeg", Vector3.new(1.45, 1.15, 1.9), cfPos(1.35, 0.58, -0.35), teal)
	addBlock(ctx, "LeftFootPad", Vector3.new(1.15, 0.85, 0.25), cfPos(-1.35, 0.55, -1.25), cream)
	addBlock(ctx, "RightFootPad", Vector3.new(1.15, 0.85, 0.25), cfPos(1.35, 0.55, -1.25), cream)
	addBlock(ctx, "LeftFootClaws", Vector3.new(1.05, 0.26, 0.38), cfPos(-1.35, 1.02, -1.32), claw)
	addBlock(ctx, "RightFootClaws", Vector3.new(1.05, 0.26, 0.38), cfPos(1.35, 1.02, -1.32), claw)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN 2: ABOMASNOW
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Abomasnow = function(ctx: BuilderContext)
	local snow = Color3.fromRGB(241, 245, 249)
	local frost = Color3.fromRGB(203, 232, 248)
	local pine = Color3.fromRGB(22, 163, 74)
	local darkPine = Color3.fromRGB(20, 83, 45)
	local eyeNeon = Color3.fromRGB(56, 189, 248)

	addBlock(ctx, "Torso", Vector3.new(3.2, 3.1, 2.6), cfPos(0, 2.4, 0), snow)
	addWedge(ctx, "ChestFur", Vector3.new(2.5, 1.3, 0.85), cfRot(0, 2.75, -1.55, 180, 0, 0), frost)
	addBlock(ctx, "Head", Vector3.new(2.1, 1.9, 1.9), cfPos(0, 4.7, -0.25), snow)
	addWedge(ctx, "HeadCrest", Vector3.new(1.4, 1.2, 1.4), cfRot(0, 6.1, -0.15, 0, 180, 0), snow)
	addWedge(ctx, "JawBeard", Vector3.new(1.9, 0.95, 0.75), cfRot(0, 3.85, -1.25, 180, 0, 0), frost)

	-- Spiky Ice Fur Tufts on Shoulders & Cheeks
	addWedge(ctx, "LeftCheekSpike", Vector3.new(0.55, 0.9, 0.9), cfRot(-1.25, 4.8, -0.2, 0, -90, 24), frost)
	addWedge(ctx, "RightCheekSpike", Vector3.new(0.55, 0.9, 0.9), cfRot(1.25, 4.8, -0.2, 0, 90, -24), frost)
	addBlock(ctx, "LeftEye", Vector3.new(0.42, 0.22, 0.16), cfPos(-0.46, 4.85, -1.22), eyeNeon, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.42, 0.22, 0.16), cfPos(0.46, 4.85, -1.22), eyeNeon, Enum.Material.Neon)

	-- Green Pine-Tree Back & Tail Spikes
	addWedge(ctx, "BackPineTopLeft", Vector3.new(0.85, 1.85, 1.15), cfRot(-0.75, 4.5, 1.35, 28, 0, 18), pine)
	addWedge(ctx, "BackPineTopRight", Vector3.new(0.85, 1.85, 1.15), cfRot(0.75, 4.5, 1.35, 28, 0, -18), pine)
	addWedge(ctx, "BackPineMidLeft", Vector3.new(0.85, 1.65, 1.15), cfRot(-0.95, 3.1, 1.55, 36, 0, 22), darkPine)
	addWedge(ctx, "BackPineMidRight", Vector3.new(0.85, 1.65, 1.15), cfRot(0.95, 3.1, 1.55, 36, 0, -22), darkPine)
	addWedge(ctx, "Tail", Vector3.new(1.15, 1.25, 2.0), cfRot(0, 1.3, 2.0, -18, 0, 0), pine)

	-- Yeti Arms & Frost-Green Claws
	addBlock(ctx, "LeftArm", Vector3.new(1.25, 2.6, 1.25), cfRot(-2.2, 2.6, -0.3, -12, 0, 14), snow)
	addBlock(ctx, "RightArm", Vector3.new(1.25, 2.6, 1.25), cfRot(2.2, 2.6, -0.3, -12, 0, -14), snow)
	addBlock(ctx, "LeftClaws", Vector3.new(1.1, 0.45, 0.7), cfPos(-2.5, 1.25, -0.65), pine)
	addBlock(ctx, "RightClaws", Vector3.new(1.1, 0.45, 0.7), cfPos(2.5, 1.25, -0.65), pine)

	-- Sturdy Legs
	addBlock(ctx, "LeftLeg", Vector3.new(1.35, 1.3, 1.65), cfPos(-1.05, 0.65, -0.1), snow)
	addBlock(ctx, "RightLeg", Vector3.new(1.35, 1.3, 1.65), cfPos(1.05, 0.65, -0.1), snow)
	addBlock(ctx, "LeftFootFrost", Vector3.new(1.15, 0.32, 0.45), cfPos(-1.05, 0.22, -1.0), darkPine)
	addBlock(ctx, "RightFootFrost", Vector3.new(1.15, 0.32, 0.45), cfPos(1.05, 0.22, -1.0), darkPine)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN 3: TYRANITAR
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Tyranitar = function(ctx: BuilderContext)
	local armor = Color3.fromRGB(115, 148, 86)
	local darkArmor = Color3.fromRGB(78, 107, 57)
	local bellyPlate = Color3.fromRGB(71, 85, 105)
	local fang = Color3.fromRGB(248, 250, 252)
	local eyeColor = Color3.fromRGB(239, 68, 68)

	addBlock(ctx, "Torso", Vector3.new(2.7, 3.1, 2.3), cfRot(0, 2.6, 0.1, 8, 0, 0), armor)
	addBlock(ctx, "BellyArmor", Vector3.new(1.65, 2.1, 0.45), cfRot(0, 2.45, -1.05, 8, 0, 0), bellyPlate)
	addBlock(ctx, "ShoulderPlate", Vector3.new(3.2, 0.7, 2.1), cfPos(0, 3.85, -0.1), darkArmor)

	-- Head, Heavy Jaw & Horned Crest
	addBlock(ctx, "Head", Vector3.new(1.75, 1.4, 2.0), cfPos(0, 4.9, -0.65), armor)
	addBlock(ctx, "LowerJaw", Vector3.new(1.55, 0.55, 1.85), cfRot(0, 4.15, -0.85, -10, 0, 0), darkArmor)
	addBlock(ctx, "Teeth", Vector3.new(1.2, 0.22, 0.25), cfPos(0, 4.35, -1.65), fang)
	addBlock(ctx, "LeftEye", Vector3.new(0.28, 0.22, 0.24), cfPos(-0.78, 5.05, -1.25), eyeColor, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.28, 0.22, 0.24), cfPos(0.78, 5.05, -1.25), eyeColor, Enum.Material.Neon)
	addWedge(ctx, "HeadHornCenter", Vector3.new(0.45, 1.15, 0.85), cfRot(0, 5.95, 0.1, 22, 0, 0), darkArmor)
	addWedge(ctx, "HeadHornLeft", Vector3.new(0.35, 0.85, 0.7), cfRot(-0.65, 5.65, 0.2, 18, 0, 18), darkArmor)
	addWedge(ctx, "HeadHornRight", Vector3.new(0.35, 0.85, 0.7), cfRot(0.65, 5.65, 0.2, 18, 0, -18), darkArmor)

	-- Dorsal Back Spikes
	addWedge(ctx, "DorsalSpike1", Vector3.new(0.55, 0.95, 0.85), cfRot(0, 3.9, 1.25, 42, 0, 0), darkArmor)
	addWedge(ctx, "DorsalSpike2", Vector3.new(0.60, 1.05, 0.9), cfRot(0, 2.8, 1.45, 52, 0, 0), darkArmor)
	addWedge(ctx, "DorsalSpike3", Vector3.new(0.55, 0.9, 0.85), cfRot(0, 1.8, 1.55, 62, 0, 0), darkArmor)

	-- Spiked Tail
	addBlock(ctx, "TailBase", Vector3.new(1.35, 1.15, 1.8), cfRot(0, 1.45, 2.0, -12, 0, 0), armor)
	addBlock(ctx, "TailMid", Vector3.new(0.95, 0.85, 1.75), cfRot(0, 1.25, 3.55, -4, 0, 0), armor)
	addWedge(ctx, "TailTipSpike", Vector3.new(0.75, 0.75, 1.4), cfRot(0, 1.35, 4.9, 0, 0, 0), darkArmor)

	-- Forearms & Massive Legs
	addBlock(ctx, "LeftArm", Vector3.new(0.75, 1.45, 0.85), cfRot(-1.75, 3.05, -0.7, -38, 0, 12), armor)
	addBlock(ctx, "RightArm", Vector3.new(0.75, 1.45, 0.85), cfRot(1.75, 3.05, -0.7, -38, 0, -12), armor)
	addBlock(ctx, "LeftLeg", Vector3.new(1.15, 1.75, 1.45), cfPos(-1.05, 0.9, -0.15), armor)
	addBlock(ctx, "RightLeg", Vector3.new(1.15, 1.75, 1.45), cfPos(1.05, 0.9, -0.15), armor)
	addBlock(ctx, "LeftFootClaws", Vector3.new(0.95, 0.28, 0.45), cfPos(-1.05, 0.2, -0.95), fang)
	addBlock(ctx, "RightFootClaws", Vector3.new(0.95, 0.28, 0.45), cfPos(1.05, 0.2, -0.95), fang)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN 4: GARCHOMP
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Garchomp = function(ctx: BuilderContext)
	local navy = Color3.fromRGB(37, 65, 118)
	local crimson = Color3.fromRGB(220, 38, 38)
	local gold = Color3.fromRGB(250, 204, 21)
	local white = Color3.fromRGB(248, 250, 252)

	addBlock(ctx, "Torso", Vector3.new(2.2, 2.8, 2.0), cfRot(0, 2.75, 0, 12, 0, 0), navy)
	addBlock(ctx, "CrimsonChest", Vector3.new(1.75, 1.55, 0.45), cfRot(0, 3.25, -0.95, 12, 0, 0), crimson)
	addBlock(ctx, "GoldBelly", Vector3.new(1.35, 1.05, 0.45), cfRot(0, 2.05, -0.75, 12, 0, 0), gold)

	-- Hammerhead Shark Head & Yellow Star Snout
	addBlock(ctx, "Head", Vector3.new(1.5, 1.2, 2.2), cfPos(0, 4.75, -0.8), navy)
	addBlock(ctx, "CrimsonJaw", Vector3.new(1.3, 0.42, 1.75), cfPos(0, 4.15, -0.95), crimson)
	addBlock(ctx, "SnoutStar", Vector3.new(0.55, 0.55, 0.16), cfRot(0, 5.05, -1.92, 0, 0, 45), gold, Enum.Material.Neon)
	addBlock(ctx, "LeftEye", Vector3.new(0.24, 0.22, 0.28), cfPos(-0.68, 4.92, -1.35), gold, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.24, 0.22, 0.28), cfPos(0.68, 4.92, -1.35), gold, Enum.Material.Neon)

	-- Twin Hammerhead Jet Projections
	addCylinder(ctx, "LeftHammerPod", Vector3.new(1.25, 0.58, 0.58), cfRot(-1.15, 4.85, -0.55, 0, 14, 0), navy)
	addCylinder(ctx, "RightHammerPod", Vector3.new(1.25, 0.58, 0.58), cfRot(1.15, 4.85, -0.55, 0, -14, 0), navy)
	addBlock(ctx, "LeftHammerTip", Vector3.new(0.25, 0.42, 0.42), cfPos(-1.82, 4.85, -0.4), gold)
	addBlock(ctx, "RightHammerTip", Vector3.new(0.25, 0.42, 0.42), cfPos(1.82, 4.85, -0.4), gold)

	-- Swept Dorsal Land-Shark Fin
	addWedge(ctx, "DorsalFin", Vector3.new(0.35, 2.15, 1.65), cfRot(0, 4.0, 1.25, 26, 0, 0), navy)

	-- Bladed Fin Arms & White Spikes
	addBlock(ctx, "LeftArm", Vector3.new(0.75, 1.9, 0.85), cfRot(-1.65, 3.0, -0.45, -24, 0, 24), navy)
	addBlock(ctx, "RightArm", Vector3.new(0.75, 1.9, 0.85), cfRot(1.65, 3.0, -0.45, -24, 0, -24), navy)
	addWedge(ctx, "LeftArmFin", Vector3.new(0.22, 1.6, 1.35), cfRot(-2.1, 2.8, 0.2, 18, 0, 24), navy)
	addWedge(ctx, "RightArmFin", Vector3.new(0.22, 1.6, 1.35), cfRot(2.1, 2.8, 0.2, 18, 0, -24), navy)
	addWedge(ctx, "LeftArmSpike", Vector3.new(0.26, 0.65, 0.35), cfRot(-1.95, 2.25, -0.95, -55, 0, 18), white)
	addWedge(ctx, "RightArmSpike", Vector3.new(0.26, 0.65, 0.35), cfRot(1.95, 2.25, -0.95, -55, 0, -18), white)

	-- Legs & Shark Caudal Tail Fin
	addBlock(ctx, "LeftLeg", Vector3.new(1.0, 1.85, 1.25), cfPos(-0.9, 0.95, -0.05), navy)
	addBlock(ctx, "RightLeg", Vector3.new(1.0, 1.85, 1.25), cfPos(0.9, 0.95, -0.05), navy)
	addBlock(ctx, "Tail", Vector3.new(0.95, 0.95, 2.6), cfRot(0, 1.6, 2.1, -8, 0, 0), navy)
	addWedge(ctx, "TailFin", Vector3.new(0.26, 2.1, 1.35), cfRot(0, 2.35, 3.65, 18, 0, 0), navy)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN / EPIC HATCHABLE: CHARIZARD
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Charizard = function(ctx: BuilderContext)
	local orange = Color3.fromRGB(249, 115, 22)
	local teal = Color3.fromRGB(56, 189, 248)
	local cream = Color3.fromRGB(254, 243, 199)
	local flameOuter = Color3.fromRGB(251, 146, 60)
	local flameInner = Color3.fromRGB(254, 240, 138)
	local claw = Color3.fromRGB(248, 250, 252)

	addBlock(ctx, "Torso", Vector3.new(2.2, 2.6, 2.0), cfRot(0, 2.25, 0.1, 8, 0, 0), orange)
	addBlock(ctx, "Belly", Vector3.new(1.65, 2.2, 0.45), cfRot(0, 2.15, -0.82, 8, 0, 0), cream)
	addBlock(ctx, "Neck", Vector3.new(0.95, 1.35, 0.95), cfRot(0, 3.9, -0.25, 12, 0, 0), orange)
	addBlock(ctx, "Head", Vector3.new(1.3, 1.05, 1.95), cfPos(0, 4.7, -0.8), orange)
	addWedge(ctx, "LeftHorn", Vector3.new(0.28, 0.75, 0.9), cfRot(-0.45, 5.45, 0.25, 24, 0, 10), orange)
	addWedge(ctx, "RightHorn", Vector3.new(0.28, 0.75, 0.9), cfRot(0.45, 5.45, 0.25, 24, 0, -10), orange)
	addBlock(ctx, "LeftEye", Vector3.new(0.22, 0.24, 0.28), cfPos(-0.58, 4.88, -1.25), flameInner, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.22, 0.24, 0.28), cfPos(0.58, 4.88, -1.25), flameInner, Enum.Material.Neon)

	-- Wide Draconic Wings with Teal Inner Membranes
	addBlock(ctx, "LeftWingFrame", Vector3.new(2.8, 0.34, 0.34), cfRot(-2.1, 4.1, 0.95, 0, -24, 26), orange)
	addBlock(ctx, "RightWingFrame", Vector3.new(2.8, 0.34, 0.34), cfRot(2.1, 4.1, 0.95, 0, 24, -26), orange)
	addBlock(ctx, "LeftWing", Vector3.new(2.6, 2.2, 0.16), cfRot(-2.15, 3.35, 1.2, 0, -24, 16), teal)
	addBlock(ctx, "RightWing", Vector3.new(2.6, 2.2, 0.16), cfRot(2.15, 3.35, 1.2, 0, 24, -16), teal)
	addWedge(ctx, "LeftWingTip", Vector3.new(0.2, 1.3, 1.2), cfRot(-3.45, 4.3, 1.65, 0, -114, 14), orange)
	addWedge(ctx, "RightWingTip", Vector3.new(0.2, 1.3, 1.2), cfRot(3.45, 4.3, 1.65, 0, 114, -14), orange)

	-- Forearms & Legs
	addBlock(ctx, "LeftArm", Vector3.new(0.58, 1.25, 0.65), cfRot(-1.45, 2.95, -0.65, -36, 0, 14), orange)
	addBlock(ctx, "RightArm", Vector3.new(0.58, 1.25, 0.65), cfRot(1.45, 2.95, -0.65, -36, 0, -14), orange)
	addBlock(ctx, "LeftLeg", Vector3.new(0.95, 1.45, 1.25), cfPos(-0.85, 0.75, 0), orange)
	addBlock(ctx, "RightLeg", Vector3.new(0.95, 1.45, 1.25), cfPos(0.85, 0.75, 0), orange)
	addBlock(ctx, "LeftClaws", Vector3.new(0.75, 0.24, 0.35), cfPos(-0.85, 0.18, -0.72), claw)
	addBlock(ctx, "RightClaws", Vector3.new(0.75, 0.24, 0.35), cfPos(0.85, 0.18, -0.72), claw)

	-- Thick Curving Tail + Multi-Layered Neon Flame
	addBlock(ctx, "TailBase", Vector3.new(0.95, 0.9, 1.85), cfRot(0, 1.25, 1.85, -14, 0, 0), orange)
	addBlock(ctx, "TailTip", Vector3.new(0.55, 0.55, 1.55), cfRot(0, 1.55, 3.25, 22, 0, 0), orange)
	addSphere(ctx, "TailFlameOuter", Vector3.new(0.82, 1.25, 0.82), cfPos(0, 2.35, 3.95), flameOuter, Enum.Material.Neon)
	addSphere(ctx, "TailFlameCore", Vector3.new(0.45, 0.75, 0.45), cfPos(0, 2.25, 3.95), flameInner, Enum.Material.Neon)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 1: PIDGEY (Common)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Pidgey = function(ctx: BuilderContext)
	local brown = Color3.fromRGB(180, 130, 90)
	local darkBrown = Color3.fromRGB(120, 82, 52)
	local cream = Color3.fromRGB(254, 243, 199)
	local beak = Color3.fromRGB(245, 158, 11)
	local eye = Color3.fromRGB(15, 23, 42)

	addBlock(ctx, "Torso", Vector3.new(1.35, 1.35, 1.7), cfRot(0, 1.25, 0.1, -12, 0, 0), brown)
	addBlock(ctx, "Chest", Vector3.new(1.18, 1.05, 0.65), cfRot(0, 1.15, -0.65, -12, 0, 0), cream)
	addBlock(ctx, "Head", Vector3.new(1.15, 1.1, 1.15), cfPos(0, 2.25, -0.45), brown)
	addWedge(ctx, "CrestCenter", Vector3.new(0.42, 0.65, 0.95), cfRot(0, 2.95, -0.15, 16, 0, 0), cream)
	addWedge(ctx, "CrestBack", Vector3.new(0.62, 0.45, 0.75), cfRot(0, 2.75, 0.25, 26, 0, 0), brown)
	addWedge(ctx, "Beak", Vector3.new(0.42, 0.36, 0.65), cfRot(0, 2.1, -1.25, 0, 180, 0), beak)

	addBlock(ctx, "LeftEyeMask", Vector3.new(0.14, 0.26, 0.52), cfPos(-0.56, 2.32, -0.62), eye)
	addBlock(ctx, "RightEyeMask", Vector3.new(0.14, 0.26, 0.52), cfPos(0.56, 2.32, -0.62), eye)
	addBlock(ctx, "LeftEye", Vector3.new(0.18, 0.18, 0.18), cfPos(-0.58, 2.35, -0.78), cream)
	addBlock(ctx, "RightEye", Vector3.new(0.18, 0.18, 0.18), cfPos(0.58, 2.35, -0.78), cream)

	addBlock(ctx, "LeftWing", Vector3.new(0.32, 0.95, 1.55), cfRot(-0.82, 1.35, 0.25, -14, 0, 10), darkBrown)
	addBlock(ctx, "RightWing", Vector3.new(0.32, 0.95, 1.55), cfRot(0.82, 1.35, 0.25, -14, 0, -10), darkBrown)
	addBlock(ctx, "LeftWingTip", Vector3.new(0.24, 0.55, 0.85), cfRot(-0.88, 1.05, 0.75, -14, 0, 10), cream)
	addBlock(ctx, "RightWingTip", Vector3.new(0.24, 0.55, 0.85), cfRot(0.88, 1.05, 0.75, -14, 0, -10), cream)

	addBlock(ctx, "Tail", Vector3.new(0.95, 0.22, 1.15), cfRot(0, 1.05, 1.4, -22, 0, 0), darkBrown)
	addBlock(ctx, "LeftLeg", Vector3.new(0.22, 0.65, 0.22), cfPos(-0.35, 0.38, -0.05), beak)
	addBlock(ctx, "RightLeg", Vector3.new(0.22, 0.65, 0.22), cfPos(0.35, 0.38, -0.05), beak)
	addBlock(ctx, "Feet", Vector3.new(1.05, 0.16, 0.65), cfPos(0, 0.08, -0.18), beak)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 2: RATTATA (Common)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Rattata = function(ctx: BuilderContext)
	local purple = Color3.fromRGB(147, 51, 234)
	local pale = Color3.fromRGB(241, 245, 249)
	local red = Color3.fromRGB(220, 38, 38)
	local tooth = Color3.fromRGB(255, 255, 255)

	addBlock(ctx, "Torso", Vector3.new(1.35, 1.15, 1.85), cfPos(0, 1.05, 0.1), purple)
	addBlock(ctx, "Belly", Vector3.new(1.2, 0.55, 1.6), cfPos(0, 0.72, 0.05), pale)
	addBlock(ctx, "Head", Vector3.new(1.25, 1.15, 1.35), cfPos(0, 1.6, -1.1), purple)
	addBlock(ctx, "Snout", Vector3.new(1.05, 0.55, 0.65), cfPos(0, 1.32, -1.7), pale)
	addBlock(ctx, "BuckTooth", Vector3.new(0.34, 0.36, 0.16), cfPos(0, 1.05, -2.02), tooth)

	addBlock(ctx, "LeftEye", Vector3.new(0.22, 0.26, 0.18), cfPos(-0.48, 1.75, -1.72), red)
	addBlock(ctx, "RightEye", Vector3.new(0.22, 0.26, 0.18), cfPos(0.48, 1.75, -1.72), red)
	addBlock(ctx, "LeftEar", Vector3.new(0.55, 0.72, 0.24), cfRot(-0.62, 2.32, -0.82, 0, 18, 22), purple)
	addBlock(ctx, "RightEar", Vector3.new(0.55, 0.72, 0.24), cfRot(0.62, 2.32, -0.82, 0, -18, -22), purple)
	addBlock(ctx, "LeftWhisker", Vector3.new(0.65, 0.08, 0.08), cfRot(-0.78, 1.38, -1.72, 0, 14, 0), pale)
	addBlock(ctx, "RightWhisker", Vector3.new(0.65, 0.08, 0.08), cfRot(0.78, 1.38, -1.72, 0, -14, 0), pale)

	addBlock(ctx, "FrontLeftLeg", Vector3.new(0.36, 0.65, 0.36), cfPos(-0.48, 0.35, -0.58), pale)
	addBlock(ctx, "FrontRightLeg", Vector3.new(0.36, 0.65, 0.36), cfPos(0.48, 0.35, -0.58), pale)
	addBlock(ctx, "BackLeftLeg", Vector3.new(0.44, 0.75, 0.52), cfPos(-0.52, 0.4, 0.68), purple)
	addBlock(ctx, "BackRightLeg", Vector3.new(0.44, 0.75, 0.52), cfPos(0.52, 0.4, 0.68), purple)

	-- Curled Segmented Purple Tail
	addBlock(ctx, "TailBase", Vector3.new(0.28, 0.28, 1.0), cfRot(0, 1.2, 1.45, 22, 0, 0), purple)
	addBlock(ctx, "TailMid", Vector3.new(0.24, 0.95, 0.24), cfRot(0, 1.85, 1.95, -16, 0, 0), purple)
	addBlock(ctx, "TailCurl", Vector3.new(0.24, 0.24, 0.75), cfRot(0, 2.35, 1.6, 0, 0, 0), purple)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 3: CATERPIE (Common)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Caterpie = function(ctx: BuilderContext)
	local green = Color3.fromRGB(34, 197, 94)
	local yellow = Color3.fromRGB(253, 224, 71)
	local antennaRed = Color3.fromRGB(244, 63, 94)
	local dark = Color3.fromRGB(15, 23, 42)

	-- Segmented Caterpillar Body
	addSphere(ctx, "Head", Vector3.new(1.55, 1.5, 1.45), cfPos(0, 1.65, -1.45), green)
	addSphere(ctx, "Segment1", Vector3.new(1.3, 1.25, 1.15), cfPos(0, 1.05, -0.45), green)
	addSphere(ctx, "Segment2", Vector3.new(1.25, 1.18, 1.15), cfPos(0, 0.85, 0.52), green)
	addSphere(ctx, "Segment3", Vector3.new(1.12, 1.05, 1.08), cfPos(0, 0.78, 1.42), green)
	addSphere(ctx, "Segment4", Vector3.new(0.9, 0.85, 0.95), cfPos(0, 0.75, 2.2), green)
	addWedge(ctx, "Tail", Vector3.new(0.45, 0.55, 0.85), cfRot(0, 1.05, 2.85, 18, 0, 0), yellow)

	-- Yellow Underbelly & Side Ring Spots
	addBlock(ctx, "Belly", Vector3.new(0.85, 0.42, 2.95), cfPos(0, 0.42, 0.6), yellow)
	addSphere(ctx, "LeftSpot", Vector3.new(0.22, 0.48, 0.48), cfPos(-0.62, 1.0, 0.5), yellow)
	addSphere(ctx, "RightSpot", Vector3.new(0.22, 0.48, 0.48), cfPos(0.62, 1.0, 0.5), yellow)

	-- Iconic Red Y-Shaped Antenna
	addBlock(ctx, "AntennaStem", Vector3.new(0.22, 0.55, 0.22), cfRot(0, 2.48, -1.75, 18, 0, 0), antennaRed)
	addBlock(ctx, "AntennaLeft", Vector3.new(0.2, 0.65, 0.2), cfRot(-0.28, 2.9, -1.9, 18, 0, 32), antennaRed)
	addBlock(ctx, "AntennaRight", Vector3.new(0.2, 0.65, 0.2), cfRot(0.28, 2.9, -1.9, 18, 0, -32), antennaRed)

	-- Ringed Eyes & Suction Feet
	addSphere(ctx, "LeftEyeRing", Vector3.new(0.44, 0.48, 0.22), cfPos(-0.48, 1.78, -2.08), yellow)
	addSphere(ctx, "RightEyeRing", Vector3.new(0.44, 0.48, 0.22), cfPos(0.48, 1.78, -2.08), yellow)
	addSphere(ctx, "LeftEye", Vector3.new(0.26, 0.3, 0.22), cfPos(-0.48, 1.78, -2.14), dark)
	addSphere(ctx, "RightEye", Vector3.new(0.26, 0.3, 0.22), cfPos(0.48, 1.78, -2.14), dark)

	addSphere(ctx, "FootFrontLeft", Vector3.new(0.36, 0.32, 0.36), cfPos(-0.45, 0.18, -0.35), yellow)
	addSphere(ctx, "FootFrontRight", Vector3.new(0.36, 0.32, 0.36), cfPos(0.45, 0.18, -0.35), yellow)
	addSphere(ctx, "FootBackLeft", Vector3.new(0.36, 0.32, 0.36), cfPos(-0.42, 0.18, 0.85), yellow)
	addSphere(ctx, "FootBackRight", Vector3.new(0.36, 0.32, 0.36), cfPos(0.42, 0.18, 0.85), yellow)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 4: PIKACHU (Rare)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Pikachu = function(ctx: BuilderContext)
	local yellow = Color3.fromRGB(250, 204, 21)
	local red = Color3.fromRGB(239, 68, 68)
	local brown = Color3.fromRGB(120, 53, 15)
	local black = Color3.fromRGB(15, 23, 42)

	addBlock(ctx, "Torso", Vector3.new(1.5, 1.65, 1.35), cfPos(0, 1.15, 0), yellow)
	addBlock(ctx, "Head", Vector3.new(1.48, 1.32, 1.38), cfPos(0, 2.48, -0.1), yellow)
	addBlock(ctx, "BackStripeTop", Vector3.new(1.32, 0.24, 0.22), cfPos(0, 1.5, 0.64), brown)
	addBlock(ctx, "BackStripeBottom", Vector3.new(1.32, 0.24, 0.22), cfPos(0, 1.0, 0.64), brown)

	-- Pointy Black-Tipped Ears
	addBlock(ctx, "LeftEarBase", Vector3.new(0.32, 0.95, 0.32), cfRot(-0.62, 3.45, -0.05, 0, 0, 24), yellow)
	addWedge(ctx, "LeftEarTip", Vector3.new(0.32, 0.55, 0.32), cfRot(-0.92, 4.1, -0.05, 0, 90, 24), black)
	addBlock(ctx, "RightEarBase", Vector3.new(0.32, 0.95, 0.32), cfRot(0.62, 3.45, -0.05, 0, 0, -24), yellow)
	addWedge(ctx, "RightEarTip", Vector3.new(0.32, 0.55, 0.32), cfRot(0.92, 4.1, -0.05, 0, -90, -24), black)

	-- Eyes, Nose & Red Cheek Dots
	addBlock(ctx, "LeftEye", Vector3.new(0.24, 0.26, 0.14), cfPos(-0.36, 2.6, -0.78), black)
	addBlock(ctx, "RightEye", Vector3.new(0.24, 0.26, 0.14), cfPos(0.36, 2.6, -0.78), black)
	addBlock(ctx, "Nose", Vector3.new(0.14, 0.10, 0.12), cfPos(0, 2.4, -0.82), black)
	addSphere(ctx, "LeftCheek", Vector3.new(0.36, 0.36, 0.16), cfPos(-0.56, 2.22, -0.76), red)
	addSphere(ctx, "RightCheek", Vector3.new(0.36, 0.36, 0.16), cfPos(0.56, 2.22, -0.76), red)

	-- Limbs
	addBlock(ctx, "LeftArm", Vector3.new(0.38, 0.78, 0.42), cfRot(-0.88, 1.45, -0.35, -30, 0, 18), yellow)
	addBlock(ctx, "RightArm", Vector3.new(0.38, 0.78, 0.42), cfRot(0.88, 1.45, -0.35, -30, 0, -18), yellow)
	addBlock(ctx, "LeftLeg", Vector3.new(0.46, 0.38, 0.85), cfPos(-0.46, 0.2, -0.22), yellow)
	addBlock(ctx, "RightLeg", Vector3.new(0.46, 0.38, 0.85), cfPos(0.46, 0.2, -0.22), yellow)

	-- Zig-Zag Lightning-Bolt Tail
	addBlock(ctx, "TailBase", Vector3.new(0.18, 0.32, 0.72), cfRot(0, 0.9, 0.92, 32, 0, 0), brown)
	addBlock(ctx, "TailBolt1", Vector3.new(0.18, 0.82, 0.44), cfRot(0, 1.55, 1.35, -28, 0, 0), yellow)
	addBlock(ctx, "Tail", Vector3.new(0.18, 1.15, 0.78), cfRot(0, 2.35, 1.85, 24, 0, 0), yellow)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 5: SQUIRTLE (Rare)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Squirtle = function(ctx: BuilderContext)
	local blue = Color3.fromRGB(56, 189, 248)
	local shell = Color3.fromRGB(180, 83, 9)
	local cream = Color3.fromRGB(254, 243, 199)
	local white = Color3.fromRGB(248, 250, 252)
	local dark = Color3.fromRGB(15, 23, 42)

	addBlock(ctx, "Torso", Vector3.new(1.55, 1.75, 1.2), cfPos(0, 1.35, -0.05), blue)
	addBlock(ctx, "PlastronBelly", Vector3.new(1.38, 1.55, 0.35), cfPos(0, 1.32, -0.62), cream)
	addSphere(ctx, "ShellBack", Vector3.new(1.85, 1.95, 1.3), cfPos(0, 1.4, 0.62), shell)
	addBlock(ctx, "ShellRim", Vector3.new(1.92, 1.85, 0.35), cfPos(0, 1.38, 0.18), white)

	addSphere(ctx, "Head", Vector3.new(1.45, 1.38, 1.42), cfPos(0, 2.75, -0.35), blue)
	addBlock(ctx, "LeftEye", Vector3.new(0.24, 0.34, 0.16), cfPos(-0.36, 2.86, -1.02), dark)
	addBlock(ctx, "RightEye", Vector3.new(0.24, 0.34, 0.16), cfPos(0.36, 2.86, -1.02), dark)
	addBlock(ctx, "Smile", Vector3.new(0.55, 0.10, 0.12), cfPos(0, 2.48, -1.02), dark)

	addBlock(ctx, "LeftArm", Vector3.new(0.48, 0.95, 0.48), cfRot(-1.05, 1.65, -0.4, -26, 0, 22), blue)
	addBlock(ctx, "RightArm", Vector3.new(0.48, 0.95, 0.48), cfRot(1.05, 1.65, -0.4, -26, 0, -22), blue)
	addBlock(ctx, "LeftLeg", Vector3.new(0.58, 0.85, 0.72), cfPos(-0.56, 0.42, -0.15), blue)
	addBlock(ctx, "RightLeg", Vector3.new(0.58, 0.85, 0.72), cfPos(0.56, 0.42, -0.15), blue)

	-- Thick Curled Squirrel Tail
	addBlock(ctx, "TailBase", Vector3.new(0.55, 0.55, 0.95), cfRot(0, 0.82, 1.25, 18, 0, 0), blue)
	addBlock(ctx, "TailMid", Vector3.new(0.62, 1.05, 0.62), cfRot(0, 1.45, 1.78, -12, 0, 0), blue)
	addSphere(ctx, "Tail", Vector3.new(0.88, 0.92, 0.88), cfPos(0, 1.85, 1.55), blue)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 6: BULBASAUR (Rare)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Bulbasaur = function(ctx: BuilderContext)
	local teal = Color3.fromRGB(45, 212, 191)
	local darkTeal = Color3.fromRGB(15, 118, 110)
	local bulbGreen = Color3.fromRGB(22, 163, 74)
	local darkGreen = Color3.fromRGB(21, 128, 61)
	local eyeRed = Color3.fromRGB(220, 38, 38)

	addBlock(ctx, "Torso", Vector3.new(1.85, 1.25, 2.25), cfPos(0, 1.05, 0.15), teal)
	addBlock(ctx, "BackSpotLeft", Vector3.new(0.42, 0.25, 0.52), cfPos(-0.78, 1.35, -0.25), darkTeal)
	addBlock(ctx, "BackSpotRight", Vector3.new(0.42, 0.25, 0.52), cfPos(0.78, 1.25, 0.55), darkTeal)

	-- Wide Head, Pointed Ear Nubs & Crimson Eyes
	addBlock(ctx, "Head", Vector3.new(1.75, 1.22, 1.35), cfPos(0, 1.45, -1.25), teal)
	addBlock(ctx, "ForeheadSpot", Vector3.new(0.48, 0.32, 0.16), cfPos(-0.22, 1.88, -1.9), darkTeal)
	addWedge(ctx, "LeftEar", Vector3.new(0.35, 0.45, 0.45), cfRot(-0.68, 2.25, -1.05, 0, 0, 12), teal)
	addWedge(ctx, "RightEar", Vector3.new(0.35, 0.45, 0.45), cfRot(0.68, 2.25, -1.05, 0, 0, -12), teal)
	addBlock(ctx, "LeftEye", Vector3.new(0.32, 0.34, 0.16), cfPos(-0.52, 1.56, -1.9), eyeRed)
	addBlock(ctx, "RightEye", Vector3.new(0.32, 0.34, 0.16), cfPos(0.52, 1.56, -1.9), eyeRed)

	-- Faceted Green Plant Bulb on Back
	addSphere(ctx, "BulbCore", Vector3.new(1.95, 1.55, 2.05), cfPos(0, 2.15, 0.42), bulbGreen)
	addCornerWedge(ctx, "BulbFacetFL", Vector3.new(0.95, 0.85, 0.95), cfRot(-0.42, 2.75, 0.0, 0, 90, 0), darkGreen)
	addCornerWedge(ctx, "BulbFacetFR", Vector3.new(0.95, 0.85, 0.95), cfRot(0.42, 2.75, 0.0, 0, 0, 0), darkGreen)
	addWedge(ctx, "BulbCrownFront", Vector3.new(0.75, 0.72, 0.75), cfRot(0, 3.12, 0.25, 0, 180, 0), bulbGreen)
	addWedge(ctx, "BulbCrownBack", Vector3.new(0.75, 0.72, 0.75), cfRot(0, 3.12, 0.65, 0, 0, 0), bulbGreen)

	-- 4 Sturdy Quadruped Legs
	addBlock(ctx, "FrontLeftLeg", Vector3.new(0.55, 0.92, 0.55), cfPos(-0.72, 0.46, -0.68), teal)
	addBlock(ctx, "FrontRightLeg", Vector3.new(0.55, 0.92, 0.55), cfPos(0.72, 0.46, -0.68), teal)
	addBlock(ctx, "BackLeftLeg", Vector3.new(0.58, 0.92, 0.58), cfPos(-0.72, 0.46, 0.88), teal)
	addBlock(ctx, "BackRightLeg", Vector3.new(0.58, 0.92, 0.58), cfPos(0.72, 0.46, 0.88), teal)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 7: GENGAR (Epic)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Gengar = function(ctx: BuilderContext)
	local purple = Color3.fromRGB(88, 28, 135)
	local darkPurple = Color3.fromRGB(59, 7, 100)
	local eyeRed = Color3.fromRGB(239, 68, 68)
	local grinWhite = Color3.fromRGB(248, 250, 252)
	local dark = Color3.fromRGB(15, 23, 42)

	addSphere(ctx, "Torso", Vector3.new(3.0, 2.9, 2.75), cfPos(0, 1.95, 0), purple)
	addWedge(ctx, "LeftEar", Vector3.new(0.65, 1.35, 0.85), cfRot(-1.15, 3.45, -0.05, 0, 0, 28), purple)
	addWedge(ctx, "RightEar", Vector3.new(0.65, 1.35, 0.85), cfRot(1.15, 3.45, -0.05, 0, 0, -28), purple)

	-- Jagged Head & Back Spikes
	addWedge(ctx, "HeadSpikeCenter", Vector3.new(0.5, 0.85, 0.8), cfRot(0, 3.55, 0.25, 14, 0, 0), darkPurple)
	addWedge(ctx, "BackSpikeTop", Vector3.new(0.55, 0.8, 0.85), cfRot(0, 2.85, 1.25, 45, 0, 0), darkPurple)
	addWedge(ctx, "BackSpikeMid", Vector3.new(0.55, 0.75, 0.85), cfRot(0, 2.0, 1.45, 62, 0, 0), darkPurple)
	addWedge(ctx, "Tail", Vector3.new(0.75, 0.72, 1.15), cfRot(0, 0.95, 1.55, 0, 0, 0), darkPurple)

	-- Slanted Red Neon Eyes & Wide Mischievous Grin
	addBlock(ctx, "LeftEye", Vector3.new(0.68, 0.30, 0.20), cfRot(-0.58, 2.45, -1.26, 0, 16, -22), eyeRed, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.68, 0.30, 0.20), cfRot(0.58, 2.45, -1.26, 0, -16, 22), eyeRed, Enum.Material.Neon)
	addBlock(ctx, "GrinBase", Vector3.new(1.75, 0.52, 0.24), cfPos(0, 1.65, -1.32), grinWhite)
	addBlock(ctx, "GrinLine1", Vector3.new(0.08, 0.54, 0.26), cfPos(-0.42, 1.65, -1.34), dark)
	addBlock(ctx, "GrinLine2", Vector3.new(0.08, 0.54, 0.26), cfPos(0, 1.65, -1.34), dark)
	addBlock(ctx, "GrinLine3", Vector3.new(0.08, 0.54, 0.26), cfPos(0.42, 1.65, -1.34), dark)

	-- Stubby Arms & Legs
	addBlock(ctx, "LeftArm", Vector3.new(0.72, 1.25, 0.72), cfRot(-1.55, 1.85, -0.35, -24, 0, 28), purple)
	addBlock(ctx, "RightArm", Vector3.new(0.72, 1.25, 0.72), cfRot(1.55, 1.85, -0.35, -24, 0, -28), purple)
	addBlock(ctx, "LeftLeg", Vector3.new(0.88, 1.0, 1.1), cfPos(-0.85, 0.5, -0.05), purple)
	addBlock(ctx, "RightLeg", Vector3.new(0.88, 1.0, 1.1), cfPos(0.85, 0.5, -0.05), purple)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 8: LUCARIO (Epic)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Lucario = function(ctx: BuilderContext)
	local blue = Color3.fromRGB(37, 99, 235)
	local black = Color3.fromRGB(15, 23, 42)
	local cream = Color3.fromRGB(254, 243, 199)
	local silver = Color3.fromRGB(226, 232, 240)
	local eyeRed = Color3.fromRGB(239, 68, 68)

	addBlock(ctx, "Torso", Vector3.new(1.35, 1.75, 1.05), cfPos(0, 2.55, 0), cream)
	addBlock(ctx, "ShoulderCollar", Vector3.new(1.55, 0.45, 1.12), cfPos(0, 3.35, 0), black)
	addWedge(ctx, "ChestSpike", Vector3.new(0.32, 0.36, 0.65), cfRot(0, 2.85, -0.78, 0, 180, 0), silver)

	-- Jackal Head, Black Mask, Tall Ears & Trailing Aura Sensors
	addBlock(ctx, "Head", Vector3.new(1.1, 1.1, 1.45), cfPos(0, 4.15, -0.2), blue)
	addBlock(ctx, "FaceMask", Vector3.new(1.16, 0.46, 0.72), cfPos(0, 4.2, -0.62), black)
	addBlock(ctx, "LeftEye", Vector3.new(0.22, 0.18, 0.18), cfPos(-0.34, 4.22, -0.96), eyeRed, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.22, 0.18, 0.18), cfPos(0.34, 4.22, -0.96), eyeRed, Enum.Material.Neon)
	addWedge(ctx, "LeftEar", Vector3.new(0.32, 1.25, 0.42), cfRot(-0.42, 5.2, -0.05, 10, 0, 10), blue)
	addWedge(ctx, "RightEar", Vector3.new(0.32, 1.25, 0.42), cfRot(0.42, 5.2, -0.05, 10, 0, -10), blue)
	addBlock(ctx, "AuraSensorLeft", Vector3.new(0.26, 0.95, 0.34), cfRot(-0.48, 3.9, 0.78, 38, 0, 14), black)
	addBlock(ctx, "AuraSensorRight", Vector3.new(0.26, 0.95, 0.34), cfRot(0.48, 3.9, 0.78, 38, 0, -14), black)

	-- Arms with Black Forearms & Paw Spikes
	addBlock(ctx, "LeftUpperArm", Vector3.new(0.45, 0.95, 0.45), cfRot(-1.0, 2.95, -0.1, -12, 0, 12), black)
	addBlock(ctx, "RightUpperArm", Vector3.new(0.45, 0.95, 0.45), cfRot(1.0, 2.95, -0.1, -12, 0, -12), black)
	addBlock(ctx, "LeftForearm", Vector3.new(0.52, 0.92, 0.52), cfRot(-1.12, 2.15, -0.4, -30, 0, 8), blue)
	addBlock(ctx, "RightForearm", Vector3.new(0.52, 0.92, 0.52), cfRot(1.12, 2.15, -0.4, -30, 0, -8), blue)
	addWedge(ctx, "LeftPawSpike", Vector3.new(0.18, 0.24, 0.38), cfRot(-1.18, 1.82, -0.78, 0, 180, 0), silver)
	addWedge(ctx, "RightPawSpike", Vector3.new(0.18, 0.24, 0.38), cfRot(1.18, 1.82, -0.78, 0, 180, 0), silver)

	-- Athletic Jackal Legs & Tail
	addBlock(ctx, "LeftThigh", Vector3.new(0.75, 1.05, 0.85), cfPos(-0.52, 1.35, 0), blue)
	addBlock(ctx, "RightThigh", Vector3.new(0.75, 1.05, 0.85), cfPos(0.52, 1.35, 0), blue)
	addBlock(ctx, "LeftLeg", Vector3.new(0.46, 1.05, 0.55), cfPos(-0.52, 0.52, -0.08), black)
	addBlock(ctx, "RightLeg", Vector3.new(0.46, 1.05, 0.55), cfPos(0.52, 0.52, -0.08), black)
	addWedge(ctx, "Tail", Vector3.new(0.45, 0.55, 1.45), cfRot(0, 1.7, 1.15, 12, 0, 0), blue)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 9: ZAPDOS (Legendary)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Zapdos = function(ctx: BuilderContext)
	local yellow = Color3.fromRGB(250, 204, 21)
	local black = Color3.fromRGB(15, 23, 42)
	local orange = Color3.fromRGB(249, 115, 22)
	local voltNeon = Color3.fromRGB(254, 240, 138)

	addSphere(ctx, "Torso", Vector3.new(1.85, 1.75, 2.2), cfPos(0, 2.4, 0), yellow)
	addBlock(ctx, "Head", Vector3.new(1.15, 1.1, 1.35), cfPos(0, 3.45, -0.85), yellow)
	addWedge(ctx, "HeadCrestTop", Vector3.new(0.65, 1.05, 1.45), cfRot(0, 4.15, -0.25, 22, 0, 0), yellow)
	addWedge(ctx, "HeadCrestLeft", Vector3.new(0.42, 0.72, 1.05), cfRot(-0.55, 3.85, -0.25, 16, -24, 26), yellow)
	addWedge(ctx, "HeadCrestRight", Vector3.new(0.42, 0.72, 1.05), cfRot(0.55, 3.85, -0.25, 16, 24, -26), yellow)
	addWedge(ctx, "Beak", Vector3.new(0.42, 0.42, 1.45), cfRot(0, 3.25, -2.05, 0, 180, 0), orange)
	addBlock(ctx, "LeftEye", Vector3.new(0.22, 0.20, 0.24), cfPos(-0.52, 3.58, -1.28), orange, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.22, 0.20, 0.24), cfPos(0.52, 3.58, -1.28), orange, Enum.Material.Neon)

	-- Jagged Spiky Electric Wings (Yellow Outer + Black Inner + Neon Bolts)
	addBlock(ctx, "LeftWing", Vector3.new(3.2, 0.32, 1.55), cfRot(-2.25, 2.95, 0.15, 0, -14, 18), yellow)
	addBlock(ctx, "RightWing", Vector3.new(3.2, 0.32, 1.55), cfRot(2.25, 2.95, 0.15, 0, 14, -18), yellow)
	addBlock(ctx, "LeftWingInner", Vector3.new(2.75, 0.26, 1.15), cfRot(-2.1, 2.7, 0.48, 0, -18, 14), black)
	addBlock(ctx, "RightWingInner", Vector3.new(2.75, 0.26, 1.15), cfRot(2.1, 2.7, 0.48, 0, 18, -14), black)
	addWedge(ctx, "LeftWingBolt", Vector3.new(0.32, 1.15, 1.85), cfRot(-4.1, 3.45, 0.15, 0, -90, 22), voltNeon, Enum.Material.Neon)
	addWedge(ctx, "RightWingBolt", Vector3.new(0.32, 1.15, 1.85), cfRot(4.1, 3.45, 0.15, 0, 90, -22), voltNeon, Enum.Material.Neon)

	-- Spiky Electric Tail & Orange Talons
	addWedge(ctx, "TailCenter", Vector3.new(0.75, 0.45, 1.95), cfRot(0, 2.35, 1.95, 12, 0, 0), yellow)
	addWedge(ctx, "TailLeft", Vector3.new(0.45, 0.36, 1.55), cfRot(-0.65, 2.25, 1.75, 12, -24, 0), black)
	addWedge(ctx, "TailRight", Vector3.new(0.45, 0.36, 1.55), cfRot(0.65, 2.25, 1.75, 12, 24, 0), black)
	addBlock(ctx, "LeftLeg", Vector3.new(0.28, 1.2, 0.28), cfPos(-0.48, 1.0, -0.1), orange)
	addBlock(ctx, "RightLeg", Vector3.new(0.28, 1.2, 0.28), cfPos(0.48, 1.0, -0.1), orange)
	addBlock(ctx, "LeftTalon", Vector3.new(0.65, 0.22, 0.85), cfPos(-0.48, 0.35, -0.25), orange)
	addBlock(ctx, "RightTalon", Vector3.new(0.65, 0.22, 0.85), cfPos(0.48, 0.35, -0.25), orange)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 10: RAYQUAZA (Legendary)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Rayquaza = function(ctx: BuilderContext)
	local green = Color3.fromRGB(22, 163, 74)
	local darkGreen = Color3.fromRGB(20, 83, 45)
	local goldNeon = Color3.fromRGB(250, 204, 21)
	local crimson = Color3.fromRGB(220, 38, 38)

	-- S-Curved Floating Segmented Serpentine Body
	addBlock(ctx, "Head", Vector3.new(1.55, 1.15, 2.15), cfPos(0, 4.95, -1.45), green)
	addBlock(ctx, "JawTrim", Vector3.new(1.58, 0.28, 1.95), cfPos(0, 4.35, -1.5), crimson)
	addWedge(ctx, "LeftHorn", Vector3.new(0.32, 0.65, 1.45), cfRot(-0.62, 5.55, -0.35, 18, -14, 16), green)
	addWedge(ctx, "RightHorn", Vector3.new(0.32, 0.65, 1.45), cfRot(0.62, 5.55, -0.35, 18, 14, -16), green)
	addBlock(ctx, "LeftEye", Vector3.new(0.24, 0.24, 0.32), cfPos(-0.72, 5.08, -1.9), goldNeon, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.24, 0.24, 0.32), cfPos(0.72, 5.08, -1.9), goldNeon, Enum.Material.Neon)

	addBlock(ctx, "Segment1", Vector3.new(1.35, 1.35, 1.65), cfRot(0, 4.0, -0.25, 38, 0, 0), green)
	addBlock(ctx, "Ring1", Vector3.new(1.48, 1.48, 0.28), cfRot(0, 4.0, -0.25, 38, 0, 0), goldNeon, Enum.Material.Neon)

	addBlock(ctx, "Segment2", Vector3.new(1.35, 1.35, 1.85), cfRot(0, 2.9, 0.95, 22, 0, 0), green)
	addBlock(ctx, "Ring2", Vector3.new(1.48, 1.48, 0.28), cfRot(0, 2.9, 0.95, 22, 0, 0), goldNeon, Enum.Material.Neon)

	addBlock(ctx, "Segment3", Vector3.new(1.25, 1.25, 1.85), cfRot(0, 2.15, 2.35, -18, 0, 0), darkGreen)
	addBlock(ctx, "Ring3", Vector3.new(1.38, 1.38, 0.28), cfRot(0, 2.15, 2.35, -18, 0, 0), goldNeon, Enum.Material.Neon)

	addBlock(ctx, "Segment4", Vector3.new(1.12, 1.12, 1.75), cfRot(0, 2.85, 3.65, -28, 0, 0), green)
	addBlock(ctx, "Ring4", Vector3.new(1.24, 1.24, 0.26), cfRot(0, 2.85, 3.65, -28, 0, 0), goldNeon, Enum.Material.Neon)

	addBlock(ctx, "Tail", Vector3.new(0.85, 0.85, 1.65), cfRot(0, 3.5, 4.85, -10, 0, 0), green)

	-- Twin Shoulder Fins, Small Forearms & Tail Rudder Fins
	addWedge(ctx, "LeftShoulderFin", Vector3.new(0.24, 1.55, 1.25), cfRot(-1.15, 4.15, 0.0, 14, -36, 48), crimson)
	addWedge(ctx, "RightShoulderFin", Vector3.new(0.24, 1.55, 1.25), cfRot(1.15, 4.15, 0.0, 14, 36, -48), crimson)
	addBlock(ctx, "LeftArm", Vector3.new(0.36, 0.95, 0.42), cfRot(-0.92, 3.2, -0.75, -42, 0, 16), green)
	addBlock(ctx, "RightArm", Vector3.new(0.36, 0.95, 0.42), cfRot(0.92, 3.2, -0.75, -42, 0, -16), green)
	addWedge(ctx, "TailFinLeft", Vector3.new(0.22, 1.05, 1.25), cfRot(-0.72, 3.6, 5.55, 0, -28, 65), crimson)
	addWedge(ctx, "TailFinRight", Vector3.new(0.22, 1.05, 1.25), cfRot(0.72, 3.6, 5.55, 0, 28, -65), crimson)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 11: MEWTWO (Legendary)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Mewtwo = function(ctx: BuilderContext)
	local silver = Color3.fromRGB(226, 232, 240)
	local purple = Color3.fromRGB(147, 51, 234)
	local eyeNeon = Color3.fromRGB(168, 85, 247)

	addBlock(ctx, "Torso", Vector3.new(1.3, 1.65, 1.0), cfPos(0, 3.15, 0), silver)
	addBlock(ctx, "ChestPlate", Vector3.new(1.42, 0.85, 0.55), cfPos(0, 3.45, -0.35), silver)
	addSphere(ctx, "PurpleBelly", Vector3.new(1.42, 1.35, 1.35), cfPos(0, 1.95, 0.1), purple)

	-- Feline Head, Blunt Ears, Neck Tube & Glowing Psychic Eyes
	addBlock(ctx, "Head", Vector3.new(1.18, 1.1, 1.35), cfPos(0, 4.6, -0.25), silver)
	addBlock(ctx, "LeftEar", Vector3.new(0.34, 0.62, 0.38), cfRot(-0.44, 5.38, -0.15, 0, 0, 10), silver)
	addBlock(ctx, "RightEar", Vector3.new(0.34, 0.62, 0.38), cfRot(0.44, 5.38, -0.15, 0, 0, -10), silver)
	addBlock(ctx, "NeckTube", Vector3.new(0.32, 1.15, 0.42), cfRot(0, 4.2, 0.62, -16, 0, 0), silver)
	addBlock(ctx, "LeftEye", Vector3.new(0.28, 0.20, 0.18), cfPos(-0.34, 4.65, -0.92), eyeNeon, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.28, 0.20, 0.18), cfPos(0.34, 4.65, -0.92), eyeNeon, Enum.Material.Neon)

	-- Slender Arms with Orb Hands
	addBlock(ctx, "LeftArm", Vector3.new(0.38, 1.65, 0.38), cfRot(-0.98, 2.95, -0.28, -22, 0, 18), silver)
	addBlock(ctx, "RightArm", Vector3.new(0.38, 1.65, 0.38), cfRot(0.98, 2.95, -0.28, -22, 0, -18), silver)
	addSphere(ctx, "LeftHand", Vector3.new(0.52, 0.52, 0.52), cfPos(-1.26, 2.15, -0.62), silver)
	addSphere(ctx, "RightHand", Vector3.new(0.52, 0.52, 0.52), cfPos(1.26, 2.15, -0.62), silver)

	-- Digitigrade Feline Legs
	addSphere(ctx, "LeftThigh", Vector3.new(0.85, 1.25, 0.95), cfPos(-0.62, 1.55, -0.05), silver)
	addSphere(ctx, "RightThigh", Vector3.new(0.85, 1.25, 0.95), cfPos(0.62, 1.55, -0.05), silver)
	addBlock(ctx, "LeftLeg", Vector3.new(0.45, 1.1, 0.55), cfPos(-0.62, 0.55, -0.15), silver)
	addBlock(ctx, "RightLeg", Vector3.new(0.45, 1.1, 0.55), cfPos(0.62, 0.55, -0.15), silver)

	-- Thick Sweeping Purple Psychic Tail
	addBlock(ctx, "TailBase", Vector3.new(0.75, 0.72, 1.55), cfRot(0, 1.55, 1.25, -18, 0, 0), purple)
	addBlock(ctx, "TailMid", Vector3.new(0.62, 0.62, 1.65), cfRot(0, 1.8, 2.65, 24, 0, 0), purple)
	addBlock(ctx, "Tail", Vector3.new(0.52, 0.52, 1.55), cfRot(0, 2.65, 3.85, 36, 0, 0), purple)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 12: ARCEUS (Mythical)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Arceus = function(ctx: BuilderContext)
	local white = Color3.fromRGB(255, 255, 255)
	local slate = Color3.fromRGB(30, 41, 59)
	local goldNeon = Color3.fromRGB(250, 204, 21)
	local emeraldNeon = Color3.fromRGB(34, 197, 94)

	-- Regal White Quadruped Body & Dark Underbelly
	addBlock(ctx, "Torso", Vector3.new(1.65, 1.55, 2.95), cfPos(0, 2.65, 0.1), white)
	addBlock(ctx, "Underbelly", Vector3.new(1.35, 0.65, 2.45), cfPos(0, 2.05, 0.1), slate)
	addBlock(ctx, "Neck", Vector3.new(0.88, 1.95, 0.92), cfRot(0, 3.95, -1.15, 14, 0, 0), white)
	addBlock(ctx, "Head", Vector3.new(0.95, 1.0, 1.55), cfPos(0, 5.05, -1.55), white)
	addWedge(ctx, "HeadCrest", Vector3.new(0.42, 1.05, 1.95), cfRot(0, 5.75, -0.75, 18, 0, 0), white)
	addBlock(ctx, "LeftEye", Vector3.new(0.22, 0.20, 0.28), cfPos(-0.44, 5.08, -2.0), emeraldNeon, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.22, 0.20, 0.28), cfPos(0.44, 5.08, -2.0), emeraldNeon, Enum.Material.Neon)

	-- Iconic Golden Neon Cross-Wheel Orbiting Torso
	addBlock(ctx, "WheelTop", Vector3.new(2.95, 0.34, 0.34), cfPos(0, 4.15, 0.15), goldNeon, Enum.Material.Neon)
	addBlock(ctx, "WheelBottom", Vector3.new(2.95, 0.34, 0.34), cfPos(0, 1.25, 0.15), goldNeon, Enum.Material.Neon)
	addBlock(ctx, "WheelLeft", Vector3.new(0.34, 3.2, 0.34), cfPos(-1.45, 2.7, 0.15), goldNeon, Enum.Material.Neon)
	addBlock(ctx, "WheelRight", Vector3.new(0.34, 3.2, 0.34), cfPos(1.45, 2.7, 0.15), goldNeon, Enum.Material.Neon)
	addWedge(ctx, "WheelSpokeLeft", Vector3.new(0.28, 0.72, 0.72), cfRot(-1.95, 2.7, 0.15, 0, -90, 0), goldNeon, Enum.Material.Neon)
	addWedge(ctx, "WheelSpokeRight", Vector3.new(0.28, 0.72, 0.72), cfRot(1.95, 2.7, 0.15, 0, 90, 0), goldNeon, Enum.Material.Neon)
	addSphere(ctx, "WheelGemLeft", Vector3.new(0.42, 0.42, 0.42), cfPos(-1.45, 2.7, 0.15), emeraldNeon, Enum.Material.Neon)
	addSphere(ctx, "WheelGemRight", Vector3.new(0.42, 0.42, 0.42), cfPos(1.45, 2.7, 0.15), emeraldNeon, Enum.Material.Neon)

	-- Four Slender Divine Legs & Golden Hooves + Tail Plume
	addBlock(ctx, "FrontLeftLeg", Vector3.new(0.42, 1.95, 0.45), cfPos(-0.58, 1.15, -0.95), white)
	addBlock(ctx, "FrontRightLeg", Vector3.new(0.42, 1.95, 0.45), cfPos(0.58, 1.15, -0.95), white)
	addBlock(ctx, "BackLeftLeg", Vector3.new(0.46, 1.95, 0.52), cfPos(-0.58, 1.15, 1.15), white)
	addBlock(ctx, "BackRightLeg", Vector3.new(0.46, 1.95, 0.52), cfPos(0.58, 1.15, 1.15), white)
	addBlock(ctx, "FrontHooves", Vector3.new(1.52, 0.28, 0.52), cfPos(0, 0.16, -0.98), goldNeon, Enum.Material.Neon)
	addBlock(ctx, "BackHooves", Vector3.new(1.52, 0.28, 0.58), cfPos(0, 0.16, 1.15), goldNeon, Enum.Material.Neon)
	addWedge(ctx, "Tail", Vector3.new(0.62, 1.1, 1.95), cfRot(0, 2.95, 2.4, 20, 0, 0), white)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 13: MEW (Mythical)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Mew = function(ctx: BuilderContext)
	local pink = Color3.fromRGB(244, 114, 182)
	local lightPink = Color3.fromRGB(251, 182, 206)
	local eyeBlue = Color3.fromRGB(56, 189, 248)
	local white = Color3.fromRGB(255, 255, 255)

	-- Floating Petite Feline Body (elevated gently above ground pivot)
	addSphere(ctx, "Torso", Vector3.new(1.05, 1.35, 0.95), cfRot(0, 2.15, 0, 12, 0, 0), pink)
	addSphere(ctx, "Head", Vector3.new(1.38, 1.25, 1.28), cfPos(0, 3.25, -0.18), pink)
	addWedge(ctx, "LeftEar", Vector3.new(0.36, 0.62, 0.45), cfRot(-0.54, 3.98, -0.15, 0, 0, 22), pink)
	addWedge(ctx, "RightEar", Vector3.new(0.36, 0.62, 0.45), cfRot(0.54, 3.98, -0.15, 0, 0, -22), pink)

	-- Large Luminous Sky-Blue Eyes
	addBlock(ctx, "LeftEye", Vector3.new(0.32, 0.42, 0.16), cfPos(-0.34, 3.28, -0.78), eyeBlue, Enum.Material.Neon)
	addBlock(ctx, "RightEye", Vector3.new(0.32, 0.42, 0.16), cfPos(0.34, 3.28, -0.78), eyeBlue, Enum.Material.Neon)
	addBlock(ctx, "LeftEyeGlint", Vector3.new(0.12, 0.14, 0.18), cfPos(-0.28, 3.4, -0.80), white)
	addBlock(ctx, "RightEyeGlint", Vector3.new(0.12, 0.14, 0.18), cfPos(0.40, 3.4, -0.80), white)

	-- Tucked Tiny Arms & Oversized Floating Hind Feet
	addBlock(ctx, "LeftArm", Vector3.new(0.26, 0.55, 0.28), cfRot(-0.56, 2.32, -0.45, -35, 0, 18), pink)
	addBlock(ctx, "RightArm", Vector3.new(0.26, 0.55, 0.28), cfRot(0.56, 2.32, -0.45, -35, 0, -18), pink)
	addBlock(ctx, "LeftLeg", Vector3.new(0.42, 0.72, 0.55), cfRot(-0.46, 1.48, -0.05, 14, 0, 10), pink)
	addBlock(ctx, "RightLeg", Vector3.new(0.42, 0.72, 0.55), cfRot(0.46, 1.48, -0.05, 14, 0, -10), pink)
	addSphere(ctx, "LeftFoot", Vector3.new(0.42, 0.36, 0.92), cfRot(-0.52, 1.05, -0.35, -18, 0, 0), lightPink)
	addSphere(ctx, "RightFoot", Vector3.new(0.42, 0.36, 0.92), cfRot(0.52, 1.05, -0.35, -18, 0, 0), lightPink)

	-- Long Thin Sweeping S-Curved Tail with Wider Tip
	addBlock(ctx, "TailSeg1", Vector3.new(0.16, 0.16, 1.1), cfRot(0, 1.65, 0.92, -16, 0, 0), pink)
	addBlock(ctx, "TailSeg2", Vector3.new(0.16, 1.15, 0.16), cfRot(0.22, 2.15, 1.55, 18, 0, -14), pink)
	addBlock(ctx, "TailSeg3", Vector3.new(0.16, 1.15, 0.16), cfRot(0.48, 3.15, 1.75, -18, 0, -12), pink)
	addBlock(ctx, "TailSeg4", Vector3.new(0.16, 0.16, 0.95), cfRot(0.55, 3.85, 1.32, 22, 0, 0), pink)
	addSphere(ctx, "Tail", Vector3.new(0.42, 0.38, 0.62), cfPos(0.55, 4.05, 0.82), lightPink)
end

-- Case-insensitive lookup map for resilient Pokemon spawning
local POKEMON_LOOKUP: { [string]: string } = {}
for id in pairs(POKEMON_BUILDERS) do
	POKEMON_LOOKUP[string.lower(id)] = id
end

function ModelBuilder.BuildPokemon(pokemonId: string, pos: Vector3, scale: number, parent: Instance): (Model, BasePart)
	local canonicalId = POKEMON_LOOKUP[string.lower(pokemonId)] or "Pikachu"
	local builder = POKEMON_BUILDERS[canonicalId] or POKEMON_BUILDERS.Pikachu
	local ctx = createContext(canonicalId, "HumanoidRootPart", pos, scale)

	builder(ctx)

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model, ctx.Root
end

-- ============================================================================
-- 3. LOBBY & STAGE PROPS BUILDER
-- ============================================================================

local function buildTreadmill(ctx: BuilderContext, level: number)
	local clampedLevel = math.clamp(math.floor(level), 1, 5)
	local neonColor = TREADMILL_COLORS[clampedLevel] or TREADMILL_COLORS[1]
	local frameDark = Color3.fromRGB(30, 41, 59)
	local frameMid = Color3.fromRGB(71, 85, 105)
	local beltColor = Color3.fromRGB(15, 23, 42)
	local treadColor = Color3.fromRGB(51, 65, 85)

	ctx.Root.Size = Vector3.new(4.4, 3.8, 7.6)

	-- Heavy Sloped Deck Base & Motor Hood
	addBlock(ctx, "DeckBase", Vector3.new(4.2, 0.55, 7.2), cfRot(0, 0.55, 0, -4, 0, 0), frameDark, Enum.Material.Metal)
	addBlock(ctx, "FrontMotorHood", Vector3.new(4.2, 0.95, 1.55), cfPos(0, 0.68, -2.95), frameMid, Enum.Material.Metal)
	addBlock(ctx, "RearRollerCap", Vector3.new(4.2, 0.42, 0.45), cfPos(0, 0.3, 3.55), frameMid, Enum.Material.Metal)

	-- Angled Running Belt + Tread Slats
	addBlock(ctx, "RunningBelt", Vector3.new(3.15, 0.16, 5.85), cfRot(0, 0.82, 0.48, -4, 0, 0), beltColor)
	for i = -2, 2 do
		local zOff = 0.48 + (i * 1.05)
		local yOff = 0.91 - (i * 0.072)
		addBlock(ctx, "BeltTread_" .. tostring(i + 3), Vector3.new(2.95, 0.05, 0.18), cfRot(0, yOff, zOff, -4, 0, 0), treadColor)
	end

	-- Glowing Neon Side Rails (Color-coded by Treadmill Lv.1 - Lv.5)
	addBlock(ctx, "LeftNeonRail", Vector3.new(0.28, 0.24, 6.25), cfRot(-1.92, 0.88, 0.28, -4, 0, 0), neonColor, Enum.Material.Neon)
	addBlock(ctx, "RightNeonRail", Vector3.new(0.28, 0.24, 6.25), cfRot(1.92, 0.88, 0.28, -4, 0, 0), neonColor, Enum.Material.Neon)

	-- Twin Upright Handlebars & Crossbar
	addBlock(ctx, "LeftUpright", Vector3.new(0.32, 3.15, 0.36), cfRot(-1.82, 2.25, -2.65, 14, 0, 0), frameMid, Enum.Material.Metal)
	addBlock(ctx, "RightUpright", Vector3.new(0.32, 3.15, 0.36), cfRot(1.82, 2.25, -2.65, 14, 0, 0), frameMid, Enum.Material.Metal)
	addBlock(ctx, "LeftHandle", Vector3.new(0.24, 0.24, 1.55), cfRot(-1.82, 3.35, -1.75, -10, 0, 0), frameDark, Enum.Material.Metal)
	addBlock(ctx, "RightHandle", Vector3.new(0.24, 0.24, 1.55), cfRot(1.82, 3.35, -1.75, -10, 0, 0), frameDark, Enum.Material.Metal)

	-- Angled Digital Console Head & Glowing Display
	addBlock(ctx, "ConsoleBody", Vector3.new(3.95, 0.45, 1.45), cfRot(0, 3.78, -2.35, 32, 0, 0), frameDark, Enum.Material.Metal)
	addBlock(ctx, "ConsoleScreen", Vector3.new(2.55, 0.12, 0.88), cfRot(0, 3.98, -2.22, 32, 0, 0), neonColor, Enum.Material.Neon)
	addBlock(ctx, "ConsoleBtnStart", Vector3.new(0.34, 0.14, 0.28), cfRot(-1.55, 3.94, -2.18, 32, 0, 0), Color3.fromRGB(34, 197, 94), Enum.Material.Neon)
	addBlock(ctx, "ConsoleBtnStop", Vector3.new(0.34, 0.14, 0.28), cfRot(1.55, 3.94, -2.18, 32, 0, 0), Color3.fromRGB(239, 68, 68), Enum.Material.Neon)
end

local function buildShopStall(ctx: BuilderContext)
	local woodMain = Color3.fromRGB(168, 114, 62)
	local woodDark = Color3.fromRGB(120, 74, 36)
	local woodLight = Color3.fromRGB(214, 165, 108)
	local stripeGold = Color3.fromRGB(250, 204, 21)
	local stripeWhite = Color3.fromRGB(248, 250, 252)

	ctx.Root.Size = Vector3.new(9.2, 8.2, 5.2)

	-- Wooden Market Counter Desk
	addBlock(ctx, "CounterBody", Vector3.new(8.2, 2.75, 3.4), cfPos(0, 1.38, 0), woodMain, Enum.Material.WoodPlanks)
	addBlock(ctx, "CounterBaseTrim", Vector3.new(8.5, 0.35, 3.7), cfPos(0, 0.18, 0), woodDark, Enum.Material.WoodPlanks)
	addBlock(ctx, "CounterTop", Vector3.new(8.8, 0.36, 4.1), cfPos(0, 2.86, -0.15), woodLight, Enum.Material.WoodPlanks)
	addBlock(ctx, "FrontPanelTrim", Vector3.new(7.4, 1.85, 0.22), cfPos(0, 1.4, -1.72), woodDark, Enum.Material.WoodPlanks)

	-- 4 Vertical Wooden Corner Support Posts
	addBlock(ctx, "PostFL", Vector3.new(0.48, 7.1, 0.48), cfPos(-3.85, 3.55, -1.45), woodDark, Enum.Material.WoodPlanks)
	addBlock(ctx, "PostFR", Vector3.new(0.48, 7.1, 0.48), cfPos(3.85, 3.55, -1.45), woodDark, Enum.Material.WoodPlanks)
	addBlock(ctx, "PostBL", Vector3.new(0.48, 7.7, 0.48), cfPos(-3.85, 3.85, 1.45), woodDark, Enum.Material.WoodPlanks)
	addBlock(ctx, "PostBR", Vector3.new(0.48, 7.7, 0.48), cfPos(3.85, 3.85, 1.45), woodDark, Enum.Material.WoodPlanks)

	-- Overhead Signboard Plaque
	addBlock(ctx, "SignBoard", Vector3.new(5.6, 1.35, 0.35), cfPos(0, 8.45, -1.65), woodDark, Enum.Material.WoodPlanks)
	addBlock(ctx, "SignInnerPlate", Vector3.new(5.1, 0.95, 0.18), cfPos(0, 8.45, -1.8), woodLight)

	-- Striped Yellow & White Sloped Awning Roof + Scalloped Overhang Flaps
	local stripeCount = 6
	local totalWidth = 9.0
	local stripeW = totalWidth / stripeCount
	for i = 1, stripeCount do
		local xOff = -totalWidth * 0.5 + stripeW * (i - 0.5)
		local col = if i % 2 == 1 then stripeGold else stripeWhite
		addBlock(ctx, "AwningStripe_" .. tostring(i), Vector3.new(stripeW - 0.04, 0.28, 4.9), cfRot(xOff, 7.35, -0.15, -14, 0, 0), col)
		addBlock(ctx, "AwningFlap_" .. tostring(i), Vector3.new(stripeW - 0.06, 0.72, 0.22), cfPos(xOff, 6.45, -2.52), col)
	end

	-- Decorative Counter Goods
	addBlock(ctx, "DisplayCrateLeft", Vector3.new(1.15, 0.72, 0.85), cfPos(-2.5, 3.4, -0.45), Color3.fromRGB(56, 189, 248))
	addBlock(ctx, "DisplayCrateMid", Vector3.new(1.05, 0.62, 0.85), cfPos(0, 3.35, -0.5), Color3.fromRGB(239, 68, 68))
	addSphere(ctx, "DisplayOrbRight", Vector3.new(0.75, 0.75, 0.75), cfPos(2.45, 3.42, -0.45), Color3.fromRGB(250, 204, 21), Enum.Material.Neon)
end

local function buildFusionMachine(ctx: BuilderContext)
	local metalDark = Color3.fromRGB(30, 41, 59)
	local metalMid = Color3.fromRGB(100, 116, 139)
	local metalLight = Color3.fromRGB(203, 213, 225)
	local neonPurple = Color3.fromRGB(168, 85, 247)
	local neonCyan = Color3.fromRGB(56, 189, 248)
	local glassCyan = Color3.fromRGB(186, 230, 253)

	ctx.Root.Size = Vector3.new(6.8, 9.5, 6.8)
	local upright = CFrame.Angles(0, 0, math.rad(90))

	-- Beveled Sci-Fi Base Pedestal
	addBlock(ctx, "BaseFoot", Vector3.new(6.4, 0.75, 6.4), cfPos(0, 0.38, 0), metalDark, Enum.Material.Metal)
	addBlock(ctx, "BaseBody", Vector3.new(5.6, 1.9, 5.6), cfPos(0, 1.7, 0), metalLight, Enum.Material.Metal)
	addCylinder(ctx, "ChamberPlinth", Vector3.new(0.45, 4.7, 4.7), CFrame.new(0, 2.85, 0) * upright, metalDark, Enum.Material.Metal)

	-- Front Control Keypad & Glowing Indicator Buttons
	addBlock(ctx, "ControlPanel", Vector3.new(2.8, 1.35, 0.65), cfRot(0, 1.65, -2.95, 22, 0, 0), metalDark, Enum.Material.Metal)
	addBlock(ctx, "ControlScreen", Vector3.new(1.5, 0.58, 0.14), cfRot(-0.42, 1.75, -3.28, 22, 0, 0), neonCyan, Enum.Material.Neon)
	addBlock(ctx, "ButtonPurple", Vector3.new(0.38, 0.32, 0.18), cfRot(0.75, 1.82, -3.26, 22, 0, 0), neonPurple, Enum.Material.Neon)
	addBlock(ctx, "ButtonGreen", Vector3.new(0.38, 0.32, 0.18), cfRot(0.75, 1.42, -3.12, 22, 0, 0), Color3.fromRGB(34, 197, 94), Enum.Material.Neon)

	-- Transparent Cyan Containment Chamber & 4 Metallic Struts
	addCylinder(ctx, "GlassChamber", Vector3.new(4.3, 4.05, 4.05), CFrame.new(0, 5.2, 0) * upright, glassCyan, Enum.Material.Glass, 0.55)
	addBlock(ctx, "StrutFL", Vector3.new(0.42, 4.6, 0.42), cfPos(-1.95, 5.2, -1.95), metalMid, Enum.Material.Metal)
	addBlock(ctx, "StrutFR", Vector3.new(0.42, 4.6, 0.42), cfPos(1.95, 5.2, -1.95), metalMid, Enum.Material.Metal)
	addBlock(ctx, "StrutBL", Vector3.new(0.42, 4.6, 0.42), cfPos(-1.95, 5.2, 1.95), metalMid, Enum.Material.Metal)
	addBlock(ctx, "StrutBR", Vector3.new(0.42, 4.6, 0.42), cfPos(1.95, 5.2, 1.95), metalMid, Enum.Material.Metal)

	-- Floating Neon Energy Core & Orbital Rings Inside Chamber
	addSphere(ctx, "FusionCore", Vector3.new(1.65, 1.65, 1.65), cfPos(0, 5.2, 0), neonPurple, Enum.Material.Neon)
	addCylinder(ctx, "CoreRingInner", Vector3.new(0.18, 2.75, 2.75), CFrame.new(0, 5.2, 0) * CFrame.Angles(math.rad(25), 0, math.rad(90)), neonCyan, Enum.Material.Neon)
	addCylinder(ctx, "CoreRingOuter", Vector3.new(0.16, 3.2, 3.2), CFrame.new(0, 5.2, 0) * CFrame.Angles(math.rad(-25), 0, math.rad(90)), neonPurple, Enum.Material.Neon)

	-- Top Sci-Fi Crown Dome & Emitter Coils
	addBlock(ctx, "TopCap", Vector3.new(5.4, 1.05, 5.4), cfPos(0, 7.85, 0), metalLight, Enum.Material.Metal)
	addBlock(ctx, "TopNeonTrim", Vector3.new(5.6, 0.28, 5.6), cfPos(0, 7.85, 0), neonPurple, Enum.Material.Neon)
	addSphere(ctx, "CrownDome", Vector3.new(3.2, 1.6, 3.2), cfPos(0, 8.65, 0), metalDark, Enum.Material.Metal)
	addCylinder(ctx, "EmitterLeft", Vector3.new(1.15, 0.55, 0.55), cfPos(-2.95, 7.85, 0), neonCyan, Enum.Material.Neon)
	addCylinder(ctx, "EmitterRight", Vector3.new(1.15, 0.55, 0.55), cfPos(2.95, 7.85, 0), neonCyan, Enum.Material.Neon)
end

local function buildStageArch(ctx: BuilderContext, themeKey: string)
	local theme = ARCH_THEMES[themeKey] or ARCH_THEMES.meadow
	ctx.Root.Size = Vector3.new(20, 15, 4)

	-- Twin Stepped Gateway Pillars (clear 14-stud inner passage)
	addBlock(ctx, "LeftBase", Vector3.new(3.4, 1.4, 3.4), cfPos(-8.5, 0.7, 0), theme.BaseColor, theme.Material)
	addBlock(ctx, "RightBase", Vector3.new(3.4, 1.4, 3.4), cfPos(8.5, 0.7, 0), theme.BaseColor, theme.Material)
	addBlock(ctx, "LeftPillar", Vector3.new(2.5, 10.5, 2.5), cfPos(-8.5, 6.65, 0), theme.PillarMain, theme.Material)
	addBlock(ctx, "RightPillar", Vector3.new(2.5, 10.5, 2.5), cfPos(8.5, 6.65, 0), theme.PillarMain, theme.Material)
	addBlock(ctx, "LeftCapital", Vector3.new(3.3, 1.1, 3.3), cfPos(-8.5, 12.15, 0), theme.PillarTrim, theme.Material)
	addBlock(ctx, "RightCapital", Vector3.new(3.3, 1.1, 3.3), cfPos(8.5, 12.15, 0), theme.PillarTrim, theme.Material)

	-- Overhead Archway Span & Inner Glowing Neon Rim
	addBlock(ctx, "ArchBeamTop", Vector3.new(20.6, 1.8, 3.0), cfPos(0, 13.5, 0), theme.PillarMain, theme.Material)
	addBlock(ctx, "ArchNeonUnderside", Vector3.new(14.8, 0.35, 1.2), cfPos(0, 12.48, 0), theme.AccentNeon, Enum.Material.Neon)
	addWedge(ctx, "ArchBracketLeft", Vector3.new(2.2, 2.4, 2.4), cfRot(-6.2, 11.4, 0, 180, -90, 0), theme.PillarTrim, theme.Material)
	addWedge(ctx, "ArchBracketRight", Vector3.new(2.2, 2.4, 2.4), cfRot(6.2, 11.4, 0, 180, 90, 0), theme.PillarTrim, theme.Material)

	-- Overhead Stage Signboard Header
	addBlock(ctx, "HeaderBoardFrame", Vector3.new(11.4, 3.1, 0.75), cfPos(0, 16.0, 0), theme.PillarTrim, theme.Material)
	addBlock(ctx, "HeaderBoard", Vector3.new(10.6, 2.45, 0.85), cfPos(0, 16.0, 0), theme.SignColor)

	-- Biome-Specific Sculptural Details
	if theme.Key == "Meadow" then
		addBlock(ctx, "LeftVineTrim", Vector3.new(2.7, 0.45, 2.7), cfPos(-8.5, 4.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addBlock(ctx, "RightVineTrim", Vector3.new(2.7, 0.45, 2.7), cfPos(8.5, 4.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addBlock(ctx, "MeadowTurfCrown", Vector3.new(21.0, 0.55, 3.3), cfPos(0, 14.6, 0), Color3.fromRGB(34, 197, 94))
	elseif theme.Key == "Glacier" then
		addWedge(ctx, "IceSpikeLeft", Vector3.new(1.5, 3.4, 1.8), cfRot(-8.8, 14.3, 0, 0, -90, 14), theme.PillarTrim, Enum.Material.Ice)
		addWedge(ctx, "IceSpikeRight", Vector3.new(1.5, 3.4, 1.8), cfRot(8.8, 14.3, 0, 0, 90, -14), theme.PillarTrim, Enum.Material.Ice)
		addBlock(ctx, "FrostRuneLeft", Vector3.new(0.45, 5.2, 2.68), cfPos(-8.5, 6.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addBlock(ctx, "FrostRuneRight", Vector3.new(0.45, 5.2, 2.68), cfPos(8.5, 6.6, 0), theme.AccentNeon, Enum.Material.Neon)
	elseif theme.Key == "Magma" then
		addBlock(ctx, "LavaVeinLeft", Vector3.new(0.52, 8.6, 2.66), cfPos(-8.5, 6.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addBlock(ctx, "LavaVeinRight", Vector3.new(0.52, 8.6, 2.66), cfPos(8.5, 6.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addWedge(ctx, "MagmaHornLeft", Vector3.new(1.6, 3.6, 1.9), cfRot(-9.2, 14.6, 0, 0, -90, 18), theme.PillarMain, Enum.Material.Slate)
		addWedge(ctx, "MagmaHornRight", Vector3.new(1.6, 3.6, 1.9), cfRot(9.2, 14.6, 0, 0, 90, -18), theme.PillarMain, Enum.Material.Slate)
	elseif theme.Key == "GoldenRuins" then
		addBlock(ctx, "RuinGlyphLeft", Vector3.new(0.65, 7.2, 2.68), cfPos(-8.5, 6.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addBlock(ctx, "RuinGlyphRight", Vector3.new(0.65, 7.2, 2.68), cfPos(8.5, 6.6, 0), theme.AccentNeon, Enum.Material.Neon)
		addWedge(ctx, "PedimentLeft", Vector3.new(3.1, 2.1, 5.4), cfRot(-8.2, 15.2, 0, 0, -90, 0), theme.PillarMain)
		addWedge(ctx, "PedimentRight", Vector3.new(3.1, 2.1, 5.4), cfRot(8.2, 15.2, 0, 0, 90, 0), theme.PillarMain)
	end
end

function ModelBuilder.BuildProps(propType: string, pos: Vector3, parent: Instance): Model
	local parts = string.split(propType, "_")
	local baseKey = string.lower(parts[1] or propType)
	local variantRaw = if #parts >= 2 then string.lower(table.concat(parts, "", 2)) else ""

	local ctx = createContext(propType, "Core", pos, 1)

	if baseKey == "treadmill" then
		local parsedLevel = tonumber(variantRaw)
		local level = if parsedLevel then parsedLevel else 1
		buildTreadmill(ctx, level)
	elseif baseKey == "shopstall" then
		buildShopStall(ctx)
	elseif baseKey == "fusionmachine" then
		buildFusionMachine(ctx)
	elseif baseKey == "stagearch" then
		local normalizedTheme = string.gsub(variantRaw, "%s+", "")
		if normalizedTheme == "ruins" or normalizedTheme == "golden" or normalizedTheme == "goldenruins" then
			normalizedTheme = "goldenruins"
		elseif normalizedTheme == "" then
			normalizedTheme = "meadow"
		end
		buildStageArch(ctx, normalizedTheme)
	else
		-- Graceful default fallback
		buildShopStall(ctx)
	end

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model
end

return ModelBuilder
