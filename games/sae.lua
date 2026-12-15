-- SAE Hub — Steal An Egg
-- โหลดโดย MyHub loader, ต้องรัน Pulse ก่อนเสมอ

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()

local RS      = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local lp      = Players.LocalPlayer

local ES  = require(RS.Client.EggState)
local NET = RS.Packages.Networking

-- ======= HELPERS =======
local function getChar() return lp.Character end
local function getHRP()
    local c = getChar()
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
    local c = getChar()
    return c and c:FindFirstChildOfClass("Humanoid")
end
local function isAlive()
    local h = getHum()
    return h ~= nil and h.Health > 0
end

-- ======= WALK =======
local function walkTo(pos, timeout)
    local hum = getHum()
    if not hum then return false end
    timeout = timeout or 15
    hum:MoveTo(pos)
    local done = false
    local conn = hum.MoveToFinished:Connect(function(reached)
        done = reached
    end)
    local deadline = tick() + timeout
    while not done and tick() < deadline do
        if not isAlive() then break end
        local hrp = getHRP()
        if hrp and (hrp.Position - pos).Magnitude < 5 then
            done = true
            break
        end
        task.wait(0.15)
    end
    conn:Disconnect()
    return done
end

-- ======= EGG SCAN =======
local function getEnemyEggs()
    local myId    = tostring(lp.UserId)
    local hrp     = getHRP()
    if not hrp then return {} end
    local renders = workspace:FindFirstChild("PlacedEggRenders")
    if not renders then return {} end
    local list = {}
    for _, egg in renders:GetChildren() do
        local ownerId, uid = egg.Name:match("^(%d+)_(.+)$")
        if ownerId and uid and ownerId ~= myId then
            local hitbox = egg:FindFirstChild("Hitbox")
            local pos    = hitbox and hitbox.Position or egg:GetPivot().Position
            table.insert(list, {
                model = egg,
                uid   = uid,
                pos   = pos,
                dist  = (hrp.Position - pos).Magnitude,
            })
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

-- ======= HOME POSITION =======
local function getHomePos()
    local myId    = tostring(lp.UserId)
    local renders = workspace:FindFirstChild("PlacedEggRenders")
    if not renders then return nil end
    local sum, n  = Vector3.zero, 0
    for _, egg in renders:GetChildren() do
        if egg.Name:match("^(%d+)_") == myId then
            local h = egg:FindFirstChild("Hitbox")
            if h then sum += h.Position; n += 1 end
        end
    end
    return n > 0 and (sum / n) or nil
end

-- ======= TREADMILL HELPERS =======
local function getMyPlot()
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return nil end
    for _, plot in plots:GetChildren() do
        local sign = plot:FindFirstChild("PlotSign", true)
        if sign then
            local nameLabel = sign:FindFirstChild("PlayerName", true)
            if nameLabel and nameLabel.Text == lp.Name then
                return plot
            end
        end
    end
    return nil
end

local function getTreadmillPos()
    local plot = getMyPlot()
    if not plot then return nil end
    local tb = plot:FindFirstChild("TreadmillBottom", true)
    return tb and tb.Position or nil
end

-- ======= STATE =======
local autoSteal = false
local stealThr  = nil
local stolen    = 0
local statEl    = nil
local statusEl  = nil

local autoTread   = false
local treadThr    = nil
local treadStat   = 0
local treadStatEl = nil
local treadStEl   = nil

local espOn     = false
local espLabels = {}

local evSpeedGained = NET:FindFirstChild("RE/Treadmill/SpeedGained")
local rfAskDoff     = NET:FindFirstChild("RF/Treadmill/AskDoff")

local function setStatus(text)
    if statusEl then pcall(function() statusEl:Set(text) end) end
end

local function setTreadStatus(text)
    if treadStEl then pcall(function() treadStEl:Set(text) end) end
end

