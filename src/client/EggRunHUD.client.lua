--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local Remotes = ReplicatedStorage:WaitForChild("EggRemotes")
local StateSyncRemote = Remotes:WaitForChild("StateSync") :: RemoteEvent
local ActionRemote = Remotes:WaitForChild("PlayerAction") :: RemoteEvent
local BannerRemote = Remotes:WaitForChild("ServerBanner") :: RemoteEvent

local old = PlayerGui:FindFirstChild("StealPokemonHUD")
if old then old:Destroy() end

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

-- 1. แถบประกาศชั่วคราว (เด้งเฉพาะตอนมีประกาศแล้วหายไปเอง ไม่รกจอ)
local bannerLbl = Instance.new("TextLabel")
bannerLbl.Size = UDim2.new(0.68, 0, 0, 34)
bannerLbl.Position = UDim2.new(0.16, 0, 0, 52)
bannerLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
bannerLbl.BackgroundTransparency = 0.25
bannerLbl.Font = Enum.Font.FredokaOne
bannerLbl.TextSize = 15
bannerLbl.TextColor3 = Color3.fromRGB(250, 204, 21)
bannerLbl.Text = ""
bannerLbl.Visible = false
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
	task.delay(4.5, function()
		if bannerToken == myToken then
			bannerLbl.Visible = false
		end
	end)
end

-- 2. ซ้ายบน: ปุ่ม ร้านค้า / ดัชนี / โหมดช้า
local leftMenu = Instance.new("Frame")
leftMenu.Size = UDim2.fromOffset(124, 126)
leftMenu.Position = UDim2.fromOffset(12, 105)
leftMenu.BackgroundTransparency = 1
leftMenu.Parent = gui

local shopBtn = Instance.new("TextButton")
shopBtn.Size = UDim2.fromOffset(118, 34)
shopBtn.Position = UDim2.fromOffset(0, 0)
shopBtn.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
shopBtn.Font = Enum.Font.FredokaOne
shopBtn.TextSize = 16
shopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
shopBtn.Text = "ร้านค้า"
shopBtn.Parent = leftMenu
addCorner(shopBtn, 9)
addStroke(shopBtn, Color3.fromRGB(15, 23, 42), 2)

local dexBtn = Instance.new("TextButton")
dexBtn.Size = UDim2.fromOffset(118, 34)
dexBtn.Position = UDim2.fromOffset(0, 40)
dexBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
dexBtn.Font = Enum.Font.FredokaOne
dexBtn.TextSize = 16
dexBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dexBtn.Text = "ดัชนี"
dexBtn.Parent = leftMenu
addCorner(dexBtn, 9)
addStroke(dexBtn, Color3.fromRGB(15, 23, 42), 2)

local slowBtn = Instance.new("TextButton")
slowBtn.Size = UDim2.fromOffset(118, 30)
slowBtn.Position = UDim2.fromOffset(0, 80)
slowBtn.BackgroundColor3 = Color3.fromRGB(51, 65, 85)
slowBtn.Font = Enum.Font.FredokaOne
slowBtn.TextSize = 13
slowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
slowBtn.Text = "โหมดช้า: ปิด"
slowBtn.Parent = leftMenu
addCorner(slowBtn, 8)
addStroke(slowBtn, Color3.fromRGB(15, 23, 42), 2)

-- 3. ซ้ายล่าง: โชว์ความเร็วปัจจุบัน + โชว์เงินปัจจุบัน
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
speedLbl.Text = "⚡ 20"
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

-- 4. ขวากลาง: ปุ่มเล็กสำหรับเปิด-ปิด UI สถานะสัตว์เลี้ยงและไข่ฟัก
local penToggleBtn = Instance.new("TextButton")
penToggleBtn.Size = UDim2.fromOffset(58, 58)
penToggleBtn.Position = UDim2.new(1, -70, 0.42, -29)
penToggleBtn.BackgroundColor3 = Color3.fromRGB(249, 115, 22)
penToggleBtn.Font = Enum.Font.FredokaOne
penToggleBtn.TextSize = 14
penToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
penToggleBtn.Text = "🐾\nคอก"
penToggleBtn.Parent = gui
addCorner(penToggleBtn, 12)
addStroke(penToggleBtn, Color3.fromRGB(15, 23, 42), 2)

