--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ModelBuilder = require(Shared:WaitForChild("ModelBuilder"))

local Remotes = ReplicatedStorage:WaitForChild("EggRemotes")
local StateSyncRemote = Remotes:WaitForChild("StateSync") :: RemoteEvent
local ActionRemote = Remotes:WaitForChild("PlayerAction") :: RemoteEvent
local BannerRemote = Remotes:WaitForChild("ServerBanner") :: RemoteEvent
local HatchAnimRemote = Remotes:WaitForChild("HatchAnim") :: RemoteEvent

local old = PlayerGui:FindFirstChild("StealPokemonHUD")
if old then old:Destroy() end

local RARITY_ORDER = { "Common", "Rare", "Epic", "Legendary", "Mythical" }
local selectedFuseUids: { [string]: boolean } = {}
local latestBagPokemons: { any } = {}
local latestPenPokemons: { any } = {}
local latestCash = 0

local function fmt(n: number): string
	if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
	if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
	if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
	return tostring(math.floor(n))
end

local gui = Instance.new("ScreenGui")
gui.Name = "StealPokemonHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = PlayerGui

local function addCorner(inst: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, thick: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thick
	s.Parent = inst
end

-- ขอบจอสีแดงเตือนภัยตอนผู้เฝ้าไข่เข้าใกล้มาก
local dangerBorder = Instance.new("Frame")
dangerBorder.Size = UDim2.fromScale(1, 1)
dangerBorder.Position = UDim2.fromScale(0, 0)
dangerBorder.BackgroundTransparency = 1
dangerBorder.Visible = false
dangerBorder.ZIndex = 4
dangerBorder.Parent = gui
local dangerStroke = Instance.new("UIStroke")
dangerStroke.Color = Color3.fromRGB(239, 68, 68)
dangerStroke.Thickness = 14
dangerStroke.Transparency = 0.15
dangerStroke.Parent = dangerBorder

-- คำเตือนตอนกำลังถือไข่ขโมย
local stealWarnLbl = Instance.new("TextLabel")
stealWarnLbl.Size = UDim2.new(0.72, 0, 0, 36)
stealWarnLbl.Position = UDim2.new(0.14, 0, 0, 92)
stealWarnLbl.BackgroundColor3 = Color3.fromRGB(127, 29, 29)
stealWarnLbl.BackgroundTransparency = 0.15
stealWarnLbl.Font = Enum.Font.FredokaOne
stealWarnLbl.TextSize = 15
stealWarnLbl.TextColor3 = Color3.fromRGB(254, 202, 202)
stealWarnLbl.Text = "⚠️ ขโมยไข่แล้ว! รีบวิ่งกลับบ้านให้พ้นผู้เฝ้า!"
stealWarnLbl.Visible = false
stealWarnLbl.ZIndex = 9
stealWarnLbl.Parent = gui
addCorner(stealWarnLbl, 10)
addStroke(stealWarnLbl, Color3.fromRGB(248, 113, 113), 2)

-- แถบประกาศชั่วคราวตรงกลางบน
local bannerLbl = Instance.new("TextLabel")
bannerLbl.Size = UDim2.new(0.68, 0, 0, 34)
bannerLbl.Position = UDim2.new(0.16, 0, 0, 52)
bannerLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
bannerLbl.BackgroundTransparency = 0.2
bannerLbl.Font = Enum.Font.FredokaOne
bannerLbl.TextSize = 15
bannerLbl.TextColor3 = Color3.fromRGB(250, 204, 21)
bannerLbl.Text = ""
bannerLbl.Visible = false
bannerLbl.ZIndex = 12
bannerLbl.Parent = gui
addCorner(bannerLbl, 10)
addStroke(bannerLbl, Color3.fromRGB(250, 204, 21), 2)

local bannerToken = 0
local function showBanner(text: string, color: Color3?)
	bannerToken += 1
	local myToken = bannerToken
	bannerLbl.Text = text
	bannerLbl.TextColor3 = color or Color3.fromRGB(250, 204, 21)
	bannerLbl.Visible = true
	task.delay(3.5, function()
		if bannerToken == myToken then
			bannerLbl.Visible = false
		end
	end)
end

-- มุมขวาบน: เวลารีเซ็ตด่าน + ด่านที่ปลดล็อก
local resetTimerLbl = Instance.new("TextLabel")
resetTimerLbl.Size = UDim2.fromOffset(146, 28)
resetTimerLbl.Position = UDim2.new(1, -158, 0, 14)
resetTimerLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
resetTimerLbl.BackgroundTransparency = 0.25
resetTimerLbl.Font = Enum.Font.FredokaOne
resetTimerLbl.TextSize = 13
resetTimerLbl.TextColor3 = Color3.fromRGB(253, 224, 71)
resetTimerLbl.Text = "⏱ 10:00 | ด่าน 1/9"
resetTimerLbl.Parent = gui
addCorner(resetTimerLbl, 8)
addStroke(resetTimerLbl, Color3.fromRGB(250, 204, 21), 1.5)

-- ซ้ายบน: ปุ่ม ร้านค้า / ตู้ฟิวชั่น / ดัชนี / โหมดช้า
local leftMenu = Instance.new("Frame")
leftMenu.Size = UDim2.fromOffset(128, 166)
leftMenu.Position = UDim2.fromOffset(12, 105)
leftMenu.BackgroundTransparency = 1
leftMenu.Parent = gui

local shopBtn = Instance.new("TextButton")
shopBtn.Size = UDim2.fromOffset(122, 34)
shopBtn.Position = UDim2.fromOffset(0, 0)
shopBtn.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
shopBtn.Font = Enum.Font.FredokaOne
shopBtn.TextSize = 16
shopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
shopBtn.Text = "ร้านค้า"
shopBtn.Parent = leftMenu
addCorner(shopBtn, 9)
addStroke(shopBtn, Color3.fromRGB(15, 23, 42), 2)

local fusionBtn = Instance.new("TextButton")
fusionBtn.Size = UDim2.fromOffset(122, 34)
fusionBtn.Position = UDim2.fromOffset(0, 40)
fusionBtn.BackgroundColor3 = Color3.fromRGB(168, 85, 247)
fusionBtn.Font = Enum.Font.FredokaOne
fusionBtn.TextSize = 15
fusionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
fusionBtn.Text = "ตู้ฟิวชั่น"
fusionBtn.Parent = leftMenu
addCorner(fusionBtn, 9)
addStroke(fusionBtn, Color3.fromRGB(15, 23, 42), 2)

local dexBtn = Instance.new("TextButton")
dexBtn.Size = UDim2.fromOffset(122, 34)
dexBtn.Position = UDim2.fromOffset(0, 80)
dexBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
dexBtn.Font = Enum.Font.FredokaOne
dexBtn.TextSize = 16
dexBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dexBtn.Text = "ดัชนี"
dexBtn.Parent = leftMenu
addCorner(dexBtn, 9)
addStroke(dexBtn, Color3.fromRGB(15, 23, 42), 2)

local slowBtn = Instance.new("TextButton")
slowBtn.Size = UDim2.fromOffset(122, 30)
slowBtn.Position = UDim2.fromOffset(0, 120)
slowBtn.BackgroundColor3 = Color3.fromRGB(51, 65, 85)
slowBtn.Font = Enum.Font.FredokaOne
slowBtn.TextSize = 13
slowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
slowBtn.Text = "โหมดช้า: ปิด"
slowBtn.Parent = leftMenu
addCorner(slowBtn, 8)
addStroke(slowBtn, Color3.fromRGB(15, 23, 42), 2)

-- ซ้ายล่าง: ความเร็วปัจจุบัน + รายได้
local statsBox = Instance.new("Frame")
statsBox.Size = UDim2.fromOffset(195, 72)
statsBox.Position = UDim2.new(0, 12, 1, -86)
statsBox.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
statsBox.BackgroundTransparency = 0.25
statsBox.Parent = gui
addCorner(statsBox, 10)
addStroke(statsBox, Color3.fromRGB(56, 189, 248), 2)

local speedLbl = Instance.new("TextLabel")
speedLbl.Size = UDim2.new(1, -14, 0, 30)
speedLbl.Position = UDim2.fromOffset(8, 4)
speedLbl.BackgroundTransparency = 1
speedLbl.Font = Enum.Font.FredokaOne
speedLbl.TextSize = 17
speedLbl.TextColor3 = Color3.fromRGB(253, 224, 71)
speedLbl.TextXAlignment = Enum.TextXAlignment.Left
speedLbl.Text = "⚡ 24"
speedLbl.Parent = statsBox

local cashLbl = Instance.new("TextLabel")
cashLbl.Size = UDim2.new(1, -14, 0, 30)
cashLbl.Position = UDim2.fromOffset(8, 36)
cashLbl.BackgroundTransparency = 1
cashLbl.Font = Enum.Font.FredokaOne
cashLbl.TextSize = 17
cashLbl.TextColor3 = Color3.fromRGB(74, 222, 128)
cashLbl.TextXAlignment = Enum.TextXAlignment.Left
cashLbl.Text = "$0 (+$0/s)"
cashLbl.Parent = statsBox

-- ขวากลาง: ปุ่มกระเป๋า & ปุ่มขึ้น/ลงลู่วิ่งบ้านตัวเอง
local penToggleBtn = Instance.new("TextButton")
penToggleBtn.Size = UDim2.fromOffset(64, 58)
penToggleBtn.Position = UDim2.new(1, -76, 0.38, -29)
penToggleBtn.BackgroundColor3 = Color3.fromRGB(249, 115, 22)
penToggleBtn.Font = Enum.Font.FredokaOne
penToggleBtn.TextSize = 13
penToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
penToggleBtn.Text = "🐾 กระเป๋า\n0/3"
penToggleBtn.Parent = gui
addCorner(penToggleBtn, 12)
addStroke(penToggleBtn, Color3.fromRGB(15, 23, 42), 2)

local tmToggleBtn = Instance.new("TextButton")
tmToggleBtn.Size = UDim2.fromOffset(64, 46)
tmToggleBtn.Position = UDim2.new(1, -76, 0.38, 36)
tmToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
tmToggleBtn.Font = Enum.Font.FredokaOne
tmToggleBtn.TextSize = 12
tmToggleBtn.TextColor3 = Color3.fromRGB(253, 224, 71)
tmToggleBtn.Text = "🏃 ลู่วิ่ง\nลง"
tmToggleBtn.Parent = gui
addCorner(tmToggleBtn, 10)
addStroke(tmToggleBtn, Color3.fromRGB(250, 204, 21), 1.5)

local dropBtn = Instance.new("TextButton")
dropBtn.Size = UDim2.fromOffset(120, 38)
dropBtn.Position = UDim2.new(0.5, -60, 1, -54)
dropBtn.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
dropBtn.Font = Enum.Font.FredokaOne
dropBtn.TextSize = 17
dropBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dropBtn.Text = "ทิ้งไข่"
dropBtn.Visible = false
dropBtn.Parent = gui
addCorner(dropBtn, 10)
addStroke(dropBtn, Color3.fromRGB(255, 255, 255), 2)

-- ============================================================================
-- POPUP 1: คอก & กระเป๋าโปเกม่อน + ปุ่ม "ใส่ตัวที่ดีที่สุด"
-- ============================================================================
local penModal = Instance.new("Frame")
penModal.Size = UDim2.fromOffset(420, 310)
penModal.Position = UDim2.new(0.5, -210, 0.5, -155)
penModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
penModal.Visible = false
penModal.ZIndex = 20
penModal.Parent = gui
addCorner(penModal, 14)
addStroke(penModal, Color3.fromRGB(249, 115, 22), 3)

local penTitle = Instance.new("TextLabel")
penTitle.Size = UDim2.new(1, -185, 0, 36)
penTitle.Position = UDim2.fromOffset(14, 6)
penTitle.BackgroundTransparency = 1
penTitle.Font = Enum.Font.FredokaOne
penTitle.TextSize = 16
penTitle.TextColor3 = Color3.fromRGB(253, 186, 116)
penTitle.TextXAlignment = Enum.TextXAlignment.Left
penTitle.Text = "คอก & กระเป๋า (0/3)"
penTitle.ZIndex = 21
penTitle.Parent = penModal

local equipBestBtn = Instance.new("TextButton")
equipBestBtn.Size = UDim2.fromOffset(132, 32)
equipBestBtn.Position = UDim2.new(1, -176, 0, 8)
equipBestBtn.BackgroundColor3 = Color3.fromRGB(234, 179, 8)
equipBestBtn.Font = Enum.Font.FredokaOne
equipBestBtn.TextSize = 13
equipBestBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
equipBestBtn.Text = "⭐ ใส่ตัวที่ดีที่สุด"
equipBestBtn.ZIndex = 22
equipBestBtn.Parent = penModal
addCorner(equipBestBtn, 8)

local closePen = Instance.new("TextButton")
closePen.Size = UDim2.fromOffset(32, 32)
closePen.Position = UDim2.new(1, -38, 0, 8)
closePen.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closePen.Font = Enum.Font.FredokaOne
closePen.TextSize = 16
closePen.TextColor3 = Color3.fromRGB(255, 255, 255)
closePen.Text = "X"
closePen.ZIndex = 22
closePen.Parent = penModal
addCorner(closePen, 8)

local statusScroll = Instance.new("ScrollingFrame")
statusScroll.Size = UDim2.new(1, -24, 1, -54)
statusScroll.Position = UDim2.fromOffset(12, 46)
statusScroll.BackgroundTransparency = 1
statusScroll.ScrollBarThickness = 5
statusScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
statusScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
statusScroll.ZIndex = 21
statusScroll.Parent = penModal

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = statusScroll

-- ============================================================================
-- POPUP 2: ร้านค้าอัปเกรด
-- ============================================================================
local shopModal = Instance.new("Frame")
shopModal.Size = UDim2.fromOffset(410, 300)
shopModal.Position = UDim2.new(0.5, -205, 0.5, -150)
shopModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
shopModal.Visible = false
shopModal.ZIndex = 20
shopModal.Parent = gui
addCorner(shopModal, 14)
addStroke(shopModal, Color3.fromRGB(34, 197, 94), 3)

local shopTitle = Instance.new("TextLabel")
shopTitle.Size = UDim2.new(1, -50, 0, 36)
shopTitle.Position = UDim2.fromOffset(14, 6)
shopTitle.BackgroundTransparency = 1
shopTitle.Font = Enum.Font.FredokaOne
shopTitle.TextSize = 18
shopTitle.TextColor3 = Color3.fromRGB(74, 222, 128)
shopTitle.TextXAlignment = Enum.TextXAlignment.Left
shopTitle.Text = "ร้านค้าอัปเกรดความเร็ว & คอก"
shopTitle.ZIndex = 21
shopTitle.Parent = shopModal

local closeShop = Instance.new("TextButton")
closeShop.Size = UDim2.fromOffset(32, 32)
closeShop.Position = UDim2.new(1, -38, 0, 8)
closeShop.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeShop.Font = Enum.Font.FredokaOne
closeShop.TextSize = 16
closeShop.TextColor3 = Color3.fromRGB(255, 255, 255)
closeShop.Text = "X"
closeShop.ZIndex = 22
closeShop.Parent = shopModal
addCorner(closeShop, 8)

local tmBuyBtn = Instance.new("TextButton")
tmBuyBtn.Size = UDim2.new(1, -28, 0, 66)
tmBuyBtn.Position = UDim2.fromOffset(14, 52)
tmBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
tmBuyBtn.Font = Enum.Font.FredokaOne
tmBuyBtn.TextSize = 14
tmBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
tmBuyBtn.Text = "อัปเกรดลู่วิ่งประจำบ้าน"
tmBuyBtn.ZIndex = 22
tmBuyBtn.Parent = shopModal
addCorner(tmBuyBtn, 10)

local multBuyBtn = Instance.new("TextButton")
multBuyBtn.Size = UDim2.new(1, -28, 0, 66)
multBuyBtn.Position = UDim2.fromOffset(14, 126)
multBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
multBuyBtn.Font = Enum.Font.FredokaOne
multBuyBtn.TextSize = 14
multBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
multBuyBtn.Text = "ซื้อรองเท้าตัวคูณความเร็ว"
multBuyBtn.ZIndex = 22
multBuyBtn.Parent = shopModal
addCorner(multBuyBtn, 10)

local penBuyBtn = Instance.new("TextButton")
penBuyBtn.Size = UDim2.new(1, -28, 0, 66)
penBuyBtn.Position = UDim2.fromOffset(14, 200)
penBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
penBuyBtn.Font = Enum.Font.FredokaOne
penBuyBtn.TextSize = 14
penBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
penBuyBtn.Text = "อัปเกรดช่องคอกโปเกม่อน"
penBuyBtn.ZIndex = 22
penBuyBtn.Parent = shopModal
addCorner(penBuyBtn, 10)

-- ============================================================================
-- POPUP 3: ตู้ฟิวชั่น (หลอมโปเกม่อน 3 ตัวที่ระดับเดียวกันเป็นขั้นถัดไป)
-- ============================================================================
local fusionModal = Instance.new("Frame")
fusionModal.Size = UDim2.fromOffset(430, 315)
fusionModal.Position = UDim2.new(0.5, -215, 0.5, -158)
fusionModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
fusionModal.Visible = false
fusionModal.ZIndex = 20
fusionModal.Parent = gui
addCorner(fusionModal, 14)
addStroke(fusionModal, Color3.fromRGB(192, 132, 252), 3)

local fusionTitle = Instance.new("TextLabel")
fusionTitle.Size = UDim2.new(1, -50, 0, 34)
fusionTitle.Position = UDim2.fromOffset(14, 6)
fusionTitle.BackgroundTransparency = 1
fusionTitle.Font = Enum.Font.FredokaOne
fusionTitle.TextSize = 17
fusionTitle.TextColor3 = Color3.fromRGB(216, 180, 254)
fusionTitle.TextXAlignment = Enum.TextXAlignment.Left
fusionTitle.Text = "ตู้ฟิวชั่น (เลือก 3 ตัวระดับเดียวกัน)"
fusionTitle.ZIndex = 21
fusionTitle.Parent = fusionModal

local closeFusion = Instance.new("TextButton")
closeFusion.Size = UDim2.fromOffset(32, 32)
closeFusion.Position = UDim2.new(1, -38, 0, 8)
closeFusion.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeFusion.Font = Enum.Font.FredokaOne
closeFusion.TextSize = 16
closeFusion.TextColor3 = Color3.fromRGB(255, 255, 255)
closeFusion.Text = "X"
closeFusion.ZIndex = 22
closeFusion.Parent = fusionModal
addCorner(closeFusion, 8)

local fusionScroll = Instance.new("ScrollingFrame")
fusionScroll.Size = UDim2.new(1, -24, 1, -96)
fusionScroll.Position = UDim2.fromOffset(12, 42)
fusionScroll.BackgroundTransparency = 1
fusionScroll.ScrollBarThickness = 5
fusionScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
fusionScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
fusionScroll.ZIndex = 21
fusionScroll.Parent = fusionModal

local fusionLayout = Instance.new("UIListLayout")
fusionLayout.Padding = UDim.new(0, 5)
fusionLayout.Parent = fusionScroll

local fuseConfirmBtn = Instance.new("TextButton")
fuseConfirmBtn.Size = UDim2.new(1, -24, 0, 40)
fuseConfirmBtn.Position = UDim2.new(0, 12, 1, -48)
fuseConfirmBtn.BackgroundColor3 = Color3.fromRGB(147, 51, 234)
fuseConfirmBtn.Font = Enum.Font.FredokaOne
fuseConfirmBtn.TextSize = 15
fuseConfirmBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
fuseConfirmBtn.Text = "หลอม 3 ตัวที่เลือก (0/3)"
fuseConfirmBtn.ZIndex = 22
fuseConfirmBtn.Parent = fusionModal
addCorner(fuseConfirmBtn, 10)

-- ============================================================================
-- POPUP 4: ดัชนีโปเกม่อน
-- ============================================================================
local dexModal = Instance.new("Frame")
dexModal.Size = UDim2.fromOffset(440, 300)
dexModal.Position = UDim2.new(0.5, -220, 0.5, -150)
dexModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
dexModal.Visible = false
dexModal.ZIndex = 20
dexModal.Parent = gui
addCorner(dexModal, 14)
addStroke(dexModal, Color3.fromRGB(56, 189, 248), 3)

local dexTitle = Instance.new("TextLabel")
dexTitle.Size = UDim2.new(1, -50, 0, 36)
dexTitle.Position = UDim2.fromOffset(14, 6)
dexTitle.BackgroundTransparency = 1
dexTitle.Font = Enum.Font.FredokaOne
dexTitle.TextSize = 18
dexTitle.TextColor3 = Color3.fromRGB(56, 189, 248)
dexTitle.TextXAlignment = Enum.TextXAlignment.Left
dexTitle.Text = "ดัชนีโปเกม่อน (0 / " .. tostring(#GameConfig.POKEMON_ROSTER) .. ")"
dexTitle.ZIndex = 21
dexTitle.Parent = dexModal

local closeDex = Instance.new("TextButton")
closeDex.Size = UDim2.fromOffset(32, 32)
closeDex.Position = UDim2.new(1, -38, 0, 8)
closeDex.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeDex.Font = Enum.Font.FredokaOne
closeDex.TextSize = 16
closeDex.TextColor3 = Color3.fromRGB(255, 255, 255)
closeDex.Text = "X"
closeDex.ZIndex = 22
closeDex.Parent = dexModal
addCorner(closeDex, 8)

local dexGrid = Instance.new("ScrollingFrame")
dexGrid.Size = UDim2.new(1, -24, 1, -50)
dexGrid.Position = UDim2.fromOffset(12, 44)
dexGrid.BackgroundTransparency = 1
dexGrid.ScrollBarThickness = 5
dexGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
dexGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
dexGrid.ZIndex = 21
dexGrid.Parent = dexModal

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.fromOffset(96, 70)
gridLayout.CellPadding = UDim2.fromOffset(8, 8)
gridLayout.Parent = dexGrid

-- ============================================================================
-- POPUP 5: อนิเมชั่นเปิดไข่ (เงาดำก่อน แล้วเฉลยโปเกม่อนพร้อมแสงสี)
-- ============================================================================
local hatchOverlay = Instance.new("Frame")
hatchOverlay.Size = UDim2.fromScale(1, 1)
hatchOverlay.BackgroundColor3 = Color3.fromRGB(9, 13, 22)
hatchOverlay.BackgroundTransparency = 0.25
hatchOverlay.Visible = false
hatchOverlay.ZIndex = 40
hatchOverlay.Parent = gui

local hatchCard = Instance.new("Frame")
hatchCard.Size = UDim2.fromOffset(300, 250)
hatchCard.Position = UDim2.new(0.5, -150, 0.5, -125)
hatchCard.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
hatchCard.ZIndex = 41
hatchCard.Parent = hatchOverlay
addCorner(hatchCard, 16)
local hatchStroke = Instance.new("UIStroke")
hatchStroke.Color = Color3.fromRGB(250, 204, 21)
hatchStroke.Thickness = 3
hatchStroke.Parent = hatchCard

local hatchViewport = Instance.new("ViewportFrame")
hatchViewport.Size = UDim2.fromOffset(150, 140)
hatchViewport.Position = UDim2.new(0.5, -75, 0, 14)
hatchViewport.BackgroundTransparency = 1
hatchViewport.ZIndex = 42
hatchViewport.Parent = hatchCard

local hatchCam = Instance.new("Camera")
hatchCam.CFrame = CFrame.new(Vector3.new(0, 3.2, 8.5), Vector3.new(0, 2.2, 0))
hatchViewport.CurrentCamera = hatchCam

local hatchLabel = Instance.new("TextLabel")
hatchLabel.Size = UDim2.new(1, -16, 0, 74)
hatchLabel.Position = UDim2.fromOffset(8, 162)
hatchLabel.BackgroundTransparency = 1
hatchLabel.Font = Enum.Font.FredokaOne
hatchLabel.TextSize = 18
hatchLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
hatchLabel.Text = "กำลังสุ่มเงาโปเกม่อน..."
hatchLabel.ZIndex = 42
hatchLabel.Parent = hatchCard

local function refreshFusionList()
	for _, ch in ipairs(fusionScroll:GetChildren()) do
		if ch:IsA("TextButton") then ch:Destroy() end
	end
	local combined: { any } = {}
	for _, p in ipairs(latestPenPokemons) do table.insert(combined, p) end
	for _, p in ipairs(latestBagPokemons) do table.insert(combined, p) end

	local selectedCount = 0
	for _, p in ipairs(combined) do
		local isSel = selectedFuseUids[p.Uid] == true
		if isSel then selectedCount += 1 end
		local rInfo = GameConfig.RARITIES[p.Rarity]
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, -4, 0, 38)
		btn.BackgroundColor3 = if isSel then Color3.fromRGB(88, 28, 135) else Color3.fromRGB(30, 41, 59)
		btn.Font = Enum.Font.FredokaOne
		btn.TextSize = 13
		btn.TextColor3 = if rInfo then rInfo.Color else Color3.fromRGB(255, 255, 255)
		btn.Text = (if isSel then "✅ " else "⬜ ") .. "[" .. tostring(p.Rarity) .. "] " .. tostring(p.Name) .. " (+$" .. fmt(p.IncomePerSec) .. "/s)"
		btn.ZIndex = 22
		btn.Parent = fusionScroll
		addCorner(btn, 8)

		local uid = p.Uid
		btn.MouseButton1Click:Connect(function()
			if selectedFuseUids[uid] then
				selectedFuseUids[uid] = nil
			else
				local cur = 0
				for _ in pairs(selectedFuseUids) do cur += 1 end
				if cur < 3 then
					selectedFuseUids[uid] = true
				end
			end
			refreshFusionList()
		end)
	end
	fuseConfirmBtn.Text = "หลอม 3 ตัวที่เลือก (" .. tostring(selectedCount) .. "/3)"
end

local function closeAllModals()
	shopModal.Visible = false
	fusionModal.Visible = false
	dexModal.Visible = false
	penModal.Visible = false
end

shopBtn.MouseButton1Click:Connect(function()
	local target = not shopModal.Visible
	closeAllModals()
	shopModal.Visible = target
end)
closeShop.MouseButton1Click:Connect(function() shopModal.Visible = false end)

fusionBtn.MouseButton1Click:Connect(function()
	local target = not fusionModal.Visible
	closeAllModals()
	fusionModal.Visible = target
	if target then refreshFusionList() end
end)
closeFusion.MouseButton1Click:Connect(function() fusionModal.Visible = false end)

dexBtn.MouseButton1Click:Connect(function()
	local target = not dexModal.Visible
	closeAllModals()
	dexModal.Visible = target
end)
closeDex.MouseButton1Click:Connect(function() dexModal.Visible = false end)

penToggleBtn.MouseButton1Click:Connect(function()
	local target = not penModal.Visible
	closeAllModals()
	penModal.Visible = target
end)
closePen.MouseButton1Click:Connect(function() penModal.Visible = false end)

tmToggleBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("ToggleTreadmill") end)
equipBestBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("EquipBest") end)
slowBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("ToggleSlowMode") end)
dropBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("DropEgg") end)
tmBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("BuyTreadmill") end)
multBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("BuyShopItem") end)
penBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("UpgradePen") end)

