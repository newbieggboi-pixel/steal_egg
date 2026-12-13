--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local Remotes = ReplicatedStorage:FindFirstChild("EggRemotes") or Instance.new("Folder")
Remotes.Name = "EggRemotes"
Remotes.Parent = ReplicatedStorage

local function getOrCreateRemote(name: string): RemoteEvent
	local r = Remotes:FindFirstChild(name) :: RemoteEvent?
	if not r then
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = Remotes
		r = ev
	end
	return r :: RemoteEvent
end

local StateSyncRemote = getOrCreateRemote("StateSync")
local ActionRemote = getOrCreateRemote("PlayerAction")
local BannerRemote = getOrCreateRemote("ServerBanner")

type ActiveEggData = {
	Id: string,
	Model: Model,
	CorePart: BasePart,
	Prompt: ProximityPrompt,
	Tier: any,
	Stage: any,
	HomePos: Vector3,
	Guard: any,
	State: string,
	Carrier: Player?,
	HatchEndTime: number?,
}

type GuardData = {
	Model: Model,
	Root: BasePart,
	HomePos: Vector3,
	StatusLbl: TextLabel,
	AwakeUntil: number,
	TargetPlayer: Player?,
	Speed: number,
	LastKnockback: { [number]: number },
}

type PenPokemon = {
	Uid: string,
	PokemonId: string,
	Name: string,
	Rarity: string,
	StageIndex: number,
	IncomePerSec: number,
	Model: Model?,
	SlotIndex: number,
}

type PlayerProfile = {
	Cash: number,
	BonusSpeed: number,
	TreadmillLevel: number,
	ShopMultIndex: number,
	SlowMode: boolean,
	PenLevel: number,
	CarriedEgg: ActiveEggData?,
	IncubatingEggs: { ActiveEggData },
	PenPokemons: { PenPokemon },
	Pokedex: { [string]: number },
	PenIndex: number,
}

local playerProfiles: { [Player]: PlayerProfile } = {}
local worldEggs: { [string]: ActiveEggData } = {}
local worldGuards: { GuardData } = {}
local penPads: { { Index: number, BasePos: Vector3, Owner: Player?, FloorPart: BasePart, Label: TextLabel, SlotParts: { BasePart } } } = {}
local treadmillPads: { { Level: number, Part: BasePart } } = {}

local nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
local eggSerial = 0

local function formatNumber(n: number): string
	if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
	if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
	if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
	return tostring(math.floor(n))
end

local function makePart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	if props.Parent then
		p.Parent = props.Parent
	end
	return p
end

local function makeWedge(props: { [string]: any }): WedgePart
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.Material = props.Material or Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	if props.Parent then
		p.Parent = props.Parent
	end
	return p
end

-- ป้ายลอยแบบสะอาด ไม่ทะลุกำแพงและจำกัดระยะมองเห็น (ไม่รกหน้าจอ)
local function addCleanBillboard(parent: Instance, size: UDim2, offset: Vector3, text: string, textColor: Color3, maxDist: number, bgColor: Color3?): TextLabel
	local bill = Instance.new("BillboardGui")
	bill.Size = size
	bill.StudsOffset = offset
	bill.AlwaysOnTop = false
	bill.MaxDistance = maxDist
	bill.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = bgColor or Color3.fromRGB(15, 23, 42)
	lbl.BackgroundTransparency = if bgColor then 0.25 else 1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.TextColor3 = textColor
	lbl.Text = text
	lbl.Parent = bill

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.8
	stroke.Color = Color3.fromRGB(15, 23, 42)
	stroke.Parent = lbl

	if bgColor then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = lbl
	end

	return lbl
end

local function weldPart(root: BasePart, part: BasePart, offset: CFrame)
	part.Anchored = false
	part.CanCollide = false
	part.CFrame = root.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = part
	w.Parent = part
end

-- ปั้นโมเดล Pokeball 3D ละเอียดแยกตามระดับ
local function buildPokeballModel(tier: any, pos: Vector3, parent: Instance): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = tier.Id

	local sz = tier.Size.X
	local core = makePart({
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(sz, sz, sz),
		Position = pos,
		Color = tier.BottomColor,
		CanCollide = false,
		Parent = model,
	})

	local topCap = makePart({
		Name = "TopCap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(sz * 1.02, sz * 1.02, sz * 1.02),
		Color = tier.TopColor,
		Parent = model,
	})
	weldPart(core, topCap, CFrame.new(0, sz * 0.08, 0))

	local band = makePart({
		Name = "CenterBand",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(sz * 0.16, sz * 1.05, sz * 1.05),
		Color = tier.BandColor,
		Parent = model,
	})
	weldPart(core, band, CFrame.Angles(0, 0, math.rad(90)))

	local btnOuter = makePart({
		Name = "ButtonOuter",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(sz * 0.14, sz * 0.38, sz * 0.38),
		Color = Color3.fromRGB(15, 23, 42),
		Parent = model,
	})
	weldPart(core, btnOuter, CFrame.new(0, 0, sz * 0.48) * CFrame.Angles(0, math.rad(90), 0))

	local btnInner = makePart({
		Name = "ButtonInner",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(sz * 0.18, sz * 0.22, sz * 0.22),
		Color = Color3.fromRGB(255, 255, 255),
		Material = Enum.Material.Neon,
		Parent = model,
	})
	weldPart(core, btnInner, CFrame.new(0, 0, sz * 0.50) * CFrame.Angles(0, math.rad(90), 0))

	if tier.Id == "GreatBall" or tier.Id == "MasterBall" then
		local bumpColor = if tier.Id == "MasterBall" then Color3.fromRGB(236, 72, 153) else Color3.fromRGB(239, 68, 68)
		local bL = makePart({ Shape = Enum.PartType.Ball, Size = Vector3.new(sz * 0.36, sz * 0.26, sz * 0.48), Color = bumpColor, Parent = model })
		local bR = makePart({ Shape = Enum.PartType.Ball, Size = Vector3.new(sz * 0.36, sz * 0.26, sz * 0.48), Color = bumpColor, Parent = model })
		weldPart(core, bL, CFrame.new(-sz * 0.3, sz * 0.34, 0) * CFrame.Angles(0, 0, math.rad(25)))
		weldPart(core, bR, CFrame.new(sz * 0.3, sz * 0.34, 0) * CFrame.Angles(0, 0, math.rad(-25)))
	elseif tier.Id == "UltraBall" or tier.Id == "PremierBall" then
		local stripe = makePart({ Size = Vector3.new(sz * 0.22, sz * 0.32, sz * 0.92), Color = tier.BandColor, Material = Enum.Material.Neon, Parent = model })
		weldPart(core, stripe, CFrame.new(0, sz * 0.42, 0))
	end

	model.PrimaryPart = core
	model.Parent = parent
	return model, core
