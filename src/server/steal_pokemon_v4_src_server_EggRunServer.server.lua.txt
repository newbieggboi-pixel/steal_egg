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
	LastTreadmillNotify: number,
}

local playerProfiles: { [Player]: PlayerProfile } = {}
local worldEggs: { [string]: ActiveEggData } = {}
local worldGuards: { GuardData } = {}
local penPads: { { Index: number, BasePos: Vector3, Owner: Player?, FloorPart: BasePart, Label: TextLabel, SlotParts: { BasePart } } } = {}
local treadmillPads: { { Level: number, Part: BasePart } } = {}

local nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
local eggSerial = 0
local pokeSerial = 0

local STAGE_ARCH_KEYS = {
	[1] = "StageArch_Meadow",
	[2] = "StageArch_Glacier",
	[3] = "StageArch_Magma",
	[4] = "StageArch_GoldenRuins",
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
	for _, name in ipairs({ "PedestalBaseRing", "PedestalGlowRing", "PedestalInnerPad" }) do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Transparency = trans
		end
	end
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
		hum.WalkSpeed = math.min(280, 22 + math.sqrt(totalSpeed) * 2.4)
	end
end

local function getEffectiveSpeed(prof: PlayerProfile): number
	return GameConfig.BASE_START_SPEED + prof.BonusSpeed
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

-- จัดเรียงโมเดลโปเกม่อนในคอกให้ตรงกับสถานะ InPen และช่องว่างจริงเสมอ
local function rebuildPenVisuals(player: Player)
	local prof = playerProfiles[player]
	if not prof then return end
	local pen = penPads[prof.PenIndex]
	if not pen then return end

	-- ล้างโมเดลเก่าในคอกทั้งหมดก่อนจัดวางใหม่
	for _, p in ipairs(prof.AllPokemons) do
		if p.Model then
			p.Model:Destroy()
			p.Model = nil
		end
		if not p.InPen then
			p.SlotIndex = nil
		end
	end

	-- จัดตำแหน่งไข่ที่กำลังฟักให้อยู่ช่องแรกๆ
	local nextSlot = 1
	for _, egg in ipairs(prof.IncubatingEggs) do
		local slotPart = pen.SlotParts[nextSlot]
		if slotPart then
			local halfH = (egg.Tier.Size.Y * 0.5) * 1.18
			egg.Model:PivotTo(CFrame.new(slotPart.Position + Vector3.new(0, halfH + 0.35, 0)))
		end
		nextSlot += 1
	end

	-- วางโปเกม่อนที่อยู่ในคอกลงช่องถัดไป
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

	StateSyncRemote:FireClient(player, {
		Cash = prof.Cash,
		Speed = getEffectiveSpeed(prof),
		IncomePerSec = getTotalIncomePerSec(prof),
		TreadmillLevel = prof.TreadmillLevel,
		ShopMultIndex = prof.ShopMultIndex,
		SlowMode = prof.SlowMode,
		PenLevel = prof.PenLevel,
		MaxSlots = getMaxPenSlots(prof),
		CarryingEggName = if prof.CarriedEgg then prof.CarriedEgg.Tier.Name else nil,
		Incubating = incList,
		PenPokemons = penList,
		BagPokemons = bagList,
		Pokedex = prof.Pokedex,
		ResetRemainingSec = math.max(0, math.ceil(nextResetTimestamp - now)),
	})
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

-- สร้างกำแพงลายตารางหมากรุกขนาดใหญ่สไตล์ Steal a Egg
local function buildCheckeredCliffWall(pos: Vector3, length: number, height: number, isAlongZ: boolean, c1: Color3, c2: Color3, topCapColor: Color3, parent: Instance)
	local segLen = 28
	local count = math.max(1, math.floor(length / segLen))
	local actualSeg = length / count
	local rows = 3
	local rowH = height / rows

	for i = 1, count do
		local offsetAlong = -length * 0.5 + actualSeg * (i - 0.5)
		for r = 1, rows do
			local yPos = pos.Y + rowH * (r - 0.5)
			local col = if (i + r) % 2 == 0 then c1 else c2
			local sz = if isAlongZ then Vector3.new(8, rowH, actualSeg) else Vector3.new(actualSeg, rowH, 8)
			local p = if isAlongZ then Vector3.new(pos.X, yPos, pos.Z + offsetAlong) else Vector3.new(pos.X + offsetAlong, yPos, pos.Z)
			makePart({ Size = sz, Position = p, Color = col, Material = Enum.Material.SmoothPlastic, Parent = parent })
		end
	end

	-- ขอบบนสุดของหน้าผา
	local capSz = if isAlongZ then Vector3.new(10, 2.2, length + 2) else Vector3.new(length + 2, 2.2, 10)
	makePart({ Size = capSz, Position = Vector3.new(pos.X, pos.Y + height + 1.1, pos.Z), Color = topCapColor, Material = Enum.Material.Grass, Parent = parent })
end

-- สร้างแมพขนาดใหญ่พิเศษ (340x220 Lobby + 160x960 4-Stage Canyon Track)
local function buildWorldMap()
	local mapFolder = Workspace:FindFirstChild("StealPokemonMap")
	if mapFolder then mapFolder:Destroy() end
	mapFolder = Instance.new("Folder")
	mapFolder.Name = "StealPokemonMap"
	mapFolder.Parent = Workspace

	-- 1. โซนปลอดภัยขนาดใหญ่ (Safe Zone Lobby: กว้าง 340 x ยาว 220)
	makePart({ Name = "SafeZoneFloor", Size = Vector3.new(340, 6, 220), Position = Vector3.new(0, -3, 50), Color = Color3.fromRGB(74, 222, 128), Material = Enum.Material.Grass, Parent = mapFolder })
	makePart({ Name = "LobbyPlaza", Size = Vector3.new(96, 0.35, 145), Position = Vector3.new(0, 0.18, 22), Color = Color3.fromRGB(226, 232, 240), Material = Enum.Material.Cobblestone, Parent = mapFolder })
	makePart({ Name = "SafeBorder", Size = Vector3.new(160, 0.5, 3), Position = Vector3.new(0, 0.25, -59), Color = Color3.fromRGB(56, 189, 248), Material = Enum.Material.Neon, Parent = mapFolder })

	-- กำแพงหน้าผาลายตารางล้อมรอบล็อบบี้สูง 34 studs
	local cliffBrown1 = Color3.fromRGB(184, 122, 62)
	local cliffBrown2 = Color3.fromRGB(148, 92, 42)
	local cliffGreenTop = Color3.fromRGB(34, 197, 94)
	buildCheckeredCliffWall(Vector3.new(-174, 0, 50), 220, 34, true, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(174, 0, 50), 220, 34, true, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(0, 0, 164), 356, 34, false, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	-- กำแพงเชื่อมหน้าทางเข้าด่านซ้าย-ขวา
	buildCheckeredCliffWall(Vector3.new(-127, 0, -60), 94, 34, false, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)
	buildCheckeredCliffWall(Vector3.new(127, 0, -60), 94, 34, false, cliffBrown1, cliffBrown2, cliffGreenTop, mapFolder)

	-- ต้นไม้ใหญ่และก้อนหินประดับรอบล็อบบี้
	for _, tp in ipairs({
		Vector3.new(-145, 0, -35), Vector3.new(145, 0, -35),
		Vector3.new(-148, 0, 135), Vector3.new(148, 0, 135),
		Vector3.new(-62, 0, -35), Vector3.new(62, 0, -35),
	}) do
		ModelBuilder.BuildFestiveTree(tp, 1.35, false, mapFolder)
	end

	-- วางร้านค้า (ShopStall) พร้อมปุ่มกดเปิดร้านค้าในฉาก + เครื่องหลอมรวม (FusionMachine)
	local shopModel = ModelBuilder.BuildProps("ShopStall", Vector3.new(-36, 0, -36), mapFolder)
	if shopModel.PrimaryPart then
		addCleanBillboard(shopModel.PrimaryPart, UDim2.fromOffset(160, 40), Vector3.new(0, 11.2, 0), "ร้านค้าอัปเกรด", Color3.fromRGB(254, 240, 138), 60, Color3.fromRGB(15, 23, 42))
	end

	local fusionModel = ModelBuilder.BuildProps("FusionMachine", Vector3.new(36, 0, -36), mapFolder)
	if fusionModel.PrimaryPart then
		addCleanBillboard(fusionModel.PrimaryPart, UDim2.fromOffset(170, 40), Vector3.new(0, 11.2, 0), "เครื่องหลอมรวม", Color3.fromRGB(192, 132, 252), 60, Color3.fromRGB(15, 23, 42))
	end

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "MainSpawn"
	spawnLoc.Size = Vector3.new(18, 0.6, 18)
	spawnLoc.Position = Vector3.new(0, 0.3, 68)
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Neutral = true
	spawnLoc.Color = Color3.fromRGB(52, 211, 153)
	spawnLoc.Parent = mapFolder

	-- 2. คอกของผู้เล่น 6 คอกขนาดใหญ่ (34x32 studs ต่อคอก)
	local penCoords = {
		Vector3.new(-118, 0, 10),
		Vector3.new(-118, 0, 62),
		Vector3.new(-118, 0, 114),
		Vector3.new(118, 0, 10),
		Vector3.new(118, 0, 62),
		Vector3.new(118, 0, 114),
	}

	for idx, center in ipairs(penCoords) do
		local penFloor = makePart({ Name = "PlayerPen_" .. tostring(idx), Size = Vector3.new(36, 0.5, 34), Position = center + Vector3.new(0, 0.25, 0), Color = Color3.fromRGB(34, 197, 94), Parent = mapFolder })

		for _, yH in ipairs({ 1.4, 3.0 }) do
			makePart({ Size = Vector3.new(36, 0.55, 0.7), Position = center + Vector3.new(0, yH, -17), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			makePart({ Size = Vector3.new(36, 0.55, 0.7), Position = center + Vector3.new(0, yH, 17), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			makePart({ Size = Vector3.new(0.7, 0.55, 34), Position = center + Vector3.new(-18, yH, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			makePart({ Size = Vector3.new(0.7, 0.55, 34), Position = center + Vector3.new(18, yH, 0), Color = Color3.fromRGB(146, 64, 14), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
		end
		for _, cx in ipairs({ -18, 0, 18 }) do
			for _, cz in ipairs({ -17, 17 }) do
				makePart({ Size = Vector3.new(1.3, 4.2, 1.3), Position = center + Vector3.new(cx, 2.1, cz), Color = Color3.fromRGB(120, 53, 15), Material = Enum.Material.WoodPlanks, Parent = mapFolder })
			end
		end

		local slotParts = {}
		for s = 1, 6 do
			local row = math.floor((s - 1) / 3)
			local col = (s - 1) % 3
			local sp = makePart({
				Name = "Slot_" .. tostring(s),
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 8.2, 8.2),
				CFrame = CFrame.new(center + Vector3.new((col - 1) * 11, 0.65, (row - 0.5) * 12)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(254, 240, 138),
				Parent = mapFolder,
			})
			table.insert(slotParts, sp)
		end

		local sign = makePart({ Size = Vector3.new(14, 3.6, 0.9), Position = center + Vector3.new(0, 4.6, -17.3), Color = Color3.fromRGB(30, 41, 59), Parent = mapFolder })
		local lbl = addCleanBillboard(sign, UDim2.fromOffset(200, 44), Vector3.new(0, 2.4, 0), "คอก #" .. tostring(idx) .. " (ว่าง)", Color3.fromRGB(255, 255, 255), 55, Color3.fromRGB(15, 23, 42))

		table.insert(penPads, { Index = idx, BasePos = center, Owner = nil, FloorPart = penFloor, Label = lbl, SlotParts = slotParts })
	end

	-- 3. แท่นลู่วิ่ง 3D ทั้ง 5 ระดับวางเด่นกลางล็อบบี้ (กดหรือเดินเหยียบก็เพิ่มความเร็วทันที)
	makePart({ Name = "TreadmillDeck", Size = Vector3.new(84, 0.6, 22), Position = Vector3.new(0, 0.3, 22), Color = Color3.fromRGB(30, 41, 59), Material = Enum.Material.Metal, Parent = mapFolder })
	for i, tm in ipairs(GameConfig.TREADMILLS) do
		local tmPos = Vector3.new(-32 + (i - 1) * 16, 0.6, 22)
		local tmModel = ModelBuilder.BuildProps("Treadmill_" .. tostring(tm.Level), tmPos, mapFolder)
		local pad = tmModel.PrimaryPart
		if pad then
			-- สร้างแผ่นตรวจจับการยืนบนลู่วิ่งขนาดใหญ่ให้เหยียบติดง่าย 100%
			local sensor = makePart({
				Name = "TreadmillSensor_" .. tostring(tm.Level),
				Size = Vector3.new(11, 1.5, 16),
				Position = tmPos + Vector3.new(0, 0.8, 0),
				Color = tm.Color,
				Transparency = 0.65,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = mapFolder,
			})
			addCleanBillboard(pad, UDim2.fromOffset(160, 44), Vector3.new(0, 5.8, -2.0), "ลู่วิ่ง Lv." .. tostring(tm.Level) .. "\n+" .. formatNumber(tm.BaseGainPerSec) .. " Speed/s", Color3.fromRGB(255, 255, 255), 48, Color3.fromRGB(15, 23, 42))
			table.insert(treadmillPads, { Level = tm.Level, Part = sensor })
		end
	end

	-- 4. ทางวิ่งขโมยไข่ 4 ด่านขนาดยักษ์ (กว้าง 160 studs, ยาว 960 studs)
	for _, st in ipairs(GameConfig.STAGES) do
		local len = math.abs(st.ZEnd - st.ZStart)
		local midZ = (st.ZStart + st.ZEnd) * 0.5
		local floorMat = if st.Index == 1 then Enum.Material.Grass elseif st.Index == 2 then Enum.Material.Ice elseif st.Index == 3 then Enum.Material.Slate else Enum.Material.Sandstone

		makePart({ Name = "StageFloor_" .. tostring(st.Index), Size = Vector3.new(160, 6, len), Position = Vector3.new(0, -3, midZ), Color = st.FloorColor, Material = floorMat, Parent = mapFolder })

		-- กำแพงหน้าผาลายตารางสูง 36 studs ตามธีมด่าน
		local w1 = st.WallColor
		local w2 = st.WallColor:Lerp(Color3.new(0, 0, 0), 0.22)
		local topCap = if st.Index == 1 then Color3.fromRGB(34, 197, 94) elseif st.Index == 2 then Color3.fromRGB(240, 249, 255) elseif st.Index == 3 then Color3.fromRGB(249, 115, 22) else Color3.fromRGB(250, 204, 21)
		buildCheckeredCliffWall(Vector3.new(-84, 0, midZ), len, 36, true, w1, w2, topCap, mapFolder)
		buildCheckeredCliffWall(Vector3.new(84, 0, midZ), len, 36, true, w1, w2, topCap, mapFolder)

		-- ซุ้มประตูใหญ่กลางด่าน
		local archKey = STAGE_ARCH_KEYS[st.Index] or "StageArch_Meadow"
		local archModel = ModelBuilder.BuildProps(archKey, Vector3.new(0, 0, st.ZStart), mapFolder)
		if archModel.PrimaryPart then
			addCleanBillboard(archModel.PrimaryPart, UDim2.fromOffset(260, 50), Vector3.new(0, 19.5, 0), tostring(st.Name) .. " (รายได้ x" .. string.format("%.1f", st.IncomeMult) .. ")", Color3.fromRGB(250, 204, 21), 110, Color3.fromRGB(15, 23, 42))
		end

		-- ของตกแต่งพรีเมียมในแต่ละด่าน
		for z = st.ZStart - 35, st.ZEnd + 35, -55 do
			for _, side in ipairs({ -66, 66 }) do
				if st.Index == 1 then
					ModelBuilder.BuildFestiveTree(Vector3.new(side, 0, z), 1.35, false, mapFolder)
				elseif st.Index == 2 then
					ModelBuilder.BuildCrystalCluster(Color3.fromRGB(56, 189, 248), Vector3.new(side, 0, z), 1.6, mapFolder)
				elseif st.Index == 3 then
					ModelBuilder.BuildLavaGeyser(Vector3.new(side * 0.85, 0, z), 1.5, mapFolder)
					-- น้ำตกลาวาไหลลงจากหน้าผา
					makePart({ Size = Vector3.new(5, 36, 1.5), Position = Vector3.new(side > 0 and 79.5 or -79.5, 18, z), Color = Color3.fromRGB(249, 115, 22), Material = Enum.Material.Neon, CanCollide = false, Parent = mapFolder })
				else
					ModelBuilder.BuildGoldenTemple(Vector3.new(side * 0.9, 0, z), 1.35, mapFolder)
				end
			end
		end
	end

	-- หน้าผาปิดท้ายด่านที่ 4
	buildCheckeredCliffWall(Vector3.new(0, 0, -1024), 176, 36, false, Color3.fromRGB(161, 98, 7), Color3.fromRGB(120, 72, 12), Color3.fromRGB(250, 204, 21), mapFolder)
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
	local targetPos = Vector3.new(dropPos.X, halfH, math.min(dropPos.Z, -64))
	egg.Model:PivotTo(CFrame.new(targetPos))
	egg.Prompt.Enabled = true
	syncPlayerState(player)
end

local function spawnEggWithGuard(stage: any, pos: Vector3)
	eggSerial += 1
	local eggId = "Egg_" .. tostring(eggSerial)
	local ballIdx = pickWeightedIndex(stage.BallWeights)
	local tier = GameConfig.POKEBALL_TIERS[ballIdx]

	local halfH = (tier.Size.Y * 0.5) * 1.18
	local eggPos = pos + Vector3.new(0, halfH, 0)
	local model, core = ModelBuilder.BuildPokeball(tier.Id, eggPos, Workspace)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "เก็บ " .. tostring(tier.Name)
	prompt.ObjectText = tostring(tier.RarityHint) .. " • ฟัก " .. tostring(tier.HatchSec) .. " วิ"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.12
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.ClickablePrompt = true
	prompt.Parent = core

	local guardName = stage.GuardPokemon or "Snorlax"
	local guardScale = 1.65
	local guardHome = pos + Vector3.new(0, 0, -9.0)
	local guardModel, guardRoot = ModelBuilder.BuildPokemon(guardName, guardHome, guardScale, Workspace)
	guardModel:PivotTo(CFrame.new(guardHome) * CFrame.Angles(0, math.pi, 0))

	local statusLbl = addCleanBillboard(guardRoot, UDim2.fromOffset(130, 32), Vector3.new(0, 7.4 * guardScale, 0), "Zzz...", Color3.fromRGB(147, 197, 253), 42, Color3.fromRGB(15, 23, 42))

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
			notifyPlayer(player, "คุณถือไข่อยู่แล้ว! รีบวิ่งกลับคอกก่อน!", Color3.fromRGB(248, 113, 113))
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

		guardData.AwakeUntil = os.clock() + 25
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
		if hrp and hrp.Position.Z < -58 then
			hrp.CFrame = CFrame.new(0, 4, 68)
		end
		syncPlayerState(plr)
	end

	for _, st in ipairs(GameConfig.STAGES) do
		for i = 1, 7 do
			local rx = math.random(-54, 54)
			local rz = math.random(st.ZEnd + 22, st.ZStart - 22)
			spawnEggWithGuard(st, Vector3.new(rx, 0, rz))
		end
	end

	nextResetTimestamp = os.clock() + GameConfig.MAP_RESET_INTERVAL_SEC
	broadcastBanner("รีเซ็ตไข่ทั้งหมดในด่านแล้ว! รีบวิ่งไปขโมยโปเกบอล!", Color3.fromRGB(250, 204, 21))
end

-- ระบบคำสั่งจาก Client: ร้านค้า + กระเป๋าโปเกม่อน + ปุ่มใส่ตัวที่ดีที่สุด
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
			notifyPlayer(player, "ปลดล็อก " .. tostring(tm.Name) .. " (+" .. formatNumber(tm.BaseGainPerSec) .. " Speed/s) สำเร็จ!", Color3.fromRGB(74, 222, 128))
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
			notifyPlayer(player, "ซื้อ " .. tostring(item.Name) .. " (ตัวคูณ x" .. string.format("%.1f", item.Mult) .. ") สำเร็จ!", Color3.fromRGB(74, 222, 128))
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
		local usedSlots = #prof.IncubatingEggs + inPenCount
		if usedSlots >= maxSlots then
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
		-- เรียงโปเกม่อนทั้งหมดจากรายได้ต่อวินาทีมากที่สุด -> น้อยที่สุด
		table.sort(prof.AllPokemons, function(a: OwnedPokemon, b: OwnedPokemon)
			return a.IncomePerSec > b.IncomePerSec
		end)
		for idx, p in ipairs(prof.AllPokemons) do
			p.InPen = (idx <= availablePokeSlots)
		end
		rebuildPenVisuals(player)
		notifyPlayer(player, "ใส่โปเกม่อนที่รายได้ดีที่สุดลงคอกแล้ว!", Color3.fromRGB(250, 204, 21))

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

	-- AI โปเกม่อนยามเฝ้าไข่
	for _, g in ipairs(worldGuards) do
		if g.Root and g.Root.Parent then
			local target = g.TargetPlayer
			local tChar = target and target.Character
			local tHrp = tChar and tChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			local tProf = target and playerProfiles[target]

			if target and tHrp and tProf and tProf.CarriedEgg and tProf.CarriedEgg.Guard == g and now < g.AwakeUntil and tHrp.Position.Z < -58 then
				local targetFlat = Vector3.new(tHrp.Position.X, g.HomePos.Y, tHrp.Position.Z)
				local delta = targetFlat - g.Root.Position
				local dist = delta.Magnitude

				if dist > 0.2 then
					local step = math.min(dist, g.Speed * dt)
					local nextPos = g.Root.Position + delta.Unit * step
					local bobY = math.abs(math.sin(now * 14)) * 0.85
					g.Model:PivotTo(CFrame.lookAt(nextPos + Vector3.new(0, bobY, 0), targetFlat + Vector3.new(0, bobY, 0)))
				end

				if dist <= 6.2 and (now - (g.LastKnockback[target.UserId] or 0)) > 1.5 then
					g.LastKnockback[target.UserId] = now
					local dropPos = tHrp.Position
					dropCarriedEggAt(target, dropPos)

					local pushDir = (Vector3.new(0, 0, 1) + Vector3.new((math.random() - 0.5) * 0.4, 0, 0)).Unit
					tHrp.AssemblyLinearVelocity = pushDir * 135 + Vector3.new(0, 55, 0)

					g.AwakeUntil = 0
					g.TargetPlayer = nil
					g.Model:PivotTo(CFrame.new(g.HomePos) * CFrame.Angles(0, math.pi, 0))
					g.StatusLbl.Text = "Zzz..."
					g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
					g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
				end
			else
				if (g.Root.Position - g.HomePos).Magnitude > 0.5 then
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

	-- ลู่วิ่ง: ยืนหรือเดินบนลู่วิ่งก็เพิ่มความเร็วทันที!
	for plr, prof in pairs(playerProfiles) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			for _, tmPad in ipairs(treadmillPads) do
				local rel = tmPad.Part.CFrame:PointToObjectSpace(hrp.Position)
				if math.abs(rel.X) <= 6.2 and math.abs(rel.Z) <= 9.0 and math.abs(rel.Y) <= 7.0 then
					local useLv = math.min(prof.TreadmillLevel, tmPad.Level)
					local tmCfg = GameConfig.TREADMILLS[useLv]
					local mult = if prof.ShopMultIndex > 0 then GameConfig.SHOP_ITEMS[prof.ShopMultIndex].Mult else 1.0
					local gain = (tmCfg.BaseGainPerSec * mult) * dt
					prof.BonusSpeed += gain
					updatePlayerWalkSpeed(plr)

					if now - prof.LastTreadmillNotify >= 2.0 then
						prof.LastTreadmillNotify = now
						if prof.TreadmillLevel < tmPad.Level then
							notifyPlayer(plr, "กำลังใช้ลู่วิ่ง Lv." .. tostring(useLv) .. " (ปลดล็อก Lv." .. tostring(tmPad.Level) .. " ในร้านค้าได้)", Color3.fromRGB(125, 211, 252))
						else
							notifyPlayer(plr, "วิ่งลู่วิ่ง Lv." .. tostring(useLv) .. " (+" .. formatNumber(tmCfg.BaseGainPerSec * mult) .. " Speed/s)", Color3.fromRGB(253, 224, 71))
						end
					end
					break
				end
			end

			-- นำไข่กลับเข้าโซนปลอดภัย (Z > -58)
			if prof.CarriedEgg and hrp.Position.Z > -58 then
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

					for _, w in ipairs(egg.CorePart:GetChildren()) do
						if w.Name == "CarryWeld" then w:Destroy() end
					end
					egg.CorePart.Anchored = true
					setPokeballPedestalVisible(egg.Model, true)

					table.insert(prof.IncubatingEggs, egg)
					rebuildPenVisuals(plr)
					syncPlayerState(plr)
					notifyPlayer(plr, "วาง " .. tostring(egg.Tier.Name) .. " ลงแท่นฟักแล้ว!", Color3.fromRGB(74, 222, 128))
				else
					-- ถ้าคอกเต็ม ให้เก็บตัวที่รายได้น้อยสุดในคอกเข้ากระเป๋าอัตโนมัติ เพื่อให้วางไข่ฟักได้ไม่ติดขัด!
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

	-- จ่ายเงิน & ฟักไข่ทุก 1 วินาที
	if now - lastSecondTick >= 1.0 then
		lastSecondTick = now
		for plr, prof in pairs(playerProfiles) do
			local income = getTotalIncomePerSec(prof)
			if income > 0 then
				prof.Cash += income
			end

			local hatchedAny = false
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
					hatchedAny = true

					if rolled.Rarity == "Legendary" or rolled.Rarity == "Mythical" then
						broadcastBanner(tostring(plr.Name) .. " ฟักได้ [" .. tostring(rolled.Rarity) .. "] " .. tostring(rolled.Name) .. "!", rInfo.Color)
					else
						notifyPlayer(plr, "ฟักได้ [" .. tostring(rolled.Rarity) .. "] " .. tostring(rolled.Name) .. " (+$" .. formatNumber(finalIncome) .. "/s)!", rInfo.Color)
					end
				end
			end

			if hatchedAny then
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
		AllPokemons = {},
		Pokedex = {},
		PenIndex = assignedPen,
		LastTreadmillNotify = 0,
	}

	player.CharacterAdded:Connect(function(char: Model)
		local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		if hrp then
			task.defer(function()
				if hrp.Parent then
					hrp.CFrame = CFrame.new(0, 4, 68)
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
			dropCarriedEggAt(player, Vector3.new(0, 2, -80))
		end
		for _, p in ipairs(prof.AllPokemons) do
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
