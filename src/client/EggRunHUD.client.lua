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

-- 1. แถบประกาศรีเซ็ตไข่ / โปเกม่อนหายากด้านบนกลางจอ
local bannerLbl = Instance.new("TextLabel")
bannerLbl.Size = UDim2.new(0.76, 0, 0, 38)
bannerLbl.Position = UDim2.new(0.12, 0, 0, 52)
bannerLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
bannerLbl.BackgroundTransparency = 0.25
bannerLbl.Font = Enum.Font.FredokaOne
bannerLbl.TextSize = 16
bannerLbl.TextColor3 = Color3.fromRGB(250, 204, 21)
bannerLbl.Text = "วิ่งเข้าด่านไปขโมยโปเกบอลแล้วพากลับคอก!"
bannerLbl.Parent = gui
addCorner(bannerLbl, 10)
addStroke(bannerLbl, Color3.fromRGB(250, 204, 21), 2)

-- 2. ซ้ายบน: ปุ่ม ร้านค้า / ดัชนี / โหมดช้า
local leftMenu = Instance.new("Frame")
leftMenu.Size = UDim2.fromOffset(145, 138)
leftMenu.Position = UDim2.fromOffset(14, 110)
leftMenu.BackgroundTransparency = 1
leftMenu.Parent = gui

local shopBtn = Instance.new("TextButton")
shopBtn.Size = UDim2.fromOffset(135, 38)
shopBtn.Position = UDim2.fromOffset(0, 0)
shopBtn.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
shopBtn.Font = Enum.Font.FredokaOne
shopBtn.TextSize = 18
shopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
shopBtn.Text = "ร้านค้า"
shopBtn.Parent = leftMenu
addCorner(shopBtn, 10)
addStroke(shopBtn, Color3.fromRGB(15, 23, 42), 2)

local dexBtn = Instance.new("TextButton")
dexBtn.Size = UDim2.fromOffset(135, 38)
dexBtn.Position = UDim2.fromOffset(0, 44)
dexBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
dexBtn.Font = Enum.Font.FredokaOne
dexBtn.TextSize = 18
dexBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dexBtn.Text = "ดัชนี"
dexBtn.Parent = leftMenu
addCorner(dexBtn, 10)
addStroke(dexBtn, Color3.fromRGB(15, 23, 42), 2)

local slowBtn = Instance.new("TextButton")
slowBtn.Size = UDim2.fromOffset(135, 34)
slowBtn.Position = UDim2.fromOffset(0, 88)
slowBtn.BackgroundColor3 = Color3.fromRGB(51, 65, 85)
slowBtn.Font = Enum.Font.FredokaOne
slowBtn.TextSize = 14
slowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
slowBtn.Text = "โหมดช้า: ปิด"
slowBtn.Parent = leftMenu
addCorner(slowBtn, 8)
addStroke(slowBtn, Color3.fromRGB(15, 23, 42), 2)

-- 3. ซ้ายล่าง: โชว์ความเร็วปัจจุบัน + โชว์เงินปัจจุบัน
local statsBox = Instance.new("Frame")
statsBox.Size = UDim2.fromOffset(210, 86)
statsBox.Position = UDim2.new(0, 14, 1, -102)
statsBox.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
statsBox.BackgroundTransparency = 0.2
statsBox.Parent = gui
addCorner(statsBox, 12)
addStroke(statsBox, Color3.fromRGB(56, 189, 248), 2)

local speedLbl = Instance.new("TextLabel")
speedLbl.Size = UDim2.new(1, -16, 0, 34)
speedLbl.Position = UDim2.fromOffset(10, 6)
speedLbl.BackgroundTransparency = 1
speedLbl.Font = Enum.Font.FredokaOne
speedLbl.TextSize = 20
speedLbl.TextColor3 = Color3.fromRGB(253, 224, 71)
speedLbl.TextXAlignment = Enum.TextXAlignment.Left
speedLbl.Text = "⚡ Speed: 20"
speedLbl.Parent = statsBox