end

-- ปั้นโมเดลโปเกม่อน 3D ละเอียดขึ้น (หัว กราม ตาเรืองแสง ขา 4 ข้าง หู/เขา หาง และปีก/หนามหลัง)
local function buildPokemonModel(pokemonDef: any, pos: Vector3, scale: number, parent: Instance, isGuardian: boolean): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = pokemonDef.Name

	local body = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(3.4 * scale, 2.8 * scale, 4.2 * scale),
		Position = pos,
		Color = pokemonDef.Primary,
		CanCollide = false,
		Parent = model,
	})

	local belly = makePart({ Size = Vector3.new(2.7 * scale, 2.1 * scale, 3.6 * scale), Color = pokemonDef.Accent, Parent = model })
	weldPart(body, belly, CFrame.new(0, -0.45 * scale, -0.2 * scale))

	local head = makePart({ Size = Vector3.new(2.6 * scale, 2.2 * scale, 2.5 * scale), Color = pokemonDef.Primary, Parent = model })
	weldPart(body, head, CFrame.new(0, 1.5 * scale, -2.0 * scale))

	local snout = makePart({ Size = Vector3.new(1.9 * scale, 1.0 * scale, 1.4 * scale), Color = pokemonDef.Primary, Parent = model })
	weldPart(body, snout, CFrame.new(0, 1.05 * scale, -3.4 * scale))

	local eyeL = makePart({ Size = Vector3.new(0.45 * scale, 0.55 * scale, 0.25 * scale), Color = pokemonDef.Eye, Material = Enum.Material.Neon, Parent = model })
	local eyeR = makePart({ Size = Vector3.new(0.45 * scale, 0.55 * scale, 0.25 * scale), Color = pokemonDef.Eye, Material = Enum.Material.Neon, Parent = model })
	weldPart(body, eyeL, CFrame.new(-0.8 * scale, 1.75 * scale, -3.2 * scale))
	weldPart(body, eyeR, CFrame.new(0.8 * scale, 1.75 * scale, -3.2 * scale))

	local earL = makeWedge({ Size = Vector3.new(0.6 * scale, 1.6 * scale, 0.9 * scale), Color = pokemonDef.Accent, Parent = model })
	local earR = makeWedge({ Size = Vector3.new(0.6 * scale, 1.6 * scale, 0.9 * scale), Color = pokemonDef.Accent, Parent = model })
	weldPart(body, earL, CFrame.new(-0.95 * scale, 2.9 * scale, -1.7 * scale) * CFrame.Angles(0, 0, math.rad(16)))
	weldPart(body, earR, CFrame.new(0.95 * scale, 2.9 * scale, -1.7 * scale) * CFrame.Angles(0, 0, math.rad(-16)))

	local legOffsets = {
		CFrame.new(-1.4 * scale, -1.7 * scale, -1.3 * scale),
		CFrame.new(1.4 * scale, -1.7 * scale, -1.3 * scale),
		CFrame.new(-1.4 * scale, -1.7 * scale, 1.3 * scale),
		CFrame.new(1.4 * scale, -1.7 * scale, 1.3 * scale),
	}
	for _, lo in ipairs(legOffsets) do
		local leg = makePart({ Size = Vector3.new(1.0 * scale, 1.7 * scale, 1.1 * scale), Color = pokemonDef.Primary, Parent = model })
		weldPart(body, leg, lo)
	end

	local tail1 = makePart({ Size = Vector3.new(1.4 * scale, 1.3 * scale, 2.2 * scale), Color = pokemonDef.Primary, Parent = model })
	local tail2 = makePart({ Size = Vector3.new(0.9 * scale, 0.9 * scale, 2.0 * scale), Color = pokemonDef.Accent, Material = if isGuardian then Enum.Material.Neon else Enum.Material.SmoothPlastic, Parent = model })
	weldPart(body, tail1, CFrame.new(0, 0.1 * scale, 2.8 * scale) * CFrame.Angles(math.rad(12), 0, 0))
	weldPart(body, tail2, CFrame.new(0, 0.55 * scale, 4.4 * scale) * CFrame.Angles(math.rad(25), 0, 0))

	if isGuardian or pokemonDef.Rarity == "Epic" or pokemonDef.Rarity == "Legendary" or pokemonDef.Rarity == "Mythical" then
		for s = -1, 1 do
			local spike = makeWedge({ Size = Vector3.new(0.55 * scale, 1.1 * scale, 0.9 * scale), Color = pokemonDef.Accent, Parent = model })
			weldPart(body, spike, CFrame.new(0, 1.8 * scale, s * 1.1 * scale))
		end
		if pokemonDef.Rarity == "Legendary" or pokemonDef.Rarity == "Mythical" then
			local wingL = makePart({ Size = Vector3.new(2.8 * scale, 0.3 * scale, 1.8 * scale), Color = pokemonDef.Accent, Material = Enum.Material.Neon, Parent = model })
			local wingR = makePart({ Size = Vector3.new(2.8 * scale, 0.3 * scale, 1.8 * scale), Color = pokemonDef.Accent, Material = Enum.Material.Neon, Parent = model })
			weldPart(body, wingL, CFrame.new(-2.8 * scale, 1.1 * scale, 0.2 * scale) * CFrame.Angles(0, 0, math.rad(22)))
			weldPart(body, wingR, CFrame.new(2.8 * scale, 1.1 * scale, 0.2 * scale) * CFrame.Angles(0, 0, math.rad(-22)))
		end
	end

	model.PrimaryPart = body
	model.Parent = parent
	return model, body
