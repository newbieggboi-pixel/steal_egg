--!strict
-- ModelBuilder.lua
-- High-detail organic & stylized procedural 3D model generator for "Steal a Pokemon Egg"
-- Public API:
--   ModelBuilder.BuildPokeball(tierId, pos, parent) -> (Model, BasePart)
--   ModelBuilder.BuildPokemon(pokemonId, pos, scale, parent) -> (Model, BasePart)
--   ModelBuilder.BuildProps(propType, pos, parent) -> Model
--   ModelBuilder.BuildCrystalCluster(color, pos, scale, parent) -> Model
--   ModelBuilder.BuildLavaGeyser(pos, scale, parent) -> Model
--   ModelBuilder.BuildGoldenTemple(pos, scale, parent) -> Model
--   ModelBuilder.BuildFestiveTree(pos, scale, isSnowy, parent) -> Model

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
-- EMBEDDED CONFIG TABLES (SYNCED WITH GameConfig.lua)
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
		BaseColor = Color3.fromRGB(120, 132, 148),
		AccentNeon = Color3.fromRGB(163, 230, 53),
		SignColor = Color3.fromRGB(34, 197, 94),
		Material = Enum.Material.WoodPlanks,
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
		Material = Enum.Material.Sandstone,
	},
}

-- ============================================================================
-- CORE ORGANIC SCULPTING & RIGGING PRIMITIVES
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

