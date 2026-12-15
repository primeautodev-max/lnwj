-- SAE Hub v2 — Steal An Egg
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()

local RS        = game:GetService("ReplicatedStorage")
local Players   = game:GetService("Players")
local lp        = Players.LocalPlayer
local NET       = RS.Packages.Networking

local ES      = require(RS.Client.EggState)
local Assets  = (function() local ok,v = pcall(require, RS.Data.Assets);  return ok and v or nil end)()

local evSpeedGained = NET:FindFirstChild("RE/Treadmill/SpeedGained")
local rfAskDoff     = NET:FindFirstChild("RF/Treadmill/AskDoff")

-- ======= HELPERS =======
local function getChar() return lp.Character end
local function getHRP()  local c=getChar(); return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()  local c=getChar(); return c and c:FindFirstChildOfClass("Humanoid") end
local function isAlive() local h=getHum();  return h~=nil and h.Health>0 end

-- ======= WALK + TRAP AVOIDANCE =======
local trapAvoid = false

local function walkTo(pos, timeout)
    local hum = getHum(); if not hum then return false end
    timeout = timeout or 15
    hum:MoveTo(pos)
    local done = false
    local conn = hum.MoveToFinished:Connect(function(r) done=r end)
    local deadline = tick() + timeout
    while not done and tick() < deadline do
        if not isAlive() then break end
        local hrp = getHRP()
        if hrp then
            if (hrp.Position - pos).Magnitude < 5 then done=true; break end
            if trapAvoid then
                local tr = workspace:FindFirstChild("Transient")
                if tr then
                    for _, v in tr:GetChildren() do
                        if v:GetAttribute("TrapActive") == true then
                            local tp = v:IsA("BasePart") and v.Position or v:GetPivot().Position
                            if (hrp.Position - tp).Magnitude < 8 then
                                hum.Jump = true; break
                            end
                        end
                    end
                end
            end
        end
        task.wait(0.15)
    end
    conn:Disconnect()
    return done
end

-- ======= EGG SCAN =======
local RARITY_LABEL = {
    Common="Common", Uncommon="Uncommon", Rare="Rare",
    Epic="Epic", Legendary="Leg", Divine="Divine",
    Titan="Titan", LightDark="L/D",
}
local RARITY_COLOR = {
    Common    = Color3.fromRGB(200,200,200),
    Uncommon  = Color3.fromRGB(80,220,80),
    Rare      = Color3.fromRGB(80,120,255),
    Epic      = Color3.fromRGB(180,80,255),
    Legendary = Color3.fromRGB(255,165,0),
    Divine    = Color3.fromRGB(255,215,0),
    Titan     = Color3.fromRGB(255,60,60),
    LightDark = Color3.fromRGB(255,60,180),
}

-- ใช้ Rank จาก Assets.Directory[cat].Rarity.Rank โดยตรง
-- ตารางนี้ใช้เป็น fallback เท่านั้น
local RARITY_RANK = {
    Common=1, Uncommon=2, Rare=3, Epic=4,
    Legendary=5, Mythic=6, Cosmic=7, Secret=8, Eternal=9, Divine=10,
}
local RARITY_COLOR = {
    Common    = Color3.fromRGB(180,180,180),
    Uncommon  = Color3.fromRGB(80,220,80),
    Rare      = Color3.fromRGB(80,120,255),
    Epic      = Color3.fromRGB(180,80,255),
    Legendary = Color3.fromRGB(255,165,0),
    Mythic    = Color3.fromRGB(255,60,60),
    Cosmic    = Color3.fromRGB(0,220,220),
    Secret    = Color3.fromRGB(255,0,180),
    Eternal   = Color3.fromRGB(255,215,80),
    Divine    = Color3.fromRGB(255,255,255),
}
local RARITY_LABEL = {
    Common="Common", Uncommon="Uncommon", Rare="Rare", Epic="Epic",
    Legendary="Legend", Mythic="Mythic", Cosmic="Cosmic",
    Secret="Secret", Eternal="Eternal", Divine="Divine",
}

local minRarity    = 1       -- 1=Any
local priorityMode = "near"  -- "near"|"rare"|"smart"

-- uid -> {rarity, rank, cat, area}
local fieldEggCache = {}

