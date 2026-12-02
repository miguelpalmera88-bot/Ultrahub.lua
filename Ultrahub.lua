-- ============================================================================
-- PARTE 1/5: SERVICOS, ESTADO, CONFIGURACAO E HELPERS BASE
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

local VirtualUser = nil
pcall(function()
	VirtualUser = game:GetService("VirtualUser")
end)

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local HubState = {
	Open = true,
	ActiveMenu = "Movimento",
	DefaultFOV = Camera and Camera.FieldOfView or 70,
	DefaultWalkSpeed = 16,
	LastAttackClock = 0,
	LastTpBatClock = 0,
	LastPromptClock = 0,
	LastStealClock = 0,
	EspRegistry = {},
	Connections = {},
}

local Config = {
	-- Menu 1: Movimento
	SpeedEnabled = false,
	WalkSpeedValue = 32,
	SpeedPulseEnabled = false,
	SpeedPulseBoost = 12,
	InfJumpEnabled = false,
	JumpVelocityValue = 82,
	NoClipEnabled = false,
	SaveSpotCFrame = nil,

	-- Menu 2: Defesa
	AntiVoidEnabled = false,
	VoidThresholdY = -65,
	VoidRecoveryHeight = 95,
	AntiRagdollEnabled = false,
	AntiRagdollStrict = true,

	-- Menu 3: Combate
	AimbotEnabled = false,
	AimbotFOV = 250,
	AimbotSmoothness = 0.24,
	AimbotTargetPart = "Head",
	AimbotTeamCheck = false,
	AutoBatV2Enabled = false,
	AutoBatRange = 22,
	AutoBatBackOffset = 3.6,
	AutoBatHeightOffset = 1.2,
	AutoBatCooldown = 0.14,
	TPBatEnabled = false,
	TPBatScanRange = 36,
	TPBatDistance = 4.2,
	TPBatCooldown = 0.24,

	-- Menu 4: Auto
	AutoPromptEnabled = false,
	AutoPromptRange = 22,
	AutoPromptCooldown = 0.12,
	AutoStealEnabled = false,
	AutoStealRange = 24,
	AutoStealCooldown = 0.15,

	-- Menu 5: Visual
	EspEnabled = false,
	EspShowHealth = true,
	EspShowDistance = true,
	CustomFOVEnabled = false,
	FOVValue = 92,
	FullBrightEnabled = false,
	AntiAFKEnabled = true,
}

local function registerConnection(key, conn)
	if HubState.Connections[key] then
		pcall(function()
			HubState.Connections[key]:Disconnect()
		end)
		HubState.Connections[key] = nil
	end
	HubState.Connections[key] = conn
	return conn
end

local function getCharacter()
	return LocalPlayer.Character
end

local function getHumanoid(char)
	local target = char or getCharacter()
	return target and target:FindFirstChildOfClass("Humanoid") or nil
end

local function getRootPart(char)
	local target = char or getCharacter()
	if not target then
		return nil
	end
	return target:FindFirstChild("HumanoidRootPart")
		or target:FindFirstChild("Torso")
		or target:FindFirstChild("UpperTorso")
end

local function getHeadPart(char)
	local target = char or getCharacter()
	if not target then
		return nil
	end
	return target:FindFirstChild("Head") or getRootPart(target)
end

local function isAlive(char)
	local hum = getHumanoid(char)
	local root = getRootPart(char)
	return hum ~= nil and root ~= nil and hum.Health > 0
end

local function isSameTeam(plr)
	if not Config.AimbotTeamCheck then
		return false
	end
	if LocalPlayer.Neutral or plr.Neutral then
		return false
	end
	return LocalPlayer.Team ~= nil and plr.Team == LocalPlayer.Team
end

local function safeSetCFrame(root, cf, zeroVel)
	if not root or not root.Parent then
		return false
	end
	if zeroVel then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	return pcall(function()
		root.CFrame = cf
	end)
