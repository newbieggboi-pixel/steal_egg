--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RemotesFolder = ReplicatedStorage:FindFirstChild("EggRemotes") or Instance.new("Folder")
RemotesFolder.Name = "EggRemotes"
RemotesFolder.Parent = ReplicatedStorage

local EggStateSync = RemotesFolder:FindFirstChild("EggStateSync") :: RemoteEvent?
if not EggStateSync then
	local ev = Instance.new("RemoteEvent")
	ev.Name = "EggStateSync"
	ev.Parent = RemotesFolder
	EggStateSync = ev
end

local EGG_TIERS = {
	{ Name = "Poke Egg", Points = 10, SpeedPenalty = 2, Color = Color3.fromRGB(255, 245, 225), Size = Vector3.new(2.2, 2.8, 2.2) },
	{ Name = "Great Poke Egg", Points = 30, SpeedPenalty = 4, Color = Color3.fromRGB(96, 165, 250), Size = Vector3.new(2.5, 3.2, 2.5) },
	{ Name = "Master Poke Egg", Points = 75, SpeedPenalty = 6, Color = Color3.fromRGB(192, 132, 252), Size = Vector3.new(2.8, 3.6, 2.8) },
}

local MAX_CARRY_EGGS = 2
local BASE_WALK_SPEED = 20
local RESPAWN_DELAY = 4

-- ตั้งค่าระบบ Guard นอนหลับ -> ตื่นเมื่อไข่ถูกขโมย -> วิ่งไล่จับ
local GUARD_WAKE_RADIUS = 45
local GUARD_CATCH_RADIUS = 4.2
local GUARD_CHASE_SPEED = 22
local GUARD_SLEEP_AFTER_SEC = 7

type CarriedEgg = {
	TierName: string,
	Points: number,
	SpeedPenalty: number,
	Color: Color3,
}

type GuardEntry = {
	Model: Model,
	Root: BasePart,
	HomePos: Vector3,
	StatusLbl: TextLabel,
	AwakeUntil: number,
	TargetPlayer: Player?,
}

local playerScores: { [Player]: number } = {}
local playerCarried: { [Player]: { CarriedEgg } } = {}
local activeEggParts: { [BasePart]: { SpawnPart: BasePart, Points: number, SpeedPenalty: number, TierName: string, Color: Color3 } } = {}
local spawnOccupied: { [BasePart]: boolean } = {}
local debounceMap: { [string]: number } = {}
local guards: { GuardEntry } = {}

local function canTrigger(key: string, cooldown: number): boolean
	local now = os.clock()
	local last = debounceMap[key] or 0
	if now - last < cooldown then
		return false
	end
	debounceMap[key] = now
	return true
end

local function getCarriedPoints(player: Player): number
	local total = 0
	for _, item in ipairs(playerCarried[player] or {}) do
		total += item.Points
	end
	return total
end

local function syncPlayerHUD(player: Player)
	if not player.Parent or not EggStateSync then return end
	local list = playerCarried[player] or {}
	EggStateSync:FireClient(player, {
		Score = playerScores[player] or 0,
		CarriedCount = #list,
		MaxCarry = MAX_CARRY_EGGS,
		CarriedPoints = getCarriedPoints(player),
	})
end

local function refreshCarryVisualsAndSpeed(player: Player)
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local list = playerCarried[player] or {}

	local totalPenalty = 0
	for _, item in ipairs(list) do
		totalPenalty += item.SpeedPenalty
	end

	if humanoid then
		humanoid.WalkSpeed = math.max(8, BASE_WALK_SPEED - totalPenalty)
	end

	if hrp then
		for _, child in ipairs(hrp:GetChildren()) do
			if child.Name == "CarriedEggVisual" then
				child:Destroy()
			end
		end

		for i, item in ipairs(list) do
			local visual = Instance.new("Part")
			visual.Name = "CarriedEggVisual"
			visual.Shape = Enum.PartType.Ball
			visual.Material = Enum.Material.SmoothPlastic
			visual.Color = item.Color
			visual.Size = Vector3.new(1.5, 1.9, 1.5)
			visual.Massless = true
			visual.CanCollide = false
			visual.Anchored = false
			visual.CFrame = hrp.CFrame * CFrame.new(0, 2.2 + ((i - 1) * 1.4), -0.4)
			visual.Parent = hrp

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hrp
			weld.Part1 = visual
			weld.Parent = visual
		end
	end

	syncPlayerHUD(player)
