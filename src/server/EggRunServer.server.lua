--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

type CarriedEgg = {
	TierName: string,
	Points: number,
	SpeedPenalty: number,
	Color: Color3,
}

local playerScores: { [Player]: number } = {}
local playerCarried: { [Player]: { CarriedEgg } } = {}
local activeEggParts: { [BasePart]: { SpawnPart: BasePart, Points: number, SpeedPenalty: number, TierName: string, Color: Color3 } } = {}
local spawnOccupied: { [BasePart]: boolean } = {}
local debounceMap: { [string]: number } = {}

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

local function ensureArenaZones()
	local safeZone = Workspace:FindFirstChild("SafeZone") :: BasePart?
	if not safeZone then
		local sz = Instance.new("Part")
		sz.Name = "SafeZone"
		sz.Size = Vector3.new(16, 1, 16)
		sz.Position = Vector3.new(0, 0.5, 0)
		sz.Anchored = true
		sz.CanCollide = false
		sz.Material = Enum.Material.SmoothPlastic
		sz.Color = Color3.fromRGB(52, 211, 153)
		sz.Parent = Workspace
		safeZone = sz
	end

	local spawnFolder = Workspace:FindFirstChild("SpawnPoints") :: Folder?
	if not spawnFolder then
		local sf = Instance.new("Folder")
		sf.Name = "SpawnPoints"
		sf.Parent = Workspace
		spawnFolder = sf

		local offsets = {
			Vector3.new(0, 1, -35),
			Vector3.new(-22, 1, -50),
			Vector3.new(22, 1, -50),
			Vector3.new(0, 1, -70),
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

	return safeZone, spawnFolder, hazardsFolder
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
		hrp.CFrame = safeZone.CFrame * CFrame.new(0, 4, 0)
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

local safeZonePart, spawnFolderPart, hazardsFolderPart = ensureArenaZones()

Players.PlayerAdded:Connect(function(player: Player)
	playerScores[player] = 0
	playerCarried[player] = {}
	syncPlayerHUD(player)

	player.CharacterAdded:Connect(function(char: Model)
		local humanoid = char:WaitForChild("Humanoid", 5) :: Humanoid?
		if humanoid then
			humanoid.WalkSpeed = BASE_WALK_SPEED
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
