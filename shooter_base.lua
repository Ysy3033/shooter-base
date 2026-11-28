-- shooter_base v2 - modular base for Roblox shooters
-- visuals: box / name / health / distance / tracer / skeleton
-- aim: fov circle, smoothing, prediction, visibility check
-- gui: tabs, sliders, keybinds, config on disk

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local TweenService     = game:GetService("TweenService")
local LocalPlayer      = Players.LocalPlayer

local Camera = Workspace.CurrentCamera

-- ===================== settings =====================

local S = {
    Visuals = {
        Enabled   = true,
        Box       = true,
        Name      = true,
        Health    = true,
        Distance  = true,
        Tracer    = false,
        Skeleton  = false,
        MaxDist   = 500,
        TeamCheck = true,
        Fill      = false,
    },
    Aim = {
        Enabled    = false,
        Key        = Enum.UserInputType.MouseButton2,
        FOV        = 140,
        Smooth     = 35,
        Part       = "Head",
        Prediction = false,
        Visible    = false,
        TeamCheck  = true,
        ShowFOV    = true,
    },
    MenuKey = Enum.KeyCode.RightShift,
}

local Colors = {
    Enemy  = Color3.fromRGB(255, 74, 74),
    Friend = Color3.fromRGB(74, 255, 150),
    Accent = Color3.fromRGB(0, 255, 150),
    BG     = Color3.fromRGB(16, 16, 20),
    Panel  = Color3.fromRGB(24, 24, 30),
    Row    = Color3.fromRGB(32, 32, 40),
    Text   = Color3.fromRGB(215, 215, 225),
    Dim    = Color3.fromRGB(120, 120, 135),
}

-- ===================== helpers =====================

local function getChar(plr)
    return plr and plr.Character
end

local function getHum(plr)
    local c = getChar(plr)
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function alive(plr)
    local h = getHum(plr)
    return h ~= nil and h.Health > 0
end

local function isEnemy(plr, teamCheck)
    if plr == LocalPlayer then return false end
    if not alive(plr) then return false end
    if not teamCheck then return true end
    if LocalPlayer.Team == nil then return true end
    return plr.Team ~= LocalPlayer.Team
end

-- returns Vector2 screen, number depth. nil when behind camera.
local function project(pos)
    if not Camera then return nil end
    local vp, onScreen = Camera:WorldToViewportPoint(pos)
    if vp.Z <= 0 then return nil end
    return Vector2.new(vp.X, vp.Y), vp.Z, onScreen
end

local function hasLOS(plr)
    if not Camera then return false end
    local c = getChar(plr)
    local head = c and c:FindFirstChild("Head")
    if not head then return false end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character, c }
    local origin = Camera.CFrame.Position
    return Workspace:Raycast(origin, head.Position - origin, params) == nil
end

local function charParts(char)
    return {
        head  = char:FindFirstChild("Head"),
        root  = char:FindFirstChild("HumanoidRootPart"),
        torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"),
        low   = char:FindFirstChild("LowerTorso"),
        lArm  = char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("Left Arm"),
        rArm  = char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Right Arm"),
        lLArm = char:FindFirstChild("LeftLowerArm"),
        rLArm = char:FindFirstChild("RightLowerArm"),
        lLeg  = char:FindFirstChild("LeftUpperLeg") or char:FindFirstChild("Left Leg"),
        rLeg  = char:FindFirstChild("RightUpperLeg") or char:FindFirstChild("Right Leg"),
        lLLeg = char:FindFirstChild("LeftLowerLeg"),
        rLLeg = char:FindFirstChild("RightLowerLeg"),
        lFoot = char:FindFirstChild("LeftFoot"),
        rFoot = char:FindFirstChild("RightFoot"),
        lHand = char:FindFirstChild("LeftHand"),
        rHand = char:FindFirstChild("RightHand"),
    }
end