fuseConfirmBtn.MouseButton1Click:Connect(function()
	local chosen: { string } = {}
	for uid, sel in pairs(selectedFuseUids) do
		if sel then table.insert(chosen, uid) end
	end
	if #chosen == 3 then
		ActionRemote:FireServer("FuseThree", chosen)
		table.clear(selectedFuseUids)
		refreshFusionList()
	else
		showBanner("เลือกโปเกม่อนให้ครบ 3 ตัวก่อนกดหลอม!", Color3.fromRGB(248, 113, 113))
	end
end)

BannerRemote.OnClientEvent:Connect(function(data: any)
	if data and data.Text then
		showBanner(data.Text, data.Color)
	end
end)

ActionRemote.OnClientEvent:Connect(function(action: string, param: any)
	if action == "OpenCircleUI" then
		closeAllModals()
		if param == "Shop" then
			shopModal.Visible = true
		elseif param == "Fusion" then
			fusionModal.Visible = true
			refreshFusionList()
		end
	end
end)

HatchAnimRemote.OnClientEvent:Connect(function(info: any)
	if not info then return end
	for _, ch in ipairs(hatchViewport:GetChildren()) do
		ch:Destroy()
	end

	local cHex = info.ColorHex or { 250, 204, 21 }
	local revealColor = Color3.fromRGB(cHex[1] or 250, cHex[2] or 204, cHex[3] or 21)

	-- ขั้นที่ 1: โชว์เงาสีดำลึกลับก่อน
	local shadowModel, _ = ModelBuilder.BuildPokemon(info.PokemonId or "Pikachu", Vector3.zero, 0.95, hatchViewport)
	shadowModel:PivotTo(CFrame.new(Vector3.zero) * CFrame.Angles(0, math.pi, 0))
	for _, p in ipairs(shadowModel:GetDescendants()) do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			p.Color = Color3.fromRGB(10, 12, 18)
			p.Material = Enum.Material.SmoothPlastic
		end
	end
	hatchStroke.Color = Color3.fromRGB(148, 163, 184)
	hatchLabel.TextColor3 = Color3.fromRGB(203, 213, 225)
	hatchLabel.Text = "❓ กำลังเผยร่างโปเกม่อน..."
	hatchOverlay.Visible = true

	-- ขั้นที่ 2: เฉลยตัวจริงพร้อมแสงสีตามระดับความหายาก
	task.delay(1.35, function()
		if not hatchOverlay.Visible then return end
		for _, ch in ipairs(hatchViewport:GetChildren()) do
			ch:Destroy()
		end
		local realModel, _ = ModelBuilder.BuildPokemon(info.PokemonId or "Pikachu", Vector3.zero, 0.95, hatchViewport)
		realModel:PivotTo(CFrame.new(Vector3.zero) * CFrame.Angles(0, math.pi, 0))
		hatchStroke.Color = revealColor
		hatchLabel.TextColor3 = revealColor
		hatchLabel.Text = "✨ [" .. tostring(info.Rarity) .. "] " .. tostring(info.Name) .. "\n+$" .. fmt(info.IncomePerSec or 0) .. "/s"
	end)

	task.delay(3.2, function()
		hatchOverlay.Visible = false
	end)
end)

