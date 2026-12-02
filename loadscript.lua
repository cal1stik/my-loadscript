-- ============================================================
--  RAW SCRIPT  (host this on scriptblox / raw.githubusercontent / etc.)
--  Upload this file and use:  loadstring(game:HttpGet("URL"))()
-- ============================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local rootPart = character:WaitForChild("HumanoidRootPart")

-- ============================================================
-- CONFIG
-- ============================================================
local CONFIG = {
	BallMagnet = {
		Enabled = false,
		Range = 12,          -- studs to pull the ball toward you
		PullSpeed = 0.35,    -- how fast it pulls (higher = faster)
	},
	AutoDribble = {
		Enabled = false,
		BounceHeight = 6,    -- how high the ball bounces
		BounceSpeed = 0.12,  -- seconds between bounces
	},
}

-- STATE
local ballMagnetActive = CONFIG.BallMagnet.Enabled
local autoDribbleActive = CONFIG.AutoDribble.Enabled
local lastBounce = tick()

-- ============================================================
-- BALL DETECTION
-- ============================================================
-- Add or remove keywords until it finds the right part in your game.
local BALL_KEYWORDS = { "ball", "basketball", "football", "soccer", "sphere" }

-- Optional: restrict search to a specific folder/model if you know it.
-- Set to nil to search the whole workspace.
local BALL_PARENT = nil  -- e.g. workspace.Game or workspace.Balls

local function nameMatches(name)
	local n = name:lower()
	for _, kw in ipairs(BALL_KEYWORDS) do
		if n:find(kw) then return true end
	end
	return false
end

local function getAllParts()
	local parts = {}
	local searchRoot = BALL_PARENT or workspace
	for _, obj in ipairs(searchRoot:GetDescendants()) do
		if obj:IsA("BasePart") then
			table.insert(parts, obj)
		end
	end
	return parts
end

local function getNearestBall()
	local closest, closestDist
	for _, part in ipairs(getAllParts()) do
		if nameMatches(part.Name) then
			local dist = (part.Position - rootPart.Position).Magnitude
			if not closestDist or dist < closestDist then
				closest, closestDist = part, dist
			end
		end
	end
	return closest, closestDist
end

-- DEBUG: prints every BasePart in the workspace with its name + path.
local function debugListParts()
	print("=== ALL BASEPARTS IN WORKSPACE ===")
	for _, part in ipairs(getAllParts()) do
		print(("%s  ->  %s"):format(part.Name, part:GetFullName()))
	end
end

local function updateBallMagnet()
	if not ballMagnetActive then return end
	local ball, dist = getNearestBall()
	if ball and dist and dist <= CONFIG.BallMagnet.Range then
		local dir = (rootPart.Position - ball.Position).Unit
		ball.CFrame = ball.CFrame + (dir * CONFIG.BallMagnet.PullSpeed)
	end
end

-- ============================================================
-- AUTO DRIBBLE
-- ============================================================
local function updateAutoDribble()
	if not autoDribbleActive then return end
	local now = tick()
	if now - lastBounce >= CONFIG.AutoDribble.BounceSpeed then
		lastBounce = now
		local ball = getNearestBall()
		if ball then
			local offset = Vector3.new(0, CONFIG.AutoDribble.BounceHeight, 0)
			ball.CFrame = CFrame.new(rootPart.Position + rootPart.CFrame.RightVector * 2) + offset
		end
	end
end

-- ============================================================
-- MAIN LOOP
-- ============================================================
RunService.RenderStepped:Connect(function()
	updateBallMagnet()
	updateAutoDribble()
end)

-- ============================================================
-- UI MENU
-- ============================================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "LoadStringMenu"
screenGui.Parent = player:WaitForChild("PlayerGui")
screenGui.ResetOnSpawn = false

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 220, 0, 160)
frame.Position = UDim2.new(0.5, -110, 0.5, -80)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
frame.BorderSizePixel = 0
frame.Parent = screenGui

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 30)
title.Position = UDim2.new(0, 0, 0, 0)
title.BackgroundTransparency = 1
title.Text = "LOADSTRING MENU"
title.TextColor3 = Color3.fromRGB(0, 200, 255)
title.TextSize = 16
title.Font = Enum.Font.GothamBold
title.Parent = frame

local function makeToggle(text, startY, default, onChange)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 30)
	btn.Position = UDim2.new(0, 10, 0, startY)
	btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextSize = 14
	btn.Font = Enum.Font.Gotham
	btn.Text = (default and "[X] " or "[ ] ") .. text
	btn.Parent = frame

	local active = default
	btn.MouseButton1Click:Connect(function()
		active = not active
		btn.Text = (active and "[X] " or "[ ] ") .. text
		onChange(active)
	end)

	return btn
end

makeToggle("Ball Magnet", 35, CONFIG.BallMagnet.Enabled, function(on)
	ballMagnetActive = on
	CONFIG.BallMagnet.Enabled = on
end)

makeToggle("Auto Dribble", 70, CONFIG.AutoDribble.Enabled, function(on)
	autoDribbleActive = on
	CONFIG.AutoDribble.Enabled = on
end)

local debugBtn = Instance.new("TextButton")
debugBtn.Size = UDim2.new(1, -20, 0, 25)
debugBtn.Position = UDim2.new(0, 10, 0, 85)
debugBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
debugBtn.Text = "List Parts (check output)"
debugBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
debugBtn.TextSize = 13
debugBtn.Font = Enum.Font.Gotham
debugBtn.Parent = frame
debugBtn.MouseButton1Click:Connect(function()
	debugListParts()
end)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(1, -20, 0, 25)
closeBtn.Position = UDim2.new(0, 10, 0, 115)
closeBtn.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
closeBtn.Text = "Close"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 14
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = frame
closeBtn.MouseButton1Click:Connect(function()
	screenGui.Enabled = false
end)

print("LoadString menu loaded. Ball Magnet + Auto Dribble ready.")
