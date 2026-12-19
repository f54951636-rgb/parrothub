--[[
    PARROTHUB v4.5
    Box ESP, Health Bars, Names, Skeleton, Distance, Tracers
    Custom colors + Rainbow mode
    Sticky aim assist
    RightControl menu toggle

    Place in StarterPlayer > StarterPlayerScripts
    Use a LocalScript.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Cleanup previous version (it may live in CoreGui or PlayerGui).
local function destroyOldGui(container)
    local old = container and container:FindFirstChild("ParrotHub")
    if old then
        old:Destroy()
    end
end

pcall(destroyOldGui, PlayerGui)
pcall(destroyOldGui, CoreGui)

--==================================================
-- COLORS
--==================================================

local Blue = Color3.fromRGB(55, 145, 255)
local Background = Color3.fromRGB(10, 17, 29)
local Panel = Color3.fromRGB(17, 29, 48)
local TextColor = Color3.fromRGB(240, 240, 250)

local ColorPresets = {
    Purple = Color3.fromRGB(155, 90, 255),
    Red = Color3.fromRGB(255, 65, 65),
    Blue = Color3.fromRGB(65, 145, 255),
    Green = Color3.fromRGB(70, 255, 130),
    Pink = Color3.fromRGB(255, 90, 190),
    Yellow = Color3.fromRGB(255, 220, 65),
    White = Color3.fromRGB(255, 255, 255),
    Cyan = Color3.fromRGB(50, 230, 255)
}

--==================================================
-- CONFIGURATION
--==================================================

local MenuConfig = {
    ToggleKey = Enum.KeyCode.RightControl,
    Visible = true
}

local Config = {
    Enabled = true,

    Box = true,
    Health = true,
    Name = true,
    Skeleton = true,
    Distance = true,
    Tracers = false,

    Rainbow = false,

    BoxColor = ColorPresets.Blue,
    HealthColor = ColorPresets.Green,
    NameColor = ColorPresets.White,
    SkeletonColor = ColorPresets.Blue,
    DistanceColor = ColorPresets.White,
    TracerColor = ColorPresets.Pink,

    BoxThickness = 2,
    SkeletonThickness = 2,
    TracerThickness = 2,

    MaxDistance = 1500
}

-- Aim-assist configuration for this experience (standard Roblox APIs only).
local AimbotConfig = {
    Enabled = false,
    ShowFOV = true,
    FOV = 50,
    Keybind = Enum.UserInputType.MouseButton2,
    TeamCheck = false,
    WallCheck = false,
    AliveCheck = false,
    LockPart = "Head",
    LockPartAir = "Head",
    Smoothness = 1,
    PredictionX = 0,
    PredictionY = 0,
    FOVColorLocked = Color3.new(1, 0, 0),
    FOVColorUnlocked = Color3.new(0, 0, 0),
    FOVTransparency = 0.6,
    Toggle = false,
    Blacklist = {},
    HoldingKeybind = false,
    IsAiming = false,
    LockedPlayer = nil,

    -- Sticky aim
    Sticky = true,          -- hold onto the locked target instead of re-picking every frame
    Stickiness = 60,        -- extra pixels the target may drift before the lock breaks
    SwitchMargin = 30,      -- a new target must be this much closer to steal the lock
    MaxTurnSpeed = 700,     -- degrees per second cap, keeps the pull mouse-like
    AimFade = 0.12,         -- seconds to blend the assist in
    ReleaseFade = 0.22      -- seconds to blend the assist out (no snap-back)
}

-- Triggerbot settings. This uses Roblox's normal Tool:Activate() API.
local TriggerbotConfig = {
    Enabled = false,
    ClickDelay = 0.10,
    DwellTime = 0.15, -- time cursor must remain on the same player before activation
    CurrentTarget = nil,
    TargetSince = 0,
    ToggleKey = Enum.KeyCode.T,
    ActivationButton = Enum.UserInputType.MouseButton2,
    ActivationHeld = false,
    RequireActivationButton = false,
    ShowFOV = true,
    FOVRadius = 120,
    FOVColor = ColorPresets.Blue,
    MaxDistance = 250,
    LastClickTime = 0
}

-- Movement settings for this Roblox experience.
local MovementConfig = {
    CustomSpeedEnabled = false,
    WalkSpeed = 16,
    CustomJumpEnabled = false,
    JumpPower = 50,
    InfiniteJumpEnabled = false,
    FlyEnabled = false,
    FlySpeed = 80,
    FlyKey = Enum.KeyCode.G,
    NoclipEnabled = false,
    NoclipFlyEnabled = false
}

--==================================================
-- GUI
--==================================================

local gui = Instance.new("ScreenGui")
gui.Name = "ParrotHub"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 2147483647 -- draw over the Roblox topbar / other GUIs

-- Prefer CoreGui so the window sits above the Roblox menu; fall back to PlayerGui.
do
    local ok = pcall(function()
        gui.Parent = CoreGui
    end)

    if not ok or gui.Parent ~= CoreGui then
        gui.Parent = PlayerGui
    end
end

-- ESP overlay
local overlay = Instance.new("Frame")
overlay.Name = "ESPOverlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundTransparency = 1
overlay.BorderSizePixel = 0
overlay.ClipsDescendants = false
overlay.ZIndex = 2
overlay.Parent = gui

-- Triggerbot FOV indicator (visual only; target checks are performed separately).
local fovCircle = Instance.new("Frame")
fovCircle.Name = "TriggerbotFOV"
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.Size = UDim2.fromOffset(TriggerbotConfig.FOVRadius * 2, TriggerbotConfig.FOVRadius * 2)
fovCircle.BackgroundTransparency = 1
fovCircle.BorderSizePixel = 0
fovCircle.Visible = false
fovCircle.ZIndex = 20
fovCircle.Parent = overlay

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovCircle

local fovStroke = Instance.new("UIStroke")
fovStroke.Color = TriggerbotConfig.FOVColor
fovStroke.Thickness = 2
fovStroke.Transparency = 0.1
fovStroke.Parent = fovCircle

-- Aimbot FOV indicator (ScreenGui-based; no executor Drawing API).
local aimFovCircle = Instance.new("Frame")
aimFovCircle.Name = "AimbotFOV"
aimFovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
aimFovCircle.Size = UDim2.fromOffset(AimbotConfig.FOV * 2, AimbotConfig.FOV * 2)
aimFovCircle.BackgroundTransparency = 1
aimFovCircle.BorderSizePixel = 0
aimFovCircle.Visible = false
aimFovCircle.ZIndex = 19
aimFovCircle.Parent = overlay

local aimFovCorner = Instance.new("UICorner")
aimFovCorner.CornerRadius = UDim.new(1, 0)
aimFovCorner.Parent = aimFovCircle

local aimFovStroke = Instance.new("UIStroke")
aimFovStroke.Color = AimbotConfig.FOVColorUnlocked
aimFovStroke.Thickness = 2
aimFovStroke.Transparency = AimbotConfig.FOVTransparency
aimFovStroke.Parent = aimFovCircle

-- Main window
local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(550, 390)
main.Position = UDim2.new(0.5, -275, 0.5, -195)
main.BackgroundColor3 = Background
main.BorderSizePixel = 0
main.ZIndex = 10
main.Parent = gui

Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Blue
mainStroke.Thickness = 1.5
mainStroke.Parent = main

-- Top bar
local top = Instance.new("Frame")
top.Size = UDim2.new(1, 0, 0, 48)
top.BackgroundColor3 = Panel
top.BorderSizePixel = 0
top.ZIndex = 11
top.Parent = main

Instance.new("UICorner", top).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -70, 1, 0)
title.Position = UDim2.fromOffset(16, 0)
title.BackgroundTransparency = 1
title.Text = "🦜 PARROTHUB"
title.TextColor3 = Blue
title.Font = Enum.Font.GothamBold
title.TextSize = 17
title.TextXAlignment = Enum.TextXAlignment.Left
title.ZIndex = 12
title.Parent = top

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(35, 30)
close.Position = UDim2.new(1, -45, 0, 9)
close.BackgroundColor3 = Color3.fromRGB(180, 55, 75)
close.Text = "X"
close.TextColor3 = TextColor
close.Font = Enum.Font.GothamBold
close.TextSize = 14
close.ZIndex = 12
close.Parent = top

Instance.new("UICorner", close).CornerRadius = UDim.new(0, 7)

-- Show / hide the window with the toggle key.
local function setMenuVisible(visible)
    MenuConfig.Visible = visible
    main.Visible = visible
end

-- Dragging
local dragging = false
local dragStart
local startPosition

top.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPosition = main.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart

        main.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

--==================================================
-- SIDEBAR AND PAGES
--==================================================

local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 145, 1, -60)
sidebar.Position = UDim2.fromOffset(10, 55)
sidebar.BackgroundColor3 = Panel
sidebar.BorderSizePixel = 0
sidebar.ZIndex = 11
sidebar.Parent = main

Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 9)