local BONES = {
    { "head", "torso" }, { "torso", "low" },
    { "torso", "lArm" }, { "torso", "rArm" },
    { "lArm", "lLArm" }, { "rArm", "rLArm" },
    { "lLArm", "lHand" }, { "rLArm", "rHand" },
    { "low", "lLeg" }, { "low", "rLeg" },
    { "lLeg", "lLLeg" }, { "rLeg", "rLLeg" },
    { "lLLeg", "lFoot" }, { "rLLeg", "rFoot" },
    { "torso", "lLeg" }, { "torso", "rLeg" },
}

-- ===================== drawing backend =====================

local hasDrawing = (typeof(Drawing) == "table" and Drawing.new ~= nil)

local function newObj(kind, props)
    if not hasDrawing then return nil end
    local ok, obj = pcall(Drawing.new, kind)
    if not ok or not obj then return nil end
    if props then
        for k, v in pairs(props) do
            pcall(function() obj[k] = v end)
        end
    end
    return obj
end

local function killObj(obj)
    if obj then pcall(function() obj:Remove() end) end
end

local function hideObj(obj)
    if obj then pcall(function() obj.Visible = false end) end
end

-- ===================== esp =====================

local esp = {}

local function buildESP()
    return {
        box      = newObj("Square", { Thickness = 1, Filled = false }),
        fill     = newObj("Square", { Thickness = 0, Filled = true }),
        name     = newObj("Text", { Size = 13, Center = true, Outline = true }),
        dist     = newObj("Text", { Size = 11, Center = true, Outline = true }),
        hpBg     = newObj("Square", { Thickness = 0, Filled = true }),
        hpFg     = newObj("Square", { Thickness = 0, Filled = true }),
        tracer   = newObj("Line", { Thickness = 1 }),
        bones    = {},
    }
end

local function destroyESP(e)
    killObj(e.box)
    killObj(e.fill)
    killObj(e.name)
    killObj(e.dist)
    killObj(e.hpBg)
    killObj(e.hpFg)
    killObj(e.tracer)
    for _, l in ipairs(e.bones) do killObj(l) end
end

local function hideESP(e)
    hideObj(e.box)
    hideObj(e.fill)
    hideObj(e.name)
    hideObj(e.dist)
    hideObj(e.hpBg)
    hideObj(e.hpFg)
    hideObj(e.tracer)
    for _, l in ipairs(e.bones) do hideObj(l) end
end

local function ensureESP(plr)
    if not esp[plr] then esp[plr] = buildESP() end
    return esp[plr]
end

local function dropESP(plr)
    if esp[plr] then
        destroyESP(esp[plr])
        esp[plr] = nil
    end
end

local function drawSkeleton(e, parts, color)
    for i, pair in ipairs(BONES) do
        if not e.bones[i] then
            e.bones[i] = newObj("Line", { Thickness = 1 })
        end
        local line = e.bones[i]
        if line then
            local a, b = parts[pair[1]], parts[pair[2]]
            local sa, sb = a and project(a.Position), b and project(b.Position)
            if sa and sb then
                line.Visible = true
                line.Color = color
                line.From = sa
                line.To = sb
            else
                line.Visible = false
            end
        end
    end
end