-- 5. มุมขวาล่าง: ตัวเลขนับถอยหลังรีเซ็ตด่านขนาดกะทัดรัด (ไม่บังจอ)
local resetTimerLbl = Instance.new("TextLabel")
resetTimerLbl.Size = UDim2.fromOffset(124, 28)
resetTimerLbl.Position = UDim2.new(1, -134, 1, -36)
resetTimerLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
resetTimerLbl.BackgroundTransparency = 0.25
resetTimerLbl.Font = Enum.Font.FredokaOne
resetTimerLbl.TextSize = 13
resetTimerLbl.TextColor3 = Color3.fromRGB(253, 224, 71)
resetTimerLbl.Text = "⏱ 10:00"
resetTimerLbl.Parent = gui
addCorner(resetTimerLbl, 8)
addStroke(resetTimerLbl, Color3.fromRGB(250, 204, 21), 1.5)

-- ปุ่มทิ้งไข่กลางล่าง (แสดงเฉพาะตอนถือไข่)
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

-- Popup 1: หน้าต่างสถานะสัตว์เลี้ยงและไข่ที่กำลังฟัก (เปิด-ปิดได้)
local penModal = Instance.new("Frame")
penModal.Size = UDim2.fromOffset(380, 280)
penModal.Position = UDim2.new(0.5, -190, 0.5, -140)
penModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
penModal.Visible = false
penModal.Parent = gui
addCorner(penModal, 14)
addStroke(penModal, Color3.fromRGB(249, 115, 22), 3)

local penTitle = Instance.new("TextLabel")
penTitle.Size = UDim2.new(1, -50, 0, 36)
penTitle.Position = UDim2.fromOffset(14, 6)
penTitle.BackgroundTransparency = 1
penTitle.Font = Enum.Font.FredokaOne
penTitle.TextSize = 18
penTitle.TextColor3 = Color3.fromRGB(253, 186, 116)
penTitle.TextXAlignment = Enum.TextXAlignment.Left
penTitle.Text = "สถานะคอก & ไข่กำลังฟัก (0/3)"
penTitle.Parent = penModal

local closePen = Instance.new("TextButton")
closePen.Size = UDim2.fromOffset(32, 32)
closePen.Position = UDim2.new(1, -38, 0, 8)
closePen.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closePen.Font = Enum.Font.FredokaOne
closePen.TextSize = 16
closePen.TextColor3 = Color3.fromRGB(255, 255, 255)
closePen.Text = "X"
closePen.Parent = penModal
addCorner(closePen, 8)

local statusScroll = Instance.new("ScrollingFrame")
statusScroll.Size = UDim2.new(1, -24, 1, -52)
statusScroll.Position = UDim2.fromOffset(12, 44)
statusScroll.BackgroundTransparency = 1
statusScroll.ScrollBarThickness = 5
statusScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
statusScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
statusScroll.Parent = penModal

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = statusScroll

-- Popup 2: หน้าต่างร้านค้าอัปเกรด
local shopModal = Instance.new("Frame")
shopModal.Size = UDim2.fromOffset(400, 295)
shopModal.Position = UDim2.new(0.5, -200, 0.5, -148)
shopModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
shopModal.Visible = false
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
shopTitle.Parent = shopModal

local closeShop = Instance.new("TextButton")
closeShop.Size = UDim2.fromOffset(32, 32)
closeShop.Position = UDim2.new(1, -38, 0, 8)
closeShop.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeShop.Font = Enum.Font.FredokaOne
closeShop.TextSize = 16
closeShop.TextColor3 = Color3.fromRGB(255, 255, 255)
closeShop.Text = "X"
closeShop.Parent = shopModal
addCorner(closeShop, 8)

local tmBuyBtn = Instance.new("TextButton")
tmBuyBtn.Size = UDim2.new(1, -28, 0, 64)
tmBuyBtn.Position = UDim2.fromOffset(14, 52)
tmBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
tmBuyBtn.Font = Enum.Font.FredokaOne
tmBuyBtn.TextSize = 14
tmBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
tmBuyBtn.Text = "อัปเกรดลู่วิ่ง"
tmBuyBtn.Parent = shopModal
addCorner(tmBuyBtn, 10)

