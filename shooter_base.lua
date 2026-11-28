-- YSY v7 - roblox shooter base
-- aim: Hold / Toggle / Always, key cycle, part cycle, camera + mouse fallback
-- esp: full box or corner brackets, head dot, health text, los filter, tracer origin
-- panel: animated, gradient header, hover states, sliding pages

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
        Enabled        = true,
        Box            = true,
        Style          = "Full",     -- Full | Corners
        Fill           = false,
        Name           = true,
        Health         = true,
        HealthText     = false,
        Distance       = true,
        Meters         = false,
        HeadDot        = false,
        Tracer         = false,
        TracerCenter   = false,
        Skeleton       = false,
        VisibleOnly    = false,
        MaxDist        = 500,
        HideTeammates  = false,
    },
    Aim = {
        Enabled     = false,
        Mode        = "Always",      -- Hold | Toggle | Always
        KeyName     = "RMB",         -- RMB | E | Q | F | C
        FOV         = 200,
        Smooth      = 30,
        Part        = "Head",        -- Head | Torso | Nearest
        Prediction  = false,
        IgnoreMates = true,
        ShowFOV     = true,
        Engine      = "Camera",      -- Camera | Mouse
    },
    MenuKey = Enum.KeyCode.RightShift,
}

local Colors = {
    Enemy   = Color3.fromRGB(255, 74, 74),
    Friend  = Color3.fromRGB(74, 255, 150),
    Accent  = Color3.fromRGB(168, 85, 247),
    Accent2 = Color3.fromRGB(232, 121, 249),
    Accent3 = Color3.fromRGB(124, 58, 237),
    BG      = Color3.fromRGB(14, 11, 21),
    Panel   = Color3.fromRGB(23, 18, 33),
    Row     = Color3.fromRGB(33, 26, 47),
    RowHot  = Color3.fromRGB(46, 36, 64),
    Text    = Color3.fromRGB(224, 218, 236),
    Dim     = Color3.fromRGB(132, 122, 152),
    Line    = Color3.fromRGB(62, 48, 88),
}

local KEYS = {
    RMB = Enum.UserInputType.MouseButton2,
    E   = Enum.KeyCode.E,
    Q   = Enum.KeyCode.Q,
    F   = Enum.KeyCode.F,
    C   = Enum.KeyCode.C,
}

local KEY_ORDER = { "RMB", "E", "Q", "F", "C" }
local MODE_ORDER = { "Hold", "Toggle", "Always" }
local PART_ORDER = { "Head", "Torso", "Nearest" }
local STYLE_ORDER = { "Full", "Corners" }

-- ===================== helpers =====================

local function getChar(plr) return plr and plr.Character end

local function getHum(plr)
    local c = getChar(plr)
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function alive(plr)
    local h = getHum(plr)
    return h ~= nil and h.Health > 0
end

local function sameTeam(plr)
    if LocalPlayer.Team == nil then return false end
    return plr.Team == LocalPlayer.Team
end

local function project(pos)
    if not Camera then return nil end
    local vp = Camera:WorldToViewportPoint(pos)
    if vp.Z <= 0 then return nil end
    return Vector2.new(vp.X, vp.Y), vp.Z
end

local function hasLOS(char)
    if not Camera then return true end
    local head = char:FindFirstChild("Head")
    if not head then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character, char }
    return Workspace:Raycast(Camera.CFrame.Position, head.Position - Camera.CFrame.Position, params) == nil
end