local function updateESP()
    if not hasDrawing or not Camera then return end

    for plr, e in pairs(esp) do
        local char = getChar(plr)
        local hum  = getHum(plr)
        local parts = char and charParts(char)

        local ok = S.Visuals.Enabled and char and hum and hum.Health > 0
            and parts.head and parts.root
            and isEnemy(plr, S.Visuals.TeamCheck)

        if not ok then
            hideESP(e)
        else
            local headS = project(parts.head.Position)
            local rootS = project(parts.root.Position)
            local dist  = (Camera.CFrame.Position - parts.head.Position).Magnitude

            if not headS or not rootS or dist > S.Visuals.MaxDist then
                hideESP(e)
            else
                local rawH = math.abs(rootS.Y - headS.Y)
                local boxH = rawH * 1.32
                local boxW = boxH * 0.46
                local top  = math.min(headS.Y, rootS.Y) - rawH * 0.12
                local left = headS.X - boxW / 2

                local color = isEnemy(plr, true) and Colors.Enemy or Colors.Friend

                e.box.Visible = S.Visuals.Box
                e.box.Color   = color
                e.box.Position = Vector2.new(left, top)
                e.box.Size     = Vector2.new(boxW, boxH)

                if e.fill then
                    e.fill.Visible = S.Visuals.Fill and S.Visuals.Box
                    e.fill.Color   = color
                    e.fill.Position = Vector2.new(left, top)
                    e.fill.Size     = Vector2.new(boxW, boxH)
                    e.fill.Transparency = 0.85
                end

                e.name.Visible  = S.Visuals.Name
                e.name.Text     = plr.Name
                e.name.Color    = color
                e.name.Position = Vector2.new(headS.X, top - 15)

                e.dist.Visible  = S.Visuals.Distance
                e.dist.Text     = string.format("%d studs", math.floor(dist))
                e.dist.Color    = Colors.Text
                e.dist.Position = Vector2.new(headS.X, top + boxH + 3)

                local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                local barH = boxH * pct
                e.hpBg.Visible  = S.Visuals.Health
                e.hpBg.Color    = Color3.fromRGB(12, 12, 12)
                e.hpBg.Position = Vector2.new(left - 5, top)
                e.hpBg.Size     = Vector2.new(3, boxH)
                e.hpFg.Visible  = S.Visuals.Health
                e.hpFg.Color    = Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(90, 255, 120), pct)
                e.hpFg.Position = Vector2.new(left - 5, top + boxH - barH)
                e.hpFg.Size     = Vector2.new(3, barH)

                e.tracer.Visible = S.Visuals.Tracer
                e.tracer.Color   = color
                e.tracer.From    = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
                e.tracer.To      = Vector2.new(rootS.X, rootS.Y)

                if S.Visuals.Skeleton then
                    drawSkeleton(e, parts, color)
                else
                    for _, l in ipairs(e.bones) do hideObj(l) end
                end
            end
        end
    end
end

-- ===================== aim =====================

local fovCircle = newObj("Circle", {
    Thickness = 1,
    Filled = false,
    NumSides = 64,
    Color = Colors.Accent,
})

local aiming = false

local function targetPoint(char, mode)
    local parts = charParts(char)
    if mode == "Head" then
        return parts.head
    elseif mode == "Torso" then
        return parts.torso
    end
    local best, bestD
    local camPos = Camera.CFrame.Position
    for _, p in pairs(parts) do
        if p then
            local d = (p.Position - camPos).Magnitude
            if not bestD or d < bestD then best, bestD = p, d end
        end
    end
    return best
end

local function getTarget()
    if not Camera then return nil end
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local best, bestPart, bestD = nil, nil, S.Aim.FOV

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isEnemy(plr, S.Aim.TeamCheck) then
            local char = getChar(plr)
            local part = char and targetPoint(char, S.Aim.Part)
            if part then
                local sp = project(part.Position)
                local wd = (Camera.CFrame.Position - part.Position).Magnitude
                if sp and wd <= S.Visuals.MaxDist then
                    local d = (sp - center).Magnitude
                    if d < bestD and (not S.Aim.Visible or hasLOS(plr)) then
                        best, bestPart, bestD = plr, part, d
                    end
                end
            end
        end
    end
    return best, bestPart
end

local function aimStep()
    if not S.Aim.Enabled or not aiming or not Camera then return end
    local _, part = getTarget()
    if not part then return end

    local goal = part.Position
    if S.Aim.Prediction then
        local ping = 0.05
        pcall(function() ping = LocalPlayer:GetNetworkPing() end)
        goal = goal + (part.AssemblyLinearVelocity or Vector3.zero) * ping * 0.6
    end

    local camPos = Camera.CFrame.Position
    local curDir = Camera.CFrame.LookVector
    local wantDir = (goal - camPos).Unit
    local dot = math.clamp(curDir:Dot(wantDir), -1, 1)
    local angle = math.acos(dot)
    if angle < 0.0005 then return end

    local axis = curDir:Cross(wantDir)
    if axis.Magnitude < 1e-5 then return end
    axis = axis.Unit

    local factor = 1 - math.clamp(S.Aim.Smooth / 100, 0, 0.95)
    Camera.CFrame = Camera.CFrame * CFrame.fromAxisAngle(axis, angle * factor)
end