local multBuyBtn = Instance.new("TextButton")
multBuyBtn.Size = UDim2.new(1, -28, 0, 64)
multBuyBtn.Position = UDim2.fromOffset(14, 126)
multBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
multBuyBtn.Font = Enum.Font.FredokaOne
multBuyBtn.TextSize = 14
multBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
multBuyBtn.Text = "ซื้อรองเท้าตัวคูณความเร็ว"
multBuyBtn.Parent = shopModal
addCorner(multBuyBtn, 10)

local penBuyBtn = Instance.new("TextButton")
penBuyBtn.Size = UDim2.new(1, -28, 0, 64)
penBuyBtn.Position = UDim2.fromOffset(14, 200)
penBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
penBuyBtn.Font = Enum.Font.FredokaOne
penBuyBtn.TextSize = 14
penBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
penBuyBtn.Text = "อัปเกรดช่องคอกโปเกม่อน"
penBuyBtn.Parent = shopModal
addCorner(penBuyBtn, 10)

-- Popup 3: หน้าต่างดัชนีโปเกม่อน
local dexModal = Instance.new("Frame")
dexModal.Size = UDim2.fromOffset(440, 300)
dexModal.Position = UDim2.new(0.5, -220, 0.5, -150)
dexModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
dexModal.Visible = false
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
dexTitle.Parent = dexModal

local closeDex = Instance.new("TextButton")
closeDex.Size = UDim2.fromOffset(32, 32)
closeDex.Position = UDim2.new(1, -38, 0, 8)
closeDex.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeDex.Font = Enum.Font.FredokaOne
closeDex.TextSize = 16
closeDex.TextColor3 = Color3.fromRGB(255, 255, 255)
closeDex.Text = "X"
closeDex.Parent = dexModal
addCorner(closeDex, 8)

local dexGrid = Instance.new("ScrollingFrame")
dexGrid.Size = UDim2.new(1, -24, 1, -50)
dexGrid.Position = UDim2.fromOffset(12, 44)
dexGrid.BackgroundTransparency = 1
dexGrid.ScrollBarThickness = 5
dexGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
dexGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
dexGrid.Parent = dexModal

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.fromOffset(96, 70)
gridLayout.CellPadding = UDim2.fromOffset(8, 8)
gridLayout.Parent = dexGrid

local function closeAllModals()
	shopModal.Visible = false
	dexModal.Visible = false
	penModal.Visible = false
end

shopBtn.MouseButton1Click:Connect(function()
	local target = not shopModal.Visible
	closeAllModals()
	shopModal.Visible = target
end)
closeShop.MouseButton1Click:Connect(function() shopModal.Visible = false end)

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

slowBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("ToggleSlowMode") end)
dropBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("DropEgg") end)
tmBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("BuyTreadmill") end)
multBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("BuyShopItem") end)
penBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("UpgradePen") end)

BannerRemote.OnClientEvent:Connect(function(data: any)
	if data and data.Text then
		showBanner(data.Text, data.Color)
	end
end)