local function refreshFieldEggCache()
    local ok, data = pcall(function() return ES.ReadFieldEggs().Records end)
    if not ok or not data then return end
    for _, r in data do
        local rarity, rank = "?", 1
        if Assets and r.AssetCategory then
            pcall(function()
                local d = Assets.Directory[r.AssetCategory]
                rarity = d.Rarity._id
                rank   = d.Rarity.Rank or RARITY_RANK[rarity] or 1
            end)
        end
        fieldEggCache[r.Uid] = {
            rarity = rarity, rank = rank,
            cat    = r.AssetCategory or "?",
            area   = r.AreaId or "?",
        }
    end
end

-- scans workspace.AreaEggSlotsClient — uid-named items = ALL egg slots
-- items starting with "FirstAreaEgg_{myId}" are ours, everything else = stealable
local function getEnemyEggs()
    local myId     = tostring(lp.UserId)
    local hrp      = getHRP(); if not hrp then return {} end
    local slotRoot = workspace:FindFirstChild("AreaEggSlotsClient"); if not slotRoot then return {} end
    local list = {}
    for _, v in slotRoot:GetChildren() do
        -- skip own FirstAreaEgg slots
        if v.Name:match("^FirstAreaEgg_"..myId) then continue end
        -- skip non-uid items (other players' FirstAreaEgg or unrelated)
        if v.Name:match("^FirstAreaEgg") then continue end
        local hitbox = v:FindFirstChild("Hitbox"); if not hitbox then continue end
        local uid    = v.Name
        local info   = fieldEggCache[uid]
        if not info then continue end
        local rank   = info.rank or 1
        if rank < minRarity then continue end
        local dist = math.round((hrp.Position - hitbox.Position).Magnitude)
        table.insert(list, {
            uid    = uid,
            pos    = hitbox.Position,
            rarity = info.rarity,
            rank   = rank,
            cat    = info.cat,
            area   = info.area,
            dist   = dist,
        })
    end
    if priorityMode == "rare" then
        table.sort(list, function(a,b)
            if a.rank ~= b.rank then return a.rank > b.rank end
            return a.dist < b.dist
        end)
    elseif priorityMode == "smart" then
        table.sort(list, function(a,b)
            local sa = a.rank * 30 - a.dist * 0.05
            local sb = b.rank * 30 - b.dist * 0.05
            return sa > sb
        end)
    else
        table.sort(list, function(a,b) return a.dist < b.dist end)
    end
    return list
end

-- ======= HOME & PLOT =======
local function getHomePos()
    local plot = getMyPlot(); if not plot then return nil end
    local cp = plot:FindFirstChild("CenterPoint") or plot:FindFirstChild("SpawnPoint")
    return cp and cp.Position or nil
end

local function getMyPlot()
    local plots = workspace:FindFirstChild("Plots"); if not plots then return nil end
    for _, plot in plots:GetChildren() do
        local sign = plot:FindFirstChild("PlotSign", true)
        if sign then
            local lbl = sign:FindFirstChild("PlayerName", true)
            if lbl and lbl.Text == lp.Name then return plot end
        end
    end
end
local function getTreadmillPos()
    local plot = getMyPlot(); if not plot then return nil end
    local tb = plot:FindFirstChild("TreadmillBottom", true)
    return tb and tb.Position or nil
end

-- ======= BAT =======
local function getBat()
    local char = getChar()
    if char then for _, t in char:GetChildren() do if t:IsA("Tool") and t:GetAttribute("IsBat") then return t end end end
    local bp = lp:FindFirstChildOfClass("Backpack")
    if bp   then for _, t in bp:GetChildren()   do if t:IsA("Tool") and t:GetAttribute("IsBat") then return t end end end
end
local function getCarriers()
    local list = {}
    local ok, eggs = pcall(function() return ES.ReadFieldEggs().Records end)
    if not ok or not eggs then return list end
    for _, r in eggs do
        if r.State == "Carried" and r.CarrierUserId and r.CarrierUserId ~= lp.UserId then
            local p = Players:GetPlayerByUserId(r.CarrierUserId)
            if p and p.Character then
                local hrp2 = p.Character:FindFirstChild("HumanoidRootPart")
                local myHrp = getHRP()
                if hrp2 then
                    table.insert(list, { player=p, pos=hrp2.Position,
                        dist = myHrp and math.round((myHrp.Position-hrp2.Position).Magnitude) or 999 })
                end
            end
        end
    end
    table.sort(list, function(a,b) return a.dist < b.dist end)
    return list
end

-- ======= BUTTERFLY =======
local function getBtfRemotes()
    local rm = RS:FindFirstChild("Remotes"); if not rm then return nil end
    return rm:FindFirstChild("Butterflies")
end
local ButterflyCatalog = (function() local ok,v=pcall(require,RS.Shared.Modules.ButterflyCatalog); return ok and v or nil end)()

local function getNearestButterfly()
    local btf = getBtfRemotes(); if not btf then return nil end
    local askSwarm = btf:FindFirstChild("AskSwarm"); if not askSwarm then return nil end
    local ok, flights = pcall(function() return askSwarm:InvokeServer() end)
    if not ok or not flights or #flights==0 then return nil end
    local hrp = getHRP(); if not hrp then return {id=flights[1].Id, pos=nil} end
    local best, bestDist = nil, math.huge
    local t = workspace.DistributedGameTime
    for _, f in flights do
        if ButterflyCatalog then
            local ok2, pos2 = pcall(ButterflyCatalog.PositionAt, f, t)
            if ok2 and pos2 then
                local d = (hrp.Position - pos2).Magnitude
                if d < bestDist then bestDist=d; best={id=f.Id, pos=pos2} end
            end
        end
    end
    return best or {id=flights[1].Id, pos=nil}
end

-- ======= STATE =======
local autoSteal=false; local stealThr=nil; local stolen=0
local autoBat=false;   local batThr=nil;   local batHits=0
local autoTread=false; local treadThr=nil; local treadStat=0
local autoBtf=false;   local btfThr=nil;   local btfCount=0
local espOn=false;     local trapEspOn=false
local espLabels={}; local trapLabels={}

local statusEl,statEl,batStatEl,treadStEl,treadStatEl,btfStatusEl,btfStatEl

local function setStatus(t)   if statusEl    then pcall(function() statusEl:Set(t)    end) end end
local function setTreadSt(t)  if treadStEl   then pcall(function() treadStEl:Set(t)   end) end end
local function setBtfSt(t)    if btfStatusEl then pcall(function() btfStatusEl:Set(t)  end) end end

-- ======= LOOPS =======
local function stealLoop()
    while autoSteal do
        if not isAlive() then setStatus("ตายแล้ว รอ..."); task.wait(2); continue end
        local ok,cs = pcall(ES.ReadCarryState)
        if ok and cs and cs.IsCarrying then
            local home = getHomePos()
            if home then
                setStatus("วิ่งกลับบ้าน...")
                walkTo(home,25); task.wait(0.3)
                pcall(ES.DropFieldEgg)
                stolen+=1; if statEl then pcall(function() statEl:Set(stolen) end) end
                setStatus("วางแล้ว รอรอบถัดไป"); task.wait(1)
            else setStatus("ไม่เจอบ้าน..."); task.wait(2) end
            continue
        end
        refreshFieldEggCache()
        local eggs = getEnemyEggs()
        if #eggs==0 then setStatus("รอไข่ศัตรู... (0 ไข่)"); task.wait(2); continue end
        local eg = eggs[1]
        setStatus("วิ่งไปขโมย "..eg.cat.." ["..eg.rarity.."] "..eg.dist.."m")
        walkTo(eg.pos,20)
        if not pcall(ES.CarryFieldEgg, eg.uid) then
            pcall(function() NET:FindFirstChild("RF/EggWorld/AskFieldEggCarry"):InvokeServer(eg.uid) end)
        end
        task.wait(0.5)
    end
    setStatus("หยุดแล้ว")
    local hum,hrp = getHum(),getHRP()
    if hum and hrp then hum:MoveTo(hrp.Position) end
end

local function batLoop()
    while autoBat do
        if not isAlive() then task.wait(2); continue end
        local carriers = getCarriers()
        if #carriers==0 then task.wait(1); continue end
        local target = carriers[1]
        if target.dist > 13 then walkTo(target.pos, 8) end
        local bat = getBat()
        if bat then
            local hum = getHum()
            if hum then hum:EquipTool(bat); task.wait(0.1) end
            pcall(function() bat:Activate() end)
            batHits+=1; if batStatEl then pcall(function() batStatEl:Set(batHits) end) end
        end
        task.wait(0.75)
    end
end

local function treadLoop()
    local pos = getTreadmillPos()
    if not pos then setTreadSt("ไม่เจอ treadmill"); return end
    setTreadSt("กำลังเดินไป..."); walkTo(pos,20)
    setTreadSt("บน treadmill ✓ กำลังฝึก")
    while autoTread do
        local hrp = getHRP()
        if hrp and (hrp.Position-pos).Magnitude > 15 then
            setTreadSt("หลุดออกมา กลับ..."); walkTo(pos,20)
            setTreadSt("บน treadmill ✓ กำลังฝึก")
        end
        task.wait(3)
    end
    pcall(function() rfAskDoff:InvokeServer() end)
    setTreadSt("หยุดแล้ว")
end

local function btfLoop()
    local btfRm = getBtfRemotes()
    if not btfRm then setBtfSt("ไม่เจอ Butterflies remote"); return end
    local askSwing = btfRm:FindFirstChild("AskSwing")
    if not askSwing then setBtfSt("ไม่เจอ AskSwing"); return end

    local bp = lp:FindFirstChildOfClass("Backpack")
    local net
    if bp then for _,t in bp:GetChildren() do if t:IsA("Tool") and t:GetAttribute("ButterflyNet") then net=t; break end end end
    if not net then setBtfSt("ไม่มี Butterfly Net ในกระเป๋า"); return end
    local hum = getHum(); if hum then hum:EquipTool(net); task.wait(0.3) end

    while autoBtf do
        if not workspace:GetAttribute("ButterflyBloomEndsAt") then
            setBtfSt("Event ไม่ active"); task.wait(5); continue
        end
        local nearest = getNearestButterfly()
        if not nearest then setBtfSt("รอผีเสื้อ..."); task.wait(2); continue end
        if nearest.pos then
            local hrp = getHRP()
            if hrp and (hrp.Position-nearest.pos).Magnitude > 14 then
                setBtfSt("วิ่งไปหาผีเสื้อ..."); walkTo(nearest.pos, 8)
            end
        end
        setBtfSt("ตีผีเสื้อ! ("..btfCount..")")
        pcall(function() askSwing:InvokeServer(nearest.id) end)
        btfCount+=1; if btfStatEl then pcall(function() btfStatEl:Set(btfCount) end) end
        task.wait(0.5)
    end
    setBtfSt("หยุดแล้ว")
end

-- ======= ESP =======
local function clearEsp()
    for _, v in espLabels do pcall(function() v:Destroy() end) end; table.clear(espLabels)
end
local function clearTrapEsp()
    for _, v in trapLabels do pcall(function() v:Destroy() end) end; table.clear(trapLabels)
end

local function updateEsp()
    clearEsp(); if not espOn then return end
    local myId = tostring(lp.UserId)
    local renders = workspace:FindFirstChild("PlacedEggRenders"); if not renders then return end
    setthreadidentity(8); local hui = gethui()
    for _, egg in renders:GetChildren() do
        local ownerId = egg.Name:match("^(%d+)_"); if not ownerId then continue end
        local isEnemy = ownerId ~= myId
        local hitbox = egg:FindFirstChild("Hitbox"); if not hitbox then continue end
        local uid = egg.Name:match("^%d+_(.+)$")
        local rarity = uid and fieldEggCache[uid] or "?"
        local bb = Instance.new("BillboardGui")
        bb.Size=UDim2.new(0,160,0,28); bb.AlwaysOnTop=true
        bb.StudsOffset=Vector3.new(0,5,0); bb.Adornee=hitbox; bb.Parent=hui
        local lbl = Instance.new("TextLabel",bb)
        lbl.Size=UDim2.new(1,0,1,0); lbl.BackgroundTransparency=1
        lbl.TextColor3=isEnemy and Color3.fromRGB(255,80,80) or Color3.fromRGB(80,220,80)
        lbl.Text=(isEnemy and "🥚 " or "✅ ").."["..rarity.."]"
        lbl.TextStrokeTransparency=0; lbl.Font=Enum.Font.GothamBold; lbl.TextSize=13
        table.insert(espLabels, bb)
    end
end

local function updateTrapEsp()
    clearTrapEsp(); if not trapEspOn then return end
    local tr = workspace:FindFirstChild("Transient"); if not tr then return end
    setthreadidentity(8); local hui = gethui()
    for _, v in tr:GetChildren() do
        if v:GetAttribute("TrapActive") ~= nil then
            local active = v:GetAttribute("TrapActive")
            local part = v:IsA("BasePart") and v or v:FindFirstChildOfClass("BasePart")
            if not part then continue end
            local bb = Instance.new("BillboardGui")
            bb.Size=UDim2.new(0,120,0,22); bb.AlwaysOnTop=true
            bb.StudsOffset=Vector3.new(0,3,0); bb.Adornee=part; bb.Parent=hui
            local lbl = Instance.new("TextLabel",bb)
            lbl.Size=UDim2.new(1,0,1,0); lbl.BackgroundTransparency=1
            lbl.TextColor3=active and Color3.fromRGB(255,50,50) or Color3.fromRGB(150,150,150)
            lbl.Text=active and "⚠ Trap!" or "○ Trap"
            lbl.TextStrokeTransparency=0; lbl.Font=Enum.Font.GothamBold; lbl.TextSize=12
            table.insert(trapLabels, bb)
        end
    end
end

-- ======= STEAL PANEL (right side) =======
local stealPanelGui, stealPanelList
local panelVisible = true

local function buildStealPanel()
    setthreadidentity(8)
    local hui = gethui()

    -- cleanup เก่า
    if stealPanelGui then pcall(function() stealPanelGui:Destroy() end) end

    local sg = Instance.new("ScreenGui"); sg.Name="SAEStealPanel"; sg.ResetOnSpawn=false; sg.Parent=hui
    stealPanelGui = sg

    -- Panel frame (right side)
    local panel = Instance.new("Frame", sg)
    panel.Name="Panel"
    panel.Size=UDim2.new(0, 280, 0, 420)
    panel.Position=UDim2.new(1, -290, 0.5, -210)
    panel.BackgroundColor3=Color3.fromRGB(18,18,24)
    panel.BorderSizePixel=0
    Instance.new("UICorner",panel).CornerRadius=UDim.new(0,10)
    Instance.new("UIStroke",panel).Color=Color3.fromRGB(255,120,30)
    local stroke = panel:FindFirstChildOfClass("UIStroke")
    stroke.Thickness=2

    -- Header
    local header = Instance.new("Frame", panel)
    header.Size=UDim2.new(1,0,0,42)
    header.BackgroundColor3=Color3.fromRGB(255,120,30)
    header.BorderSizePixel=0
    Instance.new("UICorner",header).CornerRadius=UDim.new(0,8)
    local title = Instance.new("TextLabel",header)
    title.Size=UDim2.new(1,-50,1,0); title.Position=UDim2.new(0,10,0,0)
    title.BackgroundTransparency=1; title.Text="🥚 Steal Panel"
    title.Font=Enum.Font.GothamBold; title.TextSize=14
    title.TextColor3=Color3.fromRGB(255,255,255); title.TextXAlignment=Enum.TextXAlignment.Left

    -- Toggle Auto Steal in header
    local toggleBtn = Instance.new("TextButton",header)
    toggleBtn.Size=UDim2.new(0,56,0,26); toggleBtn.Position=UDim2.new(1,-62,0.5,-13)
    toggleBtn.BackgroundColor3=Color3.fromRGB(50,180,50); toggleBtn.BorderSizePixel=0
    toggleBtn.Text="ON"; toggleBtn.Font=Enum.Font.GothamBold; toggleBtn.TextSize=12
    toggleBtn.TextColor3=Color3.fromRGB(255,255,255)
    Instance.new("UICorner",toggleBtn).CornerRadius=UDim.new(0,6)
    -- sync with autoSteal state
    toggleBtn.MouseButton1Click:Connect(function()
        autoSteal = not autoSteal
        if autoSteal then
            toggleBtn.Text="ON"; toggleBtn.BackgroundColor3=Color3.fromRGB(50,180,50)
            if stealThr then task.cancel(stealThr) end
            stealThr = task.spawn(stealLoop); setStatus("เริ่มทำงาน...")
        else
            toggleBtn.Text="OFF"; toggleBtn.BackgroundColor3=Color3.fromRGB(180,50,50)
            if stealThr then task.cancel(stealThr); stealThr=nil end; setStatus("หยุดแล้ว")
        end
    end)

    -- Sub-header: egg count label
    local countLbl = Instance.new("TextLabel",panel)
    countLbl.Size=UDim2.new(1,0,0,22); countLbl.Position=UDim2.new(0,0,0,42)
    countLbl.BackgroundColor3=Color3.fromRGB(30,30,40); countLbl.BorderSizePixel=0
    countLbl.Text="  ไข่ศัตรู: 0 อัน"; countLbl.Font=Enum.Font.Gotham; countLbl.TextSize=12
    countLbl.TextColor3=Color3.fromRGB(180,180,180); countLbl.TextXAlignment=Enum.TextXAlignment.Left

    -- Scrolling list
    local scroll = Instance.new("ScrollingFrame",panel)
    scroll.Size=UDim2.new(1,-4,1,-68); scroll.Position=UDim2.new(0,2,0,66)
    scroll.BackgroundTransparency=1; scroll.BorderSizePixel=0
    scroll.ScrollBarThickness=4; scroll.ScrollBarImageColor3=Color3.fromRGB(255,120,30)
    scroll.CanvasSize=UDim2.new(0,0,0,0); scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
    Instance.new("UIListLayout",scroll).Padding=UDim.new(0,2)
    stealPanelList = scroll

    -- Row template builder
    local function makeRow(egg)
        local row = Instance.new("Frame", scroll)
        row.Size=UDim2.new(1,0,0,40); row.BackgroundColor3=Color3.fromRGB(28,28,36)
        row.BorderSizePixel=0; Instance.new("UICorner",row).CornerRadius=UDim.new(0,6)
        Instance.new("UIPadding",row).PaddingLeft=UDim.new(0,6)

        -- rarity color strip
        local strip = Instance.new("Frame",row)
        strip.Size=UDim2.new(0,4,1,-8); strip.Position=UDim2.new(0,0,0,4)
        strip.BackgroundColor3=RARITY_COLOR[egg.rarity] or Color3.fromRGB(200,200,200)
        strip.BorderSizePixel=0; Instance.new("UICorner",strip).CornerRadius=UDim.new(0,2)

        -- creature name + rarity + area + distance
        local nameLbl = Instance.new("TextLabel",row)
        nameLbl.Size=UDim2.new(0,145,0,20); nameLbl.Position=UDim2.new(0,10,0,1)
        nameLbl.BackgroundTransparency=1; nameLbl.Text=egg.cat
        nameLbl.Font=Enum.Font.GothamBold; nameLbl.TextSize=12
        nameLbl.TextColor3=Color3.fromRGB(220,220,220); nameLbl.TextXAlignment=Enum.TextXAlignment.Left
        nameLbl.TextTruncate=Enum.TextTruncate.AtEnd

        local rarLbl = Instance.new("TextLabel",row)
        rarLbl.Size=UDim2.new(0,145,0,16); rarLbl.Position=UDim2.new(0,10,0,21)
        rarLbl.BackgroundTransparency=1
        rarLbl.Text=(RARITY_LABEL[egg.rarity] or egg.rarity).." · "..egg.area.." · "..egg.dist.."m"
        rarLbl.Font=Enum.Font.Gotham; rarLbl.TextSize=10
        rarLbl.TextColor3=RARITY_COLOR[egg.rarity] or Color3.fromRGB(180,180,180)
        rarLbl.TextXAlignment=Enum.TextXAlignment.Left

        -- Steal button
        local stealBtn = Instance.new("TextButton",row)
        stealBtn.Size=UDim2.new(0,60,0,28); stealBtn.Position=UDim2.new(1,-68,0.5,-14)
        stealBtn.BackgroundColor3=Color3.fromRGB(50,160,50); stealBtn.BorderSizePixel=0
        stealBtn.Text="Steal"; stealBtn.Font=Enum.Font.GothamBold; stealBtn.TextSize=12
        stealBtn.TextColor3=Color3.fromRGB(255,255,255)
        Instance.new("UICorner",stealBtn).CornerRadius=UDim.new(0,6)
        stealBtn.MouseButton1Click:Connect(function()
            stealBtn.Text="..."; stealBtn.BackgroundColor3=Color3.fromRGB(100,100,100)
            task.spawn(function()
                walkTo(egg.pos, 15)
                if not pcall(ES.CarryFieldEgg, egg.uid) then
                    pcall(function() NET:FindFirstChild("RF/EggWorld/AskFieldEggCarry"):InvokeServer(egg.uid) end)
                end
                task.wait(0.5)
                stealBtn.Text="Steal"; stealBtn.BackgroundColor3=Color3.fromRGB(50,160,50)
            end)
        end)
        return row
    end

    -- Refresh panel content
    local function refreshPanel()
        if not stealPanelList or not stealPanelList.Parent then return end
        refreshFieldEggCache()
        local eggs = getEnemyEggs()
        countLbl.Text = "  ไข่ศัตรู: "..#eggs.." อัน"
        for _, c in stealPanelList:GetChildren() do
            if c:IsA("Frame") then c:Destroy() end
        end
        for _, egg in eggs do makeRow(egg) end
    end

    -- Auto refresh
    task.spawn(function()
        while stealPanelGui and stealPanelGui.Parent do
            pcall(refreshPanel)
            task.wait(1.5)
        end
    end)

    -- Drag support
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging=true; dragStart=inp.Position; startPos=panel.Position
        end
    end)
    header.InputChanged:Connect(function(inp)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = inp.Position - dragStart
            panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset+delta.X,
                                       startPos.Y.Scale, startPos.Y.Offset+delta.Y)
        end
    end)
    game:GetService("UserInputService").InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then dragging=false end
    end)
