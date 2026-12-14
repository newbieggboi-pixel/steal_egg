--!strict
local ModelBuilder = {}

type BuilderContext = {
	Model: Model,
	Root: Part,
	Scale: number,
}

local POKEBALL_SPECS = {
	PokeBall = { Id = "PokeBall", Top = Color3.fromRGB(239, 68, 68), Band = Color3.fromRGB(15, 23, 42), Bottom = Color3.fromRGB(248, 250, 252), Glow = Color3.fromRGB(224, 242, 254), Ped = Color3.fromRGB(217, 167, 74), Size = 3.0 },
	GreatBall = { Id = "GreatBall", Top = Color3.fromRGB(37, 99, 235), Band = Color3.fromRGB(239, 68, 68), Bottom = Color3.fromRGB(248, 250, 252), Glow = Color3.fromRGB(125, 211, 252), Ped = Color3.fromRGB(148, 197, 235), Size = 3.3 },
	UltraBall = { Id = "UltraBall", Top = Color3.fromRGB(30, 41, 59), Band = Color3.fromRGB(250, 204, 21), Bottom = Color3.fromRGB(248, 250, 252), Glow = Color3.fromRGB(253, 224, 71), Ped = Color3.fromRGB(180, 130, 50), Size = 3.6 },
	PremierBall = { Id = "PremierBall", Top = Color3.fromRGB(250, 204, 21), Band = Color3.fromRGB(234, 88, 12), Bottom = Color3.fromRGB(254, 249, 195), Glow = Color3.fromRGB(251, 146, 60), Ped = Color3.fromRGB(234, 88, 12), Size = 3.9 },
	MasterBall = { Id = "MasterBall", Top = Color3.fromRGB(147, 51, 234), Band = Color3.fromRGB(236, 72, 153), Bottom = Color3.fromRGB(248, 250, 252), Glow = Color3.fromRGB(244, 114, 182), Ped = Color3.fromRGB(168, 85, 247), Size = 4.3 },
}

local TREADMILL_COLORS = {
	[1] = Color3.fromRGB(148, 163, 184),
	[2] = Color3.fromRGB(56, 189, 248),
	[3] = Color3.fromRGB(192, 132, 252),
	[4] = Color3.fromRGB(250, 204, 21),
	[5] = Color3.fromRGB(244, 63, 94),
}

local ARCH_THEMES = {
	meadow = { Main = Color3.fromRGB(74, 222, 128), Trim = Color3.fromRGB(180, 120, 60), Base = Color3.fromRGB(120, 132, 148), Neon = Color3.fromRGB(163, 230, 53), Mat = Enum.Material.Grass },
	glacier = { Main = Color3.fromRGB(186, 230, 253), Trim = Color3.fromRGB(56, 189, 248), Base = Color3.fromRGB(224, 242, 254), Neon = Color3.fromRGB(125, 211, 252), Mat = Enum.Material.Ice },
	magma = { Main = Color3.fromRGB(51, 65, 85), Trim = Color3.fromRGB(249, 115, 22), Base = Color3.fromRGB(28, 25, 23), Neon = Color3.fromRGB(249, 115, 22), Mat = Enum.Material.Slate },
	goldenruins = { Main = Color3.fromRGB(234, 179, 8), Trim = Color3.fromRGB(161, 98, 7), Base = Color3.fromRGB(217, 167, 74), Neon = Color3.fromRGB(254, 240, 138), Mat = Enum.Material.Sandstone },
}

local function makeCtx(name: string, rootName: string, pos: Vector3, scale: number): BuilderContext
	local s = if scale > 0 then scale else 1
	local m = Instance.new("Model")
	m.Name = name

	local root = Instance.new("Part")
	root.Name = rootName
	root.Size = Vector3.new(3, 3, 3) * s
	root.CFrame = CFrame.new(pos)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CastShadow = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = m
	m.PrimaryPart = root

	return { Model = m, Root = root, Scale = s }
end

local function attachSub(ctx: BuilderContext, part: BasePart, name: string, size: Vector3, localCF: CFrame, color: Color3, mat: Enum.Material?, trans: number?)
	local s = ctx.Scale
	part.Name = name
	part.Size = size * s
	part.CFrame = ctx.Root.CFrame * CFrame.new(localCF.Position * s) * localCF.Rotation
	part.Color = color
	part.Material = mat or Enum.Material.SmoothPlastic
	part.Transparency = trans or 0
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = ctx.Model

	local w = Instance.new("WeldConstraint")
	w.Part0 = ctx.Root
	w.Part1 = part
	w.Parent = part
