-- shooter_base.lua - modular base for Roblox shooters
-- modules: config -> ESP -> aim -> silent -> loop -> GUI
-- no fixed offsets: resolves services and Humanoids at runtime

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Workspace         = game:GetService("Workspace")
local LocalPlayer       = Players.LocalPlayer

local Config = {
    ESP = {
        Enabled     = true,
        Box         = true,
        Name        = true,
        Health      = true,
        Distance    = true,
        Tracer      = false,
        MaxDistance = 500,
        TeamCheck   = true,
        Color       = Color3.fromRGB(0, 255, 140),
        EnemyColor  = Color3.fromRGB(255, 60, 60),
    },
    Aim = {
        Enabled     = false,
        Key         = Enum.UserInputType.MouseButton2,
        Smooth      = 0.35,
        FOV         = 120,
        Part        = "Head",
        Visible     = false,
        TeamCheck   = true,
        Prediction  = false,
        MaxDistance = 500,
    },
    Silent = {
        Enabled   = false,
        Key       = Enum.UserInputType.MouseButton1,
        FOV       = 90,
        Part      = "Head",
        Visible   = false,
        TeamCheck = true,
    },
}

-- ===================== helpers =====================

local function getCharacter(player)
    return player and player.Character
end

local function getHumanoid(player)
    local char = getCharacter(player)
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function isAlive(player)
    local hum = getHumanoid(player)
    return hum and hum.Health > 0
end

local function isEnemy(player, teamCheck)
    if player == LocalPlayer then return false end
    if not isAlive(player) then return false end
    if not teamCheck then return true end
    if LocalPlayer.Team == nil then return true end
    return player.Team ~= LocalPlayer.Team
end

local function worldToScreen(pos)
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local sp, onScreen = cam:WorldToViewportPoint(pos)
    if not onScreen then return nil end
    return Vector2.new(sp.X, sp.Y), sp.Z
end

local function hasLineOfSight(player)
    local cam = Workspace.CurrentCamera
    if not cam then return false end
    local char = getCharacter(player)
    local target = char and char:FindFirstChild("Head")
    if not target then return false end
    local origin = cam.CFrame.Position
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = { LocalPlayer.Character, char }
    params.FilterType = Enum.RaycastFilterType.Exclude
    return Workspace:Raycast(origin, target.Position - origin, params) == nil
end

local function hideAll(e)
    for _, obj in pairs(e) do
        if type(obj) == "table" then
            for _, sub in pairs(obj) do
                if sub.Visible ~= nil then sub.Visible = false end
            end
        elseif obj.Visible ~= nil then
            obj.Visible = false
        end
    end
end

-- ===================== ESP =====================

local hasDrawing = (typeof(Drawing) == "table" and Drawing.new ~= nil)
local espCache = {}

local function createESP(player)
    if not hasDrawing then return end

    local box = Drawing.new("Square")
    box.Thickness = 1
    box.Filled = false

    local name = Drawing.new("Text")
    name.Size = 14
    name.Center = true
    name.Outline = true

    local healthBar = Drawing.new("Square")
    healthBar.Filled = true

    local healthBg = Drawing.new("Square")
    healthBg.Filled = true

    local distance = Drawing.new("Text")
    distance.Size = 12
    distance.Center = true
    distance.Outline = true

    local tracer = Drawing.new("Line")
    tracer.Thickness = 1

    local entry = {
        box = box, name = name,
        healthBar = healthBar, healthBg = healthBg,
        distance = distance, tracer = tracer,
    }
    hideAll(entry)
    espCache[player] = entry
end

local function removeESP(player)
    local e = espCache[player]
    if not e then return end
    for _, obj in pairs(e) do
        if obj.Remove then obj:Remove() end
    end
    espCache[player] = nil
end

