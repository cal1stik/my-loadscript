-- ============================================================
--  LOADSTRING MENU  —  Ball Magnet + Auto Dribble
--  Raw URL:  https://raw.githubusercontent.com/cal1stik/my-loadscript/master/loadscript.lua
-- ============================================================

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player    = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local rootPart  = character:WaitForChild("HumanoidRootPart")
local humanoid  = character:WaitForChild("Humanoid")

-- ============================================================
-- CONFIG
-- ============================================================
local CONFIG = {
	BallMagnet = {
		Enabled    = false,
		Range      = 15,     -- studs to pull the ball toward you
		PullSpeed  = 0.5,    -- how fast the ball slides toward you
		MaxSpeed   = 25,     -- cap so it doesn't jitter
		HitboxScale = 1.5,   -- multiplier for HumanoidRootPart size (1 = normal)
		HitboxEnabled = false, -- toggle hitbox enlargement
	},
	AutoDribble = {
		Enabled     = false,
		TackleRange = 8,     -- how close an enemy must be to trigger E
		EKey        = Enum.KeyCode.E,
		Cooldown    = 0.4,   -- seconds between auto-E presses
	},
	UI = {
		KeyToOpen = Enum.KeyCode.RightShift,
		X         = 0.5,
		Y         = 0.5,
	},
}

-- ============================================================
-- STATE
-- ============================================================
local ballMagnetActive = CONFIG.BallMagnet.Enabled
local autoDribbleActive = CONFIG.AutoDribble.Enabled
local hitboxActive = CONFIG.BallMagnet.HitboxEnabled
local menuOpen = true
local lastBounce = tick()
local lastEPress = tick()
local menuDrag = false
local dragOffset = Vector2.new(0, 0)
local originalSize = rootPart.Size  -- store original HumanoidRootPart size

-- ============================================================
-- BALL DETECTION
-- ============================================================
-- From workspace scan: BallIsagi under Workspace.IsagiNPC is unanchored
-- and is the actual ball object. All other unanchored parts are body
-- parts inside NPC/player character models.

local function findBall()
	-- Primary: Workspace.World.Balls.Default.BallPart (the actual ball)
	local world = workspace:FindFirstChild("World")
	if world then
		local balls = world:FindFirstChild("Balls")
		if balls then
			local default = balls:FindFirstChild("Default")
			if default then
				local ballPart = default:FindFirstChild("BallPart")
				if ballPart and ballPart:IsA("BasePart") then
					return ballPart
				end
			end
		end
	end

	-- Fallback: Workspace.Default.placeholder
	local defaultFolder = workspace:FindFirstChild("Default")
	if defaultFolder then
		local ball = defaultFolder:FindFirstChild("placeholder")
		if ball and ball:IsA("BasePart") then
			return ball
		end
	end

	-- Fallback: Workspace.IsagiNPC.BallIsagi
	local isagiNPC = workspace:FindFirstChild("IsagiNPC")
	if isagiNPC then
		local ball = isagiNPC:FindFirstChild("BallIsagi")
		if ball and ball:IsA("BasePart") then
			return ball
		end
	end

	-- Last resort: any unanchored BasePart with "ball" in the name
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") and not obj.Anchored then
			local n = obj.Name:lower()
			if n:find("ball") then
				local parent = obj.Parent
				local inCharacter = false
				while parent do
					if parent:IsA("Model") and parent:FindFirstChild("Humanoid") then
						inCharacter = true break
					end
					parent = parent.Parent
				end
				if not inCharacter then return obj end
			end
		end
	end

	return nil
end

local function getNearestBall()
	local ball = findBall()
	if not ball then return nil, nil end
	local dist = (ball.Position - rootPart.Position).Magnitude
	return ball, dist
end

-- DEBUG: prints every BasePart so you can find the real ball name
local function debugListParts()
	print("=== ALL BASEPARTS IN WORKSPACE ===")
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") then
			print(("%s  ->  %s  [Anchored=%s]"):format(obj.Name, obj:GetFullName(), tostring(obj.Anchored)))
		end
	end
end

-- ============================================================
-- BALL MAGNET  (manipulates the BALL, not your character)
-- ============================================================
local ballMagnetParts = {}  -- track which ball parts we've added BodyPosition to

local function updateBallMagnet()
	if not ballMagnetActive then return end
	local ball, dist = getNearestBall()
	if not (ball and dist) then return end
	if dist > CONFIG.BallMagnet.Range then return end

	-- Use BodyPosition for smooth, jitter-free manipulation
	pcall(function()
		-- Clean up old BodyPosition if it exists
		if ballMagnetParts[ball] then
			ballMagnetParts[ball]:Destroy()
		end

		local bodyPos = Instance.new("BodyPosition")
		bodyPos.MaxForce = Vector3.new(10000, 10000, 10000)
		bodyPos.MaxVelocity = CONFIG.BallMagnet.MaxSpeed
		bodyPos.Position = rootPart.Position  -- pull toward player
		bodyPos.Parent = ball
		ballMagnetParts[ball] = bodyPos
	end)