local function drawFOV()
    if not fovCircle or not Camera then return end
    local show = S.Aim.Enabled and S.Aim.ShowFOV
    fovCircle.Visible = show
    if show then
        fovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        fovCircle.Radius = S.Aim.FOV
    end
end

-- ===================== gui =====================

local function corner(obj, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = obj
end

local function stroke(obj, color, t)
    local s = Instance.new("UIStroke")
    s.Color = color or Color3.fromRGB(45, 45, 55)
    s.Thickness = t or 1
    s.Parent = obj
end

local guiRoot = Instance.new("ScreenGui")
guiRoot.Name = "shooter_base"
guiRoot.ResetOnSpawn = false
guiRoot.IgnoreGuiInset = true
guiRoot.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
guiRoot.DisplayOrder = 999
local okGui = pcall(function()
    guiRoot.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not okGui then guiRoot.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(290, 430)
main.Position = UDim2.fromOffset(60, 120)
main.BackgroundColor3 = Colors.BG
main.BorderSizePixel = 0
main.Active = true
main.Parent = guiRoot
corner(main, 8)
stroke(main, Color3.fromRGB(45, 45, 55), 1)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Colors.Panel
header.BorderSizePixel = 0
header.Parent = main
corner(header, 8)

local headerFix = Instance.new("Frame")
headerFix.Size = UDim2.new(1, 0, 0, 10)
headerFix.Position = UDim2.new(0, 0, 1, -10)
headerFix.BackgroundColor3 = Colors.Panel
headerFix.BorderSizePixel = 0
headerFix.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -40, 1, 0)
title.Position = UDim2.fromOffset(12, 0)
title.BackgroundTransparency = 1
title.Text = "shooter_base"
title.TextColor3 = Colors.Accent
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.Parent = header

local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(0, 90, 1, 0)
hint.Position = UDim2.new(1, -100, 0, 0)
hint.BackgroundTransparency = 1
hint.Text = "RightShift"
hint.TextColor3 = Colors.Dim
hint.TextXAlignment = Enum.TextXAlignment.Right
hint.Font = Enum.Font.Gotham
hint.TextSize = 10
hint.Parent = header

-- drag
local dragging, dragStart, startPos
header.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = i.Position
        startPos = main.Position
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
        local d = i.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y
        )
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)

-- tabs
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 28)
tabBar.Position = UDim2.fromOffset(8, 42)
tabBar.BackgroundColor3 = Colors.Panel
tabBar.BorderSizePixel = 0
tabBar.Parent = main
corner(tabBar, 5)

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Parent = tabBar

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -16, 1, -86)
content.Position = UDim2.fromOffset(8, 76)
content.BackgroundTransparency = 1
content.Parent = main

local pages = {}
local tabButtons = {}

local function makePage(name)
    local sc = Instance.new("ScrollingFrame")
    sc.Size = UDim2.fromScale(1, 1)
    sc.BackgroundTransparency = 1
    sc.BorderSizePixel = 0
    sc.ScrollBarThickness = 2
    sc.ScrollBarImageColor3 = Colors.Accent
    sc.CanvasSize = UDim2.new()
    sc.AutomaticCanvasSize = Enum.AutomaticSize.Y
    sc.Visible = false
    sc.Parent = content

    local lay = Instance.new("UIListLayout")
    lay.Padding = UDim.new(0, 4)
    lay.SortOrder = Enum.SortOrder.LayoutOrder
    lay.Parent = sc

    local pad = Instance.new("UIPadding")
    pad.PaddingRight = UDim.new(0, 4)
    pad.Parent = sc

    pages[name] = sc
    return sc
end

local function selectTab(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabButtons) do
        b.BackgroundColor3 = (n == name) and Colors.Row or Colors.Panel
        b.TextColor3 = (n == name) and Colors.Accent or Colors.Dim
    end
end

local function makeTab(name)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1 / 3, 0, 1, 0)
    b.BackgroundColor3 = Colors.Panel
    b.BorderSizePixel = 0
    b.Text = name
    b.TextColor3 = Colors.Dim
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 11
    b.AutoButtonColor = false
    b.Parent = tabBar
    corner(b, 5)
    b.MouseButton1Click:Connect(function() selectTab(name) end)
    tabButtons[name] = b
    makePage(name)