local function updateESP()
    local cam = Workspace.CurrentCamera
    if not cam then return end

    for player, e in pairs(espCache) do
        local char = getCharacter(player)
        local hum = getHumanoid(player)
        local head = char and char:FindFirstChild("Head")
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))

        if not (Config.ESP.Enabled and char and hum and head and root
                and hum.Health > 0 and isEnemy(player, Config.ESP.TeamCheck)) then
            hideAll(e)
            continue
        end

        local headScreen = worldToScreen(head.Position)
        local rootScreen = worldToScreen(root.Position)
        local dist = (cam.CFrame.Position - head.Position).Magnitude

        if not headScreen or not rootScreen or dist > Config.ESP.MaxDistance then
            hideAll(e)
            continue
        end

        local height = math.abs(rootScreen.Y - headScreen.Y) * 1.15
        local width  = height * 0.55
        local topLeft = Vector2.new(headScreen.X - width / 2, headScreen.Y - height * 0.15)
        local color = isEnemy(player, false) and Config.ESP.EnemyColor or Config.ESP.Color

        e.box.Visible = Config.ESP.Box
        e.box.Color = color
        e.box.Size = Vector2.new(width, height)
        e.box.Position = topLeft

        e.name.Visible = Config.ESP.Name
        e.name.Text = player.Name
        e.name.Color = color
        e.name.Position = Vector2.new(headScreen.X, topLeft.Y - 16)

        local hpPct = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
        e.healthBg.Visible = Config.ESP.Health
        e.healthBg.Color = Color3.fromRGB(20, 20, 20)
        e.healthBg.Size = Vector2.new(3, height)
        e.healthBg.Position = Vector2.new(topLeft.X - 6, topLeft.Y)

        e.healthBar.Visible = Config.ESP.Health
        e.healthBar.Color = Color3.fromRGB(0, 220, 90):Lerp(Color3.fromRGB(255, 40, 40), 1 - hpPct)
        e.healthBar.Size = Vector2.new(3, height * hpPct)
        e.healthBar.Position = Vector2.new(topLeft.X - 6, topLeft.Y + height * (1 - hpPct))

        e.distance.Visible = Config.ESP.Distance
        e.distance.Text = string.format("[%d]", math.floor(dist))
        e.distance.Color = color
        e.distance.Position = Vector2.new(headScreen.X, topLeft.Y + height + 4)

        e.tracer.Visible = Config.ESP.Tracer
        e.tracer.Color = color
        e.tracer.From = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y)
        e.tracer.To = Vector2.new(rootScreen.X, rootScreen.Y)
    end
end

for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LocalPlayer then createESP(p) end
end
Players.PlayerAdded:Connect(function(p)
    if p ~= LocalPlayer then createESP(p) end
end)
Players.PlayerRemoving:Connect(removeESP)

-- ===================== targeting =====================

local function getClosestTarget(fov, part, teamCheck, visible)
    local cam = Workspace.CurrentCamera
    if not cam then return nil end

    local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
    local best, bestDist = nil, fov

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and isEnemy(p, teamCheck) then
            local char = getCharacter(p)
            local targetPart = char and char:FindFirstChild(part)
            if targetPart then
                local screen = worldToScreen(targetPart.Position)
                local worldDist = (cam.CFrame.Position - targetPart.Position).Magnitude
                if screen and worldDist <= Config.Aim.MaxDistance then
                    local d = (screen - center).Magnitude
                    if d < bestDist and (not visible or hasLineOfSight(p)) then
                        best, bestDist = p, d
                    end
                end
            end
        end
    end
    return best
end

-- ===================== aimbot =====================

local aiming = false

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == Config.Aim.Key then aiming = true end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Config.Aim.Key then aiming = false end
end)

local function aimStep()
    if not Config.Aim.Enabled or not aiming then return end

    local cam = Workspace.CurrentCamera
    if not cam then return end

    local target = getClosestTarget(Config.Aim.FOV, Config.Aim.Part,
                                    Config.Aim.TeamCheck, Config.Aim.Visible)
    if not target then return end

    local char = getCharacter(target)
    local part = char and char:FindFirstChild(Config.Aim.Part)
    if not part then return end

    local goal = part.Position
    if Config.Aim.Prediction then
        local ping = (LocalPlayer:GetNetworkPing() or 0.05)
        goal = goal + part.AssemblyLinearVelocity * ping * 0.5
    end

    local currentCF = cam.CFrame
    local targetCF = CFrame.lookAt(currentCF.Position, goal)
    local alpha = 1 - math.clamp(Config.Aim.Smooth, 0, 0.99)
    cam.CFrame = currentCF:Lerp(targetCF, alpha)