end

-- Clean up BodyPosition when magnet turns off
local function cleanupBallMagnet()
	for ball, bp in pairs(ballMagnetParts) do
		pcall(function() bp:Destroy() end)
	end
	ballMagnetParts = {}
end

-- ============================================================
-- HITBOX BUFF  (enlarges HumanoidRootPart for ball contact advantage)
-- ============================================================
local function applyHitbox(scale)
	pcall(function()
		print("[Hitbox] Applying scale:", scale, "to", rootPart.Name, "Size:", rootPart.Size)
		rootPart.Size = Vector3.new(
			originalSize.X * scale,
			originalSize.Y * scale,
			originalSize.Z * scale
		)
		print("[Hitbox] New size:", rootPart.Size)
	end)
end

local function resetHitbox()
	pcall(function()
		print("[Hitbox] Resetting to original size:", originalSize)
		rootPart.Size = originalSize
	end)
end

-- ============================================================
-- AUTO DRIBBLE  (auto-presses E when an enemy tackles near you)
-- ============================================================
local function getEnemies()
	local enemies = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and other.Character then
			local otherRoot = other.Character:FindFirstChild("HumanoidRootPart")
			local otherHum  = other.Character:FindFirstChild("Humanoid")
			if otherRoot and otherHum and otherHum.Health > 0 then
				table.insert(enemies, otherRoot)
			end
		end
	end
	return enemies
end

-- Try multiple methods to trigger dribble, in order of reliability
local function tryDribble()
	-- Method 1: Simulate pressing E via UserInputService (most common)
	pcall(function()
		UserInputService:InputBegan(CONFIG.AutoDribble.EKey, false)
		UserInputService:InputEnded(CONFIG.AutoDribble.EKey, false)
	end)

	-- Method 2: Fire any ClickDetector on the ball (if the game uses one)
	local ball, _ = getNearestBall()
	if ball then
		pcall(function()
			local cd = ball:FindFirstChildWhichIsA("ClickDetector")
			if cd then
				cd:Fire()
			end
		end)
	end

	-- Method 3: Fire any Tool on the player (if the game uses a tool)
	pcall(function()
		local tool = player.Character:FindFirstChildWhichIsA("Tool")
		if tool then
			tool:Activate()
		end
	end)

	-- Method 4: Look for RemoteEvents related to dribble/interact
	local gameRep = game:GetService("ReplicatedStorage")
	pcall(function()
		for _, rv in ipairs(gameRep:GetDescendants()) do
			if rv:IsA("RemoteEvent") then
				local n = rv.Name:lower()
				if n:find("drib") or n:find("interact") or n:find("ball") or n:find("pass") then
					rv:Fire()
				end
			end
		end
	end)
end

local function updateAutoDribble()
	if not autoDribbleActive then return end

	local now = tick()
	if now - lastEPress < CONFIG.AutoDribble.Cooldown then return end

	-- Find the closest enemy
	local closestEnemy, closestDist
	for _, enemyRoot in ipairs(getEnemies()) do
		local dist = (enemyRoot.Position - rootPart.Position).Magnitude
		if not closestDist or dist < closestDist then
			closestEnemy, closestDist = enemyRoot, dist
		end
	end

	-- If an enemy is close enough (tackling range), trigger dribble
	if closestEnemy and closestDist and closestDist <= CONFIG.AutoDribble.TackleRange then
		lastEPress = now
		tryDribble()
	end
end

-- ============================================================
-- MAIN LOOP
-- ============================================================
RunService.RenderStepped:Connect(function()
	updateBallMagnet()
	updateAutoDribble()

	-- Update hitbox when toggled
	if hitboxActive then
		applyHitbox(CONFIG.BallMagnet.HitboxScale)
	else
		resetHitbox()
	end
end)

-- ============================================================
-- KEYBIND: RightShift to toggle menu
-- ============================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == CONFIG.UI.KeyToOpen then
		menuOpen = not menuOpen
		screenGui.Enabled = menuOpen
	end
end)

-- ============================================================
-- UI  —  Clean, draggable menu
-- ============================================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "LoadStringMenu"
screenGui.Parent = player:WaitForChild("PlayerGui")
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true

-- Main frame
local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 240, 0, 222)
frame.Position = UDim2.new(CONFIG.UI.X - 0.12, 0, CONFIG.UI.Y - 0.15, 0)
frame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
frame.BorderSizePixel = 0
frame.Parent = screenGui

-- Rounded corners
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = frame

-- Title bar (draggable)
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 32)
titleBar.Position = UDim2.new(0, 0, 0, 0)
titleBar.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
titleBar.BorderSizePixel = 0
titleBar.Parent = frame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 8)
titleCorner.Parent = titleBar

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 1, 0)
title.Position = UDim2.new(0, 8, 0, 0)
title.BackgroundTransparency = 1
title.Text = "LOADSTRING MENU"
title.TextColor3 = Color3.fromRGB(0, 210, 255)
title.TextSize = 15
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = titleBar