end

local function wakeGuardsForPlayer(thief: Player)
	local now = os.clock()
	for _, g in ipairs(guards) do
		if g.Root and g.Root.Parent then
			local thiefChar = thief.Character
			local thiefHrp = thiefChar and thiefChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			if thiefHrp then
				local dist = (thiefHrp.Position - g.Root.Position).Magnitude
				if dist <= GUARD_WAKE_RADIUS or g.AwakeUntil > now then
					g.AwakeUntil = now + GUARD_SLEEP_AFTER_SEC
					g.TargetPlayer = thief
				end
			end
		end
	end
end

local function createGuardNPC(name: string, spawnPos: Vector3, parentFolder: Instance): GuardEntry
	local model = Instance.new("Model")
	model.Name = name

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.2, 4.2, 3.2)
	root.Position = spawnPos
	root.Anchored = true
	root.CanCollide = false
	root.Material = Enum.Material.SmoothPlastic
	root.Color = Color3.fromRGB(99, 102, 241)
	root.Parent = model

	local visor = Instance.new("Part")
	visor.Name = "Visor"
	visor.Size = Vector3.new(2.2, 0.9, 0.8)
	visor.Anchored = true
	visor.CanCollide = false
	visor.Material = Enum.Material.SmoothPlastic
	visor.Color = Color3.fromRGB(148, 163, 184)
	visor.CFrame = root.CFrame * CFrame.new(0, 0.8, -1.35)
	visor.Parent = model

	local bill = Instance.new("BillboardGui")
	bill.Name = "GuardStatusGui"
	bill.Size = UDim2.fromOffset(130, 34)
	bill.StudsOffset = Vector3.new(0, 3.4, 0)
	bill.AlwaysOnTop = true
	bill.Parent = root

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	lbl.BackgroundTransparency = 0.25
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = 14
	lbl.TextColor3 = Color3.fromRGB(147, 197, 253)
	lbl.Text = "Zzz... SLEEPING"
	lbl.Parent = bill

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = lbl

	model.PrimaryPart = root
	model.Parent = parentFolder

	return {
		Model = model,
		Root = root,
		HomePos = spawnPos,
		StatusLbl = lbl,
		AwakeUntil = 0,
		TargetPlayer = nil,
	}
end