local function makeSectionHeader(text: string, color: Color3)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -4, 0, 22)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = 13
	lbl.TextColor3 = color
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = text
	lbl.ZIndex = 22
	lbl.Parent = statusScroll
end

StateSyncRemote.OnClientEvent:Connect(function(state: any)
	if not state then return end

	latestCash = state.Cash or 0
	latestPenPokemons = state.PenPokemons or {}
	latestBagPokemons = state.BagPokemons or {}

	speedLbl.Text = "⚡ " .. fmt(state.Speed or 24)
	cashLbl.Text = string.format("$%s (+$%s/s)", fmt(latestCash), fmt(state.IncomePerSec or 0))
	slowBtn.Text = if state.SlowMode then "โหมดช้า: เปิด" else "โหมดช้า: ปิด"
	slowBtn.BackgroundColor3 = if state.SlowMode then Color3.fromRGB(34, 197, 94) else Color3.fromRGB(51, 65, 85)

	local carrying = state.CarryingEggName ~= nil
	dropBtn.Visible = carrying
	stealWarnLbl.Visible = carrying

	local guardDist = state.NearestGuardDist or 999
	if carrying and state.GuardChasing and guardDist <= 28 then
		dangerBorder.Visible = true
		local pulse = 0.1 + math.abs(math.sin(os.clock() * 12)) * 0.45
		dangerStroke.Transparency = pulse
		stealWarnLbl.Text = "🚨 ผู้เฝ้าอยู่ใกล้มาก (" .. tostring(math.floor(guardDist)) .. "m)! วิ่งหนีเร็ว!"
	else
		dangerBorder.Visible = false
		stealWarnLbl.Text = "⚠️ ขโมยไข่แล้ว! รีบวิ่งกลับบ้านให้พ้นผู้เฝ้า!"
	end

	if state.OnOwnTreadmill then
		tmToggleBtn.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
		tmToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		tmToggleBtn.Text = "🏃 ลู่วิ่ง\nกำลังวิ่ง"
	else
		tmToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		tmToggleBtn.TextColor3 = Color3.fromRGB(253, 224, 71)
		tmToggleBtn.Text = "🏃 ลู่วิ่ง\nกด E ใกล้"
	end

	local rem = state.ResetRemainingSec or 600
	resetTimerLbl.Text = string.format("⏱ %02d:%02d | ด่าน %d/9", math.floor(rem / 60), rem % 60, state.UnlockedStage or 1)

	local incEggs = state.Incubating or {}
	local usedSlots = #incEggs + #latestPenPokemons
	local maxSlots = state.MaxSlots or 3
	local readyCount = state.ReadyEggsCount or 0

	penTitle.Text = "คอก " .. tostring(usedSlots) .. "/" .. tostring(maxSlots) .. " | กระเป๋า " .. tostring(#latestBagPokemons)
	penToggleBtn.Text = if readyCount > 0 then ("🥚 กดเปิด\n" .. tostring(readyCount) .. " ฟอง") else ("🐾 กระเป๋า\n" .. tostring(usedSlots) .. "/" .. tostring(maxSlots))

	local nextTm = GameConfig.TREADMILLS[(state.TreadmillLevel or 1) + 1]
	if nextTm then
		tmBuyBtn.BackgroundColor3 = if latestCash >= nextTm.UnlockCost then Color3.fromRGB(22, 101, 52) else Color3.fromRGB(30, 41, 59)
		tmBuyBtn.Text = "อัปเกรดลู่วิ่งบ้าน Lv." .. tostring(nextTm.Level) .. " (" .. tostring(nextTm.Name) .. ")\n+" .. fmt(nextTm.BaseGainPerSec) .. " Speed/s | ราคา: $" .. fmt(nextTm.UnlockCost)
	else
		tmBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		tmBuyBtn.Text = "ลู่วิ่งประจำบ้านระดับสูงสุดแล้ว (MAX)"
	end

	local nextShop = GameConfig.SHOP_ITEMS[(state.ShopMultIndex or 0) + 1]
	if nextShop then
		multBuyBtn.BackgroundColor3 = if latestCash >= nextShop.Cost then Color3.fromRGB(22, 101, 52) else Color3.fromRGB(30, 41, 59)
		multBuyBtn.Text = "ซื้อ " .. tostring(nextShop.Name) .. " (ตัวคูณ x" .. string.format("%.1f", nextShop.Mult) .. ")\n" .. tostring(nextShop.Desc) .. " | ราคา: $" .. fmt(nextShop.Cost)
	else
		multBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		multBuyBtn.Text = "ซื้อรองเท้าครบทั้งหมดแล้ว (MAX)"
	end

	local penLv = state.PenLevel or 1
	if penLv < 4 then
		local penCost = 500 * (4 ^ (penLv - 1))
		penBuyBtn.BackgroundColor3 = if latestCash >= penCost then Color3.fromRGB(22, 101, 52) else Color3.fromRGB(30, 41, 59)
		penBuyBtn.Text = "ขยายคอก Lv." .. tostring(penLv) .. " -> Lv." .. tostring(penLv + 1) .. " (" .. tostring(maxSlots) .. "/" .. tostring(GameConfig.MAX_PEN_SLOTS) .. " ช่อง)\nราคา: $" .. fmt(penCost)
	else
		penBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		penBuyBtn.Text = "คอกโปเกม่อนขนาดสูงสุดแล้ว (6/6 ช่อง)"
	end

	for _, child in ipairs(statusScroll:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then child:Destroy() end
	end

	if #incEggs == 0 and #latestPenPokemons == 0 and #latestBagPokemons == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(1, 0, 0, 50)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.FredokaOne
		emptyLbl.TextSize = 14
		emptyLbl.TextColor3 = Color3.fromRGB(148, 163, 184)
		emptyLbl.Text = "ยังไม่มีไข่หรือโปเกม่อน\nไปกด E ขึ้นลู่วิ่งหน้าบ้านแล้ววิ่งเข้าด่าน 1 ขโมยไข่!"
		emptyLbl.ZIndex = 22
		emptyLbl.Parent = statusScroll
	else
		if #incEggs > 0 then
			makeSectionHeader("🥚 ไข่ในคอก (" .. tostring(#incEggs) .. ")", Color3.fromRGB(253, 224, 71))
			for _, egg in ipairs(incEggs) do
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, -4, 0, 42)
				row.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
				row.ZIndex = 22
				row.Parent = statusScroll
				addCorner(row, 8)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, -98, 1, 0)
				lbl.Position = UDim2.fromOffset(8, 0)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.FredokaOne
				lbl.TextSize = 13
				lbl.TextColor3 = Color3.fromRGB(253, 224, 71)
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.Text = tostring(egg.Name) .. (if egg.ReadyToOpen then "\nพร้อมฟัก! กดเปิดได้เลย" else ("\nฟักในอีก " .. tostring(egg.RemainingSec) .. " วิ"))
				lbl.ZIndex = 23
				lbl.Parent = row

				if egg.ReadyToOpen then
					local openBtn = Instance.new("TextButton")
					openBtn.Size = UDim2.fromOffset(84, 30)
					openBtn.Position = UDim2.new(1, -90, 0.5, -15)
					openBtn.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
					openBtn.Font = Enum.Font.FredokaOne
					openBtn.TextSize = 12
					openBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
					openBtn.Text = "กด E เปิดไข่"
					openBtn.ZIndex = 23
					openBtn.Parent = row
					addCorner(openBtn, 7)

					local eggId = egg.Id
					openBtn.MouseButton1Click:Connect(function()
						ActionRemote:FireServer("OpenReadyEgg", eggId)
					end)
				end
			end
		end

		if #latestPenPokemons > 0 then
			makeSectionHeader("🏡 อยู่ในคอก — กำลังหาเงิน (" .. tostring(#latestPenPokemons) .. ")", Color3.fromRGB(74, 222, 128))
			for _, p in ipairs(latestPenPokemons) do
				local rInfo = GameConfig.RARITIES[p.Rarity]
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, -4, 0, 44)
				row.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
				row.ZIndex = 22
				row.Parent = statusScroll
				addCorner(row, 8)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, -104, 1, 0)
				lbl.Position = UDim2.fromOffset(8, 0)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.FredokaOne
				lbl.TextSize = 13
				lbl.TextColor3 = if rInfo then rInfo.Color else Color3.fromRGB(255, 255, 255)
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.Text = "[" .. tostring(p.Rarity) .. "] " .. tostring(p.Name) .. "\n+$" .. fmt(p.IncomePerSec) .. "/s (ด่าน " .. tostring(p.StageIndex) .. ")"
				lbl.ZIndex = 23
				lbl.Parent = row

				local storeBtn = Instance.new("TextButton")
				storeBtn.Size = UDim2.fromOffset(88, 30)
				storeBtn.Position = UDim2.new(1, -94, 0.5, -15)
				storeBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
				storeBtn.Font = Enum.Font.FredokaOne
				storeBtn.TextSize = 12
				storeBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
				storeBtn.Text = "เก็บเข้ากระเป๋า"
				storeBtn.ZIndex = 23
				storeBtn.Parent = row
				addCorner(storeBtn, 7)

				local uid = p.Uid
				storeBtn.MouseButton1Click:Connect(function()
					ActionRemote:FireServer("StorePokemon", uid)
				end)
			end
		end

		if #latestBagPokemons > 0 then
			makeSectionHeader("🎒 อยู่ในกระเป๋า (" .. tostring(#latestBagPokemons) .. ")", Color3.fromRGB(148, 163, 184))
			for _, p in ipairs(latestBagPokemons) do
				local rInfo = GameConfig.RARITIES[p.Rarity]
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, -4, 0, 44)
				row.BackgroundColor3 = Color3.fromRGB(23, 32, 48)
				row.ZIndex = 22
				row.Parent = statusScroll
				addCorner(row, 8)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, -104, 1, 0)
				lbl.Position = UDim2.fromOffset(8, 0)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.FredokaOne
				lbl.TextSize = 13
				lbl.TextColor3 = if rInfo then rInfo.Color else Color3.fromRGB(255, 255, 255)
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.Text = "[" .. tostring(p.Rarity) .. "] " .. tostring(p.Name) .. "\n+$" .. fmt(p.IncomePerSec) .. "/s (ด่าน " .. tostring(p.StageIndex) .. ")"
				lbl.ZIndex = 23
				lbl.Parent = row

				local deployBtn = Instance.new("TextButton")
				deployBtn.Size = UDim2.fromOffset(88, 30)
				deployBtn.Position = UDim2.new(1, -94, 0.5, -15)
				deployBtn.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
				deployBtn.Font = Enum.Font.FredokaOne
				deployBtn.TextSize = 12
				deployBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
				deployBtn.Text = "วางลงคอก"
				deployBtn.ZIndex = 23
				deployBtn.Parent = row
				addCorner(deployBtn, 7)

				local uid = p.Uid
				deployBtn.MouseButton1Click:Connect(function()
					ActionRemote:FireServer("DeployPokemon", uid)
				end)
			end
		end
	end

	for _, child in ipairs(dexGrid:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	local unlockedCount = 0
	local dexMap = state.Pokedex or {}
	for _, pDef in ipairs(GameConfig.POKEMON_ROSTER) do
		local count = dexMap[pDef.Id] or 0
		if count > 0 then unlockedCount += 1 end
		local rInfo = GameConfig.RARITIES[pDef.Rarity]

		local card = Instance.new("Frame")
		card.BackgroundColor3 = if count > 0 then Color3.fromRGB(30, 41, 59) else Color3.fromRGB(15, 23, 42)
		card.ZIndex = 22
		card.Parent = dexGrid
		addCorner(card, 8)
		addStroke(card, if count > 0 and rInfo then rInfo.Color else Color3.fromRGB(71, 85, 105), 2)

		local cLbl = Instance.new("TextLabel")
		cLbl.Size = UDim2.new(1, -8, 1, -8)
		cLbl.Position = UDim2.fromOffset(4, 4)
		cLbl.BackgroundTransparency = 1
		cLbl.Font = Enum.Font.FredokaOne
		cLbl.TextSize = 13
		cLbl.TextColor3 = if count > 0 and rInfo then rInfo.Color else Color3.fromRGB(100, 116, 139)
		cLbl.Text = if count > 0 then tostring(pDef.Name) .. "\n[" .. tostring(pDef.Rarity) .. "]\nมีแล้ว " .. tostring(count) else "???\n[" .. tostring(pDef.Rarity) .. "]"
		cLbl.ZIndex = 23
		cLbl.Parent = card
	end
	dexTitle.Text = "ดัชนีโปเกม่อน (" .. tostring(unlockedCount) .. " / " .. tostring(#GameConfig.POKEMON_ROSTER) .. ")"

	if fusionModal.Visible then
		refreshFusionList()
	end
end)
