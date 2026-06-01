--[[ JEPP HUB v6.1 - FINAL
     - AutoClick (mata al hacer TP)
     - Click Start arreglado (TextButton + ImageButton)
     - Prioridad Trial sobre Raid/Defense
     - Max Wave (sale automáticamente)
     - Botones de TEST para depurar
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
local HumanoidRootPart = Character:WaitForChild("HumanoidRootPart")
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Mouse = LocalPlayer:GetMouse()

LocalPlayer.CharacterAdded:Connect(function(char)
    Character = char
    HumanoidRootPart = char:WaitForChild("HumanoidRootPart")
end)

local Config = {
    Farm = {Enabled=false, Radius=200, Height=5, Delay=0.2, Max=20},
    AutoClick = {Enabled=true, Delay=0.05},
    Raid = {Enabled=false, SavedPos=nil, WaitTime=2, MaxWave=0},
    Defense = {Enabled=false, SavedPos=nil, WaitTime=2, MaxWave=0},
    Trial = {Enabled=false, AutoEnter=true, AutoFarm=true, ReturnAfter=true, MaxWave=0, Priority=true},
    SavedPos = nil
}

local State = {
    Farming=false, Target=nil, TPs=0, Cycles=0,
    RaidActive=false, RaidInProgress=false,
    DefActive=false, DefInProgress=false,
    TrialActive=false, InTrial=false,
    AutoClicking=false, InterruptedActivity=nil,
    CurrentWave=0, LastNotify=""
}

local function Log(t) print("[Hub] "..t); State.LastNotify = t end

local function TP(pos)
    if not HumanoidRootPart or not HumanoidRootPart.Parent then
        Character = LocalPlayer.Character
        if Character then HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart") end
    end
    if HumanoidRootPart then HumanoidRootPart.CFrame = CFrame.new(pos); return true end
    return false
end

local function GetButtonText(btn)
    local s = btn.Name:lower()
    if btn:IsA("TextButton") then s = s .. " " .. (btn.Text or ""):lower() end
    for _, lbl in ipairs(btn:GetDescendants()) do
        if lbl:IsA("TextLabel") then s = s .. " " .. (lbl.Text or ""):lower() end
    end
    return s
end

local function IsVisibleChain(obj, root)
    local p = obj
    while p and p ~= root do
        if p:IsA("GuiObject") and not p.Visible then return false end
        p = p.Parent
    end
    return true
end

local function FindButtonGlobal(keywords)
    for _, gui in ipairs(PlayerGui:GetChildren()) do
        if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "JEPPHubV6" then
            for _, btn in ipairs(gui:GetDescendants()) do
                if (btn:IsA("TextButton") or btn:IsA("ImageButton")) and btn.Visible then
                    if IsVisibleChain(btn.Parent, gui) and btn.AbsoluteSize.X > 0 then
                        local s = GetButtonText(btn)
                        for _, kw in ipairs(keywords) do
                            if s:find(kw) then return btn end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function FindStartButton() return FindButtonGlobal({"start","begin"}) end
local function FindLeaveButton() return FindButtonGlobal({"leave","exit","quit"}) end

local function GuiVisible(name)
    local g = PlayerGui:FindFirstChild(name)
    if not g or not g.Enabled then return false end
    for _,c in ipairs(g:GetDescendants()) do
        if (c:IsA("Frame") or c:IsA("TextLabel")) and c.Visible then
            if IsVisibleChain(c, g) then return true end
        end
    end
    return false
end

local function GetCurrentWave()
    for _, gui in ipairs(PlayerGui:GetChildren()) do
        if gui:IsA("ScreenGui") and gui.Enabled then
            for _, txt in ipairs(gui:GetDescendants()) do
                if txt:IsA("TextLabel") and txt.Visible then
                    local cur, tot = (txt.Text or ""):match("[Ww]ave%s*(%d+)%s*/%s*(%d+)")
                    if cur then return tonumber(cur), tonumber(tot) end
                end
            end
        end
    end
    return nil, nil
end

local GuiService = game:GetService("GuiService")

local function ClickButton(btn)
    if not btn then return false end
    pcall(function()
        if firesignal then
            pcall(function() firesignal(btn.MouseButton1Down) end)
            pcall(function() firesignal(btn.MouseButton1Click) end)
            pcall(function() firesignal(btn.MouseButton1Up) end)
            pcall(function() firesignal(btn.Activated) end)
        end
    end)
    pcall(function()
        if getconnections then
            for _, ev in ipairs({"MouseButton1Click","MouseButton1Down","Activated"}) do
                pcall(function()
                    for _, conn in pairs(getconnections(btn[ev])) do
                        pcall(function() conn:Fire() end)
                        pcall(function() conn:Replicate() end)
                    end
                end)
            end
        end
    end)
    pcall(function()
        local inset = GuiService:GetGuiInset()
        local pos = btn.AbsolutePosition
        local size = btn.AbsoluteSize
        local x = pos.X + size.X/2
        local y = pos.Y + size.Y/2 + inset.Y  -- ← FIX: compensar topbar
        VirtualInputManager:SendMouseMoveEvent(x, y, game)
        task.wait(0.03)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 0)
        task.wait(0.08)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end)
    return true
end

local function StartAutoClick()
    if State.AutoClicking then return end
    State.AutoClicking = true
    task.spawn(function()
        while State.AutoClicking and Config.AutoClick.Enabled do
            pcall(function()
                local mx, my = Mouse.X, Mouse.Y
                VirtualInputManager:SendMouseButtonEvent(mx, my, 0, true, game, 0)
                VirtualInputManager:SendMouseButtonEvent(mx, my, 0, false, game, 0)
            end)
            task.wait(Config.AutoClick.Delay)
        end
        State.AutoClicking = false
    end)
end

local function StopAutoClick() State.AutoClicking = false end

local function FindEnemies(radius)
    local found, myPos = {}, HumanoidRootPart.Position
    local locs = {Workspace:FindFirstChild("Worlds"), Workspace:FindFirstChild("RaidArenas"),
                  Workspace:FindFirstChild("TimeTrialArenas"), Workspace:FindFirstChild("DefenseArenas")}
    for _,loc in ipairs(locs) do
        if loc then
            for _,obj in ipairs(loc:GetDescendants()) do
                if obj:IsA("Model") and obj ~= Character then
                    local hrp = obj:FindFirstChild("HumanoidRootPart")
                    local hum = obj:FindFirstChild("Humanoid")
                    if hrp and hum and hum.Health > 0 and not Players:GetPlayerFromCharacter(obj) then
                        local d = (myPos - hrp.Position).Magnitude
                        if d <= radius then
                            table.insert(found, {Model=obj, HRP=hrp, Name=obj.Name, Dist=d})
                            if #found >= Config.Farm.Max then return found end
                        end
                    end
                end
            end
        end
    end
    table.sort(found, function(a,b) return a.Dist < b.Dist end)
    return found
end

local function FarmInsideActivity()
    local enemies = FindEnemies(Config.Farm.Radius)
    if #enemies > 0 then
        for _,e in ipairs(enemies) do
            if e.HRP and e.HRP.Parent then
                TP(e.HRP.Position + Vector3.new(0, Config.Farm.Height, 0))
                State.TPs = State.TPs + 1
                task.wait(Config.Farm.Delay)
            end
        end
    else task.wait(0.5) end
end

local function StartFarm()
    if State.Farming then return end
    State.Farming = true
    Log("Auto Farm iniciado")
    if Config.AutoClick.Enabled then StartAutoClick() end
    task.spawn(function()
        while State.Farming and Config.Farm.Enabled do
            local enemies = FindEnemies(Config.Farm.Radius)
            if #enemies > 0 then
                State.Cycles = State.Cycles + 1
                for _,e in ipairs(enemies) do
                    if not Config.Farm.Enabled or not State.Farming then break end
                    if e.HRP and e.HRP.Parent then
                        State.Target = e
                        TP(e.HRP.Position + Vector3.new(0, Config.Farm.Height, 0))
                        State.TPs = State.TPs + 1
                        task.wait(Config.Farm.Delay)
                    end
                end
                task.wait(0.1)
            else State.Target = nil; task.wait(1) end
        end
        if not State.RaidInProgress and not State.DefInProgress and not State.InTrial then StopAutoClick() end
    end)
end

local function StopFarm()
    State.Farming = false; State.Target = nil
    if not State.RaidInProgress and not State.DefInProgress and not State.InTrial then StopAutoClick() end
end

local function ClickLeave()
    local btn = FindLeaveButton()
    if btn then
        Log("🚪 Click LEAVE")
        ClickButton(btn); task.wait(0.3); ClickButton(btn)
        return true
    end
    return false
end

local function TrialPending()
    return Config.Trial.Enabled and Config.Trial.Priority and GuiVisible("TrialGui") and not State.InTrial
end

local function RunActivityLoop(actName, cfg, stateProg)
    local sb = nil
    for i = 1, 15 do
        sb = FindStartButton()
        if sb then break end
        task.wait(0.3)
    end
    if not sb then
        Log("⚠️ Botón Start no encontrado ("..actName..")")
        task.wait(2)
        return false
    end
    Log("▶️ Click Start "..actName.." -> "..sb:GetFullName())
    for i = 1, 5 do ClickButton(sb); task.wait(0.15) end
    State[stateProg] = true
    StartAutoClick()
    task.wait(4)

    local rw = 0
    while State[stateProg] and ((actName=="Raid" and State.RaidActive) or (actName=="Defense" and State.DefActive)) do
        task.wait(1); rw = rw + 1
        FarmInsideActivity()
        if TrialPending() then
            Log("⚡ Trial - Saliendo "..actName)
            State.InterruptedActivity = actName
            ClickLeave(); State[stateProg] = false; break
        end
        local cw,_ = GetCurrentWave()
        if cw then State.CurrentWave = cw end
        if cfg.MaxWave > 0 and cw and cw >= cfg.MaxWave then
            Log("🎯 Wave "..cw.." - LEAVE")
            ClickLeave(); State[stateProg] = false; break
        end
        if rw > 8 and FindStartButton() then
            State[stateProg] = false; Log("🏁 "..actName.." terminado"); break
        end
        if rw > 300 then State[stateProg] = false; Log("⏱️ Timeout"); break end
    end
    StopAutoClick()
    return true
end

local function StartRaidLoop()
    if State.RaidActive then return end
    State.RaidActive = true
    Log("Auto Raid iniciado")
    task.spawn(function()
        while State.RaidActive and Config.Raid.Enabled do
            if not Config.Raid.SavedPos then
                Log("❌ Guarda posición!"); Config.Raid.Enabled = false; State.RaidActive = false; break
            end
            if TrialPending() then
                task.wait(2)
            else
                Log("TP a Raid Station...")
                TP(Config.Raid.SavedPos); task.wait(Config.Raid.WaitTime)
                RunActivityLoop("Raid", Config.Raid, "RaidInProgress")
            end
            task.wait(1)
        end
    end)
end

local function StopRaidLoop() State.RaidActive = false; State.RaidInProgress = false end

local function StartDefenseLoop()
    if State.DefActive then return end
    State.DefActive = true
    Log("Auto Defense iniciado")
    task.spawn(function()
        while State.DefActive and Config.Defense.Enabled do
            if not Config.Defense.SavedPos then
                Log("❌ Guarda posición!"); Config.Defense.Enabled = false; State.DefActive = false; break
            end
            if TrialPending() then
                task.wait(2)
            else
                Log("TP a Defense Station...")
                TP(Config.Defense.SavedPos); task.wait(Config.Defense.WaitTime)
                RunActivityLoop("Defense", Config.Defense, "DefInProgress")
            end
            task.wait(1)
        end
    end)
end

local function StopDefenseLoop() State.DefActive = false; State.DefInProgress = false end

local function FindTrialDoor()
    local ta = Workspace:FindFirstChild("TimeTrialArenas")
    if ta then
        for _,obj in ipairs(ta:GetDescendants()) do
            if obj:IsA("BasePart") then return obj.Position end
        end
    end
    return nil
end

local function StartTrialLoop()
    if State.TrialActive then return end
    State.TrialActive = true
    Log("Auto Trial iniciado")
    task.spawn(function()
        while State.TrialActive and Config.Trial.Enabled do
            if GuiVisible("TrialGui") and not State.InTrial then
                Log("📢 Trial detectado!")
                local door = FindTrialDoor()
                if door and Config.Trial.AutoEnter then
                    TP(door); task.wait(3)
                    State.InTrial = true
                    StartAutoClick()
                end
            end
            if State.InTrial then
                if Config.Trial.AutoFarm then FarmInsideActivity() end
                local cw,_ = GetCurrentWave()
                if cw then State.CurrentWave = cw end
                if Config.Trial.MaxWave > 0 and cw and cw >= Config.Trial.MaxWave then
                    Log("🎯 Trial Wave "..cw.." - LEAVE")
                    ClickLeave()
                    State.InTrial = false; StopAutoClick()
                    if Config.Trial.ReturnAfter and Config.SavedPos then task.wait(1); TP(Config.SavedPos) end
                end
                if not GuiVisible("TrialGui") then
                    State.InTrial = false; StopAutoClick()
                    Log("🏁 Trial terminado")
                    if Config.Trial.ReturnAfter and Config.SavedPos then task.wait(1); TP(Config.SavedPos) end
                    if State.InterruptedActivity then
                        Log("↩️ Retomando "..State.InterruptedActivity)
                        State.InterruptedActivity = nil
                    end
                end
            end
            task.wait(0.5)
        end
    end)
end

local function StopTrialLoop() State.TrialActive = false; State.InTrial = false end

--// GUI
local function CreateGUI()
    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "JEPPlHubV6"; ScreenGui.ResetOnSpawn = false
    pcall(function() ScreenGui.Parent = game.CoreGui end)
    if not ScreenGui.Parent then ScreenGui.Parent = PlayerGui end
    
    local Main = Instance.new("Frame", ScreenGui)
    Main.Size = UDim2.new(0, 400, 0, 500); Main.Position = UDim2.new(0, 20, 0.5, -250)
    Main.BackgroundColor3 = Color3.fromRGB(15,15,25); Main.BorderSizePixel = 0
    Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 15)
    local ms = Instance.new("UIStroke", Main); ms.Color = Color3.fromRGB(0,255,150); ms.Thickness = 1.5
    
    local TB = Instance.new("Frame", Main)
    TB.Size = UDim2.new(1,0,0,45); TB.BackgroundColor3 = Color3.fromRGB(20,20,35); TB.BorderSizePixel = 0
    Instance.new("UICorner", TB).CornerRadius = UDim.new(0, 15)
    
    local TT = Instance.new("TextLabel", TB)
    TT.Size = UDim2.new(1,-80,1,0); TT.Position = UDim2.new(0,15,0,0)
    TT.BackgroundTransparency = 1; TT.Text = "⚡ JEPP HUB v6.1"
    TT.TextColor3 = Color3.fromRGB(0,255,150); TT.TextSize = 19
    TT.Font = Enum.Font.GothamBlack; TT.TextXAlignment = Enum.TextXAlignment.Left
    
    local MinBtn = Instance.new("TextButton", TB)
    MinBtn.Size = UDim2.new(0,30,0,30); MinBtn.Position = UDim2.new(1,-70,0,7)
    MinBtn.BackgroundColor3 = Color3.fromRGB(60,60,80); MinBtn.Text = "−"
    MinBtn.TextColor3 = Color3.fromRGB(255,255,255); MinBtn.TextSize = 22; MinBtn.Font = Enum.Font.GothamBold
    Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0,8)
    
    local CloseBtn = Instance.new("TextButton", TB)
    CloseBtn.Size = UDim2.new(0,30,0,30); CloseBtn.Position = UDim2.new(1,-35,0,7)
    CloseBtn.BackgroundColor3 = Color3.fromRGB(200,50,50); CloseBtn.Text = "✕"
    CloseBtn.TextColor3 = Color3.fromRGB(255,255,255); CloseBtn.TextSize = 14; CloseBtn.Font = Enum.Font.GothamBold
    Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0,8)
    
    local TabBar = Instance.new("Frame", Main)
    TabBar.Size = UDim2.new(1,-20,0,40); TabBar.Position = UDim2.new(0,10,0,55)
    TabBar.BackgroundColor3 = Color3.fromRGB(25,25,35); TabBar.BorderSizePixel = 0
    Instance.new("UICorner", TabBar).CornerRadius = UDim.new(0,10)
    
    local CF = Instance.new("Frame", Main)
    CF.Size = UDim2.new(1,-20,1,-115); CF.Position = UDim2.new(0,10,0,105)
    CF.BackgroundColor3 = Color3.fromRGB(20,20,30); CF.BorderSizePixel = 0
    Instance.new("UICorner", CF).CornerRadius = UDim.new(0,10)
    
    local TabButtons, TabContents = {}, {}
    local function MakeTab(name, icon, order)
        local Btn = Instance.new("TextButton", TabBar)
        Btn.Size = UDim2.new(0.2,-4,1,-8); Btn.Position = UDim2.new((order-1)*0.2,2,0,4)
        Btn.BackgroundColor3 = Color3.fromRGB(40,40,55); Btn.Text = icon
        Btn.TextColor3 = Color3.fromRGB(200,200,200); Btn.TextSize = 14; Btn.Font = Enum.Font.GothamBold
        Instance.new("UICorner", Btn).CornerRadius = UDim.new(0,8)
        local C = Instance.new("ScrollingFrame", CF)
        C.Size = UDim2.new(1,-10,1,-10); C.Position = UDim2.new(0,5,0,5)
        C.BackgroundTransparency = 1; C.ScrollBarThickness = 3
        C.ScrollBarImageColor3 = Color3.fromRGB(0,255,150)
        C.Visible = false; C.CanvasSize = UDim2.new(0,0,0,900)
        local L = Instance.new("UIListLayout", C); L.Padding = UDim.new(0,8)
        TabButtons[name] = Btn; TabContents[name] = C
        Btn.MouseButton1Click:Connect(function()
            for n,b in pairs(TabButtons) do
                b.BackgroundColor3 = Color3.fromRGB(40,40,55)
                b.TextColor3 = Color3.fromRGB(200,200,200)
                TabContents[n].Visible = false
            end
            Btn.BackgroundColor3 = Color3.fromRGB(0,200,100)
            Btn.TextColor3 = Color3.fromRGB(255,255,255)
            C.Visible = true
        end)
        return C
    end
    
    local function MakeToggle(parent, label, default, callback)
        local F = Instance.new("Frame", parent)
        F.Size = UDim2.new(1,0,0,42); F.BackgroundColor3 = Color3.fromRGB(30,30,45)
        Instance.new("UICorner", F).CornerRadius = UDim.new(0,8)
        local L = Instance.new("TextLabel", F)
        L.Size = UDim2.new(0.65,0,1,0); L.Position = UDim2.new(0,12,0,0)
        L.BackgroundTransparency = 1; L.Text = label
        L.TextColor3 = Color3.fromRGB(255,255,255); L.TextSize = 12
        L.Font = Enum.Font.GothamSemibold; L.TextXAlignment = Enum.TextXAlignment.Left
        local T = Instance.new("TextButton", F)
        T.Size = UDim2.new(0,46,0,24); T.Position = UDim2.new(1,-58,0.5,-12)
        T.BackgroundColor3 = default and Color3.fromRGB(0,200,100) or Color3.fromRGB(100,100,100)
        T.Text = ""
        Instance.new("UICorner", T).CornerRadius = UDim.new(1,0)
        local C = Instance.new("Frame", T)
        C.Size = UDim2.new(0,20,0,20)
        C.Position = default and UDim2.new(1,-22,0.5,-10) or UDim2.new(0,2,0.5,-10)
        C.BackgroundColor3 = Color3.fromRGB(255,255,255)
        Instance.new("UICorner", C).CornerRadius = UDim.new(1,0)
        local state = default
        T.MouseButton1Click:Connect(function()
            state = not state
            T.BackgroundColor3 = state and Color3.fromRGB(0,200,100) or Color3.fromRGB(100,100,100)
            C.Position = state and UDim2.new(1,-22,0.5,-10) or UDim2.new(0,2,0.5,-10)
            if callback then callback(state) end
        end)
        return F
    end
    
    local function MakeBtn(parent, text, color, callback)
        local B = Instance.new("TextButton", parent)
        B.Size = UDim2.new(1,0,0,38); B.BackgroundColor3 = color or Color3.fromRGB(40,40,60)
        B.Text = text; B.TextColor3 = Color3.fromRGB(255,255,255)
        B.TextSize = 13; B.Font = Enum.Font.GothamBold
        Instance.new("UICorner", B).CornerRadius = UDim.new(0,8)
        if callback then B.MouseButton1Click:Connect(callback) end
        return B
    end
    
    local function MakeInfo(parent, text)
        local L = Instance.new("TextLabel", parent)
        L.Size = UDim2.new(1,0,0,32); L.BackgroundColor3 = Color3.fromRGB(25,25,40)
        L.Text = text; L.TextColor3 = Color3.fromRGB(200,200,200)
        L.TextSize = 11; L.Font = Enum.Font.Gotham
        Instance.new("UICorner", L).CornerRadius = UDim.new(0,8)
        return L
    end
    
    local function MakeNumInput(parent, label, default, callback)
        local F = Instance.new("Frame", parent)
        F.Size = UDim2.new(1,0,0,42); F.BackgroundColor3 = Color3.fromRGB(30,30,45)
        Instance.new("UICorner", F).CornerRadius = UDim.new(0,8)
        local L = Instance.new("TextLabel", F)
        L.Size = UDim2.new(0.6,0,1,0); L.Position = UDim2.new(0,12,0,0)
        L.BackgroundTransparency = 1; L.Text = label
        L.TextColor3 = Color3.fromRGB(255,255,255); L.TextSize = 12
        L.Font = Enum.Font.GothamSemibold; L.TextXAlignment = Enum.TextXAlignment.Left
        local IB = Instance.new("TextBox", F)
        IB.Size = UDim2.new(0,70,0,28); IB.Position = UDim2.new(1,-82,0.5,-14)
        IB.BackgroundColor3 = Color3.fromRGB(40,40,60)
        IB.Text = tostring(default); IB.PlaceholderText = "0=∞"
        IB.TextColor3 = Color3.fromRGB(255,255,255); IB.TextSize = 13
        IB.Font = Enum.Font.GothamBold
        Instance.new("UICorner", IB).CornerRadius = UDim.new(0,6)
        IB.FocusLost:Connect(function()
            local n = tonumber(IB.Text) or 0
            if n < 0 then n = 0 end
            IB.Text = tostring(n)
            if callback then callback(n) end
        end)
        return F
    end
    
    -- FARM
    local FT = MakeTab("Farm", "⚡", 1)
    MakeToggle(FT, "Auto Farm", false, function(s) Config.Farm.Enabled = s; if s then StartFarm() else StopFarm() end end)
    MakeToggle(FT, "Auto Click", true, function(s)
        Config.AutoClick.Enabled = s
        if not s then StopAutoClick()
        elseif State.Farming or State.RaidInProgress or State.DefInProgress or State.InTrial then StartAutoClick() end
    end)
    local FarmInfo = MakeInfo(FT, "Status: OFF")
    local RB = MakeBtn(FT, "Radio: 200", Color3.fromRGB(50,50,70))
    local radii = {100,200,300,500}; local ri = 2
    RB.MouseButton1Click:Connect(function() ri=ri%#radii+1; Config.Farm.Radius=radii[ri]; RB.Text="Radio: "..Config.Farm.Radius end)
    local SB = MakeBtn(FT, "Velocidad: Normal", Color3.fromRGB(50,50,70))
    local sps = {0.1,0.2,0.3,0.5}; local sn = {"Rápido","Normal","Lento","Muy Lento"}; local si = 2
    SB.MouseButton1Click:Connect(function() si=si%#sps+1; Config.Farm.Delay=sps[si]; SB.Text="Velocidad: "..sn[si] end)
    local CB = MakeBtn(FT, "Click Speed: 0.05s", Color3.fromRGB(50,50,70))
    local cps = {0.01,0.03,0.05,0.1}; local ci = 3
    CB.MouseButton1Click:Connect(function() ci=ci%#cps+1; Config.AutoClick.Delay=cps[ci]; CB.Text="Click Speed: "..cps[ci].."s" end)
    
    -- RAID
    local RT = MakeTab("Raid", "⚔️", 2)
    MakeInfo(RT, "⚔️ NINJA RAID")
    MakeToggle(RT, "Auto Raid", false, function(s)
        Config.Raid.Enabled = s
        if s then
            if not Config.Raid.SavedPos then Log("❌ Guarda posición!"); Config.Raid.Enabled = false; return end
            StartRaidLoop()
        else StopRaidLoop() end
    end)
    local RaidPosInfo = MakeInfo(RT, "❌ Sin posición")
    MakeNumInput(RT, "Max Wave (0=∞)", 0, function(n) Config.Raid.MaxWave = n; Log("Raid MaxWave: "..n) end)
  MakeBtn(RT, "💾 Guardar Pos Raid", Color3.fromRGB(0,150,80), function()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        HumanoidRootPart = hrp
        Config.Raid.SavedPos = hrp.Position
        Log(string.format("📍 Raid: (%.0f, %.0f, %.0f)", hrp.Position.X, hrp.Position.Y, hrp.Position.Z))
    else
        Log("❌ Personaje no encontrado")
    end
end)
    MakeBtn(RT, "🚀 TP a Pos Raid", Color3.fromRGB(40,100,150), function() if Config.Raid.SavedPos then TP(Config.Raid.SavedPos) end end)
    MakeBtn(RT, "🔧 TEST: Click Start", Color3.fromRGB(150,100,0), function()
        local sb = FindStartButton()
        if sb then Log("✅ "..sb:GetFullName()); for i=1,5 do ClickButton(sb); task.wait(0.15) end
        else Log("❌ Start no encontrado") end
    end)
    local RaidInfo = MakeInfo(RT, "Status: OFF")
    MakeInfo(RT, "ℹ️ Párate frente al NPC con el menú abierto")
    
    -- DEFENSE
    local DT = MakeTab("Def", "🛡️", 3)
    MakeInfo(DT, "🛡️ TITAN DEFENSE")
    MakeToggle(DT, "Auto Defense", false, function(s)
        Config.Defense.Enabled = s
        if s then
            if not Config.Defense.SavedPos then Log("❌ Guarda posición!"); Config.Defense.Enabled = false; return end
            StartDefenseLoop()
        else StopDefenseLoop() end
    end)
    local DefPosInfo = MakeInfo(DT, "❌ Sin posición")
    MakeNumInput(DT, "Max Wave (0=∞)", 0, function(n) Config.Defense.MaxWave = n; Log("Def MaxWave: "..n) end)
    MakeBtn(DT, "💾 Guardar Pos Defense", Color3.fromRGB(0,150,80), function()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        HumanoidRootPart = hrp
        Config.Defense.SavedPos = hrp.Position
        Log(string.format("📍 Def: (%.0f, %.0f, %.0f)", hrp.Position.X, hrp.Position.Y, hrp.Position.Z))
    else
        Log("❌ Personaje no encontrado")
    end
end)
    MakeBtn(DT, "🚀 TP a Pos Defense", Color3.fromRGB(40,100,150), function() if Config.Defense.SavedPos then TP(Config.Defense.SavedPos) end end)
    MakeBtn(DT, "🔧 TEST: Click Start", Color3.fromRGB(150,100,0), function()
        local sb = FindStartButton()
        if sb then Log("✅ "..sb:GetFullName()); for i=1,5 do ClickButton(sb); task.wait(0.15) end
        else Log("❌ Start no encontrado") end
    end)
    local DefInfo = MakeInfo(DT, "Status: OFF")
    MakeInfo(DT, "ℹ️ Párate en Titan Wall con menú abierto")
    
    -- TRIAL
    local TRT = MakeTab("Trial", "⏱️", 4)
    MakeToggle(TRT, "Auto Trial", false, function(s) Config.Trial.Enabled = s; if s then StartTrialLoop() else StopTrialLoop() end end)
    local TrialInfo = MakeInfo(TRT, "Status: OFF")
    MakeToggle(TRT, "Prioridad sobre Raid/Def", true, function(s) Config.Trial.Priority = s end)
    MakeToggle(TRT, "Auto Entrar", true, function(s) Config.Trial.AutoEnter = s end)
    MakeToggle(TRT, "Auto Farm en Trial", true, function(s) Config.Trial.AutoFarm = s end)
    MakeToggle(TRT, "Volver tras Completar", true, function(s) Config.Trial.ReturnAfter = s end)
    MakeNumInput(TRT, "Max Wave Trial (0=∞)", 0, function(n) Config.Trial.MaxWave = n; Log("Trial MaxWave: "..n) end)
    MakeBtn(TRT, "💾 Guardar Pos Farm", Color3.fromRGB(0,150,80), function()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        HumanoidRootPart = hrp
        Config.SavedPos = hrp.Position
        Log("📍 Pos farm guardada")
    end
end)
    
    -- CFG
    local CT = MakeTab("Cfg", "⚙️", 5)
    MakeInfo(CT, "ℹ️ ÚLTIMA ACCIÓN")
    local LastInfo = MakeInfo(CT, "Esperando...")
    MakeInfo(CT, "📖 INSTRUCCIONES")
    MakeInfo(CT, "1. NPC → abrir menú → Guardar Pos")
    MakeInfo(CT, "2. Pon Max Wave (0 = infinito)")
    MakeInfo(CT, "3. Activa Auto")
    MakeInfo(CT, "4. Si falla: usa TEST Click Start")
    MakeInfo(CT, "⌨️ RightShift: Minimizar")
    MakeInfo(CT, "JEPP Hub v6.1")
    
    local FB = Instance.new("TextButton", ScreenGui)
    FB.Size = UDim2.new(0,55,0,55); FB.Position = UDim2.new(0,20,0.5,-27)
    FB.BackgroundColor3 = Color3.fromRGB(0,255,150); FB.Text = "⚡"
    FB.TextColor3 = Color3.fromRGB(0,0,0); FB.TextSize = 30
    FB.Font = Enum.Font.GothamBlack; FB.Visible = false
    Instance.new("UICorner", FB).CornerRadius = UDim.new(1,0)
    
    task.spawn(function()
        while Main.Parent do
            task.wait(0.3)
            FarmInfo.Text = string.format("%s | Cy:%d | TP:%d", Config.Farm.Enabled and "🟢 ON" or "🔴 OFF", State.Cycles, State.TPs)
            local rs = Config.Raid.Enabled and (State.RaidInProgress and ("🟢 W"..State.CurrentWave) or "🟡 Wait") or "🔴 OFF"
            RaidInfo.Text = "Status: "..rs
            local ds = Config.Defense.Enabled and (State.DefInProgress and ("🟢 W"..State.CurrentWave) or "🟡 Wait") or "🔴 OFF"
            DefInfo.Text = "Status: "..ds
            local ts = Config.Trial.Enabled and (State.InTrial and ("🟢 W"..State.CurrentWave) or "🟡 Wait") or "🔴 OFF"
            TrialInfo.Text = "Status: "..ts
            if Config.Raid.SavedPos then
                RaidPosInfo.Text = string.format("📍 (%.0f, %.0f, %.0f)", Config.Raid.SavedPos.X, Config.Raid.SavedPos.Y, Config.Raid.SavedPos.Z)
                RaidPosInfo.TextColor3 = Color3.fromRGB(0,255,150)
            else RaidPosInfo.Text = "❌ Sin posición"; RaidPosInfo.TextColor3 = Color3.fromRGB(255,100,100) end
            if Config.Defense.SavedPos then
                DefPosInfo.Text = string.format("📍 (%.0f, %.0f, %.0f)", Config.Defense.SavedPos.X, Config.Defense.SavedPos.Y, Config.Defense.SavedPos.Z)
                DefPosInfo.TextColor3 = Color3.fromRGB(0,255,150)
            else DefPosInfo.Text = "❌ Sin posición"; DefPosInfo.TextColor3 = Color3.fromRGB(255,100,100) end
            LastInfo.Text = State.LastNotify ~= "" and State.LastNotify or "Esperando..."
        end
    end)
    
    local function ToggleMin() Main.Visible = not Main.Visible; FB.Visible = not Main.Visible end
    MinBtn.MouseButton1Click:Connect(ToggleMin)
    FB.MouseButton1Click:Connect(ToggleMin)
    CloseBtn.MouseButton1Click:Connect(function()
        StopFarm(); StopRaidLoop(); StopDefenseLoop(); StopTrialLoop(); StopAutoClick()
        ScreenGui:Destroy()
    end)
    UserInputService.InputBegan:Connect(function(input, gp)
        if not gp and input.KeyCode == Enum.KeyCode.RightShift then ToggleMin() end
    end)
    
    local drag, dStart, sPos = false, nil, nil
    TB.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then drag=true; dStart=i.Position; sPos=Main.Position end end)
    UserInputService.InputChanged:Connect(function(i)
        if drag and i.UserInputType == Enum.UserInputType.MouseMovement then
            local d = i.Position - dStart
            Main.Position = UDim2.new(sPos.X.Scale, sPos.X.Offset+d.X, sPos.Y.Scale, sPos.Y.Offset+d.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then drag=false end end)
    
    TabButtons["Farm"].BackgroundColor3 = Color3.fromRGB(0,200,100)
    TabButtons["Farm"].TextColor3 = Color3.fromRGB(255,255,255)
    TabContents["Farm"].Visible = true
    
    local VU = game:GetService("VirtualUser")
    LocalPlayer.Idled:Connect(function() VU:CaptureController(); VU:ClickButton2(Vector2.new()) end)
    
    Log("✅ JEPP Hub v6.1 cargado")
end

CreateGUI()