local sideLayout = Instance.new("UIListLayout")
sideLayout.Padding = UDim.new(0, 8)
sideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
sideLayout.Parent = sidebar

local sidePadding = Instance.new("UIPadding")
sidePadding.PaddingTop = UDim.new(0, 12)
sidePadding.Parent = sidebar

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -175, 1, -65)
content.Position = UDim2.fromOffset(165, 55)
content.BackgroundTransparency = 1
content.ZIndex = 11
content.Parent = main

local pages = {}

local function createPage(name)
    local page = Instance.new("ScrollingFrame")
    page.Name = name
    page.Size = UDim2.fromScale(1, 1)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Blue
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.CanvasSize = UDim2.new()
    page.Visible = false
    page.ZIndex = 12
    page.Parent = content

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 9)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = page

    pages[name] = page
    return page
end

local function showPage(name)
    for pageName, page in pairs(pages) do
        page.Visible = pageName == name
    end
end

local function createTab(name, icon)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -16, 0, 38)
    button.BackgroundColor3 = Background
    button.Text = icon .. "  " .. name
    button.TextColor3 = TextColor
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 13
    button.ZIndex = 12
    button.Parent = sidebar

    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 7)

    button.MouseButton1Click:Connect(function()
        showPage(name)
    end)
end

local function createLabel(page, text)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -10, 0, 32)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Blue
    label.Font = Enum.Font.GothamBold
    label.TextSize = 15
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.ZIndex = 13
    label.Parent = page
    return label
end

local function createButton(page, text, callback)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -10, 0, 36)
    button.BackgroundColor3 = Panel
    button.Text = text
    button.TextColor3 = TextColor
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 12
    button.ZIndex = 13
    button.Parent = page

    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 7)

    button.MouseButton1Click:Connect(callback or function() end)

    button.MouseEnter:Connect(function()
        TweenService:Create(button, TweenInfo.new(0.15), {
            BackgroundColor3 = Color3.fromRGB(30, 65, 105)
        }):Play()
    end)

    button.MouseLeave:Connect(function()
        TweenService:Create(button, TweenInfo.new(0.15), {
            BackgroundColor3 = Panel
        }):Play()
    end)

    return button
end

local function createToggle(page, text, initialValue, callback)
    local enabled = initialValue
    local button

    button = createButton(
        page,
        text .. (enabled and "  [ ON ]" or "  [ OFF ]"),
        function()
            enabled = not enabled

            button.Text = text .. (enabled and "  [ ON ]" or "  [ OFF ]")
            button.TextColor3 = enabled and Blue or TextColor

            if callback then
                callback(enabled)
            end
        end
    )

    button.TextColor3 = enabled and Blue or TextColor
    return button
end

-- Draggable horizontal sliders used by the Aimbot configuration page.
local sliderConnections = {}

local function createSlider(page, labelText, minimum, maximum, step, getter, setter, formatter)
    local row = Instance.new("Frame")
    row.Name = "Slider_" .. labelText:gsub("%W", "")
    row.Size = UDim2.new(1, -10, 0, 62)
    row.BackgroundTransparency = 1
    row.ZIndex = 13
    row.Parent = page

    local valueLabel = Instance.new("TextLabel")
    valueLabel.Size = UDim2.new(1, 0, 0, 22)
    valueLabel.Position = UDim2.fromOffset(0, 0)
    valueLabel.BackgroundTransparency = 1
    valueLabel.TextColor3 = TextColor
    valueLabel.Font = Enum.Font.GothamMedium
    valueLabel.TextSize = 12
    valueLabel.TextXAlignment = Enum.TextXAlignment.Left
    valueLabel.ZIndex = 14
    valueLabel.Parent = row

    local track = Instance.new("Frame")
    track.Name = "Track"
    track.Size = UDim2.new(1, -12, 0, 6)
    track.Position = UDim2.fromOffset(2, 39)
    track.BackgroundColor3 = Color3.fromRGB(43, 58, 78)
    track.BorderSizePixel = 0
    track.ZIndex = 14
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = Blue
    fill.BorderSizePixel = 0
    fill.ZIndex = 14
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Name = "Knob"
    knob.Size = UDim2.fromOffset(14, 14)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new(0, 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(235, 245, 255)
    knob.BorderSizePixel = 0
    knob.ZIndex = 15
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)
    local knobStroke = Instance.new("UIStroke")
    knobStroke.Color = Blue
    knobStroke.Thickness = 2
    knobStroke.Parent = knob

    local draggingSlider = false

    local function formatValue(value)
        if formatter then
            return formatter(value)
        end
        return tostring(value)
    end

    local function render(value)
        local alpha = math.clamp((value - minimum) / (maximum - minimum), 0, 1)
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, 0, 0.5, 0)
        valueLabel.Text = labelText .. ": " .. formatValue(value)
    end

    local function setFromScreenX(screenX)
        local width = math.max(track.AbsoluteSize.X, 1)
        local alpha = math.clamp((screenX - track.AbsolutePosition.X) / width, 0, 1)
        local rawValue = minimum + (maximum - minimum) * alpha
        local stepped = minimum + math.floor(((rawValue - minimum) / step) + 0.5) * step
        local value = math.clamp(stepped, minimum, maximum)
        setter(value)
        render(getter())
    end

    local function beginDrag(input)
        draggingSlider = true
        setFromScreenX(input.Position.X)
    end

    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            beginDrag(input)
        end
    end)

    knob.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            beginDrag(input)
        end
    end)

    table.insert(sliderConnections, UserInputService.InputChanged:Connect(function(input)
        if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            setFromScreenX(input.Position.X)
        end
    end))

    table.insert(sliderConnections, UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingSlider = false
        end
    end))

    render(getter())
    return row
end

--==================================================
-- ESP OBJECTS
--==================================================

local ESPObjects = {}