local function charParts(char)
    return {
        head  = char:FindFirstChild("Head"),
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

local partCache = setmetatable({}, { __mode = "k" })

local function allBodyParts(char)
    local cached = partCache[char]
    if cached then return cached end
    local list = {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") and d.Transparency < 1 then
            list[#list + 1] = d
            if #list >= 40 then break end
        end
    end
    partCache[char] = list
    return list
end

local function screenBounds(char)
    local parts = charParts(char)
    local list = {}
    for _, p in pairs(parts) do
        if p then list[#list + 1] = p end
    end
    if #list < 2 then list = allBodyParts(char) end

    local minX, minY, maxX, maxY, any
    for _, p in ipairs(list) do
        local sp = project(p.Position)
        if sp then
            any = true
            if not minX or sp.X < minX then minX = sp.X end
            if not maxX or sp.X > maxX then maxX = sp.X end
            if not minY or sp.Y < minY then minY = sp.Y end
            if not maxY or sp.Y > maxY then maxY = sp.Y end
        end
    end
    if not any then return nil end
    return minX, minY, maxX, maxY, list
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
local hasMouseRel = (typeof(mousemoverel) == "function")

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

local function killObj(o) if o then pcall(function() o:Remove() end) end end
local function hideObj(o) if o then pcall(function() o.Visible = false end) end end

-- ===================== esp =====================

local esp = {}
local stats = { players = 0, drawn = 0, errors = 0, mode = "Camera", angle = 0 }

local CORNER_SIGNS = {
    { 0, 0, 1, 0 }, { 0, 0, 0, 1 },
    { 1, 0, -1, 0 }, { 1, 0, 0, 1 },
    { 0, 1, 1, 0 }, { 0, 1, 0, -1 },
    { 1, 1, -1, 0 }, { 1, 1, 0, -1 },
}

local function buildESP()
    return {
        box     = newObj("Square", { Thickness = 1, Filled = false }),
        fill    = newObj("Square", { Thickness = 0, Filled = true }),
        name    = newObj("Text", { Size = 13, Center = true, Outline = true }),
        dist    = newObj("Text", { Size = 11, Center = true, Outline = true }),
        hpText  = newObj("Text", { Size = 10, Center = true, Outline = true }),
        hpBg    = newObj("Square", { Thickness = 0, Filled = true }),
        hpFg    = newObj("Square", { Thickness = 0, Filled = true }),
        headDot = newObj("Circle", { Thickness = 1, Filled = true, NumSides = 24 }),
        tracer  = newObj("Line", { Thickness = 1 }),
        corners = {},
        bones   = {},
    }
end

local function destroyESP(e)
    killObj(e.box); killObj(e.fill); killObj(e.name)
    killObj(e.dist); killObj(e.hpText); killObj(e.hpBg); killObj(e.hpFg)
    killObj(e.headDot); killObj(e.tracer)
    for _, l in ipairs(e.corners) do killObj(l) end
    for _, l in ipairs(e.bones) do killObj(l) end
end

local function hideESP(e)
    hideObj(e.box); hideObj(e.fill); hideObj(e.name)
    hideObj(e.dist); hideObj(e.hpText); hideObj(e.hpBg); hideObj(e.hpFg)
    hideObj(e.headDot); hideObj(e.tracer)
    for _, l in ipairs(e.corners) do hideObj(l) end
    for _, l in ipairs(e.bones) do hideObj(l) end
end

local function ensureESP(plr)
    local e = esp[plr]
    if not e then
        e = buildESP()
        esp[plr] = e
        return e
    end
    if hasDrawing then
        if not e.box     then e.box     = newObj("Square", { Thickness = 1, Filled = false }) end
        if not e.fill    then e.fill    = newObj("Square", { Thickness = 0, Filled = true }) end
        if not e.name    then e.name    = newObj("Text", { Size = 13, Center = true, Outline = true }) end
        if not e.dist    then e.dist    = newObj("Text", { Size = 11, Center = true, Outline = true }) end
        if not e.hpText  then e.hpText  = newObj("Text", { Size = 10, Center = true, Outline = true }) end
        if not e.hpBg    then e.hpBg    = newObj("Square", { Thickness = 0, Filled = true }) end
        if not e.hpFg    then e.hpFg    = newObj("Square", { Thickness = 0, Filled = true }) end
        if not e.headDot then e.headDot = newObj("Circle", { Thickness = 1, Filled = true, NumSides = 24 }) end
        if not e.tracer  then e.tracer  = newObj("Line", { Thickness = 1 }) end
    end
    return e
end

local function dropESP(plr)
    if esp[plr] then
        destroyESP(esp[plr])
        esp[plr] = nil
    end
end

local function drawCorners(e, left, top, w, h, color)
    local len = math.min(w, h) * 0.22
    for i, s in ipairs(CORNER_SIGNS) do
        if not e.corners[i] then
            e.corners[i] = newObj("Line", { Thickness = 1 })
        end
        local line = e.corners[i]
        if line then
            local ox = s[1] * w
            local oy = s[2] * h
            local fx = left + ox
            local fy = top + oy
            line.Visible = true
            line.Color = color
            line.From = Vector2.new(fx, fy)
            line.To = Vector2.new(fx + s[3] * len, fy + s[4] * len)
        end
    end
end

local function hideCorners(e)
    for _, l in ipairs(e.corners) do hideObj(l) end
end

local function drawSkeleton(e, parts, color)
    for i, pair in ipairs(BONES) do
        if not e.bones[i] then
            e.bones[i] = newObj("Line", { Thickness = 1 })
        end
        local line = e.bones[i]
        if line then
            local a, b = parts[pair[1]], parts[pair[2]]
            local sa = a and project(a.Position)
            local sb = b and project(b.Position)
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

local function drawOne(plr, e)
    local char = getChar(plr)
    local hum  = getHum(plr)

    if not (char and hum and hum.Health > 0) then
        hideESP(e)
        return
    end

    local isMate = sameTeam(plr)
    if isMate and S.Visuals.HideTeammates then
        hideESP(e)
        return
    end

    local minX, minY, maxX, maxY = screenBounds(char)
    if not minX then
        hideESP(e)
        return
    end

    local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
    local centerPos = root and root.Position or char:GetPivot().Position
    local dist = (Camera.CFrame.Position - centerPos).Magnitude
    if dist > S.Visuals.MaxDist then
        hideESP(e)
        return
    end

    if S.Visuals.VisibleOnly and not hasLOS(char) then
        hideESP(e)
        return
    end

    local padX = (maxX - minX) * 0.06
    local padY = (maxY - minY) * 0.04
    local left = minX - padX
    local right = maxX + padX
    local top = minY - padY
    local bottom = maxY + padY
    local w = math.max(right - left, 6)
    local h = math.max(bottom - top, 10)

    local color = isMate and Colors.Friend or Colors.Enemy
    stats.drawn = stats.drawn + 1

    local useCorners = (S.Visuals.Style == "Corners")

    if e.box then
        e.box.Visible = S.Visuals.Box and not useCorners
        e.box.Color = color
        e.box.Position = Vector2.new(left, top)
        e.box.Size = Vector2.new(w, h)
    end

    if S.Visuals.Box and useCorners then
        drawCorners(e, left, top, w, h, color)
    else
        hideCorners(e)
    end

    if e.fill then
        e.fill.Visible = S.Visuals.Fill and S.Visuals.Box and not useCorners
        e.fill.Color = color
        e.fill.Position = Vector2.new(left, top)
        e.fill.Size = Vector2.new(w, h)
        e.fill.Transparency = 0.85
    end

    if e.name then
        e.name.Visible = S.Visuals.Name
        e.name.Text = plr.DisplayName ~= "" and plr.DisplayName or plr.Name
        e.name.Color = color
        e.name.Position = Vector2.new(left + w / 2, top - 15)
    end

    if e.dist then
        e.dist.Visible = S.Visuals.Distance
        if S.Visuals.Meters then
            e.dist.Text = string.format("%d m", math.floor(dist * 0.28))
        else
            e.dist.Text = string.format("%d studs", math.floor(dist))
        end
        e.dist.Color = Colors.Text
        e.dist.Position = Vector2.new(left + w / 2, bottom + 3)
    end

    local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)

    if e.hpBg and e.hpFg then
        local barH = h * pct
        e.hpBg.Visible = S.Visuals.Health
        e.hpBg.Color = Color3.fromRGB(12, 12, 12)
        e.hpBg.Position = Vector2.new(left - 5, top)
        e.hpBg.Size = Vector2.new(3, h)
        e.hpFg.Visible = S.Visuals.Health
        e.hpFg.Color = Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(90, 255, 120), pct)
        e.hpFg.Position = Vector2.new(left - 5, top + h - barH)
        e.hpFg.Size = Vector2.new(3, barH)
    end

    if e.hpText then
        e.hpText.Visible = S.Visuals.HealthText
        e.hpText.Text = tostring(math.floor(hum.Health))
        e.hpText.Color = Color3.fromRGB(255, 255, 255):Lerp(Color3.fromRGB(255, 60, 60), 1 - pct)
        e.hpText.Position = Vector2.new(left - 14, top + h / 2)
    end

    if e.headDot then
        local hp = char:FindFirstChild("Head")
        local sp = hp and project(hp.Position)
        e.headDot.Visible = S.Visuals.HeadDot and sp ~= nil
        if sp then
            e.headDot.Color = color
            e.headDot.Position = sp
            e.headDot.Radius = math.clamp(h * 0.05, 2, 6)
        end
    end

    if e.tracer then
        e.tracer.Visible = S.Visuals.Tracer
        e.tracer.Color = color
        if S.Visuals.TracerCenter then
            e.tracer.From = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        else
            e.tracer.From = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
        end
        e.tracer.To = Vector2.new(left + w / 2, bottom)
    end

    if S.Visuals.Skeleton then
        drawSkeleton(e, charParts(char), color)
    else
        for _, l in ipairs(e.bones) do hideObj(l) end
    end
end

local function updateESP()
    if not hasDrawing or not Camera then return end
    stats.players = 0
    stats.drawn = 0

    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            seen[plr] = true
            stats.players = stats.players + 1
            local e = ensureESP(plr)
            if not pcall(drawOne, plr, e) then
                stats.errors = stats.errors + 1
                hideESP(e)
            end
        end
    end

    for plr in pairs(esp) do
        if not seen[plr] then dropESP(plr) end
    end
end

-- ===================== aim =====================

local fovCircle = newObj("Circle", {
    Thickness = 1, Filled = false, NumSides = 64, Color = Colors.Accent,
})

local aimSession = { started = false, t0 = 0, angle0 = 0, checked = false }
local aimToggle = false

local function keyItem()
    return KEYS[S.Aim.KeyName] or Enum.UserInputType.MouseButton2
end

local function keyIsDown()
    local k = keyItem()
    if k.EnumType == Enum.UserInputType then
        return UserInputService:IsMouseButtonPressed(k)
    end
    return UserInputService:IsKeyDown(k)
end

local function aimActive()
    if not S.Aim.Enabled then return false end
    if S.Aim.Mode == "Always" then return true end
    if S.Aim.Mode == "Toggle" then return aimToggle end
    return keyIsDown()
end

local function targetPart(char, mode)
    local parts = charParts(char)
    if mode == "Head" then return parts.head end
    if mode == "Torso" then return parts.torso end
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
        if plr ~= LocalPlayer and alive(plr) then
            if not (S.Aim.IgnoreMates and sameTeam(plr)) then
                local char = getChar(plr)
                local part = char and targetPart(char, S.Aim.Part)
                if part then
                    local sp = project(part.Position)
                    local wd = (Camera.CFrame.Position - part.Position).Magnitude
                    if sp and wd <= S.Visuals.MaxDist then
                        local d = (sp - center).Magnitude
                        if d < bestD then
                            best, bestPart, bestD = plr, part, d
                        end
                    end
                end
            end
        end
    end
    return best, bestPart
end

local function worldAngleTo(goal)
    local camPos = Camera.CFrame.Position
    local wantDir = (goal - camPos).Unit
    local dot = math.clamp(Camera.CFrame.LookVector:Dot(wantDir), -1, 1)
    return math.deg(math.acos(dot))
end

local function smoothFactor()
    return 1 - math.clamp(S.Aim.Smooth / 100, 0, 0.95)
end

local function applyCamera(goal)
    local camPos = Camera.CFrame.Position
    local wantDir = (goal - camPos).Unit
    local targetCF = CFrame.lookAt(camPos, camPos + wantDir)
    Camera.CFrame = Camera.CFrame:Lerp(targetCF, smoothFactor())
end

local function applyMouse(goal)
    if not hasMouseRel then return end
    local sp = project(goal)
    if not sp then return end
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local delta = sp - center
    local gain = smoothFactor() * 0.55
    mousemoverel(delta.X * gain, delta.Y * gain)
end

local function aimStep()
    if not Camera then return end

    if not aimActive() then
        aimSession.started = false
        aimSession.checked = false
        return
    end

    local _, part = getTarget()
    if not part then
        aimSession.started = false
        return
    end

    local goal = part.Position
    if S.Aim.Prediction then
        local ping = 0.05
        pcall(function() ping = LocalPlayer:GetNetworkPing() end)
        goal = goal + (part.AssemblyLinearVelocity or Vector3.zero) * ping * 0.6
    end

    if not aimSession.started then
        aimSession.started = true
        aimSession.t0 = os.clock()
        aimSession.angle0 = worldAngleTo(goal)
        aimSession.checked = false
    end

    if not aimSession.checked and os.clock() - aimSession.t0 > 0.5 then
        aimSession.checked = true
        local now = worldAngleTo(goal)
        if S.Aim.Engine == "Camera" and now > aimSession.angle0 * 0.97 then
            S.Aim.Engine = "Mouse"
            print("[YSY] camera aim not applying, switched to Mouse mode")
        end
    end

    if S.Aim.Engine == "Camera" then
        applyCamera(goal)
    else
        applyMouse(goal)
    end

    stats.mode = S.Aim.Engine
    stats.angle = worldAngleTo(goal)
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

-- ===================== panel =====================

local W, H = 296, 448

local function corner(obj, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = obj
end

local function stroke(obj, color, t)
    local s = Instance.new("UIStroke")
    s.Color = color or Color3.fromRGB(62, 48, 88)
    s.Thickness = t or 1
    s.Parent = obj
    return s
end

local function tween(obj, time, props, style, dir)
    local info = TweenInfo.new(
        time or 0.18,
        style or Enum.EasingStyle.Quint,
        dir or Enum.EasingDirection.Out
    )
    local t = TweenService:Create(obj, info, props)
    t:Play()
    return t
end

local guiRoot = Instance.new("ScreenGui")
guiRoot.Name = "YSY"
guiRoot.ResetOnSpawn = false
guiRoot.IgnoreGuiInset = true
guiRoot.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
guiRoot.DisplayOrder = 999
local okGui = pcall(function()
    guiRoot.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not okGui then guiRoot.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(W, H)
main.Position = UDim2.fromOffset(70, 130)
main.BackgroundColor3 = Colors.BG
main.BorderSizePixel = 0
main.Active = true
main.Parent = guiRoot
corner(main, 10)
local mainStroke = stroke(main, Color3.fromRGB(62, 48, 88), 1)

local scale = Instance.new("UIScale")
scale.Scale = 1
scale.Parent = main

local glow = Instance.new("Frame")
glow.Size = UDim2.new(1, 14, 1, 14)
glow.Position = UDim2.fromOffset(-7, -7)
glow.BackgroundColor3 = Colors.Accent
glow.BackgroundTransparency = 0.9
glow.BorderSizePixel = 0
glow.ZIndex = 0
glow.Parent = main
corner(glow, 14)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 42)
header.BackgroundColor3 = Colors.Panel
header.BorderSizePixel = 0
header.ZIndex = 2
header.ClipsDescendants = true
header.Parent = main
corner(header, 10)

local headerFix = Instance.new("Frame")
headerFix.Size = UDim2.new(1, 0, 0, 12)
headerFix.Position = UDim2.new(0, 0, 1, -12)
headerFix.BackgroundColor3 = Colors.Panel
headerFix.BorderSizePixel = 0
headerFix.ZIndex = 2
headerFix.Parent = header

local headerGrad = Instance.new("UIGradient")
headerGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0.00, Color3.fromRGB(31, 21, 48)),
    ColorSequenceKeypoint.new(0.45, Color3.fromRGB(48, 30, 72)),
    ColorSequenceKeypoint.new(1.00, Color3.fromRGB(27, 18, 42)),
})
headerGrad.Rotation = 15
headerGrad.Parent = header