end
-- ============================================================================
-- PARTE 2/5: MODULOS DE MOVIMENTO E DEFESA
-- ============================================================================

local function stepMovimento()
	local char = getCharacter()
	local hum = getHumanoid(char)
	local root = getRootPart(char)
	if not char or not hum or not root then
		return
	end

	if Config.SpeedEnabled then
		local boost = 0
		if Config.SpeedPulseEnabled then
			boost = math.abs(math.sin(os.clock() * 4)) * Config.SpeedPulseBoost
		end
		hum.WalkSpeed = Config.WalkSpeedValue + boost
	end

	if Config.NoClipEnabled then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				part.CanCollide = false
			end
		end
	end
end

local function stepDefesa()
	local char = getCharacter()
	local hum = getHumanoid(char)
	local root = getRootPart(char)
	if not char or not hum or not root then
		return
	end

	if Config.AntiVoidEnabled and root.Position.Y < Config.VoidThresholdY then
		local rescuePos = Vector3.new(root.Position.X, Config.VoidRecoveryHeight, root.Position.Z)
		safeSetCFrame(root, CFrame.new(rescuePos), true)
		pcall(function()
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end)
	end

	if Config.AntiRagdollEnabled then
		hum.PlatformStand = false
		local state = hum:GetState()
		if state == Enum.HumanoidStateType.Ragdoll
			or state == Enum.HumanoidStateType.FallingDown
			or state == Enum.HumanoidStateType.Physics then
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end

		if Config.AntiRagdollStrict then
			for _, desc in ipairs(char:GetDescendants()) do
				if desc:IsA("BallSocketConstraint") or desc:IsA("HingeConstraint") or desc:IsA("RodConstraint") then
					pcall(function()
						desc.Enabled = false
					end)
				elseif desc:IsA("BodyGyro") or desc:IsA("BodyPosition") or desc:IsA("BodyVelocity") then
					pcall(function()
						desc:Destroy()
					end)
				end
			end
		end
	end
end

registerConnection("UltraHub_InfJump", UserInputService.JumpRequest:Connect(function()
	if not Config.InfJumpEnabled then
		return
	end
	local hum = getHumanoid()
	local root = getRootPart()
	if not hum or not root then
		return
	end
	pcall(function()
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end)
	local vel = root.AssemblyLinearVelocity
	pcall(function()
		root.AssemblyLinearVelocity = Vector3.new(vel.X, Config.JumpVelocityValue, vel.Z)
	end)
end))
-- ============================================================================
-- PARTE 3/5: MODULOS DE COMBATE E AUTOMACAO
-- ============================================================================

local function getAimTargetPart(char)
	if not char then
		return nil
	end
	if Config.AimbotTargetPart and char:FindFirstChild(Config.AimbotTargetPart) then
		return char:FindFirstChild(Config.AimbotTargetPart)
	end
	return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

local function getClosestScreenTarget(maxRadius)
	if not Camera then
		return nil
	end
	local mousePos = UserInputService:GetMouseLocation()
	local bestPart = nil
	local bestDist = maxRadius

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and not isSameTeam(plr) and plr.Character and isAlive(plr.Character) then
			local part = getAimTargetPart(plr.Character)
			if part and part:IsA("BasePart") then
				local pos, onScreen = Camera:WorldToViewportPoint(part.Position)
				if onScreen and pos.Z > 0 then
					local dist = (Vector2.new(pos.X, pos.Y) - mousePos).Magnitude
					if dist <= bestDist then
						bestDist = dist
						bestPart = part
					end
				end
			end
		end
	end

	return bestPart
end

local function getClosestWorldRoot(maxDist)
	local myRoot = getRootPart()
	if not myRoot then
		return nil
	end

	local bestRoot = nil
	local shortest = maxDist

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and not isSameTeam(plr) and plr.Character and isAlive(plr.Character) then
			local root = getRootPart(plr.Character)
			if root then
				local dist = (root.Position - myRoot.Position).Magnitude
				if dist <= shortest then
					shortest = dist
					bestRoot = root
				end
			end
		end
	end

	return bestRoot