end

local function row(parent, h)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 0, h or 30)
    f.BackgroundColor3 = Colors.Row
    f.BorderSizePixel = 0
    f.Parent = parent
    corner(f, 5)
    return f
end

local function makeToggle(parent, label, get, set)
    local r = row(parent, 30)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -56, 1, 0)
    lbl.Position = UDim2.fromOffset(10, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Colors.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.Parent = r

    local sw = Instance.new("Frame")
    sw.Size = UDim2.fromOffset(34, 16)
    sw.Position = UDim2.new(1, -44, 0.5, -8)
    sw.BackgroundColor3 = get() and Colors.Accent or Color3.fromRGB(55, 55, 65)
    sw.BorderSizePixel = 0
    sw.Parent = r
    corner(sw, 8)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = get() and UDim2.new(1, -14, 0.5, -6) or UDim2.fromOffset(2, 2)
    knob.BackgroundColor3 = Color3.fromRGB(240, 240, 245)
    knob.BorderSizePixel = 0
    knob.Parent = sw
    corner(knob, 6)

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.fromScale(1, 1)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = r

    btn.MouseButton1Click:Connect(function()
        set(not get())
        local on = get()
        sw.BackgroundColor3 = on and Colors.Accent or Color3.fromRGB(55, 55, 65)
        TweenService:Create(knob, TweenInfo.new(0.12), {
            Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.fromOffset(2, 2)
        }):Play()
    end)
    return r
end

local function makeSlider(parent, label, min, max, get, set)
    local r = row(parent, 42)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -20, 0, 18)
    lbl.Position = UDim2.fromOffset(10, 3)
    lbl.BackgroundTransparency = 1
    lbl.Text = label .. ": " .. tostring(math.floor(get()))
    lbl.TextColor3 = Colors.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 11
    lbl.Parent = r

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 5)
    track.Position = UDim2.fromOffset(10, 26)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    track.BorderSizePixel = 0
    track.Parent = r
    corner(track, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.fromScale((get() - min) / (max - min), 1)
    fill.BackgroundColor3 = Colors.Accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    corner(fill, 3)

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 0, 1, 12)
    hit.Position = UDim2.fromOffset(0, -6)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.Parent = track

    local function apply(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local v = min + (max - min) * rel
        set(math.floor(v))
        fill.Size = UDim2.fromScale(rel, 1)
        lbl.Text = label .. ": " .. tostring(math.floor(v))
    end

    local holding = false
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            holding = true
            apply(i.Position.X)
        end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if holding and i.UserInputType == Enum.UserInputType.MouseMovement then
            apply(i.Position.X)
        end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then holding = false end
    end)
    return r
end

makeTab("Visuals")
makeTab("Aim")
makeTab("Config")

local V, A = pages.Visuals, pages.Aim

makeToggle(V, "Enable ESP",    function() return S.Visuals.Enabled end,   function(v) S.Visuals.Enabled = v end)
makeToggle(V, "Box",           function() return S.Visuals.Box end,       function(v) S.Visuals.Box = v end)
makeToggle(V, "Box Fill",      function() return S.Visuals.Fill end,      function(v) S.Visuals.Fill = v end)
makeToggle(V, "Name",          function() return S.Visuals.Name end,      function(v) S.Visuals.Name = v end)
makeToggle(V, "Health Bar",    function() return S.Visuals.Health end,    function(v) S.Visuals.Health = v end)
makeToggle(V, "Distance",      function() return S.Visuals.Distance end,  function(v) S.Visuals.Distance = v end)
makeToggle(V, "Tracer",        function() return S.Visuals.Tracer end,    function(v) S.Visuals.Tracer = v end)
makeToggle(V, "Skeleton",      function() return S.Visuals.Skeleton end,  function(v) S.Visuals.Skeleton = v end)
makeToggle(V, "Team Check",    function() return S.Visuals.TeamCheck end, function(v) S.Visuals.TeamCheck = v end)
makeSlider(V, "Max Distance", 50, 2000, function() return S.Visuals.MaxDist end, function(v) S.Visuals.MaxDist = v end)

