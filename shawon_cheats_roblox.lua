-- WrenchMenu.lua (Rayfield build)
-- Tabs: Main (aimbot) / Visuals (esp) / Extra (movement)
-- Silent aim backend = your original module hooks, gated by Config.SilentAim.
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
    InstantLock = false,
    LockKey = "Right Mouse", -- Right Mouse | Always On | Q | E | F | C | V | Left Alt
    TeamCheck = false,
    WallCheck = false,
    UniSilent = false,
    UniMethod = "Raycast", -- Raycast | FindPartOnRay | Mouse | CameraRay

    -- visuals
    Esp = false,
    PlayersOnly = true,
    MaxDistance = 400, -- studs; uncalibrated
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
-- Rayfield (your URL first, official mirror as fallback)
----------------------------------------------------------------------
local Rayfield
do
    local urls = {
        "https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/source.lua",
        "https://sirius.menu/rayfield",
    }
    for _, url in ipairs(urls) do
        local ok, lib = pcall(function() return loadstring(game:HttpGet(url))() end)
        if ok and type(lib) == "table" then
            Rayfield = lib
            break
        end
        warn("[Wrench] Rayfield load failed from " .. url .. ": " .. tostring(lib))
    end
    if not Rayfield then
        getgenv().WrenchLoaded = false -- allow re-execute
        error("[Wrench] could not load Rayfield from any source", 0)
    end
end
stage("rayfield loaded")

-- own ScreenGui for Highlight instances
local overlay = Instance.new("ScreenGui")
overlay.Name = "WrenchOverlay"
overlay.ResetOnSpawn = false
if not pcall(function() overlay.Parent = (gethui and gethui()) or game:GetService("CoreGui") end) then
    overlay.Parent = lplr:WaitForChild("PlayerGui")
end

----------------------------------------------------------------------
-- Targeting (shared by silent aim, magnet, instant lock, esp target)
----------------------------------------------------------------------
local function isTeammate(entity)
    local pl = plrs:GetPlayerFromCharacter(entity)
    if not pl or lplr.Team == nil then return false end
    return pl.Team == lplr.Team
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.IgnoreWater = true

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
-- UI toggle references (silent aim failure flips its toggle back off)
----------------------------------------------------------------------
local toggles = {}

----------------------------------------------------------------------
-- Silent aim backend (unchanged logic; isolated in pcall)
----------------------------------------------------------------------
local silentReady = true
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
        -- `shooting` is true only for the duration of the FireServer call that fires the shot.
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
    if not ok then
        warn("[Wrench] silent aim backend failed to install: " .. tostring(err))
        Config.SilentAim = false
        if toggles.SilentAim then toggles.SilentAim:Set(false) end
        Rayfield:Notify({ Title = "Wrench", Content = "Silent aim backend failed to install (see console)", Duration = 6 })
    end
    stage("silent aim backend install finished, ok=" .. tostring(ok))
end

runs.Heartbeat:Connect(function()
    if Config.SilentAim and not silentInstalled then installSilent() end
end)
stage("targeting + silent aim defined")

----------------------------------------------------------------------
-- Silent Aim 2 (Universal), unchanged logic
----------------------------------------------------------------------
local uniAvailable = type(hookmetamethod) == "function"
    and type(getnamecallmethod) == "function"
    and type(setnamecallmethod) == "function"
    and type(checkcaller) == "function"
local uniBusy = false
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
-- Instant lock + magnet
-- Bound to the render step just after the camera script, so the game's own camera
-- update can't overwrite the aim in the same frame.
----------------------------------------------------------------------
local LOCK_KEYS = {
    ["Right Mouse"] = { ut = Enum.UserInputType.MouseButton2 },
    ["Q"] = { kc = Enum.KeyCode.Q },
    ["E"] = { kc = Enum.KeyCode.E },
    ["F"] = { kc = Enum.KeyCode.F },
    ["C"] = { kc = Enum.KeyCode.C },
    ["V"] = { kc = Enum.KeyCode.V },
    ["Left Alt"] = { kc = Enum.KeyCode.LeftAlt },
}
local lockHeld = false

local function matchesLock(i)
    local spec = LOCK_KEYS[Config.LockKey]
    if not spec then return false end
    if spec.ut then return i.UserInputType == spec.ut end
    return i.KeyCode == spec.kc
end

uis.InputBegan:Connect(function(i)
    if matchesLock(i) and not uis:GetFocusedTextBox() then lockHeld = true end
end)
uis.InputEnded:Connect(function(i)
    if matchesLock(i) then lockHeld = false end
end)
uis.WindowFocusReleased:Connect(function() lockHeld = false end)

local FOV = Drawing.new("Circle")
FOV.Color = Color3.fromRGB(255, 255, 255)
FOV.Thickness = 1
FOV.Filled = false