local function ensureArenaZones()
	local arenaFloor = Workspace:FindFirstChild("ArenaFloor") :: BasePart?
	if not arenaFloor then
		local fl = Instance.new("Part")
		fl.Name = "ArenaFloor"
		fl.Size = Vector3.new(120, 4, 140)
		fl.Position = Vector3.new(0, -2, -35) -- ผิวบนสุดอยู่พอดีที่ Y = 0
		fl.Anchored = true
		fl.CanCollide = true
		fl.Material = Enum.Material.SmoothPlastic
		fl.Color = Color3.fromRGB(71, 85, 105)
		fl.Parent = Workspace
		arenaFloor = fl
	else
		arenaFloor.Anchored = true
		arenaFloor.CanCollide = true
	end

	local safeZone = Workspace:FindFirstChild("SafeZone") :: BasePart?
	if not safeZone then
		local sz = Instance.new("Part")
		sz.Name = "SafeZone"
		sz.Size = Vector3.new(18, 1, 18)
		sz.Position = Vector3.new(0, 0.5, 0)
		sz.Anchored = true
		sz.CanCollide = true
		sz.Material = Enum.Material.SmoothPlastic
		sz.Color = Color3.fromRGB(52, 211, 153)
		sz.Parent = Workspace
		safeZone = sz
	else
		safeZone.Anchored = true
		safeZone.CanCollide = true
	end

	local spawnLoc = Workspace:FindFirstChildOfClass("SpawnLocation")
	if not spawnLoc then
		local sp = Instance.new("SpawnLocation")
		sp.Name = "SafeSpawnLocation"
		sp.Size = Vector3.new(6, 1, 6)
		sp.Position = Vector3.new(0, 1.5, 0)
		sp.Anchored = true
		sp.CanCollide = true
		sp.Neutral = true
		sp.Transparency = 0.35
		sp.Material = Enum.Material.SmoothPlastic
		sp.Color = Color3.fromRGB(16, 185, 129)
		sp.Parent = Workspace
		spawnLoc = sp
	else
		spawnLoc.Anchored = true
		spawnLoc.CanCollide = true
	end

	local spawnFolder = Workspace:FindFirstChild("SpawnPoints") :: Folder?
	if not spawnFolder then
		local sf = Instance.new("Folder")
		sf.Name = "SpawnPoints"
		sf.Parent = Workspace
		spawnFolder = sf

		local offsets = {
			Vector3.new(0, 0.5, -35),
			Vector3.new(-22, 0.5, -50),
			Vector3.new(22, 0.5, -50),
			Vector3.new(0, 0.5, -70),
		}
		for idx, pos in ipairs(offsets) do
			local pt = Instance.new("Part")
			pt.Name = "EggSpawn_" .. tostring(idx)
			pt.Size = Vector3.new(4, 1, 4)
			pt.Position = pos
			pt.Anchored = true
			pt.CanCollide = false
			pt.Transparency = 0.5
			pt.Material = Enum.Material.SmoothPlastic
			pt.Color = Color3.fromRGB(250, 204, 21)
			pt.Parent = spawnFolder
		end
	end

	local hazardsFolder = Workspace:FindFirstChild("Hazards") :: Folder?
	if not hazardsFolder then
		local hf = Instance.new("Folder")
		hf.Name = "Hazards"
		hf.Parent = Workspace
		hazardsFolder = hf

		local hazardOffsets = {
			Vector3.new(-10, 1, -24),
			Vector3.new(10, 1, -24),
			Vector3.new(0, 1, -52),
		}
		for idx, pos in ipairs(hazardOffsets) do
			local hz = Instance.new("Part")
			hz.Name = "TrapZone_" .. tostring(idx)
			hz.Size = Vector3.new(8, 2, 8)
			hz.Position = pos
			hz.Anchored = true
			hz.CanCollide = false
			hz.Material = Enum.Material.SmoothPlastic
			hz.Color = Color3.fromRGB(239, 68, 68)
			hz.Parent = hazardsFolder
		end
	end

	local guardsFolder = Workspace:FindFirstChild("Guards") :: Folder?
	if not guardsFolder then
		local gf = Instance.new("Folder")
		gf.Name = "Guards"
		gf.Parent = Workspace
		guardsFolder = gf

		local guardSpawns = {
			Vector3.new(-14, 2.1, -44),
			Vector3.new(14, 2.1, -44),
			Vector3.new(0, 2.1, -64),
		}
		for idx, gPos in ipairs(guardSpawns) do
			table.insert(guards, createGuardNPC("EggGuard_" .. tostring(idx), gPos, guardsFolder))
		end
	end

	return safeZone, spawnFolder, hazardsFolder, spawnLoc
end

