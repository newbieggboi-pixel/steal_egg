--!strict
local GameConfig = {}

GameConfig.RARITIES = {
	Common = { Order = 1, Label = "Common", Color = Color3.fromRGB(203, 213, 225), BaseIncome = 15, HatchSec = 12 },
	Rare = { Order = 2, Label = "Rare", Color = Color3.fromRGB(56, 189, 248), BaseIncome = 75, HatchSec = 30 },
	Epic = { Order = 3, Label = "Epic", Color = Color3.fromRGB(192, 132, 252), BaseIncome = 380, HatchSec = 75 },
	Legendary = { Order = 4, Label = "Legendary", Color = Color3.fromRGB(250, 204, 21), BaseIncome = 1950, HatchSec = 180 },
	Mythical = { Order = 5, Label = "Mythical", Color = Color3.fromRGB(244, 63, 94), BaseIncome = 10500, HatchSec = 300 },
}

-- โปเกบอล 5 ประเภท (แทนไข่)
GameConfig.POKEBALL_TIERS = {
	{
		Id = "PokeBall",
		Name = "Poke Ball Egg",
		RarityHint = "Common",
		TopColor = Color3.fromRGB(239, 68, 68),
		BandColor = Color3.fromRGB(15, 23, 42),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(2.6, 2.6, 2.6),
		HatchSec = 12,
		Weights = { Common = 72, Rare = 22, Epic = 5, Legendary = 1, Mythical = 0 },
	},
	{
		Id = "GreatBall",
		Name = "Great Ball Egg",
		RarityHint = "Rare",
		TopColor = Color3.fromRGB(37, 99, 235),
		BandColor = Color3.fromRGB(239, 68, 68),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(2.9, 2.9, 2.9),
		HatchSec = 30,
		Weights = { Common = 30, Rare = 48, Epic = 17, Legendary = 4, Mythical = 1 },
	},
	{
		Id = "UltraBall",
		Name = "Ultra Ball Egg",
		RarityHint = "Epic",
		TopColor = Color3.fromRGB(30, 41, 59),
		BandColor = Color3.fromRGB(250, 204, 21),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(3.2, 3.2, 3.2),
		HatchSec = 75,
		Weights = { Common = 8, Rare = 28, Epic = 44, Legendary = 16, Mythical = 4 },
	},
	{
		Id = "PremierBall",
		Name = "Premier Lux Egg",
		RarityHint = "Legendary",
		TopColor = Color3.fromRGB(250, 204, 21),
		BandColor = Color3.fromRGB(234, 88, 12),
		BottomColor = Color3.fromRGB(254, 249, 195),
		Size = Vector3.new(3.5, 3.5, 3.5),
		HatchSec = 180,
		Weights = { Common = 0, Rare = 12, Epic = 33, Legendary = 43, Mythical = 12 },
	},
	{
		Id = "MasterBall",
		Name = "Master Ball Egg",
		RarityHint = "Mythical",
		TopColor = Color3.fromRGB(147, 51, 234),
		BandColor = Color3.fromRGB(236, 72, 153),
		BottomColor = Color3.fromRGB(248, 250, 252),
		Size = Vector3.new(3.9, 3.9, 3.9),
		HatchSec = 300,
		Weights = { Common = 0, Rare = 0, Epic = 18, Legendary = 44, Mythical = 38 },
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

-- ด่าน (Stages) เรียงตามระยะทางบนลู่วิ่งวิ่งขโมยไข่
GameConfig.STAGES = {
	{
		Index = 1,
		Name = "Stage 1: Pallet Meadow",
		ZStart = -40,
		ZEnd = -140,
		FloorColor = Color3.fromRGB(110, 231, 183),
		WallColor = Color3.fromRGB(180, 120, 60),
		IncomeMult = 1.0,
		BallWeights = { 65, 25, 8, 2, 0 },
		GuardSpeed = 24,
		GuardPokemon = "Snorlax",
	},
	{
		Index = 2,
		Name = "Stage 2: Frost Glacier",
		ZStart = -140,
		ZEnd = -250,
		FloorColor = Color3.fromRGB(224, 242, 254),
		WallColor = Color3.fromRGB(56, 189, 248),
		IncomeMult = 2.5,
		BallWeights = { 25, 45, 20, 8, 2 },
		GuardSpeed = 34,
		GuardPokemon = "Abomasnow",
	},
	{
		Index = 3,
		Name = "Stage 3: Magma Crater",
		ZStart = -250,
		ZEnd = -370,
		FloorColor = Color3.fromRGB(51, 65, 85),
		WallColor = Color3.fromRGB(234, 88, 12),
		IncomeMult = 6.0,
		BallWeights = { 5, 25, 42, 20, 8 },
		GuardSpeed = 46,
		GuardPokemon = "Tyranitar",
	},
	{
		Index = 4,
		Name = "Stage 4: Golden Ruins",
		ZStart = -370,
		ZEnd = -500,
		FloorColor = Color3.fromRGB(253, 224, 71),
		WallColor = Color3.fromRGB(161, 98, 7),
		IncomeMult = 15.0,
		BallWeights = { 0, 8, 30, 42, 20 },
		GuardSpeed = 60,
		GuardPokemon = "Garchomp",
	},
}

-- ลู่วิ่ง (Treadmills): เพิ่ม Base Speed เรื่อยๆ ตามระดับลู่วิ่ง
GameConfig.TREADMILLS = {
	{ Level = 1, Name = "Basic Treadmill", BaseGainPerSec = 1.5, UnlockCost = 0, Color = Color3.fromRGB(148, 163, 184) },
	{ Level = 2, Name = "Turbo Treadmill", BaseGainPerSec = 5.0, UnlockCost = 250, Color = Color3.fromRGB(56, 189, 248) },
	{ Level = 3, Name = "Hyper Treadmill", BaseGainPerSec = 18.0, UnlockCost = 1800, Color = Color3.fromRGB(192, 132, 252) },
	{ Level = 4, Name = "Plasma Treadmill", BaseGainPerSec = 65.0, UnlockCost = 12000, Color = Color3.fromRGB(250, 204, 21) },
	{ Level = 5, Name = "Quantum Treadmill", BaseGainPerSec = 240.0, UnlockCost = 85000, Color = Color3.fromRGB(244, 63, 94) },
}

-- ของในร้านค้า (Shop Multipliers): ตัวคูณความเร็วเมื่อวิ่งบนลู่วิ่ง
GameConfig.SHOP_ITEMS = {
	{ Id = "Shoe_1", Name = "Running Sneakers", Mult = 1.5, Cost = 100, Desc = "x1.5 ความเร็วที่ได้รับบนลู่วิ่ง" },
	{ Id = "Shoe_2", Name = "Aero Wings Boots", Mult = 2.5, Cost = 750, Desc = "x2.5 ความเร็วที่ได้รับบนลู่วิ่ง" },
	{ Id = "Shoe_3", Name = "Thunder Greaves", Mult = 4.5, Cost = 5000, Desc = "x4.5 ความเร็วที่ได้รับบนลู่วิ่ง" },
	{ Id = "Shoe_4", Name = "Arcane Warp Striders", Mult = 8.0, Cost = 35000, Desc = "x8.0 ความเร็วที่ได้รับบนลู่วิ่ง" },
	{ Id = "Shoe_5", Name = "Arceus Light Steps", Mult = 15.0, Cost = 220000, Desc = "x15.0 ความเร็วที่ได้รับบนลู่วิ่ง" },
}

GameConfig.MAP_RESET_INTERVAL_SEC = 600 -- รีเซ็ตทุกๆ 10 นาที (600 วินาที)
GameConfig.BASE_START_SPEED = 20
GameConfig.MAX_PEN_SLOTS = 6

return GameConfig