-- light sweep that crosses the header, purple tint
local shimmer = Instance.new("Frame")
shimmer.Size = UDim2.fromOffset(64, 150)
shimmer.Position = UDim2.fromOffset(-90, -55)
shimmer.BackgroundColor3 = Color3.fromRGB(214, 176, 255)
shimmer.BackgroundTransparency = 0.9
shimmer.BorderSizePixel = 0
shimmer.Rotation = 18
shimmer.ZIndex = 3
shimmer.Parent = header
corner(shimmer, 30)

local shimmerGrad = Instance.new("UIGradient")
shimmerGrad.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0.0, 1),
    NumberSequenceKeypoint.new(0.5, 0.25),
    NumberSequenceKeypoint.new(1.0, 1),
})
shimmerGrad.Parent = shimmer

local brandDot = Instance.new("Frame")
brandDot.Size = UDim2.fromOffset(6, 6)
brandDot.Position = UDim2.fromOffset(14, 18)
brandDot.BackgroundColor3 = Colors.Accent
brandDot.BorderSizePixel = 0
brandDot.ZIndex = 3
brandDot.Parent = header
corner(brandDot, 3)

local brand = Instance.new("TextLabel")
brand.Size = UDim2.new(0, 120, 0, 24)
brand.Position = UDim2.fromOffset(26, 9)
brand.BackgroundTransparency = 1
brand.Text = "YSY"
brand.TextColor3 = Color3.fromRGB(245, 245, 250)
brand.TextXAlignment = Enum.TextXAlignment.Left
brand.Font = Enum.Font.GothamBlack
brand.TextSize = 19
brand.ZIndex = 3
brand.Parent = header

