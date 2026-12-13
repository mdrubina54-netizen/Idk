-- WrenchMenu.lua
-- Tabs: Main (aimbot) / Visuals (esp) / Extra (movement)
-- Silent aim backend = your original module hooks, now gated by Config.SilentAim.
-- Execute once per session (hooks cannot be unhooked here).

if getgenv().WrenchLoaded then return end
getgenv().WrenchLoaded = true

getgenv().Config = {
    -- aimbot (HitPart / FOVRadius / ShowFOV are yours, unchanged)
    HitPart = "Head",
    FOVRadius = 300,
    ShowFOV = true,
    SilentAim = false,
    Magnet = false,
    MagnetStrength = 0.12, -- uncalibrated, lerp factor per frame
    TeamCheck = false,
    WallCheck = false,
    UniSilent = false,
    UniMethod = "Raycast", -- Raycast | FindPartOnRay | Mouse | CameraRay

    -- visuals
    Esp = false,
    PlayersOnly = true, -- skip non-Player entities (bots/NPCs) in ESP
    MaxDistance = 400, -- studs; uncalibrated, cull ESP past this to cut lag
    Line = false,
    LinePos = "Bottom", -- Top | Bottom | Side
    LineColor = Color3.fromRGB(255, 255, 255),
    Box = false,
    BoxType = "2D", -- 2D | Corner | Filled
    BoxColor = Color3.fromRGB(255, 140, 200),
    Health = false,
    HealthPos = "Left", -- Left | Right | Top | Bottom
    Name = false,
    NamePos = "Top", -- Top | Bottom
    NameColor = Color3.fromRGB(255, 255, 255),
    Skeleton = false,
    Target = false,
    Highlight = false,

    -- extra
    Fly = false,
    FlySpeed = 60,
    Speed = false,
    SpeedValue = 50,
    Noclip = false,
}
local Config = getgenv().Config

local reps = game:GetService("ReplicatedStorage")
local plrs = game:GetService("Players")
local runs = game:GetService("RunService")
local cs = game:GetService("CollectionService")
local uis = game:GetService("UserInputService")
local lplr = plrs.LocalPlayer
local cam = workspace.CurrentCamera

-- load markers: the last "[Wrench] stage" line in the console shows how far the script got
local function stage(name) print("[Wrench] stage: " .. name) end
stage("services ok")

----------------------------------------------------------------------
-- Targeting (your logic, plus alive check; shared by silent aim, magnet, esp target)
----------------------------------------------------------------------
-- Team check uses Player.Team. Entities with no Player (NPCs) or games with no Teams
-- service teams are treated as enemies, because there is nothing to compare.
local function isTeammate(entity)
    local pl = plrs:GetPlayerFromCharacter(entity)
    if not pl or lplr.Team == nil then return false end
    return pl.Team == lplr.Team
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.IgnoreWater = true