end

local function equipFirstTool()
	local char = getCharacter()
	if not char then
		return nil
	end
	local equipped = char:FindFirstChildOfClass("Tool")
	if equipped then
		return equipped
	end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		local tool = backpack:FindFirstChildOfClass("Tool")
		if tool then
			pcall(function()
				tool.Parent = char
			end)
			return char:FindFirstChildOfClass("Tool")
		end
	end
	return nil
end

local function triggerStrike()
	local char = getCharacter()
	if not char then
		return
	end
	local tool = char:FindFirstChildOfClass("Tool") or equipFirstTool()
	if tool then
		pcall(function()
			tool:Activate()
		end)
	end
	if VirtualInputManager and Camera then
		local cx = Camera.ViewportSize.X * 0.5
		local cy = Camera.ViewportSize.Y * 0.5
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 0)
			VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 0)
		end)
	end
end

local function stepAimbot(dt)
	if not Config.AimbotEnabled or not Camera then
		return
	end
	local target = getClosestScreenTarget(Config.AimbotFOV)
	if not target then
		return
	end
	local desired = CFrame.lookAt(Camera.CFrame.Position, target.Position)
	local alpha = math.clamp(Config.AimbotSmoothness * (dt * 60), 0.05, 0.85)
	Camera.CFrame = Camera.CFrame:Lerp(desired, alpha)
end

local function stepAutoBatV2()
	if not Config.AutoBatV2Enabled then
		return
	end
	local myRoot = getRootPart()
	local myHum = getHumanoid()
	if not myRoot or not myHum or myHum.Health <= 0 then
		return
	end
	local targetRoot = getClosestWorldRoot(Config.AutoBatRange)
	if not targetRoot then
		return
	end

	local pos = targetRoot.Position
		- (targetRoot.CFrame.LookVector * Config.AutoBatBackOffset)
		+ Vector3.new(0, Config.AutoBatHeightOffset, 0)
	safeSetCFrame(myRoot, CFrame.lookAt(pos, targetRoot.Position), true)

	local now = os.clock()
	if (now - HubState.LastAttackClock) >= Config.AutoBatCooldown then
		HubState.LastAttackClock = now
		triggerStrike()
	end
end

local function stepTPBat()
	if not Config.TPBatEnabled then
		return
	end
	local myRoot = getRootPart()
	local myHum = getHumanoid()
	if not myRoot or not myHum or myHum.Health <= 0 then
		return
	end

	local now = os.clock()
	if (now - HubState.LastTpBatClock) < Config.TPBatCooldown then
		return
	end

	local targetRoot = getClosestWorldRoot(Config.TPBatScanRange)
	if not targetRoot then
		return
	end

	HubState.LastTpBatClock = now
	local tpPos = targetRoot.Position - (targetRoot.CFrame.LookVector * Config.TPBatDistance) + Vector3.new(0, 1, 0)
	safeSetCFrame(myRoot, CFrame.lookAt(tpPos, targetRoot.Position), true)
	triggerStrike()
end

local function firePromptSafe(prompt)
	if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Enabled then
		return
	end
	if typeof(fireproximityprompt) == "function" then
		local ok = pcall(function()
			fireproximityprompt(prompt)
		end)
		if ok then
			return
		end
	end
	if VirtualInputManager then
		local key = prompt.KeyboardKeyCode or Enum.KeyCode.E
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, key, false, game)
			VirtualInputManager:SendKeyEvent(false, key, false, game)
		end)
	end
end