local brandGrad = Instance.new("UIGradient")
brandGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 255, 255)),
    ColorSequenceKeypoint.new(0.5, Colors.Accent),
    ColorSequenceKeypoint.new(1.0, Colors.Accent2),
})
brandGrad.Parent = brand

local tag = Instance.new("TextLabel")
tag.Size = UDim2.fromOffset(34, 16)
tag.Position = UDim2.fromOffset(66, 15)
tag.BackgroundColor3 = Color3.fromRGB(52, 38, 74)
tag.BorderSizePixel = 0
tag.Text = "v7"
tag.TextColor3 = Colors.Accent
tag.Font = Enum.Font.GothamBold
tag.TextSize = 9
tag.ZIndex = 3
tag.Parent = header
corner(tag, 4)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(18, 18)
closeBtn.Position = UDim2.new(1, -28, 0, 12)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 48, 80)
closeBtn.BorderSizePixel = 0
closeBtn.Text = "x"
closeBtn.TextColor3 = Colors.Dim
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 11
closeBtn.AutoButtonColor = false
closeBtn.ZIndex = 3
closeBtn.Parent = header
corner(closeBtn, 5)

local dragging, dragStart, startPos
header.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = i.Position
        startPos = main.Position
        tween(mainStroke, 0.15, { Color = Colors.Accent })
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
    if i.UserInputType == Enum.UserInputType.MouseButton1 and dragging then
        dragging = false
        tween(mainStroke, 0.25, { Color = Color3.fromRGB(62, 48, 88) })
    end