end

-- ======= SINGLETON CLEANUP =======
if getgenv()._SAEHubGui    then pcall(function() getgenv()._SAEHubGui:Destroy()    end); getgenv()._SAEHubGui=nil    end
if getgenv()._SAEPanelGui  then pcall(function() getgenv()._SAEPanelGui:Destroy()  end); getgenv()._SAEPanelGui=nil  end

-- ======= RAYFIELD WINDOW =======
local window = Rayfield:CreateWindow({
    name="SAE Hub v2", sidebarLayout=true,
    configurationSaving={enabled=true, folderName="SAEHub", fileName="config"},
})
getgenv()._SAEHubGui = window.screenGui

local stealTab  = window:CreateTab({name="Auto Steal",  icon="arrow-right-left"})
local batTab    = window:CreateTab({name="Combat",       icon="sword"})
local btfTab    = window:CreateTab({name="Butterfly",    icon="bug"})
local treadTab  = window:CreateTab({name="Treadmill",    icon="run"})
local espTab    = window:CreateTab({name="ESP",          icon="eye"})
local infoTab   = window:CreateTab({name="Info",         icon="info"})

-- ---- Auto Steal Tab ----
stealTab:CreateToggle({
    name="Auto Steal", description="ขโมยไข่ศัตรูอัตโนมัติ", value=false, flag="AutoSteal",
    callback=function(v)
        autoSteal=v
        if v then
            if stealThr then task.cancel(stealThr) end
            stealThr=task.spawn(stealLoop); setStatus("เริ่มทำงาน...")
        else
            if stealThr then task.cancel(stealThr); stealThr=nil end; setStatus("หยุดแล้ว")
        end
    end,
})
stealTab:CreateToggle({
    name="หลบกับดัก", description="กระโดดข้ามกับดักที่ active ขณะวิ่ง", value=false, flag="TrapAvoid",
    callback=function(v) trapAvoid=v end,
})
stealTab:CreateDivider({text="เลือกไข่"})
stealTab:CreateDropdown({
    name="Min Rarity", description="ไม่ขโมยไข่ที่ต่ำกว่าระดับนี้",
    options={"ทุกระดับ","Uncommon+","Rare+","Epic+","Legendary+","Mythic+","Cosmic+","Secret+","Eternal+","Divine+"},
    value="ทุกระดับ", flag="MinRarity",
    callback=function(v)
        local map = {
            ["ทุกระดับ"]=1,["Uncommon+"]=2,["Rare+"]=3,["Epic+"]=4,
            ["Legendary+"]=5,["Mythic+"]=6,["Cosmic+"]=7,
            ["Secret+"]=8,["Eternal+"]=9,["Divine+"]=10,
        }
        minRarity = map[v] or 1
    end,
})
stealTab:CreateDropdown({
    name="Priority Mode", description="ลำดับการเลือกไข่",
    options={"ใกล้ที่สุด","แรร์ที่สุด","Smart (แรร์+ใกล้)"},
    value="ใกล้ที่สุด", flag="StealPriority",
    callback=function(v)
        if v == "แรร์ที่สุด" then priorityMode="rare"
        elseif v == "Smart (แรร์+ใกล้)" then priorityMode="smart"
        else priorityMode="near" end
    end,
})
stealTab:CreateDivider({text="สถานะ"})
statusEl = stealTab:CreateStat({name="สถานะ", value="พร้อมใช้งาน ✓"})
stealTab:CreateDivider({text="สถิติ"})
statEl   = stealTab:CreateStat({name="ไข่ที่ขโมย", value=0})
stealTab:CreateButton({name="รีเซ็ตสถิติ", callback=function()
    stolen=0; if statEl then pcall(function() statEl:Set(0) end) end
end})

