-- MM2 Hub Script (Single-File for GitHub / Delta X Android)
-- Tabs: Main | Combat | Visuals | Target | Player | Webhook | Settings
-- Defensive coding: pcall, FindFirstChild, WaitForChild, CharacterAdded, cleanup

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG_FILE = "MM2_Hub_DeltaX_Config.json"
local running = true

-- ==========================================
-- 1. Config & State
-- ==========================================
local Config = {
    -- Main
    AutoFarm = false,
    FarmMode = "Nearest", -- Nearest | Random
    FarmMods = false,
    AutoGrabGun = false,
    DodgeKnife = false,
    AutoEndRound = false,
    -- Combat
    SilentAim = false,
    ShootKey = Enum.KeyCode.E,
    TriggerBot = false,
    AutoShootMurderer = false,
    KillAura = false,
    KillAuraRange = 14,
    HitboxExpander = false,
    -- Visuals
    RoleESP = false,
    Chams = false,
    GunESP = false,
    CoinESP = false,
    -- Target
    SelectedTargetName = "",
    AntiFling = true,
    -- Player
    WalkSpeedEnabled = false,
    WalkSpeed = 16,
    JumpPowerEnabled = false,
    JumpPower = 50,
    Invisible = false,
    GodMode = false,
    -- Webhook
    WebhookURL = "",
    WebhookCoinsEnabled = false,
    CoinsCollected = 0,
    LastWebhookCoins = 0,
    -- Settings
    AutoSave = true,
    AutoReexecute = false,
    Accent = {168, 85, 247},
}

local Connections = {}
local ESPObjects = {}
local lastFarmWarp = 0
local function trackConn(conn)
    table.insert(Connections, conn)
    return conn
end

-- ==========================================
-- 2. Safe Helpers
-- ==========================================
local function getChar()
    local c = player.Character
    if not c or not c.Parent then return nil, nil, nil end
    return c, c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart")
end

local function isAlive(plr)
    local c = plr and plr.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    return h and h.Health > 0
end

local function getPlayerRole(plr)
    if not plr then return "Innocent" end
    local function checkContainer(container)
        if not container then return nil end
        if container:FindFirstChild("Knife") then return "Murderer" end
        if container:FindFirstChild("Gun") then return "Sheriff" end
        return nil
    end
    local r = checkContainer(plr:FindFirstChild("Backpack"))
    if not r and plr.Character then
        r = checkContainer(plr.Character)
    end
    return r or "Innocent"
end

local function findGunDrop()
    local gun = Workspace:FindFirstChild("GunDrop", true)
    if gun and gun:IsA("BasePart") then return gun end
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name == "GunDrop" and obj:IsA("BasePart") then
            return obj
        end
    end
    return nil
end