local SkeletonConnections = {
    {"Head", "UpperTorso"},
    {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"},
    {"LeftUpperArm", "LeftLowerArm"},
    {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"},
    {"RightUpperArm", "RightLowerArm"},
    {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"},
    {"LeftUpperLeg", "LeftLowerLeg"},
    {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"},
    {"RightUpperLeg", "RightLowerLeg"},
    {"RightLowerLeg", "RightFoot"},

    -- R6
    {"Head", "Torso"},
    {"Torso", "Left Arm"},
    {"Torso", "Right Arm"},
    {"Torso", "Left Leg"},
    {"Torso", "Right Leg"}
}

local function makeLine(parent)
    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0.5, 0.5)
    line.BorderSizePixel = 0
    line.BackgroundColor3 = Blue
    line.Visible = false
    line.ZIndex = 5
    line.Parent = parent
    return line
end

local function makeText(parent, size)
    local label = Instance.new("TextLabel")
    label.Size = size
    label.BackgroundTransparency = 1
    label.TextColor3 = TextColor
    label.TextStrokeTransparency = 0.25
    label.Font = Enum.Font.GothamBold
    label.TextSize = 13
    label.Visible = false
    label.ZIndex = 6
    label.Parent = parent
    return label
end

local function createPlayerESP(target)
    if target == LocalPlayer or ESPObjects[target] then
        return
    end

    local container = Instance.new("Frame")
    container.Name = "ESP_" .. target.Name
    container.Size = UDim2.fromScale(1, 1)
    container.BackgroundTransparency = 1
    container.BorderSizePixel = 0
    container.ClipsDescendants = false
    container.Parent = overlay

    local box = Instance.new("Frame")
    box.Name = "Box"
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.ZIndex = 3
    box.Parent = container

    local boxStroke = Instance.new("UIStroke")
    boxStroke.Color = Config.BoxColor
    boxStroke.Thickness = Config.BoxThickness
    boxStroke.Parent = box

    local healthBackground = Instance.new("Frame")
    healthBackground.Name = "HealthBackground"
    healthBackground.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    healthBackground.BorderSizePixel = 0
    healthBackground.Visible = false
    healthBackground.ZIndex = 4
    healthBackground.Parent = container

    local healthFill = Instance.new("Frame")
    healthFill.Name = "HealthFill"
    healthFill.AnchorPoint = Vector2.new(0, 1)
    healthFill.Position = UDim2.fromScale(0, 1)
    healthFill.Size = UDim2.fromScale(1, 1)
    healthFill.BackgroundColor3 = Config.HealthColor
    healthFill.BorderSizePixel = 0
    healthFill.ZIndex = 5
    healthFill.Parent = healthBackground

    local nameLabel = makeText(container, UDim2.fromOffset(180, 20))
    nameLabel.Name = "Name"

    local distanceLabel = makeText(container, UDim2.fromOffset(180, 18))
    distanceLabel.Name = "Distance"

    local skeletonLines = {}

    for i = 1, #SkeletonConnections do
        skeletonLines[i] = makeLine(container)
    end

    -- TRACER
    local tracer = makeLine(container)
    tracer.Name = "Tracer"
    tracer.ZIndex = 2

    ESPObjects[target] = {
        Container = container,
        Box = box,
        BoxStroke = boxStroke,
        HealthBackground = healthBackground,
        HealthFill = healthFill,
        Name = nameLabel,
        Distance = distanceLabel,
        Skeleton = skeletonLines,
        Tracer = tracer
    }
end

local function removePlayerESP(target)
    local objects = ESPObjects[target]

    if objects then
        objects.Container:Destroy()
        ESPObjects[target] = nil
    end
end

--==================================================
-- ESP DRAWING
--==================================================

local function getRainbowColor()
    return Color3.fromHSV((os.clock() * 0.25) % 1, 1, 1)
end

local function getESPColor(configColor)
    if Config.Rainbow then
        return getRainbowColor()
    end

    return configColor
end

local function updateLine(line, pointA, pointB, color, thickness)
    local delta = pointB - pointA
    local length = delta.Magnitude

    if length <= 0 then
        line.Visible = false
        return
    end

    line.Position = UDim2.fromOffset(
        (pointA.X + pointB.X) / 2,
        (pointA.Y + pointB.Y) / 2
    )

    line.Size = UDim2.fromOffset(length, thickness)
    line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
    line.BackgroundColor3 = color
    line.Visible = true
end

local function getBoundingBox(character, camera)
    local success, cframe, size = pcall(function()
        return character:GetBoundingBox()
    end)

    if not success then
        return nil
    end

    local half = size / 2
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local found = false

    for x = -1, 1, 2 do
        for y = -1, 1, 2 do
            for z = -1, 1, 2 do
                local worldPoint = cframe:PointToWorldSpace(
                    Vector3.new(half.X * x, half.Y * y, half.Z * z)
                )

                local screenPoint, visible =
                    camera:WorldToViewportPoint(worldPoint)

                if visible then
                    found = true
                    minX = math.min(minX, screenPoint.X)
                    minY = math.min(minY, screenPoint.Y)
                    maxX = math.max(maxX, screenPoint.X)
                    maxY = math.max(maxY, screenPoint.Y)
                end
            end
        end
    end

    if not found then
        return nil
    end

    return minX, minY, maxX, maxY
end

local function updateSkeleton(objects, character, camera, color)
    for _, line in ipairs(objects.Skeleton) do
        line.Visible = false
    end

    if not Config.Skeleton then
        return
    end

    for index, connection in ipairs(SkeletonConnections) do
        local partA = character:FindFirstChild(connection[1])
        local partB = character:FindFirstChild(connection[2])

        local line = objects.Skeleton[index]

        if partA and partB then
            local screenA, visibleA =
                camera:WorldToViewportPoint(partA.Position)

            local screenB, visibleB =
                camera:WorldToViewportPoint(partB.Position)

            if visibleA and visibleB then
                updateLine(
                    line,
                    Vector2.new(screenA.X, screenA.Y),
                    Vector2.new(screenB.X, screenB.Y),
                    color,
                    Config.SkeletonThickness
                )
            end
        end
    end
end

local function updatePlayerESP(target, objects, camera)
    if not Config.Enabled then
        objects.Container.Visible = false
        return
    end

    local character = target.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")

    if not character or not humanoid or not root or humanoid.Health <= 0 then
        objects.Container.Visible = false
        return
    end

    local localCharacter = LocalPlayer.Character
    local localRoot = localCharacter and
        localCharacter:FindFirstChild("HumanoidRootPart")

    if not localRoot then
        objects.Container.Visible = false
        return
    end

    local distance = (root.Position - localRoot.Position).Magnitude

    if distance > Config.MaxDistance then
        objects.Container.Visible = false
        return
    end

    local minX, minY, maxX, maxY = getBoundingBox(character, camera)

    if not minX then
        objects.Container.Visible = false
        return
    end

    objects.Container.Visible = true

    local width = maxX - minX
    local height = maxY - minY

    local boxColor = getESPColor(Config.BoxColor)
    local healthColor = getESPColor(Config.HealthColor)
    local nameColor = getESPColor(Config.NameColor)
    local distanceColor = getESPColor(Config.DistanceColor)
    local skeletonColor = getESPColor(Config.SkeletonColor)
    local tracerColor = getESPColor(Config.TracerColor)

    -- BOX
    objects.Box.Visible = Config.Box

    if Config.Box then
        objects.Box.Position = UDim2.fromOffset(minX, minY)
        objects.Box.Size = UDim2.fromOffset(width, height)
        objects.BoxStroke.Color = boxColor
        objects.BoxStroke.Thickness = Config.BoxThickness
    end

    -- HEALTH BAR ON RIGHT
    objects.HealthBackground.Visible = Config.Health

    if Config.Health then
        objects.HealthBackground.Position =
            UDim2.fromOffset(maxX + 5, minY)

        objects.HealthBackground.Size =
            UDim2.fromOffset(5, height)

        local percentage = math.clamp(
            humanoid.Health / math.max(humanoid.MaxHealth, 1),
            0,
            1
        )

        objects.HealthFill.Size = UDim2.new(1, 0, percentage, 0)
        objects.HealthFill.BackgroundColor3 = healthColor
    end

    -- NAME
    objects.Name.Visible = Config.Name

    if Config.Name then
        objects.Name.Position = UDim2.fromOffset(
            minX + width / 2 - 90,
            minY - 22
        )

        objects.Name.Text = target.DisplayName
        objects.Name.TextColor3 = nameColor
    end

    -- DISTANCE
    objects.Distance.Visible = Config.Distance

    if Config.Distance then
        objects.Distance.Position = UDim2.fromOffset(
            minX + width / 2 - 90,
            maxY + 3
        )

        objects.Distance.Text = string.format(
            "%d studs",
            math.floor(distance)
        )

        objects.Distance.TextColor3 = distanceColor
    end

    -- SKELETON
    updateSkeleton(objects, character, camera, skeletonColor)

    -- TRACERS
    objects.Tracer.Visible = false

    if Config.Tracers then
        local rootScreen, rootVisible =
            camera:WorldToViewportPoint(root.Position)

        local viewport = camera.ViewportSize

        local screenBottom = Vector2.new(
            viewport.X / 2,
            viewport.Y
        )

        local targetPoint = Vector2.new(
            rootScreen.X,
            rootScreen.Y
        )

        if rootVisible then
            updateLine(
                objects.Tracer,
                screenBottom,
                targetPoint,
                tracerColor,
                Config.TracerThickness
            )
        end
    end
end

--==================================================
-- ESP PAGE
--==================================================

local espPage = createPage("ESP")

createLabel(espPage, "ESP FEATURES")

createToggle(espPage, "Enable ESP", Config.Enabled, function(value)
    Config.Enabled = value
end)

createToggle(espPage, "Box ESP", Config.Box, function(value)
    Config.Box = value
end)

createToggle(espPage, "Health Bar", Config.Health, function(value)
    Config.Health = value
end)

createToggle(espPage, "Name ESP", Config.Name, function(value)
    Config.Name = value
end)

createToggle(espPage, "Skeleton ESP", Config.Skeleton, function(value)
    Config.Skeleton = value
end)

createToggle(espPage, "Distance ESP", Config.Distance, function(value)
    Config.Distance = value
end)

createToggle(espPage, "Tracers", Config.Tracers, function(value)
    Config.Tracers = value
end)

createLabel(espPage, "COLOR SETTINGS")

createToggle(espPage, "Rainbow Colors", Config.Rainbow, function(value)
    Config.Rainbow = value
end)

local function createColorPicker(configKey, label)
    createLabel(espPage, label)

    for name, color in pairs(ColorPresets) do
        local button

        button = createButton(espPage, name, function()
            Config[configKey] = color
            button.Text = "✓ " .. name
            button.TextColor3 = color
        end)

        button.TextColor3 = color
    end
end

createColorPicker("BoxColor", "BOX COLOR")
createColorPicker("HealthColor", "HEALTH COLOR")
createColorPicker("NameColor", "NAME COLOR")
createColorPicker("SkeletonColor", "SKELETON COLOR")
createColorPicker("DistanceColor", "DISTANCE COLOR")
createColorPicker("TracerColor", "TRACER COLOR")

createLabel(espPage, "ESP LIMITS")

local distanceButton
distanceButton = createButton(
    espPage,
    "Max Distance: " .. Config.MaxDistance,
    function()
        Config.MaxDistance =
            Config.MaxDistance == 1500 and 500 or 1500

        distanceButton.Text =
            "Max Distance: " .. Config.MaxDistance
    end
)

createButton(espPage, "Refresh ESP", function()
    for _, target in ipairs(Players:GetPlayers()) do
        if target ~= LocalPlayer then
            createPlayerESP(target)
        end
    end
end)

--==================================================
-- TRIGGERBOT PAGE
--==================================================

local triggerbotPage = createPage("Triggerbot")
local triggerEnabledButton
local waitingForTriggerKey = false

local function setTriggerbotEnabled(enabled)
    TriggerbotConfig.Enabled = enabled

    if triggerEnabledButton then
        triggerEnabledButton.Text = "Enable Triggerbot  " .. (enabled and "[ ON ]" or "[ OFF ]")
        triggerEnabledButton.TextColor3 = enabled and Blue or TextColor
    end

    print("[PARROTHUB] Player Triggerbot " .. (enabled and "enabled" or "disabled"))
end

local function refreshFOVCircle()
    fovCircle.Size = UDim2.fromOffset(TriggerbotConfig.FOVRadius * 2, TriggerbotConfig.FOVRadius * 2)
    fovStroke.Color = TriggerbotConfig.FOVColor
    fovCircle.Visible = TriggerbotConfig.ShowFOV and TriggerbotConfig.Enabled
    local camera = workspace.CurrentCamera
    if camera then
        local viewport = camera.ViewportSize
        fovCircle.Position = UDim2.fromOffset(viewport.X * 0.5, viewport.Y * 0.5)
    end
end

createLabel(triggerbotPage, "PLAYER TRIGGERBOT")

triggerEnabledButton = createButton(
    triggerbotPage,
    "Enable Triggerbot  [ OFF ]",
    function()
        setTriggerbotEnabled(not TriggerbotConfig.Enabled)
        refreshFOVCircle()
    end
)

createToggle(triggerbotPage, "Show FOV circle", TriggerbotConfig.ShowFOV, function(value)
    TriggerbotConfig.ShowFOV = value
    refreshFOVCircle()
end)

createToggle(triggerbotPage, "Require activation button to be held", TriggerbotConfig.RequireActivationButton, function(value)
    TriggerbotConfig.RequireActivationButton = value
end)

createLabel(triggerbotPage, "FOV SETTINGS")
local fovSizeLabel = createLabel(triggerbotPage, "FOV radius: " .. TriggerbotConfig.FOVRadius .. " px")
createButton(triggerbotPage, "FOV size -10 px", function()
    TriggerbotConfig.FOVRadius = math.max(20, TriggerbotConfig.FOVRadius - 10)
    fovSizeLabel.Text = "FOV radius: " .. TriggerbotConfig.FOVRadius .. " px"
    refreshFOVCircle()
end)
createButton(triggerbotPage, "FOV size +10 px", function()
    TriggerbotConfig.FOVRadius = math.min(500, TriggerbotConfig.FOVRadius + 10)
    fovSizeLabel.Text = "FOV radius: " .. TriggerbotConfig.FOVRadius .. " px"
    refreshFOVCircle()
end)

createLabel(triggerbotPage, "FOV COLOR")
for name, color in pairs(ColorPresets) do
    local colorButton
    colorButton = createButton(triggerbotPage, "FOV: " .. name, function()
        TriggerbotConfig.FOVColor = color
        colorButton.Text = "✓ FOV: " .. name
        colorButton.TextColor3 = color
        refreshFOVCircle()
    end)
    colorButton.TextColor3 = color
end

createLabel(triggerbotPage, "TARGET AND CLICK SETTINGS")
local triggerDistanceLabel = createLabel(triggerbotPage, "Max player distance: " .. TriggerbotConfig.MaxDistance .. " studs")
createButton(triggerbotPage, "Distance -25 studs", function()
    TriggerbotConfig.MaxDistance = math.max(25, TriggerbotConfig.MaxDistance - 25)
    triggerDistanceLabel.Text = "Max player distance: " .. TriggerbotConfig.MaxDistance .. " studs"
end)
createButton(triggerbotPage, "Distance +25 studs", function()
    TriggerbotConfig.MaxDistance = math.min(2000, TriggerbotConfig.MaxDistance + 25)
    triggerDistanceLabel.Text = "Max player distance: " .. TriggerbotConfig.MaxDistance .. " studs"
end)

local triggerDelayLabel = createLabel(triggerbotPage, string.format("Trigger delay: %.2f seconds", TriggerbotConfig.ClickDelay))
createButton(triggerbotPage, "Delay -0.05 seconds", function()
    TriggerbotConfig.ClickDelay = math.max(0, math.floor((TriggerbotConfig.ClickDelay - 0.05) * 100 + 0.5) / 100)
    triggerDelayLabel.Text = string.format("Trigger delay: %.2f seconds", TriggerbotConfig.ClickDelay)
end)
createButton(triggerbotPage, "Delay +0.05 seconds", function()
    TriggerbotConfig.ClickDelay = math.min(3, math.floor((TriggerbotConfig.ClickDelay + 0.05) * 100 + 0.5) / 100)
    triggerDelayLabel.Text = string.format("Trigger delay: %.2f seconds", TriggerbotConfig.ClickDelay)
end)

local dwellLabel = createLabel(triggerbotPage, string.format("Mouse hover time: %.2f seconds", TriggerbotConfig.DwellTime))
createButton(triggerbotPage, "Hover time -0.05 seconds", function()
    TriggerbotConfig.DwellTime = math.max(0, math.floor((TriggerbotConfig.DwellTime - 0.05) * 100 + 0.5) / 100)
    dwellLabel.Text = string.format("Mouse hover time: %.2f seconds", TriggerbotConfig.DwellTime)
end)
createButton(triggerbotPage, "Hover time +0.05 seconds", function()
    TriggerbotConfig.DwellTime = math.min(2, math.floor((TriggerbotConfig.DwellTime + 0.05) * 100 + 0.5) / 100)
    dwellLabel.Text = string.format("Mouse hover time: %.2f seconds", TriggerbotConfig.DwellTime)
end)

createLabel(triggerbotPage, "KEYBINDS")
local triggerKeyButton = createButton(triggerbotPage, "Toggle key: " .. TriggerbotConfig.ToggleKey.Name, function()
    waitingForTriggerKey = true
    triggerKeyButton.Text = "Press a keyboard key..."
    triggerKeyButton.TextColor3 = Blue
end)

local activationButtonLabel = createLabel(triggerbotPage, "Activation button: " .. (TriggerbotConfig.ActivationButton == Enum.UserInputType.MouseButton1 and "MouseButton1" or "MouseButton2"))
createButton(triggerbotPage, "Cycle activation button", function()
    TriggerbotConfig.ActivationButton = TriggerbotConfig.ActivationButton == Enum.UserInputType.MouseButton1
        and Enum.UserInputType.MouseButton2 or Enum.UserInputType.MouseButton1
    activationButtonLabel.Text = "Activation button: " .. (TriggerbotConfig.ActivationButton == Enum.UserInputType.MouseButton1 and "MouseButton1" or "MouseButton2")
end)

createLabel(triggerbotPage, "TARGET RULES")
createLabel(triggerbotPage, "Targets other connected players; your own character is excluded.")
createLabel(triggerbotPage, "Targets must have a living Humanoid and HumanoidRootPart.")
createLabel(triggerbotPage, "Equip a Tool that supports Activate() for automatic firing.")
createLabel(triggerbotPage, "Move your mouse directly over a player; it activates after the hover time. FOV circle follows your cursor.")

local triggerInputConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType == TriggerbotConfig.ActivationButton and not gameProcessed then
        TriggerbotConfig.ActivationHeld = true
    end

    if input.UserInputType ~= Enum.UserInputType.Keyboard then
        return
    end

    if waitingForTriggerKey then
        if input.KeyCode ~= Enum.KeyCode.Unknown then
            TriggerbotConfig.ToggleKey = input.KeyCode
            waitingForTriggerKey = false
            triggerKeyButton.Text = "Toggle key: " .. input.KeyCode.Name
            triggerKeyButton.TextColor3 = TextColor
        end
        return
    end

    if not gameProcessed and input.KeyCode == TriggerbotConfig.ToggleKey then
        setTriggerbotEnabled(not TriggerbotConfig.Enabled)
        refreshFOVCircle()
    end
end)

local triggerInputEndedConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == TriggerbotConfig.ActivationButton then
        TriggerbotConfig.ActivationHeld = false
    end
end)

--==================================================
-- AIMBOT / AIM-ASSIST PAGE
--==================================================

local aimbotPage = createPage("Aimbot")
local waitingForAimKey = false
local aimEnabledButton

local function inputMatchesAimKey(input, key)
    return input.UserInputType == key or input.KeyCode == key
end

local function refreshAimFOV()
    aimFovCircle.Size = UDim2.fromOffset(AimbotConfig.FOV * 2, AimbotConfig.FOV * 2)
    aimFovCircle.Visible = AimbotConfig.Enabled and AimbotConfig.ShowFOV
    aimFovStroke.Color = AimbotConfig.LockedPlayer and AimbotConfig.FOVColorLocked or AimbotConfig.FOVColorUnlocked
    aimFovStroke.Transparency = AimbotConfig.FOVTransparency
end

local function setAimbotEnabled(value)
    AimbotConfig.Enabled = value
    if not value then
        AimbotConfig.LockedPlayer = nil
        AimbotConfig.IsAiming = false
    end
    if aimEnabledButton then
        aimEnabledButton.Text = "Enable Aimbot  " .. (value and "[ ON ]" or "[ OFF ]")
        aimEnabledButton.TextColor3 = value and Blue or TextColor
    end
    refreshAimFOV()
end

createLabel(aimbotPage, "CAMERA AIM ASSIST")
aimEnabledButton = createButton(aimbotPage, "Enable Aimbot  [ OFF ]", function()
    setAimbotEnabled(not AimbotConfig.Enabled)
end)

createToggle(aimbotPage, "Show FOV circle", AimbotConfig.ShowFOV, function(value)
    AimbotConfig.ShowFOV = value
    refreshAimFOV()
end)

createToggle(aimbotPage, "Toggle mode (instead of hold)", AimbotConfig.Toggle, function(value)
    AimbotConfig.Toggle = value
    AimbotConfig.IsAiming = false
end)

createToggle(aimbotPage, "Team check", AimbotConfig.TeamCheck, function(value)
    AimbotConfig.TeamCheck = value
end)
createToggle(aimbotPage, "Wall check", AimbotConfig.WallCheck, function(value)
    AimbotConfig.WallCheck = value
end)
createToggle(aimbotPage, "Alive check", AimbotConfig.AliveCheck, function(value)
    AimbotConfig.AliveCheck = value
end)

createLabel(aimbotPage, "FOV SETTINGS")
createSlider(
    aimbotPage,
    "FOV radius (px)",
    10, 500, 1,
    function() return AimbotConfig.FOV end,
    function(value)
        AimbotConfig.FOV = value
        refreshAimFOV()
    end,
    function(value) return string.format("%d px", value) end
)

createSlider(
    aimbotPage,
    "FOV transparency",
    0, 1, 0.01,
    function() return AimbotConfig.FOVTransparency end,
    function(value)
        AimbotConfig.FOVTransparency = value
        refreshAimFOV()
    end,
    function(value) return string.format("%.2f", value) end
)

createLabel(aimbotPage, "FOV COLOR WHEN UNLOCKED")
for name, color in pairs(ColorPresets) do
    local colorButton
    colorButton = createButton(aimbotPage, "Unlocked: " .. name, function()
        AimbotConfig.FOVColorUnlocked = color
        colorButton.Text = "✓ Unlocked: " .. name
        colorButton.TextColor3 = color
        refreshAimFOV()
    end)
    colorButton.TextColor3 = color
end

createLabel(aimbotPage, "FOV COLOR WHEN LOCKED")
for name, color in pairs(ColorPresets) do
    local colorButton
    colorButton = createButton(aimbotPage, "Locked: " .. name, function()
        AimbotConfig.FOVColorLocked = color
        colorButton.Text = "✓ Locked: " .. name
        colorButton.TextColor3 = color
        refreshAimFOV()
    end)
    colorButton.TextColor3 = color
end

createLabel(aimbotPage, "STICKY AIM")
createToggle(aimbotPage, "Sticky aim (hold onto target)", AimbotConfig.Sticky, function(value)
    AimbotConfig.Sticky = value
    if not value then
        AimbotConfig.LockedPlayer = nil
    end
end)

createSlider(
    aimbotPage,
    "Stickiness (extra hold radius)",
    0, 200, 1,
    function() return AimbotConfig.Stickiness end,
    function(value) AimbotConfig.Stickiness = value end,
    function(value) return string.format("%d px", value) end
)

createSlider(
    aimbotPage,
    "Switch margin (closer target needed)",
    0, 200, 1,
    function() return AimbotConfig.SwitchMargin end,
    function(value) AimbotConfig.SwitchMargin = value end,
    function(value) return string.format("%d px", value) end
)

createSlider(
    aimbotPage,
    "Max turn speed",
    50, 2000, 10,
    function() return AimbotConfig.MaxTurnSpeed end,
    function(value) AimbotConfig.MaxTurnSpeed = value end,
    function(value) return string.format("%d deg/s", value) end
)

createLabel(aimbotPage, "TARGET SETTINGS")
local lockPartLabel = createLabel(aimbotPage, "Ground lock part: " .. AimbotConfig.LockPart)
createButton(aimbotPage, "Cycle ground lock part", function()
    local parts = {"Head", "HumanoidRootPart", "UpperTorso", "Torso"}
    local index = table.find(parts, AimbotConfig.LockPart) or 1
    AimbotConfig.LockPart = parts[index % #parts + 1]
    lockPartLabel.Text = "Ground lock part: " .. AimbotConfig.LockPart
end)
local airPartLabel = createLabel(aimbotPage, "Air lock part: " .. AimbotConfig.LockPartAir)
createButton(aimbotPage, "Cycle air lock part", function()
    local parts = {"Head", "HumanoidRootPart", "UpperTorso", "Torso"}
    local index = table.find(parts, AimbotConfig.LockPartAir) or 1
    AimbotConfig.LockPartAir = parts[index % #parts + 1]
    airPartLabel.Text = "Air lock part: " .. AimbotConfig.LockPartAir
end)

createSlider(
    aimbotPage,
    "Smoothness (lower = faster)",
    0.1, 20, 0.1,
    function() return AimbotConfig.Smoothness end,
    function(value) AimbotConfig.Smoothness = value end,
    function(value) return string.format("%.1f", value) end
)

createSlider(
    aimbotPage,
    "Prediction X",
    -400, 400, 5,
    function() return AimbotConfig.PredictionX end,
    function(value) AimbotConfig.PredictionX = value end,
    function(value) return string.format("%.0f ms", value) end
)

createSlider(
    aimbotPage,
    "Prediction Y",
    -400, 400, 5,
    function() return AimbotConfig.PredictionY end,
    function(value) AimbotConfig.PredictionY = value end,
    function(value) return string.format("%.0f ms", value) end
)

createLabel(aimbotPage, "KEYBIND")
local aimKeyButton
aimKeyButton = createButton(aimbotPage, "Aim key: MouseButton2", function()
    waitingForAimKey = true
    aimKeyButton.Text = "Press a key or mouse button..."
    aimKeyButton.TextColor3 = Blue
end)

createLabel(aimbotPage, "Hold the key to aim, or enable toggle mode above.")
createLabel(aimbotPage, "Sticky aim keeps the target locked and drags the mouse onto it.")
createLabel(aimbotPage, "Lower max turn speed = softer pull. Higher stickiness = harder to break off.")

local aimInputBeganConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if waitingForAimKey then
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
            AimbotConfig.Keybind = input.UserInputType
            waitingForAimKey = false
            aimKeyButton.Text = "Aim key: " .. input.UserInputType.Name
            aimKeyButton.TextColor3 = TextColor
            return
        elseif input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
            AimbotConfig.Keybind = input.KeyCode
            waitingForAimKey = false
            aimKeyButton.Text = "Aim key: " .. input.KeyCode.Name
            aimKeyButton.TextColor3 = TextColor
            return
        end
    end

    if gameProcessed or not AimbotConfig.Enabled then
        return
    end

    if inputMatchesAimKey(input, AimbotConfig.Keybind) then
        AimbotConfig.HoldingKeybind = true
        if AimbotConfig.Toggle then
            AimbotConfig.IsAiming = not AimbotConfig.IsAiming
        end
    end
end)

local aimInputEndedConnection = UserInputService.InputEnded:Connect(function(input)
    if inputMatchesAimKey(input, AimbotConfig.Keybind) then
        AimbotConfig.HoldingKeybind = false
    end
end)

--==================================================
-- MOVEMENT PAGE
--==================================================

local movementPage = createPage("Movement")
local waitingForFlyKey = false
local flyKeyButton
local flyEnabledButton
local noclipEnabledButton
local noclipFlyButton

local trackedHumanoid = nil
local originalMovementStats = nil
local flyRoot = nil
local flyVelocity = nil
local flyGyro = nil
local flyCurrentVelocity = Vector3.zero
local noclipOriginalStates = {}

local function getLocalCharacterParts()
    local character = LocalPlayer.Character
    if not character then return nil, nil end
    return character, character:FindFirstChildOfClass("Humanoid")
end

local function restoreMovementStats()
    if trackedHumanoid and trackedHumanoid.Parent and originalMovementStats then
        trackedHumanoid.WalkSpeed = originalMovementStats.WalkSpeed
        trackedHumanoid.UseJumpPower = originalMovementStats.UseJumpPower
        trackedHumanoid.JumpPower = originalMovementStats.JumpPower
        trackedHumanoid.JumpHeight = originalMovementStats.JumpHeight
    end
end

local function trackCurrentHumanoid()
    local _, humanoid = getLocalCharacterParts()
    if humanoid ~= trackedHumanoid then
        restoreMovementStats()
        trackedHumanoid = humanoid
        originalMovementStats = nil
        if humanoid then
            originalMovementStats = {
                WalkSpeed = humanoid.WalkSpeed,
                UseJumpPower = humanoid.UseJumpPower,
                JumpPower = humanoid.JumpPower,
                JumpHeight = humanoid.JumpHeight
            }
        end
    end
    return humanoid
end

local function removeFlyMovers()
    if flyVelocity then
        flyVelocity:Destroy()
        flyVelocity = nil
    end
    if flyGyro then
        flyGyro:Destroy()
        flyGyro = nil
    end
    flyRoot = nil
    flyCurrentVelocity = Vector3.zero
end

local function isFlyActive()
    return MovementConfig.FlyEnabled or MovementConfig.NoclipFlyEnabled
end

local function isNoclipActive()
    return MovementConfig.NoclipEnabled or MovementConfig.NoclipFlyEnabled
end

local function refreshMovementButtons()
    if flyEnabledButton then
        flyEnabledButton.Text = "Fly  " .. (MovementConfig.FlyEnabled and "[ ON ]" or "[ OFF ]")
        flyEnabledButton.TextColor3 = MovementConfig.FlyEnabled and Blue or TextColor
    end
    if noclipEnabledButton then
        noclipEnabledButton.Text = "Noclip  " .. (MovementConfig.NoclipEnabled and "[ ON ]" or "[ OFF ]")
        noclipEnabledButton.TextColor3 = MovementConfig.NoclipEnabled and Blue or TextColor
    end
    if noclipFlyButton then
        noclipFlyButton.Text = "NoclipFly  " .. (MovementConfig.NoclipFlyEnabled and "[ ON ]" or "[ OFF ]")
        noclipFlyButton.TextColor3 = MovementConfig.NoclipFlyEnabled and Blue or TextColor
    end
end

local function restoreNoclipParts()
    for part, originalCanCollide in pairs(noclipOriginalStates) do
        if part and part.Parent then
            part.CanCollide = originalCanCollide
        end
        noclipOriginalStates[part] = nil
    end
end

local function updateNoclip()
    local character = LocalPlayer.Character
    if not isNoclipActive() then
        restoreNoclipParts()
        return
    end
    if not character then return end

    for _, descendant in ipairs(character:GetDescendants()) do
        if descendant:IsA("BasePart") then
            if noclipOriginalStates[descendant] == nil then
                noclipOriginalStates[descendant] = descendant.CanCollide
            end
            descendant.CanCollide = false
        end
    end
end

local function setFlyEnabled(enabled)
    MovementConfig.FlyEnabled = enabled
    if not isFlyActive() then
        removeFlyMovers()
        local _, humanoid = getLocalCharacterParts()
        if humanoid then
            humanoid.AutoRotate = true
            humanoid.PlatformStand = false
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
    refreshMovementButtons()
end

local function setNoclipEnabled(enabled)
    MovementConfig.NoclipEnabled = enabled
    if not isNoclipActive() then restoreNoclipParts() end
    refreshMovementButtons()
end

local function setNoclipFlyEnabled(enabled)
    MovementConfig.NoclipFlyEnabled = enabled
    if not isFlyActive() then
        removeFlyMovers()
        local _, humanoid = getLocalCharacterParts()
        if humanoid then
            humanoid.AutoRotate = true
            humanoid.PlatformStand = false
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
    if not isNoclipActive() then restoreNoclipParts() end
    refreshMovementButtons()
end

local function ensureFlyMovers(root, humanoid)
    if flyRoot == root and flyVelocity and flyGyro then return end
    removeFlyMovers()
    flyRoot = root

    -- Body movers are used for compatibility with older executor environments.
    flyVelocity = Instance.new("BodyVelocity")
    flyVelocity.Name = "ParrotHub_FlyVelocity"
    flyVelocity.MaxForce = Vector3.new(1000000000, 1000000000, 1000000000)
    flyVelocity.P = 50000
    flyVelocity.Velocity = Vector3.zero
    flyVelocity.Parent = root

    flyGyro = Instance.new("BodyGyro")
    flyGyro.Name = "ParrotHub_FlyGyro"
    flyGyro.MaxTorque = Vector3.new(1000000000, 1000000000, 1000000000)
    flyGyro.P = 50000
    flyGyro.D = 1500
    flyGyro.CFrame = root.CFrame
    flyGyro.Parent = root

    humanoid.AutoRotate = false
    humanoid.PlatformStand = false
    humanoid:ChangeState(Enum.HumanoidStateType.Physics)
end

local function updateMovement(deltaTime)
    local humanoid = trackCurrentHumanoid()
    if not humanoid or not originalMovementStats then
        removeFlyMovers()
        return
    end

    if MovementConfig.CustomSpeedEnabled then
        humanoid.WalkSpeed = MovementConfig.WalkSpeed
    else
        humanoid.WalkSpeed = originalMovementStats.WalkSpeed
    end

    if MovementConfig.CustomJumpEnabled then
        humanoid.UseJumpPower = true
        humanoid.JumpPower = MovementConfig.JumpPower
    else
        humanoid.UseJumpPower = originalMovementStats.UseJumpPower
        humanoid.JumpPower = originalMovementStats.JumpPower
        humanoid.JumpHeight = originalMovementStats.JumpHeight
    end

    if not isFlyActive() then return end

    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local camera = workspace.CurrentCamera
    if not root or not camera then
        removeFlyMovers()
        return
    end

    ensureFlyMovers(root, humanoid)

    local cameraCFrame = camera.CFrame
    local direction = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction = direction + cameraCFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction = direction - cameraCFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction = direction + cameraCFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction = direction - cameraCFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction = direction + Vector3.yAxis end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
        or UserInputService:IsKeyDown(Enum.KeyCode.C) then
        direction = direction - Vector3.yAxis
    end

    if direction.Magnitude > 0 then direction = direction.Unit end
    local targetVelocity = direction * MovementConfig.FlySpeed
    local dt = math.clamp(deltaTime or (1 / 60), 0, 0.1)
    local alpha = math.clamp(dt * 12, 0, 1)
    flyCurrentVelocity = flyCurrentVelocity:Lerp(targetVelocity, alpha)

    flyVelocity.Velocity = flyCurrentVelocity
    flyGyro.CFrame = CFrame.lookAt(root.Position, root.Position + cameraCFrame.LookVector)
    if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
        humanoid:ChangeState(Enum.HumanoidStateType.Physics)
    end
end

createLabel(movementPage, "MOVEMENT CONTROLS")
createToggle(movementPage, "Custom WalkSpeed", MovementConfig.CustomSpeedEnabled, function(value)
    MovementConfig.CustomSpeedEnabled = value
end)
createSlider(
    movementPage, "WalkSpeed", 0, 200, 1,
    function() return MovementConfig.WalkSpeed end,
    function(value) MovementConfig.WalkSpeed = value end,
    function(value) return string.format("%d", value) end
)
createToggle(movementPage, "Custom Jump Strength", MovementConfig.CustomJumpEnabled, function(value)
    MovementConfig.CustomJumpEnabled = value
end)
createSlider(
    movementPage, "Jump Strength", 0, 200, 1,
    function() return MovementConfig.JumpPower end,
    function(value) MovementConfig.JumpPower = value end,
    function(value) return string.format("%d", value) end
)
createToggle(movementPage, "Infinite Jump", MovementConfig.InfiniteJumpEnabled, function(value)
    MovementConfig.InfiniteJumpEnabled = value
end)

createLabel(movementPage, "FLIGHT")
flyEnabledButton = createButton(movementPage, "Fly  [ OFF ]", function()
    setFlyEnabled(not MovementConfig.FlyEnabled)
end)
createSlider(
    movementPage, "Fly Speed", 10, 300, 1,
    function() return MovementConfig.FlySpeed end,
    function(value) MovementConfig.FlySpeed = value end,
    function(value) return string.format("%d", value) end
)
flyKeyButton = createButton(movementPage, "Fly toggle key: " .. MovementConfig.FlyKey.Name, function()
    waitingForFlyKey = true
    flyKeyButton.Text = "Press a keyboard key..."
    flyKeyButton.TextColor3 = Blue
end)

createLabel(movementPage, "NOCLIP")
noclipEnabledButton = createButton(movementPage, "Noclip  [ OFF ]", function()
    setNoclipEnabled(not MovementConfig.NoclipEnabled)
end)
noclipFlyButton = createButton(movementPage, "NoclipFly  [ OFF ]", function()
    setNoclipFlyEnabled(not MovementConfig.NoclipFlyEnabled)
end)

createLabel(movementPage, "WASD move relative to camera | Space up | Ctrl / Shift / C down.")
createLabel(movementPage, "Noclip disables character-part collisions. NoclipFly combines flight + noclip.")

local movementInputConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if waitingForFlyKey then
        if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
            MovementConfig.FlyKey = input.KeyCode
            waitingForFlyKey = false
            flyKeyButton.Text = "Fly toggle key: " .. input.KeyCode.Name
            flyKeyButton.TextColor3 = TextColor
        end
        return
    end
    if not gameProcessed and input.UserInputType == Enum.UserInputType.Keyboard
        and input.KeyCode == MovementConfig.FlyKey then
        setFlyEnabled(not MovementConfig.FlyEnabled)
    end
end)

local noclipConnection = RunService.Stepped:Connect(function()
    updateNoclip()
end)

-- JumpRequest works with keyboard, controller, and mobile jump controls.
-- It lets the character jump again even while already airborne.
local infiniteJumpConnection = UserInputService.JumpRequest:Connect(function()
    if not MovementConfig.InfiniteJumpEnabled or isFlyActive() then
        return
    end

    local humanoid = trackCurrentHumanoid()
    if humanoid and humanoid.Health > 0 then
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

--==================================================
-- HOME
--==================================================

local home = createPage("Home")

createLabel(home, "WELCOME TO PARROTHUB")

createButton(home, "Print player information", function()
    print("Player:", LocalPlayer.Name)
    print("User ID:", LocalPlayer.UserId)
end)

createButton(home, "Print character position", function()
    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")

    if root then
        print("Position:", root.Position)
    end
end)

--==================================================
-- SETTINGS
--==================================================

local settings = createPage("Settings")
local waitingForMenuKey = false
local menuKeyButton

createLabel(settings, "INTERFACE SETTINGS")

createLabel(settings, "BLUE THEME ACTIVE")

createToggle(settings, "Extra window border", false, function(enabled)
    mainStroke.Thickness = enabled and 3 or 1.5
end)

createLabel(settings, "MENU TOGGLE")

menuKeyButton = createButton(settings, "Menu toggle key: " .. MenuConfig.ToggleKey.Name, function()
    waitingForMenuKey = true
    menuKeyButton.Text = "Press a keyboard key..."
    menuKeyButton.TextColor3 = Blue
end)

createLabel(settings, "The toggle key shows and hides this window. ESP stays visible while it is hidden.")

local menuInputConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if waitingForMenuKey then
        if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
            MenuConfig.ToggleKey = input.KeyCode
            waitingForMenuKey = false
            menuKeyButton.Text = "Menu toggle key: " .. input.KeyCode.Name
            menuKeyButton.TextColor3 = TextColor
        end
        return
    end

    if input.UserInputType ~= Enum.UserInputType.Keyboard then
        return
    end

    if not gameProcessed and input.KeyCode == MenuConfig.ToggleKey then
        setMenuVisible(not MenuConfig.Visible)
    end
end)

--==================================================
-- INFO
--==================================================

local info = createPage("Info")

createLabel(info, "PARROTHUB INFORMATION")

createButton(info, "Print version", function()
    print("ParrotHub v4.5")
end)

createButton(info, "Print username", function()
    print(LocalPlayer.Name)
end)

--==================================================
-- TABS
--==================================================

createTab("Home", "⌂")
createTab("ESP", "◎")
createTab("Triggerbot", "⌖")
createTab("Aimbot", "◎")
createTab("Movement", "➤")
createTab("Settings", "⚙")
createTab("Info", "ⓘ")

showPage("Home")

--==================================================
-- PLAYER MANAGEMENT
--==================================================

for _, target in ipairs(Players:GetPlayers()) do
    if target ~= LocalPlayer then
        createPlayerESP(target)
    end
end

local playerAddedConnection = Players.PlayerAdded:Connect(function(target)
    createPlayerESP(target)
end)

local playerRemovingConnection = Players.PlayerRemoving:Connect(function(target)
    removePlayerESP(target)
end)

--==================================================
--==================================================
-- PLAYER TRIGGERBOT TARGET CHECK
--==================================================

-- Roblox LocalScripts cannot synthesize a physical mouse-button event.
-- This implementation detects the character directly under the cursor,
-- waits for the configured dwell time, then calls the equipped Tool's
-- supported Activate() method. The Tool must implement its own firing logic.
local PlayerMouse = LocalPlayer:GetMouse()

local function getPlayerUnderMouse()
    local hitPart = PlayerMouse.Target
    if not hitPart then
        return nil, nil, nil, nil
    end

    local character = hitPart:FindFirstAncestorOfClass("Model")
    if not character then
        return nil, nil, nil, nil
    end

    local targetPlayer = Players:GetPlayerFromCharacter(character)
    if not targetPlayer or targetPlayer == LocalPlayer then
        return nil, nil, nil, nil
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or humanoid.Health <= 0 or not root then
        return nil, nil, nil, nil
    end

    return targetPlayer, character, hitPart, root
end

local function resetTriggerTarget()
    TriggerbotConfig.CurrentTarget = nil
    TriggerbotConfig.TargetSince = 0
end

local function updateTriggerbot()
    local camera = workspace.CurrentCamera
    if not camera then
        resetTriggerTarget()
        return
    end

    local mouseLocation = UserInputService:GetMouseLocation()
    local guiInset = GuiService:GetGuiInset()
    local mouseGuiPosition = mouseLocation - guiInset
    fovCircle.Position = UDim2.fromOffset(mouseGuiPosition.X, mouseGuiPosition.Y)
    fovCircle.Visible = TriggerbotConfig.Enabled and TriggerbotConfig.ShowFOV

    if not TriggerbotConfig.Enabled then
        resetTriggerTarget()
        return
    end

    if TriggerbotConfig.RequireActivationButton and not TriggerbotConfig.ActivationHeld then
        resetTriggerTarget()
        return
    end

    local localCharacter = LocalPlayer.Character
    local localHumanoid = localCharacter and localCharacter:FindFirstChildOfClass("Humanoid")
    local localRoot = localCharacter and localCharacter:FindFirstChild("HumanoidRootPart")
    if not localCharacter or not localHumanoid or localHumanoid.Health <= 0 or not localRoot then
        resetTriggerTarget()
        return
    end

    local targetPlayer, targetCharacter, targetPart, targetRoot = getPlayerUnderMouse()
    if not targetPlayer then
        resetTriggerTarget()
        return
    end

    local distance = (targetRoot.Position - localRoot.Position).Magnitude
    if distance > TriggerbotConfig.MaxDistance then
        resetTriggerTarget()
        return
    end

    -- Keep the FOV setting meaningful: the hovered target must also be
    -- within the configured radius around the cursor's screen position.
    local targetScreen, onScreen = camera:WorldToViewportPoint(targetPart.Position)
    if not onScreen or targetScreen.Z <= 0 then
        resetTriggerTarget()
        return
    end

    local targetPoint = Vector2.new(targetScreen.X, targetScreen.Y)
    local cursorPoint = Vector2.new(mouseGuiPosition.X, mouseGuiPosition.Y)
    if (targetPoint - cursorPoint).Magnitude > TriggerbotConfig.FOVRadius then
        resetTriggerTarget()
        return
    end

    local now = os.clock()
    if TriggerbotConfig.CurrentTarget ~= targetPlayer then
        TriggerbotConfig.CurrentTarget = targetPlayer
        TriggerbotConfig.TargetSince = now
        return
    end

    -- Require the cursor to stay on this same player for a short moment.
    if now - TriggerbotConfig.TargetSince < TriggerbotConfig.DwellTime then
        return
    end

    if now - TriggerbotConfig.LastClickTime < TriggerbotConfig.ClickDelay then
        return
    end

    local equippedTool = localCharacter:FindFirstChildOfClass("Tool")
    if not equippedTool then
        return
    end

    local success = pcall(function()
        equippedTool:Activate()
    end)

    if success then
        TriggerbotConfig.LastClickTime = now
    end
end

--==================================================
-- AIMBOT TARGETING (STICKY)
--==================================================

-- The assist keeps its own yaw/pitch state instead of overwriting the camera
-- module's CFrame outright. Player mouse movement is folded into that state,
-- and the state only rotates toward the target at a limited rate, so the pull
-- reads like the mouse drifting onto the player rather than a hard snap.
local aimState = {
    Yaw = nil,
    Pitch = nil,
    Blend = 0,
    LastYaw = nil,
    LastPitch = nil
}

local function wrapDeg(angle)
    angle = angle % 360
    if angle > 180 then
        angle = angle - 360
    end
    return angle
end

local function directionToAngles(direction)
    local unit = direction.Unit
    local yaw = math.deg(math.atan2(-unit.X, -unit.Z))
    local pitch = math.deg(math.asin(math.clamp(unit.Y, -1, 1)))
    return yaw, pitch
end

local function getAimLockPart(character)
    local localCharacter = LocalPlayer.Character
    local localHumanoid = localCharacter and localCharacter:FindFirstChildOfClass("Humanoid")
    local partName = (localHumanoid and localHumanoid.FloorMaterial == Enum.Material.Air)
        and AimbotConfig.LockPartAir or AimbotConfig.LockPart
    return character and (character:FindFirstChild(partName) or character:FindFirstChild("Head"))
end

local function isAimTargetVisible(character, targetPart, camera)
    local origin = camera.CFrame.Position
    local direction = targetPart.Position - origin
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LocalPlayer.Character}
    params.IgnoreWater = true
    local result = workspace:Raycast(origin, direction, params)
    return result == nil or result.Instance:IsDescendantOf(character)