-- Sculpted non-uniform ellipsoid (SpecialMesh.Sphere)
local function addEllipsoid(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	meshScale: Vector3?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Block
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = meshScale or Vector3.new(1, 1, 1)
	mesh.Parent = part

	return part
end

-- Sculpted rounded capsule/pill segment (SpecialMesh.Head, vertical axis Y)
local function addCapsule(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	meshScale: Vector3?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Block
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = meshScale or Vector3.new(1, 1, 1)
	mesh.Parent = part

	return part
end

-- Sculpted tapered organic torso/chest (SpecialMesh.Torso)
local function addTorsoMesh(
	ctx: BuilderContext,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	meshScale: Vector3?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Block
	finalizeSubPart(ctx, part, name, size, localCF, color, material, transparency)

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Torso
	mesh.Scale = meshScale or Vector3.new(1, 1, 1)
	mesh.Parent = part

	return part
end

-- Mechanical/architectural cylinder (axis along X)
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

-- Architectural/mechanical block (used strictly for props & architecture, never organic anatomy)
local function addArchBlock(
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

-- Sculpted multi-part eyes: recessed socket + glossy/Neon pupil + crisp white highlight (6 parts total)
local function addSculptedEyes(
	ctx: BuilderContext,
	xDist: number,
	yPos: number,
	zPos: number,
	eyeSize: Vector3,
	socketColor: Color3,
	pupilColor: Color3,
	pupilMat: Enum.Material?,
	yawDeg: number?,
	rollDeg: number?
)
	local yaw = yawDeg or 0
	local roll = rollDeg or 0
	local glintColor = Color3.fromRGB(255, 255, 255)

	addEllipsoid(ctx, "LeftEyeSocket", eyeSize * Vector3.new(1.25, 1.22, 0.8), cfRot(-xDist, yPos, zPos + 0.03, 0, yaw, roll), socketColor)
	addEllipsoid(ctx, "RightEyeSocket", eyeSize * Vector3.new(1.25, 1.22, 0.8), cfRot(xDist, yPos, zPos + 0.03, 0, -yaw, -roll), socketColor)

	addEllipsoid(ctx, "LeftEye", eyeSize, cfRot(-xDist, yPos, zPos - 0.02, 0, yaw, roll), pupilColor, pupilMat)
	addEllipsoid(ctx, "RightEye", eyeSize, cfRot(xDist, yPos, zPos - 0.02, 0, -yaw, -roll), pupilColor, pupilMat)

	local hSize = Vector3.new(eyeSize.X * 0.34, eyeSize.Y * 0.34, eyeSize.Z * 0.55)
	addEllipsoid(ctx, "LeftEyeHighlight", hSize, cfPos(-xDist + eyeSize.X * 0.16, yPos + eyeSize.Y * 0.18, zPos - eyeSize.Z * 0.42), glintColor, Enum.Material.Neon)
	addEllipsoid(ctx, "RightEyeHighlight", hSize, cfPos(xDist + eyeSize.X * 0.16, yPos + eyeSize.Y * 0.18, zPos - eyeSize.Z * 0.42), glintColor, Enum.Material.Neon)
end

-- Smooth overlapping tapered capsule chain for sinuous tails & necks
local function addOrganicChain(
	ctx: BuilderContext,
	prefix: string,
	points: { Vector3 },
	baseRad: number,
	tipRad: number,
	color: Color3,
	material: Enum.Material?
)
	local count = #points - 1
	for i = 1, count do
		local p0 = points[i]
		local p1 = points[i + 1]
		local delta = p1 - p0
		local dist = delta.Magnitude
		if dist > 0.001 then
			local t = (i - 0.5) / count
			local rad = baseRad + (tipRad - baseRad) * t
			local mid = (p0 + p1) * 0.5
			-- Align Y-axis of capsule along segment direction (p0 -> p1)
			local lookCF = CFrame.lookAt(mid, p1) * CFrame.Angles(math.rad(-90), 0, 0)
			local segName = if i == count and prefix == "Tail" then "Tail" else prefix .. "Seg" .. tostring(i)
			addCapsule(ctx, segName, Vector3.new(rad * 2, dist * 1.18, rad * 2), lookCF, color, material)
		end
	end
end

-- ============================================================================
-- 1. POKEBALL BUILDER (5 TIERS, SMOOTH SPHERICAL-DOME SHELLS)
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

	local upright = CFrame.Angles(0, 0, math.rad(90))
	local forwardCyl = CFrame.Angles(0, math.rad(90), 0)
	local darkMetal = Color3.fromRGB(18, 24, 38)
	local silverTrim = Color3.fromRGB(203, 213, 225)
	local bandMainColor = if spec.Id == "PremierBall" then spec.BandColor else darkMetal

	-- True Smooth Spherical-Dome Top Hemisphere (4 overlapping SpecialMesh.Sphere shells strictly above equator)
	addEllipsoid(ctx, "TopDomeEquatorial", Vector3.new(d * 0.985, r * 0.38, d * 0.985), cfPos(0, r * 0.21, 0), spec.TopColor)
	addEllipsoid(ctx, "TopDomeMid", Vector3.new(d * 0.925, r * 0.70, d * 0.925), cfPos(0, r * 0.39, 0), spec.TopColor)
	addEllipsoid(ctx, "TopDomeShoulder", Vector3.new(d * 0.825, r * 0.78, d * 0.825), cfPos(0, r * 0.57, 0), spec.TopColor)
	addEllipsoid(ctx, "TopDomeCrown", Vector3.new(d * 0.685, r * 0.56, d * 0.685), cfPos(0, r * 0.72, 0), spec.TopColor)

	-- True Smooth Spherical-Dome Bottom Hemisphere (mirrored SpecialMesh.Sphere shells strictly below equator)
	addEllipsoid(ctx, "BottomDomeEquatorial", Vector3.new(d * 0.985, r * 0.38, d * 0.985), cfPos(0, -r * 0.21, 0), spec.BottomColor)
	addEllipsoid(ctx, "BottomDomeMid", Vector3.new(d * 0.925, r * 0.70, d * 0.925), cfPos(0, -r * 0.39, 0), spec.BottomColor)
	addEllipsoid(ctx, "BottomDomeShoulder", Vector3.new(d * 0.825, r * 0.78, d * 0.825), cfPos(0, -r * 0.57, 0), spec.BottomColor)
	addEllipsoid(ctx, "BottomDomeBase", Vector3.new(d * 0.685, r * 0.56, d * 0.685), cfPos(0, -r * 0.72, 0), spec.BottomColor)

	-- Beveled Metallic Equatorial Ring Assembly
	addCylinder(ctx, "CenterBandCore", Vector3.new(r * 0.22, d * 1.03, d * 1.03), CFrame.new(0, 0, 0) * upright, bandMainColor, Enum.Material.Metal)
	addCylinder(ctx, "CenterBandBevelTop", Vector3.new(r * 0.06, d * 1.015, d * 1.015), CFrame.new(0, r * 0.12, 0) * upright, silverTrim, Enum.Material.Metal)
	addCylinder(ctx, "CenterBandBevelBottom", Vector3.new(r * 0.06, d * 1.015, d * 1.015), CFrame.new(0, -r * 0.12, 0) * upright, silverTrim, Enum.Material.Metal)

	-- Multi-Ringed Glowing Neon Button Assembly (facing -Z)
	addCylinder(ctx, "ButtonOuterHousing", Vector3.new(r * 0.22, d * 0.36, d * 0.36), CFrame.new(0, 0, -r * 0.95) * forwardCyl, bandMainColor, Enum.Material.Metal)
	addCylinder(ctx, "ButtonSilverBezel", Vector3.new(r * 0.18, d * 0.28, d * 0.28), CFrame.new(0, 0, -r * 1.00) * forwardCyl, silverTrim, Enum.Material.Metal)
	addCylinder(ctx, "ButtonRecessRing", Vector3.new(r * 0.14, d * 0.21, d * 0.21), CFrame.new(0, 0, -r * 1.03) * forwardCyl, darkMetal, Enum.Material.Metal)
	addEllipsoid(ctx, "ButtonNeonCore", Vector3.new(d * 0.17, d * 0.17, r * 0.18), cfPos(0, 0, -r * 1.08), spec.ButtonGlow, Enum.Material.Neon)

	-- Ornate Multi-Ring Pedestal Base Underneath
	addCylinder(ctx, "PedestalLowerTier", Vector3.new(r * 0.18, d * 1.32, d * 1.32), CFrame.new(0, -r * 1.14, 0) * upright, darkMetal, Enum.Material.Metal)
	addCylinder(ctx, "PedestalOuterRim", Vector3.new(r * 0.16, d * 1.20, d * 1.20), CFrame.new(0, -r * 1.04, 0) * upright, spec.PedestalOuter, Enum.Material.Metal)
	addCylinder(ctx, "PedestalGlowRing", Vector3.new(r * 0.10, d * 1.04, d * 1.04), CFrame.new(0, -r * 0.95, 0) * upright, spec.PedestalGlow, Enum.Material.Neon)
	addEllipsoid(ctx, "PedestalCradlePad", Vector3.new(d * 0.84, r * 0.22, d * 0.84), cfPos(0, -r * 0.94, 0), Color3.fromRGB(241, 245, 249))

	-- Tier-Specific Sculpted 3D Motifs
	if spec.Id == "PokeBall" then
		-- Subtle glossy highlight crest on upper dome
		addEllipsoid(ctx, "GlossHighlight", Vector3.new(r * 0.36, r * 0.14, r * 0.24), cfRot(-r * 0.28, r * 0.78, -r * 0.42, -32, -24, 18), Color3.fromRGB(254, 202, 202), Enum.Material.Glass, 0.35)
	elseif spec.Id == "GreatBall" then
		-- Sculpted angled crimson fins hugging the cobalt upper shell
		addWedge(ctx, "GreatFinLeft", Vector3.new(r * 0.30, r * 0.30, r * 0.92), cfRot(-r * 0.56, r * 0.52, -r * 0.26, -28, -22, 38), spec.BandColor)
		addWedge(ctx, "GreatFinRight", Vector3.new(r * 0.30, r * 0.30, r * 0.92), cfRot(r * 0.56, r * 0.52, -r * 0.26, -28, 22, -38), spec.BandColor)
		addCapsule(ctx, "GreatFinCapLeft", Vector3.new(r * 0.28, r * 0.72, r * 0.22), cfRot(-r * 0.62, r * 0.56, r * 0.08, 62, 0, 34), spec.BandColor)
		addCapsule(ctx, "GreatFinCapRight", Vector3.new(r * 0.28, r * 0.72, r * 0.22), cfRot(r * 0.62, r * 0.56, r * 0.08, 62, 0, -34), spec.BandColor)
	elseif spec.Id == "UltraBall" then
		-- Raised golden H-crest smoothly curving over the dark slate upper shell
		addCapsule(ctx, "UltraCrestLeftFront", Vector3.new(r * 0.22, r * 0.88, r * 0.22), cfRot(-r * 0.42, r * 0.58, -r * 0.52, -36, 0, 12), spec.BandColor, Enum.Material.Metal)
		addCapsule(ctx, "UltraCrestRightFront", Vector3.new(r * 0.22, r * 0.88, r * 0.22), cfRot(r * 0.42, r * 0.58, -r * 0.52, -36, 0, -12), spec.BandColor, Enum.Material.Metal)
		addCapsule(ctx, "UltraCrestLeftBack", Vector3.new(r * 0.22, r * 0.88, r * 0.22), cfRot(-r * 0.42, r * 0.58, r * 0.52, 36, 0, 12), spec.BandColor, Enum.Material.Metal)
		addCapsule(ctx, "UltraCrestRightBack", Vector3.new(r * 0.22, r * 0.88, r * 0.22), cfRot(r * 0.42, r * 0.58, r * 0.52, 36, 0, -12), spec.BandColor, Enum.Material.Metal)
		addCapsule(ctx, "UltraCrestTopLeft", Vector3.new(r * 0.24, r * 0.85, r * 0.24), cfRot(-r * 0.40, r * 0.90, 0, 90, 0, 0), spec.BandColor, Enum.Material.Metal)
		addCapsule(ctx, "UltraCrestTopRight", Vector3.new(r * 0.24, r * 0.85, r * 0.24), cfRot(r * 0.40, r * 0.90, 0, 90, 0, 0), spec.BandColor, Enum.Material.Metal)
		addCapsule(ctx, "UltraCrestBridge", Vector3.new(r * 0.22, r * 0.92, r * 0.22), cfRot(0, r * 0.62, -r * 0.72, 0, 0, 90), spec.BandColor, Enum.Material.Neon)
	elseif spec.Id == "PremierBall" then
		-- Gold filigree rings, meridian ribs & glowing crown gem
		local goldGlow = Color3.fromRGB(254, 240, 138)
		addCylinder(ctx, "PremierFiligreeTop", Vector3.new(r * 0.08, d * 1.055, d * 1.055), CFrame.new(0, r * 0.14, 0) * upright, goldGlow, Enum.Material.Neon)
		addCylinder(ctx, "PremierFiligreeBottom", Vector3.new(r * 0.08, d * 1.055, d * 1.055), CFrame.new(0, -r * 0.14, 0) * upright, goldGlow, Enum.Material.Neon)
		addCylinder(ctx, "PremierCrownHalo", Vector3.new(r * 0.12, d * 0.52, d * 0.52), CFrame.new(0, r * 0.94, 0) * upright, spec.BandColor, Enum.Material.Metal)
		addEllipsoid(ctx, "PremierCrownGem", Vector3.new(r * 0.30, r * 0.26, r * 0.30), cfPos(0, r * 1.04, 0), goldGlow, Enum.Material.Neon)
		addWedge(ctx, "PremierFiligreeLeft", Vector3.new(r * 0.16, r * 0.26, r * 0.46), cfRot(-r * 0.74, r * 0.42, 0, 0, -90, 28), spec.BandColor, Enum.Material.Metal)
		addWedge(ctx, "PremierFiligreeRight", Vector3.new(r * 0.16, r * 0.26, r * 0.46), cfRot(r * 0.74, r * 0.42, 0, 0, 90, -28), spec.BandColor, Enum.Material.Metal)
	elseif spec.Id == "MasterBall" then
		-- Dual sculpted pink domes with collar rings + 3D Neon "M" emblem
		local mWhite = Color3.fromRGB(255, 255, 255)
		addEllipsoid(ctx, "MasterDomeLeft", Vector3.new(r * 0.62, r * 0.48, r * 0.62), cfRot(-r * 0.55, r * 0.62, -r * 0.10, 0, 0, 28), spec.BandColor)
		addEllipsoid(ctx, "MasterDomeRight", Vector3.new(r * 0.62, r * 0.48, r * 0.62), cfRot(r * 0.55, r * 0.62, -r * 0.10, 0, 0, -28), spec.BandColor)
		addEllipsoid(ctx, "MasterDomeGlowLeft", Vector3.new(r * 0.28, r * 0.14, r * 0.28), cfRot(-r * 0.64, r * 0.78, -r * 0.16, 0, 0, 28), Color3.fromRGB(251, 207, 232), Enum.Material.Neon)
		addEllipsoid(ctx, "MasterDomeGlowRight", Vector3.new(r * 0.28, r * 0.14, r * 0.28), cfRot(r * 0.64, r * 0.78, -r * 0.16, 0, 0, -28), Color3.fromRGB(251, 207, 232), Enum.Material.Neon)

		local mZ = -r * 0.80
		local mY = r * 0.56
		addCapsule(ctx, "MasterMLeft", Vector3.new(r * 0.09, r * 0.40, r * 0.09), cfRot(-r * 0.17, mY, mZ, -28, 0, 0), mWhite, Enum.Material.Neon)
		addCapsule(ctx, "MasterMRight", Vector3.new(r * 0.09, r * 0.40, r * 0.09), cfRot(r * 0.17, mY, mZ, -28, 0, 0), mWhite, Enum.Material.Neon)
		addCapsule(ctx, "MasterMDiagL", Vector3.new(r * 0.08, r * 0.26, r * 0.08), cfRot(-r * 0.08, mY + r * 0.05, mZ - r * 0.03, -28, 0, -34), mWhite, Enum.Material.Neon)
		addCapsule(ctx, "MasterMDiagR", Vector3.new(r * 0.08, r * 0.26, r * 0.08), cfRot(r * 0.08, mY + r * 0.05, mZ - r * 0.03, -28, 0, 34), mWhite, Enum.Material.Neon)
	end

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model, ctx.Root
end

-- ============================================================================
-- 2. HIGH-DETAIL ORGANIC POKEMON BUILDERS (18 MODELS, 24-42 PARTS EACH)
-- ============================================================================

local POKEMON_BUILDERS: { [string]: PokemonBuilderFn } = {}

-- ----------------------------------------------------------------------------
-- GUARDIAN 1: SNORLAX (32 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Snorlax = function(ctx: BuilderContext)
	local teal = Color3.fromRGB(38, 78, 98)
	local darkTeal = Color3.fromRGB(24, 54, 70)
	local cream = Color3.fromRGB(245, 232, 199)
	local dark = Color3.fromRGB(15, 23, 42)
	local claw = Color3.fromRGB(248, 250, 252)

	-- Plump Layered Torso & Belly
	addEllipsoid(ctx, "TorsoLower", Vector3.new(4.7, 3.6, 4.1), cfPos(0, 2.0, 0.25), teal)
	addEllipsoid(ctx, "TorsoUpper", Vector3.new(3.9, 2.8, 3.4), cfPos(0, 3.45, 0.15), teal)
	addEllipsoid(ctx, "BellyMain", Vector3.new(3.9, 3.1, 1.85), cfPos(0, 2.05, -1.25), cream)
	addEllipsoid(ctx, "BellyUpper", Vector3.new(3.1, 1.8, 1.3), cfPos(0, 3.25, -1.05), cream)

	-- Sculpted Round Face, Sleeping Crescent Eyelids, Cheek Puffs & Fangs
	addEllipsoid(ctx, "Head", Vector3.new(2.55, 2.25, 2.35), cfPos(0, 4.85, -0.2), teal)
	addEllipsoid(ctx, "FaceMask", Vector3.new(2.05, 1.65, 1.05), cfPos(0, 4.68, -0.95), cream)
	addEllipsoid(ctx, "LeftCheek", Vector3.new(0.85, 0.65, 0.65), cfPos(-0.72, 4.42, -1.12), cream)
	addEllipsoid(ctx, "RightCheek", Vector3.new(0.85, 0.65, 0.65), cfPos(0.72, 4.42, -1.12), cream)
	addCapsule(ctx, "BrowRidge", Vector3.new(0.28, 1.6, 0.3), cfRot(0, 5.15, -1.25, 0, 0, 90), darkTeal)
	addCapsule(ctx, "LeftEye", Vector3.new(0.14, 0.56, 0.16), cfRot(-0.48, 4.82, -1.42, 0, 12, 82), dark)
	addCapsule(ctx, "RightEye", Vector3.new(0.14, 0.56, 0.16), cfRot(0.48, 4.82, -1.42, 0, -12, -82), dark)
	addCapsule(ctx, "Mouth", Vector3.new(0.10, 0.78, 0.12), cfRot(0, 4.26, -1.44, 0, 0, 90), dark)
	addWedge(ctx, "LeftFang", Vector3.new(0.16, 0.24, 0.16), cfRot(-0.26, 4.38, -1.45, 0, 180, 0), claw)
	addWedge(ctx, "RightFang", Vector3.new(0.16, 0.24, 0.16), cfRot(0.26, 4.38, -1.45, 0, 180, 0), claw)
	addWedge(ctx, "LeftEar", Vector3.new(0.62, 0.92, 0.68), cfRot(-0.98, 5.95, -0.1, 0, 0, 20), teal)
	addWedge(ctx, "RightEar", Vector3.new(0.62, 0.92, 0.68), cfRot(0.98, 5.95, -0.1, 0, 0, -20), teal)

	-- Articulated Chunky Arms & Sculpted Claws
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(1.35, 1.35, 1.35), cfPos(-1.95, 3.65, -0.1), teal)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(1.35, 1.35, 1.35), cfPos(1.95, 3.65, -0.1), teal)
	addCapsule(ctx, "LeftArm", Vector3.new(1.15, 2.0, 1.15), cfRot(-2.45, 2.75, -0.45, -18, 0, 28), teal)
	addCapsule(ctx, "RightArm", Vector3.new(1.15, 2.0, 1.15), cfRot(2.45, 2.75, -0.45, -18, 0, -28), teal)
	addEllipsoid(ctx, "LeftPaw", Vector3.new(1.05, 0.85, 1.05), cfPos(-2.85, 1.9, -0.75), teal)
	addEllipsoid(ctx, "RightPaw", Vector3.new(1.05, 0.85, 1.05), cfPos(2.85, 1.9, -0.75), teal)
	addWedge(ctx, "LeftHandClaw1", Vector3.new(0.24, 0.34, 0.38), cfRot(-2.72, 1.78, -1.25, -45, 0, 12), claw)
	addWedge(ctx, "LeftHandClaw2", Vector3.new(0.24, 0.34, 0.38), cfRot(-3.04, 1.78, -1.18, -45, 0, 24), claw)
	addWedge(ctx, "RightHandClaw1", Vector3.new(0.24, 0.34, 0.38), cfRot(2.72, 1.78, -1.25, -45, 0, -12), claw)
	addWedge(ctx, "RightHandClaw2", Vector3.new(0.24, 0.34, 0.38), cfRot(3.04, 1.78, -1.18, -45, 0, -24), claw)

	-- Rounded Feet, Cream Foot Pads & Toe Claws
	addEllipsoid(ctx, "LeftLeg", Vector3.new(1.65, 1.35, 2.05), cfPos(-1.45, 0.65, -0.35), teal)
	addEllipsoid(ctx, "RightLeg", Vector3.new(1.65, 1.35, 2.05), cfPos(1.45, 0.65, -0.35), teal)
	addEllipsoid(ctx, "LeftFootPad", Vector3.new(1.25, 0.95, 0.45), cfPos(-1.45, 0.62, -1.28), cream)
	addEllipsoid(ctx, "RightFootPad", Vector3.new(1.25, 0.95, 0.45), cfPos(1.45, 0.62, -1.28), cream)
	addWedge(ctx, "LeftToeClaws", Vector3.new(0.95, 0.36, 0.45), cfRot(-1.45, 1.15, -1.35, 0, 180, 0), claw)
	addWedge(ctx, "RightToeClaws", Vector3.new(0.95, 0.36, 0.45), cfRot(1.45, 1.15, -1.35, 0, 180, 0), claw)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN 2: ABOMASNOW (35 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Abomasnow = function(ctx: BuilderContext)
	local snow = Color3.fromRGB(241, 245, 249)
	local frost = Color3.fromRGB(186, 230, 253)
	local pine = Color3.fromRGB(22, 163, 74)
	local darkPine = Color3.fromRGB(20, 83, 45)
	local eyeSocket = Color3.fromRGB(30, 58, 138)
	local eyeNeon = Color3.fromRGB(56, 189, 248)

	-- Shaggy Layered Yeti Torso
	addTorsoMesh(ctx, "TorsoChest", Vector3.new(3.5, 2.8, 2.7), cfPos(0, 3.0, 0), snow)
	addEllipsoid(ctx, "TorsoLower", Vector3.new(3.2, 2.1, 2.6), cfPos(0, 1.8, 0.1), snow)
	addWedge(ctx, "ChestFurCenter", Vector3.new(1.6, 1.45, 0.95), cfRot(0, 2.7, -1.55, 180, 0, 0), frost, Enum.Material.Ice)
	addWedge(ctx, "ChestFurLeft", Vector3.new(1.0, 1.25, 0.8), cfRot(-1.1, 2.95, -1.35, 170, 20, 12), snow)
	addWedge(ctx, "ChestFurRight", Vector3.new(1.0, 1.25, 0.8), cfRot(1.1, 2.95, -1.35, 170, -20, -12), snow)

	-- Sculpted Frosty Head, Brow Ridge, Shaggy Beard & Glowing Cyan Eyes
	addEllipsoid(ctx, "Head", Vector3.new(2.25, 2.05, 2.1), cfPos(0, 4.95, -0.25), snow)
	addWedge(ctx, "HeadCrest", Vector3.new(1.35, 1.35, 1.45), cfRot(0, 6.25, -0.1, 10, 180, 0), snow)
	addCapsule(ctx, "BrowRidge", Vector3.new(0.45, 1.85, 0.55), cfRot(0, 5.4, -1.08, 0, 0, 90), frost, Enum.Material.Ice)
	addWedge(ctx, "JawBeard", Vector3.new(1.9, 1.15, 0.95), cfRot(0, 4.0, -1.18, 180, 0, 0), frost)
	addWedge(ctx, "LeftCheekTuft", Vector3.new(0.65, 1.0, 0.95), cfRot(-1.3, 4.9, -0.2, 0, -90, 26), frost, Enum.Material.Ice)
	addWedge(ctx, "RightCheekTuft", Vector3.new(0.65, 1.0, 0.95), cfRot(1.3, 4.9, -0.2, 0, 90, -26), frost, Enum.Material.Ice)
	addSculptedEyes(ctx, 0.48, 5.05, -1.24, Vector3.new(0.38, 0.24, 0.22), eyeSocket, eyeNeon, Enum.Material.Neon, 10, -8)

	-- Pine-Frond Back Spikes & Conifer Tail
	addWedge(ctx, "PineSpikeTopL", Vector3.new(0.95, 2.0, 1.25), cfRot(-0.8, 4.65, 1.35, 26, -12, 22), pine)
	addWedge(ctx, "PineSpikeTopR", Vector3.new(0.95, 2.0, 1.25), cfRot(0.8, 4.65, 1.35, 26, 12, -22), pine)
	addWedge(ctx, "PineSpikeMidL", Vector3.new(0.95, 1.75, 1.25), cfRot(-1.05, 3.25, 1.55, 36, -14, 24), darkPine)
	addWedge(ctx, "PineSpikeMidR", Vector3.new(0.95, 1.75, 1.25), cfRot(1.05, 3.25, 1.55, 36, 14, -24), darkPine)
	addWedge(ctx, "TailBase", Vector3.new(1.35, 1.35, 2.1), cfRot(0, 1.4, 2.05, -18, 0, 0), pine)
	addWedge(ctx, "Tail", Vector3.new(0.95, 1.05, 1.65), cfRot(0, 1.1, 3.15, -10, 0, 0), darkPine)

	-- Articulated Yeti Arms & Frost Claws
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(1.55, 1.55, 1.55), cfPos(-2.05, 3.85, -0.05), snow)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(1.55, 1.55, 1.55), cfPos(2.05, 3.85, -0.05), snow)
	addCapsule(ctx, "LeftUpperArm", Vector3.new(1.2, 1.75, 1.2), cfRot(-2.45, 2.8, -0.25, -14, 0, 16), snow)
	addCapsule(ctx, "RightUpperArm", Vector3.new(1.2, 1.75, 1.2), cfRot(2.45, 2.8, -0.25, -14, 0, -16), snow)
	addEllipsoid(ctx, "LeftHand", Vector3.new(1.3, 1.15, 1.25), cfPos(-2.7, 1.7, -0.55), frost, Enum.Material.Ice)
	addEllipsoid(ctx, "RightHand", Vector3.new(1.3, 1.15, 1.25), cfPos(2.7, 1.7, -0.55), frost, Enum.Material.Ice)
	addWedge(ctx, "LeftClaws", Vector3.new(1.0, 0.52, 0.72), cfRot(-2.7, 1.35, -1.15, -24, 180, 0), pine)
	addWedge(ctx, "RightClaws", Vector3.new(1.0, 0.52, 0.72), cfRot(2.7, 1.35, -1.15, -24, 180, 0), pine)

	-- Articulated Legs & Frosted Feet
	addCapsule(ctx, "LeftLeg", Vector3.new(1.35, 1.4, 1.45), cfPos(-1.05, 0.9, -0.05), snow)
	addCapsule(ctx, "RightLeg", Vector3.new(1.35, 1.4, 1.45), cfPos(1.05, 0.9, -0.05), snow)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(1.35, 0.65, 1.75), cfPos(-1.05, 0.34, -0.35), darkPine)
	addEllipsoid(ctx, "RightFoot", Vector3.new(1.35, 0.65, 1.75), cfPos(1.05, 0.34, -0.35), darkPine)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN 3: TYRANITAR (34 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Tyranitar = function(ctx: BuilderContext)
	local armor = Color3.fromRGB(115, 148, 86)
	local darkArmor = Color3.fromRGB(78, 107, 57)
	local bellyPlate = Color3.fromRGB(71, 85, 105)
	local fang = Color3.fromRGB(248, 250, 252)
	local eyeSocket = Color3.fromRGB(15, 23, 42)
	local eyeNeon = Color3.fromRGB(239, 68, 68)

	-- Overlapping Armored Dinosaur Torso
	addTorsoMesh(ctx, "TorsoChest", Vector3.new(2.85, 2.35, 2.35), cfRot(0, 3.2, -0.05, 10, 0, 0), armor)
	addEllipsoid(ctx, "TorsoAbdomen", Vector3.new(3.0, 2.15, 2.55), cfPos(0, 1.85, 0.18), armor)
	addTorsoMesh(ctx, "BellyArmor", Vector3.new(1.85, 2.25, 0.65), cfRot(0, 2.45, -1.05, 10, 0, 0), bellyPlate, Enum.Material.Slate)
	addEllipsoid(ctx, "ShoulderCollar", Vector3.new(3.35, 0.85, 2.25), cfPos(0, 4.05, -0.12), darkArmor)

	-- Fierce Sculpted Head, Horned Crest, Jaw & Fangs
	addEllipsoid(ctx, "Head", Vector3.new(1.85, 1.55, 2.0), cfPos(0, 5.0, -0.58), armor)
	addCapsule(ctx, "SnoutUpper", Vector3.new(1.35, 1.25, 0.95), cfRot(0, 4.9, -1.55, 84, 0, 0), armor)
	addCapsule(ctx, "LowerJaw", Vector3.new(1.22, 1.15, 0.55), cfRot(0, 4.25, -1.45, 98, 0, 0), darkArmor)
	addWedge(ctx, "FangLeft", Vector3.new(0.22, 0.34, 0.22), cfRot(-0.42, 4.48, -1.92, 180, 180, 0), fang)
	addWedge(ctx, "FangRight", Vector3.new(0.22, 0.34, 0.22), cfRot(0.42, 4.48, -1.92, 180, 180, 0), fang)
	addSculptedEyes(ctx, 0.62, 5.18, -1.35, Vector3.new(0.28, 0.24, 0.24), eyeSocket, eyeNeon, Enum.Material.Neon, 22, -14)
	addWedge(ctx, "HornCenter", Vector3.new(0.48, 1.25, 0.92), cfRot(0, 6.1, 0.12, 24, 0, 0), darkArmor)
	addWedge(ctx, "HornLeft", Vector3.new(0.36, 0.92, 0.78), cfRot(-0.68, 5.75, 0.2, 20, -14, 22), darkArmor)
	addWedge(ctx, "HornRight", Vector3.new(0.36, 0.92, 0.78), cfRot(0.68, 5.75, 0.2, 20, 14, -22), darkArmor)

	-- Dorsal Armored Spikes
	addWedge(ctx, "DorsalSpike1", Vector3.new(0.55, 1.0, 0.9), cfRot(0, 4.1, 1.25, 42, 0, 0), darkArmor)
	addWedge(ctx, "DorsalSpike2", Vector3.new(0.62, 1.1, 0.95), cfRot(0, 2.95, 1.48, 54, 0, 0), darkArmor)
	addWedge(ctx, "DorsalSpike3", Vector3.new(0.56, 0.95, 0.9), cfRot(0, 1.9, 1.62, 64, 0, 0), darkArmor)

	-- Segmented Curved Spiked Tail (4 capsule segments + tip spike)
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.55, 1.25),
		Vector3.new(0, 1.32, 2.45),
		Vector3.new(0, 1.25, 3.65),
		Vector3.new(0, 1.52, 4.75),
		Vector3.new(0, 1.92, 5.65),
	}, 0.68, 0.24, armor)
	addWedge(ctx, "TailTipSpike", Vector3.new(0.58, 0.65, 1.05), cfRot(0, 2.08, 6.05, 18, 0, 0), darkArmor)

	-- Articulated Forearms & Massive Hind Legs
	addCapsule(ctx, "LeftArm", Vector3.new(0.72, 1.45, 0.78), cfRot(-1.78, 3.15, -0.68, -40, 0, 14), armor)
	addCapsule(ctx, "RightArm", Vector3.new(0.72, 1.45, 0.78), cfRot(1.78, 3.15, -0.68, -40, 0, -14), armor)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(1.35, 1.55, 1.55), cfPos(-1.18, 1.35, 0.05), armor)
	addEllipsoid(ctx, "RightThigh", Vector3.new(1.35, 1.55, 1.55), cfPos(1.18, 1.35, 0.05), armor)
	addCapsule(ctx, "LeftShin", Vector3.new(1.0, 1.05, 1.15), cfPos(-1.15, 0.55, -0.18), darkArmor)
	addCapsule(ctx, "RightShin", Vector3.new(1.0, 1.05, 1.15), cfPos(1.15, 0.55, -0.18), darkArmor)
	addWedge(ctx, "LeftClaws", Vector3.new(0.95, 0.36, 0.52), cfRot(-1.15, 0.22, -0.95, 0, 180, 0), fang)
	addWedge(ctx, "RightClaws", Vector3.new(0.95, 0.36, 0.52), cfRot(1.15, 0.22, -0.95, 0, 180, 0), fang)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN 4: GARCHOMP (34 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Garchomp = function(ctx: BuilderContext)
	local navy = Color3.fromRGB(37, 65, 118)
	local crimson = Color3.fromRGB(220, 38, 38)
	local gold = Color3.fromRGB(250, 204, 21)
	local white = Color3.fromRGB(248, 250, 252)
	local dark = Color3.fromRGB(15, 23, 42)

	-- Sleek Aerodynamic Land-Shark Torso
	addTorsoMesh(ctx, "TorsoUpper", Vector3.new(2.35, 2.25, 2.05), cfRot(0, 3.25, -0.05, 14, 0, 0), navy)
	addEllipsoid(ctx, "TorsoLower", Vector3.new(2.15, 1.65, 2.05), cfPos(0, 1.85, 0.15), navy)
	addTorsoMesh(ctx, "CrimsonChest", Vector3.new(1.85, 1.65, 0.65), cfRot(0, 3.3, -0.92, 14, 0, 0), crimson)
	addEllipsoid(ctx, "GoldBelly", Vector3.new(1.42, 1.15, 0.62), cfRot(0, 2.15, -0.82, 10, 0, 0), gold)

	-- Aerodynamic Shark Head, Hammerhead Jet Pods & Yellow Star Snout
	addEllipsoid(ctx, "Head", Vector3.new(1.55, 1.25, 2.25), cfPos(0, 4.85, -0.78), navy)
	addCapsule(ctx, "CrimsonJaw", Vector3.new(1.18, 1.35, 0.48), cfRot(0, 4.28, -1.05, 92, 0, 0), crimson)
	addEllipsoid(ctx, "SnoutStar", Vector3.new(0.55, 0.52, 0.22), cfRot(0, 5.12, -1.86, -15, 0, 45), gold, Enum.Material.Neon)
	addSculptedEyes(ctx, 0.64, 4.98, -1.35, Vector3.new(0.24, 0.22, 0.28), dark, gold, Enum.Material.Neon, 26, -16)

	addCapsule(ctx, "LeftHammerPod", Vector3.new(0.58, 1.35, 0.58), cfRot(-1.18, 4.92, -0.58, 0, 14, 90), navy)
	addCapsule(ctx, "RightHammerPod", Vector3.new(0.58, 1.35, 0.58), cfRot(1.18, 4.92, -0.58, 0, -14, -90), navy)
	addEllipsoid(ctx, "LeftPodTip", Vector3.new(0.32, 0.46, 0.46), cfPos(-1.86, 4.92, -0.42), gold, Enum.Material.Metal)
	addEllipsoid(ctx, "RightPodTip", Vector3.new(0.32, 0.46, 0.46), cfPos(1.86, 4.92, -0.42), gold, Enum.Material.Metal)

	-- Swept Dorsal Fin
	addWedge(ctx, "DorsalFin", Vector3.new(0.36, 2.35, 1.75), cfRot(0, 4.15, 1.25, 28, 0, 0), navy)

	-- Articulated Bladed Fin Arms & White Spikes
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(0.95, 0.95, 0.95), cfPos(-1.35, 3.65, -0.25), navy)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(0.95, 0.95, 0.95), cfPos(1.35, 3.65, -0.25), navy)
	addCapsule(ctx, "LeftArm", Vector3.new(0.68, 1.75, 0.72), cfRot(-1.82, 2.95, -0.55, -24, 0, 28), navy)
	addCapsule(ctx, "RightArm", Vector3.new(0.68, 1.75, 0.72), cfRot(1.82, 2.95, -0.55, -24, 0, -28), navy)
	addWedge(ctx, "LeftArmBlade", Vector3.new(0.24, 1.75, 1.45), cfRot(-2.28, 2.75, 0.15, 18, -10, 28), navy)
	addWedge(ctx, "RightArmBlade", Vector3.new(0.24, 1.75, 1.45), cfRot(2.28, 2.75, 0.15, 18, 10, -28), navy)
	addWedge(ctx, "LeftArmSpike", Vector3.new(0.26, 0.72, 0.36), cfRot(-2.12, 2.15, -1.02, -55, 0, 20), white)
	addWedge(ctx, "RightArmSpike", Vector3.new(0.26, 0.72, 0.36), cfRot(2.12, 2.15, -1.02, -55, 0, -20), white)

	-- Muscular Legs & Sinuous Shark Tail
	addEllipsoid(ctx, "LeftThigh", Vector3.new(1.15, 1.35, 1.35), cfPos(-0.95, 1.35, -0.05), navy)
	addEllipsoid(ctx, "RightThigh", Vector3.new(1.15, 1.35, 1.35), cfPos(0.95, 1.35, -0.05), navy)
	addCapsule(ctx, "LeftLeg", Vector3.new(0.85, 1.05, 0.95), cfPos(-0.95, 0.52, -0.15), navy)
	addCapsule(ctx, "RightLeg", Vector3.new(0.85, 1.05, 0.95), cfPos(0.95, 0.52, -0.15), navy)
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.65, 1.15),
		Vector3.new(0, 1.52, 2.25),
		Vector3.new(0, 1.62, 3.35),
		Vector3.new(0, 1.88, 4.35),
	}, 0.54, 0.22, navy)
	addWedge(ctx, "TailFin", Vector3.new(0.26, 2.25, 1.45), cfRot(0, 2.65, 4.65, 20, 0, 0), navy)