end

-- ปั้นต้นไม้ประดับ
local function buildTree(pos: Vector3, parent: Instance)
	makePart({ Size = Vector3.new(2.4, 9, 2.4), Position = pos + Vector3.new(0, 4.5, 0), Color = Color3.fromRGB(120, 72, 36), Material = Enum.Material.Wood, Parent = parent })
	makePart({ Size = Vector3.new(8.5, 4.5, 8.5), Position = pos + Vector3.new(0, 10, 0), Color = Color3.fromRGB(34, 197, 94), Parent = parent })
	makePart({ Size = Vector3.new(6.2, 4, 6.2), Position = pos + Vector3.new(0, 13.5, 0), Color = Color3.fromRGB(74, 222, 128), Parent = parent })
	makePart({ Size = Vector3.new(3.5, 3, 3.5), Position = pos + Vector3.new(0, 16.5, 0), Color = Color3.fromRGB(134, 239, 172), Parent = parent })
end

-- ปั้นร้านค้าแผงลอยมีหลังคาลายทาง
local function buildShopStall(pos: Vector3, parent: Instance)
	local counter = makePart({ Size = Vector3.new(12, 3.5, 6), Position = pos + Vector3.new(0, 1.75, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.Wood, Parent = parent })
	makePart({ Size = Vector3.new(12.6, 0.6, 6.6), Position = pos + Vector3.new(0, 3.6, 0), Color = Color3.fromRGB(217, 119, 6), Material = Enum.Material.Wood, Parent = parent })
	for _, xOff in ipairs({ -5.4, 5.4 }) do
		for _, zOff in ipairs({ -2.4, 2.4 }) do
			makePart({ Size = Vector3.new(0.8, 7.5, 0.8), Position = pos + Vector3.new(xOff, 5.5, zOff), Color = Color3.fromRGB(120, 53, 15), Material = Enum.Material.Wood, Parent = parent })
		end
	end
	for i = 0, 5 do
		local c = if i % 2 == 0 then Color3.fromRGB(250, 204, 21) else Color3.fromRGB(248, 250, 252)
		makePart({ Size = Vector3.new(2.2, 0.7, 7.8), Position = pos + Vector3.new(-5.5 + i * 2.2, 9.6, 0), Color = c, Parent = parent })
	end
	addCleanBillboard(counter, UDim2.fromOffset(140, 36), Vector3.new(0, 10.0, 0), "ร้านค้า", Color3.fromRGB(254, 240, 138), 45, Color3.fromRGB(15, 23, 42))
end

-- ปั้นเครื่องลู่วิ่ง 3D ละเอียด (สายพาน ราวจับ แถบไฟ Neon และหน้าจอควบคุม)
local function buildTreadmillMachine(tm: any, pos: Vector3, parent: Instance): BasePart
	local base = makePart({
		Name = "Treadmill_" .. tostring(tm.Level),
		Size = Vector3.new(10, 0.8, 18),
		Position = pos + Vector3.new(0, 0.4, 0),
		Color = Color3.fromRGB(30, 41, 59),
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	makePart({ Size = Vector3.new(7.4, 0.3, 15.6), Position = pos + Vector3.new(0, 0.95, 0.5), Color = Color3.fromRGB(15, 23, 42), Parent = parent })
	for z = -5, 6, 3 do
		makePart({ Size = Vector3.new(6.2, 0.35, 0.5), Position = pos + Vector3.new(0, 0.98, z), Color = tm.Color, Material = Enum.Material.Neon, CanCollide = false, Parent = parent })
	end
	makePart({ Size = Vector3.new(0.7, 0.6, 17.4), Position = pos + Vector3.new(-4.5, 1.0, 0), Color = tm.Color, Material = Enum.Material.Neon, Parent = parent })
	makePart({ Size = Vector3.new(0.7, 0.6, 17.4), Position = pos + Vector3.new(4.5, 1.0, 0), Color = tm.Color, Material = Enum.Material.Neon, Parent = parent })
	makePart({ Size = Vector3.new(0.9, 5.5, 0.9), Position = pos + Vector3.new(-4.2, 3.2, -7.8), Color = Color3.fromRGB(51, 65, 85), Material = Enum.Material.Metal, Parent = parent })
	makePart({ Size = Vector3.new(0.9, 5.5, 0.9), Position = pos + Vector3.new(4.2, 3.2, -7.8), Color = Color3.fromRGB(51, 65, 85), Material = Enum.Material.Metal, Parent = parent })
	local console = makePart({ Size = Vector3.new(9.4, 2.2, 1.2), CFrame = CFrame.new(pos + Vector3.new(0, 5.8, -7.8)) * CFrame.Angles(math.rad(-25), 0, 0), Color = Color3.fromRGB(15, 23, 42), Parent = parent })
	makePart({ Size = Vector3.new(7.6, 1.4, 0.2), CFrame = console.CFrame * CFrame.new(0, 0, 0.65), Color = tm.Color, Material = Enum.Material.Neon, CanCollide = false, Parent = parent })

	addCleanBillboard(console, UDim2.fromOffset(150, 42), Vector3.new(0, 2.6, 0), "ลู่วิ่ง Lv." .. tostring(tm.Level) .. "\n+" .. formatNumber(tm.BaseGainPerSec) .. "/s", Color3.fromRGB(255, 255, 255), 38, Color3.fromRGB(15, 23, 42))
	return base
end

local function updatePlayerWalkSpeed(player: Player)
	local prof = playerProfiles[player]
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not prof or not hum then return end

	local totalSpeed = GameConfig.BASE_START_SPEED + prof.BonusSpeed
	if prof.SlowMode then
		hum.WalkSpeed = math.min(totalSpeed, 28)
	else
		hum.WalkSpeed = math.min(260, 20 + math.sqrt(totalSpeed) * 2.2)
	end
end

local function getEffectiveSpeed(prof: PlayerProfile): number
	return GameConfig.BASE_START_SPEED + prof.BonusSpeed
end

local function getTotalIncomePerSec(prof: PlayerProfile): number
	local sum = 0
	for _, p in ipairs(prof.PenPokemons) do
		sum += p.IncomePerSec
	end
	return sum
end

local function syncPlayerState(player: Player)
	local prof = playerProfiles[player]
	if not prof then return end

	local incList = {}
	local now = os.clock()
	for _, egg in ipairs(prof.IncubatingEggs) do
		local rem = math.max(0, math.ceil((egg.HatchEndTime or now) - now))
		table.insert(incList, {
			Id = egg.Id,
			Name = egg.Tier.Name,
			RarityHint = egg.Tier.RarityHint,
			RemainingSec = rem,
			TotalSec = egg.Tier.HatchSec,
		})
	end

	local penList = {}
	for _, p in ipairs(prof.PenPokemons) do
		table.insert(penList, {
			Uid = p.Uid,
			Name = p.Name,
			Rarity = p.Rarity,
			StageIndex = p.StageIndex,
			IncomePerSec = p.IncomePerSec,
			SlotIndex = p.SlotIndex,
		})
	end

	StateSyncRemote:FireClient(player, {
		Cash = prof.Cash,
		Speed = getEffectiveSpeed(prof),
		IncomePerSec = getTotalIncomePerSec(prof),
		TreadmillLevel = prof.TreadmillLevel,
		ShopMultIndex = prof.ShopMultIndex,
		SlowMode = prof.SlowMode,
		PenLevel = prof.PenLevel,
		MaxSlots = math.min(GameConfig.MAX_PEN_SLOTS, 2 + prof.PenLevel),
		CarryingEggName = if prof.CarriedEgg then prof.CarriedEgg.Tier.Name else nil,
		Incubating = incList,
		PenPokemons = penList,
		Pokedex = prof.Pokedex,
		ResetRemainingSec = math.max(0, math.ceil(nextResetTimestamp - now)),
	})
end

local function broadcastBanner(msg: string, color: Color3?)
	BannerRemote:FireAllClients({
		Text = msg,
		Color = color or Color3.fromRGB(250, 204, 21),
	})
end

-- สร้างแมพขนาดใหญ่พร้อมรายละเอียดฉากทุกด่าน
local function buildWorldMap()
	local mapFolder = Workspace:FindFirstChild("StealPokemonMap")
	if mapFolder then mapFolder:Destroy() end
	mapFolder = Instance.new("Folder")
	mapFolder.Name = "StealPokemonMap"
	mapFolder.Parent = Workspace

	makePart({ Name = "SafeZoneFloor", Size = Vector3.new(220, 4, 140), Position = Vector3.new(0, -2, 30), Color = Color3.fromRGB(74, 222, 128), Material = Enum.Material.Grass, Parent = mapFolder })
	makePart({ Name = "LobbyPath", Size = Vector3.new(34, 0.3, 95), Position = Vector3.new(0, 0.15, 8), Color = Color3.fromRGB(226, 232, 240), Material = Enum.Material.Cobblestone, Parent = mapFolder })
	makePart({ Name = "SafeBorder", Size = Vector3.new(90, 0.4, 2), Position = Vector3.new(0, 0.2, -39), Color = Color3.fromRGB(56, 189, 248), Material = Enum.Material.Neon, Parent = mapFolder })

	makePart({ Size = Vector3.new(6, 22, 140), Position = Vector3.new(-113, 9, 30), Color = Color3.fromRGB(161, 98, 7), Parent = mapFolder })
	makePart({ Size = Vector3.new(6, 22, 140), Position = Vector3.new(113, 9, 30), Color = Color3.fromRGB(161, 98, 7), Parent = mapFolder })
	makePart({ Size = Vector3.new(232, 22, 6), Position = Vector3.new(0, 9, 100), Color = Color3.fromRGB(161, 98, 7), Parent = mapFolder })

	for _, tp in ipairs({ Vector3.new(-98, 0, -25), Vector3.new(98, 0, -25), Vector3.new(-98, 0, 82), Vector3.new(98, 0, 82) }) do
		buildTree(tp, mapFolder)
	end
	buildShopStall(Vector3.new(-32, 0, -24), mapFolder)

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "MainSpawn"
	spawnLoc.Size = Vector3.new(14, 0.6, 14)
	spawnLoc.Position = Vector3.new(0, 0.3, 38)
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Neutral = true
	spawnLoc.Color = Color3.fromRGB(52, 211, 153)
	spawnLoc.Parent = mapFolder

	local penCoords = {
		Vector3.new(-74, 0, 15),
		Vector3.new(-74, 0, 52),
		Vector3.new(-36, 0, 74),
		Vector3.new(74, 0, 15),
		Vector3.new(74, 0, 52),
		Vector3.new(36, 0, 74),
	}

	for idx, center in ipairs(penCoords) do
		local penFloor = makePart({ Name = "PlayerPen_" .. tostring(idx), Size = Vector3.new(30, 0.5, 28), Position = center + Vector3.new(0, 0.25, 0), Color = Color3.fromRGB(34, 197, 94), Parent = mapFolder })

		for _, yH in ipairs({ 1.2, 2.7 }) do
			makePart({ Size = Vector3.new(30, 0.5, 0.6), Position = center + Vector3.new(0, yH, -14), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.Wood, Parent = mapFolder })
			makePart({ Size = Vector3.new(30, 0.5, 0.6), Position = center + Vector3.new(0, yH, 14), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.Wood, Parent = mapFolder })
			makePart({ Size = Vector3.new(0.6, 0.5, 28), Position = center + Vector3.new(-15, yH, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.Wood, Parent = mapFolder })
			makePart({ Size = Vector3.new(0.6, 0.5, 28), Position = center + Vector3.new(15, yH, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.Wood, Parent = mapFolder })
		end
		for _, cx in ipairs({ -15, 0, 15 }) do
			for _, cz in ipairs({ -14, 14 }) do
				makePart({ Size = Vector3.new(1.1, 3.8, 1.1), Position = center + Vector3.new(cx, 1.9, cz), Color = Color3.fromRGB(120, 53, 15), Material = Enum.Material.Wood, Parent = mapFolder })
			end
		end

		local slotParts = {}
		for s = 1, 6 do
			local row = math.floor((s - 1) / 3)
			local col = (s - 1) % 3
			local sp = makePart({
				Name = "Slot_" .. tostring(s),
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 6.8, 6.8),
				CFrame = CFrame.new(center + Vector3.new((col - 1) * 9, 0.65, (row - 0.5) * 10)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(254, 240, 138),
				Parent = mapFolder,
			})
			table.insert(slotParts, sp)
		end

		local sign = makePart({ Size = Vector3.new(12, 3.2, 0.8), Position = center + Vector3.new(0, 4.2, -14.3), Color = Color3.fromRGB(30, 41, 59), Parent = mapFolder })
		local lbl = addCleanBillboard(sign, UDim2.fromOffset(180, 40), Vector3.new(0, 2.2, 0), "คอก #" .. tostring(idx) .. " (ว่าง)", Color3.fromRGB(255, 255, 255), 42, Color3.fromRGB(15, 23, 42))

		table.insert(penPads, { Index = idx, BasePos = center, Owner = nil, FloorPart = penFloor, Label = lbl, SlotParts = slotParts })
	end

	for i, tm in ipairs(GameConfig.TREADMILLS) do
		local tmPos = Vector3.new(-30 + (i - 1) * 15, 0, 10)
		local pad = buildTreadmillMachine(tm, tmPos, mapFolder)
		table.insert(treadmillPads, { Level = tm.Level, Part = pad })
	end

	for _, st in ipairs(GameConfig.STAGES) do
		local len = math.abs(st.ZEnd - st.ZStart)
		local midZ = (st.ZStart + st.ZEnd) * 0.5
		local floorMat = if st.Index == 1 then Enum.Material.Grass elseif st.Index == 2 then Enum.Material.Ice elseif st.Index == 3 then Enum.Material.Slate else Enum.Material.Sandstone

		makePart({ Name = "StageFloor_" .. tostring(st.Index), Size = Vector3.new(90, 4, len), Position = Vector3.new(0, -2, midZ), Color = st.FloorColor, Material = floorMat, Parent = mapFolder })
		makePart({ Size = Vector3.new(6, 24, len), Position = Vector3.new(-48, 10, midZ), Color = st.WallColor, Parent = mapFolder })
		makePart({ Size = Vector3.new(6, 24, len), Position = Vector3.new(48, 10, midZ), Color = st.WallColor, Parent = mapFolder })

		makePart({ Size = Vector3.new(5, 22, 5), Position = Vector3.new(-42, 11, st.ZStart), Color = st.WallColor, Parent = mapFolder })
		makePart({ Size = Vector3.new(5, 22, 5), Position = Vector3.new(42, 11, st.ZStart), Color = st.WallColor, Parent = mapFolder })
		local arch = makePart({ Size = Vector3.new(90, 3.2, 3.5), Position = Vector3.new(0, 21, st.ZStart), Color = st.WallColor, Material = Enum.Material.Neon, Parent = mapFolder })
		addCleanBillboard(arch, UDim2.fromOffset(240, 48), Vector3.new(0, 3.8, 0), tostring(st.Name) .. " (x" .. string.format("%.1f", st.IncomeMult) .. ")", Color3.fromRGB(250, 204, 21), 85, Color3.fromRGB(15, 23, 42))

		for z = st.ZStart - 20, st.ZEnd + 20, -32 do
			for _, side in ipairs({ -41, 41 }) do
				if st.Index == 1 then
					buildTree(Vector3.new(side, 0, z), mapFolder)
				elseif st.Index == 2 then
					makeWedge({ Size = Vector3.new(4, 11, 4), CFrame = CFrame.new(side, 5, z) * CFrame.Angles(0, math.rad(side > 0 and 90 or -90), 0), Color = Color3.fromRGB(56, 189, 248), Material = Enum.Material.Neon, Parent = mapFolder })
				elseif st.Index == 3 then
					makePart({ Size = Vector3.new(8, 0.4, 12), Position = Vector3.new(side * 0.92, 0.2, z), Color = Color3.fromRGB(249, 115, 22), Material = Enum.Material.Neon, CanCollide = false, Parent = mapFolder })
					makePart({ Size = Vector3.new(4, 12, 4), Position = Vector3.new(side, 6, z), Color = Color3.fromRGB(30, 41, 59), Material = Enum.Material.Slate, Parent = mapFolder })
				else
					makePart({ Size = Vector3.new(4.5, 16, 4.5), Position = Vector3.new(side, 8, z), Color = Color3.fromRGB(234, 179, 8), Material = Enum.Material.Sandstone, Parent = mapFolder })
					makePart({ Size = Vector3.new(6, 1.5, 6), Position = Vector3.new(side, 16.5, z), Color = Color3.fromRGB(250, 204, 21), Material = Enum.Material.Neon, Parent = mapFolder })
				end
			end
		end
	end

	makePart({ Size = Vector3.new(102, 24, 6), Position = Vector3.new(0, 10, -503), Color = Color3.fromRGB(161, 98, 7), Parent = mapFolder })
end

local function pickWeightedIndex(weights: { number }): number
	local total = 0
	for _, w in ipairs(weights) do total += w end
	local r = math.random() * total
	local acc = 0
	for i, w in ipairs(weights) do
		acc += w
		if r <= acc then return i end
	end
	return 1
end

local function rollPokemonForBall(tier: any): any
	local order = { "Common", "Rare", "Epic", "Legendary", "Mythical" }
	local wList = {
		tier.Weights.Common or 0,
		tier.Weights.Rare or 0,
		tier.Weights.Epic or 0,
		tier.Weights.Legendary or 0,
		tier.Weights.Mythical or 0,
	}
	local chosenRarity = order[pickWeightedIndex(wList)]
	local pool = {}
	for _, p in ipairs(GameConfig.POKEMON_ROSTER) do
		if p.Rarity == chosenRarity then
			table.insert(pool, p)
		end
	end
	if #pool == 0 then return GameConfig.POKEMON_ROSTER[1] end
	return pool[math.random(1, #pool)]
end

local function placePokemonInPen(player: Player, penPoke: PenPokemon)
	local prof = playerProfiles[player]
	if not prof then return end
	local pen = penPads[prof.PenIndex]
	if not pen then return end
	local slotPart = pen.SlotParts[penPoke.SlotIndex]
	if not slotPart then return end

	local pDef = GameConfig.POKEMON_ROSTER[1]
	for _, item in ipairs(GameConfig.POKEMON_ROSTER) do
		if item.Id == penPoke.PokemonId then
			pDef = item
			break
		end
	end

	local m, body = buildPokemonModel(pDef, slotPart.Position + Vector3.new(0, 2.3, 0), 0.78, Workspace, false)
	local rInfo = GameConfig.RARITIES[penPoke.Rarity]
	addCleanBillboard(body, UDim2.fromOffset(150, 42), Vector3.new(0, 3.6, 0), tostring(penPoke.Name) .. "\n+$" .. formatNumber(penPoke.IncomePerSec) .. "/s", rInfo.Color, 26, Color3.fromRGB(15, 23, 42))
	penPoke.Model = m
end

local function dropCarriedEggAt(player: Player, dropPos: Vector3)
	local prof = playerProfiles[player]
	if not prof or not prof.CarriedEgg then return end

	local egg = prof.CarriedEgg
	prof.CarriedEgg = nil
	egg.Carrier = nil
	egg.State = "WORLD"

	for _, w in ipairs(egg.CorePart:GetChildren()) do
		if w.Name == "CarryWeld" then w:Destroy() end
	end
	egg.CorePart.Anchored = true
	local targetPos = Vector3.new(dropPos.X, egg.Tier.Size.Y * 0.5 + 0.3, math.min(dropPos.Z, -44))
	egg.Model:PivotTo(CFrame.new(targetPos))
	egg.Prompt.Enabled = true
	syncPlayerState(player)
end

-- สร้างไข่ (Pokeball) + โปเกม่อนยามเฝ้าไข่ (แก้ KeyboardKeyCode เรียบร้อย)
local function spawnEggWithGuard(stage: any, pos: Vector3)
	eggSerial += 1
	local eggId = "Egg_" .. tostring(eggSerial)
	local ballIdx = pickWeightedIndex(stage.BallWeights)
	local tier = GameConfig.POKEBALL_TIERS[ballIdx]

	local eggPos = pos + Vector3.new(0, tier.Size.Y * 0.5, 0)
	local model, core = buildPokeballModel(tier, eggPos, Workspace)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "เก็บ " .. tostring(tier.Name)
	prompt.ObjectText = tostring(tier.RarityHint) .. " • ฟัก " .. tostring(tier.HatchSec) .. " วิ"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.15
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.ClickablePrompt = true
	prompt.Parent = core

	local guardDef = GameConfig.POKEMON_ROSTER[7]
	for _, p in ipairs(GameConfig.POKEMON_ROSTER) do
		if p.Rarity == tier.RarityHint then
			guardDef = p
			break
		end
	end
	local guardHome = pos + Vector3.new(0, 2.7, -6.5)
	local guardModel, guardRoot = buildPokemonModel(guardDef, guardHome, 1.35, Workspace, true)
	local statusLbl = addCleanBillboard(guardRoot, UDim2.fromOffset(130, 32), Vector3.new(0, 4.6, 0), "Zzz...", Color3.fromRGB(147, 197, 253), 36, Color3.fromRGB(15, 23, 42))

	local guardData: GuardData = {
		Model = guardModel,
		Root = guardRoot,
		HomePos = guardHome,
		StatusLbl = statusLbl,
		AwakeUntil = 0,
		TargetPlayer = nil,
		Speed = stage.GuardSpeed,
		LastKnockback = {},
	}
	table.insert(worldGuards, guardData)

	local eggData: ActiveEggData = {
		Id = eggId,
		Model = model,
		CorePart = core,
		Prompt = prompt,
		Tier = tier,
		Stage = stage,
		HomePos = eggPos,
		Guard = guardData,
		State = "WORLD",
		Carrier = nil,
		HatchEndTime = nil,
	}
	worldEggs[eggId] = eggData

	prompt.Triggered:Connect(function(player: Player)
		local prof = playerProfiles[player]
		if not prof or eggData.State ~= "WORLD" then return end
		if prof.CarriedEgg ~= nil then
			BannerRemote:FireClient(player, { Text = "คุณถือไข่อยู่แล้ว! รีบวิ่งกลับคอกก่อน!", Color = Color3.fromRGB(248, 113, 113) })
			return
		end

		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp then return end

		eggData.State = "CARRIED"
		eggData.Carrier = player
		prof.CarriedEgg = eggData
		prompt.Enabled = false

		core.Anchored = false
		eggData.Model:PivotTo(hrp.CFrame * CFrame.new(0, 3.6, 0))
		local carryWeld = Instance.new("WeldConstraint")
		carryWeld.Name = "CarryWeld"
		carryWeld.Part0 = hrp
		carryWeld.Part1 = core
		carryWeld.Parent = core

		guardData.AwakeUntil = os.clock() + 20
		guardData.TargetPlayer = player
		statusLbl.Text = "วิ่ง!!"
		statusLbl.TextColor3 = Color3.fromRGB(254, 202, 202)
		statusLbl.BackgroundColor3 = Color3.fromRGB(185, 28, 28)

		syncPlayerState(player)
	end)
end

local function resetAllStages()
	for id, egg in pairs(worldEggs) do
		if egg.State == "WORLD" or egg.State == "CARRIED" then
			if egg.Carrier and playerProfiles[egg.Carrier] then
				playerProfiles[egg.Carrier].CarriedEgg = nil
			end
			if egg.Model then egg.Model:Destroy() end
			worldEggs[id] = nil
		end
	end

	for _, g in ipairs(worldGuards) do
		if g.Model then g.Model:Destroy() end
	end
	table.clear(worldGuards)

	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and hrp.Position.Z < -38 then
			hrp.CFrame = CFrame.new(0, 4, 38)
		end
		syncPlayerState(plr)
	end

	for _, st in ipairs(GameConfig.STAGES) do
		for i = 1, 5 do
			local rx = math.random(-32, 32)
			local rz = math.random(st.ZEnd + 16, st.ZStart - 16)
			spawnEggWithGuard(st, Vector3.new(rx, 0, rz))
		end
	end

	nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
	broadcastBanner("รีเซ็ตไข่ทั้งหมดในด่านแล้ว! รีบวิ่งไปขโมยโปเกบอล!", Color3.fromRGB(250, 204, 21))
end

ActionRemote.OnServerEvent:Connect(function(player: Player, action: string)
	local prof = playerProfiles[player]
	if not prof then return end

	if action == "BuyTreadmill" then
		local nextLv = prof.TreadmillLevel + 1
		local tm = GameConfig.TREADMILLS[nextLv]
		if tm and prof.Cash >= tm.UnlockCost then
			prof.Cash -= tm.UnlockCost
			prof.TreadmillLevel = nextLv
		end
	elseif action == "BuyShopItem" then
		local nextIdx = prof.ShopMultIndex + 1
		local item = GameConfig.SHOP_ITEMS[nextIdx]
		if item and prof.Cash >= item.Cost then
			prof.Cash -= item.Cost
			prof.ShopMultIndex = nextIdx
		end
	elseif action == "UpgradePen" then
		local cost = 500 * (4 ^ (prof.PenLevel - 1))
		if prof.PenLevel < 4 and prof.Cash >= cost then
			prof.Cash -= cost
			prof.PenLevel += 1
		end
	elseif action == "ToggleSlowMode" then
		prof.SlowMode = not prof.SlowMode
		updatePlayerWalkSpeed(player)
	elseif action == "DropEgg" then
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and prof.CarriedEgg then
			dropCarriedEggAt(player, hrp.Position)
		end
	end

	syncPlayerState(player)
end)

local lastSecondTick = os.clock()

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()

	if now >= nextResetTimestamp then
		resetAllStages()
	end

	for _, g in ipairs(worldGuards) do
		if g.Root and g.Root.Parent then
			local target = g.TargetPlayer
			local tChar = target and target.Character
			local tHrp = tChar and tChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			local tProf = target and playerProfiles[target]

			if target and tHrp and tProf and tProf.CarriedEgg and tProf.CarriedEgg.Guard == g and now < g.AwakeUntil and tHrp.Position.Z < -38 then
				local targetFlat = Vector3.new(tHrp.Position.X, g.HomePos.Y, tHrp.Position.Z)
				local delta = targetFlat - g.Root.Position
				local dist = delta.Magnitude

				if dist > 0.2 then
					local step = math.min(dist, g.Speed * dt)
					local nextPos = g.Root.Position + delta.Unit * step
					local bobY = math.abs(math.sin(now * 14)) * 0.8
					g.Model:PivotTo(CFrame.lookAt(nextPos + Vector3.new(0, bobY, 0), targetFlat + Vector3.new(0, bobY, 0)))
				end

				if dist <= 5.5 and (now - (g.LastKnockback[target.UserId] or 0)) > 1.5 then
					g.LastKnockback[target.UserId] = now
					local dropPos = tHrp.Position
					dropCarriedEggAt(target, dropPos)

					local pushDir = (Vector3.new(0, 0, 1) + Vector3.new((math.random() - 0.5) * 0.4, 0, 0)).Unit
					tHrp.AssemblyLinearVelocity = pushDir * 120 + Vector3.new(0, 50, 0)

					g.AwakeUntil = 0
					g.TargetPlayer = nil
					g.Model:PivotTo(CFrame.new(g.HomePos))
					g.StatusLbl.Text = "Zzz..."
					g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
					g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
				end
			else
				if (g.Root.Position - g.HomePos).Magnitude > 0.5 then
					g.Model:PivotTo(CFrame.new(g.HomePos))
				end
				g.AwakeUntil = 0
				g.TargetPlayer = nil
				g.StatusLbl.Text = "Zzz..."
				g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
				g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
			end
		end
	end

	for plr, prof in pairs(playerProfiles) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			if hum.MoveDirection.Magnitude > 0.1 then
				for _, tmPad in ipairs(treadmillPads) do
					local rel = tmPad.Part.CFrame:PointToObjectSpace(hrp.Position)
					if math.abs(rel.X) <= 5.5 and math.abs(rel.Z) <= 9.5 and math.abs(rel.Y) <= 5 then
						local useLv = math.min(prof.TreadmillLevel, tmPad.Level)
						local tmCfg = GameConfig.TREADMILLS[useLv]
						local mult = if prof.ShopMultIndex > 0 then GameConfig.SHOP_ITEMS[prof.ShopMultIndex].Mult else 1.0
						prof.BonusSpeed += (tmCfg.BaseGainPerSec * mult) * dt
						updatePlayerWalkSpeed(plr)
						break
					end
				end
			end

			if prof.CarriedEgg and hrp.Position.Z > -38 then
				local maxSlots = math.min(GameConfig.MAX_PEN_SLOTS, 2 + prof.PenLevel)
				local usedSlots = #prof.IncubatingEggs + #prof.PenPokemons
				if usedSlots < maxSlots then
					local egg = prof.CarriedEgg
					prof.CarriedEgg = nil
					egg.Carrier = nil
					egg.State = "INCUBATING"
					egg.HatchEndTime = now + egg.Tier.HatchSec

					for _, w in ipairs(egg.CorePart:GetChildren()) do
						if w.Name == "CarryWeld" then w:Destroy() end
					end
					egg.CorePart.Anchored = true

					local pen = penPads[prof.PenIndex]
					local slotIdx = usedSlots + 1
					local slotPart = pen and pen.SlotParts[slotIdx]
					if slotPart then
						egg.Model:PivotTo(CFrame.new(slotPart.Position + Vector3.new(0, egg.Tier.Size.Y * 0.5 + 0.4, 0)))
					end

					table.insert(prof.IncubatingEggs, egg)
					syncPlayerState(plr)
				end
			end
		end
	end

	if now - lastSecondTick >= 1.0 then
		lastSecondTick = now
		for plr, prof in pairs(playerProfiles) do
			local income = getTotalIncomePerSec(prof)
			if income > 0 then
				prof.Cash += income
			end

			for i = #prof.IncubatingEggs, 1, -1 do
				local egg = prof.IncubatingEggs[i]
				if now >= (egg.HatchEndTime or 0) then
					table.remove(prof.IncubatingEggs, i)
					if egg.Model then egg.Model:Destroy() end
					worldEggs[egg.Id] = nil

					local rolled = rollPokemonForBall(egg.Tier)
					local rInfo = GameConfig.RARITIES[rolled.Rarity]
					local finalIncome = math.floor(rInfo.BaseIncome * egg.Stage.IncomeMult)

					prof.Pokedex[rolled.Id] = (prof.Pokedex[rolled.Id] or 0) + 1
					local newPoke: PenPokemon = {
						Uid = tostring(os.clock()) .. "_" .. rolled.Id,
						PokemonId = rolled.Id,
						Name = rolled.Name,
						Rarity = rolled.Rarity,
						StageIndex = egg.Stage.Index,
						IncomePerSec = finalIncome,
						Model = nil,
						SlotIndex = #prof.PenPokemons + 1,
					}
					table.insert(prof.PenPokemons, newPoke)
					placePokemonInPen(plr, newPoke)

					if rolled.Rarity == "Legendary" or rolled.Rarity == "Mythical" then
						broadcastBanner(tostring(plr.Name) .. " ฟักได้ [" .. tostring(rolled.Rarity) .. "] " .. tostring(rolled.Name) .. "!", rInfo.Color)
					end
				end
			end

			syncPlayerState(plr)
		end
	end
end)

Players.PlayerAdded:Connect(function(player: Player)
	local assignedPen = 1
	for idx, pad in ipairs(penPads) do
		if pad.Owner == nil then
			pad.Owner = player
			pad.Label.Text = "คอกของ " .. player.Name
			assignedPen = idx
			break
		end
	end

	playerProfiles[player] = {
		Cash = 0,
		BonusSpeed = 0,
		TreadmillLevel = 1,
		ShopMultIndex = 0,
		SlowMode = false,
		PenLevel = 1,
		CarriedEgg = nil,
		IncubatingEggs = {},
		PenPokemons = {},
		Pokedex = {},
		PenIndex = assignedPen,
	}

	player.CharacterAdded:Connect(function(char: Model)
		local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		if hrp then
			task.defer(function()
				if hrp.Parent then
					hrp.CFrame = CFrame.new(0, 4, 38)
				end
			end)
		end
		updatePlayerWalkSpeed(player)
	end)

	syncPlayerState(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	local prof = playerProfiles[player]
	if prof then
		if prof.CarriedEgg then
			dropCarriedEggAt(player, Vector3.new(0, 2, -55))
		end
		for _, p in ipairs(prof.PenPokemons) do
			if p.Model then p.Model:Destroy() end
		end
		for _, egg in ipairs(prof.IncubatingEggs) do
			if egg.Model then egg.Model:Destroy() end
		end
		local pad = penPads[prof.PenIndex]
		if pad and pad.Owner == player then
			pad.Owner = nil
			pad.Label.Text = "คอก #" .. tostring(pad.Index) .. " (ว่าง)"
		end
	end
	playerProfiles[player] = nil
end)

buildWorldMap()
resetAllStages()