end

-- Returns true plus the lock part and cursor distance when the player is a
-- legal target inside the supplied screen radius.
local function isTargetUsable(player, camera, cursorPoint, radius)
    if player == LocalPlayer then
        return false
    end

    if table.find(AimbotConfig.Blacklist, player.Name) then
        return false
    end

    local character = player.Character
    if not character then
        return false
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end

    if AimbotConfig.AliveCheck and (not humanoid or humanoid.Health <= 0) then
        return false
    end

    if AimbotConfig.TeamCheck and player.Team == LocalPlayer.Team then
        return false
    end

    local targetPart = getAimLockPart(character)
    if not targetPart then
        return false
    end

    local screenPoint, onScreen = camera:WorldToViewportPoint(targetPart.Position)
    if not onScreen or screenPoint.Z <= 0 then
        return false
    end

    local distance = (Vector2.new(screenPoint.X, screenPoint.Y) - cursorPoint).Magnitude
    if distance > radius then
        return false
    end

    if AimbotConfig.WallCheck and not isAimTargetVisible(character, targetPart, camera) then
        return false
    end

    return true, targetPart, distance
end

local function findStickyTarget(camera, cursorPoint)
    local locked = AimbotConfig.LockedPlayer

    if locked then
        local holdRadius = AimbotConfig.FOV
            + (AimbotConfig.Sticky and AimbotConfig.Stickiness or 0)

        local stillValid, _, lockedDistance =
            isTargetUsable(locked, camera, cursorPoint, holdRadius)

        if stillValid then
            -- Only surrender the lock to a clearly better target.
            local margin = AimbotConfig.Sticky and AimbotConfig.SwitchMargin or 0
            if margin > 0 then
                for _, player in ipairs(Players:GetPlayers()) do
                    if player ~= locked then
                        local usable, _, distance =
                            isTargetUsable(player, camera, cursorPoint, AimbotConfig.FOV)

                        if usable and distance + margin < lockedDistance then
                            return player
                        end
                    end
                end
            end

            return locked
        end

        AimbotConfig.LockedPlayer = nil
    end

    local bestPlayer = nil
    local bestDistance = math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        local usable, _, distance =
            isTargetUsable(player, camera, cursorPoint, AimbotConfig.FOV)

        if usable and distance < bestDistance then
            bestPlayer = player
            bestDistance = distance
        end
    end

    return bestPlayer
