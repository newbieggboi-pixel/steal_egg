--!strict
local GameConfig = {}

GameConfig.RARITIES = {
	Common = { Order = 1, Label = "Common", Color = Color3.fromRGB(203, 213, 225), BaseIncome = 20, HatchSec = 10 },
	Rare = { Order = 2, Label = "Rare", Color = Color3.fromRGB(56, 189, 248), BaseIncome = 95, HatchSec = 25 },
	Epic = { Order = 3, Label = "Epic", Color = Color3.fromRGB(192, 132, 252), BaseIncome = 480, HatchSec = 60 },
	Legendary = { Order = 4, Label = "Legendary", Color = Color3.fromRGB(250, 204, 21), BaseIncome = 2500, HatchSec = 150 },
	Mythical = { Order = 5, Label = "Mythical", Color = Color3.fromRGB(244, 63, 94), BaseIncome = 14000, HatchSec = 260 },
}

GameConfig.POKEBALL_TIERS = {
	{
		Id = "PokeBall",
		Name = "Poke Ball Egg",
		RarityHint = "Common",
		TopColor = Color3.fromRGB(239, 68, 68),
		BandColor = Color3.fromRGB(15, 23, 42),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(2.8, 2.8, 2.8),
		HatchSec = 10,
		Weights = { Common = 72, Rare = 22, Epic = 5, Legendary = 1, Mythical = 0 },
	},
	{
		Id = "GreatBall",
		Name = "Great Ball Egg",
		RarityHint = "Rare",
		TopColor = Color3.fromRGB(37, 99, 235),
		BandColor = Color3.fromRGB(239, 68, 68),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(3.1, 3.1, 3.1),
		HatchSec = 25,
		Weights = { Common = 28, Rare = 48, Epic = 18, Legendary = 5, Mythical = 1 },
	},
	{
		Id = "UltraBall",
		Name = "Ultra Ball Egg",
		RarityHint = "Epic",
		TopColor = Color3.fromRGB(30, 41, 59),
		BandColor = Color3.fromRGB(250, 204, 21),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(3.4, 3.4, 3.4),
		HatchSec = 60,
		Weights = { Common = 6, Rare = 26, Epic = 46, Legendary = 17, Mythical = 5 },
	},
	{
		Id = "PremierBall",
		Name = "Premier Lux Egg",
		RarityHint = "Legendary",
		TopColor = Color3.fromRGB(250, 204, 21),
		BandColor = Color3.fromRGB(234, 88, 12),
		BottomColor = Color3.fromRGB(254, 249, 195),
		Size = Vector3.new(3.8, 3.8, 3.8),
		HatchSec = 150,
		Weights = { Common = 0, Rare = 10, Epic = 32, Legendary = 44, Mythical = 14 },
	},
	{
		Id = "MasterBall",
		Name = "Master Ball Egg",
		RarityHint = "Mythical",
		TopColor = Color3.fromRGB(147, 51, 234),
		BandColor = Color3.fromRGB(236, 72, 153),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(4.2, 4.2, 4.2),
		HatchSec = 260,
		Weights = { Common = 0, Rare = 0, Epic = 15, Legendary = 45, Mythical = 40 },
	},
}

GameConfig.POKEMON_ROSTER = {
	{ Id = "Pidgey", Name = "Pidgey", Rarity = "Common", Primary = Color3.fromRGB(180, 130, 90), Accent = Color3.fromRGB(254, 243, 199), Eye = Color3.fromRGB(15, 23, 42) },
	{ Id = "Rattata", Name = "Rattata", Rarity = "Common", Primary = Color3.fromRGB(147, 51, 234), Accent = Color3.fromRGB(241, 245, 249), Eye = Color3.fromRGB(220, 38, 38) },
	{ Id = "Caterpie", Name = "Caterpie", Rarity = "Common", Primary = Color3.fromRGB(34, 197, 94), Accent = Color3.fromRGB(253, 224, 71), Eye = Color3.fromRGB(15, 23, 42) },

	{ Id = "Pikachu", Name = "Pikachu", Rarity = "Rare", Primary = Color3.fromRGB(250, 204, 21), Accent = Color3.fromRGB(239, 68, 68), Eye = Color3.fromRGB(15, 23, 42) },
	{ Id = "Squirtle", Name = "Squirtle", Rarity = "Rare", Primary = Color3.fromRGB(56, 189, 248), Accent = Color3.fromRGB(180, 83, 9), Eye = Color3.fromRGB(15, 23, 42) },
	{ Id = "Bulbasaur", Name = "Bulbasaur", Rarity = "Rare", Primary = Color3.fromRGB(45, 212, 191), Accent = Color3.fromRGB(22, 163, 74), Eye = Color3.fromRGB(220, 38, 38) },

	{ Id = "Charizard", Name = "Charizard", Rarity = "Epic", Primary = Color3.fromRGB(249, 115, 22), Accent = Color3.fromRGB(56, 189, 248), Eye = Color3.fromRGB(250, 204, 21) },
	{ Id = "Gengar", Name = "Gengar", Rarity = "Epic", Primary = Color3.fromRGB(88, 28, 135), Accent = Color3.fromRGB(239, 68, 68), Eye = Color3.fromRGB(239, 68, 68) },
	{ Id = "Lucario", Name = "Lucario", Rarity = "Epic", Primary = Color3.fromRGB(37, 99, 235), Accent = Color3.fromRGB(15, 23, 42), Eye = Color3.fromRGB(239, 68, 68) },

	{ Id = "Zapdos", Name = "Zapdos", Rarity = "Legendary", Primary = Color3.fromRGB(250, 204, 21), Accent = Color3.fromRGB(15, 23, 42), Eye = Color3.fromRGB(249, 115, 22) },
	{ Id = "Rayquaza", Name = "Rayquaza", Rarity = "Legendary", Primary = Color3.fromRGB(22, 163, 74), Accent = Color3.fromRGB(250, 204, 21), Eye = Color3.fromRGB(250, 204, 21) },
	{ Id = "Mewtwo", Name = "Mewtwo", Rarity = "Legendary", Primary = Color3.fromRGB(226, 232, 240), Accent = Color3.fromRGB(147, 51, 234), Eye = Color3.fromRGB(168, 85, 247) },

	{ Id = "Arceus", Name = "Arceus", Rarity = "Mythical", Primary = Color3.fromRGB(255, 255, 255), Accent = Color3.fromRGB(250, 204, 21), Eye = Color3.fromRGB(34, 197, 94) },
	{ Id = "Mew", Name = "Mew", Rarity = "Mythical", Primary = Color3.fromRGB(244, 114, 182), Accent = Color3.fromRGB(96, 165, 250), Eye = Color3.fromRGB(56, 189, 248) },
}