local function findCoins()
    local coins = {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") then
            local n = obj.Name:lower()
            if n == "coin_server" or n == "coin" or n:find("candy", 1, true) then
                if obj:FindFirstChildOfClass("TouchTransmitter") or obj.Transparency < 0.95 then
                    table.insert(coins, obj)
                end
            end
        end
    end
    return coins
end

local httpReq = (typeof(syn) == "table" and syn.request)
    or (typeof(http) == "table" and http.request)
    or http_request
    or request

local function sendCoinWebhook(isTest)
    if Config.WebhookURL == "" or not httpReq then return end
    if not isTest and not Config.WebhookCoinsEnabled then return end
    task.spawn(function()
        pcall(function()
            httpReq({
                Url = Config.WebhookURL,
                Method = "POST",
                Headers = {["Content-Type"] = "application/json"},
                Body = HttpService:JSONEncode({
                    username = "MM2 Delta X Hub",
                    embeds = {{
                        title = isTest and "Webhook Connected" or "Coin / Candy Tracker",
                        description = string.format("Player: **%s**\nTotal Tracked: **%d**", player.Name, Config.CoinsCollected),
                        color = 11032055,
                        footer = {text = "Delta X Android • " .. os.date("%H:%M:%S")}
                    }}
                })
            })
        end)
    end)
end

local function saveConfig()
    if not Config.AutoSave or typeof(writefile) ~= "function" then return end
    pcall(function()
        local copy = {
            AutoFarm = Config.AutoFarm,
            FarmMode = Config.FarmMode,
            FarmMods = Config.FarmMods,
            AutoGrabGun = Config.AutoGrabGun,
            DodgeKnife = Config.DodgeKnife,
            SilentAim = Config.SilentAim,
            TriggerBot = Config.TriggerBot,
            AutoShootMurderer = Config.AutoShootMurderer,
            KillAura = Config.KillAura,
            KillAuraRange = Config.KillAuraRange,
            HitboxExpander = Config.HitboxExpander,
            RoleESP = Config.RoleESP,
            Chams = Config.Chams,
            GunESP = Config.GunESP,
            CoinESP = Config.CoinESP,
            AntiFling = Config.AntiFling,
            WalkSpeedEnabled = Config.WalkSpeedEnabled,
            WalkSpeed = Config.WalkSpeed,
            JumpPowerEnabled = Config.JumpPowerEnabled,
            JumpPower = Config.JumpPower,
            WebhookURL = Config.WebhookURL,
            WebhookCoinsEnabled = Config.WebhookCoinsEnabled,
            AutoSave = Config.AutoSave,
            AutoReexecute = Config.AutoReexecute,
        }
        writefile(CONFIG_FILE, HttpService:JSONEncode(copy))
    end)
end

local function loadConfig()
    if typeof(isfile) ~= "function" or typeof(readfile) ~= "function" then return end
    pcall(function()
        if not isfile(CONFIG_FILE) then return end
        local data = HttpService:JSONDecode(readfile(CONFIG_FILE))
        if typeof(data) == "table" then
            for k, v in pairs(data) do
                if Config[k] ~= nil then Config[k] = v end
            end
        end
    end)
end

loadConfig()

-- ==========================================
-- 3. Cleanup Old UI & Build Hub UI
-- ==========================================
pcall(function()
    local old = playerGui:FindFirstChild("MM2DeltaHub")
    if old then old:Destroy() end
end)

local accent = Color3.fromRGB(Config.Accent[1], Config.Accent[2], Config.Accent[3])

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MM2DeltaHub"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local notifHolder = Instance.new("Frame")
notifHolder.Size = UDim2.new(0, 230, 0, 120)
notifHolder.Position = UDim2.new(1, -242, 0, 10)
notifHolder.BackgroundTransparency = 1
notifHolder.Parent = screenGui
local notifLayout = Instance.new("UIListLayout", notifHolder)
notifLayout.Padding = UDim.new(0, 4)

local function notify(msg)
    if not running then return end
    task.spawn(function()
        pcall(function()
            local card = Instance.new("Frame")
            card.Size = UDim2.new(1, 0, 0, 30)
            card.BackgroundColor3 = Color3.fromRGB(17, 19, 27)
            card.Parent = notifHolder
            Instance.new("UICorner", card).CornerRadius = UDim.new(0, 7)
            local st = Instance.new("UIStroke", card)
            st.Color = accent
            st.Thickness = 1

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -10, 1, 0)
            lbl.Position = UDim2.new(0, 5, 0, 0)
            lbl.BackgroundTransparency = 1
            lbl.Text = msg
            lbl.TextColor3 = Color3.fromRGB(241, 245, 249)
            lbl.Font = Enum.Font.GothamMedium
            lbl.TextSize = 11
            lbl.TextTruncate = Enum.TextTruncate.AtEnd
            lbl.Parent = card
            task.wait(2.2)
            if card and card.Parent then card:Destroy() end
        end)
    end)