local cashLbl = Instance.new("TextLabel")
cashLbl.Size = UDim2.new(1, -16, 0, 34)
cashLbl.Position = UDim2.fromOffset(10, 42)
cashLbl.BackgroundTransparency = 1
cashLbl.Font = Enum.Font.FredokaOne
cashLbl.TextSize = 20
cashLbl.TextColor3 = Color3.fromRGB(74, 222, 128)
cashLbl.TextXAlignment = Enum.TextXAlignment.Left
cashLbl.Text = "$0 (+$0/s)"
cashLbl.Parent = statsBox

-- 4. ขวากลาง: สถานะไข่ที่กำลังฟัก & โปเกม่อนในคอก + เวลารีเซ็ตด่าน
local rightPanel = Instance.new("Frame")
rightPanel.Size = UDim2.fromOffset(215, 245)
rightPanel.Position = UDim2.new(1, -228, 0.25, 0)
rightPanel.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
rightPanel.BackgroundTransparency = 0.2
rightPanel.Parent = gui
addCorner(rightPanel, 12)
addStroke(rightPanel, Color3.fromRGB(250, 204, 21), 2)

local resetTimerLbl = Instance.new("TextLabel")
resetTimerLbl.Size = UDim2.new(1, -12, 0, 28)
resetTimerLbl.Position = UDim2.fromOffset(6, 6)
resetTimerLbl.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
resetTimerLbl.Font = Enum.Font.FredokaOne
resetTimerLbl.TextSize = 13
resetTimerLbl.TextColor3 = Color3.fromRGB(253, 224, 71)
resetTimerLbl.Text = "รีเซ็ตด่านใน: 10:00"
resetTimerLbl.Parent = rightPanel
addCorner(resetTimerLbl, 6)

local statusScroll = Instance.new("ScrollingFrame")
statusScroll.Size = UDim2.new(1, -12, 1, -44)
statusScroll.Position = UDim2.fromOffset(6, 38)
statusScroll.BackgroundTransparency = 1
statusScroll.ScrollBarThickness = 4
statusScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
statusScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
statusScroll.Parent = rightPanel

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 5)
listLayout.Parent = statusScroll

-- ปุ่มทิ้งไข่กลางจอ (แสดงเฉพาะตอนถือไข่)
local dropBtn = Instance.new("TextButton")
dropBtn.Size = UDim2.fromOffset(130, 42)
dropBtn.Position = UDim2.new(0.5, -65, 1, -60)
dropBtn.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
dropBtn.Font = Enum.Font.FredokaOne
dropBtn.TextSize = 18
dropBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dropBtn.Text = "ทิ้งไข่"
dropBtn.Visible = false
dropBtn.Parent = gui
addCorner(dropBtn, 10)
addStroke(dropBtn, Color3.fromRGB(255, 255, 255), 2)

-- หน้าต่าง Popup ร้านค้าอัปเกรด
local shopModal = Instance.new("Frame")
shopModal.Size = UDim2.fromOffset(420, 310)
shopModal.Position = UDim2.new(0.5, -210, 0.5, -155)
shopModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
shopModal.Visible = false
shopModal.Parent = gui
addCorner(shopModal, 14)
addStroke(shopModal, Color3.fromRGB(34, 197, 94), 3)

local shopTitle = Instance.new("TextLabel")
shopTitle.Size = UDim2.new(1, -50, 0, 38)
shopTitle.Position = UDim2.fromOffset(14, 6)
shopTitle.BackgroundTransparency = 1
shopTitle.Font = Enum.Font.FredokaOne
shopTitle.TextSize = 20
shopTitle.TextColor3 = Color3.fromRGB(74, 222, 128)
shopTitle.TextXAlignment = Enum.TextXAlignment.Left
shopTitle.Text = "ร้านค้าอัปเกรดความเร็ว & คอก"
shopTitle.Parent = shopModal