-- ---- Combat Tab ----
batTab:CreateToggle({
    name="Auto Bat", description="ตีผู้เล่นที่กำลังถือไข่อยู่", value=false, flag="AutoBat",
    callback=function(v)
        autoBat=v
        if v then
            if batThr then task.cancel(batThr) end
            batThr=task.spawn(batLoop)
        else
            if batThr then task.cancel(batThr); batThr=nil end
        end
    end,
})
batTab:CreateDivider({text="สถิติ"})
batStatEl = batTab:CreateStat({name="ตีสำเร็จ", value=0})
batTab:CreateButton({name="รีเซ็ต", callback=function()
    batHits=0; if batStatEl then pcall(function() batStatEl:Set(0) end) end
end})
batTab:CreateDivider({text="Trap ESP"})
batTab:CreateToggle({
    name="Trap ESP", description="แสดง label บนกับดัก (แดง=active)", value=false, flag="TrapESP",
    callback=function(v) trapEspOn=v; if not v then clearTrapEsp() end end,
})

-- ---- Butterfly Tab ----
btfTab:CreateSection({name="Butterfly Bloom Event"})
btfTab:CreateToggle({
    name="Auto Butterfly", description="จับผีเสื้ออัตโนมัติ (ต้องมี Net ในกระเป๋า)", value=false, flag="AutoBtf",
    callback=function(v)
        autoBtf=v
        if v then
            if btfThr then task.cancel(btfThr) end
            btfThr=task.spawn(btfLoop)
        else
            if btfThr then task.cancel(btfThr); btfThr=nil end; setBtfSt("หยุดแล้ว")
        end
    end,
})
btfTab:CreateDivider({text="สถานะ"})
btfStatusEl = btfTab:CreateStat({name="สถานะ",    value="พร้อมใช้งาน ✓"})
btfStatEl   = btfTab:CreateStat({name="ผีเสื้อที่ได้", value=0})