-- Ray from the camera to the part. Every tagged entity and the local character are excluded,
-- so only world geometry blocks. CanCollide=false or near-transparent parts are skipped.
local function isVisible(part, ignoreList)
    local origin = cam.CFrame.Position
    for _ = 1, 8 do
        wallParams.FilterDescendantsInstances = ignoreList
        local hit = workspace:Raycast(origin, part.Position - origin, wallParams)
        if not hit then return true end
        local inst = hit.Instance
        if inst.CanCollide == false or inst.Transparency >= 0.9 then
            ignoreList[#ignoreList + 1] = inst
        else
            return false
        end
    end
    return false
end

local function findTarget()
    local center = cam.ViewportSize / 2
    local bestPart, bestDist = nil, Config.FOVRadius
    local tagged = cs:GetTagged("Entity")
    local ignoreList
    for _, entity in ipairs(tagged) do
        if entity == lplr.Character then continue end
        if Config.TeamCheck and isTeammate(entity) then continue end
        local hum = entity:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health <= 0 then continue end
        local part = entity:FindFirstChild(Config.HitPart, true)
        if not part or not part:IsA("BasePart") then continue end
        local sp, onScreen = cam:WorldToViewportPoint(part.Position)
        if not onScreen then continue end
        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
        if d < bestDist then
            if Config.WallCheck then
                if not ignoreList then
                    ignoreList = table.clone(tagged)
                    if lplr.Character then ignoreList[#ignoreList + 1] = lplr.Character end
                    ignoreList[#ignoreList + 1] = cam
                end
                if not isVisible(part, ignoreList) then continue end
            end
            bestDist, bestPart = d, part
        end
    end
    return bestPart
end

----------------------------------------------------------------------
-- Silent aim backend (isolated in pcall so the menu still loads if the game modules differ)
----------------------------------------------------------------------
local silentReady = true -- becomes false only if the lazy install below fails
local silentInstalled = false
local function installSilent()
    silentInstalled = true
    stage("installing silent aim backend")
    local ok, err = pcall(function()
        local U = require(reps.Modules.Utility)
        local EL = require(reps.Modules.EnumLibrary)
        local GU = require(reps.Modules.GameplayUtility)

        local gok, gun = pcall(function()
            return require(lplr.PlayerScripts.Modules.ItemTypes.Gun)
        end)
        -- `shooting` is true only for the duration of the FireServer call that fires the
        -- actual shot, not for the whole time the SilentAim toggle is on. Forcing
        -- IsFullyAiming / the raycast redirect continuously made the game treat you as
        -- permanently fully-aimed everywhere it checks that, which is what was hiding the
        -- weapon; scoping it to the shot instant keeps the viewmodel normal otherwise.
        local shooting = false

        if gok and gun and gun.IsFullyAiming then
            local origAiming = gun.IsFullyAiming
            gun.IsFullyAiming = function(...)
                if shooting then return true end
                return origAiming(...)
            end
        end

        local function CFD(origin, part)
            local cf = part.CFrame
            local d = {}
            d[utf8.char(1)] = {
                [utf8.char(0)] = U:EncodeCFrame(CFrame.lookAt(origin, part.Position)),
                [utf8.char(1)] = U:EncodeCFrame(cf),
                [utf8.char(2)] = part,
                [utf8.char(3)] = U:EncodeCFrame(cf:ToObjectSpace(CFrame.new(part.Position))),
            }
            return d
        end

        local origRay = GU.GetEntitiesFromRaycast
        GU.GetEntitiesFromRaycast = function(self, envID, params, origin, dir, maxDist, ...)
            if shooting then
                local t = findTarget()
                if t then
                    local dist = (t.Position - origin).Magnitude
                    dir = (t.Position - origin).Unit
                    if dist > maxDist then maxDist = dist + 5 end
                end
            end
            return origRay(self, envID, params, origin, dir, maxDist, ...)
        end

        local UseItem = reps.Remotes.Replication.Fighter.UseItem
        local hook
        hook = hookfunction(UseItem.FireServer, newcclosure(function(self, ...)
            if self == UseItem and Config.SilentAim then
                local objID, enumVal, camdata = ...
                if enumVal == EL:ToEnum("StartShooting") then
                    local root = lplr.Character and lplr.Character:FindFirstChild("HumanoidRootPart")
                    local t = findTarget()
                    if root and t then
                        shooting = true
                        local ok, a, b, c, d = pcall(hook, self, objID, enumVal, CFD(root.Position, t), select(4, ...))
                        shooting = false
                        if not ok then error(a, 0) end
                        return a, b, c, d
                    end
                end
            end
            return hook(self, ...)
        end))
    end)
    silentReady = ok
    if not ok then warn("[Wrench] silent aim backend failed to install: " .. tostring(err)) end
    stage("silent aim backend install finished, ok=" .. tostring(ok))
end

runs.Heartbeat:Connect(function()
    if Config.SilentAim and not silentInstalled then installSilent() end
end)
stage("targeting + silent aim defined")

----------------------------------------------------------------------
-- Silent Aim 2 (Universal): redirects whichever aiming query the game uses.
-- Which method a given game uses is unknown here, so it is selectable:
--   Raycast       workspace:Raycast(origin, direction, params)
--   FindPartOnRay workspace:FindPartOnRay / WithIgnoreList / WithWhitelist
--   Mouse         Mouse.Hit and Mouse.Target
--   CameraRay     Camera:ViewportPointToRay / ScreenPointToRay
-- Hooks install lazily, the first time the toggle is switched on.
----------------------------------------------------------------------
local uniAvailable = type(hookmetamethod) == "function"
    and type(getnamecallmethod) == "function"
    and type(setnamecallmethod) == "function"
    and type(checkcaller) == "function"
local uniBusy = false -- re-entrancy guard: findTarget itself raycasts and indexes
local namecallInstalled, indexInstalled = false, false
local mouse = lplr:GetMouse()
local RAY_METHODS = {
    FindPartOnRay = true,
    FindPartOnRayWithIgnoreList = true,
    FindPartOnRayWithWhitelist = true,
}

local function uniTarget()
    uniBusy = true
    local ok, t = pcall(findTarget)
    uniBusy = false
    if ok then return t end
    return nil
end

local function installNamecall()
    namecallInstalled = true
    local ok, err = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if Config.UniSilent and not uniBusy and (self == workspace or self == workspace.CurrentCamera)
                and not checkcaller() then
                local method = getnamecallmethod()
                local mode = Config.UniMethod
                if self == workspace and mode == "Raycast" and method == "Raycast" then
                    local origin, direction = ...
                    if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" then
                        local t = uniTarget()
                        setnamecallmethod(method)
                        if t then
                            return old(self, origin, (t.Position - origin).Unit * direction.Magnitude, select(3, ...))
                        end
                    end
                elseif self == workspace and mode == "FindPartOnRay" and RAY_METHODS[method] then
                    local ray = ...
                    if typeof(ray) == "Ray" then
                        local t = uniTarget()
                        setnamecallmethod(method)
                        if t then
                            local newRay = Ray.new(ray.Origin, (t.Position - ray.Origin).Unit * ray.Direction.Magnitude)
                            return old(self, newRay, select(2, ...))
                        end
                    end
                elseif self == workspace.CurrentCamera and mode == "CameraRay"
                    and (method == "ViewportPointToRay" or method == "ScreenPointToRay") then
                    local t = uniTarget()
                    setnamecallmethod(method)
                    if t then
                        local o = self.CFrame.Position
                        return Ray.new(o, (t.Position - o).Unit)
                    end
                end
            end
            return old(self, ...)
        end))
    end)
    if not ok then warn("[Wrench] universal namecall hook failed: " .. tostring(err)) end