makeToggle(A, "Enable Aimbot", function() return S.Aim.Enabled end,    function(v) S.Aim.Enabled = v end)
makeToggle(A, "FOV Circle",    function() return S.Aim.ShowFOV end,    function(v) S.Aim.ShowFOV = v end)
makeToggle(A, "Prediction",    function() return S.Aim.Prediction end, function(v) S.Aim.Prediction = v end)
makeToggle(A, "Visible Only",  function() return S.Aim.Visible end,    function(v) S.Aim.Visible = v end)
makeToggle(A, "Team Check",    function() return S.Aim.TeamCheck end,  function(v) S.Aim.TeamCheck = v end)
makeSlider(A, "FOV",          20, 600, function() return S.Aim.FOV end,    function(v) S.Aim.FOV = v end)
makeSlider(A, "Smoothing",    0, 95,   function() return S.Aim.Smooth end, function(v) S.Aim.Smooth = v end)

-- config page
local cfgPage = pages.Config
local saveBtn = Instance.new("TextButton")
saveBtn.Size = UDim2.new(1, 0, 0, 30)
saveBtn.BackgroundColor3 = Colors.Row
saveBtn.BorderSizePixel = 0
saveBtn.Text = "Save config"
saveBtn.TextColor3 = Colors.Text
saveBtn.Font = Enum.Font.Gotham
saveBtn.TextSize = 12
saveBtn.Parent = cfgPage
corner(saveBtn, 5)

local loadBtn = Instance.new("TextButton")
loadBtn.Size = UDim2.new(1, 0, 0, 30)
loadBtn.BackgroundColor3 = Colors.Row
loadBtn.BorderSizePixel = 0
loadBtn.Text = "Load config"
loadBtn.TextColor3 = Colors.Text
loadBtn.Font = Enum.Font.Gotham
loadBtn.TextSize = 12
loadBtn.Parent = cfgPage
corner(loadBtn, 5)

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, 0, 0, 60)
info.BackgroundColor3 = Colors.Row
info.BorderSizePixel = 0
info.Text = "RMB: aim\nRightShift: menu"
info.TextColor3 = Colors.Dim
info.Font = Enum.Font.Gotham
info.TextSize = 11
info.Parent = cfgPage
corner(info, 5)

local CFG_PATH = "shooter_base.json"

local function saveCfg()
    if not writefile then return end
    local ok, enc = pcall(function() return game:GetService("HttpService"):JSONEncode(S) end)
    if ok then pcall(writefile, CFG_PATH, enc) end
end

local function loadCfg()
    if not (isfile and readfile) then return end
    if not isfile(CFG_PATH) then return end
    local ok, data = pcall(readfile, CFG_PATH)
    if not ok or not data then return end
    local ok2, tbl = pcall(function() return game:GetService("HttpService"):JSONDecode(data) end)
    if not ok2 or type(tbl) ~= "table" then return end
    for section, values in pairs(tbl) do
        if type(values) == "table" and S[section] then
            for k, v in pairs(values) do
                if S[section][k] ~= nil then S[section][k] = v end
            end
        end
    end
end

saveBtn.MouseButton1Click:Connect(saveCfg)
loadBtn.MouseButton1Click:Connect(function() loadCfg(); print("[shooter_base] config loaded") end)

selectTab("Visuals")

-- ===================== main loop =====================

for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LocalPlayer then ensureESP(p) end
end
Players.PlayerAdded:Connect(function(p)
    if p ~= LocalPlayer then ensureESP(p) end
end)
Players.PlayerRemoving:Connect(dropESP)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == S.Aim.Key then
        aiming = true
    elseif input.KeyCode == S.MenuKey then
        guiRoot.Enabled = not guiRoot.Enabled
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == S.Aim.Key then aiming = false end
end)

RunService.RenderStepped:Connect(function()
    Camera = Workspace.CurrentCamera
    updateESP()
    drawFOV()
    aimStep()
end)

print("[shooter_base] v2 loaded - " .. (hasDrawing and "drawing ok" or "NO DRAWING API, esp disabled"))