-- ======= STEAL LOOP =======
local function stealLoop()
    while autoSteal do
        if not isAlive() then
            setStatus("ตายแล้ว รอ respawn...")
            task.wait(2)
            continue
        end

        local ok1, cs = pcall(ES.ReadCarryState)
        if ok1 and cs and cs.IsCarrying then
            local home = getHomePos()
            if home then
                setStatus("กำลังวิ่งกลับบ้าน...")
                walkTo(home, 25)
                task.wait(0.3)
                pcall(ES.DropFieldEgg)
                stolen += 1
                if statEl then pcall(function() statEl:Set(stolen) end) end
                setStatus("วางไข่แล้ว รอรอบถัดไป")
                task.wait(1)
            else
                setStatus("ไม่เจอบ้าน...")
                task.wait(2)
            end
            continue
        end

        local eggs = getEnemyEggs()
        if #eggs == 0 then
            setStatus("รอไข่ศัตรู... (0 ไข่)")
            task.wait(2)
            continue
        end

        local target = eggs[1]
        setStatus("วิ่งไปขโมย (" .. #eggs .. " ไข่) ระยะ " .. math.round(target.dist) .. " studs")
        walkTo(target.pos, 20)

        local ok2 = pcall(ES.CarryFieldEgg, target.uid)
        if not ok2 then
            pcall(function()
                RS.RF.EggWorld.AskFieldEggCarry:InvokeServer(target.uid)
            end)
        end

        task.wait(0.5)
    end

    setStatus("หยุดทำงาน")
    local hum, hrp = getHum(), getHRP()
    if hum and hrp then hum:MoveTo(hrp.Position) end
end

-- ======= TREADMILL LOOP =======
local function treadLoop()
    local pos = getTreadmillPos()
    if not pos then
        setTreadStatus("ไม่เจอ treadmill")
        return
    end

    setTreadStatus("กำลังเดินไป treadmill...")
    walkTo(pos, 20)
    setTreadStatus("บน treadmill ✓ กำลังฝึก")

    while autoTread do
        local hrp = getHRP()
        if hrp and (hrp.Position - pos).Magnitude > 15 then
            setTreadStatus("หลุดออกมา กำลังกลับ...")
            walkTo(pos, 20)
            setTreadStatus("บน treadmill ✓ กำลังฝึก")
        end
        task.wait(3)
    end

    pcall(function() rfAskDoff:InvokeServer() end)
    setTreadStatus("หยุดแล้ว")
end

-- ======= ESP =======
local function clearEsp()
    for _, v in espLabels do pcall(function() v:Destroy() end) end
    table.clear(espLabels)
end

local function updateEsp()
    clearEsp()
    if not espOn then return end
    local myId    = tostring(lp.UserId)
    local renders = workspace:FindFirstChild("PlacedEggRenders")
    if not renders then return end

    for _, egg in renders:GetChildren() do
        local ownerId = egg.Name:match("^(%d+)_")
        if not ownerId then continue end
        local isEnemy = ownerId ~= myId
        local hitbox  = egg:FindFirstChild("Hitbox")
        if not hitbox then continue end

        local bb = Instance.new("BillboardGui")
        bb.Size        = UDim2.new(0, 140, 0, 28)
        bb.AlwaysOnTop = true
        bb.StudsOffset = Vector3.new(0, 4.5, 0)
        bb.Adornee     = hitbox

        local ok, hui = pcall(function() setthreadidentity(8); return gethui() end)
        bb.Parent = (ok and hui) or game:GetService("CoreGui")

        local lbl = Instance.new("TextLabel", bb)
        lbl.Size                   = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.TextColor3             = isEnemy and Color3.fromRGB(255, 80, 80) or Color3.fromRGB(80, 220, 80)
        lbl.Text                   = isEnemy and "🥚 ขโมยได้" or "🥚 ของเรา"
        lbl.TextStrokeTransparency = 0
        lbl.Font                   = Enum.Font.GothamBold
        lbl.TextSize               = 13
        table.insert(espLabels, bb)
    end
end

-- ======= SINGLETON CLEANUP =======
if getgenv()._SAEHubGui then
    pcall(function() getgenv()._SAEHubGui:Destroy() end)
    getgenv()._SAEHubGui = nil
end

-- ======= UI =======
local window = Rayfield:CreateWindow({
    name          = "SAE Hub",
    sidebarLayout = true,
    configurationSaving = {
        enabled    = true,
        folderName = "SAEHub",
        fileName   = "config",
    },
})
getgenv()._SAEHubGui = window.screenGui

local stealTab = window:CreateTab({ name = "Auto Steal",  icon = "arrow-right-left" })
local treadTab = window:CreateTab({ name = "Treadmill",   icon = "run" })
local espTab   = window:CreateTab({ name = "ESP",         icon = "eye" })
local infoTab  = window:CreateTab({ name = "Info",        icon = "info" })

-- ---- Auto Steal Tab ----
stealTab:CreateToggle({
    name        = "เปิด Auto Steal",
    description = "วิ่งไปขโมยไข่ศัตรูและวิ่งกลับบ้านอัตโนมัติ",
    value       = false,
    flag        = "AutoSteal",
    callback    = function(v)
        autoSteal = v
        if v then
            if stealThr then task.cancel(stealThr) end
            stealThr = task.spawn(stealLoop)
            setStatus("เริ่มทำงาน...")
        else
            if stealThr then task.cancel(stealThr); stealThr = nil end
            setStatus("หยุดทำงาน")
        end
    end,
})

stealTab:CreateDivider({ text = "สถานะ" })
statusEl = stealTab:CreateStat({ name = "สถานะ", value = "พร้อมใช้งาน ✓" })
stealTab:CreateDivider({ text = "สถิติ" })
statEl = stealTab:CreateStat({ name = "ไข่ที่ขโมยได้", value = 0 })

stealTab:CreateButton({
    name     = "รีเซ็ตสถิติ",
    callback = function()
        stolen = 0
        if statEl then pcall(function() statEl:Set(0) end) end
    end,
})

-- ---- Treadmill Tab ----
treadTab:CreateToggle({
    name        = "Auto Treadmill",
    description = "เดินขึ้น treadmill และฝึกอัตโนมัติ",
    value       = false,
    flag        = "AutoTreadmill",
    callback    = function(v)
        autoTread = v
        if v then
            if treadThr then task.cancel(treadThr) end
            treadStat = 0
            if treadStatEl then pcall(function() treadStatEl:Set(0) end) end
            treadThr = task.spawn(treadLoop)
        else
            if treadThr then task.cancel(treadThr); treadThr = nil end
            setTreadStatus("หยุดแล้ว")
        end
    end,
})

treadTab:CreateDivider({ text = "สถานะ" })
treadStEl   = treadTab:CreateStat({ name = "สถานะ",       value = "พร้อมใช้งาน ✓" })
treadStatEl = treadTab:CreateStat({ name = "Speed ที่ได้", value = 0 })

if evSpeedGained then
    STATE.connect(evSpeedGained.OnClientEvent, function()
        treadStat += 1
        if treadStatEl then pcall(function() treadStatEl:Set(treadStat) end) end
    end)
end

-- ---- ESP Tab ----
espTab:CreateToggle({
    name        = "Egg ESP",
    description = "แดง = ขโมยได้  เขียว = ของเรา",
    value       = false,
    flag        = "EggESP",
    callback    = function(v)
        espOn = v
        if not v then clearEsp() end
    end,
})

espTab:CreateButton({
    name     = "รีเฟรช ESP",
    callback = function() pcall(updateEsp) end,
})

-- ---- Info Tab ----
infoTab:CreateSection({ name = "วิธีใช้" })
infoTab:CreateDivider({ text = "1. โหลด Pulse ก่อนเสมอ" })
infoTab:CreateDivider({ text = "2. เปิด Auto Steal หรือ Treadmill" })
infoTab:CreateDivider({ text = "3. สคริปวิ่งเองอัตโนมัติ" })

task.spawn(function()
    while true do
        if espOn then pcall(updateEsp) end
        task.wait(2)
    end
end)

-- โหลดสำเร็จ
print("[SAE Hub] โหลดสำเร็จ ✓")