-- Drag logic
titleBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		menuDrag = true
		dragOffset = input.Position - frame.AbsolutePosition
	end
end)
titleBar.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		menuDrag = false
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if menuDrag and input.UserInputType == Enum.UserInputType.MouseMovement then
		frame.Position = UDim2.new(0, input.Position.X - dragOffset.X, 0, input.Position.Y - dragOffset.Y)
	end
end)

-- Toggle helper
local function makeToggle(text, startY, default, color, onChange)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -24, 0, 32)
	btn.Position = UDim2.new(0, 12, 0, startY)
	btn.BackgroundColor3 = color
	btn.Text = (default and "[X] " or "[ ] ") .. text
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextSize = 14
	btn.Font = Enum.Font.Gotham
	btn.Parent = frame

	local cornerBtn = Instance.new("UICorner")
	cornerBtn.CornerRadius = UDim.new(0, 6)
	cornerBtn.Parent = btn

	local active = default
	btn.MouseButton1Click:Connect(function()
		active = not active
		btn.Text = (active and "[X] " or "[ ] ") .. text
		onChange(active)
	end)

	return btn
end

makeToggle("Ball Magnet", 40, CONFIG.BallMagnet.Enabled, Color3.fromRGB(40, 100, 200), function(on)
	ballMagnetActive = on
	CONFIG.BallMagnet.Enabled = on
	if not on then cleanupBallMagnet() end
end)

makeToggle("Hitbox Buff", 78, CONFIG.BallMagnet.HitboxEnabled, Color3.fromRGB(180, 100, 40), function(on)
	hitboxActive = on
	CONFIG.BallMagnet.HitboxEnabled = on
	if not on then resetHitbox() end
end)

-- Hitbox scale slider
local scaleLabel = Instance.new("TextLabel")
scaleLabel.Size = UDim2.new(1, -24, 0, 20)
scaleLabel.Position = UDim2.new(0, 12, 0, 110)
scaleLabel.BackgroundTransparency = 1
scaleLabel.Text = "Hitbox Scale: " .. string.format("%.1f", CONFIG.BallMagnet.HitboxScale)
scaleLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
scaleLabel.TextSize = 12
scaleLabel.Font = Enum.Font.Gotham
scaleLabel.TextXAlignment = Enum.TextXAlignment.Left
scaleLabel.Parent = frame

local scaleSlider = Instance.new("Slider")
scaleSlider.Size = UDim2.new(1, -32, 0, 16)
scaleSlider.Position = UDim2.new(0, 12, 0, 130)
scaleSlider.MinimumValue = 1.0
scaleSlider.MaximumValue = 3.0
scaleSlider.Value = CONFIG.BallMagnet.HitboxScale
scaleSlider.Parent = frame

scaleSlider.MouseButton1Down:Connect(function()
	local dragging = true
	local updateSlider = function(input)
		if not dragging then return end
		local rel = math.clamp((input.Position.X - scaleSlider.AbsolutePosition.X) / scaleSlider.AbsoluteSize.X, 0, 1)
		CONFIG.BallMagnet.HitboxScale = math.round(rel * 20) / 10  -- snap to 0.1
		scaleSlider.Value = CONFIG.BallMagnet.HitboxScale
		scaleLabel.Text = "Hitbox Scale: " .. string.format("%.1f", CONFIG.BallMagnet.HitboxScale)
	end
	updateSlider(scaleSlider)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			updateSlider(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)
end)

makeToggle("Auto Dribble", 116, CONFIG.AutoDribble.Enabled, Color3.fromRGB(40, 160, 80), function(on)
	autoDribbleActive = on
	CONFIG.AutoDribble.Enabled = on
end)

-- Debug button
local debugBtn = Instance.new("TextButton")
debugBtn.Size = UDim2.new(1, -24, 0, 28)
debugBtn.Position = UDim2.new(0, 12, 0, 154)
debugBtn.BackgroundColor3 = Color3.fromRGB(80, 80, 100)
debugBtn.Text = "List Parts (check output)"
debugBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
debugBtn.TextSize = 12
debugBtn.Font = Enum.Font.Gotham
debugBtn.Parent = frame
local debugCorner = Instance.new("UICorner")
debugCorner.CornerRadius = UDim.new(0, 6)
debugCorner.Parent = debugBtn
debugBtn.MouseButton1Click:Connect(function()
	debugListParts()
end)

-- Close button
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(1, -24, 0, 28)
closeBtn.Position = UDim2.new(0, 12, 0, 186)
closeBtn.BackgroundColor3 = Color3.fromRGB(180, 50, 50)
closeBtn.Text = "Close"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 13
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = frame
local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 6)
closeCorner.Parent = closeBtn
closeBtn.MouseButton1Click:Connect(function()
	screenGui.Enabled = false
end)

print("LoadString menu loaded. Ball Magnet + Auto Dribble ready.")