end)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -20, 0, 30)
tabBar.Position = UDim2.fromOffset(10, 50)
tabBar.BackgroundColor3 = Color3.fromRGB(20, 15, 31)
tabBar.BorderSizePixel = 0
tabBar.ZIndex = 2
tabBar.Parent = main
corner(tabBar, 7)

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Parent = tabBar

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -20, 1, -96)
content.Position = UDim2.fromOffset(10, 86)
content.BackgroundTransparency = 1
content.ZIndex = 2
content.Parent = main

local pages = {}
local tabButtons = {}
local activeTab

local function makePage(name)
    local sc = Instance.new("ScrollingFrame")
    sc.Size = UDim2.fromScale(1, 1)
    sc.BackgroundTransparency = 1
    sc.BorderSizePixel = 0
    sc.ScrollBarThickness = 2
    sc.ScrollBarImageColor3 = Colors.Accent
    sc.CanvasSize = UDim2.new()
    sc.AutomaticCanvasSize = Enum.AutomaticSize.Y
    sc.ScrollBarImageTransparency = 0.5
    sc.Visible = false
    sc.Parent = content

    local lay = Instance.new("UIListLayout")
    lay.Padding = UDim.new(0, 5)
    lay.SortOrder = Enum.SortOrder.LayoutOrder
    lay.Parent = sc

    local pad = Instance.new("UIPadding")
    pad.PaddingRight = UDim.new(0, 6)
    pad.PaddingBottom = UDim.new(0, 8)
    pad.Parent = sc

    pages[name] = sc
    return sc
end

local function selectTab(name)
    if activeTab == name then return end
    activeTab = name

    for n, p in pairs(pages) do
        p.Visible = (n == name)
        if n == name then
            p.Position = UDim2.fromOffset(0, 10)
            tween(p, 0.22, { Position = UDim2.fromOffset(0, 0) })
        end
    end

    for n, b in pairs(tabButtons) do
        local on = (n == name)
        tween(b, 0.18, { BackgroundColor3 = on and Colors.Row or Color3.fromRGB(20, 15, 31) })
        tween(b, 0.18, { TextColor3 = on and Colors.Accent or Colors.Dim })
    end
end