end

-- ===================== silent (camera snap on click) =====================

local function silentStep()
    if not Config.Silent.Enabled then return end
    if not UserInputService:IsMouseButtonPressed(Config.Silent.Key) then return end

    local cam = Workspace.CurrentCamera
    if not cam then return end

    local target = getClosestTarget(Config.Silent.FOV, Config.Silent.Part,
                                    Config.Silent.TeamCheck, Config.Silent.Visible)
    if not target then return end

    local char = getCharacter(target)
    local part = char and char:FindFirstChild(Config.Silent.Part)
    if not part then return end

    local dir = (part.Position - cam.CFrame.Position).Unit
    cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + dir)
end

-- ===================== loop =====================

RunService.RenderStepped:Connect(function()
    if Config.ESP.Enabled and hasDrawing then updateESP() end
    aimStep()
    silentStep()
end)

-- ===================== GUI =====================

local gui = Instance.new("ScreenGui")
gui.Name = "ShooterGUI"
gui.ResetOnSpawn = false
gui.Parent = game:GetService("CoreGui")

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 260, 0, 340)
frame.Position = UDim2.new(0, 20, 0, 100)
frame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 30)
title.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
title.BorderSizePixel = 0
title.Text = "  SHOOTER BASE"
title.TextColor3 = Color3.fromRGB(0, 255, 140)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Parent = frame

local function addToggle(label, get, set, y)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, 28)
    btn.Position = UDim2.new(0, 10, 0, y)
    btn.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
    btn.BorderSizePixel = 0
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 13
    btn.TextColor3 = get() and Color3.fromRGB(0, 255, 140) or Color3.fromRGB(200, 200, 210)
    btn.Text = string.format("  %s: %s", label, get() and "ON" or "OFF")
    btn.Parent = frame
    btn.MouseButton1Click:Connect(function()
        set(not get())
        btn.Text = string.format("  %s: %s", label, get() and "ON" or "OFF")
        btn.TextColor3 = get() and Color3.fromRGB(0, 255, 140) or Color3.fromRGB(200, 200, 210)
    end)
    return btn
end

addToggle("ESP",       function() return Config.ESP.Enabled end,      function(v) Config.ESP.Enabled = v end,      40)
addToggle("Box",       function() return Config.ESP.Box end,          function(v) Config.ESP.Box = v end,          72)
addToggle("Name",      function() return Config.ESP.Name end,         function(v) Config.ESP.Name = v end,         104)
addToggle("Health",    function() return Config.ESP.Health end,       function(v) Config.ESP.Health = v end,       136)
addToggle("Distance",  function() return Config.ESP.Distance end,     function(v) Config.ESP.Distance = v end,     168)
addToggle("Tracer",    function() return Config.ESP.Tracer end,       function(v) Config.ESP.Tracer = v end,       200)
addToggle("Aimbot RMB",function() return Config.Aim.Enabled end,      function(v) Config.Aim.Enabled = v end,      232)
addToggle("Silent LMB",function() return Config.Silent.Enabled end,   function(v) Config.Silent.Enabled = v end,   264)
addToggle("Team Check",function() return Config.Aim.TeamCheck end,    function(v)
    Config.Aim.TeamCheck = v
    Config.Silent.TeamCheck = v
    Config.ESP.TeamCheck = v
end, 296)
addToggle("Visible",   function() return Config.Aim.Visible end,      function(v) Config.Aim.Visible = v end,      328)

print("[shooter_base] loaded - " .. (hasDrawing and "drawing ok" or "no Drawing, ESP off"))