end

local function installIndex()
    indexInstalled = true
    local ok, err = pcall(function()
        local old
        old = hookmetamethod(game, "__index", newcclosure(function(self, key)
            if Config.UniSilent and Config.UniMethod == "Mouse" and self == mouse and not uniBusy
                and (key == "Hit" or key == "Target") and not checkcaller() then
                local t = uniTarget()
                if t then
                    if key == "Hit" then return CFrame.new(t.Position) end
                    return t
                end
            end
            return old(self, key)
        end))
    end)
    if not ok then warn("[Wrench] universal index hook failed: " .. tostring(err)) end
end

runs.Heartbeat:Connect(function()
    if Config.UniSilent and uniAvailable then
        if not namecallInstalled then installNamecall() end
        if Config.UniMethod == "Mouse" and not indexInstalled then installIndex() end
    end
end)

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------
local C = {
    bg = Color3.fromRGB(24, 22, 32),
    title = Color3.fromRGB(34, 30, 46),
    item = Color3.fromRGB(38, 34, 52),
    bar = Color3.fromRGB(60, 54, 80),
    accent = Color3.fromRGB(255, 140, 200),
    text = Color3.fromRGB(235, 232, 245),
    dim = Color3.fromRGB(160, 155, 180),
}

local function make(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end

local ui = Instance.new("ScreenGui")
ui.Name = "WrenchMenu"
ui.ResetOnSpawn = false
ui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
if not pcall(function() ui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end) then
    ui.Parent = lplr:WaitForChild("PlayerGui")
end

local win = make("Frame", {
    Name = "Window",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(440, 340),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Active = true,
}, ui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, win)

local titleBar = make("TextLabel", {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = C.title,
    BorderSizePixel = 0,
    Text = "  Wrench :3     [RightShift] hide",
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = C.text,
}, win)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, titleBar)

do -- dragging
    local dragging, startMouse, startPos
    titleBar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, startMouse, startPos = true, i.Position, win.Position
        end
    end)
    uis.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - startMouse
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    uis.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

local tabColumn = make("Frame", {
    Position = UDim2.fromOffset(6, 36),
    Size = UDim2.new(0, 96, 1, -42),
    BackgroundTransparency = 1,
}, win)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, tabColumn)