local function makeTab(name)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1 / 3, 0, 1, 0)
    b.BackgroundColor3 = Color3.fromRGB(20, 15, 31)
    b.BorderSizePixel = 0
    b.Text = name
    b.TextColor3 = Colors.Dim
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 11
    b.AutoButtonColor = false
    b.ZIndex = 3
    b.Parent = tabBar
    corner(b, 6)

    b.MouseEnter:Connect(function()
        if activeTab ~= name then
            tween(b, 0.14, { BackgroundColor3 = Color3.fromRGB(31, 23, 46) })
        end
    end)
    b.MouseLeave:Connect(function()
        if activeTab ~= name then
            tween(b, 0.14, { BackgroundColor3 = Color3.fromRGB(20, 15, 31) })
        end
    end)
    b.MouseButton1Click:Connect(function() selectTab(name) end)

    tabButtons[name] = b
    makePage(name)
end

local function row(parent, h)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 0, h or 32)
    f.BackgroundColor3 = Colors.Row
    f.BorderSizePixel = 0
    f.Parent = parent
    corner(f, 6)
    return f
end

local function hoverBind(rowObj, overlay)
    local function on()
        tween(rowObj, 0.15, { BackgroundColor3 = Colors.RowHot })
    end
    local function off()
        tween(rowObj, 0.2, { BackgroundColor3 = Colors.Row })
    end
    rowObj.MouseEnter:Connect(on)
    rowObj.MouseLeave:Connect(off)
    if overlay then
        overlay.MouseEnter:Connect(on)
        overlay.MouseLeave:Connect(off)
    end
end

local function makeToggle(parent, label, get, set)
    local r = row(parent, 32)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -58, 1, 0)
    lbl.Position = UDim2.fromOffset(11, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Colors.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.Parent = r

    local sw = Instance.new("Frame")
    sw.Size = UDim2.fromOffset(34, 16)
    sw.Position = UDim2.new(1, -45, 0.5, -8)
    sw.BackgroundColor3 = get() and Colors.Accent or Color3.fromRGB(56, 46, 74)
    sw.BorderSizePixel = 0
    sw.Parent = r
    corner(sw, 8)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = get() and UDim2.new(1, -14, 0.5, -6) or UDim2.fromOffset(2, 2)
    knob.BackgroundColor3 = Color3.fromRGB(242, 242, 248)
    knob.BorderSizePixel = 0
    knob.Parent = sw
    corner(knob, 6)

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.fromScale(1, 1)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = r

    hoverBind(r, btn)

    btn.MouseButton1Click:Connect(function()
        set(not get())
        local on = get()
        tween(sw, 0.18, { BackgroundColor3 = on and Colors.Accent or Color3.fromRGB(56, 46, 74) })
        tween(knob, 0.22, {
            Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.fromOffset(2, 2),
        }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    end)
    return r
end

local function makeSlider(parent, label, min, max, get, set)
    local r = row(parent, 44)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -20, 0, 18)
    lbl.Position = UDim2.fromOffset(11, 4)
    lbl.BackgroundTransparency = 1
    lbl.Text = label .. ": " .. tostring(math.floor(get()))
    lbl.TextColor3 = Colors.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 11
    lbl.Parent = r

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -22, 0, 4)
    track.Position = UDim2.fromOffset(11, 28)
    track.BackgroundColor3 = Color3.fromRGB(52, 42, 70)
    track.BorderSizePixel = 0
    track.Parent = r
    corner(track, 2)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.fromScale((get() - min) / (max - min), 1)
    fill.BackgroundColor3 = Colors.Accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    corner(fill, 2)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(8, 8)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.fromScale((get() - min) / (max - min), 0.5)
    knob.BackgroundColor3 = Color3.fromRGB(245, 245, 250)
    knob.BorderSizePixel = 0
    knob.Parent = track
    corner(knob, 4)

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 0, 1, 14)
    hit.Position = UDim2.fromOffset(0, -7)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.Parent = track

    hoverBind(r, hit)

    local function apply(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local v = min + (max - min) * rel
        set(math.floor(v))
        fill.Size = UDim2.fromScale(rel, 1)
        knob.Position = UDim2.fromScale(rel, 0.5)
        lbl.Text = label .. ": " .. tostring(math.floor(v))
    end

    local holding = false
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            holding = true
            tween(knob, 0.12, { Size = UDim2.fromOffset(12, 12) })
            apply(i.Position.X)
        end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if holding and i.UserInputType == Enum.UserInputType.MouseMovement then
            apply(i.Position.X)
        end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 and holding then
            holding = false
            tween(knob, 0.14, { Size = UDim2.fromOffset(8, 8) })
        end
    end)
    return r
end

local function makeButton(parent, text, onClick)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, 32)
    b.BackgroundColor3 = Colors.Row
    b.BorderSizePixel = 0
    b.Text = text
    b.TextColor3 = Colors.Text
    b.Font = Enum.Font.Gotham
    b.TextSize = 12
    b.AutoButtonColor = false
    b.Parent = parent
    corner(b, 6)

    b.MouseEnter:Connect(function()
        tween(b, 0.14, { BackgroundColor3 = Colors.RowHot, TextColor3 = Colors.Accent })
    end)
    b.MouseLeave:Connect(function()
        tween(b, 0.16, { BackgroundColor3 = Colors.Row, TextColor3 = Colors.Text })
    end)
    b.MouseButton1Click:Connect(function()
        tween(b, 0.08, { BackgroundColor3 = Color3.fromRGB(17, 13, 25) })
        task.delay(0.09, function()
            tween(b, 0.2, { BackgroundColor3 = Colors.RowHot })
        end)
        onClick()
    end)
    return b