local closeShop = Instance.new("TextButton")
closeShop.Size = UDim2.fromOffset(34, 34)
closeShop.Position = UDim2.new(1, -40, 0, 8)
closeShop.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeShop.Font = Enum.Font.FredokaOne
closeShop.TextSize = 18
closeShop.TextColor3 = Color3.fromRGB(255, 255, 255)
closeShop.Text = "X"
closeShop.Parent = shopModal
addCorner(closeShop, 8)

local tmBuyBtn = Instance.new("TextButton")
tmBuyBtn.Size = UDim2.new(1, -28, 0, 68)
tmBuyBtn.Position = UDim2.fromOffset(14, 54)
tmBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
tmBuyBtn.Font = Enum.Font.FredokaOne
tmBuyBtn.TextSize = 15
tmBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
tmBuyBtn.Text = "อัปเกรดลู่วิ่ง"
tmBuyBtn.Parent = shopModal
addCorner(tmBuyBtn, 10)

local multBuyBtn = Instance.new("TextButton")
multBuyBtn.Size = UDim2.new(1, -28, 0, 68)
multBuyBtn.Position = UDim2.fromOffset(14, 132)
multBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
multBuyBtn.Font = Enum.Font.FredokaOne
multBuyBtn.TextSize = 15
multBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
multBuyBtn.Text = "ซื้อรองเท้าตัวคูณความเร็ว"
multBuyBtn.Parent = shopModal
addCorner(multBuyBtn, 10)

local penBuyBtn = Instance.new("TextButton")
penBuyBtn.Size = UDim2.new(1, -28, 0, 68)
penBuyBtn.Position = UDim2.fromOffset(14, 210)
penBuyBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
penBuyBtn.Font = Enum.Font.FredokaOne
penBuyBtn.TextSize = 15
penBuyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
penBuyBtn.Text = "อัปเกรดช่องคอกโปเกม่อน"
penBuyBtn.Parent = shopModal
addCorner(penBuyBtn, 10)

-- หน้าต่าง Popup ดัชนีโปเกม่อน
local dexModal = Instance.new("Frame")
dexModal.Size = UDim2.fromOffset(460, 320)
dexModal.Position = UDim2.new(0.5, -230, 0.5, -160)
dexModal.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
dexModal.Visible = false
dexModal.Parent = gui
addCorner(dexModal, 14)
addStroke(dexModal, Color3.fromRGB(56, 189, 248), 3)

local dexTitle = Instance.new("TextLabel")
dexTitle.Size = UDim2.new(1, -50, 0, 38)
dexTitle.Position = UDim2.fromOffset(14, 6)
dexTitle.BackgroundTransparency = 1
dexTitle.Font = Enum.Font.FredokaOne
dexTitle.TextSize = 20
dexTitle.TextColor3 = Color3.fromRGB(56, 189, 248)
dexTitle.TextXAlignment = Enum.TextXAlignment.Left
dexTitle.Text = "ดัชนีโปเกม่อน (0 / " .. tostring(#GameConfig.POKEMON_ROSTER) .. ")"
dexTitle.Parent = dexModal

local closeDex = Instance.new("TextButton")
closeDex.Size = UDim2.fromOffset(34, 34)
closeDex.Position = UDim2.new(1, -40, 0, 8)
closeDex.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
closeDex.Font = Enum.Font.FredokaOne
closeDex.TextSize = 18
closeDex.TextColor3 = Color3.fromRGB(255, 255, 255)
closeDex.Text = "X"
closeDex.Parent = dexModal
addCorner(closeDex, 8)

local dexGrid = Instance.new("ScrollingFrame")
dexGrid.Size = UDim2.new(1, -24, 1, -54)
dexGrid.Position = UDim2.fromOffset(12, 46)
dexGrid.BackgroundTransparency = 1
dexGrid.ScrollBarThickness = 5
dexGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
dexGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
dexGrid.Parent = dexModal

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.fromOffset(100, 74)
gridLayout.CellPadding = UDim2.fromOffset(8, 8)
gridLayout.Parent = dexGrid

shopBtn.MouseButton1Click:Connect(function()
	shopModal.Visible = not shopModal.Visible
	dexModal.Visible = false
end)
closeShop.MouseButton1Click:Connect(function() shopModal.Visible = false end)

dexBtn.MouseButton1Click:Connect(function()
	dexModal.Visible = not dexModal.Visible
	shopModal.Visible = false
end)
closeDex.MouseButton1Click:Connect(function() dexModal.Visible = false end)

slowBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("ToggleSlowMode") end)
dropBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("DropEgg") end)
tmBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("BuyTreadmill") end)
multBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("BuyShopItem") end)
penBuyBtn.MouseButton1Click:Connect(function() ActionRemote:FireServer("UpgradePen") end)