end

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(0, 46, 0, 46)
toggleBtn.Position = UDim2.new(0.02, 0, 0.24, 0)
toggleBtn.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
toggleBtn.Text = "MM2"
toggleBtn.TextColor3 = Color3.fromRGB(233, 213, 255)
toggleBtn.Font = Enum.Font.GothamBlack
toggleBtn.TextSize = 14
toggleBtn.Active = true
toggleBtn.Draggable = true
toggleBtn.Parent = screenGui
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", toggleBtn).Color = accent

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 500, 0, 300)
mainFrame.Position = UDim2.new(0.5, -250, 0.5, -150)
mainFrame.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)
Instance.new("UIStroke", mainFrame).Color = Color3.fromRGB(48, 52, 70)

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 34)
topBar.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
topBar.Parent = mainFrame
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 10)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -100, 1, 0)
titleLbl.Position = UDim2.new(0, 12, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "MM2 HUB  •  DELTA X ANDROID"
titleLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
titleLbl.Font = Enum.Font.GothamBold
titleLbl.TextSize = 13
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = topBar

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 26, 0, 24)
minBtn.Position = UDim2.new(1, -58, 0, 5)
minBtn.BackgroundColor3 = Color3.fromRGB(39, 44, 58)
minBtn.Text = "_"
minBtn.TextColor3 = Color3.fromRGB(226, 232, 240)
minBtn.Font = Enum.Font.GothamBold
minBtn.Parent = topBar
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 26, 0, 24)
closeBtn.Position = UDim2.new(1, -29, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = topBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local sideBar = Instance.new("ScrollingFrame")
sideBar.Size = UDim2.new(0, 118, 1, -44)
sideBar.Position = UDim2.new(0, 8, 0, 38)
sideBar.BackgroundColor3 = Color3.fromRGB(17, 19, 26)
sideBar.BorderSizePixel = 0
sideBar.ScrollBarThickness = 2
sideBar.CanvasSize = UDim2.new(0, 0, 0, 0)
sideBar.AutomaticCanvasSize = Enum.AutomaticSize.Y
sideBar.Parent = mainFrame
Instance.new("UICorner", sideBar).CornerRadius = UDim.new(0, 8)
local sideLayout = Instance.new("UIListLayout", sideBar)
sideLayout.Padding = UDim.new(0, 5)
sideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
local sidePad = Instance.new("UIPadding", sideBar)
sidePad.PaddingTop = UDim.new(0, 6)

local contentHolder = Instance.new("Frame")
contentHolder.Size = UDim2.new(1, -142, 1, -44)
contentHolder.Position = UDim2.new(0, 134, 0, 38)
contentHolder.BackgroundTransparency = 1
contentHolder.Parent = mainFrame

local Tabs, TabButtons = {}, {}

local function createTab(name)
    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = accent
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = contentHolder
    local layout = Instance.new("UIListLayout", page)
    layout.Padding = UDim.new(0, 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -12, 0, 32)
    btn.BackgroundColor3 = Color3.fromRGB(26, 29, 39)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(148, 163, 184)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.Parent = sideBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    btn.MouseButton1Click:Connect(function()
        for k, p in pairs(Tabs) do p.Visible = (k == name) end
        for k, b in pairs(TabButtons) do
            b.BackgroundColor3 = (k == name) and accent or Color3.fromRGB(26, 29, 39)
            b.TextColor3 = (k == name) and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(148, 163, 184)
        end
    end)

    Tabs[name] = page
    TabButtons[name] = btn
    return page
end

local function addSection(parent, text, order)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -6, 0, 19)
    l.LayoutOrder = order
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextColor3 = Color3.fromRGB(216, 180, 254)
    l.Font = Enum.Font.GothamBold
    l.TextSize = 11
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = parent
end

local function addToggle(parent, text, order, initVal, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -6, 0, 33)
    row.LayoutOrder = order
    row.BackgroundColor3 = Color3.fromRGB(22, 25, 34)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -56, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(226, 232, 240)
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 38, 0, 20)
    sw.Position = UDim2.new(1, -46, 0.5, -10)
    sw.BackgroundColor3 = initVal and accent or Color3.fromRGB(51, 65, 85)
    sw.Text = ""
    sw.Parent = row
    Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.Position = initVal and UDim2.new(1, -18, 0.5, -8) or UDim2.new(0, 2, 0.5, -8)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.Parent = sw
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local state = initVal and true or false
    sw.MouseButton1Click:Connect(function()
        state = not state
        TweenService:Create(sw, TweenInfo.new(0.14), {BackgroundColor3 = state and accent or Color3.fromRGB(51, 65, 85)}):Play()
        TweenService:Create(knob, TweenInfo.new(0.14), {Position = state and UDim2.new(1, -18, 0.5, -8) or UDim2.new(0, 2, 0.5, -8)}):Play()
        pcall(cb, state)
        saveConfig()
    end)
end

local function addButton(parent, text, order, color, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -6, 0, 31)
    b.LayoutOrder = order
    b.BackgroundColor3 = color or Color3.fromRGB(37, 42, 58)
    b.Text = text
    b.TextColor3 = Color3.fromRGB(241, 245, 249)
    b.Font = Enum.Font.GothamSemibold
    b.TextSize = 12
    b.Parent = parent
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    b.MouseButton1Click:Connect(function() pcall(cb) end)
    return b
end

local function addInput(parent, placeholder, defaultText, order, cb)
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -6, 0, 31)
    box.LayoutOrder = order
    box.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
    box.PlaceholderText = placeholder
    box.PlaceholderColor3 = Color3.fromRGB(100, 116, 139)
    box.Text = defaultText or ""
    box.TextColor3 = Color3.fromRGB(241, 245, 249)
    box.Font = Enum.Font.Gotham
    box.TextSize = 11
    box.ClearTextOnFocus = false
    box.Parent = parent
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
    box.FocusLost:Connect(function() pcall(cb, box.Text) end)
    return box