local content = make("Frame", {
    Position = UDim2.fromOffset(108, 36),
    Size = UDim2.new(1, -114, 1, -42),
    BackgroundTransparency = 1,
}, win)

local counters = setmetatable({}, { __mode = "k" })
local function nextOrder(parent)
    local n = (counters[parent] or 0) + 1
    counters[parent] = n
    return n
end

local function item(parent, h)
    local f = make("Frame", {
        Size = UDim2.new(1, -8, 0, h),
        BackgroundColor3 = C.item,
        BorderSizePixel = 0,
        LayoutOrder = nextOrder(parent),
    }, parent)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, f)
    return f
end

local function fullButton(parent, text)
    return make("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.text,
        Text = text,
        AutoButtonColor = false,
    }, parent)
end

local pages, tabButtons = {}, {}
local function selectTab(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabButtons) do
        b.BackgroundColor3 = (n == name) and C.accent or C.item
        b.TextColor3 = (n == name) and C.bg or C.text
    end
end

local function addTab(name)
    local b = make("TextButton", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = C.item,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        Text = name,
        LayoutOrder = nextOrder(tabColumn),
    }, tabColumn)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, b)
    local page = make("ScrollingFrame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, content)
    local layout = make("UIListLayout", {
        Padding = UDim.new(0, 4),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, page)
    pages[name], tabButtons[name] = page, b
    b.MouseButton1Click:Connect(function() selectTab(name) end)
    return page
end

local function addSection(page, text)
    make("TextLabel", {
        Size = UDim2.new(1, -8, 0, 20),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = " " .. text,
        LayoutOrder = nextOrder(page),
    }, page)
end

local function addToggle(page, text, key, available)
    local f = item(page, 28)
    local btn = fullButton(f, "")
    local box = make("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(16, 16),
        BorderSizePixel = 0,
    }, f)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, box)
    local function refresh()
        box.BackgroundColor3 = Config[key] and C.accent or C.bar
        local gated = available and not available()
        btn.Text = "  " .. text .. (gated and "  [unavailable]" or "")
        btn.TextColor3 = gated and C.dim or C.text
    end
    btn.MouseButton1Click:Connect(function()
        Config[key] = not Config[key]
        refresh()
    end)
    refresh()
end

local function addCycle(page, text, key, options)
    local f = item(page, 28)
    local btn = fullButton(f, "")
    local function refresh() btn.Text = "  " .. text .. ": " .. tostring(Config[key]) end
    btn.MouseButton1Click:Connect(function()
        local idx = table.find(options, Config[key]) or 0
        Config[key] = options[idx % #options + 1]
        refresh()
    end)
    refresh()
end

local function slider(parent, text, min, max, step, init, cb)
    local f = item(parent, 38)
    local lbl = make("TextLabel", {
        Position = UDim2.fromOffset(8, 2),
        Size = UDim2.new(1, -16, 0, 18),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local bar = make("Frame", {
        Position = UDim2.fromOffset(8, 24),
        Size = UDim2.new(1, -16, 0, 8),
        BackgroundColor3 = C.bar,
        BorderSizePixel = 0,
    }, f)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
    local fill = make("Frame", {
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
    }, bar)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

    local function set(v, fire)
        v = math.clamp(math.round(v / step) * step, min, max)
        fill.Size = UDim2.fromScale((v - min) / (max - min), 1)
        lbl.Text = text .. ": " .. string.format("%g", v)
        if fire then cb(v) end
    end
    local dragging = false
    local function fromX(x)
        local a = (x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1)
        set(min + (max - min) * math.clamp(a, 0, 1), true)
    end
    bar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            fromX(i.Position.X)
        end
    end)
    uis.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            fromX(i.Position.X)
        end
    end)
    uis.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    set(init, false)
    return function(v) set(v, false) end
end

local function addSlider(page, text, key, min, max, step)
    slider(page, text, min, max, step, Config[key], function(v) Config[key] = v end)
end

-- color dialog (HSV sliders), docked to the right of the window
local dlg = make("Frame", {
    Position = UDim2.new(1, 6, 0, 30),
    Size = UDim2.fromOffset(200, 206),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Visible = false,
}, win)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, dlg)
make("UIListLayout", {
    Padding = UDim.new(0, 4),
    SortOrder = Enum.SortOrder.LayoutOrder,
    HorizontalAlignment = Enum.HorizontalAlignment.Center,
}, dlg)
make("UIPadding", { PaddingTop = UDim.new(0, 4) }, dlg)