end

local function boxPart(ctx: BuilderContext, name: string, sz: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, trans: number?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Block
	attachSub(ctx, p, name, sz, cf, col, mat, trans)
end

local function ballPart(ctx: BuilderContext, name: string, sz: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, trans: number?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	attachSub(ctx, p, name, sz, cf, col, mat, trans)
end

local function cylPart(ctx: BuilderContext, name: string, sz: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, trans: number?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	attachSub(ctx, p, name, sz, cf, col, mat, trans)
end

local function wedgePart(ctx: BuilderContext, name: string, sz: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, trans: number?)
	local p = Instance.new("WedgePart")
	attachSub(ctx, p, name, sz, cf, col, mat, trans)
end

function ModelBuilder.BuildPokeball(tierId: string, pos: Vector3, parent: Instance): (Model, BasePart)
	local spec = (POKEBALL_SPECS :: any)[tierId] or POKEBALL_SPECS.PokeBall
	local d = spec.Size
	local r = d * 0.5
	local ctx = makeCtx(spec.Id, "Core", pos, 1)
	ctx.Root.Size = Vector3.new(d, d, d)

	local upright = CFrame.Angles(0, 0, math.rad(90))
	local fwdCyl = CFrame.Angles(0, math.rad(90), 0)

	ballPart(ctx, "TopSphere", Vector3.new(d, d, d), CFrame.new(0, r * 0.14, 0), spec.Top, nil, nil)
	ballPart(ctx, "BottomSphere", Vector3.new(d * 0.99, d * 0.99, d * 0.99), CFrame.new(0, -r * 0.14, 0), spec.Bottom, nil, nil)
	cylPart(ctx, "CenterBand", Vector3.new(r * 0.24, d * 1.04, d * 1.04), CFrame.new(0, 0, 0) * upright, spec.Band, Enum.Material.Metal, nil)

	cylPart(ctx, "BtnOuter", Vector3.new(r * 0.2, d * 0.36, d * 0.36), CFrame.new(0, 0, -r * 0.96) * fwdCyl, spec.Band, Enum.Material.Metal, nil)
	cylPart(ctx, "BtnInner", Vector3.new(r * 0.24, d * 0.22, d * 0.22), CFrame.new(0, 0, -r * 1.02) * fwdCyl, spec.Glow, Enum.Material.Neon, nil)

	cylPart(ctx, "PedestalBase", Vector3.new(r * 0.22, d * 1.35, d * 1.35), CFrame.new(0, -r * 1.08, 0) * upright, spec.Ped, Enum.Material.Metal, nil)
	cylPart(ctx, "PedestalGlow", Vector3.new(r * 0.14, d * 1.08, d * 1.08), CFrame.new(0, -r * 0.98, 0) * upright, spec.Glow, Enum.Material.Neon, nil)

	if spec.Id == "GreatBall" then
		wedgePart(ctx, "StripeL", Vector3.new(r * 0.35, r * 0.35, r * 0.85), CFrame.new(-r * 0.55, r * 0.55, -r * 0.25) * CFrame.Angles(math.rad(-25), 0, math.rad(32)), spec.Band, nil, nil)
		wedgePart(ctx, "StripeR", Vector3.new(r * 0.35, r * 0.35, r * 0.85), CFrame.new(r * 0.55, r * 0.55, -r * 0.25) * CFrame.Angles(math.rad(-25), 0, math.rad(-32)), spec.Band, nil, nil)
	elseif spec.Id == "UltraBall" then
		boxPart(ctx, "BandL", Vector3.new(r * 0.25, r * 0.8, d * 0.9), CFrame.new(-r * 0.42, r * 0.52, 0), spec.Band, Enum.Material.Neon, nil)
		boxPart(ctx, "BandR", Vector3.new(r * 0.25, r * 0.8, d * 0.9), CFrame.new(r * 0.42, r * 0.52, 0), spec.Band, Enum.Material.Neon, nil)
	elseif spec.Id == "MasterBall" then
		ballPart(ctx, "BumpL", Vector3.new(r * 0.65, r * 0.52, r * 0.65), CFrame.new(-r * 0.55, r * 0.62, -r * 0.1) * CFrame.Angles(0, 0, math.rad(25)), spec.Band, nil, nil)
		ballPart(ctx, "BumpR", Vector3.new(r * 0.65, r * 0.52, r * 0.65), CFrame.new(r * 0.55, r * 0.62, -r * 0.1) * CFrame.Angles(0, 0, math.rad(-25)), spec.Band, nil, nil)
	end

	if parent then ctx.Model.Parent = parent end
	return ctx.Model, ctx.Root
end

local POKE_COLORS = {
	Snorlax = { P = Color3.fromRGB(38, 78, 98), A = Color3.fromRGB(245, 232, 199), E = Color3.fromRGB(254, 240, 138) },
	Abomasnow = { P = Color3.fromRGB(226, 232, 240), A = Color3.fromRGB(22, 163, 74), E = Color3.fromRGB(56, 189, 248) },
	Tyranitar = { P = Color3.fromRGB(115, 148, 86), A = Color3.fromRGB(71, 85, 105), E = Color3.fromRGB(239, 68, 68) },
	Garchomp = { P = Color3.fromRGB(37, 65, 118), A = Color3.fromRGB(220, 38, 38), E = Color3.fromRGB(250, 204, 21) },
	Zapdos = { P = Color3.fromRGB(250, 204, 21), A = Color3.fromRGB(15, 23, 42), E = Color3.fromRGB(249, 115, 22) },
	Rayquaza = { P = Color3.fromRGB(22, 163, 74), A = Color3.fromRGB(250, 204, 21), E = Color3.fromRGB(250, 204, 21) },
	Mewtwo = { P = Color3.fromRGB(226, 232, 240), A = Color3.fromRGB(147, 51, 234), E = Color3.fromRGB(168, 85, 247) },
	Charizard = { P = Color3.fromRGB(249, 115, 22), A = Color3.fromRGB(56, 189, 248), E = Color3.fromRGB(250, 204, 21) },
	Arceus = { P = Color3.fromRGB(255, 255, 255), A = Color3.fromRGB(250, 204, 21), E = Color3.fromRGB(34, 197, 94) },
	Pikachu = { P = Color3.fromRGB(250, 204, 21), A = Color3.fromRGB(239, 68, 68), E = Color3.fromRGB(15, 23, 42) },
	Mew = { P = Color3.fromRGB(244, 114, 182), A = Color3.fromRGB(96, 165, 250), E = Color3.fromRGB(56, 189, 248) },
}

function ModelBuilder.BuildPokemon(pokemonId: string, pos: Vector3, scale: number, parent: Instance): (Model, BasePart)
	local pal = (POKE_COLORS :: any)[pokemonId] or { P = Color3.fromRGB(250, 204, 21), A = Color3.fromRGB(239, 68, 68), E = Color3.fromRGB(15, 23, 42) }
	local ctx = makeCtx(pokemonId, "HumanoidRootPart", pos, scale)

	ballPart(ctx, "Body", Vector3.new(3.6, 3.4, 3.4), CFrame.new(0, 2.2, 0.1), pal.P, nil, nil)
	ballPart(ctx, "Belly", Vector3.new(2.8, 2.6, 1.4), CFrame.new(0, 2.0, -1.1), pal.A, nil, nil)
	ballPart(ctx, "Head", Vector3.new(2.3, 2.1, 2.1), CFrame.new(0, 4.3, -0.3), pal.P, nil, nil)

	wedgePart(ctx, "EarL", Vector3.new(0.7, 1.2, 0.8), CFrame.new(-0.9, 5.4, -0.2) * CFrame.Angles(0, 0, math.rad(20)), pal.A, nil, nil)
	wedgePart(ctx, "EarR", Vector3.new(0.7, 1.2, 0.8), CFrame.new(0.9, 5.4, -0.2) * CFrame.Angles(0, 0, math.rad(-20)), pal.A, nil, nil)

	ballPart(ctx, "EyeL", Vector3.new(0.45, 0.45, 0.3), CFrame.new(-0.55, 4.4, -1.2), pal.E, Enum.Material.Neon, nil)
	ballPart(ctx, "EyeR", Vector3.new(0.45, 0.45, 0.3), CFrame.new(0.55, 4.4, -1.2), pal.E, Enum.Material.Neon, nil)

	boxPart(ctx, "ArmL", Vector3.new(1.1, 2.2, 1.1), CFrame.new(-2.1, 2.6, -0.2) * CFrame.Angles(0, 0, math.rad(25)), pal.P, nil, nil)
	boxPart(ctx, "ArmR", Vector3.new(1.1, 2.2, 1.1), CFrame.new(2.1, 2.6, -0.2) * CFrame.Angles(0, 0, math.rad(-25)), pal.P, nil, nil)

	boxPart(ctx, "LegL", Vector3.new(1.2, 1.3, 1.5), CFrame.new(-1.1, 0.65, -0.2), pal.P, nil, nil)
	boxPart(ctx, "LegR", Vector3.new(1.2, 1.3, 1.5), CFrame.new(1.1, 0.65, -0.2), pal.P, nil, nil)

	wedgePart(ctx, "Tail", Vector3.new(1.1, 1.2, 2.4), CFrame.new(0, 1.6, 2.2) * CFrame.Angles(math.rad(-20), 0, 0), pal.A, nil, nil)

	if parent then ctx.Model.Parent = parent end
	return ctx.Model, ctx.Root
end

function ModelBuilder.BuildProps(propType: string, pos: Vector3, parent: Instance): Model
	local parts = string.split(propType, "_")
	local baseKey = string.lower(parts[1] or propType)
	local suffix = if #parts >= 2 then string.lower(table.concat(parts, "", 2)) else ""
	local ctx = makeCtx(propType, "Core", pos, 1)

	if baseKey == "treadmill" then
		local lv = math.clamp(tonumber(suffix) or 1, 1, 5)
		local col = TREADMILL_COLORS[lv] or TREADMILL_COLORS[1]
		ctx.Root.Size = Vector3.new(6, 4, 10)
		boxPart(ctx, "Base", Vector3.new(5.6, 0.8, 9.2), CFrame.new(0, 0.4, 0), Color3.fromRGB(30, 41, 59), Enum.Material.Metal, nil)
		boxPart(ctx, "Belt", Vector3.new(4.2, 0.3, 7.6), CFrame.new(0, 0.9, 0.2), col, Enum.Material.Neon, nil)
		boxPart(ctx, "PostL", Vector3.new(0.6, 4.2, 0.6), CFrame.new(-2.4, 2.5, -3.5), Color3.fromRGB(71, 85, 105), Enum.Material.Metal, nil)
		boxPart(ctx, "PostR", Vector3.new(0.6, 4.2, 0.6), CFrame.new(2.4, 2.5, -3.5), Color3.fromRGB(71, 85, 105), Enum.Material.Metal, nil)
		boxPart(ctx, "Screen", Vector3.new(4.8, 1.6, 0.6), CFrame.new(0, 4.6, -3.5) * CFrame.Angles(math.rad(-20), 0, 0), col, Enum.Material.Neon, nil)
	elseif baseKey == "fusionmachine" then
		ctx.Root.Size = Vector3.new(8, 10, 8)
		boxPart(ctx, "Pedestal", Vector3.new(7.5, 2.2, 7.5), CFrame.new(0, 1.1, 0), Color3.fromRGB(51, 65, 85), Enum.Material.Metal, nil)
		cylPart(ctx, "Chamber", Vector3.new(5.0, 5.2, 5.2), CFrame.new(0, 5.0, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(186, 230, 253), Enum.Material.Glass, 0.5)
		ballPart(ctx, "CoreOrb", Vector3.new(2.4, 2.4, 2.4), CFrame.new(0, 5.0, 0), Color3.fromRGB(192, 132, 252), Enum.Material.Neon, nil)
		boxPart(ctx, "TopCap", Vector3.new(7.2, 1.2, 7.2), CFrame.new(0, 8.2, 0), Color3.fromRGB(71, 85, 105), Enum.Material.Metal, nil)
	elseif baseKey == "stagearch" then
		local th = (ARCH_THEMES :: any)[suffix] or ARCH_THEMES.meadow
		ctx.Root.Size = Vector3.new(24, 18, 5)
		boxPart(ctx, "PillarL", Vector3.new(3.2, 15, 3.2), CFrame.new(-10, 7.5, 0), th.Main, th.Mat, nil)
		boxPart(ctx, "PillarR", Vector3.new(3.2, 15, 3.2), CFrame.new(10, 7.5, 0), th.Main, th.Mat, nil)
		boxPart(ctx, "Beam", Vector3.new(24, 2.4, 3.6), CFrame.new(0, 16, 0), th.Trim, th.Mat, nil)
		boxPart(ctx, "NeonStrip", Vector3.new(16.8, 0.5, 1.4), CFrame.new(0, 14.6, 0), th.Neon, Enum.Material.Neon, nil)
	else
		ctx.Root.Size = Vector3.new(10, 9, 6)
		boxPart(ctx, "Desk", Vector3.new(9.5, 3.2, 4.5), CFrame.new(0, 1.6, 0), Color3.fromRGB(146, 64, 14), Enum.Material.WoodPlanks, nil)
		boxPart(ctx, "Roof", Vector3.new(10.5, 0.8, 6.2), CFrame.new(0, 8.5, 0) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(250, 204, 21), nil, nil)
	end

	if parent then ctx.Model.Parent = parent end
	return ctx.Model
end

function ModelBuilder.BuildFestiveTree(pos: Vector3, scale: number, isSnowy: boolean, parent: Instance): Model
	local ctx = makeCtx("FestiveTree", "Core", pos, scale)
	local leaf = if isSnowy then Color3.fromRGB(34, 197, 94) else Color3.fromRGB(22, 163, 74)
	boxPart(ctx, "Trunk", Vector3.new(2.6, 8, 2.6), CFrame.new(0, 4, 0), Color3.fromRGB(120, 66, 30), Enum.Material.WoodPlanks, nil)
	ballPart(ctx, "Leaf1", Vector3.new(10, 6, 10), CFrame.new(0, 9, 0), leaf, nil, nil)
	ballPart(ctx, "Leaf2", Vector3.new(7.5, 5, 7.5), CFrame.new(0, 13, 0), leaf, nil, nil)
	if isSnowy then
		ballPart(ctx, "SnowTop", Vector3.new(5.5, 2.5, 5.5), CFrame.new(0, 15.2, 0), Color3.fromRGB(240, 249, 255), Enum.Material.Snow, nil)
	end
	if parent then ctx.Model.Parent = parent end
	return ctx.Model
end

function ModelBuilder.BuildCrystalCluster(color: Color3, pos: Vector3, scale: number, parent: Instance): Model
	local ctx = makeCtx("CrystalCluster", "Core", pos, scale)
	wedgePart(ctx, "C1", Vector3.new(2.5, 9, 2.5), CFrame.new(0, 4.5, 0), color, Enum.Material.Neon, nil)
	wedgePart(ctx, "C2", Vector3.new(2.0, 6.5, 2.0), CFrame.new(-1.8, 3.2, 0.5) * CFrame.Angles(0, 0, math.rad(20)), color, Enum.Material.Ice, nil)
	if parent then ctx.Model.Parent = parent end
	return ctx.Model
end

function ModelBuilder.BuildLavaGeyser(pos: Vector3, scale: number, parent: Instance): Model
	local ctx = makeCtx("LavaGeyser", "Core", pos, scale)
	boxPart(ctx, "Rim", Vector3.new(8, 3, 8), CFrame.new(0, 1.5, 0), Color3.fromRGB(41, 37, 36), Enum.Material.Slate, nil)
	ballPart(ctx, "Glow", Vector3.new(4.5, 4.5, 4.5), CFrame.new(0, 4.0, 0), Color3.fromRGB(249, 115, 22), Enum.Material.Neon, nil)
	if parent then ctx.Model.Parent = parent end
	return ctx.Model
end

function ModelBuilder.BuildGoldenTemple(pos: Vector3, scale: number, parent: Instance): Model
	local ctx = makeCtx("GoldenTemple", "Core", pos, scale)
	boxPart(ctx, "Base", Vector3.new(12, 1.5, 10), CFrame.new(0, 0.75, 0), Color3.fromRGB(234, 179, 8), Enum.Material.Sandstone, nil)
	boxPart(ctx, "ColL", Vector3.new(1.5, 8, 1.5), CFrame.new(-4, 5.5, -3), Color3.fromRGB(254, 240, 138), Enum.Material.Neon, nil)
	boxPart(ctx, "ColR", Vector3.new(1.5, 8, 1.5), CFrame.new(4, 5.5, -3), Color3.fromRGB(254, 240, 138), Enum.Material.Neon)
	boxPart(ctx, "Roof", Vector3.new(13, 1.5, 11), CFrame.new(0, 10.2, 0), Color3.fromRGB(161, 98, 7), Enum.Material.Sandstone, nil)
	if parent then ctx.Model.Parent = parent end
	return ctx.Model
end

return ModelBuilder