local function stepPrompts(radius, clockKey, cooldown)
	local myRoot = getRootPart()
	if not myRoot then
		return
	end
	local now = os.clock()
	if (now - HubState[clockKey]) < cooldown then
		return
	end
	HubState[clockKey] = now

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Enabled then
			local parent = desc.Parent
			local worldPos = nil
			if parent and parent:IsA("BasePart") then
				worldPos = parent.Position
			elseif parent and parent:IsA("Model") and parent.PrimaryPart then
				worldPos = parent.PrimaryPart.Position
			elseif parent and parent:IsA("Attachment") then
				worldPos = parent.WorldPosition
			end
			if worldPos then
				local dist = (worldPos - myRoot.Position).Magnitude
				if dist <= math.min(radius, desc.MaxActivationDistance + 4) then
					firePromptSafe(desc)
				end
			end
		end
	end
end
-- ============================================================================
-- PARTE 4/5: MODULOS VISUAIS E UTILIDADES
-- ============================================================================

local function removeEsp(plr)
	local item = HubState.EspRegistry[plr]
	if not item then
		return
	end
	if item.Highlight then
		pcall(function()
			item.Highlight:Destroy()
		end)
	end
	if item.Billboard then
		pcall(function()
			item.Billboard:Destroy()
		end)
	end
	HubState.EspRegistry[plr] = nil
end

local function clearAllEsp()
	for plr in pairs(HubState.EspRegistry) do
		removeEsp(plr)
	end
end

local function ensureEsp(plr, char, head)
	local item = HubState.EspRegistry[plr]
	if item then
		if item.Highlight and item.Highlight.Parent ~= char then
			item.Highlight.Adornee = char
			item.Highlight.Parent = char
		end
		if item.Billboard and item.Billboard.Parent ~= head then
			item.Billboard.Adornee = head
			item.Billboard.Parent = head
		end
		return item
	end

	local hl = Instance.new("Highlight")
	hl.Name = "UltraHub_ESP_HL"
	hl.FillColor = Color3.fromRGB(168, 85, 247)
	hl.OutlineColor = Color3.fromRGB(243, 232, 255)
	hl.FillTransparency = 0.58
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = char
	hl.Parent = char

	local bb = Instance.new("BillboardGui")
	bb.Name = "UltraHub_ESP_BB"
	bb.Size = UDim2.fromOffset(170, 38)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = head
	bb.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextStrokeTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextWrapped = true
	lbl.Parent = bb

	local created = { Highlight = hl, Billboard = bb, Label = lbl }
	HubState.EspRegistry[plr] = created
	return created
end

local function stepEsp()
	if not Config.EspEnabled then
		clearAllEsp()
		return
	end

	local myRoot = getRootPart()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character and isAlive(plr.Character) then
			local hum = getHumanoid(plr.Character)
			local root = getRootPart(plr.Character)
			local head = getHeadPart(plr.Character)
			if hum and root and head then
				local item = ensureEsp(plr, plr.Character, head)
				if item and item.Label then
					local info = { plr.DisplayName }
					if Config.EspShowHealth then
						table.insert(info, string.format("[%dHP]", math.floor(hum.Health)))
					end
					if Config.EspShowDistance and myRoot then
						table.insert(info, string.format("(%dm)", math.floor((root.Position - myRoot.Position).Magnitude)))
					end
					item.Label.Text = table.concat(info, " ")
				end
			else
				removeEsp(plr)
			end
		else
			removeEsp(plr)
		end
	end
end

local function stepVisual()
	stepEsp()
	if Camera then
		Camera.FieldOfView = Config.CustomFOVEnabled and Config.FOVValue or HubState.DefaultFOV
	end
	if Config.FullBrightEnabled then
		pcall(function()
			Lighting.Ambient = Color3.fromRGB(215, 215, 215)
			Lighting.OutdoorAmbient = Color3.fromRGB(215, 215, 215)
			Lighting.Brightness = 2
		end)
	end
end

registerConnection("UltraHub_EspLeave", Players.PlayerRemoving:Connect(removeEsp))

registerConnection("UltraHub_AntiAFK", LocalPlayer.Idled:Connect(function()
	if not Config.AntiAFKEnabled or not VirtualUser then
		return
	end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new(0, 0))
	end)