StateSyncRemote.OnClientEvent:Connect(function(state: any)
	if not state then return end

	speedLbl.Text = "⚡ " .. fmt(state.Speed or 20)
	cashLbl.Text = string.format("$%s (+$%s/s)", fmt(state.Cash or 0), fmt(state.IncomePerSec or 0))
	slowBtn.Text = if state.SlowMode then "โหมดช้า: เปิด" else "โหมดช้า: ปิด"
	slowBtn.BackgroundColor3 = if state.SlowMode then Color3.fromRGB(34, 197, 94) else Color3.fromRGB(51, 65, 85)
	dropBtn.Visible = state.CarryingEggName ~= nil

	local rem = state.ResetRemainingSec or 600
	resetTimerLbl.Text = string.format("⏱ รีเซ็ต %02d:%02d", math.floor(rem / 60), rem % 60)

	local usedSlots = #(state.Incubating or {}) + #(state.PenPokemons or {})
	local maxSlots = state.MaxSlots or 3
	penTitle.Text = "สถานะคอก & ไข่ฟัก (" .. tostring(usedSlots) .. "/" .. tostring(maxSlots) .. ")"
	penToggleBtn.Text = "🐾\n" .. tostring(usedSlots) .. "/" .. tostring(maxSlots)

	local nextTm = GameConfig.TREADMILLS[(state.TreadmillLevel or 1) + 1]
	if nextTm then
		tmBuyBtn.Text = "อัปเกรดลู่วิ่ง Lv." .. tostring(nextTm.Level) .. " (" .. tostring(nextTm.Name) .. ")\n+" .. fmt(nextTm.BaseGainPerSec) .. " Speed/s | ราคา: $" .. fmt(nextTm.UnlockCost)
	else
		tmBuyBtn.Text = "ลู่วิ่งระดับสูงสุดแล้ว (MAX)"
	end

	local nextShop = GameConfig.SHOP_ITEMS[(state.ShopMultIndex or 0) + 1]
	if nextShop then
		multBuyBtn.Text = "ซื้อ " .. tostring(nextShop.Name) .. " (ตัวคูณ x" .. string.format("%.1f", nextShop.Mult) .. ")\n" .. tostring(nextShop.Desc) .. " | ราคา: $" .. fmt(nextShop.Cost)
	else
		multBuyBtn.Text = "ซื้อของคูณความเร็วครบทั้งหมดแล้ว (MAX)"
	end

	local penLv = state.PenLevel or 1
	if penLv < 4 then
		local penCost = 500 * (4 ^ (penLv - 1))
		penBuyBtn.Text = "ขยายคอก Lv." .. tostring(penLv) .. " -> Lv." .. tostring(penLv + 1) .. " (" .. tostring(maxSlots) .. "/" .. tostring(GameConfig.MAX_PEN_SLOTS) .. " ช่อง)\nราคา: $" .. fmt(penCost)
	else
		penBuyBtn.Text = "คอกโปเกม่อนขนาดสูงสุดแล้ว (6/6 ช่อง)"
	end

	for _, child in ipairs(statusScroll:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then child:Destroy() end
	end

	if usedSlots == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(1, 0, 0, 50)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.FredokaOne
		emptyLbl.TextSize = 15
		emptyLbl.TextColor3 = Color3.fromRGB(148, 163, 184)
		emptyLbl.Text = "ยังไม่มีไข่หรือโปเกม่อนในคอก\nวิ่งเข้าด่านไปกดเก็บโปเกบอลได้เลย!"
		emptyLbl.Parent = statusScroll
	else
		for _, egg in ipairs(state.Incubating or {}) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -4, 0, 44)
			row.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
			row.Parent = statusScroll
			addCorner(row, 8)

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -12, 1, 0)
			lbl.Position = UDim2.fromOffset(8, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.FredokaOne
			lbl.TextSize = 14
			lbl.TextColor3 = Color3.fromRGB(253, 224, 71)
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Text = "🥚 " .. tostring(egg.Name) .. " — ฟักในอีก " .. tostring(egg.RemainingSec) .. " วินาที"
			lbl.Parent = row
		end

		for _, p in ipairs(state.PenPokemons or {}) do
			local rInfo = GameConfig.RARITIES[p.Rarity]
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -4, 0, 44)
			row.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
			row.Parent = statusScroll
			addCorner(row, 8)

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -12, 1, 0)
			lbl.Position = UDim2.fromOffset(8, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.FredokaOne
			lbl.TextSize = 14
			lbl.TextColor3 = if rInfo then rInfo.Color else Color3.fromRGB(255, 255, 255)
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Text = "🐾 [" .. tostring(p.Rarity) .. "] " .. tostring(p.Name) .. " — +$" .. fmt(p.IncomePerSec) .. "/s (ด่าน " .. tostring(p.StageIndex) .. ")"
			lbl.Parent = row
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
		cLbl.Parent = card
	end
	dexTitle.Text = "ดัชนีโปเกม่อน (" .. tostring(unlockedCount) .. " / " .. tostring(#GameConfig.POKEMON_ROSTER) .. ")"
end)
							