BannerRemote.OnClientEvent:Connect(function(data: any)
	if data and data.Text then
		bannerLbl.Text = data.Text
		if data.Color then
			bannerLbl.TextColor3 = data.Color
		end
	end
end)

StateSyncRemote.OnClientEvent:Connect(function(state: any)
	if not state then return end

	speedLbl.Text = "⚡ Speed: " .. fmt(state.Speed or 20)
	cashLbl.Text = string.format("$%s (+$%s/s)", fmt(state.Cash or 0), fmt(state.IncomePerSec or 0))
	slowBtn.Text = if state.SlowMode then "โหมดช้า: เปิด" else "โหมดช้า: ปิด"
	slowBtn.BackgroundColor3 = if state.SlowMode then Color3.fromRGB(34, 197, 94) else Color3.fromRGB(51, 65, 85)
	dropBtn.Visible = state.CarryingEggName ~= nil

	local rem = state.ResetRemainingSec or 600
	resetTimerLbl.Text = string.format("รีเซ็ตด่านใน: %02d:%02d", math.floor(rem / 60), rem % 60)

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
		penBuyBtn.Text = "ขยายคอก Lv." .. tostring(penLv) .. " -> Lv." .. tostring(penLv + 1) .. " (" .. tostring(state.MaxSlots) .. "/" .. tostring(GameConfig.MAX_PEN_SLOTS) .. " ช่อง)\nราคา: $" .. fmt(penCost)
	else
		penBuyBtn.Text = "คอกโปเกม่อนขนาดสูงสุดแล้ว (6/6 ช่อง)"
	end

	for _, child in ipairs(statusScroll:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end

	for _, egg in ipairs(state.Incubating or {}) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -4, 0, 42)
		row.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		row.Parent = statusScroll
		addCorner(row, 8)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -10, 1, 0)
		lbl.Position = UDim2.fromOffset(6, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextSize = 13
		lbl.TextColor3 = Color3.fromRGB(253, 224, 71)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = "🥚 " .. tostring(egg.Name) .. "\nฟักในอีก " .. tostring(egg.RemainingSec) .. " วินาที"
		lbl.Parent = row
	end

	for _, p in ipairs(state.PenPokemons or {}) do
		local rInfo = GameConfig.RARITIES[p.Rarity]
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -4, 0, 42)
		row.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
		row.Parent = statusScroll
		addCorner(row, 8)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -10, 1, 0)
		lbl.Position = UDim2.fromOffset(6, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextSize = 13
		lbl.TextColor3 = if rInfo then rInfo.Color else Color3.fromRGB(255, 255, 255)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = "🐾 [" .. tostring(p.Rarity) .. "] " .. tostring(p.Name) .. "\n+$" .. fmt(p.IncomePerSec) .. "/s (ด่าน " .. tostring(p.StageIndex) .. ")"
		lbl.Parent = row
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
							