end

local function makeCycler(parent, label, order, get, set, fmt)
    local b = makeButton(parent, "", nil)
    local function refresh()
        b.Text = label .. ": " .. (fmt and fmt(get()) or tostring(get()))
    end
    refresh()
    b.MouseButton1Click:Connect(function()
        local cur = get()
        local idx = 1
        for i, v in ipairs(order) do
            if v == cur then
                idx = i
                break
            end
        end
        local nxt = order[(idx % #order) + 1]
        set(nxt)
        refresh()
    end)
    return b
end

makeTab("Visuals")
makeTab("Aim")
makeTab("Config")

local V, A, C = pages.Visuals, pages.Aim, pages.Config

makeToggle(V, "Enable ESP",     function() return S.Visuals.Enabled end,       function(v) S.Visuals.Enabled = v end)
makeToggle(V, "Box",            function() return S.Visuals.Box end,           function(v) S.Visuals.Box = v end)
makeCycler(V, "Box Style", STYLE_ORDER, function() return S.Visuals.Style end, function(v) S.Visuals.Style = v end)
makeToggle(V, "Box Fill",       function() return S.Visuals.Fill end,          function(v) S.Visuals.Fill = v end)
makeToggle(V, "Name",           function() return S.Visuals.Name end,          function(v) S.Visuals.Name = v end)
makeToggle(V, "Health Bar",     function() return S.Visuals.Health end,        function(v) S.Visuals.Health = v end)
makeToggle(V, "Health Text",    function() return S.Visuals.HealthText end,    function(v) S.Visuals.HealthText = v end)
makeToggle(V, "Distance",       function() return S.Visuals.Distance end,      function(v) S.Visuals.Distance = v end)
makeToggle(V, "Meters",         function() return S.Visuals.Meters end,        function(v) S.Visuals.Meters = v end)
makeToggle(V, "Head Dot",       function() return S.Visuals.HeadDot end,       function(v) S.Visuals.HeadDot = v end)
makeToggle(V, "Tracer",         function() return S.Visuals.Tracer end,        function(v) S.Visuals.Tracer = v end)
makeToggle(V, "Tracer Center",  function() return S.Visuals.TracerCenter end,  function(v) S.Visuals.TracerCenter = v end)
makeToggle(V, "Skeleton",       function() return S.Visuals.Skeleton end,      function(v) S.Visuals.Skeleton = v end)
makeToggle(V, "Visible Only",   function() return S.Visuals.VisibleOnly end,   function(v) S.Visuals.VisibleOnly = v end)
makeToggle(V, "Hide Teammates", function() return S.Visuals.HideTeammates end, function(v) S.Visuals.HideTeammates = v end)
makeSlider(V, "Max Distance", 50, 2000, function() return S.Visuals.MaxDist end, function(v) S.Visuals.MaxDist = v end)

makeToggle(A, "Enable Aimbot", function() return S.Aim.Enabled end,     function(v) S.Aim.Enabled = v end)
makeCycler(A, "Mode", MODE_ORDER, function() return S.Aim.Mode end, function(v) S.Aim.Mode = v end)
makeCycler(A, "Key", KEY_ORDER, function() return S.Aim.KeyName end, function(v) S.Aim.KeyName = v end)
makeCycler(A, "Part", PART_ORDER, function() return S.Aim.Part end, function(v) S.Aim.Part = v end)
makeToggle(A, "FOV Circle",    function() return S.Aim.ShowFOV end,     function(v) S.Aim.ShowFOV = v end)
makeToggle(A, "Prediction",    function() return S.Aim.Prediction end,  function(v) S.Aim.Prediction = v end)
makeToggle(A, "Ignore Mates",  function() return S.Aim.IgnoreMates end, function(v) S.Aim.IgnoreMates = v end)
makeSlider(A, "FOV",       20, 600, function() return S.Aim.FOV end,    function(v) S.Aim.FOV = v end)
makeSlider(A, "Smoothing", 0, 95,   function() return S.Aim.Smooth end, function(v) S.Aim.Smooth = v end)

local engineBtn = makeButton(A, "Engine: Camera", function()
    S.Aim.Engine = (S.Aim.Engine == "Camera") and "Mouse" or "Camera"
    engineBtn.Text = "Engine: " .. S.Aim.Engine
end)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, 0, 0, 84)
status.BackgroundColor3 = Color3.fromRGB(20, 15, 31)
status.BorderSizePixel = 0
status.Text = "  esp: waiting"
status.TextColor3 = Colors.Accent
status.Font = Enum.Font.Code
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = C
corner(status, 6)

local CFG_PATH = "ysy.json"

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

makeButton(C, "Save config", saveCfg)
makeButton(C, "Load config", function() loadCfg(); print("[YSY] config loaded") end)

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, 0, 0, 76)
info.BackgroundColor3 = Color3.fromRGB(20, 15, 31)
info.BorderSizePixel = 0
info.Text = "  Always: aim runs nonstop\n  Toggle: press key to latch\n  RightShift: panel\n  mouse api: " .. (hasMouseRel and "yes" or "no")
info.TextColor3 = Colors.Dim
info.Font = Enum.Font.Gotham
info.TextSize = 11
info.TextXAlignment = Enum.TextXAlignment.Left
info.Parent = C
corner(info, 6)