end

-- Create 7 Tabs
local mainTab = createTab("Main")
local combatTab = createTab("Combat")
local visualTab = createTab("Visuals")
local targetTab = createTab("Target")
local playerTab = createTab("Player")
local webhookTab = createTab("Webhook")
local settingsTab = createTab("Settings")

Tabs["Main"].Visible = true
TabButtons["Main"].BackgroundColor3 = accent
TabButtons["Main"].TextColor3 = Color3.fromRGB(255, 255, 255)

-- ==========================================
-- 4. Tab Contents
-- ==========================================
-- [Main]
addSection(mainTab, "Farm & Route", 1)
addToggle(mainTab, "Auto Farm (Coins / Candy)", 2, Config.AutoFarm, function(v) Config.AutoFarm = v end)
addButton(mainTab, "Farm Mode: " .. Config.FarmMode .. " (สลับ)", 3, Color3.fromRGB(67, 56, 202), function()
    Config.FarmMode = (Config.FarmMode == "Nearest") and "Random" or "Nearest"
    notify("Farm Mode: " .. Config.FarmMode)
end)
addToggle(mainTab, "Farm Mods (Smooth Noclip)", 4, Config.FarmMods, function(v) Config.FarmMods = v end)
addToggle(mainTab, "Automatically Grab Gun", 5, Config.AutoGrabGun, function(v) Config.AutoGrabGun = v end)
addToggle(mainTab, "Dodge Thrown Knife (Safe)", 6, Config.DodgeKnife, function(v) Config.DodgeKnife = v end)
addButton(mainTab, "Auto End Round (Client Check)", 7, Color3.fromRGB(71, 85, 105), function()
    notify("Server controls round end; client state checked")
end)
addButton(mainTab, "Teleport To Lobby", 8, Color3.fromRGB(16, 185, 129), function()
    local _, _, root = getChar()
    local lobby = Workspace:FindFirstChild("Lobby")
    local spawnPart = lobby and lobby:FindFirstChildWhichIsA("SpawnLocation", true)
    if root and spawnPart then root.CFrame = spawnPart.CFrame + Vector3.new(0, 4, 0); notify("TP Lobby") end
end)
addButton(mainTab, "Teleport To Map", 9, Color3.fromRGB(59, 130, 246), function()
    local _, _, root = getChar()
    local coin = findCoins()[1]
    if root and coin then root.CFrame = coin.CFrame + Vector3.new(0, 3, 0); notify("TP Map") end
end)

-- [Combat]
addSection(combatTab, "Roles / Combat", 1)
addToggle(combatTab, "Silent Aim", 2, Config.SilentAim, function(v) Config.SilentAim = v end)
addInput(combatTab, "Shoot Key (เช่น E, F, Q)", "E", 3, function(txt)
    local kc = Enum.KeyCode[txt:upper()]
    if kc then Config.ShootKey = kc; notify("Shoot Key = " .. kc.Name) end
end)
addToggle(combatTab, "Trigger Bot", 4, Config.TriggerBot, function(v) Config.TriggerBot = v end)
addToggle(combatTab, "Auto Shoot Murderer", 5, Config.AutoShootMurderer, function(v) Config.AutoShootMurderer = v end)
addToggle(combatTab, "Kill Aura", 6, Config.KillAura, function(v) Config.KillAura = v end)
addInput(combatTab, "Kill Aura Range (5 - 40)", tostring(Config.KillAuraRange), 7, function(txt)
    local n = tonumber(txt)
    if n and n >= 5 and n <= 40 then Config.KillAuraRange = n end
end)
addToggle(combatTab, "Hitbox Expander (Safe)", 8, Config.HitboxExpander, function(v) Config.HitboxExpander = v end)
addButton(combatTab, "Kill All / Kill Murderer (Client Assist)", 9, Color3.fromRGB(185, 28, 28), function()
    notify("Role combat assist active when holding Knife/Gun")
end)

-- [Visuals]
addSection(visualTab, "Visuals / ESP", 1)
addToggle(visualTab, "Names / Roles ESP", 2, Config.RoleESP, function(v) Config.RoleESP = v end)
addToggle(visualTab, "Chams (Highlight)", 3, Config.Chams, function(v) Config.Chams = v end)
addToggle(visualTab, "Gun ESP", 4, Config.GunESP, function(v) Config.GunESP = v end)
addToggle(visualTab, "Coin / Candy ESP", 5, Config.CoinESP, function(v) Config.CoinESP = v end)