-- ---- Treadmill Tab ----
treadTab:CreateToggle({
    name="Auto Treadmill", description="เดินขึ้น treadmill และฝึกอัตโนมัติ", value=false, flag="AutoTread",
    callback=function(v)
        autoTread=v
        if v then
            if treadThr then task.cancel(treadThr) end
            treadStat=0; if treadStatEl then pcall(function() treadStatEl:Set(0) end) end
            treadThr=task.spawn(treadLoop)
        else
            if treadThr then task.cancel(treadThr); treadThr=nil end; setTreadSt("หยุดแล้ว")
        end
    end,
})
treadTab:CreateDivider({text="สถานะ"})
treadStEl   = treadTab:CreateStat({name="สถานะ",       value="พร้อมใช้งาน ✓"})
treadStatEl = treadTab:CreateStat({name="Speed ที่ได้", value=0})
if evSpeedGained then
    STATE.connect(evSpeedGained.OnClientEvent, function()
        treadStat+=1; if treadStatEl then pcall(function() treadStatEl:Set(treadStat) end) end
    end)
end

-- ---- ESP Tab ----
espTab:CreateToggle({
    name="Egg ESP", description="แดง=ขโมยได้  เขียว=ของเรา", value=false, flag="EggESP",
    callback=function(v) espOn=v; if not v then clearEsp() end end,
})
espTab:CreateButton({name="รีเฟรช ESP", callback=function() pcall(updateEsp) end})

-- ---- Info Tab ----
infoTab:CreateSection({name="วิธีใช้"})
infoTab:CreateDivider({text="Auto Steal — ขโมยไข่ศัตรูอัตโนมัติ"})
infoTab:CreateDivider({text="หลบกับดัก — กระโดดข้ามกับดัก active"})
infoTab:CreateDivider({text="Auto Bat — ตีคนถือไข่ของเรา"})
infoTab:CreateDivider({text="Auto Butterfly — จับผีเสื้อ (ต้องมี Net)"})
infoTab:CreateDivider({text="Steal Panel — panel ขวา กด Steal ทีละอัน"})

-- ======= BUILD PANELS =======
buildStealPanel()
getgenv()._SAEPanelGui = stealPanelGui

-- ======= ESP LOOP =======
task.spawn(function()
    while true do
        if espOn    then pcall(updateEsp)     end
        if trapEspOn then pcall(updateTrapEsp) end
        task.wait(2)
    end
end)

print("[SAE Hub v2] โหลดสำเร็จ ✓")