pcall(function() runs:UnbindFromRenderStep("WrenchAim") end)
runs:BindToRenderStep("WrenchAim", Enum.RenderPriority.Camera.Value + 1, function()
    cam = workspace.CurrentCamera
    FOV.Position = cam.ViewportSize / 2
    FOV.Radius = Config.FOVRadius
    FOV.Visible = Config.ShowFOV

    local lockOn = Config.InstantLock and (Config.LockKey == "Always On" or lockHeld)
    if lockOn or Config.Magnet then
        local t = findTarget()
        if t then
            local pos = cam.CFrame.Position
            if (t.Position - pos).Magnitude > 1e-3 then
                local goal = CFrame.lookAt(pos, t.Position)
                if lockOn then
                    cam.CFrame = goal
                else
                    cam.CFrame = cam.CFrame:Lerp(goal, Config.MagnetStrength)
                end
            end
        end
    end
end)

----------------------------------------------------------------------
-- UI (Rayfield)
----------------------------------------------------------------------
local Window = Rayfield:CreateWindow({
    Name = "Wrench :3",
    LoadingTitle = "Wrench",
    LoadingSubtitle = "uwu",
    ToggleUIKeybind = "RightShift",
    ConfigurationSaving = { Enabled = false },
    Discord = { Enabled = false },
    KeySystem = false,
})

local function addToggle(tab, text, key, available)
    local t
    t = tab:CreateToggle({
        Name = text,
        CurrentValue = Config[key],
        Flag = "T_" .. key,
        Callback = function(v)
            if v and available and not available() then
                Config[key] = false
                Rayfield:Notify({ Title = "Wrench", Content = text .. " is unavailable in this executor/game", Duration = 5 })
                if t then task.defer(function() t:Set(false) end) end
                return
            end
            Config[key] = v
        end,
    })
    toggles[key] = t
end

local function addCycle(tab, text, key, options, onChange)
    tab:CreateDropdown({
        Name = text,
        Options = options,
        CurrentOption = { Config[key] },
        MultipleOptions = false,
        Flag = "D_" .. key,
        Callback = function(o)
            Config[key] = (type(o) == "table") and o[1] or o
            if onChange then onChange() end
        end,
    })
end

local function addSlider(tab, text, key, min, max, step, suffix)
    tab:CreateSlider({
        Name = text,
        Range = { min, max },
        Increment = step,
        Suffix = suffix or "",
        CurrentValue = Config[key],
        Flag = "S_" .. key,
        Callback = function(v) Config[key] = v end,
    })
end

local function addColor(tab, text, key)
    tab:CreateColorPicker({
        Name = text,
        Color = Config[key],
        Flag = "C_" .. key,
        Callback = function(c) Config[key] = c end,
    })
end

local mainTab = Window:CreateTab("Main", 4483362458)
local visTab = Window:CreateTab("Visuals", 4483362458)
local extraTab = Window:CreateTab("Extra", 4483362458)

mainTab:CreateSection("Aimbot")
addToggle(mainTab, "Silent Aim", "SilentAim", function() return silentReady end)
addToggle(mainTab, "Instant Lock", "InstantLock")
addCycle(mainTab, "Lock Key", "LockKey",
    { "Right Mouse", "Always On", "Q", "E", "F", "C", "V", "Left Alt" },
    function() lockHeld = false end)
addToggle(mainTab, "Magnet Lite", "Magnet")
addToggle(mainTab, "Team Check", "TeamCheck")
addToggle(mainTab, "Wall Check", "WallCheck")
addToggle(mainTab, "Show Aim FOV", "ShowFOV")
addSlider(mainTab, "FOV", "FOVRadius", 10, 800, 5, "px")

mainTab:CreateSection("Silent Aim 2 (Universal)")
addToggle(mainTab, "Universal Silent Aim", "UniSilent", function() return uniAvailable end)
addCycle(mainTab, "Universal Method", "UniMethod", { "Raycast", "FindPartOnRay", "Mouse", "CameraRay" })

visTab:CreateSection("ESP")
addToggle(visTab, "Enable ESP", "Esp")
addToggle(visTab, "Players Only", "PlayersOnly")
addSlider(visTab, "Max Distance", "MaxDistance", 50, 2000, 50, "studs")
addToggle(visTab, "ESP Line", "Line")
addCycle(visTab, "Line Position", "LinePos", { "Top", "Bottom", "Side" })
addColor(visTab, "Line Color", "LineColor")
addToggle(visTab, "ESP Box", "Box")
addCycle(visTab, "Box Type", "BoxType", { "2D", "Corner", "Filled" })
addColor(visTab, "Box Color", "BoxColor")
addToggle(visTab, "ESP Health", "Health")
addCycle(visTab, "Health Position", "HealthPos", { "Left", "Right", "Top", "Bottom" })
addToggle(visTab, "ESP Name", "Name")
addCycle(visTab, "Name Position", "NamePos", { "Top", "Bottom" })
addColor(visTab, "Name Color", "NameColor")
addToggle(visTab, "ESP Skeleton", "Skeleton")
addToggle(visTab, "ESP Target", "Target")
addToggle(visTab, "Highlight Player", "Highlight")