end

-- ----------------------------------------------------------------------------
-- GUARDIAN / EPIC HATCHABLE: CHARIZARD (36 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Charizard = function(ctx: BuilderContext)
	local orange = Color3.fromRGB(249, 115, 22)
	local teal = Color3.fromRGB(20, 184, 166)
	local cream = Color3.fromRGB(254, 243, 199)
	local flameOuter = Color3.fromRGB(251, 146, 60)
	local flameInner = Color3.fromRGB(254, 240, 138)
	local dark = Color3.fromRGB(15, 23, 42)
	local claw = Color3.fromRGB(248, 250, 252)

	-- Muscular Dragon Torso, Cream Belly & Tapered Neck
	addEllipsoid(ctx, "TorsoLower", Vector3.new(2.55, 2.35, 2.35), cfPos(0, 1.95, 0.15), orange)
	addTorsoMesh(ctx, "TorsoChest", Vector3.new(2.15, 1.65, 1.85), cfRot(0, 3.15, -0.05, 10, 0, 0), orange)
	addEllipsoid(ctx, "Belly", Vector3.new(1.92, 2.45, 0.85), cfRot(0, 2.1, -0.82, 8, 0, 0), cream)
	addCapsule(ctx, "Neck", Vector3.new(0.95, 1.55, 0.95), cfRot(0, 4.15, -0.35, 16, 0, 0), orange)

	-- Sculpted Draconic Head, Snout, Horns & Glowing Eyes
	addEllipsoid(ctx, "Head", Vector3.new(1.32, 1.15, 1.45), cfPos(0, 4.95, -0.68), orange)
	addCapsule(ctx, "Snout", Vector3.new(0.95, 1.25, 0.72), cfRot(0, 4.82, -1.48, 86, 0, 0), orange)
	addWedge(ctx, "LeftHorn", Vector3.new(0.28, 0.85, 1.05), cfRot(-0.46, 5.65, 0.25, 26, -8, 12), orange)
	addWedge(ctx, "RightHorn", Vector3.new(0.28, 0.85, 1.05), cfRot(0.46, 5.65, 0.25, 26, 8, -12), orange)
	addSculptedEyes(ctx, 0.56, 5.1, -1.18, Vector3.new(0.24, 0.24, 0.24), dark, flameInner, Enum.Material.Neon, 24, -12)

	-- Multi-Bone Webbed Wings with Teal Inner Membranes
	addCapsule(ctx, "LeftWingBone1", Vector3.new(0.32, 2.45, 0.32), cfRot(-1.85, 4.35, 0.85, 10, -24, 64), orange)
	addCapsule(ctx, "RightWingBone1", Vector3.new(0.32, 2.45, 0.32), cfRot(1.85, 4.35, 0.85, 10, 24, -64), orange)
	addCapsule(ctx, "LeftWingBone2", Vector3.new(0.24, 2.15, 0.24), cfRot(-3.35, 4.45, 1.38, 10, -24, 114), orange)
	addCapsule(ctx, "RightWingBone2", Vector3.new(0.24, 2.15, 0.24), cfRot(3.35, 4.45, 1.38, 10, 24, -114), orange)
	addWedge(ctx, "LeftWing", Vector3.new(0.18, 2.45, 2.65), cfRot(-2.05, 3.45, 1.15, 0, -112, 16), teal)
	addWedge(ctx, "RightWing", Vector3.new(0.18, 2.45, 2.65), cfRot(2.05, 3.45, 1.15, 0, 112, -16), teal)
	addWedge(ctx, "LeftWingOuter", Vector3.new(0.16, 1.85, 1.85), cfRot(-3.45, 3.65, 1.55, 0, -112, -12), teal)
	addWedge(ctx, "RightWingOuter", Vector3.new(0.16, 1.85, 1.85), cfRot(3.45, 3.65, 1.55, 0, 112, 12), teal)

	-- Articulated Forearms & Muscular Legs with Claws
	addCapsule(ctx, "LeftArm", Vector3.new(0.55, 1.35, 0.58), cfRot(-1.42, 3.0, -0.62, -38, 0, 16), orange)
	addCapsule(ctx, "RightArm", Vector3.new(0.55, 1.35, 0.58), cfRot(1.42, 3.0, -0.62, -38, 0, -16), orange)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(1.15, 1.35, 1.35), cfPos(-0.98, 1.25, 0.05), orange)
	addEllipsoid(ctx, "RightThigh", Vector3.new(1.15, 1.35, 1.35), cfPos(0.98, 1.25, 0.05), orange)
	addCapsule(ctx, "LeftLeg", Vector3.new(0.85, 0.95, 1.05), cfPos(-0.95, 0.48, -0.1), orange)
	addCapsule(ctx, "RightLeg", Vector3.new(0.85, 0.95, 1.05), cfPos(0.95, 0.48, -0.1), orange)
	addWedge(ctx, "LeftClaws", Vector3.new(0.75, 0.28, 0.42), cfRot(-0.95, 0.2, -0.78, 0, 180, 0), claw)
	addWedge(ctx, "RightClaws", Vector3.new(0.75, 0.28, 0.42), cfRot(0.95, 0.2, -0.78, 0, 180, 0), claw)

	-- Dynamic 4-Segment Curved Tail + Multi-Layered Neon Flame
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.35, 1.05),
		Vector3.new(0, 1.12, 2.25),
		Vector3.new(0, 1.35, 3.35),
		Vector3.new(0, 1.95, 4.18),
		Vector3.new(0, 2.55, 4.48),
	}, 0.52, 0.18, orange)
	addEllipsoid(ctx, "TailFlameOuter", Vector3.new(0.92, 1.45, 0.92), cfPos(0, 3.15, 4.55), flameOuter, Enum.Material.Neon)
	addEllipsoid(ctx, "TailFlameCore", Vector3.new(0.52, 0.92, 0.52), cfPos(0, 3.02, 4.55), flameInner, Enum.Material.Neon)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 1: PIDGEY (Common, 29 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Pidgey = function(ctx: BuilderContext)
	local brown = Color3.fromRGB(180, 130, 90)
	local darkBrown = Color3.fromRGB(120, 82, 52)
	local cream = Color3.fromRGB(254, 243, 199)
	local beak = Color3.fromRGB(245, 158, 11)
	local eye = Color3.fromRGB(15, 23, 42)

	addEllipsoid(ctx, "Torso", Vector3.new(1.5, 1.42, 1.95), cfRot(0, 1.25, 0.12, -14, 0, 0), brown)
	addEllipsoid(ctx, "Chest", Vector3.new(1.32, 1.12, 0.95), cfRot(0, 1.15, -0.52, -14, 0, 0), cream)
	addEllipsoid(ctx, "Head", Vector3.new(1.22, 1.16, 1.25), cfPos(0, 2.28, -0.45), brown)
	addEllipsoid(ctx, "CheekMask", Vector3.new(1.18, 0.58, 0.85), cfPos(0, 2.08, -0.68), cream)
	addWedge(ctx, "CrestCenter", Vector3.new(0.42, 0.72, 1.05), cfRot(0, 3.02, -0.15, 18, 0, 0), cream)
	addWedge(ctx, "CrestBack", Vector3.new(0.68, 0.52, 0.85), cfRot(0, 2.82, 0.28, 28, 0, 0), brown)
	addWedge(ctx, "BeakUpper", Vector3.new(0.42, 0.34, 0.72), cfRot(0, 2.18, -1.28, 0, 180, 0), beak)
	addWedge(ctx, "BeakLower", Vector3.new(0.32, 0.20, 0.52), cfRot(0, 1.96, -1.18, 180, 180, 0), beak)

	addCapsule(ctx, "LeftEyeMask", Vector3.new(0.16, 0.56, 0.24), cfRot(-0.56, 2.34, -0.62, 85, 12, 0), eye)
	addCapsule(ctx, "RightEyeMask", Vector3.new(0.16, 0.56, 0.24), cfRot(0.56, 2.34, -0.62, 85, -12, 0), eye)
	addSculptedEyes(ctx, 0.52, 2.38, -0.82, Vector3.new(0.20, 0.22, 0.20), eye, eye, Enum.Material.SmoothPlastic, 32, 0)

	-- Layered Folded Wings
	addEllipsoid(ctx, "LeftWingShoulder", Vector3.new(0.46, 0.85, 1.25), cfRot(-0.78, 1.48, 0.15, -14, -8, 14), brown)
	addEllipsoid(ctx, "RightWingShoulder", Vector3.new(0.46, 0.85, 1.25), cfRot(0.78, 1.48, 0.15, -14, 8, -14), brown)
	addWedge(ctx, "LeftWing", Vector3.new(0.28, 0.78, 1.35), cfRot(-0.92, 1.25, 0.52, -16, -10, 14), darkBrown)
	addWedge(ctx, "RightWing", Vector3.new(0.28, 0.78, 1.35), cfRot(0.92, 1.25, 0.52, -16, 10, -14), darkBrown)
	addWedge(ctx, "LeftWingTip", Vector3.new(0.22, 0.46, 0.85), cfRot(-0.96, 0.98, 0.88, -16, -10, 14), cream)
	addWedge(ctx, "RightWingTip", Vector3.new(0.22, 0.46, 0.85), cfRot(0.96, 0.98, 0.88, -16, 10, -14), cream)

	-- Fanned Tail Feathers & Articulated Talons
	addWedge(ctx, "Tail", Vector3.new(0.65, 0.22, 1.25), cfRot(0, 1.05, 1.45, -20, 0, 0), darkBrown)
	addWedge(ctx, "TailLeft", Vector3.new(0.42, 0.18, 1.05), cfRot(-0.38, 1.02, 1.38, -20, -18, 0), brown)
	addWedge(ctx, "TailRight", Vector3.new(0.42, 0.18, 1.05), cfRot(0.38, 1.02, 1.38, -20, 18, 0), brown)
	addCapsule(ctx, "LeftLeg", Vector3.new(0.24, 0.65, 0.24), cfPos(-0.36, 0.42, -0.05), beak)
	addCapsule(ctx, "RightLeg", Vector3.new(0.24, 0.65, 0.24), cfPos(0.36, 0.42, -0.05), beak)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.42, 0.18, 0.65), cfPos(-0.36, 0.10, -0.18), beak)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.42, 0.18, 0.65), cfPos(0.36, 0.10, -0.18), beak)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 2: RATTATA (Common, 29 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Rattata = function(ctx: BuilderContext)
	local purple = Color3.fromRGB(147, 51, 234)
	local pale = Color3.fromRGB(241, 245, 249)
	local red = Color3.fromRGB(220, 38, 38)
	local dark = Color3.fromRGB(15, 23, 42)
	local tooth = Color3.fromRGB(255, 255, 255)

	addEllipsoid(ctx, "Torso", Vector3.new(1.48, 1.22, 1.95), cfRot(0, 1.08, 0.15, -8, 0, 0), purple)
	addEllipsoid(ctx, "Belly", Vector3.new(1.32, 0.72, 1.68), cfPos(0, 0.76, 0.08), pale)
	addEllipsoid(ctx, "Head", Vector3.new(1.32, 1.18, 1.35), cfPos(0, 1.62, -1.08), purple)
	addEllipsoid(ctx, "Snout", Vector3.new(1.05, 0.68, 0.85), cfPos(0, 1.38, -1.65), pale)
	addEllipsoid(ctx, "Nose", Vector3.new(0.24, 0.18, 0.20), cfPos(0, 1.56, -2.06), dark)
	addWedge(ctx, "BuckTooth", Vector3.new(0.36, 0.42, 0.18), cfRot(0, 1.08, -1.98, 180, 180, 0), tooth)

	addSculptedEyes(ctx, 0.46, 1.78, -1.68, Vector3.new(0.24, 0.26, 0.20), dark, red, Enum.Material.SmoothPlastic, 16, 0)

	addEllipsoid(ctx, "LeftEar", Vector3.new(0.62, 0.78, 0.26), cfRot(-0.62, 2.34, -0.85, 0, 18, 22), purple)
	addEllipsoid(ctx, "RightEar", Vector3.new(0.62, 0.78, 0.26), cfRot(0.62, 2.34, -0.85, 0, -18, -22), purple)
	addEllipsoid(ctx, "LeftInnerEar", Vector3.new(0.36, 0.48, 0.20), cfRot(-0.60, 2.32, -0.92, 0, 18, 22), pale)
	addEllipsoid(ctx, "RightInnerEar", Vector3.new(0.36, 0.48, 0.20), cfRot(0.60, 2.32, -0.92, 0, -18, -22), pale)
	addCapsule(ctx, "LeftWhisker", Vector3.new(0.08, 0.75, 0.08), cfRot(-0.82, 1.42, -1.72, 0, 14, 90), pale)
	addCapsule(ctx, "RightWhisker", Vector3.new(0.08, 0.75, 0.08), cfRot(0.82, 1.42, -1.72, 0, -14, -90), pale)

	-- Articulated Paws & Legs
	addCapsule(ctx, "FrontLeftLeg", Vector3.new(0.38, 0.68, 0.38), cfPos(-0.48, 0.42, -0.58), pale)
	addCapsule(ctx, "FrontRightLeg", Vector3.new(0.38, 0.68, 0.38), cfPos(0.48, 0.42, -0.58), pale)
	addEllipsoid(ctx, "BackLeftThigh", Vector3.new(0.62, 0.75, 0.72), cfPos(-0.56, 0.68, 0.68), purple)
	addEllipsoid(ctx, "BackRightThigh", Vector3.new(0.62, 0.75, 0.72), cfPos(0.56, 0.68, 0.68), purple)
	addEllipsoid(ctx, "BackLeftFoot", Vector3.new(0.42, 0.28, 0.72), cfPos(-0.56, 0.16, 0.52), pale)
	addEllipsoid(ctx, "BackRightFoot", Vector3.new(0.42, 0.28, 0.72), cfPos(0.56, 0.16, 0.52), pale)

	-- 5-Segment Curled Rodent Tail
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.05, 0.98),
		Vector3.new(0, 1.35, 1.78),
		Vector3.new(0, 2.05, 2.05),
		Vector3.new(0, 2.55, 1.72),
		Vector3.new(0, 2.38, 1.28),
		Vector3.new(0, 2.08, 1.48),
	}, 0.16, 0.10, purple)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 3: CATERPIE (Common, 31 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Caterpie = function(ctx: BuilderContext)
	local green = Color3.fromRGB(34, 197, 94)
	local yellow = Color3.fromRGB(253, 224, 71)
	local antennaRed = Color3.fromRGB(244, 63, 94)
	local dark = Color3.fromRGB(15, 23, 42)

	-- Plump Rounded Head & Multi-Segment Organic Body
	addEllipsoid(ctx, "Head", Vector3.new(1.62, 1.56, 1.52), cfPos(0, 1.72, -1.48), green)
	addEllipsoid(ctx, "MouthPad", Vector3.new(0.85, 0.48, 0.52), cfPos(0, 1.24, -2.05), yellow)
	addEllipsoid(ctx, "Segment1", Vector3.new(1.36, 1.30, 1.22), cfPos(0, 1.12, -0.48), green)
	addEllipsoid(ctx, "Segment2", Vector3.new(1.32, 1.24, 1.22), cfPos(0, 0.88, 0.46), green)
	addEllipsoid(ctx, "Segment3", Vector3.new(1.20, 1.12, 1.16), cfPos(0, 0.82, 1.34), green)
	addEllipsoid(ctx, "Segment4", Vector3.new(1.02, 0.96, 1.05), cfPos(0, 0.80, 2.12), green)
	addEllipsoid(ctx, "Segment5", Vector3.new(0.82, 0.76, 0.85), cfPos(0, 0.86, 2.78), green)
	addWedge(ctx, "Tail", Vector3.new(0.42, 0.62, 0.88), cfRot(0, 1.25, 3.25, 24, 0, 0), yellow)

	-- Yellow Underbelly & Side Ring Spots
	addEllipsoid(ctx, "BellyFront", Vector3.new(0.95, 0.55, 1.65), cfPos(0, 0.52, 0.05), yellow)
	addEllipsoid(ctx, "BellyRear", Vector3.new(0.82, 0.48, 1.55), cfPos(0, 0.46, 1.42), yellow)
	addEllipsoid(ctx, "SpotLeft1", Vector3.new(0.24, 0.48, 0.48), cfPos(-0.64, 1.05, 0.46), yellow)
	addEllipsoid(ctx, "SpotRight1", Vector3.new(0.24, 0.48, 0.48), cfPos(0.64, 1.05, 0.46), yellow)
	addEllipsoid(ctx, "SpotLeft2", Vector3.new(0.22, 0.42, 0.42), cfPos(-0.56, 0.95, 1.34), yellow)
	addEllipsoid(ctx, "SpotRight2", Vector3.new(0.22, 0.42, 0.42), cfPos(0.56, 0.95, 1.34), yellow)

	-- Iconic Red Y-Shaped Osmeterium Antenna
	addCapsule(ctx, "AntennaStem", Vector3.new(0.24, 0.58, 0.24), cfRot(0, 2.55, -1.78, 18, 0, 0), antennaRed)
	addCapsule(ctx, "AntennaLeft", Vector3.new(0.22, 0.72, 0.22), cfRot(-0.30, 3.0, -1.96, 18, 0, 34), antennaRed)
	addCapsule(ctx, "AntennaRight", Vector3.new(0.22, 0.72, 0.22), cfRot(0.30, 3.0, -1.96, 18, 0, -34), antennaRed)

	-- Sculpted Ringed Eyes (8 parts)
	addEllipsoid(ctx, "LeftEyeRing", Vector3.new(0.48, 0.52, 0.22), cfRot(-0.50, 1.84, -2.10, 0, 16, 0), yellow)
	addEllipsoid(ctx, "RightEyeRing", Vector3.new(0.48, 0.52, 0.22), cfRot(0.50, 1.84, -2.10, 0, -16, 0), yellow)
	addSculptedEyes(ctx, 0.50, 1.84, -2.16, Vector3.new(0.26, 0.30, 0.20), dark, dark, Enum.Material.SmoothPlastic, 16, 0)

	-- 6 Tiny Yellow Suction Feet
	addEllipsoid(ctx, "FootFL", Vector3.new(0.38, 0.32, 0.38), cfPos(-0.46, 0.20, -0.45), yellow)
	addEllipsoid(ctx, "FootFR", Vector3.new(0.38, 0.32, 0.38), cfPos(0.46, 0.20, -0.45), yellow)
	addEllipsoid(ctx, "FootML", Vector3.new(0.38, 0.32, 0.38), cfPos(-0.46, 0.18, 0.48), yellow)
	addEllipsoid(ctx, "FootMR", Vector3.new(0.38, 0.32, 0.38), cfPos(0.46, 0.18, 0.48), yellow)
	addEllipsoid(ctx, "FootBL", Vector3.new(0.36, 0.30, 0.36), cfPos(-0.42, 0.18, 1.38), yellow)
	addEllipsoid(ctx, "FootBR", Vector3.new(0.36, 0.30, 0.36), cfPos(0.42, 0.18, 1.38), yellow)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 4: PIKACHU (Rare, 32 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Pikachu = function(ctx: BuilderContext)
	local yellow = Color3.fromRGB(250, 204, 21)
	local red = Color3.fromRGB(239, 68, 68)
	local brown = Color3.fromRGB(120, 53, 15)
	local black = Color3.fromRGB(15, 23, 42)

	-- Chubby Sculpted Body & Back Stripes
	addEllipsoid(ctx, "TorsoLower", Vector3.new(1.68, 1.55, 1.52), cfPos(0, 1.05, 0.05), yellow)
	addEllipsoid(ctx, "TorsoUpper", Vector3.new(1.42, 1.15, 1.28), cfPos(0, 1.72, -0.02), yellow)
	addCapsule(ctx, "BackStripeTop", Vector3.new(0.24, 1.15, 0.22), cfRot(0, 1.52, 0.66, 0, 0, 90), brown)
	addCapsule(ctx, "BackStripeBottom", Vector3.new(0.24, 1.25, 0.22), cfRot(0, 1.02, 0.72, 0, 0, 90), brown)

	-- Chubby Rounded Head, Muzzle, Red Cheeks, Sculpted Eyes & Tapered Black-Tipped Ears
	addEllipsoid(ctx, "Head", Vector3.new(1.56, 1.38, 1.44), cfPos(0, 2.58, -0.08), yellow)
	addEllipsoid(ctx, "Muzzle", Vector3.new(0.82, 0.48, 0.45), cfPos(0, 2.38, -0.68), yellow)
	addEllipsoid(ctx, "Nose", Vector3.new(0.14, 0.10, 0.12), cfPos(0, 2.48, -0.88), black)
	addEllipsoid(ctx, "LeftCheek", Vector3.new(0.40, 0.38, 0.22), cfRot(-0.56, 2.30, -0.70, 0, 22, 0), red)
	addEllipsoid(ctx, "RightCheek", Vector3.new(0.40, 0.38, 0.22), cfRot(0.56, 2.30, -0.70, 0, -22, 0), red)
	addSculptedEyes(ctx, 0.36, 2.68, -0.74, Vector3.new(0.24, 0.28, 0.18), black, black, Enum.Material.SmoothPlastic, 12, 0)

	addCapsule(ctx, "LeftEarBase", Vector3.new(0.36, 1.05, 0.34), cfRot(-0.64, 3.55, -0.04, 0, 0, 26), yellow)
	addWedge(ctx, "LeftEarTip", Vector3.new(0.34, 0.62, 0.34), cfRot(-0.98, 4.22, -0.04, 0, 90, 26), black)
	addCapsule(ctx, "RightEarBase", Vector3.new(0.36, 1.05, 0.34), cfRot(0.64, 3.55, -0.04, 0, 0, -26), yellow)
	addWedge(ctx, "RightEarTip", Vector3.new(0.34, 0.62, 0.34), cfRot(0.98, 4.22, -0.04, 0, -90, -26), black)

	-- Articulated Limbs
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(0.52, 0.52, 0.52), cfPos(-0.75, 1.75, -0.18), yellow)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(0.52, 0.52, 0.52), cfPos(0.75, 1.75, -0.18), yellow)
	addCapsule(ctx, "LeftArm", Vector3.new(0.38, 0.78, 0.40), cfRot(-0.88, 1.42, -0.45, -36, 0, 18), yellow)
	addCapsule(ctx, "RightArm", Vector3.new(0.38, 0.78, 0.40), cfRot(0.88, 1.42, -0.45, -36, 0, -18), yellow)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(0.65, 0.72, 0.68), cfPos(-0.56, 0.55, 0.05), yellow)
	addEllipsoid(ctx, "RightThigh", Vector3.new(0.65, 0.72, 0.68), cfPos(0.56, 0.55, 0.05), yellow)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.46, 0.32, 0.88), cfPos(-0.52, 0.18, -0.25), yellow)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.46, 0.32, 0.88), cfPos(0.52, 0.18, -0.25), yellow)

	-- 5-Piece Jagged Lightning-Bolt Tail
	addCapsule(ctx, "TailSeg1", Vector3.new(0.20, 0.68, 0.24), cfRot(0, 0.88, 0.92, 52, 0, 0), brown)
	addCapsule(ctx, "TailSeg2", Vector3.new(0.20, 0.62, 0.34), cfRot(0, 1.38, 1.24, -18, 0, 0), brown)
	addCapsule(ctx, "TailSeg3", Vector3.new(0.20, 0.78, 0.42), cfRot(0, 1.78, 1.56, 48, 0, 0), yellow)
	addWedge(ctx, "TailSeg4", Vector3.new(0.20, 0.92, 0.62), cfRot(0, 2.38, 1.92, -16, 0, 0), yellow)
	addWedge(ctx, "Tail", Vector3.new(0.20, 1.08, 0.88), cfRot(0, 2.92, 2.35, 22, 0, 0), yellow, Enum.Material.Neon)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 5: SQUIRTLE (Rare, 27 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Squirtle = function(ctx: BuilderContext)
	local blue = Color3.fromRGB(56, 189, 248)
	local shell = Color3.fromRGB(180, 83, 9)
	local shellDark = Color3.fromRGB(124, 52, 8)
	local cream = Color3.fromRGB(254, 243, 199)
	local white = Color3.fromRGB(248, 250, 252)
	local dark = Color3.fromRGB(15, 23, 42)

	-- Domed Hexagonal-Trimmed Shell & Plastron Belly
	addEllipsoid(ctx, "Torso", Vector3.new(1.58, 1.78, 1.35), cfPos(0, 1.4, -0.05), blue)
	addEllipsoid(ctx, "PlastronBelly", Vector3.new(1.48, 1.68, 0.65), cfPos(0, 1.38, -0.58), cream)
	addEllipsoid(ctx, "ShellDome", Vector3.new(1.92, 2.08, 1.48), cfPos(0, 1.44, 0.52), shell)
	addEllipsoid(ctx, "ShellHexCenter", Vector3.new(1.12, 1.25, 0.42), cfPos(0, 1.48, 1.15), shellDark)
	addEllipsoid(ctx, "ShellRim", Vector3.new(2.02, 2.02, 0.56), cfPos(0, 1.42, 0.14), white)

	-- Sculpted Turtle Head, Cheek Puffs & Eyes
	addEllipsoid(ctx, "Head", Vector3.new(1.48, 1.38, 1.48), cfPos(0, 2.82, -0.32), blue)
	addEllipsoid(ctx, "Snout", Vector3.new(1.15, 0.65, 0.72), cfPos(0, 2.62, -0.82), blue)
	addCapsule(ctx, "Smile", Vector3.new(0.08, 0.56, 0.10), cfRot(0, 2.48, -1.14, 0, 0, 90), dark)
	addSculptedEyes(ctx, 0.36, 2.92, -0.98, Vector3.new(0.24, 0.34, 0.18), dark, dark, Enum.Material.SmoothPlastic, 12, 0)

	-- Articulated Arms & Legs
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(0.56, 0.56, 0.56), cfPos(-0.92, 1.98, -0.22), blue)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(0.56, 0.56, 0.56), cfPos(0.92, 1.98, -0.22), blue)
	addCapsule(ctx, "LeftArm", Vector3.new(0.46, 0.92, 0.46), cfRot(-1.18, 1.62, -0.52, -32, 0, 24), blue)
	addCapsule(ctx, "RightArm", Vector3.new(0.46, 0.92, 0.46), cfRot(1.18, 1.62, -0.52, -32, 0, -24), blue)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(0.68, 0.78, 0.75), cfPos(-0.62, 0.68, -0.05), blue)
	addEllipsoid(ctx, "RightThigh", Vector3.new(0.68, 0.78, 0.75), cfPos(0.62, 0.68, -0.05), blue)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.56, 0.38, 0.85), cfPos(-0.62, 0.22, -0.25), blue)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.56, 0.38, 0.85), cfPos(0.62, 0.22, -0.25), blue)

	-- 5-Segment Curled Squirrel Tail + Spiral Swirl Tip
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 0.78, 0.82),
		Vector3.new(0, 0.88, 1.55),
		Vector3.new(0, 1.48, 2.02),
		Vector3.new(0, 2.12, 1.85),
		Vector3.new(0, 1.98, 1.42),
	}, 0.36, 0.42, blue)
	addEllipsoid(ctx, "TailSwirlCap", Vector3.new(0.92, 0.92, 0.92), cfPos(0, 1.86, 1.62), blue)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 6: BULBASAUR (Rare, 31 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Bulbasaur = function(ctx: BuilderContext)
	local teal = Color3.fromRGB(45, 212, 191)
	local darkTeal = Color3.fromRGB(15, 118, 110)
	local bulbGreen = Color3.fromRGB(22, 163, 74)
	local darkGreen = Color3.fromRGB(20, 83, 45)
	local eyeRed = Color3.fromRGB(220, 38, 38)
	local dark = Color3.fromRGB(15, 23, 42)
	local claw = Color3.fromRGB(248, 250, 252)

	-- Squat Spotted Quadruped Body
	addEllipsoid(ctx, "Torso", Vector3.new(2.05, 1.38, 2.45), cfPos(0, 1.12, 0.18), teal)
	addEllipsoid(ctx, "SpotLeft", Vector3.new(0.42, 0.36, 0.56), cfPos(-0.92, 1.28, -0.22), darkTeal)
	addEllipsoid(ctx, "SpotRight", Vector3.new(0.42, 0.36, 0.56), cfPos(0.92, 1.22, 0.58), darkTeal)

	-- Sculpted Wide Head, Pointed Ears, Crimson Eyes & Brow
	addEllipsoid(ctx, "Head", Vector3.new(1.85, 1.32, 1.48), cfPos(0, 1.52, -1.22), teal)
	addEllipsoid(ctx, "Snout", Vector3.new(1.52, 0.65, 0.72), cfPos(0, 1.28, -1.78), teal)
	addEllipsoid(ctx, "ForeheadSpot", Vector3.new(0.48, 0.34, 0.18), cfPos(-0.24, 1.92, -1.86), darkTeal)
	addWedge(ctx, "LeftEar", Vector3.new(0.38, 0.52, 0.48), cfRot(-0.72, 2.28, -1.05, 0, 0, 16), teal)
	addWedge(ctx, "RightEar", Vector3.new(0.38, 0.52, 0.48), cfRot(0.72, 2.28, -1.05, 0, 0, -16), teal)
	addSculptedEyes(ctx, 0.54, 1.62, -1.86, Vector3.new(0.30, 0.34, 0.20), dark, eyeRed, Enum.Material.SmoothPlastic, 18, -6)

	-- Layered Overlapping Flower-Bulb Petals on Back (7 parts)
	addEllipsoid(ctx, "BulbBase", Vector3.new(2.08, 1.45, 2.18), cfPos(0, 2.08, 0.45), bulbGreen)
	addCornerWedge(ctx, "PetalFL", Vector3.new(1.05, 0.98, 1.05), cfRot(-0.48, 2.72, -0.02, 0, 90, 0), darkGreen)
	addCornerWedge(ctx, "PetalFR", Vector3.new(1.05, 0.98, 1.05), cfRot(0.48, 2.72, -0.02, 0, 0, 0), darkGreen)
	addCornerWedge(ctx, "PetalBL", Vector3.new(1.05, 0.98, 1.05), cfRot(-0.48, 2.72, 0.92, 0, 180, 0), darkGreen)
	addCornerWedge(ctx, "PetalBR", Vector3.new(1.05, 0.98, 1.05), cfRot(0.48, 2.72, 0.92, 0, -90, 0), darkGreen)
	addWedge(ctx, "BulbTipFront", Vector3.new(0.78, 0.85, 0.78), cfRot(0, 3.22, 0.24, 0, 180, 0), bulbGreen)
	addWedge(ctx, "BulbTipBack", Vector3.new(0.78, 0.85, 0.78), cfRot(0, 3.22, 0.66, 0, 0, 0), bulbGreen)

	-- Articulated Quadruped Legs & Claws
	addCapsule(ctx, "FrontLeftLeg", Vector3.new(0.62, 0.98, 0.62), cfPos(-0.76, 0.56, -0.68), teal)
	addCapsule(ctx, "FrontRightLeg", Vector3.new(0.62, 0.98, 0.62), cfPos(0.76, 0.56, -0.68), teal)
	addCapsule(ctx, "BackLeftLeg", Vector3.new(0.66, 0.98, 0.68), cfPos(-0.76, 0.56, 0.88), teal)
	addCapsule(ctx, "BackRightLeg", Vector3.new(0.66, 0.98, 0.68), cfPos(0.76, 0.56, 0.88), teal)
	addEllipsoid(ctx, "FrontLeftPaw", Vector3.new(0.68, 0.34, 0.75), cfPos(-0.76, 0.18, -0.78), darkTeal)
	addEllipsoid(ctx, "FrontRightPaw", Vector3.new(0.68, 0.34, 0.75), cfPos(0.76, 0.18, -0.78), darkTeal)
	addEllipsoid(ctx, "BackLeftPaw", Vector3.new(0.72, 0.34, 0.78), cfPos(-0.76, 0.18, 0.82), darkTeal)
	addEllipsoid(ctx, "BackRightPaw", Vector3.new(0.72, 0.34, 0.78), cfPos(0.76, 0.18, 0.82), darkTeal)
	addWedge(ctx, "FrontLeftClaw", Vector3.new(0.45, 0.22, 0.28), cfRot(-0.76, 0.16, -1.16, 0, 180, 0), claw)
	addWedge(ctx, "FrontRightClaw", Vector3.new(0.45, 0.22, 0.28), cfRot(0.76, 0.16, -1.16, 0, 180, 0), claw)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 7: GENGAR (Epic, 30 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Gengar = function(ctx: BuilderContext)
	local purple = Color3.fromRGB(88, 28, 135)
	local darkPurple = Color3.fromRGB(59, 7, 100)
	local eyeRed = Color3.fromRGB(239, 68, 68)
	local grinWhite = Color3.fromRGB(248, 250, 252)
	local dark = Color3.fromRGB(15, 23, 42)

	-- Rounded Shadowy Ghost Silhouette
	addEllipsoid(ctx, "Torso", Vector3.new(3.15, 2.95, 2.85), cfPos(0, 1.98, 0), purple)
	addEllipsoid(ctx, "UpperCrown", Vector3.new(2.55, 1.65, 2.35), cfPos(0, 2.85, -0.05), purple)
	addWedge(ctx, "LeftEar", Vector3.new(0.68, 1.55, 0.92), cfRot(-1.22, 3.58, -0.05, 0, -10, 30), purple)
	addWedge(ctx, "RightEar", Vector3.new(0.68, 1.55, 0.92), cfRot(1.22, 3.58, -0.05, 0, 10, -30), purple)

	-- Layered Jagged Dorsal & Crown Spikes
	addWedge(ctx, "HeadSpikeCenter", Vector3.new(0.52, 0.95, 0.85), cfRot(0, 3.72, 0.25, 16, 0, 0), darkPurple)
	addWedge(ctx, "HeadSpikeLeft", Vector3.new(0.42, 0.72, 0.72), cfRot(-0.48, 3.58, 0.45, 24, -14, 18), darkPurple)
	addWedge(ctx, "HeadSpikeRight", Vector3.new(0.42, 0.72, 0.72), cfRot(0.48, 3.58, 0.45, 24, 14, -18), darkPurple)
	addWedge(ctx, "BackSpikeTop", Vector3.new(0.58, 0.92, 0.95), cfRot(0, 2.95, 1.32, 46, 0, 0), darkPurple)
	addWedge(ctx, "BackSpikeMid", Vector3.new(0.56, 0.85, 0.92), cfRot(0, 2.05, 1.52, 64, 0, 0), darkPurple)
	addWedge(ctx, "Tail", Vector3.new(0.78, 0.78, 1.32), cfRot(0, 0.95, 1.68, 0, 0, 0), darkPurple)

	-- Menacing Glowing Red Neon Eyes (6 parts) & Curved Toothy Grin (6 parts)
	addSculptedEyes(ctx, 0.62, 2.52, -1.28, Vector3.new(0.64, 0.32, 0.22), dark, eyeRed, Enum.Material.Neon, 18, -22)
	addEllipsoid(ctx, "GrinCenter", Vector3.new(1.65, 0.56, 0.34), cfPos(0, 1.68, -1.32), grinWhite)
	addEllipsoid(ctx, "GrinLeft", Vector3.new(0.56, 0.44, 0.30), cfRot(-0.82, 1.82, -1.16, 0, 28, -18), grinWhite)
	addEllipsoid(ctx, "GrinRight", Vector3.new(0.56, 0.44, 0.30), cfRot(0.82, 1.82, -1.16, 0, -28, 18), grinWhite)
	addCapsule(ctx, "ToothLine1", Vector3.new(0.08, 0.56, 0.14), cfPos(-0.42, 1.68, -1.46), dark)
	addCapsule(ctx, "ToothLine2", Vector3.new(0.08, 0.58, 0.14), cfPos(0, 1.68, -1.48), dark)
	addCapsule(ctx, "ToothLine3", Vector3.new(0.08, 0.56, 0.14), cfPos(0.42, 1.68, -1.46), dark)

	-- Articulated Stubby Arms & Legs
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(0.88, 0.88, 0.88), cfPos(-1.45, 2.25, -0.15), purple)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(0.88, 0.88, 0.88), cfPos(1.45, 2.25, -0.15), purple)
	addCapsule(ctx, "LeftArm", Vector3.new(0.68, 1.15, 0.68), cfRot(-1.78, 1.72, -0.45, -28, 0, 32), purple)
	addCapsule(ctx, "RightArm", Vector3.new(0.68, 1.15, 0.68), cfRot(1.78, 1.72, -0.45, -28, 0, -32), purple)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(1.05, 0.95, 1.05), cfPos(-0.92, 0.82, -0.05), purple)
	addEllipsoid(ctx, "RightThigh", Vector3.new(1.05, 0.95, 1.05), cfPos(0.92, 0.82, -0.05), purple)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.86, 0.52, 1.25), cfPos(-0.92, 0.26, -0.25), darkPurple)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.86, 0.52, 1.25), cfPos(0.92, 0.26, -0.25), darkPurple)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 8: LUCARIO (Epic, 36 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Lucario = function(ctx: BuilderContext)
	local blue = Color3.fromRGB(37, 99, 235)
	local black = Color3.fromRGB(15, 23, 42)
	local cream = Color3.fromRGB(254, 243, 199)
	local silver = Color3.fromRGB(226, 232, 240)
	local eyeRed = Color3.fromRGB(239, 68, 68)

	-- Athletic Jackal Torso & Chest Spike
	addTorsoMesh(ctx, "TorsoChest", Vector3.new(1.48, 1.65, 1.12), cfPos(0, 2.75, 0), cream)
	addEllipsoid(ctx, "TorsoPelvis", Vector3.new(1.32, 0.85, 1.08), cfPos(0, 1.85, 0), black)
	addEllipsoid(ctx, "ShoulderCollar", Vector3.new(1.62, 0.52, 1.18), cfPos(0, 3.45, 0), black)
	addWedge(ctx, "ChestSpike", Vector3.new(0.32, 0.40, 0.72), cfRot(0, 2.95, -0.82, 0, 180, 0), silver, Enum.Material.Metal)

	-- Sleek Jackal Head, Muzzle, Mask, Tall Ears & Aura-Sensor Dreadlocks
	addEllipsoid(ctx, "Head", Vector3.new(1.16, 1.15, 1.25), cfPos(0, 4.28, -0.15), blue)
	addCapsule(ctx, "Snout", Vector3.new(0.72, 0.95, 0.58), cfRot(0, 4.08, -0.88, 86, 0, 0), blue)
	addEllipsoid(ctx, "FaceMask", Vector3.new(1.20, 0.48, 0.88), cfPos(0, 4.32, -0.52), black)
	addSculptedEyes(ctx, 0.36, 4.34, -0.92, Vector3.new(0.22, 0.20, 0.18), black, eyeRed, Enum.Material.Neon, 18, -10)
	addWedge(ctx, "LeftEar", Vector3.new(0.34, 1.35, 0.44), cfRot(-0.44, 5.32, -0.05, 12, 0, 12), blue)
	addWedge(ctx, "RightEar", Vector3.new(0.34, 1.35, 0.44), cfRot(0.44, 5.32, -0.05, 12, 0, -12), blue)

	-- Trailing Aura Sensor Dreadlocks (4 tapered capsules)
	addCapsule(ctx, "AuraSensorL1", Vector3.new(0.26, 0.95, 0.28), cfRot(-0.48, 4.02, 0.72, 42, -12, 14), black)
	addCapsule(ctx, "AuraSensorR1", Vector3.new(0.26, 0.95, 0.28), cfRot(0.48, 4.02, 0.72, 42, 12, -14), black)
	addCapsule(ctx, "AuraSensorL2", Vector3.new(0.22, 0.85, 0.24), cfRot(-0.62, 3.68, 0.95, 52, -20, 20), black)
	addCapsule(ctx, "AuraSensorR2", Vector3.new(0.22, 0.85, 0.24), cfRot(0.62, 3.68, 0.95, 52, 20, -20), black)

	-- Articulated Arms & Metal Paw Spikes
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(0.56, 0.56, 0.56), cfPos(-0.88, 3.35, -0.05), black)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(0.56, 0.56, 0.56), cfPos(0.88, 3.35, -0.05), black)
	addCapsule(ctx, "LeftUpperArm", Vector3.new(0.42, 0.92, 0.42), cfRot(-1.05, 2.88, -0.18, -14, 0, 14), black)
	addCapsule(ctx, "RightUpperArm", Vector3.new(0.42, 0.92, 0.42), cfRot(1.05, 2.88, -0.18, -14, 0, -14), black)
	addCapsule(ctx, "LeftForearm", Vector3.new(0.50, 0.92, 0.50), cfRot(-1.18, 2.12, -0.52, -32, 0, 8), blue)
	addCapsule(ctx, "RightForearm", Vector3.new(0.50, 0.92, 0.50), cfRot(1.18, 2.12, -0.52, -32, 0, -8), blue)
	addWedge(ctx, "LeftPawSpike", Vector3.new(0.18, 0.26, 0.42), cfRot(-1.24, 1.82, -0.92, 0, 180, 0), silver, Enum.Material.Metal)
	addWedge(ctx, "RightPawSpike", Vector3.new(0.18, 0.26, 0.42), cfRot(1.24, 1.82, -0.92, 0, 180, 0), silver, Enum.Material.Metal)

	-- Muscular Jackal Legs & 4-Segment Wolf Tail
	addEllipsoid(ctx, "LeftThigh", Vector3.new(0.82, 1.15, 0.92), cfPos(-0.56, 1.38, 0), blue)
	addEllipsoid(ctx, "RightThigh", Vector3.new(0.82, 1.15, 0.92), cfPos(0.56, 1.38, 0), blue)
	addCapsule(ctx, "LeftLeg", Vector3.new(0.46, 1.05, 0.52), cfPos(-0.56, 0.58, -0.08), black)
	addCapsule(ctx, "RightLeg", Vector3.new(0.46, 1.05, 0.52), cfPos(0.56, 0.58, -0.08), black)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.48, 0.28, 0.78), cfPos(-0.56, 0.14, -0.24), blue)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.48, 0.28, 0.78), cfPos(0.56, 0.14, -0.24), blue)
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.72, 0.55),
		Vector3.new(0, 1.65, 1.25),
		Vector3.new(0, 1.82, 1.92),
		Vector3.new(0, 2.08, 2.45),
	}, 0.26, 0.10, blue)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 9: ZAPDOS (Legendary, 33 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Zapdos = function(ctx: BuilderContext)
	local yellow = Color3.fromRGB(250, 204, 21)
	local black = Color3.fromRGB(15, 23, 42)
	local orange = Color3.fromRGB(249, 115, 22)
	local voltNeon = Color3.fromRGB(254, 240, 138)

	-- Aerodynamic Thunderbird Body & Chest Plumage
	addEllipsoid(ctx, "Torso", Vector3.new(1.92, 1.78, 2.35), cfRot(0, 2.45, 0.05, -8, 0, 0), yellow)
	addWedge(ctx, "ChestPlume", Vector3.new(1.25, 1.15, 0.85), cfRot(0, 2.15, -1.18, 170, 0, 0), yellow)
	addEllipsoid(ctx, "Head", Vector3.new(1.18, 1.12, 1.32), cfPos(0, 3.55, -0.82), yellow)
	addWedge(ctx, "HeadCrestTop", Vector3.new(0.65, 1.15, 1.55), cfRot(0, 4.25, -0.18, 24, 0, 0), yellow)
	addWedge(ctx, "HeadCrestLeft", Vector3.new(0.42, 0.82, 1.15), cfRot(-0.56, 3.92, -0.22, 18, -26, 28), yellow)
	addWedge(ctx, "HeadCrestRight", Vector3.new(0.42, 0.82, 1.15), cfRot(0.56, 3.92, -0.22, 18, 26, -28), yellow)
	addWedge(ctx, "BeakUpper", Vector3.new(0.44, 0.36, 1.65), cfRot(0, 3.42, -2.18, 0, 180, 0), orange)
	addWedge(ctx, "BeakLower", Vector3.new(0.32, 0.24, 1.32), cfRot(0, 3.16, -2.02, 180, 180, 0), orange)
	addSculptedEyes(ctx, 0.52, 3.66, -1.26, Vector3.new(0.22, 0.20, 0.24), black, orange, Enum.Material.Neon, 24, -14)

	-- Layered Jagged Electric Wing Feathers (10 parts)
	addWedge(ctx, "LeftWing", Vector3.new(0.32, 1.65, 3.45), cfRot(-2.25, 3.05, 0.15, 0, -104, 18), yellow)
	addWedge(ctx, "RightWing", Vector3.new(0.32, 1.65, 3.45), cfRot(2.25, 3.05, 0.15, 0, 104, -18), yellow)
	addWedge(ctx, "LeftWingInner", Vector3.new(0.26, 1.25, 2.85), cfRot(-2.05, 2.75, 0.55, 0, -108, 14), black)
	addWedge(ctx, "RightWingInner", Vector3.new(0.26, 1.25, 2.85), cfRot(2.05, 2.75, 0.55, 0, 108, -14), black)
	addWedge(ctx, "LeftWingFeather1", Vector3.new(0.28, 0.85, 1.65), cfRot(-3.35, 3.52, -0.28, 0, -82, 22), yellow)
	addWedge(ctx, "RightWingFeather1", Vector3.new(0.28, 0.85, 1.65), cfRot(3.35, 3.52, -0.28, 0, 82, -22), yellow)
	addWedge(ctx, "LeftWingFeather2", Vector3.new(0.24, 0.78, 1.55), cfRot(-3.25, 2.72, 0.68, 0, -118, 10), black)
	addWedge(ctx, "RightWingFeather2", Vector3.new(0.24, 0.78, 1.55), cfRot(3.25, 2.72, 0.68, 0, 118, -10), black)
	addWedge(ctx, "LeftWingBolt", Vector3.new(0.26, 1.15, 1.95), cfRot(-4.25, 3.55, 0.12, 0, -90, 24), voltNeon, Enum.Material.Neon)
	addWedge(ctx, "RightWingBolt", Vector3.new(0.26, 1.15, 1.95), cfRot(4.25, 3.55, 0.12, 0, 90, -24), voltNeon, Enum.Material.Neon)

	-- Spiky Electric Tail & Orange Talons
	addWedge(ctx, "Tail", Vector3.new(0.75, 0.45, 2.15), cfRot(0, 2.42, 2.08, 14, 0, 0), yellow)
	addWedge(ctx, "TailLeft", Vector3.new(0.45, 0.36, 1.68), cfRot(-0.68, 2.32, 1.85, 14, -26, 0), black)
	addWedge(ctx, "TailRight", Vector3.new(0.45, 0.36, 1.68), cfRot(0.68, 2.32, 1.85, 14, 26, 0), black)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(0.55, 0.68, 0.55), cfPos(-0.52, 1.48, -0.05), yellow)
	addEllipsoid(ctx, "RightThigh", Vector3.new(0.55, 0.68, 0.55), cfPos(0.52, 1.48, -0.05), yellow)
	addCapsule(ctx, "LeftLeg", Vector3.new(0.28, 1.05, 0.28), cfPos(-0.52, 0.82, -0.10), orange)
	addCapsule(ctx, "RightLeg", Vector3.new(0.28, 1.05, 0.28), cfPos(0.52, 0.82, -0.10), orange)
	addWedge(ctx, "LeftTalon", Vector3.new(0.68, 0.26, 0.92), cfRot(-0.52, 0.28, -0.32, 0, 180, 0), orange)
	addWedge(ctx, "RightTalon", Vector3.new(0.68, 0.26, 0.92), cfRot(0.52, 0.28, -0.32, 0, 180, 0), orange)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 10: RAYQUAZA (Legendary, 33 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Rayquaza = function(ctx: BuilderContext)
	local green = Color3.fromRGB(22, 163, 74)
	local darkGreen = Color3.fromRGB(20, 83, 45)
	local goldNeon = Color3.fromRGB(250, 204, 21)
	local crimson = Color3.fromRGB(220, 38, 38)
	local dark = Color3.fromRGB(15, 23, 42)

	-- Armored Dragon Head, Crimson Jaw, Swept Horns & Glowing Eyes
	addEllipsoid(ctx, "Head", Vector3.new(1.58, 1.18, 2.25), cfPos(0, 5.05, -1.48), green)
	addCapsule(ctx, "CrimsonJaw", Vector3.new(1.38, 1.85, 0.36), cfRot(0, 4.46, -1.55, 92, 0, 0), crimson)
	addWedge(ctx, "UpperHornLeft", Vector3.new(0.32, 0.72, 1.65), cfRot(-0.64, 5.68, -0.35, 20, -14, 18), green)
	addWedge(ctx, "UpperHornRight", Vector3.new(0.32, 0.72, 1.65), cfRot(0.64, 5.68, -0.35, 20, 14, -18), green)
	addWedge(ctx, "LowerHornLeft", Vector3.new(0.26, 0.52, 1.25), cfRot(-0.76, 4.92, -0.45, -12, -18, 26), darkGreen)
	addWedge(ctx, "LowerHornRight", Vector3.new(0.26, 0.52, 1.25), cfRot(0.76, 4.92, -0.45, -12, 18, -26), darkGreen)
	addSculptedEyes(ctx, 0.70, 5.18, -1.95, Vector3.new(0.24, 0.24, 0.30), dark, goldNeon, Enum.Material.Neon, 26, -12)

	-- Long Sinuous S-Curved Dragon Body (6 tapered capsule segments)
	local spine = {
		Vector3.new(0, 4.75, -0.75),
		Vector3.new(0, 3.85, 0.35),
		Vector3.new(0, 2.65, 1.45),
		Vector3.new(0, 2.05, 2.85),
		Vector3.new(0, 2.85, 4.15),
		Vector3.new(0, 3.65, 5.25),
		Vector3.new(0, 3.92, 6.25),
	}
	addOrganicChain(ctx, "Tail", spine, 0.74, 0.28, green)

	-- Glowing Neon Gold Rings Wrapping the Sinuous Segments (5 rings)
	local ringAngles = { 38, 32, -12, -28, -16 }
	for i = 1, 5 do
		local p = (spine[i] + spine[i + 1]) * 0.5
		local rad = 1.56 - (i * 0.11)
		addEllipsoid(ctx, "GoldRing_" .. tostring(i), Vector3.new(rad, rad, 0.32), cfRot(p.X, p.Y, p.Z, ringAngles[i], 0, 0), goldNeon, Enum.Material.Neon)
	end

	-- Crimson-Trimmed Shoulder Fins, Mid Fins, Small Clawed Arms & Tail Rudder Fins
	addWedge(ctx, "LeftShoulderFin", Vector3.new(0.24, 1.65, 1.35), cfRot(-1.18, 4.25, 0.05, 14, -36, 48), crimson)
	addWedge(ctx, "RightShoulderFin", Vector3.new(0.24, 1.65, 1.35), cfRot(1.18, 4.25, 0.05, 14, 36, -48), crimson)
	addWedge(ctx, "LeftMidFin", Vector3.new(0.22, 1.25, 1.05), cfRot(-0.98, 2.45, 2.55, -14, -30, 56), darkGreen)
	addWedge(ctx, "RightMidFin", Vector3.new(0.22, 1.25, 1.05), cfRot(0.98, 2.45, 2.55, -14, 30, -56), darkGreen)
	addCapsule(ctx, "LeftArm", Vector3.new(0.36, 0.98, 0.40), cfRot(-0.95, 3.25, -0.75, -44, 0, 18), green)
	addCapsule(ctx, "RightArm", Vector3.new(0.36, 0.98, 0.40), cfRot(0.95, 3.25, -0.75, -44, 0, -18), green)
	addWedge(ctx, "LeftClaw", Vector3.new(0.28, 0.28, 0.36), cfRot(-1.05, 2.85, -1.18, 0, 180, 0), goldNeon)
	addWedge(ctx, "RightClaw", Vector3.new(0.28, 0.28, 0.36), cfRot(1.05, 2.85, -1.18, 0, 180, 0), goldNeon)
	addWedge(ctx, "TailFinLeft", Vector3.new(0.22, 1.15, 1.35), cfRot(-0.76, 3.95, 6.25, 0, -28, 65), crimson)
	addWedge(ctx, "TailFinRight", Vector3.new(0.22, 1.15, 1.35), cfRot(0.76, 3.95, 6.25, 0, 28, -65), crimson)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 11: MEWTWO (Legendary, 33 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Mewtwo = function(ctx: BuilderContext)
	local silver = Color3.fromRGB(226, 232, 240)
	local purple = Color3.fromRGB(147, 51, 234)
	local eyeNeon = Color3.fromRGB(168, 85, 247)
	local dark = Color3.fromRGB(30, 41, 59)

	-- Sculpted Chest Armor, Slender Waist & Purple Lower Abdomen
	addTorsoMesh(ctx, "TorsoChest", Vector3.new(1.52, 1.35, 1.05), cfPos(0, 3.45, -0.05), silver)
	addCapsule(ctx, "TorsoWaist", Vector3.new(0.92, 1.15, 0.85), cfPos(0, 2.55, 0.02), silver)
	addEllipsoid(ctx, "PurpleBelly", Vector3.new(1.48, 1.38, 1.42), cfPos(0, 1.92, 0.12), purple)

	-- Feline Head, Blunt Ears, Arched Neck Tube & Glowing Psychic Eyes
	addEllipsoid(ctx, "Head", Vector3.new(1.22, 1.15, 1.38), cfPos(0, 4.72, -0.25), silver)
	addCapsule(ctx, "Muzzle", Vector3.new(0.72, 0.72, 0.52), cfRot(0, 4.52, -0.82, 84, 0, 0), silver)
	addCapsule(ctx, "LeftEar", Vector3.new(0.34, 0.68, 0.36), cfRot(-0.46, 5.45, -0.15, 0, 0, 12), silver)
	addCapsule(ctx, "RightEar", Vector3.new(0.34, 0.68, 0.36), cfRot(0.46, 5.45, -0.15, 0, 0, -12), silver)
	addCapsule(ctx, "NeckTube", Vector3.new(0.34, 1.25, 0.36), cfRot(0, 4.25, 0.64, -18, 0, 0), silver)
	addSculptedEyes(ctx, 0.36, 4.76, -0.90, Vector3.new(0.26, 0.20, 0.18), dark, eyeNeon, Enum.Material.Neon, 18, -14)

	-- Slender Articulated Arms & Psychic Orb Hands
	addEllipsoid(ctx, "LeftShoulder", Vector3.new(0.56, 0.56, 0.56), cfPos(-0.88, 3.72, -0.08), silver)
	addEllipsoid(ctx, "RightShoulder", Vector3.new(0.56, 0.56, 0.56), cfPos(0.88, 3.72, -0.08), silver)
	addCapsule(ctx, "LeftUpperArm", Vector3.new(0.34, 1.05, 0.34), cfRot(-1.05, 3.15, -0.22, -16, 0, 16), silver)
	addCapsule(ctx, "RightUpperArm", Vector3.new(0.34, 1.05, 0.34), cfRot(1.05, 3.15, -0.22, -16, 0, -16), silver)
	addCapsule(ctx, "LeftForearm", Vector3.new(0.32, 0.92, 0.32), cfRot(-1.26, 2.42, -0.52, -32, 0, 12), silver)
	addCapsule(ctx, "RightForearm", Vector3.new(0.32, 0.92, 0.32), cfRot(1.26, 2.42, -0.52, -32, 0, -12), silver)
	addEllipsoid(ctx, "LeftHand", Vector3.new(0.52, 0.52, 0.52), cfPos(-1.38, 1.98, -0.78), silver)
	addEllipsoid(ctx, "RightHand", Vector3.new(0.52, 0.52, 0.52), cfPos(1.38, 1.98, -0.78), silver)

	-- Sculpted Digitigrade Thighs, Shins & Feet
	addEllipsoid(ctx, "LeftThigh", Vector3.new(0.92, 1.38, 1.05), cfPos(-0.68, 1.55, -0.04), silver)
	addEllipsoid(ctx, "RightThigh", Vector3.new(0.92, 1.38, 1.05), cfPos(0.68, 1.55, -0.04), silver)
	addCapsule(ctx, "LeftLeg", Vector3.new(0.44, 1.12, 0.48), cfPos(-0.66, 0.62, -0.14), silver)
	addCapsule(ctx, "RightLeg", Vector3.new(0.44, 1.12, 0.48), cfPos(0.66, 0.62, -0.14), silver)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.52, 0.34, 0.98), cfPos(-0.66, 0.18, -0.38), silver)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.52, 0.34, 0.98), cfPos(0.66, 0.18, -0.38), silver)

	-- 5-Segment Sweeping Purple Psychic Tail
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.65, 0.72),
		Vector3.new(0, 1.35, 1.78),
		Vector3.new(0, 1.78, 2.95),
		Vector3.new(0, 2.65, 3.85),
		Vector3.new(0, 3.65, 4.25),
		Vector3.new(0, 4.35, 3.95),
	}, 0.42, 0.24, purple)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 12: ARCEUS (Mythical, 36 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Arceus = function(ctx: BuilderContext)
	local white = Color3.fromRGB(255, 255, 255)
	local slate = Color3.fromRGB(30, 41, 59)
	local goldNeon = Color3.fromRGB(250, 204, 21)
	local emeraldNeon = Color3.fromRGB(34, 197, 94)

	-- Regal Equine Divine Silhouette
	addEllipsoid(ctx, "TorsoChest", Vector3.new(1.75, 1.65, 1.85), cfPos(0, 2.75, -0.58), white)
	addEllipsoid(ctx, "TorsoRear", Vector3.new(1.62, 1.52, 1.78), cfPos(0, 2.68, 0.85), white)
	addEllipsoid(ctx, "Underbelly", Vector3.new(1.38, 0.78, 2.45), cfPos(0, 2.12, 0.12), slate)
	addCapsule(ctx, "Neck", Vector3.new(0.88, 2.1, 0.95), cfRot(0, 4.05, -1.18, 16, 0, 0), white)
	addEllipsoid(ctx, "Head", Vector3.new(0.98, 1.02, 1.62), cfPos(0, 5.12, -1.58), white)
	addWedge(ctx, "HeadCrest", Vector3.new(0.42, 1.15, 2.15), cfRot(0, 5.88, -0.72, 20, 0, 0), white)
	addSculptedEyes(ctx, 0.44, 5.15, -2.02, Vector3.new(0.22, 0.20, 0.26), slate, emeraldNeon, Enum.Material.Neon, 22, -10)

	-- Ornate Golden Neon Wheel with 4 Emerald Gems (10 parts)
	addCapsule(ctx, "WheelArcTop", Vector3.new(0.32, 3.15, 0.32), cfRot(0, 4.25, 0.15, 0, 0, 90), goldNeon, Enum.Material.Neon)
	addCapsule(ctx, "WheelArcBottom", Vector3.new(0.32, 3.15, 0.32), cfRot(0, 1.25, 0.15, 0, 0, 90), goldNeon, Enum.Material.Neon)
	addCapsule(ctx, "WheelArcLeft", Vector3.new(0.32, 3.25, 0.32), cfPos(-1.52, 2.75, 0.15), goldNeon, Enum.Material.Neon)
	addCapsule(ctx, "WheelArcRight", Vector3.new(0.32, 3.25, 0.32), cfPos(1.52, 2.75, 0.15), goldNeon, Enum.Material.Neon)
	addWedge(ctx, "WheelSpokeLeft", Vector3.new(0.28, 0.78, 0.78), cfRot(-2.05, 2.75, 0.15, 0, -90, 0), goldNeon, Enum.Material.Neon)
	addWedge(ctx, "WheelSpokeRight", Vector3.new(0.28, 0.78, 0.78), cfRot(2.05, 2.75, 0.15, 0, 90, 0), goldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "WheelGemLeft", Vector3.new(0.42, 0.42, 0.42), cfPos(-1.52, 2.75, 0.15), emeraldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "WheelGemRight", Vector3.new(0.42, 0.42, 0.42), cfPos(1.52, 2.75, 0.15), emeraldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "WheelGemTop", Vector3.new(0.38, 0.38, 0.38), cfPos(0, 4.25, 0.15), emeraldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "WheelGemBottom", Vector3.new(0.38, 0.38, 0.38), cfPos(0, 1.25, 0.15), emeraldNeon, Enum.Material.Neon)

	-- Four Articulated Equine Legs & Golden Hooves + Flowing Tail Plume
	addCapsule(ctx, "FrontLeftUpper", Vector3.new(0.46, 1.25, 0.50), cfPos(-0.62, 1.65, -0.95), white)
	addCapsule(ctx, "FrontRightUpper", Vector3.new(0.46, 1.25, 0.50), cfPos(0.62, 1.65, -0.95), white)
	addCapsule(ctx, "BackLeftUpper", Vector3.new(0.52, 1.25, 0.56), cfPos(-0.62, 1.65, 1.15), white)
	addCapsule(ctx, "BackRightUpper", Vector3.new(0.52, 1.25, 0.56), cfPos(0.62, 1.65, 1.15), white)
	addCapsule(ctx, "FrontLeftLower", Vector3.new(0.36, 1.05, 0.40), cfPos(-0.62, 0.72, -0.98), white)
	addCapsule(ctx, "FrontRightLower", Vector3.new(0.36, 1.05, 0.40), cfPos(0.62, 0.72, -0.98), white)
	addCapsule(ctx, "BackLeftLower", Vector3.new(0.38, 1.05, 0.42), cfPos(-0.62, 0.72, 1.15), white)
	addCapsule(ctx, "BackRightLower", Vector3.new(0.38, 1.05, 0.42), cfPos(0.62, 0.72, 1.15), white)
	addEllipsoid(ctx, "HoofFL", Vector3.new(0.42, 0.28, 0.48), cfPos(-0.62, 0.16, -1.02), goldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "HoofFR", Vector3.new(0.42, 0.28, 0.48), cfPos(0.62, 0.16, -1.02), goldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "HoofBL", Vector3.new(0.44, 0.28, 0.50), cfPos(-0.62, 0.16, 1.15), goldNeon, Enum.Material.Neon)
	addEllipsoid(ctx, "HoofBR", Vector3.new(0.44, 0.28, 0.50), cfPos(0.62, 0.16, 1.15), goldNeon, Enum.Material.Neon)
	addWedge(ctx, "TailBase", Vector3.new(0.68, 1.05, 1.65), cfRot(0, 2.95, 2.15, 20, 0, 0), white)
	addWedge(ctx, "Tail", Vector3.new(0.48, 0.85, 1.55), cfRot(0, 3.25, 3.15, 10, 0, 0), white)
end

-- ----------------------------------------------------------------------------
-- HATCHABLE 13: MEW (Mythical, 26 parts)
-- ----------------------------------------------------------------------------
POKEMON_BUILDERS.Mew = function(ctx: BuilderContext)
	local pink = Color3.fromRGB(244, 114, 182)
	local lightPink = Color3.fromRGB(251, 182, 206)
	local eyeBlue = Color3.fromRGB(56, 189, 248)
	local darkBlue = Color3.fromRGB(29, 78, 216)

	-- Floating Feline Posture (gracefully elevated)
	addEllipsoid(ctx, "Torso", Vector3.new(1.08, 1.42, 0.98), cfRot(0, 2.18, 0, 14, 0, 0), pink)
	addEllipsoid(ctx, "Pelvis", Vector3.new(1.12, 0.88, 1.02), cfPos(0, 1.58, 0.08), pink)
	addEllipsoid(ctx, "Head", Vector3.new(1.42, 1.28, 1.32), cfPos(0, 3.32, -0.18), pink)
	addEllipsoid(ctx, "Muzzle", Vector3.new(0.68, 0.42, 0.45), cfPos(0, 3.08, -0.74), lightPink)
	addWedge(ctx, "LeftEar", Vector3.new(0.36, 0.65, 0.46), cfRot(-0.56, 4.05, -0.15, 0, 0, 24), pink)
	addWedge(ctx, "RightEar", Vector3.new(0.36, 0.65, 0.46), cfRot(0.56, 4.05, -0.15, 0, 0, -24), pink)

	-- Large Luminous Sky-Blue Neon Eyes (6 parts)
	addSculptedEyes(ctx, 0.36, 3.35, -0.78, Vector3.new(0.34, 0.44, 0.18), darkBlue, eyeBlue, Enum.Material.Neon, 14, 0)

	-- Tucked Tiny Arms & Oversized Floating Hind Feet
	addCapsule(ctx, "LeftArm", Vector3.new(0.24, 0.56, 0.26), cfRot(-0.56, 2.38, -0.46, -38, 0, 20), pink)
	addCapsule(ctx, "RightArm", Vector3.new(0.24, 0.56, 0.26), cfRot(0.56, 2.38, -0.46, -38, 0, -20), pink)
	addEllipsoid(ctx, "LeftPaw", Vector3.new(0.26, 0.22, 0.28), cfPos(-0.46, 2.15, -0.68), lightPink)
	addEllipsoid(ctx, "RightPaw", Vector3.new(0.26, 0.22, 0.28), cfPos(0.46, 2.15, -0.68), lightPink)
	addEllipsoid(ctx, "LeftThigh", Vector3.new(0.56, 0.76, 0.68), cfRot(-0.48, 1.48, -0.02, 16, 0, 12), pink)
	addEllipsoid(ctx, "RightThigh", Vector3.new(0.56, 0.76, 0.68), cfRot(0.48, 1.48, -0.02, 16, 0, -12), pink)
	addEllipsoid(ctx, "LeftFoot", Vector3.new(0.44, 0.36, 0.98), cfRot(-0.54, 1.05, -0.38, -18, 0, 0), lightPink)
	addEllipsoid(ctx, "RightFoot", Vector3.new(0.44, 0.36, 0.98), cfRot(0.54, 1.05, -0.38, -18, 0, 0), lightPink)

	-- Long Ribbon-Like S-Curved Tail (5 tapered segments + rounded tip)
	addOrganicChain(ctx, "Tail", {
		Vector3.new(0, 1.55, 0.52),
		Vector3.new(0.18, 1.48, 1.38),
		Vector3.new(0.52, 2.18, 1.88),
		Vector3.new(0.78, 3.12, 1.98),
		Vector3.new(0.75, 3.92, 1.48),
		Vector3.new(0.58, 4.25, 0.85),
	}, 0.10, 0.08, pink)
	addEllipsoid(ctx, "TailTipBulb", Vector3.new(0.44, 0.38, 0.68), cfPos(0.56, 4.28, 0.68), lightPink)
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
-- 3. UPGRADED LOBBY & STAGE PROPS BUILDER
-- ============================================================================

local function buildTreadmill(ctx: BuilderContext, level: number)
	local clampedLevel = math.clamp(math.floor(level), 1, 5)
	local neonColor = TREADMILL_COLORS[clampedLevel] or TREADMILL_COLORS[1]
	local frameDark = Color3.fromRGB(30, 41, 59)
	local frameMid = Color3.fromRGB(71, 85, 105)
	local beltColor = Color3.fromRGB(15, 23, 42)
	local treadColor = Color3.fromRGB(51, 65, 85)

	ctx.Root.Size = Vector3.new(4.4, 3.9, 7.6)

	-- Sloped Metal Deck + Curved Aerodynamic Motor Hood
	addArchBlock(ctx, "DeckBase", Vector3.new(4.2, 0.52, 7.1), cfRot(0, 0.54, 0.05, -4, 0, 0), frameDark, Enum.Material.Metal)
	addArchBlock(ctx, "DeckUnderglow", Vector3.new(3.8, 0.14, 6.5), cfPos(0, 0.18, 0.1), neonColor, Enum.Material.Neon)
	addCapsule(ctx, "CurvedMotorHood", Vector3.new(1.15, 4.25, 1.55), cfRot(0, 0.72, -2.95, 0, 0, 90), frameMid, Enum.Material.Metal)
	addWedge(ctx, "HoodFenderLeft", Vector3.new(0.45, 0.65, 1.35), cfRot(-1.95, 0.65, -3.15, 0, 180, 0), frameDark, Enum.Material.Metal)
	addWedge(ctx, "HoodFenderRight", Vector3.new(0.45, 0.65, 1.35), cfRot(1.95, 0.65, -3.15, 0, 180, 0), frameDark, Enum.Material.Metal)
	addCapsule(ctx, "RearRollerCap", Vector3.new(0.46, 4.22, 0.46), cfRot(0, 0.30, 3.55, 0, 0, 90), frameMid, Enum.Material.Metal)

	-- Grooved Running Belt + 7 Tread Slats
	addArchBlock(ctx, "RunningBelt", Vector3.new(3.18, 0.16, 5.85), cfRot(0, 0.82, 0.48, -4, 0, 0), beltColor, Enum.Material.Slate)
	for i = -3, 3 do
		local zOff = 0.48 + (i * 0.78)
		local yOff = 0.91 - (i * 0.055)
		addArchBlock(ctx, "BeltGroove_" .. tostring(i + 4), Vector3.new(2.98, 0.05, 0.16), cfRot(0, yOff, zOff, -4, 0, 0), treadColor)
	end

	-- Glowing Neon Side Rails (Color-coded by Treadmill Level 1-5)
	addCapsule(ctx, "LeftNeonRail", Vector3.new(0.28, 6.25, 0.28), cfRot(-1.92, 0.88, 0.28, 86, 0, 0), neonColor, Enum.Material.Neon)
	addCapsule(ctx, "RightNeonRail", Vector3.new(0.28, 6.25, 0.28), cfRot(1.92, 0.88, 0.28, 86, 0, 0), neonColor, Enum.Material.Neon)

	-- Twin Curved Steel Uprights & Grip Handlebars
	addCapsule(ctx, "LeftUpright", Vector3.new(0.32, 3.25, 0.34), cfRot(-1.82, 2.28, -2.65, 14, 0, 0), frameMid, Enum.Material.Metal)
	addCapsule(ctx, "RightUpright", Vector3.new(0.32, 3.25, 0.34), cfRot(1.82, 2.28, -2.65, 14, 0, 0), frameMid, Enum.Material.Metal)
	addCapsule(ctx, "LeftHandle", Vector3.new(0.26, 1.65, 0.26), cfRot(-1.82, 3.38, -1.72, 80, 0, 0), frameDark, Enum.Material.Metal)
	addCapsule(ctx, "RightHandle", Vector3.new(0.26, 1.65, 0.26), cfRot(1.82, 3.38, -1.72, 80, 0, 0), frameDark, Enum.Material.Metal)

	-- Angled Touchscreen Console with Glass Bezel & Glowing Readout
	addArchBlock(ctx, "ConsoleBody", Vector3.new(4.05, 0.42, 1.55), cfRot(0, 3.82, -2.35, 32, 0, 0), frameDark, Enum.Material.Metal)
	addArchBlock(ctx, "ConsoleGlass", Vector3.new(2.75, 0.08, 1.02), cfRot(0, 4.02, -2.22, 32, 0, 0), Color3.fromRGB(186, 230, 253), Enum.Material.Glass, 0.35)
	addArchBlock(ctx, "ConsoleScreen", Vector3.new(2.45, 0.10, 0.82), cfRot(0, 3.98, -2.24, 32, 0, 0), neonColor, Enum.Material.Neon)
	addEllipsoid(ctx, "ConsoleBtnStart", Vector3.new(0.34, 0.16, 0.34), cfRot(-1.58, 3.96, -2.18, 32, 0, 0), Color3.fromRGB(34, 197, 94), Enum.Material.Neon)
	addEllipsoid(ctx, "ConsoleBtnStop", Vector3.new(0.34, 0.16, 0.34), cfRot(1.58, 3.96, -2.18, 32, 0, 0), Color3.fromRGB(239, 68, 68), Enum.Material.Neon)
end

local function buildShopStall(ctx: BuilderContext)
	local woodMain = Color3.fromRGB(168, 114, 62)
	local woodDark = Color3.fromRGB(120, 74, 36)
	local woodLight = Color3.fromRGB(214, 165, 108)
	local stripeGold = Color3.fromRGB(250, 204, 21)
	local stripeWhite = Color3.fromRGB(248, 250, 252)

	ctx.Root.Size = Vector3.new(9.2, 8.4, 5.2)

	-- Timber Market Counter Desk & Recessed Wainscoting
	addArchBlock(ctx, "CounterBody", Vector3.new(8.2, 2.75, 3.4), cfPos(0, 1.38, 0), woodMain, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "CounterBaseTrim", Vector3.new(8.6, 0.38, 3.8), cfPos(0, 0.19, 0), woodDark, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "CounterTop", Vector3.new(8.9, 0.38, 4.2), cfPos(0, 2.88, -0.15), woodLight, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "FrontWainscot", Vector3.new(7.4, 1.85, 0.24), cfPos(0, 1.42, -1.72), woodDark, Enum.Material.WoodPlanks)

	-- 4 Vertical Timber Corner Posts + Bracing
	addArchBlock(ctx, "PostFL", Vector3.new(0.50, 7.1, 0.50), cfPos(-3.85, 3.55, -1.45), woodDark, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "PostFR", Vector3.new(0.50, 7.1, 0.50), cfPos(3.85, 3.55, -1.45), woodDark, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "PostBL", Vector3.new(0.50, 7.75, 0.50), cfPos(-3.85, 3.88, 1.45), woodDark, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "PostBR", Vector3.new(0.50, 7.75, 0.50), cfPos(3.85, 3.88, 1.45), woodDark, Enum.Material.WoodPlanks)

	-- Overhead Timber Signboard & Warm Lantern Bulbs
	addArchBlock(ctx, "SignBoard", Vector3.new(5.8, 1.42, 0.38), cfPos(0, 8.48, -1.65), woodDark, Enum.Material.WoodPlanks)
	addArchBlock(ctx, "SignInnerPlate", Vector3.new(5.2, 1.0, 0.20), cfPos(0, 8.48, -1.82), woodLight)
	addEllipsoid(ctx, "LanternLeft", Vector3.new(0.42, 0.42, 0.42), cfPos(-3.5, 6.2, -1.78), Color3.fromRGB(254, 240, 138), Enum.Material.Neon)
	addEllipsoid(ctx, "LanternRight", Vector3.new(0.42, 0.42, 0.42), cfPos(3.5, 6.2, -1.78), Color3.fromRGB(254, 240, 138), Enum.Material.Neon)

	-- Scalloped Yellow & White Striped Sloped Awning Roof
	local stripeCount = 6
	local totalWidth = 9.0
	local stripeW = totalWidth / stripeCount
	for i = 1, stripeCount do
		local xOff = -totalWidth * 0.5 + stripeW * (i - 0.5)
		local col = if i % 2 == 1 then stripeGold else stripeWhite
		addArchBlock(ctx, "AwningStripe_" .. tostring(i), Vector3.new(stripeW - 0.03, 0.28, 4.95), cfRot(xOff, 7.38, -0.15, -14, 0, 0), col)
		addEllipsoid(ctx, "AwningScallop_" .. tostring(i), Vector3.new(stripeW - 0.04, 0.92, 0.26), cfPos(xOff, 6.42, -2.52), col)
	end

	-- Rich Counter Display Goods: Crate, Glass Potion Jar & Glowing Relic Orb
	addArchBlock(ctx, "DisplayCrate", Vector3.new(1.35, 0.78, 0.95), cfPos(-2.65, 3.45, -0.45), woodDark, Enum.Material.WoodPlanks)
	addCapsule(ctx, "PotionJarGlass", Vector3.new(0.75, 1.15, 0.75), cfPos(0, 3.62, -0.52), Color3.fromRGB(186, 230, 253), Enum.Material.Glass, 0.45)
	addCapsule(ctx, "PotionLiquid", Vector3.new(0.56, 0.72, 0.56), cfPos(0, 3.48, -0.52), Color3.fromRGB(56, 189, 248), Enum.Material.Neon)
	addEllipsoid(ctx, "DisplayOrb", Vector3.new(0.88, 0.88, 0.88), cfPos(2.55, 3.55, -0.45), Color3.fromRGB(250, 204, 21), Enum.Material.Neon)
end

local function buildFusionMachine(ctx: BuilderContext)
	local metalDark = Color3.fromRGB(30, 41, 59)
	local metalMid = Color3.fromRGB(100, 116, 139)
	local metalLight = Color3.fromRGB(203, 213, 225)
	local neonPurple = Color3.fromRGB(168, 85, 247)
	local neonCyan = Color3.fromRGB(56, 189, 248)
	local glassCyan = Color3.fromRGB(186, 230, 253)

	ctx.Root.Size = Vector3.new(6.8, 9.6, 6.8)
	local upright = CFrame.Angles(0, 0, math.rad(90))

	-- Beveled Sci-Fi Base Pedestal with Recessed Glowing Core Vents
	addArchBlock(ctx, "BaseFoot", Vector3.new(6.6, 0.78, 6.6), cfPos(0, 0.39, 0), metalDark, Enum.Material.Slate)
	addArchBlock(ctx, "BaseBody", Vector3.new(5.6, 1.92, 5.6), cfPos(0, 1.72, 0), metalLight, Enum.Material.Metal)
	addArchBlock(ctx, "BaseVentLeft", Vector3.new(0.18, 0.62, 3.2), cfPos(-2.82, 1.72, 0), neonCyan, Enum.Material.Neon)
	addArchBlock(ctx, "BaseVentRight", Vector3.new(0.18, 0.62, 3.2), cfPos(2.82, 1.72, 0), neonCyan, Enum.Material.Neon)
	addCylinder(ctx, "ChamberPlinth", Vector3.new(0.48, 4.8, 4.8), CFrame.new(0, 2.88, 0) * upright, metalDark, Enum.Material.Metal)

	-- Angled Control Console & Holographic Screen
	addArchBlock(ctx, "ControlPanel", Vector3.new(2.9, 1.38, 0.68), cfRot(0, 1.68, -2.98, 22, 0, 0), metalDark, Enum.Material.Metal)
	addArchBlock(ctx, "ControlScreen", Vector3.new(1.55, 0.62, 0.14), cfRot(-0.42, 1.78, -3.32, 22, 0, 0), neonCyan, Enum.Material.Neon)
	addEllipsoid(ctx, "ButtonPurple", Vector3.new(0.38, 0.34, 0.22), cfRot(0.78, 1.85, -3.28, 22, 0, 0), neonPurple, Enum.Material.Neon)
	addEllipsoid(ctx, "ButtonGreen", Vector3.new(0.38, 0.34, 0.22), cfRot(0.78, 1.44, -3.14, 22, 0, 0), Color3.fromRGB(34, 197, 94), Enum.Material.Neon)

	-- Translucent Glass Containment Chamber & 4 Tapered Struts
	addCylinder(ctx, "GlassChamber", Vector3.new(4.35, 4.15, 4.15), CFrame.new(0, 5.25, 0) * upright, glassCyan, Enum.Material.Glass, 0.55)
	addCapsule(ctx, "StrutFL", Vector3.new(0.44, 4.7, 0.44), cfPos(-1.98, 5.25, -1.98), metalMid, Enum.Material.Metal)
	addCapsule(ctx, "StrutFR", Vector3.new(0.44, 4.7, 0.44), cfPos(1.98, 5.25, -1.98), metalMid, Enum.Material.Metal)
	addCapsule(ctx, "StrutBL", Vector3.new(0.44, 4.7, 0.44), cfPos(-1.98, 5.25, 1.98), metalMid, Enum.Material.Metal)
	addCapsule(ctx, "StrutBR", Vector3.new(0.44, 4.7, 0.44), cfPos(1.98, 5.25, 1.98), metalMid, Enum.Material.Metal)

	-- Floating Neon Core + Dual Tilted Orbital Rings
	addEllipsoid(ctx, "FusionCoreInner", Vector3.new(1.25, 1.25, 1.25), cfPos(0, 5.25, 0), Color3.fromRGB(255, 255, 255), Enum.Material.Neon)
	addEllipsoid(ctx, "FusionCoreOuter", Vector3.new(1.85, 1.85, 1.85), cfPos(0, 5.25, 0), neonPurple, Enum.Material.Glass, 0.35)
	addCylinder(ctx, "CoreRingInner", Vector3.new(0.18, 2.85, 2.85), CFrame.new(0, 5.25, 0) * CFrame.Angles(math.rad(28), math.rad(15), math.rad(90)), neonCyan, Enum.Material.Neon)
	addCylinder(ctx, "CoreRingOuter", Vector3.new(0.16, 3.35, 3.35), CFrame.new(0, 5.25, 0) * CFrame.Angles(math.rad(-28), math.rad(-15), math.rad(90)), neonPurple, Enum.Material.Neon)

	-- Crowned Sci-Fi Dome & Plasma Emitter Coils
	addArchBlock(ctx, "TopCap", Vector3.new(5.45, 1.05, 5.45), cfPos(0, 7.9, 0), metalLight, Enum.Material.Metal)
	addArchBlock(ctx, "TopNeonTrim", Vector3.new(5.68, 0.30, 5.68), cfPos(0, 7.9, 0), neonPurple, Enum.Material.Neon)
	addEllipsoid(ctx, "CrownDome", Vector3.new(3.35, 1.75, 3.35), cfPos(0, 8.75, 0), metalDark, Enum.Material.Metal)
	addCapsule(ctx, "EmitterLeft", Vector3.new(0.62, 1.25, 0.62), cfRot(-3.0, 7.9, 0, 0, 0, 90), neonCyan, Enum.Material.Neon)
	addCapsule(ctx, "EmitterRight", Vector3.new(0.62, 1.25, 0.62), cfRot(3.0, 7.9, 0, 0, 0, 90), neonCyan, Enum.Material.Neon)
end

local function buildStageArch(ctx: BuilderContext, themeKey: string)
	local theme = ARCH_THEMES[themeKey] or ARCH_THEMES.meadow
	ctx.Root.Size = Vector3.new(20, 15.5, 4)

	-- Twin Stepped Gateway Pillars
	addArchBlock(ctx, "LeftBase", Vector3.new(3.6, 1.5, 3.6), cfPos(-8.5, 0.75, 0), theme.BaseColor, Enum.Material.Slate)
	addArchBlock(ctx, "RightBase", Vector3.new(3.6, 1.5, 3.6), cfPos(8.5, 0.75, 0), theme.BaseColor, Enum.Material.Slate)
	addArchBlock(ctx, "LeftPillar", Vector3.new(2.55, 10.6, 2.55), cfPos(-8.5, 6.75, 0), theme.PillarMain, theme.Material)
	addArchBlock(ctx, "RightPillar", Vector3.new(2.55, 10.6, 2.55), cfPos(8.5, 6.75, 0), theme.PillarMain, theme.Material)
	addArchBlock(ctx, "LeftCapital", Vector3.new(3.4, 1.15, 3.4), cfPos(-8.5, 12.25, 0), theme.PillarTrim, theme.Material)
	addArchBlock(ctx, "RightCapital", Vector3.new(3.4, 1.15, 3.4), cfPos(8.5, 12.25, 0), theme.PillarTrim, theme.Material)

	-- Overhead Archway Span & Glowing Neon Underside
	addArchBlock(ctx, "ArchBeamTop", Vector3.new(20.8, 1.85, 3.1), cfPos(0, 13.6, 0), theme.PillarMain, theme.Material)
	addArchBlock(ctx, "ArchNeonUnderside", Vector3.new(14.8, 0.36, 1.25), cfPos(0, 12.56, 0), theme.AccentNeon, Enum.Material.Neon)
	addWedge(ctx, "ArchBracketLeft", Vector3.new(2.3, 2.5, 2.5), cfRot(-6.15, 11.45, 0, 180, -90, 0), theme.PillarTrim, theme.Material)
	addWedge(ctx, "ArchBracketRight", Vector3.new(2.3, 2.5, 2.5), cfRot(6.15, 11.45, 0, 180, 90, 0), theme.PillarTrim, theme.Material)

	-- Overhead Stage Signboard Header
	addArchBlock(ctx, "HeaderBoardFrame", Vector3.new(11.6, 3.2, 0.78), cfPos(0, 16.1, 0), theme.PillarTrim, theme.Material)
	addArchBlock(ctx, "HeaderBoard", Vector3.new(10.8, 2.52, 0.88), cfPos(0, 16.1, 0), theme.SignColor)

	-- Biome-Specific Rich Sculptural Details
	if theme.Key == "Meadow" then
		addEllipsoid(ctx, "LeftBush", Vector3.new(3.2, 2.1, 3.2), cfPos(-10.2, 1.4, 0), Color3.fromRGB(34, 197, 94))
		addEllipsoid(ctx, "RightBush", Vector3.new(3.2, 2.1, 3.2), cfPos(10.2, 1.4, 0), Color3.fromRGB(34, 197, 94))
		addArchBlock(ctx, "LeftVineGlow", Vector3.new(2.75, 0.42, 2.75), cfPos(-8.5, 4.8, 0), theme.AccentNeon, Enum.Material.Neon)
		addArchBlock(ctx, "RightVineGlow", Vector3.new(2.75, 0.42, 2.75), cfPos(8.5, 4.8, 0), theme.AccentNeon, Enum.Material.Neon)
		addEllipsoid(ctx, "MeadowCrownLeft", Vector3.new(4.2, 1.35, 3.5), cfPos(-7.6, 14.7, 0), Color3.fromRGB(34, 197, 94))
		addEllipsoid(ctx, "MeadowCrownRight", Vector3.new(4.2, 1.35, 3.5), cfPos(7.6, 14.7, 0), Color3.fromRGB(34, 197, 94))
	elseif theme.Key == "Glacier" then
		addWedge(ctx, "IceSpikeLeft", Vector3.new(1.6, 3.8, 1.9), cfRot(-8.8, 14.5, 0, 0, -90, 14), theme.PillarTrim, Enum.Material.Glass, 0.25)
		addWedge(ctx, "IceSpikeRight", Vector3.new(1.6, 3.8, 1.9), cfRot(8.8, 14.5, 0, 0, 90, -14), theme.PillarTrim, Enum.Material.Glass, 0.25)
		addArchBlock(ctx, "FrostRuneLeft", Vector3.new(0.48, 5.6, 2.74), cfPos(-8.5, 6.7, 0), theme.AccentNeon, Enum.Material.Neon)
		addArchBlock(ctx, "FrostRuneRight", Vector3.new(0.48, 5.6, 2.74), cfPos(8.5, 6.7, 0), theme.AccentNeon, Enum.Material.Neon)
	elseif theme.Key == "Magma" then
		addArchBlock(ctx, "LavaVeinLeft", Vector3.new(0.54, 8.8, 2.72), cfPos(-8.5, 6.7, 0), theme.AccentNeon, Enum.Material.Neon)
		addArchBlock(ctx, "LavaVeinRight", Vector3.new(0.54, 8.8, 2.72), cfPos(8.5, 6.7, 0), theme.AccentNeon, Enum.Material.Neon)
		addWedge(ctx, "MagmaHornLeft", Vector3.new(1.65, 3.8, 1.95), cfRot(-9.3, 14.8, 0, 0, -90, 18), theme.PillarMain, Enum.Material.Slate)
		addWedge(ctx, "MagmaHornRight", Vector3.new(1.65, 3.8, 1.95), cfRot(9.3, 14.8, 0, 0, 90, -18), theme.PillarMain, Enum.Material.Slate)
		addEllipsoid(ctx, "MagmaKeystone", Vector3.new(1.6, 1.2, 1.6), cfPos(0, 13.6, -1.3), Color3.fromRGB(253, 224, 71), Enum.Material.Neon)
	elseif theme.Key == "GoldenRuins" then
		addArchBlock(ctx, "RuinGlyphLeft", Vector3.new(0.65, 7.4, 2.74), cfPos(-8.5, 6.7, 0), theme.AccentNeon, Enum.Material.Neon)
		addArchBlock(ctx, "RuinGlyphRight", Vector3.new(0.65, 7.4, 2.74), cfPos(8.5, 6.7, 0), theme.AccentNeon, Enum.Material.Neon)
		addWedge(ctx, "PedimentLeft", Vector3.new(3.2, 2.2, 5.6), cfRot(-8.2, 15.3, 0, 0, -90, 0), theme.PillarMain, Enum.Material.Sandstone)
		addWedge(ctx, "PedimentRight", Vector3.new(3.2, 2.2, 5.6), cfRot(8.2, 15.3, 0, 0, 90, 0), theme.PillarMain, Enum.Material.Sandstone)
		addEllipsoid(ctx, "SunCrestOrb", Vector3.new(1.5, 1.5, 0.8), cfPos(0, 18.2, 0), theme.AccentNeon, Enum.Material.Neon)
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
		buildShopStall(ctx)
	end

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model
end

-- ============================================================================
-- 4. SCENIC ENVIRONMENT BUILDERS
-- ============================================================================

function ModelBuilder.BuildCrystalCluster(color: Color3, pos: Vector3, scale: number, parent: Instance): Model
	local ctx = createContext("CrystalCluster", "Core", pos, scale)
	local rockColor = Color3.fromRGB(71, 85, 105)
	local darkRock = Color3.fromRGB(51, 65, 85)
	local paleTint = color:Lerp(Color3.fromRGB(255, 255, 255), 0.35)

	ctx.Root.Size = Vector3.new(4.5, 5.5, 4.5) * ctx.Scale

	-- Organic Rocky Mound Base
	addEllipsoid(ctx, "RockBaseMain", Vector3.new(4.4, 1.35, 4.2), cfPos(0, 0.45, 0), rockColor, Enum.Material.Slate)
	addEllipsoid(ctx, "RockBaseSideA", Vector3.new(2.2, 1.05, 2.0), cfPos(-1.35, 0.38, 0.95), darkRock, Enum.Material.Slate)
	addEllipsoid(ctx, "RockBaseSideB", Vector3.new(2.0, 0.95, 2.1), cfPos(1.25, 0.35, -0.85), darkRock, Enum.Material.Slate)

	-- Inner Glowing Neon Core Crystal
	addCapsule(ctx, "CoreCrystalGlow", Vector3.new(0.85, 3.6, 0.85), cfRot(0, 2.2, 0, 4, 0, -4), paleTint, Enum.Material.Neon)

	-- Faceted Translucent Crystal Spires Erupting Outward (Ice + Glass Contrast)
	addWedge(ctx, "SpireCenterA", Vector3.new(1.35, 4.85, 1.35), cfRot(-0.12, 2.75, -0.10, 4, 20, -4), color, Enum.Material.Glass, 0.25)
	addWedge(ctx, "SpireCenterB", Vector3.new(1.35, 4.85, 1.35), cfRot(0.12, 2.75, 0.10, -4, 200, 4), color, Enum.Material.Ice, 0.15)
	addWedge(ctx, "SpireLeft", Vector3.new(1.05, 3.55, 1.05), cfRot(-1.18, 2.05, 0.25, 12, -35, 26), color, Enum.Material.Glass, 0.22)
	addWedge(ctx, "SpireRight", Vector3.new(1.12, 3.85, 1.12), cfRot(1.15, 2.15, -0.35, -14, 42, -24), color, Enum.Material.Ice, 0.12)
	addWedge(ctx, "SpireFront", Vector3.new(0.92, 2.75, 0.92), cfRot(0.15, 1.65, -1.25, -28, 12, -8), paleTint, Enum.Material.Neon)
	addWedge(ctx, "SpireBack", Vector3.new(0.98, 3.15, 0.98), cfRot(-0.25, 1.85, 1.18, 26, 175, 10), color, Enum.Material.Glass, 0.28)
	addCornerWedge(ctx, "ShardAccent1", Vector3.new(0.85, 1.95, 0.85), cfRot(-1.45, 1.25, -0.85, -12, 30, 32), paleTint, Enum.Material.Neon)
	addCornerWedge(ctx, "ShardAccent2", Vector3.new(0.85, 1.85, 0.85), cfRot(1.35, 1.18, 0.95, 16, -40, -30), color, Enum.Material.Ice)

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model
end

function ModelBuilder.BuildLavaGeyser(pos: Vector3, scale: number, parent: Instance): Model
	local ctx = createContext("LavaGeyser", "Core", pos, scale)
	local basalt = Color3.fromRGB(41, 37, 36)
	local obsidian = Color3.fromRGB(28, 25, 23)
	local magmaOrange = Color3.fromRGB(249, 115, 22)
	local magmaHot = Color3.fromRGB(254, 240, 138)

	ctx.Root.Size = Vector3.new(6.2, 8.2, 6.2) * ctx.Scale

	-- Craggy Basalt Volcanic Vent Mound
	addEllipsoid(ctx, "CraterBase", Vector3.new(6.2, 2.2, 6.2), cfPos(0, 0.85, 0), obsidian, Enum.Material.Slate)
	for i = 1, 6 do
		local angle = math.rad((i - 1) * 60)
		local rx = math.cos(angle) * 2.05
		local rz = math.sin(angle) * 2.05
		addWedge(ctx, "VentWall_" .. tostring(i), Vector3.new(2.05, 2.65, 2.15), CFrame.new(rx, 1.65, rz) * CFrame.Angles(0, -angle + math.rad(90), 0), basalt, Enum.Material.Slate)
	end

	-- Glowing Molten Lava Crater Pool & Outer Fissures
	addEllipsoid(ctx, "MagmaPool", Vector3.new(3.15, 0.85, 3.15), cfPos(0, 2.35, 0), magmaOrange, Enum.Material.Neon)
	addEllipsoid(ctx, "MagmaCoreHot", Vector3.new(1.85, 0.55, 1.85), cfPos(0, 2.62, 0), magmaHot, Enum.Material.Neon)
	addCapsule(ctx, "LavaFissure1", Vector3.new(0.28, 2.45, 0.28), cfRot(-1.75, 1.42, -1.05, -36, 0, 32), magmaOrange, Enum.Material.Neon)
	addCapsule(ctx, "LavaFissure2", Vector3.new(0.28, 2.35, 0.28), cfRot(1.82, 1.38, 0.95, 34, 0, -34), magmaOrange, Enum.Material.Neon)

	-- Dynamic Sculpted Erupting Magma Plume & Airborne Lava Droplets
	addCapsule(ctx, "PlumeLower", Vector3.new(1.45, 3.45, 1.45), cfPos(0, 4.15, 0), magmaOrange, Enum.Material.Neon)
	addCapsule(ctx, "PlumeCore", Vector3.new(0.82, 4.35, 0.82), cfPos(0, 4.65, 0), magmaHot, Enum.Material.Neon)
	addEllipsoid(ctx, "PlumeCrown", Vector3.new(2.45, 1.45, 2.45), cfPos(0, 6.25, 0), magmaOrange, Enum.Material.Neon)
	addEllipsoid(ctx, "LavaDrop1", Vector3.new(0.68, 0.82, 0.68), cfPos(-1.35, 7.15, -0.55), magmaHot, Enum.Material.Neon)
	addEllipsoid(ctx, "LavaDrop2", Vector3.new(0.55, 0.68, 0.55), cfPos(1.45, 6.85, 0.65), magmaOrange, Enum.Material.Neon)
	addEllipsoid(ctx, "LavaDrop3", Vector3.new(0.48, 0.62, 0.48), cfPos(0.25, 7.85, -0.85), magmaHot, Enum.Material.Neon)

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model
end

function ModelBuilder.BuildGoldenTemple(pos: Vector3, scale: number, parent: Instance): Model
	local ctx = createContext("GoldenTemple", "Core", pos, scale)
	local sandstone = Color3.fromRGB(217, 175, 92)
	local sandstoneDark = Color3.fromRGB(161, 112, 42)
	local goldMetal = Color3.fromRGB(234, 179, 8)
	local runeNeon = Color3.fromRGB(254, 240, 138)
	local relicGlass = Color3.fromRGB(253, 224, 71)

	ctx.Root.Size = Vector3.new(12.5, 11.2, 12.5) * ctx.Scale

	-- Stepped Ancient Sandstone Temple Plinth
	addArchBlock(ctx, "PlinthStep1", Vector3.new(12.4, 0.9, 12.4), cfPos(0, 0.45, 0), sandstoneDark, Enum.Material.Sandstone)
	addArchBlock(ctx, "PlinthStep2", Vector3.new(10.6, 0.85, 10.6), cfPos(0, 1.32, 0), sandstone, Enum.Material.Sandstone)
	addArchBlock(ctx, "PlinthGoldTrim", Vector3.new(10.8, 0.22, 10.8), cfPos(0, 1.75, 0), goldMetal, Enum.Material.Metal)

	-- 4 Classical Carved Columns with Capitals & Glowing Rune Strips
	local colOffsets = {
		Vector3.new(-3.8, 0, -3.8),
		Vector3.new(3.8, 0, -3.8),
		Vector3.new(-3.8, 0, 3.8),
		Vector3.new(3.8, 0, 3.8),
	}
	for i, cOff in ipairs(colOffsets) do
		local tag = tostring(i)
		addArchBlock(ctx, "ColBase_" .. tag, Vector3.new(2.0, 0.65, 2.0), cfPos(cOff.X, 2.1, cOff.Z), sandstoneDark, Enum.Material.Sandstone)
		addCapsule(ctx, "ColShaft_" .. tag, Vector3.new(1.45, 6.2, 1.45), cfPos(cOff.X, 5.4, cOff.Z), sandstone, Enum.Material.Sandstone)
		addArchBlock(ctx, "ColCapital_" .. tag, Vector3.new(2.15, 0.72, 2.15), cfPos(cOff.X, 8.65, cOff.Z), goldMetal, Enum.Material.Metal)
		addArchBlock(ctx, "ColRune_" .. tag, Vector3.new(0.28, 4.2, 1.52), cfPos(cOff.X, 5.4, cOff.Z), runeNeon, Enum.Material.Neon)
	end

	-- Classical Entablature & Triangular Temple Pediment
	addArchBlock(ctx, "RoofArchitrave", Vector3.new(10.6, 1.15, 10.6), cfPos(0, 9.45, 0), sandstone, Enum.Material.Sandstone)
	addArchBlock(ctx, "RoofGoldBand", Vector3.new(10.9, 0.30, 10.9), cfPos(0, 9.45, 0), goldMetal, Enum.Material.Metal)
	addWedge(ctx, "PedimentLeft", Vector3.new(10.4, 2.25, 5.2), cfRot(-2.6, 11.15, 0, 0, -90, 0), sandstoneDark, Enum.Material.Sandstone)
	addWedge(ctx, "PedimentRight", Vector3.new(10.4, 2.25, 5.2), cfRot(2.6, 11.15, 0, 0, 90, 0), sandstoneDark, Enum.Material.Sandstone)

	-- Central Runic Altar & Levitating Golden Relic Crystal
	addCapsule(ctx, "AltarPedestal", Vector3.new(2.2, 1.65, 2.2), cfPos(0, 2.55, 0), sandstoneDark, Enum.Material.Sandstone)
	addEllipsoid(ctx, "AltarHalo", Vector3.new(2.45, 0.22, 2.45), cfPos(0, 3.38, 0), runeNeon, Enum.Material.Neon)
	addWedge(ctx, "RelicCrystalTop", Vector3.new(1.15, 1.55, 1.15), cfRot(0, 5.55, 0, 0, 45, 0), relicGlass, Enum.Material.Glass, 0.2)
	addWedge(ctx, "RelicCrystalBottom", Vector3.new(1.15, 1.55, 1.15), cfRot(0, 4.15, 0, 180, 45, 0), runeNeon, Enum.Material.Neon)

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model
end

function ModelBuilder.BuildFestiveTree(pos: Vector3, scale: number, isSnowy: boolean, parent: Instance): Model
	local ctx = createContext(if isSnowy then "SnowyFestiveTree" else "FestiveTree", "Core", pos, scale)
	local bark = Color3.fromRGB(115, 72, 42)
	local barkDark = Color3.fromRGB(82, 50, 28)
	local leafDeep = if isSnowy then Color3.fromRGB(22, 101, 52) else Color3.fromRGB(21, 128, 61)
	local leafMid = if isSnowy then Color3.fromRGB(34, 139, 84) else Color3.fromRGB(34, 197, 94)
	local leafTop = if isSnowy then Color3.fromRGB(224, 242, 254) else Color3.fromRGB(74, 222, 128)
	local snowCap = Color3.fromRGB(241, 245, 249)
	local starGold = Color3.fromRGB(250, 204, 21)

	ctx.Root.Size = Vector3.new(6.8, 12.2, 6.8) * ctx.Scale

	-- Organic Tapered Trunk & Flared Root Buttresses
	addCapsule(ctx, "TrunkMain", Vector3.new(1.55, 4.4, 1.55), cfPos(0, 2.1, 0), bark, Enum.Material.WoodPlanks)
	addWedge(ctx, "RootFront", Vector3.new(0.75, 1.15, 1.25), cfRot(0, 0.58, -1.05, 0, 180, 0), barkDark, Enum.Material.WoodPlanks)
	addWedge(ctx, "RootBack", Vector3.new(0.75, 1.15, 1.25), cfRot(0, 0.58, 1.05, 0, 0, 0), barkDark, Enum.Material.WoodPlanks)
	addWedge(ctx, "RootLeft", Vector3.new(0.75, 1.15, 1.25), cfRot(-1.05, 0.58, 0, 0, -90, 0), barkDark, Enum.Material.WoodPlanks)
	addWedge(ctx, "RootRight", Vector3.new(0.75, 1.15, 1.25), cfRot(1.05, 0.58, 0, 0, 90, 0), barkDark, Enum.Material.WoodPlanks)

	-- Lush Multi-Tiered Organic Conifer/Foliage Boughs (Zero Boxy Cubes)
	addEllipsoid(ctx, "CanopyTier1", Vector3.new(6.8, 3.2, 6.8), cfPos(0, 4.45, 0), leafDeep)
	addEllipsoid(ctx, "CanopyTier2", Vector3.new(5.4, 2.95, 5.4), cfPos(0, 6.55, 0), leafMid)
	addEllipsoid(ctx, "CanopyTier3", Vector3.new(3.8, 2.65, 3.8), cfPos(0, 8.45, 0), leafMid)
	addEllipsoid(ctx, "CanopyCrown", Vector3.new(2.2, 2.25, 2.2), cfPos(0, 10.1, 0), leafTop, if isSnowy then Enum.Material.Ice else Enum.Material.SmoothPlastic)

	-- Snow Drapes (when isSnowy) or Lush Sunlit Leaf Clusters
	if isSnowy then
		addEllipsoid(ctx, "SnowDrift1", Vector3.new(6.5, 1.25, 6.5), cfPos(0, 5.45, 0), snowCap, Enum.Material.Ice)
		addEllipsoid(ctx, "SnowDrift2", Vector3.new(5.1, 1.15, 5.1), cfPos(0, 7.45, 0), snowCap, Enum.Material.Ice)
		addEllipsoid(ctx, "SnowDrift3", Vector3.new(3.5, 1.05, 3.5), cfPos(0, 9.25, 0), snowCap, Enum.Material.Ice)
	else
		addEllipsoid(ctx, "LeafBoughL", Vector3.new(2.8, 1.9, 2.8), cfPos(-2.3, 4.7, -1.2), leafTop)
		addEllipsoid(ctx, "LeafBoughR", Vector3.new(2.8, 1.9, 2.8), cfPos(2.3, 4.8, 1.1), leafTop)
		addEllipsoid(ctx, "LeafBoughM", Vector3.new(2.5, 1.8, 2.5), cfPos(0.4, 6.9, -1.9), leafTop)
	end

	-- Festive Glowing Neon Ornaments & Star Topper
	local ornamentColors = {
		Color3.fromRGB(239, 68, 68),
		Color3.fromRGB(56, 189, 248),
		Color3.fromRGB(250, 204, 21),
		Color3.fromRGB(236, 72, 153),
		Color3.fromRGB(168, 85, 247),
		Color3.fromRGB(34, 197, 94),
	}
	local ornamentPositions = {
		Vector3.new(-2.85, 4.35, -1.45),
		Vector3.new(2.75, 4.45, -1.55),
		Vector3.new(0, 4.4, -3.25),
		Vector3.new(-2.15, 6.55, 1.55),
		Vector3.new(2.25, 6.6, 1.35),
		Vector3.new(0.15, 8.45, -1.78),
	}
	for i, oPos in ipairs(ornamentPositions) do
		local col = ornamentColors[((i - 1) % #ornamentColors) + 1]
		addEllipsoid(ctx, "Ornament_" .. tostring(i), Vector3.new(0.62, 0.62, 0.62), cfPos(oPos.X, oPos.Y, oPos.Z), col, Enum.Material.Neon)
	end

	addEllipsoid(ctx, "StarTopperCore", Vector3.new(1.15, 1.15, 0.55), cfPos(0, 11.65, 0), starGold, Enum.Material.Neon)
	addWedge(ctx, "StarTopperSpikeL", Vector3.new(0.42, 0.95, 0.85), cfRot(-0.55, 11.65, 0, 0, -90, 45), starGold, Enum.Material.Neon)
	addWedge(ctx, "StarTopperSpikeR", Vector3.new(0.42, 0.95, 0.85), cfRot(0.55, 11.65, 0, 0, 90, -45), starGold, Enum.Material.Neon)

	if parent then
		ctx.Model.Parent = parent
	end

	return ctx.Model
end

return ModelBuilder