selectTab("Visuals")

-- ===================== open / close =====================

local menuOpen = true
local closing = false

local function openMenu()
    if menuOpen then return end
    menuOpen = true
    closing = false
    guiRoot.Enabled = true
    main.Visible = true
    scale.Scale = 0.92
    main.BackgroundTransparency = 0.35
    tween(scale, 0.26, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    tween(main, 0.2, { BackgroundTransparency = 0 })
end

local function closeMenu()
    if not menuOpen or closing then return end
    menuOpen = false
    closing = true
    tween(scale, 0.18, { Scale = 0.93 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    tween(main, 0.18, { BackgroundTransparency = 0.4 })
    task.delay(0.19, function()
        if not menuOpen then
            main.Visible = false
            closing = false
        end
    end)
end

local function toggleMenu()
    if menuOpen then closeMenu() else openMenu() end
end

closeBtn.MouseEnter:Connect(function()
    tween(closeBtn, 0.14, { BackgroundColor3 = Color3.fromRGB(70, 34, 40), TextColor3 = Color3.fromRGB(255, 120, 120) })
end)
closeBtn.MouseLeave:Connect(function()
    tween(closeBtn, 0.16, { BackgroundColor3 = Color3.fromRGB(60, 48, 80), TextColor3 = Colors.Dim })
end)
closeBtn.MouseButton1Click:Connect(closeMenu)

task.spawn(function()
    while true do
        tween(brandDot, 0.9, { BackgroundTransparency = 0.55 }, Enum.EasingStyle.Sine)
        task.wait(0.9)
        tween(brandDot, 0.9, { BackgroundTransparency = 0 }, Enum.EasingStyle.Sine)
        task.wait(0.9)
    end
end)

-- panel halo breathes in and out, purple bloom behind the frame
task.spawn(function()
    while true do
        tween(glow, 1.7, {
            BackgroundTransparency = 0.74,
            Size = UDim2.new(1, 22, 1, 22),
            Position = UDim2.fromOffset(-11, -11),
        }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(1.7)
        tween(glow, 1.7, {
            BackgroundTransparency = 0.92,
            Size = UDim2.new(1, 14, 1, 14),
            Position = UDim2.fromOffset(-7, -7),
        }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(1.7)
    end
end)

-- light sweep across the header
task.spawn(function()
    while true do
        shimmer.Position = UDim2.fromOffset(-90, -55)
        tween(shimmer, 2.4, { Position = UDim2.fromOffset(W + 40, -55) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(4.2)
    end
end)

-- brand text gently pulses between the two purples
task.spawn(function()
    while true do
        tween(brandGrad, 2.4, {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Colors.Accent2),
                ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(1.0, Colors.Accent),
            }),
        }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(2.4)
        tween(brandGrad, 2.4, {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(0.5, Colors.Accent),
                ColorSequenceKeypoint.new(1.0, Colors.Accent2),
            }),
        }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(2.4)
    end
end)

task.spawn(function()
    while true do
        tween(headerGrad, 3.2, { Rotation = 195 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(3.2)
        tween(headerGrad, 3.2, { Rotation = 15 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(3.2)
    end
end)

local mark = Instance.new("TextLabel")
mark.Size = UDim2.fromOffset(60, 18)
mark.Position = UDim2.new(0, 14, 1, -28)
mark.BackgroundTransparency = 1
mark.Text = "YSY"
mark.TextColor3 = Colors.Accent
mark.TextTransparency = 0.55
mark.Font = Enum.Font.GothamBlack
mark.TextSize = 13
mark.Parent = guiRoot

-- ===================== input =====================

UserInputService.InputBegan:Connect(function(input, gp)
    if input.KeyCode == S.MenuKey and not gp then
        toggleMenu()
        return
    end

    if not S.Aim.Enabled then return end
    if S.Aim.Mode ~= "Toggle" then return end

    local k = keyItem()
    local hit
    if k.EnumType == Enum.UserInputType then
        hit = (input.UserInputType == k)
    else
        hit = (input.KeyCode == k)
    end
    if hit then
        aimToggle = not aimToggle
        print("[YSY] aim toggle " .. (aimToggle and "on" or "off"))
    end
end)

pcall(function() RunService:UnbindFromRenderStep("ysy_aim") end)
RunService:BindToRenderStep("ysy_aim", Enum.RenderPriority.Camera.Value + 1, function()
    Camera = Workspace.CurrentCamera
    aimStep()
end)

RunService.RenderStepped:Connect(function()
    Camera = Workspace.CurrentCamera
    updateESP()
    drawFOV()
end)

task.spawn(function()
    while true do
        task.wait(0.4)
        status.Text = string.format(
            "  esp: %d players\n  drawn: %d   errors: %d\n  aim: %s  %.1f deg\n  mode: %s  active: %s",
            stats.players, stats.drawn, stats.errors,
            stats.mode, stats.angle,
            S.Aim.Mode, tostring(aimActive())
        )
    end
end)

print("[YSY] v7 loaded - " .. (hasDrawing and "drawing ok" or "NO DRAWING API"))
