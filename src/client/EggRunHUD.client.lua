--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local RemotesFolder = ReplicatedStorage:WaitForChild("EggRemotes")
local EggStateSync = RemotesFolder:WaitForChild("EggStateSync") :: RemoteEvent

local oldGui = PlayerGui:FindFirstChild("EggRunGui")
if oldGui then oldGui:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "EggRunGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = PlayerGui

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(230, 86)
panel.Position = UDim2.new(0.5, -115, 0, 14)
panel.BackgroundColor3 = Color3.fromRGB(16, 20, 34)
panel.BackgroundTransparency = 0.2
panel.BorderSizePixel = 0
panel.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = panel

local scoreLbl = Instance.new("TextLabel")
scoreLbl.Size = UDim2.new(1, -16, 0, 32)
scoreLbl.Position = UDim2.fromOffset(8, 8)
scoreLbl.BackgroundTransparency = 1
scoreLbl.Font = Enum.Font.FredokaOne
scoreLbl.TextSize = 18
scoreLbl.TextColor3 = Color3.fromRGB(255, 224, 102)
scoreLbl.TextXAlignment = Enum.TextXAlignment.Left
scoreLbl.Text = "SCORE: 0"
scoreLbl.Parent = panel

local carryLbl = Instance.new("TextLabel")
carryLbl.Size = UDim2.new(1, -16, 0, 28)
carryLbl.Position = UDim2.fromOffset(8, 44)
carryLbl.BackgroundTransparency = 1
carryLbl.Font = Enum.Font.BuilderSansBold
carryLbl.TextSize = 14
carryLbl.TextColor3 = Color3.fromRGB(125, 211, 252)
carryLbl.TextXAlignment = Enum.TextXAlignment.Left
carryLbl.Text = "CARRY: 0 / 2  (+0 pts)"
carryLbl.Parent = panel

local returnBtn = Instance.new("TextButton")
returnBtn.Size = UDim2.fromOffset(148, 42)
returnBtn.Position = UDim2.new(1, -164, 1, -58)
returnBtn.BackgroundColor3 = Color3.fromRGB(28, 92, 68)
returnBtn.BorderSizePixel = 0
returnBtn.Font = Enum.Font.FredokaOne
returnBtn.TextSize = 13
returnBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
returnBtn.Text = "BACK TO SAFE ZONE"
returnBtn.Parent = panel

local btnCorner = Instance.new("UICorner")
btnCorner.CornerRadius = UDim.new(0, 10)
btnCorner.Parent = returnBtn

returnBtn.MouseButton1Click:Connect(function()
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local safeZone = Workspace:FindFirstChild("SafeZone") :: BasePart?
	if hrp and safeZone then
		hrp.CFrame = safeZone.CFrame * CFrame.new(0, 4, 0)
	end
end)

EggStateSync.OnClientEvent:Connect(function(payload: any)
	if not payload then return end
	scoreLbl.Text = "SCORE: " .. tostring(payload.Score or 0)
	carryLbl.Text = string.format(
		"CARRY: %d / %d  (+%d pts)",
		payload.CarriedCount or 0,
		payload.MaxCarry or 2,
		payload.CarriedPoints or 0
	)
end)

