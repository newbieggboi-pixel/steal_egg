--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ModelBuilder = require(Shared:WaitForChild("ModelBuilder"))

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
local HatchAnimRemote = getOrCreateRemote("HatchAnim")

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
	ReadyToOpen: boolean,
	OpenPrompt: ProximityPrompt?,
}

type GuardData = {
	StageIndex: number,
	Model: Model,
	Root: BasePart,
	HomePos: Vector3,
	MinZ: number,
	MaxZ: number,
	StatusLbl: TextLabel,
	AwakeUntil: number,
	TargetPlayer: Player?,
	ChaseQueue: { Player },
	Speed: number,
	KickPower: number,
	LastKnockback: { [number]: number },
}

type OwnedPokemon = {
	Uid: string,
	PokemonId: string,
	Name: string,
	Rarity: string,
	StageIndex: number,
	IncomePerSec: number,
	InPen: boolean,
	SlotIndex: number?,
	Model: Model?,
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
	AllPokemons: { OwnedPokemon },
	Pokedex: { [string]: number },
	PenIndex: number,
	PenCenter: Vector3,
	TreadmillCenter: Vector3,
	TreadmillPrompt: ProximityPrompt?,
	ActiveTreadmillPlayer: Player?,
	LastTreadmillNotify: number,
	LastStageBlockNotify: number,
	LastCircleOpen: string?,
}

local playerProfiles: { [Player]: PlayerProfile } = {}
local worldEggs: { [string]: ActiveEggData } = {}
local worldGuards: { GuardData } = {}
local penPads: { {
	Index: number,
	BasePos: Vector3,
	TreadmillPos: Vector3,
	Owner: Player?,
	FloorPart: BasePart,
	Label: TextLabel,
	SlotParts: { BasePart },
} } = {}

local shopCirclePos = Vector3.new(-42, 0.25, -42)
local fusionCirclePos = Vector3.new(42, 0.25, -42)
local nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
local eggSerial = 0
local pokeSerial = 0

local RARITY_ORDER = { "Common", "Rare", "Epic", "Legendary", "Mythical" }

local STAGE_ARCH_KEYS = {
	[1] = "StageArch_Meadow",
	[2] = "StageArch_Glacier",
	[3] = "StageArch_Magma",
	[4] = "StageArch_GoldenRuins",
	[5] = "StageArch_GoldenRuins",
	[6] = "StageArch_Meadow",
	[7] = "StageArch_Glacier",
	[8] = "StageArch_Magma",
	[9] = "StageArch_GoldenRuins",
}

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
	lbl.BackgroundTransparency = if bgColor then 0.22 else 1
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

local function setPokeballPedestalVisible(model: Model, visible: boolean)
	local trans = if visible then 0 else 1
	for _, child in ipairs(model:GetDescendants()) do
		if child:IsA("BasePart") and string.sub(child.Name, 1, 8) == "Pedestal" then
			child.Transparency = trans
		end
	end
end

local function getEffectiveSpeed(prof: PlayerProfile): number
	return GameConfig.BASE_START_SPEED + prof.BonusSpeed
end

local function updatePlayerWalkSpeed(player: Player)
	local prof = playerProfiles[player]
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not prof or not hum then return end

	local totalSpeed = getEffectiveSpeed(prof)
	if prof.SlowMode then
		hum.WalkSpeed = math.min(totalSpeed, 28)
	else
		hum.WalkSpeed = math.min(340, 24 + math.sqrt(totalSpeed) * 2.6)
	end
end

local function getUnlockedStageIndex(prof: PlayerProfile): number
	local spd = getEffectiveSpeed(prof)
	local unlocked = 1
	for _, st in ipairs(GameConfig.STAGES) do
		if spd >= st.RequiredSpeed then
			unlocked = st.Index
		end
	end
	return unlocked
end

local function getStageAtZ(zPos: number): any
	for _, st in ipairs(GameConfig.STAGES) do
		if zPos <= st.ZStart and zPos >= st.ZEnd then
			return st
		end
	end
	return nil
end

local function getTotalIncomePerSec(prof: PlayerProfile): number
	local sum = 0
	for _, p in ipairs(prof.AllPokemons) do
		if p.InPen then
			sum += p.IncomePerSec
		end
	end
	return sum
end

local function getMaxPenSlots(prof: PlayerProfile): number
	return math.min(GameConfig.MAX_PEN_SLOTS, 2 + prof.PenLevel)
end

local function notifyPlayer(player: Player, msg: string, color: Color3?)
	BannerRemote:FireClient(player, {
		Text = msg,
		Color = color or Color3.fromRGB(250, 204, 21),
	})
end

local function broadcastBanner(msg: string, color: Color3?)
	BannerRemote:FireAllClients({
		Text = msg,
		Color = color or Color3.fromRGB(250, 204, 21),
	})
end