local function spawnEggAt(spawnPart: BasePart)
	if not spawnPart or not spawnPart.Parent or spawnOccupied[spawnPart] then
		return
	end
	spawnOccupied[spawnPart] = true

	local roll = math.random(1, 100)
	local tier = EGG_TIERS[1]
	if roll > 85 then
		tier = EGG_TIERS[3]
	elseif roll > 55 then
		tier = EGG_TIERS[2]
	end

	local egg = Instance.new("Part")
	egg.Name = "CollectibleEgg"
	egg.Shape = Enum.PartType.Ball
	egg.Material = Enum.Material.SmoothPlastic
	egg.Color = tier.Color
	egg.Size = tier.Size
	egg.Anchored = true
	egg.CanCollide = false
	egg.CFrame = spawnPart.CFrame * CFrame.new(0, tier.Size.Y * 0.5 + 0.5, 0)
	egg.Parent = Workspace

	activeEggParts[egg] = {
		SpawnPart = spawnPart,
		Points = tier.Points,
		SpeedPenalty = tier.SpeedPenalty,
		TierName = tier.Name,
		Color = tier.Color,
	}

	egg.Touched:Connect(function(hit: BasePart)
		if not egg.Parent then return end
		local char = hit.Parent
		local player = char and Players:GetPlayerFromCharacter(char)
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if not player or not humanoid or humanoid.Health <= 0 then return end

		if not canTrigger("pickup_" .. player.UserId .. "_" .. tostring(egg), 0.25) then
			return
		end

		local carried = playerCarried[player]
		if not carried or #carried >= MAX_CARRY_EGGS then
			return
		end

		local meta = activeEggParts[egg]
		if not meta then return end

		table.insert(carried, {
			TierName = meta.TierName,
			Points = meta.Points,
			SpeedPenalty = meta.SpeedPenalty,
			Color = meta.Color,
		})

		activeEggParts[egg] = nil
		egg:Destroy()
		refreshCarryVisualsAndSpeed(player)
		wakeGuardsForPlayer(player)

		task.delay(RESPAWN_DELAY, function()
			spawnOccupied[spawnPart] = false
			spawnEggAt(spawnPart)
		end)
	end)
end

local function dropCarriedEggsAndReset(player: Player, safeZone: BasePart?)
	playerCarried[player] = {}
	refreshCarryVisualsAndSpeed(player)

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp and safeZone then
		hrp.CFrame = safeZone.CFrame * CFrame.new(0, 4.5, 0)
	end
end

local function deliverCarriedEggs(player: Player)
	local carried = playerCarried[player]
	if not carried or #carried == 0 then return end

	local earned = getCarriedPoints(player)
	playerScores[player] = (playerScores[player] or 0) + earned
	playerCarried[player] = {}
	refreshCarryVisualsAndSpeed(player)
end

local function hookSafeZone(safeZone: BasePart?)
	if not safeZone then return end

	safeZone.Touched:Connect(function(hit: BasePart)
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if not player then return end
		if not canTrigger("deliver_" .. player.UserId, 0.4) then return end
		deliverCarriedEggs(player)
	end)
end

local function hookHazards(hazardsFolder: Folder?, safeZone: BasePart?)
	if not hazardsFolder then return end

	for _, obj in ipairs(hazardsFolder:GetDescendants()) do
		if obj:IsA("BasePart") then
			obj.Touched:Connect(function(hit: BasePart)
				local player = Players:GetPlayerFromCharacter(hit.Parent)
				if not player then return end
				local carried = playerCarried[player]
				if not carried or #carried == 0 then return end
				if not canTrigger("hazard_" .. player.UserId, 0.8) then return end
				dropCarriedEggsAndReset(player, safeZone)
			end)
		end
	end
end