local dlgTitle = make("TextLabel", {
    Size = UDim2.new(1, -8, 0, 22),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = C.accent,
    Text = "Color",
    LayoutOrder = nextOrder(dlg),
}, dlg)
local preview = item(dlg, 18)

local curKey, curSwatch
local hv, sv, vv = 0, 0, 1
local function push()
    local c = Color3.fromHSV(hv, sv, vv)
    preview.BackgroundColor3 = c
    if curKey then Config[curKey] = c end
    if curSwatch then curSwatch.BackgroundColor3 = c end
end
local setH = slider(dlg, "Hue", 0, 1, 0.01, 0, function(v) hv = v; push() end)
local setS = slider(dlg, "Saturation", 0, 1, 0.01, 0, function(v) sv = v; push() end)
local setV = slider(dlg, "Value", 0, 1, 0.01, 1, function(v) vv = v; push() end)
do
    local closeItem = item(dlg, 24)
    local closeBtn = fullButton(closeItem, "  close")
    closeBtn.MouseButton1Click:Connect(function()
        dlg.Visible = false
        curKey, curSwatch = nil, nil
    end)
end

local function openColor(label, key, swatch)
    local h, s, v = Config[key]:ToHSV()
    hv, sv, vv = h, s, v
    setH(h); setS(s); setV(v)
    curKey, curSwatch = key, swatch
    dlgTitle.Text = label
    preview.BackgroundColor3 = Config[key]
    dlg.Visible = true
end

local function addColor(page, text, key)
    local f = item(page, 28)
    local btn = fullButton(f, "  " .. text)
    local swatch = make("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(26, 16),
        BackgroundColor3 = Config[key],
        BorderSizePixel = 0,
    }, f)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, swatch)
    btn.MouseButton1Click:Connect(function() openColor(text, key, swatch) end)
end

-- tabs
local mainPage = addTab("Main")
local visPage = addTab("Visuals")
local extraPage = addTab("Extra")

addSection(mainPage, "Aimbot")
addToggle(mainPage, "Silent Aim", "SilentAim", function() return silentReady end)
addToggle(mainPage, "Magnet Lite", "Magnet")
addToggle(mainPage, "Team Check", "TeamCheck")
addToggle(mainPage, "Wall Check", "WallCheck")
addToggle(mainPage, "Show Aim FOV", "ShowFOV")
addSlider(mainPage, "FOV", "FOVRadius", 10, 800, 5)

addSection(mainPage, "Silent Aim 2 (Universal)")
addToggle(mainPage, "Universal Silent Aim", "UniSilent", function() return uniAvailable end)
addCycle(mainPage, "Universal Method", "UniMethod", { "Raycast", "FindPartOnRay", "Mouse", "CameraRay" })

addSection(visPage, "ESP")
addToggle(visPage, "Enable ESP", "Esp")
addToggle(visPage, "Players Only", "PlayersOnly")
addSlider(visPage, "Max Distance", "MaxDistance", 50, 2000, 50)
addToggle(visPage, "ESP Line", "Line")
addCycle(visPage, "Line Position", "LinePos", { "Top", "Bottom", "Side" })
addColor(visPage, "Line Color", "LineColor")
addToggle(visPage, "ESP Box", "Box")
addCycle(visPage, "Box Type", "BoxType", { "2D", "Corner", "Filled" })
addColor(visPage, "Box Color", "BoxColor")
addToggle(visPage, "ESP Health", "Health")
addCycle(visPage, "Health Position", "HealthPos", { "Left", "Right", "Top", "Bottom" })
addToggle(visPage, "ESP Name", "Name")
addCycle(visPage, "Name Position", "NamePos", { "Top", "Bottom" })
addColor(visPage, "Name Color", "NameColor")
addToggle(visPage, "ESP Skeleton", "Skeleton")
addToggle(visPage, "ESP Target", "Target")
addToggle(visPage, "Highlight Player", "Highlight")