local function rollPokemonByRarity(rarityName: string): any
	local pool = {}
	for _, p in ipairs(GameConfig.POKEMON_ROSTER) do
		if p.Rarity == rarityName then
			table.insert(pool, p)
		end
	end
	if #pool == 0 then return GameConfig.POKEMON_ROSTER[1] end
	return pool[math.random(1, #pool)]
end

local function rollPokemonForBall(tier: any): any
	local wList = {
		tier.Weights.Common or 0,
		tier.Weights.Rare or 0,
		tier.Weights.Epic or 0,
		tier.Weights.Legendary or 0,
		tier.Weights.Mythical or 0,
	}
	local total = 0
	for _, w in ipairs(wList) do total += w end
	local r = math.random() * total
	local acc = 0
	local chosenRarity = "Common"
	for i, w in ipairs(wList) do
		acc += w
		if r <= acc then
			chosenRarity = RARITY_ORDER[i]
			break
		end
	end
	return rollPokemonByRarity(chosenRarity)
end

local function hatchIncubatingEgg(player: Player, eggIndex: number)
	local prof = playerProfiles[player]
	if not prof then return end
	local egg = prof.IncubatingEggs[eggIndex]
	if not egg or not egg.ReadyToOpen then return end

	table.remove(prof.IncubatingEggs, eggIndex)
	if egg.OpenPrompt then egg.OpenPrompt:Destroy() end
	if egg.Model then egg.Model:Destroy() end
	worldEggs[egg.Id] = nil

	local rolled = rollPokemonForBall(egg.Tier)
	local rInfo = GameConfig.RARITIES[rolled.Rarity]
	local finalIncome = math.floor(rInfo.BaseIncome * egg.Stage.IncomeMult)

	prof.Pokedex[rolled.Id] = (prof.Pokedex[rolled.Id] or 0) + 1
	pokeSerial += 1

	local inPenCount = 0
	for _, p in ipairs(prof.AllPokemons) do
		if p.InPen then inPenCount += 1 end
	end
	local canPlaceInPen = (#prof.IncubatingEggs + inPenCount) < getMaxPenSlots(prof)

	table.insert(prof.AllPokemons, {
		Uid = "Poke_" .. tostring(pokeSerial),
		PokemonId = rolled.Id,
		Name = rolled.Name,
		Rarity = rolled.Rarity,
		StageIndex = egg.Stage.Index,
		IncomePerSec = finalIncome,
		InPen = canPlaceInPen,
		SlotIndex = nil,
		Model = nil,
	})

	-- ส่งอนิเมชั่นฟักไข่ (เงาดำก่อน แล้วเฉลยโปเกม่อนพร้อมแสงสี)
	HatchAnimRemote:FireClient(player, {
		PokemonId = rolled.Id,
		Name = rolled.Name,
		Rarity = rolled.Rarity,
		IncomePerSec = finalIncome,
		ColorHex = {
			math.floor(rInfo.Color.R * 255),
			math.floor(rInfo.Color.G * 255),
			math.floor(rInfo.Color.B * 255),
		},
	})

	if rolled.Rarity == "Legendary" or rolled.Rarity == "Mythical" then
		broadcastBanner(tostring(player.Name) .. " ฟักได้ [" .. tostring(rolled.Rarity) .. "] " .. tostring(rolled.Name) .. "!", rInfo.Color)
	end
end

local function rebuildPenVisuals(player: Player)
	local prof = playerProfiles[player]
	if not prof then return end
	local pen = penPads[prof.PenIndex]
	if not pen then return end

	for _, p in ipairs(prof.AllPokemons) do
		if p.Model then
			p.Model:Destroy()
			p.Model = nil
		end
		if not p.InPen then
			p.SlotIndex = nil
		end
	end

	local nextSlot = 1
	for idx, egg in ipairs(prof.IncubatingEggs) do
		local slotPart = pen.SlotParts[nextSlot]
		if slotPart then
			local halfH = (egg.Tier.Size.Y * 0.5) * 1.18
			egg.Model:PivotTo(CFrame.new(slotPart.Position + Vector3.new(0, halfH + 0.35, 0)))
			if egg.ReadyToOpen and not egg.OpenPrompt then
				local op = Instance.new("ProximityPrompt")
				op.ActionText = "เปิดไข่ " .. tostring(egg.Tier.Name)
				op.ObjectText = "พร้อมฟักแล้ว! กด E"
				op.KeyboardKeyCode = Enum.KeyCode.E
				op.HoldDuration = 0.08
				op.MaxActivationDistance = 14
				op.RequiresLineOfSight = false
				op.ClickablePrompt = true
				op.Parent = egg.CorePart
				op.Triggered:Connect(function(triggerPlr: Player)
					if triggerPlr == player then
						for i, item in ipairs(prof.IncubatingEggs) do
							if item == egg then
								hatchIncubatingEgg(player, i)
								rebuildPenVisuals(player)
								break
							end
						end
					end
				end)
				egg.OpenPrompt = op
			elseif egg.OpenPrompt then
				egg.OpenPrompt.Enabled = egg.ReadyToOpen
			end
		end
		nextSlot += 1
	end

	for _, p in ipairs(prof.AllPokemons) do
		if p.InPen then
			local slotPart = pen.SlotParts[nextSlot]
			if slotPart then
				p.SlotIndex = nextSlot
				local spawnPos = slotPart.Position + Vector3.new(0, 0.35, 0)
				local m, root = ModelBuilder.BuildPokemon(p.PokemonId, spawnPos, 1.05, Workspace)
				local rInfo = GameConfig.RARITIES[p.Rarity]
				addCleanBillboard(root, UDim2.fromOffset(155, 42), Vector3.new(0, 5.4, 0), tostring(p.Name) .. "\n+$" .. formatNumber(p.IncomePerSec) .. "/s", rInfo.Color, 30, Color3.fromRGB(15, 23, 42))
				p.Model = m
				nextSlot += 1
			else
				p.InPen = false
				p.SlotIndex = nil
			end
		end
	end
end

local function syncPlayerState(player: Player)
	local prof = playerProfiles[player]
	if not prof then return end

	local incList = {}
	local now = os.clock()
	local readyCount = 0
	for _, egg in ipairs(prof.IncubatingEggs) do
		local rem = math.max(0, math.ceil((egg.HatchEndTime or now) - now))
		if egg.ReadyToOpen then readyCount += 1 end
		table.insert(incList, {
			Id = egg.Id,
			Name = egg.Tier.Name,
			RarityHint = egg.Tier.RarityHint,
			RemainingSec = rem,
			TotalSec = egg.Tier.HatchSec,
			ReadyToOpen = egg.ReadyToOpen,
		})
	end

	local penList = {}
	local bagList = {}
	for _, p in ipairs(prof.AllPokemons) do
		local entry = {
			Uid = p.Uid,
			Name = p.Name,
			Rarity = p.Rarity,
			StageIndex = p.StageIndex,
			IncomePerSec = p.IncomePerSec,
			InPen = p.InPen,
		}
		if p.InPen then
			table.insert(penList, entry)
		else
			table.insert(bagList, entry)
		end
	end

	-- ตรวจระยะยามที่ใกล้ผู้เล่นถือไข่ที่สุด เพื่อทำขอบจอแดงเตือนภัย
	local nearestGuardDist = 999
	local guardChasingYou = false
	if prof.CarriedEgg then
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			for _, g in ipairs(worldGuards) do
				if g.TargetPlayer == player and g.Root and g.Root.Parent then
					guardChasingYou = true
					local d = (g.Root.Position - hrp.Position).Magnitude
					if d < nearestGuardDist then
						nearestGuardDist = d
					end
				end
			end
		end
	end

	local stageAtPos = 0
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		local st = getStageAtZ(hrp.Position.Z)
		if st then stageAtPos = st.Index end
	end

	StateSyncRemote:FireClient(player, {
		Cash = prof.Cash,
		Speed = getEffectiveSpeed(prof),
		IncomePerSec = getTotalIncomePerSec(prof),
		TreadmillLevel = prof.TreadmillLevel,
		ShopMultIndex = prof.ShopMultIndex,
		SlowMode = prof.SlowMode,
		PenLevel = prof.PenLevel,
		MaxSlots = getMaxPenSlots(prof),
		UnlockedStage = getUnlockedStageIndex(prof),
		CurrentStage = stageAtPos,
		CarryingEggName = if prof.CarriedEgg then prof.CarriedEgg.Tier.Name else nil,
		CarryingEggStage = if prof.CarriedEgg and prof.CarriedEgg.Stage then prof.CarriedEgg.Stage.Name else nil,
		GuardChasing = guardChasingYou,
		NearestGuardDist = nearestGuardDist,
		OnOwnTreadmill = prof.ActiveTreadmillPlayer == player,
		ReadyEggsCount = readyCount,
		Incubating = incList,
		PenPokemons = penList,
		BagPokemons = bagList,
		Pokedex = prof.Pokedex,
		ResetRemainingSec = math.max(0, math.ceil(nextResetTimestamp - now)),
	})
end

local function buildCheckeredCliffWall(pos: Vector3, length: number, height: number, isAlongZ: boolean, c1: Color3, c2: Color3, topCapColor: Color3, parent: Instance)
	local segLen = 36
	local count = math.max(1, math.floor(length / segLen))
	local actualSeg = length / count
	local rows = 3
	local rowH = height / rows

	for i = 1, count do
		local offsetAlong = -length * 0.5 + actualSeg * (i - 0.5)
		for r = 1, rows do
			local yPos = pos.Y + rowH * (r - 0.5)
			local col = if (i + r) % 2 == 0 then c1 else c2
			local sz = if isAlongZ then Vector3.new(10, rowH, actualSeg) else Vector3.new(actualSeg, rowH, 10)
			local p = if isAlongZ then Vector3.new(pos.X, yPos, pos.Z + offsetAlong) else Vector3.new(pos.X + offsetAlong, yPos, pos.Z)
			makePart({ Size = sz, Position = p, Color = col, Material = Enum.Material.SmoothPlastic, Parent = parent })
		end
	end

	local capSz = if isAlongZ then Vector3.new(12, 2.4, length + 2) else Vector3.new(length + 2, 2.4, 12)
	makePart({ Size = capSz, Position = Vector3.new(pos.X, pos.Y + height + 1.2, pos.Z), Color = topCapColor, Material = Enum.Material.Grass, Parent = parent })
end

-- สร้างพุ่มไม้และต้นเบอรี่ตกแต่งรอบล็อบบี้และด่าน
local function buildBerryBush(pos: Vector3, berryColor: Color3, scale: number, parent: Instance)
	local f = Instance.new("Model")
	f.Name = "BerryBush"
	f.Parent = parent

	local mainBush = makePart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(5.2, 3.2, 5.0) * scale,
		Position = pos + Vector3.new(0, 1.5 * scale, 0),
		Color = Color3.fromRGB(34, 197, 94),
		CanCollide = false,
		Parent = f,
	})
	local topBush = makePart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3.6, 2.4, 3.6) * scale,
		Position = pos + Vector3.new(0.4 * scale, 2.5 * scale, -0.3 * scale),
		Color = Color3.fromRGB(74, 222, 128),
		CanCollide = false,
		Parent = f,
	})
	for _, bOff in ipairs({
		Vector3.new(-1.3, 1.8, -1.6),
		Vector3.new(1.4, 1.6, -1.5),
		Vector3.new(0.2, 2.4, -1.7),
		Vector3.new(-0.9, 1.4, 1.6),
	}) do
		makePart({
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.75, 0.75, 0.75) * scale,
			Position = pos + bOff * scale,
			Color = berryColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = f,
		})
	end