local function findNearestEggCarrier(fromPos: Vector3): (Player?, BasePart?)
	local bestPlayer: Player? = nil
	local bestHrp: BasePart? = nil
	local bestDist = math.huge

	for plr, list in pairs(playerCarried) do
		if list and #list > 0 then
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and hum.Health > 0 and hrp then
				local d = (hrp.Position - fromPos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlayer = plr
					bestHrp = hrp
				end
			end
		end
	end

	return bestPlayer, bestHrp
end

local safeZonePart, spawnFolderPart, hazardsFolderPart, spawnLocPart = ensureArenaZones()

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()

	for _, g in ipairs(guards) do
		local root = g.Root
		local visor = g.Model:FindFirstChild("Visor") :: BasePart?
		if root and root.Parent then
			local targetPlr, targetHrp = findNearestEggCarrier(root.Position)
			if targetPlr and targetHrp then
				local distToCarrier = (targetHrp.Position - root.Position).Magnitude
				if distToCarrier <= GUARD_WAKE_RADIUS then
					g.AwakeUntil = now + GUARD_SLEEP_AFTER_SEC
					g.TargetPlayer = targetPlr
				end
			end

			if now < g.AwakeUntil and targetPlr and targetHrp then
				-- ตื่นแล้ว วิ่งไล่ตามผู้ถือไข่
				g.StatusLbl.Text = "AWAKE! CHASING!"
				g.StatusLbl.TextColor3 = Color3.fromRGB(254, 202, 202)
				g.StatusLbl.BackgroundColor3 = Color3.fromRGB(127, 29, 29)
				root.Color = Color3.fromRGB(239, 68, 68)
				if visor then
					visor.Color = Color3.fromRGB(254, 240, 138)
				end

				local flatTarget = Vector3.new(targetHrp.Position.X, g.HomePos.Y, targetHrp.Position.Z)
				local toTarget = flatTarget - root.Position
				local horizDist = Vector3.new(toTarget.X, 0, toTarget.Z).Magnitude

				if horizDist > 0.2 then
					local stepDist = math.min(horizDist, GUARD_CHASE_SPEED * dt)
					local nextPos = root.Position + (toTarget.Unit * stepDist)
					root.CFrame = CFrame.lookAt(nextPos, Vector3.new(flatTarget.X, nextPos.Y, flatTarget.Z))
				end

				if visor then
					visor.CFrame = root.CFrame * CFrame.new(0, 0.8, -1.35)
				end

				if distToCarrier <= GUARD_CATCH_RADIUS then
					if canTrigger("guard_catch_" .. targetPlr.UserId, 1.0) then
						dropCarriedEggsAndReset(targetPlr, safeZonePart)
					end
				end
			else
				-- นอนหลับ หรือเดินกลับจุดเฝ้าเดิม
				local homeDelta = g.HomePos - root.Position
				local homeDist = Vector3.new(homeDelta.X, 0, homeDelta.Z).Magnitude
				if homeDist > 0.3 then
					local stepBack = math.min(homeDist, (GUARD_CHASE_SPEED * 0.7) * dt)
					local backPos = root.Position + (homeDelta.Unit * stepBack)
					root.CFrame = CFrame.lookAt(backPos, Vector3.new(g.HomePos.X, backPos.Y, g.HomePos.Z))
					if visor then
						visor.CFrame = root.CFrame * CFrame.new(0, 0.8, -1.35)
					end
					g.StatusLbl.Text = "RETURNING..."
					g.StatusLbl.TextColor3 = Color3.fromRGB(253, 224, 71)
					g.StatusLbl.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
				else
					root.CFrame = CFrame.new(g.HomePos)
					if visor then
						visor.CFrame = root.CFrame * CFrame.new(0, 0.8, -1.35)
					end
					g.StatusLbl.Text = "Zzz... SLEEPING"
					g.StatusLbl.TextColor3 = Color3.fromRGB(147, 197, 253)
					g.StatusLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
					root.Color = Color3.fromRGB(99, 102, 241)
					if visor then
						visor.Color = Color3.fromRGB(148, 163, 184)
					end
				end
			end
		end
	end
end)

Players.PlayerAdded:Connect(function(player: Player)
	playerScores[player] = 0
	playerCarried[player] = {}
	syncPlayerHUD(player)

	player.CharacterAdded:Connect(function(char: Model)
		local humanoid = char:WaitForChild("Humanoid", 5) :: Humanoid?
		local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		if humanoid then
			humanoid.WalkSpeed = BASE_WALK_SPEED
		end
		local anchorPart = spawnLocPart or safeZonePart
		if hrp and anchorPart then
			task.defer(function()
				if hrp.Parent and anchorPart then
					hrp.CFrame = anchorPart.CFrame * CFrame.new(0, 4.5, 0)
				end
			end)
		end
		playerCarried[player] = {}
		task.defer(function()
			refreshCarryVisualsAndSpeed(player)
		end)
	end)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	playerScores[player] = nil
	playerCarried[player] = nil
	debounceMap["pickup_" .. player.UserId] = nil
end)

hookSafeZone(safeZonePart)
hookHazards(hazardsFolderPart, safeZonePart)

for _, pt in ipairs(spawnFolderPart:GetChildren()) do
	if pt:IsA("BasePart") then
		spawnEggAt(pt)
	end
end
