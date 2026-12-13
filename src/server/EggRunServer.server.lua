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
	State: string, -- "WORLD" | "CARRIED" | "INCUBATING"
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

local function addBillboard(parent: Instance, size: UDim2, offset: Vector3, text: string, textColor: Color3, bgColor: Color3?): TextLabel
	local bill = Instance.new("BillboardGui")
	bill.Size = size
	bill.StudsOffset = offset
	bill.AlwaysOnTop = true
	bill.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = bgColor or Color3.fromRGB(15, 23, 42)
	lbl.BackgroundTransparency = if bgColor then 0.2 else 1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.TextColor3 = textColor
	lbl.Text = text
	lbl.Parent = bill

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(15, 23, 42)
	stroke.Parent = lbl

	if bgColor then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = lbl
	end

	return lbl
end

-- ปั้นโมเดล Pokeball (ไข่) แบบ 3D ครบส่วน (ฝาบน, แถบกลาง, ปุ่มกด, ฐานล่าง)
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
		Position = pos + Vector3.new(0, sz * 0.08, 0),
		Color = tier.TopColor,
		CanCollide = false,
		Parent = model,
	})

	local band = makePart({
		Name = "CenterBand",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(sz * 0.16, sz * 1.04, sz * 1.04),
		CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
		Color = tier.BandColor,
		CanCollide = false,
		Parent = model,
	})

	local buttonOuter = makePart({
		Name = "ButtonOuter",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(sz * 0.14, sz * 0.36, sz * 0.36),
		CFrame = CFrame.new(pos + Vector3.new(0, 0, sz * 0.48)) * CFrame.Angles(0, math.rad(90), 0),
		Color = tier.BandColor,
		CanCollide = false,
		Parent = model,
	})

	local buttonInner = makePart({
		Name = "ButtonInner",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(sz * 0.16, sz * 0.22, sz * 0.22),
		CFrame = CFrame.new(pos + Vector3.new(0, 0, sz * 0.50)) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(255, 255, 255),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})

	for _, p in ipairs({ topCap, band, buttonOuter, buttonInner }) do
		p.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = core
		w.Part1 = p
		w.Parent = p
	end

	model.PrimaryPart = core
	model.Parent = parent
	return model, core
end

-- ปั้นโมเดลโปเกม่อน 3D สไตล์ Voxel/Blocky (สำหรับทั้งตัวเฝ้าไข่และตัวที่ฟักในคอก)
local function buildPokemonModel(pokemonDef: any, pos: Vector3, scale: number, parent: Instance, isGuard: boolean): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = pokemonDef.Name

	local body = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(3.2 * scale, 3.0 * scale, 3.8 * scale),
		Position = pos,
		Color = pokemonDef.Primary,
		CanCollide = false,
		Parent = model,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(2.6 * scale, 2.3 * scale, 2.4 * scale),
		CFrame = body.CFrame * CFrame.new(0, 1.8 * scale, -1.3 * scale),
		Color = pokemonDef.Primary,
		CanCollide = false,
		Parent = model,
	})

	local belly = makePart({
		Name = "Belly",
		Size = Vector3.new(2.4 * scale, 2.0 * scale, 0.4 * scale),
		CFrame = body.CFrame * CFrame.new(0, -0.1 * scale, -1.85 * scale),
		Color = pokemonDef.Accent,
		CanCollide = false,
		Parent = model,
	})

	local earL = makePart({
		Name = "EarL",
		Size = Vector3.new(0.6 * scale, 1.5 * scale, 0.6 * scale),
		CFrame = head.CFrame * CFrame.new(-0.9 * scale, 1.5 * scale, 0) * CFrame.Angles(0, 0, math.rad(15)),
		Color = pokemonDef.Accent,
		CanCollide = false,
		Parent = model,
	})

	local earR = makePart({
		Name = "EarR",
		Size = Vector3.new(0.6 * scale, 1.5 * scale, 0.6 * scale),
		CFrame = head.CFrame * CFrame.new(0.9 * scale, 1.5 * scale, 0) * CFrame.Angles(0, 0, math.rad(-15)),
		Color = pokemonDef.Accent,
		CanCollide = false,
		Parent = model,
	})

	local tail = makePart({
		Name = "Tail",
		Size = Vector3.new(1.0 * scale, 1.2 * scale, 2.2 * scale),
		CFrame = body.CFrame * CFrame.new(0, 0.4 * scale, 2.4 * scale) * CFrame.Angles(math.rad(25), 0, 0),
		Color = pokemonDef.Accent,
		CanCollide = false,
		Parent = model,
	})

	local eyeL = makePart({
		Name = "EyeL",
		Size = Vector3.new(0.45 * scale, 0.45 * scale, 0.2 * scale),
		CFrame = head.CFrame * CFrame.new(-0.65 * scale, 0.2 * scale, -1.2 * scale),
		Color = pokemonDef.Eye,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})

	local eyeR = makePart({
		Name = "EyeR",
		Size = Vector3.new(0.45 * scale, 0.45 * scale, 0.2 * scale),
		CFrame = head.CFrame * CFrame.new(0.65 * scale, 0.2 * scale, -1.2 * scale),
		Color = pokemonDef.Eye,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})

	for _, part in ipairs({ head, belly, earL, earR, tail, eyeL, eyeR }) do
		part.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = body
		w.Part1 = part
		w.Parent = part
	end

	model.PrimaryPart = body
	model.Parent = parent
	return model, body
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
		-- แมปขนาดใหญ่ แปลงค่า Speed เป็น WalkSpeed จริงแบบสมดุลให้วิ่งสนุกและไม่หลุดแมพ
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