end

local function updateAimbot(deltaTime)
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end

    local dt = math.clamp(deltaTime or (1 / 60), 0, 0.1)

    local mousePosition = UserInputService:GetMouseLocation()
    local inset = GuiService:GetGuiInset()
    -- ScreenGui.IgnoreGuiInset is true, so the visual circle must use the
    -- raw screen mouse coordinate. Only target/viewport comparisons subtract
    -- the top-left GUI inset.
    local cursorPoint = mousePosition - inset

    aimFovCircle.Position = UDim2.fromOffset(mousePosition.X, mousePosition.Y)
    aimFovCircle.Size = UDim2.fromOffset(AimbotConfig.FOV * 2, AimbotConfig.FOV * 2)
    aimFovCircle.Visible = AimbotConfig.Enabled and AimbotConfig.ShowFOV

    local currentYaw, currentPitch = directionToAngles(camera.CFrame.LookVector)

    -- Track how far the player moved the camera themselves this frame so the
    -- assist can ride on top of their input instead of overriding it.
    local userDYaw, userDPitch = 0, 0
    if aimState.LastYaw then
        userDYaw = wrapDeg(currentYaw - aimState.LastYaw)
        userDPitch = currentPitch - aimState.LastPitch
    end
    aimState.LastYaw = currentYaw
    aimState.LastPitch = currentPitch

    local shouldAim = AimbotConfig.Enabled
        and (AimbotConfig.Toggle and AimbotConfig.IsAiming
            or (not AimbotConfig.Toggle and AimbotConfig.HoldingKeybind))

    if not shouldAim then
        AimbotConfig.LockedPlayer = nil
        aimState.Blend = math.max(0, aimState.Blend - dt / math.max(AimbotConfig.ReleaseFade, 0.01))

        if aimState.Blend <= 0 or not aimState.Yaw then
            aimState.Blend = 0
            aimState.Yaw = nil
            aimState.Pitch = nil
            aimFovStroke.Color = AimbotConfig.FOVColorUnlocked
            return
        end
    else
        aimState.Blend = math.min(1, aimState.Blend + dt / math.max(AimbotConfig.AimFade, 0.01))

        if not aimState.Yaw then
            aimState.Yaw = currentYaw
            aimState.Pitch = currentPitch
        end

        -- Fold the player's own mouse movement into the assisted orientation.
        aimState.Yaw = aimState.Yaw + userDYaw
        aimState.Pitch = math.clamp(aimState.Pitch + userDPitch, -89, 89)

        local targetPlayer = findStickyTarget(camera, cursorPoint)
        AimbotConfig.LockedPlayer = targetPlayer
        aimFovStroke.Color = targetPlayer and AimbotConfig.FOVColorLocked or AimbotConfig.FOVColorUnlocked

        if targetPlayer then
            local targetPart = getAimLockPart(targetPlayer.Character)

            if targetPart then
                local velocity = targetPart.AssemblyLinearVelocity
                local predictedPosition = targetPart.Position + Vector3.new(
                    velocity.X * AimbotConfig.PredictionX * 0.001,
                    velocity.Y * AimbotConfig.PredictionY * 0.001,
                    velocity.Z * AimbotConfig.PredictionX * 0.001
                )

                local offset = predictedPosition - camera.CFrame.Position
                if offset.Magnitude > 0.01 then
                    local desiredYaw, desiredPitch = directionToAngles(offset)

                    local yawOffset = wrapDeg(desiredYaw - aimState.Yaw)
                    local pitchOffset = desiredPitch - aimState.Pitch

                    local response = 1 - math.exp(-dt * (60 / math.max(AimbotConfig.Smoothness, 0.1)))
                    local maxStep = math.max(AimbotConfig.MaxTurnSpeed, 1) * dt

                    aimState.Yaw = aimState.Yaw + math.clamp(yawOffset * response, -maxStep, maxStep)
                    aimState.Pitch = math.clamp(
                        aimState.Pitch + math.clamp(pitchOffset * response, -maxStep, maxStep),
                        -89, 89
                    )
                end
            end
        end
    end

    local blend = aimState.Blend
    if blend <= 0 or not aimState.Yaw then
        return
    end

    local finalYaw = currentYaw + wrapDeg(aimState.Yaw - currentYaw) * blend
    local finalPitch = currentPitch + (aimState.Pitch - currentPitch) * blend

    camera.CFrame = CFrame.new(camera.CFrame.Position)
        * CFrame.fromOrientation(math.rad(finalPitch), math.rad(finalYaw), 0)