end

-- สร้างวงกลมเรืองแสงใต้ร้านค้าและตู้ฟิวชั่น
local function buildGlowCirclePad(name: string, pos: Vector3, radius: number, color: Color3, labelText: string, parent: Instance)
	makePart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.45, radius * 2, radius * 2),
		CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = parent,
	})
	makePart({
		Name = name .. "_Inner",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, radius * 1.45, radius * 1.45),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(15, 23, 42),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = parent,
	})
	addCleanBillboard(parent, UDim2.fromOffset(180, 36), pos + Vector3.new(0, 2.2, 0), labelText, color, 45, Color3.fromRGB(15, 23, 42))
end

local function buildWorldMap()
	local mapFolder = Workspace:FindFirstChild("StealPokemonMap")
	if mapFolder then mapFolder:Destroy() end
	mapFolder = Instance.new("Folder")
	mapFolder.Name = "StealPokemonMap"
	mapFolder.Parent = Workspace

	-- 1. โซนปลอดภัยล็อบบี้ขนาดใหญ่พิเศษ (กว้าง 420 x ยาว 260 studs)
	makePart({ Name = "SafeZoneFloor", Size = Vector3.new(420, 6, 260), Position = Vector3.new(0, -3, 55), Color = Color3.fromRGB(74, 222, 128), Material = Enum.Material.Grass, Parent = mapFolder })
	-- ชั้นหิมะ/พรมหิมะบางๆ ประดับรอบล็อบบี้และทางเดิน
	makePart({ Name = "LobbySnowPatch1", Size = Vector3.new(95, 0.28, 70), Position = Vector3.new(-68, 0.14, 15), Color = Color3.fromRGB(240, 249, 255), Material = Enum.Material.Snow, CanCollide = false, Parent = mapFolder })
	makePart({ Name = "LobbySnowPatch2", Size = Vector3.new(95, 0.28, 70), Position = Vector3.new(68, 0.14, 15), Color = Color3.fromRGB(240, 249, 255), Material = Enum.Material.Snow, CanCollide = false, Parent = mapFolder })
	makePart({ Name = "LobbyPlaza", Size = Vector3.new(112, 0.35, 175), Position = Vector3.new(0, 0.18, 28), Color = Color3.fromRGB(226, 232, 240), Material = Enum.Material.Cobblestone, Parent = mapFolder })
	makePart({ Name = "SafeBorder", Size = Vector3.new(180, 0.55, 3.5), Position = Vector3.new(0, 0.28, -79), Color = Color3.fromRGB(56, 189, 248), Material = Enum.Material.Neon, Parent = mapFolder })

	local cliffBrown1 = Color3.fromRGB(184, 122, 62)
	local cliffBrown2 = Color3.fromRGB(148, 92, 42)
	local cliffGreenTop = Color3.fromRGB(34, 197, 94)
	buildCheckeredCliffWall(Vector3.new(-214, 0, 55), 260, 40, true, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(214, 0, 55), 260, 40, true, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(0, 0, 189), 436, 40, false, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(-152, 0, -80), 124, 40, false, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(152, 0, -80), 124, 40, false, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)

	-- ต้นคริสต์มาสใหญ่ๆ หลายต้น + พุ่มไม้และต้นเบอรี่ตกแต่งรอบล็อบบี้
	local xmasCoords = {
		Vector3.new(-182, 0, -45), Vector3.new(182, 0, -45),
		Vector3.new(-182, 0, 35), Vector3.new(182, 0, 35),
		Vector3.new(-182, 0, 125), Vector3.new(182, 0, 125),
		Vector3.new(-72, 0, 155), Vector3.new(72, 0, 155),
		Vector3.new(-68, 0, -55), Vector3.new(68, 0, -55),
	}
	for _, xp in ipairs(xmasCoords) do
		ModelBuilder.BuildFestiveTree(xp, 2.1, true, mapFolder)
	end

	local berryColors = {
		Color3.fromRGB(239, 68, 68),
		Color3.fromRGB(56, 189, 248),
		Color3.fromRGB(192, 132, 252),
		Color3.fromRGB(250, 204, 21),
	}
	for i = 1, 14 do
		local angle = (i / 14) * math.pi * 2
		local bp = Vector3.new(math.cos(angle) * 145, 0, 55 + math.sin(angle) * 95)
		buildBerryBush(bp, berryColors[(i % #berryColors) + 1], 1.35, mapFolder)
	end

	-- โปเกม่อนตกแต่งตามล็อบบี้ (เช่น Pikachu, Mew, Mewtwo, Charizard, Bulbasaur, Squirtle)
	local lobbyDecorPokes = {
		{ Id = "Pikachu", Pos = Vector3.new(-24, 0, 42), Rot = -35, Scale = 1.2 },
		{ Id = "Mew", Pos = Vector3.new(24, 0, 42), Rot = 35, Scale = 1.25 },
		{ Id = "Bulbasaur", Pos = Vector3.new(-65, 0, -18), Rot = 25, Scale = 1.2 },
		{ Id = "Squirtle", Pos = Vector3.new(65, 0, -18), Rot = -25, Scale = 1.2 },
		{ Id = "Mewtwo", Pos = Vector3.new(0, 0, -68), Rot = 180, Scale = 1.45 },
	}
	for _, dp in ipairs(lobbyDecorPokes) do
		local pm, pr = ModelBuilder.BuildPokemon(dp.Id, dp.Pos, dp.Scale, mapFolder)
		pm:PivotTo(CFrame.new(dp.Pos) * CFrame.Angles(0, math.rad(dp.Rot), 0))
		if pr then
			addCleanBillboard(pr, UDim2.fromOffset(120, 28), Vector3.new(0, 5.5 * dp.Scale, 0), dp.Id, Color3.fromRGB(255, 255, 255), 40, nil)
		end
	end

	-- ร้านค้าและตู้ฟิวชั่น พร้อมวงกลมเรืองแสงใต้ฐาน (เดินเหยียบวงกลมเปิด UI อัตโนมัติ)
	local shopModel = ModelBuilder.BuildProps("ShopStall", Vector3.new(-42, 0, -34), mapFolder)
	if shopModel.PrimaryPart then
		addCleanBillboard(shopModel.PrimaryPart, UDim2.fromOffset(160, 38), Vector3.new(0, 11.2, 0), "ร้านค้าอัปเกรด", Color3.fromRGB(74, 222, 128), 60, Color3.fromRGB(15, 23, 42))
	end
	buildGlowCirclePad("ShopCircle", shopCirclePos, 7.5, Color3.fromRGB(34, 197, 94), "เดินเข้าวงกลมเปิดร้านค้า", mapFolder)

	local fusionModel = ModelBuilder.BuildProps("FusionMachine", Vector3.new(42, 0, -34), mapFolder)
	if fusionModel.PrimaryPart then
		addCleanBillboard(fusionModel.PrimaryPart, UDim2.fromOffset(170, 38), Vector3.new(0, 11.2, 0), "ตู้ฟิวชั่นโปเกม่อน", Color3.fromRGB(192, 132, 252), 60, Color3.fromRGB(15, 23, 42))
	end
	buildGlowCirclePad("FusionCircle", fusionCirclePos, 7.5, Color3.fromRGB(192, 132, 252), "เดินเข้าวงกลมเปิดตู้ฟิวชั่น", mapFolder)

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "MainSpawn"
	spawnLoc.Size = Vector3.new(18, 0.6, 18)
	spawnLoc.Position = Vector3.new(0, 0.3, 88)
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Neutral = true
	spawnLoc.Color = Color3.fromRGB(52, 211, 153)
	spawnLoc.Parent = mapFolder

	-- 2. คอกของผู้เล่น 6 คอก + ลู่วิ่งประจำบ้านใครบ้านมันหน้าบ้านตัวเอง
	local penCoords = {
		{ Pen = Vector3.new(-148, 0, 10), Tm = Vector3.new(-112, 0, 10) },
		{ Pen = Vector3.new(-148, 0, 68), Tm = Vector3.new(-112, 0, 68) },
		{ Pen = Vector3.new(-148, 0, 126), Tm = Vector3.new(-112, 0, 126) },
		{ Pen = Vector3.new(148, 0, 10), Tm = Vector3.new(112, 0, 10) },
		{ Pen = Vector3.new(148, 0, 68), Tm = Vector3.new(112, 0, 68) },
		{ Pen = Vector3.new(148, 0, 126), Tm = Vector3.new(112, 0, 126) },
	}

	for idx, info in ipairs(penCoords) do
		local center = info.Pen
		local tmCenter = info.Tm

		local penFloor = makePart({ Name = "PlayerPen_" .. tostring(idx), Size = Vector3.new(40, 0.5, 38), Position = center + Vector3.new(0, 0.25, 0), Color = Color3.fromRGB(34, 197, 94), Parent = mapFolder })

		for _, yH in ipairs({ 1.4, 3.0 }) do
			makePart({ Size = Vector3.new(40, 0.55, 0.7), Position = center + Vector3.new(0, yH, -19), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			makePart({ Size = Vector3.new(40, 0.55, 0.7), Position = center + Vector3.new(0, yH, 19), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			makePart({ Size = Vector3.new(0.7, 0.55, 38), Position = center + Vector3.new(-20, yH, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			makePart({ Size = Vector3.new(0.7, 0.55, 38), Position = center + Vector3.new(20, yH, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
		end

		local slotParts = {}
		for s = 1, 6 do
			local row = math.floor((s - 1) / 3)
			local col = (s - 1) % 3
			local sp = makePart({
				Name = "Slot_" .. tostring(s),
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 9.0, 9.0),
				CFrame = CFrame.new(center + Vector3.new((col - 1) * 12, 0.65, (row - 0.5) * 13)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(254, 240, 138),
				Parent = mapFolder,
			})
			table.insert(slotParts, sp)
		end

		local sign = makePart({ Size = Vector3.new(15, 3.6, 0.9), Position = center + Vector3.new(0, 4.6, -19.3), Color = Color3.fromRGB(30, 41, 59), Parent = mapFolder })
		local lbl = addCleanBillboard(sign, UDim2.fromOffset(210, 42), Vector3.new(0, 2.4, 0), "บ้าน #" .. tostring(idx) .. " (ว่าง)", Color3.fromRGB(255, 255, 255), 55, Color3.fromRGB(15, 23, 42))

		-- ลู่วิ่งประจำบ้านของแต่ละคน วางอยู่หน้าบ้านตัวเอง
		local tmModel = ModelBuilder.BuildProps("Treadmill_1", tmCenter, mapFolder)
		tmModel:PivotTo(CFrame.new(tmCenter) * CFrame.Angles(0, math.rad(if center.X < 0 then -90 else 90), 0))
		if tmModel.PrimaryPart then
			addCleanBillboard(tmModel.PrimaryPart, UDim2.fromOffset(165, 42), Vector3.new(0, 5.5, 0), "ลู่วิ่งบ้าน #" .. tostring(idx) .. "\nกด E ตอนใกล้เพื่อวิ่ง", Color3.fromRGB(253, 224, 71), 40, Color3.fromRGB(15, 23, 42))
		end

		table.insert(penPads, {
			Index = idx,
			BasePos = center,
			TreadmillPos = tmCenter,
			Owner = nil,
			FloorPart = penFloor,
			Label = lbl,
			SlotParts = slotParts,
		})
	end

	-- 3. ทางวิ่งขโมยไข่ 9 ด่าน ยาวมหาศาล (รวมยาวกว่า 3,240 studs!)
	for _, st in ipairs(GameConfig.STAGES) do
		local len = math.abs(st.ZEnd - st.ZStart)
		local midZ = (st.ZStart + st.ZEnd) * 0.5
		local floorMat = if st.Theme == "Meadow" then Enum.Material.Grass elseif st.Theme == "Glacier" then Enum.Material.Ice elseif st.Theme == "Magma" then Enum.Material.Slate else Enum.Material.Sandstone

		makePart({ Name = "StageFloor_" .. tostring(st.Index), Size = Vector3.new(170, 6, len), Position = Vector3.new(0, -3, midZ), Color = st.FloorColor, Material = floorMat, Parent = mapFolder })
		-- ชั้นหิมะและพุ่มไม้/เบอรี่ประดับตามทางวิ่งในทุกด่าน
		makePart({ Name = "StageSnowStrip_" .. tostring(st.Index), Size = Vector3.new(28, 0.25, len - 24), Position = Vector3.new(0, 0.14, midZ), Color = Color3.fromRGB(240, 249, 255), Material = Enum.Material.Snow, CanCollide = false, Parent = mapFolder })

		local w1 = st.WallColor
		local w2 = st.WallColor:Lerp(Color3.new(0, 0, 0), 0.24)
		local topCap = if st.Theme == "Meadow" then Color3.fromRGB(34, 197, 94) elseif st.Theme == "Glacier" then Color3.fromRGB(240, 249, 255) elseif st.Theme == "Magma" then Color3.fromRGB(249, 115, 22) else Color3.fromRGB(250, 204, 21)
		buildCheckeredCliffWall(Vector3.new(-89, 0, midZ), len, 42, true, w1, w2, topCap, mapFolder)
		buildCheckeredCliffWall(Vector3.new(89, 0, midZ), len, 42, true, w1, w2, topCap, mapFolder)

		-- ซุ้มประตูทางเข้าด่าน + ป้ายบอกความเร็วขั้นต่ำที่ต้องใช้
		local archKey = STAGE_ARCH_KEYS[st.Index] or "StageArch_Meadow"
		local archModel = ModelBuilder.BuildProps(archKey, Vector3.new(0, 0, st.ZStart), mapFolder)
		if archModel.PrimaryPart then
			local reqText = if st.RequiredSpeed > 0 then " | ต้องมี Speed " .. tostring(st.RequiredSpeed) else " | ด่านเริ่มต้น"
			addCleanBillboard(archModel.PrimaryPart, UDim2.fromOffset(300, 52), Vector3.new(0, 19.5, 0), tostring(st.Name) .. " (x" .. tostring(st.IncomeMult) .. ")" .. reqText, Color3.fromRGB(250, 204, 21), 130, Color3.fromRGB(15, 23, 42))
		end

		-- ของตกแต่งตามธีม + ต้นคริสต์มาสใหญ่ + พุ่มเบอรี่ตลอดความยาวด่าน
		for z = st.ZStart - 45, st.ZEnd + 45, -75 do
			for _, side in ipairs({ -70, 70 }) do
				if st.Theme == "Meadow" then
					ModelBuilder.BuildFestiveTree(Vector3.new(side, 0, z), 1.75, false, mapFolder)
					buildBerryBush(Vector3.new(side * 0.78, 0, z - 14), Color3.fromRGB(239, 68, 68), 1.3, mapFolder)
				elseif st.Theme == "Glacier" then
					ModelBuilder.BuildCrystalCluster(Color3.fromRGB(56, 189, 248), Vector3.new(side, 0, z), 1.8, mapFolder)
					ModelBuilder.BuildFestiveTree(Vector3.new(side * 0.85, 0, z - 24), 1.85, true, mapFolder)
				elseif st.Theme == "Magma" then
					ModelBuilder.BuildLavaGeyser(Vector3.new(side * 0.85, 0, z), 1.65, mapFolder)
					makePart({ Size = Vector3.new(6, 42, 2), Position = Vector3.new(side > 0 and 83.5 or -83.5, 21, z), Color = Color3.fromRGB(249, 115, 22), Material = Enum.Material.Neon, CanCollide = false, Parent = mapFolder })
				else
					ModelBuilder.BuildGoldenTemple(Vector3.new(side * 0.9, 0, z), 1.45, mapFolder)
					buildBerryBush(Vector3.new(side * 0.72, 0, z - 18), Color3.fromRGB(250, 204, 21), 1.35, mapFolder)
				end
			end
		end
	end

	buildCheckeredCliffWall(Vector3.new(0, 0, -3325), 188, 42, false, Color3.fromRGB(161, 98, 7), Color3.fromRGB(120, 72, 12), Color3.fromRGB(250, 204, 21), mapFolder)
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
	setPokeballPedestalVisible(egg.Model, true)

	local halfH = (egg.Tier.Size.Y * 0.5) * 1.18
	local targetPos = Vector3.new(dropPos.X, halfH, math.min(dropPos.Z, -84))
	egg.Model:PivotTo(CFrame.new(targetPos))
	egg.Prompt.Enabled = true
	syncPlayerState(player)
end

local function createStageGuardian(stage: any)
	local midZ = (stage.ZStart + stage.ZEnd) * 0.5
	local homePos = Vector3.new(0, 0, midZ)
	local guardName = stage.GuardPokemon or "Snorlax"
	-- ตัวใหญ่กว่าผู้เล่นประมาณ 2 เท่า (scale ~ 2.4)
	local guardScale = 2.45
	local guardModel, guardRoot = ModelBuilder.BuildPokemon(guardName, homePos, guardScale, Workspace)
	guardModel:PivotTo(CFrame.new(homePos) * CFrame.Angles(0, math.pi, 0))

	local statusLbl = addCleanBillboard(
		guardRoot,
		UDim2.fromOffset(180, 38),
		Vector3.new(0, 6.2 * guardScale, 0),
		"Zzz... (" .. tostring(guardName) .. ")",
		Color3.fromRGB(147, 197, 253),
		75,
		Color3.fromRGB(15, 23, 42)
	)

	local gData: GuardData = {
		StageIndex = stage.Index,
		Model = guardModel,
		Root = guardRoot,
		HomePos = homePos,
		MinZ = stage.ZEnd,
		MaxZ = stage.ZStart,
		StatusLbl = statusLbl,
		AwakeUntil = 0,
		TargetPlayer = nil,
		ChaseQueue = {},
		Speed = stage.GuardSpeed,
		KickPower = stage.KickPower,
		LastKnockback = {},
	}
	table.insert(worldGuards, gData)
	return gData
end

local function alertStageGuardian(guard: GuardData, thief: Player)
	-- เพิ่มผู้ขโมยเข้าคิวไล่ล่า โดยเลือกคนที่เก็บไข่ก่อนเป็นคนแรกเสมอ
	local alreadyInQueue = false
	for _, p in ipairs(guard.ChaseQueue) do
		if p == thief then
			alreadyInQueue = true
			break
		end
	end
	if not alreadyInQueue then
		table.insert(guard.ChaseQueue, thief)
	end

	guard.AwakeUntil = os.clock() + 35
	if guard.TargetPlayer == nil then
		guard.TargetPlayer = guard.ChaseQueue[1]
	end
	local lead = guard.TargetPlayer
	guard.StatusLbl.Text = "ตื่นแล้ว! ไล่ " .. tostring(lead and lead.Name or "") .. "!!"
	guard.StatusLbl.TextColor3 = Color3.fromRGB(254, 202, 202)
	guard.StatusLbl.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
end

local function spawnEggForStage(stage: any, guard: GuardData, pos: Vector3)
	eggSerial += 1
	local eggId = "Egg_" .. tostring(eggSerial)
	local wList = {
		stage.BallWeights[1] or 0,
		stage.BallWeights[2] or 0,
		stage.BallWeights[3] or 0,
		stage.BallWeights[4] or 0,
		stage.BallWeights[5] or 0,
	}
	local total = 0
	for _, w in ipairs(wList) do total += w end
	local r = math.random() * total
	local acc = 0
	local ballIdx = 1
	for i, w in ipairs(wList) do
		acc += w
		if r <= acc then
			ballIdx = i
			break
		end
	end
	local tier = GameConfig.POKEBALL_TIERS[ballIdx]

	local halfH = (tier.Size.Y * 0.5) * 1.18
	local eggPos = pos + Vector3.new(0, halfH, 0)
	local model, core = ModelBuilder.BuildPokeball(tier.Id, eggPos, Workspace)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "ขโมย " .. tostring(tier.Name)
	prompt.ObjectText = "ด่าน " .. tostring(stage.Index) .. " • ฟัก " .. tostring(tier.HatchSec) .. " วิ"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.12
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.ClickablePrompt = true
	prompt.Parent = core

	local eggData: ActiveEggData = {
		Id = eggId,
		Model = model,
		CorePart = core,
		Prompt = prompt,
		Tier = tier,
		Stage = stage,
		HomePos = eggPos,
		Guard = guard,
		State = "WORLD",
		Carrier = nil,
		HatchEndTime = nil,
		ReadyToOpen = false,
		OpenPrompt = nil,
	}
	worldEggs[eggId] = eggData

	prompt.Triggered:Connect(function(player: Player)
		local prof = playerProfiles[player]
		if not prof or eggData.State ~= "WORLD" then return end
		if prof.CarriedEgg ~= nil then
			notifyPlayer(player, "คุณถือไข่อยู่แล้ว! รีบวิ่งกลับบ้านก่อน!", Color3.fromRGB(248, 113, 113))
			return
		end

		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp then return end

		eggData.State = "CARRIED"
		eggData.Carrier = player
		prof.CarriedEgg = eggData
		prompt.Enabled = false

		setPokeballPedestalVisible(eggData.Model, false)
		core.Anchored = false
		eggData.Model:PivotTo(hrp.CFrame * CFrame.new(0, 3.8, 0))
		local carryWeld = Instance.new("WeldConstraint")
		carryWeld.Name = "CarryWeld"
		carryWeld.Part0 = hrp
		carryWeld.Part1 = core
		carryWeld.Parent = core

		alertStageGuardian(guard, player)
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
		if hrp and hrp.Position.Z < -78 then
			hrp.CFrame = CFrame.new(0, 4, 88)
		end
		syncPlayerState(plr)
	end

	-- ผู้เฝ้าไข่ด่านละ 1 ตัว ตัวใหญ่ 2 เท่า เฝ้าทั้งด่าน
	for _, st in ipairs(GameConfig.STAGES) do
		local guard = createStageGuardian(st)
		for _ = 1, 6 do
			local rx = math.random(-64, 64)
			local rz = math.random(st.ZEnd + 28, st.ZStart - 28)
			spawnEggForStage(st, guard, Vector3.new(rx, 0, rz))
		end
	end

	nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
	broadcastBanner("รีเซ็ตไข่ทั้ง 9 ด่านแล้ว! เริ่มต้นที่ด่าน 1 แล้วอัปความเร็วไปลุยด่านลึก!", Color3.fromRGB(250, 204, 21))
end

ActionRemote.OnServerEvent:Connect(function(player: Player, action: string, param: any)
	local prof = playerProfiles[player]
	if not prof then return end

	if action == "BuyTreadmill" then
		local nextLv = prof.TreadmillLevel + 1
		local tm = GameConfig.TREADMILLS[nextLv]
		if not tm then
			notifyPlayer(player, "ลู่วิ่งอัปเกรดเต็มระดับสูงสุดแล้ว!", Color3.fromRGB(74, 222, 128))
		elseif prof.Cash >= tm.UnlockCost then
			prof.Cash -= tm.UnlockCost
			prof.TreadmillLevel = nextLv
			notifyPlayer(player, "อัปเกรดลู่วิ่งประจำบ้านเป็น Lv." .. tostring(nextLv) .. " แล้ว!", Color3.fromRGB(74, 222, 128))
		else
			notifyPlayer(player, "เงินไม่พอ! ต้องการ $" .. formatNumber(tm.UnlockCost), Color3.fromRGB(248, 113, 113))
		end

	elseif action == "BuyShopItem" then
		local nextIdx = prof.ShopMultIndex + 1
		local item = GameConfig.SHOP_ITEMS[nextIdx]
		if not item then
			notifyPlayer(player, "ซื้อรองเท้าตัวคูณครบทุกระดับแล้ว!", Color3.fromRGB(74, 222, 128))
		elseif prof.Cash >= item.Cost then
			prof.Cash -= item.Cost
			prof.ShopMultIndex = nextIdx
			notifyPlayer(player, "ซื้อ " .. tostring(item.Name) .. " (x" .. tostring(item.Mult) .. ") สำเร็จ!", Color3.fromRGB(74, 222, 128))
		else
			notifyPlayer(player, "เงินไม่พอ! ต้องการ $" .. formatNumber(item.Cost), Color3.fromRGB(248, 113, 113))
		end

	elseif action == "UpgradePen" then
		local cost = 500 * (4 ^ (prof.PenLevel - 1))
		if prof.PenLevel >= 4 then
			notifyPlayer(player, "คอกโปเกม่อนขยายเต็ม 6 ช่องแล้ว!", Color3.fromRGB(74, 222, 128))
		elseif prof.Cash >= cost then
			prof.Cash -= cost
			prof.PenLevel += 1
			rebuildPenVisuals(player)
			notifyPlayer(player, "ขยายคอกเป็น " .. tostring(getMaxPenSlots(prof)) .. " ช่องสำเร็จ!", Color3.fromRGB(74, 222, 128))
		else
			notifyPlayer(player, "เงินไม่พอ! ต้องการ $" .. formatNumber(cost), Color3.fromRGB(248, 113, 113))
		end

	elseif action == "FuseThree" and typeof(param) == "table" then
		-- หลอมโปเกม่อน 3 ตัวที่ระดับความหายากเท่ากัน -> เลื่อนขั้นเป็นระดับถัดไป
		local uids = param
		if #uids == 3 then
			local matches: { OwnedPokemon } = {}
			local targetRarity: string? = nil
			for _, p in ipairs(prof.AllPokemons) do
				for _, u in ipairs(uids) do
					if p.Uid == u then
						if not targetRarity then
							targetRarity = p.Rarity
						end
						if p.Rarity == targetRarity and #matches < 3 then
							table.insert(matches, p)
						end
					end
				end
			end
			if #matches == 3 and targetRarity then
				local rIdx = 1
				for i, rName in ipairs(RARITY_ORDER) do
					if rName == targetRarity then rIdx = i break end
				end
				if rIdx < #RARITY_ORDER then
					local nextRarity = RARITY_ORDER[rIdx + 1]
					local fuseCost = GameConfig.FUSION_COST_PER_TIER[rIdx] or 1000
					if prof.Cash < fuseCost then
						notifyPlayer(player, "ค่าฟิวชั่นต้องการ $" .. formatNumber(fuseCost), Color3.fromRGB(248, 113, 113))
					else
						prof.Cash -= fuseCost
						-- ลบ 3 ตัวเดิมออก
						for _, mPoke in ipairs(matches) do
							if mPoke.Model then mPoke.Model:Destroy() end
							for idxP, allP in ipairs(prof.AllPokemons) do
								if allP == mPoke then
									table.remove(prof.AllPokemons, idxP)
									break
								end
							end
						end
						local rolled = rollPokemonByRarity(nextRarity)
						local rInfo = GameConfig.RARITIES[nextRarity]
						local highStage = math.max(matches[1].StageIndex, matches[2].StageIndex, matches[3].StageIndex)
						local stMult = if GameConfig.STAGES[highStage] then GameConfig.STAGES[highStage].IncomeMult else 1.0
						local newInc = math.floor(rInfo.BaseIncome * stMult * 1.35)
						prof.Pokedex[rolled.Id] = (prof.Pokedex[rolled.Id] or 0) + 1
						pokeSerial += 1

						local inPenCount = 0
						for _, p in ipairs(prof.AllPokemons) do
							if p.InPen then inPenCount += 1 end
						end
						table.insert(prof.AllPokemons, {
							Uid = "Poke_" .. tostring(pokeSerial),
							PokemonId = rolled.Id,
							Name = rolled.Name,
							Rarity = nextRarity,
							StageIndex = highStage,
							IncomePerSec = newInc,
							InPen = (#prof.IncubatingEggs + inPenCount) < getMaxPenSlots(prof),
							SlotIndex = nil,
							Model = nil,
						})
						rebuildPenVisuals(player)
						notifyPlayer(player, "ฟิวชั่นสำเร็จ! ได้ [" .. tostring(nextRarity) .. "] " .. tostring(rolled.Name) .. "!", rInfo.Color)
					end
				else
					notifyPlayer(player, "ระดับ Mythical สูงสุดแล้ว ไม่สามารถหลอมต่อได้", Color3.fromRGB(244, 63, 94))
				end
			else
				notifyPlayer(player, "เลือกโปเกม่อน 3 ตัวที่ระดับความหายากเดียวกันก่อน!", Color3.fromRGB(248, 113, 113))
			end
		end

	elseif action == "OpenReadyEgg" and typeof(param) == "string" then
		for i, egg in ipairs(prof.IncubatingEggs) do
			if egg.Id == param and egg.ReadyToOpen then
				hatchIncubatingEgg(player, i)
				rebuildPenVisuals(player)
				break
			end
		end

	elseif action == "ToggleTreadmill" then
		if prof.ActiveTreadmillPlayer == player then
			prof.ActiveTreadmillPlayer = nil
			notifyPlayer(player, "ออกจากลู่วิ่งประจำบ้านแล้ว", Color3.fromRGB(148, 163, 184))
		else
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp and (hrp.Position - prof.TreadmillCenter).Magnitude <= 16 then
				prof.ActiveTreadmillPlayer = player
				notifyPlayer(player, "ขึ้นวิ่งบนลู่วิ่งประจำบ้านแล้ว! (Lv." .. tostring(prof.TreadmillLevel) .. ")", Color3.fromRGB(253, 224, 71))
			else
				notifyPlayer(player, "ต้องเดินไปใกล้ลู่วิ่งหน้าบ้านตัวเองก่อน!", Color3.fromRGB(248, 113, 113))
			end
		end

	elseif action == "StorePokemon" and typeof(param) == "string" then
		for _, p in ipairs(prof.AllPokemons) do
			if p.Uid == param and p.InPen then
				p.InPen = false
				rebuildPenVisuals(player)
				notifyPlayer(player, "เก็บ " .. tostring(p.Name) .. " เข้ากระเป๋าแล้ว", Color3.fromRGB(125, 211, 252))
				break
			end
		end

	elseif action == "DeployPokemon" and typeof(param) == "string" then
		local maxSlots = getMaxPenSlots(prof)
		local inPenCount = 0
		for _, p in ipairs(prof.AllPokemons) do
			if p.InPen then inPenCount += 1 end
		end
		if (#prof.IncubatingEggs + inPenCount) >= maxSlots then
			notifyPlayer(player, "คอกเต็มแล้ว! กดเก็บตัวอื่นเข้ากระเป๋าหรือขยายคอกก่อน", Color3.fromRGB(248, 113, 113))
		else
			for _, p in ipairs(prof.AllPokemons) do
				if p.Uid == param and not p.InPen then
					p.InPen = true
					rebuildPenVisuals(player)
					notifyPlayer(player, "วาง " .. tostring(p.Name) .. " ลงคอกแล้ว!", Color3.fromRGB(74, 222, 128))
					break
				end
			end
		end

	elseif action == "EquipBest" then
		local maxSlots = getMaxPenSlots(prof)
		local availablePokeSlots = math.max(0, maxSlots - #prof.IncubatingEggs)
		table.sort(prof.AllPokemons, function(a: OwnedPokemon, b: OwnedPokemon)
			return a.IncomePerSec > b.IncomePerSec
		end)
		for idx, p in ipairs(prof.AllPokemons) do
			p.InPen = (idx <= availablePokeSlots)
		end
		rebuildPenVisuals(player)
		notifyPlayer(player, "ใส่โปเกม่อนตัวที่ดีที่สุดลงคอกแล้ว!", Color3.fromRGB(250, 204, 21))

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

	-- อัปเดตผู้เฝ้าไข่ด่านละ 1 ตัว (ไล่คนแรกก่อน + เตะไกลโด่งตามด่าน)
	for _, g in ipairs(worldGuards) do
		if g.Root and g.Root.Parent then
			-- ล้างคนที่ไม่ได้ถือไข่ของด่านนี้ออกจากคิว
			for i = #g.ChaseQueue, 1, -1 do
				local qPlr = g.ChaseQueue[i]
				local qProf = playerProfiles[qPlr]
				local qChar = qPlr and qPlr.Character
				local qHrp = qChar and qChar:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not qProf or not qProf.CarriedEgg or qProf.CarriedEgg.Guard ~= g or not qHrp or qHrp.Position.Z > -78 then
					table.remove(g.ChaseQueue, i)
				end
			end

			g.TargetPlayer = g.ChaseQueue[1]
			local target = g.TargetPlayer
			local tChar = target and target.Character
			local tHrp = tChar and tChar:FindFirstChild("HumanoidRootPart") :: BasePart?

			if target and tHrp and now < g.AwakeUntil then
				local targetFlat = Vector3.new(tHrp.Position.X, g.HomePos.Y, tHrp.Position.Z)
				local delta = targetFlat - g.Root.Position
				local dist = delta.Magnitude

				if dist > 0.2 then
					local step = math.min(dist, g.Speed * dt)
					local nextPos = g.Root.Position + delta.Unit * step
					local bobY = math.abs(math.sin(now * 16)) * 1.1
					g.Model:PivotTo(CFrame.lookAt(nextPos + Vector3.new(0, bobY, 0), targetFlat + Vector3.new(0, bobY, 0)))
				end

				g.StatusLbl.Text = "ไล่ " .. tostring(target.Name) .. "!!"
				g.StatusLbl.TextColor3 = Color3.fromRGB(254, 202, 202)
				g.StatusLbl.BackgroundColor3 = Color3.fromRGB(185, 28, 28)

				-- โดนจับ -> เตะไกลโด่งมากๆ ตามด่าน + ไข่ตก
				if dist <= 8.5 and (now - (g.LastKnockback[target.UserId] or 0)) > 1.2 then
					g.LastKnockback[target.UserId] = now
					local dropPos = tHrp.Position
					dropCarriedEggAt(target, dropPos)

					local kick = g.KickPower
					local pushDir = (Vector3.new(0, 0.45, 1) + Vector3.new((math.random() - 0.5) * 0.5, 0, 0)).Unit
					tHrp.AssemblyLinearVelocity = pushDir * kick + Vector3.new(0, kick * 0.65, 0)
					notifyPlayer(target, "ถูกยามด่าน " .. tostring(g.StageIndex) .. " จับได้และเตะกระเด็นไกลมาก!", Color3.fromRGB(248, 113, 113))

					table.remove(g.ChaseQueue, 1)
					g.TargetPlayer = g.ChaseQueue[1]
					if not g.TargetPlayer then
						g.AwakeUntil = 0
						g.Model:PivotTo(CFrame.new(g.HomePos) * CFrame.Angles(0, math.pi, 0))
						g.StatusLbl.Text = "Zzz..."
						g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
						g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
					end
				end
			else
				if (g.Root.Position - g.HomePos).Magnitude > 0.8 then
					g.Model:PivotTo(CFrame.new(g.HomePos) * CFrame.Angles(0, math.pi, 0))
				end
				g.AwakeUntil = 0
				g.TargetPlayer = nil
				g.StatusLbl.Text = "Zzz..."
				g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
				g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
			end
		end
	end

	-- ตรวจผู้เล่น: ล็อกด่านตามความเร็ว + ลู่วิ่งของบ้านใครบ้านมัน + วงกลมร้านค้า/ฟิวชั่น + เอาไข่กลับบ้าน
	for plr, prof in pairs(playerProfiles) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			-- 1. ล็อกด่านตามความเร็ว: ถ้าวิ่งเกินด่านที่ความเร็วปลดล็อกและไม่ได้ถือไข่ จะเตะกลับลงมาเตือน
			if hrp.Position.Z < -82 and not prof.CarriedEgg then
				local st = getStageAtZ(hrp.Position.Z)
				local maxAllowedStage = getUnlockedStageIndex(prof)
				if st and st.Index > maxAllowedStage then
					hrp.CFrame = CFrame.new(0, 5, st.ZStart + 18)
					hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 80)
					if now - prof.LastStageBlockNotify >= 2.0 then
						prof.LastStageBlockNotify = now
						notifyPlayer(plr, "ไปได้ถึงด่าน " .. tostring(maxAllowedStage) .. " เท่านั้น! อัปความเร็วบนลู่วิ่งก่อนไปด่าน " .. tostring(st.Index), Color3.fromRGB(248, 113, 113))
					end
				end
			end

			-- 2. ลู่วิ่งประจำบ้านใครบ้านมัน (ใช้ได้เฉพาะลู่วิ่งหน้าบ้านตัวเองเมื่อกด E ตอนอยู่ใกล้)
			if prof.ActiveTreadmillPlayer == plr then
				if (hrp.Position - prof.TreadmillCenter).Magnitude > 16 then
					prof.ActiveTreadmillPlayer = nil
				else
					local tmCfg = GameConfig.TREADMILLS[prof.TreadmillLevel] or GameConfig.TREADMILLS[1]
					local mult = if prof.ShopMultIndex > 0 then GameConfig.SHOP_ITEMS[prof.ShopMultIndex].Mult else 1.0
					prof.BonusSpeed += (tmCfg.BaseGainPerSec * mult) * dt
					updatePlayerWalkSpeed(plr)
					if now - prof.LastTreadmillNotify >= 2.2 then
						prof.LastTreadmillNotify = now
						notifyPlayer(plr, "วิ่งลู่วิ่งบ้านตัวเอง Lv." .. tostring(prof.TreadmillLevel) .. " (+" .. formatNumber(tmCfg.BaseGainPerSec * mult) .. " Speed/s)", Color3.fromRGB(253, 224, 71))
					end
				end
			end

			-- 3. วงกลมใต้ร้านค้าและตู้ฟิวชั่น (เดินเข้าวงกลมเปิด UI อัตโนมัติ)
			local distShop = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(shopCirclePos.X, 0, shopCirclePos.Z)).Magnitude
			local distFusion = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(fusionCirclePos.X, 0, fusionCirclePos.Z)).Magnitude
			local circleOpen: string? = nil
			if distShop <= 8.0 then
				circleOpen = "Shop"
			elseif distFusion <= 8.0 then
				circleOpen = "Fusion"
			end
			if circleOpen ~= prof.LastCircleOpen then
				prof.LastCircleOpen = circleOpen
				if circleOpen == "Shop" then
					ActionRemote:FireClient(plr, "OpenCircleUI", "Shop")
				elseif circleOpen == "Fusion" then
					ActionRemote:FireClient(plr, "OpenCircleUI", "Fusion")
				end
			end

			-- 4. นำไข่กลับเข้าโซนปลอดภัย (Z > -78)
			if prof.CarriedEgg and hrp.Position.Z > -78 then
				local maxSlots = getMaxPenSlots(prof)
				local inPenCount = 0
				for _, p in ipairs(prof.AllPokemons) do
					if p.InPen then inPenCount += 1 end
				end
				local usedSlots = #prof.IncubatingEggs + inPenCount

				if usedSlots < maxSlots then
					local egg = prof.CarriedEgg
					prof.CarriedEgg = nil
					egg.Carrier = nil
					egg.State = "INCUBATING"
					egg.HatchEndTime = now + egg.Tier.HatchSec
					egg.ReadyToOpen = false

					for _, w in ipairs(egg.CorePart:GetChildren()) do
						if w.Name == "CarryWeld" then w:Destroy() end
					end
					egg.CorePart.Anchored = true
					setPokeballPedestalVisible(egg.Model, true)

					table.insert(prof.IncubatingEggs, egg)
					rebuildPenVisuals(plr)
					syncPlayerState(plr)
					notifyPlayer(plr, "นำ " .. tostring(egg.Tier.Name) .. " กลับเข้าบ้านแล้ว! รอฟักเสร็จแล้วกด E เปิดไข่", Color3.fromRGB(74, 222, 128))
				else
					if #prof.AllPokemons < GameConfig.MAX_BAG_SLOTS and inPenCount > 0 then
						local weakest: OwnedPokemon? = nil
						for _, p in ipairs(prof.AllPokemons) do
							if p.InPen and (not weakest or p.IncomePerSec < weakest.IncomePerSec) then
								weakest = p
							end
						end
						if weakest then
							weakest.InPen = false
							local egg = prof.CarriedEgg
							prof.CarriedEgg = nil
							egg.Carrier = nil
							egg.State = "INCUBATING"
							egg.HatchEndTime = now + egg.Tier.HatchSec
							egg.ReadyToOpen = false

							for _, w in ipairs(egg.CorePart:GetChildren()) do
								if w.Name == "CarryWeld" then w:Destroy() end
							end
							egg.CorePart.Anchored = true
							setPokeballPedestalVisible(egg.Model, true)

							table.insert(prof.IncubatingEggs, egg)
							rebuildPenVisuals(plr)
							syncPlayerState(plr)
							notifyPlayer(plr, "เก็บ " .. tostring(weakest.Name) .. " เข้ากระเป๋าเพื่อวางไข่ฟัก!", Color3.fromRGB(253, 224, 71))
						end
					end
				end
			end
		end
	end

	-- จ่ายเงิน & เช็กไข่พร้อมฟัก (ไม่ฟักเองอัตโนมัติ ต้องรอผู้เล่นกด E เปิดไข่)
	if now - lastSecondTick >= 1.0 then
		lastSecondTick = now
		for plr, prof in pairs(playerProfiles) do
			local income = getTotalIncomePerSec(prof)
			if income > 0 then
				prof.Cash += income
			end

			local newlyReady = false
			for _, egg in ipairs(prof.IncubatingEggs) do
				if not egg.ReadyToOpen and now >= (egg.HatchEndTime or 0) then
					egg.ReadyToOpen = true
					newlyReady = true
					notifyPlayer(plr, "🥚 " .. tostring(egg.Tier.Name) .. " พร้อมฟักแล้ว! เดินไปกด E เพื่อเปิดไข่!", Color3.fromRGB(250, 204, 21))
				end
			end

			if newlyReady then
				rebuildPenVisuals(plr)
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
			pad.Label.Text = "บ้านของ " .. player.Name
			assignedPen = idx
			break
		end
	end

	local chosenPad = penPads[assignedPen]
	local tmCenter = if chosenPad then chosenPad.TreadmillPos else Vector3.new(-112, 0, 10)
	local penCenter = if chosenPad then chosenPad.BasePos else Vector3.new(-148, 0, 10)

	-- สร้างปุ่มกด E สำหรับขึ้น/ลงลู่วิ่งประจำบ้านตัวเอง
	local tmAnchor = Instance.new("Part")
	tmAnchor.Name = "TreadmillPrompt_" .. player.Name
	tmAnchor.Size = Vector3.new(2, 2, 2)
	tmAnchor.Position = tmCenter + Vector3.new(0, 2, 0)
	tmAnchor.Transparency = 1
	tmAnchor.Anchored = true
	tmAnchor.CanCollide = false
	tmAnchor.Parent = Workspace

	local tmPrompt = Instance.new("ProximityPrompt")
	tmPrompt.ActionText = "ขึ้น/ลงลู่วิ่งบ้านตัวเอง"
	tmPrompt.ObjectText = "ใช้ได้เฉพาะเจ้าของบ้าน"
	tmPrompt.KeyboardKeyCode = Enum.KeyCode.E
	tmPrompt.HoldDuration = 0.08
	tmPrompt.MaxActivationDistance = 14
	tmPrompt.RequiresLineOfSight = false
	tmPrompt.ClickablePrompt = true
	tmPrompt.Parent = tmAnchor

	tmPrompt.Triggered:Connect(function(triggerPlr: Player)
		if triggerPlr == player then
			local prof = playerProfiles[player]
			if prof then
				if prof.ActiveTreadmillPlayer == player then
					prof.ActiveTreadmillPlayer = nil
					notifyPlayer(player, "ลงจากลู่วิ่งแล้ว", Color3.fromRGB(148, 163, 184))
				else
					prof.ActiveTreadmillPlayer = player
					notifyPlayer(player, "กำลังวิ่งบนลู่วิ่งประจำบ้าน Lv." .. tostring(prof.TreadmillLevel) .. "!", Color3.fromRGB(253, 224, 71))
				end
				syncPlayerState(player)
			end
		else
			notifyPlayer(triggerPlr, "ลู่วิ่งนี้เป็นของบ้านอื่น! ใช้ได้เฉพาะลู่วิ่งหน้าบ้านตัวเอง", Color3.fromRGB(248, 113, 113))
		end
	end)

	playerProfiles[player] = {
		Cash = 0,
		BonusSpeed = 0,
		TreadmillLevel = 1,
		ShopMultIndex = 0,
		SlowMode = false,
		PenLevel = 1,
		CarriedEgg = nil,
		IncubatingEggs = {},
		AllPokemons = {},
		Pokedex = {},
		PenIndex = assignedPen,
		PenCenter = penCenter,
		TreadmillCenter = tmCenter,
		TreadmillPrompt = tmPrompt,
		ActiveTreadmillPlayer = nil,
		LastTreadmillNotify = 0,
		LastStageBlockNotify = 0,
		LastCircleOpen = nil,
	}

	player.CharacterAdded:Connect(function(char: Model)
		local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		if hrp then
			task.defer(function()
				if hrp.Parent then
					hrp.CFrame = CFrame.new(0, 4, 88)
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
			dropCarriedEggAt(player, Vector3.new(0, 2, -100))
		end
		for _, p in ipairs(prof.AllPokemons) do
			if p.Model then p.Model:Destroy() end
		end
		for _, egg in ipairs(prof.IncubatingEggs) do
			if egg.OpenPrompt then egg.OpenPrompt:Destroy() end
			if egg.Model then egg.Model:Destroy() end
		end
		if prof.TreadmillPrompt and prof.TreadmillPrompt.Parent then
			prof.TreadmillPrompt.Parent:Destroy()
		end
		local pad = penPads[prof.PenIndex]
		if pad and pad.Owner == player then
			pad.Owner = nil
			pad.Label.Text = "บ้าน #" .. tostring(pad.Index) .. " (ว่าง)"
		end
	end
	playerProfiles[player] = nil
end)

buildWorldMap()
resetAllStages()