-- สร้างแมพขนาดใหญ่: โซนปลอดภัย (Safe Zone), คอกของผู้เล่น 6 คอก, ลู่วิ่ง 5 ระดับ, และทางวิ่งขโมยไข่ 4 ด่าน
local function buildWorldMap()
	local mapFolder = Workspace:FindFirstChild("StealPokemonMap")
	if mapFolder then mapFolder:Destroy() end
	mapFolder = Instance.new("Folder")
	mapFolder.Name = "StealPokemonMap"
	mapFolder.Parent = Workspace

	-- 1. โซนปลอดภัย (Safe Zone Lobby)
	makePart({
		Name = "SafeZoneFloor",
		Size = Vector3.new(220, 4, 140),
		Position = Vector3.new(0, -2, 30),
		Color = Color3.fromRGB(74, 222, 128),
		Parent = mapFolder,
	})

	-- กำแพงล้อมรอบโซนปลอดภัย
	makePart({ Name = "WallLeft", Size = Vector3.new(6, 26, 140), Position = Vector3.new(-113, 11, 30), Color = Color3.fromRGB(180, 115, 60), Parent = mapFolder })
	makePart({ Name = "WallRight", Size = Vector3.new(6, 26, 140), Position = Vector3.new(113, 11, 30), Color = Color3.fromRGB(180, 115, 60), Parent = mapFolder })
	makePart({ Name = "WallBack", Size = Vector3.new(232, 26, 6), Position = Vector3.new(0, 11, 100), Color = Color3.fromRGB(180, 115, 60), Parent = mapFolder })

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "MainSpawn"
	spawnLoc.Size = Vector3.new(12, 1, 12)
	spawnLoc.Position = Vector3.new(0, 0.5, 35)
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Neutral = true
	spawnLoc.Color = Color3.fromRGB(52, 211, 153)
	spawnLoc.Parent = mapFolder

	-- 2. คอกของผู้เล่น 6 คอก (ซ้าย 3 คอก, ขวา 3 คอก)
	local penCoords = {
		Vector3.new(-72, 0, 15),
		Vector3.new(-72, 0, 52),
		Vector3.new(-34, 0, 72),
		Vector3.new(72, 0, 15),
		Vector3.new(72, 0, 52),
		Vector3.new(34, 0, 72),
	}

	for idx, center in ipairs(penCoords) do
		local penFloor = makePart({
			Name = "PlayerPen_" .. idx,
			Size = Vector3.new(30, 0.6, 28),
			Position = center + Vector3.new(0, 0.3, 0),
			Color = Color3.fromRGB(34, 197, 94),
			Parent = mapFolder,
		})

		-- รั้วรอบคอก
		makePart({ Size = Vector3.new(30, 3.5, 1), Position = center + Vector3.new(0, 1.8, -14), Color = Color3.fromRGB(146, 64, 14), Parent = mapFolder })
		makePart({ Size = Vector3.new(30, 3.5, 1), Position = center + Vector3.new(0, 1.8, 14), Color = Color3.fromRGB(146, 64, 14), Parent = mapFolder })
		makePart({ Size = Vector3.new(1, 3.5, 28), Position = center + Vector3.new(-15, 1.8, 0), Color = Color3.fromRGB(146, 64, 14), Parent = mapFolder })
		makePart({ Size = Vector3.new(1, 3.5, 28), Position = center + Vector3.new(15, 1.8, 0), Color = Color3.fromRGB(146, 64, 14), Parent = mapFolder })

		-- จุดวางฟักไข่ & โปเกม่อน 6 ช่องในคอก
		local slotParts = {}
		for s = 1, 6 do
			local row = math.floor((s - 1) / 3)
			local col = (s - 1) % 3
			local sp = makePart({
				Name = "Slot_" .. s,
				Size = Vector3.new(7, 0.4, 7),
				Position = center + Vector3.new((col - 1) * 9, 0.7, (row - 0.5) * 10),
				Color = Color3.fromRGB(254, 240, 138),
				Parent = mapFolder,
			})
			table.insert(slotParts, sp)
		end

		local sign = makePart({
			Size = Vector3.new(14, 4, 1),
			Position = center + Vector3.new(0, 4, -14.5),
			Color = Color3.fromRGB(30, 41, 59),
			Parent = mapFolder,
		})
		local lbl = addBillboard(sign, UDim2.fromOffset(220, 50), Vector3.new(0, 2, 0), "คอก #" .. idx .. " (ว่าง)", Color3.fromRGB(255, 255, 255), Color3.fromRGB(15, 23, 42))

		table.insert(penPads, {
			Index = idx,
			BasePos = center,
			Owner = nil,
			FloorPart = penFloor,
			Label = lbl,
			SlotParts = slotParts,
		})
	end

	-- 3. โซนลู่วิ่งเพิ่มความเร็ว (Treadmill Zone)
	for i, tm in ipairs(GameConfig.TREADMILLS) do
		local tmPos = Vector3.new(-32 + (i - 1) * 16, 0.5, 12)
		local pad = makePart({
			Name = "Treadmill_" .. tm.Level,
			Size = Vector3.new(12, 1, 20),
			Position = tmPos,
			Color = tm.Color,
			Material = Enum.Material.Neon,
			Parent = mapFolder,
		})
		addBillboard(
			pad,
			UDim2.fromOffset(180, 54),
			Vector3.new(0, 4.5, 0),
			string.format("ลู่วิ่ง Lv.%d
+%s Speed/s", tm.Level, formatNumber(tm.BaseGainPerSec)),
			Color3.fromRGB(255, 255, 255),
			Color3.fromRGB(15, 23, 42)
		)
		table.insert(treadmillPads, { Level = tm.Level, Part = pad })
	end

	-- 4. ทางวิ่งขโมยไข่ 4 ด่าน (Steal Track) ทอดยาวจาก Z = -40 ถึง Z = -500
	for _, st in ipairs(GameConfig.STAGES) do
		local len = math.abs(st.ZEnd - st.ZStart)
		local midZ = (st.ZStart + st.ZEnd) * 0.5
		makePart({
			Name = "StageFloor_" .. st.Index,
			Size = Vector3.new(90, 4, len),
			Position = Vector3.new(0, -2, midZ),
			Color = st.FloorColor,
			Parent = mapFolder,
		})
		-- กำแพงกั้นทางวิ่งซ้าย-ขวา
		makePart({ Size = Vector3.new(6, 28, len), Position = Vector3.new(-48, 12, midZ), Color = st.WallColor, Parent = mapFolder })
		makePart({ Size = Vector3.new(6, 28, len), Position = Vector3.new(48, 12, midZ), Color = st.WallColor, Parent = mapFolder })

		-- ซุ้มป้ายบอกชื่อด่านและความต้องการความเร็วแนะนำ
		local arch = makePart({
			Size = Vector3.new(90, 3, 3),
			Position = Vector3.new(0, 18, st.ZStart),
			Color = st.WallColor,
			Material = Enum.Material.Neon,
			Parent = mapFolder,
		})
		addBillboard(
			arch,
			UDim2.fromOffset(280, 60),
			Vector3.new(0, 4, 0),
			string.format("%s (รายได้ x%.1f)", st.Name, st.IncomeMult),
			Color3.fromRGB(250, 204, 21),
			Color3.fromRGB(15, 23, 42)
		)
	end

	-- กำแพงปิดท้ายด่านที่ 4
	makePart({ Size = Vector3.new(102, 28, 6), Position = Vector3.new(0, 12, -503), Color = Color3.fromRGB(161, 98, 7), Parent = mapFolder })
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
	if #pool == 0 then
		return GameConfig.POKEMON_ROSTER[1]
	end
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

	local m, body = buildPokemonModel(pDef, slotPart.Position + Vector3.new(0, 2.2, 0), 0.85, Workspace, false)
	local rInfo = GameConfig.RARITIES[penPoke.Rarity]
	addBillboard(
		body,
		UDim2.fromOffset(180, 56),
		Vector3.new(0, 3.6, 0),
		string.format("[%s] %s
+$%s/s", penPoke.Rarity, penPoke.Name, formatNumber(penPoke.IncomePerSec)),
		rInfo.Color,
		Color3.fromRGB(15, 23, 42)
	)
	penPoke.Model = m
end

local function dropCarriedEggAt(player: Player, dropPos: Vector3)
	local prof = playerProfiles[player]
	if not prof or not prof.CarriedEgg then return end

	local egg = prof.CarriedEgg
	prof.CarriedEgg = nil
	egg.Carrier = nil
	egg.State = "WORLD"

	-- ปลด Weld และวางไข่ตกตรงจุดที่โดนชน
	for _, child in ipairs(egg.Model:GetDescendants()) do
		if child:IsA("BasePart") then
			child.Anchored = true
		end
	end
	local targetPos = Vector3.new(dropPos.X, egg.Tier.Size.Y * 0.5 + 0.3, math.min(dropPos.Z, -42))
	egg.Model:PivotTo(CFrame.new(targetPos))
	egg.Prompt.Enabled = true
	syncPlayerState(player)
end

-- สร้างไข่ (Pokeball) + โปเกม่อนยามเฝ้าไข่ในด่าน
local function spawnEggWithGuard(stage: any, pos: Vector3)
	eggSerial += 1
	local eggId = "Egg_" .. tostring(eggSerial)
	local ballIdx = pickWeightedIndex(stage.BallWeights)
	local tier = GameConfig.POKEBALL_TIERS[ballIdx]

	local eggPos = pos + Vector3.new(0, tier.Size.Y * 0.5, 0)
	local model, core = buildPokeballModel(tier, eggPos, Workspace)

	local rInfo = GameConfig.RARITIES[tier.RarityHint]
	addBillboard(
		core,
		UDim2.fromOffset(170, 48),
		Vector3.new(0, 2.8, 0),
		string.format("%s
(%s | ฟัก %ds)", tier.Name, tier.RarityHint, tier.HatchSec),
		rInfo.Color,
		Color3.fromRGB(15, 23, 42)
	)

	-- สร้าง ProximityPrompt กด E เก็บไข่
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "ขโมย " .. tier.Name
	prompt.ObjectText = "กด E เพื่อเก็บ"
	prompt.KeyboardCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = core

	-- สร้างโปเกม่อนยามเฝ้าไข่ (หลับตลอดจนกว่าจะโดนขโมย)
	local guardDef = GameConfig.POKEMON_ROSTER[7] -- Charizard / เฝ้าไข่
	for _, p in ipairs(GameConfig.POKEMON_ROSTER) do
		if p.Rarity == tier.RarityHint then
			guardDef = p
			break
		end
	end
	local guardHome = pos + Vector3.new(0, 2.6, -5.5)
	local guardModel, guardRoot = buildPokemonModel(guardDef, guardHome, 1.35, Workspace, true)
	local statusLbl = addBillboard(
		guardRoot,
		UDim2.fromOffset(170, 42),
		Vector3.new(0, 4.5, 0),
		"Zzz... กำลังหลับ",
		Color3.fromRGB(147, 197, 253),
		Color3.fromRGB(15, 23, 42)
	)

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

	-- เมื่อผู้เล่นกด E ขโมยไข่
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

		-- เก็บไข่ขึ้นบนหัวผู้เล่น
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

		-- ปลุกโปเกม่อนยามเฝ้าไข่ทันที!
		guardData.AwakeUntil = os.clock() + 18
		guardData.TargetPlayer = player
		statusLbl.Text = "ตื่นแล้ว! ไล่ล่า!!"
		statusLbl.TextColor3 = Color3.fromRGB(254, 202, 202)
		statusLbl.BackgroundColor3 = Color3.fromRGB(153, 27, 27)

		syncPlayerState(player)
	end)
end

-- รีเซ็ตทั้งด่านทุกๆ 10 นาที: เตะผู้เล่นที่อยู่ในด่านออกมาที่ Safe Zone และสุ่มไข่ใหม่ทั้งเซิร์ฟเวอร์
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

	-- เตะผู้เล่นที่อยู่ในด่านขโมยไข่ (Z < -38) กลับออกมาที่ Safe Zone อัตโนมัติ
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and hrp.Position.Z < -38 then
			hrp.CFrame = CFrame.new(0, 4, 35)
		end
		syncPlayerState(plr)
	end

	-- สุ่มวางไข่ชุดใหม่เหมือนกันทั้งเซิร์ฟเวอร์ในทุกด่าน
	for _, st in ipairs(GameConfig.STAGES) do
		local count = 5
		for i = 1, count do
			local rx = math.random(-34, 34)
			local rz = math.random(st.ZEnd + 14, st.ZStart - 14)
			spawnEggWithGuard(st, Vector3.new(rx, 0, rz))
		end
	end

	nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
	broadcastBanner("รีเซ็ตไข่ทั้งหมดในด่านแล้ว! รีบวิ่งไปขโมยโปเกบอลหายาก!", Color3.fromRGB(250, 204, 21))
end

-- จัดการคำสั่งจากฝั่ง Client (ซื้อลู่วิ่ง, ซื้อของคูณความเร็ว, อัปเกรดคอก, กดทิ้งไข่, สลับโหมดช้า)
ActionRemote.OnServerEvent:Connect(function(player: Player, action: string, param: any)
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
			for _, w in ipairs(prof.CarriedEgg.CorePart:GetChildren()) do
				if w.Name == "CarryWeld" then w:Destroy() end
			end
			dropCarriedEggAt(player, hrp.Position)
		end
	end

	syncPlayerState(player)
end)

-- ลูปหลักของเซิร์ฟเวอร์ (เดินยาม, วิ่งบนลู่วิ่ง, นำไข่เข้าคอก, ฟักไข่, จ่ายเงินต่อวินาที, รีเซ็ต 10 นาที)
local lastSecondTick = os.clock()

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()

	-- 1. เช็กเวลารีเซ็ตทุก 10 นาที
	if now >= nextResetTimestamp then
		resetAllStages()
	end

	-- 2. อัปเดต AI โปเกม่อนยามเฝ้าไข่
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
					g.Root.CFrame = CFrame.lookAt(nextPos, targetFlat)
				end

				-- Hitbox ชนตัวผู้เล่น -> กระเด็นไกล + ไข่ตกตรงจุดที่โดนชน + ยามกลับไปหลับต่อ!
				if dist <= 5.2 and (now - (g.LastKnockback[target.UserId] or 0)) > 1.5 then
					g.LastKnockback[target.UserId] = now
					local dropPos = tHrp.Position

					for _, w in ipairs(tProf.CarriedEgg.CorePart:GetChildren()) do
						if w.Name == "CarryWeld" then w:Destroy() end
					end
					dropCarriedEggAt(target, dropPos)

					-- ทำให้ผู้เล่นกระเด็นถอยหลังไปทาง Safe Zone อย่างแรง
					local pushDir = (Vector3.new(0, 0, 1) + Vector3.new((math.random() - 0.5) * 0.4, 0, 0)).Unit
					tHrp.AssemblyLinearVelocity = pushDir * 115 + Vector3.new(0, 48, 0)

					-- ยามกลับไปจุดเดิมและหลับต่อ
					g.AwakeUntil = 0
					g.TargetPlayer = nil
					g.Root.CFrame = CFrame.new(g.HomePos)
					g.StatusLbl.Text = "Zzz... กำลังหลับ"
					g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
					g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
				end
			else
				-- กลับไปนอนหลับที่จุดเดิม
				if (g.Root.Position - g.HomePos).Magnitude > 0.5 then
					g.Root.CFrame = CFrame.new(g.HomePos)
				end
				g.AwakeUntil = 0
				g.TargetPlayer = nil
				g.StatusLbl.Text = "Zzz... กำลังหลับ"
				g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
				g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
			end
		end
	end

	-- 3. ตรวจสอบการยืนบนลู่วิ่ง และการนำไข่ที่ขโมยมาเข้าคอกเพื่อเริ่มฟัก
	for plr, prof in pairs(playerProfiles) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			-- เช็กว่ากำลังวิ่งอยู่บนลู่วิ่งหรือไม่
			if hum.MoveDirection.Magnitude > 0.1 then
				for _, tmPad in ipairs(treadmillPads) do
					local rel = tmPad.Part.CFrame:PointToObjectSpace(hrp.Position)
					if math.abs(rel.X) <= 6.5 and math.abs(rel.Z) <= 10.5 and math.abs(rel.Y) <= 5 then
						local useLv = math.min(prof.TreadmillLevel, tmPad.Level)
						local tmCfg = GameConfig.TREADMILLS[useLv]
						local mult = if prof.ShopMultIndex > 0 then GameConfig.SHOP_ITEMS[prof.ShopMultIndex].Mult else 1.0
						prof.BonusSpeed += (tmCfg.BaseGainPerSec * mult) * dt
						updatePlayerWalkSpeed(plr)
						break
					end
				end
			end

			-- เช็กว่าพาไข่กลับเข้ามาถึงโซนปลอดภัย / คอกของตัวเองหรือยัง (Z > -36)
			if prof.CarriedEgg and hrp.Position.Z > -36 then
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
					for _, p in ipairs(egg.Model:GetDescendants()) do
						if p:IsA("BasePart") then p.Anchored = true end
					end

					local pen = penPads[prof.PenIndex]
					local slotIdx = usedSlots + 1
					local slotPart = pen and pen.SlotParts[slotIdx]
					if slotPart then
						egg.Model:PivotTo(CFrame.new(slotPart.Position + Vector3.new(0, egg.Tier.Size.Y * 0.5 + 0.3, 0)))
					end

					table.insert(prof.IncubatingEggs, egg)
					syncPlayerState(plr)
				end
			end
		end
	end

	-- 4. ทุก 1 วินาที: จ่ายเงินจากโปเกม่อนในคอก + เช็กไข่ฟักเสร็จ + อัปเดต HUD
	if now - lastSecondTick >= 1.0 then
		lastSecondTick = now
		for plr, prof in pairs(playerProfiles) do
			-- จ่ายเงินต่อวินาทีตามโปเกม่อนในคอก
			local income = getTotalIncomePerSec(prof)
			if income > 0 then
				prof.Cash += income
			end

			-- เช็กไข่ที่ฟักครบเวลาแล้ว -> สุ่มโปเกม่อนลงคอก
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
						broadcastBanner(
							string.format("%s ฟักได้ [%s] %s จาก %s!", plr.Name, rolled.Rarity, rolled.Name, egg.Stage.Name),
							rInfo.Color
						)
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
					hrp.CFrame = CFrame.new(0, 4, 35)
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
			pad.Label.Text = "คอก #" .. pad.Index .. " (ว่าง)"
		end
	end
	playerProfiles[player] = nil
end)

buildWorldMap()
resetAllStages()