end

-- Run after the default camera module so the assist is applied to the
-- orientation the module produced this frame.
RunService:BindToRenderStep(
    "ParrotHubAimbot",
    Enum.RenderPriority.Camera.Value + 1,
    updateAimbot
)

--==================================================
-- RENDER LOOP
--==================================================

local renderConnection = RunService.RenderStepped:Connect(function(deltaTime)
    local camera = workspace.CurrentCamera
    if not camera then return end

    for target, objects in pairs(ESPObjects) do
        if target.Parent == Players then
            updatePlayerESP(target, objects, camera)
        else
            removePlayerESP(target)
        end
    end

    updateTriggerbot()
    updateMovement(deltaTime)
end)

--==================================================
-- CLEANUP
--==================================================

local function cleanup()
    renderConnection:Disconnect()
    playerAddedConnection:Disconnect()
    playerRemovingConnection:Disconnect()
    triggerInputConnection:Disconnect()
    triggerInputEndedConnection:Disconnect()
    aimInputBeganConnection:Disconnect()
    aimInputEndedConnection:Disconnect()
    movementInputConnection:Disconnect()
    noclipConnection:Disconnect()
    infiniteJumpConnection:Disconnect()
    menuInputConnection:Disconnect()
    RunService:UnbindFromRenderStep("ParrotHubAimbot")
    MovementConfig.InfiniteJumpEnabled = false
    MovementConfig.FlyEnabled = false
    MovementConfig.NoclipEnabled = false
    MovementConfig.NoclipFlyEnabled = false
    removeFlyMovers()
    restoreNoclipParts()
    local _, currentHumanoid = getLocalCharacterParts()
    if currentHumanoid then
        currentHumanoid.AutoRotate = true
        currentHumanoid.PlatformStand = false
    end
    restoreMovementStats()
    for _, connection in ipairs(sliderConnections) do
        connection:Disconnect()
    end
    gui:Destroy()
end

close.MouseButton1Click:Connect(cleanup)

--==================================================
-- OPENING ANIMATION
--==================================================

main.Size = UDim2.fromOffset(0, 0)

TweenService:Create(
    main,
    TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
    {Size = UDim2.fromOffset(550, 390)}
):Play()

print("[PARROTHUB] ParrotHub v4.5 loaded!")