addSection(extraPage, "Movement")
addToggle(extraPage, "Fly", "Fly")
addSlider(extraPage, "Fly Speed", "FlySpeed", 10, 300, 5)
addToggle(extraPage, "Speed", "Speed")
addSlider(extraPage, "Speed Value", "SpeedValue", 16, 200, 1)
addToggle(extraPage, "No Clip", "Noclip")

selectTab("Main")
stage("ui built")

uis.InputBegan:Connect(function(i, processed)
    if not processed and i.KeyCode == Enum.KeyCode.RightShift then
        win.Visible = not win.Visible
    end
end)

----------------------------------------------------------------------
-- FOV circle + magnet
----------------------------------------------------------------------
local FOV = Drawing.new("Circle")
FOV.Color = Color3.fromRGB(255, 255, 255)
FOV.Thickness = 1
FOV.Filled = false

runs.RenderStepped:Connect(function()
    cam = workspace.CurrentCamera
    FOV.Position = cam.ViewportSize / 2
    FOV.Radius = Config.FOVRadius
    FOV.Visible = Config.ShowFOV

    if Config.Magnet then
        local t = findTarget()
        if t then
            local goal = CFrame.lookAt(cam.CFrame.Position, t.Position)
            cam.CFrame = cam.CFrame:Lerp(goal, Config.MagnetStrength)
        end
    end
end)

----------------------------------------------------------------------
-- ESP (Drawing API). Entities = CollectionService tag "Entity", same as your targeting.
-- Everything in Visuals is gated by Enable ESP.
----------------------------------------------------------------------
local pool = {}

local function newEntry()
    local e = { lines = {}, used = 0 }
    e.fill = Drawing.new("Square")
    e.fill.Filled = true
    e.fill.Transparency = 0.35
    e.hpBack = Drawing.new("Square")
    e.hpBack.Filled = true
    e.hpBack.Color = Color3.fromRGB(0, 0, 0)
    e.hpBack.Transparency = 0.6
    e.hpBar = Drawing.new("Square")
    e.hpBar.Filled = true
    e.name = Drawing.new("Text")
    e.name.Center = true
    e.name.Outline = true
    e.name.Size = 13
    return e
end

local function resetEntry(e)
    for i = 1, e.used do e.lines[i].Visible = false end
    e.used = 0
    e.fill.Visible = false
    e.hpBack.Visible = false
    e.hpBar.Visible = false
    e.name.Visible = false
end

local function destroyEntry(e)
    for _, l in ipairs(e.lines) do l:Remove() end
    e.fill:Remove(); e.hpBack:Remove(); e.hpBar:Remove(); e.name:Remove()
    if e.hl then e.hl:Destroy() end
end

local function line(e, a, b, color)
    e.used += 1
    local l = e.lines[e.used]
    if not l then
        l = Drawing.new("Line")
        l.Thickness = 1
        e.lines[e.used] = l
    end
    l.From, l.To, l.Color, l.Visible = a, b, color, true
end