-- แมพใหญ่สะใจ 4 ด่าน กว้าง 160 studs ยาวรวม 960 studs (Z = -60 ถึง -1020)
GameConfig.STAGES = {
	{
		Index = 1,
		Name = "Stage 1: Pallet Meadow",
		ZStart = -60,
		ZEnd = -280,
		FloorColor = Color3.fromRGB(74, 222, 128),
		WallColor = Color3.fromRGB(168, 108, 52),
		IncomeMult = 1.0,
		BallWeights = { 64, 26, 8, 2, 0 },
		GuardSpeed = 26,
		GuardPokemon = "Snorlax",
	},
	{
		Index = 2,
		Name = "Stage 2: Frost Glacier",
		ZStart = -280,
		ZEnd = -520,
		FloorColor = Color3.fromRGB(224, 242, 254),
		WallColor = Color3.fromRGB(56, 189, 248),
		IncomeMult = 2.8,
		BallWeights = { 24, 44, 22, 8, 2 },
		GuardSpeed = 38,
		GuardPokemon = "Abomasnow",
	},
	{
		Index = 3,
		Name = "Stage 3: Magma Crater",
		ZStart = -520,
		ZEnd = -770,
		FloorColor = Color3.fromRGB(41, 47, 61),
		WallColor = Color3.fromRGB(234, 88, 12),
		IncomeMult = 7.5,
		BallWeights = { 5, 24, 42, 21, 8 },
		GuardSpeed = 52,
		GuardPokemon = "Tyranitar",
	},
	{
		Index = 4,
		Name = "Stage 4: Golden Ruins",
		ZStart = -770,
		ZEnd = -1020,
		FloorColor = Color3.fromRGB(253, 224, 71),
		WallColor = Color3.fromRGB(161, 98, 7),
		IncomeMult = 20.0,
		BallWeights = { 0, 8, 28, 42, 22 },
		GuardSpeed = 68,
		GuardPokemon = "Garchomp",
	},
}

GameConfig.TREADMILLS = {
	{ Level = 1, Name = "Basic Treadmill", BaseGainPerSec = 2.5, UnlockCost = 0, Color = Color3.fromRGB(148, 163, 184) },
	{ Level = 2, Name = "Turbo Treadmill", BaseGainPerSec = 9.0, UnlockCost = 200, Color = Color3.fromRGB(56, 189, 248) },
	{ Level = 3, Name = "Hyper Treadmill", BaseGainPerSec = 32.0, UnlockCost = 1500, Color = Color3.fromRGB(192, 132, 252) },
	{ Level = 4, Name = "Plasma Treadmill", BaseGainPerSec = 115.0, UnlockCost = 10000, Color = Color3.fromRGB(250, 204, 21) },
	{ Level = 5, Name = "Quantum Treadmill", BaseGainPerSec = 420.0, UnlockCost = 75000, Color = Color3.fromRGB(244, 63, 94) },
}

GameConfig.SHOP_ITEMS = {
	{ Id = "Shoe_1", Name = "Running Sneakers", Mult = 1.6, Cost = 100, Desc = "x1.6 ความเร็วบนลู่วิ่ง" },
	{ Id = "Shoe_2", Name = "Aero Wings Boots", Mult = 2.8, Cost = 700, Desc = "x2.8 ความเร็วบนลู่วิ่ง" },
	{ Id = "Shoe_3", Name = "Thunder Greaves", Mult = 5.0, Cost = 4500, Desc = "x5.0 ความเร็วบนลู่วิ่ง" },
	{ Id = "Shoe_4", Name = "Arcane Striders", Mult = 9.0, Cost = 30000, Desc = "x9.0 ความเร็วบนลู่วิ่ง" },
	{ Id = "Shoe_5", Name = "Arceus Light Steps", Mult = 18.0, Cost = 180000, Desc = "x18.0 ความเร็วบนลู่วิ่ง" },
}

GameConfig.MAP_RESET_INTERVAL_SEC = 600
GameConfig.BASE_START_SPEED = 22
GameConfig.MAX_PEN_SLOTS = 6
GameConfig.MAX_BAG_SLOTS = 30

return GameConfig