extraTab:CreateSection("Movement")
addToggle(extraTab, "Fly", "Fly")
addSlider(extraTab, "Fly Speed", "FlySpeed", 10, 300, 5)
addToggle(extraTab, "Speed", "Speed")
addSlider(extraTab, "Speed Value", "SpeedValue", 16, 200, 1)
addToggle(extraTab, "No Clip", "Noclip")
stage("ui built")

----------------------------------------------------------------------
-- ESP (Drawing API). Entities = CollectionService tag "Entity".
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

-- Skeleton bones: three sources, tried in order.
--   1. R15 part names   2. R6 part names   3. any Motor6D / Weld / WeldConstraint joint
-- Joint scanning alone was fragile: custom rigs often have no Motor6D, or only accessory welds.
local R15_BONES = {
    { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local R6_BONES = {
    { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
    { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local function collectNamed(entity, set)
    local out = {}
    for _, pair in ipairs(set) do
        local a = entity:FindFirstChild(pair[1], true)
        local b = entity:FindFirstChild(pair[2], true)
        if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
            out[#out + 1] = { a, b }
        end
    end
    return out
end

local function isGear(part)
    return part:FindFirstAncestorOfClass("Accessory") ~= nil or part:FindFirstAncestorOfClass("Tool") ~= nil
end

local function collectJoints(entity)
    local out = {}
    for _, d in ipairs(entity:GetDescendants()) do
        if d:IsA("Motor6D") or d:IsA("Weld") or d:IsA("WeldConstraint") then
            local a, b = d.Part0, d.Part1
            if a and b and a:IsA("BasePart") and b:IsA("BasePart") and not isGear(a) and not isGear(b) then
                out[#out + 1] = { a, b }
            end
        end
    end
    return out
end

local function bonesOf(e, entity)
    local now = os.clock()
    local stale = (e.bones == nil) or (now - e.bonesAt > ((#e.bones > 0) and 3 or 1))
    if not stale then
        for _, b in ipairs(e.bones) do
            if not (b[1].Parent and b[2].Parent) then stale = true; break end
        end
    end
    if stale then
        local bones, mode = collectNamed(entity, R15_BONES), "R15 names"
        if #bones < 4 then
            bones, mode = collectNamed(entity, R6_BONES), "R6 names"
            if #bones < 3 then
                bones, mode = collectJoints(entity), "joints"
            end
        end
        e.bones, e.bonesAt = bones, now
        if e.lastCount ~= #bones then
            e.lastCount = #bones
            if #bones == 0 then
                local names = {}
                for _, c in ipairs(entity:GetChildren()) do
                    if #names < 25 then names[#names + 1] = c.Name end
                end
                print("[Wrench] skeleton: 0 bones for " .. entity.Name .. ", children: " .. table.concat(names, ", "))
            else
                print("[Wrench] skeleton: " .. #bones .. " bones for " .. entity.Name .. " via " .. mode)
            end
        end
    end
    return e.bones
end

local function getHealth(entity)
    local hum = entity:FindFirstChildOfClass("Humanoid")
    if hum then return hum.Health, hum.MaxHealth end
    return nil
end

local WHITE = Color3.fromRGB(255, 255, 255)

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
            e.hl.Parent = overlay
        end
        e.hl.FillColor = Config.BoxColor
        e.hl.OutlineColor = Config.BoxColor
    elseif e.hl then
        e.hl:Destroy(); e.hl = nil
    end

    if Config.Skeleton then
        for _, b in ipairs(bonesOf(e, entity)) do
            local p0, p1 = b[1], b[2]
            if p0.Parent and p1.Parent then
                local a = cam:WorldToViewportPoint(p0.Position)
                local c = cam:WorldToViewportPoint(p1.Position)
                if a.Z > 0 and c.Z > 0 then
                    line(e, Vector2.new(a.X, a.Y), Vector2.new(c.X, c.Y), WHITE)
                end
            end
        end
    end

    local cf, size = entity:GetBoundingBox()
    local half = size / 2
    local centerSp = cam:WorldToViewportPoint(cf.Position)
    if centerSp.Z <= 0 then return end -- keep skeleton lines, skip the rect-based parts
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
        else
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
-- Extra: fly / speed / noclip (unchanged)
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