local function jointsOf(e, entity)
    local now = os.clock()
    -- Re-scan if never scanned, every 2s once something was found, or every frame while
    -- still empty (a freshly spawned character's limbs/joints may not exist yet, so an
    -- early empty scan shouldn't get cached as "no skeleton" for this entity).
    if not e.joints or (#e.joints > 0 and now - e.jointsAt > 2) or #e.joints == 0 then
        local j = {}
        for _, d in ipairs(entity:GetDescendants()) do
            if (d:IsA("Motor6D") or d:IsA("Weld")) and d.Part0 and d.Part1 then j[#j + 1] = d end
        end
        e.joints, e.jointsAt = j, now
    end
    return e.joints
end

-- Humanoid only. If the game keeps health elsewhere the health bar stays hidden.
local function getHealth(entity)
    local hum = entity:FindFirstChildOfClass("Humanoid")
    if hum then return hum.Health, hum.MaxHealth end
    return nil
end

local function drawEntity(entity)
    local e = pool[entity]
    if not e then e = newEntry(); pool[entity] = e end
    resetEntry(e)

    if Config.Highlight then
        if not e.hl then
            e.hl = Instance.new("Highlight")
            e.hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            e.hl.FillTransparency = 0.6
            e.hl.Adornee = entity
            e.hl.Parent = ui
        end
        e.hl.FillColor = Config.BoxColor
        e.hl.OutlineColor = Config.BoxColor
    elseif e.hl then
        e.hl:Destroy(); e.hl = nil
    end

    if Config.Skeleton then
        for _, m in ipairs(jointsOf(e, entity)) do
            local p0, p1 = m.Part0, m.Part1
            if p0 and p1 and p0.Parent and p1.Parent then
                local a = cam:WorldToViewportPoint(p0.Position)
                local b = cam:WorldToViewportPoint(p1.Position)
                if a.Z > 0 and b.Z > 0 then
                    line(e, Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), Color3.fromRGB(255, 255, 255))
                end
            end
        end
    end

    -- Flat 2D screen rect: 3 projections (center, top, right-edge) instead of all 8
    -- AABB corners. Cheaper per entity, and it's a plain rectangle, not a cuboid.
    local cf, size = entity:GetBoundingBox()
    local half = size / 2
    local centerSp = cam:WorldToViewportPoint(cf.Position)
    if centerSp.Z <= 0 then resetEntry(e); return end
    local topSp = cam:WorldToViewportPoint(cf.Position + Vector3.new(0, half.Y, 0))
    local bottomSp = cam:WorldToViewportPoint(cf.Position - Vector3.new(0, half.Y, 0))
    local rightSp = cam:WorldToViewportPoint(cf.Position + cf.RightVector * half.X)

    local minY, maxY = math.min(topSp.Y, bottomSp.Y), math.max(topSp.Y, bottomSp.Y)
    local cx = centerSp.X
    local halfW = math.abs(rightSp.X - cx)
    local minX, maxX = cx - halfW, cx + halfW
    local w, hgt = maxX - minX, maxY - minY

    if Config.Line then
        local vp = cam.ViewportSize
        local from
        if Config.LinePos == "Top" then from = Vector2.new(vp.X / 2, 0)
        elseif Config.LinePos == "Side" then from = Vector2.new(0, vp.Y / 2)
        else from = Vector2.new(vp.X / 2, vp.Y) end
        line(e, from, Vector2.new(cx, (minY + maxY) / 2), Config.LineColor)
    end

    if Config.Box then
        local bt, c = Config.BoxType, Config.BoxColor
        if bt == "Filled" then
            e.fill.Position = Vector2.new(minX, minY)
            e.fill.Size = Vector2.new(w, hgt)
            e.fill.Color = c
            e.fill.Visible = true
        elseif bt == "Corner" then
            local len = math.min(w, hgt) * 0.25
            local function seg(ax, ay, bx, by) line(e, Vector2.new(ax, ay), Vector2.new(bx, by), c) end
            seg(minX, minY, minX + len, minY); seg(minX, minY, minX, minY + len)
            seg(maxX, minY, maxX - len, minY); seg(maxX, minY, maxX, minY + len)
            seg(minX, maxY, minX + len, maxY); seg(minX, maxY, minX, maxY - len)
            seg(maxX, maxY, maxX - len, maxY); seg(maxX, maxY, maxX, maxY - len)
        else -- "2D": plain flat rectangle, four lines
            line(e, Vector2.new(minX, minY), Vector2.new(maxX, minY), c)
            line(e, Vector2.new(maxX, minY), Vector2.new(maxX, maxY), c)
            line(e, Vector2.new(maxX, maxY), Vector2.new(minX, maxY), c)
            line(e, Vector2.new(minX, maxY), Vector2.new(minX, minY), c)
        end
    end

    local extraTop, extraBottom = 0, 0
    if Config.Health then
        local hp, mx = getHealth(entity)
        if hp and mx and mx > 0 then
            local r = math.clamp(hp / mx, 0, 1)
            local pos = Config.HealthPos
            if pos == "Left" or pos == "Right" then
                local x = (pos == "Left") and (minX - 6) or (maxX + 3)
                e.hpBack.Position = Vector2.new(x - 1, minY - 1)
                e.hpBack.Size = Vector2.new(5, hgt + 2)
                e.hpBar.Position = Vector2.new(x, maxY - hgt * r)
                e.hpBar.Size = Vector2.new(3, hgt * r)
            else
                local y = (pos == "Top") and (minY - 8) or (maxY + 4)
                if pos == "Top" then extraTop = 10 else extraBottom = 10 end
                e.hpBack.Position = Vector2.new(minX - 1, y - 1)
                e.hpBack.Size = Vector2.new(w + 2, 5)
                e.hpBar.Position = Vector2.new(minX, y)
                e.hpBar.Size = Vector2.new(w * r, 3)
            end
            e.hpBar.Color = Color3.fromHSV(r * 0.33, 1, 1)
            e.hpBack.Visible = true
            e.hpBar.Visible = true
        end
    end

    if Config.Name then
        local pl = plrs:GetPlayerFromCharacter(entity)
        e.name.Text = pl and pl.DisplayName or entity.Name
        e.name.Color = Config.NameColor
        if Config.NamePos == "Bottom" then
            e.name.Position = Vector2.new(cx, maxY + 2 + extraBottom)
        else
            e.name.Position = Vector2.new(cx, minY - 16 - extraTop)
        end
        e.name.Visible = true
    end
end

local targetLine = Drawing.new("Line")
targetLine.Thickness = 1
targetLine.Color = Color3.fromRGB(255, 80, 120)
local targetDot = Drawing.new("Circle")
targetDot.Radius = 6
targetDot.Thickness = 2
targetDot.Filled = false
targetDot.Color = Color3.fromRGB(255, 80, 120)

runs.RenderStepped:Connect(function()
    local seen = {}
    if Config.Esp then
        local camPos = cam.CFrame.Position
        for _, entity in ipairs(cs:GetTagged("Entity")) do
            if entity ~= lplr.Character and entity:IsA("Model") and entity.Parent then
                local hum = entity:FindFirstChildOfClass("Humanoid")
                local isPlayer = plrs:GetPlayerFromCharacter(entity) ~= nil
                if (not hum or hum.Health > 0) and (not Config.PlayersOnly or isPlayer) then
                    local root = entity:FindFirstChild("HumanoidRootPart") or entity.PrimaryPart
                    if not root or (root.Position - camPos).Magnitude <= Config.MaxDistance then
                        seen[entity] = true
                        drawEntity(entity)
                    end
                end
            end
        end
    end
    for entity, e in pairs(pool) do
        if not seen[entity] then
            destroyEntry(e)
            pool[entity] = nil
        end
    end

    local shown = false
    if Config.Esp and Config.Target then
        local t = findTarget()
        if t then
            local sp = cam:WorldToViewportPoint(t.Position)
            if sp.Z > 0 then
                targetLine.From = cam.ViewportSize / 2
                targetLine.To = Vector2.new(sp.X, sp.Y)
                targetDot.Position = Vector2.new(sp.X, sp.Y)
                shown = true
            end
        end
    end
    targetLine.Visible, targetDot.Visible = shown, shown
end)

----------------------------------------------------------------------
-- Extra: fly / speed / noclip
----------------------------------------------------------------------
local flyBV
local baseWalk

local function clearFly()
    if flyBV then flyBV:Destroy(); flyBV = nil end
end

lplr.CharacterAdded:Connect(function()
    clearFly()
    baseWalk = nil
end)

runs.Heartbeat:Connect(function()
    local char = lplr.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if Config.Fly and root then
        if not flyBV or flyBV.Parent ~= root then
            clearFly()
            flyBV = Instance.new("BodyVelocity")
            flyBV.MaxForce = Vector3.one * 1e9
            flyBV.Velocity = Vector3.zero
            flyBV.Parent = root
        end
        local dir = Vector3.zero
        if not uis:GetFocusedTextBox() then
            local cf = cam.CFrame
            if uis:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector end
            if uis:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector end
            if uis:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
            if uis:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
            if uis:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
            if uis:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
        end
        flyBV.Velocity = (dir.Magnitude > 0) and (dir.Unit * Config.FlySpeed) or Vector3.zero
    else
        clearFly()
    end

    if hum then
        if Config.Speed then
            if baseWalk == nil then baseWalk = hum.WalkSpeed end
            hum.WalkSpeed = Config.SpeedValue
        elseif baseWalk ~= nil then
            hum.WalkSpeed = baseWalk
            baseWalk = nil
        end
    end
end)

runs.Stepped:Connect(function()
    if not Config.Noclip then return end
    local char = lplr.Character
    if not char then return end
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then d.CanCollide = false end
    end
end)
stage("done, all connections live")