end))
-- ============================================================================
-- PARTE 5/5: INTERFACE COM 5 MENUS E LOOP PRINCIPAL
-- Menus: Movimento | Defesa | Combate | Auto | Visual
-- ============================================================================

local function buildInterface()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local oldGui = playerGui:FindFirstChild("UltraHub_5Menus_GUI")
	if oldGui then
		oldGui:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "UltraHub_5Menus_GUI"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Size = UDim2.fromOffset(162, 50)
	toggleBtn.Position = UDim2.fromOffset(20, 110)
	toggleBtn.BackgroundColor3 = Color3.fromRGB(139, 92, 246)
	toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.TextSize = 15
	toggleBtn.Text = "ULTRA HUB"
	toggleBtn.Active = true
	toggleBtn.Draggable = true
	toggleBtn.Parent = gui
	Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 14)

	local mainFrame = Instance.new("Frame")
	mainFrame.Size = UDim2.fromOffset(500, 480)
	mainFrame.Position = UDim2.fromOffset(195, 110)
	mainFrame.BackgroundColor3 = Color3.fromRGB(15, 12, 24)
	mainFrame.BorderSizePixel = 0
	mainFrame.Active = true
	mainFrame.Draggable = true
	mainFrame.Visible = HubState.Open
	mainFrame.Parent = gui
	Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 16)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(168, 85, 247)
	stroke.Thickness = 1.8
	stroke.Parent = mainFrame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -24, 0, 38)
	title.Position = UDim2.fromOffset(12, 8)
	title.BackgroundTransparency = 1
	title.Text = "ULTRA HUB • 5 MENUS"
	title.TextColor3 = Color3.fromRGB(248, 245, 255)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 17
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = mainFrame

	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, -24, 0, 38)
	tabBar.Position = UDim2.fromOffset(12, 52)
	tabBar.BackgroundColor3 = Color3.fromRGB(24, 19, 38)
	tabBar.BorderSizePixel = 0
	tabBar.Parent = mainFrame
	Instance.new("UICorner", tabBar).CornerRadius = UDim.new(0, 10)

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Padding = UDim.new(0, 5)
	tabLayout.Parent = tabBar

	local pages = {}
	local tabBtns = {}
	local refreshers = {}

	local menuList = { "Movimento", "Defesa", "Combate", "Auto", "Visual" }

	local function createPage(name)
		local sf = Instance.new("ScrollingFrame")
		sf.Name = name .. "_Page"
		sf.Size = UDim2.new(1, -24, 1, -106)
		sf.Position = UDim2.fromOffset(12, 98)
		sf.BackgroundTransparency = 1
		sf.ScrollBarThickness = 5
		sf.ScrollBarImageColor3 = Color3.fromRGB(168, 85, 247)
		sf.CanvasSize = UDim2.new(0, 0, 0, 0)
		sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sf.Visible = (name == HubState.ActiveMenu)
		sf.Parent = mainFrame

		local ll = Instance.new("UIListLayout")
		ll.Padding = UDim.new(0, 8)
		ll.SortOrder = Enum.SortOrder.LayoutOrder
		ll.Parent = sf

		local pad = Instance.new("UIPadding")
		pad.PaddingBottom = UDim.new(0, 12)
		pad.Parent = sf

		pages[name] = sf
		return sf
	end

	local function setMenu(name)
		HubState.ActiveMenu = name
		for k, sf in pairs(pages) do
			sf.Visible = (k == name)
		end
		for k, btn in pairs(tabBtns) do
			local active = (k == name)
			btn.BackgroundColor3 = active and Color3.fromRGB(126, 34, 206) or Color3.fromRGB(36, 30, 56)
			btn.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(210, 202, 232)
		end
	end

	for i, name in ipairs(menuList) do
		createPage(name)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = i
		btn.Size = UDim2.new(0.186, 0, 0, 28)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 11
		btn.Text = name
		btn.Parent = tabBar
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		btn.MouseButton1Click:Connect(function()
			setMenu(name)
		end)
		tabBtns[name] = btn
	end

	local function addToggle(menuName, text, key, order)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, -8, 0, 42)
		btn.BackgroundColor3 = Color3.fromRGB(32, 27, 48)
		btn.TextColor3 = Color3.fromRGB(242, 238, 252)
		btn.Font = Enum.Font.GothamSemibold
		btn.TextSize = 13
		btn.Parent = pages[menuName]
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)

		local function refresh()
			local on = Config[key] == true
			btn.Text = string.format("%s: %s", text, on and "ON" or "OFF")
			btn.BackgroundColor3 = on and Color3.fromRGB(126, 34, 206) or Color3.fromRGB(32, 27, 48)
		end

		btn.MouseButton1Click:Connect(function()
			Config[key] = not Config[key]
			refresh()
		end)
		refreshers[key] = refresh
		refresh()
	end

	local function addStepper(menuName, label, key, step, minVal, maxVal, order)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -8, 0, 42)
		row.BackgroundColor3 = Color3.fromRGB(26, 22, 40)
		row.BorderSizePixel = 0
		row.Parent = pages[menuName]
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0.6, -8, 1, 0)
		lbl.Position = UDim2.fromOffset(10, 0)
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = Color3.fromRGB(230, 224, 245)
		lbl.Font = Enum.Font.GothamSemibold
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = row

		local minus = Instance.new("TextButton")
		minus.Size = UDim2.fromOffset(36, 30)
		minus.Position = UDim2.new(1, -84, 0.5, -15)
		minus.BackgroundColor3 = Color3.fromRGB(59, 7, 100)
		minus.TextColor3 = Color3.fromRGB(255, 255, 255)
		minus.Font = Enum.Font.GothamBold
		minus.TextSize = 16
		minus.Text = "-"
		minus.Parent = row
		Instance.new("UICorner", minus).CornerRadius = UDim.new(0, 7)

		local plus = Instance.new("TextButton")
		plus.Size = UDim2.fromOffset(36, 30)
		plus.Position = UDim2.new(1, -42, 0.5, -15)
		plus.BackgroundColor3 = Color3.fromRGB(126, 34, 206)
		plus.TextColor3 = Color3.fromRGB(255, 255, 255)
		plus.Font = Enum.Font.GothamBold
		plus.TextSize = 16
		plus.Text = "+"
		plus.Parent = row
		Instance.new("UICorner", plus).CornerRadius = UDim.new(0, 7)

		local function refreshVal()
			lbl.Text = string.format("%s: %s", label, tostring(Config[key]))
		end

		minus.MouseButton1Click:Connect(function()
			Config[key] = math.clamp(Config[key] - step, minVal, maxVal)
			refreshVal()
		end)
		plus.MouseButton1Click:Connect(function()
			Config[key] = math.clamp(Config[key] + step, minVal, maxVal)
			refreshVal()
		end)
		refreshVal()
	end

	local function addAction(menuName, text, order, fn)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, -8, 0, 42)
		btn.BackgroundColor3 = Color3.fromRGB(76, 29, 149)
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.Text = text
		btn.Parent = pages[menuName]
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
		btn.MouseButton1Click:Connect(function()
			pcall(fn)
		end)
	end

	-- Menu 1: Movimento
	addToggle("Movimento", "Velocidade Extra", "SpeedEnabled", 1)
	addStepper("Movimento", "WalkSpeed", "WalkSpeedValue", 4, 16, 140, 2)
	addToggle("Movimento", "Pulso de Velocidade", "SpeedPulseEnabled", 3)
	addToggle("Movimento", "Inf Jump", "InfJumpEnabled", 4)
	addStepper("Movimento", "Impulso Pulo", "JumpVelocityValue", 8, 40, 180, 5)
	addToggle("Movimento", "NoClip", "NoClipEnabled", 6)
	addAction("Movimento", "Salvar Ponto", 7, function()
		local root = getRootPart()
		if root then
			Config.SaveSpotCFrame = root.CFrame
		end
	end)
	addAction("Movimento", "TP Ponto Salvo", 8, function()
		local root = getRootPart()
		if root and Config.SaveSpotCFrame then
			safeSetCFrame(root, Config.SaveSpotCFrame, true)
		end
	end)

	-- Menu 2: Defesa
	addToggle("Defesa", "Anti-Void", "AntiVoidEnabled", 1)
	addStepper("Defesa", "Altura Limite Void", "VoidThresholdY", 5, -200, 0, 2)
	addToggle("Defesa", "Anti-Ragdoll", "AntiRagdollEnabled", 3)
	addToggle("Defesa", "Anti-Ragdoll Rigoroso", "AntiRagdollStrict", 4)

	-- Menu 3: Combate
	addToggle("Combate", "Aimbot Suave", "AimbotEnabled", 1)
	addStepper("Combate", "Raio Aimbot", "AimbotFOV", 25, 60, 600, 2)
	addToggle("Combate", "Auto Bat V2", "AutoBatV2Enabled", 3)
	addStepper("Combate", "Alcance Auto Bat", "AutoBatRange", 2, 8, 60, 4)
	addToggle("Combate", "TP Bat", "TPBatEnabled", 5)
	addStepper("Combate", "Distancia TP Bat", "TPBatDistance", 1, 2, 12, 6)

	-- Menu 4: Auto
	addToggle("Auto", "Auto ProximityPrompt", "AutoPromptEnabled", 1)
	addToggle("Auto", "Auto Steal Rapido", "AutoStealEnabled", 2)
	addStepper("Auto", "Alcance Auto", "AutoPromptRange", 2, 8, 55, 3)
	addAction("Auto", "Equipar Primeira Tool", 4, equipFirstTool)

	-- Menu 5: Visual
	addToggle("Visual", "ESP Players", "EspEnabled", 1)
	addToggle("Visual", "ESP Vida", "EspShowHealth", 2)
	addToggle("Visual", "ESP Distancia", "EspShowDistance", 3)
	addToggle("Visual", "FOV Customizado", "CustomFOVEnabled", 4)
	addStepper("Visual", "FOV", "FOVValue", 5, 65, 120, 5)
	addToggle("Visual", "FullBright", "FullBrightEnabled", 6)
	addToggle("Visual", "Anti-AFK", "AntiAFKEnabled", 7)
	addAction("Visual", "Resetar Tudo", 8, function()
		for k in pairs(Config) do
			if type(Config[k]) == "boolean" and k ~= "AntiAFKEnabled" then
				Config[k] = false
			end
		end
		for _, fn in pairs(refreshers) do
			pcall(fn)
		end
		clearAllEsp()
		local hum = getHumanoid()
		if hum then
			hum.WalkSpeed = HubState.DefaultWalkSpeed
			hum.PlatformStand = false
		end
		if Camera then
			Camera.FieldOfView = HubState.DefaultFOV
		end
	end)

	setMenu(HubState.ActiveMenu)
	toggleBtn.MouseButton1Click:Connect(function()
		HubState.Open = not HubState.Open
		mainFrame.Visible = HubState.Open
		toggleBtn.Text = HubState.Open and "ULTRA HUB" or "ABRIR HUB"
	end)
end

buildInterface()

registerConnection("UltraHub_RenderLoop", RunService.RenderStepped:Connect(function(dt)
	stepMovimento()
	stepDefesa()
	stepAutoBatV2()
	stepTPBat()
	stepAimbot(dt)

	if Config.AutoPromptEnabled then
		stepPrompts(Config.AutoPromptRange, "LastPromptClock", Config.AutoPromptCooldown)
	end
	if Config.AutoStealEnabled then
		stepPrompts(Config.AutoStealRange, "LastStealClock", Config.AutoStealCooldown)
	end

	stepVisual()
end))