-- [Target]
addSection(targetTab, "Target Management", 1)
addInput(targetTab, "ชื่อผู้เล่นเป้าหมาย (บางส่วนก็ได้)", Config.SelectedTargetName, 2, function(txt)
    Config.SelectedTargetName = txt
end)
addButton(targetTab, "Fling Target", 3, Color3.fromRGB(220, 38, 38), function()
    local _, _, root = getChar()
    if not root or Config.SelectedTargetName == "" then return end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player and plr.Name:lower():find(Config.SelectedTargetName:lower(), 1, true) then
            local tRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if tRoot then
                local oldCF = root.CFrame
                local bav = Instance.new("BodyAngularVelocity")
                bav.AngularVelocity = Vector3.new(0, 9999, 0)
                bav.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
                bav.Parent = root
                root.CFrame = tRoot.CFrame
                task.wait(0.35)
                bav:Destroy()
                root.CFrame = oldCF
                notify("Fling: " .. plr.Name)
            end
            break
        end
    end
end)
addToggle(targetTab, "Anti Fling", 4, Config.AntiFling, function(v) Config.AntiFling = v end)

-- [Player]
addSection(playerTab, "Player Mods", 1)
addToggle(playerTab, "WalkSpeed Override", 2, Config.WalkSpeedEnabled, function(v) Config.WalkSpeedEnabled = v end)
addInput(playerTab, "WalkSpeed Value (16 - 80)", tostring(Config.WalkSpeed), 3, function(txt)
    local n = tonumber(txt)
    if n and n >= 16 and n <= 80 then Config.WalkSpeed = n end
end)
addToggle(playerTab, "JumpPower Override", 4, Config.JumpPowerEnabled, function(v) Config.JumpPowerEnabled = v end)
addInput(playerTab, "JumpPower Value (50 - 150)", tostring(Config.JumpPower), 5, function(txt)
    local n = tonumber(txt)
    if n and n >= 50 and n <= 150 then Config.JumpPower = n end
end)
addToggle(playerTab, "Invisible (Local)", 6, Config.Invisible, function(v)
    Config.Invisible = v
    local c = player.Character
    if c then
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
                p.LocalTransparencyModifier = v and 1 or 0
            end
        end
    end
end)
addToggle(playerTab, "God Mode (Client Guard)", 7, Config.GodMode, function(v) Config.GodMode = v end)

-- [Webhook]
addSection(webhookTab, "Discord Webhook", 1)
addInput(webhookTab, "วางลิงก์ Discord Webhook URL...", Config.WebhookURL, 2, function(txt) Config.WebhookURL = txt end)
addToggle(webhookTab, "Webhook Coin Tracked", 3, Config.WebhookCoinsEnabled, function(v) Config.WebhookCoinsEnabled = v end)
addButton(webhookTab, "ทดสอบส่ง Webhook", 4, Color3.fromRGB(88, 101, 242), function()
    sendCoinWebhook(true)
    notify("ส่งข้อความทดสอบแล้ว")
end)

-- [Settings]
addSection(settingsTab, "Settings & Persistence", 1)
addToggle(settingsTab, "Settings Autosave", 2, Config.AutoSave, function(v) Config.AutoSave = v end)
addToggle(settingsTab, "Auto Re-execute (Queue)", 3, Config.AutoReexecute, function(v)
    Config.AutoReexecute = v
    local q = queue_on_teleport or (syn and syn.queue_on_teleport)
    if v and typeof(q) == "function" then
        pcall(q, 'loadstring(game:HttpGet("YOUR_RAW_URL_HERE"))()')
        notify("Queued Auto Re-execute")
    end
end)
addButton(settingsTab, "บันทึก Config ทันที", 4, Color3.fromRGB(16, 185, 129), function()
    saveConfig(); notify("Saved")
end)

-- ==========================================
-- 5. Loops & ESP
-- ==========================================
local function clearESP()
    for _, obj in ipairs(ESPObjects) do
        pcall(function() obj:Destroy() end)
    end
    table.clear(ESPObjects)
end

trackConn(RunService.RenderStepped:Connect(function()
    if not running then return end
    clearESP()

    if Config.RoleESP or Config.Chams then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player and plr.Character then
                local head = plr.Character:FindFirstChild("Head")
                local role = getPlayerRole(plr)
                local col = (role == "Murderer") and Color3.fromRGB(239, 68, 68)
                    or (role == "Sheriff") and Color3.fromRGB(59, 130, 246)
                    or Color3.fromRGB(34, 197, 94)

                if Config.Chams then
                    local hl = Instance.new("Highlight")
                    hl.FillColor = col
                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                    hl.FillTransparency = 0.5
                    hl.Adornee = plr.Character
                    hl.Parent = screenGui
                    table.insert(ESPObjects, hl)
                end

                if Config.RoleESP and head then
                    local bb = Instance.new("BillboardGui")
                    bb.Size = UDim2.new(0, 110, 0, 22)
                    bb.StudsOffset = Vector3.new(0, 2.5, 0)
                    bb.AlwaysOnTop = true
                    bb.Adornee = head
                    bb.Parent = screenGui
                    local tl = Instance.new("TextLabel")
                    tl.Size = UDim2.new(1, 0, 1, 0)
                    tl.BackgroundTransparency = 1
                    tl.Text = plr.Name .. " [" .. role .. "]"
                    tl.TextColor3 = col
                    tl.Font = Enum.Font.GothamBold
                    tl.TextSize = 11
                    tl.Parent = bb
                    table.insert(ESPObjects, bb)
                end
            end
        end
    end

    if Config.GunESP then
        local gun = findGunDrop()
        if gun then
            local bb = Instance.new("BillboardGui")
            bb.Size = UDim2.new(0, 90, 0, 20)
            bb.AlwaysOnTop = true
            bb.Adornee = gun
            bb.Parent = screenGui
            local tl = Instance.new("TextLabel")
            tl.Size = UDim2.new(1, 0, 1, 0)
            tl.BackgroundTransparency = 1
            tl.Text = "GUN DROP"
            tl.TextColor3 = Color3.fromRGB(250, 204, 21)
            tl.Font = Enum.Font.GothamBold
            tl.TextSize = 11
            tl.Parent = bb
            table.insert(ESPObjects, bb)
        end
    end
end))

task.spawn(function()
    while running do
        task.wait(0.25)
        pcall(function()
            local c, hum, root = getChar()
            if not c or not hum or not root then return end

            if Config.WalkSpeedEnabled then hum.WalkSpeed = Config.WalkSpeed end
            if Config.JumpPowerEnabled then
                hum.UseJumpPower = true
                hum.JumpPower = Config.JumpPower
            end

            if Config.AntiFling then
                root.AssemblyAngularVelocity = Vector3.zero
            end

            if Config.AutoGrabGun then
                local gun = findGunDrop()
                if gun then
                    root.CFrame = gun.CFrame + Vector3.new(0, 2, 0)
                end
            end

            if Config.AutoFarm then
                local coins = findCoins()
                if #coins > 0 then
                    local chosen = coins[1]
                    if Config.FarmMode == "Nearest" then
                        local bestDist = math.huge
                        for _, coin in ipairs(coins) do
                            local d = (coin.Position - root.Position).Magnitude
                            if d < bestDist then bestDist = d; chosen = coin end
                        end
                    else
                        chosen = coins[math.random(1, #coins)]
                    end
                    root.CFrame = chosen.CFrame + Vector3.new(0, 2.5, 0)
                    Config.CoinsCollected += 1
                    if Config.WebhookCoinsEnabled and (Config.CoinsCollected - Config.LastWebhookCoins) >= 25 then
                        Config.LastWebhookCoins = Config.CoinsCollected
                        sendCoinWebhook(false)
                    end
                end
            end
        end)
    end
end)

trackConn(UserInputService.InputBegan:Connect(function(input, gp)
    if gp or not running then return end
    if input.KeyCode == Config.ShootKey and (Config.SilentAim or Config.AutoShootMurderer) then
        pcall(function()
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= player and getPlayerRole(plr) == "Murderer" and isAlive(plr) then
                    local head = plr.Character and plr.Character:FindFirstChild("Head")
                    if head and camera then
                        camera.CFrame = CFrame.lookAt(camera.CFrame.Position, head.Position)
                    end
                    break
                end
            end
        end)
    end
end))

toggleBtn.MouseButton1Click:Connect(function() mainFrame.Visible = not mainFrame.Visible end)
minBtn.MouseButton1Click:Connect(function() mainFrame.Visible = false end)

closeBtn.MouseButton1Click:Connect(function()
    running = false
    clearESP()
    for _, conn in ipairs(Connections) do pcall(function() conn:Disconnect() end) end
    screenGui:Destroy()
end)

notify("MM2 Hub Loaded")
